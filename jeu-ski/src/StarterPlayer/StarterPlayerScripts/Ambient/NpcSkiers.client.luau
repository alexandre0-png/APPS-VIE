--!strict
-- NpcSkiers : skieurs figurants sur les pistes vertes, bleues et rouges (vie du village et des pistes). 100 % LOCAUX et cosmétiques :
-- aucun serveur, aucune réplication, aucune collision, aucun effet sur le jeu. Positions = fonction de l'heure serveur (Shared/NpcSkierKit),
-- identiques pour tous. Plafond : WorldLife.NpcSkiers.maxActive × échelle d'effets du joueur (Ski_Quality, Ski_ParticleScale, Ski_ReduceEffects).
-- NON TESTÉ DANS STUDIO.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local AmbientKit = require(Shared:WaitForChild("AmbientKit")) :: any
local Probe = require(Shared:WaitForChild("PerfProbe")) :: any
local NpcSkierKit = require(Shared:WaitForChild("NpcSkierKit")) :: any
local MoveBatch = require(Shared:WaitForChild("MoveBatch")) :: any
local PerfBudget = require(Config:WaitForChild("PerfBudget")) :: any
local GearDress = require(Shared:WaitForChild("GearDress")) :: any
local TrackKit = require(Shared:WaitForChild("TrackKit")) :: any
local TrackPrep = require(Shared:WaitForChild("TrackPrep")) :: any
local Tracks = require(Config:WaitForChild("Tracks")) :: any
local WorldLife = require(Config:WaitForChild("WorldLife")) :: any
-- Poupées articulées (clips AnimKit) pour les figurants proches ; au-delà du plafond, ancienne silhouette de 5 pièces.
local AnimConfig = require(Config:WaitForChild("AnimConfig")) :: any
local AnimGraphs = require(Config:WaitForChild("AnimGraphs")) :: any
local AnimDoll = require(script.Parent.Parent:WaitForChild("Anim"):WaitForChild("AnimDoll")) :: any

local cfg = WorldLife.NpcSkiers
if not cfg.enabled then
	return
end

local player = Players.LocalPlayer
local HYSTERESIS = 1.2
local SELECT_INTERVAL = 0.5 -- s : la sélection (qui existe) est recalculée à 2 Hz, le placement à chaque image

local trackDefs: { [string]: any } = {}
local tracksList = Tracks.list(false)
for _, def in ipairs(tracksList) do
	trackDefs[def.id] = def
end
local defs = NpcSkierKit.plan(tracksList, cfg)
local function prep(id: string): any
	return TrackPrep.get(TrackKit, trackDefs[id]) -- cache partagé entre les systèmes d'ambiance
end

