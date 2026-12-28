-- Objectifs d'un joueur SEUL (cas dominant au lancement) : missions toujours faisables, conditions « ou médaille »,
-- anciens profils, semaine du lundi, événements sans effet retirés, défi quotidien de débutant, déblocages remis.
local H = require("./lib/harness")
local Missions = require("../src/ReplicatedStorage/Config/Missions")
local Economy = require("../src/ReplicatedStorage/Config/Economy")
local Progression = require("../src/ReplicatedStorage/Config/Progression")
local Achievements = require("../src/ReplicatedStorage/Config/Achievements")
local Events = require("../src/ReplicatedStorage/Config/Events")
local LiveEvents = require("../src/ReplicatedStorage/Config/LiveEvents")
local Items = require("../src/ReplicatedStorage/Config/Items")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local LocaleUI = require("../src/ReplicatedStorage/Config/LocaleUI")
local Competitions = require("../src/ReplicatedStorage/Config/Competitions")
local MissionsCore = require("../src/ServerScriptService/Missions/MissionsCore")
local Adapter = require("../src/ServerScriptService/Progression/Adapter")
local Access = require("../src/ServerScriptService/Progression/Access")
local RaceRewards = require("../src/ServerScriptService/Competitions/RaceRewards")
local RewardBridge = require("../src/ServerScriptService/Competitions/RewardBridge")
local LiveCore = require("../src/ServerScriptService/Live/LiveCore")
local Registry = require("../tools/lib/track_registry")
local Tracks: any = {}
function Tracks.list(_includeDev)
	local list = {}
	for _, def in Registry.all() do
		if not def.devOnly then
			table.insert(list, def)
		end
	end
	return list
end
function Tracks.get(id)
	for _, def in Registry.all() do
		if def.id == id then
			return def
		end
	end
	return nil
end

local DAY = 86400
local MONDAY = 1796601600 -- lundi 2026-12-07 00:00 UTC
local LANGS = { "fr", "en", "es", "de", "pt", "it" }

local svc = MissionsCore.new({ Missions = Missions, Economy = Economy, Progression = Progression })

local function ctxFor(level: number)
	local licenses = {}
	for id in Progression.Licenses do
		if Progression.licenseUnlocked(id, level) then
			table.insert(licenses, id)
		end
	end
	return svc:context(level, licenses, 0)
end

-- Faisable seul : aucune bataille (4 joueurs pour une récompense), aucune place ni victoire sans repli en médaille.
local function soloFeasible(m: any, level: number): boolean
	local req = m.requires or {}
	if req.level and level < req.level then
		return false
	end
	if req.license and not Progression.licenseUnlocked(req.license, level) then
		return false
	end
	for _, step in m.steps do
		local c = step.conditions or {}
		if step.event == "battle_finished" or c.win or c.placeMax then
			return false
		end
		if (step.event == "freestyle_scored" or step.event == "trick_landed") and not Progression.licenseUnlocked("park", level) then
			return false
		end
	end
	return true
end

H.test("60 jours et 12 semaines : un joueur seul (niveaux 1, 5, 25) a une mission faisable dans chaque créneau", function()
	for _, level in { 1, 5, 25 } do
		for d = 0, 59 do
			local state = svc:newState()
			svc:refresh(state, MONDAY + d * DAY + 100, ctxFor(level))
			local slots = {}
			for id in state.active do
				local m = svc.byId[id]
				if m.kind == "daily" then
					H.ok(soloFeasible(m, level), id .. " infaisable seul au niveau " .. level)
					H.ok(not slots[m.slot], "créneau en double " .. m.slot)
					slots[m.slot] = true
				end
			end
			H.ok(slots.easy and slots.medium and slots.hard, string.format("jour %d niveau %d : créneau vide", d, level))
		end
		for w = 0, 11 do
			local state = svc:newState()
			svc:refresh(state, MONDAY + w * 7 * DAY + 100, ctxFor(level))
			local n = 0
			for id in state.active do
				local m = svc.byId[id]
				if m.kind == "weekly" then
					H.ok(soloFeasible(m, level), id .. " infaisable seul au niveau " .. level)
					n += 1
				end
			end
			H.eq(n, Economy.WeeklyMissionCount, string.format("semaine %d niveau %d", w, level))
		end
	end
end)

H.test("tirage : déterministe, inchangé quand tout est accessible, mission remplacée dans le même créneau sinon", function()
	for d = 20000, 20060 do
		local all = Missions.pickDaily(d)
		local again = Missions.pickDaily(d, function()
			return true
		end)
		for i = 1, 3 do
			H.eq(again[i].id, all[i].id)
		end
		local one = Missions.pickDaily(d, function(m)
			return m.id ~= all[1].id
		end)
		H.eq(one[1].slot, "easy")
		H.ok(one[1].id ~= all[1].id)
		H.eq(one[2].id, all[2].id)
	end
end)

