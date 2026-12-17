-- LiveBoardStore : classement partagé de la course hebdomadaire (OrderedDataStore), logique pure, dépendances injectées.
-- Garanties :
--   * jamais bloquant pour le gameplay : submit() ne cède pas la main, rows() renvoie tout de suite (cache + mémoire locale) ;
--   * repli propre si le DataStore est indisponible : le classement du serveur reste affiché, les écritures attendent en file
--     bornée (maxPending, dernier meilleur temps par joueur et par tableau), réessayées avec attente croissante puis abandonnées
--     (maxTries) ; aucune boucle sans yield ni sans fin ;
--   * budget de requêtes : au plus perPass écritures par passe, un seul rafraîchissement en vol par tableau et maxReadsInFlight
--     au total, lecture mise en cache cacheSeconds, attente croissante (15 s à 120 s) après un échec de lecture ;
--   * mémoire bornée : maxBoards tableaux locaux conservés (les semaines passées disparaissent).
-- adapter :
--   adapter.write(board: string, userId: number, ms: number) -> boolean   (garde le meilleur temps ; false = budget épuisé ou échec)
--   adapter.read(board: string, count: number) -> { { userId: number, ms: number } }?   (nil = échec ou budget épuisé)
-- clock() : secondes monotones ; spawn(fn) : exécute fn dans un thread à part ; wait(s) : cède la main s secondes.
-- insert : LiveCore.boardInsert (fusion du meilleur temps par joueur, tri, troncature).

local Store = {}
Store.__index = Store

local DEFAULTS = {
	cacheSeconds = 60,
	maxPending = 100,
	maxTries = 6,
	perPass = 5,
	passSeconds = 1,
	maxBoards = 6,
	maxReadsInFlight = 2,
	firstLoadWaitSeconds = 3,
	readBackoffFirst = 15,
	readBackoffMax = 120,
	writeBackoffMax = 60,
}

function Store.new(opts)
	assert(opts.adapter and opts.clock and opts.spawn and opts.wait and opts.insert and opts.boardSize, "adapter, clock, spawn, wait, insert, boardSize requis")
	local self = setmetatable({}, Store)
	for k, v in DEFAULTS do
		self[k] = if opts[k] ~= nil then opts[k] else v
	end
	self.adapter = opts.adapter
	self.clock = opts.clock
	self.spawn = opts.spawn
	self.wait = opts.wait
	self.insert = opts.insert
	self.boardSize = opts.boardSize
	self.memory = {} -- [board] = liste triée locale (soumissions de CE serveur)
	self.order = {} -- noms de tableaux dans l'ordre d'apparition (purge)
	self.known = {} -- ensemble des noms de `order`
	self.remote = {} -- [board] = { at, list }
	self.pending = {} -- ["board|userId"] = { board, userId, ms, tries, nextAt }
	self.pendingCount = 0
	self.pendingOrder = {} -- clés dans l'ordre d'arrivée (éviction de la plus ancienne)
	self.inflight = {} -- [board] = true pendant une lecture
	self.readsInFlight = 0
	self.fails = {} -- [board] = nombre d'échecs de lecture consécutifs
	self.backoffUntil = {} -- [board] = instant avant lequel on ne relit pas
	self.draining = false
	self.closing = false
	self.stats = { submitted = 0, written = 0, writeFailures = 0, dropped = 0, reads = 0, readFailures = 0 }
	return self
end

local function touchBoard(self, board: string)
	if self.known[board] then
		return
	end
	self.known[board] = true
	table.insert(self.order, board)
	while #self.order > self.maxBoards do
		local old = table.remove(self.order, 1)
		self.known[old] = nil
		self.memory[old] = nil
		self.remote[old] = nil
		self.fails[old] = nil
		self.backoffUntil[old] = nil
	end
end

local function dropOldestPending(self)
	while self.pendingCount > self.maxPending and #self.pendingOrder > 0 do
		local key = table.remove(self.pendingOrder, 1)
		if self.pending[key] then
			self.pending[key] = nil
			self.pendingCount -= 1
			self.stats.dropped += 1
		end
	end
end

-- Une passe d'écriture : au plus perPass écritures dues, chacune isolée (pcall). Retour : nombre d'écritures tentées.
function Store:drainOnce(): number
	local now = self.clock()
	local attempted = 0
	local keys = table.clone(self.pendingOrder)
	for _, key in keys do
		if attempted >= self.perPass then
			break
		end
		local item = self.pending[key]
		if item and item.nextAt <= now then
			attempted += 1
			local ok, res = pcall(self.adapter.write, item.board, item.userId, item.ms)
			if self.pending[key] ~= item then
				-- remplacé pendant l'écriture (meilleur temps plus récent) : l'entrée remplaçante reste due
				continue
			end
			if ok and res == "budget" then
				item.nextAt = self.clock() + 5 -- API non appelée : ni essai consommé ni abandon
			elseif ok and res == true then
				self.pending[key] = nil
				self.pendingCount -= 1
				table.remove(self.pendingOrder, table.find(self.pendingOrder, key) :: number)
				self.stats.written += 1
				self.remote[item.board] = nil -- le prochain affichage relit le classement
			else
				item.tries += 1
				self.stats.writeFailures += 1
				if item.tries >= self.maxTries then
					self.pending[key] = nil
					self.pendingCount -= 1
					table.remove(self.pendingOrder, table.find(self.pendingOrder, key) :: number)
					self.stats.dropped += 1
				else
					item.nextAt = self.clock() + math.min(self.writeBackoffMax, 2 ^ item.tries * 2)
				end
			end
		end
	end
	return attempted
