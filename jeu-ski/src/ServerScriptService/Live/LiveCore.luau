--!strict
-- LiveCore : événements en direct (week-end double XP, défi quotidien de piste, course communautaire hebdomadaire).
-- Logique pure, horloge injectée (secondes Unix UTC), aucune dépendance Roblox. Testée sous Lune.
-- Jours : jour UTC = floor(t / 86400) ; 1970-01-01 est un jeudi ; semaine ISO (lundi = début) : floor((jour + 3) / 7).

local Core = {}

local DAY = 86400

function Core.utcDay(now: number): number
	return math.floor(now / DAY)
end

-- Jour ISO (1 = lundi ... 7 = dimanche) d'un jour UTC.
function Core.isoWeekday(day: number): number
	return (day + 3) % 7 + 1
end

function Core.weekIndex(day: number): number
	return math.floor((day + 3) / 7)
end

-- Premier jour UTC (lundi) de la semaine d'index `week`.
local function weekStartDay(week: number): number
	return week * 7 - 3
end

-- Début (lundi 00:00 UTC) et fin (lundi suivant 00:00 UTC) d'une semaine, en secondes Unix.
function Core.weekStart(week: number): number
	return weekStartDay(week) * DAY
end

function Core.weekEnd(week: number): number
	return weekStartDay(week + 1) * DAY
end

