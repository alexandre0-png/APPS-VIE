-- Cohérence de Config/MapLayout (données de la carte) avec Tracks, Lifts, Village et Locale. Le fichier est généré par tools/gen_maplayout.luau.
local H = require("./lib/harness")
local MapLayout = require("../src/ReplicatedStorage/Config/MapLayout")
local MapModel = require("../src/ReplicatedStorage/Shared/UI/MapModel")
local UI = require("../src/ReplicatedStorage/Config/UI")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local LocaleUI = require("../src/ReplicatedStorage/Config/LocaleUI")
local LocaleWorld = require("../src/ReplicatedStorage/Config/LocaleWorld")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local Village = require("../src/ReplicatedStorage/Config/Village")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local Registry = require("../tools/lib/track_registry")
local Rules = require("../tools/lib/maplayout_rules")

Locale.merge(LocaleUI)
Locale.merge(LocaleWorld)

local W = MapLayout.World
local function nx(x: number): number
	return (x - W.minX) / (W.maxX - W.minX)
end
local function nz(z: number): number
	return (z - W.minZ) / (W.maxZ - W.minZ)
end
local function near(a: number, b: number): boolean
	return math.abs(a - b) < 0.002
end

local tracks = { List = Registry.all() }

H.test("MapModel.validate : aucune erreur sur les pistes réelles", function()
	local errs = MapModel.validate(tracks, MapLayout, UI)
	H.eq(#errs, 0, table.concat(errs, " | "))
end)

H.test("chaque piste hors développement a un tracé cohérent avec sa géométrie", function()
	for _, t in ipairs(tracks.List) do
		if not t.devOnly then
			local path = MapLayout.TrackPaths[t.id]
			H.ok(path ~= nil, t.id .. " : tracé manquant")
			local p = TrackKit.prepare(t, 4)
			local a = TrackKit.pointAt(p, 0)
			local f = TrackKit.pointAt(p, p.length)
			H.ok(near(path[1][1], nx(a.x)) and near(path[1][2], nz(a.z)), t.id .. " : départ")
			H.ok(near(path[#path][1], nx(f.x)) and near(path[#path][2], nz(f.z)), t.id .. " : arrivée")
			-- chaque point du tracé est sur l'axe de la piste (< 8 studs une fois reconverti)
			for i, q in ipairs(path) do
				local wx, wz = W.minX + q[1] * (W.maxX - W.minX), W.minZ + q[2] * (W.maxZ - W.minZ)
				H.ok(TrackKit.project(p, wx, wz).dist < 8, t.id .. " point " .. i .. " hors axe")
			end
		end
	end
end)

H.test("remontées de la carte = remontées ouvertes (aucune zone inachevée), extrémités fidèles", function()
	local open = Rules.openLifts(Lifts)
	H.eq(#MapLayout.Lifts, #open, "nombre de remontées")
	for i, l in ipairs(open) do
		local m = MapLayout.Lifts[i]
		H.eq(m.id, l.id)
		H.eq(m.type, Rules.liftType(l.type), l.id .. " : type d'icône")
		H.eq(m.nameKey, l.nameKey)
		H.ok(near(m.from[1], nx(l.bottom.x)) and near(m.from[2], nz(l.bottom.z)), l.id .. " : bas")
		H.ok(near(m.to[1], nx(l.top.x)) and near(m.to[2], nz(l.top.z)), l.id .. " : haut")
	end
	for _, m in ipairs(MapLayout.Lifts) do
		local def = Lifts.get(m.id) :: any
		H.ok(def.enabled and not def.devOnly, m.id .. " : remontée fermée affichée")
	end
end)

H.test("village, salon VIP et zones alignés sur Config/Village", function()
	local village
	for _, p in ipairs(MapLayout.Pois) do
		if p.id == "village" then
			village = p
		end
	end
	H.ok(village and near(village.pos[1], nx(Village.center.x)) and near(village.pos[2], nz(Village.center.z)), "POI village")
	local zv
	for _, z in ipairs(MapLayout.Zones) do
		if z.id == "village" then
			zv = z
		end
	end
	H.ok(zv ~= nil, "zone village")
	local r = zv.rect
	H.ok(village.pos[1] >= r.x and village.pos[1] <= r.x + r.w and village.pos[2] >= r.y and village.pos[2] <= r.y + r.h, "le village est dans sa zone")
	-- la zone Prairie contient les pistes du secteur
	local zp
	for _, z in ipairs(MapLayout.Zones) do
		if z.id == "prairie" then
			zp = z
		end
	end
	H.ok(zp ~= nil, "zone prairie")
	for _, t in ipairs(tracks.List) do
		if t.sector == "debutant" then
			for _, q in ipairs(MapLayout.TrackPaths[t.id]) do
				H.ok(q[1] >= zp.rect.x - 0.001 and q[1] <= zp.rect.x + zp.rect.w + 0.001 and q[2] >= zp.rect.y - 0.001 and q[2] <= zp.rect.y + zp.rect.h + 0.001, t.id .. " hors de la zone Prairie")
			end
		end
	end
end)

H.test("zone de l'arène alignée sur son plateau", function()
	local Arenas = require("../src/ReplicatedStorage/Config/Arenas")
	local World = require("../src/ReplicatedStorage/Config/World")
	local pl
	for _, p in ipairs(World.plains) do
		if p.id == Arenas[1].plain then
			pl = p
		end
	end
	local za
	for _, z in ipairs(MapLayout.Zones) do
		if z.id == "arene" then
			za = z
		end
	end
	H.ok(za ~= nil, "zone arène")
	H.ok(near(za.rect.x, nx(pl.cx - pl.halfX)) and near(za.rect.y, nz(pl.cz - pl.halfZ)), "coin")
	H.ok(near(za.rect.w, (2 * pl.halfX) / (W.maxX - W.minX)) and near(za.rect.h, (2 * pl.halfZ) / (W.maxZ - W.minZ)), "taille")
end)

H.test("emprise de la carte : contient tout le contenu ouvert", function()
	local function inside(x: number, z: number)
		return x >= W.minX and x <= W.maxX and z >= W.minZ and z <= W.maxZ
	end
	for _, t in ipairs(tracks.List) do
		if not t.devOnly then
			for _, pt in ipairs(t.trace) do
				H.ok(inside(pt.x, pt.z), t.id .. " dépasse l'emprise")
			end
		end
	end
	for _, l in ipairs(Rules.openLifts(Lifts)) do
		H.ok(inside(l.bottom.x, l.bottom.z) and inside(l.top.x, l.top.z), l.id .. " dépasse l'emprise")
	end
end)

H.test("textes de la carte en 6 langues (pistes, remontées, lieux, zones)", function()
	local keys = {}
	for _, t in ipairs(tracks.List) do
		table.insert(keys, t.nameKey)
	end
	for _, l in ipairs(MapLayout.Lifts) do
		table.insert(keys, l.nameKey)
	end
	for _, p in ipairs(MapLayout.Pois) do
		table.insert(keys, p.nameKey)
	end
	for _, z in ipairs(MapLayout.Zones) do
		table.insert(keys, z.nameKey)
	end
	for _, l in ipairs(Lifts.list(true)) do
		table.insert(keys, l.nameKey)
	end
	for _, key in ipairs(keys) do
		local e = Locale.Strings[key]
		H.ok(e ~= nil, "clé absente : " .. key)
		for _, lang in ipairs(Locale.Languages) do
			H.ok(type(e[lang]) == "string" and #e[lang] > 0, key .. " " .. lang)
		end
	end
end)

H.finish("maplayout")
