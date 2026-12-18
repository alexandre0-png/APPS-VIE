--!strict
-- LiftVisuals : anime localement porteurs et sièges (positions calculées depuis le temps serveur, aucune réplication par siège).
-- Seules les remontées proches de la caméra sont animées. Placeholders : remplaçables par Gondola_Cabin / Chair_N (Blender).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LiftLogic = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LiftLogic")) :: any
local Lifts = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Lifts")) :: any
local DecorModels = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DecorModels")) :: any
local DecorFit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DecorFit")) :: any
local AmbientKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AmbientKit")) :: any
local WorldLife = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("WorldLife")) :: any
local Players = game:GetService("Players")

local ACTIVE_DISTANCE = WorldLife.LiftVisuals.activeDistance -- studs (distance caméra → milieu de la remontée)
local MAX_VISUALS = WorldLife.LiftVisuals.maxCarriers

type Visual = { P: any, t0: number, parts: { Instance }, riders: { BasePart? }, folder: Folder }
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

local decorSizes: { [string]: { number } } = {}
for _, m in ipairs(DecorModels.Models) do
	decorSizes[m.name] = m.size
end
local function decorTemplate(name: string): Model?
	local lib = ReplicatedStorage:FindFirstChild("DecorModels")
	local t = lib and lib:FindFirstChild(name)
	if not t or not t:IsA("Model") or not decorSizes[name] then
		return nil
	end
	local size = t:GetExtentsSize()
	local ok = DecorFit.fit({ size.X, size.Y, size.Z }, decorSizes[name])
	return if ok then t else nil
end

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
	-- Modèle Blender du porteur (ReplicatedStorage.DecorModels, importé depuis jeu-ski/assets/fbx_v2) si présent et conforme au catalogue.
	local modelName = DecorFit.carrierModel(lift.type, lift.seats)
	local model = modelName and decorTemplate(modelName)
	for k = 0, count - 1 do
		if model then
			local m = model:Clone()
			m:SetAttribute("Carrier", true)
			m.Parent = group
			parts[k + 1] = m
			continue
		end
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
	-- Passagers figurants (cosmétiques) : un bloc coloré par porteur occupé, déterministe ; moitié moins quand les effets sont réduits.
	local riders: { BasePart? } = {}
	local rc = WorldLife.Riders
	local ratio = rc.occupancy[lift.type]
	if ratio and rc.enabled then
		local player = Players.LocalPlayer
		local fx = AmbientKit.effectScale(player:GetAttribute("Ski_Quality"), player:GetAttribute("Ski_ReduceEffects"), player:GetAttribute("Ski_ParticleScale"))
		ratio *= if fx >= 0.5 then 1 else 0.5
		for k = 0, count - 1 do
			if AmbientKit.hash(k * 31 + #liftId * 7) < ratio then
				local c = rc.palette[1 + math.floor(AmbientKit.hash(k * 17 + 3) * #rc.palette) % #rc.palette]
				local r = Instance.new("Part")
				r.Name = "Passager"
				r.Anchored = true
				r.CanCollide = false
				r.CanQuery = false
				r.CanTouch = false
				r.CastShadow = false
				r.Size = Vector3.new(1.4, 2.6, 1)
				r.Color = Color3.fromRGB(c[1], c[2], c[3])
				r.Material = Enum.Material.Fabric
				r.Parent = group
				riders[k + 1] = r
			end
		end
	end
	return { P = P, t0 = t0, parts = parts, riders = riders, folder = group }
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
					local movedParts, movedCFrames = {}, {}
					for k, p in ipairs(v.parts) do
						local pos = LiftLogic.carrierPosition(v.P, k - 1, t, v.t0)
						-- pieds du passager = ligne + seatHeight - 3 ; porteur procédural posé dessus, modèle Blender pivoté au sol
						local feetY = pos.y + lift.seatHeight - 3
						local look = Vector3.new(pos.x + v.P.dirX, feetY, pos.z + v.P.dirZ)
						if p:IsA("Model") then
							p:PivotTo(CFrame.lookAt(Vector3.new(pos.x, feetY, pos.z), look))
						else
							local cy = feetY + SIZES[lift.type].Y / 2
							table.insert(movedParts, p)
							table.insert(movedCFrames, CFrame.lookAt(Vector3.new(pos.x, cy, pos.z), Vector3.new(look.X, cy, look.Z)))
						end
					end
					for k, r in pairs(v.riders) do
						local pos = LiftLogic.carrierPosition(v.P, k - 1, t, v.t0)
						local cy = pos.y + lift.seatHeight - 3 + 1.9
						table.insert(movedParts, r)
						table.insert(movedCFrames, CFrame.lookAt(Vector3.new(pos.x, cy, pos.z), Vector3.new(pos.x + v.P.dirX, cy, pos.z + v.P.dirZ)))
					end
					-- déplacement groupé des porteurs procéduraux (un seul appel moteur au lieu d'une écriture de CFrame par pièce)
					if #movedParts > 0 then
						Workspace:BulkMoveTo(movedParts, movedCFrames, Enum.BulkMoveMode.FireCFrameChanged)
					end
				end
			end
		end
	end
end)
