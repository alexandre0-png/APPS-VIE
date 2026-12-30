-- Forêt autour de quelques positions de caméra : éléments, triangles estimés, LOD0 et arbres pour un jeu de plafonds (mêmes règles que ForestClient,
-- remplissage simulé du plus proche au plus lointain). Calculé, pas mesuré. Sert à tools/perf_forest_estimate.luau et tests/perf_palier.luau.
local TrackKit = require("../../src/ReplicatedStorage/Shared/TrackKit")
local VillageKit = require("../../src/ReplicatedStorage/Shared/VillageKit")
local WorldField = require("../../src/ReplicatedStorage/Shared/WorldField")
local LiftLogic = require("../../src/ReplicatedStorage/Shared/LiftLogic")
local ForestPlan = require("../../src/ReplicatedStorage/Shared/ForestPlan")
local ForestWorld = require("../../src/ReplicatedStorage/Shared/ForestWorld")
local PerfKit = require("../../src/ReplicatedStorage/Shared/PerfKit")
local Forest = require("../../src/ReplicatedStorage/Config/Forest")
local WorldLife = require("../../src/ReplicatedStorage/Config/WorldLife")
local PerfBudget = require("../../src/ReplicatedStorage/Config/PerfBudget")
local Lifts = require("../../src/ReplicatedStorage/Config/Lifts")
local Village = require("../../src/ReplicatedStorage/Config/Village")
local World = require("../../src/ReplicatedStorage/Config/World")
local Registry = require("./track_registry")

local F = WorldLife.Forest
local M = {}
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

M.env = env
M.spots = { { "village", 3200, 3600 }, { "mi-pente", 2700, 3345 }, { "gare Mélèzes", 3320, 1900 }, { "Prairie", 3000, 2400 }, { "haut", 3500, 1200 }, { "piste", 2860, 1400 } }

function M.itemsAround(cx: number, cz: number, radius: number)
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

function M.fill(list: { any }, caps: any, lodCfg: any, density: number): (number, number, number, number)
	local items, tris, lod0, trees = 0, 0, 0, 0
	for _, o in ipairs(list) do
		if PerfKit.atCap(caps, items, tris) then
			break
		end
		if PerfKit.keepItem({ density = density, under = caps.under }, o.it.model, ForestPlan.noise(o.it.x, o.it.z, 5, 777)) then
			if o.d <= caps.radius then
				local v = ForestPlan.modelFor(lodCfg, o.it.model, o.d)
				if v == o.it.model and lod0 >= caps.maxLod0 and Forest.hasLod[o.it.model] then
					v = o.it.model .. "_LOD1"
				end
				if v then
					items += 1
					tris += PerfKit.trisOf(PerfBudget, v)
					if string.sub(o.it.model, 1, 5) == "Tree_" then
						trees += 1
					end
					if v == o.it.model and Forest.hasLod[v] ~= nil then
						lod0 += 1 -- comme ForestClient.countsLod0
					end
				end
			end
		end
	end
	return items, tris, lod0, trees
end

return M
