-- Étalonnage : où se trouve la surface réelle (raycast) d'une colonne de voxels selon l'occupation de la dernière cellule ?
local T = workspace.Terrain
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { T }
local out = { "plat : occupation de la cellule haute (cellule [0,4[), une cellule pleine dessous" }
local function write(ox: number, f: (number, number) -> number)
	-- colonne : f(x,z) = hauteur voulue ; cellules y = -16..24
	local n, ny = 16, 10
	local mat, occ = {}, {}
	for x = 1, n do
		mat[x], occ[x] = {}, {}
		for y = 1, ny do
			mat[x][y], occ[x][y] = {}, {}
			for z = 1, n do
				local bottom = -16 + (y - 1) * 4
				local o = math.clamp((f((x - 0.5) * 4, (z - 0.5) * 4) - bottom) / 4, 0, 1)
				occ[x][y][z] = o
				mat[x][y][z] = if o > 0 then Enum.Material.Snow else Enum.Material.Air
			end
		end
	end
	T:WriteVoxels(Region3.new(Vector3.new(ox, -16, 0), Vector3.new(ox + n * 4, 24, n * 4)), 4, mat, occ)
end
local function hit(x: number, z: number): number
	local h = workspace:Raycast(Vector3.new(x, 60, z), Vector3.new(0, -120, 0), rp)
	return h and h.Position.Y or -999
end
local HS = { 0, 0.4, 0.8, 1.2, 1.6, 2, 2.4, 2.8, 3.2, 3.6, 4, 5, 6, 7, 8 }
local SL = { 0.1, 0.25, 0.5, 0.8, 1.2 }
for i, h in HS do
	write(i * 128, function()
		return h
	end)
end
for i, slope in SL do
	write((#HS + i) * 128, function(x)
		return -10 + x * slope
	end)
end
local waited = 0
while hit(128 + 32, 32) < -900 and waited < 20 do
	waited += task.wait(0.1)
end
table.insert(out, ("collision prête après %.2f s"):format(waited))
task.wait(2)
for i, h in HS do
	local y = hit(i * 128 + 32, 32)
	table.insert(out, ("voulu %.1f -> surface %.3f (écart %+.3f)"):format(h, y, y - h))
end
for i, slope in SL do
	local ox = (#HS + i) * 128
	local s, a, b, n = 0, 99, -99, 0
	for x = 12, math.min(40, 26 / slope), 0.7 do
		local e = hit(ox + x, 33) - (-10 + x * slope)
		s += e
		n += 1
		a, b = math.min(a, e), math.max(b, e)
	end
	table.insert(out, ("pente %.2f -> écart moyen %+.3f (%.3f à %.3f)"):format(slope, s / n, a, b))
end
return out
