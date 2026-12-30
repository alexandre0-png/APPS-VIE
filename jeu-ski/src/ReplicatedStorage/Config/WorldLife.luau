--!strict
-- Config/WorldLife : règles de placement du décor « monde vivant » (village d'abord ; forêt et vie ambiante ensuite).
-- Les modèles se branchent PAR NOM (Config/DecorAssets) ; chaque accessoire garde un repère procédural (taille, couleur, matière).
-- Tailles {largeur X, hauteur Y, profondeur Z} en studs, origine au sol : à respecter côté Blender (catalogue Config/DecorModels).
local WorldLife = {}

-- Repères procéduraux par type d'accessoire.
WorldLife.Props = {
	lamp = { model = "Lampadaire", size = { 3.6, 15.9, 2.2 }, color = { 55, 55, 60 }, material = "Metal" },
	bench = { model = "Banc", size = { 7, 4.2, 2 }, color = { 120, 85, 55 }, material = "Wood" },
	logs = { model = "Buches", size = { 6.4, 5.1, 3.8 }, color = { 110, 78, 50 }, material = "Wood" },
	snowman = { model = "BonhommeNeige", size = { 10.2, 12.7, 5.9 }, color = { 245, 247, 250 }, material = "Snow" },
	skirack = { model = "RatelierSkis", size = { 10, 7.2, 1.4 }, color = { 90, 70, 50 }, material = "Wood" },
	banner = { model = "Banniere", size = { 3.9, 18, 0.6 }, color = { 190, 40, 40 }, material = "Fabric" },
	fountain = { model = "Fontaine", size = { 13.6, 6.6, 13.6 }, color = { 170, 175, 185 }, material = "Slate" },
	groomer = { model = "Dameuse", size = { 12.2, 10, 19.3 }, color = { 200, 50, 40 }, material = "Metal" },
	car = { model = nil, size = { 6, 4, 12 }, color = { 70, 90, 120 }, material = "Metal" },
}

-- Couleur du corps de bâtiment par type (repli procédural) et nombre de fenêtres par mètre de façade.
WorldLife.Kinds = {
	chalet = { body = { 120, 88, 60 }, roof = { 235, 240, 245 }, windows = true, smoke = true },
	mazot = { body = { 104, 74, 50 }, roof = { 235, 240, 245 }, windows = true, smoke = false },
	hotel = { body = { 196, 160, 120 }, roof = { 150, 70, 60 }, windows = true, smoke = true, sign = { 200, 60, 50 } },
	restaurant = { body = { 190, 150, 100 }, roof = { 235, 240, 245 }, windows = true, smoke = true, sign = { 230, 170, 40 } },
	shop = { body = { 170, 135, 100 }, roof = { 235, 240, 245 }, windows = true, smoke = false, sign = { 60, 130, 190 } },
	school = { body = { 90, 130, 175 }, roof = { 235, 240, 245 }, windows = true, smoke = false, sign = { 245, 245, 250 } },
	nursery = { body = { 235, 170, 70 }, roof = { 235, 240, 245 }, windows = true, smoke = false, sign = { 120, 190, 90 } },
	garage = { body = { 100, 104, 110 }, roof = { 80, 84, 90 }, windows = false, smoke = false },
	hub = { body = { 120, 88, 60 }, roof = { 235, 240, 245 }, windows = true, smoke = true, sign = { 40, 90, 180 } },
}

-- Plafonds (budget serveur/streaming) pour le village.
WorldLife.Village = {
	maxLamps = 40,
	maxSmoke = 20, -- ParticleEmitters de cheminée au total
	maxWindowsPerBuilding = 8,
	lampSpacing = 30,
	pathWidth = 4,
	maxProps = 200,
}

-- Forêt : les RÈGLES sont dans Config/Forest (Shared/ForestPlan) ; le monde (hauteur, dégagement) dans Shared/ForestWorld ;
-- l'instanciation est LOCALE (StarterPlayerScripts/Forest/ForestClient) : aucun arbre côté serveur, aucun coût réseau.
WorldLife.Forest = {
	enabled = true,
	radius = { pc = 900, mobile = 540 }, -- rayon (studs) autour de la caméra où la forêt existe
	chunk = 256, -- taille des blocs instanciés ; un seul bloc lancé par image
	subChunk = 128, -- granularité du calcul du plan (étalé sur plusieurs images)
	itemsPerFrame = 40, -- éléments instanciés par image au maximum
	mobileQuality = 0.5, -- part des éléments conservés sur mobile (amincissement uniforme déterministe)
	maxChunks = 40, -- plafond de blocs vivants simultanément
	maxItems = { pc = 1700, mobile = 650 }, -- plafond d'éléments (arbres + sous-bois) vivants ; mesuré au plus dense : ~1 300 à 900 studs, ~650 à 540 studs (avant amincissement mobile)
}

-- Vie ambiante (visuel local, déterministe en fonction de l'heure serveur ; aucun objet répliqué, aucun coût réseau).
WorldLife.Ambient = {
	-- Dameuses : aller-retour sur une piste (descente = travail, remontée = retour), arrêt `dwell` s à chaque extrémité.
	groomers = {
		{ track = "verte_prairie", speed = 7, dwell = 18, phase = 0.0 },
		{ track = "verte_ecureuils", speed = 7, dwell = 22, phase = 0.5 },
		{ track = "bleue_meleze", speed = 8, dwell = 25, phase = 0.25 },
		{ track = "bleue_vallee", speed = 8, dwell = 25, phase = 0.7 },
	},
	-- Canons à neige : le long du bord des pistes listées, en quinconce, cycle marche/arrêt décalé par canon.
	cannons = {
		tracks = { "verte_prairie", "verte_ecureuils", "verte_sousbois", "bleue_meleze", "bleue_cime", "bleue_combe", "bleue_vallee" },
		spacing = 170, -- studs entre deux canons le long de la piste
		margin = 90, -- distance minimale aux extrémités
		offset = 7, -- au-delà du bord de piste (demi-largeur de piste + offset)
		maxPerTrack = 6,
		period = 110, -- s d'un cycle
		onTime = 60, -- s de projection par cycle
		ramp = 5, -- s de montée / descente du jet
	},
	activeDistance = { groomer = 450, cannon = 320 },
	maxActiveCannons = 14,
}

-- Skieurs PNJ : figurants 100 % LOCAUX (aucun serveur, aucune réplication, aucune collision), calculés depuis l'heure serveur (Shared/NpcSkierKit).
-- Pistes vertes, bleues et rouges ouvertes seulement ; seuls les figurants proches de la caméra existent, jamais plus de `maxActive`.
WorldLife.NpcSkiers = {
	enabled = true,
	maxActive = 12, -- plafond PC ; réduit par l'échelle d'effets (qualité, Ski_ParticleScale, réduction d'effets) : 6 sur mobile (0,5), 2 en qualité basse
	radius = { pc = 420, mobile = 260 }, -- distance caméra maximale d'un figurant (studs)
	perTrack = { green = 2, blue = 2, red = 1 }, -- figurants planifiés par piste (au plus 26 définitions au total)
	speed = { green = 13, blue = 17, red = 21 }, -- studs/s moyens (± 15 % par figurant)
	restSeconds = 9, -- pause hors de vue entre deux descentes
	fadeSeconds = 1.5, -- apparition / disparition en fondu aux extrémités
	weave = { amplitude = 0.45, wavelengthMin = 60, wavelengthMax = 110 }, -- virages : part de la demi-largeur de piste, longueur d'onde (studs)
	trailMinScale = 0.45, -- traces de ski seulement au-dessus de cette échelle d'effets
	palette = {
		{ 214, 66, 58 },
		{ 52, 112, 196 },
		{ 240, 170, 40 },
		{ 70, 160, 96 },
		{ 150, 90, 170 },
		{ 235, 235, 240 },
	},
}

-- Avalanche de signalisation (itinéraires freeride, zones `deepSnow`) : phénomène 100 % VISUEL et local, jamais létal, sans force ni dégât ;
-- Glisse l'ignore (docs/INTERFACES.md « Mécanismes de glisse variés »). Cycle déterministe sur l'heure serveur (Shared/AvalancheKit) :
-- avertissement (cloche + panneau en amont de la zone), coulée le long du bord de la zone, hors de la zone jouable, puis retombée.
WorldLife.Avalanche = {
	enabled = true,
	period = 170, -- s d'un cycle complet
	warnSeconds = 7, -- avertissement avant la coulée
	runSeconds = 8,
	settleSeconds = 4,
	length = 140, -- studs de parcours le long de la piste (au plus la zone)
	offsetBeyond = 8, -- au-delà de la limite jouable (talus), jamais sur le ruban
	radius = { pc = 520, mobile = 340 }, -- distance caméra d'activation
	maxActive = 2, -- coulées simultanées visibles au plus
	rate = 160, -- particules/s à l'échelle d'effets 1 (× échelle)
	sounds = { warn = "cloche", rumble = "vent_fort_loop" }, -- clés de Config/Sounds (aucun nouvel asset)
	volume = { warn = 0.5, rumble = 0.45 },
}

-- Piétons du village : figurants très légers, LOCAUX, de jour seulement (heure de jeu Lighting.ClockTime), le long des rues de Config/Village.streets.
WorldLife.Pedestrians = {
	enabled = true,
	maxActive = 8, -- plafond PC ; × échelle d'effets (4 à 0,5, 2 au minimum)
	count = 14, -- définitions planifiées au total
	radius = 190, -- distance caméra maximale (studs)
	speed = { 3.2, 5 }, -- studs/s (marche)
	pauseSeconds = { 3, 9 }, -- pause à chaque extrémité de la rue
	dayStart = 7.5,
	dayEnd = 17.5,
	fadeHours = 0.5,
	palette = { { 120, 60, 60 }, { 60, 90, 130 }, { 200, 150, 50 }, { 70, 110, 80 }, { 110, 80, 120 }, { 90, 90, 95 } },
}

-- Patineurs de la patinoire du village (Config/Village.flats, kind = "rink") : mêmes plafonds que les piétons, tous dans le même sens.
WorldLife.Skaters = {
	count = 5,
	speed = { 8, 12 }, -- studs/s ; un dépassement se fait par une ligne plus intérieure ou plus extérieure
	margin = { 3.5, 9.5 }, -- distance à la bande, de la ligne extérieure à la ligne intérieure
	ice = 0.7, -- hauteur de la glace au-dessus du plateau
}

-- Piquets de limite jouable (Pole_Marker) : instanciés LOCALEMENT autour de la caméra, détruits au loin (aucune pièce serveur).
-- `maxParts` : plafond de pièces de piquets vivantes (modèle = 5 pièces, repli procédural = 1 pièce).
WorldLife.Poles = {
	enabled = true,
	spacing = 60, -- studs entre deux piquets de limite le long de la piste
	maxParts = { pc = 250, mobile = 120 },
	radius = { pc = 420, mobile = 260 },
	fallbackHeight = 5,
	-- Piquets de bord de piste (procéduraux, couleur de difficulté, 1 pièce) : même méthode, plafond séparé.
	edgeSpacing = 20,
	edgeMaxParts = { pc = 220, mobile = 110 },
	edgeRadius = { pc = 300, mobile = 180 },
}

-- Porteurs des remontées (LiftVisuals) : distance caméra → milieu de la remontée sous laquelle les porteurs existent (rapport de monde : même seuil).
WorldLife.LiftVisuals = { activeDistance = 900, maxCarriers = 60 }

-- Passagers figurants des remontées (LiftVisuals) : part de porteurs occupés par type de remontée (déterministe), cosmétique local.
WorldLife.Riders = {
	enabled = true,
	occupancy = { gondola = 0.6, chair = 0.7 },
	palette = { { 214, 66, 58 }, { 52, 112, 196 }, { 240, 170, 40 }, { 70, 160, 96 }, { 150, 90, 170 } },
}

-- Repères du monde hors village (construits par ServerScriptService/Tracks/LandmarkBuilder, repli procédural + ModelName).
WorldLife.Landmarks = {
	-- Refuge d'altitude du sommet des Mélèzes : restaurant/refuge, fenêtres et lampe de nuit. Position et lacet en studs / degrés. À x = 3200,
	-- la terrasse et la porte (côté +X) donnaient dans le talus de 5 studs de la piste voisine : 22 studs dégagés devant la terrasse à 3165.
	{ id = "refuge_sommet", name = "Refuge du Sommet", model = "Refuge_Sommet", x = 3165, z = 790, y = 700, size = { 54.5, 32, 46.5 }, yaw = 90, windows = 6, lamp = true },
}

-- Scène posée à chaque lieu à découvrir (Tracks/PoiBuilder). Sans entrée : le lieu a déjà son décor (arène, refuge). `yaw` : direction de la
-- vue en degrés (0 = +Z) ; absent = vers l'aval.
WorldLife.PoiScenes = {
	belvedere_prairie = { scene = "deck" },
	belvedere_panorama = { scene = "deck" },
	vallee_belvedere = { scene = "deck" },
	clairiere_ecureuils = { scene = "camp" },
	cachette_combe = { scene = "camp" },
	combe_secrete = { scene = "cabin" },
	sommet_melezes = { scene = "summit", yaw = 0 },
	sentier_veillee = { scene = "rest", yaw = 45 },
	sentier_nursery = { scene = "rest", yaw = -45 },
	gare_melezes = { scene = "sign" },
	lac_gele = { scene = "sign", yaw = 0 },
}

-- Rive du lac gelé (Config/World.plains, champ `lake`) : décalages depuis le centre du lac.
WorldLife.Lake = {
	rocks = {
		{ model = "Rocher_A", dx = 78, dz = 22, yaw = 30 },
		{ model = "Rocher_C", dx = 88, dz = 8, yaw = 140 },
		{ model = "Rocher_C", dx = -80, dz = -8, yaw = 75 },
		{ model = "Rocher_A", dx = -62, dz = 41, yaw = 200 },
		{ model = "Rocher_C", dx = -46, dz = 47, yaw = 310 },
		{ model = "Rocher_C", dx = 30, dz = 50, yaw = 12 },
	},
	benches = { { dx = -14, dz = -55, yaw = 0 }, { dx = 10, dz = -55, yaw = 0 } }, -- côté arrivée de la piste, face au lac
}

-- « Jardin des neiges » (zone débutants, nursery) : bonshommes de neige au bord de la piste Le Petit Pas (s, latéral hors ruban).
WorldLife.Garden = {
	track = "verte_petitpas",
	snowmen = { { s = 45, lateral = -27 }, { s = 80, lateral = 28 }, { s = 125, lateral = -28 }, { s = 150, lateral = 27 }, { s = 195, lateral = -27 }, { s = 225, lateral = 28 } },
}

return WorldLife
