--!strict
-- AnimBinding : adaptateur Roblox du moteur AnimKit. Lit les Motor6D R15 d'un personnage et y écrit une pose
-- (Motor6D.Transform), côté client uniquement et en PreSimulation (après l'Animator par défaut). Aucun effet sur la physique.
-- Non vérifié hors Studio : docs/CHECKLIST-TEST-STUDIO.md, section Animations.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimKit")) :: any
local Rig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimRig")) :: any
local Takeover = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimTakeover")) :: any
local AnimConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("AnimConfig")) :: any
local Handoff = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimHandoff")) :: any
local LinkConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("GlisseLink")) :: any
local RunService = game:GetService("RunService")

local AnimBinding = {}
AnimBinding.__index = AnimBinding

-- Bibliothèque de clips (chargés à la demande, compilés une fois) ----------------------------------------------------------
local clipsIndex: any = nil
local compiled: { [string]: any } = {}

function AnimBinding.getClip(name: string): any?
	local c = compiled[name]
	if c ~= nil then
		return if c == false then nil else c
	end
	if clipsIndex == nil then
		local ok, idx = pcall(function()
			return require(ReplicatedStorage:WaitForChild("Config", 10):WaitForChild("AnimClips", 10) :: ModuleScript)
		end)
		if not ok then
			warn("[Anim] clips indisponibles : " .. tostring(idx))
			clipsIndex = {
				raw = function()
					return nil
				end,
			}
		else
			clipsIndex = idx
		end
	end
	local raw = clipsIndex.raw(name)
	if raw == nil then
		compiled[name] = false
		return nil
	end
	local clip = Kit.compile(raw)
	compiled[name] = clip
	return clip
end

-- Prise de contrôle : coupe le script Animate et les pistes de l'Animator pendant qu'un clip pilote les Motor6D (comptage de références) ---
local function animatorOf(character: Model): Animator?
	local hum = character:FindFirstChildOfClass("Humanoid")
	return hum and hum:FindFirstChildOfClass("Animator")
end

local takeover = Takeover.new({
	disable = function(character: Model)
		local animate = character:FindFirstChild("Animate")
		if animate and animate:IsA("LocalScript") then
			local was = animate.Enabled
			animate.Enabled = false
			return was
		end
		return nil
	end,
	restore = function(character: Model, was: any)
		-- joueur local à ski : GlisseClient garde Animate coupé (il le rend lui-même au retour à pied)
		local lp = Players.LocalPlayer
		if lp and lp.Character == character and lp:GetAttribute("Ski_Riding") == true then
			return
		end
		local animate = character:FindFirstChild("Animate")
		if was == true and animate and animate:IsA("LocalScript") then
			animate.Enabled = true
		end
	end,
	stopTracks = function(character: Model)
		local animator = animatorOf(character)
		if animator then
			for _, track in animator:GetPlayingAnimationTracks() do
				track:Stop(0.1)
			end
		end
	end,
	connect = function(character: Model)
		local animator = animatorOf(character)
		local conn = if animator
			then animator.AnimationPlayed:Connect(function(track)
				track:Stop(0)
			end)
			else nil
		local died = character.Destroying:Once(function()
			AnimBinding.takeover:destroy(character)
		end)
		return function()
			if conn then
				conn:Disconnect()
			end
			died:Disconnect()
		end
	end,
	mark = function(character: Model, on: boolean)
		character:SetAttribute(AnimConfig.Takeover.attr, if on then true else nil)
	end,
})
AnimBinding.takeover = takeover

-- Passage de témoin entre systèmes (Shared/AnimHandoff) : un seul écrivain par image et par personnage, fondu au changement.
-- Tous les systèmes écrivent en PreSimulation ; le compteur d'images avance en PostSimulation (après eux, avant l'image suivante).
local handoff = Handoff.new(LinkConfig.handoff)
local frameId, frameDt, frameCounted = 0, 1 / 60, false
do
	local ok = pcall(function()
		RunService.PostSimulation:Connect(function(dt: number)
			frameId += 1
			frameDt = math.clamp(dt, 0, 0.5) -- durée réelle de l'image : une image longue ne rend pas le propriétaire « inactif »
		end)
	end)
	frameCounted = ok
end
AnimBinding.handoff = handoff

-- Liaison ------------------------------------------------------------------------------------------------------------------
-- Retourne nil si le personnage n'est pas un R15 complet (R6 : repli sur l'ancien rendu procédural).
-- system : "glisse", "foot", "scene", "emote" (fondu et arbitrage entre systèmes) ; nil = liaison isolée (aperçu boutique).
function AnimBinding.new(character: Model, system: string?): any?
	local motors = {}
	local found = 0
	for _, d in character:GetDescendants() do
		if Rig.isJoint(d) then
			for j = 1, 15 do
				if Rig.MOTOR[Rig.JOINTS[j]] == d.Name and motors[j] == nil then
					motors[j] = d
					found += 1
				end
			end
		end
	end
	if found < 15 then
		return nil
	end
	local hum = character:FindFirstChildOfClass("Humanoid")
	local scaleValue = hum and hum:FindFirstChild("BodyHeightScale")
	local self: any = setmetatable({
		character = character,
		motors = motors,
		pose = Kit.newPose(),
		system = system,
		humanoid = hum,
		hrp = character:FindFirstChild("HumanoidRootPart"),
		bodyScale = if scaleValue and scaleValue:IsA("NumberValue") then scaleValue.Value else 1,
		rootScale = 1,
	}, AnimBinding)
	self:measure()
	return self
end

-- Échelle de l'avatar, relue à chaque écriture : l'apparence (donc HipHeight) arrive souvent après le personnage.
function AnimBinding:measure()
	local hum, hrp = self.humanoid, self.hrp
	self.rootScale = Rig.avatarScale(hum and hum.HipHeight, hrp and hrp:IsA("BasePart") and hrp.Size.Y, self.bodyScale)
end

function AnimBinding:valid(): boolean
	local m = self.motors[1]
	return m ~= nil and m.Parent ~= nil
end

-- Écrit une pose AnimKit dans les Motor6D. Retourne false (rien d'écrit) si un autre système a déjà écrit ce personnage
-- pendant cette image ; au changement de système, la pose est fondue depuis la dernière pose écrite (modifiée sur place).
function AnimBinding:write(pose: any): boolean
	if self.system then
		if not frameCounted then
			frameId += 1 -- pas de signal d'image (moteur de test) : l'arbitrage par image est neutralisé, le fondu reste actif
		end
		if not Handoff.write(handoff, self.character, self.system, frameId, os.clock(), pose, frameDt) then
			return false
		end
	end
	self:measure()
	local q, p = pose.q, pose.p
	local rs = self.rootScale
	for j = 1, 15 do
		local motor = self.motors[j]
		if motor and pose.has[j] then
			local o = (j - 1) * 4
			if j == 1 then
				motor.Transform = CFrame.new(p[1] * rs, p[2] * rs, p[3] * rs, q[o + 1], q[o + 2], q[o + 3], q[o + 4])
			else
				motor.Transform = CFrame.new(0, 0, 0, q[o + 1], q[o + 2], q[o + 3], q[o + 4])
			end
		end
	end
	return true
end

function AnimBinding:acquire()
	if not self.held then
		self.held = true
		takeover:acquire(self.character)
	end
end

function AnimBinding:release()
	if self.held then
		self.held = false
		takeover:release(self.character)
	end
	self:reset()
end

function AnimBinding:reset()
	for j = 1, 15 do
		local motor = self.motors[j]
		if motor then
			motor.Transform = CFrame.identity
		end
	end
end

return AnimBinding
