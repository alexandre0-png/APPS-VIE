-- PlayerDataCore : profils joueur sur un store de type DataStore. Logique pure, dépendances injectées (testable sous Lune).
--
-- Garanties :
--   * verrou de session DANS l'enregistrement (UpdateAsync atomique) : un seul serveur écrit un profil à la fois ;
--     un serveur qui a perdu le verrou ne peut plus écraser les données (sa sauvegarde est refusée, statut "lost") ;
--   * verrou périmé (serveur planté, déconnexion brutale) repris après lockTtl secondes sans rafraîchissement ; un battement
--     de cœur (heartbeat) rafraîchit le verrou toutes les heartbeatInterval secondes SANS réécrire les données (la transformation
--     part de l'enregistrement relu) : la reprise après un crash est donc bornée à lockTtl (60 s), sans risque de double écriture
--     (toute écriture est refusée si la session du verrou n'est plus la nôtre : le serveur lent perd, il n'écrase jamais) ;
--   * réessais avec attente exponentielle sur toute erreur du store ;
--   * sauvegardes d'un même profil sérialisées : une demande pendant une écriture est fusionnée dans une passe suivante ;
--   * versionnement + migration ; refus de charger des données d'une version plus récente que le serveur ;
--   * soldes (wallet) et journal économique modifiables uniquement via la capacité remise une seule fois à Economy.
--
-- store (adaptateur) :
--   store:update(key, transform, userIds?) -> nouvelleValeur | nil   (sémantique UpdateAsync : transform(old) -> new | nil = annule)
--   les erreurs du store sont levées (error).
-- Enregistrement stocké : { version, data, lock = { job, session, at } | nil, savedAt }

local Core = {}
Core.__index = Core

Core.Status = {
	OK = "ok",
	LOCKED = "locked", -- un autre serveur détient un verrou valide
	ERROR = "error", -- le store a échoué après tous les réessais
	FUTURE = "future_version", -- données écrites par une version plus récente
	LOST = "lost", -- le verrou a été repris par un autre serveur
	COALESCED = "coalesced", -- une écriture est en cours : la demande sera faite dans la passe suivante
	NOT_LOADED = "not_loaded",
	TOO_LARGE = "too_large",
}

local PROTECTED = { wallet = true, economy = true }

local DEFAULTS = {
	retries = 5, -- tentatives par opération store
	backoff = { 1, 2, 4, 8 }, -- secondes entre tentatives (le dernier palier se répète)
	lockTtl = 60, -- secondes : verrou non rafraîchi considéré périmé (au moins 3 x heartbeatInterval : 2 battements ratés tolérés)
	heartbeatInterval = 15, -- secondes entre deux rafraîchissements du verrou (une sauvegarde compte aussi comme rafraîchissement)
	lockWait = 30, -- secondes d'attente max d'un verrou valide détenu par un autre serveur
	lockPoll = 5,
	autosaveInterval = 60,
	maxBytes = 4000000, -- limite DataStore 4 Mo par clé
	warnBytes = 3000000,
}

-- opts : store, jobId, schema, starting?, now?, wait?, log?, sizeOf?, + surcharges de DEFAULTS
function Core.new(opts)
	assert(opts.store, "store requis")
	assert(opts.schema, "schema requis")
	local self = setmetatable({}, Core)
	self.store = opts.store
	self.jobId = tostring(opts.jobId or "local")
	self.schema = opts.schema
	self.starting = opts.starting
	self.now = opts.now or os.time
	self.wait = opts.wait or function(_s) end
	self.log = opts.log or function(_level, _msg) end
	self.sizeOf = opts.sizeOf
	for k, v in DEFAULTS do
		self[k] = if opts[k] ~= nil then opts[k] else v
	end
	self.profiles = {} -- [key] = profile
	self.loading = {} -- [key] = true pendant un chargement (un seul chargement simultané par clé)
	self._sessionCounter = 0
	self._walletCap = nil
	self.listeners = { loaded = {}, changed = {}, released = {}, lost = {} }
	return self
end

-- Abonnement simple : kind = "loaded" | "changed" | "released" | "lost" ; fn(key, ...)
function Core:on(kind: string, fn)
	table.insert(assert(self.listeners[kind], "événement inconnu"), fn)
end

function Core:_emit(kind, ...)
	for _, fn in self.listeners[kind] do
		local ok, err = pcall(fn, ...)
		if not ok then
			self.log("warn", "écouteur " .. kind .. " : " .. tostring(err))
		end
	end
end

local function deepCopy(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = deepCopy(x)
	end
	return out
end
Core.deepCopy = deepCopy

-- Exécute fn() avec réessais. Retour : true, résultat | false, dernièreErreur.
function Core:_withRetry(label, fn)
	local lastErr
	for attempt = 1, self.retries do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = tostring(result)
		self.log("warn", string.format("%s : tentative %d/%d échouée : %s", label, attempt, self.retries, lastErr))
		if attempt < self.retries then
			self.wait(self.backoff[math.min(attempt, #self.backoff)])
		end
	end
	return false, lastErr
end

function Core:_lockValid(lock)
	return type(lock) == "table" and type(lock.at) == "number" and self.now() - lock.at < self.lockTtl
end

function Core:_migrate(record)
	local version = record.version or 0
	local data = record.data
	while version < self.schema.VERSION do
		local step = self.schema.migrations[version]
		assert(step, "migration manquante depuis la version " .. version)
		data = step(data)
		version += 1
	end
	return self.schema.reconcile(data, self.starting)
end

-- Charge le profil `key` et prend le verrou. userId : pour l'association RGPD de UpdateAsync.
-- Retour : status, profil (lecture interne) ou info.
function Core:load(key: string, userId: number?)
	-- Chargement déjà en cours pour cette clé (ex. PlayerAdded + boucle GetPlayers) : attendre son issue
	-- au lieu d'ouvrir une 2e session qui volerait le verrou de la 1re.
	local waited = 0
	while self.loading[key] and waited < self.lockWait + 60 do
		self.wait(0.2)
		waited += 0.2
	end
	-- Profil encore présent mais en cours de libération (ou verrou perdu) : attendre son déchargement, puis
	-- recharger réellement (sinon la nouvelle session travaillerait sur un profil qui va disparaître).
	waited = 0
	while self:_unloading(key) and waited < self.lockWait + 60 do
		self.wait(0.5)
		waited += 0.5
	end
	if self:_unloading(key) then
		return Core.Status.ERROR, "libération précédente non terminée"
	end
	if self.profiles[key] then
		return Core.Status.OK, self.profiles[key]
	end
	if self.loading[key] then
		return Core.Status.ERROR, "chargement concurrent bloqué"
	end
	if self.shuttingDown then
		return Core.Status.ERROR, "serveur en fermeture"
	end
	self.loading[key] = true
	local status, info = self:_load(key, userId)
	self.loading[key] = nil
	return status, info
end

function Core:_unloading(key): boolean
	local p = self.profiles[key]
	return p ~= nil and (p.releasing or p.lostLock or p.released)
end

function Core:_load(key: string, userId: number?)
	self._sessionCounter += 1
	local session = string.format("%s#%d", self.jobId, self._sessionCounter)
	local started = self.now()

	while true do
		local outcome, loaded, holder = nil, nil, nil
		local ok, err = self:_withRetry("load " .. key, function()
			outcome, loaded, holder = nil, nil, nil
			self.store:update(key, function(old)
				local record = old
				if record == nil then
					record = { version = self.schema.VERSION, data = self.schema.default(self.starting) }
					record.data.meta.createdAt = self.now()
				end
				if (record.version or 0) > self.schema.VERSION then
					outcome = Core.Status.FUTURE
					return nil
				end
				-- Verrou valide d'une autre session : refus, sauf s'il vient de CE serveur et que le profil n'y est plus
				-- chargé (libération précédente échouée) : aucune autre écriture concurrente n'est alors possible.
				local lock = record.lock
				local ownStale = type(lock) == "table" and lock.job == self.jobId and self.profiles[key] == nil
				if self:_lockValid(lock) and lock.session ~= session and not ownStale then
					outcome, holder = Core.Status.LOCKED, record.lock.job
					return nil
				end
				local data = self:_migrate(deepCopy(record))
				-- Réessai après un UpdateAsync validé mais dont la réponse s'est perdue : session déjà comptée.
				local alreadyOurs = type(lock) == "table" and lock.session == session
				if not alreadyOurs then
					data.meta.sessions += 1
				end
				data.meta.lastJoinAt = self.now()
				outcome, loaded = Core.Status.OK, data
				return {
					version = self.schema.VERSION,
					data = data,
					lock = { job = self.jobId, session = session, at = self.now() },
					savedAt = self.now(),
				}
			end, userId and { userId } or nil)
		end)
		if not ok then
			return Core.Status.ERROR, err
		end
		if outcome == Core.Status.OK then
			local profile = {
				key = key,
				userId = userId,
				session = session,
				data = deepCopy(loaded),
				dirty = false,
				rev = 0, -- incrémenté à chaque modification ; dirty = modification non encore écrite
				saving = false,
				pending = false,
				pendingRelease = false,
				released = false,
				releasing = false,
				lostLock = false,
				lastSaveAt = self.now(),
				lockAt = self.now(), -- dernier rafraîchissement RÉUSSI du verrou (écriture de chargement, sauvegarde ou heartbeat)
				touching = false,
			}
			self.profiles[key] = profile
			self:_emit("loaded", key, profile)
			return Core.Status.OK, profile
		elseif outcome == Core.Status.FUTURE then
			return Core.Status.FUTURE, nil
		elseif outcome == Core.Status.LOCKED then
			if self.now() - started >= self.lockWait then
				return Core.Status.LOCKED, holder
			end
			self.log("info", string.format("load %s : verrou détenu par %s, attente", key, tostring(holder)))
			self.wait(self.lockPoll)
		else
			return Core.Status.ERROR, "transform non exécuté"
		end
	end
end

function Core:isLoaded(key: string): boolean
	local p = self.profiles[key]
	return p ~= nil and not p.released and not p.releasing and not p.lostLock
end

-- Copie d'une section (lecture seule pour l'appelant). section = nil -> copie complète.
function Core:get(key: string, section: string?)
	local p = self.profiles[key]
	if not p or p.released then
		return nil
	end
	if section then
		return deepCopy(p.data[section])
	end
	return deepCopy(p.data)
end

function Core:_mutate(key, section, mutator)
	local p = self.profiles[key]
	if not p or p.released or p.releasing or p.lostLock then
		return false, Core.Status.NOT_LOADED
	end
	if p.data[section] == nil then
		return false, "section inconnue : " .. tostring(section)
	end
	local ok, result = pcall(mutator, p.data[section])
	if not ok then
		return false, "mutateur en erreur : " .. tostring(result)
	end
	p.dirty = true
	p.rev += 1
	self:_emit("changed", key, section)
	return true, result
end

-- Modifie une section non protégée : mutator(sectionTable) -> résultat. Retour : ok, résultat | erreur.
function Core:update(key: string, section: string, mutator)
	if PROTECTED[section] then
		return false, "section protégée : passer par Economy"
	end
	return self:_mutate(key, section, mutator)
end

-- Remet UNE SEULE FOIS la capacité d'écrire wallet/economy (appelée par Economy au démarrage).
function Core:claimWalletCapability()
	assert(self._walletCap == nil, "capacité wallet déjà remise")
	local cap = {}
	self._walletCap = cap
	return cap
end

function Core:updateProtected(cap, key: string, section: string, mutator)
	if cap == nil or cap ~= self._walletCap then
		return false, "capacité invalide"
	end
	if not PROTECTED[section] then
		return false, "section non protégée"
	end
	return self:_mutate(key, section, mutator)
end

-- Sauvegarde. opts.release : libère le verrou et décharge le profil ensuite.
-- Retour : status (ok, coalesced, lost, error, not_loaded, too_large).
function Core:save(key: string, opts)
	local release = opts and opts.release or false
	local p = self.profiles[key]
	if not p or p.released then
		return Core.Status.NOT_LOADED
	end
	if p.lostLock then
		return Core.Status.LOST
	end
	if release then
		p.releasing = true -- plus aucune modification acceptée : elle ne serait pas dans la dernière écriture
	end
	if p.saving then
		p.pending = true
		p.pendingRelease = p.pendingRelease or release
		return Core.Status.COALESCED
	end
	p.saving = true
	local status
	repeat
		p.pending = false
		release = release or p.pendingRelease
		p.pendingRelease = false
		status = self:_writeOnce(p, release)
	until not p.pending or status == Core.Status.LOST
	p.saving = false
	if status == Core.Status.OK and release then
		p.released = true
		self.profiles[key] = nil
		self:_emit("released", key)
	elseif status == Core.Status.LOST then
		self.profiles[key] = nil
		self:_emit("lost", key)
	end
	return status
end

function Core:_writeOnce(p, release)
	local snapshot = deepCopy(p.data)
	local snapshotRev = p.rev
	if self.sizeOf then
		local bytes = self.sizeOf(snapshot)
		if bytes > self.maxBytes then
			self.log("error", string.format("save %s refusée : %d octets", p.key, bytes))
			return Core.Status.TOO_LARGE
		elseif bytes > self.warnBytes then
			self.log("warn", string.format("save %s : %d octets (proche de la limite)", p.key, bytes))
		end
	end
	local lost = false
	local ok, err = self:_withRetry("save " .. p.key, function()
		lost = false
		self.store:update(p.key, function(old)
			if old == nil or type(old.lock) ~= "table" or old.lock.session ~= p.session then
				lost = true
				return nil
			end
			return {
				version = self.schema.VERSION,
				data = snapshot,
				lock = if release then nil else { job = self.jobId, session = p.session, at = self.now() },
				savedAt = self.now(),
			}
		end, p.userId and { p.userId } or nil)
	end)
	if not ok then
		return Core.Status.ERROR, err
	end
	if lost then
		p.lostLock = true
		self.log("warn", "save " .. p.key .. " : verrou perdu, écriture refusée")
		return Core.Status.LOST
	end
	p.dirty = p.rev ~= snapshotRev -- une modification faite pendant l'écriture reste à écrire
	p.lastSaveAt = self.now()
	p.lockAt = p.lastSaveAt
	return Core.Status.OK
end

-- Heartbeat : rafraîchit lock.at SANS toucher aux données (la transformation repart de l'enregistrement relu, jamais d'un
-- instantané local : aucune écriture périmée possible). Refusé si la session du verrou n'est plus la nôtre (statut "lost").
-- Retour : "ok" | "lost" | "error" | "skipped" (écriture en cours, profil libéré ou perdu : rien à faire).
function Core:heartbeat(key: string): string
	local p = self.profiles[key]
	if not p or p.released or p.lostLock then
		return "skipped"
	end
	if p.saving or p.touching or p.releasing then
		return "skipped" -- une écriture en cours rafraîchit déjà le verrou ; la libération le retire
	end
	p.touching = true
	local lost = false
	local ok, err = self:_withRetry("heartbeat " .. key, function()
		lost = false
		self.store:update(key, function(old)
			if p.releasing or p.released then
				return nil -- libération en cours : ne rien écrire, le verrou est retiré par la sauvegarde finale
			end
			if old == nil or type(old.lock) ~= "table" or old.lock.session ~= p.session then
				lost = true
				return nil
			end
			local nextRecord = table.clone(old)
			nextRecord.lock = { job = self.jobId, session = p.session, at = self.now() }
			return nextRecord
		end, p.userId and { p.userId } or nil)
	end)
	p.touching = false
	if p.releasing or p.released then
		return "skipped" -- libéré pendant le battement : pas un verrou perdu
	end
	if not ok then
		self.log("warn", "heartbeat " .. key .. " : " .. tostring(err))
		return "error"
	end
	if lost then
		p.lostLock = true
		self.log("warn", "heartbeat " .. key .. " : verrou repris par un autre serveur")
		if self.profiles[key] == p and not p.saving then
			self.profiles[key] = nil
			self:_emit("lost", key)
		end
		return "lost"
	end
	p.lockAt = self.now()
	return "ok"
end

-- Profils dont le verrou n'a pas été rafraîchi depuis heartbeatInterval secondes.
function Core:dueForHeartbeat(): { string }
	local keys = {}
	for key, p in self.profiles do
		if not p.saving and not p.touching and not p.releasing and not p.lostLock and not p.released and self.now() - p.lockAt >= self.heartbeatInterval then
			table.insert(keys, key)
		end
	end
	return keys
end

function Core:heartbeatTick(): number
	local keys = self:dueForHeartbeat()
	for _, key in keys do
		self:heartbeat(key)
	end
	return #keys
end

-- Sauvegarde automatique : profils dont la dernière écriture date de plus de autosaveInterval.
-- Le verrou est rafraîchi même sans modification (sinon il périmerait). Retour : nombre de profils traités.
function Core:dueForAutosave(): { string }
	local keys = {}
	for key, p in self.profiles do
		-- Libération en échec (store en panne, taille) : réessayée à chaque tick jusqu'au succès.
		local retryRelease = p.releasing and not p.lostLock
		if not p.saving and (retryRelease or self.now() - p.lastSaveAt >= self.autosaveInterval) then
			table.insert(keys, key)
		end
	end
	return keys
end

-- Sauvegarde d'un profil échu : libération si elle était demandée (réessai), sinon sauvegarde simple.
function Core:saveDue(key: string)
	local p = self.profiles[key]
	if not p then
		return Core.Status.NOT_LOADED
	end
	return self:save(key, { release = p.releasing })
end

function Core:autosaveTick(): number
	local keys = self:dueForAutosave()
	for _, key in keys do
		self:saveDue(key)
	end
	return #keys
end

-- Vrai tant qu'un chargement ou une écriture est en cours (attente de BindToClose).
function Core:busy(): boolean
	return next(self.profiles) ~= nil or next(self.loading) ~= nil
end

-- Libère tous les profils (fermeture du serveur) et refuse les nouveaux chargements. Retour : { [key] = status }.
function Core:releaseAll()
	self.shuttingDown = true
	local results = {}
	local keys = {}
	for key in self.profiles do
		table.insert(keys, key)
	end
	for _, key in keys do
		results[key] = self:save(key, { release = true })
	end
	return results
end

return Core
