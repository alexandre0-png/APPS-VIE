--!strict
-- MarkClient : traces de ski sur les pistes damées (Shared/MarkPlan), créées LOCALEMENT autour de la caméra et détruites au loin, comme les
-- piquets (PoleClient). Pièces opaques à la teinte de la neige tassée : aucun tri de transparence, aucune pièce serveur, aucune ombre.
-- Rayon et rythme de création : Config/PerfBudget.Marks. Cosmétique : sans collision. NON TESTÉ DANS STUDIO.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = ReplicatedStorage:WaitForChild("Config")
local TrackKit = require(Shared:WaitForChild("TrackKit")) :: any
local TrackPrep = require(Shared:WaitForChild("TrackPrep")) :: any
local MarkPlan = require(Shared:WaitForChild("MarkPlan")) :: any
local MarkKit = require(Shared:WaitForChild("MarkKit")) :: any
local PerfKit = require(Shared:WaitForChild("PerfKit")) :: any
local Probe = require(Shared:WaitForChild("PerfProbe")) :: any
local Tracks = require(Config:WaitForChild("Tracks")) :: any
local PerfBudget = require(Config:WaitForChild("PerfBudget")) :: any

local INTERVAL = 0.25 -- s entre deux passages
local COLOR = Color3.fromRGB(MarkKit.COLOR[1], MarkKit.COLOR[2], MarkKit.COLOR[3])

local player = Players.LocalPlayer
local folder = Instance.new("Folder")
folder.Name = "MarksLocal"
folder.Parent = Workspace

local function build(s: any): Part
	local a, b = Vector3.new(s.ax, s.ay, s.az), Vector3.new(s.bx, s.by, s.bz)
	local p = Instance.new("Part")
	p.Name = "SkiMark"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = Vector3.new(0.35, 0.08, (b - a).Magnitude + 0.1)
	p.CFrame = CFrame.lookAt((a + b) / 2, b)
	p.Color = COLOR
	p.Material = Enum.Material.Snow
	p.Parent = folder
	return p
end

task.spawn(function()
	local segments = {}
	for _, def in ipairs(Tracks.list(false)) do
		if def.loadAtStart then
			local ok, err = pcall(MarkKit.append, segments, TrackPrep.get(TrackKit, def), TrackKit, MarkPlan)
			if not ok then
				warn("[Marks] " .. def.id .. " : " .. tostring(err))
			end
			task.wait() -- une piste par image
		end
	end
	folder:SetAttribute("Planned", #segments)
	local grid = MarkKit.index(segments)
	local alive: { [number]: Part } = {}
	while true do
		local cam = Workspace.CurrentCamera
		if cam then
			local t0 = Probe.start()
			local pos = cam.CFrame.Position
			local cfg = PerfBudget.Marks[PerfKit.decorQuality(player:GetAttribute("Ski_Quality"), player:GetAttribute("Ski_DecorCap"), 3)]
			for id, part in pairs(alive) do
				if (part.Position - pos).Magnitude > cfg.radius * MarkKit.DROP_FACTOR then
					part:Destroy()
					alive[id] = nil
				end
			end
			local missing = MarkKit.missing(grid, pos.X, pos.Y, pos.Z, cfg.radius, alive)
			for i = 1, math.min(#missing, cfg.createPerPass) do
				alive[missing[i].id] = build(missing[i])
			end
			Probe.stop("marks", t0)
		end
		task.wait(INTERVAL)
	end
end)
