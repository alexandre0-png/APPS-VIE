-- ModelFactory : modeles provisoires lisibles des 8 especes + un oiseau generique (formes distinctes, non cubiques) en attendant Blender.
-- Chaque modele : origine au sol, avant = -Z, PrimaryPart = "Root" (point invisible). Toutes les parties sont ancrees.
-- Format d'une partie : { Nom, Forme, { taille }, { position }, Couleur ("Main"/"Dark"/"Light"), { rotation en degres } }.

local ModelFactory = {}

local DARK = { 35, 32, 30 }

-- Police des etiquettes 3D (Theme.Font.Label3D) ; module charge aussi hors Roblox (tests) : repli GothamBold.
local function labelFont()
	local ok, font = pcall(function()
		local Theme = require(game:GetService("ReplicatedStorage"):WaitForChild("WildRush"):WaitForChild("Theme"))
		return Enum.Font[Theme.fontName("Label3D")]
	end)
	return ok and font or Enum.Font.GothamBold
end
local LIGHT = { 235, 225, 200 }

local function legs(x, zFront, zBack, height, thick)
	local out = {}
	for i, pos in ipairs({ { -x, zFront }, { x, zFront }, { -x, zBack }, { x, zBack } }) do
		table.insert(out, { "Leg" .. i, "Cylinder", { thick, height, thick }, { pos[1], height / 2, pos[2] }, "Dark" })
	end
	return out
end

local function append(list, extra)
	for _, e in ipairs(extra) do
		table.insert(list, e)
	end
	return list
end

