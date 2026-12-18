--!strict
-- LiftClient : pendant un trajet, le client propriétaire place son personnage sur la position attendue (déterministe, temps serveur).
-- Le serveur contrôle l'écart et éjecte en cas de désynchronisation. NON TESTÉ DANS STUDIO.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LiftLogic = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LiftLogic")) :: any
local Lifts = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Lifts")) :: any
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local RideEvent = Remotes:WaitForChild("LiftRide") :: RemoteEvent
local EndEvent = Remotes:WaitForChild("LiftEnd") :: RemoteEvent

local BOARD_BLEND = 0.3 -- secondes d'interpolation vers le siège
local player = Players.LocalPlayer
local ride: { P: any, rider: any, lift: any, fromCFrame: CFrame? }? = nil
local conn: RBXScriptConnection? = nil

-- Signal pour l'interface (session UI) : attributs du joueur local, lisibles par n'importe quel script client.
-- LiftStatus == "riding" déclenche aussi la pose assise (clip lift_sit) par Anim/FootAnim : cosmétique, sans effet sur le trajet.
local function setStatus(status: string, liftId: string?)
	player:SetAttribute("LiftStatus", status) -- "idle" | "waiting" | "riding"
	player:SetAttribute("LiftId", liftId)
end
setStatus("idle", nil)

local function stop(reason: string)
	if conn then
		conn:Disconnect()
		conn = nil
	end
	ride = nil
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.PlatformStand = false
	end
	setStatus("idle", nil)
	player:SetAttribute("LiftLastEnd", reason)
end

-- Indice contextuel au premier trajet (UIController.hint("lift") : une fois par session ; absent ou en erreur : sans effet).
local function liftHint()
	local scripts = script.Parent and script.Parent.Parent
	local ui = scripts and scripts:FindFirstChild("UIController")
	if ui and ui:IsA("ModuleScript") then
		local ok, mod = pcall(require, ui)
		if ok and type(mod) == "table" and type(mod.hint) == "function" then
			pcall(mod.hint, "lift")
		end
	end
end

RideEvent.OnClientEvent:Connect(function(info)
	if type(info) ~= "table" then
		return
	end
	task.defer(liftHint)
	local lift = Lifts.get(info.liftId)
	if not lift then
		return
	end
	if conn then
		conn:Disconnect()
	end
	local P = LiftLogic.prepare(lift)
	local rider = {
		userId = player.UserId,
		seat = info.seat,
		boardT = info.boardT,
		arrivalT = info.arrivalT,
		carrier = info.carrier,
	}
	ride = { P = P, rider = rider, lift = lift }
	setStatus("waiting", lift.id)
	conn = RunService.Heartbeat:Connect(function()
		local r = ride
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not r or not root or not hum then
			return
		end
		if hum.Health <= 0 then
			stop("dead") -- mort en trajet : on ne déplace plus le corps (le serveur libère aussi le siège)
			return
		end
		local t = Workspace:GetServerTimeNow()
		if t < r.rider.boardT then
			return -- on attend le prochain porteur à la gare
		end
		if t > r.rider.arrivalT + 5 then
			stop("timeout") -- le serveur n'a pas répondu : on rend la main
			return
		end
		setStatus("riding", r.lift.id)
		local e = LiftLogic.riderPosition(r.P, r.rider, math.min(t, r.rider.arrivalT))
		hum.PlatformStand = true
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		local target = CFrame.lookAt(Vector3.new(e.x, e.y, e.z), Vector3.new(e.x + r.P.dirX, e.y, e.z + r.P.dirZ))
		-- Embarquement en douceur : interpolation sur BOARD_BLEND secondes depuis la position réelle jusqu'au siège (pas de saut sec).
		if not r.fromCFrame then
			r.fromCFrame = root.CFrame
		end
		local f = math.clamp((t - r.rider.boardT) / BOARD_BLEND, 0, 1)
		root.CFrame = if f < 1 then (r.fromCFrame :: CFrame):Lerp(target, f) else target
	end)
end)

EndEvent.OnClientEvent:Connect(function(_liftId: string, reason: string)
	stop(reason)
end)

player.CharacterRemoving:Connect(function()
	stop("respawn")
end)
