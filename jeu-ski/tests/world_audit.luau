-- Rapport de monde : logique pure de comptage, de seuils, de causes et de calendrier (Shared/WorldAudit) + contrats statiques des services
-- (serveur, client, bootstrap, apparition au village). Les attendus viennent de la config réelle, jamais de nombres en dur.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local WA = require("../src/ReplicatedStorage/Shared/WorldAudit")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local VillageKit = require("../src/ReplicatedStorage/Shared/VillageKit")
local LiftLogic = require("../src/ReplicatedStorage/Shared/LiftLogic")
local DecorLoad = require("../src/ReplicatedStorage/Shared/DecorLoad")
local GoToStart = require("../src/ReplicatedStorage/Shared/GoToStart")
local GoToStartCfg = require("../src/ReplicatedStorage/Config/GoToStart")
local SignPlan = require("../src/ServerScriptService/Tracks/SignPlan")
local ParkPlan = require("../src/ServerScriptService/Tracks/ParkPlan")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local Village = require("../src/ReplicatedStorage/Config/Village")
local WorldLife = require("../src/ReplicatedStorage/Config/WorldLife")
local Arenas = require("../src/ReplicatedStorage/Config/Arenas")
local FreestyleZones = require("../src/ReplicatedStorage/Config/FreestyleZones")
local DecorModels = require("../src/ReplicatedStorage/Config/DecorModels")
local DecorAssets = require("../src/ReplicatedStorage/Config/DecorAssets")
local Registry = require("../tools/lib/track_registry")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"

local Tracks = {
	list = function(includeDev)
		local out = {}
		for _, t in ipairs(Registry.all()) do
			if includeDev or not t.devOnly then
				table.insert(out, t)
			end
		end
		return out
	end,
}

local function boardsExpected()
	local starts = {}
	for _, def in ipairs(Tracks.list(false)) do
		if def.loadAtStart then
			local p = TrackKit.pointAt(TrackKit.prepare(def, 4), 0)
			table.insert(starts, { x = p.x, y = p.y, z = p.z })
		end
	end
	local n = 0
	for _, lift in ipairs(Lifts.list(false)) do
		for _, s in ipairs(starts) do
			if GoToStart.liftServes(lift, s, GoToStartCfg) then
				n += 1
				break
			end
		end
	end
	return n
end

local libs = {
	Tracks = Tracks,
	Lifts = Lifts,
	Village = Village,
	VillageKit = VillageKit,
	WorldLife = WorldLife,
	LiftLogic = LiftLogic,
	Arenas = Arenas,
	FreestyleZones = FreestyleZones,
	signsFor = function(def)
		return #SignPlan.forTrack(TrackKit.prepare(def, 4), TrackKit)
	end,
	parkPieces = function(def)
		return #ParkPlan.pieces(def)
	end,
	boardsExpected = boardsExpected,
}
local exp = WA.expectedServer(libs, false)

-- Monde « complet » : trouvé = attendu partout.
local function fullFound()
	return {
		terrainBlocks = 120,
		terrainVoxels = 40,
		buildings = exp.buildings,
		props = exp.props,
		fountains = exp.fountains,
		villageSigns = 4,
		stations = exp.stations,
		pylons = exp.pylons,
		cables = exp.cables,
		tracksBuilt = exp.tracks,
		tracksMarked = exp.tracks,
		gates = exp.tracks,
		signs = exp.signs,
		departureBoards = exp.boards,
		arenas = exp.arenas,
		zones = exp.zones,
		rails = exp.rails,
		landmarks = exp.landmarks,
		spawns = 1,
		decorLoaded = #WA.serverModelNames(DecorModels.Models, DecorAssets),
	}
end
local function find(cats, id)
	for _, c in ipairs(cats) do
		if c.id == id then
			return c
		end
	end
	error("catégorie absente : " .. id)
end

