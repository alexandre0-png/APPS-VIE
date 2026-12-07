-- BoatFactory : bateau volant du zoo (serveur). Coque, ballon qui grossit avec les zones ouvertes, un drapeau par zone,
-- un enclos par espece (animal si capturee, ??? sinon). Modeles provisoires, sans assets.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local AnimalConfig = require(WildRush:WaitForChild("AnimalConfig"))
local Hub = require(WildRush:WaitForChild("Hub"))
local Variants = require(WildRush:WaitForChild("Variants"))
local ModelFactory = require(script.Parent:WaitForChild("ModelFactory"))
local AssetLoader = require(script.Parent:WaitForChild("AssetLoader"))
local Assets = require(WildRush:WaitForChild("Assets"))

local BoatFactory = {}

local FLAG_COLORS = {
	Color3.fromRGB(230, 70, 60),
	Color3.fromRGB(245, 190, 50),
	Color3.fromRGB(70, 140, 230),
	Color3.fromRGB(90, 190, 110),
	Color3.fromRGB(170, 90, 220),
}

local function part(parent, name, size, cf, color, material, shape, collide)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = collide == true
	p.CanQuery = false
	p.CanTouch = false
	p.Material = material or Enum.Material.SmoothPlastic
	p.Color = color
	p.Size = size
	p.CFrame = cf
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

local function label(parent, adornee, text, color)
	local gui = Instance.new("BillboardGui")
	gui.Name = "PenLabel"
	gui.Size = UDim2.new(0, 150, 0, 26)
	gui.StudsOffset = Vector3.new(0, 7, 0)
	gui.AlwaysOnTop = true
	gui.Adornee = adornee
	local text_label = Instance.new("TextLabel")
	text_label.Size = UDim2.new(1, 0, 1, 0)
	text_label.BackgroundTransparency = 1
	text_label.Font = Enum.Font.GothamBold
	text_label.TextScaled = true
	text_label.Text = text
	text_label.TextColor3 = color
	text_label.Parent = gui
	gui.Parent = parent
end

