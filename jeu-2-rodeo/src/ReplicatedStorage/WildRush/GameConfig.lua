-- GameConfig : constantes de jeu WILD RUSH (aucun nombre magique ailleurs). Valeurs par espece : voir AnimalConfig.
-- Module pur (nombres, chaines, tables) : utilisable par le serveur, le client et les tests Lune.
-- La liste des iles de progression vient d'Islands (source unique) ; Zones en est deduite.
local Islands
if script and script.Parent then
	Islands = require(script.Parent:WaitForChild("Islands"))
else
	Islands = require("./Islands")
end

local GameConfig = {
	-- Terrain (decor v3, plaine a falaises) : 6 couloirs de 8 studs (48 studs de couloirs), joueur limite a +-FieldHalf (23),
	-- animaux a +-20 (Behaviour). Les falaises (Canyon.lua, decor client) ont leur bord interieur entre Canyon.WallMin (29 =
	-- FieldHalf + 6) et WallMax (32) : toujours au-dela de FieldHalf + PlayerRadius (jamais de coincement).
	-- Accord avec CameraRig (cavalier centre, portrait 390x844) : largeur visible au niveau du cavalier = 66 studs
	-- (= 2 * d * tan(FOV/2) * aspect * profondeur) => ecran = +-33 studs : le pied des falaises (>= 29) est a l'ecran des
	-- deux cotes en permanence, et la monture + lasso (~5,5 studs) fait ~1/12 de la largeur d'ecran.
	-- GroundWidth = sol serveur : couvre la plaine jusqu'au pied des falaises les plus reculees.
	LaneCount = 6,
	LaneWidth = 8,
	FieldHalf = 23,
	GroundWidth = 80,

	-- Mouvement (vitesse laterale mise a l'echelle des couloirs de 8 studs : un changement de couloir prend le meme temps)
	LateralSpeed = 24,
	LateralAccel = 240,
	JumpDuration = 0.7,
	JumpHeight = 7,
	PlayerRadius = 2,
	-- Hitbox HONNETE (regle R14) : corps reels (monture + cavalier, animal sauvage) en boites, a l'echelle de l'espece
	-- (RideHeight / ReferenceRideHeight, bornee), moins Tolerance (0,15 stud = 0,15 m affiche) : on ne meurt jamais sans
	-- toucher. PlayerRadius ci-dessus ne sert plus qu'aux bornes du decor (falaises, couloirs).
	Hitbox = {
		BodyHalfWidth = 1.3, -- buffle de reference : 2,6 studs de large
		BodyHalfLength = 2.0, -- ... 4 studs de long
		AnimalHalfWidth = 1.3,
		AnimalHalfLength = 2.0,
		ReferenceRideHeight = 5.4,
		ScaleMin = 0.8,
		ScaleMax = 1.4,
		Tolerance = 0.15,
		-- ZONE D'ACCEPTABILITE animal/animal (retours v98 S6 : « quand deux animaux s'effleurent on meurt ») : le choc
		-- MORTEL avec un animal sauvage n'utilise que le COEUR des deux corps (72 % de la largeur, 80 % de la longueur
		-- des boites ci-dessus) : un contact de bord (flanc contre flanc, coin, croupe) ne tue pas ; un vrai impact
		-- frontal ou central tue toujours (fenetre de choc >= 4,5 studs de long : aucun passage « a travers » meme a
		-- MaxSpeed et 30 Hz, verifie par tests/hitbox.luau). Les obstacles gardent la boite pleine moins Tolerance.
		-- Equilibrage v112 (T6 « pas trop gentil ») : coeur elargi en LARGEUR de 72 a 78 % : l'effleurement lateral tolere
		-- passe de ~0,9 a ~0,7 stud de chevauchement (buffle contre zebre) ; effleurer ne tue toujours pas. La longueur reste
		-- a 80 % (un contact museau contre croupe a 3 studs reste un effleurement : tests/reglesmort.luau).
		AnimalInnerWidth = 0.78,
		AnimalInnerLength = 0.8,
	},
	-- Protection (invincibilite totale : ni obstacle ni animal ne tue) : au depart de la course (tir du canon, zone de
	-- depart) et apres un revive.
	Protect = {
		StartSeconds = 3,
		CannonSpeedFactor = 0.5, -- au tir du canon, la monture part a 50 % de la vitesse de depart puis accelere (SpeedAccel)
	},
	CrateRadius = 3, -- rayon de contact d'une caisse d'argent (detection serveur, non bloquante)
	SeatHeight = 2.6, -- R15 : centre de la racine a 3 studs des pieds ; les pieds reposent sur le dos de la monture

	-- Vitesse : base de l'animal x Difficulty.SpeedCurve(distance), plafonnee par MaxSpeed. SpeedAccel = lissage lors d'un
	-- changement de monture.
	MaxSpeed = 130, -- ~ plafond de la reference (40 m/s x 3,3 studs/m) ; atteint seulement par les especes les plus rapides

	-- DIFFICULTE (regles R10, R11 ; refonte A ; EQUILIBRAGE v112 T5). Distances en m affiches (= studs).
	--  * Vitesse = vitesse de base de l'espece x facteur(d) (Rules.speedFactor), plafonnee par MaxSpeed :
	--      facteur(d) = Start + (RampTo - Start) x smoothstep(d / RampEnd) + ExpScale x (exp(d / ExpDist) - 1), <= FactorMax.
	--    Retour v112 (T5) : « tres lent au depart, deja tres rapide vers 1 300 m ; la vraie acceleration doit venir vers la
	--    FIN, de facon EXPONENTIELLE ». Avant : points interpoles 0,6 -> 2,2 entre 0 et 2 000 m (x1,66 a 1 300 m). Maintenant :
	--    depart lent (0,6 : ~23 studs/s sur le buffle, rampe douce de ~16 s jusqu'a la vitesse de base vers 450 m), long
	--    MILIEU lent (x1,11 a 1 000 m, x1,19 a 1 500 m, x1,28 a 2 000 m), x2,1 a 5 000 m, puis exponentielle jusqu'au plafond
	--    FactorMax 3,5 vers 7 500 m (le buffle, 42, atteint MaxSpeed 130 vers 7 000 m). Table : Jeu-2-Rodeo-IMPL-EQUILIBRAGE.md.
	--  * Lasso : zone d'accroche (Flight.CatchRadius 9) -> 4,5 studs a 2 000 m, puis continue de retrecir plus lentement
	--    (Flight.LateShrinkPerStud) jusqu'au plancher Flight.RangeMin (3,6 vers 8 000 m) ; le plongeon suit la meme proportion.
	--  * Densite : ecart des rangees d'obstacles de RowSpacingEasy (56) a RowSpacingAt2000 (46, plancher de securite des
	--    rangees epaisses) et chance de blocage de BlockChanceEasy (0,25) a BlockChanceHard (0,8) sur DifficultyRampSegments ;
	--    au-dela, le TEMPS entre deux rangees continue de baisser avec la vitesse (0,96 s a 2 000 m -> 0,35 s au plafond).
	--  * Vitesse laterale x racine(facteur de vitesse), bornee a LateralScaleMax : changer de couloir reste faisable.
	--  Verifie par simulation (tests/difficulte.luau, tests/equilibrage.luau) : bot parfait >= 5 000 m, bot humain (reaction
	--  0,35 s) < 5 000 m sur >= 1/3 des graines, et jamais 12 000 m.
	Difficulty = {
		SpeedModel = {
			Start = 0.60, -- facteur au tir du canon (depart lent, R11)
			RampTo = 1.0, -- fin de la rampe de depart : vitesse de base de l'espece
			RampEnd = 600, -- m : fin de la rampe (smoothstep)
			ExpScale = 0.40, -- amplitude de la partie exponentielle (x2,1 a 5 000 m)
			ExpDist = 3800, -- m : distance caracteristique de l'exponentielle (lente au debut, forte a la fin)
			FactorMax = 3.5, -- plafond du facteur (atteint vers 7 500 m ; le buffle, 42, touche MaxSpeed vers 7 000 m)
		},
		LateralScaleMax = 1.2, -- vitesse laterale x racine(facteur de vitesse), au plus x1,2 (Rules.lateralScale)
		CatchRadiusAt2000 = 4.5,
		RowSpacingAt2000 = 46, -- = MinRowSpacing (rangees epaisses du lot B : TrackChunks.RowBand)
	},
	SpeedAccel = 40,
	SwitchTime = 0.35,

	-- Generation par segments
	SegmentLength = 150,
	SegmentsAhead = 3,
	SegmentsBehind = 1,
	ZoneSegments = 10,
	DifficultyRampSegments = 14, -- ~2 100 m : densite maximale apres 2 000 m (Difficulty)
	FirstRowStart = 90,
	RowStart = 45,
	RowEndMargin = 10,
	RowSpacingEasy = 56,
	-- refonte B : rangees « epaisses » (obstacles decales +-3 et amas : TrackChunks.RowBand) => ecart mini 46 pour garder
	-- le meme temps de manoeuvre au pire cas (vitesse plafond) qu'avec des rangees droites a 36
	RowSpacingHard = 46,
	MinRowSpacing = 46,
	MaxLaneShift = 1,
	MinFreeLanes = 2,
	BlockChanceEasy = 0.25,
	BlockChanceHard = 0.8, -- refonte A : plus dense apres 2 000 m (Difficulty)
	AnimalClearance = 14,
	CratesPerKm = 6, -- densite des caisses d'argent (D11) : une caisse au plus par intervalle entre rangees, chance proportionnelle a sa longueur ; = Economy.CONFIG.CratesPerKm
	CrateY = 1.6, -- hauteur du centre de la caisse (posee au sol)
	CrateEdgeMargin = 8,

	-- Obstacles par zone : Mesh = forme provisoire ; Jumpable = franchissable par un saut ; Breakable = detruit par Breaks.
	-- Iles de progression (Islands.Order) : Savane, Jungle, Montagnes glacees (Glacier), Terrains polaires (Polar), Antique
	-- (deux zones de piste : Olympus, GreatWall). Chaque ile apres la Savane s'ouvre par la victoire sur le boss final de l'ile
	-- precedente (Access, LionBoss.applyVictory). Zones = zones de course actives (deduites d'Islands, dans l'ordre).
	-- Desert, PurpleCanyon et Snow sont EN SOMMEIL : hors de Zones (plus de course), leurs reglages restent (decor, archives).
	Islands = Islands.Order,
	Zones = Islands.allZones(),
	DormantZones = Islands.Dormant,
	-- Reglages propres a une ile (espacement des rangees, blocages). Vide = valeurs de base. Un seul generateur.
	IslandOverrides = {
		Savanna = {},
		Jungle = {},
		Glacier = {},
		Polar = {},
		Olympus = {},
		GreatWall = {},
		Desert = {},
		PurpleCanyon = {},
		Snow = {},
	},
	-- Sol de chaque zone (palette de la direction artistique). Glacier = granit bleu-gris et glace ; Polar = blanc bleute
	-- (reprend le biome Neige) ; Olympus = marbre creme ; GreatWall = pierre grise et herbe jade. Desert = ocre/brique ;
	-- Canyon violet = lavande/amethyste (distinct de Theme.Palette.GuidePurple, reserve aux bulles du guide).
	ZoneColors = {
		Savanna = { 200, 194, 136 }, -- beige-olive clair (reference : plaine craquelee pastel)
		Jungle = { 96, 136, 82 }, -- vert mousse pastel
		Glacier = { 168, 188, 204 },
		Polar = { 196, 220, 244 }, -- banquise bleutee, distincte du blanc de l'ancienne Neige
		Olympus = { 222, 210, 178 },
		GreatWall = { 150, 146, 128 },
		Desert = { 196, 120, 70 },
		PurpleCanyon = { 176, 150, 214 },
		Snow = { 226, 236, 246 },
	},
	-- Materiau du sol de chaque zone (noms d'Enum.Material ; le serveur se rabat sur Grass si le nom est inconnu).
	ZoneMaterials = {
		Savanna = "SmoothPlastic", -- aplat pastel : fissures et taches d'herbe posees en pieces plates (decor client)
		Jungle = "SmoothPlastic",
		Glacier = "Glacier",
		Polar = "Snow",
		Olympus = "Limestone",
		GreatWall = "Cobblestone",
		Desert = "Sand",
		PurpleCanyon = "Slate",
		Snow = "Snow",
	},
	-- Noms affiches des zones de course ET des iles de progression (Antique = ile a deux zones).
	ZoneNames = {
		Savanna = "Savane",
		Jungle = "Jungle",
		Glacier = "Montagnes glacées",
		Polar = "Terrains polaires",
		Antique = "Antique",
		Olympus = "Antique : Olympe",
		GreatWall = "Antique : Grande Muraille",
		Desert = "Canyon désertique",
		PurpleCanyon = "Canyon violet",
		Snow = "Montagnes enneigées",
	},
	Obstacles = {
		-- Refonte B (R8) : obstacles NATURELS de savane (plus de cloture) : rocher bas (se saute), termitiere en gradins et
		-- acacia (grands, se cassent avec une monture Breaks). Repartition : blocs TrackChunks (decales, en amas).
		Savanna = {
			Boulder = {
				W = 6,
				D = 3,
				H = 2.5,
				Jumpable = true,
				Breakable = false,
				Mesh = "Sphere",
				Color = { 150, 120, 95 },
			},
			-- termitiere rouge en gradins voxel (Voxel = base + deux etages decales, affichage seul : collision = W x D x H)
			Rock = {
				W = 6,
				D = 5,
				H = 12,
				Jumpable = false,
				Breakable = true,
				Mesh = "Brick",
				Voxel = true,
				Color = { 186, 98, 64 },
			},
			-- acacia : tronc + couronne plate (Tree = affichage seul ; collision = W x D x H)
			Tree = {
				W = 5,
				D = 5,
				H = 10,
				Jumpable = false,
				Breakable = true,
				Mesh = "Brick",
				Tree = true,
				Color = { 110, 78, 50 },
				Canopy = { 96, 140, 60 },
			},
		},
		Jungle = {
			Log = {
				W = 6,
				D = 3,
				H = 2.5,
				Jumpable = true,
				Breakable = false,
				Mesh = "CylinderX",
				Color = { 95, 65, 40 },
			},
			Thicket = {
				W = 6,
				D = 4,
				H = 11,
				Jumpable = false,
				Breakable = true,
				Mesh = "Brick",
				Color = { 40, 85, 40 },
			},
		},
		-- Montagnes glacees : eboulis bas (saute), seracs de glace (casse).
		Glacier = {
			Scree = {
				W = 6,
				D = 3,
				H = 2.5,
				Jumpable = true,
				Breakable = false,
				Mesh = "Brick",
				Color = { 128, 138, 150 },
			},
			Serac = {
				W = 6,
				D = 5,
				H = 12,
				Jumpable = false,
				Breakable = true,
				Mesh = "Brick",
				Color = { 150, 200, 232 },
			},
		},
		-- Terrains polaires : banc de neige (saute), bloc de banquise (casse). Biome visuel de l'ancienne Neige.
		Polar = {
			SnowBank = {
				W = 6,
				D = 3,
				H = 2.5,
				Jumpable = true,
				Breakable = false,
				Mesh = "Sphere",
				Color = { 245, 250, 255 },
			},
			IceFloe = {
				W = 6,
				D = 5,
				H = 12,
				Jumpable = false,
				Breakable = true,
				Mesh = "Brick",
				Color = { 176, 214, 240 },
			},
		},
		-- Olympe : colonne tombee (saute), statue de marbre (casse).
		Olympus = {
			FallenColumn = {
				W = 6,
				D = 3,
				H = 2.5,
				Jumpable = true,
				Breakable = false,
				Mesh = "CylinderX",
				Color = { 236, 228, 210 },
			},
			Statue = {
				W = 6,
				D = 5,
				H = 12,
				Jumpable = false,
				Breakable = true,
				Mesh = "Brick",
				Color = { 214, 200, 170 },
			},
		},
		-- Grande Muraille : marche de pierre (saute), tour de garde laquee (casse).
		GreatWall = {
			StoneStep = {
				W = 6,
				D = 3,
				H = 2.5,
				Jumpable = true,
				Breakable = false,
				Mesh = "Brick",
				Color = { 140, 136, 122 },
			},
			Watchtower = {
				W = 6,
				D = 5,
				H = 12,
				Jumpable = false,
				Breakable = true,
				Mesh = "Brick",
				Color = { 178, 62, 48 },
			},
		},
		-- EN SOMMEIL (plus en course, donnees conservees). Canyon rouge : bloc de roche bas (saute), mesa de brique (casse).
		Desert = {
			LowRock = {
				W = 6,
				D = 3,
				H = 2.5,
				Jumpable = true,
				Breakable = false,
				Mesh = "Brick",
				Color = { 214, 150, 90 },
			},
			Mesa = {
				W = 6,
				D = 5,
				H = 12,
				Jumpable = false,
				Breakable = true,
				Mesh = "Brick",
				Voxel = true,
				Color = { 176, 71, 44 },
			},
		},
		-- Canyon violet : cristal bas (saute), pilier d'amethyste (casse). Aucun obstacle en GuidePurple (128, 70, 176).
		PurpleCanyon = {
			CrystalLow = {
				W = 6,
				D = 3,
				H = 2.5,
				Jumpable = true,
				Breakable = false,
				Mesh = "Brick",
				Color = { 200, 175, 235 },
			},
			Pillar = {
				W = 6,
				D = 5,
				H = 12,
				Jumpable = false,
				Breakable = true,
				Mesh = "Sphere",
				Color = { 150, 125, 200 },
			},
		},
		-- Neige : congere basse (saute), bloc de glace (casse).
		Snow = {
			Drift = {
				W = 6,
				D = 3,
				H = 2.5,
				Jumpable = true,
				Breakable = false,
				Mesh = "Sphere",
				Color = { 245, 250, 255 },
			},
			IceBlock = {
				W = 6,
				D = 5,
				H = 12,
				Jumpable = false,
				Breakable = true,
				Mesh = "Brick",
				Color = { 150, 195, 230 },
			},
		},
	},

	-- Saut-lasso en pleine course (Flight), retour Studio v87 : le saut (Espace, glisser vers le haut, R2/A, ou le bouton
	-- lasso en selle) est TOUJOURS possible, sans cible. En l'air, le bouton lasso (E, clic, toucher, X) PLONGE vers l'animal
	-- le plus proche devant/en dessous (DiveRange) : corde (RopeTime) puis traction douce (PullMinTime..PullMaxTime), total
	-- ~0,28-0,4 s. Zone d'accroche (CatchRadius, cercle au sol sous le cavalier) : au-dessus d'un animal, le cavalier freine
	-- (Brake) et se pose dessus a la fin de l'arc. Sans animal a l'atterrissage : DEFAITE (regle A, cause a), sauf dans le
	-- tutoriel et pendant une protection (depart, revive) ou il retombe en selle ; les obstacles restent mortels en vol.
	-- Retours v103 « saut trop court » : duree de l'arc x1,4 (AirBase 0,6 -> 0,84 ; AirPerSpeed 0,012 -> 0,0168 ; AirMax 1,6
	-- -> 2,24), soit +36 a +38 % de portee (buffle : 17,6 -> 24 studs au depart, 113 -> 156 au plafond). Hauteur (Peak),
	-- zone d'accroche, plongeon, planchers 75/80 % et freinage inchanges. (Saut le plus long sans avantage : ~238 studs, sous
	-- les ~253 studs visibles devant (portrait) : remplace par l'equilibrage v112 ci-dessous.) Verifie par tests/retours3course.luau.
	-- EQUILIBRAGE v112 (T6 « sauts parfois trop longs, parfois trop courts ; pas trop gentil ») :
	--  * duree NOMINALE proportionnelle a la vitesse (AirBase + AirPerSpeed x v), plafonnee a AirNominalMax 1,7 s (avant
	--    2,24 s : 235 studs a 130 studs/s, plusieurs animaux survoles d'office) ;
	--  * SAUT ADAPTATIF (Flight.aim) : si un animal est devant dans l'axe atteignable, la duree s'ajuste pour se poser dessus,
	--    bornee a [AdaptMin, AdaptMax] x nominale, a AirHopMin (0,45 s) et a AirMax (2 s) ; sinon duree nominale. Viser lateralement reste au joueur ;
	--  * tolerances resserrees : BrakeMaxTime 0,9 -> 0,6 s, DiveRange 16 -> 14 (le saut adaptatif rend
	--    l'aide au plongeon et le « vol plane » au-dessus d'un animal moins necessaires).
	Flight = {
		AirBase = 0.84,
		AirPerSpeed = 0.0168,
		AirNominalMax = 1.7,
		AirMax = 2.0,
		AdaptMin = 0.4, -- l'arc peut se raccourcir jusqu'a 40 % de la duree nominale (petit bond vers l'animal le plus
		-- proche : a haute vitesse, le saut nominal survolait d'office 1 a 2 animaux dans l'axe)...
		AirHopMin = 0.45, -- ... mais jamais sous 0,45 s (bond lisible ; hauteur Peak inchangee : obstacles bas franchis)
		AdaptMax = 1.2, -- ... ou s'allonger jusqu'a 120 % (et jamais au-dela d'AirMax)
		AimSteerShare = 0.6, -- part du pilotage lateral (AirSteer) comptee pour juger un animal « atteignable »
		PeakBase = 4,
		PeakPerSpeed = 0.1,
		PeakMax = 11,
		AirSteer = 14, -- vitesse laterale en l'air (studs/s), a l'echelle des couloirs de 8 studs
		AirSteerAccel = 70, -- R6 : la vitesse laterale d'avant-saut evolue progressivement vers la commande (pas de cassure)
		AirDrag = 0.75, -- R6 : en l'air, vitesse horizontale x0,75 par seconde (freinage progressif, jamais de poussee ;
		-- reference J : ~0,7 x la vitesse au sol en vol ; les animaux sauvages courent devant : 0,55 ne les rattrapait plus)
		AirFloor = 0.8, -- R2 v95 : la decroissance s'arrete a 80 % de la vitesse d'avant-saut (on continue d'avancer)
		AirMinFrac = 0.75, -- R2 v95 : plancher ABSOLU en l'air (freinage compris) : jamais sous 75 % (pas d'arret exploitable)
		MountStopDecel = 120, -- R6 : la monture quittee freine jusqu'a l'arret (studs/s par s : ~0,3 s depuis 38)
		Grace = 0.2, -- delai de grace apres la fin de l'arc : le plongeon reste possible (le cavalier glisse) avant l'atterrissage
		HoldDecay = 2, -- le maintien redescend 2x plus vite qu'il ne monte quand on relache ou que la cible sort de la zone
		LassoDelay = 0.12, -- pas de plongeon ni de freinage avant ce delai apres le saut
		LandingGuard = 0.05, -- ... ni dans les derniers instants
		HoldScale = 0.05, -- maintien requis = TameTime * HoldScale (v87 : quasi immediat, 0,08 a 0,15 s)
		HoldMin = 0.08,
		HoldMax = 0.15,
		RopeTime = 0.1, -- deploiement de la corde
		PullSpeed = 70,
		PullMinTime = 0.18,
		PullMaxTime = 0.3,
		PullArc = 2.5,
		Cooldown = 0.5, -- entre un atterrissage et le saut suivant
		CatchRadius = 9, -- zone d'accroche au sol sous le cavalier (v87 : 9 au lieu de ~21,7)
		RangeMin = 3.6, -- la zone d'accroche ne descend jamais sous cette valeur (Difficulty ; 4 avant l'equilibrage v112)
		RangeShrinkPerStud = 0.00225, -- 9 -> 4,5 studs a 2 000 m (Difficulty.CatchRadiusAt2000)
		-- equilibrage v112 (« 300 000 m ne doit pas etre facile ») : au-dela de LateShrinkFrom m, la zone continue de retrecir,
		-- plus lentement (4,5 -> 3,6 studs entre 2 000 et 8 000 m, la ou la vitesse devient exponentielle)
		LateShrinkFrom = 2000,
		LateShrinkPerStud = 0.00015,
		DiveRange = 14, -- portee du plongeon : animal le plus proche a moins de 14 studs (16 avant l'equilibrage v112)...
		DiveBehind = 4, -- ... devant ou en dessous (au plus 4 studs derriere le cavalier)
		BrakeFactor = 0.85, -- au-dessus d'un animal : vitesse horizontale x0,85 toutes les BrakeTau secondes...
		BrakeTau = 0.2,
		BrakeFloor = 0.75, -- ... jusqu'a 75 % de la vitesse du saut (R2 v95 : ralentir un peu ; avant 6 % = arret exploitable)...
		BrakeMaxTime = 0.6, -- ... pendant au plus 0,6 s cumulees par saut (equilibrage v112 : 0,9 -> 0,6)
		RunawayTime = 1.6, -- l'ancienne monture continue sa course puis disparait
	},

	-- Mises en pause (cahier de progression, section 7). Le zoo a ete REACTIVE par l'utilisateur le 2026-12-05 : zoo evolutif
	-- (habitats, visiteurs, satisfaction, construction, calendrier) et zoo-bateau. Passer a true remet le zoo en pause.
	Pause = { Zoo = false },
	-- Tutoriel de premiere connexion (Guide, TutorialCourse, Services/Tutorial) : false = desactive (tests, mode demo).
	Tutorial = { Enabled = true },
	-- Mode test : tout le contenu est ouvert au chargement de la sauvegarde (TestUnlock). Mettre false pour revenir a la progression normale.
	TestUnlockAll = false,

	Capacity = {}, -- coffre trouve grace a une capacite ChestChance

	-- Variantes (skins) : chaque espece a plusieurs variantes de rarete differente. Le poids d'apparition d'une variante
	-- = RarityBase x (1 + RarityGain x progression) ; progression = distance de la course (+ ProgressCarry x meilleur
	-- record) / RampDistance, bornee a 1 : plus on avance et on joue, plus les variantes rares apparaissent.
	-- Une variante deja debloquee est proposee plus souvent (OwnedBoost). Recompense = Reward x RewardMult.
	Variants = {
		Rarities = { "Common", "Uncommon", "Rare", "Epic", "Legendary" },
		RarityNames = {
			Common = "Commune",
			Uncommon = "Peu commune",
			Rare = "Rare",
			Epic = "Épique",
			Legendary = "Légendaire",
		},
		RarityColors = {
			Common = { 200, 200, 200 },
			Uncommon = { 90, 200, 90 },
			Rare = { 70, 140, 235 },
			Epic = { 170, 90, 230 },
			Legendary = { 255, 190, 40 },
		},
		RarityBase = { Common = 100, Uncommon = 40, Rare = 15, Epic = 5, Legendary = 1 },
		-- V2 (economie section 11) : gains de rarete adoucis (une longue course rend la Mythique ~2,3 fois plus probable,
		-- pas 9 fois) ; recompense de capture x1 / 1,5 / 2 / 4 / 10.
		RarityGain = { Common = 0, Uncommon = 0.5, Rare = 1, Epic = 1.5, Legendary = 2 },
		RewardMult = { Common = 1, Uncommon = 1.5, Rare = 2, Epic = 4, Legendary = 10 },
		RampDistance = 6000,
		ProgressCarry = 0.25,
		OwnedBoost = 1, -- V2 : plus de sur-proposition d'une variante deja possedee (elle ralentissait la collection)
		BossUnlockRatio = 0.7, -- 7 variantes sur 9 (regle : 7 variétés d'une même espèce) : la mission boss devient disponible
		-- Retour v95 (R9) : variantes rares au debut, plus frequentes loin et avec le niveau. Facteur des variantes non
		-- communes = StartScale + (1 - StartScale) x progression^StartCurve (Variants.earlyScale) : ~85 % de variantes de base
		-- au depart d'un nouveau joueur (42 % avant), ~30 % a progression pleine (inchange). LevelCarry : progression en plus
		-- par niveau d'exploration de l'ile courante. Paliers d'introduction (Variants.gateFor, equilibrage v112 T2) : jusqu'a
		-- la fin du niveau IntroUntilLevel de la Savane, base + premiere variante Insolite (IntroVariantDelay m apres
		-- l'apparition de l'espece dans la course) ; puis base + Insolites ; Rares et mieux seulement apres une ile terminee.
		-- (Avant v112 : FullUnlockSpecies = 8 especes possedees ouvraient toutes les variantes avant la fin de l'ile.)
		StartScale = 0.12,
		StartCurve = 1.5,
		LevelCarry = 0.03,
		IntroUntilLevel = 3,
		IntroVariantDelay = 600,
	},

	-- Boss Lion ancestral : seule la distance de la mission boss est lue (le combat est decrit par LionBoss / BossDefs).
	Boss = {
		-- refonte B (R22) : jamais avant 1 500 m (LionBoss.startDistance : mission boss OU niveau d'exploration >= 5)
		MissionDistance = 1500,
	},

	-- Decouverte d'espece (premiere capture d'une espece, pas une nouvelle variante) : ralenti visuel court cote client
	-- (zoom sur l'animal, bandes noires) ; la course n'est PAS arretee cote serveur. Valeurs DEFAUT, a regler au playtest.
	-- Le client compte les decouvertes de sa session : la premiere a le ralenti long (FirstSeconds), les suivantes le court.
	Discovery = {
		FirstSeconds = 1.6, -- DEFAUT : duree du ralenti de la premiere decouverte de la session
		NextSeconds = 0.6, -- DEFAUT : duree du ralenti des decouvertes suivantes
		ZoomFov = 42, -- DEFAUT : champ de vision pendant le zoom sur l'animal (70 en course normale)
	},

	-- Sons : identifiants d'assets Roblox (nombre ou texte). Vides = silence ; a remplir apres televersement et moderation.
	Sounds = {
		Photo = "",
		Start = "",
		Leap = "",
		Cannon = "",
		Lasso = "",
		Target = "",
		Capture = "",
		Crash = "",
		Mission = "",
		BossCharge = "",
		BossDefeated = "",
	},

	-- Serveur : une piste privee par joueur, decalee en X.
	TrackSpacingX = 400,
	MaxStep = 0.1,
	RunStartCooldown = 1,
	HudInterval = 0.1,

	Save = {
		StoreName = "WildRush_PlayerData_V2",
		LegacyStoreName = "WildRush_PlayerData_V1",
		ZooStoreName = "WildRush_Zoo_V1", -- zoo evolutif : cle separee (volume, versionnage et fusion propres)
		ZooTickInterval = 20, -- secondes entre deux avances des visiteurs
		Attempts = 5,
		BaseDelay = 1,
		MaxDelay = 16,
		AutosaveInterval = 60,
		CloseTimeout = 25,
	},
}

return GameConfig
