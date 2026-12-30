--!strict
-- VillageBuilder : génère la place, les bâtiments de remplacement, la gare basse de la télécabine,
-- le point d'apparition et la signalétique d'orientation, à partir de Config/Village (le terrain est écrit par MountainBuilder). Reproductible. NON TESTÉ DANS STUDIO.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local VipLoungeKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("VipLoungeKit")) :: any
local WorldField = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WorldField")) :: any
local VillageKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("VillageKit")) :: any
local Village = require(Config:WaitForChild("Village")) :: any
local World = require(Config:WaitForChild("World")) :: any
local WorldLife = require(Config:WaitForChild("WorldLife")) :: any
local Lifts = require(Config:WaitForChild("Lifts")) :: any
local Limits = require(Config:WaitForChild("Limits")) :: any
local Locale = require(Config:WaitForChild("Locale")) :: any
local Progression = require(Config:WaitForChild("Progression")) :: any
local AccessModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("AccessModel")) :: any
local SignText = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SignText")) :: any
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

-- Bandes de la patinoire : planches peintes en blanc, main courante de bois brut, plinthe foncée, montants d'acier, tapis de caoutchouc.
local RINK: { [string]: any } = {
	board = { color = Color3.fromRGB(226, 226, 220), material = Enum.Material.WoodPlanks, solid = true },
	rail = { color = Color3.fromRGB(126, 88, 56), material = Enum.Material.Wood, solid = false },
	kick = { color = Color3.fromRGB(196, 160, 60), material = Enum.Material.SmoothPlastic, variant = "Ski_Peinture", solid = false },
	post = { color = Color3.fromRGB(92, 97, 104), material = Enum.Material.Metal, solid = false },
	mat = { color = Color3.fromRGB(38, 40, 44), material = Enum.Material.Rubber, solid = true },
}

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
	if def.smoke and budget.smoke < W.maxSmoke then
		budget.smoke += 1
		local ch = part("Chimney", Vector3.new(3, 7, 3), CFrame.new(-size.X / 4, size.Y / 2 + 4.5, -size.Z / 4), Color3.fromRGB(96, 80, 72), Enum.Material.Brick, false)
		local att = Instance.new("Attachment")
		att.Position = Vector3.new(0, 3.6, 0)
		att.Parent = ch
		local em = Instance.new("ParticleEmitter")
		em.Rate = 3
		em.Texture = "rbxasset://textures/particles/smoke_main.dds"
		em.Rotation = NumberRange.new(0, 360)
		em.RotSpeed = NumberRange.new(-12, 12)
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

