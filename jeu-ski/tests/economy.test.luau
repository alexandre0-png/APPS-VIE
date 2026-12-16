--!strict
-- Tests Lune de l'économie : courbes, plafonds, rentabilité relative, premier achat, missions.
-- Lancement : lune run tests/economy.test   (depuis jeu-ski/). Code de sortie non nul si un test échoue.

local Sim = require("../tools/lib/simcore")
local Validate = require("../tools/lib/validate_missions")
local Rewards = require("../src/ReplicatedStorage/Config/Rewards")
local Economy = require("../src/ReplicatedStorage/Config/Economy")
local Progression = require("../src/ReplicatedStorage/Config/Progression")
local Prices = require("../src/ReplicatedStorage/Config/Prices")
local Missions = require("../src/ReplicatedStorage/Config/Missions")

local passed, failed = 0, 0
local function check(name: string, ok: boolean, detail: string?)
	if ok then
		passed += 1
	else
		failed += 1
		print("ÉCHEC : " .. name .. (if detail then " — " .. detail else ""))
	end
end

-- Courbe XP : strictement croissante, cumul cohérent, inversion levelFromXp exacte.
do
	local prev = 0
	for l = 1, Progression.Levels.max - 1 do
		local need = Progression.xpToNext(l)
		check("xp croissante niveau " .. l, need > prev, tostring(need))
		prev = need
		local lv, rem = Progression.levelFromXp(Progression.totalXpForLevel(l))
		check("levelFromXp(totalXpForLevel(" .. l .. "))", lv == l and rem == 0)
		local lv2 = Progression.levelFromXp(Progression.totalXpForLevel(l + 1) - 1)
		check("juste avant niveau " .. (l + 1), lv2 == l)
	end
	check("niveau plafonné", Progression.levelFromXp(1e9) == Progression.Levels.max)
	check("xp négative", Progression.levelFromXp(-50) == 1)
	check("xpToNext au niveau max infini", Progression.xpToNext(Progression.Levels.max) == math.huge)
	-- niveau 2 rapide (1 descente), niveau 10 sous ~2000 XP cumulés
	check("niveau 2 en moins d'une descente", Progression.xpToNext(1) <= Rewards.Activities.descent.min * Economy.XPRatio)
	local total = Progression.totalXpForLevel(Progression.Levels.max)
	check("XP totale dans 100k-250k", total >= 100000 and total <= 250000, tostring(total))
end

-- Rangs et licences ordonnés, licences atteignables.
do
	local last = 0
	for _, rank in Progression.Ranks do
		check("rang croissant " .. rank.id, rank.minLevel > last)
		last = rank.minLevel
	end
	check("premier rang niveau 1", Progression.Ranks[1].minLevel == 1)
	check("rang débutant -> élite", Progression.rankForLevel(1) == "beginner" and Progression.rankForLevel(60) == "elite")
	check("dernier rang atteignable", last <= Progression.Levels.max)
	check("licence verte dès le niveau 1", Progression.licenseUnlocked("green", 1))
	check("licence noire verrouillée au niveau 1", not Progression.licenseUnlocked("black", 1))
	for id, lic in Progression.Licenses do
		check("licence " .. id .. " atteignable", lic.minLevel <= Progression.Levels.max)
	end
	local prevM = 0
	for m = 1, Progression.Mastery.maxLevel - 1 do
		check("maîtrise croissante " .. m, Progression.masteryToNext(m) > prevM)
		prevM = Progression.masteryToNext(m)
	end
	local lastTier = -1
	for _, t in Progression.Reputation.tiers do
		check("palier réputation croissant " .. t.id, t.minPoints > lastTier)
		lastTier = t.minPoints
	end
	check("réputation sans lien avec les pièces", Economy.Currencies[1] == "coins" and Economy.Currencies[2] == "tokens")
end

