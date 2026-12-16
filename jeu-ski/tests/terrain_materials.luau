-- Matériaux du terrain (lot 1 photoréalisme) : neige/roche selon la pente, pistes damées en bandes alternées, roche jamais sur une piste.
local H = require("./lib/harness")
local TerrainPlan = require("../src/ServerScriptService/Tracks/TerrainPlan")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local WorldField = require("../src/ReplicatedStorage/Shared/WorldField")
local Registry = require("../tools/lib/track_registry")
local Entries = require("../tools/lib/world_entries")
local Prairie = require("../src/ReplicatedStorage/Config/Tracks/VertePrairie")

H.test("shade : pente → matériau (neige plate, roche progressive 38-52°, roche franche, ardoise)", function()
	H.eq(TerrainPlan.shade("Snow", 0, 1, 1), "Snow")
	H.eq(TerrainPlan.shade("Snow", 30, 5, 5), "Snow")
	H.eq(TerrainPlan.shade("Snow", 55, 5, 5), "Rock")
	H.eq(TerrainPlan.shade("Snow", 70, 5, 5), "Slate")
	H.eq(TerrainPlan.shade("Rock", 20, 5, 5), "Rock")
	H.eq(TerrainPlan.shade("Rock", 70, 5, 5), "Slate")
	local rock, n = 0, 4000
	for i = 1, n do
		if TerrainPlan.shade("Snow", 45, i, i * 7) == "Rock" then
			rock += 1
		end
	end
	H.ok(rock / n > 0.35 and rock / n < 0.65, ("à 45° environ la moitié en roche (%.2f)"):format(rock / n))
	local a, b = 0, 0
	for i = 1, n do
		if TerrainPlan.shade("Snow", 40, i, i * 3) == "Rock" then
			a += 1
		end
		if TerrainPlan.shade("Snow", 50, i, i * 3) == "Rock" then
			b += 1
		end
	end
	H.ok(b > a, "plus de roche à 50° qu'à 40°")
	H.eq(TerrainPlan.shade("Snow", 45, 12, 34), TerrainPlan.shade("Snow", 45, 12, 34), "déterministe")
end)

H.test("pistes damées : bandes Snow/Glacier, jamais de roche, uniquement dans le ruban", function()
	H.eq(TerrainPlan.shade("GroomA", 15, 1, 1), "Snow")
	H.eq(TerrainPlan.shade("GroomB", 15, 1, 1), "Glacier")
	H.eq(TerrainPlan.shade("GroomA", 30, 9, 9), "Snow")
	local prep = TrackKit.prepare(Prairie, 2)
	local W = Prairie.bounds
	local seenA, seenB, flips = false, false, 0
	local prev
	for lat10 = -W.pisteHalfWidth * 10, W.pisteHalfWidth * 10 do
		local w = TrackKit.worldPoint(prep, 300, lat10 / 10)
		local _, mat = TrackKit.heightAt(prep, w.x, w.z)
		H.ok(mat == "GroomA" or mat == "GroomB", "ruban : " .. mat .. " à lat " .. lat10 / 10)
		seenA = seenA or mat == "GroomA"
		seenB = seenB or mat == "GroomB"
		if prev and prev ~= mat then
			flips += 1
		end
		prev = mat
	end
	H.ok(seenA and seenB, "les deux bandes présentes")
	H.ok(flips >= 2 and flips <= 4, "2 à 4 changements de bande sur 44 studs de large (bandes de 12) : " .. flips)
	for _, lat in { 26, -26, 30 } do
		local w = TrackKit.worldPoint(prep, 300, lat)
		local _, mat = TrackKit.heightAt(prep, w.x, w.z)
		H.eq(mat, "Snow", "hors du ruban (lat " .. lat .. ")")
	end
end)

