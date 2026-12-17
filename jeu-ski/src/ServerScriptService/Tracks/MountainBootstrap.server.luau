--!strict
-- Séquence de construction du monde : terrain composite → pistes (repères, panneaux, décor) → village → signal « TerrainReady ».
-- LiftService attend l'attribut Workspace.TerrainReady avant de poser pylônes et câbles (raycast sur le terrain).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local allowDev = RunService:IsStudio() or Workspace:GetAttribute("DevTracks") == true
local DecorSwap: any = nil

-- Toute la construction est sous pcall : un module qui échoue ne doit jamais empêcher TerrainReady (LiftService et les clients l'attendent).
local function build()
	local Tracks = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Tracks")) :: any
	local MountainBuilder = require(script.Parent:WaitForChild("MountainBuilder")) :: any
	local TrackBuilder = require(script.Parent:WaitForChild("TrackBuilder")) :: any
	local ArenaBuilder = require(script.Parent:WaitForChild("ArenaBuilder")) :: any
	DecorSwap = require(script.Parent:WaitForChild("DecorSwap")) :: any
	local VillageBuilder = require(ServerScriptService:WaitForChild("Village"):WaitForChild("VillageBuilder")) :: any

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
	local okL, errL = pcall(function()
		return (require(script.Parent:WaitForChild("LandmarkBuilder")) :: any).build()
	end)
	if not okL then
		warn("[Landmarks] échec de construction : " .. tostring(errL))
	end
	local okB, nBoards = pcall(function()
		return (require(script.Parent:WaitForChild("DepartureBoards")) :: any).build()
	end)
	if not okB then
		warn("[Mountain] panneaux « Départs » : " .. tostring(nBoards))
	end
	-- Remplacement des repères procéduraux par les modèles Blender présents dans ServerStorage.DecorModels (repli procédural sinon).
	local okS, swapped = pcall(DecorSwap.swapAll, Workspace)
	if okS and swapped > 0 then
		print(("[Decor] %d repères remplacés par des modèles"):format(swapped))
	end
end

local okBuild, errBuild = pcall(build)
if not okBuild then
	warn("[Mountain] construction interrompue : " .. tostring(errBuild))
end
Workspace:SetAttribute("TerrainReady", true) -- posé dans tous les cas

-- Contenu de développement autorisé : le client (forêt) reconstruit le même monde que le serveur.
Workspace:SetAttribute("AllowDevContent", allowDev)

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
				if DecorSwap then
					pcall(DecorSwap.swapAll, Workspace) -- couvre aussi Workspace.Lifts
				end
			end)
		end)
	end)
end)
