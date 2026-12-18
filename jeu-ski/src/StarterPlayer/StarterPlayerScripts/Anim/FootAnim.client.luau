--!strict
-- FootAnim : à pied, le personnage local joue foot_idle / foot_walk / foot_run (avec ou sans skis sur l'épaule), lift_sit sur la
-- remontée, don_skis / doff_skis quand la touche G (toggleRide) change l'état. Décision pure : Shared/FootLogic (testée sous Lune).
-- En l'air, assis sur un siège, à ski ou pendant un emote, le script Animate d'origine reprend la main.
-- Attributs lus (joueur) : Ski_Riding / Ski_Want (écrits par GlisseClient), LiftStatus (LiftClient). NON vérifié hors Studio.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FootLogic = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FootLogic")) :: any
local EmoteState = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("EmoteState")) :: any
local AnimActor = require(script.Parent:WaitForChild("AnimActor")) :: any

local player = Players.LocalPlayer
local mem = FootLogic.new()
local last = { want = false, riding = false }

local function snapshot()
	return { want = player:GetAttribute("Ski_Want") == true, riding = player:GetAttribute("Ski_Riding") == true }
end

RunService.Heartbeat:Connect(function()
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not hum or not root then
		AnimActor.setBase(nil)
		return
	end
	local v = root.AssemblyLinearVelocity
	local s = snapshot()
	local state, rate = FootLogic.decide(mem, {
		speed = math.sqrt(v.X * v.X + v.Z * v.Z),
		grounded = hum.FloorMaterial ~= Enum.Material.Air,
		riding = s.riding,
		seated = hum.SeatPart ~= nil,
		dead = hum.Health <= 0,
		emoting = EmoteState.isActive(character),
		lifting = player:GetAttribute("LiftStatus") == "riding",
		wantSkis = s.want and not s.riding,
	})
	AnimActor.setBase(state, rate)
end)

-- G : chausser / déchausser (surcouche par-dessus la marche, uniquement si le joueur n'est pas à ski après le changement).
-- Les deux attributs sont écrits dans la même fonction par GlisseClient : on évalue une fois, en différé, avec l'état final.
local pending = false
local function check()
	if pending then
		return
	end
	pending = true
	task.defer(function()
		pending = false
		local now = snapshot()
		local cue = FootLogic.skiCue(last, now)
		last = now
		if cue and not now.riding then
			AnimActor.cue(cue)
		end
	end)
end
player:GetAttributeChangedSignal("Ski_Want"):Connect(check)
player:GetAttributeChangedSignal("Ski_Riding"):Connect(check)
