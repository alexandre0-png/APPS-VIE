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
local DecorSwap = require(script.Parent:WaitForChild("DecorSwap")) :: any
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
-- Remplacement des repères procéduraux par les modèles Blender présents dans ServerStorage.DecorModels (repli procédural sinon).
local okS, swapped = pcall(DecorSwap.swapAll, Workspace)
if okS and swapped > 0 then
	print(("[Decor] %d repères remplacés par des modèles"):format(swapped))
end
Workspace:SetAttribute("TerrainReady", true)

-- Forêt par règles (altitude, pente, clairières, corridors dégagés) : construite après TerrainReady, bloc par bloc, sans bloquer.
task.defer(function()
	local okF, ForestBuilder = pcall(function()
		return require(script.Parent:WaitForChild("ForestBuilder"))
	end)
	local okW, WorldLife = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("WorldLife"))
	end)
	if not (okF and okW) or not (WorldLife :: any).Forest.enabled then
		return
	end
	local okB, errB = pcall((ForestBuilder :: any).build, allowDev, 1)
	if not okB then
		warn("[Forest] échec de construction : " .. tostring(errB))
	end
end)

-- Modèles Blender téléversés : chargement asynchrone (ne bloque pas les joueurs), puis remplacement des repères au fil de l'eau.
task.defer(function()
	local okL, DecorLoader = pcall(function()
		return require(script.Parent:WaitForChild("DecorLoader"))
	end)
	local okAssets, assets = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DecorAssets"))
	end)
	if not (okL and okAssets) then
		return
	end
	-- Un seul parcours du Workspace par seconde au plus (41 modèles ne doivent pas déclencher 41 parcours complets).
	local pending = false
	pcall(function()
		(DecorLoader :: any).start(assets, function()
			if pending then
				return
			end
			pending = true
			task.delay(1, function()
				pending = false
				pcall(DecorSwap.swapAll, Workspace) -- couvre aussi Workspace.Lifts
			end)
		end)
	end)
end)
