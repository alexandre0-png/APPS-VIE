--!strict
-- Séquence de construction du monde : terrain composite → pistes (repères, panneaux, décor) → village → signal « TerrainReady ».
-- LiftService attend l'attribut Workspace.TerrainReady avant de poser pylônes et câbles (raycast sur le terrain).
-- Chaque étape est ISOLÉE (stage) : un module qui échoue ou manque est signalé par un warn nommé et n'empêche ni les étapes suivantes
-- (le village se construit même si le terrain échoue) ni TerrainReady. Le résultat de chaque étape est publié dans Workspace.WorldStages
-- et relu par le rapport de monde (ServerScriptService/WorldAudit).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local allowDev = Workspace:GetAttribute("DevTracks") == true
-- Publié AVANT la construction : le client (forêt) reconstruit le même monde que le serveur et n'a pas à attendre la fin du terrain.
Workspace:SetAttribute("AllowDevContent", allowDev)

local DecorSwap: any = nil
local WAIT_MODULE = 20 -- s : attente bornée d'un module (jamais d'attente infinie qui bloquerait TerrainReady)
local stageLog: { string } = {}
local stageTime: { [string]: number } = {} -- s par étape, résumé en une ligne à la fin

-- Module enfant requis, attente bornée : erreur nette (avec le nom) au lieu d'un WaitForChild infini.
local function need(parent: Instance, name: string): any
	local inst = parent:WaitForChild(name, WAIT_MODULE)
	if not inst then
		error(("module « %s » introuvable sous %s après %d s"):format(name, parent:GetFullName(), WAIT_MODULE))
	end
	return require(inst :: ModuleScript)
end

-- Exécute une étape ; journalise « [Monde] étape » (ok ou échec nommé) ; retourne (succès, résultat).
local function stage(name: string, fn: () -> any): (boolean, any)
	local t0 = os.clock()
	local ok, res = pcall(fn)
	stageTime[name] = os.clock() - t0
	if ok then
		table.insert(stageLog, name .. "=ok")
	else
		table.insert(stageLog, name .. "=ECHEC")
		warn(("[Monde] étape « %s » en échec : %s"):format(name, tostring(res)))
	end
	return ok, res
end

-- Toute la construction est sous pcall : un échec imprévu ne doit jamais empêcher TerrainReady (LiftService et les clients l'attendent).
local function build()
	local Tracks: any, TrackBuilder: any, VillageBuilder: any
	stage("modules", function()
		Tracks = need(ReplicatedStorage:WaitForChild("Config"), "Tracks")
		TrackBuilder = need(script.Parent, "TrackBuilder")
		DecorSwap = need(script.Parent, "DecorSwap")
		VillageBuilder = need(ServerScriptService:WaitForChild("Village", WAIT_MODULE), "VillageBuilder")
	end)

	-- Terrain : MountainBuilder est requis dans l'étape, pour qu'un module cassé ne coûte que le terrain.
	stage("terrain", function()
		local MountainBuilder = need(script.Parent, "MountainBuilder")
		local blocks = MountainBuilder.buildTerrain(allowDev)
		Workspace:SetAttribute("TerrainBlocks", if type(blocks) == "number" then blocks else 0)
	end)
	if Tracks and TrackBuilder then
		for _, def in ipairs(Tracks.list(allowDev)) do
			if def.loadAtStart then
				stage("piste " .. def.id, function()
					TrackBuilder.build(def.id)
				end)
			end
		end
	else
		warn("[Monde] pistes non construites : Config/Tracks ou TrackBuilder indisponible")
	end
	if VillageBuilder then
		stage("village", function()
			VillageBuilder.build()
		end)
	else
		warn("[Monde] village non construit : VillageBuilder indisponible")
	end
	stage("congères", function()
		local Shared, Config = ReplicatedStorage:WaitForChild("Shared"), ReplicatedStorage:WaitForChild("Config")
		local Village = need(Config, "Village")
		local c = Village.center
		for _, p in ipairs(need(Shared, "SnowPiles").plan(Village, need(Shared, "VillageKit"), need(Config, "WorldLife"))) do
			Workspace.Terrain:FillBall(Vector3.new(c.x + p.x, c.y + p.top - p.radius, c.z + p.z), p.radius, Enum.Material.Snow)
		end
	end)
	stage("arènes", function()
		need(script.Parent, "ArenaBuilder").buildAll()
	end)
	stage("repères", function()
		return need(script.Parent, "LandmarkBuilder").build()
	end)
	local okB, nBoards = stage("panneaux Départs", function()
		return need(script.Parent, "DepartureBoards").build()
	end)
	if okB and nBoards == 0 then
		warn("[Monde] panneaux « Départs » : 0 construit (aucune remontée ne dessert un départ de piste)")
	end
	-- Remplacement des repères procéduraux par les modèles Blender présents dans ServerStorage.DecorModels (repli procédural sinon).
	if DecorSwap then
		local okS, swapped = stage("décor", function()
			return DecorSwap.swapAll(Workspace)
		end)
		if okS and type(swapped) == "number" and swapped > 0 then
			print(("[Decor] %d repères remplacés par des modèles"):format(swapped))
		end
	end
end

local okBuild, errBuild = pcall(build)
if not okBuild then
	warn("[Mountain] construction interrompue : " .. tostring(errBuild))
end
do
	local slow: { string } = {}
	for name, sec in pairs(stageTime) do
		if sec >= 0.5 then
			table.insert(slow, ("%s %.1f s"):format(name, sec))
		end
	end
	table.sort(slow)
	print("[Monde] durées : " .. table.concat(slow, ", "))
end
Workspace:SetAttribute("WorldStages", table.concat(stageLog, ";"))
Workspace:SetAttribute("TerrainReady", true) -- posé dans tous les cas

-- Modèles Blender téléversés : chargement asynchrone (ne bloque pas les joueurs), puis remplacement des repères au fil de l'eau.
task.defer(function()
	local okL, DecorLoader = pcall(function()
		return require(script.Parent:WaitForChild("DecorLoader", WAIT_MODULE))
	end)
	local okAssets, assets = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DecorAssets", WAIT_MODULE))
	end)
	if not (okL and okAssets) then
		warn(("[Decor] chargement des modèles impossible (module chargeur : %s, ids : %s) : repli procédural partout"):format(tostring(okL), tostring(okAssets)))
		return
	end
	-- Un seul parcours du Workspace par seconde au plus (41 modèles ne doivent pas déclencher 41 parcours complets).
	local pending = false
	local okStart, errStart = pcall(function()
		(DecorLoader :: any).start(assets, function()
			if pending then
				return
			end
			pending = true
			task.delay(1, function()
				pending = false
				if DecorSwap then
					local okSw, errSw = pcall(DecorSwap.swapAll, Workspace) -- couvre aussi Workspace.Lifts
					if not okSw then
						warn("[Decor] remplacement des repères en échec : " .. tostring(errSw))
					end
				end
			end)
		end)
	end)
	if not okStart then
		warn("[Decor] démarrage du chargement en échec : " .. tostring(errStart) .. " (repli procédural partout)")
	end
end)
