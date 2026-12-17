--!strict
-- Tests Lune du service Descent (descente libre et exploration) : logique pure DescentRewards / ExplorationCore.
local Geometry = require("../src/ServerScriptService/Competitions/Geometry")
local DescentRewards = require("../src/ServerScriptService/Descent/DescentRewards")
local Payout = require("../src/ServerScriptService/Progression/Payout")
local Economy = require("../src/ReplicatedStorage/Config/Economy")
local Missions = require("../src/ReplicatedStorage/Config/Missions")
local ExplorationCore = require("../src/ServerScriptService/Descent/ExplorationCore")
local DescentConfig = require("../src/ReplicatedStorage/Config/Descent")
local Exploration = require("../src/ServerScriptService/Descent/ExplorationPois")
local Rewards = require("../src/ReplicatedStorage/Config/Rewards")

local passed, failed = 0, 0
local function check(name: string, ok: boolean, detail: string?)
	if ok then
		passed += 1
	else
		failed += 1
		print("ÉCHEC : " .. name .. (if detail then " — " .. detail else ""))
	end
end

local function v(x: number, y: number, z: number)
	return { X = x, Y = y, Z = z }
end

-- Descente mesurée par la Glisse -> requête de récompense -------------------------------------------------------------
do
	local track = { id = "verte_prairie", difficulty = "green", night = false, race = { parTime = { fast = 18, slow = 70 } } }
	local summary = { trackId = "verte_prairie", distance = 700, durationSec = 40, valid = true, completed = true }
	local req = { activity = "descent", difficulty = 0.1, factor = 0.9, result = "finish", content = "verte_prairie", durationSec = 40, discipline = "ski", txId = "descent:g:1" }
	local job = DescentRewards.prepare(summary, req, track, false)
	check("descente valide : requête et événement", job ~= nil and job.req.activity == "descent" and job.event == "descent_finished")
	check("requête non modifiée sans record", job ~= nil and job.req.result == "finish" and job.req.factor == 0.9)
	check("l'original n'est pas modifié", req.result == "finish")
	check(
		"charge utile de la mission",
		job ~= nil and job.payload.difficulty == "green" and job.payload.distance == 700 and job.payload.trackId == "verte_prairie" and job.payload.night == false and job.payload.discipline == "ski"
	)
	local pb = DescentRewards.prepare(summary, req, track, true)
	check("record battu : résultat pb et facteur plein", pb ~= nil and pb.req.result == "pb" and pb.req.factor == 1)
	check("temps d'or de la piste transmis (seuil par piste)", job ~= nil and job.req.goldSeconds == 18)
	local partial = DescentRewards.prepare({ valid = true, trackId = "verte_prairie", distance = 350, durationSec = 9, goldSeconds = 9 }, req, track, false)
	check("descente partielle : temps d'or de la mesure (proportionnel)", partial ~= nil and partial.req.goldSeconds == 9)
	check("descente invalide : rien", DescentRewards.prepare({ valid = false }, req, track, false) == nil)
	check("sans requête (non récompensable) : rien", DescentRewards.prepare(summary, nil, track, false) == nil)
	check("piste inconnue : rien", DescentRewards.prepare(summary, req, nil :: any, false) == nil)
	local night = DescentRewards.prepare(summary, req, { id = "veillee", difficulty = "green", night = true }, false)
	check("piste nocturne : night transmis", night ~= nil and night.payload.night == true)
	check("événement connu de Config/Missions", Missions.Events[job.event] ~= nil)
	-- la requête passe Payout sans erreur et reste sous le plafond de la raison
	local paid = Payout.compute({ Rewards = Rewards, Economy = Economy }, Payout.newState(), pb.req, 1000000)
	check("Payout accepte la requête de descente (pb)", paid ~= nil and paid.reputation == Rewards.Activities.descent.reputation.pb)
	-- répétition : jetons et réputation réduits comme les pièces
	local st = Payout.newState()
	local race = { activity = "race", difficulty = 0, factor = 1, result = "win", content = "t:c", durationSec = 60 }
	local first = Payout.compute({ Rewards = Rewards, Economy = Economy }, st, race, 1000000)
	local second = Payout.compute({ Rewards = Rewards, Economy = Economy }, st, race, 1000060)
	local third = Payout.compute({ Rewards = Rewards, Economy = Economy }, st, race, 1000120)
	check(
		"jetons de répétition réduits",
		first.amounts.tokens == 5 and second.amounts.tokens == 4 and third.amounts.tokens == 3,
		string.format("%d %d %d", first.amounts.tokens, second.amounts.tokens, third.amounts.tokens)
	)
	check(
		"réputation de répétition réduite",
		first.reputation == 15 and second.reputation == 12 and third.reputation == 9,
		string.format("%d %d %d", first.reputation, second.reputation, third.reputation)
	)
