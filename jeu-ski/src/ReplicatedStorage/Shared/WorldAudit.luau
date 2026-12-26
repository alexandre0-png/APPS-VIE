--!strict
-- WorldAudit : logique PURE du rapport de monde (« [Monde] catégorie : trouvé N / attendu ≥ M »). Aucune dépendance Roblox : testée sous Lune.
-- Les « attendus » sont calculés depuis la config et les plans (Tracks, Village, Lifts, Arenas, FreestyleZones, WorldLife, DecorModels), jamais en dur.
-- Le service serveur (ServerScriptService/WorldAudit) et le client (StarterPlayerScripts/World/WorldAuditClient) comptent les instances
-- et passent les nombres trouvés ici ; ce module fabrique les catégories, les lignes de journal, les causes probables et le résumé.
local WorldAudit = {}

export type Category = {
	id: string,
	label: string,
	found: number,
	expected: number,
	ok: boolean,
	soft: boolean, -- repli procédural actif : l'écart est signalé mais le monde reste jouable
	cause: string,
}

-- Calendrier : première passe 45 s après TerrainReady, puis toutes les 120 s, 5 passes au plus.
WorldAudit.SCHEDULE = { firstDelay = 45, interval = 120, maxRuns = 5 }

-- Attente avant la passe `run` (1 = première) ; nil quand toutes les passes ont eu lieu.
function WorldAudit.delayBefore(run: number): number?
	local s = WorldAudit.SCHEDULE
	if run < 1 or run > s.maxRuns then
		return nil
	end
	return if run == 1 then s.firstDelay else s.interval
end

-- Causes probables par catégorie (affichées sous la ligne rouge). Ordre : la plus probable d'abord.
WorldAudit.CAUSES = {
	terrain_blocks = "MountainBuilder.buildTerrain a échoué ou n'a pas tourné (cherche « [Mountain] échec du terrain » plus haut) ; plan vide ; ordre de démarrage (TerrainReady posé trop tôt).",
	terrain_voxels = "le terrain n'est pas écrit sous le village : Terrain:WriteVoxels a échoué (cherche « [Mountain] » / « TerrainWriter ») ou le champ WorldField est vide.",
	village_buildings = "VillageBuilder.build a échoué (cherche « [Village] échec de construction ») ou n'a pas tourné ; Workspace.Village.Buildings absent.",
	village_props = "VillageKit.props a produit moins d'objets que prévu, ou VillageBuilder a échoué avant la boucle des accessoires.",
	village_fountain = "aucune fontaine placée : kind « fountain » absent de WorldLife.Props ou de Village.props.",
	village_signs = "Workspace.Village.Signs absent : VillageBuilder a échoué avant la signalétique.",
	lift_stations = "LiftService n'a pas construit les gares (cherche « [Lifts] échec de construction ») ou attend encore TerrainReady (180 s maximum).",
	lift_pylons = "LiftService : pylônes non posés (raycast sur un terrain absent ?) ou remontée sans pylône par conception (tapis).",
	lift_cables = "LiftService : segments de câble non construits ; même cause que les gares.",
	tracks = "TrackBuilder.build a échoué pour une piste (cherche « [Tracks] échec de construction ») ; pistes loadAtStart non construites.",
	track_markers = "buildMarkers n'a pas posé Start/Finish dans Workspace.Tracks.<id>.Markers (échec de TrackBuilder.build).",
	track_gates = "portes de départ (tag TrackGate, Kind=start) absentes : TrackBuilder.build a échoué ou le tag n'est pas posé.",
	track_signs = "SignBuilder.buildTrack n'a pas produit les panneaux (Workspace.Tracks.<id>.Signs vide) : échec de TrackBuilder ou plan SignPlan vide.",
	departure_boards = "DepartureBoards.build a échoué (cherche « [Mountain] panneaux « Départs ») ou aucune remontée ne dessert un départ.",
	arenas = "ArenaBuilder.buildAll a échoué (cherche « [Arenas] échec de construction ») ; Workspace.BattleArenas vide.",
	freestyle_zones = "ParkBuilder.build n'a pas posé la zone FreestyleZone (piste snowpark non construite).",
	grind_rails = "ParkBuilder.build n'a pas posé les rails/boîtes (tag GrindRail) : piste snowpark non construite.",
	landmarks = "LandmarkBuilder.build a échoué (cherche « [Landmarks] échec de construction »).",
	spawn = "VillageSpawn (SpawnLocation taguée) absent : VillageBuilder a échoué avant la création du point d'apparition ; les joueurs tombent hors village.",
	decor_models_server = "InsertService:LoadAsset a échoué (modèles non possédés par le créateur de l'expérience, réseau, ou DecorLoader non démarré) : le repli procédural reste affiché. Liste des noms manquants juste dessous.",
	forest_alive = "forêt locale vide : ForestWorld.env a échoué (cherche « [Forest] monde indisponible »), ForestClient n'a pas démarré, ou le plan est vide dans le rayon de la caméra.",
	poles_plan = "PoleKit.plan n'a produit aucun piquet : pistes loadAtStart absentes de Tracks.list(false) côté client.",
	poles_alive = "PoleClient n'a pas instancié les piquets voulus autour de la caméra (script client arrêté ou Workspace.CurrentCamera absent).",
	npc_plan = "aucune définition de skieur/piéton/dameuse planifiée : WorldLife.NpcSkiers / Pedestrians / Ambient désactivés ou scripts client arrêtés.",
	lift_carriers = "LiftVisuals n'a pas créé les porteurs des remontées proches de la caméra : attribut T0/Ready absent sur Workspace.Lifts.<id> (LiftService en retard) ou script client arrêté.",
	decor_models_client = "ReplicatedStorage.DecorModels incomplet : DecorLoader n'a pas fini ou LoadAsset a échoué ; forêt, piquets et dameuses utilisent le repli procédural.",
	trail_fx = "TrailFx.client n'a pas démarré (aucun attribut TrailFxReady sur le joueur).",
}

