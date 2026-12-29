-- Terrain photoréaliste (docs/REALISME.md) : règles de matériaux (pente, exposition au vent, altitude) et relief fin hors des zones
-- jouables. Logique pure seulement : rien de ceci n'est vu dans Studio.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local TerrainPlan = require("../src/ServerScriptService/Tracks/TerrainPlan")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local WorldField = require("../src/ReplicatedStorage/Shared/WorldField")
local Terrain = require("../src/ReplicatedStorage/Config/Terrain")
local Materials = require("../src/ReplicatedStorage/Config/Materials")
local GlisseConfig = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local World = require("../src/ReplicatedStorage/Config/World")
local Village = require("../src/ReplicatedStorage/Config/Village")
local Registry = require("../tools/lib/track_registry")
local Entries = require("../tools/lib/world_entries")

local S = Terrain.Shade
local function ctx(free: number, altitude: number, gx: number, gz: number)
	return { rules = S, free = free, altitude = altitude, gx = gx, gz = gz }
end
-- gradient (gx, gz) dont la face regarde vers l'azimut `deg` (0 = +Z, 90 = +X) : la face descend vers cet azimut, le gradient monte à l'opposé
local function facing(deg: number): (number, number)
	local a = math.rad(deg)
	return -math.sin(a), -math.cos(a)
end

H.test("config : couleurs valides, neige jamais blanc pur, variantes déclarées au catalogue avec le bon matériau de base", function()
	for name, c in pairs(Terrain.Colors) do
		for i = 1, 3 do
			H.ok(type(c[i]) == "number" and c[i] >= 0 and c[i] <= 255 and c[i] % 1 == 0, name .. " : composante invalide")
		end
	end
	for _, name in ipairs({ "Snow", "Limestone", "Glacier" }) do
		local c = Terrain.Colors[name]
		H.ok(math.max(c[1], c[2], c[3]) <= 250, name .. " : blanc pur interdit (aucune marge pour les reflets)")
		H.ok(c[3] >= c[1], name .. " : la neige est froide (bleu >= rouge)")
	end
	H.ok(Terrain.Colors.Rock[1] < 140 and Terrain.Colors.Slate[1] < Terrain.Colors.Rock[1], "roche sombre, schiste plus sombre")
	for material, variant in pairs(Terrain.Variants) do
		local v = Materials.Variants[variant]
		H.ok(v ~= nil, "variante de terrain absente du catalogue : " .. variant)
		H.eq(v.base, material, "matériau de base de " .. variant)
		H.ok(Terrain.Colors[material] ~= nil, "couleur manquante pour " .. material)
	end
	H.ok(Materials.Variants.Ski_Damee_T ~= nil and Materials.Variants.Ski_Damee_T.base == "Limestone", "variante de secours tournée de 90°")
end)

H.test("config : chaque matériau produit par les règles est connu de TerrainWriter et de la glisse (physique inchangée)", function()
	local writer = fs.readFile("src/ServerScriptService/Tracks/TerrainWriter.luau")
	for _, name in ipairs({ "Snow", "Limestone", "Glacier", "Ice", "Rock", "Slate", "Ground" }) do
		H.ok(string.find(writer, name .. " = Enum.Material." .. name, 1, true), "TerrainWriter ignore " .. name)
	end
	H.eq(GlisseConfig.materialSnow[S.groomA], GlisseConfig.materialSnow.Snow, "damé A : même neige de glisse que l'ancienne bande Snow")
	H.eq(S.groomB, "Glacier", "damé B : matériau historique (neige glacée du jeu)")
	H.ok(S.minBare > math.deg(math.atan(TrackKit.MAX_SLOPE.freeride)), "sol nu seulement au-delà de la pente skiable maximale")
	H.eq(Terrain.Shade.windDeg, WorldField.Relief.windDeg, "même vent dominant pour les congères et pour la roche soufflée")
end)

H.test("shade : sans règles = comportement historique ; avec règles = damé Limestone / Glacier", function()
	H.eq(TerrainPlan.shade("GroomA", 15, 1, 1), "Snow")
	H.eq(TerrainPlan.shade("GroomB", 15, 1, 1), "Glacier")
	H.eq(TerrainPlan.shade("GroomA", 15, 1, 1, ctx(0, 300, 0, 0)), "Limestone")
	H.eq(TerrainPlan.shade("GroomB", 15, 1, 1, ctx(0, 300, 0, 0)), "Glacier")
	H.eq(TerrainPlan.shade("GroomA", 45, 1, 1, ctx(0, 300, 0, 0)), "Rock")
	H.eq(TerrainPlan.shade("Snow", 30, 3, 4, ctx(1, 300, 0.5, 0)), "Snow")
	H.eq(TerrainPlan.shade("Snow", 66, 3, 4, ctx(1, 300, 0.5, 0)), "Rock")
	H.eq(TerrainPlan.shade("Snow", 75, 3, 4, ctx(1, 300, 0.5, 0)), "Slate")
	H.eq(TerrainPlan.shade("Rock", 75, 3, 4, ctx(1, 300, 0.5, 0)), "Slate")
end)

