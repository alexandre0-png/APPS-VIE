--!strict
-- LiftVisuals : anime localement porteurs et sièges (positions calculées depuis le temps serveur, aucune réplication par siège).
-- Seules les remontées proches de la caméra sont animées. Placeholders : remplaçables par Gondola_Cabin / Chair_N (Blender).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LiftLogic = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LiftLogic")) :: any
local Lifts = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Lifts")) :: any

local ACTIVE_DISTANCE = 900 -- studs (distance caméra → milieu de la remontée)
local MAX_VISUALS = 60

type Visual = { P: any, t0: number, parts: { Part }, folder: Folder }
local visuals: { [string]: Visual } = {}

local SIZES: { [string]: Vector3 } = {
	gondola = Vector3.new(7, 8, 7),
	chair = Vector3.new(3.5, 3, 4),
	drag = Vector3.new(1.5, 2.5, 1.5),
	carpet = Vector3.new(4, 0.4, 4),
}
local COLORS: { [string]: Color3 } = {
	gondola = Color3.fromRGB(190, 40, 40),
	chair = Color3.fromRGB(40, 70, 150),
	drag = Color3.fromRGB(30, 30, 30),
	carpet = Color3.fromRGB(35, 35, 40),
}

local function create(liftId: string, folder: Folder): Visual?
	local lift = Lifts.get(liftId)
	local t0 = folder:GetAttribute("T0")
	if not lift or type(t0) ~= "number" then
		return nil
	end
	local P = LiftLogic.prepare(lift)
	local count = math.min(P.carriers, MAX_VISUALS)
	local parts = {}
	local group = Instance.new("Folder")
	group.Name = "Carriers_" .. liftId
	for k = 0, count - 1 do
		local p = Instance.new("Part")
		p.Name = "Carrier"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Size = SIZES[lift.type]
		p.Color = COLORS[lift.type]
		p.Material = Enum.Material.Metal
		p:SetAttribute("PlaceholderCarrier", true)
		p.Parent = group
		parts[k + 1] = p
	end
	return { P = P, t0 = t0, parts = parts, folder = group }
end

RunService.RenderStepped:Connect(function()
	local cam = Workspace.CurrentCamera
	local liftsRoot = Workspace:FindFirstChild("Lifts")
	if not cam or not liftsRoot then
		return
	end
	local t = Workspace:GetServerTimeNow()
	for _, folder in ipairs(liftsRoot:GetChildren()) do
		if folder:IsA("Folder") and folder:GetAttribute("Ready") then
			local id = folder.Name
			local lift = Lifts.get(id)
			if lift then
				local mid = Vector3.new((lift.bottom.x + lift.top.x) / 2, (lift.bottom.y + lift.top.y) / 2, (lift.bottom.z + lift.top.z) / 2)
				local near = (cam.CFrame.Position - mid).Magnitude < ACTIVE_DISTANCE + (lift.top.y - lift.bottom.y)
				local v = visuals[id]
				if near and not v then
					v = create(id, folder :: Folder)
					visuals[id] = v
					if v then
						v.folder.Parent = folder
					end
				elseif not near and v then
					v.folder:Destroy()
					visuals[id] = nil
					v = nil
				end
				if v then
					for k, p in ipairs(v.parts) do
						local pos = LiftLogic.carrierPosition(v.P, k - 1, t, v.t0)
						local hang = if lift.type == "drag" or lift.type == "carpet" then 0 else -(SIZES[lift.type].Y / 2 + 2)
						p.CFrame = CFrame.lookAt(Vector3.new(pos.x, pos.y + hang, pos.z), Vector3.new(pos.x + v.P.dirX, pos.y + hang, pos.z + v.P.dirZ))
					end
				end
			end
		end
	end
end)