function WorldAudit.category(id: string, label: string, found: number, expected: number, soft: boolean?): Category
	return {
		id = id,
		label = label,
		found = found,
		expected = expected,
		ok = found >= expected,
		soft = soft == true,
		cause = WorldAudit.CAUSES[id] or "cause inconnue (voir les warn précédents du journal)",
	}
end

-- « [Monde] terrain : trouvé 3 / attendu ≥ 1 »
function WorldAudit.line(cat: Category): string
	return ("[Monde] %s : trouvé %d / attendu ≥ %d"):format(cat.label, cat.found, cat.expected)
end

function WorldAudit.failing(cats: { Category }): { Category }
	local out = {}
	for _, c in ipairs(cats) do
		if not c.ok then
			table.insert(out, c)
		end
	end
	return out
end

-- Résumé final : (tout est bon, « [Monde] OK » ou « [Monde] INCOMPLET : a, b (repli procédural : c) »).
function WorldAudit.summary(cats: { Category }): (boolean, string)
	local hard, soft = {}, {}
	for _, c in ipairs(WorldAudit.failing(cats)) do
		table.insert(if c.soft then soft else hard, c.label)
	end
	if #hard == 0 and #soft == 0 then
		return true, "[Monde] OK"
	end
	local text = "[Monde] INCOMPLET : " .. (if #hard > 0 then table.concat(hard, ", ") else "aucun élément bloquant")
	if #soft > 0 then
		text ..= " (repli procédural actif : " .. table.concat(soft, ", ") .. ")"
	end
	return false, text
end

-- Noms attendus absents de l'ensemble présent (ordre de la liste attendue).
function WorldAudit.missingNames(expectedNames: { string }, present: { [string]: boolean }): { string }
	local out = {}
	for _, n in ipairs(expectedNames) do
		if not present[n] then
			table.insert(out, n)
		end
	end
	return out
end

-- Forêt : éléments attendus = ceux que le plan a produits pour les blocs construits, bornés par le plafond ; au moins 1 (une forêt doit exister).
function WorldAudit.forestExpected(maxItems: number, planned: number): number
	return math.max(1, math.min(maxItems, planned))
end

-- Point d'apparition prévu au village (repère monde) : même formule que VillageBuilder (centre + spawn, y du plateau + 1,5).
function WorldAudit.villageSpawnPoint(village: any): { x: number, y: number, z: number }
	return { x = village.center.x + village.spawn.dx, y = village.center.y + 1.5, z = village.center.z + village.spawn.dz }
end

-- Distance horizontale d'un point au point d'apparition du village.
function WorldAudit.distanceToVillage(village: any, x: number, z: number): number
	local s = WorldAudit.villageSpawnPoint(village)
	return math.sqrt((x - s.x) ^ 2 + (z - s.z) ^ 2)
end

-- Un personnage est « au village » s'il est dans le plateau (demi-taille de Config/Village) ; sinon l'apparition doit le replacer.
function WorldAudit.insideVillage(village: any, x: number, z: number): boolean
	return math.abs(x - village.center.x) <= village.halfSize.x and math.abs(z - village.center.z) <= village.halfSize.z
end

-- Un personnage tombé sous le plateau (vide) doit être replacé au village.
function WorldAudit.needsRespawnFix(village: any, x: number, y: number, z: number): boolean
	return not WorldAudit.insideVillage(village, x, z) or y < village.center.y - 50
end

-- ===== Attendus du serveur (depuis la config) =====
-- libs = { Tracks, Lifts, Village, VillageKit, WorldLife, LiftLogic, Arenas, FreestyleZones, signsFor(def) -> number, parkPieces(def) -> number, boardsExpected() -> number }
export type ExpectedServer = {
	tracks: number,
	signs: number,
	rails: number,
	buildings: number,
	props: number,
	fountains: number,
	stations: number,
	pylons: number,
	cables: number,
	arenas: number,
	zones: number,
	landmarks: number,
	boards: number,
}

local CABLE_SEGMENT = 90 -- studs : même valeur que LiftService (segments de ~90 studs)

function WorldAudit.cableSegments(P: any): number
	return math.max(2, math.ceil(P.length / CABLE_SEGMENT))
end

function WorldAudit.expectedServer(libs: any, allowDev: boolean): ExpectedServer
	local tracks, signs, rails = 0, 0, 0
	for _, def in ipairs(libs.Tracks.list(allowDev)) do
		if def.loadAtStart then
			tracks += 1
			signs += libs.signsFor(def)
			rails += libs.parkPieces(def)
		end
	end
	local stations, pylons, cables = 0, 0, 0
	for _, lift in ipairs(libs.Lifts.list(allowDev)) do
		if lift.enabled then
			stations += 2
			if libs.LiftLogic.cableRise(lift) > 0 then
				local n = WorldAudit.cableSegments(libs.LiftLogic.prepare(lift))
				cables += n
				pylons += n - 1
			end
		end
	end
	local props, fountains = 0, 0
	for _, pr in ipairs(libs.VillageKit.props(libs.Village, libs.WorldLife)) do
		if libs.WorldLife.Props[pr.kind] then
			props += 1
			if pr.kind == "fountain" then
				fountains += 1
			end
		end
	end
	return {
		tracks = tracks,
		signs = signs,
		rails = rails,
		buildings = #libs.VillageKit.layout(libs.Village), -- la gare de la télécabine appartient aux remontées (LiftService)
		props = props,
		fountains = fountains,
		stations = stations,
		pylons = pylons,
		cables = cables,
		arenas = #libs.Arenas,
		zones = #libs.FreestyleZones,
		landmarks = #libs.WorldLife.Landmarks + #libs.WorldLife.Garden.snowmen,
		boards = libs.boardsExpected(),
	}
end

-- Nombres trouvés dans le monde (comptés par le service serveur).
export type FoundServer = {
	terrainBlocks: number,
	terrainVoxels: number,
	buildings: number,
	props: number,
	fountains: number,
	villageSigns: number,
	stations: number,
	pylons: number,
	cables: number,
	tracksBuilt: number,
	tracksMarked: number,
	gates: number,
	signs: number,
	departureBoards: number,
	arenas: number,
	zones: number,
	rails: number,
	landmarks: number,
	spawns: number,
	decorLoaded: number,
}

function WorldAudit.serverCategories(exp: ExpectedServer, f: FoundServer, decorPlanned: number): { Category }
	local C = WorldAudit.category
	local cats = {
		C("terrain_blocks", "terrain (blocs écrits)", f.terrainBlocks, 1),
		C("terrain_voxels", "terrain (matière sous le village)", f.terrainVoxels, 1),
		C("village_buildings", "village (bâtiments)", f.buildings, exp.buildings),
		C("village_props", "mobilier du village", f.props, exp.props),
		C("village_fountain", "fontaine", f.fountains, exp.fountains),
		C("village_signs", "panneaux du village", f.villageSigns, 1),
		C("lift_stations", "remontées (gares)", f.stations, exp.stations),
		C("lift_pylons", "remontées (pylônes)", f.pylons, exp.pylons),
		C("lift_cables", "remontées (segments de câble)", f.cables, exp.cables),
		C("tracks", "pistes", f.tracksBuilt, exp.tracks),
		C("track_markers", "balisage des pistes (Start/Finish)", f.tracksMarked, exp.tracks),
		C("track_gates", "portes de départ", f.gates, exp.tracks),
		C("track_signs", "panneaux de piste", f.signs, exp.signs),
		C("departure_boards", "panneaux « Départs »", f.departureBoards, exp.boards),
		C("arenas", "arènes", f.arenas, exp.arenas),
		C("freestyle_zones", "zones freestyle", f.zones, exp.zones),
		C("grind_rails", "rails et boîtes", f.rails, exp.rails),
		C("landmarks", "repères (refuge, jardin)", f.landmarks, exp.landmarks),
		C("spawn", "point d'apparition (village)", f.spawns, 1),
	}
	if decorPlanned > 0 then
		table.insert(cats, C("decor_models_server", "modèles de décor chargés (serveur)", f.decorLoaded, decorPlanned, true))
	end
	return cats
end

-- ===== Client =====
export type FoundClient = {
	forestEnabled: boolean,
	forestAlive: number,
	forestPlanned: number,
	polesPlanned: number,
	polesPlanExpected: number, -- 0 si WorldLife.Poles est désactivé
	polesWanted: number,
	polesAlive: number,
	npcPlanned: number,
	npcExpected: number, -- 0 si skieurs, piétons, dameuses et canons sont tous désactivés
	carriersAlive: number,
	carriersExpected: number,
	decorPresent: number,
	decorExpected: number,
	trailReady: number,
}

function WorldAudit.clientCategories(f: FoundClient, forestMaxItems: number): { Category }
	local C = WorldAudit.category
	return {
		C("forest_alive", "forêt locale (éléments vivants)", f.forestAlive, if f.forestEnabled then WorldAudit.forestExpected(forestMaxItems, f.forestPlanned) else 0),
		C("poles_plan", "piquets (plan)", f.polesPlanned, f.polesPlanExpected),
		C("poles_alive", "piquets (vivants autour de la caméra)", f.polesAlive, f.polesWanted),
		C("npc_plan", "PNJ, dameuses et canons (définitions planifiées)", f.npcPlanned, f.npcExpected),
		C("lift_carriers", "cabines et sièges (remontées proches)", f.carriersAlive, f.carriersExpected),
		C("decor_models_client", "modèles de décor côté client", f.decorPresent, f.decorExpected, true),
		C("trail_fx", "traînées (TrailFx prêt)", f.trailReady, 1),
	}
end

-- Noms de modèles que le client doit recevoir (DecorLoad.needsClient) d'après le catalogue ; `needsClient(group, name)` est passé en paramètre.
function WorldAudit.clientModelNames(models: { any }, needsClient: (string?, string?) -> boolean, assets: { [string]: number }): { string }
	local out = {}
	for _, m in ipairs(models) do
		if assets[m.name] and needsClient(m.group, m.name) then
			table.insert(out, m.name)
		end
	end
	return out
end

-- Noms de modèles que le serveur doit charger (présents dans Config/DecorAssets et au catalogue).
function WorldAudit.serverModelNames(models: { any }, assets: { [string]: number }): { string }
	local out = {}
	for _, m in ipairs(models) do
		if assets[m.name] then
			table.insert(out, m.name)
		end
	end
	return out
end

return WorldAudit
