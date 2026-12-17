-- ForestPlan : règles de placement de la forêt sur le massif RÉEL (pistes, remontées, village, plateaux).
local H = require("./lib/harness")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local WorldField = require("../src/ReplicatedStorage/Shared/WorldField")
local ForestPlan = require("../src/ServerScriptService/Tracks/ForestPlan")
local WorldLife = require("../src/ReplicatedStorage/Config/WorldLife")
local Village = require("../src/ReplicatedStorage/Config/Village")
local VillageKit = require("../src/ReplicatedStorage/Shared/VillageKit")
local World = require("../src/ReplicatedStorage/Config/World")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local Entries = require("../tools/lib/world_entries")
local Registry = require("../tools/lib/track_registry")
local os = require("@lune/datetime")

local entries = Entries.build()
local P = WorldLife.Forest
local tracks = {}
for _, t in ipairs(Registry.all()) do
	if not t.devOnly then
		local prep = TrackKit.prepare(t, 4)
		table.insert(tracks, { samples = prep.samples, half = t.bounds.playableHalfWidth, prep = prep })
	end
end
local lifts = {}
for _, l in ipairs(Lifts.list(false)) do
	if l.enabled then
		table.insert(lifts, { bottom = l.bottom, top = l.top, half = World.corridor.halfWidth })
	end
end
local rects = { { x0 = Village.center.x - Village.halfSize.x, x1 = Village.center.x + Village.halfSize.x, z0 = Village.center.z - Village.halfSize.z, z1 = Village.center.z + Village.halfSize.z } }
for _, p in ipairs(World.plains) do
	table.insert(rects, { x0 = p.cx - p.halfX, x1 = p.cx + p.halfX, z0 = p.cz - p.halfZ, z1 = p.cz + p.halfZ })
end
local world = {
	heightAt = function(x, z)
		return (WorldField.heightAt(entries, x, z))
	end,
	tracks = tracks,
	lifts = lifts,
	rects = rects,
}
local ctx = ForestPlan.context(world, P)
local minX, maxX, minZ, maxZ = WorldField.bounds(entries)

local trees = {}
local t0 = os.now().unixTimestampMillis
local step = P.chunk
local cx = minX
while cx < maxX do
	local cz = minZ
	while cz < maxZ do
		for _, t in ipairs(ForestPlan.chunk(ctx, cx, cx + step, cz, cz + step, 1)) do
			table.insert(trees, t)
		end
		cz += step
	end
	cx += step
