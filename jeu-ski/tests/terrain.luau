-- Tests Lune de TerrainPlan : dimensions des blocs, occupations valides, couverture complète, cohérence avec heightAt, temps de calcul.
local process = require("@lune/process")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local TerrainPlan = require("../src/ServerScriptService/Tracks/TerrainPlan")
local PisteTest = require("../src/ReplicatedStorage/Config/Tracks/PisteTest")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local prep = TrackKit.prepare(PisteTest, 4)
local t0 = os.clock()
local dimsOk, occOk, matOk = true, true, true
local voxels, solid = 0, 0
local columns: { [string]: number } = {} -- hauteur recomposée par colonne (vx,vz)
local covered = {}
local chunks = TerrainPlan.run(prep, TrackKit, function(c)
	if #c.materials ~= c.nx or #c.occupancy ~= c.nx then
		dimsOk = false
	end
	for i = 1, c.nx do
		if #c.materials[i] ~= c.ny or #c.occupancy[i] ~= c.ny then
			dimsOk = false
		end
		for j = 1, c.ny do
			if #c.materials[i][j] ~= c.nz or #c.occupancy[i][j] ~= c.nz then
				dimsOk = false
			end
			for k = 1, c.nz do
				local occ, mat = c.occupancy[i][j][k], c.materials[i][j][k]
				voxels += 1
				if occ < 0 or occ > 1 or occ ~= occ then
					occOk = false
				end
				if (occ <= 0) ~= (mat == "Air") then
					matOk = false
				end
				if mat ~= "Air" and mat ~= "Snow" and mat ~= "Rock" and mat ~= "Glacier" and mat ~= "Slate" then
					matOk = false
				end
				if occ > 0 then
					solid += 1
				end
				-- hauteur de colonne = base du voxel + occupation partielle du plus haut voxel plein
				local key = (c.vx + i - 1) .. "," .. (c.vz + k - 1)
				local y = (c.vy + j - 1) * 4 + occ * 4
				if occ > 0 and (columns[key] == nil or y > columns[key]) then
					columns[key] = y
				end
				covered[key] = true
			end
		end
	end
end)
local elapsed = os.clock() - t0

check("au moins un bloc", chunks > 0)
check("dimensions des tableaux cohérentes", dimsOk)
check("occupations dans [0,1]", occOk)
check("matériaux cohérents (Air ⇔ occupation 0)", matOk)

local vx0, vx1, vz0, vz1 = TerrainPlan.extent(prep)
check("toutes les colonnes de l'étendue sont écrites", (vx1 - vx0 + 1) * (vz1 - vz0 + 1) == (function()
	local n = 0
	for _ in pairs(covered) do
		n += 1
	end
	return n
end)())

-- Le terrain écrit suit heightAt à ±1 voxel (4 studs) près en plusieurs points de l'axe.
local worst = 0
for s = 0, PisteTest.length, 60 do
	local w = TrackKit.worldPoint(prep, s, 0)
	local h = TrackKit.heightAt(prep, w.x, w.z)
	local key = math.floor(w.x / 4) .. "," .. math.floor(w.z / 4)
	local got = columns[key]
	if got == nil then
		worst = math.huge
	else
		worst = math.max(worst, math.abs(got - h))
	end
end
check(("terrain ≈ heightAt sur l'axe (écart max %.2f studs)"):format(worst), worst <= 4)

print(("terrain : %d blocs, %d voxels, %d pleins, %.2f s (calcul pur)"):format(chunks, voxels, solid, elapsed))
check("calcul < 30 s (Lune, indicatif)", elapsed < 30)
print(("terrain : %d OK, %d échec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