H.test("aucune mission quotidienne, hebdomadaire, carrière ou sponsor n'exige une bataille", function()
	for _, list in { Missions.Daily, Missions.Weekly, Missions.Career, Missions.Sponsor } do
		for _, m in list do
			for _, step in m.steps do
				H.ok(step.event ~= "battle_finished", m.id)
				H.ok(not (step.conditions or {}).win and not (step.conditions or {}).placeMax, m.id)
			end
		end
	end
end)

local TRACK = { id = "t", difficulty = "green", medals = { gold = 20, silver = 25, bronze = 35 }, race = { parTime = { fast = 20, slow = 35 } } }

-- Chaîne serveur réelle : plan de course -> contexte -> charge utile de mission.
local function racePayload(times: { number }, mode: string?)
	local results = {}
	for i, t in times do
		table.insert(results, { key = tostring(i), status = "finished", rawTime = t, time = t, rank = i })
	end
	local plans = RaceRewards.plan(results, { cfg = Competitions.Race, mode = mode or "classic", race = TRACK.race, raceId = "r", now = 1000 })
	local ctx = RewardBridge.raceContext(results[1], { track = TRACK, mode = mode or "classic", minRunSeconds = 5, bridge = Competitions.Bridge })
	local req = assert(Adapter.toRequest({ Rewards = require("../src/ReplicatedStorage/Config/Rewards"), Progression = Progression }, plans[1], ctx))
	local _, payload = Adapter.missionEvent(req, plans[1], ctx)
	return payload, req
end

H.test("médaille serveur : solo argent = podium ou médaille, solo or = victoire ou médaille, jamais de rang ni de victoire", function()
	local silver, req = racePayload({ 24 })
	H.eq(silver.solo, true)
	H.eq(silver.medal, "silver")
	H.eq(silver.place, nil, "aucun rang")
	H.eq(silver.win, false, "aucune victoire")
	H.eq(req.result, "finish", "aucun bonus de victoire")
	local ok = MissionsCore.conditionsMatch
	H.ok(ok({ podiumOrMedal = "silver" }, silver))
	H.ok(not ok({ winOrMedal = "gold" }, silver))
	H.ok(ok({ winOrMedal = "gold" }, racePayload({ 19 })))
	H.ok(not ok({ podiumOrMedal = "silver" }, racePayload({ 30 })), "bronze insuffisant")
	H.eq(racePayload({ 40 }).medal, nil)
	-- duel (2 arrivants) : traité comme solo ; 3 arrivants : la place compte, la médaille non
	H.ok(ok({ podiumOrMedal = "silver" }, racePayload({ 24, 26 })))
	local multi = racePayload({ 19, 21, 22 })
	H.eq(multi.solo, false)
	H.ok(ok({ podiumOrMedal = "silver" }, multi) and ok({ winOrMedal = "gold" }, multi))
	H.ok(not ok({ podiumOrMedal = "silver" }, { place = 4, solo = false, medal = "gold" }), "4e en peloton : pas de repli")
	H.eq(RewardBridge.medal(0 / 0, TRACK.medals), nil)
	H.eq(RewardBridge.medal(10, nil), nil)
end)

H.test("succès : first_race_win et podium_10 obtenables seul ; la bataille précise son minimum de joueurs", function()
	local byId = {}
	for _, a in Achievements.List do
		byId[a.id] = a
	end
	H.ok(MissionsCore.conditionsMatch(byId.first_race_win.conditions, racePayload({ 19 })))
	H.ok(MissionsCore.conditionsMatch(byId.podium_10.conditions, racePayload({ 24 })))
	-- le texte annonce le minimum réellement exigé par la récompense de bataille
	local min = tostring(Competitions.Battle.Reward.MinPlayersForReward)
	for _, lang in LANGS do
		H.ok(string.find(LocaleUI["ach.battle_win_5.desc"][lang], "(%D)" .. min .. " ") ~= nil, lang)
	end
end)

H.test("descente rouge ou noire (sponsor Aurore) et 8 km en somme", function()
	local ok = MissionsCore.conditionsMatch
	H.ok(ok({ redOrBlack = true }, { difficulty = "red" }) and ok({ redOrBlack = true }, { difficulty = "black" }))
	H.ok(not ok({ redOrBlack = true }, { difficulty = "blue" }))
	local state = svc:newState()
	state.active["daily.distance_8km"] = { step = 1, progress = 0 }
	svc:onEvent(state, "descent_finished", { distance = 5000 })
	svc:onEvent(state, "descent_finished", { distance = 3000 })
	H.ok(state.ready["daily.distance_8km"])
end)

H.test("étape sauvegardée hors bornes : la mission reprend à la première étape", function()
	local state = svc:newState()
	svc:refresh(state, MONDAY + 100, ctxFor(25))
	local id = next(state.active)
	state.active[id] = { step = 9, progress = 4 }
	svc:refresh(state, MONDAY + 110, ctxFor(25))
	H.eq(state.active[id].step, 1)
	H.eq(state.active[id].progress, 0)
end)

