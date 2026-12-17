-- Forêt : branchement de Shared/ForestPlan (règles Config/Forest) sur le massif RÉEL via Shared/ForestWorld, et contrats du client.
local fs = require("@lune/fs")
local datetime = require("@lune/datetime")
local H = require("./lib/harness")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local VillageKit = require("../src/ReplicatedStorage/Shared/VillageKit")
local WorldField = require("../src/ReplicatedStorage/Shared/WorldField")
local LiftLogic = require("../src/ReplicatedStorage/Shared/LiftLogic")
local ForestPlan = require("../src/ReplicatedStorage/Shared/ForestPlan")
local ForestWorld = require("../src/ReplicatedStorage/Shared/ForestWorld")
local DecorLoad = require("../src/ReplicatedStorage/Shared/DecorLoad")
local Forest = require("../src/ReplicatedStorage/Config/Forest")
local WorldLife = require("../src/ReplicatedStorage/Config/WorldLife")
local DecorAssets = require("../src/ReplicatedStorage/Config/DecorAssets")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local Village = require("../src/ReplicatedStorage/Config/Village")
local World = require("../src/ReplicatedStorage/Config/World")
local Registry = require("../tools/lib/track_registry")
local Entries = require("../tools/lib/world_entries")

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
local libs = { TrackKit = TrackKit, VillageKit = VillageKit, WorldField = WorldField, LiftLogic = LiftLogic, Tracks = Tracks, Lifts = Lifts, Village = Village, World = World }
local env = ForestWorld.env(libs, false)

