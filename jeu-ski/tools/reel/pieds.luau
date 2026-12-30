-- Pieds du mobilier et des bâtiments du village sur un vrai serveur : écart entre le bas du modèle et ce qui le porte (neige ou pavé).
local SSS, RS, WS = game:GetService("ServerScriptService"), game:GetService("ReplicatedStorage"), workspace
--@inclure ServerScriptService/Tracks/MountainBootstrap.server.luau SSS.Tracks.MountainBootstrap
local lib = RS:WaitForChild("DecorModels", 20)
local t0 = os.clock()
while lib and lib:GetAttribute("Loaded") ~= true and os.clock() - t0 < 90 do
	task.wait(0.5)
end
task.wait(4)
local c = require(RS.Config.Village).center
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
local by: { [string]: { number } } = {}
for _, d in WS:GetDescendants() do
	if d:IsA("Model") and d:GetAttribute("SwappedFrom") then
		local cf, size = d:GetBoundingBox()
		if math.abs(cf.X - c.x) < 230 and math.abs(cf.Z - c.z) < 230 then
			local bottom = cf.Y - size.Y / 2
			rp.FilterDescendantsInstances = { d }
			local h = WS:Raycast(Vector3.new(cf.X, bottom + 2.5, cf.Z), Vector3.new(0, -30, 0), rp)
			local g = if h then bottom - h.Position.Y else 99
			local e = by[d.Name] or { 0, 99, -99 }
			e[1] += 1
			e[2], e[3] = math.min(e[2], g), math.max(e[3], g)
			by[d.Name] = e
		end
	end
end
local out = {}
for k, e in by do
	table.insert(out, ("%s ×%d : %.2f à %.2f"):format(k, e[1], e[2], e[3]))
end
table.sort(out)
return out
