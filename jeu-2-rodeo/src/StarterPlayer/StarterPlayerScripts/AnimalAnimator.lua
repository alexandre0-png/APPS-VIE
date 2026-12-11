-- AnimalAnimator (client) : pilote les articulations « J_<Groupe> » des animaux riggues (AnimalRig, tag « WRAnimal »)
-- en ecrivant Motor6D.Transform a partir de AnimProfiles.pose. Cosmetique et local : aucune replication, aucun effet sur le jeu.
-- Budget (audit V2 §2.4) : <= 16 rigs animes a pleine cadence (8 sur mobile) ; < 70 studs 60 Hz, 70-140 studs 20 Hz, au-dela pose figee.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local AnimProfiles = require(WildRush:WaitForChild("AnimProfiles"))

local AnimalAnimator = {}
local TAG = "WRAnimal"
local NEAR, FAR = 70, 140

local rigs = {} -- [model] = { Joints = { [groupe] = Motor6D }, Next = prochaine mise a jour }

local function register(model: Instance)
	if rigs[model] or not model:IsA("Model") then
		return
	end
	local joints = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") and string.sub(d.Name, 1, 2) == "J_" then
			joints[string.sub(d.Name, 3)] = d
		end
	end
	rigs[model] = { Joints = joints, Next = 0 }
end

local function unregister(model: Instance)
	rigs[model] = nil
end

function AnimalAnimator.start()
	for _, m in ipairs(CollectionService:GetTagged(TAG)) do
		register(m)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(register)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(unregister)
	local maxFull = (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled) and 8 or 16
	RunService.RenderStepped:Connect(function()
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local camPos = cam.CFrame.Position
		local t = os.clock()
		local full = 0
		for model, rig in pairs(rigs) do
			if model.Parent == nil then
				rigs[model] = nil
			elseif t >= rig.Next then
				local pivotPos = model:GetPivot().Position
				local dist = (pivotPos - camPos).Magnitude
				if dist < FAR then
					local rate = 1 / 60
					if dist >= NEAR or full >= maxFull then
						rate = 1 / 20
					else
						full += 1
					end
					rig.Next = t + rate
					local species = model:GetAttribute("AnimSpecies")
					local pose = AnimProfiles.pose(
						species or "Buffalo",
						model:GetAttribute("AnimState") or "idle",
						t,
						model:GetAttribute("AnimSpeed") or 0,
						model:GetAttribute("AnimSeed") or 0
					)
					for group, joint in pairs(rig.Joints) do
						local p = pose[group]
						if p then
							joint.Transform = CFrame.Angles(p.rx, p.ry, p.rz)
						end
					end
				else
					rig.Next = t + 0.25 -- hors portee : pose figee, on ne reverifie que 4 fois par seconde
				end
			end
		end
	end)
end

return AnimalAnimator