-- Jour civil (année, mois, jour) d'un nombre de jours depuis 1970-01-01 (algorithme de Howard Hinnant, calendrier grégorien).
local function civilFromDays(z: number): (number, number, number)
	z += 719468
	local era = math.floor(z / 146097)
	local doe = z - era * 146097
	local yoe = (doe - doe // 1460 + doe // 36524 - doe // 146096) // 365
	local y = yoe + era * 400
	local doy = doe - (365 * yoe + yoe // 4 - yoe // 100)
	local mp = (5 * doy + 2) // 153
	local d = doy - (153 * mp + 2) // 5 + 1
	local m = if mp < 10 then mp + 3 else mp - 9
	return if m <= 2 then y + 1 else y, m, d
end

-- Nombre de jours depuis 1970-01-01 d'une date civile (inverse de civilFromDays).
local function daysFromCivil(y: number, m: number, d: number): number
	if m <= 2 then
		y -= 1
	end
	local era = math.floor(y / 400)
	local yoe = y - era * 400
	local mp = if m > 2 then m - 3 else m + 9
	local doy = (153 * mp + 2) // 5 + d - 1
	local doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
	return era * 146097 + doe - 719468
end

-- Étiquette ISO 8601 d'une semaine (« 2026-W51 »). Le jeudi de la semaine donne l'année ISO et le numéro de semaine.
function Core.isoLabel(week: number): string
	local thursday = week * 7 -- jeudi de la semaine d'index `week` (jours depuis 1970-01-01)
	local year = civilFromDays(thursday)
	local n = (thursday - daysFromCivil(year, 1, 1)) // 7 + 1
	return string.format("%04d-W%02d", year, n)
end

----------------------------------------------------------------------------------------------------
-- Week-end double XP
----------------------------------------------------------------------------------------------------

-- Fenêtre active ou prochaine : { active, startAt, endAt, multiplier }. Dates réelles (UTC), jamais approximées.
function Core.xpWeekend(cfg: any, now: number)
	if not cfg or cfg.enabled ~= true then
		return nil
	end
	local day = Core.utcDay(now)
	local week = Core.weekIndex(day)
	-- début de la fenêtre de cette semaine ; si elle est terminée, la suivante
	local function windowOf(w: number)
		local startDay = weekStartDay(w) + (cfg.startIsoDay - 1)
		return startDay * DAY, (startDay + cfg.durationDays) * DAY
	end
	local startAt, endAt = windowOf(week)
	if now >= endAt then
		startAt, endAt = windowOf(week + 1)
	end
	return { active = now >= startAt and now < endAt, startAt = startAt, endAt = endAt, multiplier = cfg.xpMultiplier, id = cfg.id, nameKey = cfg.nameKey }
end

-- Multiplicateur combiné passes + événement : additif (1 + (passes - 1) + (événement - 1)), borné par maxMultiplier.
-- XP seulement pour l'événement ; les passes gardent leur règle. passMultiplier >= 1.
function Core.combine(currency: string, passMultiplier: number?, weekend: any, maxMultiplier: number): number
	local pass = if type(passMultiplier) == "number" and passMultiplier == passMultiplier and passMultiplier >= 1 then passMultiplier else 1
	local event = 1
	if currency == "xp" and weekend and weekend.active and type(weekend.multiplier) == "number" and weekend.multiplier > 1 then
		event = weekend.multiplier
	end
	return math.min(1 + (pass - 1) + (event - 1), maxMultiplier)
end

----------------------------------------------------------------------------------------------------
-- Pistes éligibles et rotations
----------------------------------------------------------------------------------------------------

-- Liste triée des ids de pistes publiques chronométrables : { { id, difficulty? } } filtrées par la config.
function Core.trackPool(tracks: { any }, excluded: { [string]: boolean }, accept: ((any) -> boolean)?): { string }
	local ids = {}
	for _, def in tracks do
		if type(def.id) == "string" and not excluded[def.difficulty or ""] and def.devOnly ~= true and (not accept or accept(def)) then
			table.insert(ids, def.id)
		end
	end
	table.sort(ids)
	return ids
end

-- Pistes du défi quotidien : couleurs de cfg.difficulties, accessibles au niveau cfg.maxLevel.
-- canAccess(def, level) -> boolean (Progression/Access côté service).
function Core.dailyPool(tracks: { any }, cfg: any, excluded: { [string]: boolean }, canAccess: (any, number) -> boolean): { string }
	return Core.trackPool(tracks, excluded, function(def)
		return cfg.difficulties[def.difficulty] == true and canAccess(def, cfg.maxLevel)
	end)
end

-- Défi du jour : piste tournante (rotation sur la liste triée, identique sur tous les serveurs). nil si aucune piste.
function Core.dailyChallenge(pool: { string }, now: number)
	if #pool == 0 then
		return nil
	end
	local day = Core.utcDay(now)
	return { day = day, trackId = pool[day % #pool + 1], endsAt = (day + 1) * DAY }
end

-- Course communautaire de la semaine. nil si aucune piste.
function Core.weeklyRace(pool: { string }, now: number)
	if #pool == 0 then
		return nil
	end
	local week = Core.weekIndex(Core.utcDay(now))
	-- pas de 5 : deux semaines consécutives ne donnent presque jamais des pistes voisines dans la liste
	local idx = (week * 5) % #pool + 1
	return { week = week, trackId = pool[idx], startsAt = weekStartDay(week) * DAY, endsAt = weekStartDay(week + 1) * DAY }
end

----------------------------------------------------------------------------------------------------
-- États joueur (persistés dans progression.live)
-- { daily = { day, trackId, done, claimed }, weekly = { week, trackId, best, claimed },
--   past = { { week, trackId, best, rank?, claimed } } }
-- past : semaines terminées auxquelles le joueur a participé (un temps validé), en attente de la récompense de rang
-- (Config/LiveEvents.WeeklyRank). Sans expiration : borné à MaxPast entrées (les réclamées partent d'abord). rank : figé à la
-- réclamation (0 = hors des places affichées du classement, donc palier « participation »).
----------------------------------------------------------------------------------------------------

Core.MaxPast = 26

local function isFiniteNumber(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function Core.normalize(state: any)
	state.daily = type(state.daily) == "table" and state.daily or {}
	state.weekly = type(state.weekly) == "table" and state.weekly or {}
	local d, w = state.daily, state.weekly
	d.day = if isFiniteNumber(d.day) then math.floor(d.day) else nil
	d.trackId = if type(d.trackId) == "string" and #d.trackId <= 64 then d.trackId else nil
	d.done = d.done == true
	d.claimed = d.claimed == true
	w.week = if isFiniteNumber(w.week) then math.floor(w.week) else nil
	w.trackId = if type(w.trackId) == "string" and #w.trackId <= 64 then w.trackId else nil
	w.best = if isFiniteNumber(w.best) and w.best > 0 and w.best < 1e6 then w.best else nil
	w.claimed = w.claimed == true
	Core.normalizePast(state)
	return state
end

-- Semaines passées : entrées valides seulement, sans doublon (semaine + piste), triées par semaine, bornées.
function Core.normalizePast(state: any)
	local list = type(state.past) == "table" and state.past or {}
	local out, seen = {}, {}
	for _, e in list do
		if type(e) == "table" and isFiniteNumber(e.week) and type(e.trackId) == "string" and #e.trackId <= 64 and isFiniteNumber(e.best) and e.best > 0 and e.best < 1e6 then
			local week = math.floor(e.week)
			local key = week .. "|" .. e.trackId
			if not seen[key] then
				seen[key] = true
				local rank = if isFiniteNumber(e.rank) and e.rank >= 0 and e.rank <= 1e6 then math.floor(e.rank) else nil
				table.insert(out, { week = week, trackId = e.trackId, best = e.best, rank = rank, claimed = e.claimed == true })
			end
		end
	end
	table.sort(out, function(a, b)
		if a.week ~= b.week then
			return a.week < b.week
		end
		return a.trackId < b.trackId
	end)
	-- bornes : retire d'abord les plus anciennes réclamées, puis les plus anciennes
	while #out > Core.MaxPast do
		local drop = 1
		for i, e in out do
			if e.claimed then
				drop = i
				break
			end
		end
		table.remove(out, drop)
	end
	state.past = out
	return out
end

-- Copie profonde d'un état (la vue ne doit jamais modifier les tables persistées).
function Core.copy(state: any)
	local out = { daily = table.clone(state.daily or {}), weekly = table.clone(state.weekly or {}), past = {} }
	for _, e in type(state.past) == "table" and state.past or {} do
		if type(e) == "table" then
			table.insert(out.past, table.clone(e))
		end
	end
	return out
end

-- Remet l'état du jour / de la semaine en phase avec le défi et la course courants (nouveau jour = nouvel état).
function Core.sync(state: any, daily: any, weekly: any)
	Core.normalize(state)
	if daily and (state.daily.day ~= daily.day or state.daily.trackId ~= daily.trackId) then
		state.daily = { day = daily.day, trackId = daily.trackId, done = false, claimed = false }
	end
	if weekly and (state.weekly.week ~= weekly.week or state.weekly.trackId ~= weekly.trackId) then
		-- la course de la semaine écoulée est archivée (récompense de rang réclamable plus tard), jamais perdue
		local w = state.weekly
		if w.week and w.trackId and w.best and w.week < weekly.week then
			table.insert(state.past, { week = w.week, trackId = w.trackId, best = w.best, rank = nil, claimed = false })
			Core.normalizePast(state)
		end
		state.weekly = { week = weekly.week, trackId = weekly.trackId, best = nil, claimed = false }
	end
end

-- Événement serveur de gameplay. cfg = Config/LiveEvents. Retour : { dailyDone = bool, weeklyBest = nombre? }.
function Core.onEvent(cfg: any, state: any, daily: any, weekly: any, event: string, payload: any)
	local out = { dailyDone = false, weeklyBest = nil }
	if type(payload) ~= "table" or type(payload.trackId) ~= "string" then
		return out
	end
	Core.sync(state, daily, weekly)
	if daily and cfg.DailyChallenge.enabled and table.find(cfg.DailyChallenge.events, event) and payload.trackId == daily.trackId and not state.daily.done then
		state.daily.done = true
		out.dailyDone = true
	end
	if weekly and cfg.WeeklyRace.enabled and table.find(cfg.WeeklyRace.events, event) and payload.trackId == weekly.trackId then
		local t = payload.durationSec
		if isFiniteNumber(t) and t >= cfg.WeeklyRace.minSeconds and t <= cfg.WeeklyRace.maxSeconds then
			if state.weekly.best == nil or t < state.weekly.best then
				state.weekly.best = math.floor(t * 1000 + 0.5) / 1000
				out.weeklyBest = state.weekly.best
			end
		end
	end
	return out
end

-- Réclamation : retour ok, raison?, clé de récompense?, txId?. Ne modifie pas l'état (l'appelant marque après versement).
function Core.canClaim(kind: any, state: any, daily: any, weekly: any, uid: number)
	Core.sync(state, daily, weekly)
	if kind == "daily" then
		if not daily then
			return false, "unavailable"
		end
		if not state.daily.done then
			return false, "not_done"
		end
		if state.daily.claimed then
			return false, "claimed"
		end
		return true, nil, "dailyChallenge", string.format("live:daily:%d:%d", daily.day, uid)
	elseif kind == "weekly" then
		if not weekly then
			return false, "unavailable"
		end
		if state.weekly.best == nil then
			return false, "not_done"
		end
		if state.weekly.claimed then
			return false, "claimed"
		end
		return true, nil, "weeklyRace", string.format("live:weekly:%d:%d", weekly.week, uid)
	end
	return false, "bad_kind"
end

function Core.markClaimed(kind: string, state: any)
	if kind == "daily" then
		state.daily.claimed = true
	elseif kind == "weekly" then
		state.weekly.claimed = true
	end
end

----------------------------------------------------------------------------------------------------
-- Récompense de rang de la semaine écoulée
----------------------------------------------------------------------------------------------------

-- Palier d'un rang (nil ou 0 = hors des places connues -> participation). cfg = Config/LiveEvents.WeeklyRank.
function Core.rankTier(cfg: any, rank: number?)
	local last = nil
	for _, tier in cfg.tiers do
		last = tier
		if tier.maxRank == nil then
			return tier
		end
		if rank and rank >= 1 and rank <= tier.maxRank then
			return tier
		end
	end
	return last
end

-- Prochaine semaine à réclamer : la plus ancienne non réclamée. Retour : entrée?, statut, instant de disponibilité?
--   "none" : rien à réclamer ; "settling" : semaine finie depuis moins de settleSeconds (rangs pas encore définitifs) ; "ready".
function Core.nextRank(cfg: any, state: any, now: number)
	if not cfg or cfg.enabled ~= true then
		return nil, "none", nil
	end
	Core.normalizePast(state)
	for _, e in state.past do
		if not e.claimed then
			local availableAt = Core.weekEnd(e.week) + cfg.settleSeconds
			return e, if now >= availableAt then "ready" else "settling", availableAt
		end
	end
	return nil, "none", nil
end

function Core.pendingRankCount(state: any): number
	local n = 0
	for _, e in state.past or {} do
		if not e.claimed then
			n += 1
		end
	end
	return n
end

-- Identifiant de transaction idempotent de la récompense de rang d'une semaine.
function Core.rankTxId(week: number, uid: number): string
	return string.format("semaine-%s-%d", Core.isoLabel(week), uid)
end

-- Marque la récompense de rang d'une semaine réclamée (le rang est figé par le service avant tout versement).
function Core.markRankClaimed(state: any, week: number, trackId: string)
	for _, e in state.past do
		if e.week == week and e.trackId == trackId then
			e.claimed = true
		end
	end
end

----------------------------------------------------------------------------------------------------
-- Classement : liste { { userId, seconds } } bornée, meilleur temps par joueur
----------------------------------------------------------------------------------------------------

-- Insère / améliore le temps d'un joueur. Retour : liste triée (copie), tronquée à `size`.
function Core.boardInsert(board: { any }, userId: number, seconds: number, size: number): { any }
	local out = {}
	local found = false
	for _, e in board do
		if e.userId == userId then
			found = true
			table.insert(out, { userId = userId, seconds = math.min(e.seconds, seconds) })
		else
			table.insert(out, { userId = e.userId, seconds = e.seconds })
		end
	end
	if not found then
		table.insert(out, { userId = userId, seconds = seconds })
	end
	table.sort(out, function(a, b)
		if a.seconds ~= b.seconds then
			return a.seconds < b.seconds
		end
		return a.userId < b.userId
	end)
	while #out > size do
		table.remove(out)
	end
	return out
end

-- Rang (1..) d'un joueur dans une liste triée, nil s'il n'y figure pas.
function Core.rankOf(board: { any }, userId: number): number?
	for i, e in board do
		if e.userId == userId then
			return i
		end
	end
	return nil
end

return Core
