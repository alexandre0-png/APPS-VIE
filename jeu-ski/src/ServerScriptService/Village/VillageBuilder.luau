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
local WorldLife = require(Config:WaitForChild("WorldLife")) :: any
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

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function material(name: string): Enum.Material
	local ok, m = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	return if ok and m then m else Enum.Material.SmoothPlastic
end

-- Détails d'un bâtiment de remplacement : porte, fenêtres (NightWindow), enseigne (NightSign), cheminée fumante (budget borné).
local function addDetails(model: Model, bodyCf: CFrame, size: Vector3, def: any, b: any, budget: { smoke: number })
	local W = WorldLife.Village
	local front = size.Z / 2
	local function part(name: string, sz: Vector3, offset: CFrame, color: Color3, mat: Enum.Material, collide: boolean): Part
		local p = box(name, sz, bodyCf * offset, color, mat, model, collide)
		p.CastShadow = false
		p.CanQuery = false
		p:SetAttribute("PlaceholderBuilding", true)
		return p
	end
	if b.kind ~= "garage" then
		part("Door", Vector3.new(5, 8, 0.5), CFrame.new(0, -size.Y / 2 + 4, front + 0.2), Color3.fromRGB(78, 52, 34), Enum.Material.Wood, false)
	end
	if def.windows then
		local cols = math.clamp(math.floor(size.X / 9), 1, 4)
		local rows = if size.Y >= 22 then 2 else 1
		local made = 0
		for r = 1, rows do
			local y = -size.Y / 2 + size.Y * (if rows == 1 then 0.55 else (0.3 + 0.32 * (r - 1)))
			for i = 1, cols do
				local x = size.X * (i / (cols + 1) - 0.5)
				if (r > 1 or math.abs(x) > 4.5) and made < W.maxWindowsPerBuilding then
					local w = part("Window", Vector3.new(3.4, 4.2, 0.4), CFrame.new(x, y, front + 0.2), Color3.fromRGB(70, 90, 112), Enum.Material.Glass, false)
					w:SetAttribute("Lit", false)
					CollectionService:AddTag(w, "NightWindow")
					made += 1
				end
			end
		end
	end
	if def.sign then
		local sg = part("Sign", Vector3.new(math.min(size.X * 0.5, 12), 2.4, 0.5), CFrame.new(0, -size.Y / 2 + 11, front + 0.4), rgb(def.sign), Enum.Material.SmoothPlastic, false)
		CollectionService:AddTag(sg, "NightSign")
		sg:SetAttribute("Label", b.name)
	end
	if b.kind == "church" then
		part("Tower", Vector3.new(10, size.Y * 0.55, 10), CFrame.new(0, size.Y / 2 + size.Y * 0.275, front - 8), rgb(def.body), Enum.Material.Concrete, true)
		part("Spire", Vector3.new(4, 12, 4), CFrame.new(0, size.Y / 2 + size.Y * 0.55 + 6, front - 8), rgb(def.roof), Enum.Material.Slate, false)
	end
	if def.smoke and budget.smoke < W.maxSmoke then
		budget.smoke += 1
		local ch = part("Chimney", Vector3.new(3, 7, 3), CFrame.new(-size.X / 4, size.Y / 2 + 4.5, -size.Z / 4), Color3.fromRGB(96, 80, 72), Enum.Material.Brick, false)
		local att = Instance.new("Attachment")
		att.Position = Vector3.new(0, 3.6, 0)
		att.Parent = ch
		local em = Instance.new("ParticleEmitter")
		em.Rate = 3
		em.Lifetime = NumberRange.new(3, 5)
		em.Speed = NumberRange.new(3, 5)
		em.SpreadAngle = Vector2.new(12, 12)
		em.Acceleration = Vector3.new(0.6, 1.2, 0)
		em.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 4) })
		em.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
		em.Color = ColorSequence.new(Color3.fromRGB(210, 210, 215))
		em.LightEmission = 0
		em.EmissionDirection = Enum.NormalId.Top
		em.Parent = att
	end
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
	local smokeBudget = { smoke = 0 }
	for _, b in ipairs(VillageKit.layout(Village)) do
		local def = WorldLife.Kinds[b.kind] or WorldLife.Kinds.chalet
		local model = Instance.new("Model")
		model.Name = b.id
		model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		local size = Vector3.new(b.size[1], b.size[2], b.size[3])
		local cf = CFrame.new(c.x + b.dx, c.y + size.Y / 2, c.z + b.dz) * CFrame.Angles(0, math.rad(b.yaw or 0), 0)
		local body = box("Body", size, cf, rgb(def.body), if b.kind == "church" then Enum.Material.Concrete else Enum.Material.Wood, model, true)
		local roof = box("Roof", Vector3.new(size.X + 2, 3, size.Z + 2), cf * CFrame.new(0, size.Y / 2 + 1.5, 0), rgb(def.roof), Enum.Material.Snow, model, true)
		roof:SetAttribute("PlaceholderBuilding", true)
		body:SetAttribute("PlaceholderBuilding", true)
		model.PrimaryPart = body
		model:SetAttribute("ModelName", b.model)
		model:SetAttribute("DisplayName", b.name)
		model:SetAttribute("Kind", b.kind)
		if b.district then
			model:SetAttribute("District", b.district)
		end
		if b.hub then
			model:SetAttribute("Hub", b.hub) -- l'interface s'accroche ici (office / location / VIP)
			CollectionService:AddTag(model, "VillageHub")
		end
		addDetails(model, cf, size, def, b, smokeBudget)
		model.Parent = buildings
	end

	-- Voirie : rues dallées et déneigées, chemins de porte à rue, surfaces plates (patinoire, parking).
	local ground = Instance.new("Folder")
	ground.Name = "Ground"
	local function slab(name: string, cx: number, cz: number, sx: number, sz: number, thick: number, color: Color3, mat: Enum.Material)
		local p = box(name, Vector3.new(sx, thick, sz), CFrame.new(c.x + cx, c.y + thick / 2, c.z + cz), color, mat, ground, true)
		p.CastShadow = false
		p.CanQuery = false
		return p
	end
	for _, st in ipairs(Village.streets) do
		local r = VillageKit.streetRect(st)
		slab("Street_" .. st.id, (r[1] + r[2]) / 2, (r[3] + r[4]) / 2, r[2] - r[1], r[4] - r[3], 0.5, Color3.fromRGB(128, 126, 124), Enum.Material.Cobblestone)
	end
	for _, b in ipairs(VillageKit.layout(Village)) do
		local pth = VillageKit.path(Village, b, WorldLife.Village.pathWidth)
		if pth then
			slab("Path_" .. b.id, pth.cx, pth.cz, pth.sx, pth.sz, 0.4, Color3.fromRGB(140, 136, 130), Enum.Material.Slate)
		end
	end
	for _, f in ipairs(Village.flats or {}) do
		local isRink = f.kind == "rink"
		local p = slab(
			f.id,
			f.dx,
			f.dz,
			f.size[1],
			f.size[3],
			if isRink then 0.7 else 0.5,
			if isRink then Color3.fromRGB(185, 220, 240) else Color3.fromRGB(70, 72, 78),
			if isRink then Enum.Material.Ice else Enum.Material.Concrete
		)
		p:SetAttribute("Flat", f.kind)
		p:SetAttribute("DisplayName", f.name)
	end
	ground.Parent = root

	-- Accessoires de vie (lampadaires, bancs, fontaine, bûches, bonshommes de neige, râteliers, bannières, dameuses, voitures).
	local props = Instance.new("Folder")
	props.Name = "Props"
	for i, pr in ipairs(VillageKit.props(Village, WorldLife)) do
		local def = WorldLife.Props[pr.kind]
		if def then
			local sz = Vector3.new(def.size[1], def.size[2], def.size[3])
			local onPlaza = VillageKit.plazaContains(Village, pr.x, pr.z)
			local y = c.y + (if onPlaza then 1 else 0.5) + sz.Y / 2
			local solid = pr.kind == "fountain" or pr.kind == "groomer" or pr.kind == "car"
			local p = box(pr.kind .. "_" .. i, sz, CFrame.new(c.x + pr.x, y, c.z + pr.z) * CFrame.Angles(0, math.rad(pr.yaw), 0), rgb(def.color), material(def.material), props, solid)
			p.CanQuery = false
			p.CastShadow = false
			if def.model then
				p:SetAttribute("ModelName", def.model)
			end
			if pr.kind == "lamp" then
				CollectionService:AddTag(p, "NightLamp")
				local light = Instance.new("PointLight")
				light.Range = 38
				light.Brightness = 1.6
				light.Color = Color3.fromRGB(255, 214, 150)
				light.Enabled = false
				light.Parent = p
				p:SetAttribute("Night", false)
			elseif pr.kind == "banner" then
				CollectionService:AddTag(p, "Flag")
			end
		end
	end
	props.Parent = root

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