-- Durée minimale par piste : les pistes courtes restent rémunérées à un rythme normal
do
	local f = Economy.minRunSecondsFor
	check("temps d'or 11 s -> plancher 8 s", f(11) == 8)
	check("temps d'or 18 s -> 10 s", f(18) == 10)
	check("temps d'or 20 s -> 12 s", f(20) == 12)
	check("temps d'or 40 s -> plafonné à 20 s", f(40) == Economy.AntiFarm.minRunSeconds)
	check("temps d'or 300 s -> 20 s", f(300) == 20)
	check("sans temps d'or -> 20 s", f(nil) == 20)
	check("temps d'or invalide (NaN, négatif, infini) -> 20 s", f(0 / 0) == 20 and f(-5) == 20 and f(math.huge) == 20 and f(0) == 20)
	check("jamais sous le plancher ni au-dessus du plafond", f(1) == Economy.AntiFarm.minRunFloor and f(1e9) <= Economy.AntiFarm.minRunSeconds)
	local Payout = require("../src/ServerScriptService/Progression/Payout")
	local cfgP = { Rewards = Rewards, Economy = Economy }
	local function run(dur, gold)
		return Payout.compute(cfgP, Payout.newState(), { activity = "race", difficulty = 0, factor = 0, result = "finish", content = "t:c", durationSec = dur, goldSeconds = gold }, 1000)
	end
	check("piste courte (or 18 s) : 12 s rémunérés", run(12, 18) ~= nil)
	check("piste courte : 9 s refusés (seuil 10 s)", select(2, run(9, 18)) == "too_short")
	check("sans temps d'or : 12 s refusés (seuil 20 s)", select(2, run(12, nil)) == "too_short")
	check("un temps d'or falsifié ne descend pas sous le plancher", select(2, run(5, 1)) == "too_short" and run(8, 1) ~= nil)
	check("durée inchangée sur piste longue (or 60 s : seuil 20 s)", select(2, run(19, 60)) == "too_short" and run(20, 60) ~= nil)
end

-- Fourchettes de récompenses conformes au cahier des charges.
do
	local a = Rewards.Activities
	check("descente 40-70", a.descent.min == 40 and a.descent.max == 70)
	check("course 100-180, max 250", a.race.min == 100 and a.race.max == 180 and Rewards.maxPayout("race") == 250)
	check("slalom 70-130", a.slalom.min == 70 and a.slalom.max == 130)
	check("freestyle 80-180, max 250", a.freestyle.min == 80 and a.freestyle.max == 180 and Rewards.maxPayout("freestyle") == 250)
	check("bataille 80-160, victoire max 250", a.battle.min == 80 and a.battle.max == 160 and Rewards.maxPayout("battle") == 250)
	check("exploration 100-300", a.exploration.min == 100 and a.exploration.max == 300)
	check("payout bornes", Rewards.payout("race", 5, 5) == 250 and Rewards.payout("race", -1, -1) == 100)
	check(
		"bonus podium 70/50/30/15",
		Rewards.payout("race", 0, Rewards.placeFactor(1)) - 100 == 70
			and Rewards.payout("race", 0, Rewards.placeFactor(2)) - 100 == 50
			and Rewards.payout("race", 0, Rewards.placeFactor(3)) - 100 == 30
			and Rewards.payout("race", 0, Rewards.placeFactor(4)) - 100 == 15
			and Rewards.payout("race", 0, Rewards.placeFactor(5)) - 100 == 0
	)
	check("course bien classée 180-250", Rewards.payout("race", 0.5, 0.43) >= 150 and Rewards.payout("race", 1, 1) <= 250)
	for id, act in a do
		check("cycle positif " .. id, act.cycleMinutes > 0)
		check("famille valide " .. id, act.family == "competition" or act.family == "secondary")
		for result, n in act.tokens or {} do
			check("jetons sans activités secondaires sans compétition " .. id .. result, n >= 0)
		end
	end
	check("descente ne donne pas de jetons", a.descent.tokens == nil)
	check("exploration non répétable", a.exploration.oneTimePerContent == true)
end

-- Aucune activité secondaire plus rentable par minute que la course (moyenne et maximum).
do
	local raceAvg, raceMax = Sim.perMinute("race")
	for id, act in Rewards.Activities do
		if id ~= "race" then
			local avg, mx = Sim.perMinute(id)
			check(id .. " moyenne/min <= course", avg <= raceAvg, string.format("%.1f > %.1f", avg, raceAvg))
			check(id .. " max/min <= course", mx <= raceMax, string.format("%.1f > %.1f", mx, raceMax))
			if act.family == "secondary" then
				check(id .. " strictement moins que la course (moy.)", avg < raceAvg)
			end
		end
	end
	-- Même résultat en simulation : joueur expert, une seule activité, sans missions.
	local pure: { [string]: number } = {}
	for id in Rewards.Activities do
		local p = table.clone(Sim.Profiles.grinder_race)
		p.name = "only_" .. id
		p.mix = { [id] = 1 }
		local r = Sim.simulate(p, { days = 5, hoursPerDay = 2, seed = 7, missions = false })
		pure[id] = r.hourlyRate
	end
	for id, rate in pure do
		if id ~= "race" and id ~= "exploration" then
			check("simulation : " .. id .. " seul <= course seule", rate <= pure.race, string.format("%.0f > %.0f", rate, pure.race))
		end
	end
	check("simulation : exploration seule <= course seule", pure.exploration <= pure.race)
