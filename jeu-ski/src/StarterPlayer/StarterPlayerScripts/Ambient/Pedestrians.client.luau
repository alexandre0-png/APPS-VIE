--!strict
-- Pedestrians : piétons figurants du village, de jour seulement. 100 % LOCAUX et cosmétiques (aucun serveur, aucune collision), très légers :
-- 4 pièces par piéton, ≤ WorldLife.Pedestrians.maxActive × échelle d'effets, uniquement près de la caméra. NON TESTÉ DANS STUDIO.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local AmbientKit = require(Shared:WaitForChild("AmbientKit")) :: any
local Probe = require(Shared:WaitForChild("PerfProbe")) :: any
local MoveBatch = require(Shared:WaitForChild("MoveBatch")) :: any
local PerfBudget = require(Config:WaitForChild("PerfBudget")) :: any
local GearDress = require(Shared:WaitForChild("GearDress")) :: any
local PedestrianKit = require(Shared:WaitForChild("PedestrianKit")) :: any
local NpcSkierKit = require(Shared:WaitForChild("NpcSkierKit")) :: any
local VillageKit = require(Shared:WaitForChild("VillageKit")) :: any
local Village = require(Config:WaitForChild("Village")) :: any
local WorldLife = require(Config:WaitForChild("WorldLife")) :: any

local cfg = WorldLife.Pedestrians
-- Poupées articulées (clips AnimKit) pour les piétons proches, dans la limite Config/AnimConfig.Npc ; sinon silhouette de 4 pièces.
local AnimConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("AnimConfig")) :: any
local AnimGraphs = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("AnimGraphs")) :: any
local AnimDoll = require(script.Parent.Parent:WaitForChild("Anim"):WaitForChild("AnimDoll")) :: any
if not cfg.enabled then
	return
end

