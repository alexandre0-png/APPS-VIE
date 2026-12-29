-- Par modèle : échelle réelle / catalogue sur chaque axe, position du pivot dans la boîte, plus grande pièce, rotation.
local RS = game:GetService("ReplicatedStorage")
local Ins = game:GetService("InsertService")
local Assets = require(RS.Config.DecorAssets)
local sizes = {}
for _, m in require(RS.Config.DecorModels).Models do
	sizes[m.name] = m.size
end
local names, i, live = {}, 0, 0
for n in Assets do
	table.insert(names, n)
end
table.sort(names)
local out = {}
local function worker()
	live += 1
	while i < #names do
		i += 1
		local n = names[i]
		local good, c = pcall(Ins.LoadAsset, Ins, Assets[n])
		if good then
			local m = c:FindFirstChildWhichIsA("Model") or c
			local cf, s = m:GetBoundingBox()
			local p = m:GetPivot()
			local rel = cf:PointToObjectSpace(p.Position)
			local big, mn, rot = 0, 1e9, 0
			for _, d in m:GetDescendants() do
				if d:IsA("BasePart") then
					big = math.max(big, d.Size.X, d.Size.Y, d.Size.Z)
					mn = math.min(mn, d.Size.X, d.Size.Y, d.Size.Z)
					local _, ang = d.CFrame:ToAxisAngle()
					rot = math.max(rot, math.abs(ang))
				end
			end
			local e = sizes[n]
			local r = e and ("%.1f/%.1f/%.1f"):format(s.X / e[1], s.Y / e[2], s.Z / e[3]) or ("%.1fx%.1fx%.1f"):format(s.X, s.Y, s.Z)
			table.insert(
				out,
				("%s | %s | pivot %.2f %.2f %.2f | max %.0f min %.2f | rot %.2f | scale %.2f | prim %s"):format(
					n,
					r,
					rel.X / s.X,
					rel.Y / s.Y,
					rel.Z / s.Z,
					big,
					mn,
					rot,
					m:IsA("Model") and m:GetScale() or -1,
					tostring(m:IsA("Model") and m.PrimaryPart)
				)
			)
			c:Destroy()
		end
	end
	live -= 1
end
for _ = 1, 4 do
	task.spawn(worker)
end
while live > 0 do
	task.wait(0.2)
end
table.sort(out)
for _, l in out do
	print(l)
end
return #out
