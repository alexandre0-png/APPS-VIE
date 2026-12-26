-- Tests RaceCore : chrono serveur, points de contrôle, portes, anti-triche, classement, cycle de vie.
local H = require("./lib/harness")
local F = require("./lib/race_fixture")
local RaceCore = require("../src/ServerScriptService/Competitions/RaceCore")
local TrackValidator = require("../src/ServerScriptService/Competitions/TrackValidator")

local v = F.v

local function finishAt(race, key, speed, startAt, x)
	-- attend au départ, puis court à vitesse constante
	race:sample(key, F.posAt(0, x), startAt - 1)
	local evs, t = F.drive(race, key, 0, 950, speed, startAt, 0.25, x)
	return evs, t
end

H.test("classique : chrono serveur interpolé au point d'arrivée, rang par temps", function()
	local race, goAt = F.started("classic", { "a", "b" })
	H.eq(goAt, 1005, "signal de départ = now + compte à rebours")
	race:update(1005)
	finishAt(race, "a", 40, goAt)
	finishAt(race, "b", 30, goAt)
	race:update(1100)
	local st = race:standings()
	H.eq(st[1].key, "a")
	H.eq(st[1].rank, 1)
	H.eq(st[2].rank, 2)
	-- arrivée à d = 900 - 12 = 888 studs ; 888/40 = 22.2 s ; 888/30 = 29.6 s (interpolation exacte sur la rampe)
	H.ok(math.abs(st[1].time - 22.2) < 0.02, "temps a = " .. st[1].time)
	H.ok(math.abs(st[2].time - 29.6) < 0.02, "temps b = " .. st[2].time)
end)

H.test("le temps ne dépend pas de la fréquence d'échantillonnage", function()
	local times = {}
	for _, dt in { 0.1, 0.25, 0.5, 1.0 } do
		local race, goAt = F.started("classic", { "a" })
		race:update(goAt)
		race:sample("a", F.posAt(0), goAt - 1)
		F.drive(race, "a", 0, 950, 40, goAt, dt)
		table.insert(times, race:standings()[1].time)
	end
	for _, t in times do
		H.ok(math.abs(t - times[1]) < 0.05, "écart de fréquence : " .. t .. " vs " .. times[1])
	end
end)

H.test("égalité exacte = même rang, puis rang suivant décalé", function()
	local race, goAt = F.started("classic", { "a", "b", "c" })
	race:update(goAt)
	finishAt(race, "a", 40, goAt)
	finishAt(race, "b", 40, goAt)
	finishAt(race, "c", 20, goAt)
	local st = race:standings()
	H.eq(st[1].rank, 1)
	H.eq(st[2].rank, 1, "égalité")
	H.eq(st[3].rank, 3)
end)

