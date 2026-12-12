-- UIImageKit (client) : pose les images d'interface Blender approuvees (UIImages, lot art4) dans l'UI, avec REPLI : chaque
-- fonction renvoie nil quand l'image n'existe pas, et l'appelant garde alors son dessin d'origine (Frame, texte).
-- Separe de UIImages (fichier genere par tools/blender/gen_uiimages.py, a ne pas editer) et de UiKit (pour que ZooUI,
-- MissionsUI et ShopUI, charges seuls par certains tests, n'aient besoin que de ReplicatedStorage.WildRush).
local UIImages
if script and script.Parent then
	UIImages = require(script.Parent:WaitForChild("UIImages"))
else
	UIImages = require("./UIImages")
end

local UIImageKit = {}
UIImageKit.UIImages = UIImages

local function zOf(parent): number
	local ok, z = pcall(function()
		return parent.ZIndex -- (un ScreenGui n'a pas de ZIndex : lecture protegee)
	end)
	return (ok and type(z) == "number") and z or 1
end

-- ImageLabel `name` (image approuvee `imageName`) centree dans parent, transparente, sans clic ; pos/size en UDim2
-- (defaut : tout le parent). nil si l'image n'existe pas.
function UIImageKit.image(parent, name: string, imageName: string, pos: UDim2?, size: UDim2?)
	local id = UIImages.get(imageName)
	if id == nil or parent == nil then
		return nil
	end
	local img = Instance.new("ImageLabel")
	img.Name = name
	img.BackgroundTransparency = 1
	img.BorderSizePixel = 0
	img.Active = false
	img.Image = id
	img.ScaleType = Enum.ScaleType.Fit
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = pos or UDim2.fromScale(0.5, 0.5)
	img.Size = size or UDim2.fromScale(1, 1)
	img.ZIndex = zOf(parent) + 1
	img.Parent = parent
	return img
end

-- Croix d'un bouton de fermeture : image « croix » par-dessus ; le texte (« X » ou vide) est garde mais rendu transparent
-- (PadNav ignore toujours les boutons dont le texte est « X »). Sans image : rien ne change, nil.
function UIImageKit.closeImage(button)
	if button == nil then
		return nil
	end
	local existing = button:FindFirstChild("CloseImage")
	if existing then
		return existing
	end
	local img = UIImageKit.image(button, "CloseImage", "croix", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.7, 0.7))
	if img then
		button.TextTransparency = 1
		button.TextStrokeTransparency = 1
	end
	return img
end

-- Chevron « < » / « > » : image fleche_gauche / fleche_droite (70 % du parent) ; nil sans image.
function UIImageKit.arrow(parent, dir: number)
	return UIImageKit.image(
		parent,
		"Arrow",
		dir < 0 and "fleche_gauche" or "fleche_droite",
		UDim2.fromScale(0.5, 0.5),
		UDim2.fromScale(0.7, 0.7)
	)
end

return UIImageKit
