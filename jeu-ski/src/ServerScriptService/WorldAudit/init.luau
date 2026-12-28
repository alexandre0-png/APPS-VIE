--!strict
-- WorldAudit (serveur) : rapport de monde automatique. 45 s après Workspace.TerrainReady puis toutes les 120 s (5 passes au plus), compte ce que
-- les constructeurs ont réellement posé et journalise UNE ligne par catégorie : « [Monde] catégorie : trouvé N / attendu ≥ M ».
-- Les attendus viennent de la config et des plans (Shared/WorldAudit.expectedServer), jamais de nombres en dur. Toute catégorie sous le seuil
-- produit un warn rouge avec la cause probable ; le résumé final est « [Monde] OK » ou « [Monde] INCOMPLET : liste ».
-- Désactivable : attribut Workspace WorldAudit = false. Lecture seule (aucune écriture dans le monde). Passe manuelle : WorldAudit.run() (voir CHECKLIST-TEST-STUDIO §16).
-- NON TESTÉ DANS STUDIO (la logique de comptage et de seuils l'est sous Lune : tests/world_audit.luau).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Core = require(Shared:WaitForChild("WorldAudit")) :: any
local TrackKit = require(Shared:WaitForChild("TrackKit")) :: any
local VillageKit = require(Shared:WaitForChild("VillageKit")) :: any
local LiftLogic = require(Shared:WaitForChild("LiftLogic")) :: any
local Tracks = require(Config:WaitForChild("Tracks")) :: any
local Lifts = require(Config:WaitForChild("Lifts")) :: any
local Village = require(Config:WaitForChild("Village")) :: any
local WorldLife = require(Config:WaitForChild("WorldLife")) :: any
local Arenas = require(Config:WaitForChild("Arenas")) :: any
local FreestyleZones = require(Config:WaitForChild("FreestyleZones")) :: any
local DecorModels = require(Config:WaitForChild("DecorModels")) :: any
local DecorLoad = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DecorLoad")) :: any
local DecorAssets = DecorLoad.loadable(require(Config:WaitForChild("DecorAssets")) :: any) -- sans les modèles jamais posés (non chargés)

local WorldAudit = {}

local started = false
local lastCategories: { any } = {}

-- ===== Comptages (instances réelles) =====

local function childrenOf(parent: Instance?, name: string): { Instance }
	local f = parent and parent:FindFirstChild(name)
	return if f then f:GetChildren() else {}
end

-- Voxels non vides autour du point d'apparition du village (le terrain est-il écrit là où le joueur apparaît ?).
local function countVillageVoxels(): number
	local ok, n = pcall(function()
		local c = Village.center
		local region = Region3.new(Vector3.new(c.x - 8, c.y - 12, c.z - 8), Vector3.new(c.x + 8, c.y + 4, c.z + 8)):ExpandToGrid(4)
		local materials = Workspace.Terrain:ReadVoxels(region, 4)
		local count = 0
		for _, plane in ipairs(materials) do
			for _, row in ipairs(plane) do
				for _, m in ipairs(row) do
					if m ~= Enum.Material.Air then
						count += 1
					end
				end
			end
		end
		return count
	end)
	if not ok then
		warn("[Monde] lecture des voxels impossible : " .. tostring(n))
		return 0
	end
	return n
end

local function expected(allowDev: boolean): any
	local DepartureBoards = require(ServerScriptService:WaitForChild("Tracks"):WaitForChild("DepartureBoards")) :: any
	local SignPlan = require(ServerScriptService:WaitForChild("Tracks"):WaitForChild("SignPlan")) :: any
	local ParkPlan = require(ServerScriptService:WaitForChild("Tracks"):WaitForChild("ParkPlan")) :: any
	return Core.expectedServer({
		Tracks = Tracks,
		Lifts = Lifts,
		Village = Village,
		VillageKit = VillageKit,
		WorldLife = WorldLife,
		LiftLogic = LiftLogic,
		Arenas = Arenas,
		FreestyleZones = FreestyleZones,
		signsFor = function(def: any): number
			return #SignPlan.forTrack(TrackKit.prepare(def, 4), TrackKit)
		end,
		parkPieces = function(def: any): number
			return #ParkPlan.pieces(def)
		end,
		boardsExpected = function(): number
			return #DepartureBoards.plan()
		end,
	}, allowDev)
end

local function found(): (any, { string })
	local f: any = { terrainBlocks = Workspace:GetAttribute("TerrainBlocks") or 0, terrainVoxels = countVillageVoxels() }

	local village = Workspace:FindFirstChild("Village")
	f.buildings = #childrenOf(village, "Buildings")
	local props, fountains = 0, 0
	for _, p in ipairs(childrenOf(village, "Props")) do
		props += 1
		if string.sub(p.Name, 1, 9) == "fountain_" then
			fountains += 1
		end
	end
	f.props, f.fountains = props, fountains
	f.villageSigns = #childrenOf(village, "Signs")

	local stations, pylons, cables = 0, 0, 0
	local liftsFolder = Workspace:FindFirstChild("Lifts")
	for _, lf in ipairs(if liftsFolder then liftsFolder:GetChildren() else {}) do
		for _, d in ipairs(lf:GetChildren()) do
			if d.Name == "StationBottom" or d.Name == "StationTop" then
				stations += 1
			elseif d.Name == "Pylon" then
				pylons += 1
			elseif d.Name == "Cable" then
				cables += 1
			end
		end
	end
	f.stations, f.pylons, f.cables = stations, pylons, cables

	local built, marked, signs = 0, 0, 0
	local tracksFolder = Workspace:FindFirstChild("Tracks")
	for _, t in ipairs(if tracksFolder then tracksFolder:GetChildren() else {}) do
		if t:GetAttribute("Built") then
			built += 1
		end
		local markers = t:FindFirstChild("Markers")
		if markers and markers:FindFirstChild("Start") and markers:FindFirstChild("Finish") then
			marked += 1
		end
		signs += #childrenOf(t, "Signs")
	end
	f.tracksBuilt, f.tracksMarked, f.signs = built, marked, signs
	local gates = 0
	for _, g in ipairs(CollectionService:GetTagged("TrackGate")) do
		if g:GetAttribute("Kind") == "start" then
			gates += 1
		end
	end
	f.gates = gates
	f.departureBoards = #childrenOf(Workspace, "DepartureBoards")

	local arenas = 0
	for _, a in ipairs(childrenOf(Workspace, "BattleArenas")) do
		if a:GetAttribute("Built") then
			arenas += 1
		end
	end
	f.arenas = arenas
	f.zones = #CollectionService:GetTagged("FreestyleZone")
	f.rails = #CollectionService:GetTagged("GrindRail")
	f.landmarks = #childrenOf(Workspace, "Landmarks")
	local spawns = 0
	for _, s in ipairs(CollectionService:GetTagged("VillageSpawn")) do
		if s:IsA("SpawnLocation") then
			spawns += 1
		end
	end
	f.spawns = spawns

	local present: { [string]: boolean } = {}
	for _, m in ipairs(childrenOf(ServerStorage, "DecorModels")) do
		present[m.Name] = true
	end
	local names = Core.serverModelNames(DecorModels.Models, DecorAssets)
	local missing = Core.missingNames(names, present)
	f.decorLoaded = #names - #missing
	return f, missing
end

-- ===== Rapport =====

-- Une passe : compte, journalise, retourne (tout est bon, catégories).
function WorldAudit.run(): (boolean, { any })
	local allowDev = Workspace:GetAttribute("DevTracks") == true
	local okE, exp = pcall(expected, allowDev)
	if not okE then
		warn("[Monde] attendus impossibles à calculer : " .. tostring(exp))
		return false, {}
	end
	local okF, f, missing = pcall(found)
	if not okF then
		warn("[Monde] comptage impossible : " .. tostring(f))
		return false, {}
	end
	local names = Core.serverModelNames(DecorModels.Models, DecorAssets)
	local cats = Core.serverCategories(exp, f, #names)
	print("[Monde] ===== rapport du monde (serveur) =====")
	local stages = Workspace:GetAttribute("WorldStages")
	if type(stages) == "string" and string.find(stages, "ECHEC", 1, true) then
		warn("[Monde] étapes de construction : " .. stages)
	end
	for _, c in ipairs(cats) do
		print(Core.line(c))
		if not c.ok then
			warn(("[Monde] ⚠ %s : %d manquant(s). Cause probable : %s"):format(c.label, c.expected - c.found, c.cause))
			if c.id == "decor_models_server" and #missing > 0 then
				warn("[Monde] modèles manquants (" .. #missing .. ") : " .. table.concat(missing, ", "))
			end
		end
	end
	local ok, summary = Core.summary(cats)
	if ok then
		print(summary)
	else
		warn(summary)
	end
	Workspace:SetAttribute("WorldAuditSummary", summary)
	lastCategories = cats
	return ok, cats
end

function WorldAudit.last(): { any }
	return lastCategories
end

function WorldAudit.init()
	if started then
		return
	end
	started = true
	task.spawn(function()
		local waited = 0
		while Workspace:GetAttribute("TerrainReady") ~= true and waited < 300 do -- attente bornée : le rapport sert justement quand la construction est en retard
			task.wait(0.5)
			waited += 0.5
		end
		for runIndex = 1, Core.SCHEDULE.maxRuns do
			local delay = Core.delayBefore(runIndex)
			if delay then
				task.wait(delay)
			end
			if Workspace:GetAttribute("WorldAudit") == false then
				return -- désactivé (relu avant chaque passe)
			end
			local ok, err = pcall(WorldAudit.run)
			if not ok then
				warn("[Monde] rapport en échec : " .. tostring(err))
			end
		end
	end)
end

return WorldAudit
