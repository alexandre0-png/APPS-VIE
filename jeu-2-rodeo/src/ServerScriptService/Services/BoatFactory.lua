-- BoatFactory : scene 3D du zoo volant (serveur). Refonte C1 (retour v91 « le bateau est moche ; pas d'enclos visibles ») :
-- construction PROCEDURALE soignee d'apres le plan pur ZooDeck (coque voxel en gradins, pont clair, proue, rambardes
-- blanches, maison de poupe a toit sombre, dirigeables creme, nuages voxel, canon de depart sur la proue) et une parcelle
-- cloturee par habitat (sol de la zone, abri, mare, arbres, decors selon le niveau 1-9 ; parcelles libres « LIBRE »).
-- Les anciens FBX de bateau/enclos (blender/make_structures.py, juges laids) ne sont plus utilises ici.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local AnimalConfig = require(WildRush:WaitForChild("AnimalConfig"))
local Hub = require(WildRush:WaitForChild("Hub"))
local Variants = require(WildRush:WaitForChild("Variants"))
local ModelFactory = require(script.Parent:WaitForChild("ModelFactory"))
local AssetLoader = require(script.Parent:WaitForChild("AssetLoader"))
local Assets = require(WildRush:WaitForChild("Assets"))
local HubScene = require(WildRush:WaitForChild("HubScene"))
local ZooDeck = require(WildRush:WaitForChild("ZooDeck"))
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

-- Etiquette du panneau d'enclos : taille en studs (elle rapetisse avec la distance, jamais par-dessus tout), discrete.
local function label(parent, adornee, text, color)
	local gui = Instance.new("BillboardGui")
	gui.Name = "PenLabel"
	gui.Size = UDim2.new(7, 0, 1.5, 0)
	gui.StudsOffset = Vector3.new(0, 1.5, 0)
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.MaxDistance = 320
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

-- Piece d'apres une spec ZooDeck (repere : base = point monde du y = 0 de la spec).
function BoatFactory.makePart(parent, sp, base: Vector3)
	local p = Instance.new("Part")
	p.Name = sp.N or "Part"
	p.Anchored = true
	p.CanCollide = sp.Collide == true
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = sp.NoShadow ~= true
	local okM, material = pcall(function()
		return Enum.Material[sp.M or "SmoothPlastic"]
	end)
	p.Material = okM and material or Enum.Material.SmoothPlastic
	p.Color = Color3.fromRGB(sp.C[1], sp.C[2], sp.C[3])
	p.Size = Vector3.new(sp.S[1], sp.S[2], sp.S[3])
	if sp.Sh == "Ball" then
		p.Shape = Enum.PartType.Ball
	elseif sp.Sh == "Cylinder" then
		p.Shape = Enum.PartType.Cylinder
	end
	local pos = base + Vector3.new(sp.P[1], sp.P[2], sp.P[3])
	if sp.Dir then
		-- axe du cylindre (X local) selon Dir
		local dir = Vector3.new(sp.Dir[1], sp.Dir[2], sp.Dir[3])
		p.CFrame = CFrame.lookAt(pos, pos + dir) * CFrame.Angles(0, math.pi / 2, 0)
	elseif sp.Ry then
		p.CFrame = CFrame.new(pos) * CFrame.Angles(0, math.rad(sp.Ry), 0)
	else
		p.CFrame = CFrame.new(pos)
	end
	if sp.T then
		p.Transparency = sp.T
	end
	if sp.Spin then
		p:SetAttribute("Spin", true) -- pale d'helice : tournee localement par le client (HubZoo)
	end
	p.Parent = parent
	return p
end

local function makeAll(parent, specs, base: Vector3)
	local byName = {}
	for _, sp in ipairs(specs) do
		local p = BoatFactory.makePart(parent, sp, base)
		byName[sp.N] = byName[sp.N] or p
	end
	return byName
end

