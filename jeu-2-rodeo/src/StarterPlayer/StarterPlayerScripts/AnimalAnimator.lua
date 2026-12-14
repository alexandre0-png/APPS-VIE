-- AnimalAnimator (client) : pilote les articulations « J_<Groupe> » des animaux riggues (AnimalRig, tag « WRAnimal »)
-- en ecrivant Motor6D.Transform a partir de AnimProfiles.pose. Cosmetique et local : aucune replication, aucun effet sur le jeu.
-- Niveaux de detail : AnimLod (pur, teste). Distance mesuree depuis le CAVALIER (audit final E1 : depuis la camera, a
-- ~150 studs en portrait, tout restait fige) ; < 90 studs 60 Hz (16 rigs, 8 sur mobile), 90-120 20 Hz, 120-160 8 Hz sans
-- ombre, au-dela pose figee sans ombre ; au plus 30 rigs animes (les plus proches). Le plan est recalcule 4 fois par seconde.
-- Streaming (audit E6) : un rig recu sans ses articulations est recense a nouveau (au plus une fois par seconde).
-- Surbrillances : HighlightBudget (limite Roblox de 31) demarre ici, sans nouvelle locale dans le script client.
-- Atterrissage : attribut LOCAL « WRLand » (0..1, ecrit par RideFX sur la monture du joueur) : pattes flechies
-- (LandingPose.crouch) et la cabre « buck » du rebond serveur remplacee par le galop (la compression doit se lire).
-- Gel : AnimalAnimator.setFrozen(true) pendant la pause solo (les pattes ne galopent plus sur place).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local AnimProfiles = require(WildRush:WaitForChild("AnimProfiles"))
local AnimLod = require(WildRush:WaitForChild("AnimLod"))
local DeviceProfile = require(WildRush:WaitForChild("DeviceProfile"))
local LandingPose = require(WildRush:WaitForChild("LandingPose"))

local AnimalAnimator = {}
local TAG = "WRAnimal"
local PLAN_EVERY = 0.25
local RESCAN_EVERY = 1

local rigs = {} -- [model] = { Joints, Parts, Count, Next, Interval, Shadow, ScanT }
local frozen = false

function AnimalAnimator.setFrozen(on: boolean)
	frozen = on == true
end

local function scan(model: Instance, rig)
	local joints, parts, count = {}, {}, 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") and string.sub(d.Name, 1, 2) == "J_" then
			joints[string.sub(d.Name, 3)] = d
			count += 1
		elseif d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	rig.Joints, rig.Parts, rig.Count = joints, parts, count
end

local function register(model: Instance)
	if rigs[model] or not model:IsA("Model") then
		return
	end
	local rig = { Next = 0, Interval = nil, Shadow = true, ScanT = 0 }
	scan(model, rig)
	rigs[model] = rig
end

local function unregister(model: Instance)
	rigs[model] = nil
end

local function setShadow(rig, on: boolean)
	if rig.Shadow == on then
		return
	end
	rig.Shadow = on
	for _, p in ipairs(rig.Parts) do
		pcall(function()
			p.CastShadow = on
		end)
	end
end

local function riderPosition(): Vector3?
	local player = Players.LocalPlayer
	local character = player and player.Character
	local root = character and (character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart)
	return root and root.Position or nil
end

local function replan(t: number, maxFull: number)
	local cam = workspace.CurrentCamera
	local focus = AnimLod.focus(riderPosition(), cam and cam.Focus.Position, cam and cam.CFrame.Position)
	if not focus then
		return
	end
	local models, dists = {}, {}
	for model, rig in pairs(rigs) do
		if model.Parent == nil then
			rigs[model] = nil
		else
			if rig.Count == 0 and t >= rig.ScanT then
				rig.ScanT = t + RESCAN_EVERY
				scan(model, rig) -- rig livre incomplet par le streaming : on recense a nouveau
			end
			table.insert(models, model)
			table.insert(dists, (model:GetPivot().Position - focus).Magnitude)
		end
	end
	local plan = AnimLod.plan(dists, maxFull, AnimLod.MaxActive)
	for i, model in ipairs(models) do
		local rig, p = rigs[model], plan[i]
		rig.Interval = p.Interval
		setShadow(rig, p.Shadow)
	end
end

function AnimalAnimator.start()
	for _, m in ipairs(CollectionService:GetTagged(TAG)) do
		register(m)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(register)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(unregister)
	pcall(function()
		require(WildRush:WaitForChild("HighlightBudget")).start()
	end)
	local maxFull = AnimLod.maxFull(DeviceProfile.fromServices(UserInputService, nil, nil).Quality == "Low")
	local planT = 0
	RunService.RenderStepped:Connect(function()
		if frozen then
			return -- pause solo : poses figees
		end
		local t = os.clock()
		if t >= planT then
			planT = t + PLAN_EVERY
			replan(t, maxFull)
		end
		for model, rig in pairs(rigs) do
			if rig.Interval and t >= rig.Next and model.Parent ~= nil then
				rig.Next = t + rig.Interval
				local land = model:GetAttribute("WRLand")
				local state = model:GetAttribute("AnimState") or "idle"
				local crouch = nil
				if type(land) == "number" and land > 0 then
					crouch = LandingPose.crouch(land)
					if state == "buck" then
						state = "run"
					end
				end
				local pose = AnimProfiles.pose(
					model:GetAttribute("AnimSpecies") or "Buffalo",
					state,
					t,
					model:GetAttribute("AnimSpeed") or 0,
					model:GetAttribute("AnimSeed") or 0
				)
				for group, joint in pairs(rig.Joints) do
					local p = pose[group]
					local c = crouch and crouch[group] or 0
					if p then
						joint.Transform = CFrame.Angles(p.rx + c, p.ry, p.rz)
					elseif c ~= 0 then
						joint.Transform = CFrame.Angles(c, 0, 0)
					end
				end
			end
		end
	end)
end

return AnimalAnimator
