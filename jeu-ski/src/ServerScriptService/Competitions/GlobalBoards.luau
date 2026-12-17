-- GlobalBoards : classements globaux (tous serveurs) des courses et des batailles. Logique pure ; le stockage est injecté.
-- adapter (OrderedDataStore côté Roblox, faux en tests) :
--   adapter.update(board: string, key: string, fn: (old: number?) -> number?) -> boolean   (atomique ; fn nil = pas d'écriture)
--   adapter.top(board: string, ascending: boolean, count: number) -> { { key: string, value: number } }? (nil = échec)
-- Les temps sont stockés en millisecondes entières (OrderedDataStore n'accepte que des entiers). Le meilleur temps seul est
-- conservé. Périodes : "day", "week" (UTC, lundi), "all". Une lecture est mise en cache `cacheSeconds` (budget DataStore).
-- Records : le serveur ne soumet que des temps validés par RaceCore ; aucun appelant client.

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
		stats = { writes = 0, failures = 0, reads = 0, cacheHits = 0 },
	}, Boards)
end

local function writeWithRetry(self, board: string, key: string, fn)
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
		end)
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
end

local function read(self, board: string, ascending: boolean, count: number, now: number, convert)
	local c = self.cache[board]
	if c and now - c.at < self.cacheSeconds then
		self.stats.cacheHits += 1
		return c.list
	end
	self.stats.reads += 1
	purge(self, now)
	local ok, rows = pcall(self.adapter.top, board, ascending, count)
	if not ok or type(rows) ~= "table" then
		return c and c.list or nil -- échec : dernier résultat connu, sinon nil
	end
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
