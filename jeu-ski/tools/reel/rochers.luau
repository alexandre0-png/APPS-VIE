-- Rochers des itinéraires freeride sur un vrai serveur : modèle posé, solide, base enfoncée dans la neige tout autour.
local SSS, RS, WS = game:GetService("ServerScriptService"), game:GetService("ReplicatedStorage"), workspace
--@inclure ServerScriptService/Tracks/MountainBootstrap.server.luau SSS.Tracks.MountainBootstrap
local lib = RS:WaitForChild("DecorModels", 20)
local t0 = os.clock()
while lib and lib:GetAttribute("Loaded") ~= true and os.clock() - t0 < 90 do
	task.wait(0.5)
end
task.wait(4)
local ground, any = RaycastParams.new(), RaycastParams.new()
ground.FilterType, any.FilterType = Enum.RaycastFilterType.Include, Enum.RaycastFilterType.Include
ground.FilterDescendantsInstances = { WS.Terrain }
local out = {}
for _, p in WS:GetDescendants() do
	if p:IsA("BasePart") and string.match(p.Name, "^Rock_%d+$") and p.Parent and p.Parent.Name == "Rocks" then
		local lo, hi = 99, -99
		for i = 0, 7 do
			local a = i * math.pi / 4
			local foot = p.CFrame:PointToWorldSpace(Vector3.new(math.cos(a) * p.Size.X * 0.6, -p.Size.Y / 2, math.sin(a) * p.Size.Z * 0.6))
			local h = WS:Raycast(foot + Vector3.new(0, 20, 0), Vector3.new(0, -60, 0), ground)
			local gap = if h then foot.Y - h.Position.Y else 99
			lo, hi = math.min(lo, gap), math.max(hi, gap)
		end
		any.FilterDescendantsInstances = { p }
		local hit = WS:Spherecast(p.Position - Vector3.new(20, 0, 0), 1.1, Vector3.new(40, 0, 0), any)
		table.insert(
			out,
			("%s %s modèle %s, solide %s, bas/neige %.2f à %.2f, dépasse de %.1f, (%.0f, %.0f, %.0f)"):format(
				p.Parent.Parent.Name,
				p:GetAttribute("ModelName"),
				tostring(p:GetAttribute("Swapped")),
				tostring(hit ~= nil),
				lo,
				hi,
				p.Size.Y / 0.85 + (lo + hi) / 2,
				p.Position.X,
				p.Position.Y,
				p.Position.Z
			)
		)
	end
end
table.sort(out)
return out
