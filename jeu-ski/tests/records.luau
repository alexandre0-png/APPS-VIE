-- Tests Records (personnel / jour / semaine, classements) et RaceRewards (plan de récompenses, idempotence, anti-farm).
local H = require("./lib/harness")
local F = require("./lib/race_fixture")
local Records = require("../src/ServerScriptService/Competitions/Records")
local RaceRewards = require("../src/ServerScriptService/Competitions/RaceRewards")
local Rewards = require("../src/ReplicatedStorage/Config/Rewards")
local Competitions = require("../src/ReplicatedStorage/Config/Competitions")

local DAY = 86400
-- lundi 2026-12-07 00:00 UTC
local MONDAY = 1796601600

H.test("semaine du lundi : indices de jour et de semaine", function()
	H.eq(Records.weekIndex(MONDAY), Records.weekIndex(MONDAY + 6 * DAY + 86399), "lundi..dimanche = même semaine")
	H.eq(Records.weekIndex(MONDAY + 7 * DAY), Records.weekIndex(MONDAY) + 1, "lundi suivant")
	H.eq(Records.weekIndex(MONDAY - 1), Records.weekIndex(MONDAY) - 1, "dimanche précédent")
	H.eq(Records.dayIndex(MONDAY + 86399), Records.dayIndex(MONDAY))
	H.eq(Records.dayIndex(MONDAY + 86400), Records.dayIndex(MONDAY) + 1)
end)

H.test("record personnel : seul un temps meilleur remplace, les périodes se réinitialisent", function()
	local book = {}
	local r1 = Records.submit(book, "t", "classic", 30.5, MONDAY + 100)
	H.ok(r1.accepted and r1.isPersonalBest and r1.isDayBest and r1.isWeekBest)
	local r2 = Records.submit(book, "t", "classic", 31, MONDAY + 200)
	H.ok(r2.accepted and not r2.isPersonalBest and not r2.isDayBest)
	H.eq(r2.previousBest, 30.5)
	-- lendemain, plus lent que le record mais premier de son jour
	local r3 = Records.submit(book, "t", "classic", 33, MONDAY + DAY + 5)
	H.ok(not r3.isPersonalBest and r3.isDayBest and not r3.isWeekBest, "record du jour, pas de la semaine (30,5 déjà)")
	-- semaine suivante
	local r4 = Records.submit(book, "t", "classic", 40, MONDAY + 7 * DAY + 5)
	H.ok(r4.isWeekBest and r4.isDayBest and not r4.isPersonalBest)
	local cur = Records.currentBest(book, "t", "classic", MONDAY + 7 * DAY + 10)
	H.eq(cur.best, 30.5)
	H.eq(cur.day, 40)
	H.eq(cur.week, 40)
	H.eq(Records.currentBest(book, "t", "classic", MONDAY + 30 * DAY).day, nil, "période passée : plus de record courant")
	H.eq(Records.currentBest(book, "x", "classic", MONDAY), nil)
end)

H.test("modes et pistes séparés ; temps invalides rejetés sans modifier le carnet", function()
	local book = {}
	Records.submit(book, "t", "classic", 30, MONDAY)
	Records.submit(book, "t", "slalom", 45, MONDAY)
	H.eq(book["t:classic"].best, 30)
	H.eq(book["t:slalom"].best, 45)
	for _, bad in { 0, -1, 0 / 0, math.huge, 90000 } do
		local r = Records.submit(book, "t", "classic", bad, MONDAY)
		H.ok(not r.accepted, "rejeté : " .. tostring(bad))
	end
	H.eq(book["t:classic"].best, 30)
	H.ok(not Records.submit(nil, "t", "classic", 10, MONDAY).accepted)
	local capped = Records.submit({}, "t", "classic", 700, MONDAY, 600)
	H.ok(not capped.accepted, "au-delà de la durée maximale")
end)

