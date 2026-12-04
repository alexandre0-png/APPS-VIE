-- Track : piste privee d'un joueur, faite d'un anneau de segments RECYCLES (Segments) ; instances reutilisees.
-- Coordonnees des segments = repere piste (X relatif, Z negatif vers l'avant) ; Origin decale la piste dans le monde.
-- Les donnees de jeu (obstacles, pieces, animaux) restent dans les tables du segment : les collisions n'utilisent
-- aucune instance. Les Parts ne sont que l'affichage ; un objet pris/detruit est simplement retire de la scene.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local AnimalConfig = require(WildRush:WaitForChild("AnimalConfig"))
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local Segments = require(WildRush:WaitForChild("Segments"))
local Variants = require(WildRush:WaitForChild("Variants"))
local ModelFactory = require(script.Parent:WaitForChild("ModelFactory"))

local L = GameConfig.SegmentLength

local Track = {}
Track.__index = Track

local function rgb(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end

local MESHES = {
	Brick = Enum.MeshType.Brick,
	Sphere = Enum.MeshType.Sphere,
	CylinderX = Enum.MeshType.Cylinder,
}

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
	return part
end

local function newCoinPart()
	local coin = Instance.new("Part")
	coin.Name = "Coin"
	coin.Shape = Enum.PartType.Cylinder
	coin.Size = Vector3.new(0.4, 2, 2)
	coin.Anchored = true
	coin.CanCollide = false
	coin.CanQuery = false
	coin.CanTouch = false
	coin.Material = Enum.Material.Neon
	coin.Color = Color3.fromRGB(255, 210, 0)
	return coin
end

local function newGroundPart()
	local ground = Instance.new("Part")
	ground.Name = "Ground"
	ground.Anchored = true
	ground.Material = Enum.Material.Grass
	ground.TopSurface = Enum.SurfaceType.Smooth
	ground.Size = Vector3.new(GameConfig.GroundWidth, 1, L)
	return ground
end

function Track.new(player, slotIndex, parentFolder)
	local self = setmetatable({}, Track)
	self.Player = player
	self.Origin = Vector3.new(slotIndex * GameConfig.TrackSpacingX, 0, 0)
	self.Folder = Instance.new("Folder")
	self.Folder.Name = tostring(player.UserId)
	self.Folder.Parent = parentFolder
	self.Slots = {}
	self.Generator = nil
	self.Owned = {} -- ensemble { [idVariante] = true } des variantes possedees
	self.Best = 0 -- meilleur record (fait monter la rarete des apparitions)
	self.Seed = player.UserId
	self:Reset(os.time() + player.UserId)
	return self
end

local function hideSlot(slot)
	for _, part in ipairs(slot.Obstacles) do
		part.Parent = nil
	end
	for _, part in ipairs(slot.Coins) do
		part.Parent = nil
	end
	for _, model in pairs(slot.AnimalCache) do
		model.Parent = nil
	end
end

local function styleObstacle(part, o, origin)
	local kind = GameConfig.Obstacles[o.Zone][o.Kind]
	local mesh = part:FindFirstChild("Shape")
	mesh.MeshType = MESHES[kind.Mesh] or Enum.MeshType.Brick
	part.Color = rgb(kind.Color)
	local base = CFrame.new(origin + Vector3.new(o.X, o.H / 2, o.Z))
	if kind.Mesh == "CylinderX" then
		part.Size = Vector3.new(o.H, o.W, o.H)
		part.CFrame = base * CFrame.Angles(0, 0, math.pi / 2)
	else
		part.Size = Vector3.new(o.W, o.H, o.D)
		part.CFrame = base
	end
end

local function populate(self, slot, seg)
	hideSlot(slot)
	slot.Seg = seg

	slot.Ground.Color = rgb(GameConfig.ZoneColors[seg.Zone])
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

	for i, c in ipairs(seg.Coins) do
		c.Taken = false
		local part = slot.Coins[i]
		if not part then
			part = newCoinPart()
			slot.Coins[i] = part
		end
		part.CFrame = CFrame.new(self.Origin + Vector3.new(c.X, c.Y, c.Z)) * CFrame.Angles(0, math.pi / 2, 0)
		part.Parent = slot.Folder
		c.Part = part
	end

	for i, a in ipairs(seg.Animals) do
		a.Taken = false
		a.Slot = slot
		-- variante tiree selon la progression (distance + record) ; les variantes possedees sont proposees plus souvent
		local progress = Variants.progress(-seg.StartZ, self.Best, GameConfig)
		local variant = Variants.pick(a.Name, Variants.roll(self.Seed, seg.Index, i), progress, self.Owned, GameConfig)
		a.Variant = variant
		local model = slot.AnimalCache[variant.Id]
		if not model then
			local color = GameConfig.Variants.RarityColors[variant.Rarity]
			model = ModelFactory.buildAnimal(
				a.Name,
				AnimalConfig.Animals[a.Name],
				variant,
				Color3.fromRGB(color[1], color[2], color[3])
			)
			slot.AnimalCache[variant.Id] = model
		end
		model:PivotTo(CFrame.new(self.Origin + Vector3.new(a.X, 0, a.Z)))
		model.Parent = slot.Folder
		a.Model = model
	end
end

local function newSlot(self)
	local slot = {
		Seg = nil,
		Folder = Instance.new("Folder"),
		Ground = newGroundPart(),
		Obstacles = {},
		Coins = {},
		AnimalCache = {},
	}
	slot.Folder.Name = "Segment"
	slot.Folder.Parent = self.Folder
	return slot
end

-- Nouvelle partie : regenere depuis l'index 0 en reutilisant les instances existantes.
function Track:SetContext(ownedList, best)
	local owned = {}
	for _, id in ipairs(ownedList or {}) do
		owned[id] = true
	end
	self.Owned = owned
	self.Best = best or 0
end

function Track:Reset(seed)
	self.Seed = seed
	self.Generator = Segments.newGenerator(seed, AnimalConfig.Animals, GameConfig)
	for _, slot in ipairs(self.Slots) do
		hideSlot(slot)
		slot.Seg = nil
	end
	self:Update(0)
end

-- Genere/recycle les segments necessaires pour la position Z (repere piste).
function Track:Update(z)
	local cur = Segments.indexAt(z, GameConfig)
	local gen = self.Generator
	local ring = Segments.ringSize(GameConfig) + 1
	for _ = 1, Segments.needed(cur, gen.Index, GameConfig) do
		local target
		for _, slot in ipairs(self.Slots) do
			if slot.Seg == nil or Segments.isStale(slot.Seg.Index, cur, GameConfig) then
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

function Track:WorldPosition(x, y, z)
	return self.Origin + Vector3.new(x, y, z)
end

function Track:HideObstacle(o)
	o.Destroyed = true
	if o.Part then
		o.Part.Parent = nil
	end
end

function Track:TakeCoin(c)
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

-- Retire l'animal sauvage de l'anneau (il suit alors le joueur pendant l'apprivoisement) : le modele
-- n'appartient plus au segment, qui peut etre recycle sans l'emporter. Retourne le modele.
function Track:DetachAnimal(a)
	local model = a.Model
	if a.Slot and a.Variant and a.Slot.AnimalCache[a.Variant.Id] == model then
		a.Slot.AnimalCache[a.Variant.Id] = nil
	end
	a.Model = nil
	a.Taken = true
	return model
end

function Track:Destroy()
	self.Folder:Destroy()
	self.Slots = {}
end

return Track
