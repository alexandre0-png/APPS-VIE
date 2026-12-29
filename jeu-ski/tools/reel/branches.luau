-- Branches en alpha mapping sur un vrai serveur : SurfaceAppearance de la place (identifiants), clonage par DecorLoader, teinte.
-- Le contenu des maillages (UV, normales) n'est pas lisible : l'API EditableMesh est coupée dans les réglages de l'expérience.
local RS = game:GetService("ReplicatedStorage")
local Assets = require(RS.Config.DecorAssets)
local Materials = require(RS.Config.Materials)
local DecorMaterials = require(RS.Shared.DecorMaterials)
local DecorLoader = require(game:GetService("ServerScriptService").Tracks.DecorLoader)
local out = { place = {}, modeles = {} }
for name in Materials.Surfaces do
	local s = RS.TreeSurfaces:FindFirstChild(name)
	out.place[name] = if s then { s.ClassName, tostring(s.AlphaMode), tostring(s.ColorMapContent.Uri), tostring(s.NormalMapContent.Uri), tostring(s.RoughnessMapContent.Uri) } else "ABSENTE"
end
local utiles = require(RS.Shared.DecorLoad).loadable(Assets) -- les modèles posés nulle part ne sont pas chargés par le jeu
local list, n = {}, 0
for name, id in utiles do
	if
		string.match(name, "^Tree_Spruce_[ABDEF]")
		or string.match(name, "^Tree_Fir")
		or string.match(name, "^Tree_Pine")
		or string.match(name, "^Sapling")
		or string.match(name, "^Tree_Larch")
		or string.match(name, "^Tree_Spruce_C")
		or string.match(name, "^Pin_Nain")
		or string.match(name, "^Shrub")
		or string.match(name, "^Bosquet")
	then
		list[name] = id
		n += 1
	end
end
DecorLoader.start(list)
local lib = RS:WaitForChild("DecorModels")
local t0 = os.clock()
while not lib:GetAttribute("Loaded") and os.clock() - t0 < 120 do
	task.wait(0.5)
end
out.charges = ("%d / %d"):format(#lib:GetChildren(), n)
for _, m in lib:GetChildren() do
	local r = { pieces = 0, surfaces = 0 }
	for _, p in m:GetDescendants() do
		if p:IsA("MeshPart") then
			r.pieces += 1
			local s = p:FindFirstChildOfClass("SurfaceAppearance")
			if s then
				r.surfaces += 1
				local copie = p:Clone()
				local c = copie:FindFirstChildOfClass("SurfaceAppearance")
				c.Color = Color3.fromRGB(DecorMaterials.surfaceTint(0.9, 0.1, Materials.ForestTint))
				r.surface = ("%s %s %s teinte %s, pièce %s %s"):format(
					s.Name,
					tostring(s.AlphaMode),
					if c.ColorMapContent.Uri == RS.TreeSurfaces[s.Name].ColorMapContent.Uri then "carte identique" else "CARTE PERDUE",
					tostring(c.Color),
					p.Material.Name,
					p.Color:ToHex()
				)
				copie:Destroy()
			end
		end
	end
	out.modeles[m.Name] = r
end
return out
