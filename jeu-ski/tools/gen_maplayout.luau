-- Génère src/ReplicatedStorage/Config/MapLayout.luau (données Montagne pour la carte plein écran) à partir de Config/Tracks, Lifts, Village.
-- Usage : lune run tools/gen_maplayout.luau   (puis tests/maplayout.luau vérifie la cohérence). Coordonnées normalisées 0..1 (x → droite, y → bas = sud).
local fs = require("@lune/fs")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local Village = require("../src/ReplicatedStorage/Config/Village")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local World = require("../src/ReplicatedStorage/Config/World")
local Registry = require("./lib/track_registry")
local Layout = require("./lib/maplayout_rules")
local Arenas = require("../src/ReplicatedStorage/Config/Arenas")

local tracks = {}
for _, t in ipairs(Registry.all()) do
	if not t.devOnly then
		table.insert(tracks, t)
	end
end

-- Emprise de la carte : tout le contenu ouvert + marge, arrondie à 20 studs.
local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
local function grow(x: number, z: number, pad: number)
	minX, maxX, minZ, maxZ = math.min(minX, x - pad), math.max(maxX, x + pad), math.min(minZ, z - pad), math.max(maxZ, z + pad)
end
for _, t in ipairs(tracks) do
	local p = TrackKit.prepare(t, 8)
	for _, s in ipairs(p.samples) do
		grow(s.x, s.z, t.bounds.pisteHalfWidth)
	end
end
grow(Village.center.x - Village.halfSize.x, Village.center.z - Village.halfSize.z, 0)
grow(Village.center.x + Village.halfSize.x, Village.center.z + Village.halfSize.z, 0)
for _, a in ipairs(World.plains) do
	if a.id == Arenas[1].plain or string.sub(a.id, 1, 8) == "melezes_" or string.sub(a.id, 1, 5) == "park_" then
		grow(a.cx - a.halfX, a.cz - a.halfZ, 0)
		grow(a.cx + a.halfX, a.cz + a.halfZ, 0)
	end
end
for _, l in ipairs(Layout.openLifts(Lifts)) do
	grow(l.bottom.x, l.bottom.z, 20)
	grow(l.top.x, l.top.z, 20)
end
local W = { minX = math.floor(minX / 20) * 20, maxX = math.ceil(maxX / 20) * 20, minZ = math.floor(minZ / 20) * 20, maxZ = math.ceil(maxZ / 20) * 20 }

local function nx(x: number): number
	return Layout.round((x - W.minX) / (W.maxX - W.minX))
end
local function nz(z: number): number
	return Layout.round((z - W.minZ) / (W.maxZ - W.minZ))
end

local out = {}
local function add(s: string)
	table.insert(out, s)
end
add("-- Config/MapLayout : disposition de la carte plein écran (PAS de minimap). Coordonnées normalisées 0..1 (x vers la droite,")
add("-- y vers le bas) sur l'image/le schéma de la station. Schéma : session Interface ; DONNÉES : session Montagne.")
add("-- FICHIER GÉNÉRÉ par tools/gen_maplayout.luau à partir de Config/Tracks, Lifts, Village (ne pas éditer à la main ; tests/maplayout.luau")
add("-- vérifie la cohérence). Seules les pistes et remontées OUVERTES (hors dev, `enabled`) figurent sur la carte : aucune zone inachevée.")
add("--")
add("-- TrackPaths[trackId]  = { {x, y}, ... }  tracé de la piste (>= 2 points), trackId de Config.Tracks.List")
add("-- Lifts[i]             = { id, type, nameKey, from = {x,y}, to = {x,y} }   type ∈ Config.UI.LiftTypes")
add("-- Pois[i]              = { id, type, nameKey, pos = {x,y} }                type ∈ Config.UI.PoiTypes")
add("-- Zones[i]             = { id, nameKey, rect = { x, y, w, h } }            zone à découvrir (brouillard tant qu'inconnue)")
add("-- World                = emprise monde (studs) couverte par la carte : x_norm = (X - minX) / (maxX - minX), y_norm = (Z - minZ) / (maxZ - minZ)")
add("-- Les nameKey existent dans Config.Locale (LocaleUI + LocaleWorld, vérifié par tests/ui_locale.luau).")
add("")
add("local MapLayout = {}")
add("")
add(("MapLayout.World = { minX = %d, maxX = %d, minZ = %d, maxZ = %d }"):format(W.minX, W.maxX, W.minZ, W.maxZ))
add("")
add("MapLayout.TrackPaths = {")
add("\t-- Piste d'essai (développement) : tracé provisoire hors de l'emprise de la station.")
add("\tpiste_test = { { 0.30, 0.15 }, { 0.38, 0.35 }, { 0.30, 0.55 }, { 0.42, 0.80 } },")
for _, t in ipairs(tracks) do
	local p = TrackKit.prepare(t, 4)
	local pts = {}
	-- un point tous les ~70 studs le long de la partie chronométrée + arrivée
	local s = 0.0
	while s < p.length do
		local q = TrackKit.pointAt(p, s)
		table.insert(pts, ("{ %.4f, %.4f }"):format(nx(q.x), nz(q.z)))
		s += 70
	end
	local f = TrackKit.pointAt(p, p.length)
	table.insert(pts, ("{ %.4f, %.4f }"):format(nx(f.x), nz(f.z)))
	add(("\t%s = { %s },"):format(t.id, table.concat(pts, ", ")))
end
add("}")
add("")
add("MapLayout.Lifts = {")
for _, l in ipairs(Layout.openLifts(Lifts)) do
	add(
		("\t{ id = %q, type = %q, nameKey = %q, from = { %.4f, %.4f }, to = { %.4f, %.4f } },"):format(
			l.id,
			Layout.liftType(l.type),
			l.nameKey,
			nx(l.bottom.x),
			nz(l.bottom.z),
			nx(l.top.x),
			nz(l.top.z)
		)
	)
