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

print(("village : %d OK, %d échec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