H.test("shade : en zone jouable (libre < seuil) ni vent, ni éboulis, ni glace : seulement neige, roche ou schiste, sans effet de l'exposition", function()
	for i = 1, 400 do
		for _, slope in ipairs({ 20, 33, 36, 40, 45, 50, 55 }) do
			local gx, gz = facing(i * 37)
			local old = TerrainPlan.shade("Snow", slope, i, i * 5, ctx(0, 300, 0, 0))
			H.ok(old == "Snow" or old == "Rock" or old == "Slate", old)
			H.eq(TerrainPlan.shade("Snow", slope, i, i * 5, ctx(0, 100 + i * 2, gx, gz)), old, "pente " .. slope)
			H.eq(TerrainPlan.shade("Snow", slope, i, i * 5, ctx(S.freeMin - 0.01, 900, gx, gz)), old, "juste sous le seuil")
		end
	end
end)

H.test("shade : exposition au vent (la roche perce plus tôt face au vent, plus tard sous le vent), jamais sous minBare", function()
	local function bare(slope: number, deg: number): number
		local gx, gz = facing(deg)
		local n = 0
		for i = 1, 600 do
			local m = TerrainPlan.shade("Snow", slope, i, i * 11, ctx(1, 450, gx, gz))
			if m ~= "Snow" then
				n += 1
			end
		end
		return n
	end
	local wind, lee, cross = S.windDeg, S.windDeg + 180, S.windDeg + 90
	H.ok(bare(48, wind) > bare(48, cross) and bare(48, cross) > bare(48, lee), "48° : au vent > travers > sous le vent")
	H.eq(bare(48, lee), 0, "48° sous le vent : neige accumulée (seuil repoussé à 51°)")
	H.ok(bare(42, wind) > 0, "42° face au vent : la roche perce déjà")
	H.eq(bare(S.minBare - 0.5, wind), 0, "aucun sol nu sous minBare, même face au vent")
	for _, deg in ipairs({ 0, 90, 180, 270, wind }) do
		H.eq(bare(31, deg), 0, "pente skiable maximale (31°) toujours enneigée, azimut " .. deg)
	end
end)

H.test("shade : éboulis seulement en basse altitude, glace vive seulement en haute altitude, déterministe", function()
	local gx, gz = facing(S.windDeg)
	local low, mid, high = { Ground = 0, Ice = 0, Rock = 0, Snow = 0 }, { Ground = 0, Ice = 0, Rock = 0, Snow = 0 }, { Ground = 0, Ice = 0, Rock = 0, Snow = 0 }
	for i = 1, 2000 do
		low[TerrainPlan.shade("Snow", 43, i, i * 3, ctx(1, S.groundBelow - 50, gx, gz))] += 1
		mid[TerrainPlan.shade("Snow", 43, i, i * 3, ctx(1, (S.groundBelow + S.iceAbove) / 2, gx, gz))] += 1
		high[TerrainPlan.shade("Snow", 43, i, i * 3, ctx(1, S.iceAbove + 50, gx, gz))] += 1
	end
	H.ok(low.Ground > 100 and low.Ice == 0, "bas : éboulis, pas de glace (" .. low.Ground .. ")")
	H.ok(mid.Ground == 0 and mid.Ice == 0 and mid.Rock > 100, "milieu : roche seule")
	H.ok(high.Ice > 60 and high.Ground == 0, "haut : glace, pas d'éboulis (" .. high.Ice .. ")")
	H.ok(high.Rock > high.Ice, "la glace reste minoritaire")
	H.eq(TerrainPlan.shade("Snow", 43, 77, 91, ctx(1, 700, gx, gz)), TerrainPlan.shade("Snow", 43, 77, 91, ctx(1, 700, gx, gz)))
end)

H.test("relief : nul dans et près des zones jouables, borné, déterministe, coupé par `enabled`", function()
	local R = WorldField.Relief
	local maxAmp = R.drift.amp + R.bump.amp + R.combe.amp + R.ridge.amp
	H.eq(WorldField.reliefAt(123, 456, 0), 0)
	H.eq(WorldField.reliefAt(123, 456, R.start), 0)
	local seen, nonZero = 0, 0
	for i = 1, 3000 do
		local x, z, over = i * 13.7, i * 7.3, (i % 300)
		local h = WorldField.reliefAt(x, z, over)
		H.ok(h == h and math.abs(h) <= maxAmp + 1e-6, "relief hors bornes : " .. h)
		H.eq(h, WorldField.reliefAt(x, z, over), "déterministe")
		if over <= R.start then
			H.eq(h, 0, "relief dans la marge de sécurité")
		elseif math.abs(h) > 0.2 then
			nonZero += 1
		end
		seen += 1
	end
	H.ok(nonZero > seen * 0.4, "le relief existe en terrain libre : " .. nonZero .. " / " .. seen)
	R.enabled = false
	local off = WorldField.reliefAt(5000, 5000, 400)
	R.enabled = true
	H.eq(off, 0, "relief coupé")
	H.ok(R.ramp >= 20 and R.start >= 8, "raccord progressif (pas de marche au bord des pistes)")
end)

