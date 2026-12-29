-- Charge chaque modèle de décor comme DecorLoader (InsertService:LoadAsset) et compare sa taille au catalogue.
local RS = game:GetService("ReplicatedStorage")
local Ins = game:GetService("InsertService")
local Assets = require(RS.Config.DecorAssets)
local Fit = require(RS.Shared.DecorFit)
local sizes = {}
for _, m in require(RS.Config.DecorModels).Models do
	sizes[m.name] = m.size
end
local names, i, live = {}, 0, 0
for n in Assets do
	table.insert(names, n)
end
table.sort(names)
local bad, ok, parts, dur, t0 = {}, 0, 0, 0, os.clock()
local dbl, fid = {}, {}
local function worker()
	live += 1
	while i < #names do
		i += 1
		local n = names[i]
		local t = os.clock()
		local good, c = pcall(Ins.LoadAsset, Ins, Assets[n])
		dur = math.max(dur, os.clock() - t)
		if not good then
			table.insert(bad, n .. " : " .. tostring(c))
			continue
		end
		local model = c:FindFirstChildWhichIsA("Model") or c
		local s = model:GetExtentsSize()
		local mp = 0
		for _, d in c:GetDescendants() do
			if d:IsA("MeshPart") then
				mp += 1
				fid[tostring(d.RenderFidelity)] = (fid[tostring(d.RenderFidelity)] or 0) + 1
			end
		end
		parts += mp
		ok += 1
		if sizes[n] then
			local fits, worst = Fit.fit({ s.X, s.Y, s.Z }, sizes[n])
			if not fits then
				table.insert(bad, ("%s : taille %.1f x %.1f x %.1f, catalogue %s (écart %s)"):format(n, s.X, s.Y, s.Z, table.concat(sizes[n], " x "), tostring(worst)))
			end
		end
		c:Destroy()
	end
	live -= 1
end
for _ = 1, 4 do
	task.spawn(worker)
end
while live > 0 do
	task.wait(0.2)
end
for _, b in bad do
	warn(b)
end
return { modeles = #names, charges = ok, problemes = #bad, meshparts = parts, secondes = os.clock() - t0, pire_modele_s = dur, fidelite = fid }
