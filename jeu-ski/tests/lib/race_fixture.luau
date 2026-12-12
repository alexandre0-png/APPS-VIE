-- Fixture de course : piste de test, usine RaceCore et pilote de coureur (échantillons serveur simulés).
local Geometry = require("../../src/ServerScriptService/Competitions/Geometry")
local Plausibility = require("../../src/ServerScriptService/AntiExploit/Plausibility")
local TrackValidator = require("../../src/ServerScriptService/Competitions/TrackValidator")
local RaceCore = require("../../src/ServerScriptService/Competitions/RaceCore")
local Competitions = require("../../src/ReplicatedStorage/Config/Competitions")
local Limits = require("../../src/ReplicatedStorage/Config/Limits")

local F = {}
F.Geometry = Geometry
F.cfg = Competitions.Race
F.limits = Limits.Movement

local function v(x, y, z)
	return { X = x, Y = y, Z = z }
end
F.v = v

-- Piste droite de 900 studs le long de +Z : départ (0,100,0), contrôles à 300 et 600, arrivée à 900.
function F.track(extra)
	local t = {
		id = "fixture",
		race = {
			start = v(0, 100, 0),
			checkpoints = { { pos = v(0, 80, 300) }, { pos = v(0, 60, 600) } },
			finish = { pos = v(0, 40, 900) },
			gates = {},
			laps = 1,
			parTime = { fast = 20, slow = 60 },
		},
	}
	if extra then
		for k, val in extra do
			t.race[k] = val
		end
	end
	return t
end

-- Portes de slalom tous les 50 studs en Z (de 100 à 800), largeur 20 centrée sur x = 0, y = hauteur de piste.
function F.slalomGates(count)
	local gates = {}
	for i = 1, count do
		local z = 100 + (i - 1) * 50
		gates[i] = { a = { X = -10, Z = z }, b = { X = 10, Z = z }, y = 100 - z * 60 / 900 }
	end
	return gates
end

function F.newRace(mode, opts)
	opts = opts or {}
	local race, errors = RaceCore.new({
		geo = Geometry,
		plausibility = Plausibility,
		validator = TrackValidator,
		cfg = opts.cfg or F.cfg,
		limits = opts.limits or F.limits,
		track = opts.track or F.track(),
		mode = mode,
		raceId = opts.raceId or "R1",
	})
	assert(race, table.concat(errors or {}, "; "))
	return race
end

-- Position sur le chemin droit à distance d (studs depuis le départ, le long de +Z), y interpolé de 100 à 40.
function F.posAt(d, x)
	return v(x or 0, 100 - d * 60 / 900, d)
end

-- Fait avancer un coureur à vitesse constante sur la piste droite. Retourne tous les événements.
-- from/to : distances (studs). t0 : horloge serveur au point `from`. dt : intervalle d'échantillonnage.
function F.drive(race, key, from, to, speed, t0, dt, x)
	dt = dt or 0.25
	local events = {}
	local d, t = from, t0
	local function push(evs)
		for _, e in evs do
			table.insert(events, e)
		end
	end
	push(race:sample(key, F.posAt(d, x), t))
	while d < to do
		local step = math.min(speed * dt, to - d)
		local stepT = step / speed
		d += step
		t += stepT
		push(race:sample(key, F.posAt(d, x), t))
	end
	return events, t
end

function F.find(events, kind)
	local out = {}
	for _, e in events do
		if e.type == kind then
			table.insert(out, e)
		end
	end
	return out
end

-- Prépare une course : inscrit les coureurs, démarre à t = 1000 et passe en phase course.
function F.started(mode, keys, opts)
	local race = F.newRace(mode, opts)
	for _, k in keys do
		assert(race:addRunner(k))
	end
	local ok, goAt = race:start(1000)
	assert(ok, tostring(goAt))
	return race, goAt
end

return F
