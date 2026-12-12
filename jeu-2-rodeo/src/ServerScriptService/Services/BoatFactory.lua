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
local HubScene = require(WildRush:WaitForChild("HubScene"))
local AssetGauge = require(WildRush:WaitForChild("AssetGauge"))
local SeatPose = require(WildRush:WaitForChild("SeatPose"))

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

-- Bateau de secours (audit D3) : coque procedurale seule, sans enclos ni visiteur, quand BoatFactory.build echoue.
function BoatFactory.buildFallback(origin: Vector3, tier: number)
	local model = Instance.new("Model")
	model.Name = "Boat"
	BoatFactory.buildHull(model, origin, Hub.boatScale(tier or 1), tier or 1)
	model:SetAttribute("BoatSource", "fallback")
	model:SetAttribute("DeckY", origin.Y + BoatFactory.DeckTop)
	model:SetAttribute("PenCount", 0)
	return model
end

-- Hauteur du dessus du pont au-dessus de l'origine de la coque (pont de repli : centre 3,5, epaisseur 1). Les enclos, les
-- animaux et l'annexe sont poses a cette hauteur, que le bateau soit l'asset ou la coque de repli.
BoatFactory.DeckTop = 4

-- Modele d'etape importe : mis a l'echelle et pose (retour v87 : l'import FBX est ~100x trop grand). La longueur passe
-- selon X (comme la coque de repli), l'ellipse de la coque couvre les 4 colonnes x 3 rangees d'enclos, le dessus du pont
-- arrive a origin.Y + DeckTop. Retour false si le modele reste hors gabarit (l'appelant repasse alors en coque de repli).
function BoatFactory.placeStage(stage, info, origin: Vector3): boolean
	local ok = pcall(function()
		AssetLoader.asDecor(stage, { "Emplacement" }) -- gabarits d'enclos du modele : caches (nos enclos les remplacent)
		stage:PivotTo(CFrame.new(origin))
		local b = AssetLoader.bounds(stage)
		if b and HubScene.needsQuarterTurn(b.sx, b.sz) then
			stage:PivotTo(CFrame.new(origin) * CFrame.Angles(0, math.pi / 2, 0))
			b = AssetLoader.bounds(stage)
		end
		assert(b, "bateau sans piece")
		local f = HubScene.ellipseCover(b.sx, b.sz, HubScene.DeckHalfX, HubScene.DeckHalfZ)
		-- garde-fou unique (AssetGauge, famille Structure) : facteur de l'ellipse impose, gabarit BoatGauge
		local _, gauge = AssetLoader.guard(stage, "Structure", {
			Id = info and info.Id or "boat",
			Factor = f,
			Gauge = HubScene.BoatGauge,
			Keep = true,
		})
		assert(gauge.Reason == "ok", "bateau hors gabarit : " .. tostring(gauge.Reason))
		local longest = math.max(gauge.Size.X, gauge.Size.Z)
		local deck = HubScene.deckHeight(info, longest)
		local bulge = 0.22 * longest / ((info and info.Length) or longest) -- bombe du pont du modele (0,22 stud natif)
		AssetLoader.placeBottomAt(stage, origin + Vector3.new(0, BoatFactory.DeckTop - deck - bulge, 0))
	end)
	return ok
end

-- Enclos importe : ramene a HubScene.PenTarget studs et pose sur le pont (centre du bas en center). false = hors gabarit.
function BoatFactory.placePen(pen, center: Vector3, id: number?): boolean
	local ok = pcall(function()
		pen:PivotTo(CFrame.new(center))
		-- garde-fou unique (AssetGauge, famille Structure : decor fantome, cible PenTarget, gabarit PenGauge)
		local _, gauge = AssetLoader.guard(pen, "Structure", {
			Id = id or "pen",
			Target = HubScene.PenTarget,
			Gauge = HubScene.PenGauge,
			Keep = true,
		})
		assert(gauge.Reason == "ok", "enclos hors gabarit")
		AssetLoader.placeBottomAt(pen, center)
	end)
	return ok
end

-- Animal du zoo (audit final E9) : modele APPROUVE de l'espece s'il existe (garde-fou Animal, longueur <= enclos - 1),
-- sinon forme procedurale de son archetype (plus de tigre pour 55 especes). Attribut HubWanderHalf : promenade bornee pour
-- que l'animal (meme tourne dans n'importe quel sens) reste dans les clotures.
function BoatFactory.zooAnimal(species: string)
	local id = Assets.Animals[species]
	local model = id
		and AssetLoader.guard(AssetLoader.clone(id), "Animal", {
			Id = id,
			Target = Assets.AnimalHeight[species] or 5,
			MaxLen = HubScene.PenTarget - 1,
		})
	if model then
		model.Name = species
		model:SetAttribute("AnimalName", species)
	else
		local shape = AssetGauge.shapeFor(species, SeatPose.archetypeOf(species), ModelFactory.hasSpecies)
		model = ModelFactory.buildAnimal(shape, AnimalConfig.Animals[species], Variants.get(Variants.baseId(species)))
		model.Name = species
		model:SetAttribute("AnimalName", species)
	end
	local b = AssetLoader.bounds(model)
	local halfLength = b and math.max(b.sx, b.sz) / 2 or 0
	model:SetAttribute("HubWanderHalf", HubScene.wanderHalfFor(halfLength))
	return model
end

-- origin : point de la coque (y = hauteur de vol). layout = { Tier, Entries = { {Zone, Species, Captured, Level, Empty} } }.
function BoatFactory.build(origin: Vector3, tier: number, entries)
	local model = Instance.new("Model")
	model.Name = "Boat"
	local s = Hub.boatScale(tier)
	local white = Color3.fromRGB(255, 255, 255)
	local penCount = math.min(#(entries or {}), Hub.MaxPens)
	local deckY = origin.Y + BoatFactory.DeckTop
	local stageIndex = Assets.boatStageFor(penCount)
	local stage = AssetLoader.clone(Assets.Boat[stageIndex].Id)
	if stage and BoatFactory.placeStage(stage, Assets.Boat[stageIndex], origin) then
		stage.Name = "BoatStage"
		stage.Parent = model
		model:SetAttribute("BoatSource", "asset")
	else
		if stage then
			stage:Destroy() -- hors gabarit apres mise a l'echelle : forme procedurale
		end
		BoatFactory.buildHull(model, origin, s, tier)
		model:SetAttribute("BoatSource", "procedural")
	end
	model:SetAttribute("DeckY", deckY)
	model:SetAttribute("PenCount", penCount)

	-- annexe procedurale : prolonge le pont vers l'arriere quand plus de 12 enclos sont affiches (pas d'asset dedie)
	local annexRows = Hub.annexRows(penCount)
	if annexRows > 0 then
		local depth = annexRows * 12 + 2
		local zStart = Hub.PenRows[Hub.DeckRows] + 6 -- bord arriere de la derniere rangee du pont
		part(
			model,
			"AnnexDeck",
			Vector3.new(60, 1, depth),
			CFrame.new(origin + Vector3.new(0, BoatFactory.DeckTop - 0.5, zStart + depth / 2 - 1)),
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

	-- visiteurs (modeles approuves) sur le pont, devant les enclos ; meme pipeline d'export (taille ramenee a ~5 studs de
	-- haut, sinon retires) ; repli : rien
	local visitorIds = { Assets.Visitors.family1, Assets.Visitors.guide, Assets.Visitors.kid, Assets.Visitors.scout }
	for i, id in ipairs(visitorIds) do
		local visitor = AssetLoader.clone(id)
		if visitor then
			local placed = pcall(function()
				visitor:PivotTo(CFrame.new(origin))
				-- garde-fou unique (AssetGauge, famille Visitor : hauteur 5, emprise <= 7, <= 40 pieces ; audit E11)
				local _, gauge = AssetLoader.guard(visitor, "Visitor", { Id = id, Keep = true })
				assert(gauge.Reason == "ok", "visiteur hors gabarit")
				AssetLoader.placeBottomAt(visitor, Vector3.new(origin.X - 3 + (i - 1) * 2, deckY, origin.Z - 6))
			end)
			if placed then
				visitor.Parent = model
			else
				visitor:Destroy()
			end
		end
	end

	for i, e in ipairs(entries or {}) do
		if i > Hub.MaxPens then
			break
		end
		local ox, oz = Hub.penOffset(i)
		local center = Vector3.new(origin.X + ox, deckY, origin.Z + oz) -- sur le dessus du pont (avant : 0,5 stud dedans)
		local anchor
		local penModel = e.Species and AssetLoader.clone(Assets.Pen[math.clamp(e.Level or 1, 1, 3)]) or nil
		if penModel and not BoatFactory.placePen(penModel, center, Assets.Pen[math.clamp(e.Level or 1, 1, 3)]) then
			penModel:Destroy() -- hors gabarit apres mise a l'echelle : enclos procedural
			penModel = nil
		end
		if penModel then
			-- enclos approuve : remplace le sol et les clotures provisoires
			penModel.Name = "PenAsset"
			penModel.Parent = model
			anchor = penModel:FindFirstChildWhichIsA("BasePart", true)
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
			local animal = BoatFactory.zooAnimal(e.Species)
			animal:PivotTo(CFrame.new(center + Vector3.new(0, 0.4, 0)))
			-- promenade dans l'enclos (client, HubZoo : deplacement local uniquement)
			animal:SetAttribute("HubPen", center + Vector3.new(0, 0.4, 0))
			animal:SetAttribute("HubSeed", i)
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
