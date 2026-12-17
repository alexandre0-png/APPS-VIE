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
-- Retours 2 zoo : un enclos par espece avec un animal par variante POSSEDEE (base, puis rarete croissante ; plan pur
-- ZooHerd : au plus 6, cellules sans chevauchement, budget de pieces d'animaux, rigs pour les plus proches), etiquette
-- discrete par animal (nom de la variante) et panneau « ESPECE Nv.x / variantes n/m +k ».
-- Decors du pont (Jeu-2-Rodeo-IMPL-DECORS-PONT.md) : les decorations POSSEDEES du zoo (etat serveur ZooService, lecture
-- seule) sont posees sur les places reservees ZooDeck.deckDecorSlots (plan pur DeckDecor : modele approuve ou repli
-- procedural, sans collision, borne ZooDeck.DeckDecorMax / DeckDecorBudget) ; mise a jour incrementale (syncDeckDecor).
-- Enclos grands (T8, Jeu-2-Rodeo-IMPL-ENCLOS-GRANDS.md) : plan du pont a l'echelle ZooDeck.DeckScale (coque Blender
-- comprise), enclos a la taille de la classe de l'espece (ZooDeck.penSizeOf) dans sa parcelle, animaux >= 70 %.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local AnimalConfig = require(WildRush:WaitForChild("AnimalConfig"))
local Hub = require(WildRush:WaitForChild("Hub"))
local Variants = require(WildRush:WaitForChild("Variants"))
local ModelFactory = require(script.Parent:WaitForChild("ModelFactory"))
local AssetLoader = require(script.Parent:WaitForChild("AssetLoader"))
local AnimalRig = require(script.Parent:WaitForChild("AnimalRig"))
local Assets = require(WildRush:WaitForChild("Assets"))
local HubScene = require(WildRush:WaitForChild("HubScene"))
local ZooDeck = require(WildRush:WaitForChild("ZooDeck"))
local AssetGauge = require(WildRush:WaitForChild("AssetGauge"))
local SeatPose = require(WildRush:WaitForChild("SeatPose"))
local PartColor = require(WildRush:WaitForChild("PartColor"))
local ZooHerd = require(WildRush:WaitForChild("ZooHerd"))
local DeckDecor = require(WildRush:WaitForChild("DeckDecor"))
local Theme = require(WildRush:WaitForChild("Theme"))
local Strings = require(WildRush:WaitForChild("Strings"))

-- Police des etiquettes 3D (Theme.Font.Label3D), repli GothamBold.
local function labelFont()
	local ok, font = pcall(function()
		return Enum.Font[Theme.fontName("Label3D")]
	end)
	return ok and font or Enum.Font.GothamBold
end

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
	text_label.Font = labelFont()
	text_label.TextScaled = true
	text_label.Text = text
	text_label.TextColor3 = color
	text_label.TextStrokeColor3 = Color3.fromRGB(34, 24, 16) -- contour sombre : lisible sur le pont clair
	text_label.TextStrokeTransparency = 0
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
-- variant (optionnel, retour v95 R9) : variante affichee dans l'enclos, recoloree comme en course. Retour en plus : rayon
-- au sol (pivot compris) pour les enclos a plusieurs animaux (ZooHerd).
function BoatFactory.zooAnimal(species: string, variant)
	local id = Assets.Animals[species]
	local model = id
		and AssetLoader.guard(AssetLoader.clone(id), "Animal", {
			Id = id,
			Target = Assets.AnimalHeight[species] or 5,
			MaxLen = ZooDeck.AnimalMaxLen, -- 9 : longueur d'avant T8 (les enclos grandissent, pas les animaux)
		})
	if model then
		model.Name = species
		model:SetAttribute("AnimalName", species)
		model:SetAttribute("ZooSource", "approved") -- modele approuve : seul candidat a l'articulation (AnimalRig)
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
		model:SetAttribute("ZooSource", "procedural")
		if variant then
			pcall(AssetLoader.markVariant, model, variant)
		end
	end
	local b = AssetLoader.bounds(model)
	local halfLength = b and math.max(b.sx, b.sz) / 2 or 0
	-- rayon au sol (retours 2 zoo) : distance du pivot au coin le plus loin de la boite, en XZ ; l'animal tourne sur place
	-- autour de son pivot : c'est ce disque qui ne doit jamais toucher un voisin ni la cloture.
	local radius = halfLength
	if b then
		local okP, pivot = pcall(function()
			return model:GetPivot().Position
		end)
		if okP and pivot then
			local ex = math.max(math.abs(b[1] - pivot.X), math.abs(b[4] - pivot.X))
			local ez = math.max(math.abs(b[3] - pivot.Z), math.abs(b[6] - pivot.Z))
			radius = math.max(math.sqrt(ex * ex + ez * ez), halfLength)
		end
	end
	model:SetAttribute("HubWanderHalf", HubScene.wanderHalfFor(halfLength)) -- ancien carre (compatibilite)
	return model, halfLength, radius