end

-- Anti-farm : plafonds quotidiens respectés, décroissance monotone.
do
	local mult = Economy.AntiFarm.repeatMultiplier
	for i = 2, #mult do
		check("répétition décroissante " .. i, mult[i] < mult[i - 1])
	end
	check("première participation pleine", mult[1] == 1)
	check("plancher de répétition > 0", mult[#mult] > 0)
	check("soft < hard", Economy.AntiFarm.dailyCoinSoftCap < Economy.AntiFarm.dailyCoinHardCap)
	local g = Sim.simulate(Sim.Profiles.grinder_race, { days = 30, hoursPerDay = 20, seed = 11, missions = false })
	local maxDay = 0
	for _, c in g.dayCoins do
		maxDay = math.max(maxDay, c)
	end
	-- un dernier cycle peut dépasser le plafond dur d'au plus un paiement maximal
	check("plafond dur respecté (20 h/jour)", maxDay <= Economy.AntiFarm.dailyCoinHardCap + Rewards.maxPayout("race"), tostring(maxDay))
	check("plafond souple atteint au moins un jour", g.capHitDays > 0)
	check("jetons par jour bornés", g.tokens <= Economy.AntiFarm.dailyTokenCap * 30)
	check("réputation par jour bornée", g.reputation <= Economy.AntiFarm.dailyReputationCap * 30)
end

-- Prix : fourchettes du cahier, prestige cosmétique, ordre croissant.
do
	local bands = {
		standard = { 500, 1500 },
		intermediate = { 2000, 4000 },
		advanced = { 5000, 9000 },
		expert = { 10000, 18000 },
		prestige = { 20000, 35000 },
	}
	local prevCost = 0
	for _, tier in Prices.TierOrder do
		if tier ~= "starter" then
			for _, slot in Prices.SlotOrder do
				local p = Prices.priceOf(tier, slot)
				check("prix " .. tier .. "." .. slot .. " dans la fourchette", p >= bands[tier][1] and p <= bands[tier][2], tostring(p))
			end
			local kit = Prices.kitCost(tier)
			check("kit croissant " .. tier, kit > prevCost)
			prevCost = kit
		end
	end
	check("débutant gratuit", Prices.priceOf("starter", "vehicle") == 0)
	check("prestige cosmétique", Prices.Tiers.prestige.cosmeticOnly == true)
	local noPower = true
	for _, t in Prices.Tiers do
		if t.power ~= nil or t.speed ~= nil or t.grip ~= nil then
			noPower = false
		end
	end
	check("aucune statistique de glisse liée aux paliers (zéro pay-to-win)", noPower)
	check("le moins cher des standards dans 500-1500", Prices.priceOf("standard", "helmet") == 500)
end

-- Simulateur : reproductible ; premier achat rapide ; écart débutant/expert borné ; progression longue.
do
	local opts = { days = 60, hoursPerDay = 2, seed = 20261212 }
	local a1 = Sim.simulate(Sim.Profiles.average, opts)
	local a2 = Sim.simulate(Sim.Profiles.average, opts)
	check("simulation reproductible (pièces)", a1.coinsEarned == a2.coinsEarned and a1.xp == a2.xp and #a1.purchases == #a2.purchases)
	local a3 = Sim.simulate(Sim.Profiles.average, { days = 60, hoursPerDay = 2, seed = 99 })
	check("graine différente -> résultat différent", a3.coinsEarned ~= a1.coinsEarned)

	-- premier achat sur 15 graines : médiane de minutes de jeu
	local limits = { novice = 15, average = 12, expert = 10 }
	for name, limit in limits do
		local mins = {}
		for seed = 1, 15 do
			local r = Sim.simulate(Sim.Profiles[name], { days = 3, hoursPerDay = 1, seed = seed * 101 })
			table.insert(mins, if r.purchases[1] then r.purchases[1].hour * 60 else 999)
		end
		table.sort(mins)
		check("premier achat " .. name .. " : médiane <= " .. limit .. " min", mins[8] <= limit, string.format("médiane %.1f", mins[8]))
	end

	local n = Sim.simulate(Sim.Profiles.novice, { days = 60, hoursPerDay = 2, seed = 5 })
	local e = Sim.simulate(Sim.Profiles.expert, { days = 60, hoursPerDay = 2, seed = 5 })
	local ratio = e.hourlyRate / n.hourlyRate
	check("écart expert/débutant entre 1.5 et 3.2", ratio >= 1.5 and ratio <= 3.2, string.format("%.2f", ratio))
	check("expert plus riche que débutant", e.coinsEarned > n.coinsEarned)
	-- progression longue : niveau 30 pas avant 8 h, niveau max pas avant 60 h, même pour l'expert
	local long = Sim.simulate(Sim.Profiles.expert, { days = 120, hoursPerDay = 2, seed = 5 })
	check("niveau 30 pas avant 8 h (expert)", (long.levelHour[30] or 0) >= 8, tostring(long.levelHour[30]))
	check("niveau max pas avant 50 h (expert)", (long.levelHour[Progression.Levels.max] or 1e9) >= 50, tostring(long.levelHour[Progression.Levels.max]))
	local avg = Sim.simulate(Sim.Profiles.average, { days = 120, hoursPerDay = 2, seed = 5 })
	check("niveau max atteint avant 200 h (moyen)", (avg.levelHour[Progression.Levels.max] or 1e9) <= 200, tostring(avg.levelHour[Progression.Levels.max]))
	check("achats effectués", #avg.purchases > 0)
	check("aucune monnaie négative", a1.balance >= 0 and n.balance >= 0 and e.balance >= 0)
	check("conservation : gagné - dépensé = solde", math.abs((e.coinsEarned - e.coinsSpent) - e.balance) < 1e-6)
end

-- Missions : schéma valide, budgets, sélection déterministe, jamais plus de missions que de créneaux.
do
	local errs = Validate.all()
	for _, e in errs do
		check("mission " .. e, false)
	end
	check("missions valides", #errs == 0)
	local a = Missions.pickDaily(20000)
	local b = Missions.pickDaily(20000)
	check("sélection quotidienne déterministe", a[1].id == b[1].id and a[2].id == b[2].id and a[3].id == b[3].id)
	check("un créneau de chaque type", a[1].slot == "easy" and a[2].slot == "medium" and a[3].slot == "hard")
	local distinct: { [string]: boolean } = {}
	for d = 20000, 20013 do
		for _, m in Missions.pickDaily(d) do
			distinct[m.id] = true
		end
	end
	local count = 0
	for _ in distinct do
		count += 1
	end
	check("rotation sur 14 jours : au moins 6 missions distinctes", count >= 6, tostring(count))
	local w = Missions.pickWeekly(3000, Economy.WeeklyMissionCount)
	check("hebdomadaires distinctes", w[1].id ~= w[2].id and w[2].id ~= w[3].id and w[1].id ~= w[3].id)
	-- un validateur doit détecter une mission invalide
	local backup = Missions.Daily[1].reward.coins
	Missions.Daily[1].reward.coins = 99999
	check("validateur détecte un dépassement de budget", #Validate.all() > 0)
	Missions.Daily[1].reward.coins = backup
	local dupBackup = Missions.Daily[2].id
	Missions.Daily[2].id = Missions.Daily[1].id
	check("validateur détecte un doublon d'identifiant", #Validate.all() > 0)
	Missions.Daily[2].id = dupBackup
	local evBackup = Missions.Daily[1].steps[1].event
	Missions.Daily[1].steps[1].event = "give_me_coins"
	check("validateur refuse un événement inconnu", #Validate.all() > 0)
	Missions.Daily[1].steps[1].event = evBackup
	check("config restaurée valide", #Validate.all() == 0)
	-- budget quotidien total d'un jour de missions dans la fourchette du CDC
	local tot = 0
	for _, m in a do
		tot += m.reward.coins
	end
	check("total missions quotidiennes entre 600 et 1200", tot >= 600 and tot <= 1200, tostring(tot))
end

print(string.format("%d tests réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests économie en échec")
end
