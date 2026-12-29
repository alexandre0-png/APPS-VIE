-- Exporte la géométrie du monde construit sur un vrai serveur (pièces visibles, modèles posés) pour la rendre dans Blender :
-- tools/reel/rendre_monde.py. Sortie : lignes « P|… » (pièce simple) et « M|… » (modèle Blender).
local SSS, RS, WS = game:GetService("ServerScriptService"), game:GetService("ReplicatedStorage"), workspace
--@inclure ServerScriptService/Tracks/MountainBootstrap.server.luau SSS.Tracks.MountainBootstrap
--@inclure ServerScriptService/Lifts/LiftService.server.luau SSS.Lifts.LiftService
local lib = RS:WaitForChild("DecorModels", 20)
local t0 = os.clock()
while lib and lib:GetAttribute("Loaded") ~= true and os.clock() - t0 < 90 do
	task.wait(0.5)
end
task.wait(3)
local out = {}
local function cf(c: CFrame): string
	local t = { c:GetComponents() }
	local s = {}
	for i, v in t do
		s[i] = if i <= 3 then ("%.2f"):format(v) else ("%.4f"):format(v)
	end
	return table.concat(s, ",")
end
for _, d in WS:GetDescendants() do
	if d:IsA("Model") and d:GetAttribute("SwappedFrom") then
		table.insert(out, ("M|%s|%s"):format(d.Name, cf(d:GetPivot())))
	elseif d:IsA("BasePart") and d.Transparency < 0.95 and d ~= WS.Terrain then
		local m = d:FindFirstAncestorWhichIsA("Model")
		local swapped = false
		while m do
			if m:GetAttribute("SwappedFrom") then
				swapped = true
				break
			end
			m = m:FindFirstAncestorWhichIsA("Model")
		end
		if not swapped then
			local shape = if d:IsA("Part") then d.Shape.Name else d.ClassName
			table.insert(
				out,
				("P|%s|%s|%.2f,%.2f,%.2f|%s|%s|%s|%.2f|%s"):format(
					d.Name,
					cf(d.CFrame),
					d.Size.X,
					d.Size.Y,
					d.Size.Z,
					d.Color:ToHex(),
					d.Material.Name,
					shape,
					d.Transparency,
					d:GetAttribute("ModelName") or ""
				)
			)
		end
	end
end
local text = {}
for i = 1, #out, 400 do
	table.insert(text, table.concat(out, "\n", i, math.min(#out, i + 399)))
end
return text