H.test("calendrier : 45 s puis 120 s, 5 passes au plus", function()
	H.eq(WA.delayBefore(1), 45)
	for i = 2, 5 do
		H.eq(WA.delayBefore(i), 120)
	end
	H.eq(WA.delayBefore(6), nil)
	H.eq(WA.delayBefore(0), nil)
	H.eq(WA.SCHEDULE.maxRuns, 5)
end)

H.test("ligne de journal : format « [Monde] catégorie : trouvé N / attendu ≥ M »", function()
	local c = WA.category("tracks", "pistes", 3, 18)
	H.eq(WA.line(c), "[Monde] pistes : trouvé 3 / attendu ≥ 18")
	H.ok(not c.ok and WA.category("tracks", "pistes", 18, 18).ok and WA.category("tracks", "pistes", 19, 18).ok, "seuil ≥")
	H.ok(WA.category("x", "inconnue", 0, 1).cause:find("cause inconnue", 1, true), "cause par défaut")
end)

H.test("attendus lus dans la config réelle (pistes, village, remontées, arènes)", function()
	local n = 0
	for _, t in ipairs(Tracks.list(false)) do
		if t.loadAtStart then
			n += 1
		end
	end
	H.eq(exp.tracks, n)
	H.eq(exp.tracks, 18, "18 pistes hors piste d'essai")
	H.eq(WA.expectedServer(libs, true).tracks, 19, "la piste d'essai ne compte qu'en mode dev")
	H.eq(exp.buildings, #VillageKit.layout(Village) + 1)
	local enabled, pylons, cables = 0, 0, 0
	for _, l in ipairs(Lifts.list(false)) do
		if l.enabled then
			enabled += 1
			if LiftLogic.cableRise(l) > 0 then
				local segs = math.max(2, math.ceil(LiftLogic.prepare(l).length / 90))
				cables += segs
				pylons += segs - 1
			end
		end
	end
	H.eq(exp.stations, enabled * 2)
	H.eq(exp.pylons, pylons)
	H.eq(exp.cables, cables)
	H.ok(exp.pylons > 0 and exp.cables > exp.pylons, "des remontées à câble existent")
	H.eq(exp.arenas, #Arenas)
	H.eq(exp.zones, #FreestyleZones)
	H.ok(exp.fountains >= 1 and exp.props >= exp.fountains, "fontaine et mobilier planifiés")
	H.ok(exp.signs > 0 and exp.rails > 0 and exp.boards > 0 and exp.landmarks > 0, "panneaux, rails, départs, repères attendus")
end)

H.test("monde complet : toutes les catégories serveur sont bonnes, résumé « [Monde] OK »", function()
	local cats = WA.serverCategories(exp, fullFound(), #WA.serverModelNames(DecorModels.Models, DecorAssets))
	local ok, text = WA.summary(cats)
	H.ok(ok and text == "[Monde] OK", text)
	H.eq(#WA.failing(cats), 0)
end)

H.test("village vide : INCOMPLET nomme la catégorie et la cause est précise", function()
	local f = fullFound()
	f.buildings, f.props, f.fountains = 0, 0, 0
	local cats = WA.serverCategories(exp, f, 0)
	local ok, text = WA.summary(cats)
	H.ok(not ok and text:find("^%[Monde%] INCOMPLET : "), text)
	H.ok(text:find("village (bâtiments)", 1, true) and text:find("fontaine", 1, true), text)
	local c = find(cats, "village_buildings")
	H.ok(not c.ok and c.cause:find("VillageBuilder", 1, true), c.cause)
	H.eq(WA.line(c), ("[Monde] village (bâtiments) : trouvé 0 / attendu ≥ %d"):format(exp.buildings))
end)

H.test("modèles de décor absents : repli procédural, résumé distinct des manques bloquants", function()
	local f = fullFound()
	f.decorLoaded = 0
	local planned = #WA.serverModelNames(DecorModels.Models, DecorAssets)
	local cats = WA.serverCategories(exp, f, planned)
	local c = find(cats, "decor_models_server")
	H.ok(c.soft and not c.ok and c.cause:find("LoadAsset", 1, true))
	local _, text = WA.summary(cats)
	H.ok(text:find("aucun élément bloquant", 1, true) and text:find("repli procédural actif", 1, true), text)
	f.buildings = 0
	local _, text2 = WA.summary(WA.serverCategories(exp, f, planned))
	H.ok(text2:find("village (bâtiments)", 1, true) and text2:find("(repli procédural actif : modèles de décor", 1, true), text2)
	H.eq(#WA.serverCategories(exp, fullFound(), 0), #cats - 1, "sans modèle prévu, la catégorie est omise")
end)

H.test("chaque catégorie produite a une cause dédiée", function()
	local all = WA.serverCategories(exp, fullFound(), 5)
	for _, c in
		ipairs(WA.clientCategories({
			forestEnabled = true,
			forestAlive = 1,
			forestPlanned = 1,
			polesPlanned = 1,
			polesPlanExpected = 1,
			polesWanted = 1,
			polesAlive = 1,
			npcPlanned = 1,
			npcExpected = 1,
			carriersAlive = 1,
			carriersExpected = 1,
			decorPresent = 1,
			decorExpected = 1,
			trailReady = 1,
		}, 1700))
	do
		table.insert(all, c)
	end
	for _, c in ipairs(all) do
		H.ok(WA.CAUSES[c.id] ~= nil and not c.cause:find("cause inconnue", 1, true), "cause manquante : " .. c.id)
	end
end)

H.test("client : forêt (plan vide, plafond, désactivée) et pas de chiffre en dur", function()
	local base = {
		forestEnabled = true,
		forestAlive = 0,
		forestPlanned = 0,
		polesPlanned = 10,
		polesPlanExpected = 1,
		polesWanted = 4,
		polesAlive = 4,
		npcPlanned = 5,
		npcExpected = 1,
		carriersAlive = 2,
		carriersExpected = 2,
		decorPresent = 3,
		decorExpected = 3,
		trailReady = 1,
	}
	local function cat(f, id)
		return find(WA.clientCategories(f, WorldLife.Forest.maxItems.pc), id)
	end
	local c = cat(base, "forest_alive")
	H.ok(not c.ok and c.expected == 1, "forêt vide alors qu'elle doit exister")
	base.forestPlanned, base.forestAlive = 800, 800
	H.ok(cat(base, "forest_alive").ok)
	base.forestPlanned, base.forestAlive = 5000, 100
	H.eq(cat(base, "forest_alive").expected, WorldLife.Forest.maxItems.pc, "bornée par le plafond d'éléments")
	H.ok(not cat(base, "forest_alive").ok)
	base.forestEnabled = false
	H.ok(cat(base, "forest_alive").ok, "forêt désactivée en config : rien d'attendu")
	base.polesWanted, base.polesAlive = 6, 0
	H.ok(not cat(base, "poles_alive").ok)
	base.carriersAlive = 0
	H.ok(not cat(base, "lift_carriers").ok)
	H.eq(WA.forestExpected(100, 0), 1)
end)

H.test("modèles de décor : noms attendus côté serveur et client, liste des manquants", function()
	local server = WA.serverModelNames(DecorModels.Models, DecorAssets)
	local client = WA.clientModelNames(DecorModels.Models, DecorLoad.needsClient, DecorAssets)
	H.ok(#server > 0 and #client > 0 and #client < #server, "le client reçoit un sous-ensemble")
	local present = {}
	for _, n in ipairs(client) do
		present[n] = true
	end
	H.eq(#WA.missingNames(client, present), 0)
	present[client[1]] = nil
	present[client[2]] = nil
	local missing = WA.missingNames(client, present)
	H.eq(#missing, 2)
	H.eq(missing[1], client[1], "ordre du catalogue conservé")
	local set = {}
	for _, n in ipairs(client) do
		set[n] = true
	end
	H.ok(set.Tree_Spruce_D and set.Pole_Marker and set.Gondola_Cabin, "arbres, piquets et porteurs sont attendus côté client")
end)

H.test("apparition : le village est la zone de départ, une piste ou le vide déclenchent le replacement", function()
	local s = WA.villageSpawnPoint(Village)
	H.eq(s.x, Village.center.x + Village.spawn.dx)
	H.eq(s.z, Village.center.z + Village.spawn.dz)
	H.ok(WA.insideVillage(Village, s.x, s.z))
	H.ok(not WA.needsRespawnFix(Village, s.x, s.y, s.z), "au point d'apparition : rien à faire")
	local def = Registry.all()[2] -- une piste : son départ est hors du plateau du village
	local p = TrackKit.pointAt(TrackKit.prepare(def, 4), 0)
	H.ok(WA.needsRespawnFix(Village, p.x, p.y, p.z), "apparu sur une piste : replacer")
	H.ok(WA.needsRespawnFix(Village, 0, 5, 0), "apparu à l'origine : replacer")
	H.ok(WA.needsRespawnFix(Village, s.x, Village.center.y - 200, s.z), "tombé sous le plateau : replacer")
	H.ok(WA.distanceToVillage(Village, s.x + 3, s.z + 4) == 5)
end)

H.test("services : serveur, client, bootstrap et apparition branchés (contrats statiques)", function()
	local main = fs.readFile(ROOT .. "/ServerScriptService/Main.server.luau")
	H.ok(main:find('safeRequire("WorldAudit")', 1, true) and main:find("WorldAudit.init()", 1, true), "Main démarre le rapport serveur")
	H.ok(main:find("afterLoad", 1, true) and main:find("Placement", 1, true), "Main branche le placement au village")
	local srv = fs.readFile(ROOT .. "/ServerScriptService/WorldAudit/init.luau")
	H.ok(srv:find("Core.SCHEDULE.maxRuns", 1, true) and srv:find('GetAttribute("WorldAudit") == false', 1, true), "calendrier et désactivation par attribut")
	H.ok(srv:find("Core.expectedServer", 1, true) and srv:find("Core.summary", 1, true) and srv:find("warn(", 1, true), "attendus, résumé et warn")
	H.ok(not srv:find(":Destroy()", 1, true) and not srv:find("Instance.new", 1, true), "lecture seule")
	local cli = fs.readFile(ROOT .. "/StarterPlayer/StarterPlayerScripts/World/WorldAuditClient.client.luau")
	H.ok(cli:find("Core.clientCategories", 1, true) and cli:find('GetAttribute("WorldAudit") == false', 1, true), "client : catégories et désactivation")
	H.ok(not cli:find("FireServer", 1, true) and not cli:find("InvokeServer", 1, true), "aucun Remote")
	local boot = fs.readFile(ROOT .. "/ServerScriptService/Tracks/MountainBootstrap.server.luau")
	H.ok(boot:find("stage(", 1, true) and boot:find("WorldStages", 1, true) and boot:find("TerrainBlocks", 1, true), "étapes isolées et journalisées")
	H.ok(boot:find('SetAttribute("AllowDevContent", allowDev)', 1, true) < boot:find("local function build", 1, true), "AllowDevContent publié avant la construction")
	H.ok(not boot:find("pcall(DecorSwap.swapAll, Workspace)\n\t\t\t\tend", 1, true), "plus de pcall muet sur swapAll")
	local cs = fs.readFile(ROOT .. "/ServerScriptService/CharacterSpawn/init.luau")
	H.ok(cs:find("afterLoad", 1, true) and cs:find("LATE_TIMEOUT", 1, true), "apparition : hook de placement et reprise tardive")
	local pl = fs.readFile(ROOT .. "/ServerScriptService/CharacterSpawn/Placement.luau")
	H.ok(pl:find('"spawn"', 1, true) and pl:find("needsRespawnFix", 1, true), "placement par le contrat de repositionnement (raison spawn)")
	local lift = fs.readFile(ROOT .. "/ServerScriptService/Lifts/LiftService.server.luau")
	H.ok(lift:find("stationHut(", 1, true), "abri de repli sur les gares")
end)

H.finish("world_audit")