end
add("}")
add("")
add("MapLayout.Pois = {")
add(('\t{ id = "village", type = "village", nameKey = "map.poi.village.name", pos = { %.4f, %.4f } },'):format(nx(Village.center.x), nz(Village.center.z)))
for _, b in ipairs(Village.buildings) do
	if b.hub == "vip" then
		add(('\t{ id = "vip", type = "lodge", nameKey = "map.poi.vip.name", pos = { %.4f, %.4f } },'):format(nx(Village.center.x + b.dx), nz(Village.center.z + b.dz)))
	end
end
add("}")
add("")
-- Zones : village (plateau) et Prairie (emprise des pistes/plateaux du secteur « debutant »)
local px0, px1, pz0, pz1 = math.huge, -math.huge, math.huge, -math.huge
for _, t in ipairs(tracks) do
	if t.sector == "debutant" then
		local p = TrackKit.prepare(t, 8)
		for _, s in ipairs(p.samples) do
			px0, px1, pz0, pz1 = math.min(px0, s.x), math.max(px1, s.x), math.min(pz0, s.z), math.max(pz1, s.z)
		end
	end
end
for _, pl in ipairs(World.plains) do
	px0, px1, pz0, pz1 = math.min(px0, pl.cx - pl.halfX), math.max(px1, pl.cx + pl.halfX), math.min(pz0, pl.cz - pl.halfZ), math.max(pz1, pl.cz + pl.halfZ)
end
add("MapLayout.Zones = {")
add(
	('\t{ id = "village", nameKey = "map.zone.village.name", rect = { x = %.4f, y = %.4f, w = %.4f, h = %.4f } },'):format(
		nx(Village.center.x - Village.halfSize.x),
		nz(Village.center.z - Village.halfSize.z),
		Layout.round(2 * Village.halfSize.x / (W.maxX - W.minX)),
		Layout.round(2 * Village.halfSize.z / (W.maxZ - W.minZ))
	)
)
add(
	('\t{ id = "prairie", nameKey = "map.zone.prairie.name", rect = { x = %.4f, y = %.4f, w = %.4f, h = %.4f } },'):format(
		nx(px0),
		nz(pz0),
		Layout.round((px1 - px0) / (W.maxX - W.minX)),
		Layout.round((pz1 - pz0) / (W.maxZ - W.minZ))
	)
)
do
	-- Zone Mélèzes : emprise des pistes du secteur « melezes » et de ses plateaux.
	local mx0, mx1, mz0, mz1 = math.huge, -math.huge, math.huge, -math.huge
	for _, t in ipairs(tracks) do
		if t.sector == "melezes" then
			local p = TrackKit.prepare(t, 8)
			for _, s in ipairs(p.samples) do
				if s.z <= 2000 then
					mx0, mx1, mz0, mz1 = math.min(mx0, s.x), math.max(mx1, s.x), math.min(mz0, s.z), math.max(mz1, s.z)
				end
			end
		end
	end
	for _, pl in ipairs(World.plains) do
		if string.sub(pl.id, 1, 8) == "melezes_" then
			mx0, mx1, mz0, mz1 = math.min(mx0, pl.cx - pl.halfX), math.max(mx1, pl.cx + pl.halfX), math.min(mz0, pl.cz - pl.halfZ), math.max(mz1, pl.cz + pl.halfZ)
		end
	end
	add(
		('\t{ id = "melezes", nameKey = "map.zone.melezes.name", rect = { x = %.4f, y = %.4f, w = %.4f, h = %.4f } },'):format(
			nx(mx0),
			nz(mz0),
			Layout.round((mx1 - mx0) / (W.maxX - W.minX)),
			Layout.round((mz1 - mz0) / (W.maxZ - W.minZ))
		)
	)
end
do
	-- Zone Park : plateaux park_* et piste du snowpark.
	local qx0, qx1, qz0, qz1 = math.huge, -math.huge, math.huge, -math.huge
	for _, pl in ipairs(World.plains) do
		if string.sub(pl.id, 1, 5) == "park_" then
			qx0, qx1, qz0, qz1 = math.min(qx0, pl.cx - pl.halfX), math.max(qx1, pl.cx + pl.halfX), math.min(qz0, pl.cz - pl.halfZ), math.max(qz1, pl.cz + pl.halfZ)
		end
	end
	add(
		('\t{ id = "park", nameKey = "map.zone.park.name", rect = { x = %.4f, y = %.4f, w = %.4f, h = %.4f } },'):format(
			nx(qx0),
			nz(qz0),
			Layout.round((qx1 - qx0) / (W.maxX - W.minX)),
			Layout.round((qz1 - qz0) / (W.maxZ - W.minZ))
		)
	)
end
do
	local pl
	for _, a in ipairs(World.plains) do
		if a.id == Arenas[1].plain then
			pl = a
		end
	end
	add(
		('\t{ id = "arene", nameKey = "map.zone.arene.name", rect = { x = %.4f, y = %.4f, w = %.4f, h = %.4f } },'):format(
			nx(pl.cx - pl.halfX),
			nz(pl.cz - pl.halfZ),
			Layout.round(2 * pl.halfX / (W.maxX - W.minX)),
			Layout.round(2 * pl.halfZ / (W.maxZ - W.minZ))
		)
	)
end
add("}")
add("")
add("return MapLayout")
fs.writeFile("src/ReplicatedStorage/Config/MapLayout.luau", table.concat(out, "\n") .. "\n")
print("MapLayout.luau généré : " .. #tracks .. " pistes")