end

local function penText(kind, entry, meta)
	if kind == "animal" then
		local cfg = AnimalConfig.Animals[entry.Species]
		local name = cfg and cfg.DisplayName or tostring(entry.Species)
		return Strings.upper(name) .. " · " .. meta.Label, Color3.fromRGB(70, 64, 58)
	elseif kind == "locked" then
		return "???", Color3.fromRGB(130, 130, 130)
	elseif kind == "page" then
		-- parcelle de navigation entre ponts (> 24 enclos, Hub.deckPage) : la toucher montre le pont suivant
		local nav = entry.Nav
		return string.format("PONT %d/%d · TOUCHE : SUITE", nav.Page, nav.Pages), Color3.fromRGB(40, 110, 170)
	end
	return "LIBRE", Color3.fromRGB(150, 140, 120)
end

-- Une parcelle (enclos) : modele « Pen » dans la parcelle de centre `center` (dessus du pont). Animal promene si capture.
-- T8 : l'enclos a le cote de la classe de l'espece (ZooDeck.penSizeOf), cloture avant alignee sur la parcelle
-- (ZooDeck.penOffset) ; attributs Center (centre de l'ENCLOS), PenSide (cote), SizeClass.
-- Parcelle capturee : enclos-diorama Blender du biome de l'habitat (BoatFactory.approvedPen) ; s'il manque ou sort du
-- gabarit, plan procedural ZooDeck.penPlan inchange. Parcelles libres / ??? (retours v98 S14) : modeles Blender
-- Assets.PenState (Free = herbe et sillons, Locked = enclos ferme sous bache, cadenas) ; repli procedural ZooDeck.penPlan.
function BoatFactory.buildPen(parent, plotCenter: Vector3, entry, slot: number)
	local art, scale, biome
	local kind = ZooDeck.kindOf(entry)
	local side = ZooDeck.penSizeOf(entry)
	local ox, oz = ZooDeck.penOffset(side)
	local center = plotCenter + Vector3.new(ox, 0, oz)
	if kind == "animal" then
		art, scale, biome = BoatFactory.approvedPen(entry, side)
	else
		art, scale = BoatFactory.approvedStatePen(kind, side)
	end
	local specs, meta
	if art then
		specs, meta = ZooDeck.penArtPlan(entry, side)
	else
		specs, meta = ZooDeck.penPlan(entry, true, side) -- foin / fanion remplaces par les stades visuels (P3)
	end
	local nav = type(entry) == "table" and type(entry.Nav) == "table" and entry.Nav or nil
	if nav then
		meta.Kind = "page" -- parcelle libre d'aspect, panneau « PONT p/n » (enclos manquants : plus de 24 enclos)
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
	pen:SetAttribute("Center", center)
	pen:SetAttribute("PenSide", side)
	if kind == "animal" then
		pen:SetAttribute("SizeClass", ZooDeck.sizeClass(entry.Species).Id)
	end
	if art and scale then
		pen:SetAttribute("PenScale", scale)
	end
	if meta.Kind == "animal" then
		-- stade visuel d'enclos (P3) : decor de la bande arriere selon le niveau (rien au stade 1)
		local okStage, err = pcall(BoatFactory.buildStage, pen, center, meta.Level, art and scale or nil, side)
		if not okStage then
			warn("[WildRush] stade d'enclos en erreur :", err)
		end
	end
	if entry and entry.Species then
		pen:SetAttribute("Species", entry.Species)
	end
	if nav then
		pen:SetAttribute("Page", nav.Page)
		pen:SetAttribute("Pages", nav.Pages)
		pen:SetAttribute("PageNext", nav.Next)
	end
	local text, color = penText(meta.Kind, entry, meta)
	if parts.Sign then
		label(pen, parts.Sign, text, color)
	end
	pen.Parent = parent
	local herd = nil
	if meta.Kind == "animal" then
		-- retours 2 zoo : toutes les variantes possedees dans l'enclos ; ici le PREMIER animal (base, ou la moins rare),
		-- pose comme avant ; les autres sont ajoutes par BoatFactory.growHerds (budget de pieces de toute la scene).
		local ids, owned = BoatFactory.herdIds(entry)
		local animal, halfLength, radius = BoatFactory.zooAnimal(entry.Species, Variants.get(ids[1]))
		local rect, floor, region, fullRegion
		if art then
			rect = ZooDeck.penArtWander(halfLength, scale)
			floor = rect.y -- dessus du sol du diorama
			-- corps dans la cloture, hors de la bande arriere des stades visuels (stade >= 2, P3)
			region = ZooDeck.penArtRegion(scale, meta.Level)
			fullRegion = ZooDeck.penArtRegion(scale, 0)
		else
			rect = ZooDeck.wanderRect(meta.Level, halfLength, side)
			floor = 0.6 -- sol procedural (epaisseur 0,6)
			region = ZooDeck.wanderRect(meta.Level, 0, side) -- corps dans la cloture, hors abri
		end
		local base = center + Vector3.new(rect.cx, floor, rect.cz)
		animal:PivotTo(CFrame.new(base))
		-- promenade dans l'enclos (client, HubZoo : deplacement local uniquement), bornee au rectangle interieur
		animal:SetAttribute("HubPen", base)
		animal:SetAttribute("HubSeed", slot)
		animal:SetAttribute("HubWanderHX", rect.hx)
		animal:SetAttribute("HubWanderHZ", rect.hz)
		animal:SetAttribute("HubSlot", slot)
		animal:SetAttribute("HerdRadius", radius)
		animal.Parent = parent
		herd = {
			Pen = pen,
			Entry = entry,
			Slot = slot,
			Center = center,
			Floor = floor,
			Region = region,
			FullRegion = fullRegion, -- sans la bande des stades : seulement si elle ferait perdre un animal (growHerds)
			Radius = radius,
			Ids = ids,
			Owned = owned,
			Animals = { animal },
			Level = meta.Label,
		}
	end
	return pen, meta, herd
end

-- Variantes a montrer dans l'enclos d'une espece capturee (ordre Variants.herdOrder, fourni par le serveur dans
-- entry.VariantIds) : ids valides de cette espece, sans doublon. Rien de valide => la variante de l'entree (ancien
-- VariantId), sinon la base. Retour : ids (>= 1), nombre de variantes possedees (compteur du panneau).
function BoatFactory.herdIds(entry)
	local out, seen = {}, {}
	local species = type(entry) == "table" and entry.Species or nil
	for _, id in ipairs(type(entry) == "table" and type(entry.VariantIds) == "table" and entry.VariantIds or {}) do
		local v = Variants.get(id)
		if v and v.Species == species and not seen[id] then
			seen[id] = true
			table.insert(out, id)
		end
	end
	local owned = #out
	if owned == 0 then
		local v = Variants.get(type(entry) == "table" and entry.VariantId or nil)
		table.insert(out, (v and v.Species == species) and v.Id or Variants.baseId(tostring(species)))
	end
	return out, owned
