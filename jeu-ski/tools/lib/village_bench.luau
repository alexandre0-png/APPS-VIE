-- Décor FIXE du village et des gares vu d'une position : triangles et pièces dessinés selon la qualité de décor, avec ou sans l'allègement du
-- 2026-12-30 (sapins plantés à LOD, détails et mobilier masqués au loin). Mêmes règles que World/DetailClient et World/PlantingVisuals. Calculé
-- depuis les plans du jeu et les FBX (tests/data/model_parts.luau), pas mesuré. Sert à tools/perf_village_estimate.luau et tests/perf_mobile.luau.
local Parts = require("../../tests/data/model_parts")
local DecorFit = require("../../src/ReplicatedStorage/Shared/DecorFit")
local ForestPlan = require("../../src/ReplicatedStorage/Shared/ForestPlan")
local PerfKit = require("../../src/ReplicatedStorage/Shared/PerfKit")
local VillageKit = require("../../src/ReplicatedStorage/Shared/VillageKit")
local DecorModels = require("../../src/ReplicatedStorage/Config/DecorModels")
local Forest = require("../../src/ReplicatedStorage/Config/Forest")
local Lifts = require("../../src/ReplicatedStorage/Config/Lifts")
local PerfBudget = require("../../src/ReplicatedStorage/Config/PerfBudget")
local Village = require("../../src/ReplicatedStorage/Config/Village")
local WorldLife = require("../../src/ReplicatedStorage/Config/WorldLife")

local M = {}
M.RADIUS = 1024 -- studs : rayon de compte (streaming)
local half = {}
for _, m in DecorModels.Models do
	half[m.name] = math.max(m.size[1], m.size[3]) / 2
end

-- Pièces et triangles d'un modèle : tout, et part masquable.
function M.count(name: string): (number, number, number, number)
	local n, tris, dn, dtris = 0, 0, 0, 0
	for _, p in Parts[name] do
		n += 1
		tris += p[5]
		if DecorFit.isDetail(name, p[1], p[2], p[3], p[4]) then
			dn += 1
			dtris += p[5]
		end
	end
	return n, tris, dn, dtris
end

-- Modèles posés : { name, x, y, z, kind = "batiment" | "mobilier" | "sapin" | "gare" }.
function M.models(): { any }
	local out = {}
	local c = Village.center
	local function put(kind: string, name: string?, x: number, y: number, z: number)
		if name then
			table.insert(out, { kind = kind, name = name, x = x, y = y, z = z })
		end
	end
	for _, b in VillageKit.layout(Village) do
		put("batiment", b.model or b.skin, c.x + b.dx, c.y, c.z + b.dz)
	end
	for _, p in VillageKit.props(Village, WorldLife) do
		local d = WorldLife.Props[p.kind]
		put("mobilier", d and d.model, c.x + p.x, c.y, c.z + p.z)
	end
	for _, p in Village.plantings do
		put("sapin", p.model, c.x + p.dx, c.y, c.z + p.dz)
	end
	for _, l in Lifts.list(false) do
		if l.enabled then
			put("gare", DecorFit.stationModel(l.type, "bottom"), l.bottom.x, l.bottom.y, l.bottom.z)
			put("gare", DecorFit.stationModel(l.type, "top"), l.top.x, l.top.y, l.top.z)
		end
	end
	return out
end
local MODELS = M.models()

-- cam : { x, y, z } ; retourne { parts, tris, hidden (pièces masquées), byKind = { [kind] = tris } }
function M.scene(cam: any, quality: number, light: boolean, mobile: boolean?): any
	local r = { parts = 0, tris = 0, hidden = 0, byKind = {} }
	local lod = nil
	if light and quality < PerfBudget.Plantings.fullFromQuality then
		lod = PerfKit.forestLodCfg(PerfKit.forestCaps(PerfBudget, quality, mobile == true, WorldLife.Forest), Forest)
		lod.lod.cull = math.huge
	end
	for _, m in MODELS do
		local flat = math.sqrt((m.x - cam.x) ^ 2 + (m.z - cam.z) ^ 2)
		local d = math.sqrt(flat ^ 2 + (m.y - cam.y) ^ 2)
		if d > M.RADIUS then
			continue
		end
		local name = m.name
		if m.kind == "sapin" and lod then
			name = ForestPlan.modelFor(lod, name, flat)
		end
		local n, tris, dn, dtris = M.count(name)
		if light and PerfKit.hideFar(PerfBudget.Details, quality, false, d - (half[name] or 0)) then
			n -= dn
			tris -= dtris
			r.hidden += dn
		end
		r.parts += n
		r.tris += tris
		r.byKind[m.kind] = (r.byKind[m.kind] or 0) + tris
	end
	return r
end

M.spots = { { name = "village", x = 3200, y = 135, z = 3650 }, { name = "mi-pente", x = 2700, y = 300, z = 3345 } }

return M