local folder = Instance.new("Folder")
folder.Name = "NpcSkiersLocal"
folder:SetAttribute("Planned", #defs) -- lu par World/WorldAuditClient (définitions planifiées)
folder.Parent = Workspace

type Skier = { def: any, model: Model, parts: { BasePart }, trails: { Trail }, skis: { BasePart }, doll: any?, head: any, gear: { any }, fade: number }
local alive: { [string]: Skier } = {}
local currentSet: { [string]: boolean } = {}

local function effectScale(): number
	return AmbientKit.effectScale(player:GetAttribute("Ski_Quality"), player:GetAttribute("Ski_ReduceEffects"), player:GetAttribute("Ski_ParticleScale"))
end

local function newPart(model: Model, name: string, size: Vector3, color: Color3, material: Enum.Material, shape: Enum.PartType?): BasePart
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
	if shape then
		p.Shape = shape
	end
	p.Parent = model
	return p
end

local function build(def: any, withTrails: boolean, rigged: boolean): Skier
	local c = cfg.palette[def.colorIndex]
	local suit = Color3.fromRGB(c[1], c[2], c[3])
	local model = Instance.new("Model")
	model.Name = "Skieur_" .. def.id
	local body, doll
	if rigged then
		doll = AnimDoll.new(model, AnimGraphs.ski, { suit = suit, legs = Color3.fromRGB(40, 40, 46) })
		doll.ctl:setParam("tuck", 0.15, true)
		doll.ctl:play("ride")
		doll.ctl:update(def.colorIndex * 0.37, doll.pose) -- déphasage : les figurants ne bougent pas en chœur
		body = doll.parts[1]
	else
		body = newPart(model, "Body", Vector3.new(1.6, 2.6, 1), suit, Enum.Material.Fabric, nil)
		newPart(model, "Head", Vector3.new(1.1, 1.1, 1.1), Color3.fromRGB(230, 190, 160), Enum.Material.SmoothPlastic, Enum.PartType.Ball)
		newPart(model, "Hat", Vector3.new(1.3, 0.6, 1.3), Color3.fromRGB(40, 40, 46), Enum.Material.Fabric, nil)
	end
	local skiL = newPart(model, "SkiL", Vector3.new(0.35, 0.2, 4.4), Color3.fromRGB(35, 35, 40), Enum.Material.Plastic, nil)
	local skiR = newPart(model, "SkiR", Vector3.new(0.35, 0.2, 4.4), Color3.fromRGB(35, 35, 40), Enum.Material.Plastic, nil)
	-- figurants proches : mêmes skis, casque et masque que les joueurs (les pavés de ski restent le support invisible des traces)
	local head: any, gear = nil, {}
	if doll then
		head = GearDress.headgear(model, suit)
		for i, ski in ipairs({ skiL, skiR }) do
			gear[i] = GearDress.pieces("Equip_Ski", model, CFrame.identity, suit)
			if #gear[i] > 0 then
				ski.Transparency = 1
			end
		end
	end
	model.PrimaryPart = body
	local trails: { Trail } = {}
	if withTrails then
		for _, ski in ipairs({ skiL, skiR }) do
			local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
			a0.Position = Vector3.new(-0.15, 0, 2.2)
			a1.Position = Vector3.new(0.15, 0, 2.2)
			a0.Parent, a1.Parent = ski, ski
			local trail = Instance.new("Trail")
			trail.Attachment0, trail.Attachment1 = a0, a1
			trail.Lifetime = 2.2
			trail.MinLength = 0.8
			trail.FaceCamera = false
			trail.Color = ColorSequence.new(Color3.fromRGB(176, 190, 208))
			trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
			trail.Parent = ski
			table.insert(trails, trail)
		end
	end
	model.Parent = folder
	local parts: { BasePart } = {}
	for _, d in ipairs(model:GetChildren()) do
		-- un pavé de ski remplacé par son modèle reste invisible : il n'entre pas dans le fondu
		if d:IsA("BasePart") and not ((d == skiL and gear[1] and #gear[1] > 0) or (d == skiR and gear[2] and #gear[2] > 0)) then
			table.insert(parts, d)
		end
	end
	return { def = def, model = model, parts = parts, trails = trails, skis = { skiL, skiR }, doll = doll, head = head, gear = gear, fade = -1 }
end

local function setFade(sk: Skier, fade: number)
	if fade == sk.fade then
		return -- écrit seulement pendant le fondu d'apparition ou de disparition
	end
	sk.fade = fade
	for _, p in ipairs(sk.parts) do
		p.Transparency = 1 - fade
	end
end

local batch = MoveBatch.new() -- toutes les pièces de tous les figurants : un seul BulkMoveTo par image
local function place(sk: Skier, st: any, dt: number, poseEvery: number)
	local tp = prep(sk.def.trackId)
	local w = TrackKit.worldPoint(tp, st.s, st.lateral)
	local ahead = TrackKit.worldPoint(tp, st.s + 3, st.lateral)
	local gy = TrackKit.heightAt(tp, w.x, w.z)
	local gy2 = TrackKit.heightAt(tp, ahead.x, ahead.z)
	local pos = Vector3.new(w.x, gy, w.z)
	local fwd = Vector3.new(ahead.x - w.x, gy2 - gy, ahead.z - w.z)
	if fwd.Magnitude < 0.01 then
		return
	end
	local base = CFrame.lookAt(pos, pos + fwd) -- -Z dans le sens de la descente
	if sk.doll then
		-- virage doux : braquage lent propre à chaque figurant (cosmétique)
		sk.doll.ctl:setParam("lean", math.sin(os.clock() * 0.45 + sk.def.colorIndex * 1.7) * 0.6)
		-- semelles à 3 studs sous la HumanoidRootPart ; skis de 0,2 d'épaisseur
		sk.doll:update(dt, base * CFrame.new(0, 3.2, 0), batch, poseEvery)
	else
		local body, head, hat = sk.parts[1], sk.parts[2], sk.parts[3]
		local lean = CFrame.Angles(math.rad(-12), 0, 0)
		batch:push(body, base * CFrame.new(0, 2.1, 0) * lean)
		batch:push(head, base * CFrame.new(0, 3.9, -0.2))
		batch:push(hat, base * CFrame.new(0, 4.5, -0.2))
	end
	for i, ski in ipairs(sk.skis) do
		local at = base * CFrame.new(if i == 1 then -0.55 else 0.55, 0.1, 0)
		batch:push(ski, at)
		GearDress.follow(sk.gear[i] or {}, at, batch)
	end
	if sk.head then
		GearDress.follow(sk.head, sk.doll.cframes[GearDress.HEAD], batch)
	end
end

-- Sélection : distance caméra des figurants actifs, plafond selon l'échelle d'effets.
local function qualityIndex(): number
	local q = player:GetAttribute("Ski_Quality")
	return if type(q) == "number" then math.clamp(math.floor(q + 0.5), 1, 4) else AnimConfig.DefaultQuality
end

local function refresh(camPos: Vector3, t: number, fx: number)
	local cands = {}
	local distOf: { [string]: number } = {}
	for _, def in ipairs(defs) do
		local track = trackDefs[def.trackId]
		local st = NpcSkierKit.state(def, track.length, cfg, t)
		if st.active then
			local pt = TrackKit.pointAt(prep(def.trackId), st.s)
			local d = (Vector3.new(pt.x, pt.y, pt.z) - camPos).Magnitude
			table.insert(cands, { id = def.id, dist = d })
			distOf[def.id] = d
		end
	end
	local radius = if fx <= 0.5 then cfg.radius.mobile else cfg.radius.pc
	currentSet = NpcSkierKit.select(cands, NpcSkierKit.maxActive(cfg, fx), radius, currentSet, HYSTERESIS)
	for id, sk in pairs(alive) do
		if not currentSet[id] then
			sk.model:Destroy()
			alive[id] = nil
		end
	end
	for _, def in ipairs(defs) do
		if currentSet[def.id] and not alive[def.id] then
			local ncfg = AnimConfig.Npc[qualityIndex()]
			local riggedNow = 0
			for _, other in pairs(alive) do
				if other.doll then
					riggedNow += 1
				end
			end
			local rigged = riggedNow < ncfg.maxRigged and (distOf[def.id] or math.huge) <= ncfg.riggedRadius
			alive[def.id] = build(def, fx >= cfg.trailMinScale, rigged)
		end
	end
	-- réglages abaissés en cours de partie : les traces existantes sont coupées
	if fx < cfg.trailMinScale then
		for _, sk in pairs(alive) do
			for _, trail in ipairs(sk.trails) do
				trail.Enabled = false
			end
		end
	end
end

local acc = SELECT_INTERVAL
local function step(dt: number)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local t = Workspace:GetServerTimeNow()
	acc += dt
	if acc >= SELECT_INTERVAL then
		acc = 0
		refresh(cam.CFrame.Position, t, effectScale())
	end
	local poseEvery = PerfBudget.DollPoseEvery[qualityIndex()]
	for id, sk in pairs(alive) do
		local st = NpcSkierKit.state(sk.def, trackDefs[sk.def.trackId].length, cfg, t)
		if st.active then
			place(sk, st, dt, poseEvery)
			setFade(sk, st.fade)
		else
			sk.model:Destroy() -- fin de descente : le figurant disparaît (réapparaît au départ à son prochain cycle)
			alive[id] = nil
			currentSet[id] = nil
		end
	end
	batch:flush(Workspace)
end
RunService.Heartbeat:Connect(function(dt)
	local t0 = Probe.start()
	step(dt)
	Probe.stop("npc", t0)
end)
