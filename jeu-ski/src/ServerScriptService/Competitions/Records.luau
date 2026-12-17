-- Records : records personnel / jour / semaine par (piste, mode), et classements en mémoire. Logique pure.
-- Persistance : la table `book` est stockée par le service dans PlayerData section "stats" (clé `records`) via
-- PlayerData.update ; les classements jour/semaine globaux (tous serveurs) relèvent du service Leaderboards.
-- Jours et semaines en UTC : jour = floor(t / 86400) ; semaine = floor((jour + 3) / 7) (semaine du lundi au dimanche).

local Records = {}

local DAY = 86400

function Records.dayIndex(now: number): number
	return math.floor(now / DAY)
end

function Records.weekIndex(now: number): number
	return math.floor((math.floor(now / DAY) + 3) / 7)
end

function Records.key(trackId: string, mode: string): string
	return trackId .. ":" .. mode
end

local function validTime(t: any, maxTime: number?): boolean
	return type(t) == "number" and t == t and t > 0 and t < (maxTime or 86400)
end

-- Temps intermédiaires acceptés pour référence : liste croissante de nombres finis, ≤ MAX_SPLITS, tous ≤ temps final.
local MAX_SPLITS = 32
function Records.cleanSplits(splits: any, finalTime: number): { number }?
	if type(splits) ~= "table" or #splits == 0 or #splits > MAX_SPLITS then
		return nil
	end
	local out, prev = {}, 0
	for i = 1, #splits do
		local v = splits[i]
		if not validTime(v, finalTime + 1e-6) or v < prev then
			return nil
		end
		out[i] = v
		prev = v
	end
	return out
end

-- Temps intermédiaires de référence (meilleur temps personnel), nil si aucun.
function Records.referenceSplits(book, trackId: string, mode: string): { number }?
	local e = type(book) == "table" and book[Records.key(trackId, mode)]
	return if e and type(e.splits) == "table" then e.splits else nil
end

-- Carnet d'un joueur : { [clé] = { best, bestAt, day = { idx, best }, week = { idx, best } } }.
-- submit ne modifie `book` que si le temps est valide. Retour :
--   { accepted, isPersonalBest, isDayBest, isWeekBest, previousBest, entry }
function Records.submit(book, trackId: string, mode: string, time: number, now: number, maxTime: number?, splits: any?)
	if type(book) ~= "table" or not validTime(time, maxTime) then
		return { accepted = false }
	end
	local k = Records.key(trackId, mode)
	local e = book[k]
	if not e then
		e = {}
		book[k] = e
	end
	local result = { accepted = true, previousBest = e.best }
	local dIdx, wIdx = Records.dayIndex(now), Records.weekIndex(now)
	if not e.day or e.day.idx ~= dIdx then
		e.day = { idx = dIdx }
	end
	if not e.week or e.week.idx ~= wIdx then
		e.week = { idx = wIdx }
	end
	if not e.best or time < e.best then
		e.best = time
		e.bestAt = now
		e.splits = Records.cleanSplits(splits, time) -- temps intermédiaires du meilleur temps (comparaison en course)
		result.isPersonalBest = true
	end
	if not e.day.best or time < e.day.best then
		e.day.best = time
		result.isDayBest = true
	end
	if not e.week.best or time < e.week.best then
		e.week.best = time
		result.isWeekBest = true
	end
	result.entry = e
	return result
end

-- Record personnel de SCORE (freestyle, plus haut = mieux) par parc : book["fs:<zone>"] = { best, bestAt }.
-- Retour : { accepted, isPersonalBest, previousBest }.
function Records.submitScore(book, zoneId: string, score: number, now: number, maxScore: number?)
	if type(book) ~= "table" or type(score) ~= "number" or score ~= score or score <= 0 or score > (maxScore or 1e7) then
		return { accepted = false }
	end
	local k = "fs:" .. string.sub(tostring(zoneId), 1, 48)
	local e = book[k]
	if not e then
		e = {}
		book[k] = e
	end
	local result = { accepted = true, previousBest = e.best }
	if not e.best or score > e.best then
		e.best = score
		e.bestAt = now
		result.isPersonalBest = true
	end
	return result
end

-- Meilleur temps courant du jour / de la semaine (nil si la période a changé).
function Records.currentBest(book, trackId: string, mode: string, now: number)
	local e = type(book) == "table" and book[Records.key(trackId, mode)]
	if not e then
		return nil
	end
	local day = if e.day and e.day.idx == Records.dayIndex(now) then e.day.best else nil
	local week = if e.week and e.week.idx == Records.weekIndex(now) then e.week.best else nil
	return { best = e.best, day = day, week = week }
end

----------------------------------------------------------------------------------------------------
-- Classement en mémoire (un par piste × mode × période)
----------------------------------------------------------------------------------------------------

local Board = {}
Board.__index = Board

function Records.newBoard(size: number)
	return setmetatable({ size = size, entries = {}, byKey = {} }, Board)
end

-- Insère/améliore l'entrée d'un joueur. Retour : rang (1..size) ou nil si hors classement.
function Board:submit(playerKey: string, time: number, name: string?)
	local cur = self.byKey[playerKey]
	if cur and cur.time <= time then
		return self:rankOf(playerKey)
	end
	if cur then
		cur.time = time
		cur.name = name or cur.name
	else
		cur = { key = playerKey, time = time, name = name }
		self.byKey[playerKey] = cur
		table.insert(self.entries, cur)
	end
	table.sort(self.entries, function(a, b)
		if a.time ~= b.time then
			return a.time < b.time
		end
		return a.key < b.key
	end)
	while #self.entries > self.size do
		local removed = table.remove(self.entries)
		self.byKey[removed.key] = nil
	end
	return self:rankOf(playerKey)
end

function Board:rankOf(playerKey: string): number?
	for i, e in self.entries do
		if e.key == playerKey then
			return i
		end
	end
	return nil
end

function Board:top(n: number)
	local out = {}
	for i = 1, math.min(n, #self.entries) do
		local e = self.entries[i]
		out[i] = { rank = i, key = e.key, time = e.time, name = e.name }
	end
	return out
end

-- Registre de classements : getBoard(trackId, mode, "day"|"week", index) crée à la demande et purge les périodes passées.
function Records.newRegistry(size: number)
	local reg = { size = size, boards = {} }
	function reg.getBoard(trackId: string, mode: string, period: string, idx: number)
		local k = trackId .. ":" .. mode .. ":" .. period
		local slot = reg.boards[k]
		if not slot or slot.idx ~= idx then
			slot = { idx = idx, board = Records.newBoard(size) }
			reg.boards[k] = slot
		end
		return slot.board
	end
	function reg.submit(trackId: string, mode: string, playerKey: string, time: number, now: number, name: string?)
		local d = reg.getBoard(trackId, mode, "day", Records.dayIndex(now)):submit(playerKey, time, name)
		local w = reg.getBoard(trackId, mode, "week", Records.weekIndex(now)):submit(playerKey, time, name)
		return { dayRank = d, weekRank = w }
	end
	return reg
end

return Records
