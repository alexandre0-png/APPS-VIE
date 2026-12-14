-- BoatFactory : scene 3D du zoo volant (serveur). Refonte C1 (retour v91 « le bateau est moche ; pas d'enclos visibles ») :
-- construction PROCEDURALE soignee d'apres le plan pur ZooDeck (coque voxel en gradins, pont clair, proue, rambardes
-- blanches, maison de poupe a toit sombre, dirigeables creme, nuages voxel, canon de depart sur la proue) et une parcelle
-- cloturee par habitat (sol de la zone, abri, mare, arbres, decors selon le niveau 1-9 ; parcelles libres « LIBRE »).
-- Les anciens FBX de bateau/enclos (blender/make_structures.py, juges laids) ne sont plus utilises ici.
-- Lot art3 decor : parcelles capturees en enclos-dioramas Blender par biome (Assets.penFor, repli penPlan) et decor sobre
-- de la poupe (etal, tour de guet sur tuile, tonneaux : Assets.Buildings / Tiles / Props, omis s'ils ne chargent pas).
-- Lot bateau V5 (blender/v5_bateau.py) : coque d'etape, canon de depart et ciel en modeles Blender APPROUVES
-- (Assets.Boat / Assets.Cannon / Assets.Ambient), poses sur le plan ZooDeck apres le garde-fou AssetGauge (famille
-- Structure, taille du plan +-3 %, avant = Assets.ModelFront). Le moindre echec (chargement, gabarit) => version
-- procedurale ci-dessous, inchangee.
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
local PartColor = require(WildRush:WaitForChild("PartColor"))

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
-- variant (optionnel, retour v95 R9) : variante affichee dans l'enclos (la plus rare possedee), recoloree comme en course.
function BoatFactory.zooAnimal(species: string, variant)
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
		if variant then
			pcall(AssetLoader.applyVariant, model, species, variant)
		end
	else
		local shape = AssetGauge.shapeFor(species, SeatPose.archetypeOf(species), ModelFactory.hasSpecies)
		model = ModelFactory.buildAnimal(
			shape,
			AnimalConfig.Animals[species],
			variant or Variants.get(Variants.baseId(species))
		)
		model.Name = species
		model:SetAttribute("AnimalName", species)
		if variant then
			pcall(AssetLoader.markVariant, model, variant)
		end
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
-- Parcelle capturee : enclos-diorama Blender du biome de l'habitat (BoatFactory.approvedPen) ; s'il manque ou sort du
-- gabarit, plan procedural ZooDeck.penPlan inchange. Parcelles libres / ??? (retours v98 S14) : modeles Blender
-- Assets.PenState (Free = herbe et sillons, Locked = enclos ferme sous bache, cadenas) ; repli procedural ZooDeck.penPlan.
function BoatFactory.buildPen(parent, center: Vector3, entry, slot: number)
	local art, scale, biome
	local kind = ZooDeck.kindOf(entry)
	if kind == "animal" then
		art, scale, biome = BoatFactory.approvedPen(entry)
	else
		art, scale = BoatFactory.approvedStatePen(kind)
	end
	local specs, meta
	if art then
		specs, meta = ZooDeck.penArtPlan(entry)
	else
		specs, meta = ZooDeck.penPlan(entry)
	end
	local pen = Instance.new("Model")
	pen.Name = "Pen"
	local parts = makeAll(pen, specs, center)
	if art then
		art:PivotTo(CFrame.new(center) * CFrame.Angles(0, ZooDeck.PenArtYaw, 0)) -- pivot centre-bas : sol sur le pont
		art.Parent = pen
		pen:SetAttribute("Biome", biome)
	end
	pen:SetAttribute("PenSource", art and "blender" or "procedural")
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
		local animal, halfLength = BoatFactory.zooAnimal(entry.Species, Variants.get(entry.VariantId))
		local rect, floor
		if art then
			rect = ZooDeck.penArtWander(halfLength, scale)
			floor = rect.y -- dessus du sol du diorama
		else
			rect = ZooDeck.wanderRect(meta.Level, halfLength)
			floor = 0.6 -- sol procedural (epaisseur 0,6)
		end
		local base = center + Vector3.new(rect.cx, floor, rect.cz)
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

-- MODELES BLENDER APPROUVES (lot bateau V5) ---------------------------------------------------------------------------

local function startsWith(name: string, prefix: string): boolean
	return string.sub(PartColor.baseName(name), 1, #prefix) == prefix
end

-- Clone + garde-fou Structure : plus grande dimension horizontale ramenee a target (studs) a +-3 % pres, avant = -Z.
-- Retour : modele (pivot centre-bas, fantome) et longueur mesuree, ou nil (le modele refuse est detruit).
function BoatFactory.approvedModel(id: number?, target: number, name: string)
	if type(id) ~= "number" or not (target > 0) then
		return nil
	end
	local model = AssetLoader.guard(AssetLoader.clone(id), "Structure", {
		Id = id,
		Target = target,
		Gauge = { target * (1 - ZooDeck.ModelTolerance), target * (1 + ZooDeck.ModelTolerance) },
		FrontAxis = Assets.ModelFront,
	})
	if not model then
		return nil
	end
	local b = AssetLoader.bounds(model)
	if not b then
		model:Destroy()
		return nil
	end
	model.Name = name
	return model, math.max(b.sx, b.sz)
end

-- Enclos-diorama approuve du biome de l'habitat (Assets.penFor : 12 biomes x 3 apparences) pour une parcelle capturee :
-- garde-fou Structure (plus grande dimension XZ = PenSize +-3 %, avant = Assets.ModelFront). Retour : modele, echelle
-- (studs/m, ZooDeck.penArtScale), biome ; nil si absent, non charge ou hors gabarit (l'appelant garde l'enclos procedural).
function BoatFactory.approvedPen(entry)
	local biome = ZooDeck.penBiome(entry)
	local id = Assets.penFor and Assets.penFor(biome, ZooDeck.levelOf(entry))
	local model, longest = BoatFactory.approvedModel(id, ZooDeck.PenSize, "PenArt")
	local scale = model and ZooDeck.penArtScale(longest)
	if not scale then
		if model then
			model:Destroy()
		end
		return nil
	end
	model:SetAttribute("Biome", biome)
	return model, scale, biome
end

-- Parcelle sans animal approuvee (Assets.PenState.Free / Locked, meme gabarit que les dioramas : plus grande dimension XZ
-- = PenSize +-3 %) : modele et echelle, ou nil (l'appelant garde la parcelle procedurale).
function BoatFactory.approvedStatePen(kind: string)
	local set = Assets.PenState
	local id = type(set) == "table" and set[kind == "locked" and "Locked" or "Free"] or nil
	local model, longest = BoatFactory.approvedModel(id, ZooDeck.PenSize, "PenArt")
	local scale = model and ZooDeck.penArtScale(longest)
	if not scale then
		if model then
			model:Destroy()
		end
		return nil
	end
	model:SetAttribute("PenState", kind)
	return model, scale
end

-- Coque d'etape approuvee pour `rows` rangees : modele, etape (Assets.Boat[i]) et echelle (studs/m), ou nil.
function BoatFactory.approvedHull(rows: number)
	local stage = Assets.Boat[Assets.boatStageForRows(rows)]
	if type(stage) ~= "table" or type(stage.Rows) ~= "number" or stage.Rows < rows then
		return nil
	end
	local spm = Assets.StudsPerM
	local model, longest = BoatFactory.approvedModel(stage.Id, ZooDeck.modelTarget(stage.Size, spm), "HullArt")
	local scale = model and ZooDeck.modelScale(stage.Size, spm, longest)
	if not scale then
		if model then
			model:Destroy()
		end
		return nil
	end
	return model, stage, scale
end

local function place(model, pos: Vector3)
	model:PivotTo(CFrame.new(pos)) -- pivot centre-bas deja oriente (AssetGauge) : lacet nul = avant vers -Z
end

-- Coque Blender posee sur le plan : pivot (ZooDeck.boatPivot), helices marquees Spin (HubZoo), pont de collision invisible.
local function mountHull(hull, art, stage, scale, base: Vector3, deck)
	local p = ZooDeck.boatPivot(stage, scale)
	place(art, base + Vector3.new(p[1], p[2], p[3]))
	for _, d in ipairs(art:GetDescendants()) do
		if d:IsA("BasePart") and startsWith(d.Name, "Helice") then
			d:SetAttribute("Spin", true)
		end
	end
	art.Parent = hull
	local floor = part(
		hull,
		"Deck",
		Vector3.new(2 * deck.HalfX, 1, deck.Length),
		CFrame.new(base + Vector3.new(0, -0.5, deck.CZ)),
		Color3.fromRGB(228, 204, 160),
		Enum.Material.WoodPlanks,
		nil,
		true
	)
	floor.Transparency = 1
end

-- Canon de depart approuve (pieces Tube* / Bague* / Meche* reculent : LaunchCannon) ; false si repli.
local function mountCannon(cannon, rows: number, base: Vector3): boolean
	local info = Assets.CannonInfo
	if type(info) ~= "table" then
		return false
	end
	local spm = Assets.StudsPerM
	local art, longest = BoatFactory.approvedModel(Assets.Cannon, ZooDeck.modelTarget(info.Size, spm), "CannonArt")
	local scale = art and ZooDeck.modelScale(info.Size, spm, longest)
	if not scale then
		if art then
			art:Destroy()
		end
		return false
	end
	local p = ZooDeck.cannonPivot(rows, info, scale)
	place(art, base + Vector3.new(p[1], p[2], p[3]))
	art.Parent = cannon
	for _, d in ipairs(art:GetDescendants()) do
		if d:IsA("BasePart") and startsWith(d.Name, "Tube") and not cannon.PrimaryPart then
			cannon.PrimaryPart = d
		end
	end
	return true
end

-- Ciel approuve : nuages et dirigeables Blender aux ancres de ZooDeck.skyAnchors ; tout ou rien (sinon skyPlan).
local function mountSky(sky, rows: number, seed: number, base: Vector3): boolean
	local amb = Assets.Ambient
	if type(amb) ~= "table" or #amb.Clouds == 0 or #amb.Ships == 0 then
		return false
	end
	local clouds, ships = ZooDeck.skyAnchors(rows, seed)
	local made = {}
	local ok = true
	for i, c in ipairs(clouds) do
		local v = amb.Clouds[ZooDeck.variant(i, #amb.Clouds)]
		local m = BoatFactory.approvedModel(v.Id, c.w, "CloudArt")
		if not m then
			ok = false
			break
		end
		place(m, base + Vector3.new(c.x, c.y - 2, c.z))
		table.insert(made, m)
	end
	for i, sh in ipairs(ok and ships or {}) do
		local v = amb.Ships[ZooDeck.variant(i, #amb.Ships)]
		local m = BoatFactory.approvedModel(v.Id, ZooDeck.ShipLength, "FarShipArt")
		if not m then
			ok = false
			break
		end
		place(m, base + Vector3.new(sh.x, sh.y - 3.5, sh.z))
		table.insert(made, m)
	end
	for _, m in ipairs(made) do
		if ok then
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") then
					d.CastShadow = false
				end
			end
			m.Parent = sky
		else
			m:Destroy()
		end
	end
	return ok
end

-- Decor du pont (Assets.Buildings / Props / Tiles, lot art3) aux places de ZooDeck.deckProps : chaque modele passe le
-- garde-fou (Structure : plus grande dimension XZ ; Decor : hauteur), facade vers la camera. Un modele absent ou hors
-- gabarit est omis ; la tour de guet n'est posee que sur son socle (tuile du biome). Retour : nombre de modeles poses.
function BoatFactory.mountDeckProps(props, rows: number, zone: string?, base: Vector3): number
	local placed, plinthTop = 0, nil
	for _, item in ipairs(ZooDeck.deckProps(rows, zone)) do
		local group = Assets[item.Group]
		local id = type(group) == "table" and group[item.Key] or nil
		local model, longest
		if type(id) == "number" and (not item.OnPlinth or plinthTop) then
			if item.Family == "Structure" then
				model, longest = BoatFactory.approvedModel(id, item.Target, "Prop_" .. item.Key)
			else
				model = AssetLoader.guard(AssetLoader.clone(id), item.Family, {
					Id = id,
					Target = item.Target,
					FrontAxis = Assets.ModelFront,
				})
			end
		end
		if model then
			model.Name = "Prop_" .. item.Key
			local y = item.OnPlinth and plinthTop or 0
			model:PivotTo(CFrame.new(base + Vector3.new(item.x, y, item.z)) * CFrame.Angles(0, item.Yaw or 0, 0))
			AssetLoader.asDecor(model)
			model.Parent = props
			placed += 1
			if item.Plinth then
				plinthTop = ZooDeck.plinthTop(item.Key, longest or 0)
			end
		end
	end
	props:SetAttribute("Placed", placed)
	return placed
end

-- Arriere-plan du zoo (ZooDeck.backdropPlan) : ilots flottants au-dela de la proue, tuile du biome et batiments de l'ile
-- la plus avancee (Assets.Tiles / Buildings / Decor). Chaque modele passe le garde-fou (Structure : plus grande dimension
-- XZ +-3 % ; Decor : hauteur) ; absent ou hors gabarit => repli procedural (ZooDeck.isletFallback / itemFallback, jamais
-- plus de pieces que le modele). Tout est decor (ni collision, ni requete, ni contact). Retour : modeles approuves poses.
function BoatFactory.mountBackdrop(backdrop, rows: number, zone: string?, base: Vector3): number
	local placed = 0
	local islets = ZooDeck.backdropPlan(rows, zone)
	for i, islet in ipairs(islets) do
		local holder = Instance.new("Model")
		holder.Name = "Islet" .. i
		holder:SetAttribute("Tile", islet.Tile)
		-- ilot flottant V6 (Assets.Islets) ; repli : tuile du biome, puis bloc procedural
		local isle = type(Assets.Islets) == "table" and Assets.Islets[islet.Tile] or nil
		local tile, longest, h
		if type(isle) == "table" then
			tile, longest = BoatFactory.approvedModel(isle.Id, ZooDeck.IsletSpan, "Islet")
			h = tile and ZooDeck.isletArtTop(isle, longest or ZooDeck.IsletSpan)
		end
		if not tile then
			tile, longest =
				BoatFactory.approvedModel(Assets.Tiles and Assets.Tiles[islet.Tile], ZooDeck.IsletSpan, "Tile")
			h = tile and ZooDeck.plinthTop(islet.Tile, longest or ZooDeck.IsletSpan)
		end
		if tile then
			tile:PivotTo(CFrame.new(base + Vector3.new(islet.x, islet.Top - h, islet.z)))
			AssetLoader.asDecor(tile)
			tile.Parent = holder
			placed += 1
		else
			makeAll(holder, ZooDeck.isletFallback(islet), base)
		end
		for _, item in ipairs(islet.Items) do
			local group = Assets[item.Group]
			local id = type(group) == "table" and group[item.Key] or nil
			local model
			if type(id) == "number" then
				if item.Family == "Structure" then
					model = BoatFactory.approvedModel(id, item.Target, "Bld_" .. item.Key)
				else
					model = AssetLoader.guard(AssetLoader.clone(id), item.Family, {
						Id = id,
						Target = item.Target,
						FrontAxis = Assets.ModelFront,
					})
				end
			end
			if model then
				model.Name = "Bld_" .. item.Key
				model:PivotTo(
					CFrame.new(base + Vector3.new(islet.x + item.dx, islet.Top, islet.z + item.dz))
						* CFrame.Angles(0, math.pi, 0) -- facade vers la camera (+Z)
				)
				AssetLoader.asDecor(model)
				model.Parent = holder
				placed += 1
			else
				local fallback = Instance.new("Model")
				fallback.Name = "Fallback_" .. item.Key
				makeAll(fallback, ZooDeck.itemFallback(islet, item), base)
				fallback.Parent = holder
			end
		end
		holder.Parent = backdrop
	end
	backdrop:SetAttribute("Islets", #islets)
	backdrop:SetAttribute("Placed", placed)
	return placed
end

-- origin : point de la coque (y = hauteur de vol). Entries = { {Zone, Species, Captured, Level, Empty} } (Progress.hubLayout).
function BoatFactory.build(origin: Vector3, tier: number, entries)
	local model = Instance.new("Model")
	model.Name = "Boat"
	local list = entries or {}
	local penCount = math.min(#list, Hub.MaxPens)
	local rows = ZooDeck.rows(penCount)
	-- coque Blender d'etape (Assets.Boat) : elle porte stage.Rows rangees, les places en plus sont des parcelles libres
	local art, stage, scale = BoatFactory.approvedHull(rows)
	if art then
		rows = ZooDeck.stageRows(penCount, stage.Rows)
	end
	local slots = rows * #ZooDeck.Columns
	local deckY = origin.Y + BoatFactory.DeckTop
	local base = Vector3.new(origin.X, deckY, origin.Z)

	local hull = Instance.new("Model")
	hull.Name = "BoatHull"
	local deck
	if art then
		deck = ZooDeck.deck(rows)
		mountHull(hull, art, stage, scale, base, deck)
	else
		local boatSpecs
		boatSpecs, deck = ZooDeck.boatPlan(rows, tier)
		makeAll(hull, boatSpecs, base)
	end
	hull.Parent = model

	local cannon = Instance.new("Model")
	cannon.Name = "LaunchCannon" -- canon de depart (sequence JOUER, client LaunchCannon) ; pas le canon de la piste
	local cannonSpecs, info = ZooDeck.cannonPlan(rows)
	local cannonArt = mountCannon(cannon, rows, base)
	local cannonParts = cannonArt and {} or makeAll(cannon, cannonSpecs, base)
	cannon:SetAttribute("Source", cannonArt and "blender" or "procedural")
	cannon:SetAttribute("Pitch", ZooDeck.CannonPitch)
	cannon:SetAttribute("Muzzle", base + Vector3.new(info.Muzzle[1], info.Muzzle[2], info.Muzzle[3]))
	cannon:SetAttribute("Dir", Vector3.new(info.Dir[1], info.Dir[2], info.Dir[3]))
	if cannonParts.Barrel then
		cannon.PrimaryPart = cannonParts.Barrel
	end
	cannon.Parent = model

	local sky = Instance.new("Model")
	sky.Name = "Sky"
	local skySeed = math.floor(origin.X) + 7
	local skyArt = mountSky(sky, rows, skySeed, base)
	if not skyArt then
		makeAll(sky, ZooDeck.skyPlan(rows, skySeed), base)
	end
	sky:SetAttribute("Source", skyArt and "blender" or "procedural")
	sky.Parent = model

	local props = Instance.new("Model")
	props.Name = "DeckProps" -- etal, tour de guet, tonneaux (modeles approuves ; rien si aucun ne charge)
	pcall(BoatFactory.mountDeckProps, props, rows, ZooDeck.mainZone(list), base)
	props.Parent = model

	local backdrop = Instance.new("Model")
	backdrop.Name = "Backdrop" -- ilots flottants au-dela de la proue (batiments de l'ile la plus avancee)
	pcall(BoatFactory.mountBackdrop, backdrop, rows, ZooDeck.mainZone(list), base)
	backdrop.Parent = model

	model:SetAttribute("BoatSource", art and "blender" or "procedural")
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
	local scene = { BoatHull = true, LaunchCannon = true, Sky = true, Pen = true, DeckProps = true, Backdrop = true }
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
	model:SetAttribute("PartBudget", ZooDeck.partBudget(slots)) -- parcelles affichees (coque d'etape : rangees en plus)
	return model
end

return BoatFactory
