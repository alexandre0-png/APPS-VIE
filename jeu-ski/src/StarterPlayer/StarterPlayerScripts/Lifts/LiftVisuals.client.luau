--!strict
-- LiftVisuals : anime localement porteurs et sièges (positions calculées depuis le temps serveur, aucune réplication par siège).
-- Seules les remontées proches de la caméra existent. Modèle Blender (ReplicatedStorage.DecorModels) si présent et conforme, sinon porteur
-- procédural ; un modèle arrivé en retard remplace le repère à la volée. Coût (plafonds Config/PerfBudget.Lifts, règles Shared/LiftVisualKit) :
--  - tapis : bande FIXE en segments bout à bout + lattes mobiles légères, aux abscisses exactes des porteurs de LiftLogic ;
--  - porteurs lointains : variante _LOD1, replacés 1 image sur 2 ou 3, ni affichés ni calculés au-delà de `cut` ;
--  - porteurs proches de la caméra ou du personnage (donc le siège du joueur) : replacés à CHAQUE image ;
--  - un seul BulkMoveTo par image pour toutes les pièces. NON TESTÉ DANS STUDIO.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = ReplicatedStorage:WaitForChild("Config")
local LiftLogic = require(Shared:WaitForChild("LiftLogic")) :: any
local LiftVisualKit = require(Shared:WaitForChild("LiftVisualKit")) :: any
local DecorFit = require(Shared:WaitForChild("DecorFit")) :: any
local AmbientKit = require(Shared:WaitForChild("AmbientKit")) :: any
local PerfKit = require(Shared:WaitForChild("PerfKit")) :: any
local Probe = require(Shared:WaitForChild("PerfProbe")) :: any
local Lifts = require(Config:WaitForChild("Lifts")) :: any
local DecorModels = require(Config:WaitForChild("DecorModels")) :: any
local WorldLife = require(Config:WaitForChild("WorldLife")) :: any
local PerfBudget = require(Config:WaitForChild("PerfBudget")) :: any

local ACTIVE_DISTANCE = WorldLife.LiftVisuals.activeDistance -- studs (distance caméra → milieu de la remontée)
local MAX_VISUALS = WorldLife.LiftVisuals.maxCarriers
local NEW_PER_FRAME = 4 -- porteurs clonés par image au plus (pas de saccade à l'approche d'une remontée)
local MODEL_CHECK = 1 -- s entre deux recherches d'un modèle pas encore arrivé
local HIDDEN_CHECK = 12 -- images entre deux contrôles d'un porteur non affiché

local player = Players.LocalPlayer

-- `offsets` : repère de chaque pièce par rapport au point de pose, orientation de la ligne comprise (une addition par pièce et par image).
type Body = { model: Model?, inst: Instance, parts: { BasePart }, offsets: { CFrame } }
type Carrier = { k: number, bodies: { [number]: Body }, shown: Body?, far: boolean, cut: boolean, dist: number, rider: BasePart?, riderOffset: CFrame? }
type Visual = {
	lift: any,
	P: any,
	t0: number,
	group: Folder,
	rot: CFrame,
	carriers: { Carrier },
	slats: { BasePart },
	slatOffset: CFrame,
	templates: { [number]: Model }, -- 1 = modèle complet, 2 = variante _LOD1
	modelName: string?,
	complete: boolean, -- plus aucun modèle à attendre
	nextCheck: number,
}
local visuals: { [string]: Visual } = {}

local SIZES: { [string]: Vector3 } = {
	gondola = Vector3.new(7, 8, 7),
	chair = Vector3.new(3.5, 3, 4),
	drag = Vector3.new(1.5, 2.5, 1.5),
	carpet = Vector3.new(5, 0.4, LiftVisualKit.BELT_LENGTH),
}
local COLORS: { [string]: Color3 } = {
	gondola = Color3.fromRGB(190, 40, 40),
	chair = Color3.fromRGB(40, 70, 150),
	drag = Color3.fromRGB(30, 30, 30),
	carpet = Color3.fromRGB(35, 35, 40),
}
local SLAT_SIZE = Vector3.new(4.8, 0.08, 0.55)
local SLAT_COLOR = Color3.fromRGB(104, 108, 118)

local decorSizes: { [string]: { number } } = {}
for _, m in ipairs(DecorModels.Models) do
	decorSizes[m.name] = m.size
