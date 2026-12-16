--!strict
-- Séquence de construction du monde : terrain composite → pistes (repères, panneaux, décor) → village → signal « TerrainReady ».
-- LiftService attend l'attribut Workspace.TerrainReady avant de poser pylônes et câbles (raycast sur le terrain).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Tracks = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Tracks")) :: any
local MountainBuilder = require(script.Parent:WaitForChild("MountainBuilder")) :: any
local TrackBuilder = require(script.Parent:WaitForChild("TrackBuilder")) :: any
local ArenaBuilder = require(script.Parent:WaitForChild("ArenaBuilder")) :: any
local VillageBuilder = require(ServerScriptService:WaitForChild("Village"):WaitForChild("VillageBuilder")) :: any

local allowDev = RunService:IsStudio() or Workspace:GetAttribute("DevTracks") == true

local ok, err = pcall(MountainBuilder.buildTerrain, allowDev)
if not ok then
	warn("[Mountain] échec du terrain : " .. tostring(err))
end
for _, def in ipairs(Tracks.list(allowDev)) do
	if def.loadAtStart then
		local okT, errT = pcall(TrackBuilder.build, def.id)
		if not okT then
			warn(("[Tracks] échec de construction de %s : %s"):format(def.id, tostring(errT)))
		end
	end
end
local okV, errV = pcall(VillageBuilder.build)
if not okV then
	warn("[Village] échec de construction : " .. tostring(errV))
end
local okA, errA = pcall(ArenaBuilder.buildAll)
if not okA then
	warn("[Arenas] échec de construction : " .. tostring(errA))
end
Workspace:SetAttribute("TerrainReady", true)