local Species = {
	Buffalo = append({
		{ "Body", "Sphere", { 4.4, 3.4, 6.4 }, { 0, 3.4, 0 }, "Main" },
		{ "Hump", "Sphere", { 3.2, 2.2, 3 }, { 0, 5, -1.2 }, "Dark" },
		{ "Head", "Sphere", { 2.4, 2.4, 2.8 }, { 0, 3.1, -3.7 }, "Dark" },
		{ "HornL", "Cylinder", { 0.45, 1.9, 0.45 }, { -1.6, 4.4, -3.5 }, "Light", { 0, 0, 55 } },
		{ "HornR", "Cylinder", { 0.45, 1.9, 0.45 }, { 1.6, 4.4, -3.5 }, "Light", { 0, 0, -55 } },
		{ "Tail", "Cylinder", { 0.3, 2, 0.3 }, { 0, 3.2, 3.5 }, "Dark", { -20, 0, 0 } },
	}, legs(1.4, -2, 2, 2, 0.9)),

	Zebra = append({
		{ "Body", "Sphere", { 3, 2.7, 5.6 }, { 0, 3.6, 0 }, "Main" },
		{ "Stripe1", "Sphere", { 3.1, 2.8, 0.5 }, { 0, 3.6, -1.7 }, "Dark" },
		{ "Stripe2", "Sphere", { 3.1, 2.8, 0.5 }, { 0, 3.6, -0.4 }, "Dark" },
		{ "Stripe3", "Sphere", { 3.1, 2.8, 0.5 }, { 0, 3.6, 0.9 }, "Dark" },
		{ "Stripe4", "Sphere", { 3.1, 2.8, 0.5 }, { 0, 3.6, 2.1 }, "Dark" },
		{ "Neck", "Cylinder", { 1, 2.6, 1 }, { 0, 5.2, -2.7 }, "Main", { -30, 0, 0 } },
		{ "Head", "Sphere", { 1.3, 1.4, 2.4 }, { 0, 6.3, -3.8 }, "Main" },
		{ "Mane", "Sphere", { 0.5, 2.4, 0.9 }, { 0, 5.9, -2.9 }, "Dark" },
		{ "EarL", "Sphere", { 0.4, 0.9, 0.4 }, { -0.5, 7.1, -3.2 }, "Dark" },
		{ "EarR", "Sphere", { 0.4, 0.9, 0.4 }, { 0.5, 7.1, -3.2 }, "Dark" },
		{ "Tail", "Cylinder", { 0.3, 2.2, 0.3 }, { 0, 3.6, 3.2 }, "Dark", { -15, 0, 0 } },
	}, legs(0.9, -1.8, 1.8, 2.3, 0.6)),

	Elephant = append({
		{ "Body", "Sphere", { 5.4, 5, 7 }, { 0, 5.2, 0 }, "Main" },
		{ "Head", "Sphere", { 3.6, 3.6, 3.4 }, { 0, 6, -4.2 }, "Main" },
		{ "Trunk", "Cylinder", { 1, 4, 1 }, { 0, 3.6, -6.1 }, "Main", { 12, 0, 0 } },
		{ "TuskL", "Cylinder", { 0.4, 2.2, 0.4 }, { -1.2, 4.6, -6 }, "Light", { 55, 0, 0 } },
		{ "TuskR", "Cylinder", { 0.4, 2.2, 0.4 }, { 1.2, 4.6, -6 }, "Light", { 55, 0, 0 } },
		{ "EarL", "Sphere", { 0.6, 3.2, 3 }, { -2.7, 6.2, -3.8 }, "Dark" },
		{ "EarR", "Sphere", { 0.6, 3.2, 3 }, { 2.7, 6.2, -3.8 }, "Dark" },
		{ "Tail", "Cylinder", { 0.35, 2.6, 0.35 }, { 0, 4.2, 3.9 }, "Dark", { -10, 0, 0 } },
	}, legs(1.8, -2.4, 2.4, 3, 1.6)),

	Giraffe = append({
		{ "Body", "Sphere", { 3, 3, 5.2 }, { 0, 6.2, 0 }, "Main" },
		{ "Neck", "Cylinder", { 1.1, 5.6, 1.1 }, { 0, 9.6, -2.3 }, "Main", { -14, 0, 0 } },
		{ "Head", "Sphere", { 1.4, 1.5, 2.4 }, { 0, 12.5, -3.2 }, "Main" },
		{ "Snout", "Sphere", { 1, 1, 1.2 }, { 0, 12.2, -4.4 }, "Light" },
		{ "OssiconL", "Cylinder", { 0.25, 1, 0.25 }, { -0.4, 13.6, -2.9 }, "Dark" },
		{ "OssiconR", "Cylinder", { 0.25, 1, 0.25 }, { 0.4, 13.6, -2.9 }, "Dark" },
		{ "Spot1", "Sphere", { 3.1, 0.9, 0.9 }, { 0, 6.8, -1 }, "Dark" },
		{ "Spot2", "Sphere", { 3.1, 0.9, 0.9 }, { 0, 5.8, 1 }, "Dark" },
		{ "Tail", "Cylinder", { 0.25, 2.8, 0.25 }, { 0, 5.4, 3.1 }, "Dark", { -10, 0, 0 } },
	}, legs(0.9, -1.8, 1.8, 4.7, 0.7)),

	Gorilla = {
		{ "Body", "Sphere", { 4.2, 4.4, 3.6 }, { 0, 4.8, 0 }, "Main" },
		{ "Chest", "Sphere", { 3, 2.6, 1.4 }, { 0, 5.2, -1.4 }, "Dark" },
		{ "Head", "Sphere", { 2.2, 2, 2.2 }, { 0, 7.4, -1 }, "Main" },
		{ "Face", "Sphere", { 1.5, 1.3, 0.8 }, { 0, 7.2, -2 }, "Dark" },
		{ "ArmL", "Cylinder", { 1.3, 4.2, 1.3 }, { -2.8, 3.4, -0.6 }, "Main", { 0, 0, 8 } },
		{ "ArmR", "Cylinder", { 1.3, 4.2, 1.3 }, { 2.8, 3.4, -0.6 }, "Main", { 0, 0, -8 } },
		{ "FistL", "Sphere", { 1.7, 1.7, 1.7 }, { -3, 1.2, -0.6 }, "Dark" },
		{ "FistR", "Sphere", { 1.7, 1.7, 1.7 }, { 3, 1.2, -0.6 }, "Dark" },
		{ "LegL", "Cylinder", { 1.5, 2.4, 1.5 }, { -1.2, 1.2, 0.6 }, "Main" },
		{ "LegR", "Cylinder", { 1.5, 2.4, 1.5 }, { 1.2, 1.2, 0.6 }, "Main" },
	},

	Crocodile = {
		{ "Body", "Sphere", { 3.6, 2.2, 8 }, { 0, 1.8, 0 }, "Main" },
		{ "Back", "Sphere", { 1.4, 1, 6 }, { 0, 2.8, 0 }, "Dark" },
		{ "Snout", "Sphere", { 1.9, 1.1, 4.2 }, { 0, 1.5, -5.4 }, "Main" },
		{ "Jaw", "Sphere", { 1.7, 0.6, 3.6 }, { 0, 0.9, -5.2 }, "Light" },
		{ "EyeL", "Sphere", { 0.7, 0.7, 0.7 }, { -0.8, 2.6, -3.9 }, "Dark" },
		{ "EyeR", "Sphere", { 0.7, 0.7, 0.7 }, { 0.8, 2.6, -3.9 }, "Dark" },
		{ "Tail", "Wedge", { 1.8, 1.2, 5 }, { 0, 1.2, 6.2 }, "Main", { 0, 180, 0 } },
		{ "LegFL", "Cylinder", { 0.9, 1.4, 0.9 }, { -2, 0.7, -2.2 }, "Dark" },
		{ "LegFR", "Cylinder", { 0.9, 1.4, 0.9 }, { 2, 0.7, -2.2 }, "Dark" },
		{ "LegBL", "Cylinder", { 0.9, 1.4, 0.9 }, { -2, 0.7, 2.2 }, "Dark" },
		{ "LegBR", "Cylinder", { 0.9, 1.4, 0.9 }, { 2, 0.7, 2.2 }, "Dark" },
	},

	Tiger = append({
		{ "Body", "Sphere", { 2.9, 2.7, 5.8 }, { 0, 3.4, 0 }, "Main" },
		{ "Stripe1", "Sphere", { 3, 2.8, 0.4 }, { 0, 3.4, -1.6 }, "Dark" },
		{ "Stripe2", "Sphere", { 3, 2.8, 0.4 }, { 0, 3.4, -0.4 }, "Dark" },
		{ "Stripe3", "Sphere", { 3, 2.8, 0.4 }, { 0, 3.4, 0.8 }, "Dark" },
		{ "Stripe4", "Sphere", { 3, 2.8, 0.4 }, { 0, 3.4, 2 }, "Dark" },
		{ "Head", "Sphere", { 2.3, 2.2, 2.1 }, { 0, 4.2, -3.5 }, "Main" },
		{ "Muzzle", "Sphere", { 1.1, 0.9, 0.9 }, { 0, 3.8, -4.5 }, "Light" },
		{ "EarL", "Sphere", { 0.7, 0.7, 0.4 }, { -0.9, 5.3, -3.2 }, "Dark" },
		{ "EarR", "Sphere", { 0.7, 0.7, 0.4 }, { 0.9, 5.3, -3.2 }, "Dark" },
		{ "Tail", "Cylinder", { 0.4, 4.2, 0.4 }, { 0, 4.6, 4.2 }, "Dark", { 40, 0, 0 } },
	}, legs(1, -1.9, 1.9, 2.4, 0.8)),

	Rhino = append({
		{ "Body", "Sphere", { 4.6, 4, 6.6 }, { 0, 3.9, 0 }, "Main" },
		{ "Plate", "Sphere", { 4.8, 1.2, 2.2 }, { 0, 5.6, -1.2 }, "Dark" },
		{ "Head", "Sphere", { 2.6, 2.6, 3.2 }, { 0, 3.4, -4.2 }, "Main" },
		{ "HornBig", "Cylinder", { 0.8, 2.4, 0.8 }, { 0, 5.2, -5.4 }, "Light", { -38, 0, 0 } },
		{ "HornSmall", "Cylinder", { 0.55, 1.2, 0.55 }, { 0, 4.8, -4.1 }, "Light", { -20, 0, 0 } },
		{ "EarL", "Sphere", { 0.5, 1, 0.5 }, { -1.1, 4.9, -3.2 }, "Dark" },
		{ "EarR", "Sphere", { 0.5, 1, 0.5 }, { 1.1, 4.9, -3.2 }, "Dark" },
		{ "Tail", "Cylinder", { 0.3, 2, 0.3 }, { 0, 3.4, 3.7 }, "Dark", { -15, 0, 0 } },
	}, legs(1.5, -2.1, 2.1, 2.2, 1.1)),

	-- Oiseau GENERIQUE (audit final E9) : repli des archetypes Bird / Flyer (AssetGauge.shapeFor), au lieu du tigre.
	Bird = {
		{ "Body", "Sphere", { 2.2, 2.2, 3 }, { 0, 2.6, 0 }, "Main" },
		{ "Neck", "Cylinder", { 0.6, 1.4, 0.6 }, { 0, 3.9, -1.1 }, "Main", { -20, 0, 0 } },
		{ "Head", "Sphere", { 1.2, 1.2, 1.3 }, { 0, 4.7, -1.5 }, "Main" },
		{ "Beak", "Wedge", { 0.4, 0.4, 0.9 }, { 0, 4.6, -2.4 }, "Light", { 0, 180, 0 } },
		{ "WingL", "Sphere", { 0.4, 1.4, 2.6 }, { -1.15, 2.8, 0.2 }, "Dark" },
		{ "WingR", "Sphere", { 0.4, 1.4, 2.6 }, { 1.15, 2.8, 0.2 }, "Dark" },
		{ "Tail", "Wedge", { 1.2, 0.3, 1.2 }, { 0, 2.8, 1.9 }, "Dark" },
		{ "LegL", "Cylinder", { 0.25, 1.6, 0.25 }, { -0.5, 0.8, 0.2 }, "Light" },
		{ "LegR", "Cylinder", { 0.25, 1.6, 0.25 }, { 0.5, 0.8, 0.2 }, "Light" },
	},
}