end
-- `sizeOf` : entrée du catalogue qui donne la taille attendue (une variante _LOD1 a celle de son modèle).
local function decorTemplate(name: string, sizeOf: string): Model?
	local lib = ReplicatedStorage:FindFirstChild("DecorModels")
	local t = lib and lib:FindFirstChild(name)
	if not t or not t:IsA("Model") or not decorSizes[sizeOf] then
		return nil
	end
	local size = t:GetExtentsSize()
	local ok = DecorFit.fit({ size.X, size.Y, size.Z }, decorSizes[sizeOf])
	return if ok then t else nil
end

local caps: any = nil
local function applyQuality()
	caps = PerfBudget.Lifts[PerfKit.decorQuality(player:GetAttribute("Ski_Quality"), player:GetAttribute("Ski_DecorCap"), 3)]
end
applyQuality()
player:GetAttributeChangedSignal("Ski_Quality"):Connect(applyQuality)
player:GetAttributeChangedSignal("Ski_DecorCap"):Connect(applyQuality)

local function newPart(name: string, size: Vector3, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.Color = color
	p.Material = material
	return p
end

-- Porteur complet (modèle cloné ou repère procédural), pas encore dans le Workspace.
local function newBody(v: Visual, model: Model?): Body
	if model then
		local m = model:Clone()
		m:SetAttribute("Carrier", true)
		local pivot = m:GetPivot()
		local parts, offsets = {}, {}
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") then
				d.CastShadow = DecorFit.castsShadow(d.Name, d.Size.X, d.Size.Y, d.Size.Z)
				table.insert(parts, d)
				table.insert(offsets, v.rot * pivot:ToObjectSpace(d.CFrame))
			end
		end
		return { model = model, inst = m, parts = parts, offsets = offsets }
	end
	local lift = v.lift
	local p = newPart("Carrier", SIZES[lift.type], COLORS[lift.type], Enum.Material.Metal)
	p:SetAttribute("PlaceholderCarrier", true)
	return { model = nil, inst = p, parts = { p :: BasePart }, offsets = { v.rot + Vector3.new(0, SIZES[lift.type].Y / 2, 0) } }
end

-- Bande fixe d'un tapis : modèle Carpet_Belt (ou pavé) répété bout à bout selon la pente ; le dessus de la bande est au niveau des pieds.
local function buildBelt(v: Visual)
	for _, c in ipairs(v.group:GetChildren()) do
		if c:GetAttribute("Belt") then
			c:Destroy()
		end
	end
	local model = v.templates[1]
	local lift = v.lift
	for _, s in
		ipairs(LiftVisualKit.beltSegments(v.P.length, function(a: number)
			return LiftLogic.upPoint(v.P, a)
		end))
	do
		local surface = Vector3.new(s.x, s.y + lift.seatHeight - 3, s.z)
		local cf = CFrame.lookAt(surface, surface + Vector3.new(s.dx, s.dy, s.dz))
		if model then
			local m = model:Clone()
			m:SetAttribute("Belt", true)
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") then
					d.CastShadow = false -- posé sur la neige : son ombre ne se voit pas
				end
			end
			m:PivotTo(cf * CFrame.new(0, -LiftVisualKit.BELT_SURFACE, 0))
			m.Parent = v.group
		else
			local p = newPart("Belt", SIZES.carpet, COLORS.carpet, Enum.Material.Metal)
			p:SetAttribute("Belt", true)
			p.CFrame = cf * CFrame.new(0, -SIZES.carpet.Y / 2, 0)
			p.Parent = v.group
		end
	end
end

-- Modèles du porteur (complet et _LOD1) : cherchés à la création puis chaque seconde tant qu'il en manque (chargement asynchrone).
-- Retourne vrai si un nouveau modèle est arrivé.
local function findTemplates(v: Visual): boolean
	local name = v.modelName
	if v.complete or not name then
		return false
	end
	local found = false
	if not v.templates[1] then
		v.templates[1] = decorTemplate(name, name) :: any
		found = v.templates[1] ~= nil
	end
	local wantsLod = v.lift.type == "gondola" -- seule la cabine a une variante allégée
	if wantsLod and not v.templates[2] then
		v.templates[2] = decorTemplate(name .. "_LOD1", name) :: any
		found = found or v.templates[2] ~= nil
	end
	v.complete = v.templates[1] ~= nil and (not wantsLod or v.templates[2] ~= nil)
	return found
end

local function create(liftId: string, folder: Instance): Visual?
	local lift = Lifts.get(liftId)
	local t0 = folder:GetAttribute("T0")
	if not lift or type(t0) ~= "number" then
		return nil
	end
	local P = LiftLogic.prepare(lift)
	local group = Instance.new("Folder")
	group.Name = "Carriers_" .. liftId
	local rot = CFrame.lookAt(Vector3.zero, Vector3.new(P.dirX, 0, P.dirZ))
	local v: Visual = {
		lift = lift,
		P = P,
		t0 = t0,
		group = group,
		rot = rot,
		carriers = {},
		slats = {},
		slatOffset = rot,
		templates = {},
		modelName = DecorFit.carrierModel(lift.type, lift.seats),
		complete = false,
		nextCheck = os.clock() + MODEL_CHECK,
	}
	findTemplates(v)
	if lift.type == "carpet" then
		buildBelt(v)
		local top = LiftLogic.upPoint(P, P.length)
		v.slatOffset = CFrame.lookAt(Vector3.zero, Vector3.new(top.x - lift.bottom.x, top.y - lift.bottom.y, top.z - lift.bottom.z))
		for j = 1, LiftVisualKit.slatCount(P.length, P.spacing) do
			local slat = newPart("Latte", SLAT_SIZE, SLAT_COLOR, Enum.Material.Metal)
			slat.Parent = group
			v.slats[j] = slat
		end
		group:SetAttribute("Carriers", #v.slats) -- lu par World/WorldAuditClient
		return v
	end
	local count = math.min(P.carriers, MAX_VISUALS)
	-- Passagers figurants (cosmétiques) : un bloc coloré par porteur occupé, déterministe ; moitié moins quand les effets sont réduits.
	local rc = WorldLife.Riders
	local ratio = if rc.enabled then rc.occupancy[lift.type] or 0 else 0
	local fx = AmbientKit.effectScale(player:GetAttribute("Ski_Quality"), player:GetAttribute("Ski_ReduceEffects"), player:GetAttribute("Ski_ParticleScale"))
	ratio *= if fx >= 0.5 then 1 else 0.5
	for k = 0, count - 1 do
		local rider: BasePart? = nil
		if AmbientKit.hash(k * 31 + #liftId * 7) < ratio then
			local c = rc.palette[1 + math.floor(AmbientKit.hash(k * 17 + 3) * #rc.palette) % #rc.palette]
			rider = newPart("Passager", Vector3.new(1.4, 2.6, 1), Color3.fromRGB(c[1], c[2], c[3]), Enum.Material.Fabric)
		end
		v.carriers[k + 1] = {
			k = k,
			bodies = {},
			shown = nil,
			far = false,
			cut = true,
			dist = math.huge,
			rider = rider,
			riderOffset = rot + Vector3.new(0, 1.9, 0),
		}
	end
	group:SetAttribute("Carriers", count)
	return v
end

local function hide(c: Carrier)
	if c.shown then
		c.shown.inst.Parent = nil
		c.shown = nil
	end
	if c.rider then
		c.rider.Parent = nil
	end
end

local function destroyVisual(v: Visual)
	for _, c in ipairs(v.carriers) do
		for _, body in pairs(c.bodies) do
			body.inst:Destroy() -- y compris les variantes hors du Workspace
		end
		if c.rider then
			c.rider:Destroy()
		end
	end
	v.group:Destroy()
end

local frame = 0
local movedParts: { BasePart } = {}
local movedCFrames: { CFrame } = {}
local created = 0 -- porteurs clonés pendant l'image

-- Corps voulu : _LOD1 au loin s'il existe, sinon le modèle complet, sinon le repère. Un modèle arrivé depuis rend l'ancien corps périmé.
-- nil = quota de création de l'image atteint : le corps affiché reste en place, à reprendre à la prochaine image.
local function bodyFor(v: Visual, c: Carrier): Body?
	local lod = if c.far and v.templates[2] then 2 else 1
	local model = v.templates[lod] or v.templates[2]
	local body = c.bodies[lod]
	if body and body.model == model then
		return body
	end
	if created >= NEW_PER_FRAME then
		return nil
	end
	created += 1
	if body and body ~= c.shown then
		body.inst:Destroy()
	end
	local fresh = newBody(v, model)
	c.bodies[lod] = fresh
	return fresh
end

local function updateCarrier(v: Visual, c: Carrier, t: number, camPos: Vector3, rootPos: Vector3?)
	local pos = LiftLogic.carrierPosition(v.P, c.k, t, v.t0)
	-- pieds du passager = ligne + seatHeight - 3 ; porteur procédural posé dessus, modèle Blender pivoté au sol
	local feetY = pos.y + v.lift.seatHeight - 3
	local at = Vector3.new(pos.x, feetY, pos.z)
	local dist = (at - camPos).Magnitude
	if rootPos then
		dist = math.min(dist, (at - rootPos).Magnitude)
	end
	c.dist = dist
	c.cut = PerfKit.beyond(c.cut, dist, caps.cut, PerfBudget.LiftCutBand)
	if c.cut then
		hide(c)
		return
	end
	c.far = PerfKit.beyond(c.far, dist, caps.cabinLod1, PerfBudget.LiftLodBand)
	local body = bodyFor(v, c) or c.shown
	if not body then
		return
	end
	if body ~= c.shown then
		-- échange dans la même image : le nouveau corps entre, l'ancien sort (gardé pour le retour), aucune image vide ni double
		body.inst.Parent = v.group
		local old = c.shown
		c.shown = body
		if old then
			old.inst.Parent = nil
			if c.bodies[1] ~= old and c.bodies[2] ~= old then
				old.inst:Destroy() -- périmé (repère remplacé par un modèle arrivé depuis)
			end
		end
	end
	for i, p in ipairs(body.parts) do
		table.insert(movedParts, p)
		table.insert(movedCFrames, body.offsets[i] + at)
	end
	if c.rider then
		if c.rider.Parent == nil then
			c.rider.Parent = v.group
		end
		table.insert(movedParts, c.rider)
		table.insert(movedCFrames, (c.riderOffset :: CFrame) + at)
	end
end

local function updateSlats(v: Visual, t: number)
	local lift, P = v.lift, v.P
	for j, slat in ipairs(v.slats) do
		local pos = LiftLogic.upPoint(P, LiftVisualKit.slatArc(j - 1, P.speed, t - v.t0, P.spacing, P.length))
		table.insert(movedParts, slat)
		table.insert(movedCFrames, v.slatOffset + Vector3.new(pos.x, pos.y + lift.seatHeight - 3, pos.z))
	end
end

RunService.RenderStepped:Connect(function()
	local cam = Workspace.CurrentCamera
	local liftsRoot = Workspace:FindFirstChild("Lifts")
	if not cam or not liftsRoot then
		return
	end
	local probe = Probe.start()
	frame += 1
	created = 0
	local t = Workspace:GetServerTimeNow()
	local camPos = cam.CFrame.Position
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local rootPos = if root then root.Position else nil
	local off = Workspace:GetAttribute("PerfTrial") == "porteurs" -- mesure guidée (Perf/PerfSys)
	for _, folder in ipairs(liftsRoot:GetChildren()) do
		local lift = if folder:GetAttribute("Ready") then Lifts.get(folder.Name) else nil
		if not lift then
			continue
		end
		local id = folder.Name
		local mid = Vector3.new((lift.bottom.x + lift.top.x) / 2, (lift.bottom.y + lift.top.y) / 2, (lift.bottom.z + lift.top.z) / 2)
		local midDist = (camPos - mid).Magnitude
		local near = midDist < ACTIVE_DISTANCE + (lift.top.y - lift.bottom.y)
		local v = visuals[id]
		if near and not v then
			v = create(id, folder) :: any
			visuals[id] = v
		elseif not near and v then
			destroyVisual(v)
			visuals[id] = nil
			continue
		end
		if not v then
			continue
		end
		local parent = if off then nil else folder
		if v.group.Parent ~= parent then
			v.group.Parent = parent
		end
		if off then
			continue
		end
		if not v.complete and os.clock() >= v.nextCheck then
			v.nextCheck = os.clock() + MODEL_CHECK
			if findTemplates(v) and lift.type == "carpet" then
				buildBelt(v) -- les porteurs, eux, reprennent leur corps à leur prochain passage (bodyFor)
			end
		end
		if #v.slats > 0 then
			local stride = LiftVisualKit.stride(caps, math.max(midDist - v.P.length / 2, 0))
			if LiftVisualKit.due(frame, 0, stride) then
				updateSlats(v, t)
			end
		end
		for i, c in ipairs(v.carriers) do
			local stride = if c.cut then (if c.dist == math.huge then 1 else HIDDEN_CHECK) elseif c.shown == nil then 1 else LiftVisualKit.stride(caps, c.dist)
			if LiftVisualKit.due(frame, i, stride) then
				updateCarrier(v, c, t, camPos, rootPos)
			end
		end
	end
	-- déplacement groupé (un seul appel moteur pour toutes les remontées au lieu d'une écriture de CFrame par pièce)
	if #movedParts > 0 then
		Workspace:BulkMoveTo(movedParts, movedCFrames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(movedParts)
		table.clear(movedCFrames)
	end
	Probe.stop("lifts", probe)
end)
