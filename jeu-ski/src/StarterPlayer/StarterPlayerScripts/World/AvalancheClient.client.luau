--!strict
-- AvalancheClient : avalanche de signalisation sur les zones de neige profonde des itinéraires freeride. 100 % LOCALE et VISUELLE :
-- nuage de neige qui descend le long du talus, hors de la zone jouable ; aucune force, aucun dégât, aucun Remote ; Glisse l'ignore.
-- Cycle déterministe sur l'heure serveur (Shared/AvalancheKit) : avertissement (cloche), coulée (grondement), retombée.
-- Sons : clés de Config/Sounds (cloche, vent_fort_loop), via le groupe « Effects ». NON TESTÉ DANS STUDIO.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local AmbientKit = require(Shared:WaitForChild("AmbientKit")) :: any
local Probe = require(Shared:WaitForChild("PerfProbe")) :: any
local AvalancheKit = require(Shared:WaitForChild("AvalancheKit")) :: any
local TrackKit = require(Shared:WaitForChild("TrackKit")) :: any
local TrackPrep = require(Shared:WaitForChild("TrackPrep")) :: any
local Tracks = require(Config:WaitForChild("Tracks")) :: any
local Sounds = require(Config:WaitForChild("Sounds")) :: any
local WorldLife = require(Config:WaitForChild("WorldLife")) :: any

local cfg = WorldLife.Avalanche
if not cfg.enabled then
	return
end

local player = Players.LocalPlayer
local tracksList = Tracks.list(false)
local trackDefs: { [string]: any } = {}
for _, def in ipairs(tracksList) do
	trackDefs[def.id] = def
end
local slots = AvalancheKit.plan(tracksList, cfg)
if #slots == 0 then
	return
end

local function prep(id: string): any
	return TrackPrep.get(TrackKit, trackDefs[id]) -- cache partagé entre les systèmes d'ambiance
end

local folder = Instance.new("Folder")
folder.Name = "AvalancheLocal"
folder.Parent = Workspace

type Live = { slot: any, part: Part, emitter: ParticleEmitter, rumble: Sound?, warned: boolean }
local live: { [string]: Live } = {}

local function effectScale(): number
	return AmbientKit.effectScale(player:GetAttribute("Ski_Quality"), player:GetAttribute("Ski_ReduceEffects"), player:GetAttribute("Ski_ParticleScale"))
end

local function makeSound(key: string, volume: number, looped: boolean, parent: Instance): Sound?
	local entry = Sounds[key]
	if type(entry) ~= "table" or type(entry.id) ~= "number" or entry.id == 0 then
		return nil -- son absent ou non approuvé : ignoré sans erreur
	end
	local s = Instance.new("Sound")
	s.Name = "Avalanche_" .. key
	s.SoundId = "rbxassetid://" .. tostring(entry.id)
	s.Volume = volume
	s.Looped = looped
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 40
	s.RollOffMaxDistance = 320
	local group = SoundService:FindFirstChild("Effects")
	if group and group:IsA("SoundGroup") then
		s.SoundGroup = group
	end
	s.Parent = parent
	return s
end

local function build(slot: any): Live
	local part = Instance.new("Part")
	part.Name = "Avalanche_" .. slot.id
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(6, 6, 6)
	part.Parent = folder
	local emitter = Instance.new("ParticleEmitter")
	emitter.Rate = 0
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-25, 25)
	emitter.Lifetime = NumberRange.new(2.2, 3.6)
	emitter.Speed = NumberRange.new(6, 14)
	emitter.SpreadAngle = Vector2.new(60, 40)
	emitter.Acceleration = Vector3.new(0, -3, 0)
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 5), NumberSequenceKeypoint.new(1, 16) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	emitter.Color = ColorSequence.new(Color3.fromRGB(238, 244, 250))
	emitter.LightInfluence = 0.8
	emitter.Parent = part
	local rumble = makeSound(cfg.sounds.rumble, 0, true, part)
	return { slot = slot, part = part, emitter = emitter, rumble = rumble, warned = false }
end

local function headCFrame(slot: any, progress: number): CFrame
	local tp = prep(slot.trackId)
	local s = AvalancheKit.headS(slot, progress)
	local w = TrackKit.worldPoint(tp, s, slot.lateral)
	local gy = TrackKit.heightAt(tp, w.x, w.z)
	return CFrame.new(w.x, gy + 3, w.z)
end

local acc = 0
local function step(dt: number)
	acc += dt
	if acc < 0.1 then
		return
	end
	acc = 0
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local t = Workspace:GetServerTimeNow()
	local fx = effectScale()
	local radius = if fx <= 0.5 then cfg.radius.mobile else cfg.radius.pc
	local camPos = cam.CFrame.Position
	local activeCount = 0
	for _, slot in ipairs(slots) do
		local st = AvalancheKit.state(slot, cfg, t)
		local entry = live[slot.id]
		local origin = headCFrame(slot, 0)
		local near = (origin.Position - camPos).Magnitude < radius * (if entry then 1.2 else 1)
		local wanted = near and st.phase ~= "idle" and activeCount < cfg.maxActive
		if wanted then
			activeCount += 1
			if not entry then
				entry = build(slot)
				live[slot.id] = entry
			end
			local e = entry :: Live
			if st.phase == "warn" then
				e.part.CFrame = origin
				e.emitter.Rate = 0
				if not e.warned then
					e.warned = true
					local bell = makeSound(cfg.sounds.warn, cfg.volume.warn, false, e.part)
					if bell then
						bell:Play()
						bell.Ended:Once(function()
							bell:Destroy()
						end)
					end
				end
			elseif st.phase == "run" or st.phase == "settle" then
				e.part.CFrame = headCFrame(slot, st.progress)
				e.emitter.Rate = math.floor(cfg.rate * st.intensity * fx)
				if e.rumble then
					e.rumble.Volume = cfg.volume.rumble * st.intensity
					if not e.rumble.IsPlaying then
						e.rumble:Play()
					end
				end
			end
		elseif entry then
			entry.part:Destroy()
			live[slot.id] = nil
		end
		if entry and st.phase == "idle" then
			entry.warned = false
		end
	end
end
RunService.Heartbeat:Connect(function(dt)
	local t0 = Probe.start()
	step(dt)
	Probe.stop("avalanche", t0)
end)