-- Coque provisoire (repli quand le modele d'etape ne charge pas).
function BoatFactory.buildHull(model, origin, s, tier)
	part(
		model,
		"Hull",
		Vector3.new(62, 6, 40),
		CFrame.new(origin),
		Color3.fromRGB(110, 75, 45),
		Enum.Material.Wood,
		nil,
		true
	)
	part(
		model,
		"Deck",
		Vector3.new(60, 1, 38),
		CFrame.new(origin + Vector3.new(0, 3.5, 0)),
		Color3.fromRGB(190, 150, 100),
		Enum.Material.Wood,
		nil,
		true
	)
	part(
		model,
		"Envelope",
		Vector3.new(46 * s, 46 * s, 46 * s),
		CFrame.new(origin + Vector3.new(0, 30 * s, 0)),
		Color3.fromRGB(235, 220, 180),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball,
		false
	)
	for i = 1, math.min(tier, #FLAG_COLORS) do
		part(
			model,
			"Flag" .. i,
			Vector3.new(1, 6, 0.3),
			CFrame.new(origin + Vector3.new(-30 + (i - 1) * 7, 12, 21)),
			FLAG_COLORS[i],
			Enum.Material.Fabric,
			nil,
			false
		)
	end
end

-- origin : point de la coque (y = hauteur de vol). layout = { Tier, Entries = { {Zone, Species, Captured, Level, Empty} } }.
function BoatFactory.build(origin: Vector3, tier: number, entries)
	local model = Instance.new("Model")
	model.Name = "Boat"
	local s = Hub.boatScale(tier)
	local white = Color3.fromRGB(255, 255, 255)
	local penCount = math.min(#(entries or {}), Hub.MaxPens)
	local stage = AssetLoader.clone(Assets.Boat[Assets.boatStageFor(penCount)].Id)
	if stage then
		stage:PivotTo(CFrame.new(origin))
		stage.Parent = model
	else
		BoatFactory.buildHull(model, origin, s, tier)
	end

	-- annexe procedurale : prolonge le pont vers l'arriere quand plus de 12 enclos sont affiches (pas d'asset dedie)
	local annexRows = Hub.annexRows(penCount)
	if annexRows > 0 then
		local depth = annexRows * 12 + 2
		local zStart = Hub.PenRows[Hub.DeckRows] + 6 -- bord arriere de la derniere rangee du pont
		part(
			model,
			"AnnexDeck",
			Vector3.new(60, 1, depth),
			CFrame.new(origin + Vector3.new(0, 3.5, zStart + depth / 2 - 1)),
			Color3.fromRGB(190, 150, 100),
			Enum.Material.Wood,
			nil,
			true
		)
		part(
			model,
			"AnnexHull",
			Vector3.new(62, 5, depth),
			CFrame.new(origin + Vector3.new(0, 0.5, zStart + depth / 2 - 1)),
			Color3.fromRGB(110, 75, 45),
			Enum.Material.Wood,
			nil,
			true
		)
	end

	-- visiteurs (modeles approuves) sur le pont, devant les enclos ; repli : rien
	local visitorIds = { Assets.Visitors.family1, Assets.Visitors.guide, Assets.Visitors.kid, Assets.Visitors.scout }
	for i, id in ipairs(visitorIds) do
		local visitor = AssetLoader.clone(id)
		if visitor then
			visitor:PivotTo(CFrame.new(origin + Vector3.new(-30 + (i - 1) * 6, 3.6, -17)))
			visitor.Parent = model
		end
	end

	for i, e in ipairs(entries or {}) do
		if i > Hub.MaxPens then
			break
		end
		local ox, oz = Hub.penOffset(i)
		local center = origin + Vector3.new(ox, 3.5, oz)
		local anchor
		local penModel = e.Species and AssetLoader.clone(Assets.Pen[math.clamp(e.Level or 1, 1, 3)]) or nil
		if penModel then
			-- enclos approuve : remplace le sol et les clotures provisoires
			penModel:PivotTo(CFrame.new(center))
			penModel.Parent = model
			anchor = penModel:FindFirstChildWhichIsA("BasePart")
		else
			anchor = part(
				model,
				"Pen",
				Vector3.new(11, 0.4, 11),
				CFrame.new(center + Vector3.new(0, 0.2, 0)),
				Color3.fromRGB(120, 170, 90),
				Enum.Material.Grass,
				nil,
				true
			)
			local fence = Color3.fromRGB(150, 110, 70)
			part(
				model,
				"FenceN",
				Vector3.new(11, 2, 0.4),
				CFrame.new(center + Vector3.new(0, 1.2, -5.5)),
				fence,
				Enum.Material.Wood,
				nil,
				false
			)
			part(
				model,
				"FenceS",
				Vector3.new(11, 2, 0.4),
				CFrame.new(center + Vector3.new(0, 1.2, 5.5)),
				fence,
				Enum.Material.Wood,
				nil,
				false
			)
			part(
				model,
				"FenceW",
				Vector3.new(0.4, 2, 11),
				CFrame.new(center + Vector3.new(-5.5, 1.2, 0)),
				fence,
				Enum.Material.Wood,
				nil,
				false
			)
			part(
				model,
				"FenceE",
				Vector3.new(0.4, 2, 11),
				CFrame.new(center + Vector3.new(5.5, 1.2, 0)),
				fence,
				Enum.Material.Wood,
				nil,
				false
			)
		end
		local floor = anchor

		if e.Empty then
			label(model, floor, "BIENTÔT", white)
		elseif e.Captured then
			local animal = ModelFactory.buildAnimal(
				e.Species,
				AnimalConfig.Animals[e.Species],
				Variants.get(Variants.baseId(e.Species))
			)
			animal:PivotTo(CFrame.new(center + Vector3.new(0, 0.4, 0)))
			animal.Parent = model
			label(
				model,
				floor,
				string.upper(AnimalConfig.Animals[e.Species].DisplayName) .. " N." .. tostring(e.Level),
				white
			)
		else
			label(model, floor, "???", Color3.fromRGB(180, 180, 180))
		end
	end
	return model
end

return BoatFactory