H.test("ancien profil : ids supprimés sans erreur, nettoyés, créneaux remplacés sans seconde récompense", function()
	local now = MONDAY + 100
	local state = svc:newState()
	svc:refresh(state, now, ctxFor(25))
	for id in state.active do
		if svc.byId[id].slot == "hard" then
			state.active[id] = nil
		end
	end
	state.active["daily.battle_win"] = { step = 1, progress = 0 }
	state.ready["weekly.battles_5"] = true
	state.claimed["daily.gone"] = true
	H.eq(#svc:onEvent(state, "battle_finished", { win = true }), 0)
	svc:view(state)
	H.eq(select(2, svc:claim(state, "weekly.battles_5", function() end)), "unknown_mission")
	svc:refresh(state, now + 10, ctxFor(25))
	H.eq(state.active["daily.battle_win"], nil)
	H.eq(state.ready["weekly.battles_5"], nil)
	H.eq(state.claimed["daily.gone"], nil)
	local hard = 0
	for id in state.active do
		if svc.byId[id].slot == "hard" then
			hard += 1
		end
	end
	H.eq(hard, 1, "créneau difficile rempli")
	-- réclamée puis supprimée : rien n'est remis à sa place
	local s2 = svc:newState()
	s2.dailyDay, s2.weeklyWeek = math.floor(now / DAY), math.floor((math.floor(now / DAY) + 3) / 7)
	s2.claimed["daily.battle_win"] = true
	svc:refresh(s2, now, ctxFor(25))
	for id in s2.active do
		H.ok(svc.byId[id].kind ~= "daily", id)
	end
end)

H.test("semaine : renouvellement et fin annoncée le lundi 00:00 UTC", function()
	local state = svc:newState()
	svc:refresh(state, MONDAY - 1, ctxFor(25))
	local week = state.weeklyWeek
	H.eq(svc:resetTimes(MONDAY - 1).weekly, MONDAY)
	svc:refresh(state, MONDAY, ctxFor(25))
	H.eq(state.weeklyWeek, week + 1)
	H.eq(svc:resetTimes(MONDAY).weekly, MONDAY + 7 * DAY)
	for d = 1, 6 do
		svc:refresh(state, MONDAY + d * DAY, ctxFor(25)) -- jeudi compris : pas de renouvellement
		H.eq(state.weeklyWeek, week + 1)
	end
	H.eq(state.weeklyWeek, LiveCore.weekIndex(LiveCore.utcDay(MONDAY)), "même découpage que la course hebdomadaire")
end)

H.test("événements : aucun événement sans effet n'est programmé", function()
	H.eq(#Events.Rotation, 0)
	H.eq((Events :: any).RewardMultiplier, nil)
end)

H.test("défi quotidien : pistes vertes et bleues ouvertes au niveau 5 au plus, même tirage partout", function()
	local function can(def, level)
		return (Access.check({ Progression = Progression }, level, def))
	end
	local pool = LiveCore.dailyPool(Tracks.list(false), LiveEvents.DailyChallenge, LiveEvents.ExcludedDifficulties, can)
	H.ok(#pool >= 2, "pistes " .. #pool)
	for d = 0, 59 do
		local c = LiveCore.dailyChallenge(pool, MONDAY + d * DAY + 50000)
		local def = Tracks.get(c.trackId)
		H.ok(def.difficulty == "green" or def.difficulty == "blue", c.trackId)
		H.ok(can(def, 5), c.trackId)
		H.eq(LiveCore.dailyChallenge(pool, MONDAY + d * DAY).trackId, c.trackId)
	end
	H.ok(#LiveCore.trackPool(Tracks.list(false), LiveEvents.ExcludedDifficulties) > #pool, "la course hebdomadaire garde son tirage")
end)

H.test("déblocages : chaque unlock de la config a un titre de récompense traduit ; anciennes clés lues", function()
	local keys = {}
	for _, list in { Missions.Career, Missions.Sponsor } do
		for _, m in list do
			if m.reward.unlock then
				table.insert(keys, m.reward.unlock)
			end
		end
	end
	for _, ms in Progression.Mastery.milestones do
		table.insert(keys, ms.unlock)
	end
	H.eq(#keys, 11)
	for _, key in { "cosmetic.sponsor.cime.jacket", "cosmetic.sponsor.glacier.gloves", "cosmetic.sponsor.aurore.goggles", "emote.discipline_a" } do
		table.insert(keys, key)
	end
	for _, key in keys do
		local item = Items.byId(Items.UnlockItems[key] or "")
		H.ok(item, "objet manquant pour " .. key)
		H.eq(item.slot, "title")
		H.eq(item.source, "reward")
		for _, lang in LANGS do
			local entry = Locale.Strings[item.nameKey]
			H.ok(entry and type(entry[lang]) == "string" and #entry[lang] > 0, item.nameKey .. " " .. lang)
		end
	end
end)

H.finish("solo_objectives")
