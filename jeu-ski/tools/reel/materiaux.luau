-- Les matériaux PBR et le ciel de la place portent-ils bien leurs images sur un vrai serveur ?
local R = {}
for _, m in game:GetService("MaterialService"):GetDescendants() do
	if m:IsA("MaterialVariant") then
		local n = 0
		for _, p in { "ColorMap", "NormalMap", "RoughnessMap", "MetalnessMap" } do
			local ok, v = pcall(function()
				return (m :: any)[p]
			end)
			if ok and tostring(v):find("%d%d%d%d") then
				n += 1
			end
		end
		table.insert(R, m.Name .. " " .. m.BaseMaterial.Name .. " cartes=" .. n)
	end
end
for _, d in game:GetService("Lighting"):GetChildren() do
	table.insert(R, d.ClassName .. " " .. d.Name)
end
return R
