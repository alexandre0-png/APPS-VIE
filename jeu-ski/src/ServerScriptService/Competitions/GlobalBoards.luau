-- GlobalBoards : classements globaux (tous serveurs) des courses et des batailles. Logique pure ; le stockage est injecté.
-- adapter (OrderedDataStore côté Roblox, faux en tests) :
--   adapter.update(board: string, key: string, fn: (old: number?) -> number?) -> boolean   (atomique ; fn nil = pas d'écriture)
--   adapter.top(board: string, ascending: boolean, count: number) -> { { key: string, value: number } }? (nil = échec)
-- Les temps sont stockés en millisecondes entières (OrderedDataStore n'accepte que des entiers). Le meilleur temps seul est
-- conservé. Périodes : "day", "week" (UTC, lundi), "all". Une lecture est mise en cache `cacheSeconds` (budget DataStore).
-- Records : le serveur ne soumet que des temps validés par RaceCore ; aucun appelant client.
-- Production (opts.async) : les écritures ne bloquent jamais l'appelant (fin de course, de bataille, de concours) : elles passent par
-- une file bornée (maxQueue, plus ancienne évincée), vidée par un thread à budget limité (perPass écritures par seconde), chaque échec
-- réessayé avec attente croissante puis abandonné (maxTries). Lectures : une seule lecture en vol par tableau, attente croissante après
-- un échec (10 s à 120 s) pendant laquelle le dernier classement connu est servi ; DataStore indisponible = classement vide, jamais d'erreur.

local Boards = {}
Boards.__index = Boards

local PERIODS = { day = true, week = true, all = true }
local DAY = 86400

function Boards.periodIndex(period: string, now: number): number
	if period == "day" then
		return math.floor(now / DAY)
	elseif period == "week" then
		return math.floor((math.floor(now / DAY) + 3) / 7)
	end
	return 0
end

-- Nom de tableau : valeurs nettoyées (lettres, chiffres, _ et -) pour rester sous la limite de nom d'un DataStore.
local function clean(s: string): string
	return (string.gsub(s, "[^%w_%-]", "_"))
end

function Boards.boardName(kind: string, trackOrMode: string, mode: string?, period: string, now: number): string
	local name = kind .. ":" .. clean(trackOrMode) .. (if mode then (":" .. clean(mode)) else "") .. ":" .. period .. ":" .. Boards.periodIndex(period, now)
	return string.sub(name, 1, 50)
end

function Boards.new(opts)
	return setmetatable({
		adapter = opts.adapter,
		retries = opts.retries or 3,
		wait = opts.wait or function() end,
		cacheSeconds = opts.cacheSeconds or 30,
		maxTime = opts.maxTime or 3600,
		maxScore = opts.maxScore or 100000,
		cache = {},
		stats = { writes = 0, failures = 0, reads = 0, cacheHits = 0, queued = 0, dropped = 0, readFailures = 0 },
		async = opts.async == true,
		spawn = opts.spawn or function(f)
			coroutine.wrap(f)()
		end,
		clock = opts.clock or os.clock,
		maxQueue = opts.maxQueue or 200,
		maxTries = opts.maxTries or 6,
		perPass = opts.perPass or 5,
		queue = {},
		draining = false,
		inflight = {}, -- [board] = true pendant une lecture
		readFails = {}, -- [board] = échecs de lecture consécutifs
		readBackoff = {}, -- [board] = instant avant lequel on ne relit pas
	}, Boards)
end

-- Écriture asynchrone : mise en file bornée, jamais d'attente pour l'appelant.
local function enqueue(self, board: string, key: string, fn, once: boolean?)
	table.insert(self.queue, { board = board, key = key, fn = fn, tries = 0, nextAt = 0, once = once == true, busy = false })
	self.stats.queued += 1
	while #self.queue > self.maxQueue do
		table.remove(self.queue, 1)
		self.stats.dropped += 1
	end
	if not self.draining then
		self.draining = true
		self.spawn(function()
			-- s'arrête quand la file est vide ; chaque tour cède la main (aucune boucle sans yield)
			while #self.queue > 0 do
				self:drainOnce()
				self.wait(1)
			end
			self.draining = false
		end)
	end
	return true
end

-- Une passe : au plus perPass écritures dues (budget). Retour : nombre tentées.
function Boards:drainOnce(): number
	local now = self.clock()
	local attempted = 0
	local i = 1
	while i <= #self.queue and attempted < self.perPass do
		local item = self.queue[i]
		if item.nextAt > now or item.busy then
			i += 1
			continue
		end
		attempted += 1
		item.busy = true -- en vol : ni vidage concurrent (flush) ni double passe sur la même écriture
		local ok, res = pcall(self.adapter.update, item.board, item.key, item.fn)
		item.busy = false
		local idx = table.find(self.queue, item) -- l'élément a pu être évincé pendant l'écriture : retrait par identité
		if ok and res == true then
			if idx then
				table.remove(self.queue, idx)
			end
			self.stats.writes += 1
			self.cache[item.board] = nil
		elseif ok and res == "budget" then
			-- budget DataStore épuisé : le DataStore n'a pas été appelé, ni essai consommé ni abandon
			item.nextAt = self.clock() + 5
			i += 1
		elseif item.once then
			-- incrément non idempotent (victoire de bataille) : une erreur peut survenir APRÈS l'application côté serveur ;
			-- rejouer compterait deux fois, donc au plus une fois
			if idx then
				table.remove(self.queue, idx)
			end
			self.stats.failures += 1
		else
			item.tries += 1
			if item.tries >= self.maxTries then
				if idx then
					table.remove(self.queue, idx)
				end
				self.stats.failures += 1
				self.stats.dropped += 1
			else
				item.nextAt = self.clock() + math.min(60, 2 ^ item.tries * 2)
				i += 1
			end
		end
		if idx == nil then
			i = math.max(1, i) -- file modifiée pendant l'écriture : on repart du même indice
		end
	end
	return attempted
end

-- Fermeture du serveur : vide la file pendant au plus `seconds`. Retour : écritures restantes.
function Boards:flush(seconds: number): number
	local deadline = self.clock() + seconds
	while #self.queue > 0 and self.clock() < deadline do
		for _, item in self.queue do
			item.nextAt = 0
		end
		self:drainOnce()
		if #self.queue > 0 then
			self.wait(1)
		end
	end
	return #self.queue
end

local function writeWithRetry(self, board: string, key: string, fn, once: boolean?)
	if self.async then
		return enqueue(self, board, key, fn, once)
	end
	for attempt = 1, self.retries do
		local ok, res = pcall(self.adapter.update, board, key, fn)
		if ok and res then
			self.stats.writes += 1
			return true
		end
		self.wait(2 ^ (attempt - 1))
	end
	self.stats.failures += 1
	return false
end

-- Soumet un temps de course validé. `periods` (facultatif) : { day?, week?, all? } = seulement les périodes où le joueur vient
-- d'améliorer son propre record (évite 3 écritures par arrivée sans record, budget DataStore) ; nil = les trois.
-- Retour : nombre de tableaux mis à jour (0 si temps/entrée invalide).
function Boards:submitRaceTime(trackId: any, mode: any, playerKey: any, seconds: any, now: number, periods: any?): number
	if type(trackId) ~= "string" or type(mode) ~= "string" or type(playerKey) ~= "string" or playerKey == "" then
		return 0
	end
	if type(seconds) ~= "number" or seconds ~= seconds or seconds <= 0 or seconds >= self.maxTime then
		return 0
	end
	local ms = math.floor(seconds * 1000 + 0.5)
	local done = 0
	for period in PERIODS do
		if type(periods) == "table" and periods[period] ~= true then
			continue
		end
		local board = Boards.boardName("race", trackId, mode, period, now)
		local ok = writeWithRetry(self, board, playerKey, function(old)
			if old == nil or ms < old then
				return ms
			end
			return nil
		end)
		if ok then
			done += 1
			self.cache[board] = nil
		end
	end
	return done
end

-- Score de freestyle d'un concours (meilleur score seul, jour/semaine/global). Retour : tableaux mis à jour.
function Boards:submitScore(zoneId: any, playerKey: any, score: any, now: number): number
	if type(zoneId) ~= "string" or type(playerKey) ~= "string" or playerKey == "" then
		return 0
	end
	if type(score) ~= "number" or score ~= score or score <= 0 or score > self.maxScore then
		return 0
	end
	local value = math.floor(score)
	local done = 0
	for period in PERIODS do
		local board = Boards.boardName("freestyle", zoneId, nil, period, now)
		local ok = writeWithRetry(self, board, playerKey, function(old)
			if old == nil or value > old then
				return value
			end
			return nil
		end)
		if ok then
			done += 1
			self.cache[board] = nil
		end
	end
	return done
end

-- Victoire de bataille (compteur croissant par période).
function Boards:addBattleWin(mode: any, playerKey: any, now: number): number
	if type(mode) ~= "string" or type(playerKey) ~= "string" or playerKey == "" then
		return 0
	end
	local done = 0
	for period in PERIODS do
		local board = Boards.boardName("battle", mode, nil, period, now)
		local ok = writeWithRetry(self, board, playerKey, function(old)
			return (old or 0) + 1
		end, true)
		if ok then
			done += 1
			self.cache[board] = nil
		end
	end
	return done
end

-- Purge du cache de lecture : entrées périmées (périodes passées comprises) et plafond dur (aucune croissance sans borne).
local CACHE_MAX = 128
local function purge(self, now: number)
	local ttl = math.max(600, self.cacheSeconds * 20)
	local n = 0
	for board, c in self.cache do
		if now - c.at > ttl then
			self.cache[board] = nil
		else
			n += 1
		end
	end
	if n > CACHE_MAX then
		self.cache = {}
	end
	for board, until_ in self.readBackoff do
		if now > until_ + ttl then
			self.readBackoff[board] = nil
			self.readFails[board] = nil
		end
	end
end

local function read(self, board: string, ascending: boolean, count: number, now: number, convert)
	local c = self.cache[board]
	if c and now - c.at < self.cacheSeconds then
		self.stats.cacheHits += 1
		return c.list
	end
	-- attente croissante après un échec : on sert le dernier classement connu sans solliciter le DataStore
	if now < (self.readBackoff[board] or 0) then
		return c and c.list or nil
	end
	-- une seule lecture en vol par tableau : les demandes simultanées attendent (borné) et lisent le cache
	if self.inflight[board] then
		local waited = 0
		while self.inflight[board] and waited < 5 do
			self.wait(0.2)
			waited += 0.2
		end
		local fresh = self.cache[board]
		return if fresh then fresh.list else (c and c.list or nil)
	end
	self.inflight[board] = true
	self.stats.reads += 1
	purge(self, now)
	local ok, rows = pcall(self.adapter.top, board, ascending, count)
	self.inflight[board] = nil
	if not ok or type(rows) ~= "table" then
		self.stats.readFailures += 1
		local n = (self.readFails[board] or 0) + 1
		self.readFails[board] = n
		if self.async then -- hors tests : la mesure de temps est l'horloge du serveur
			self.readBackoff[board] = now + math.min(120, 10 * 2 ^ (n - 1))
		end
		return c and c.list or nil -- échec : dernier résultat connu, sinon nil
	end
	self.readFails[board] = nil
	self.readBackoff[board] = nil
	local list = {}
	for i, row in rows do
		list[i] = { rank = i, key = row.key, value = convert(row.value) }
	end
	self.cache[board] = { at = now, list = list }
	return list
end

function Boards:topRace(trackId: string, mode: string, period: string, now: number, count: number?)
	if not PERIODS[period] or type(trackId) ~= "string" or type(mode) ~= "string" then
		return nil
	end
	local n = math.clamp(count or 20, 1, 100)
	return read(self, Boards.boardName("race", trackId, mode, period, now), true, n, now, function(ms)
		return ms / 1000
	end)
end

function Boards:topFreestyle(zoneId: string, period: string, now: number, count: number?)
	if not PERIODS[period] or type(zoneId) ~= "string" then
		return nil
	end
	local n = math.clamp(count or 20, 1, 100)
	return read(self, Boards.boardName("freestyle", zoneId, nil, period, now), false, n, now, function(v)
		return v
	end)
end

function Boards:topBattle(mode: string, period: string, now: number, count: number?)
	if not PERIODS[period] or type(mode) ~= "string" then
		return nil
	end
	local n = math.clamp(count or 20, 1, 100)
	return read(self, Boards.boardName("battle", mode, nil, period, now), false, n, now, function(v)
		return v
	end)
end

return Boards