H.test("monde réel : pistes, plateaux, village, sentiers et couloirs de remontée strictement inchangés par le relief", function()
	local entries = Entries.build()
	local R = WorldField.Relief
	local function same(x: number, z: number, what: string)
		local a, _, free = WorldField.heightAt(entries, x, z)
		R.enabled = false
		local b = WorldField.heightAt(entries, x, z)
		R.enabled = true
		H.ok(a ~= nil and b ~= nil, what .. " : hors massif")
		H.ok(math.abs((a :: number) - (b :: number)) < 1e-9, what .. (" : hauteur modifiée de %.3f"):format((a :: number) - (b :: number)))
		H.eq(free, 0, what .. " : masque libre")
	end
	local n = 0
	for _, t in ipairs(Registry.all()) do
		if not t.devOnly then
			local prep = TrackKit.prepare(t, 4)
			local hw = t.bounds.playableHalfWidth
			for s = 0, prep.length, prep.length / 12 do
				for _, lat in ipairs({ -hw, -hw / 2, 0, hw / 2, hw }) do
					local w = TrackKit.worldPoint(prep, s, lat * 0.999)
					same(w.x, w.z, "piste " .. t.id)
					n += 1
				end
			end
		end
	end
	for _, p in ipairs(World.plains) do
		for _, c in ipairs({ { 0, 0 }, { -1, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 } }) do
			same(p.cx + c[1] * p.halfX * 0.99, p.cz + c[2] * p.halfZ * 0.99, "plateau " .. p.id)
			n += 1
		end
	end
	for _, path in ipairs(World.paths) do
		for _, pt in ipairs(path.points) do
			same(pt.x, pt.z, "sentier " .. path.id)
			n += 1
		end
	end
	same(Village.center.x, Village.center.z, "village")
	same(Village.center.x + Village.halfSize.x * 0.95, Village.center.z - Village.halfSize.z * 0.95, "coin du village")
	H.ok(n > 800, "points contrôlés : " .. n)
end)

H.test("monde réel : le terrain libre a du relief, des pentes plausibles, et les pistes n'ont ni roche ni glace ni éboulis", function()
	local entries = Entries.build()
	local preps = {}
	for _, t in ipairs(Registry.all()) do
		if not t.devOnly then
			table.insert(preps, TrackKit.prepare(t, 4))
		end
	end
	local vx0, vx1, vz0, vz1 = TerrainPlan.extentFromRect(2440, 3000, 2540, 3480, 0)
	local V = TerrainPlan.VOXEL
	local counts = { Snow = 0, Limestone = 0, Glacier = 0, Ice = 0, Rock = 0, Slate = 0, Ground = 0 }
	local bareOnPiste, ribbon, unknown = 0, 0, 0
	TerrainPlan.runField(vx0, vx1, vz0, vz1, function(x, z)
		local h, m, free = WorldField.heightAt(entries, x, z)
		return h or TerrainPlan.EMPTY - 1, m or "Rock", free
	end, function(c)
		for i = 1, c.nx do
			for k = 1, c.nz do
				local top
				for j = c.ny, 1, -1 do
					if c.occupancy[i][j][k] > 0 then
						top = c.materials[i][j][k]
						break
					end
				end
				if top then
					if counts[top] == nil then
						unknown += 1
					else
						counts[top] += 1
					end
					local x, z = (c.vx + i - 0.5) * V, (c.vz + k - 0.5) * V
					for _, p in ipairs(preps) do
						if p.track.id ~= "verte_retour" then
							local pr = TrackKit.project(p, x, z)
							if pr.dist <= p.track.bounds.pisteHalfWidth - 3 and pr.s > 0 and pr.s < p.length then
								ribbon += 1
								if top ~= "Limestone" and top ~= "Glacier" and top ~= "Snow" then
									bareOnPiste += 1
								end
							end
						end
					end
				end
			end
		end
	end, function(x0, x1, z0, z1)
		return WorldField.intersects(entries, x0, x1, z0, z1)
	end, Terrain.Shade)
	H.eq(unknown, 0, "matériau inconnu écrit")
	H.ok(ribbon > 200, "colonnes de piste : " .. ribbon)
	H.eq(bareOnPiste, 0, "sol nu sur une piste damée")
	H.ok(counts.Limestone > 50 and counts.Glacier > 50, ("passes de dameuse visibles : %d / %d"):format(counts.Limestone, counts.Glacier))
	H.ok(counts.Snow > counts.Rock + counts.Slate + counts.Ground + counts.Ice, "la neige domine")
	H.ok(counts.Rock + counts.Slate > 200, "roche apparente : " .. (counts.Rock + counts.Slate))
	print(
		("  matériaux (Prairie) : neige %d, damé %d, damé dur %d, roche %d, schiste %d, éboulis %d, glace %d"):format(
			counts.Snow,
			counts.Limestone,
			counts.Glacier,
			counts.Rock,
			counts.Slate,
			counts.Ground,
			counts.Ice
		)
	)
end)

H.finish("terrain_realism")
