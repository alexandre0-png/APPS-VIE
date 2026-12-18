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
local TrackKit = require(Shared:WaitForChild("TrackKit")) :: any
local Tracks = require(Config:WaitForChild("Tracks")) :: any
local WorldLife = require(Config:WaitForChild("WorldLife")) :: any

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
local prepCache: { [string]: any } = {}
local function prep(id: string): any
	local p = prepCache[id]
	if not p then
		p = TrackKit.prepare(trackDefs[id], 4)
		prepCache[id] = p
	end
	return p
end

local folder = Instance.new("Folder")
folder.Name = "NpcSkiersLocal"
folder:SetAttribute("Planned", #defs) -- lu par World/WorldAuditClient (définitions planifiées)
folder.Parent = Workspace

type Skier = { def: any, model: Model, parts: { BasePart }, trails: { Trail } }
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

local function build(def: any, withTrails: boolean): Skier
	local c = cfg.palette[def.colorIndex]
	local suit = Color3.fromRGB(c[1], c[2], c[3])
	local model = Instance.new("Model")
	model.Name = "Skieur_" .. def.id
	local body = newPart(model, "Body", Vector3.new(1.6, 2.6, 1), suit, Enum.Material.Fabric, nil)
	newPart(model, "Head", Vector3.new(1.1, 1.1, 1.1), Color3.fromRGB(230, 190, 160), Enum.Material.SmoothPlastic, Enum.PartType.Ball)
	newPart(model, "Hat", Vector3.new(1.3, 0.6, 1.3), Color3.fromRGB(40, 40, 46), Enum.Material.Fabric, nil)
	local skiL = newPart(model, "SkiL", Vector3.new(0.35, 0.2, 4.4), Color3.fromRGB(35, 35, 40), Enum.Material.Plastic, nil)
	local skiR = newPart(model, "SkiR", Vector3.new(0.35, 0.2, 4.4), Color3.fromRGB(35, 35, 40), Enum.Material.Plastic, nil)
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
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	return { def = def, model = model, parts = parts, trails = trails }
end

local function setFade(sk: Skier, fade: number)
	local tr = 1 - fade
	for _, p in ipairs(sk.parts) do
		p.Transparency = tr
	end
end

local function place(sk: Skier, st: any)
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
	local body, head, hat = sk.parts[1], sk.parts[2], sk.parts[3]
	local lean = CFrame.Angles(math.rad(-12), 0, 0)
	body.CFrame = base * CFrame.new(0, 2.1, 0) * lean
	head.CFrame = base * CFrame.new(0, 3.9, -0.2)
	hat.CFrame = base * CFrame.new(0, 4.5, -0.2)
	sk.parts[4].CFrame = base * CFrame.new(-0.55, 0.1, 0)
	sk.parts[5].CFrame = base * CFrame.new(0.55, 0.1, 0)
end

-- Sélection : distance caméra des figurants actifs, plafond selon l'échelle d'effets.
local function refresh(camPos: Vector3, t: number, fx: number)
	local cands = {}
	for _, def in ipairs(defs) do
		local track = trackDefs[def.trackId]
		local st = NpcSkierKit.state(def, track.length, cfg, t)
		if st.active then
			local pt = TrackKit.pointAt(prep(def.trackId), st.s)
			table.insert(cands, { id = def.id, dist = (Vector3.new(pt.x, pt.y, pt.z) - camPos).Magnitude })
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
			alive[def.id] = build(def, fx >= cfg.trailMinScale)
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
	for id, sk in pairs(alive) do
		local st = NpcSkierKit.state(sk.def, trackDefs[sk.def.trackId].length, cfg, t)
		if st.active then
			place(sk, st)
			setFade(sk, st.fade)
		else
			sk.model:Destroy() -- fin de descente : le figurant disparaît (réapparaît au départ à son prochain cycle)
			alive[id] = nil
			currentSet[id] = nil
		end
	end
end
RunService.Heartbeat:Connect(function(dt)
	local t0 = Probe.start()
	step(dt)
	Probe.stop("npc", t0)
end)
