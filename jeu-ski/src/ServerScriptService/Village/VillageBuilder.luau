--!strict
-- VillageBuilder : génère la place, les bâtiments de remplacement, la gare basse de la télécabine,
-- le point d'apparition et la signalétique d'orientation, à partir de Config/Village (le terrain est écrit par MountainBuilder). Reproductible. NON TESTÉ DANS STUDIO.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local VillageKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("VillageKit")) :: any
local Village = require(Config:WaitForChild("Village")) :: any
local Lifts = require(Config:WaitForChild("Lifts")) :: any
local Limits = require(Config:WaitForChild("Limits")) :: any
local Tracks = ServerScriptService:WaitForChild("Tracks")
local SignBuilder = require(Tracks:WaitForChild("SignBuilder")) :: any

local VillageBuilder = {}

local function box(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, parent: Instance, collide: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = collide
	p.CanQuery = collide
	p.CanTouch = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Parent = parent
	return p
end

function VillageBuilder.build(): Folder
	local errs = VillageKit.validate(Village, Lifts)
	assert(#errs == 0, "village invalide :\n" .. table.concat(errs, "\n"))

	local old = Workspace:FindFirstChild("Village")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "Village"
	root.Parent = Workspace

	local c = Village.center

	local logic = Instance.new("Model")
	logic.Name = "Logic"
	logic.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	logic.Parent = root

	-- Zone sans glisse : tout le plateau est piéton (AntiExploit applique la vitesse « à pied », retour au départ refusé).
	local ng = VillageKit.noGlideBox(Village)
	local noGlide = box("NoGlideZone", Vector3.new(ng.sx, ng.sy, ng.sz), CFrame.new(ng.cx, ng.cy, ng.cz), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, logic, false)
	noGlide.Transparency = 1
	noGlide.CanCollide = false
	noGlide.CanQuery = false
	noGlide.CanTouch = false
	noGlide.CastShadow = false
	CollectionService:AddTag(noGlide, Limits.NoGlideTag)

	-- Place centrale.
	local pz = Village.plaza
	local plaza = box("Plaza", Vector3.new(pz.sizeX, 1, pz.sizeZ), CFrame.new(c.x + pz.dx, c.y + 0.5, c.z + pz.dz), Color3.fromRGB(150, 150, 156), Enum.Material.Cobblestone, logic, true)
	plaza:SetAttribute("PlaceholderPlaza", true)

	-- Point d'apparition (repli : la couche Technique peut le remplacer ou le retirer).
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "VillageSpawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(12, 1, 12)
	spawn.CFrame = CFrame.new(c.x + Village.spawn.dx, c.y + 1.5, c.z + Village.spawn.dz)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn:SetAttribute("VillageId", Village.id)
	CollectionService:AddTag(spawn, "VillageSpawn")
	spawn.Parent = logic

	-- Bâtiments de remplacement (un Model Atomic chacun, remplaçable par le modèle nommé en `ModelName`).
	local buildings = Instance.new("Folder")
	buildings.Name = "Buildings"
	buildings.Parent = root
	for _, b in ipairs(Village.buildings) do
		local model = Instance.new("Model")
		model.Name = b.id
		model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		local size = Vector3.new(b.size[1], b.size[2], b.size[3])
		local cf = CFrame.new(c.x + b.dx, c.y + size.Y / 2, c.z + b.dz) * CFrame.Angles(0, math.rad(b.yaw or 0), 0)
		local body = box("Body", size, cf, Color3.fromRGB(120, 88, 60), Enum.Material.Wood, model, true)
		local roof = box("Roof", Vector3.new(size.X + 2, 3, size.Z + 2), cf * CFrame.new(0, size.Y / 2 + 1.5, 0), Color3.fromRGB(235, 240, 245), Enum.Material.Snow, model, true)
		roof:SetAttribute("PlaceholderBuilding", true)
		body:SetAttribute("PlaceholderBuilding", true)
		model.PrimaryPart = body
		model:SetAttribute("ModelName", b.model)
		model:SetAttribute("DisplayName", b.name)
		if b.hub then
			model:SetAttribute("Hub", b.hub) -- l'interface s'accroche ici (office / location / VIP)
			CollectionService:AddTag(model, "VillageHub")
		end
		model.Parent = buildings
	end

	-- Gare basse de la télécabine : l'embarquement est géré par LiftService (même coordonnées, testé).
	local gs = Village.gondolaStation
	local station = Instance.new("Model")
	station.Name = "GondolaStationBottom"
	station.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local sSize = Vector3.new(gs.sizeX, 24, gs.sizeZ)
	local sBody = box("Body", sSize, CFrame.new(c.x + gs.dx, c.y + sSize.Y / 2, c.z + gs.dz), Color3.fromRGB(95, 100, 110), Enum.Material.Concrete, station, true)
	sBody:SetAttribute("PlaceholderBuilding", true)
	station:SetAttribute("ModelName", "Gondola_StationBottom")
	station.Parent = buildings

	-- Signalétique d'orientation (panneaux de la place).
	local signs = Instance.new("Model")
	signs.Name = "Signs"
	signs.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local function sign(id: string, dx: number, dz: number, text: string, sub: string?, key: string)
		local pos = Vector3.new(c.x + dx, c.y + 1, c.z + dz)
		local m = SignBuilder.make(signs, id, pos, Vector3.new(c.x, c.y, c.z + 200), text, sub, SignBuilder.KIND_COLOR.info, nil)
		m:SetAttribute("LabelKey", key)
	end
	sign("sign_gondola", -45, -35, "Télécabine →", "Pistes", "sign.gondola")
	sign("sign_office", -58, 8, "Office des pistes", nil, "sign.office")
	sign("sign_rental", 58, 8, "Location", nil, "sign.rental")
	sign("sign_vip", 62, -45, "Salon VIP", nil, "sign.vip")
	signs.Parent = root

	root:SetAttribute("Built", true)
	return root
end

return VillageBuilder
