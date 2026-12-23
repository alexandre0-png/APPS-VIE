-- Relief fin (WorldField.Relief), cas limites non couverts par terrain_realism.luau : couloirs de remontée, marge de sécurité au
-- bord des zones jouables, continuité du raccord, entrées extrêmes. Logique pure seulement : rien de ceci n'est vu dans Studio.
local H = require("./lib/harness")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local WorldField = require("../src/ReplicatedStorage/Shared/WorldField")
local World = require("../src/ReplicatedStorage/Config/World")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local WorldLife = require("../src/ReplicatedStorage/Config/WorldLife")
local Registry = require("../tools/lib/track_registry")
local Entries = require("../tools/lib/world_entries")

local R = WorldField.Relief
local entries = Entries.build()

-- (hauteur avec relief, hauteur sans relief, masque libre)
local function both(x: number, z: number): (number?, number?, number?)
	local a, _, free = WorldField.heightAt(entries, x, z)
	R.enabled = false
	local b = WorldField.heightAt(entries, x, z)
	R.enabled = true
	return a, b, free
end

H.test("couloirs de remontée : ligne, pieds de pylônes et bande jouable strictement inchangés, masque libre nul", function()
	local n = 0
	for _, l in ipairs(Lifts.list(false)) do
		if l.enabled then
			local a, b = l.bottom, l.top
			local dx, dz = b.x - a.x, b.z - a.z
			local len = math.sqrt(dx * dx + dz * dz)
			local nx, nz = -dz / len, dx / len
			local hw = World.corridor.halfWidth
			for i = 0, 40 do
				local u = i / 40
				for _, lat in ipairs({ -hw - R.start + 0.5, -hw, 0, hw, hw + R.start - 0.5 }) do
					local x, z = a.x + dx * u + nx * lat, a.z + dz * u + nz * lat
					local h1, h0, free = both(x, z)
					H.ok(h1 ~= nil and h0 ~= nil, l.id .. " : hors massif sous la ligne")
					H.ok(math.abs((h1 :: number) - (h0 :: number)) < 1e-9, ("%s : sol modifié de %.3f à %.1f studs de la ligne"):format(l.id, (h1 :: number) - (h0 :: number), lat))
					H.eq(free, 0, l.id .. " : masque libre sous la remontée (ni glace ni éboulis)")
					n += 1
				end
			end
		end
	end
	H.ok(n > 100, "points contrôlés : " .. n)
end)

H.test("marge de sécurité : rien ne bouge jusqu'à `start` studs hors de la limite jouable des pistes (piquets, panneaux, coulées)", function()
	H.ok(WorldLife.Avalanche.offsetBeyond < R.start, "la coulée d'avalanche (hauteur TrackKit) doit rester dans la marge sans relief")
	local n = 0
	for _, t in ipairs(Registry.all()) do
		if not t.devOnly then
			local prep = TrackKit.prepare(t, 4)
			local hw = t.bounds.playableHalfWidth
			for s = 0, prep.length, prep.length / 16 do
				for _, side in ipairs({ -1, 1 }) do
					for _, over in ipairs({ 0, R.start / 2, R.start - 0.5 }) do
						local w = TrackKit.worldPoint(prep, s, side * (hw + over))
						local h1, h0 = both(w.x, w.z)
						if h1 and h0 then
							H.ok(math.abs(h1 - h0) < 1e-9, ("%s s=%d : sol modifié de %.3f à %.1f studs hors limite"):format(t.id, s, h1 - h0, over))
							n += 1
						end
					end
				end
			end
		end
	end
	H.ok(n > 1000, "points contrôlés : " .. n)
end)

H.test("raccord : l'apport du relief varie sans marche (transects sortant des pistes, pas de 1 stud)", function()
	local worst, where = 0, ""
	for _, t in ipairs(Registry.all()) do
		if not t.devOnly then
			local prep = TrackKit.prepare(t, 4)
			local hw = t.bounds.playableHalfWidth
			for s = prep.length * 0.1, prep.length * 0.9, prep.length / 5 do
				for _, side in ipairs({ -1, 1 }) do
					local prev: number? = nil
					for over = 0, 220 do
						local w = TrackKit.worldPoint(prep, s, side * (hw + over))
						local h1, h0 = both(w.x, w.z)
						if h1 and h0 then
							local d = h1 - h0
							if prev and math.abs(d - prev) > worst then
								worst, where = math.abs(d - prev), ("%s s=%d à %d studs"):format(t.id, s, over)
							end
							prev = d
						else
							prev = nil
						end
					end
				end
			end
		end
	end
	-- pente maximale théorique des composantes (congères 0,48 + bosses 0,25 + combes 0,14 + arêtes 0,33) : aucune marche de masque
	H.ok(worst < 1.2, ("marche de relief de %.2f studs en 1 stud (%s)"):format(worst, where))
end)

H.test("reliefAt : coordonnées négatives, fractionnaires, énormes et distances extrêmes restent finies et bornées", function()
	local maxAmp = R.drift.amp + R.bump.amp + R.combe.amp + R.ridge.amp
	for _, p in ipairs({
		{ -1, -1, 100 },
		{ -1234.5, 987.25, 60 },
		{ -0.0001, 0.0001, 48 },
		{ 1e6, -1e6, 500 },
		{ 1e9, 1e9, 1e9 },
		{ 0, 0, math.huge },
		{ 12.5, -7.5, R.start + 1e-9 },
	}) do
		local h = WorldField.reliefAt(p[1], p[2], p[3])
		H.ok(h == h and math.abs(h) <= maxAmp + 1e-6, ("relief invalide en (%g, %g, %g) : %s"):format(p[1], p[2], p[3], tostring(h)))
		H.eq(h, WorldField.reliefAt(p[1], p[2], p[3]), "déterministe")
	end
	H.eq(WorldField.reliefAt(50, 50, -5), 0, "distance négative : aucun relief")
	-- pas de couture au passage de zéro (cellules de bruit négatives)
	local a, b = WorldField.reliefAt(-0.01, 300, 200), WorldField.reliefAt(0.01, 300, 200)
	H.ok(math.abs(a - b) < 0.1, "couture en x = 0 : " .. math.abs(a - b))
	a, b = WorldField.reliefAt(300, -0.01, 200), WorldField.reliefAt(300, 0.01, 200)
	H.ok(math.abs(a - b) < 0.1, "couture en z = 0 : " .. math.abs(a - b))
end)

H.finish("terrain_realism_edges")
