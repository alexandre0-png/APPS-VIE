-- Live (service serveur) : week-end double XP, défi quotidien de piste, course communautaire hebdomadaire avec classement.
-- Logique dans LiveCore (pure, testée sous Lune). Alimenté par Missions.report (événements serveur) ; le client ne peut que lire
-- (RequestLive) et réclamer (ClaimLive, une fois par jour / semaine, txId idempotent). NON testé en Studio : classement partagé
-- via OrderedDataStore (repli en mémoire du serveur si indisponible).
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Config
local Names = require(ReplicatedStorage.Remotes.Definitions).Names
local LiveEvents = require(Config.LiveEvents)
local Economy = require(Config.Economy)
local Tracks = require(Config.Tracks) :: any

local LiveCore = require(script.LiveCore)

local Live = {}

local deps: any = {}
local pool = LiveCore.trackPool(Tracks.list(false), LiveEvents.ExcludedDifficulties)

local BOARD_CACHE_SECONDS = 60
local boardCache: { key: string, at: number, rows: { any } }? = nil
local memoryBoard: { [string]: { any } } = {} -- repli : classement du serveur seul
local nameCache: { [number]: string } = {}

local function nowUtc(): number
	return os.time()
end

local function current(now: number)
	return LiveCore.dailyChallenge(pool, now), LiveCore.weeklyRace(pool, now)
end

-- Multiplicateur combiné pour Progression : passes (fn) + week-end double XP, borné par Economy.MaxMultiplier.
-- Même signature que GamePasses.multiplier (appel Progression : multiplier(player, currency, activity)).
function Live.wrapMultiplier(passMultiplier)
	return function(player: Player, currency: string, activity: string)
		local pass = if passMultiplier then passMultiplier(player, currency, activity) else 1
		local weekend = LiveCore.xpWeekend(LiveEvents.XpWeekend, nowUtc())
		return LiveCore.combine(currency, pass, weekend, Economy.MaxMultiplier)
	end
end

----------------------------------------------------------------------------------------------------
-- Classement partagé (OrderedDataStore, valeur = millisecondes, ordre croissant)
----------------------------------------------------------------------------------------------------
local function boardKey(weekly: any): string
	return string.format("W%d_%s", weekly.week, weekly.trackId)
end

-- Un magasin ordonné par semaine ET par piste (nom <= 50 caractères) : le palmarès relu ne contient que cette course.
local function store(weekly: any)
	local name = string.sub(string.format("LiveWR1_%d_%s", weekly.week, weekly.trackId), 1, 50)
	local ok, ds = pcall(function()
		return DataStoreService:GetOrderedDataStore(name)
	end)
	return ok and ds or nil
end

local function submit(userId: number, weekly: any, seconds: number)
	local key = boardKey(weekly)
	memoryBoard[key] = LiveCore.boardInsert(memoryBoard[key] or {}, userId, seconds, LiveEvents.WeeklyRace.boardSize * 5)
	task.spawn(function()
		local ds = store(weekly)
		if not ds then
			return
		end
		local ms = math.floor(seconds * 1000 + 0.5)
		local ok, err = pcall(function()
			ds:UpdateAsync(tostring(userId), function(old)
				if type(old) == "number" and old <= ms then
					return old
				end
				return ms
			end)
		end)
		if not ok then
			warn("[Live] classement : écriture refusée : " .. tostring(err))
		end
	end)
	boardCache = nil
end

local function nameOf(userId: number): string
	local cached = nameCache[userId]
	if cached then
		return cached
	end
	local player = Players:GetPlayerByUserId(userId)
	local name = player and player.Name
	if not name then
		local ok, result = pcall(function()
			return Players:GetNameFromUserIdAsync(userId)
		end)
		name = ok and result or "?"
	end
	nameCache[userId] = string.sub(name, 1, 32)
	return nameCache[userId]
end

