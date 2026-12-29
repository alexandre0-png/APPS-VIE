-- Gares de télécabine : relief sous l'emprise du modèle (70 × 40) et objets voisins qui le traverseraient.
local SSS, RS, WS = game:GetService("ServerScriptService"), game:GetService("ReplicatedStorage"), workspace
--@inclure ServerScriptService/Tracks/MountainBootstrap.server.luau SSS.Tracks.MountainBootstrap
--@inclure ServerScriptService/Lifts/LiftService.server.luau SSS.Lifts.LiftService
task.wait(12)
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { WS.Terrain }
local R = {}
for _, m in WS:GetDescendants() do
	if m:IsA("Model") and string.sub(m.Name, 1, 15) == "Gondola_Station" then
		local cf, size = m:GetBoundingBox()
		local base = m:GetPivot().Position.Y
		local lo, hi = math.huge, -math.huge
		for x = -0.5, 0.5, 0.1 do
			for z = -0.5, 0.5, 0.1 do
				local p = (cf * CFrame.new(x * size.X, 0, z * size.Z)).Position
				local h = WS:Raycast(Vector3.new(p.X, base + 60, p.Z), Vector3.new(0, -160, 0), rp)
				local y = h and h.Position.Y - base or -99
				lo, hi = math.min(lo, y), math.max(hi, y)
			end
		end
		local near = {}
		local op = OverlapParams.new()
		op.FilterType = Enum.RaycastFilterType.Exclude
		op.FilterDescendantsInstances = { m, WS.Terrain }
		op.MaxParts = 200
		for _, d in WS:GetDescendants() do
			if d:IsA("BasePart") and not d:IsDescendantOf(m) and d.Transparency < 1 and d ~= WS.Terrain then
				local l = cf:PointToObjectSpace(d.Position)
				if math.abs(l.X) < size.X / 2 and math.abs(l.Z) < size.Z / 2 and math.abs(l.Y) < size.Y / 2 + 4 then
					local k = d.Parent.Name .. "/" .. d.Name
					near[k] = (near[k] or 0) + 1
				end
			end
		end
		local roue = m:FindFirstChild("Roue__6B727C__metal", true)
		local ens = m:FindFirstChild("Enseigne__23405E", true)
		table.insert(R, { m.Name, tostring(m:GetPivot().Position), "relief " .. lo .. " à " .. hi, "roue " .. tostring(roue and roue.Position), "enseigne " .. tostring(ens and ens.Position), near })
	end
end
return R