local function rgb(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function buildPart(def, colors)
	local name, shape, size, pos, colorKey, rot = def[1], def[2], def[3], def[4], def[5], def[6]
	local part
	if shape == "Wedge" then
		part = Instance.new("WedgePart")
	else
		part = Instance.new("Part")
	end
	part.Name = name
	part.Size = Vector3.new(size[1], size[2], size[3])
	local cf = CFrame.new(pos[1], pos[2], pos[3])
	if rot then
		cf = cf * CFrame.Angles(math.rad(rot[1]), math.rad(rot[2]), math.rad(rot[3]))
	end
	part.CFrame = cf
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.Material = Enum.Material.SmoothPlastic
	part.Color = colors[colorKey] or colors.Main
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if shape == "Sphere" or shape == "Cylinder" then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = shape == "Sphere" and Enum.MeshType.Sphere or Enum.MeshType.Cylinder
		mesh.Parent = part
	end
	return part
end

-- Etiquette flottante (nom de la variante, couleur de rarete) au-dessus d'un animal sauvage.
local function addLabel(model, root, text, color)
	local gui = Instance.new("BillboardGui")
	gui.Name = "VariantLabel"
	gui.Size = UDim2.new(0, 190, 0, 34)
	gui.StudsOffset = Vector3.new(0, 9, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 140
	gui.Adornee = root
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Font = labelFont()
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = color
	label.TextStrokeTransparency = 0 -- contour opaque : nom de variante lisible sur la scene claire
	label.Parent = gui
	gui.Parent = model
end

-- Construit un modele d'espece (non parente). `data` = entree d'AnimalConfig. `variant` (optionnel) = Variants.*
-- recolore le modele ; `labelColor` (optionnel) ajoute l'etiquette de nom/rarete (animaux sauvages).
function ModelFactory.buildAnimal(name, data, variant, labelColor)
	-- Espece sans forme procedurale propre (ex. savane v4 en attente de son modele approuve) : forme du Tigre, comme Track.lua.
	local defs = Species[name] or Species.Tiger
	if not defs then
		return nil
	end
	local colors = { Main = rgb(data.Color), Dark = rgb(DARK), Light = rgb(LIGHT) }
	if variant then
		colors = { Main = rgb(variant.Colors.Main), Dark = rgb(variant.Colors.Dark), Light = rgb(variant.Colors.Light) }
	end
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CFrame = CFrame.new(0, 0, 0)
	root.Parent = model
	for _, def in ipairs(defs) do
		buildPart(def, colors).Parent = model
	end
	model.PrimaryPart = root
	model:SetAttribute("AnimalName", name)
	if variant then
		model:SetAttribute("VariantId", variant.Id)
		model:SetAttribute("Rarity", variant.Rarity)
		if labelColor then
			addLabel(model, root, variant.Name, labelColor)
		end
	end
	return model
end

-- Selle visible sur le dos de la monture du joueur (couverture, assise, pommeau, etriers). `top` = hauteur du dos.
-- Pieces ancrees sans collision : PivotTo du modele les emporte avec le reste (modele rigide ou articule).
function ModelFactory.addSaddle(model, top)
	if not model or type(top) ~= "number" then
		return
	end
	local pivot = model:GetPivot()
	local function piece(name, size, y, z, color, material)
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Color = color
		part.Material = material or Enum.Material.Fabric
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.CFrame = pivot * CFrame.new(0, y, z)
		part.Parent = model
		return part
	end
	local red = Color3.fromRGB(196, 44, 40)
	local green = Color3.fromRGB(70, 168, 70)
	local yellow = Color3.fromRGB(240, 196, 56)
	local leather = Color3.fromRGB(96, 58, 34)
	local dark = Color3.fromRGB(50, 34, 24)
	local function side(name, size, x, y, z, color, material)
		local part = piece(name, size, y, z, color, material)
		part.CFrame = pivot * CFrame.new(x, y, z)
		return part
	end
	-- couverture rouge a bords vert (flancs) et jaune (avant / arriere), comme la reference
	piece("SaddleBlanket", Vector3.new(3.4, 0.3, 3.6), top - 0.05, 0, red)
	side("SaddleTrimL", Vector3.new(0.22, 0.34, 3.64), -1.7, top - 0.05, 0, green)
	side("SaddleTrimR", Vector3.new(0.22, 0.34, 3.64), 1.7, top - 0.05, 0, green)
	piece("SaddleTrimF", Vector3.new(3.44, 0.34, 0.22), top - 0.05, -1.8, yellow)
	piece("SaddleTrimB", Vector3.new(3.44, 0.34, 0.22), top - 0.05, 1.8, yellow)
	piece("SaddleSeat", Vector3.new(2, 0.45, 2.2), top + 0.2, 0.2, leather, Enum.Material.Leather)
	piece("SaddlePommel", Vector3.new(0.8, 0.7, 0.5), top + 0.5, -1.1, leather, Enum.Material.Leather)
	piece("SaddleCantle", Vector3.new(1.8, 0.6, 0.4), top + 0.45, 1.3, leather, Enum.Material.Leather)
	-- deux sangles qui descendent sur les flancs et deux petites sacoches laterales (colorees)
	side("SaddleStrapL", Vector3.new(0.16, 1.1, 0.35), -1.74, top - 0.65, -0.5, dark, Enum.Material.Leather)
	side("SaddleStrapR", Vector3.new(0.16, 1.1, 0.35), 1.74, top - 0.65, -0.5, dark, Enum.Material.Leather)
	side("SaddleBagL", Vector3.new(0.55, 0.85, 1.1), -1.95, top - 0.55, 0.5, yellow)
	side("SaddleBagR", Vector3.new(0.55, 0.85, 1.1), 1.95, top - 0.55, 0.5, green)
end

function ModelFactory.hasSpecies(name)
	return Species[name] ~= nil
end

return ModelFactory