H.test("monde réel (Prairie) : colonnes de piste sans roche, bandes visibles, roche sur les crêtes", function()
	local entries = Entries.build()
	local preps = {}
	for _, t in ipairs(Registry.all()) do
		if not t.devOnly then
			table.insert(preps, TrackKit.prepare(t, 4))
		end
	end
	local vx0, vx1, vz0, vz1 = TerrainPlan.extentFromRect(2440, 3000, 2540, 3480, 0)
	local V = TerrainPlan.VOXEL
	local counts = { Snow = 0, Glacier = 0, Rock = 0, Slate = 0 }
	local rockOnPiste, ribbonColumns = 0, 0
	TerrainPlan.runField(vx0, vx1, vz0, vz1, function(x, z)
		local h, m = WorldField.heightAt(entries, x, z)
		return h or TerrainPlan.EMPTY - 1, m or "Rock"
	end, function(c)
		for i = 1, c.nx do
			for k = 1, c.nz do
				-- matériau de surface : voxel le plus haut non vide de la colonne
				local top
				for j = c.ny, 1, -1 do
					if c.occupancy[i][j][k] > 0 then
						top = c.materials[i][j][k]
						break
					end
				end
				if top and counts[top] ~= nil then
					counts[top] += 1
					local x, z = (c.vx + i - 0.5) * V, (c.vz + k - 0.5) * V
					for _, p in ipairs(preps) do
						if p.track.id ~= "verte_retour" then
							local pr = TrackKit.project(p, x, z)
							if pr.dist <= p.track.bounds.pisteHalfWidth - 3 and pr.s > 0 and pr.s < p.length then
								ribbonColumns += 1
								if top == "Rock" or top == "Slate" then
									rockOnPiste += 1
								end
							end
						end
					end
				end
			end
		end
	end, function(x0, x1, z0, z1)
		return WorldField.intersects(entries, x0, x1, z0, z1)
	end)
	H.ok(ribbonColumns > 200, "colonnes de piste échantillonnées : " .. ribbonColumns)
	H.eq(rockOnPiste, 0, "roche sur une piste damée")
	H.ok(counts.Snow > 1000, "neige dominante : " .. counts.Snow)
	H.ok(counts.Glacier > 50, "bandes damées visibles (Glacier) : " .. counts.Glacier)
	H.ok(counts.Rock > 200, "roche sur les crêtes et talus raides : " .. counts.Rock)
	H.ok(counts.Snow > counts.Rock, "plus de neige que de roche sur la Prairie")
end)

H.test("traces de ski : déterministes, dans le ruban, hors reliefs et neige profonde, budget borné", function()
	local MarkPlan = require("../src/ServerScriptService/Tracks/MarkPlan")
	for _, t in ipairs(Registry.all()) do
		local prep = TrackKit.prepare(t, 4)
		local lines = MarkPlan.lines(prep)
		local again = MarkPlan.lines(prep)
		H.eq(#lines, #again, t.id .. " : déterminisme")
		local parts = 0
		for i, line in ipairs(lines) do
			H.eq(#line.points, #again[i].points)
			H.ok(math.abs(line.points[1][2] - again[i].points[1][2]) < 1e-12, "mêmes valeurs")
			parts += #line.points - 1
			for _, pt in ipairs(line.points) do
				H.ok(pt[1] > 0 and pt[1] < prep.length, t.id .. " : trace hors de la partie chronométrée")
				H.ok(math.abs(pt[2]) <= t.bounds.pisteHalfWidth - 2, t.id .. " : trace trop près du bord damé (" .. pt[2] .. ")")
				for _, f in ipairs(t.features) do
					local lo = if f.kind == "bump" then f.s - f.length / 2 else f.s
					local hi = if f.kind == "bump" then f.s + f.length / 2 else f.s + f.rampLength + f.tableLength + f.landingLength
					H.ok(not (pt[1] > lo - 10 and pt[1] < hi + 10), t.id .. " : trace sur le relief " .. f.id)
				end
				for _, z in ipairs(t.zones) do
					H.ok(not (pt[1] >= z.s0 - 5 and pt[1] <= z.s1 + 5), t.id .. " : trace dans la neige profonde")
				end
			end
		end
		H.ok(parts <= MarkPlan.MAX_PARTS, t.id .. " : budget " .. parts)
		if prep.length >= 600 then
			H.ok(#lines >= 2, t.id .. " : au moins une trace sur une longue piste")
		end
	end
end)

H.finish("terrain_materials")