H.test("raccourci : sauter un point de contrôle empêche l'arrivée", function()
	local race, goAt = F.started("classic", { "a" })
	race:update(goAt)
	race:sample("a", F.posAt(0), goAt - 1)
	-- passe le point 1 normalement puis contourne le point 2 (x = 80, hors rayon 12) et file à l'arrivée
	F.drive(race, "a", 0, 300, 40, goAt, 0.25)
	local t = goAt + 300 / 40
	local evs = {}
	for d = 300, 950, 10 do
		t += 0.25
		for _, e in race:sample("a", v(d <= 330 and 0 or 80, 100 - d * 60 / 900, d), t) do
			table.insert(evs, e)
		end
	end
	H.eq(#F.find(evs, "finish"), 0, "pas d'arrivée")
	H.eq(race:runner("a").status, "running")
	H.eq(race:runner("a").cp, 1, "un seul point validé")
end)

H.test("téléportation : disqualification immédiate, aucun point de contrôle validé par le saut", function()
	local race, goAt = F.started("classic", { "a" })
	race:update(goAt)
	race:sample("a", F.posAt(0), goAt - 1)
	race:sample("a", F.posAt(10), goAt + 0.25)
	-- bond de 500 studs en 0,25 s à travers les deux points de contrôle
	local evs = race:sample("a", F.posAt(510), goAt + 0.5)
	H.eq(#F.find(evs, "checkpoint"), 0, "rien validé par le bond")
	H.eq(race:runner("a").cp, 0)
	H.eq(race:runner("a").status, "dq")
	H.eq(race:runner("a").reason, "implausible_movement")
end)

H.test("vitesse anormale : la référence n'avance pas (un saut ne devient jamais la base), tolérance limitée", function()
	local race, goAt = F.started("classic", { "a" })
	race:update(goAt)
	race:sample("a", F.posAt(0), goAt - 1)
	race:sample("a", F.posAt(10), goAt + 0.25)
	local before = race:runner("a").lastPos
	-- 120 studs en 0,25 s : trop rapide mais sous la distance de téléportation
	race:sample("a", F.posAt(130), goAt + 0.5)
	H.eq(race:runner("a").lastPos, before, "référence conservée")
	H.eq(race:runner("a").implausible, 1)
	H.eq(race:runner("a").status, "running")
	-- retour à une trajectoire plausible depuis l'ancienne référence : accepté
	race:sample("a", F.posAt(14), goAt + 0.75)
	H.eq(race:runner("a").status, "running")
	-- la tricherie répétée finit en disqualification, sans que les sauts avancent le coureur
	race:sample("a", F.posAt(140), goAt + 1.0)
	race:sample("a", F.posAt(270), goAt + 1.25)
	race:sample("a", F.posAt(400), goAt + 1.5)
	H.eq(race:runner("a").status, "dq")
	H.eq(race:runner("a").cp, 0)
end)

H.test("plancher de temps : un temps très inférieur au temps de référence est refusé", function()
	local track = F.track()
	track.race.parTime = { fast = 30, slow = 60 }
	local race, goAt = F.started("classic", { "a" }, { track = track })
	race:update(goAt)
	race:sample("a", F.posAt(0), goAt - 1)
	F.drive(race, "a", 0, 950, 90, goAt, 0.25) -- 9,9 s < 30 × 0,6
	H.eq(race:runner("a").status, "dq")
	H.eq(race:runner("a").reason, "impossible_time")
end)

H.test("correction AntiExploit pendant la course : légitime = sans effet, teleport = disqualification", function()
	local race, goAt = F.started("classic", { "a", "b" })
	race:update(goAt)
	race:sample("a", F.posAt(0), goAt - 1)
	race:sample("b", F.posAt(0), goAt - 1)
	race:reposition("a", F.posAt(5), goAt + 1, "server")
	H.eq(race:runner("a").implausible, 0)
	race:reposition("a", F.posAt(5), goAt + 2, "speed")
	H.eq(race:runner("a").implausible, 1)
	race:reposition("b", F.posAt(5), goAt + 2, "teleport")
	H.ok(race:runner("b").status ~= "dq", "une correction AntiExploit passe par le compteur, pas de DQ immédiate")
	H.eq(race:runner("b").implausible, 1)
	race:reposition("b", F.posAt(5), goAt + 3, "teleport")
	race:reposition("b", F.posAt(5), goAt + 4, "teleport")
	H.eq(race:runner("b").status, "dq", "3 corrections = disqualifié")
	-- dédoublonnage : un incident déjà compté par un échantillon n'est pas recompté par la correction qui le suit
	local race2 = F.started("classic", { "c" })
	race2:update(1005)
	race2:sample("c", F.posAt(0), 1004)
	race2:sample("c", F.posAt(10), 1005.25)
	race2:sample("c", F.posAt(130), 1005.5) -- anomalie de vitesse comptée
	race2:reposition("c", F.posAt(10), 1005.6, "speed")
	H.eq(race2:runner("c").implausible, 1, "même incident : compté une seule fois")
end)

H.test("clôture dès que tous ont abandonné, même pendant le compte à rebours", function()
	local race = F.started("classic", { "a", "b" })
	race:removeRunner("a")
	race:removeRunner("b")
	local evs = race:update(1001)
	H.eq(#F.find(evs, "closed"), 1)
	H.eq(race.phase, "closed")
end)

H.test("vitesse impossible soutenue : disqualifié", function()
	local race, goAt = F.started("classic", { "a" })
	race:update(goAt)
	race:sample("a", F.posAt(0), goAt - 1)
	F.drive(race, "a", 0, 950, 300, goAt, 0.25) -- 300 studs/s
	H.eq(race:runner("a").status, "dq")
	H.eq(race:runner("a").time, nil)
end)

H.test("vitesse maximale autorisée : jamais de faux positif", function()
	local race, goAt = F.started("classic", { "a" })
	race:update(goAt)
	race:sample("a", F.posAt(0), goAt - 1)
	F.drive(race, "a", 0, 950, 90, goAt, 0.25) -- limite = 75 × 1,25 = 93,75
	H.eq(race:runner("a").status, "finished", tostring(race:runner("a").reason))
end)

H.test("borne physique : temps de tronçon impossible rejeté (impossible_split)", function()
	local cfg = table.clone(F.cfg)
	cfg.SpeedSlack = 0.5 -- le validateur croit la piste deux fois plus lente que ce que tolère la plausibilité
	local race, goAt = F.started("classic", { "a" }, { cfg = cfg })
	race:update(goAt)
	race:sample("a", F.posAt(0), goAt - 1)
	F.drive(race, "a", 0, 950, 90, goAt, 0.25)
	H.eq(race:runner("a").status, "dq")
	H.eq(race:runner("a").reason, "impossible_split")
end)

H.test("trous d'échantillonnage : segment non raccordé, disqualification au-delà de la tolérance", function()
	local race, goAt = F.started("classic", { "a" })
	race:update(goAt)
	race:sample("a", F.posAt(0), goAt - 1)
	race:sample("a", F.posAt(20), goAt + 0.5)
	-- 5 s de silence : le segment est ignoré (aucun point de contrôle ne peut être validé grâce à lui)
	local evs = race:sample("a", F.posAt(320), goAt + 5.5)
	H.eq(#F.find(evs, "checkpoint"), 0)
	H.eq(race:runner("a").gaps, 1)
	for i = 1, 3 do
		race:sample("a", F.posAt(320 + i), goAt + 5.5 + i * 5)
	end
	H.eq(race:runner("a").status, "dq")
	H.eq(race:runner("a").reason, "too_many_gaps")
end)

H.test("horodatage non croissant et valeurs invalides : ignorés sans erreur", function()
	local race, goAt = F.started("classic", { "a" })
	race:update(goAt)
	race:sample("a", F.posAt(0), goAt - 1)
	race:sample("a", F.posAt(10), goAt + 0.25)
	H.eq(#race:sample("a", F.posAt(20), goAt + 0.25), 0, "même horodatage")
	H.eq(#race:sample("a", F.posAt(20), goAt + 0.1), 0, "horodatage reculé")
	H.eq(#race:sample("nobody", F.posAt(20), goAt + 2), 0, "coureur inconnu")
	H.eq(race:runner("a").status, "running")
	-- valeurs non finies : comptées comme infractions, jamais d'erreur, disqualification au-delà de la tolérance
	H.eq(#race:sample("a", v(0 / 0, 0, 0), goAt + 1), 0, "NaN")
	H.eq(#race:sample("a", v(math.huge, 0, 0), goAt + 1), 0, "infini")
	H.eq(race:runner("a").status, "running")
	local evs = race:sample("a", F.posAt(20), 0 / 0)
	H.eq(race:runner("a").status, "dq", "3e valeur invalide")
	H.eq(evs[1].reason, "invalid_sample")
	H.eq(race:runner("a").cp, 0)
end)

H.test("faux départ : pénalité ajoutée au temps", function()
	local race, goAt = F.started("classic", { "a" })
	race:sample("a", F.posAt(0), goAt - 2)
	local evs = race:sample("a", F.posAt(10), goAt - 0.5) -- 10 studs avant le signal
	H.eq(#F.find(evs, "false_start"), 1)
	race:update(goAt)
	race:sample("a", F.posAt(10), goAt + 0.01)
	F.drive(race, "a", 10, 950, 40, goAt + 0.01, 0.25)
	local r = race:runner("a")
	H.eq(r.status, "finished")
	H.eq(r.penalty, F.cfg.FalseStartPenalty)
	H.ok(math.abs(r.time - r.rawTime - 2) < 1e-6)
end)

H.test("départs individuels : chaque coureur est chronométré depuis son propre départ", function()
	local race = F.started("slalom", { "a", "b" }, { track = F.track({ gates = F.slalomGates(15) }) })
	local a, b = race:runner("a"), race:runner("b")
	H.eq(b.startAt - a.startAt, F.cfg.ModeRules.slalom.startInterval)
	race:update(a.startAt)
	for _, key in { "a", "b" } do
		local r = race:runner(key)
		race:sample(key, F.posAt(0), r.startAt - 1)
		F.drive(race, key, 0, 950, 40, r.startAt, 0.25)
	end
	H.ok(math.abs(a.time - b.time) < 0.05, "mêmes performances, mêmes temps malgré le décalage")
end)

-- Écart latéral lissé (jamais plus de 20 studs/s de déplacement latéral à 40 studs/s d'avance).
local function lane(d, offset, from, to, ramp)
	if d <= from then
		return 0
	elseif d < from + ramp then
		return offset * (d - from) / ramp
	elseif d <= to then
		return offset
	elseif d < to + ramp then
		return offset * (1 - (d - to) / ramp)
	end
	return 0
end

local function driveLane(race, key, startAt, laneFn)
	race:sample(key, v(laneFn(0), 100, 0), startAt - 1)
	local t, d = startAt, 0
	race:sample(key, v(laneFn(0), 100, 0), t)
	while d < 950 and race:runner(key).status == "running" do
		d += 10
		t += 0.25
		race:sample(key, v(laneFn(d), 100 - d * 60 / 900, d), t)
	end
end

H.test("slalom : portes franchies = aucune pénalité ; portes manquées = pénalité", function()
	local track = F.track({ gates = F.slalomGates(15), checkpoints = {} })
	local race, goAt = F.started("slalom", { "a", "b" }, { track = track })
	race:update(goAt)
	driveLane(race, "a", race:runner("a").startAt, function()
		return 0
	end)
	-- b : couloir décalé de 40 studs entre z = 140 et z = 260 -> portes z = 150, 200, 250 manquées
	driveLane(race, "b", race:runner("b").startAt, function(d)
		return lane(d, 40, 100, 260, 80)
	end)
	local a, b = race:runner("a"), race:runner("b")
	H.eq(a.status, "finished", tostring(a.reason))
	H.eq(a.gatesMissed, 0)
	H.eq(a.gatesPassed, 15)
	H.eq(a.penalty, 0)
	H.eq(b.status, "finished", tostring(b.reason))
	H.ok(b.gatesMissed >= 3 and b.gatesMissed <= 4, "portes manquées : " .. b.gatesMissed)
	H.eq(b.penalty, b.gatesMissed * F.cfg.MissedGatePenalty)
	H.ok(math.abs(b.time - (b.rawTime + b.penalty)) < 1e-6)
	H.eq(b.gatesPassed + b.gatesMissed, 15, "chaque porte est franchie ou manquée, jamais perdue")
	H.eq(race:standings()[1].key, "a", "a gagne grâce à l'absence de pénalité")
end)

H.test("slalom : au-delà de MaxMissedGates, disqualifié à l'arrivée", function()
	local track = F.track({ gates = F.slalomGates(15), checkpoints = {} })
	local race, goAt = F.started("slalom", { "a" }, { track = track })
	race:update(goAt)
	-- couloir à 60 studs de l'axe jusqu'à z = 700, retour sur l'axe pour l'arrivée : aucune porte franchie
	driveLane(race, "a", race:runner("a").startAt, function(d)
		return lane(d, 60, 20, 700, 130)
	end)
	local r = race:runner("a")
	H.eq(r.status, "dq", tostring(r.status))
	H.eq(r.reason, "too_many_missed_gates")
end)

H.test("slalom : une porte hors couloir ne se compense pas par une porte plus loin", function()
	local track = F.track({ gates = F.slalomGates(15), checkpoints = {} })
	local race, goAt = F.started("slalom", { "a" }, { track = track })
	race:update(goAt)
	driveLane(race, "a", race:runner("a").startAt, function(d)
		return lane(d, 40, 130, 170, 40) -- manque uniquement la porte z = 150 (et peut-être 200 selon la rampe)
	end)
	local r = race:runner("a")
	H.eq(r.status, "finished", tostring(r.reason))
	H.ok(r.gatesMissed >= 1 and r.gatesMissed <= 2, "manquées : " .. r.gatesMissed)
end)

H.test("cross sur 2 tours : l'arrivée ne compte qu'au dernier tour", function()
	local track = {
		id = "loop",
		race = {
			start = v(0, 100, 0),
			checkpoints = { { pos = v(0, 100, 200) } },
			finish = { pos = v(0, 100, 400) },
			laps = 2,
		},
	}
	local race, goAt = F.started("cross", { "a", "b" }, { track = track })
	race:update(goAt)
	local evs = {}
	local p = {}
	for d = 0, 400, 10 do
		table.insert(p, v(0, 100, d))
	end
	for d = 390, 0, -10 do -- retour vers le départ (boucle)
		table.insert(p, v(0, 100, d))
	end
	for d = 10, 410, 10 do
		table.insert(p, v(0, 100, d))
	end
	race:sample("a", v(0, 100, 0), goAt - 1)
	local t = goAt
	for _, pt in p do
		t += 0.25
		for _, e in race:sample("a", pt, t) do
			table.insert(evs, e)
		end
	end
	H.eq(#F.find(evs, "lap"), 1, "un passage de ligne de tour")
	H.eq(#F.find(evs, "finish"), 1, "une seule arrivée")
	local r = race:runner("a")
	H.eq(r.status, "finished", tostring(r.reason))
	H.eq(r.lap, 2)
end)

H.test("réapparition légitime : reposition n'est pas comptée comme téléportation", function()
	local race, goAt = F.started("classic", { "a" })
	race:update(goAt)
	race:sample("a", F.posAt(0), goAt - 1)
	F.drive(race, "a", 0, 100, 40, goAt, 0.25)
	local tNow = goAt + 100 / 40
	race:reposition("a", F.posAt(60), tNow + 0.25) -- retour à un point sûr, 40 studs en arrière
	race:sample("a", F.posAt(70), tNow + 0.5)
	H.eq(race:runner("a").implausible, 0)
	H.eq(race:runner("a").status, "running")
end)

H.test("cycle de vie : lobby, complet, doublon, retrait, minimum de coureurs", function()
	local race = F.newRace("classic")
	for i = 1, 12 do
		H.ok(race:addRunner("p" .. i))
	end
	local ok, err = race:addRunner("p13")
	H.ok(not ok)
	H.eq(err, RaceCore.Errors.Full)
	local ok2, err2 = race:addRunner("p1")
	H.eq(err2, RaceCore.Errors.Duplicate)
	H.ok(race:removeRunner("p3"))
	H.eq(race:runnerCount(), 11)
	H.eq(race:runner("p4").index, 3, "indices recompactés")
	local cross = F.newRace("cross")
	cross:addRunner("solo")
	local ok3, err3 = cross:start(0)
	H.ok(not ok3)
	H.eq(err3, RaceCore.Errors.NotEnough)
	local tt = F.newRace("time_trial")
	H.ok(tt:addRunner("a"))
	local ok4, err4 = tt:addRunner("b")
	H.eq(err4, RaceCore.Errors.Full, "contre-la-montre solo")
	H.eq(race:results(), nil, "pas de résultats avant la clôture")
end)

H.test("clôture : délai après le premier arrivant, DNF des autres, résultats figés", function()
	local race, goAt = F.started("classic", { "a", "b" })
	race:update(goAt)
	race:sample("a", F.posAt(0), goAt - 1)
	race:sample("b", F.posAt(0), goAt - 1)
	F.drive(race, "a", 0, 950, 40, goAt, 0.25)
	F.drive(race, "b", 0, 200, 40, goAt, 0.25)
	local first = race:runner("a").finishT
	H.eq(#race:update(first + 30), 0, "pas encore")
	local evs = race:update(first + F.cfg.CloseAfterFirstFinishSeconds + 1)
	H.eq(#F.find(evs, "closed"), 1)
	local res = race:results()
	H.eq(res[1].key, "a")
	H.eq(res[2].status, "dnf")
	H.eq(res[2].rank, nil)
	H.eq(res[1].trackId, "fixture")
	-- inscription ou échantillon après clôture : sans effet
	H.eq(#race:sample("b", F.posAt(300), first + 100), 0)
	H.ok(not race:addRunner("c"))
end)

H.test("clôture par durée maximale", function()
	local race, goAt = F.started("classic", { "a" })
	race:update(goAt)
	local evs = race:update(goAt + F.cfg.MaxRaceSeconds + 1)
	H.eq(#F.find(evs, "closed"), 1)
	H.eq(race:results()[1].status, "dnf")
	H.eq(race.closeReason, "timeout")
end)

H.test("abandon (départ du joueur) : DNF, la course continue pour les autres", function()
	local race, goAt = F.started("classic", { "a", "b" })
	race:update(goAt)
	race:removeRunner("a")
	H.eq(race:runner("a").status, "dnf")
	H.eq(race:runner("a").reason, "left")
	race:sample("b", F.posAt(0), goAt - 1)
	F.drive(race, "b", 0, 950, 40, goAt, 0.25)
	H.eq(race:runner("b").status, "finished")
	race:update(goAt + 100)
	H.eq(race.phase, "closed")
end)

H.test("validation de piste : erreurs explicites et modes disponibles", function()
	local geo, cfg = F.Geometry, F.cfg
	local noCp = F.track({ checkpoints = {} })
	local ok, errors = TrackValidator.validate(noCp, "classic", cfg, geo)
	H.ok(not ok)
	H.ok(string.find(errors[1], "anti%-raccourci"))
	H.ok(not TrackValidator.validate(F.track({ gates = F.slalomGates(2) }), "slalom", cfg, geo), "slalom < 3 portes")
	H.ok(not TrackValidator.validate({ id = "x" }, "classic", cfg, geo), "section race absente")
	H.ok(not TrackValidator.validate(F.track(), "inconnu", cfg, geo), "mode inconnu")
	local bad = F.track({ finish = { pos = { X = 0, Y = 0, Z = 0 / 0 } } })
	H.ok(not TrackValidator.validate(bad, "classic", cfg, geo), "arrivée NaN")
	local zeroGate = F.track({
		gates = { { a = { X = 0, Z = 0 }, b = { X = 0, Z = 0 } }, F.slalomGates(1)[1], F.slalomGates(1)[1] },
	})
	H.ok(not TrackValidator.validate(zeroGate, "slalom", cfg, geo), "porte de largeur nulle")
	local modes = TrackValidator.modesFor(F.track({ gates = F.slalomGates(10) }), cfg, geo)
	H.eq(#modes, 4)
	H.eq(#TrackValidator.modesFor(F.track(), cfg, geo), 3, "sans portes : pas de slalom")
	local r, e = RaceCore.new({
		geo = geo,
		plausibility = require("../src/ServerScriptService/AntiExploit/Plausibility"),
		validator = TrackValidator,
		cfg = cfg,
		limits = F.limits,
		track = noCp,
		mode = "classic",
	})
	H.eq(r, nil)
	H.ok(#e > 0)
end)

H.test("borne de temps minimale cohérente avec la vitesse maximale", function()
	local race = F.newRace("classic")
	-- 900 studs, trois rayons de 12 : (900 - 36)/(125 × 1,25) ≈ 5,5 s
	H.ok(race.minTime > 4.5 and race.minTime < 7, "minTime = " .. race.minTime)
end)

H.test("gel réseau : le coureur honnête repart sans disqualification ; le sauteur-immobile est limité par le compteur", function()
	-- honnête : position figée 0,8 s à 100 studs/s puis rattrapage, 1 seule infraction, puis arrivée
	local race, goAt = F.started("classic", { "a", "b" })
	race:update(goAt)
	race:sample("a", F.posAt(0), goAt - 1)
	local _, t = F.drive(race, "a", 0, 200, 100, goAt, 0.2)
	for i = 1, 3 do
		race:sample("a", F.posAt(200), t + 0.2 * i)
	end
	F.drive(race, "a", 280, 950, 100, t + 0.8, 0.2)
	H.eq(race:runner("a").status, "finished", tostring(race:runner("a").reason))
	H.ok(race:runner("a").implausible <= 1, "une seule infraction par épisode : " .. race:runner("a").implausible)
	-- tricheur : saute de 120 studs puis reste immobile (récupération), en boucle : jamais de crédit de segment, DQ au 3e saut
	race:sample("b", F.posAt(0), goAt - 1)
	local tt = goAt
	local d = 0
	for _ = 1, 4 do
		tt += 0.2
		d += 120
		race:sample("b", F.posAt(d), tt) -- saut
		tt += 0.2
		race:sample("b", F.posAt(d), tt) -- immobile : plausible entre échantillons -> récupération
		tt += 0.2
		race:sample("b", F.posAt(d), tt)
	end
	H.eq(race:runner("b").status, "dq")
	H.eq(race:runner("b").cp, 0, "aucun point de contrôle crédité par les sauts")
end)

H.test("arrivée : ordre, écart au premier et photo-finish", function()
	local race, goAt = F.started("classic", { "a", "b", "c" })
	race:update(goAt)
	local evsA = finishAt(race, "a", 40, goAt)
	local evsB = finishAt(race, "b", 39.9, goAt) -- ~0,06 s derrière
	local evsC = finishAt(race, "c", 30, goAt) -- ~7 s derrière
	local fa, fb, fc = F.find(evsA, "finish")[1], F.find(evsB, "finish")[1], F.find(evsC, "finish")[1]
	H.eq(fa.place, 1)
	H.eq(fa.gap, 0)
	H.ok(not fa.photo, "le premier n'est pas un photo-finish")
	H.eq(fb.place, 2)
	H.ok(fb.gap > 0 and fb.gap < F.cfg.PhotoFinishGap, "écart b = " .. fb.gap)
	H.ok(fb.photo, "b finit dans le mouchoir")
	H.eq(fc.place, 3)
	H.ok(fc.gap > 1 and not fc.photo, "c loin derrière")
end)

H.test("porte manquée : l'événement porte le cumul et la pénalité (sans bloquer la course)", function()
	local track = F.track({ gates = F.slalomGates(15), checkpoints = {} })
	local race, goAt = F.started("slalom", { "b" }, { track = track })
	race:update(goAt)
	local missed = {}
	local startAt = race:runner("b").startAt
	race:sample("b", F.posAt(0, 0), startAt - 1)
	-- reprise de driveLane avec capture des événements
	local lastD = 0
	for d = 0, 950, 10 do
		local x = lane(d, 40, 100, 260, 80)
		for _, e in race:sample("b", F.posAt(d, x), startAt + d / 40) do
			if e.type == "gate_missed" then
				table.insert(missed, e)
			end
		end
		lastD = d
	end
	H.ok(lastD > 0 and #missed >= 3, "portes manquées signalées : " .. #missed)
	H.eq(missed[1].penalty, F.cfg.MissedGatePenalty)
	H.eq(missed[1].missed, 1)
	H.eq(missed[#missed].missed, #missed, "cumul croissant")
	H.eq(race:runner("b").status, "finished", "la course continue malgré les portes manquées")
end)

H.test("placement sur la ligne : l'ancienne position renvoyée par le client (latence) n'est pas un faux départ", function()
	-- Le coureur glissait 250 studs plus bas quand le décompte commence : le serveur le place sur la ligne, mais lit encore
	-- son ancienne position tant que son client n'a pas pris en compte le placement.
	local race, goAt = F.started("classic", { "a" })
	local now = goAt - F.cfg.CountdownSeconds
	race:reposition("a", F.posAt(0), now)
	local evs = race:sample("a", F.posAt(250), now + 0.1) -- échantillon périmé
	H.eq(#F.find(evs, "false_start"), 0, "position périmée juste après le placement")
	H.eq(#F.find(race:sample("a", F.posAt(0), now + 0.3), "false_start"), 0, "arrivé sur la ligne")
	H.eq(race:runner("a").falseStart, false)
	-- une fois vu sur la ligne, tout écart avant le signal reste un faux départ (même dans la fenêtre)
	evs = race:sample("a", F.posAt(10), now + 0.6)
	H.eq(#F.find(evs, "false_start"), 1, "mouvement réel après avoir été vu sur la ligne")
	-- un client qui ignore le placement n'y gagne rien : passé le délai, l'écart compte
	local race2, goAt2 = F.started("classic", { "a" })
	local now2 = goAt2 - F.cfg.CountdownSeconds
	race2:reposition("a", F.posAt(0), now2)
	H.eq(#F.find(race2:sample("a", F.posAt(250), now2 + 0.2), "false_start"), 0)
	H.eq(#F.find(race2:sample("a", F.posAt(250), now2 + F.cfg.StartSettleSeconds + 0.1), "false_start"), 1, "toujours loin de la ligne après le délai")
end)

H.test("correction AntiExploit avant le signal : n'ouvre aucune fenêtre de départ anticipé sans pénalité", function()
	local race, goAt = F.started("classic", { "a" })
	race:reposition("a", F.posAt(0), goAt - F.cfg.CountdownSeconds)
	race:sample("a", F.posAt(0), goAt - 3)
	race:reposition("a", F.posAt(0), goAt - 1.4, "upward") -- correction provoquée par le tricheur
	H.eq(#F.find(race:sample("a", F.posAt(60), goAt - 0.9), "false_start"), 1, "l'avance prise compte tout de suite")
end)

H.test("avancer sous le seuil puis provoquer une correction : l'avance reste mesurée depuis la vraie ligne", function()
	local race, goAt = F.started("classic", { "a" })
	race:reposition("a", F.posAt(0), goAt - F.cfg.CountdownSeconds)
	race:sample("a", F.posAt(0), goAt - 4)
	race:sample("a", F.posAt(5.5), goAt - 3.5)
	race:reposition("a", F.posAt(5.5), goAt - 3, "upward")
	H.eq(#F.find(race:sample("a", F.posAt(11), goAt - 2.5), "false_start"), 1)
end)

H.finish("race")
