--!strict
-- DepartureBoards : panneau « Départs » à l'arrivée de chaque remontée ouverte qui dessert au moins un départ de piste ouvert.
-- Un ProximityPrompt (traduit et branché côté client : World/DepartureBoardClient) ouvre la carte, où « Aller au départ » est proposé.
-- Le panneau ne déplace personne : la décision et le placement restent serveur (GlisseServer, Shared/GoToStart). NON TESTÉ DANS STUDIO.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GoToStart = require(Shared:WaitForChild("GoToStart")) :: any
local GoToStartConfig = require(Config:WaitForChild("GoToStart")) :: any
local TrackKit = require(Shared:WaitForChild("TrackKit")) :: any
local Tracks = require(Config:WaitForChild("Tracks")) :: any
local Lifts = require(Config:WaitForChild("Lifts")) :: any
local SignBuilder = require(script.Parent:WaitForChild("SignBuilder")) :: any

local DepartureBoards = {}

-- Emplacement d'un panneau pour une remontée : à 18 studs au-delà de l'arrivée, 10 studs de côté. Retourne (position, point regardé).
function DepartureBoards.placement(lift: any): (Vector3, Vector3)
	local dx, dz = lift.top.x - lift.bottom.x, lift.top.z - lift.bottom.z
	local len = math.sqrt(dx * dx + dz * dz)
	local ux, uz = dx / math.max(len, 1e-6), dz / math.max(len, 1e-6)
	local pos = Vector3.new(lift.top.x + ux * 18 - uz * 10, lift.top.y, lift.top.z + uz * 18 + ux * 10)
	return pos, Vector3.new(pos.X - ux * 20, pos.Y, pos.Z - uz * 20) -- face tournée vers l'arrivée de la remontée
end

-- Remontées qui desservent au moins un départ de piste (liste commune à la construction et à l'audit du monde).
function DepartureBoards.plan(): { any }
	local starts = {}
	for _, def in ipairs(Tracks.list(false)) do
		if def.loadAtStart then
			local p = TrackKit.pointAt(TrackKit.prepare(def, 4), 0)
			table.insert(starts, { x = p.x, y = p.y, z = p.z })
		end
	end
	local out = {}
	for _, lift in ipairs(Lifts.list(false)) do
		local serves = false
		for _, s in ipairs(starts) do
			serves = serves or GoToStart.liftServes(lift, s, GoToStartConfig)
		end
		if serves then
			table.insert(out, lift)
		end
	end
	return out
end

function DepartureBoards.build()
	local folder = Workspace:FindFirstChild("DepartureBoards")
	if folder then
		folder:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "DepartureBoards"
	local count = 0
	for _, lift in ipairs(DepartureBoards.plan()) do
		local pos, look = DepartureBoards.placement(lift)
		local board = SignBuilder.make(folder, "Departs_" .. lift.id, pos, look, "Départs", nil, Color3.fromRGB(50, 70, 110), nil, "sign.departs", nil)
		CollectionService:AddTag(board, "LocalizedSign")
		local anchor = board:FindFirstChild("Board")
		if anchor and anchor:IsA("BasePart") then
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Carte des départs"
			prompt.ObjectText = "Départs"
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = 14
			prompt.RequiresLineOfSight = false
			prompt:SetAttribute("LabelKey", "board.departs.action")
			prompt.Parent = anchor
			CollectionService:AddTag(prompt, "DepartureBoardPrompt")
		end
		count += 1
	end
	folder.Parent = Workspace
	return count
end

return DepartureBoards
