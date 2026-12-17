--!strict
-- GlisseAnimator : applique GlissePose aux Motor6D (R15) du joueur local, et anime aussi les autres skieurs à partir
-- de ce qui est répliqué (CFrame/vitesse de la HumanoidRootPart, attributs GlisseDiscipline / GlisseState),
-- car Motor6D.Transform n'est pas répliqué. Écrit en PreSimulation, après l'Animator.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Registre local des personnages animés par un emote (Shared/EmoteState) : leurs articulations appartiennent à l'emote.
local EmoteState = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("EmoteState")) :: any

local GlisseAnimator = {}
GlisseAnimator.__index = GlisseAnimator

local JOINTS = {
	"LeftHip",
	"RightHip",
	"LeftKnee",
	"RightKnee",
	"LeftAnkle",
	"RightAnkle",
	"Waist",
	"Neck",
	"LeftShoulder",
	"RightShoulder",
	"LeftElbow",
	"RightElbow",
}

local function findMotors(character: Model): { [string]: Motor6D }
	local motors = {}
	for _, d in character:GetDescendants() do
		if d:IsA("Motor6D") then
			motors[d.Name] = d
		end
	end
	return motors
end

function GlisseAnimator.new(cfg: any, Pose: any): any
	return setmetatable({
		cfg = cfg,
		Pose = Pose,
		rigs = {} :: { [Model]: any }, -- personnage -> { motors, pose, lastPos }
	}, GlisseAnimator)
end

function GlisseAnimator:_rig(character: Model): any
	local rig = self.rigs[character]
	if rig == nil or rig.motors.Root == nil or rig.motors.Root.Parent == nil then
		local fresh = rig == nil
		rig = { motors = findMotors(character), pose = self.Pose.new(), proxy = nil }
		self.rigs[character] = rig
		if fresh then
			-- une seule connexion par personnage (pas à chaque reconstruction du rig)
			character.Destroying:Once(function()
				self.rigs[character] = nil
			end)
		end
	end
	return rig
end

function GlisseAnimator:apply(character: Model, s: any, discipline: string, dt: number)
	if EmoteState.isActive(character) then
		return -- un emote pilote les Motor6D de ce personnage : on ne les réécrit pas
	end
	local rig = self:_rig(character)
	local out = self.Pose.update(rig.pose, self.cfg, s, discipline, dt)
	local m = rig.motors
	for _, name in JOINTS do
		local motor = m[name]
		local a = out.joints[name]
		if motor then
			motor.Transform = if a then CFrame.Angles(a[1], a[2], a[3]) else CFrame.identity
		end
	end
	local root = m.Root
	if root then
		root.Transform = CFrame.new(0, -out.rootDrop, 0)
	end
end

function GlisseAnimator:clear(character: Model)
	local rig = self.rigs[character]
	if rig then
		for _, motor in rig.motors do
			motor.Transform = CFrame.identity
		end
		self.rigs[character] = nil
	end
end

-- Autres joueurs : état approximé depuis la réplication.
function GlisseAnimator:updateOthers(localPlayer: Player, dt: number)
	local cam = workspace.CurrentCamera
	local eye = if cam then cam.CFrame.Position else Vector3.zero
	local maxD = self.cfg.pose.othersMaxDistance
	for _, player in Players:GetPlayers() do
		if player ~= localPlayer then
			local character = player.Character
			local disc = character and character:GetAttribute("GlisseDiscipline")
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if character and root and (disc == "ski" or disc == "snowboard") and (root.Position - eye).Magnitude <= maxD then
				local rig = self:_rig(character)
				local proxy = rig.proxy
				if not proxy then
					proxy = { tuck = 0, jumpCharge = 0, lastImpact = 0, bumpOffset = 0, stability = 1, bank = 0 }
					rig.proxy = proxy
				end
				local vel = root.AssemblyLinearVelocity
				local speed = vel.Magnitude
				local state = character:GetAttribute("GlisseState")
				proxy.speed = speed
				proxy.crashed = state == 2
				proxy.grounded = state ~= 1
				proxy.tuck = math.clamp((speed - 55) / 30, 0, 1)
				-- roulis de la racine (la racine porte l'inclinaison de virage)
				-- (ski : axe droit du corps ; planche de profil : axe avant du corps). Signe à valider dans Studio.
				local axis = if disc == "snowboard" then root.CFrame.LookVector else root.CFrame.RightVector
				proxy.bank = math.asin(math.clamp(-axis.Y, -1, 1))
				self:apply(character, proxy, disc, dt)
			end
		end
	end
end

return GlisseAnimator