-- Animal du zoo (audit final E9) : modele APPROUVE de l'espece s'il existe (garde-fou Animal, longueur <= enclos - 6),
-- sinon forme procedurale de son archetype. Retour : modele, demi-longueur (plus grande demi-dimension horizontale).
function BoatFactory.zooAnimal(species: string)
	local id = Assets.Animals[species]
	local model = id
		and AssetLoader.guard(AssetLoader.clone(id), "Animal", {
			Id = id,
			Target = Assets.AnimalHeight[species] or 5,
			MaxLen = ZooDeck.PenSize - 6,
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
	model:SetAttribute("HubWanderHalf", HubScene.wanderHalfFor(halfLength)) -- ancien carre (compatibilite)
	return model, halfLength
end

local function penText(kind, entry, meta)
	if kind == "animal" then
		local cfg = AnimalConfig.Animals[entry.Species]
		local name = cfg and cfg.DisplayName or tostring(entry.Species)
		return string.upper(name) .. "  " .. meta.Label, Color3.fromRGB(70, 64, 58)
	elseif kind == "locked" then
		return "???", Color3.fromRGB(130, 130, 130)
	end
	return "LIBRE", Color3.fromRGB(150, 140, 120)
end

-- Une parcelle (enclos) : modele « Pen » pose au centre `center` (dessus du pont). Animal promene si capture.
function BoatFactory.buildPen(parent, center: Vector3, entry, slot: number)
	local specs, meta = ZooDeck.penPlan(entry)
	local pen = Instance.new("Model")
	pen.Name = "Pen"
	local parts = makeAll(pen, specs, center)
	pen:SetAttribute("Kind", meta.Kind)
	pen:SetAttribute("Level", meta.Level)
	pen:SetAttribute("Slot", slot)
	if entry and entry.Species then
		pen:SetAttribute("Species", entry.Species)
	end
	local text, color = penText(meta.Kind, entry, meta)
	if parts.Sign then
		label(pen, parts.Sign, text, color)
	end
	pen.Parent = parent
	if meta.Kind == "animal" then
		local animal, halfLength = BoatFactory.zooAnimal(entry.Species)
		local rect = ZooDeck.wanderRect(meta.Level, halfLength)
		local base = center + Vector3.new(rect.cx, 0.6, rect.cz) -- sur le sol de l'enclos (epaisseur 0,6)
		animal:PivotTo(CFrame.new(base))
		-- promenade dans l'enclos (client, HubZoo : deplacement local uniquement), bornee au rectangle interieur
		animal:SetAttribute("HubPen", base)
		animal:SetAttribute("HubSeed", slot)
		animal:SetAttribute("HubWanderHX", rect.hx)
		animal:SetAttribute("HubWanderHZ", rect.hz)
		animal.Parent = parent
	end
	return pen, meta
end

-- origin : point de la coque (y = hauteur de vol). Entries = { {Zone, Species, Captured, Level, Empty} } (Progress.hubLayout).
function BoatFactory.build(origin: Vector3, tier: number, entries)
	local model = Instance.new("Model")
	model.Name = "Boat"
	local list = entries or {}
	local penCount = math.min(#list, Hub.MaxPens)
	local rows = ZooDeck.rows(penCount)
	local slots = ZooDeck.slots(penCount)
	local deckY = origin.Y + BoatFactory.DeckTop
	local base = Vector3.new(origin.X, deckY, origin.Z)

	local hull = Instance.new("Model")
	hull.Name = "BoatHull"
	local boatSpecs, deck = ZooDeck.boatPlan(rows, tier)
	makeAll(hull, boatSpecs, base)
	hull.Parent = model

	local cannon = Instance.new("Model")
	cannon.Name = "LaunchCannon" -- canon de depart (sequence JOUER, client LaunchCannon) ; pas le canon de la piste
	local cannonSpecs, info = ZooDeck.cannonPlan(rows)
	local cannonParts = makeAll(cannon, cannonSpecs, base)
	cannon:SetAttribute("Pitch", ZooDeck.CannonPitch)
	cannon:SetAttribute("Muzzle", base + Vector3.new(info.Muzzle[1], info.Muzzle[2], info.Muzzle[3]))
	cannon:SetAttribute("Dir", Vector3.new(info.Dir[1], info.Dir[2], info.Dir[3]))
	if cannonParts.Barrel then
		cannon.PrimaryPart = cannonParts.Barrel
	end
	cannon.Parent = model

	local sky = Instance.new("Model")
	sky.Name = "Sky"
	makeAll(sky, ZooDeck.skyPlan(rows, math.floor(origin.X) + 7), base)
	sky.Parent = model

	model:SetAttribute("BoatSource", "procedural")
	model:SetAttribute("DeckY", deckY)
	model:SetAttribute("PenCount", penCount)
	model:SetAttribute("PenSlots", slots)
	model:SetAttribute("PenSize", ZooDeck.PenSize)
	model:SetAttribute("DeckLength", deck.Length)

	-- visiteurs (modeles approuves) sur l'allee de poupe, devant la maison ; garde-fou Visitor ; repli : rien
	local lastRowZ = (rows - 1) * ZooDeck.RowPitch
	local visitorX = { -22, -12, 12, 22 }
	local visitorIds = { Assets.Visitors.family1, Assets.Visitors.guide, Assets.Visitors.kid, Assets.Visitors.scout }
	for i, id in ipairs(visitorIds) do
		local visitor = AssetLoader.clone(id)
		if visitor then
			local placed = pcall(function()
				visitor:PivotTo(CFrame.new(origin))
				-- garde-fou unique (AssetGauge, famille Visitor : hauteur 5, emprise <= 7, <= 40 pieces ; audit E11)
				local _, gauge = AssetLoader.guard(visitor, "Visitor", { Id = id, Keep = true })
				assert(gauge.Reason == "ok", "visiteur hors gabarit")
				AssetLoader.placeBottomAt(
					visitor,
					Vector3.new(origin.X + visitorX[i], deckY, origin.Z + lastRowZ + ZooDeck.PenHalf + 1.8)
				)
			end)
			if placed then
				visitor.Parent = model
			else
				visitor:Destroy()
			end
		end
	end

	local free = 0
	for i = 1, slots do
		local e = i <= penCount and list[i] or nil
		local ox, oz = ZooDeck.penCenter(i)
		local _, meta = BoatFactory.buildPen(model, base + Vector3.new(ox, 0, oz), e, i)
		if meta.Kind == "free" then
			free += 1
		end
	end
	model:SetAttribute("FreePens", free)
	-- pieces de la scene (hors animaux et visiteurs, modeles approuves) : comparees au budget ZooDeck ([HubDiag])
	local partCount = 0
	local scene = { BoatHull = true, LaunchCannon = true, Sky = true, Pen = true }
	for _, child in ipairs(model:GetChildren()) do
		if scene[child.Name] then
			for _, d in ipairs(child:GetDescendants()) do
				if d:IsA("BasePart") then
					partCount += 1
				end
			end
		end
	end
	model:SetAttribute("PartCount", partCount)
	model:SetAttribute("PartBudget", ZooDeck.partBudget(penCount))
	return model
end

return BoatFactory