end

local function partCountOf(model): number
	local n = 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			n += 1
		end
	end
	return n
end

-- Reduit un animal du facteur f (Model:ScaleTo, pivot fixe) ; vrai si la taille horizontale a bien suivi (sinon l'appelant
-- garde les animaux a l'echelle 1, donc moins nombreux). Remplacable par les tests (le faux moteur n'a pas ScaleTo).
function BoatFactory.scaleAnimal(model, f: number): boolean
	if math.abs(f - 1) < 1e-4 then
		return true
	end
	local before = AssetLoader.bounds(model)
	local ok = pcall(function()
		model:ScaleTo(model:GetScale() * f)
	end)
	local after = AssetLoader.bounds(model)
	if not (ok and before and after) then
		return false
	end
	return math.max(after.sx, after.sz) <= math.max(before.sx, before.sz) * f * 1.02 + 0.01
end

-- Articulation d'un animal du zoo (AnimalRig, modeles approuves seulement) ; remplacable par les tests.
function BoatFactory.rigAnimal(model, species: string): boolean
	local ok, joints = pcall(AnimalRig.build, model, species)
	return ok and type(joints) == "number" and joints > 0
end

-- Etiquette discrete au-dessus d'un animal (nom de sa variante) : BillboardGui en studs (rapetisse avec la distance),
-- visible de pres (ZooHerd.LabelMaxDistance), jamais par-dessus le decor ; aucune piece en plus.
local function herdLabel(animal, text: string)
	local adornee, best = nil, -1
	for _, d in ipairs(animal:GetDescendants()) do
		if d:IsA("BasePart") then
			local v = d.Size.X * d.Size.Y * d.Size.Z
			if v > best then
				adornee, best = d, v
			end
		end
	end
	if not adornee then
		return
	end
	local b = AssetLoader.bounds(animal)
	local up = b and (b[5] - adornee.Position.Y + 0.7) or 3
	local gui = Instance.new("BillboardGui")
	gui.Name = "HerdLabel"
	gui.Size = UDim2.new(5, 0, 0.8, 0)
	gui.StudsOffsetWorldSpace = Vector3.new(0, up, 0)
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.MaxDistance = ZooHerd.LabelMaxDistance
	gui.Adornee = adornee
	local t = Instance.new("TextLabel")
	t.Size = UDim2.new(1, 0, 1, 0)
	t.BackgroundTransparency = 1
	t.Font = labelFont()
	t.TextScaled = true
	t.Text = text
	t.TextColor3 = Color3.fromRGB(250, 246, 236)
	t.TextTransparency = 0.15
	t.TextStrokeTransparency = 0.35 -- contour plus franc : lisible sur l'herbe claire
	t.Parent = gui
	gui.Parent = animal
