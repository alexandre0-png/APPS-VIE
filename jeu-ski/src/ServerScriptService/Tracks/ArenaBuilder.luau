--!strict
-- ArenaBuilder : construit le décor des arènes de bataille (Workspace.BattleArenas.<id>) à partir de Config/Arenas.
-- Abris de neige, repères de forts/colline, plots d'apparition, zone « sans glisse » (tag NoGlide, comme SnowBattle). Le terrain
-- (plateau plat) est écrit par MountainBuilder. Positions de jeu = Config/Arenas (Compétitions) : ces parts ne portent aucune logique.
-- NON TESTÉ DANS STUDIO.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local Arenas = require(Config:WaitForChild("Arenas")) :: any
local World = require(Config:WaitForChild("World")) :: any
local Limits = require(Config:WaitForChild("Limits")) :: any
local Competitions = require(Config:WaitForChild("Competitions")) :: any
local ArenaKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArenaKit")) :: any

local ArenaBuilder = {}

local TEAM_COLOR = { [1] = Color3.fromRGB(60, 120, 230), [2] = Color3.fromRGB(220, 70, 60) }

local function part(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, parent: Instance, solid: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = solid
	p.CanQuery = solid -- les abris arrêtent les boules de neige (raycast décor de BattleCore)
	p.CanTouch = false
	p.CastShadow = solid
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Parent = parent
	return p
end

function ArenaBuilder.build(arena: any): Model
	local errs = ArenaKit.validate(arena, World, Competitions)
	assert(#errs == 0, "arène invalide :\n" .. table.concat(errs, "\n"))
	local plain
	for _, p in ipairs(World.plains) do
		if p.id == arena.plain then
			plain = p
		end
	end

	local folder = Workspace:FindFirstChild("BattleArenas")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "BattleArenas"
		folder.Parent = Workspace
	end
	local old = folder:FindFirstChild(arena.id)
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = arena.id -- SnowBattle retrouve l'arène par ce nom pour la taguer NoGlide
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	model:SetAttribute("ArenaId", arena.id)
	model.Parent = folder

	-- Zone sans glisse couvrant tout le plateau (+ marge) : limite de vitesse « à pied », pas de retour au départ de glisse.
	local ng =
		part("NoGlideZone", Vector3.new(plain.halfX * 2 + 20, 60, plain.halfZ * 2 + 20), CFrame.new(plain.cx, plain.y + 22, plain.cz), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, model, false)
	ng.Transparency = 1
	CollectionService:AddTag(ng, Limits.NoGlideTag)

	-- Abris de neige
	local walls = Instance.new("Model")
	walls.Name = "Walls"
	walls.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	for _, w in ipairs(arena.walls) do
		local pos = Vector3.new(plain.cx + w.dx, plain.y + w.sy / 2, plain.cz + w.dz)
		local p = part(w.id, Vector3.new(w.sx, w.sy, w.sz), CFrame.new(pos), Color3.fromRGB(238, 244, 250), Enum.Material.Snow, walls, true)
		p:SetAttribute("PlaceholderCover", true)
		p:SetAttribute("ModelName", "Mur_Neige") -- habillé par les segments Mur_Neige_A/B (DecorSwap) ; le pavé reste la seule collision et la seule cible
		CollectionService:AddTag(p, "DecorPlaceholder")
	end
	walls.Parent = model

	-- Repères des zones (anneau de capture + mât) : couleur du camp propriétaire initial, neutre sinon.
	local zones = Instance.new("Model")
	zones.Name = "Zones"
	zones.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	for _, z in ipairs(arena.zones) do
		local r = z.radius or Competitions.Battle.Zones.DefaultRadius
		local color = TEAM_COLOR[z.initialOwner or 0] or Color3.fromRGB(240, 220, 90)
		local ring = part("Zone_" .. z.id, Vector3.new(0.4, r * 2, r * 2), CFrame.new(z.pos.X, plain.y + 0.3, z.pos.Z) * CFrame.Angles(0, 0, math.rad(90)), color, Enum.Material.Neon, zones, false)
		ring.Shape = Enum.PartType.Cylinder
		ring.Transparency = 0.75
		ring:SetAttribute("ZoneId", z.id)
		-- mât d'acier et drapeau de toile à la couleur du camp de départ (avant : une barre pleine fluo)
		local pole = part("Mat_" .. z.id, Vector3.new(0.5, 15, 0.5), CFrame.new(z.pos.X, plain.y + 7.5, z.pos.Z), Color3.fromRGB(176, 180, 186), Enum.Material.Metal, zones, false)
		local cloth = part("Drapeau_" .. z.id, Vector3.new(0.12, 4, 6.4), CFrame.new(z.pos.X, plain.y + 12.6, z.pos.Z + 3.45), color, Enum.Material.Fabric, zones, false)
		cloth:SetAttribute("ZoneId", z.id)
		pole:SetAttribute("ZoneId", z.id)
	end
	zones.Parent = model

	-- Plots d'apparition (visuels ; la position réelle vient de Config/Arenas).
	local spawns = Instance.new("Model")
	spawns.Name = "Spawns"
	spawns.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local function pad(p: any, team: number, i: number)
		local color = TEAM_COLOR[team] or Color3.fromRGB(180, 190, 200)
		local s = part(("Spawn_%d_%d"):format(team, i), Vector3.new(5, 0.3, 5), CFrame.new(p.X, plain.y + 0.2, p.Z), color, Enum.Material.SmoothPlastic, spawns, false)
		s:SetAttribute("ArenaId", arena.id)
		s:SetAttribute("Team", team)
		CollectionService:AddTag(s, "ArenaSpawn")
	end
	for i, p in ipairs(arena.spawns) do
		pad(p, 0, i)
	end
	for team, list in pairs(arena.teamSpawns) do
		for i, p in ipairs(list) do
			pad(p, team, i)
		end
	end
	spawns.Parent = model
	model:SetAttribute("Built", true)
	return model
end

function ArenaBuilder.buildAll()
	for _, a in ipairs(Arenas) do
		ArenaBuilder.build(a)
	end
end

return ArenaBuilder