end

-- Notification du joueur (DescentResult) ---------------------------------------------------------------------------
do
	local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")
	check("remote DescentResult déclarée, serveur -> client", Defs.Names.DescentResult == "DescentResult" and Defs.Definitions.DescentResult.direction == "s2c")
	local track = { id = "verte_prairie", difficulty = "green", race = { parTime = { fast = 18, slow = 70 } } }
	local summary = { trackId = "verte_prairie", distance = 700, durationSec = 40, valid = true }
	local req = { activity = "descent", difficulty = 0.1, factor = 0.9, result = "finish", content = "verte_prairie", durationSec = 40 }
	local job = DescentRewards.prepare(summary, req, track, true)
	local ok = DescentRewards.result(summary, job, { ok = true, granted = { coins = 120, xp = 72, tokens = 0, reputation = 1 } })
	check("descente payée : gains et record", ok ~= nil and ok.rewarded and ok.coins == 120 and ok.xp == 72 and ok.record and ok.reason == nil and ok.kind == "descent")
	check("charge utile sans table du client : discoveries vide", ok ~= nil and #ok.discoveries == 0 and ok.cooldownSec == 0)
	local rich = DescentRewards.result({ valid = true, trackId = "verte_prairie", distance = 702.4, durationSec = 38.46, avgSpeed = 18.3, maxSpeed = 31, tricksLanded = 2, trickScore = 450 }, job, {
		ok = true,
		granted = { coins = 120, xp = 72 },
		detail = { firstTime = 225, repeatMultiplier = 0.8 },
		progress = {
			level = 6,
			levelBefore = 5,
			xp = 400,
			xpIntoLevel = 12,
			xpIntoLevelBefore = 150,
			xpToNext = 200,
			rank = "beginner",
			levelsGained = { 6 },
			ranksReached = {},
			newLicenses = { "blue" },
		},
	})
	check(
		"récapitulatif : distance, durée, vitesses, figures, primes",
		rich ~= nil
			and rich.recap.distance == 702
			and rich.recap.durationSec == 38.4
			and rich.recap.avgSpeed == 18
			and rich.recap.maxSpeed == 31
			and rich.recap.tricks == 2
			and rich.recap.trickScore == 450
			and rich.recap.bonusFirstTime == 225
			and rich.recap.bonusRecord
			and rich.recap.repeatMultiplier == 0.8
	)
	check(
		"progression : niveau avant/après, XP, licences débloquées",
		rich ~= nil
			and rich.progress ~= nil
			and rich.progress.level == 6
			and rich.progress.levelBefore == 5
			and rich.progress.xpIntoLevel == 12
			and rich.progress.xpToNext == 200
			and rich.progress.newLicenses[1] == "blue"
			and rich.progress.levelsGained[1] == 6
	)
	local junk = DescentRewards.result(summary, job, { ok = true, granted = { coins = 5 }, progress = { level = 0 / 0, newLicenses = { {}, "red", 5 }, levelsGained = "x" } })
	check("progression aberrante assainie", junk ~= nil and junk.progress ~= nil and junk.progress.level == 0 and #junk.progress.newLicenses == 2 and #junk.progress.levelsGained == 0)
	local cd = DescentRewards.result({ valid = true, trackId = "verte_prairie", cooldownSec = 42.2 }, nil, nil)
	check("délai entre deux descentes : raison cooldown et secondes", cd ~= nil and cd.rewarded == false and cd.reason == "cooldown" and cd.cooldownSec == 42)
	check("descente valide sans requête (sous le seuil) : too_short", (DescentRewards.result(summary, nil, nil) or {}).reason == "too_short")
	check("simple fin de glisse invalide sans délai : pas de notification", DescentRewards.result({ valid = false }, nil, nil) == nil)
	local capped = DescentRewards.result(summary, job, { ok = true, granted = { coins = 0, xp = 0, tokens = 0, reputation = 0 } })
	check("plafond journalier : daily_cap", capped ~= nil and capped.rewarded == false and capped.reason == "daily_cap")
	check("échec du versement : error", (DescentRewards.result(summary, job, { ok = false, err = "write_failed" }) or {}).reason == "error")
	check("durée refusée par Payout : too_short", (DescentRewards.result(summary, job, { ok = false, err = "too_short" }) or {}).reason == "too_short")
	check("doublon (txId rejoué) : aucune notification", DescentRewards.result(summary, job, { ok = true, duplicate = true, granted = {} }) == nil)
	local weird = DescentRewards.result(summary, job, { ok = true, granted = { coins = 0 / 0, xp = -5, tokens = 1e12 } })
	check("valeurs aberrantes bornées (NaN, négatif, énorme)", weird ~= nil and weird.coins == 0 and weird.xp == 0 and weird.tokens == 1e5)
	check("raisons connues du client", DescentRewards.Reasons.cooldown and DescentRewards.Reasons.daily_cap and DescentRewards.Reasons.too_short)
	local d = DescentRewards.discovery({ id = "belvedere", nameKey = "poi.belvedere.name" }, { ok = true, granted = { coins = 150, xp = 90 } })
	check(
		"découverte de point d'intérêt",
		d ~= nil and d.kind == "poi" and d.rewarded and d.coins == 150 and d.discoveries[1].id == "belvedere" and d.discoveries[1].nameKey == "poi.belvedere.name"
	)
	check(
		"découverte non payée : aucune notification",
		DescentRewards.discovery({ id = "x" }, { ok = false }) == nil and DescentRewards.discovery({ id = "x" }, { ok = true, duplicate = true }) == nil
	)
	check("intervalle de notification positif", DescentConfig.NotifyMinInterval > 0)
end

-- Exploration -----------------------------------------------------------------------------------------------------
do
	local pois = {
		{ id = "belvedere", pos = v(100, 50, 100), radius = 30, value = 0.5 },
		{ id = "lac", pos = v(500, 10, 500), value = 0.2 },
	}
	local function tracker()
		return ExplorationCore.new({ geo = Geometry, maxSpeed = 100, speedTolerance = 1.5, confirmSamples = 2, defaultRadius = 24 })
	end
	-- marche d'approche : (x, z) d'arrivée par pas de 0,5 s
	local function walk(t, key, from, to, steps, visited, t0)
		local found
		for i = 0, steps do
			local f = i / steps
			local hit = t:sample(key, v(from[1] + (to[1] - from[1]) * f, 50, from[2] + (to[2] - from[2]) * f), t0 + i * 0.5, pois, visited)
			found = found or hit
		end
		return found
	end
	local visited: { [string]: boolean } = {}
	local t1 = tracker()
	local hit = walk(t1, "a", { 0, 100 }, { 100, 100 }, 10, visited, 100)
	check("entrée plausible puis 2 échantillons dans le rayon : découverte", hit ~= nil and hit.id == "belvedere")
	-- rester sur place ne redécouvre rien une fois marqué
	visited.belvedere = true
	check("point déjà visité : ignoré", walk(tracker(), "a2", { 0, 100 }, { 100, 100 }, 10, visited, 100) == nil)
	-- un seul échantillon dans le rayon : pas de découverte
	local t2 = tracker()
	t2:sample("b", v(0, 50, 100), 100, pois, {})
	check("un seul échantillon dans le rayon : rien", t2:sample("b", v(80, 50, 100), 100.5, pois, {}) == nil)
	-- téléportation directement dans le rayon puis immobilité : rien
	local t3 = tracker()
	local tele
	t3:sample("c", v(2000, 50, 2000), 100, pois, {})
	for i = 1, 6 do
		tele = tele or t3:sample("c", v(100, 50, 100), 100 + i * 0.5, pois, {})
	end
	check("téléportation dans le rayon puis immobilité : aucune découverte", tele == nil)
	-- téléportation de point en point : rien
	local t4 = tracker()
	local multi = {}
	local seq = { v(100, 50, 100), v(500, 10, 500), v(100, 50, 100), v(500, 10, 500) }
	local clock = 100
	for i = 1, #seq do
		for _ = 1, 4 do
			local h = t4:sample("d", seq[i], clock, pois, {})
			clock += 0.5
			if h then
				table.insert(multi, h.id)
			end
		end
	end
	check("téléportation de point en point : aucune découverte", #multi == 0, table.concat(multi, ","))
	-- téléportation verticale (même X/Z) pour entrer dans le rayon : refusée (vitesse 3D)
	local tv = tracker()
	local vert
	tv:sample("h", v(100, 600, 100), 100, pois, {})
	for i = 1, 6 do
		vert = vert or tv:sample("h", v(100, 50, 100), 100 + i * 0.5, pois, {})
	end
	check("téléportation verticale dans le rayon : aucune découverte", vert == nil)
	-- apparition dans le rayon (respawn) : pas de récompense sans entrée
	local t5 = tracker()
	local spawn
	for i = 0, 6 do
		spawn = spawn or t5:sample("e", v(110, 50, 110), 100 + i * 0.5, pois, {})
	end
	check("apparition dans le rayon sans entrée : rien", spawn == nil)
	-- sortie puis nouvelle entrée plausible : découverte
	local out
	local t6 = tracker()
	for i = 0, 6 do
		out = out or t6:sample("f", v(110, 50, 110), 100 + i * 0.5, pois, {})
	end
	out = out or walk(t6, "f", { 110, 110 }, { 300, 300 }, 20, {}, 110)
	out = out or walk(t6, "f", { 300, 300 }, { 110, 110 }, 20, {}, 125)
	check("sortie puis ré-entrée plausible : découverte", out ~= nil and out.id == "belvedere")
	check("position invalide ignorée", tracker():sample("g", v(0 / 0, 0, 0), 1, pois, {}) == nil)
	local tf = tracker()
	tf:forget("g")
	check("forget", true)
	-- données de la config réelle : points uniques, valeurs bornées, récompense d'exploration définie
	local seen: { [string]: boolean } = {}
	local total = 0
	for _, poi in Exploration.List do
		check("POI " .. poi.id .. " unique", not seen[poi.id])
		seen[poi.id] = true
		check("POI " .. poi.id .. " valeur [0,1]", poi.value >= 0 and poi.value <= 1)
		check("POI " .. poi.id .. " clé de nom", type(poi.nameKey) == "string")
		total += Rewards.payout("exploration", poi.value, 0)
	end
	check("rayon par défaut positif", Exploration.DefaultRadius > 0)
	check("exploration : récompense unique par point", Rewards.Activities.exploration.oneTimePerContent == true)
	check("exploration : total de la liste raisonnable (< prix d'un kit standard)", total < 5350, tostring(total))
	for _, m in Missions.Career do
		for _, step in m.steps do
			if step.event == "poi_discovered" then
				check("mission " .. m.id .. " atteignable (cible <= nombre de POI)", step.target <= #Exploration.List, step.target .. " > " .. #Exploration.List)
			end
		end
	end
	for _, m in Missions.Weekly do
		for _, step in m.steps do
			check("hebdomadaire " .. m.id .. " ne dépend pas de POI uniques", step.event ~= "poi_discovered")
		end
	end
end

-- Carnet de découvertes ---------------------------------------------------------------------------------------------
do
	local pois = {
		{ id = "a", nameKey = "poi.a", pos = v(1, 2, 3), value = 0, sector = "debutant" },
		{ id = "b", nameKey = "poi.b", pos = v(4, 5, 6), value = 1, category = "viewpoint" },
	}
	local function reward(value)
		return Rewards.payout("exploration", value, 0)
	end
	local book = ExplorationCore.book(pois, { a = true }, reward)
	check("carnet : totaux", book.total == 2 and book.found == 1)
	check("carnet : état par point", book.entries[1].discovered == true and book.entries[2].discovered == false)
	check("carnet : récompense annoncée (100 à 300)", book.entries[1].reward == 100 and book.entries[2].reward == 300)
	check("carnet : catégorie par défaut et explicite", book.entries[1].category == "spot" and book.entries[2].category == "viewpoint")
	check("carnet : nom et secteur masqués tant que non découvert", book.entries[2].nameKey == nil and book.entries[2].sector == nil)
	check("carnet : nom visible une fois découvert", book.entries[1].nameKey == "poi.a")
	do
		local fs = require("@lune/fs")
		local leaked = fs.isFile("src/ReplicatedStorage/Config/Exploration.luau")
		check("positions des points : fichier absent de ReplicatedStorage (serveur seul)", not leaked)
	end
	check("carnet : aucune position envoyée", book.entries[1].pos == nil and book.entries[2].pos == nil)
	local empty = ExplorationCore.book({}, {}, reward)
	check("carnet vide", empty.total == 0 and empty.found == 0 and #empty.entries == 0)
	local real = ExplorationCore.book(Exploration.List, {}, reward)
	check("carnet réel : tous les points listés", real.total == #Exploration.List and real.found == 0)
	local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")
	for _, name in { "RequestDiscoveries", "RequestStreak", "ClaimStreak" } do
		local d = Defs.Definitions[name]
		check("remote " .. name .. " : Function client -> serveur limitée, sans argument", d ~= nil and d.kind == "Function" and d.direction == "c2s" and d.rate ~= nil and #d.args == 0)
	end
	check("remote MissionReady : serveur -> client", Defs.Definitions.MissionReady ~= nil and Defs.Definitions.MissionReady.direction == "s2c")
end

-- Config -----------------------------------------------------------------------------------------------------------
do
	check("échantillonnage <= 1 s", DescentConfig.SampleInterval > 0 and DescentConfig.SampleInterval <= 1)
	check("confirmation >= 2 échantillons", DescentConfig.ConfirmSamples >= 2)
	check("délai de nouvel essai >= 10 s", DescentConfig.RetrySeconds >= 10)
end

print(string.format("%d tests réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests descente en échec")
end
