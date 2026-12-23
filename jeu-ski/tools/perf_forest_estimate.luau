-- Estimation (CALCULÉE, pas mesurée) des éléments et triangles de la forêt autour de quelques positions de caméra, avant / après le lot perf client.
-- Usage : lune run tools/perf_forest_estimate.luau   (depuis jeu-ski/). Le remplissage est simulé du plus proche au plus lointain, mêmes règles que
-- ForestClient (LOD par distance, LOD0 plafonné, plafonds d'éléments et de triangles). Les triangles viennent de Config/PerfBudget.Tris.
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local VillageKit = require("../src/ReplicatedStorage/Shared/VillageKit")
local WorldField = require("../src/ReplicatedStorage/Shared/WorldField")
local LiftLogic = require("../src/ReplicatedStorage/Shared/LiftLogic")
local ForestPlan = require("../src/ReplicatedStorage/Shared/ForestPlan")
local ForestWorld = require("../src/ReplicatedStorage/Shared/ForestWorld")
local PerfKit = require("../src/ReplicatedStorage/Shared/PerfKit")
local Forest = require("../src/ReplicatedStorage/Config/Forest")
local WorldLife = require("../src/ReplicatedStorage/Config/WorldLife")
local PerfBudget = require("../src/ReplicatedStorage/Config/PerfBudget")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local Village = require("../src/ReplicatedStorage/Config/Village")
local World = require("../src/ReplicatedStorage/Config/World")
local Registry = require("./lib/track_registry")

local F = WorldLife.Forest
local Tracks = {
	list = function(includeDev)
		local out = {}
		for _, t in ipairs(Registry.all()) do
			if includeDev or not t.devOnly then
				table.insert(out, t)
			end
		end
		return out
	end,
}
local env = ForestWorld.env({ TrackKit = TrackKit, VillageKit = VillageKit, WorldField = WorldField, LiftLogic = LiftLogic, Tracks = Tracks, Lifts = Lifts, Village = Village, World = World }, false)

local spots = { { "village", 3200, 3600 }, { "mi-pente", 2700, 3345 }, { "gare Mélèzes", 3320, 1900 }, { "Prairie", 3000, 2400 }, { "haut", 3500, 1200 }, { "piste", 2860, 1400 } }

local function itemsAround(cx: number, cz: number, radius: number)
	local out = {}
	local size = F.subChunk
	for x0 = math.floor((cx - radius) / size) * size, cx + radius, size do
		for z0 = math.floor((cz - radius) / size) * size, cz + radius, size do
			local e = { heightAt = env.heightAt, clearance = env.clearance, rect = { x0 = x0, z0 = z0, x1 = x0 + size, z1 = z0 + size }, qualityScale = 1 }
			for _, it in ipairs(ForestPlan.generate(Forest, e)) do
				local d = math.sqrt((it.x - cx) ^ 2 + (it.z - cz) ^ 2)
				if d <= radius then
					table.insert(out, { it = it, d = d })
				end
			end
		end
	end
	table.sort(out, function(a, b)
		return a.d < b.d
	end)
	return out
end

local function fill(list, caps, lodCfg, density, mobileDefault)
	local items, tris, lod0, meshes = 0, 0, 0, 0
	for _, o in ipairs(list) do
		if PerfKit.atCap(caps, items, tris) then
			break
		end
		if density >= 1 or ForestPlan.noise(o.it.x, o.it.z, 5, 777) < density then
			if o.d <= caps.radius then
				local v = ForestPlan.modelFor(lodCfg, o.it.model, o.d)
				if v == o.it.model and lod0 >= caps.maxLod0 and Forest.hasLod[o.it.model] then
					v = o.it.model .. "_LOD1"
				end
				if v then
					items += 1
					tris += PerfKit.trisOf(PerfBudget, v)
					meshes += 1
					if PerfKit.isLod0(v) then
						lod0 += 1
					end
				end
			end
		end
	end
	local _ = mobileDefault
	return items, tris, lod0, meshes
end

local old = { radius = 900, maxItems = 1700, maxTris = math.huge, maxLod0 = math.huge }
local oldLod = { lod = { lod1 = 260, lod2 = 620, cull = 1500 }, hasLod = Forest.hasLod }
print("Forêt : éléments / triangles estimés (kilo) / LOD0 ; plafonds simulés du plus proche au plus lointain")
print(string.format("%-14s | %-22s | %-22s | %-22s | %-22s | %-22s", "position", "avant (900/1700)", "q1", "q2", "q3 (défaut PC)", "q4"))
local sums = { old = 0, [1] = 0, [2] = 0, [3] = 0, [4] = 0 }
for _, s in ipairs(spots) do
	local list = itemsAround(s[2], s[3], 900)
	local cells = {}
	local i, t, l = fill(list, old, oldLod, 1)
	sums.old += t
	table.insert(cells, string.format("%4d / %5dk / %3d", i, t // 1000, l))
	for q = 1, 4 do
		local caps = PerfKit.forestCaps(PerfBudget, q, false, F)
		local i2, t2, l2 = fill(list, caps, PerfKit.forestLodCfg(caps, Forest), caps.density)
		sums[q] += t2
		table.insert(cells, string.format("%4d / %5dk / %3d", i2, t2 // 1000, l2))
	end
	print(string.format("%-14s | %-22s | %-22s | %-22s | %-22s | %-22s", s[1], cells[1], cells[2], cells[3], cells[4], cells[5]))
end
print(
	string.format(
		"moyenne triangles : avant %dk, q1 %dk, q2 %dk, q3 %dk, q4 %dk",
		sums.old // #spots // 1000,
		sums[1] // #spots // 1000,
		sums[2] // #spots // 1000,
		sums[3] // #spots // 1000,
		sums[4] // #spots // 1000
	)
)
