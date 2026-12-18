--!strict
-- AnimBinding : adaptateur Roblox du moteur AnimKit. Lit les Motor6D R15 d'un personnage et y écrit une pose
-- (Motor6D.Transform), côté client uniquement et en PreSimulation (après l'Animator par défaut). Aucun effet sur la physique.
-- Non vérifié hors Studio : docs/CHECKLIST-TEST-STUDIO.md, section Animations.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimKit")) :: any
local Rig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimRig")) :: any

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

-- Liaison ------------------------------------------------------------------------------------------------------------------
-- Retourne nil si le personnage n'est pas un R15 complet (R6 : repli sur l'ancien rendu procédural).
function AnimBinding.new(character: Model): any?
	local motors = {}
	local found = 0
	for _, d in character:GetDescendants() do
		if d:IsA("Motor6D") then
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
	return setmetatable({
		character = character,
		motors = motors,
		pose = Kit.newPose(),
		rootScale = if scaleValue and scaleValue:IsA("NumberValue") then scaleValue.Value else 1,
	}, AnimBinding)
end

function AnimBinding:valid(): boolean
	local m = self.motors[1]
	return m ~= nil and m.Parent ~= nil
end

-- Écrit une pose AnimKit dans les Motor6D.
function AnimBinding:write(pose: any)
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
