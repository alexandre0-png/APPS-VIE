-- Construit le MONDE ENTIER sur un vrai serveur Roblox avec les scripts du jeu (terrain, pistes, village, remontées, modèles Blender), puis mesure :
-- durée, erreurs, relief réel le long des pistes, modèles enfoncés ou flottants, gares.
local SSS, RS, WS = game:GetService("ServerScriptService"), game:GetService("ReplicatedStorage"), workspace
local t0 = os.clock()
local R = {}
--@inclure ServerScriptService/Tracks/MountainBootstrap.server.luau SSS.Tracks.MountainBootstrap
R.construction_s = os.clock() - t0
R.etapes = WS:GetAttribute("WorldStages")
R.blocs = WS:GetAttribute("TerrainBlocks")
t0 = os.clock()
--@inclure ServerScriptService/Lifts/LiftService.server.luau SSS.Lifts.LiftService
R.remontees_s = os.clock() - t0
t0 = os.clock()
local lib = RS:WaitForChild("DecorModels", 20)
while lib and lib:GetAttribute("Loaded") ~= true and os.clock() - t0 < 90 do
	task.wait(0.5)
end
task.wait(3)
R.modeles_s = os.clock() - t0
R.modeles = #game:GetService("ServerStorage").DecorModels:GetChildren()

local TrackKit = require(RS.Shared.TrackKit)
local Tracks = require(RS.Config.Tracks)
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { WS.Terrain }
rp.IgnoreWater = true
local function ground(x: number, y: number, z: number): number?
	local h = WS:Raycast(Vector3.new(x, y + 60, z), Vector3.new(0, -200, 0), rp)
	return h and h.Position.Y or nil
end
R.pistes = {}
for _, def in Tracks.list(false) do
	if def.loadAtStart then
		local prep = TrackKit.prepare(def)
		local n, miss, worst, sum, at = 0, 0, 0, 0, ""
		for s = 0, def.length, 15 do
			for _, lat in { -0.8, -0.4, 0, 0.4, 0.8 } do
				local w = TrackKit.worldPoint(prep, s, lat * def.bounds.pisteHalfWidth)
				local want = TrackKit.heightAt(prep, w.x, w.z)
				local g = ground(w.x, want, w.z)
				n += 1
				if not g then
					miss += 1
				else
					local e = math.abs(g - want)
					sum += e
					if e > worst then
						worst, at = e, ("s=%d lat=%.1f"):format(s, lat)
					end
				end
			end
		end
		table.insert(R.pistes, ("%s : %d points, sans sol %d, écart moyen %.2f, pire %.2f (%s)"):format(def.id, n, miss, sum / n, worst, at))
	end
end
-- Modèles posés : base par rapport au sol sous le centre.
R.poses = {}
local count = 0
for _, m in WS:GetDescendants() do
	if m:IsA("Model") and m:GetAttribute("SwappedFrom") then
		count += 1
		local p = m:GetPivot().Position
		local g = ground(p.X, p.Y, p.Z)
		local d = g and (p.Y - g) or 999
		if math.abs(d) > 1.5 then
			table.insert(R.poses, ("%s (%.0f, %.0f, %.0f) base - sol = %.1f"):format(m.Name, p.X, p.Y, p.Z, d))
		end
	end
end
R.modeles_poses = count
R.gares = {}
for _, f in WS.Lifts:GetChildren() do
	for _, n in { "StationBottom", "StationTop" } do
		local pad = f:FindFirstChild(n)
		if pad then
			local g = ground(pad.Position.X, pad.Position.Y, pad.Position.Z)
			local d = g and (pad.Position.Y - pad.Size.Y / 2 - g) or 999
			if math.abs(d) > 1 then
				table.insert(R.gares, ("%s %s : %.1f"):format(f.Name, n, d))
			end
		end
	end
end
R.instances = #WS:GetDescendants()
R.memoire_mo = game:GetService("Stats"):GetTotalMemoryUsageMb()
return R