end

local function placeHerdAnimal(animal, herd, cell, j: number, scale: number)
	animal:SetAttribute("HerdRadius", herd.Radius * scale) -- rayon au sol reduit (separation verifiable)
	local base = herd.Center + Vector3.new(cell.x, herd.Floor, cell.z)
	animal:PivotTo(CFrame.new(base))
	animal:SetAttribute("HubPen", base)
	animal:SetAttribute("HubSeed", herd.Slot * 10 + j) -- graine propre : chaque animal a sa promenade
	animal:SetAttribute("HubWanderHX", cell.hx)
	animal:SetAttribute("HubWanderHZ", cell.hz)
	animal:SetAttribute("HubSlot", herd.Slot)
end

-- Ajoute les autres variantes possedees dans chaque enclos (retours 2 zoo). Bornes : ZooHerd.MaxPerPen par enclos, place
-- (cellules sans chevauchement, echelle >= ZooHerd.MinScale), budget de pieces d'animaux de toute la scene
-- (ZooHerd.AnimalPartBudget, reparti tour par tour) ; les plus proches de la camera sont articules (ZooHerd.RigMax).
-- herds = infos de buildPen ; cam = point camera (repere monde, XZ). Retour : animaux, pieces d'animaux, articules.
function BoatFactory.growHerds(parent, herds, cam)
	local asks = {}
	for i, h in ipairs(herds) do
		local first = h.Animals[1]
		local want = math.min(#h.Ids, ZooHerd.MaxPerPen)
		local k = want >= 2 and ZooHerd.fit(want, h.Radius, h.Region) or 1
		if h.FullRegion and k < want then
			-- P3 : les animaux d'abord (retours 2 zoo) ; si la bande arriere des stades fait perdre un animal, l'enclos
			-- garde toute sa surface (le decor du stade reste adosse a la cloture, derriere les animaux)
			local kf = ZooHerd.fit(want, h.Radius, h.FullRegion)
			if kf > k then
				h.Region, k = h.FullRegion, kf
				h.Pen:SetAttribute("StageBandShared", true)
			end
		end
		asks[i] = { Want = k, Cost = partCountOf(first) }
	end
	local counts = ZooHerd.allocate(asks, ZooHerd.AnimalPartBudget)
	local actual = 0 -- pieces reelles posees : les premiers animaux d'abord (toujours gardes), puis les autres
	for _, a in ipairs(asks) do
		actual += a.Cost
	end
	local total = 0
	for i, h in ipairs(herds) do
		local k = counts[i]
		local species = h.Entry.Species
		if k >= 2 then
			local plan = ZooHerd.layout(k, h.Radius, h.Region)
			local first = h.Animals[1]
			if not BoatFactory.scaleAnimal(first, plan.Scale) then
				-- reduction impossible : echelle 1, donc moins d'animaux (jamais de chevauchement)
				k = ZooHerd.fit(k, h.Radius, h.Region, 1)
				plan = ZooHerd.layout(k, h.Radius, h.Region, 1)
			end
			if k >= 2 then
				placeHerdAnimal(first, h, plan.Cells[1], 1, plan.Scale)
				for j = 2, k do
					local okA, animal = pcall(BoatFactory.zooAnimal, species, Variants.get(h.Ids[j]))
					animal = okA and animal or nil
					local cost = animal and partCountOf(animal) or 0
					if not animal or actual + cost > ZooHerd.AnimalPartBudget then
						-- jamais au-dela du budget (le cout reel peut differer du premier animal : modele manquant)
						if animal then
							animal:Destroy()
						end
						break
					end
					if not BoatFactory.scaleAnimal(animal, plan.Scale) then
						animal:Destroy()
						break
					end
					actual += cost
					placeHerdAnimal(animal, h, plan.Cells[j], j, plan.Scale)
					animal.Parent = parent
					table.insert(h.Animals, animal)
				end
			end
		end
		for j, animal in ipairs(h.Animals) do
			local v = Variants.get(h.Ids[j])
			herdLabel(animal, v and v.Name or tostring(species))
		end
		total += #h.Animals
		local shown = #h.Animals
		local _, variantsTotal = Variants.ownedCount({}, species)
		local hidden = math.max(h.Owned - shown, 0)
		h.Pen:SetAttribute("HerdShown", shown)
		h.Pen:SetAttribute("HerdHidden", hidden)
		h.Pen:SetAttribute("VariantsOwned", h.Owned)
		h.Pen:SetAttribute("VariantsTotal", variantsTotal)
		h.Pen:SetAttribute("HerdIds", table.concat(h.Ids, ",", 1, shown))
		local gui = h.Pen:FindFirstChild("PenLabel")
		local textLabel = gui and gui:FindFirstChildOfClass("TextLabel")
		if textLabel then
			local cfg = AnimalConfig.Animals[species]
			textLabel.Text =
				ZooHerd.signText(cfg and cfg.DisplayName or tostring(species), h.Level, h.Owned, variantsTotal, hidden)
			gui.Size = UDim2.new(7, 0, 2.6, 0) -- deux lignes : espece + niveau, compteur de variantes
		end
	end
	-- pieces reelles (les animaux poses peuvent differer de l'estimation)
	local parts, points, all = 0, {}, {}
	for _, h in ipairs(herds) do
		for _, animal in ipairs(h.Animals) do
			parts += partCountOf(animal)
			local p = animal:GetAttribute("HubPen")
			table.insert(points, { x = p and p.X or 0, z = p and p.Z or 0 })
			table.insert(all, { Model = animal, Species = h.Entry.Species })
		end
	end
	-- articulation : les ZooHerd.RigMax animaux approuves les plus proches de la camera ; les autres gardent une pose figee
	local candidates, candPoints = {}, {}
	for i, a in ipairs(all) do
		if a.Model:GetAttribute("ZooSource") == "approved" then
			table.insert(candidates, a)
			table.insert(candPoints, points[i])
		end
	end
	local rigged = 0
	for i in pairs(ZooHerd.rigPick(candPoints, cam, ZooHerd.RigMax)) do
		local a = candidates[i]
		if BoatFactory.rigAnimal(a.Model, a.Species) then
			a.Model:SetAttribute("ZooRig", true)
			rigged += 1
		end
	end
	return total, parts, rigged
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
function BoatFactory.approvedPen(entry, size: number?)
	local side = size or ZooDeck.penSizeOf(entry)
	local biome = ZooDeck.penBiome(entry)
	local id = Assets.penFor and Assets.penFor(biome, ZooDeck.levelOf(entry))
	local model, longest = BoatFactory.approvedModel(id, side, "PenArt")
	local scale = model and ZooDeck.penArtScale(longest, side)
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
function BoatFactory.approvedStatePen(kind: string, size: number?)
	local side = size or ZooDeck.PenSize
	local set = Assets.PenState
	local id = type(set) == "table" and set[kind == "locked" and "Locked" or "Free"] or nil
	local model, longest = BoatFactory.approvedModel(id, side, "PenArt")
	local scale = model and ZooDeck.penArtScale(longest, side)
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
-- T8 : la coque V6 est mise a l'echelle du plan (Assets.StudsPerM x ZooDeck.DeckScale studs par metre).
function BoatFactory.approvedHull(rows: number)
	local stage = Assets.Boat[Assets.boatStageForRows(rows)]
	if type(stage) ~= "table" or type(stage.Rows) ~= "number" or stage.Rows < rows then
		return nil
	end
	local spm = Assets.StudsPerM * ZooDeck.DeckScale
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

-- DECORS GAGNES SUR LE PONT -------------------------------------------------------------------------------------------

local function countParts(inst): number
	local n = 0
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then
			n += 1
		end
	end
	return n
end

-- Modele approuve d'un decor du plan (garde-fou AssetGauge : Structure = plus grande dimension XZ, Decor = hauteur), pose
-- au centre de sa place et refuse s'il deborde de la place (emprise reelle mesuree) : nil => repli procedural.
function BoatFactory.deckDecorModel(item, base: Vector3)
	local e = item.Entry
	local group = e.G and Assets[e.G]
	local id = type(group) == "table" and group[e.K] or nil
	if type(id) ~= "number" then
		return nil
	end
	local model
	if e.F == "Structure" then
		model = BoatFactory.approvedModel(id, e.T, "Deco_" .. item.Id)
	else
		model = AssetLoader.guard(AssetLoader.clone(id), e.F, { Id = id, Target = e.T, FrontAxis = Assets.ModelFront })
	end
	if not model then
		return nil
	end
	model:PivotTo(CFrame.new(base + Vector3.new(item.x, 0, item.z)) * CFrame.Angles(0, item.Yaw or 0, 0))
	local b = AssetLoader.bounds(model)
	local tol = 0.25
	-- boite englobante reelle dans la place (marge tol) : jamais sur un enclos, la circulation ou la rambarde
	local cx, cz = base.X + item.x, base.Z + item.z
	local fits = b ~= nil
		and b[1] >= cx - item.SlotHX - tol
		and b[4] <= cx + item.SlotHX + tol
		and b[3] >= cz - item.SlotHZ - tol
		and b[6] <= cz + item.SlotHZ + tol
	if not fits or countParts(model) > item.Cost then
		model:Destroy()
		return nil
	end
	return model
end

-- STADES VISUELS D'ENCLOS (P3) ----------------------------------------------------------------------------------------

-- Modele approuve d'un element de stade (garde-fou Decor : hauteur T), pose et verifie : emprise reelle dans sa
-- demi-emprise declaree (marge 0,15) et pieces <= Parts ; nil sinon (l'appelant pose le repli procedural).
function BoatFactory.stageItemModel(it, center: Vector3)
	local group = it.G and Assets[it.G]
	local id = type(group) == "table" and group[it.K] or nil
	if type(id) ~= "number" then
		return nil
	end
	local model = AssetLoader.guard(AssetLoader.clone(id), "Decor", {
		Id = id,
		Target = it.T,
		FrontAxis = Assets.ModelFront,
	})
	if not model then
		return nil
	end
	model:PivotTo(CFrame.new(center + Vector3.new(it.x, it.y, it.z)) * CFrame.Angles(0, it.Yaw or 0, 0))
	local b = AssetLoader.bounds(model)
	local tol = 0.15
	local cx, cz = center.X + it.x, center.Z + it.z
	local fits = b ~= nil
		and b[1] >= cx - it.Half[1] - tol
		and b[4] <= cx + it.Half[1] + tol
		and b[3] >= cz - it.Half[2] - tol
		and b[6] <= cz + it.Half[2] + tol
	if not fits or countParts(model) > it.Parts then
		model:Destroy()
		return nil
	end
	model.Name = it.N
	model:SetAttribute("Source", "blender")
	return model
end

-- (Re)pose le decor du stade de `level` dans l'enclos `pen` (modele « Stage », un seul : l'ancien est detruit). scale =
-- echelle du diorama (nil : enclos procedural). Tout est decor (ni collision, ni requete, ni contact). Retour : modele
-- (nil au stade 1), pieces posees, pieces retirees.
function BoatFactory.buildStage(pen, center: Vector3, level: number, scale: number?, side: number?)
	local removed = 0
	for _, c in ipairs(pen:GetChildren()) do
		if c.Name == "Stage" then
			removed += countParts(c)
			c:Destroy()
		end
	end
	local stage = ZooDeck.penStage(level)
	pen:SetAttribute("Stage", stage)
	local items = ZooDeck.penStagePlan(level, scale ~= nil, scale, side or pen:GetAttribute("PenSide"))
	if #items == 0 then
		return nil, 0, removed
	end
	local folder = Instance.new("Model")
	folder.Name = "Stage"
	folder:SetAttribute("Stage", stage)
	for _, it in ipairs(items) do
		local okM, model = pcall(BoatFactory.stageItemModel, it, center)
		if okM and model then
			model.Parent = folder
		else
			local holder = Instance.new("Model")
			holder.Name = it.N
			holder:SetAttribute("Source", "procedural")
			makeAll(holder, ZooDeck.stageFallback(it), center)
			holder.Parent = folder
		end
	end
	AssetLoader.asDecor(folder)
	folder.Parent = pen
	return folder, countParts(folder), removed
end

local function sameFeatures(a: number, b: number): boolean
	local fa, fb = ZooDeck.features(a), ZooDeck.features(b)
	for k, v in pairs(fa) do
		if fb[k] ~= v then
			return false
		end
	end
	return true
end

-- Mise a jour INCREMENTALE des niveaux d'habitat d'un bateau deja construit (amelioration, jeton) : panneau « Nv. n »,
-- attribut Level et stade visuel, sans reconstruire le bateau. Retour false (RIEN n'est modifie) si une reconstruction
-- est necessaire : parcelles changees, apparence du diorama changee (niveaux 4 et 7), enclos procedural dont le plan
-- change (niveaux 2, 3, 4, 7, 9). layout = Progress.hubLayout (Entries). PartCount ajuste ; jamais deux « Stage ».
function BoatFactory.syncPenLevels(model, layout): boolean
	if not model or type(layout) ~= "table" or type(layout.Entries) ~= "table" then
		return false
	end
	if math.min(#layout.Entries, Hub.MaxPens) ~= model:GetAttribute("PenCount") then
		return false
	end
	local todo = {}
	for _, pen in ipairs(model:GetChildren()) do
		local slot = pen.Name == "Pen" and pen:GetAttribute("Slot") or nil
		if type(slot) == "number" then
			local e = layout.Entries[slot]
			local kind = (type(e) == "table" and type(e.Nav) == "table") and "page" or ZooDeck.kindOf(e)
			if kind ~= pen:GetAttribute("Kind") or (kind == "animal" and e.Species ~= pen:GetAttribute("Species")) then
				return false
			end
			local old, new = pen:GetAttribute("Level") or 0, ZooDeck.levelOf(e)
			if old ~= new then
				if pen:GetAttribute("PenSource") == "blender" then
					if Assets.penTier(old) ~= Assets.penTier(new) then
						return false
					end
				elseif not sameFeatures(old, new) then
					return false
				end
				if typeof(pen:GetAttribute("Center")) ~= "Vector3" then
					return false
				end
				table.insert(todo, { Pen = pen, Entry = e, Old = old, New = new })
			end
		end
	end
	local delta = 0
	for _, t in ipairs(todo) do
		local pen = t.Pen
		pen:SetAttribute("Level", t.New)
		local gui = pen:FindFirstChild("PenLabel")
		local textLabel = gui and gui:FindFirstChildOfClass("TextLabel")
		if textLabel then
			local cfg = AnimalConfig.Animals[t.Entry.Species]
			local name = cfg and cfg.DisplayName or tostring(t.Entry.Species)
			local owned = pen:GetAttribute("VariantsOwned")
			if type(owned) == "number" then
				textLabel.Text = ZooHerd.signText(
					name,
					"Niv. " .. t.New,
					owned,
					pen:GetAttribute("VariantsTotal") or owned,
					pen:GetAttribute("HerdHidden") or 0
				)
			else
				textLabel.Text = Strings.upper(name) .. " · Niv. " .. t.New
			end
		end
		if ZooDeck.penStage(t.Old) ~= ZooDeck.penStage(t.New) then
			local _, added, removed =
				BoatFactory.buildStage(pen, pen:GetAttribute("Center"), t.New, pen:GetAttribute("PenScale"))
			delta += (added or 0) - (removed or 0)
		end
	end
	local count = model:GetAttribute("PartCount")
	if delta ~= 0 and type(count) == "number" then
		model:SetAttribute("PartCount", count + delta)
	end
	return true
end

-- Pose les decors gagnes (plan DeckDecor pour `rows` rangees et l'etat du zoo `zoo`) dans un nouveau modele « DeckDecor ».
-- Chaque decor : modele approuve, sinon repli procedural ; tout est decor (ni collision, ni requete, ni contact). Le
-- budget de pieces est verifie sur les pieces REELLES (un decor qui ferait deborder est omis). Retour : modele, plan pose.
function BoatFactory.makeDeckDecor(rows: number, base: Vector3, zoo)
	local folder = Instance.new("Model")
	folder.Name = "DeckDecor"
	local okPlan, plan = pcall(DeckDecor.plan, zoo, rows)
	if not okPlan then
		warn("[WildRush] decors du pont en erreur :", plan)
		plan = {}
	end
	local slots = ZooDeck.deckDecorSlots(rows)
	local shown, parts, approved = {}, 0, 0
	for _, item in ipairs(plan) do
		local s = slots[item.Slot]
		item.SlotHX, item.SlotHZ = s.hx, s.hz
		local holder = Instance.new("Model")
		holder.Name = "Deco_" .. item.Id
		holder:SetAttribute("DecoId", item.Id)
		holder:SetAttribute("Slot", item.Slot)
		local okM, model = pcall(BoatFactory.deckDecorModel, item, base)
		if not okM then
			warn("[WildRush] decor du pont en erreur (repli procedural) :", item.Id, model)
		end
		if okM and model then
			model.Parent = holder
			holder:SetAttribute("Source", "blender")
		else
			makeAll(holder, DeckDecor.fallback(item), base)
			holder:SetAttribute("Source", "procedural")
		end
		AssetLoader.asDecor(holder)
		local n = countParts(holder)
		if parts + n <= ZooDeck.DeckDecorBudget then
			parts += n
			holder.Parent = folder
			table.insert(shown, item)
			if okM and model then
				approved += 1
			end
		else
			holder:Destroy()
		end
	end
	folder:SetAttribute("Ids", DeckDecor.ids(shown))
	folder:SetAttribute("Signature", DeckDecor.signature(plan))
	folder:SetAttribute("Parts", parts)
	folder:SetAttribute("Approved", approved)
	return folder, shown, parts
end

local function publishDeckDecor(model, folder)
	model:SetAttribute("DeckDecorIds", folder:GetAttribute("Ids")) -- liste lisible par l'interface (aucun reseau en plus)
	model:SetAttribute("DeckDecorCount", #folder:GetChildren())
	model:SetAttribute("DeckDecorParts", folder:GetAttribute("Parts"))
	model:SetAttribute("DeckDecorBudget", ZooDeck.DeckDecorBudget)
end

-- Mise a jour INCREMENTALE des decors du pont d'un bateau deja construit (decor gagne au calendrier, achat...) : rien si
-- le plan n'a pas change ; sinon l'ancien modele « DeckDecor » est remplace (jamais deux, jamais de doublon : un jeton de
-- generation ecarte une mise a jour plus ancienne terminee apres une plus recente). Retour : vrai si reconstruit.
function BoatFactory.syncDeckDecor(model, zoo): boolean
	if not model then
		return false
	end
	local rows = model:GetAttribute("DeckRows")
	local base = model:GetAttribute("DeckBase")
	if type(rows) ~= "number" or typeof(base) ~= "Vector3" then
		return false
	end
	local okPlan, plan = pcall(DeckDecor.plan, zoo, rows)
	local old = model:FindFirstChild("DeckDecor")
	if okPlan and old and old:GetAttribute("Signature") == DeckDecor.signature(plan) then
		return false
	end
	local gen = (model:GetAttribute("DeckDecorGen") or 0) + 1
	model:SetAttribute("DeckDecorGen", gen)
	local folder = BoatFactory.makeDeckDecor(rows, base, zoo)
	if model:GetAttribute("DeckDecorGen") ~= gen then
		folder:Destroy() -- une mise a jour plus recente a deja ete posee
		return false
	end
	local before = 0
	for _, c in ipairs(model:GetChildren()) do
		if c.Name == "DeckDecor" then
			before += countParts(c)
			c:Destroy()
		end
	end
	folder.Parent = model
	publishDeckDecor(model, folder)
	local count = model:GetAttribute("PartCount")
	if type(count) == "number" then
		model:SetAttribute("PartCount", count - before + (folder:GetAttribute("Parts") or 0))
	end
	return true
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
-- zoo (optionnel) : etat du zoo du joueur (ZooService.get, lecture seule) pour les decors gagnes poses sur le pont.
function BoatFactory.build(origin: Vector3, tier: number, entries, zoo)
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

	-- decors gagnes (inventaire du zoo) sur les places reservees du pont ; rien si aucun n'est possede
	local okDecor, decor = pcall(BoatFactory.makeDeckDecor, rows, base, zoo)
	if okDecor then
		decor.Parent = model
		publishDeckDecor(model, decor)
	else
		warn("[WildRush] decors du pont en erreur :", decor)
	end
	model:SetAttribute("DeckRows", rows)
	model:SetAttribute("DeckBase", base)

	model:SetAttribute("BoatSource", art and "blender" or "procedural")
	model:SetAttribute("DeckY", deckY)
	model:SetAttribute("PenCount", penCount)
	model:SetAttribute("PenSlots", slots)
	model:SetAttribute("PenSize", ZooDeck.PenSize)
	model:SetAttribute("DeckScale", ZooDeck.DeckScale)
	model:SetAttribute("DeckLength", deck.Length)

	-- visiteurs (modeles approuves) sur l'allee de poupe, devant la maison ; garde-fou Visitor ; repli : rien
	local lastRowZ = (rows - 1) * ZooDeck.RowPitch
	local k = ZooDeck.DeckScale
	local visitorX = { -22 * k, -12 * k, 12 * k, 22 * k }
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
	local herds = {}
	for i = 1, slots do
		local e = i <= penCount and list[i] or nil
		local ox, oz = ZooDeck.penCenter(i)
		local _, meta, herd = BoatFactory.buildPen(model, base + Vector3.new(ox, 0, oz), e, i)
		if meta.Kind == "free" then
			free += 1
		end
		if herd then
			table.insert(herds, herd)
		end
	end
	model:SetAttribute("FreePens", free)
	-- enclos manquants (HubDiag) : enclos d'especes capturees de ce pont, pont affiche / nombre de ponts
	local captured, nav = 0, nil
	for i = 1, penCount do
		local e = list[i]
		if ZooDeck.kindOf(e) == "animal" then
			captured += 1
		elseif type(e) == "table" and type(e.Nav) == "table" then
			nav = e.Nav
		end
	end
	model:SetAttribute("CapturedPens", captured)
	model:SetAttribute("DeckPage", nav and nav.Page or 1)
	model:SetAttribute("DeckPages", nav and nav.Pages or 1)
	-- retours 2 zoo : toutes les variantes possedees de chaque espece dans son enclos (bornes : ZooHerd)
	local cam = ZooHerd.cameraPoint(ZooDeck.frame(penCount))
	local okHerd, animals, animalParts, rigs =
		pcall(BoatFactory.growHerds, model, herds, { x = base.X + cam.x, z = base.Z + cam.z })
	if not okHerd then
		warn("[WildRush] enclos a variantes en erreur (premiers animaux gardes) :", animals)
		animals, animalParts, rigs = #herds, -1, 0
	end
	model:SetAttribute("ZooAnimals", animals)
	model:SetAttribute("AnimalParts", animalParts)
	model:SetAttribute("AnimalBudget", ZooHerd.AnimalPartBudget)
	model:SetAttribute("ZooRigs", rigs)
	-- pieces de la scene (hors animaux et visiteurs, modeles approuves) : comparees au budget ZooDeck ([HubDiag])
	local partCount = 0
	local scene = { BoatHull = true, LaunchCannon = true, Sky = true, Pen = true, DeckProps = true, Backdrop = true }
	scene.DeckDecor = true -- decors gagnes du pont (dans ZooDeck.partBudget : DeckDecorBudget)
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
