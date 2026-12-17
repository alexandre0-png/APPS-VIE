-- Track : piste privee d'un joueur, faite d'un anneau de segments RECYCLES (Segments) ; instances reutilisees.
-- Coordonnees des segments = repere piste (X relatif, Z negatif vers l'avant) ; Origin decale la piste dans le monde.
-- Les donnees de jeu (obstacles, pieces, animaux) restent dans les tables du segment : les collisions n'utilisent
-- aucune instance. Les Parts ne sont que l'affichage ; un objet pris/detruit est simplement retire de la scene.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local AnimalConfig = require(WildRush:WaitForChild("AnimalConfig"))
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local Segments = require(WildRush:WaitForChild("Segments"))
local Variants = require(WildRush:WaitForChild("Variants"))
local PerkRuntime = require(WildRush:WaitForChild("PerkRuntime"))
local Assets = require(WildRush:WaitForChild("Assets"))
local Behaviour = require(WildRush:WaitForChild("Behaviour"))
local WildMotion = require(WildRush:WaitForChild("WildMotion"))
local SpawnProgression = require(WildRush:WaitForChild("SpawnProgression"))
local AssetLoader = require(script.Parent:WaitForChild("AssetLoader"))
local ModelFactory = require(script.Parent:WaitForChild("ModelFactory"))
local Scenery = require(WildRush:WaitForChild("Scenery"))
local AnimalRig = require(script.Parent:WaitForChild("AnimalRig"))
local ModelCache = require(script.Parent:WaitForChild("ModelCache"))
local AssetGauge = require(WildRush:WaitForChild("AssetGauge"))
local SeatPose = require(WildRush:WaitForChild("SeatPose"))
local ObstacleLook = require(WildRush:WaitForChild("ObstacleLook"))
local WildSync = require(WildRush:WaitForChild("WildSync"))

local L = GameConfig.SegmentLength

local Track = {}
Track.__index = Track
-- Modeles d'animaux gardes par slot (audit D5 : borne LRU). >= animaux d'un segment (Spawner.MaxPerSegment = 8) + scriptes.
Track.ANIMAL_CACHE_PER_SLOT = 16

local function rgb(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end

local MESHES = {
	Brick = Enum.MeshType.Brick,
	Sphere = Enum.MeshType.Sphere,
	CylinderX = Enum.MeshType.Cylinder,
}

local function cannonPart(name, shape, size, cframe, color)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Material = Enum.Material.Metal
	part.Color = color
	part.Size = size
	part.CFrame = cframe
	if shape == "Cylinder" then
		part.Shape = Enum.PartType.Cylinder
	end
	return part
end

-- Canon de depart : base, roues et tube incline vers l'avant (-Z). Reste en place derriere la ligne de depart.
local function buildCannon(origin)
	local model = Instance.new("Model")
	model.Name = "Cannon"
	local dark, steel, wood = Color3.fromRGB(45, 45, 52), Color3.fromRGB(85, 88, 98), Color3.fromRGB(120, 80, 45)
	local base = origin + Vector3.new(0, 0, 6)
	cannonPart("Base", "Block", Vector3.new(7, 1.6, 9), CFrame.new(base + Vector3.new(0, 2.2, 0)), wood).Parent = model
	for _, side in ipairs({ -1, 1 }) do
		cannonPart(
			"Wheel",
			"Cylinder",
			Vector3.new(0.9, 5, 5),
			CFrame.new(base + Vector3.new(side * 3.9, 2.5, 0)),
			dark
		).Parent =
			model
	end
	local barrel = cannonPart(
		"Barrel",
		"Cylinder",
		Vector3.new(9, 3.4, 3.4),
		CFrame.new(base + Vector3.new(0, 4.6, -2)) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(0, 0, -0.6),
		steel
	)
	barrel.Parent = model
	cannonPart("Muzzle", "Cylinder", Vector3.new(1.2, 4.2, 4.2), barrel.CFrame * CFrame.new(4.6, 0, 0), dark).Parent =
		model
	return model
end

local function newObstaclePart()
	local part = Instance.new("Part")
	part.Name = "Obstacle"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Material = Enum.Material.SmoothPlastic
	local mesh = Instance.new("SpecialMesh")
	mesh.Name = "Shape"
	mesh.Parent = part
	-- etages voxel (obstacles Voxel = true : termitiere en escalier) ; invisibles pour les autres obstacles
	for _, name in ipairs({ "Tier1", "Tier2" }) do
		local tier = Instance.new("Part")
		tier.Name = name
		tier.Anchored = true
		tier.CanCollide = false
		tier.CanQuery = false
		tier.CanTouch = false
		tier.Material = Enum.Material.SmoothPlastic
		tier.Transparency = 1
		tier.Size = Vector3.new(1, 1, 1)
		tier.Parent = part
	end
	return part
end

-- Caisse d'argent (D11) : boite de bois cerclee d'or, purement visuelle (aucune collision : CanCollide = false, la
-- detection est faite par le serveur a la proximite). Retiree de la scene quand elle est ramassee.
local function newCratePart()
	local model = Instance.new("Model")
	model.Name = "MoneyCrate"
	local box = Instance.new("Part")
	box.Name = "Box"
	box.Size = Vector3.new(3.4, 2.8, 3.4)
	box.Anchored = true
	box.CanCollide = false
	box.CanQuery = false
	box.CanTouch = false
	box.Material = Enum.Material.WoodPlanks
	box.Color = Color3.fromRGB(150, 98, 52)
	box.CFrame = CFrame.new(0, 0, 0)
	box.Parent = model
	local band = Instance.new("Part")
	band.Name = "GoldBand"
	band.Size = Vector3.new(3.7, 0.7, 3.7)
	band.Anchored = true
	band.CanCollide = false
	band.CanQuery = false
	band.CanTouch = false
	band.Material = Enum.Material.Neon
	band.Color = Color3.fromRGB(255, 210, 0)
	band.CFrame = CFrame.new(0, 0.6, 0)
	band.Parent = model
	return model
end

local CANNON_TARGET = 12 -- studs : longueur cible du modele de canon

local function newGroundPart()
	local ground = Instance.new("Part")
	ground.Name = "Ground"
	ground.Anchored = true
	ground.Material = Enum.Material.Grass
	ground.TopSurface = Enum.SurfaceType.Smooth
	ground.Size = Vector3.new(GameConfig.GroundWidth, 1, L)
	return ground
end

local initTrack

function Track.new(player, slotIndex, parentFolder)
	local self = setmetatable({}, Track)
	self.Player = player
	self.Origin = Vector3.new(slotIndex * GameConfig.TrackSpacingX, 0, 0)
	self.Folder = Instance.new("Folder")
	self.Folder.Name = tostring(player.UserId)
	self.Folder.Parent = parentFolder
	-- Audit D2 : une erreur pendant la construction (canon, premiers segments) ne laisse aucun dossier orphelin.
	local ok, err = pcall(initTrack, self, player)
	if not ok then
		pcall(function()
			self.Folder:Destroy()
		end)
		error(err, 0)
	end
	return self
end

initTrack = function(self, player)
	self.Slots = {}
	self.Generator = nil
	-- Taille : le FBX importe peut etre bien trop grand (la « Plateforme » du canon recouvrait toute la piste et la camera de
	-- dessus ne voyait qu'un aplat beige : RenderDiag verdict=OCCLUDED_BY struct_cannon_base.Plateforme, GIANT_PART). Garde-fou
	-- unique (AssetGauge, famille Structure) : ramene a CANNON_TARGET studs de long, pivot au centre-bas, decor fantome ;
	-- hors gabarit (x0,5..x1,3 de la cible apres mise a l'echelle) => canon procedural.
	local approved = AssetLoader.guard(AssetLoader.clone(Assets.Cannon), "Structure", {
		Id = Assets.Cannon,
		Target = CANNON_TARGET,
		Gauge = { CANNON_TARGET * 0.5, CANNON_TARGET * 1.3 },
	})
	if approved then
		approved:PivotTo(CFrame.new(self.Origin + Vector3.new(0, 0, 6)))
		self.Cannon = approved
	else
		self.Cannon = buildCannon(self.Origin)
	end
	self.Cannon.Parent = self.Folder
	-- Le client construit le decor (SceneryClient) a partir de ces attributs : origine de la piste, graine, zones de la course.
	player:SetAttribute("TrackOriginX", self.Origin.X)
	self.Owned = {} -- ensemble { [idVariante] = true } des variantes possedees
	self.Best = 0 -- meilleur record (fait monter la rarete des apparitions)
	self.Seed = player.UserId
	self:Reset(os.time() + player.UserId)
end

local function hideSlot(slot)
	for _, part in ipairs(slot.Obstacles) do
		part.Parent = nil
	end
	for _, part in ipairs(slot.Crates) do
		part.Parent = nil
	end
	for model in slot.AnimalCache:each() do
		model.Parent = nil
	end
end

local function material(name)
	local ok, value = pcall(function()
		return Enum.Material[name]
	end)
	return ok and value or Enum.Material.SmoothPlastic
end

-- Aides de lisibilite (retours3, ObstacleLook) : liseré clair sur l'arete superieure avant (Tier1, DANS la boite de
-- collision) et ombre de pied sombre a plat (Tier2). Aucune collision, aucune requete (CanQuery = false des la creation).
local function styleAids(o, origin, look, cylinder, tier1, tier2)
	local aids = ObstacleLook.aids(o, cylinder)
	local function place(part, spec, color)
		part.Size = Vector3.new(spec.Size[1], spec.Size[2], spec.Size[3])
		part.CFrame = CFrame.new(origin + Vector3.new(spec.Pos[1], spec.Pos[2], spec.Pos[3]))
		part.Color = rgb(color)
		part.Transparency = 0
	end
	place(tier1, aids.Rim, look.Rim)
	tier1.Material = Enum.Material.SmoothPlastic
	place(tier2, aids.Foot, look.Foot)
	tier2.Material = Enum.Material.SmoothPlastic
	tier2.Transparency = ObstacleLook.FootAlpha
	tier2.CastShadow = false
end

local function styleObstacle(part, o, origin)
	local kind = GameConfig.Obstacles[o.Zone][o.Kind]
	-- palette dediee par ile (corps sombre de teinte opposee au sol), matiere Slate des pierres ; repli = GameConfig
	local look = ObstacleLook.get(o.Zone, o.Kind, kind)
	local mesh = part:FindFirstChild("Shape")
	mesh.MeshType = MESHES[look.Mesh] or Enum.MeshType.Brick
	part.Color = rgb(look.Body)
	part.Material = material(look.Material)
	local base = CFrame.new(origin + Vector3.new(o.X, o.H / 2, o.Z))
	local tier1, tier2 = part:FindFirstChild("Tier1"), part:FindFirstChild("Tier2")
	if tier1 and tier2 then
		tier1.Transparency, tier2.Transparency = 1, 1
		tier1.Material, tier2.Material = part.Material, part.Material
		tier2.CastShadow = true
	end
	if kind.Voxel and tier1 and tier2 then
		-- termitiere voxel : base (45 % de la hauteur) puis deux etages plus etroits et decales ; la collision reste
		-- celle des donnees (W x D x H), pas celle des pieces
		local h1, h2, h3 = o.H * 0.45, o.H * 0.33, o.H * 0.22
		local floorY = origin.Y
		part.Size = Vector3.new(o.W, h1, o.D)
		part.CFrame = CFrame.new(origin + Vector3.new(o.X, h1 / 2, o.Z))
		tier1.Size = Vector3.new(o.W * 0.62, h2, o.D * 0.75)
		tier1.CFrame = CFrame.new(origin.X + o.X + o.W * 0.1, floorY + h1 + h2 / 2, origin.Z + o.Z + o.D * 0.05)
		tier2.Size = Vector3.new(o.W * 0.32, h3, o.D * 0.5)
		tier2.CFrame = CFrame.new(origin.X + o.X + o.W * 0.2, floorY + h1 + h2 + h3 / 2, origin.Z + o.Z + o.D * 0.1)
		local shade = part.Color:Lerp(Color3.new(0, 0, 0), 0.08)
		tier1.Color, tier2.Color = shade, part.Color
		tier1.Transparency, tier2.Transparency = 0, 0
	elseif kind.Tree and tier1 and tier2 then
		-- acacia (refonte B, R8) : couronne plate verte (piece principale, largeur = emprise W de collision) + tronc etroit ;
		-- la collision reste celle des donnees (W x D x H)
		local trunkH = o.H * 0.62
		local canopy = look.Accent or { 96, 140, 60 }
		local green = Color3.fromRGB(canopy[1], canopy[2], canopy[3])
		part.Color = green
		part.Size = Vector3.new(o.W, o.H * 0.24, o.D)
		part.CFrame = CFrame.new(origin + Vector3.new(o.X, trunkH + o.H * 0.12, o.Z))
		tier1.Size = Vector3.new(o.W * 0.3, trunkH, o.D * 0.3)
		tier1.CFrame = CFrame.new(origin + Vector3.new(o.X, trunkH / 2, o.Z))
		tier2.Size = Vector3.new(o.W * 0.7, o.H * 0.14, o.D * 0.7)
		tier2.CFrame = CFrame.new(origin + Vector3.new(o.X + o.W * 0.1, trunkH + o.H * 0.31, o.Z - o.D * 0.1))
		tier1.Color, tier2.Color = rgb(look.Body), green:Lerp(Color3.new(1, 1, 1), 0.08)
		tier1.Transparency, tier2.Transparency = 0, 0
	elseif look.Mesh == "CylinderX" then
		part.Size = Vector3.new(o.H, o.W, o.H)
		part.CFrame = base * CFrame.Angles(0, 0, math.pi / 2)
		if look.Aids and tier1 and tier2 then
			styleAids(o, origin, look, true, tier1, tier2)
		end
	else
		part.Size = Vector3.new(o.W, o.H, o.D)
		part.CFrame = base
		if look.Aids and tier1 and tier2 then
			styleAids(o, origin, look, false, tier1, tier2)
		end
	end
end

-- Place un animal sauvage dans un segment : variante tiree selon la progression (distance + record), les variantes
-- possedees etant proposees plus souvent. Un modele par (variante, rang) : deux animaux jamais sur le meme modele.
local function addAnimal(self, slot, seg, a, i)
	a.Taken = false
	a.X0 = a.X0 or a.X -- position de segment (reapparition : retour a cette position)
	a.Slot = slot
	local progress = Variants.progress(-seg.StartZ, self.Best, GameConfig, self.VariantLevel)
	local variant = a.Variant
		or Variants.pick(
			a.Name,
			Variants.roll(self.Seed, seg.Index, i),
			progress,
			self.Owned,
			GameConfig,
			self.VariantPerks and self.VariantPerks[a.Name] or nil, -- avantage d'habitat (RareMult, variante rare en plus)
			-- v95 / equilibrage v112 (T2) : variantes limitees tant que le joueur debute ; en palier "intro", la premiere
			-- variante d'une espece n'apparait que 600 m apres l'espece dans la course (une nouveaute a la fois)
			Variants.gateAt(
				self.VariantGate,
				-(seg.StartZ + seg.EndZ) / 2,
				SpawnProgression.entry(a.Name).MinDist,
				GameConfig
			)
		)
	a.Variant = variant
	a.Index = seg.Index * 100 + i -- identifiant stable de l'animal dans la partie (graine de comportement)
	-- fluidite (C) : cle de cache = variante + RANG de cette variante dans le segment (et non plus l'indice de l'animal) :
	-- un 2e buffle de base reprend le modele du 2e buffle de base d'avant ; avant, chaque nouvel ordre d'especes clonait un
	-- modele neuf en pleine course (~0,3 modele / s, micro-saccades). Deux animaux d'un slot ne partagent jamais un modele.
	slot.Ranks = slot.Ranks or {}
	local rank = (slot.Ranks[variant.Id] or 0) + 1
	slot.Ranks[variant.Id] = rank
	local key = variant.Id .. ":" .. rank
	a.CacheKey = key
	local model = slot.AnimalCache:get(key)
	if not model then
		local color = GameConfig.Variants.RarityColors[variant.Rarity]
		local approvedId = Assets.Animals[a.Name]
		-- garde-fou unique (audit final E5) : pcall interne, pivot centre-bas, hauteur AnimalHeight (>= 2,8), longueur
		-- <= 11,5 studs (troupeaux a MinSpacing 7), physique fantome ; hors gabarit => forme procedurale (un warn par id)
		local approved = approvedId
			and AssetLoader.guard(AssetLoader.clone(approvedId), "Animal", {
				Id = approvedId,
				Target = Assets.AnimalHeight[a.Name] or 6,
			})
		if approved then
			approved.Name = a.Name
			-- membres articules (Motor6D) : en cas d'echec le modele reste rigide, comme avant
			pcall(AnimalRig.build, approved, a.Name)
			approved:SetAttribute("AnimalName", a.Name)
			approved:SetAttribute("VariantId", variant.Id)
			approved:SetAttribute("Rarity", variant.Rarity)
			-- variante visible (retour v95 R9) : palette par piece (modeles V5), sinon recoloration generique (R23)
			pcall(AssetLoader.applyVariant, approved, a.Name, variant)
			model = approved
		else
			-- repli : forme procedurale (une espece sans forme propre prend la forme de son archetype, nom conserve)
			local shape = AssetGauge.shapeFor(a.Name, SeatPose.archetypeOf(a.Name), ModelFactory.hasSpecies)
			model = ModelFactory.buildAnimal(
				shape,
				AnimalConfig.Animals[a.Name],
				Variants.readable(variant), -- fluidite (A) : jamais de silhouette noire illisible (Manchot, Toucan...)
				Color3.fromRGB(color[1], color[2], color[3])
			)
			model:SetAttribute("AnimalName", a.Name)
			pcall(AssetLoader.markVariant, model, variant) -- eclat dore / palette (couleurs deja celles de la variante)
		end
		slot.AnimalCache:put(key, model)
	end
	model:PivotTo(CFrame.new(self.Origin + Vector3.new(a.X, 0, a.Z)))
	model.Parent = slot.Folder
	a.Model = model
	-- fluidite (C) : le client (WildView) affiche l'animal a partir de ses instantanes ; premier instantane a l'arret
	a.Sync = nil
	CollectionService:AddTag(model, WildSync.Tag)
	model:SetAttribute(WildSync.Attr.Pos, self.Origin + Vector3.new(a.X, 0, a.Z))
	model:SetAttribute(WildSync.Attr.Vel, Vector3.new(0, 0, 0))
end

-- Modeles des animaux du segment pose dans ce slot (jamais evinces : en scene ou references par le segment).
local function liveModels(slot)
	local keep = {}
	if slot.Seg then
		for _, a in ipairs(slot.Seg.Animals) do
			if a.Model then
				keep[a.Model] = true
			end
		end
	end
	return keep
end

local function trimAnimals(slot)
	slot.AnimalCache:trim(liveModels(slot))
end

local function populate(self, slot, seg)
	hideSlot(slot)
	slot.Seg = seg
	slot.Ranks = {} -- rang de chaque variante dans ce segment (cle de cache des modeles)

	-- sol propre au biome : couleur de base et materiau par zone (le decor, les patches et le chemin sont poses cote client)
	slot.Ground.Color =
		rgb(Scenery.Biomes[seg.Zone] and Scenery.Biomes[seg.Zone].Ground.Base or GameConfig.ZoneColors[seg.Zone])
	local okMaterial, material = pcall(function()
		return Enum.Material[GameConfig.ZoneMaterials[seg.Zone] or "Grass"]
	end)
	slot.Ground.Material = okMaterial and material or Enum.Material.Grass
	slot.Ground.CFrame = CFrame.new(self.Origin + Vector3.new(0, -0.5, seg.StartZ - L / 2))
	slot.Ground.Parent = slot.Folder

	for i, o in ipairs(seg.Obstacles) do
		o.Zone = seg.Zone
		o.Destroyed = false
		local part = slot.Obstacles[i]
		if not part then
			part = newObstaclePart()
			slot.Obstacles[i] = part
		end
		styleObstacle(part, o, self.Origin)
		part.Parent = slot.Folder
		o.Part = part
	end

	for i, c in ipairs(seg.Crates) do
		c.Taken = false
		local part = slot.Crates[i]
		if not part then
			part = newCratePart()
			slot.Crates[i] = part
		end
		part:PivotTo(CFrame.new(self.Origin + Vector3.new(c.X, c.Y, c.Z)) * CFrame.Angles(0, (i % 5) * 0.3, 0))
		part.Parent = slot.Folder
		c.Part = part
	end

	for i, a in ipairs(seg.Animals) do
		addAnimal(self, slot, seg, a, i)
	end
	trimAnimals(slot)
end

local function newSlot(self)
	local slot = {
		Seg = nil,
		Folder = Instance.new("Folder"),
		Ground = newGroundPart(),
		Obstacles = {},
		Crates = {},
		AnimalCache = ModelCache.new(Track.ANIMAL_CACHE_PER_SLOT),
	}
	slot.Folder.Name = "Segment"
	slot.Folder.Parent = self.Folder
	return slot
end

-- Nouvelle partie : regenere depuis l'index 0 en reutilisant les instances existantes.
-- Animal scripte (tutoriel) : place dans le segment vivant qui contient z ; extra = { Still, Variant, Tutorial... } fusionne
-- AVANT la pose (variante imposee, animal immobile). Retourne le spec ou nil si aucun segment vivant ne couvre z.
function Track:PlaceScripted(name, x, z, extra)
	for _, slot in ipairs(self.Slots) do
		local seg = slot.Seg
		if seg and z <= seg.StartZ and z > seg.EndZ then
			local spec = { Name = name, X = x, Z = z }
			for k, v in pairs(extra or {}) do
				spec[k] = v
			end
			table.insert(seg.Animals, spec)
			addAnimal(self, slot, seg, spec, #seg.Animals)
			trimAnimals(slot)
			return spec
		end
	end
	return nil
end

-- Monture de renfort (combat de boss) : animal ajoute dans le segment vivant qui contient z (repere piste).
function Track:PlaceReinforcement(name, x, z)
	for _, slot in ipairs(self.Slots) do
		local seg = slot.Seg
		if seg and z <= seg.StartZ and z > seg.EndZ then
			local spec = { Name = name, X = x, Z = z, Reinforcement = true }
			table.insert(seg.Animals, spec)
			addAnimal(self, slot, seg, spec, #seg.Animals)
			trimAnimals(slot)
			return spec
		end
	end
	return nil
end

-- perks (optionnel) : avantages d'habitat du joueur { [espece] = effets } (PerkRuntime.fromState) ; seuls RareMult et
-- ExtraRareVariantId changent le tirage des variantes ; sans perks, tirage identique a l'ancien.
-- variantGate (optionnel, v95 R9) : { Gate = "intro" | nil, Level = niveau d'exploration } (Progress.variantGate).
function Track:SetContext(ownedList, best, perks, variantGate)
	self.VariantPerks = {}
	for id, perk in pairs(perks or {}) do
		self.VariantPerks[id] = PerkRuntime.variantPerk(perk)
	end
	local owned = {}
	for _, id in ipairs(ownedList or {}) do
		owned[id] = true
	end
	self.Owned = owned
	-- fluidite (B) : especes deja capturees (une seule espece nouvelle visible a la fois, Spawner.CONFIG.NewSpacing)
	local known = {}
	for id in pairs(owned) do
		local v = Variants.get(id)
		if v then
			known[v.Species] = true
		end
	end
	self.Known = known
	self.Best = best or 0
	self.VariantGate = type(variantGate) == "table" and variantGate.Gate or nil
	self.VariantLevel = type(variantGate) == "table" and variantGate.Level or nil
end

-- cfg : configuration de course du joueur (zones ouvertes, voir Access.config) ; GameConfig par defaut.
-- generator (optionnel) : generateur de piste scripte (course de tutoriel : TutorialCourse.newGenerator) a la place de celui de Segments.
function Track:Reset(seed, weights, cfg, generator)
	self.Seed = seed
	self.Generator = generator
		or Segments.newGenerator(seed, AnimalConfig.Animals, cfg or GameConfig, weights, { Known = self.Known })
	-- decor client : mur transversal qui ferme la plaine apres l'arrivee d'une course scriptee (tutoriel) ; 0 = aucun
	self.Player:SetAttribute("RunCourseEnd", generator and generator.CourseEnd or 0)
	self.Player:SetAttribute("RunSeed", seed)
	self.Player:SetAttribute("RunZones", table.concat((cfg or GameConfig).Zones, ","))
	for _, slot in ipairs(self.Slots) do
		hideSlot(slot)
		slot.Seg = nil
	end
	self.LastT = nil
	self:Update(0)
end

-- Un segment derriere le joueur garde son emplacement tant qu'un de ses animaux (qui courent vers l'avant, WildMotion) est
-- encore devant ou au niveau du cavalier : un animal ne disparait jamais sous ses yeux. Il est libere des que le cavalier
-- l'a depasse (rattrapage a >= 70 % de sa vitesse : quelques dixiemes de seconde) ; le budget reste l'anneau (40 modeles).
local function animalsAhead(slot, z)
	for _, a in ipairs(slot.Seg.Animals) do
		if not a.Taken and a.Model and a.Z < z + 10 then
			return true
		end
	end
	return false
end

-- Genere/recycle les segments necessaires pour la position Z (repere piste).
function Track:Update(z)
	local cur = Segments.indexAt(z, GameConfig)
	local gen = self.Generator
	-- audit final E6 : anneau = segments vivants (cur - SegmentsBehind .. cur + SegmentsAhead) = 5 emplacements ; le 6e
	-- (ancien « + 1 ») n'etait jamais necessaire et portait le budget a 48 modeles. Budget : MaxPerSegment x 5 = 40.
	local ring = Segments.ringSize(GameConfig)
	for _ = 1, Segments.needed(cur, gen.Index, GameConfig) do
		local target
		for _, slot in ipairs(self.Slots) do
			if slot.Seg == nil or (Segments.isStale(slot.Seg.Index, cur, GameConfig) and not animalsAhead(slot, z)) then
				target = slot
				break
			end
		end
		if not target then
			if #self.Slots >= ring then
				break
			end
			target = newSlot(self)
			table.insert(self.Slots, target)
		end
		populate(self, target, gen:Next())
	end
end

-- Segments vivants (lecture seule) : pour collisions, pieces, animaux.
function Track:LiveSegments()
	local out = {}
	for _, slot in ipairs(self.Slots) do
		if slot.Seg then
			table.insert(out, slot.Seg)
		end
	end
	return out
end

-- Mouvement des animaux sauvages (refonte B, R2/R3) : WildMotion. Tous courent EN PERMANENCE dans le sens du joueur a 20-45 %
-- de sa vitesse (frac par individu), avec une derive laterale douce ; aucune reaction au joueur (ni fuite, ni esquive, ni
-- charge) : px / pz ne sont plus lus que pour le budget (rien a animer derriere le cavalier). Les oiseaux volent (altitude
-- 10-16, tangage, traversee en diagonale) avec une ombre au sol. Cout borne : <= 40 animaux (anneau x MaxPerSegment),
-- separation O(n^2) sur ces 40. playerSpeed : vitesse du cavalier (studs/s).
local SHADOW_NAME = "WRShadow"

local function shadowOf(model)
	local shadow = model:FindFirstChild(SHADOW_NAME)
	if not shadow then
		shadow = Instance.new("Part")
		shadow.Name = SHADOW_NAME
		shadow.Anchored = true
		shadow.CanCollide = false
		shadow.CanQuery = false
		shadow.CanTouch = false
		shadow.CastShadow = false
		shadow.Material = Enum.Material.SmoothPlastic
		shadow.Color = Color3.fromRGB(40, 36, 30)
		shadow.Transparency = 0.55
		shadow.Shape = Enum.PartType.Cylinder
		shadow.Size = Vector3.new(0.1, 4.5, 4.5)
		shadow.Parent = model
	end
	return shadow
end

function Track:Animate(t, px, pz, dt, playerSpeed, distance)
	local step = self.LastT and math.min(t - self.LastT, 0.1) or 0
	self.LastT = t
	local speed = playerSpeed or 0
	local boost = WildMotion.earlyBoost(distance) -- retours v103 : sauvages plus vifs au depart (x1,25 -> x1 a 400 m, WildMotion.CONFIG)
	local moving = {}
	for _, slot in ipairs(self.Slots) do
		local seg = slot.Seg
		if seg then
			for _, a in ipairs(seg.Animals) do
				if not a.Taken and a.Model and a.Still then
					-- animal immobile (tutoriel) : un seul instantane a sa place (plus de PivotTo a chaque image)
					if a.StillX ~= a.X or a.StillZ ~= a.Z then
						a.StillX, a.StillZ = a.X, a.Z
						a.Model:SetAttribute(WildSync.Attr.Pos, self.Origin + Vector3.new(a.X, 0, a.Z))
						a.Model:SetAttribute(WildSync.Attr.Vel, Vector3.new(0, 0, 0))
					end
				elseif not a.Taken and a.Model then
					if not a.BState then
						local def = AnimalConfig.Animals[a.Name]
						local seed = Behaviour.seedFor(self.Seed, a.Index or 0, a.Name)
						a.BState = WildMotion.newState(seed, a.X, a.Z, {
							GroupSeed = a.Group and Behaviour.seedFor(self.Seed, seg.Index * 100 + a.Group, "G") or nil,
							Species = a.Name, -- allure propre a l'espece (WildMotion.SpeciesBand, retours v98 S10)
							SpeedRatio = def and def.Speed and def.Speed / 40 or 1,
							Flyer = SpawnProgression.isFlyer(a.Name),
							-- corps a l'echelle de l'espece (= Rules.bodyScale) : evitement des obstacles (equilibrage T7)
							Scale = def and def.RideHeight and math.clamp(
								def.RideHeight / GameConfig.Hitbox.ReferenceRideHeight,
								GameConfig.Hitbox.ScaleMin,
								GameConfig.Hitbox.ScaleMax
							) or 1,
						})
					end
					a.BState.x, a.BState.z = a.X, a.Z -- position imposee ailleurs (aimant d'habitat, reapparition)
					table.insert(moving, a)
				end
			end
		end
	end
	local states = {}
	for i, a in ipairs(moving) do
		states[i] = a.BState
	end
	local caps = WildMotion.caps(states, speed, boost)
	for _, a in ipairs(moving) do
		local st = a.BState
		-- obstacles proches, segments voisins compris : de 20 studs derriere a l'anticipation de WildMotion devant (T7)
		local near = {}
		local reach = WildMotion.CONFIG.AvoidAhead + WildMotion.CONFIG.AvoidTime * math.max(st.speed or 0, speed) + 20
		for _, slot in ipairs(self.Slots) do
			local seg = slot.Seg
			if seg and st.z <= seg.StartZ + 20 and st.z > seg.EndZ - reach then
				for _, o in ipairs(seg.Obstacles) do
					if o.Z - st.z < 20 and st.z - o.Z < reach then
						table.insert(near, o)
					end
				end
			end
		end
		local bx, bz, by = st.x, st.z, st.flyer and st.alt or 0 -- avant le pas (apres un eventuel deplacement impose)
		WildMotion.step(st, step, speed, near, caps[st], boost)
		a.X, a.Z = st.x, st.z
		-- fluidite (C) : plus de PivotTo serveur a chaque image (replique a ~20 Hz sans interpolation : saccades) ; le
		-- serveur publie position + vitesse (WildSync, ~10 Hz) et le client (WildView) avance, oriente et incline l'animal
		-- (cap = vitesse laterale, tangage des oiseaux = vitesse verticale) et pose l'ombre des oiseaux a chaque image.
		local y = st.flyer and st.alt or 0
		-- vitesse du PAS seul (un deplacement impose : aimant, reapparition, n'est pas une vitesse : le client saute)
		local vx, vy, vz = 0, 0, 0
		if step > 0 then
			vx, vy, vz = (st.x - bx) / step, (y - by) / step, (st.z - bz) / step
		end
		if st.flyer and not a.Model:FindFirstChild(SHADOW_NAME) then
			shadowOf(a.Model).CFrame = CFrame.new(self.Origin + Vector3.new(a.X, 0.06, a.Z))
				* CFrame.Angles(0, 0, math.pi / 2)
		end
		if WildSync.due(a.Sync, t, vx, vy, vz) then
			a.Sync = WildSync.sent(a.Sync, t, vx, vy, vz)
			a.Model:SetAttribute(WildSync.Attr.Pos, self.Origin + Vector3.new(a.X, y, a.Z))
			a.Model:SetAttribute(WildSync.Attr.Vel, Vector3.new(vx, vy, vz))
		end
		if a.Model:GetAttribute("AnimSpecies") then
			-- cadence = vitesse reelle (mise a l'echelle des sauvages : 24 studs/s = 1) ; lent = marche, sinon course
			AnimalRig.setState(a.Model, st.speed < 6 and "walk" or "run", math.clamp(st.speed / 24, 0, 1))
		end
	end
end

function Track:WorldPosition(x, y, z)
	return self.Origin + Vector3.new(x, y, z)
end

function Track:HideObstacle(o)
	o.Destroyed = true
	if o.Part then
		o.HomeParent = o.Part.Parent -- pour la reapparition
		o.Part.Parent = nil
	end
end

-- Reapparition : remet un obstacle detruit a sa place de segment.
function Track:RestoreObstacle(o)
	if o.Destroyed then
		o.Destroyed = false
		if o.Part and o.HomeParent then
			o.Part.Parent = o.HomeParent
		end
	end
end

-- Reapparition : ramene un animal sauvage (non capture) a sa position de segment, sans relancer son comportement.
function Track:ResetWildAnimal(a)
	if not a.Taken and a.X0 then
		a.X = a.X0
		a.BState = nil
	end
end

function Track:TakeCrate(c)
	c.Taken = true
	if c.Part then
		c.Part.Parent = nil
	end
end

function Track:TakeAnimal(a)
	a.Taken = true
	if a.Model then
		a.Model.Parent = nil
	end
end

-- Fin de course (audit D5) : detruit les modeles d'animaux gardes hors scene ; ceux des segments poses restent.
function Track:PurgeUnused()
	for _, slot in ipairs(self.Slots) do
		slot.AnimalCache:purge(liveModels(slot))
	end
end

-- Nombre total de modeles d'animaux gardes (tous slots).
function Track:CachedAnimals()
	local n = 0
	for _, slot in ipairs(self.Slots) do
		n += slot.AnimalCache:count()
	end
	return n
end

function Track:Destroy()
	for _, slot in ipairs(self.Slots) do
		slot.AnimalCache:clear()
	end
	self.Folder:Destroy()
	self.Slots = {}
end

return Track