-- Salon Station VIP : bâtiment CREUX (sol, murs, grande baie vitrée vers la piste, toit), porte ouverte de 8 studs sur la façade (+Z),
-- banquettes (Banc), cheminée (tag VipFire, animée localement), lampes NightLamp, tag Interior (neige coupée). L'accès est contrôlé
-- par le SERVEUR (ServerScriptService/Village/VipLounge) : aucune barrière physique, le chemin n'est jamais bloqué.
-- `skin` : modèle Blender de l'extérieur, posé par un repère invisible à part. DecorSwap masque un repère et ses descendants : le poser sur
-- le bâtiment effacerait les murs intérieurs. Seul le toit plat devient invisible (SwapFade) ; il garde sa collision et le tag Interior.
local function buildLounge(model: Model, cf: CFrame, size: Vector3, def: any, skin: string?): Part
	local W = VipLoungeKit.WALL
	local function p(name: string, sz: Vector3, off: CFrame, color: Color3, mat: Enum.Material, collide: boolean): Part
		local part = box(name, sz, cf * off, color, mat, model, collide)
		part.CastShadow = collide
		part:SetAttribute("PlaceholderBuilding", true)
		return part
	end
	local wood, stone = rgb(def.body), Color3.fromRGB(120, 118, 114)
	local halfY, halfX, halfZ = size.Y / 2, size.X / 2, size.Z / 2
	local floor = p("Floor", Vector3.new(size.X, 1, size.Z), CFrame.new(0, -halfY + 0.5, 0), Color3.fromRGB(110, 78, 52), Enum.Material.WoodPlanks, true)
	-- murs : fond (allège + baie vitrée), côtés avec fenêtres, façade avec porte
	p("BackLow", Vector3.new(size.X, 8, W), CFrame.new(0, -halfY + 4, -halfZ + W / 2), wood, Enum.Material.Wood, true)
	local view = p("PisteView", Vector3.new(size.X - 8, size.Y - 8 - 6, 0.6), CFrame.new(0, -halfY + 8 + (size.Y - 14) / 2, -halfZ + W / 2), Color3.fromRGB(160, 200, 225), Enum.Material.Glass, true)
	view.Transparency = 0.35
	p("BackBeam", Vector3.new(size.X, 6, W), CFrame.new(0, halfY - 3, -halfZ + W / 2), wood, Enum.Material.Wood, true)
	for _, side in ipairs({ -1, 1 }) do
		p("Side" .. side, Vector3.new(W, size.Y, size.Z), CFrame.new(side * (halfX - W / 2), 0, 0), wood, Enum.Material.Wood, true)
		for _, wz in ipairs({ -10, 10 }) do
			local win = p("Window", Vector3.new(0.5, 6, 6), CFrame.new(side * (halfX - W - 0.1), -halfY + 14, wz), Color3.fromRGB(70, 90, 112), Enum.Material.Glass, false)
			CollectionService:AddTag(win, "NightWindow")
		end
	end
	local doorW = VipLoungeKit.DOOR_WIDTH
	local segW = (size.X - doorW) / 2
	for _, side in ipairs({ -1, 1 }) do
		p("Front" .. side, Vector3.new(segW, size.Y, W), CFrame.new(side * (doorW / 2 + segW / 2), 0, halfZ - W / 2), wood, Enum.Material.Wood, true)
	end
	p("Lintel", Vector3.new(doorW, size.Y - 11, W), CFrame.new(0, -halfY + 11 + (size.Y - 11) / 2, halfZ - W / 2), wood, Enum.Material.Wood, true)
	local roof = p("Roof", Vector3.new(size.X + 4, 3, size.Z + 4), CFrame.new(0, halfY + 1.5, 0), rgb(def.roof), Enum.Material.Snow, true)
	CollectionService:AddTag(roof, "Interior")
	if skin then
		local anchor = p("SkinAnchor", Vector3.new(size.X, 1, size.Z), CFrame.new(0, -halfY + 0.5, 0), wood, Enum.Material.Wood, false)
		anchor.Transparency = 1
		anchor.CastShadow = false
		anchor:SetAttribute("ModelName", skin)
		anchor:SetAttribute("SwapFade", "Roof")
		CollectionService:AddTag(anchor, "DecorPlaceholder")
	end
	-- seuil et panneau « Réservé Station VIP » devant la porte (le chemin reste libre)
	local door = p("DoorPad", Vector3.new(doorW, 0.4, 6), CFrame.new(0, -halfY + 1.2, halfZ + 3), Color3.fromRGB(86, 60, 42), Enum.Material.WoodPlanks, true)
	door:SetAttribute("VipDoor", true)
	-- mobilier : banquettes en U autour de la cheminée, table basse, tapis
	p("Rug", Vector3.new(18, 0.2, 14), CFrame.new(0, -halfY + 1.1, 4), Color3.fromRGB(150, 50, 46), Enum.Material.Fabric, false)
	p("Table", Vector3.new(6, 1.6, 4), CFrame.new(0, -halfY + 1.8, 4), Color3.fromRGB(80, 56, 40), Enum.Material.Wood, true)
	local bench = WorldLife.Props.bench
	local benchSpots = { { -9, 4, 90 }, { 9, 4, -90 }, { 0, 11, 180 }, { -12, -14, 0 }, { 12, -14, 0 } }
	for i, sp in ipairs(benchSpots) do
		local part = p(
			"Banc_" .. i,
			Vector3.new(bench.size[1], bench.size[2], bench.size[3]),
			CFrame.new(sp[1], -halfY + 1 + bench.size[2] / 2, sp[2]) * CFrame.Angles(0, math.rad(sp[3]), 0),
			rgb(bench.color),
			Enum.Material.Wood,
			false
		)
		part:SetAttribute("ModelName", bench.model)
		CollectionService:AddTag(part, "DecorPlaceholder")
	end
	-- cheminée au mur est : foyer en pierre + flamme (émetteur et lueur ajoutés localement par VipFire.client)
	local hearth = p("Fireplace", Vector3.new(4, 7, 9), CFrame.new(halfX - W - 2, -halfY + 4.5, -2), stone, Enum.Material.Slate, true)
	CollectionService:AddTag(hearth, "VipFire")
	-- lampes de nuit
	for i, sp in ipairs({ { -18, -14 }, { 18, -14 }, { -18, 12 }, { 18, 12 } }) do
		local lamp = p("Lamp_" .. i, Vector3.new(1.2, 3, 1.2), CFrame.new(sp[1], -halfY + 5.5, sp[2]), Color3.fromRGB(60, 55, 50), Enum.Material.Metal, false)
		local light = Instance.new("PointLight")
		light.Range = 30
		light.Brightness = 1.4
		light.Color = Color3.fromRGB(255, 200, 140)
		light.Enabled = false
		light.Parent = lamp
		CollectionService:AddTag(lamp, "NightLamp")
	end
	-- Panneau d'accès (texte localisable côté client via LabelKey)
	local front = cf * CFrame.new(doorW / 2 + 4, -halfY + 1, halfZ + 9)
	local sign = SignBuilder.make(
		model,
		"VipSign",
		front.Position,
		front.Position - (cf.LookVector * 10), -- vers l'arrivant : la façade est du côté +Z, à l'opposé de LookVector
		"Réservé Station VIP",
		"Salon VIP",
		Color3.fromRGB(150, 110, 20),
		nil,
		"sign.vipReserved",
		nil,
		"map.poi.vip.name"
	)
	CollectionService:AddTag(sign, "LocalizedSign")
	CollectionService:AddTag(model, "Interior")
	model:SetAttribute("Lounge", true)
	return floor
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

	-- Sentiers du débutant (Config/World, `ground`) : piétons aussi. Sans cela le joueur chaussait en sortant du village et devait
	-- monter le sentier à skis jusqu'au tapis « Le Petit Pas ». La zone jouable de la Veillée, entre les deux, reste skiable.
	for _, path in ipairs(World.paths) do
		for i, b in ipairs(if path.ground then VillageKit.pathBoxes(path) else {}) do
			local zone = box(
				("NoGlide_%s_%d"):format(path.id, i),
				Vector3.new(b.width, b.height, b.length),
				CFrame.lookAt(Vector3.new(b.ax, b.y, b.az), Vector3.new(b.bx, b.y, b.bz)) * CFrame.new(0, 0, -b.span / 2),
				Color3.new(1, 1, 1),
				Enum.Material.SmoothPlastic,
				logic,
				false
			)
			zone.Transparency = 1
			zone.CastShadow = false
			CollectionService:AddTag(zone, Limits.NoGlideTag)
		end
	end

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
		local body
		if b.lounge then
			body = buildLounge(model, cf, size, def, b.skin)
		else
			body = box("Body", size, cf, rgb(def.body), Enum.Material.Wood, model, true)
			local roof = box("Roof", Vector3.new(size.X + 2, 3, size.Z + 2), cf * CFrame.new(0, size.Y / 2 + 1.5, 0), rgb(def.roof), Enum.Material.Snow, model, true)
			roof:SetAttribute("PlaceholderBuilding", true)
			body:SetAttribute("PlaceholderBuilding", true)
		end
		model.PrimaryPart = body
		model:SetAttribute("ModelName", b.model)
		if b.model then
			CollectionService:AddTag(model, "DecorPlaceholder")
		end
		model:SetAttribute("DisplayName", b.name)
		model:SetAttribute("Kind", b.kind)
		if b.district then
			model:SetAttribute("District", b.district)
		end
		if b.hub then
			model:SetAttribute("Hub", b.hub) -- l'interface s'accroche ici (office / location / VIP)
			CollectionService:AddTag(model, "VillageHub")
		end
		if not b.lounge then
			addDetails(model, cf, size, def, b, smokeBudget)
		end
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
	for i, st in ipairs(Village.streets) do
		local r = VillageKit.streetRect(st)
		-- chaque rue un rien plus épaisse que la précédente : aux carrefours, deux dalles à la même hauteur clignoteraient
		slab("Street_" .. st.id, (r[1] + r[2]) / 2, (r[3] + r[4]) / 2, r[2] - r[1], r[4] - r[3], 0.5 + 0.03 * i, Color3.fromRGB(128, 126, 124), Enum.Material.Cobblestone)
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
		if isRink then
			p.Reflectance = 0.28 -- glace surfacée : reflet du ciel (Roblox n'a pas de réflexion planaire)
			for _, q in ipairs(VillageKit.rink(f)) do
				local look = RINK[q.kind]
				local w = box("Rink_" .. q.kind, Vector3.new(q.sx, q.sy, q.sz), CFrame.new(c.x + f.dx + q.x, c.y + q.y, c.z + f.dz + q.z), look.color, look.material, ground, look.solid)
				if look.variant then
					w.MaterialVariant = look.variant
				end
				w.CastShadow = q.kind == "board"
			end
		end
		p:SetAttribute("Flat", f.kind)
		p:SetAttribute("DisplayName", f.name)
	end
	ground.Parent = root

	-- Accessoires de vie (lampadaires, bancs, fontaine, bûches, bonshommes de neige, râteliers, bannières, dameuses, voitures).
	local props = Instance.new("Folder")
	props.Name = "Props"
	local MountainBuilder = require(Tracks:WaitForChild("MountainBuilder")) :: any
	local field = MountainBuilder.entries(false)
	for i, pr in ipairs(VillageKit.props(Village, WorldLife)) do
		local def = WorldLife.Props[pr.kind]
		if def then
			local sz = Vector3.new(def.size[1], def.size[2], def.size[3])
			local onPlaza = VillageKit.plazaContains(Village, pr.x, pr.z)
			-- Sur la neige réelle : le talus d'une piste peut mordre sur le bord du village et enterrer l'objet.
			local snow = (WorldField.heightAt(field, c.x + pr.x, c.z + pr.z) or c.y) :: number
			-- Pied sur ce qui porte vraiment l'objet : place, pavé de rue, ou neige (où il s'enfonce un peu). Mesuré : 0,5 stud de vide sinon.
			local paved = onPlaza or VillageKit.onStreet(Village, pr.x, pr.z)
			local y = math.max(c.y + (if onPlaza then 1 elseif paved then 0.5 else -0.15), snow - (if paved then 0 else 0.15)) + sz.Y / 2
			local solid = pr.kind == "fountain" or pr.kind == "groomer" or pr.kind == "car"
			local p = box(pr.kind .. "_" .. i, sz, CFrame.new(c.x + pr.x, y, c.z + pr.z) * CFrame.Angles(0, math.rad(pr.yaw), 0), rgb(def.color), material(def.material), props, solid)
			p.CanQuery = false
			p.CastShadow = false
			if def.model then
				p:SetAttribute("ModelName", def.model)
				CollectionService:AddTag(p, "DecorPlaceholder")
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

	-- Sapins plantés.
	local plants = Instance.new("Folder")
	plants.Name = "Plantings"
	for i, t in ipairs(Village.plantings or {}) do
		local x, z = c.x + t.dx, c.z + t.dz
		local y = c.y
		if t.planter then
			y += 1
			local stone = box("Planter_" .. i, Vector3.new(6.5, 1.8, 6.5), CFrame.new(x, y + 0.9, z), Color3.fromRGB(146, 142, 134), Enum.Material.Cobblestone, plants, true)
			stone.MaterialVariant = "Ski_Pierre"
			local snow = box("PlanterSnow_" .. i, Vector3.new(5.5, 0.4, 5.5), CFrame.new(x, y + 1.85, z), Color3.fromRGB(238, 243, 249), Enum.Material.Snow, plants, false)
			snow.CastShadow = false
			y += 1.4
		end
		local trunk = box("Tree_" .. i, Vector3.new(1.4, 12, 1.4), CFrame.new(x, y + 6, z), Color3.fromRGB(80, 56, 38), Enum.Material.Wood, plants, true)
		trunk.CanQuery = false
		trunk:SetAttribute("ModelName", t.model)
		CollectionService:AddTag(trunk, "DecorPlaceholder")
	end
	plants.Parent = root

	-- Guirlandes : mâts d'acier, câble (Beam) en chaînette et ampoules posées exactement dessus.
	local strings = Instance.new("Folder")
	strings.Name = "Garlands"
	local SAG = 2.2 -- studs de flèche au milieu
	for g, def in ipairs(Village.garlands or {}) do
		local tops = {}
		for i, p in ipairs(def.points) do
			local mast = box(
				("Mast_%d_%d"):format(g, i),
				Vector3.new(0.45, def.height, 0.45),
				CFrame.new(c.x + p[1], c.y + 1 + def.height / 2, c.z + p[2]),
				Color3.fromRGB(52, 54, 58),
				Enum.Material.Metal,
				strings,
				false
			)
			mast.MaterialVariant = "Ski_Acier"
			tops[i] = { part = mast, pos = mast.Position + Vector3.new(0, def.height / 2 - 0.3, 0) }
		end
		for i = 1, #tops - (if def.closed then 0 else 1) do
			local a, b = tops[i], tops[i % #tops + 1]
			local flat = b.pos - a.pos
			local len = flat.Magnitude
			local function anchor(part: BasePart, pos: Vector3, slope: number): Attachment
				local att = Instance.new("Attachment")
				local dir = flat.Unit * (len / 3) + Vector3.new(0, slope * SAG * 4 / 3, 0) -- parabole de flèche SAG en courbe de Bézier cubique
				att.CFrame = part.CFrame:ToObjectSpace(CFrame.lookAt(pos, pos + dir) * CFrame.Angles(0, math.rad(90), 0)) -- axe X vers `dir`
				att.Parent = part
				return att
			end
			local wire = Instance.new("Beam")
			wire.Attachment0, wire.Attachment1 = anchor(a.part, a.pos, -1), anchor(b.part, b.pos, 1)
			local curve = math.sqrt((len / 3) ^ 2 + (SAG * 4 / 3) ^ 2)
			wire.CurveSize0, wire.CurveSize1 = curve, curve
			wire.Width0, wire.Width1 = 0.09, 0.09
			wire.Segments = 12
			wire.FaceCamera = true
			wire.LightInfluence = 1
			wire.Color = ColorSequence.new(Color3.fromRGB(30, 30, 32))
			wire.Transparency = NumberSequence.new(0)
			wire.Parent = a.part
			local bulbs = Instance.new("Model")
			bulbs.Name = ("Bulbs_%d_%d"):format(g, i)
			local n = math.max(2, math.floor(len / 5))
			for k = 1, n - 1 do
				local t = k / n
				local pos = a.pos + flat * t - Vector3.new(0, SAG * 4 * t * (1 - t) + 0.3, 0)
				local bulb = box("Bulb", Vector3.new(0.5, 0.5, 0.5), CFrame.new(pos), Color3.fromRGB(226, 214, 186), Enum.Material.Glass, bulbs, false)
				bulb.Shape = Enum.PartType.Ball
				bulb.CastShadow = false
			end
			bulbs.Parent = strings
			CollectionService:AddTag(bulbs, "NightWindow") -- un seul élément du cycle de nuit par guirlande
		end
	end
	strings.Parent = root

	-- Gare basse de la télécabine : entièrement construite par LiftService (socle, invite « Monter », halle ouverte, modèle Blender).
	-- Aucun bloc plein ici : il murait l'invite, placée au centre de la gare. Config.gondolaStation ne sert qu'à réserver l'emprise.

	-- Signalétique d'orientation (panneaux de la place).
	local signs = Instance.new("Model")
	signs.Name = "Signs"
	signs.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	for _, def in ipairs(Village.signs) do
		local pos = Vector3.new(c.x + def.dx, def.y or (c.y + 1), c.z + def.dz)
		local reader = Vector3.new(c.x + def.from[1], pos.Y, c.z + def.from[2])
		local prefix = VillageKit.arrow(def.from, def.dx, def.dz, def.to) .. " "
		local level = if def.lift then AccessModel.liftMinLevel(Progression, Lifts.get(def.lift), nil) else nil
		-- texte français de repli ; le client le remplace dans la langue du joueur (SignLocalizer)
		local text = SignText.resolve(Locale, def.key, "fr", def.id, prefix)
		local sub = if def.subKey then SignText.resolve(Locale, def.subKey, "fr", "", nil, level) else nil
		local m = SignBuilder.make(signs, def.id, pos, reader, text, sub, SignBuilder.KIND_COLOR.info, nil, def.key, prefix, def.subKey, level)
		CollectionService:AddTag(m, "LocalizedSign")
	end
	signs.Parent = root

	root:SetAttribute("Built", true)
	return root
end

return VillageBuilder
