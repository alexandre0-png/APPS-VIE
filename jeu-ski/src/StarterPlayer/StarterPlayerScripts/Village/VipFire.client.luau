--!strict
-- VipFire (client) : cheminée du salon Station VIP, animée LOCALEMENT (flamme, braises, lueur vacillante) autour des pièces taguées
-- `VipFire`. Aucune réplication ; actif seulement à moins de 90 studs ; débit réduit selon la qualité et la réduction d'effets.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AmbientKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AmbientKit")) :: any
local player = Players.LocalPlayer
local ACTIVE = 90

type Fire = { part: BasePart, flame: ParticleEmitter, light: PointLight, seed: number }
local fires: { [BasePart]: Fire } = {}

local function build(part: BasePart): Fire
	local att = Instance.new("Attachment")
	att.Position = Vector3.new(0, part.Size.Y / 2 - 0.5, 0)
	att.Parent = part
	local flame = Instance.new("ParticleEmitter")
	flame.Rate = 0
	flame.Texture = "rbxasset://textures/particles/fire_main.dds"
	flame.Rotation = NumberRange.new(-20, 20)
	flame.Lifetime = NumberRange.new(0.5, 1.0)
	flame.Speed = NumberRange.new(2, 4)
	flame.SpreadAngle = Vector2.new(14, 14)
	flame.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.4), NumberSequenceKeypoint.new(1, 0.1) })
	flame.Color = ColorSequence.new(Color3.fromRGB(255, 190, 80), Color3.fromRGB(230, 80, 30))
	flame.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	flame.LightEmission = 0.8
	flame.EmissionDirection = Enum.NormalId.Top
	flame.Parent = att
	local light = Instance.new("PointLight")
	light.Range = 26
	light.Color = Color3.fromRGB(255, 160, 80)
	light.Brightness = 0
	light.Shadows = false
	light.Parent = part
	return { part = part, flame = flame, light = light, seed = part.Position.X * 0.13 + part.Position.Z * 0.07 }
end

local function onAdded(inst: Instance)
	if inst:IsA("BasePart") and not fires[inst] then
		fires[inst] = build(inst)
	end
end
for _, inst in ipairs(CollectionService:GetTagged("VipFire")) do
	onAdded(inst)
end
CollectionService:GetInstanceAddedSignal("VipFire"):Connect(onAdded)
CollectionService:GetInstanceRemovedSignal("VipFire"):Connect(function(inst)
	local f = fires[inst :: BasePart]
	if f then
		f.flame:Destroy()
		f.light:Destroy()
		fires[inst :: BasePart] = nil
	end
end)

RunService.Heartbeat:Connect(function()
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local fx = AmbientKit.effectScale(player:GetAttribute("Ski_Quality"), player:GetAttribute("Ski_ReduceEffects"), player:GetAttribute("Ski_ParticleScale"))
	local t = os.clock()
	for _, f in pairs(fires) do
		local near = (f.part.Position - cam.CFrame.Position).Magnitude < ACTIVE
		f.flame.Rate = if near and fx >= 0.1 then math.floor(28 * fx) else 0
		-- lueur vacillante déterministe (somme de sinus), nulle hors de portée
		f.light.Brightness = if near then 1.2 + 0.5 * math.sin(t * 7 + f.seed) * math.sin(t * 3.1 + f.seed * 2) else 0
	end
end)