local player = Players.LocalPlayer
local defs = PedestrianKit.plan(Village.streets or {}, cfg)
for _, sk in ipairs(PedestrianKit.planSkaters(Village.flats or {}, WorldLife.Skaters, #cfg.palette)) do
	table.insert(defs, sk)
end
local center = Village.center
local folder = Instance.new("Folder")
folder.Name = "PedestriansLocal"
folder:SetAttribute("Planned", #defs) -- lu par World/WorldAuditClient
folder.Parent = Workspace

type Ped = { def: any, model: Model, parts: { BasePart }, doll: any?, head: { any }?, vis: number }
local alive: { [string]: Ped } = {}
local current: { [string]: boolean } = {}

local function stateOf(def: any, t: number): any
	return if def.rink then PedestrianKit.skate(def, t) else PedestrianKit.state(def, t)
end

local function worldPos(def: any, st: any): Vector3
	if def.rink then
		return Vector3.new(center.x + st.x, center.y + WorldLife.Skaters.ice, center.z + st.z)
	end
	local x, z
	if def.street.axis == "x" then
		x, z = center.x + st.u, center.z + def.street.at + st.v
	else
		x, z = center.x + def.street.at + st.v, center.z + st.u
	end
	local y = VillageKit.heightAt(Village, x, z)
	return Vector3.new(x, y, z)
end

local function newPart(model: Model, size: Vector3, color: Color3, shape: Enum.PartType?): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.Fabric
	if shape then
		p.Shape = shape
	end
	p.Parent = model
	return p
end

local function build(def: any, rigged: boolean): Ped
	local c = cfg.palette[def.colorIndex]
	local model = Instance.new("Model")
	model.Name = def.id
	if rigged then
		local doll = AnimDoll.new(model, AnimGraphs.foot, { suit = Color3.fromRGB(c[1], c[2], c[3]), legs = Color3.fromRGB(45, 45, 55) })
		doll.ctl:play(if def.rink then "skate" else "walk")
		doll.ctl:update(def.phase * 10, doll.pose) -- déphasage
		model.PrimaryPart = doll.parts[1]
		-- un passant sur deux revient des pistes : casque et masque des joueurs, qui suivent la tête
		local head = {}
		if def.colorIndex % 2 == 0 then
			head = GearDress.headgear(model, Color3.fromRGB(c[1], c[2], c[3]))
		end
		local parts = table.clone(doll.parts)
		for _, piece in ipairs(head) do
			table.insert(parts, piece.part)
		end
		model.Parent = folder
		return { def = def, model = model, parts = parts, doll = doll, head = head, vis = -1 }
	end
	local body = newPart(model, Vector3.new(1.6, 2.6, 1), Color3.fromRGB(c[1], c[2], c[3]), nil)
	local head = newPart(model, Vector3.new(1.1, 1.1, 1.1), Color3.fromRGB(230, 190, 160), Enum.PartType.Ball)
	local legs = newPart(model, Vector3.new(1.4, 2, 0.9), Color3.fromRGB(45, 45, 55), nil)
	local hat = newPart(model, Vector3.new(1.3, 0.5, 1.3), Color3.fromRGB(240, 240, 245), nil)
	model.PrimaryPart = body
	model.Parent = folder
	return { def = def, model = model, parts = { body, head, legs, hat }, vis = -1 }
end

local function setVisible(ped: Ped, vis: number)
	if vis == ped.vis then
		return -- écrit seulement à l'aube et au crépuscule
	end
	ped.vis = vis
	for _, p in ipairs(ped.parts) do
		p.Transparency = 1 - vis
	end
end

local batch = MoveBatch.new() -- toutes les pièces de tous les piétons : un seul BulkMoveTo par image
local function place(ped: Ped, t: number, vis: number, dt: number, poseEvery: number)
	local st = stateOf(ped.def, t)
	local pos = worldPos(ped.def, st)
	local yaw
	if ped.def.rink then
		yaw = st.yaw
	elseif ped.def.street.axis == "x" then
		yaw = if st.dir > 0 then math.rad(-90) else math.rad(90)
	else
		yaw = if st.dir > 0 then math.rad(180) else 0
	end
	-- léger balancement quand il marche
	if ped.doll then
		if not ped.def.rink then
			ped.doll.ctl:play(if st.walking then "walk" else "idle")
		end
		-- patineur : penché vers l'intérieur du virage, autour de ses pieds (sens antihoraire : intérieur à gauche)
		local root = CFrame.new(pos) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, st.lean or 0) * CFrame.new(0, 3, 0)
		ped.doll:update(dt, root, batch, poseEvery)
		GearDress.follow(ped.head or {}, ped.doll.cframes[GearDress.HEAD], batch)
		setVisible(ped, vis)
		return
	end
	local bob = if st.walking then math.abs(math.sin(t * 6 + ped.def.phase * 10)) * 0.15 else 0
	local base = CFrame.new(pos + Vector3.new(0, bob, 0)) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, st.lean or 0)
	batch:push(ped.parts[3], base * CFrame.new(0, 1, 0))
	batch:push(ped.parts[1], base * CFrame.new(0, 3.3, 0))
	batch:push(ped.parts[2], base * CFrame.new(0, 5.15, 0))
	batch:push(ped.parts[4], base * CFrame.new(0, 5.75, 0))
	setVisible(ped, vis)
end

local function qualityIndex(): number
	local q = player:GetAttribute("Ski_Quality")
	return if type(q) == "number" then math.clamp(math.floor(q + 0.5), 1, 4) else AnimConfig.DefaultQuality
end

local acc = 1
local function step(dt: number)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local t = Workspace:GetServerTimeNow()
	local vis = PedestrianKit.daylight(cfg, Lighting.ClockTime)
	acc += dt
	if acc >= 0.5 then
		acc = 0
		local fx = AmbientKit.effectScale(player:GetAttribute("Ski_Quality"), player:GetAttribute("Ski_ReduceEffects"), player:GetAttribute("Ski_ParticleScale"))
		local cands = {}
		if vis > 0 then
			for _, def in ipairs(defs) do
				local pos = worldPos(def, stateOf(def, t))
				table.insert(cands, { id = def.id, dist = (pos - cam.CFrame.Position).Magnitude })
			end
		end
		local max = math.max(2, math.floor(cfg.maxActive * fx + 0.5))
		current = NpcSkierKit.select(cands, max, cfg.radius, current, 1.2)
		for id, ped in pairs(alive) do
			if not current[id] then
				ped.model:Destroy()
				alive[id] = nil
			end
		end
		for _, def in ipairs(defs) do
			if current[def.id] and not alive[def.id] then
				local ncfg = AnimConfig.Npc[qualityIndex()]
				local riggedNow = 0
				for _, other in pairs(alive) do
					if other.doll then
						riggedNow += 1
					end
				end
				alive[def.id] = build(def, riggedNow < ncfg.maxRigged)
			end
		end
	end
	local poseEvery = PerfBudget.DollPoseEvery[qualityIndex()]
	for _, ped in pairs(alive) do
		place(ped, t, vis, dt, poseEvery)
	end
	batch:flush(Workspace)
end
RunService.Heartbeat:Connect(function(dt)
	local t0 = Probe.start()
	step(dt)
	Probe.stop("pedestrians", t0)
end)
