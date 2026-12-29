-- Comme pieces.luau, pour un lot de modèles téléversés APRÈS la version enregistrée de la place : ids en dur (assets/models/ids.json).
-- La sortie complète le relevé tools/emu/data/decor_reel.luau (fusion, puis assets/src/gen_decor_real.py). Lancer avec REEL_MAX=100000.
local Ins = game:GetService("InsertService")
local Assets = {
	Boutique_A = 130710565245425,
	Boutique_B = 73729054382155,
	Garderie = 95826212828916,
	Gare_Remontee = 112072657088304,
	Remisage_Dameuses = 84930975706227,
	Salon_VIP = 89269470195754,
}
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
