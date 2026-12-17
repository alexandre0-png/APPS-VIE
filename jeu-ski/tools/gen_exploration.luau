-- Génère Descent/ExplorationPois.luau (points d'intérêt posés sur le sol réel du champ composite). Usage : lune run tools/gen_exploration.luau
local fs = require("@lune/fs")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local WorldField = require("../src/ReplicatedStorage/Shared/WorldField")
local Registry = require("./lib/track_registry")
local Entries = require("./lib/world_entries")
local Sites = require("./lib/exploration_sites")

local entries = Entries.build()
local byId: { [string]: any } = {}
for _, t in ipairs(Registry.all()) do
	byId[t.id] = t
end
local out = {}
for _, s in ipairs(Sites) do
	local x, z = s.x, s.z
	if s.kind == "track" then
		local p = TrackKit.prepare(byId[s.track], 2)
		local w = TrackKit.worldPoint(p, s.s, s.lateral)
		x, z = w.x, w.z
	end
	local h = WorldField.heightAt(entries, x, z) :: number
	table.insert(
		out,
		("\t{ id = %q, nameKey = %q, pos = { X = %.0f, Y = %.1f, Z = %.0f }, radius = 24, value = %.2f, sector = %q },"):format(s.id, "poi." .. s.id .. ".name", x, h + 3, z, s.value, s.sector)
	)
end
local src = [[
--!strict
-- Descent/ExplorationPois : points d'intérêt à découvrir (récompense d'exploration unique par point, via Progression).
-- Positions : session Montagne (FICHIER GÉNÉRÉ par tools/gen_exploration.luau, sol réel du champ composite + 3 studs ; ne pas éditer à la main,
-- tests/exploration.luau vérifie la cohérence). Économie fixe seulement `value`.
-- Entrée : { id, nameKey, pos = { X, Y, Z } (studs), radius, value [0,1] (0 = 100 pièces, 1 = 300 pièces), sector? }.
local Exploration = {}

Exploration.DefaultRadius = 24 -- studs, découverte quand le joueur est à moins de ce rayon
Exploration.List = {
]] .. table.concat(out, "\n") .. [[

} :: { { id: string, nameKey: string, pos: { X: number, Y: number, Z: number }, radius: number?, value: number, sector: string? } }

return Exploration
]]
fs.writeFile("src/ServerScriptService/Descent/ExplorationPois.luau", src)
print(("Exploration.luau généré : %d points"):format(#out))
