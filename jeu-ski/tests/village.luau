-- Tests Lune du village : implantation valide, plateau plat, cuvette infranchissable, terrain écrit par blocs.
local process = require("@lune/process")
local VillageKit = require("../src/ReplicatedStorage/Shared/VillageKit")
local Village = require("../src/ReplicatedStorage/Config/Village")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local TerrainPlan = require("../src/ServerScriptService/Tracks/TerrainPlan")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local function copy(t: any): any
	if type(t) ~= "table" then
		return t
	end
	local c = {}
	for k, v in pairs(t) do
		c[k] = copy(v)
	end
	return c
end

local errs = VillageKit.validate(Village, Lifts)
for _, e in ipairs(errs) do
	print("  erreur : " .. e)
end
check("village valide", #errs == 0)

local c = Village.center
local h0 = VillageKit.heightAt(Village, c.x, c.z)
check("plateau à l'altitude du village", h0 == c.y)
check("plateau plat jusqu'au bord", VillageKit.heightAt(Village, c.x + Village.halfSize.x, c.z + Village.halfSize.z) == c.y)
local hRidge = VillageKit.heightAt(Village, c.x + Village.halfSize.x + Village.basin.ramp + 5, c.z)
check("crête >= 40 studs au-dessus du plateau", hRidge - c.y >= 40)
check("monotone vers l'extérieur", VillageKit.heightAt(Village, c.x + 300, c.z) < VillageKit.heightAt(Village, c.x + 330, c.z))
local _, mat = VillageKit.heightAt(Village, c.x + 400, c.z)
check("neige hors cuvette (la roche vient de la pente, TerrainPlan.shade)", mat == "Snow")

-- Écriture par blocs : étendue couvre plateau + cuvette, tableaux cohérents.
local pad = Village.basin.ramp + TerrainPlan.MARGIN
local vx0, vx1, vz0, vz1 = TerrainPlan.extentFromRect(c.x - Village.halfSize.x, c.x + Village.halfSize.x, c.z - Village.halfSize.z, c.z + Village.halfSize.z, pad)
local dimsOk, voxels, centerSolid = true, 0, false
local chunks = TerrainPlan.runField(vx0, vx1, vz0, vz1, function(x, z)
	return VillageKit.heightAt(Village, x, z)
end, function(ch)
	if #ch.materials ~= ch.nx or #ch.occupancy[1] ~= ch.ny or #ch.occupancy[1][1] ~= ch.nz then
		dimsOk = false
	end
	voxels += ch.nx * ch.ny * ch.nz
end)
check("blocs écrits", chunks > 0 and voxels > 0)
check("tableaux cohérents", dimsOk)
print(("village : %d blocs, %d voxels"):format(chunks, voxels))

-- Zone sans glisse : couvre tout le plateau (coins compris) et le sol.
local ng = VillageKit.noGlideBox(Village)
local function inBox(x: number, y: number, z: number): boolean
	return math.abs(x - ng.cx) <= ng.sx / 2 and math.abs(y - ng.cy) <= ng.sy / 2 and math.abs(z - ng.cz) <= ng.sz / 2
end
check("NoGlide couvre le centre du village", inBox(c.x, c.y + 3, c.z))
check("NoGlide couvre les 4 coins du plateau", inBox(c.x - Village.halfSize.x, c.y + 3, c.z - Village.halfSize.z) and inBox(c.x + Village.halfSize.x, c.y + 3, c.z + Village.halfSize.z))
check("NoGlide couvre la gare de la télécabine", inBox(c.x + Village.gondolaStation.dx, c.y + 3, c.z + Village.gondolaStation.dz))
check("NoGlide ne déborde pas (point à 60 studs hors plateau)", not inBox(c.x + Village.halfSize.x + 60, c.y + 3, c.z))

local function mut(f: (any) -> ()): number
	local v = copy(Village)
	f(v)
	return #VillageKit.validate(v, Lifts)
end
check("rejette bâtiment hors plateau", mut(function(v)
	v.buildings[4].dx = -240
end) > 0)
check("rejette chevauchement", mut(function(v)
	v.buildings[2].dx = v.buildings[1].dx + 10
end) > 0)
check("rejette bâtiment sur la place", mut(function(v)
	v.buildings[1].dx = 0
	v.buildings[1].dz = 20
end) > 0)
check("rejette spawn hors place", mut(function(v)
	v.spawn.dz = -150
end) > 0)
check("rejette gare décalée", mut(function(v)
	v.gondolaStation.dx = -40
end) > 0)
check("rejette crête trop basse", mut(function(v)
	v.basin.ridgeHeight = 10
end) > 0)
check("rejette hub inconnu", mut(function(v)
	v.buildings[1].hub = "casino"
end) > 0)
check("rejette id dupliqué", mut(function(v)
	v.buildings[2].id = "office"
end) > 0)

-- ===== Monde vivant : village dense et organisé =====
local WorldLife = require("../src/ReplicatedStorage/Config/WorldLife")
local DecorModels = require("../src/ReplicatedStorage/Config/DecorModels")
local fs = require("@lune/fs")
local builderSrc = fs.readFile((if fs.isDir("src") then "src" else "jeu-ski/src") .. "/ServerScriptService/Village/VillageBuilder.luau")

local layout = VillageKit.layout(Village)
local sizesByModel = {}
for _, m in ipairs(DecorModels.Models) do
	sizesByModel[m.name] = m.size
end
check("village dense : >= 30 structures (hors gare)", #layout >= 30)
check(
	"hubs conservés (office, location, VIP)",
	(function()
		local n = 0
		for _, b in ipairs(layout) do
			if b.hub then
				n += 1
			end
		end
		return n == 3
	end)()
)
local kinds = {}
for _, b in ipairs(layout) do
	kinds[b.kind] = (kinds[b.kind] or 0) + 1
	if b.model then
		check("modèle du catalogue : " .. b.model, sizesByModel[b.model] ~= nil)
		local sz = sizesByModel[b.model]
		if sz then
			check("taille conforme au catalogue : " .. b.id, sz[1] == b.size[1] and sz[2] == b.size[2] and sz[3] == b.size[3])
		end
	end
end
for _, k in ipairs({ "hotel", "restaurant", "shop", "chalet", "mazot", "school", "nursery", "garage", "hub" }) do
	check("quartier : au moins un « " .. k .. " »", (kinds[k] or 0) >= 1)
	check("type connu de WorldLife : " .. k, WorldLife.Kinds[k] ~= nil)
end
-- Les façades regardent la rue ciblée (produit scalaire avant · direction vers l'axe de la rue > 0).
for _, b in ipairs(layout) do
	if b.faces and b.faces ~= "plaza" and b.yaw ~= nil then
		local st = VillageKit.street(Village, b.faces)
		check("rue connue : " .. b.id, st ~= nil)
		if st then
			local tx = if st.axis == "x" then math.clamp(b.dx, st.a, st.b) else st.at
			local tz = if st.axis == "x" then st.at else math.clamp(b.dz, st.a, st.b)
			local r = math.rad(b.yaw)
			local dot = math.sin(r) * (tx - b.dx) + math.cos(r) * (tz - b.dz)
			check("façade tournée vers sa rue : " .. b.id, dot > 0)
			check("lacet au quart de tour : " .. b.id, b.yaw % 90 == 0)
		end
	end
end
check(
	"faceYaw cardinal",
	VillageKit.faceYaw(0, 150, 0, 100) == 180
		and VillageKit.faceYaw(-142, 30, -110, 30) == 90
		and VillageKit.faceYaw(88, 30, 110, 30) == 90
		and VillageKit.faceYaw(-88, 30, -110, 30) == -90
		and VillageKit.faceYaw(0, 0, 0, 10) == 0
)

local props = VillageKit.props(Village, WorldLife)
local props2 = VillageKit.props(Village, WorldLife)
check("accessoires déterministes", #props == #props2 and props[#props].x == props2[#props2].x and props[#props].z == props2[#props2].z)
for _, t in ipairs(Village.plantings) do
	local free = not VillageKit.plazaContains(Village, t.dx, t.dz) or t.planter
	for _, b in ipairs(VillageKit.layout(Village)) do
		local x0, x1, z0, z1 = VillageKit.footprint(b)
		if t.dx > x0 - 3 and t.dx < x1 + 3 and t.dz > z0 - 3 and t.dz < z1 + 3 then
			free = false
		end
	end
	for _, st in ipairs(Village.streets) do
		local r = VillageKit.streetRect(st)
		if t.dx > r[1] - 2 and t.dx < r[2] + 2 and t.dz > r[3] - 2 and t.dz < r[4] + 2 then
			free = false
		end
	end
	check(("sapin planté hors bâtiment et rue (%d, %d)"):format(t.dx, t.dz), free)
end
check("accessoires bornés", #props <= WorldLife.Village.maxProps and #props >= 40)
local counts = {}
for _, p in ipairs(props) do
	counts[p.kind] = (counts[p.kind] or 0) + 1
	check("type d'accessoire défini : " .. p.kind, WorldLife.Props[p.kind] ~= nil)
	local inside = false
	for _, b in ipairs(layout) do
		local x0, x1, z0, z1 = VillageKit.footprint(b)
		if p.x > x0 and p.x < x1 and p.z > z0 and p.z < z1 then
			inside = true
		end
	end
	check(("accessoire %s (%.0f,%.0f) hors bâtiment"):format(p.kind, p.x, p.z), not inside)
	check("accessoire dans le plateau", math.abs(p.x) < Village.halfSize.x - 5 and math.abs(p.z) < Village.halfSize.z - 5)
end
check("lampadaires >= 12, <= plafond", (counts.lamp or 0) >= 12 and (counts.lamp or 0) <= WorldLife.Village.maxLamps)
for _, k in ipairs({ "fountain", "bench", "logs", "snowman", "skirack", "banner", "groomer" }) do
	check("accessoire présent : " .. k, (counts[k] or 0) >= 1)
end
for kind, def in pairs(WorldLife.Props) do
	if def.model then
		check("modèle d'accessoire au catalogue : " .. def.model, sizesByModel[def.model] ~= nil)
		local sz = sizesByModel[def.model]
		check("taille d'accessoire conforme : " .. kind, sz ~= nil and sz[1] == def.size[1] and sz[2] == def.size[2] and sz[3] == def.size[3])
	end
end
-- Chemins déneigés : de la porte à la rue, sans traverser un autre bâtiment.
local paths = 0
for _, b in ipairs(layout) do
	if VillageKit.path(Village, b, 4) then
		paths += 1
	end
end
check("chemins de porte générés (>= 12)", paths >= 12)
-- Mutations : rue sur un bâtiment, cible inconnue, structure hors plateau.
check("rejette rue sur un bâtiment", mut(function(v)
	v.streets[1].at = 150
end) > 0)
check("rejette cible faces inconnue", mut(function(v)
	v.extra[1].faces = "nulle_part"
end) > 0)
check("rejette structure supplémentaire hors plateau", mut(function(v)
	v.extra[1].dx = 245
end) > 0)
check("rejette chevauchement entre structures supplémentaires", mut(function(v)
	v.extra[2].dx = v.extra[1].dx
	v.extra[2].dz = v.extra[1].dz
end) > 0)
check("rejette patinoire sur un bâtiment", mut(function(v)
	v.flats[1].dx = 150
	v.flats[1].dz = -110
end) > 0)
-- Patinoire : bande continue sauf à l'entrée, assez large pour passer, et tournée vers le passage entre l'école et la garderie.
do
	local f = Village.flats[1]
	local pieces = VillageKit.rink(f)
	local hx, hz = f.size[1] / 2, f.size[3] / 2
	local function blocked(x: number, z: number): boolean
		for _, q in ipairs(pieces) do
			if q.kind == "board" and math.abs(x - q.x) <= q.sx / 2 and math.abs(z - q.z) <= q.sz / 2 then
				return true
			end
		end
		return false
	end
	local holes = { n = 0, lo = 99, hi = -99, other = 0 }
	for i = -hx * 10, hx * 10 do
		local x = i / 10
		if not blocked(x, hz + 0.2) then
			holes.n += 1
			holes.lo, holes.hi = math.min(holes.lo, x), math.max(holes.hi, x)
		end
		holes.other += if blocked(x, -hz - 0.2) then 0 else 1
	end
	for i = -hz * 10, hz * 10 do
		for _, s in ipairs({ -1, 1 }) do
			holes.other += if blocked(s * (hx + 0.2), i / 10) then 0 else 1
		end
	end
	check("patinoire : bande sans trou ailleurs qu'à l'entrée", holes.other == 0)
	check("patinoire : entrée de 6 studs au moins, d'un seul tenant", holes.hi - holes.lo >= 6 and math.abs(holes.n - ((holes.hi - holes.lo) * 10 + 1)) < 1.5)
	local free = true
	for _, b in ipairs(VillageKit.layout(Village)) do
		local x0, x1, z0, z1 = VillageKit.footprint(b)
		if f.dx + f.gate.at > x0 - 3 and f.dx + f.gate.at < x1 + 3 and z0 > f.dz + hz and z0 < -60 and z1 > f.dz then
			free = false
		end
	end
	check("patinoire : l'entrée donne sur un passage libre", free)
end
-- Pieds des objets : pavé reconnu, neige ailleurs.
check("lampadaire de rue : hors du pavé, donc posé sur la neige", not VillageKit.onStreet(Village, 0, 115) and VillageKit.onStreet(Village, 0, 100))
-- Contrats du constructeur : tags pour Ambiances, fumée bornée, repli procédural par ModelName.
for _, needle in ipairs({ '"NightWindow"', '"NightSign"', '"NightLamp"', "ParticleEmitter", "maxSmoke", '"ModelName"', "light.Enabled = false" }) do
	check("constructeur : " .. needle, string.find(builderSrc, needle, 1, true) ~= nil)
end

print(("village : %d OK, %d échec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
