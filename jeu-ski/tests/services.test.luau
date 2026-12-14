--!strict
-- Tests Lune des services Progression et Missions (logique pure, config injectée, grant simulé).

local ProgressionService = require("../src/ServerScriptService/Progression/Progression")
local MissionsService = require("../src/ServerScriptService/Missions/Missions")
local cfg = {
	Missions = require("../src/ReplicatedStorage/Config/Missions"),
	Economy = require("../src/ReplicatedStorage/Config/Economy"),
	Progression = require("../src/ReplicatedStorage/Config/Progression"),
	Rewards = require("../src/ReplicatedStorage/Config/Rewards"),
}

local passed, failed = 0, 0
local function check(name: string, ok: boolean, detail: string?)
	if ok then
		passed += 1
	else
		failed += 1
		print("ÉCHEC : " .. name .. (if detail then " — " .. detail else ""))
	end
end

-- Progression
do
	local svc = ProgressionService.new(cfg)
	local rec = svc:newRecord()
	check("enregistrement initial", rec.level == 1 and rec.xp == 0 and rec.mastery.ski.level == 1)
	local ev = svc:addXp(rec, 14)
	check("niveau 2 à 14 XP", rec.level == 2 and ev.levelsGained[1] == 2)
	svc:addXp(rec, -100)
	svc:addXp(rec, 0 / 0)
	svc:addXp(rec, math.huge)
	check("XP invalide ignorée", rec.level == 2 and rec.xp == 14)
	local ev2 = svc:addXp(rec, cfg.Progression.totalXpForLevel(8) - rec.xp)
	check("rang Amateur au niveau 8", rec.level == 8 and ev2.ranksReached[1] == "amateur" and svc:rank(rec) == "amateur")
	check("licences au niveau 8", svc:canAccess(rec, "blue") and not svc:canAccess(rec, "red"))
	svc:addXp(rec, 1e9)
	check("niveau plafonné à 60", rec.level == 60)
	local rep = svc:addReputation(rec, 300)
	check("palier de réputation Local à 300", rep.tierReached == "local" and rec.reputation == 300)
	-- maîtrise : jalon payé une seule fois
	local rec2 = svc:newRecord()
	local total = 0
	for l = 1, 4 do
		total += cfg.Progression.masteryToNext(l)
	end
	local ev3 = svc:addMasteryXp(rec2, "ski", total / cfg.Progression.Mastery.xpRatio + 2)
	check("jalon maîtrise 5", rec2.mastery.ski.level == 5 and #ev3.masteryMilestones == 1 and ev3.masteryMilestones[1].coins == 300)
	local ev4 = svc:addMasteryXp(rec2, "ski", 2)
	check("jalon non repayé", #ev4.masteryMilestones == 0)
	check("discipline inconnue ignorée", #svc:addMasteryXp(rec2, "luge", 1e6).masteryMilestones == 0)
	local rec3 = svc:newRecord()
	local res = svc:applyActivityResult(rec3, "snowboard", { xp = 100, reputation = 10 })
	check("résultat d'activité appliqué", rec3.xp == 100 and rec3.reputation == 10 and rec3.mastery.snowboard.xp == 50 and #res.levelsGained > 0)
end

-- Missions
do
	local svc = MissionsService.new(cfg)
	local state = svc:newState()
	local DAY = 20000
	local now = DAY * 86400 + 100
	local ctx = svc:context(1, { "green" }, 0)
	svc:refresh(state, now, ctx)
	local daily = cfg.Missions.pickDaily(DAY)
	for _, m in daily do
		check("quotidienne active " .. m.id, state.active[m.id] ~= nil)
	end
	local weeklyCount = 0
	for _, m in cfg.Missions.Weekly do
		if state.active[m.id] and (not m.requires or not m.requires.level) then
			weeklyCount += 1
		end
	end
	check("hebdomadaires actives", weeklyCount >= 2)
	check("carrière sans accès non active", state.active["career.black_clear"] == nil and state.active["sponsor.aurore.intro"] == nil)

	local granted: { { reason: string, amounts: { [string]: number } } } = {}
	local function grant(reason: string, amounts: { [string]: number })
		table.insert(granted, { reason = reason, amounts = amounts })
		return true
	end

	-- progression par événements serveur uniquement
	local easy = daily[1]
	local ev = easy.steps[1].event
	check("réclamation avant achèvement refusée", select(1, svc:claim(state, easy.id, grant)) == false and #granted == 0)
	check("événement inconnu ignoré", #svc:onEvent(state, "give_me_coins", { amount = 1e9 }) == 0)
	local completed: { string } = {}
	for _ = 1, easy.steps[1].target do
		for _, id in svc:onEvent(state, ev, { distance = 100 }) do
			table.insert(completed, id)
		end
	end
	check("mission quotidienne prête", state.ready[easy.id] == true and table.find(completed, easy.id) ~= nil)
	local ok1 = svc:claim(state, easy.id, grant)
	local ok2, why2 = svc:claim(state, easy.id, grant)
	check("réclamation idempotente", ok1 == true and ok2 == false and why2 == "already_claimed" and #granted == 1)
	check("récompense lue dans la config", granted[1].reason == "mission:" .. easy.id and granted[1].amounts.coins == easy.reward.coins)
	check("types invalides refusés", select(1, svc:claim(state, 12345, grant)) == false and select(1, svc:claim(state, "nope", grant)) == false)

	-- grant qui échoue : pas de perte, réclamation rejouable
	local med = daily[2]
	for _ = 1, med.steps[1].target + 3 do
		svc:onEvent(state, med.steps[1].event, { place = 1, score = 9999, win = true })
	end
	local okBad, whyBad = svc:claim(state, med.id, function()
		error("DataStore indisponible")
	end)
	check("échec du versement annulé proprement", okBad == false and whyBad == "grant_failed" and state.ready[med.id] == true and not state.claimed[med.id])
	check("réclamation rejouée après échec", svc:claim(state, med.id, grant) == true)

	-- conditions : place trop mauvaise ne compte pas
	local state2 = svc:newState()
	svc:refresh(state2, now, ctx)
	local hardRace = cfg.Missions.Daily[7] -- daily.race_podium
	state2.active[hardRace.id] = { step = 1, progress = 0 }
	svc:onEvent(state2, "race_finished", { place = 6 })
	check("place hors condition ignorée", state2.ready[hardRace.id] == nil)
	svc:onEvent(state2, "race_finished", { place = 3 })
	check("podium compté", state2.ready[hardRace.id] == true)

	-- mode somme borné
	local weekly = cfg.Missions.Weekly[3] -- distance 20 km
	state2.active[weekly.id] = { step = 1, progress = 0 }
	svc:onEvent(state2, "descent_finished", { distance = -5000 })
	svc:onEvent(state2, "descent_finished", { distance = 1e12 })
	check("distance négative ou absurde ignorée", state2.active[weekly.id] ~= nil and state2.active[weekly.id].progress == 0)
	svc:onEvent(state2, "descent_finished", { distance = 20000 })
	check("distance cumulée atteint la cible", state2.ready[weekly.id] == true)

	-- étapes séquentielles + accès par licence
	local ctxBlack = svc:context(25, { "green", "blue", "red", "black" }, 0)
	local state3 = svc:newState()
	svc:refresh(state3, now, ctxBlack)
	check("carrière noire active avec licence", state3.active["career.black_clear"] ~= nil)
	svc:onEvent(state3, "race_finished", { difficulty = "black", place = 1 })
	check("étape 2 pas avant l'étape 1", state3.active["career.black_clear"].step == 1)
	svc:onEvent(state3, "descent_finished", { difficulty = "black", distance = 1000 })
	check("étape 1 validée", state3.active["career.black_clear"].step == 2)
	svc:onEvent(state3, "race_finished", { difficulty = "black", place = 2 })
	check("mission séquentielle terminée", state3.ready["career.black_clear"] == true)

	-- sponsor : chaîne missionDone et palier
	local ctxRep = svc:context(20, { "green" }, 400)
	local state4 = svc:newState()
	svc:refresh(state4, now, ctxRep)
	check("sponsor Cime intro accessible (Local)", state4.active["sponsor.cime.intro"] ~= nil)
	check("sponsor Cime pro verrouillé", state4.active["sponsor.cime.pro"] == nil)
	state4.done["sponsor.cime.intro"] = true
	svc:refresh(state4, now, svc:context(20, { "green" }, 2000))
	check("sponsor Cime pro après intro + palier", state4.active["sponsor.cime.pro"] ~= nil)

	-- renouvellement quotidien
	svc:refresh(state, now + 86400, ctx)
	check("nouveau jour : quotidiennes renouvelées", state.dailyDay == DAY + 1 and state.claimed[easy.id] == nil)
	-- la sélection ne rend pas la même mission réclamable deux fois dans la journée
	local before = #granted
	svc:claim(state, easy.id, grant)
	check("pas de versement sans achèvement le nouveau jour", #granted == before)
	check("vue interface", #svc:view(state) > 0)
end

-- Droit d'inscription pro
do
	local fee = cfg.Rewards.entryFee("race", cfg.Economy.ProEntry.feeRate)
	check("droit d'inscription ~5 % du gain moyen", fee == 7)
	check("droit pro < gain minimal", fee < cfg.Rewards.Activities.race.min)
end

print(string.format("%d tests réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests services en échec")
end
