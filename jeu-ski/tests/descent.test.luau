--!strict
-- Tests Lune du service Descent (descente libre et exploration) : logique pure DescentCore / ExplorationCore.
local Geometry = require("../src/ServerScriptService/Competitions/Geometry")
local DescentCore = require("../src/ServerScriptService/Descent/DescentCore")
local ExplorationCore = require("../src/ServerScriptService/Descent/ExplorationCore")
local DescentConfig = require("../src/ReplicatedStorage/Config/Descent")
local Exploration = require("../src/ReplicatedStorage/Config/Exploration")
local Limits = require("../src/ReplicatedStorage/Config/Limits")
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

-- Piste fictive rectiligne de 600 studs (axe Z), 2 points de contrôle, temps de référence rapide 30 s.
local track = {
	id = "piste_fixture",
	difficulty = "blue",
	race = {
		start = v(0, 100, 0),
		checkpoints = { { pos = v(0, 80, 200), radius = 20 }, { pos = v(0, 60, 400), radius = 20 } },
		finish = { pos = v(0, 40, 600), radius = 24 },
		parTime = { fast = 30, slow = 90 },
	},
}
local maxSpeed = Limits.Movement.GlideFallbackSpeed

local function newCore()
	return DescentCore.new({ geo = Geometry, tracks = { track }, cfg = DescentConfig, maxSpeed = maxSpeed })
end

-- Joue une descente à vitesse constante `speed` (studs/s) le long de l'axe Z, échantillons toutes les 0,5 s.
local function ride(core, key, speed: number, t0: number, allowedFn: ((number) -> boolean)?, zFrom: number?, zTo: number?)
	local events = {}
	local z, t = zFrom or -10, t0
	while z <= (zTo or 640) do
		local ev = core:sample(key, v(0, 100 - z / 10, z), t, if allowedFn then allowedFn(z) else true)
		if ev then
			table.insert(events, ev)
		end
		z += speed * 0.5
		t += 0.5
	end
	return events
end

do
	local evs = ride(newCore(), "p1", 20, 1000)
	check("descente complète : un seul événement", #evs == 1, tostring(#evs))
	check("événement : piste, durée, distance", evs[1] ~= nil and evs[1].trackId == "piste_fixture" and evs[1].durationSec > 25 and evs[1].distance > 590)
	check("durée plausible (~30 s à 20 studs/s)", evs[1] ~= nil and evs[1].durationSec >= 25 and evs[1].durationSec <= 40)
	check("trop rapide (temps < 0,9 x référence) : refusée", #ride(newCore(), "p2", 36, 1000) == 0)
	check("vitesse impossible (téléportation) : abandonnée", #ride(newCore(), "p3", maxSpeed * 4, 1000) == 0)
	-- point de contrôle manqué (contourné en douceur par le côté, à 100 studs de l'axe, sans téléportation) : aucune récompense
	local core = newCore()
	local missed = {}
	local z, t = -10, 1000
	while z <= 640 do
		local x = if z > 100 and z < 300 then 100 * math.sin((z - 100) / 200 * math.pi) else 0
		local ev = core:sample("p4", v(x, 100 - z / 10, z), t, true)
		if ev then
			table.insert(missed, ev)
		end
		z += 10
		t += 0.5
	end
	check("point de contrôle manqué : aucune récompense", #missed == 0)
	local straight = ride(newCore(), "p4b", 20, 1000)
	check("même parcours sans détour : récompensé (le test distingue les deux cas)", #straight == 1)
	-- remontée / match / zone NoGlide : descente abandonnée
	local blocked = ride(newCore(), "p5", 20, 1000, function(z)
		return not (z > 100 and z < 140)
	end)
	check("passage en remontée ou NoGlide : abandon", #blocked == 0)
	check("hors glisse : aucun événement", #ride(newCore(), "p6", 20, 1000, function()
		return false
	end) == 0)
	-- deux joueurs indépendants
	local shared = newCore()
	local a, b = ride(shared, "a", 20, 1000), ride(shared, "b", 20, 1000)
	check("joueurs indépendants", #a == 1 and #b == 1)
	-- relance au départ : la dernière descente compte
	local restart = newCore()
	ride(restart, "r", 20, 1000, nil, -10, 300)
	local again = ride(restart, "r", 20, 1100, nil, -10, 640)
	check("relance au départ : une seule récompense", #again == 1)
	-- données invalides
	local c = newCore()
	check("position NaN ignorée", c:sample("n", v(0 / 0, 0, 0), 1, true) == nil)
	check("temps non croissant ignoré", c:sample("n", v(0, 0, 0), 5, true) == nil and c:sample("n", v(0, 0, 1), 4, true) == nil)
	c:forget("n")
	check("forget", true)
	-- durée maximale
	local slow = ride(newCore(), "s", 0.5, 1000, nil, -10, 640)
	check("descente interminable (> MaxSeconds) : abandonnée", #slow == 0)
end

-- Exploration -----------------------------------------------------------------------------------------------------
do
	local pois = {
		{ id = "belvedere", pos = v(100, 50, 100), radius = 30, value = 0.5 },
		{ id = "lac", pos = v(500, 10, 500), value = 0.2 },
	}
	local visited: { [string]: boolean } = {}
	check("hors rayon : rien", ExplorationCore.find(Geometry, pois, 24, v(200, 50, 100), visited) == nil)
	local hit = ExplorationCore.find(Geometry, pois, 24, v(110, 50, 110), visited)
	check("dans le rayon : point trouvé", hit ~= nil and hit.id == "belvedere")
	visited.belvedere = true
	check("point déjà visité : ignoré", ExplorationCore.find(Geometry, pois, 24, v(110, 50, 110), visited) == nil)
	check("rayon par défaut", ExplorationCore.find(Geometry, pois, 24, v(510, 10, 510), visited) ~= nil)
	check("position invalide ignorée", ExplorationCore.find(Geometry, pois, 24, v(0 / 0, 0, 0), visited) == nil)
	-- données de la config réelle : points uniques, valeurs bornées, récompense d'exploration définie
	local seen: { [string]: boolean } = {}
	for _, poi in Exploration.List do
		check("POI " .. poi.id .. " unique", not seen[poi.id])
		seen[poi.id] = true
		check("POI " .. poi.id .. " valeur [0,1]", poi.value >= 0 and poi.value <= 1)
		check("POI " .. poi.id .. " clé de nom", type(poi.nameKey) == "string")
	end
	check("rayon par défaut positif", Exploration.DefaultRadius > 0)
	check("exploration : récompense unique par point", Rewards.Activities.exploration.oneTimePerContent == true)
end

-- Config -----------------------------------------------------------------------------------------------------------
do
	check("échantillonnage <= 1 s", DescentConfig.SampleInterval > 0 and DescentConfig.SampleInterval <= 1)
	check("rayon de départ positif", DescentConfig.StartRadius > 0)
	check("fraction de temps minimale dans ]0,1]", DescentConfig.MinTimeFraction > 0 and DescentConfig.MinTimeFraction <= 1)
	check("tolérance de vitesse >= 1", DescentConfig.SpeedTolerance >= 1)
end

print(string.format("%d tests réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests descente en échec")
end
