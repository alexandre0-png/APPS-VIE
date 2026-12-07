-- SessionLock : verrou de session par joueur (anti double depense entre serveurs). Logique pure, `store` injecte.
-- store : { update = function(self, key, transform, ttl) -> valeur, get = function(self, key) -> valeur?, remove = function(self, key) }
-- Dans Roblox, un adaptateur enveloppe MemoryStoreService (HashMap) : UpdateAsync / GetAsync / RemoveAsync.
-- `transform(old)` retourne la nouvelle valeur, ou nil pour annuler l'ecriture (comme UpdateAsync).
-- Valeur stockee : { Job = jeton, At = horodatage } ; le jeton est le JobId seul, ou JobId:sessionId quand chaque profil
-- a son propre verrou (une ancienne session ne peut alors jamais supprimer le verrou d'une nouvelle session du meme joueur). Un verrou plus vieux que ttl est considere expire.

local SessionLock = {}

SessionLock.TTL = 45 -- secondes : duree de vie d'un verrou non rafraichi
SessionLock.REFRESH_INTERVAL = 15 -- secondes entre deux rafraichissements
SessionLock.RETRY_WINDOW = 25 -- secondes d'attente max si un autre serveur detient le verrou
SessionLock.RETRY_INTERVAL = 2

-- opts : ttl, now() -> secondes (os.time en prod), wait(secondes) (task.wait en prod)
function SessionLock.new(store, jobId, opts)
	local o = opts or {}
	local self = {
		store = store,
		jobId = tostring(jobId),
		ttl = o.ttl or SessionLock.TTL,
		now = o.now or os.time,
		wait = o.wait or function(_s) end,
	}
	return setmetatable(self, { __index = SessionLock })
end

function SessionLock:_valid(value)
	return type(value) == "table"
		and value.Job ~= nil
		and type(value.At) == "number"
		and self.now() - value.At < self.ttl
end

-- Une tentative. Retour : "ok" (verrou pris ou rafraichi), "busy" (autre JobId valide, `holder` en 2e retour),
-- "error" (le store a echoue : l'appelant ne doit PAS bloquer le joueur).
function SessionLock:tryAcquire(key)
	local busyWith = nil
	local success, err = pcall(function()
		self.store:update(key, function(old)
			if self:_valid(old) and old.Job ~= self.jobId then
				busyWith = old.Job
				return nil -- annule : un autre serveur est actif
			end
			return { Job = self.jobId, At = self.now() }
		end, self.ttl)
	end)
	if not success then
		return "error", tostring(err)
	end
	if busyWith then
		return "busy", busyWith
	end
	return "ok"
end

-- Prend le verrou en reessayant tant qu'un autre serveur le detient (il le libere a la sortie du joueur).
-- Retour : "ok", "busy" (delai ecoule) ou "error".
function SessionLock:acquire(key, window, interval)
	window = window or SessionLock.RETRY_WINDOW
	interval = interval or SessionLock.RETRY_INTERVAL
	local started = self.now()
	local status, info = self:tryAcquire(key)
	while status == "busy" and self.now() - started < window do
		self.wait(interval)
		status, info = self:tryAcquire(key)
	end
	return status, info
end

-- Rafraichit le verrou. Retour : "ok", "lost" (un autre serveur le detient maintenant) ou "error".
function SessionLock:refresh(key)
	local status, info = self:tryAcquire(key)
	if status == "busy" then
		return "lost", info
	end
	return status, info
end

-- Libere le verrou seulement s'il nous appartient (ne jamais effacer celui d'un autre serveur).
-- Retour : true si libere ou deja libre, false sur erreur du store.
function SessionLock:release(key)
	local success = pcall(function()
		local value = self.store:get(key)
		if type(value) == "table" and value.Job == self.jobId then
			self.store:remove(key)
		end
	end)
	return success
end

return SessionLock
