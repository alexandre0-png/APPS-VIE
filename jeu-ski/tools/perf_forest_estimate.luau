-- Estimation (CALCULÉE, pas mesurée) des éléments et triangles de la forêt autour de quelques positions de caméra, avant / après le lot perf client.
-- Usage : lune run tools/perf_forest_estimate.luau   (depuis jeu-ski/). Le remplissage est simulé du plus proche au plus lointain, mêmes règles que
-- ForestClient (LOD par distance, LOD0 plafonné, plafonds d'éléments et de triangles). Les triangles viennent de Config/PerfBudget.Tris.
local Bench = require("./lib/forest_bench")
local PerfKit = require("../src/ReplicatedStorage/Shared/PerfKit")
local Forest = require("../src/ReplicatedStorage/Config/Forest")
local PerfBudget = require("../src/ReplicatedStorage/Config/PerfBudget")
local F = require("../src/ReplicatedStorage/Config/WorldLife").Forest
local LEVELS = {
	{ name = "q1", q = 1 },
	{ name = "q2", q = 2 },
	{ name = "q2 allégé", q = 2, soft = true },
	{ name = "q3", q = 3 },
	{ name = "q3 allégé", q = 3, soft = true },
	{ name = "q4 allégé", q = 4, soft = true },
	{ name = "q4", q = 4 },
}

local old = { radius = 900, maxItems = 1700, maxTris = math.huge, maxLod0 = math.huge }
local oldLod = { lod = { lod1 = 260, lod2 = 620, cull = 1500 }, hasLod = Forest.hasLod }
print("Forêt : éléments / triangles estimés (kilo) / LOD0 ; plafonds simulés du plus proche au plus lointain")
print("position       | avant (900/1700) | q1 | q2 | q2 allégé | q3 (défaut PC) | q3 allégé | q4 allégé | q4")
local sums: { { number } } = {}
for _, s in ipairs(Bench.spots) do
	local list = Bench.itemsAround(s[2], s[3], 900)
	local cells = {}
	local i, t, l = Bench.fill(list, old, oldLod, 1)
	table.insert(cells, string.format("%4d / %5dk / %3d", i, t // 1000, l))
	for k, level in ipairs(LEVELS) do
		local caps = PerfKit.forestCaps(PerfBudget, level.q, false, F, level.soft)
		local i2, t2, l2, n2 = Bench.fill(list, caps, PerfKit.forestLodCfg(caps, Forest), caps.density)
		sums[k] = { (sums[k] or { 0, 0, 0 })[1] + i2, (sums[k] or { 0, 0, 0 })[2] + t2, (sums[k] or { 0, 0, 0 })[3] + n2 }
		table.insert(cells, string.format("%4d / %4dk / %3d", i2, t2 // 1000, l2))
	end
	print(string.format("%-14s | ", s[1]) .. table.concat(cells, " | "))
end
for k, level in ipairs(LEVELS) do
	local m = sums[k]
	print(string.format("moyenne %-10s : %4d éléments dont %4d arbres, %4dk triangles", level.name, m[1] // #Bench.spots, m[3] // #Bench.spots, m[2] // #Bench.spots // 1000))
end