end

function Store:_kick()
	if self.draining or self.closing then
		return
	end
	self.draining = true
	self.spawn(function()
		-- s'arrête quand la file est vide (ou à la fermeture) : aucune boucle permanente, chaque tour cède la main
		while self.pendingCount > 0 and not self.closing do
			self:drainOnce()
			self.wait(self.passSeconds)
		end
		self.draining = false
	end)
end

-- Soumet un temps (secondes) : mémoire locale tout de suite, écriture partagée en file. Ne cède jamais la main.
function Store:submit(board: string, userId: number, seconds: number)
	if type(userId) ~= "number" or type(seconds) ~= "number" or seconds ~= seconds or seconds <= 0 then
		return
	end
	self.stats.submitted += 1
	touchBoard(self, board)
	self.memory[board] = self.insert(self.memory[board] or {}, userId, seconds, self.boardSize * 5)
	local ms = math.floor(seconds * 1000 + 0.5)
	local key = board .. "|" .. userId
	local item = self.pending[key]
	if item then
		if ms < item.ms then
			-- meilleur temps : nouvelle entrée due tout de suite (l'ancienne tentative en vol est ignorée)
			self.pending[key] = { board = board, userId = userId, ms = ms, tries = 0, nextAt = 0 }
		end
	else
		self.pending[key] = { board = board, userId = userId, ms = ms, tries = 0, nextAt = 0 }
		self.pendingCount += 1
		table.insert(self.pendingOrder, key)
		dropOldestPending(self)
	end
	self:_kick()
end

function Store:_refresh(board: string)
	self.stats.reads += 1
	local ok, rows = pcall(self.adapter.read, board, self.boardSize * 5)
	self.inflight[board] = nil
	self.readsInFlight -= 1
	if ok and type(rows) == "table" then
		local list = {}
		for _, row in rows do
			if type(row) == "table" and type(row.userId) == "number" and type(row.ms) == "number" and row.ms > 0 then
				list = self.insert(list, row.userId, row.ms / 1000, self.boardSize * 5)
			end
		end
		self.remote[board] = { at = self.clock(), list = list }
		self.fails[board] = nil
		self.backoffUntil[board] = nil
	else
		self.stats.readFailures += 1
		local n = (self.fails[board] or 0) + 1
		self.fails[board] = n
		self.backoffUntil[board] = self.clock() + math.min(self.readBackoffMax, self.readBackoffFirst * 2 ^ (n - 1))
	end
end

-- Classement du tableau (liste triée { userId, seconds }), jamais bloquant au-delà de firstLoadWaitSeconds la toute première fois.
function Store:rows(board: string): { any }
	touchBoard(self, board) -- les tableaux seulement lus sont purgés comme les autres (maxBoards)
	local now = self.clock()
	local cached = self.remote[board]
	local stale = cached == nil or now - cached.at >= self.cacheSeconds
	if stale and not self.inflight[board] and now >= (self.backoffUntil[board] or 0) and self.readsInFlight < self.maxReadsInFlight and not self.closing then
		self.inflight[board] = true
		self.readsInFlight += 1
		self.spawn(function()
			self:_refresh(board)
		end)
	end
	if cached == nil and self.inflight[board] then
		-- 1re lecture de ce tableau : courte attente pour afficher le classement partagé plutôt qu'un classement local vide
		local waited = 0
		while self.inflight[board] and waited < self.firstLoadWaitSeconds do
			self.wait(0.25)
			waited += 0.25
		end
	end
	cached = cached or self.remote[board] -- lecture terminée entre-temps (y compris spawn synchrone)
	local list = if cached then table.clone(cached.list) else {}
	for _, e in self.memory[board] or {} do
		list = self.insert(list, e.userId, e.seconds, self.boardSize * 5)
	end
	while #list > self.boardSize do
		table.remove(list)
	end
	return list
end

-- Classement CONFIRMÉ par une lecture réelle du magasin partagé : (liste, true) seulement si une lecture a réussi il y a moins de
-- 2 x cacheSeconds. Sans lecture réussie (magasin en panne, budget épuisé, repli local), (liste locale, false) : l'appelant ne doit
-- rien décider d'irréversible (récompense de rang) sur une liste non confirmée.
function Store:confirmedRows(board: string): ({ any }, boolean)
	local list = self:rows(board)
	local cached = self.remote[board]
	local confirmed = cached ~= nil and self.clock() - cached.at < self.cacheSeconds * 2
	return list, confirmed
end

-- Fermeture du serveur : vide la file pendant au plus `seconds` (horloge injectée). Retour : écritures encore en attente.
function Store:flush(seconds: number): number
	local deadline = self.clock() + seconds
	while self.pendingCount > 0 and self.clock() < deadline do
		for _, item in self.pending do
			item.nextAt = 0 -- à la fermeture, plus d'attente de reprise
		end
		self:drainOnce()
		if self.pendingCount > 0 then
			self.wait(self.passSeconds)
		end
	end
	return self.pendingCount
end

function Store:close()
	self.closing = true
end

return Store
