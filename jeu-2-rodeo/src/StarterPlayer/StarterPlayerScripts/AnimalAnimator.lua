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
-- FLUIDITE (C) : seuils AnimLod 70 / 100 / 120, 14 rigs a 60 Hz (6 mobile), 20 rigs animes (10 mobile), rigs HORS CHAMP
-- figes (projection camera recalculee 4 fois par seconde). La meme boucle RenderStepped (aucune connexion de plus) avance
-- les animaux sauvages (WildView, instantanes WildSync) et compte les images pour la ligne [Perf] (PerfStats).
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
local PerfStats = require(WildRush:WaitForChild("PerfStats"))
local okView, WildView = pcall(function()
	return require(script.Parent:WaitForChild("WildView"))
end)
if not okView then
	warn("WildView indisponible : " .. tostring(WildView))
	WildView = nil
end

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

-- Hors champ : derriere la camera ou loin des bords de l'ecran (marge : un animal qui entre a l'ecran est deja anime).
local function onScreen(cam, pos: Vector3): boolean
	if not cam then
		return true
	end
	local ok, vp, inFront = pcall(function()
		local p, front = cam:WorldToViewportPoint(pos)
		return p, front
	end)
	if not ok then
		return true
	end
	if not inFront then
		return false
	end
	local size = cam.ViewportSize
	local mx, my = size.X * 0.25, size.Y * 0.25
	return vp.X > -mx and vp.X < size.X + mx and vp.Y > -my and vp.Y < size.Y + my
end

local stats = { Rigs = 0, RigsFull = 0 }

local function replan(t: number, maxFull: number, maxActive: number)
	local cam = workspace.CurrentCamera
	local focus = AnimLod.focus(riderPosition(), cam and cam.Focus.Position, cam and cam.CFrame.Position)
	if not focus then
		return
	end
	local models, dists, visible = {}, {}, {}
	for model, rig in pairs(rigs) do
		if model.Parent == nil then
			rigs[model] = nil
		else
			if rig.Count == 0 and t >= rig.ScanT then
				rig.ScanT = t + RESCAN_EVERY
				scan(model, rig) -- rig livre incomplet par le streaming : on recense a nouveau
			end
			local pos = model:GetPivot().Position
			table.insert(models, model)
			table.insert(dists, (pos - focus).Magnitude)
			-- la monture du joueur (RideFX) est toujours animee, meme si la camera la cadre au bord
			table.insert(visible, model:GetAttribute("WRMount") == true or onScreen(cam, pos))
		end
	end
	local plan = AnimLod.plan(dists, maxFull, maxActive, visible)
	local animated, full = 0, 0
	for i, model in ipairs(models) do
		local rig, p = rigs[model], plan[i]
		rig.Interval = p.Interval
		setShadow(rig, p.Shadow)
		if p.Interval then
			animated += 1
			if p.Interval == AnimLod.Rates.Full then
				full += 1
			end
		end
	end
	stats.Rigs, stats.RigsFull = animated, full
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
	local mobile = DeviceProfile.fromServices(UserInputService, nil, nil).Quality == "Low"
	local maxFull, maxActive = AnimLod.maxFull(mobile), AnimLod.maxActive(mobile)
	local planT = 0
	if WildView then
		WildView.start()
	end
	local perf = PerfStats.shared
	RunService.RenderStepped:Connect(function(dt)
		local t = os.clock()
		PerfStats.frame(perf, dt, t)
		if frozen then
			return -- pause solo : poses figees (les sauvages aussi : leurs instantanes ne bougent plus)
		end
		if WildView then
			local ok, err = pcall(WildView.step, dt, t, riderPosition())
			if not ok then
				warn("WildView : " .. tostring(err))
				WildView = nil
			end
		end
		if t >= planT then
			planT = t + PLAN_EVERY
			replan(t, maxFull, maxActive)
			PerfStats.count(perf, "Rigs", stats.Rigs)
			PerfStats.count(perf, "RigsFull", stats.RigsFull)
			PerfStats.count(perf, "Wild", WildView and WildView.count() or 0)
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
