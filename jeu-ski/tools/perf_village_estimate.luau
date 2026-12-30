-- Triangles et pièces du décor fixe (village, gares) et de la forêt, avant / après l'allègement mobile du 2026-12-30, par qualité. CALCULÉ, non
-- mesuré : `lune run tools/perf_village_estimate.luau`. Résultats consignés dans docs/PERF.md.
local Village = require("./lib/village_bench")
local Bench = require("./lib/forest_bench")
local PerfKit = require("../src/ReplicatedStorage/Shared/PerfKit")
local PerfBudget = require("../src/ReplicatedStorage/Config/PerfBudget")
local Forest = require("../src/ReplicatedStorage/Config/Forest")
local WorldLife = require("../src/ReplicatedStorage/Config/WorldLife")

for _, s in Village.spots do
	local list = Bench.itemsAround(s.x, s.z, WorldLife.Forest.radius.pc)
	for q = 1, 4 do
		local mobile = q <= 2
		local caps = PerfKit.forestCaps(PerfBudget, q, mobile, WorldLife.Forest)
		local items, forest = Bench.fill(list, caps, PerfKit.forestLodCfg(caps, Forest), caps.density)
		local a, b = Village.scene(s, q, false, mobile), Village.scene(s, q, true, mobile)
		print(
			("%-9s q%d | décor fixe %6d -> %6d triangles (-%.0f %%), %4d -> %4d pièces | sapins plantés %5d -> %5d | forêt %6d (%d éléments) | total %6d -> %6d (-%.0f %%)"):format(
				s.name,
				q,
				a.tris,
				b.tris,
				(1 - b.tris / a.tris) * 100,
				a.parts,
				b.parts,
				a.byKind.sapin or 0,
				b.byKind.sapin or 0,
				forest,
				items,
				a.tris + forest,
				b.tris + forest,
				(1 - (b.tris + forest) / (a.tris + forest)) * 100
			)
		)
	end
end
