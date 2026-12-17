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
local LiveBoardStore = require(script.LiveBoardStore)

local Live = {}

local deps: any = {}
local pool = LiveCore.trackPool(Tracks.list(false), LiveEvents.ExcludedDifficulties)

local nameCache: { [number]: string } = {}
local nameCount = 0
local namePending: { [number]: boolean } = {}
local NAME_CACHE_MAX = 300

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
-- Logique (file d'écriture bornée, repli, budgets, attente après échec) : LiveBoardStore, testée sous Lune.
----------------------------------------------------------------------------------------------------
local function boardKey(weekly: any): string
	return string.format("W%d_%s", weekly.week, weekly.trackId)
end

-- Un magasin ordonné par semaine ET par piste (nom <= 50 caractères) : le palmarès relu ne contient que cette course.
local storeCache: { [string]: any } = {}
local function orderedStore(boardName: string): any?
	local cached = storeCache[boardName]
	if cached then
		return cached
	end
	local name = string.sub("LiveWR1_" .. boardName, 1, 50)
	local ok, ds = pcall(function()
		return DataStoreService:GetOrderedDataStore(name)
	end)
	if not ok or not ds then
		return nil
	end
	local n = 0
	for _ in storeCache do
		n += 1
	end
	if n >= 12 then
		storeCache = {} -- borne : un tableau par semaine et par piste, les anciens se recréent à la demande
	end
	storeCache[boardName] = ds
	return ds
end

local adapter = {
	write = function(boardName: string, userId: number, ms: number): any
		if DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.SetIncrementSortedAsync) < 1 then
			return "budget" -- budget épuisé : la file diffère sans compter d'essai
		end
		local ds = orderedStore(boardName)
		if not ds then
			return false
		end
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
		return ok
	end,
	read = function(boardName: string, count: number): { { userId: number, ms: number } }?
		if DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.GetSortedAsync) < 1 then
			return nil
		end
		local ds = orderedStore(boardName)
		if not ds then
			return nil
		end
		local ok, rows = pcall(function()
			-- Palmarès trié par temps croissant ; clé = identifiant du joueur.
			local pages = ds:GetSortedAsync(true, math.clamp(count, 1, 100))
			local list = {}
			for _, entry in pages:GetCurrentPage() do
				local uid = if type(entry.key) == "string" then tonumber(entry.key) else nil
				if uid and type(entry.value) == "number" then
					table.insert(list, { userId = uid, ms = entry.value })
				end
			end
			return list
		end)
		return if ok then rows else nil
	end,
}

local boardStore = LiveBoardStore.new({
	adapter = adapter,
	clock = os.clock,
	spawn = task.spawn,
	wait = task.wait,
	insert = LiveCore.boardInsert,
	boardSize = LiveEvents.WeeklyRace.boardSize,
})

local function submit(userId: number, weekly: any, seconds: number)
	boardStore:submit(boardKey(weekly), userId, seconds)
end

-- Nom affiché : jamais d'appel réseau dans le gestionnaire de remote. Un joueur absent est résolu en tâche de fond (borné) ;
-- en attendant, "?" s'affiche (le prochain rafraîchissement a le vrai nom).
local function nameOf(userId: number): string
	local cached = nameCache[userId]
	if cached then
		return cached
	end
	local player = Players:GetPlayerByUserId(userId)
	if player then
		nameCache[userId] = string.sub(player.Name, 1, 32)
		nameCount += 1
		return nameCache[userId]
	end
	if not namePending[userId] and next(namePending) == nil then -- une résolution à la fois
		namePending[userId] = true
		task.spawn(function()
			local ok, result = pcall(function()
				return Players:GetNameFromUserIdAsync(userId)
			end)
			namePending[userId] = nil
			if nameCount >= NAME_CACHE_MAX then
				nameCache, nameCount = {}, 0
			end
			nameCache[userId] = string.sub(if ok and type(result) == "string" then result else "?", 1, 32)
			nameCount += 1
		end)
	end
	return nameCache[userId] or "?" -- déjà résolu si la résolution n'a pas cédé la main
end

local function readBoard(weekly: any): { any }
	local mem = boardStore:rows(boardKey(weekly))
	local rows = {}
	for i = 1, math.min(#mem, LiveEvents.WeeklyRace.boardSize) do
		table.insert(rows, { rank = i, userId = mem[i].userId, name = nameOf(mem[i].userId), seconds = mem[i].seconds })
	end
	return rows
end

-- Fermeture : vide la file d'écritures du classement (au plus 15 s).
function Live.flush(seconds: number?): number
	return boardStore:flush(seconds or 15)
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
	-- Fermeture du serveur : les temps encore en file sont écrits (15 s max, jamais plus : BindToClose en laisse 30).
	game:BindToClose(function()
		local ok, err = pcall(Live.flush, 15)
		if not ok then
			warn("[Live] vidage du classement : " .. tostring(err))
		end
	end)
	deps.router.onInvoke(Names.ClaimLive, function(player, kind)
		-- Une RemoteFunction ne renvoie que la 1re valeur du handler : table unique.
		local ok, why, got = Live.claim(player, kind)
		return { ok = ok, reason = why, granted = got }
	end)
end

return Live
