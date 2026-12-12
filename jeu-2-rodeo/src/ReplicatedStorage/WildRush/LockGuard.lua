-- LockGuard : APPLICATION du verrou de session (SessionLock) pour un profil. Logique pure (verrou et horloge injectes).
-- Etats :
--   "held"     : verrou detenu ET confirme recemment (dernier rafraichissement reussi < CONFIRM_WINDOW) -> credits permis ;
--   "degraded" : MemoryStore en erreur, aucun autre serveur vu -> credits GELES, reessais avec backoff, jamais d'expulsion ;
--   "lost"     : un autre serveur detient le verrou -> credits GELES, reprise avec backoff ; apres LOST_GRACE : "kick" ;
--   "kicked"   : expulsion demandee (etat final, plus aucun essai).
-- step() est appele periodiquement (DataService, toutes les CHECK_INTERVAL s) et renvoie un evenement :
--   nil | "error" (essai en echec) | "degraded" | "lost" | "recovered" | "kick".
-- Un verrou "held" dont les rafraichissements echouent reste creditable tant qu'il est confirme (< CONFIRM_WINDOW) :
-- aucun autre serveur ne peut le prendre avant TTL (45 s) apres le dernier rafraichissement reussi.

local LockGuard = {}

LockGuard.CONFIRM_WINDOW = 30 -- s : < SessionLock.TTL (45) avec 15 s de marge (horloges, latence)
LockGuard.CHECK_INTERVAL = 5 -- s entre deux passages de la boucle de surveillance
LockGuard.REFRESH_INTERVAL = 15 -- s entre deux rafraichissements reussis (= SessionLock.REFRESH_INTERVAL)
LockGuard.RETRY_BASE = 2 -- s : premier delai de reessai (puis x2)
LockGuard.RETRY_MAX = 30 -- s : delai de reessai maximal
LockGuard.ADAPTER_RETRY = 45 -- s entre deux tentatives de recreation de l'adaptateur absent (30-60 s : borne, sans rafale)
LockGuard.LOST_GRACE = 60 -- s : verrou pris ailleurs et non repris -> derniere sauvegarde puis expulsion

-- lock : objet SessionLock (ou nil si MemoryStore absent : reste "degraded" tant que lockFactory ne fournit rien). key : cle du joueur.
-- opts : now() -> secondes, refreshInterval, confirmWindow, retryBase, retryMax, lostGrace, adapterRetry,
-- lockFactory() -> SessionLock | nil (recree l'adaptateur absent ; appelee au plus toutes les adapterRetry s, jamais d'expulsion).
function LockGuard.new(lock, key, opts)
	local o = opts or {}
	local self = {
		lock = lock,
		key = key,
		now = o.now or os.time,
		refreshInterval = o.refreshInterval or LockGuard.REFRESH_INTERVAL,
		confirmWindow = o.confirmWindow or LockGuard.CONFIRM_WINDOW,
		retryBase = o.retryBase or LockGuard.RETRY_BASE,
		retryMax = o.retryMax or LockGuard.RETRY_MAX,
		lostGrace = o.lostGrace or LockGuard.LOST_GRACE,
		adapterRetry = o.adapterRetry or LockGuard.ADAPTER_RETRY,
		lockFactory = o.lockFactory,
		state = "degraded",
		lastConfirmed = -math.huge,
		nextAt = 0,
		failures = 0,
		since = 0,
		holder = nil,
		busy = false,
	}
	return setmetatable(self, { __index = LockGuard })
end

-- Resultat de l'acquisition initiale (SessionLock:acquire) : "ok" -> held ; tout autre -> degraded (essais plus tard).
function LockGuard:start(status)
	local t = self.now()
	if status == "ok" then
		self:_held(t)
	else
		self.state = "degraded"
		self.since = t
		self:_backoff(t)
	end
end

function LockGuard:_held(t)
	self.state = "held"
	self.lastConfirmed = t
	self.nextAt = t + self.refreshInterval
	self.failures = 0
	self.holder = nil
end

function LockGuard:_backoff(t)
	self.failures += 1
	local delay = math.min(self.retryBase * 2 ^ (self.failures - 1), self.retryMax)
	self.nextAt = t + delay
end

function LockGuard:_lost(t, holder)
	self.state = "lost"
	self.since = t
	self.holder = holder
	self.failures = 0
	self:_backoff(t)
end

-- Credits et recompenses permis ? Seulement avec un verrou detenu et confirme recemment.
function LockGuard:canCredit()
	return self.state == "held" and self.now() - self.lastConfirmed < self.confirmWindow
end

-- Arret definitif (joueur parti, verrou libere) : plus aucun essai.
function LockGuard:stop()
	self.state = "kicked"
	self.stopped = true
end

-- Un pas de surveillance. Non reentrant (un appel au store en cours -> nil).
function LockGuard:step()
	if self.busy or self.state == "kicked" then
		return nil
	end
	local t = self.now()
	if self.state == "held" then
		if t < self.nextAt then
			if t - self.lastConfirmed >= self.confirmWindow then
				self.state, self.since = "degraded", t
				return "degraded"
			end
			return nil
		end
		self.busy = true
		local ok, status, info = pcall(self.lock.refresh, self.lock, self.key)
		self.busy = false
		if self.state ~= "held" then
			return nil -- arrete pendant l'appel
		end
		t = self.now()
		if ok and status == "ok" then
			self:_held(t)
			return nil
		elseif ok and status == "lost" then
			self:_lost(t, info)
			return "lost"
		end
		self:_backoff(t)
		self.nextAt = math.min(self.nextAt, t + self.refreshInterval)
		if t - self.lastConfirmed >= self.confirmWindow then
			self.state, self.since = "degraded", t
			return "degraded"
		end
		return "error"
	end
	-- "lost" ou "degraded"
	if self.state == "lost" and t - self.since >= self.lostGrace then
		self.state = "kicked"
		return "kick"
	end
	if t < self.nextAt then
		return nil
	end
	if self.lock == nil then
		-- adaptateur MemoryStore absent : on tente de le recreer (bornee), sinon on reste degrade sans jamais expulser
		if not self.lockFactory then
			return nil
		end
		self.busy = true
		local made, lock = pcall(self.lockFactory)
		self.busy = false
		if self.state == "kicked" then
			return nil
		end
		t = self.now()
		if not (made and lock) then
			self.nextAt = t + self.adapterRetry
			return "error"
		end
		self.lock = lock -- puis prise du verrou ci-dessous (meme pas)
	end
	local wasLost = self.state == "lost"
	self.busy = true
	local ok, status, info = pcall(self.lock.tryAcquire, self.lock, self.key)
	self.busy = false
	if self.state == "kicked" then
		return nil -- arrete pendant l'appel
	end
	t = self.now()
	if ok and status == "ok" then
		self:_held(t)
		return "recovered"
	elseif ok and status == "busy" then
		if not wasLost then
			self:_lost(t, info)
			return "lost"
		end
		self.holder = info
		self:_backoff(t)
	else
		self:_backoff(t)
	end
	if self.state == "lost" and t - self.since >= self.lostGrace then
		self.state = "kicked"
		return "kick"
	end
	return "error"
end

return LockGuard
