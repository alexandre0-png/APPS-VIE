--!nocheck
-- Terrain et forêt du jeu (même code que le serveur et le client) autour d'un point, pour tools/reel/rendre_monde.py.
-- Usage : lune run tools/monde_terrain.luau -- <x> <z> <rayon> <pas> <sortie> [qualité forêt 1..4]
local fs, process = require("@lune/fs"), require("@lune/process")
local R = "../src/ReplicatedStorage/"
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local WorldField = require("../src/ReplicatedStorage/Shared/WorldField")
local ForestPlan = require("../src/ReplicatedStorage/Shared/ForestPlan")
local ForestWorld = require("../src/ReplicatedStorage/Shared/ForestWorld")
local PerfKit = require("../src/ReplicatedStorage/Shared/PerfKit")
local Forest = require("../src/ReplicatedStorage/Config/Forest")
local WorldLife = require("../src/ReplicatedStorage/Config/WorldLife")
local PerfBudget = require("../src/ReplicatedStorage/Config/PerfBudget")
local Terrain = require("../src/ReplicatedStorage/Config/Terrain")
local TerrainPlan = require("../src/ServerScriptService/Tracks/TerrainPlan")
local Registry = require("./lib/track_registry")
local _ = R
local Tracks = {
	list = function(dev)
		local out = {}
		for _, t in ipairs(Registry.all()) do
			if dev or not t.devOnly then
				table.insert(out, t)
			end
		end
		return out
	end,
}
local env = ForestWorld.env({
	TrackKit = TrackKit,
	VillageKit = require("../src/ReplicatedStorage/Shared/VillageKit"),
	WorldField = WorldField,
	LiftLogic = require("../src/ReplicatedStorage/Shared/LiftLogic"),
	Tracks = Tracks,
	Lifts = require("../src/ReplicatedStorage/Config/Lifts"),
	Village = require("../src/ReplicatedStorage/Config/Village"),
	World = require("../src/ReplicatedStorage/Config/World"),
}, false)
local a = {}
for _, v in process.args do
	if v ~= "--" then
		table.insert(a, v)
	end
end
local cx, cz, radius, step, out = tonumber(a[1]), tonumber(a[2]), tonumber(a[3]), tonumber(a[4]), a[5]
local q = tonumber(a[6] or "3")
local lines = {}
local n = math.floor(radius / step)
table.insert(lines, ("T|%g|%g|%g|%d"):format(cx, cz, step, n))
local H, M, Fr = {}, {}, {}
for i = -n, n do
	H[i], M[i], Fr[i] = {}, {}, {}
	for k = -n, n do
		local h, m, f = WorldField.heightAt(env.entries, cx + i * step, cz + k * step)
		H[i][k], M[i][k], Fr[i][k] = h or -999, m or "Rock", f or 0
	end
end
for i = -n, n do
	local row = {}
	for k = -n, n do
		local h = H[i][k]
		local name = "Snow"
		if i > -n and i < n and k > -n and k < n and h > -900 then
			local gx, gz = (H[i + 1][k] - H[i - 1][k]) / (2 * step), (H[i][k + 1] - H[i][k - 1]) / (2 * step)
			name = TerrainPlan.shade(
				M[i][k],
				math.deg(math.atan(math.sqrt(gx * gx + gz * gz))),
				math.floor((cx + i * step) / 4),
				math.floor((cz + k * step) / 4),
				{ rules = Terrain.Shade, altitude = h, free = Fr[i][k], gx = gx, gz = gz }
			)
		end
		local c = Terrain.Colors[name] or { 236, 241, 248 }
		table.insert(row, ("%.1f:%02x%02x%02x"):format(h, c[1], c[2], c[3]))
	end
	table.insert(lines, table.concat(row, " "))
end
local F, caps = WorldLife.Forest, PerfBudget.Forest[q]
local list = {}
local size = F.subChunk
for x0 = math.floor((cx - caps.radius) / size) * size, cx + caps.radius, size do
	for z0 = math.floor((cz - caps.radius) / size) * size, cz + caps.radius, size do
		for _, it in ipairs(ForestPlan.generate(Forest, { heightAt = env.heightAt, clearance = env.clearance, rect = { x0 = x0, z0 = z0, x1 = x0 + size, z1 = z0 + size }, qualityScale = 1 })) do
			local d = math.sqrt((it.x - cx) ^ 2 + (it.z - cz) ^ 2)
			if d <= caps.radius and (caps.density >= 1 or ForestPlan.noise(it.x, it.z, 5, 777) < caps.density) then
				table.insert(list, { it = it, d = d })
			end
		end
	end
end
table.sort(list, function(x, y)
	return x.d < y.d
end)
local tris, lod0 = 0, 0
for i, o in ipairs(list) do
	if PerfKit.atCap(caps, i - 1, tris) then
		break
	end
	local v = ForestPlan.modelFor({ lod = { lod1 = caps.lod1, lod2 = caps.lod2, cull = 1500 }, hasLod = Forest.hasLod }, o.it.model, o.d)
	if v == o.it.model and lod0 >= caps.maxLod0 and Forest.hasLod[o.it.model] then
		v = o.it.model .. "_LOD1"
	end
	if v then
		tris += PerfKit.trisOf(PerfBudget, v)
		if PerfKit.isLod0(v) then
			lod0 += 1
		end
		table.insert(lines, ("A|%s|%.2f|%.2f|%.2f|%.3f|%.3f"):format(v, o.it.x, o.it.y - 0.4, o.it.z, o.it.yaw, o.it.scale))
	end
end
fs.writeFile(out, table.concat(lines, "\n"))
print("éléments de forêt", #lines - 2 * n - 2, "triangles", tris)