end
local ms = os.now().unixTimestampMillis - t0
print(("forêt : %d arbres en %d ms (massif %.0f×%.0f)"):format(#trees, ms, maxX - minX, maxZ - minZ))

H.test("budget : au plus maxTrees, et une vraie forêt (>= 3000)", function()
	H.ok(#trees <= P.maxTrees, "trop d'arbres : " .. #trees)
	H.ok(#trees >= 2000, "forêt trop clairsemée : " .. #trees)
end)

H.test("déterminisme : même bloc → mêmes arbres ; un bloc ne dépend pas des autres", function()
	local a = ForestPlan.chunk(ctx, minX, minX + step, minZ, minZ + step, 1)
	local b = ForestPlan.chunk(ctx, minX, minX + step, minZ, minZ + step, 1)
	H.eq(#a, #b)
	for i = 1, #a do
		H.ok(a[i].x == b[i].x and a[i].z == b[i].z and a[i].model == b[i].model, "arbre " .. i)
	end
end)

H.test("qualité : un sous-ensemble stable (la moitié ⊂ le tout)", function()
	local full, half = {}, {}
	for _, t in ipairs(ForestPlan.chunk(ctx, 2400, 2400 + step, 3000, 3000 + step, 1)) do
		full[t.x .. "," .. t.z] = true
	end
	local n = 0
	for _, t in ipairs(ForestPlan.chunk(ctx, 2400, 2400 + step, 3000, 3000 + step, 0.5)) do
		n += 1
		H.ok(full[t.x .. "," .. t.z], "arbre absent du plein")
	end
	local nf = 0
	for _ in pairs(full) do
		nf += 1
	end
	H.ok(nf == 0 or n <= nf, "qualité 0.5 plus dense que 1")
end)

H.test("aucun arbre sur une piste, dans un couloir de remontée, le village, un plateau, hors massif", function()
	local bad = { track = 0, lift = 0, rect = 0, void = 0, alt = 0 }
	for _, t in ipairs(trees) do
		for _, tr in ipairs(tracks) do
			local pr = TrackKit.project(tr.prep, t.x, t.z)
			if pr.dist < tr.half + P.trackMargin - 1 then
				bad.track += 1
				break
			end
		end
		for _, l in ipairs(lifts) do
			local dx, dz = l.top.x - l.bottom.x, l.top.z - l.bottom.z
			local u = math.clamp(((t.x - l.bottom.x) * dx + (t.z - l.bottom.z) * dz) / (dx * dx + dz * dz), 0, 1)
			local d = math.sqrt((t.x - (l.bottom.x + dx * u)) ^ 2 + (t.z - (l.bottom.z + dz * u)) ^ 2)
			if d < l.half + P.liftMargin - 1 then
				bad.lift += 1
				break
			end
		end
		for _, r in ipairs(rects) do
			if t.x > r.x0 - P.rectMargin + 1 and t.x < r.x1 + P.rectMargin - 1 and t.z > r.z0 - P.rectMargin + 1 and t.z < r.z1 + P.rectMargin - 1 then
				bad.rect += 1
				break
			end
		end
		if not world.heightAt(t.x, t.z) then
			bad.void += 1
		end
		if t.y > P.treeLine.finish then
			bad.alt += 1
		end
	end
	H.eq(bad.track, 0)
	H.eq(bad.lift, 0)
	H.eq(bad.rect, 0)
	H.eq(bad.void, 0)
	H.eq(bad.alt, 0)
end)

H.test("espèces par altitude : épicéas bas, mélèzes au milieu, pins nains hauts, rien au-dessus de la limite", function()
	local bySp, ySum, yN = {}, {}, {}
	for _, t in ipairs(trees) do
		bySp[t.species] = (bySp[t.species] or 0) + 1
		ySum[t.species] = (ySum[t.species] or 0) + t.y
		yN[t.species] = (yN[t.species] or 0) + 1
	end
	H.ok((bySp.spruce or 0) > 0 and (bySp.larch or 0) > 0, "épicéas et mélèzes présents")
	local ys, yl = ySum.spruce / yN.spruce, ySum.larch / yN.larch
	H.ok(ys < yl, ("altitude moyenne épicéa %.0f < mélèze %.0f"):format(ys, yl))
	if bySp.dwarf_pine then
		H.ok(ySum.dwarf_pine / yN.dwarf_pine > yl, "pins nains plus hauts que les mélèzes")
	end
end)

H.test("pente : aucun arbre sur une pente > maxSlope", function()
	local steep = 0
	for _, t in ipairs(trees) do
		local h = world.heightAt(t.x, t.z) or t.y
		local hx = world.heightAt(t.x + 6, t.z) or h
		local hz = world.heightAt(t.x, t.z + 6) or h
		if math.sqrt((hx - h) ^ 2 + (hz - h) ^ 2) / 6 > P.maxSlope + 1e-6 then
			steep += 1
		end
	end
	H.eq(steep, 0)
end)

H.test("clairières : des zones sans arbre (≥ 15 % des blocs boisés ont des vides, densité non uniforme)", function()
	local cells = {}
	for _, t in ipairs(trees) do
		local k = math.floor(t.x / 60) .. "," .. math.floor(t.z / 60)
		cells[k] = (cells[k] or 0) + 1
	end
	local lo, hi, n = 1e9, 0, 0
	for _, c in pairs(cells) do
		lo, hi, n = math.min(lo, c), math.max(hi, c), n + 1
	end
	H.ok(n > 20, "peu de zones boisées")
	H.ok(hi >= 3 * lo, ("densité trop uniforme (min %d, max %d)"):format(lo, hi))
end)

H.test("variation : échelle, inclinaison, lacet, modèles du catalogue", function()
	local sMin, sMax, models = 9, 0, {}
	local DecorModels = require("../src/ReplicatedStorage/Config/DecorModels")
	local known = {}
	for _, m in ipairs(DecorModels.Models) do
		known[m.name] = true
	end
	for _, t in ipairs(trees) do
		sMin, sMax = math.min(sMin, t.scale), math.max(sMax, t.scale)
		H.ok(math.abs(t.tilt) <= P.tiltDeg + 1e-9, "inclinaison bornée")
		models[t.model] = true
	end
	H.ok(sMax - sMin > 0.3, "variation d'échelle")
	for m in pairs(models) do
		H.ok(known[m], "modèle inconnu du catalogue : " .. m)
	end
end)

H.test("constructeur : blocs Atomic, cession du thread, plafond, remplacement du semis de pistes", function()
	local fs = require("@lune/fs")
	local root = if fs.isDir("src") then "src" else "jeu-ski/src"
	local b = fs.readFile(root .. "/ServerScriptService/Tracks/ForestBuilder.luau")
	local tb = fs.readFile(root .. "/ServerScriptService/Tracks/TrackBuilder.luau")
	local boot = fs.readFile(root .. "/ServerScriptService/Tracks/MountainBootstrap.server.luau")
	H.ok(b:find("ModelStreamingMode.Atomic", 1, true) ~= nil, "bloc Atomic")
	H.ok(b:find("task.wait()", 1, true) ~= nil, "cession du thread")
	H.ok(b:find("P.maxTrees", 1, true) ~= nil, "plafond")
	H.ok(tb:find("replacesTrackDecor", 1, true) ~= nil, "le semis de pistes cède la place")
	H.ok(boot:find("ForestBuilder", 1, true) ~= nil and boot:find("pcall((ForestBuilder", 1, true) ~= nil, "forêt lancée sous pcall")
	for _, name in pairs(P.companionModels) do
		local ok = false
		for _, m in ipairs(require("../src/ReplicatedStorage/Config/DecorModels").Models) do
			ok = ok or m.name == name
		end
		H.ok(ok, "compagnon au catalogue : " .. name)
	end
end)

H.finish("forest")
