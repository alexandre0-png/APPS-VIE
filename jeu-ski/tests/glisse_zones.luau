-- Zones de piste Montagne (Config/Tracks, champ `zones`) lues par la glisse : type de neige dans la zone, rien
-- hors zone, règles d'intensité, robustesse, coût, et effet réel sur la vitesse (moteur de glisse).
local Terrain = require("./lib/Terrain")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Zones = require("../src/ReplicatedStorage/Modules/Glisse/GlisseZones")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local PisteTest = require("../src/ReplicatedStorage/Config/Tracks/PisteTest")
local V = Terrain.V

local passed, failed = 0, 0
local function check(name: string, cond: boolean, detail: any?)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name .. (if detail ~= nil then " -> " .. tostring(detail) else ""))
	end
end

-- 1. Règles d'intensité
check("deepSnow intense -> profonde", Zones.snowForZone(Config, { kind = "deepSnow", intensity = 0.9 }) == "profonde")
check("deepSnow léger -> poudreuse", Zones.snowForZone(Config, { kind = "deepSnow", intensity = 0.2 }) == "poudreuse")
check("deepSnow sans intensité -> poudreuse", Zones.snowForZone(Config, { kind = "deepSnow" }) == "poudreuse")
check("type de zone inconnu -> nil", Zones.snowForZone(Config, { kind = "lava", intensity = 1 }) == nil)
for kind, rules in Config.trackZones do
	for _, r in rules do
		check("règle " .. kind .. " -> neige existante", Config.snowTypes[r.snow] ~= nil, r.snow)
	end
end

-- 2. Zone réelle de piste_test
local zs = Zones.new(Config, TrackKit, { PisteTest })
local prep = TrackKit.prepare(PisteTest)
local zone
for _, z in PisteTest.zones do
	if z.kind == "deepSnow" then
		zone = z
	end
end
check("piste_test a une zone deepSnow", zone ~= nil)
local expected = Zones.snowForZone(Config, zone)
local function at(s, lat)
	local p = TrackKit.worldPoint(prep, s, lat)
	return Zones.snowAt(zs, p.x, p.z)
end
local sm, lm = (zone.s0 + zone.s1) / 2, (zone.lat0 + zone.lat1) / 2
check("centre de zone -> " .. tostring(expected), at(sm, lm) == expected, at(sm, lm))
check("coins intérieurs de la zone", at(zone.s0 + 1, zone.lat0 + 0.5) == expected and at(zone.s1 - 1, zone.lat1 - 0.5) == expected)
check("avant la zone -> nil", at(zone.s0 - 10, lm) == nil)
check("après la zone -> nil", at(zone.s1 + 10, lm) == nil)
check("de l'autre côté de l'axe -> nil", at(sm, -lm) == nil)
check("au-delà du bord latéral -> nil", at(sm, zone.lat1 + 6) == nil)
check("coordonnées NaN -> nil", Zones.snowAt(zs, 0 / 0, 0) == nil)
local empty = Zones.new(Config, TrackKit, {})
check("aucune piste -> nil", Zones.snowAt(empty, 0, 0) == nil)
local broken = Zones.new(Config, TrackKit, { { id = "x", zones = { { kind = "deepSnow", s0 = 0, s1 = 1, lat0 = 0, lat1 = 1 } } } })
check("piste invalide ignorée sans erreur", #broken.entries == 0)

-- 3. Coût : 20 000 lectures hors zone (cas courant) et 2 000 dans la zone
local t0 = os.clock()
local p0 = TrackKit.worldPoint(prep, 200, 0)
for i = 1, 20000 do
	Zones.snowAt(zs, p0.x + (i % 7), p0.z)
end
local outside = (os.clock() - t0) / 20000 * 1e6
local pz = TrackKit.worldPoint(prep, sm, lm)
t0 = os.clock()
for i = 1, 2000 do
	Zones.snowAt(zs, pz.x + (i % 3) * 0.1, pz.z)
end
local inside = (os.clock() - t0) / 2000 * 1e6
print(string.format("coût GlisseZones.snowAt : hors zone %.2f µs, dans la zone %.1f µs", outside, inside))
check("hors zone : rejet rapide (< 5 µs)", outside < 5, outside)
check("dans la zone : < 500 µs (raycasts ≤ 4 par image)", inside < 500, inside)

-- 4. Effet sur la glisse : même pente, neige du matériau (damée) vs neige imposée par la zone
local function slopeWith(snow)
	local t = math.tan(math.rad(16))
	return Terrain.fromHeight(Config, function(_, z)
		return t * z
	end, function()
		return snow
	end)
end
local function speedAfter(disc, snow)
	local sample = slopeWith(snow)
	local ctx = Physics.newContext(Config, V, disc)
	local g = sample(V.new(0, 0, 0))
	local s = Physics.newState(ctx, g.position, 0)
	s.grounded, s.normal = true, g.normal
	for _ = 1, 360 do
		Physics.step(ctx, s, { steer = 0, tuck = 0, brake = 0, jump = false }, sample, 1 / 60)
	end
	return s.speed
end
local vDamee, vZone = speedAfter("ski", "damee"), speedAfter("ski", expected)
check("ski ralenti dans la zone de neige profonde", vZone < vDamee - 5, vDamee .. " -> " .. vZone)
check("snowboard moins ralenti que le ski dans la zone", speedAfter("snowboard", expected) > vZone)

print(string.format("glisse_zones : %d réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests en échec")
end
