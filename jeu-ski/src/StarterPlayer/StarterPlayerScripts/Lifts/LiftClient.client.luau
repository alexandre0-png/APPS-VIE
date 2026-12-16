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

local player = Players.LocalPlayer
local ride: { P: any, rider: any, lift: any }? = nil
local conn: RBXScriptConnection? = nil

-- Signal pour l'interface (session UI) : attributs du joueur local, lisibles par n'importe quel script client.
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

RideEvent.OnClientEvent:Connect(function(info)
	if type(info) ~= "table" then
		return
	end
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
		root.CFrame = CFrame.lookAt(Vector3.new(e.x, e.y, e.z), Vector3.new(e.x + r.P.dirX, e.y, e.z + r.P.dirZ))
	end)
end)

EndEvent.OnClientEvent:Connect(function(_liftId: string, reason: string)
	stop(reason)
end)

player.CharacterRemoving:Connect(function()
	stop("respawn")
end)
