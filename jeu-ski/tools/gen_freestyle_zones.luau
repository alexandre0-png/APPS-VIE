-- Génère Config/FreestyleZones.luau : zones de concours de freestyle { id, trackId, spawns } au format de Competitions.Freestyle.Zones.
-- Usage : lune run tools/gen_freestyle_zones.luau (puis tests/freestyle_zones.luau). Les spawns viennent de TrackKit.park (ligne de départ, +3 studs).
local fs = require("@lune/fs")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local Registry = require("./lib/track_registry")

local out = {}
for _, t in ipairs(Registry.all()) do
	if t.park and not t.devOnly then
		local park = TrackKit.park(TrackKit.prepare(t, 2))
		local spawns = {}
		for _, p in ipairs(park.spawns) do
			table.insert(spawns, ("\t\t\t{ X = %.1f, Y = %.1f, Z = %.1f },"):format(p.X, p.Y, p.Z))
		end
		table.insert(out, ("\t{\n\t\tid = %q,\n\t\ttrackId = %q,\n\t\tspawns = {\n%s\n\t\t},\n\t},"):format(park.id, t.id, table.concat(spawns, "\n")))
	end
end
local src = [[
--!strict
-- Config/FreestyleZones : zones de concours de freestyle (snowparks). FICHIER GÉNÉRÉ par tools/gen_freestyle_zones.luau (ne pas éditer ;
-- tests/freestyle_zones.luau vérifie la cohérence). Format de Competitions.Freestyle.Zones : { id, spawns = { {X,Y,Z} } } (+ trackId).
-- `id` = nom de la part taguée FreestyleZone (ParkBuilder) = contenu de récompense « snowpark:<id> ». Liste PURE (aucune fonction).
-- À brancher par Compétitions : Freestyle.Zones = require(script.Parent.FreestyleZones).
return {
]] .. table.concat(out, "\n") .. "\n}\n"
fs.writeFile("src/ReplicatedStorage/Config/FreestyleZones.luau", src)
print(("FreestyleZones.luau généré : %d zone(s)"):format(#out))