H.test("monde de la forêt = monde du terrain (mêmes entrées, mêmes hauteurs)", function()
	local ref = Entries.build()
	H.eq(#env.entries, #ref)
	for _, p in ipairs({ { 3200, 3600 }, { 2700, 3345 }, { 3320, 1900 }, { 3000, 2400 }, { 3500, 1200 }, { 2860, 1400 } }) do
		local a = WorldField.heightAt(env.entries, p[1], p[2])
		local b = WorldField.heightAt(ref, p[1], p[2])
		H.ok(a == b, ("hauteur différente en %d,%d"):format(p[1], p[2]))
	end
end)

-- Génération comme le client : blocs de 256 découpés en sous-blocs de 128.
local items = {}
local t0 = datetime.now().unixTimestampMillis
local size, sub = F.chunk, F.subChunk
local b = env.bounds
local cx0, cx1 = math.floor(b.minX / size), math.floor(b.maxX / size)
local cz0, cz1 = math.floor(b.minZ / size), math.floor(b.maxZ / size)
for cx = cx0, cx1 do
	for cz = cz0, cz1 do
		for ox = 0, size - 1, sub do
			for oz = 0, size - 1, sub do
				local x0, z0 = cx * size + ox, cz * size + oz
				if x0 < b.maxX and x0 + sub > b.minX and z0 < b.maxZ and z0 + sub > b.minZ then
					local e = { heightAt = env.heightAt, clearance = env.clearance, rect = { x0 = x0, z0 = z0, x1 = x0 + sub, z1 = z0 + sub }, qualityScale = 1 }
					for _, it in ipairs(ForestPlan.generate(Forest, e)) do
						table.insert(items, it)
					end
				end
			end
		end
	end
end
local ms = datetime.now().unixTimestampMillis - t0
local nTrees = 0
for _, it in ipairs(items) do
	if it.kind == "tree" then
		nTrees += 1
	end
end
print(("forêt : %d éléments dont %d arbres sur le massif réel en %d ms"):format(#items, nTrees, ms))

H.test("une vraie forêt : assez d'arbres, sous le plafond par zone chargée", function()
	H.ok(nTrees >= 1500, "forêt trop clairsemée : " .. nTrees)
	H.ok(#items <= Forest.maxTrees * 3, "trop d'éléments")
end)

H.test("aucun élément dans le dégagement des pistes, câbles, village, plateaux ni hors massif", function()
	local bad = 0
	for _, it in ipairs(items) do
		local c = env.clearance(it.x, it.z)
		if c == nil or c <= Forest.edge.margin - 0.001 then
			bad += 1
		end
	end
	H.eq(bad, 0)
end)

H.test("distances brutes : 0 arbre sur piste jouable, couloir de remontée ni dans le village", function()
	local tracks = Tracks.list(false)
	local preps = {}
	for _, t in ipairs(tracks) do
		preps[#preps + 1] = { prep = TrackKit.prepare(t, 4), half = t.bounds.playableHalfWidth }
	end
	local onTrack, onLift, inVillage = 0, 0, 0
	for _, it in ipairs(items) do
		for _, p in ipairs(preps) do
			if TrackKit.project(p.prep, it.x, it.z).dist < p.half then
				onTrack += 1
				break
			end
		end
		for _, l in ipairs(Lifts.list(false)) do
			if l.enabled then
				local dx, dz = l.top.x - l.bottom.x, l.top.z - l.bottom.z
				local u = math.clamp(((it.x - l.bottom.x) * dx + (it.z - l.bottom.z) * dz) / (dx * dx + dz * dz), 0, 1)
				if math.sqrt((it.x - (l.bottom.x + dx * u)) ^ 2 + (it.z - (l.bottom.z + dz * u)) ^ 2) < World.corridor.halfWidth then
					onLift += 1
					break
				end
			end
		end
		if math.abs(it.x - Village.center.x) < Village.halfSize.x and math.abs(it.z - Village.center.z) < Village.halfSize.z then
			inVillage += 1
		end
	end
	H.eq(onTrack, 0)
	H.eq(onLift, 0)
	H.eq(inVillage, 0)
end)

H.test("limite des arbres, pente, échelle et inclinaison bornées", function()
	local maxY, steep = -1e9, 0
	for _, it in ipairs(items) do
		maxY = math.max(maxY, it.y)
		if it.kind == "tree" and ForestPlan.slope(env, it.x, it.z) > Forest.slope.none + 1e-6 then
			steep += 1
		end
		H.ok(it.scale > 0.3 and it.scale < 2, "échelle")
		H.ok(it.tilt >= 0 and it.tilt <= Forest.tilt + 1e-9, "inclinaison")
	end
	H.ok(maxY <= Forest.treeLine.y + Forest.treeLine.noise + 5, "au-dessus de la limite : " .. maxY)
	H.eq(steep, 0)
end)

H.test("modèles : tous téléversés (DecorAssets), variantes LOD existantes", function()
	local function check(name)
		H.ok(DecorAssets[name] ~= nil, "modèle sans id : " .. name)
	end
	for _, band in ipairs(Forest.bands) do
		for n in pairs(band.trees) do
			check(n)
		end
		for n in pairs(band.under) do
			check(n)
		end
	end
	for name, has in pairs(Forest.hasLod) do
		check(name .. "_LOD1")
		if has == true then
			check(name .. "_LOD2")
		end
		H.ok(DecorLoad.needsClient(nil, name .. "_LOD1"), "LOD non copié côté client : " .. name)
	end
	H.ok(DecorLoad.needsClient(nil, "Tree_Spruce_D") and DecorLoad.needsClient(nil, "Bosquet_A") and DecorLoad.needsClient(nil, "Shrub_Snow_A") and DecorLoad.needsClient(nil, "Souche"))
end)

H.test("déterminisme et LOD", function()
	local e = { heightAt = env.heightAt, clearance = env.clearance, rect = { x0 = 2600, z0 = 3000, x1 = 2728, z1 = 3128 }, qualityScale = 1 }
	local a, c = ForestPlan.generate(Forest, e), ForestPlan.generate(Forest, e)
	H.eq(#a, #c)
	for i = 1, #a do
		H.ok(a[i].x == c[i].x and a[i].model == c[i].model, "élément " .. i)
	end
	H.eq(ForestPlan.modelFor(Forest, "Tree_Spruce_D", 100), "Tree_Spruce_D")
	H.eq(ForestPlan.modelFor(Forest, "Tree_Spruce_D", 400), "Tree_Spruce_D_LOD1")
	H.eq(ForestPlan.modelFor(Forest, "Tree_Spruce_D", 900), "Tree_Spruce_D_LOD2")
	H.eq(ForestPlan.modelFor(Forest, "Tree_Spruce_D", 2000), nil)
end)

H.test("client : local, un bloc par passage, LOD, parts inertes, pcall, aucun Remote", function()
	local root = if fs.isDir("src") then "src" else "jeu-ski/src"
	local c = fs.readFile(root .. "/StarterPlayer/StarterPlayerScripts/Forest/ForestClient.client.luau")
	local boot = fs.readFile(root .. "/ServerScriptService/Tracks/MountainBootstrap.server.luau")
	local tb = fs.readFile(root .. "/ServerScriptService/Tracks/TrackBuilder.luau")
	for _, needle in ipairs({
		"ForestPlan.modelFor",
		"ForestPlan.generate",
		"ForestWorld.env",
		"CanCollide = false",
		"CanQuery = false",
		"Anchored = true",
		"pcall(",
		"task.wait()",
		"F.maxChunks",
		"mobileQuality",
		"folder.Parent = root",
		"ScaleTo",
	}) do
		H.ok(c:find(needle, 1, true) ~= nil, "client : " .. needle)
	end
	H.ok(c:find("FireServer", 1, true) == nil and c:find("InvokeServer", 1, true) == nil and c:find("OnClientEvent", 1, true) == nil, "aucun Remote")
	H.ok(boot:find("AllowDevContent", 1, true) ~= nil, "attribut AllowDevContent")
	H.ok(tb:find("replacesTrackDecor", 1, true) ~= nil and F.replacesTrackDecor == true, "le semis de pistes est désactivé")
end)

H.finish("forest")
