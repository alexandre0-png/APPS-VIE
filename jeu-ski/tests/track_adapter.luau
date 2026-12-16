-- Tests TrackRaceAdapter sur les pistes réelles de Config/Tracks (données Montagne) : une course simulée complète.
local H = require("./lib/harness")
local F = require("./lib/race_fixture")
local Adapter = require("../src/ServerScriptService/Competitions/TrackRaceAdapter")
local TrackValidator = require("../src/ServerScriptService/Competitions/TrackValidator")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local PisteTest = require("../src/ReplicatedStorage/Config/Tracks/PisteTest")

H.test("piste réelle : section race dérivée, modes classique/cross/contre-la-montre valides, slalom indisponible sans portes", function()
	local t = Adapter.prepare(PisteTest, TrackKit, F.cfg)
	H.ok(t, "préparée")
	H.eq(t.id, "piste_test")
	H.eq(#t.race.checkpoints, #PisteTest.checkpoints)
	H.ok(math.abs(t.race.start.Y - 300) < 1, "départ à la ligne de départ")
	H.ok(F.Geometry.dist(t.race.start, t.race.finish.pos) > 800)
	local modes = TrackValidator.modesFor(t, F.cfg, F.Geometry)
	table.sort(modes)
	H.eq(table.concat(modes, ","), "classic,cross,time_trial")
	H.eq(t.race.parTime.fast, PisteTest.medals.gold)
end)

H.test("piste réelle : un descendeur le long de l'axe termine, un raccourci direct est impossible", function()
	local t = Adapter.prepare(PisteTest, TrackKit, F.cfg)
	local prep = TrackKit.prepare(PisteTest)
	local race = F.newRace("time_trial", { track = t })
	race:addRunner("a")
	local _, goAt = race:start(1000)
	race:update(goAt)
	local function at(s)
		local p = TrackKit.pointAt(prep, s)
		return { X = p.x, Y = p.y, Z = p.z }
	end
	race:sample("a", at(0), goAt - 1)
	local s, tm = 0, goAt
	while s < prep.length + 20 and race:runner("a").status == "running" or s == 0 do
		s += 6
		tm += 0.2 -- 30 studs/s
		race:sample("a", at(math.min(s, prep.length + 20)), tm)
	end
	local r = race:runner("a")
	H.eq(r.status, "finished", tostring(r.reason))
	H.ok(r.time > 35 and r.time < 45, "temps ≈ longueur / 30 : " .. r.time)
	-- raccourci : ligne droite départ -> arrivée à vitesse plausible, sans passer par les points de contrôle
	local race2 = F.newRace("time_trial", { track = t })
	race2:addRunner("b")
	local _, go2 = race2:start(1000)
	race2:update(go2)
	race2:sample("b", at(0), go2 - 1)
	local a, f = t.race.start, t.race.finish.pos
	local tm2 = go2
	for i = 1, 100 do
		tm2 += 0.2
		race2:sample("b", { X = a.X + (f.X - a.X) * i / 100, Y = a.Y + (f.Y - a.Y) * i / 100, Z = a.Z + (f.Z - a.Z) * i / 100 }, tm2)
	end
	H.ok(race2:runner("b").status ~= "finished", "arrivée refusée sans les points de contrôle")
end)

H.test("piste avec portes déclarées : slalom disponible, portes sur la largeur de piste", function()
	local def = table.clone(PisteTest)
	def.gates = {}
	for i = 1, 6 do
		table.insert(def.gates, { s = 100 + i * 120, halfWidth = 10 })
	end
	local t = Adapter.prepare(def, TrackKit, F.cfg)
	H.eq(#t.race.gates, 6)
	H.ok(TrackValidator.validate(t, "slalom", F.cfg, F.Geometry))
	local bad = table.clone(PisteTest)
	bad.checkpoints = { { id = "x", s = 500 }, { id = "y", s = 300 } }
	local r, err = Adapter.toRace(bad, TrackKit, F.cfg)
	H.eq(r, nil)
	H.ok(err)
	H.eq(Adapter.toRace({ id = "z" }, TrackKit, F.cfg), nil)
end)

H.finish("track_adapter")