local function readBoard(weekly: any): { any }
	local key = boardKey(weekly)
	local now = os.clock()
	if boardCache and boardCache.key == key and now - boardCache.at < BOARD_CACHE_SECONDS then
		return boardCache.rows
	end
	local rows = {}
	local mem = memoryBoard[key] or {}
	local ds = store(weekly)
	if ds then
		-- Palmarès trié par temps croissant ; clé = identifiant du joueur.
		local ok, pages = pcall(function()
			return ds:GetSortedAsync(true, 100)
		end)
		if ok and pages then
			local okPage, page = pcall(function()
				return pages:GetCurrentPage()
			end)
			if okPage then
				local list = {}
				for _, entry in page do
					if type(entry.key) == "string" and type(entry.value) == "number" then
						local uid = tonumber(entry.key)
						if uid then
							list = LiveCore.boardInsert(list, uid, entry.value / 1000, LiveEvents.WeeklyRace.boardSize * 5)
						end
					end
				end
				mem = list
			end
		end
	end
	for i = 1, math.min(#mem, LiveEvents.WeeklyRace.boardSize) do
		table.insert(rows, { rank = i, userId = mem[i].userId, name = nameOf(mem[i].userId), seconds = mem[i].seconds })
	end
	boardCache = { key = key, at = now, rows = rows }
	return rows
end

----------------------------------------------------------------------------------------------------
-- État joueur et vues
----------------------------------------------------------------------------------------------------
local function stateOf(section)
	section.live = LiveCore.normalize(section.live or {})
	return section.live
end

function Live.view(player: Player)
	local now = nowUtc()
	local daily, weekly = current(now)
	local section = deps.playerData.get(player, "progression") or {}
	local state = LiveCore.normalize(section.live and table.clone(section.live) or {})
	LiveCore.sync(state, daily, weekly)
	local weekend = LiveCore.xpWeekend(LiveEvents.XpWeekend, now)
	local view: any = {
		now = now,
		xpWeekend = weekend and { active = weekend.active, startAt = weekend.startAt, endAt = weekend.endAt, multiplier = weekend.multiplier, nameKey = weekend.nameKey },
	}
	if daily and LiveEvents.DailyChallenge.enabled then
		view.daily = {
			nameKey = LiveEvents.DailyChallenge.nameKey,
			trackId = daily.trackId,
			endsAt = daily.endsAt,
			done = state.daily.done,
			claimed = state.daily.claimed,
			reward = table.clone(Economy.LiveRewards.dailyChallenge),
		}
	end
	if weekly and LiveEvents.WeeklyRace.enabled then
		local board = readBoard(weekly)
		local rank
		for _, row in board do
			if row.userId == player.UserId then
				rank = row.rank
			end
		end
		view.weekly = {
			nameKey = LiveEvents.WeeklyRace.nameKey,
			trackId = weekly.trackId,
			week = weekly.week,
			startsAt = weekly.startsAt,
			endsAt = weekly.endsAt,
			best = state.weekly.best,
			claimed = state.weekly.claimed,
			rank = rank,
			board = board,
			reward = table.clone(Economy.LiveRewards.weeklyRace),
		}
	end
	return view
end

-- Événement serveur de gameplay (mêmes noms que Config.Missions.Events). Jamais appelé avec des données client.
function Live.report(player: Player, event: string, payload: any)
	if not deps.playerData or not deps.playerData.isLoaded(player) then
		return
	end
	local daily, weekly = current(nowUtc())
	-- Temps minimal crédible : au moins le seuil de durée minimale de la piste (Economy.minRunSecondsFor, dérivé du temps d'or).
	local cfg = LiveEvents
	local def = weekly and Tracks.get and Tracks.get(weekly.trackId)
	local gold = def and def.race and def.race.parTime and def.race.parTime.fast
	if gold then
		cfg = table.clone(LiveEvents)
		cfg.WeeklyRace = table.clone(LiveEvents.WeeklyRace)
		cfg.WeeklyRace.minSeconds = math.max(LiveEvents.WeeklyRace.minSeconds, Economy.minRunSecondsFor(gold))
	end
	local result
	local ok = deps.playerData.update(player, "progression", function(section)
		result = LiveCore.onEvent(cfg, stateOf(section), daily, weekly, event, payload)
	end)
	if not ok or not result then
		return
	end
	if result.weeklyBest and weekly then
		submit(player.UserId, weekly, result.weeklyBest)
	end
	if (result.dailyDone or result.weeklyBest) and deps.router and player.Parent then
		deps.router.fire(Names.LiveReady, player, { daily = result.dailyDone or nil, weekly = result.weeklyBest ~= nil or nil })
	end
end

function Live.claim(player: Player, kind: any): (boolean, string?, { [string]: number }?)
	if not deps.playerData.isLoaded(player) then
		return false, "not_loaded"
	end
	local daily, weekly = current(nowUtc())
	local section = deps.playerData.get(player, "progression") or {}
	local probe = LiveCore.normalize(section.live and table.clone(section.live) or {})
	local ok, why, rewardKey, txId = LiveCore.canClaim(kind, probe, daily, weekly, player.UserId)
	if not ok then
		return false, why
	end
	local reward = Economy.LiveRewards[rewardKey]
	local reason = if kind == "daily" then "live_daily" else "live_weekly"
	local granted = deps.economy.grant(player, reason, { coins = reward.coins, xp = reward.xp }, { txId = txId })
	if not granted.ok then
		return false, "grant_failed"
	end
	deps.playerData.update(player, "progression", function(sec)
		local state = stateOf(sec)
		LiveCore.sync(state, daily, weekly)
		LiveCore.markClaimed(kind, state)
	end)
	return true, nil, { coins = reward.coins, xp = reward.xp }
end

function Live.init(init)
	deps = init
	assert(deps.playerData and deps.economy and deps.router, "Live : playerData, economy et router requis")
	deps.router.onInvoke(Names.RequestLive, function(player)
		return Live.view(player)
	end)
	deps.router.onInvoke(Names.ClaimLive, function(player, kind)
		-- Une RemoteFunction ne renvoie que la 1re valeur du handler : table unique.
		local ok, why, got = Live.claim(player, kind)
		return { ok = ok, reason = why, granted = got }
	end)
end

return Live
