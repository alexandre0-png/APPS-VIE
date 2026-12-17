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
	church = { body = { 205, 198, 185 }, roof = { 90, 70, 60 }, windows = true, smoke = false },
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

-- Forêt : règles de placement (ServerScriptService/Tracks/ForestPlan). Altitudes en studs (monde Y), distances en studs.
WorldLife.Forest = {
	enabled = true,
	replacesTrackDecor = true, -- la forêt remplace le semis par bandes de TrackBuilder
	seed = 90210,
	cell = 14, -- maille de candidats (un arbre au plus par maille, décalé)
	jitter = 5,
	chunk = 288, -- taille de bloc de construction (studs) : un Model Atomic par bloc
	maxTrees = 9000, -- plafond serveur ; `quality` (0..1) amincit uniformément
	treeLine = { start = 690, finish = 800 }, -- densité → 0 entre les deux
	maxSlope = 0.62, -- pente (dy/dx) au-delà de laquelle aucun arbre
	softSlope = 0.38, -- au-dessus : densité réduite
	clearing = { scale = 150, threshold = 0.34, soft = 0.14 }, -- bruit basse fréquence : < seuil = clairière
	grove = { scale = 70, bonus = 0.35 }, -- bruit moyen : bosquets plus denses
	edgeBand = 36, -- bande le long des pistes où la densité est renforcée (arbres en bordure)
	edgeBonus = 0.3,
	trackMargin = 7, -- distance minimale au bord de la zone jouable
	liftMargin = 14, -- distance minimale au bord du couloir de remontée
	rectMargin = 26, -- village, plateaux, arène
	baseDensity = 0.85,
	-- Espèces par altitude : tente (min, pic, max). `models` = noms du catalogue (modèles Blender), `lod` = variante lointaine.
	species = {
		{
			id = "spruce",
			min = 90,
			peak = 280,
			max = 640,
			models = { "Tree_Spruce_A", "Tree_Spruce_B", "Tree_Spruce_C" },
			height = { 24, 38 },
			crown = { 30, 70, 48 },
			trunk = { 74, 52, 34 },
		},
		{ id = "larch", min = 330, peak = 520, max = 760, models = { "Tree_Larch_A", "Tree_Larch_B" }, height = { 22, 32 }, crown = { 112, 128, 64 }, trunk = { 88, 66, 44 } },
		{ id = "dwarf_pine", min = 600, peak = 720, max = 820, models = { "Pin_Nain" }, height = { 6, 11 }, crown = { 40, 80, 56 }, trunk = { 80, 60, 44 } },
	},
	scale = { 0.8, 1.25 },
	tiltDeg = 4,
	-- Compagnons au pied des arbres (probabilités par arbre) : souche, rocher, bois mort.
	companions = { stump = 0.05, rock = 0.07, deadwood = 0.035 },
	companionModels = { stump = "Souche", rock = "Rocher_A", deadwood = "Arbre_Mort" },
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

return WorldLife