H.test("classement : tri, amélioration seule, taille bornée, égalités stables", function()
	local b = Records.newBoard(3)
	H.eq(b:submit("p1", 30), 1)
	H.eq(b:submit("p2", 28), 1)
	H.eq(b:submit("p3", 35), 3)
	H.eq(b:submit("p3", 40), 3, "temps moins bon ignoré")
	H.eq(b:submit("p4", 31), 3, "p4 entre, p3 sort")
	H.eq(b:rankOf("p3"), nil)
	H.eq(#b.entries, 3)
	H.eq(b:submit("p1", 20), 1, "amélioration")
	local top = b:top(10)
	H.eq(#top, 3)
	H.eq(top[1].key, "p1")
	H.eq(top[2].key, "p2")
	H.eq(b:submit("p5", 99), nil, "hors du classement")
	local t2 = Records.newBoard(5)
	t2:submit("b", 10)
	t2:submit("a", 10)
	H.eq(t2:top(2)[1].key, "a", "égalité : ordre alphabétique stable")
end)

H.test("registre : classements jour et semaine remis à zéro au changement de période", function()
	local reg = Records.newRegistry(10)
	local r = reg.submit("t", "classic", "p1", 30, MONDAY)
	H.eq(r.dayRank, 1)
	H.eq(r.weekRank, 1)
	reg.submit("t", "classic", "p2", 29, MONDAY + 10)
	H.eq(reg.submit("t", "classic", "p3", 35, MONDAY + 20).dayRank, 3)
	local r2 = reg.submit("t", "classic", "p3", 35, MONDAY + DAY + 20)
	H.eq(r2.dayRank, 1, "nouveau jour : classement vide")
	H.eq(r2.weekRank, 3, "même semaine")
	local r3 = reg.submit("t", "classic", "p3", 35, MONDAY + 7 * DAY)
	H.eq(r3.weekRank, 1, "nouvelle semaine")
end)

local function result(key, rank, status, time)
	return { key = key, rank = rank, status = status or "finished", time = time or 30 + (rank or 0) }
end

H.test("plan de course multi-joueurs : qualité par rang, podium, DNF/DQ exclus", function()
	local res = {
		result("a", 1),
		result("b", 2),
		result("c", 3),
		result("d", 4),
		{ key = "e", status = "dnf" },
		{ key = "f", status = "dq", reason = "implausible_movement" },
	}
	local plans, skipped = RaceRewards.plan(res, { cfg = F.cfg, mode = "classic", raceId = "R9", now = MONDAY })
	H.eq(#plans, 4)
	H.eq(#skipped, 2)
	H.eq(plans[1].rewardKey, "race")
	H.eq(plans[1].result, "win")
	H.eq(plans[3].result, "podium")
	H.eq(plans[4].result, "finish")
	H.eq(plans[1].quality, 1)
	H.eq(plans[4].quality, 0)
	H.ok(plans[2].quality > plans[3].quality)
	H.eq(plans[1].txId, "race:R9:a")
	H.eq(skipped[1].reason, "dnf")
	H.eq(skipped[2].reason, "dq")
end)

H.test("podium refusé si le peloton d'arrivée est trop petit", function()
	local plans = RaceRewards.plan({ result("a", 1), result("b", 2) }, { cfg = F.cfg, mode = "classic", raceId = "R", now = 0 })
	H.eq(plans[1].result, "finish", "2 arrivants < MinFieldForPodium")
	-- duel : traité comme solo (qualité plafonnée, aucun rang transmis : pas de bonus de victoire entre complices)
	H.ok(plans[1].quality <= F.cfg.Reward.SoloQualityCap)
	H.eq(plans[1].rank, nil)
	H.ok(plans[1].solo)
end)

H.test("course solo : qualité plafonnée, délai entre récompenses, record personnel débloque", function()
	local race = { parTime = { fast = 20, slow = 60 } }
	local res = { result("a", 1, "finished", 20) }
	local opts = { cfg = F.cfg, mode = "time_trial", race = race, raceId = "S1", now = 5000, lastReward = {} }
	local plans = RaceRewards.plan(res, opts)
	H.eq(#plans, 1)
	H.eq(plans[1].quality, F.cfg.Reward.SoloQualityCap, "temps parfait plafonné")
	opts.lastReward = { a = 5000 - 10 }
	local plans2, skipped2 = RaceRewards.plan(res, opts)
	H.eq(#plans2, 0)
	H.eq(skipped2[1].reason, "cooldown")
	opts.personalBest = { a = true }
	H.eq(#RaceRewards.plan(res, opts), 1, "record personnel : récompense malgré le délai")
	opts.personalBest, opts.lastReward = nil, { a = 5000 - F.cfg.Reward.SoloCooldownSeconds - 1 }
	H.eq(#RaceRewards.plan(res, opts), 1, "délai écoulé")
	-- course classique à un seul inscrit = solo
	local lone = RaceRewards.plan({ result("a", 1, "finished", 40) }, { cfg = F.cfg, mode = "classic", raceId = "S2", now = 0 })
	H.ok(lone[1].quality <= F.cfg.Reward.SoloQualityCap)
	-- sans temps de référence
	local nopar = RaceRewards.plan(res, { cfg = F.cfg, mode = "time_trial", raceId = "S3", now = 0 })
	H.eq(nopar[1].quality, 0.5)
end)

H.test("identifiant d'idempotence ≤ 64 caractères et stable", function()
	local id = RaceRewards.txId(string.rep("x", 80), "u_123456789")
	H.ok(#id <= 64)
	H.eq(RaceRewards.txId("R1", "u_5"), RaceRewards.txId("R1", "u_5"))
	H.ok(RaceRewards.txId("R1", "u_5") ~= RaceRewards.txId("R2", "u_5"))
end)

H.test("config : toutes les clés de récompense des modes existent dans Config/Rewards", function()
	for mode, rules in Competitions.Race.ModeRules do
		H.ok(Rewards.Activities[rules.rewardKey], mode .. " : clé " .. tostring(rules.rewardKey))
	end
	local b = Competitions.Battle.Reward
	H.ok(Rewards.Activities[b.RewardKey])
	H.ok(Rewards.Activities[b.WinRewardKey])
end)

H.test("temps intermédiaires : conservés avec le record personnel, validés, jamais écrasés par un temps plus lent", function()
	local book = {}
	H.ok(Records.submit(book, "t", "classic", 30, MONDAY, nil, { 10, 20, 29.5 }).isPersonalBest)
	H.eq(Records.referenceSplits(book, "t", "classic")[2], 20)
	Records.submit(book, "t", "classic", 35, MONDAY + 5, nil, { 12, 24, 34 })
	H.eq(Records.referenceSplits(book, "t", "classic")[2], 20, "un temps plus lent ne remplace pas la référence")
	Records.submit(book, "t", "classic", 28, MONDAY + 10, nil, { 9, 19, 27 })
	H.eq(Records.referenceSplits(book, "t", "classic")[3], 27, "meilleur temps : nouvelle référence")
	-- listes invalides rejetées (décroissante, NaN, au-delà du temps final, trop longue) : record gardé, sans référence
	for _, bad in { { 5, 3 }, { 0 / 0 }, { 99 }, {}, "x" } do
		local b2 = {}
		H.ok(Records.submit(b2, "t", "classic", 30, MONDAY, nil, bad).isPersonalBest)
		H.eq(Records.referenceSplits(b2, "t", "classic"), nil)
	end
	local long = {}
	for i = 1, 40 do
		long[i] = i * 0.5
	end
	H.eq(Records.cleanSplits(long, 100), nil, "plus de 32 entrées")
	H.eq(Records.referenceSplits(nil, "t", "classic"), nil)
end)

H.finish("records")
