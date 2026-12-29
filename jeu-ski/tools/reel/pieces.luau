-- Relevé pièce par pièce (nom, centre par rapport au pivot, taille) de chaque modèle téléversé : comparé aux FBX par assets/src/gen_decor_real.py.
local RS = game:GetService("ReplicatedStorage")
local Ins = game:GetService("InsertService")
local Assets = require(RS.Config.DecorAssets)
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
			local piv = m:GetPivot()
			local s = m:GetExtentsSize()
			local l = { ("%.4f,%.4f,%.4f"):format(s.X, s.Y, s.Z) }
			for _, d in m:GetDescendants() do
				if d:IsA("BasePart") then
					local p = piv:PointToObjectSpace(d.Position)
					table.insert(l, ("%s,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f"):format(d.Name, p.X, p.Y, p.Z, d.Size.X, d.Size.Y, d.Size.Z))
				end
			end
			out[n] = table.concat(l, ";")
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
return out
