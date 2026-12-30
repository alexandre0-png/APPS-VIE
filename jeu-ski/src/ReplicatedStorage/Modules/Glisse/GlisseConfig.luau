--!strict
-- GlisseConfig : TOUS les réglages de la glisse (physique, disciplines, neiges, caméra, commandes, assistance, chute, chrono).
-- Aucune valeur de réglage ne doit être écrite en dur dans la logique : la logique lit cette table.
-- Unités : studs, secondes, radians. Repère Roblox : Y vers le haut, lacet 0 = direction -Z.
-- Module pur (aucune API Roblox) : chargeable tel quel par Lune pour les tests.

local GlisseConfig = {}

-- Monde ----------------------------------------------------------------------------------------
GlisseConfig.world = {
	gravity = 120, -- gravité de glisse (studs/s²), plus douce que workspace.Gravity pour des sauts lisibles
	maxSpeed = 125, -- plafond absolu de vitesse (studs/s), toutes disciplines
	maxFrameDt = 0.1, -- au-delà, le temps est tronqué (gel de l'image, lag) pour éviter les sauts de position
	maxSubstep = 1 / 120, -- pas d'intégration maximal ; dt est découpé en sous-pas égaux
	airDrag = 0.0012, -- traînée aérodynamique en l'air (k·v²)
	minGroundNormalY = 0.4, -- normale plus inclinée que ça (> ~66°) = mur, pas sol
	snapDistance = 1.2, -- hauteur max au-dessus du sol pour rester « au sol » (suivi des bosses)
	liftOffSpeed = 6, -- vitesse le long de la normale au-delà de laquelle on décolle (saut, tremplin)
	liftLookahead = 0.12, -- horizon (s) du test de décollage : trajectoire balistique comparée au sol devant
	lateJumpTime = 0.2, -- s après un envol naturel (anticipé de liftLookahead) pendant lesquelles un saut chargé peut encore partir
	liftClearance = 0.35, -- décollage si la trajectoire balistique passe à plus de cette hauteur au-dessus du sol
	probeUp = 3, -- départ du rayon de sol au-dessus des pieds
	probeDown = 8, -- portée du rayon de sol sous les pieds
	liftRiseSlope = 1.0, -- relief montant max accepté devant (pente 45°) pour annuler un décollage anticipé
	minAirTime = 0.1, -- s : après un décollage, pas de réception sans enfoncement (évite décollage/réception en rafale)
	minAirPenetration = 0.5, -- studs : enfoncement qui force la réception malgré minAirTime
	landMisalignMinSpeed = 15, -- sous cette vitesse tangentielle, réception de travers tolérée (rebond lent)
	restSpeed = 0.4, -- sous cette vitesse sur sol quasi plat, le skieur s'arrête net (pas de micro-dérive)
	turnSpeedFloor = 6, -- vitesse plancher dans le calcul du rayon de virage (évite la division par ~0)
}

-- Disciplines -----------------------------------------------------------------------------------
-- Les deux disciplines partagent le moteur ; les sensations viennent de ces paramètres.
-- Ski : carving propre (rendement élevé), pivots rapides, poussée bâtons, chasse-neige à basse vitesse, vitesse de pointe.
-- Snowboard : transitions de carre lentes (moment de flottement), dérapage latéral facile, asymétrie frontside/backside,
-- meilleure portance en poudreuse, ollie plus fort, rotations aériennes plus rapides, réception en switch.
GlisseConfig.disciplines = {
	ski = {
		id = "ski",
		stance = 0, -- rotation du corps par rapport à la trajectoire (rad) : face à la pente
		frictionMult = 1.0,
		dragK = 0.0062, -- traînée au sol (k·v²)
		tuckDrag = 0.34, -- multiplicateur de traînée en position de recherche de vitesse (levier de vitesse de l'expert)
		tuckTurnMult = 0.6, -- virages moins forts en recherche de vitesse
		pushAccel = 26, -- poussée des bâtons / pas de patineur (studs/s²)
		pushMaxSpeed = 24, -- au-delà, la poussée ne sert plus
		walkSpeed = 8, -- marche / pas de canard (anti-blocage sur le plat et en montée), touche avant
		walkAccel = 20,
		walkMaxSlope = 16, -- pente max franchissable en marchant (degrés)
		maxYawRate = 2.6, -- pivot maximal à basse vitesse (rad/s) ; 150°/s : vif sans tête-à-queue sur une touche tenue
		maxLatAccel = 125, -- accélération latérale max en virage (définit le rayon mini à haute vitesse)
		carveLatAccelBonus = 1.3, -- multiplicateur d'accélération latérale quand la carre est bien engagée
		edgeRate = 7.0, -- vitesse de prise de carre (unités/s), presque immédiate
		edgeSwitchPenalty = 0.0, -- pas de temps mort entre deux carres
		gripFlat = 5.0, -- adhérence latérale skis à plat (deux carres)
		gripEdge = 14.0, -- adhérence latérale carre engagée
		flatEff = 0.55, -- rendement de conversion vitesse latérale -> longitudinale à plat
		carveEff = 0.97, -- rendement en carving (vitesse conservée dans le virage)
		carveThreshold = 0.45, -- carre au-delà de laquelle on considère le virage « coupé »
		carveMinSpeed = 22,
		skidEff = 0.05, -- rendement en dérapage (freinage)
		skidMinSpeed = 18, -- sous cette vitesse, le frein = chasse-neige
		skidMaxAngle = math.rad(78), -- angle de dérapage (dérapage-arrêt)
		skidDecel = 66, -- décélération latérale en dérapage (studs/s²) ; 0,55 g de glisse : s'arrête jusqu'à ~30° de pente
		skidRate = 6.0, -- vitesse de mise en dérapage (rad/s)
		skidReturnRate = 5.0,
		skidAlignRate = 3.0, -- réalignement de la trajectoire voulue sur la vitesse pendant un dérapage
		plowDecel = 22, -- chasse-neige (studs/s²)
		plowTurnMult = 0.7,
		skidLongDecel = 32, -- studs/s² : freinage de la vitesse restée dans l'axe pendant un dérapage (× frein)
		skidFullAt = 0.85, -- part de dérapage à partir de laquelle les carres ont entièrement décroché
		skidSteerCut = 0.8, -- part du virage retirée en dérapage-frein à fond
		brakeHoldSpeed = 18, -- sous cette vitesse, frein franc = arrêt tenu (carres en travers), voir GlissePhysics
		brakeHoldDecel = 70, -- studs/s² : tient jusqu'à ~33° sur neige damée (120 × sin 33° ≈ 65 + frottement)
		toeTurnMult = 1.0,
		heelTurnMult = 1.0,
		sinkMult = 1.0, -- sensibilité à l'enfoncement en neige molle
		jumpMin = 14, -- impulsion d'ollie mini (studs/s le long de la normale)
		jumpMax = 30,
		jumpChargeTime = 0.45,
		flatTurn = 0.85, -- part du pivot disponible skis à plat (le ski tourne même sans carre franche)
		airYawRate = 1.6, -- lacet aérien au stick sans figure (rad/s) : contrôle limité
		airAlignRate = 0.8, -- réalignement passif sur la trajectoire en l'air (rad/s)
		airSpinRate = 7.2, -- lacet aérien des figures (entrée « spin ») : 360° en ~0,85 s (tremplin moyen ~0,9 s de vol)
		airFlipRate = 8.5, -- salto (entrée « flip ») : un tour en ~0,85 s (vol d'un tremplin standard ~1 s)
		airFlipAccel = 45, -- mise en rotation / amortissement du salto (rad/s²)
		maxLandFlip = math.rad(40), -- angle de salto résiduel max à la réception
		airControlAccel = 5, -- contrôle latéral aérien (studs/s²), volontairement faible
		allowSwitchLanding = false,
		maxLandYaw = math.rad(55), -- désalignement max à la réception
		maxLandImpact = 72, -- vitesse d'impact normale max (studs/s) avant chute
		absorbImpact = 18, -- impact absorbé sans perte de stabilité (bosses, compressions)
		landSpeedLoss = 0.25, -- perte de vitesse max à la réception (fraction)
		crashCollideSpeed = 38, -- vitesse d'impact contre un obstacle provoquant la chute
		restitution = 0.15, -- rebond contre un obstacle
		stabilityRecover = 0.7, -- récupération de stabilité par seconde
	},
	snowboard = {
		id = "snowboard",
		stance = math.rad(90), -- de profil
		frictionMult = 1.08, -- semelle plus large : un peu plus de frottement sur neige dure
		dragK = 0.0068,
		tuckDrag = 0.55,
		tuckTurnMult = 0.75,
		pushAccel = 12, -- pas de bâtons : poussée faible (pied libre)
		pushMaxSpeed = 14,
		walkSpeed = 6, -- planche : pied libre, plus lent
		walkAccel = 14,
		walkMaxSlope = 12,
		maxYawRate = 2.2,
		maxLatAccel = 115,
		carveLatAccelBonus = 1.2,
		edgeRate = 3.2, -- transition de carre lente : flottement à plat entre deux virages
		edgeSwitchPenalty = 0.35, -- adhérence réduite pendant le passage d'une carre à l'autre
		gripFlat = 1.6, -- planche à plat : glisse latérale facile
		gripEdge = 11.0,
		flatEff = 0.35,
		carveEff = 0.92,
		carveThreshold = 0.55,
		carveMinSpeed = 20,
		skidEff = 0.03,
		skidMinSpeed = 0, -- dérapage latéral à toute vitesse
		skidMaxAngle = math.rad(86),
		skidDecel = 80, -- le dérapage latéral freine plus fort qu'au ski
		skidRate = 4.5,
		skidReturnRate = 3.5,
		skidAlignRate = 2.4,
		plowDecel = 0, -- pas de chasse-neige
		plowTurnMult = 1.0,
		skidLongDecel = 90, -- studs/s² : freinage de la vitesse restée dans l'axe pendant un dérapage (× frein)
		skidFullAt = 0.85, -- part de dérapage à partir de laquelle les carres ont entièrement décroché
		skidSteerCut = 0.8, -- part du virage retirée en dérapage-frein à fond
		brakeHoldSpeed = 14, -- arrêt tenu (voir ski)
		brakeHoldDecel = 70,
		toeTurnMult = 1.12, -- virage frontside plus franc
		heelTurnMult = 0.9, -- backside plus large
		sinkMult = 0.55, -- portance en poudreuse
		jumpMin = 16,
		jumpMax = 36,
		jumpChargeTime = 0.5,
		flatTurn = 0.45, -- planche à plat : le virage attend la prise de carre (sensation de transition)
		airYawRate = 2.2,
		airAlignRate = 0.6,
		airSpinRate = 8.4, -- 360° en ~0,75 s
		airFlipRate = 9.0,
		airFlipAccel = 48,
		maxLandFlip = math.rad(45),
		airControlAccel = 4,
		allowSwitchLanding = true, -- planche symétrique : réception en switch possible
		maxLandYaw = math.rad(60),
		maxLandImpact = 68,
		absorbImpact = 16,
		landSpeedLoss = 0.2,
		crashCollideSpeed = 34,
		restitution = 0.12,
		stabilityRecover = 0.6,
		stanceSide = 1, -- 1 = regular (pied gauche devant, frontside = virage à droite), -1 = goofy
	},
}

-- Types de neige ---------------------------------------------------------------------------------
-- friction : coefficient de frottement de glisse. grip : multiplicateur d'adhérence latérale.
-- carveEff : multiplicateur du rendement de carving. turn : multiplicateur de pivot / accélération latérale.
-- sink : décélération d'enfoncement (studs/s²) à basse vitesse ; planeSpeed : vitesse à laquelle on « flotte ».
-- jump : multiplicateur d'impulsion. landSoftness : multiplicateur de l'impact toléré à la réception.
-- stabilityLoss : perte de stabilité par seconde à 60 studs/s avec carre engagée. bump : amplitude de bosses procédurales.
-- brakeGrip : efficacité du freinage. spray : quantité de projection de neige (effets visuels).
GlisseConfig.snowTypes = {
	damee = {
		friction = 0.045,
		grip = 1.0,
		carveEff = 1.0,
		turn = 1.0,
		sink = 0,
		planeSpeed = 1,
		jump = 1.0,
		landSoftness = 1.0,
		stabilityLoss = 0.0,
		bump = 0,
		brakeGrip = 1.0,
		spray = 0.5,
	},
	poudreuse = {
		friction = 0.06,
		grip = 0.75,
		carveEff = 0.85,
		turn = 0.85,
		sink = 16,
		planeSpeed = 40,
		jump = 0.85,
		landSoftness = 1.35,
		stabilityLoss = 0.05,
		bump = 0,
		brakeGrip = 1.2,
		spray = 1.0,
	},
	glacee = {
		friction = 0.022,
		grip = 0.45,
		carveEff = 0.9,
		turn = 0.8,
		sink = 0,
		planeSpeed = 1,
		jump = 1.0,
		landSoftness = 0.75,
		stabilityLoss = 0.55,
		bump = 0,
		brakeGrip = 0.5,
		spray = 0.15,
	},
	profonde = {
		friction = 0.07,
		grip = 0.6,
		carveEff = 0.75,
		turn = 0.65,
		sink = 22,
		planeSpeed = 55,
		jump = 0.7,
		landSoftness = 1.6,
		stabilityLoss = 0.1,
		bump = 0,
		brakeGrip = 1.4,
		spray = 1.2,
	},
	bosselee = {
		friction = 0.055,
		grip = 0.9,
		carveEff = 0.8,
		turn = 0.9,
		sink = 4,
		planeSpeed = 30,
		jump = 1.05,
		landSoftness = 0.9,
		stabilityLoss = 0.35,
		bump = 1.0,
		brakeGrip = 1.0,
		spray = 0.6,
	},
	fraiche = {
		friction = 0.05,
		grip = 1.05,
		carveEff = 0.97,
		turn = 1.0,
		sink = 5,
		planeSpeed = 30,
		jump = 0.95,
		landSoftness = 1.15,
		stabilityLoss = 0.0,
		bump = 0,
		brakeGrip = 1.1,
		spray = 0.8,
	},
	artificielle = {
		friction = 0.035,
		grip = 1.1,
		carveEff = 1.0,
		turn = 1.0,
		sink = 0,
		planeSpeed = 1,
		jump = 1.0,
		landSoftness = 0.9,
		stabilityLoss = 0.12,
		bump = 0,
		brakeGrip = 0.85,
		spray = 0.3,
	},
}
GlisseConfig.defaultSnow = "damee"

-- Groupe de collision des skieurs (créé par le serveur, même nom que GlissePolicy.RIDER_GROUP, vérifié par test)
GlisseConfig.riderCollisionGroup = "GlisseRider"

-- Correspondance matériau Roblox -> type de neige (un attribut « SnowType » sur la pièce ou une zone l'emporte).
GlisseConfig.materialSnow = {
	Snow = "damee",
	Limestone = "damee", -- neige damée du terrain (Config/Terrain.Shade.groomA) : même glisse que l'ancienne bande Snow
	Glacier = "glacee",
	Ice = "glacee",
	Sand = "profonde", -- non utilisé en décor final ; permet de tester sans attribut
	SmoothPlastic = "artificielle",
	Plastic = "artificielle",
	Salt = "fraiche",
	Pavement = "artificielle",
}

-- Bosses procédurales (neige « bosselée ») : effet sur la stabilité et la vitesse, sans géométrie.
GlisseConfig.bumps = {
	wavelength = 7, -- distance entre deux bosses (studs)
	visualAmplitude = 0.6, -- compression visuelle du corps à 60 studs/s (studs), sans effet physique vertical
	speedDrag = 6, -- décélération supplémentaire à 60 studs/s
	refSpeed = 60,
}

-- Stabilité et chute ------------------------------------------------------------------------------
GlisseConfig.stability = {
	impactLoss = 0.8, -- perte de stabilité d'un impact juste sous la tolérance (proportionnelle au-delà de l'absorption)
	sideLandLoss = 0.6, -- perte à la réception selon le désalignement (fraction de maxLandYaw)
	collideLoss = 0.02, -- perte par studs/s d'impact contre un obstacle (sous le seuil de chute)
	gripPenalty = 0.35, -- à stabilité nulle, l'adhérence perd cette fraction
	refSpeed = 60,
}

GlisseConfig.crash = {
	minTime = 0.45, -- temps mini au sol avant de pouvoir se relever (saut ou n'importe quelle direction)
	autoGetUpTime = 1.4, -- relèvement automatique (zéro friction : jamais plus d'1,4 s au sol une fois arrêté)
	getUpMaxSpeed = 10, -- relèvement auto une fois ralenti
	getUpKeepSpeed = 0.5, -- fraction de la vitesse de glissade conservée au relevé (repartir sans arrêt sec)
	slideDecel = 38, -- glissade après chute
	keepSpeed = 0.55, -- fraction de vitesse conservée au moment de la chute
	graceTime = 1.5, -- après relèvement, seuils de chute doublés (pas de chute en chaîne)
	graceMult = 2.0,
}

-- Assistance (facultative, réglage du menu Ski_Assist : off / light / strong ; « light » par défaut dans Config/UI) --
-- UN JEU DE PARAMÈTRES PAR NIVEAU, lisible tel quel. Un niveau numérique intermédiaire (0..1, compatibilité) est
-- interpolé linéairement entre les deux niveaux qui l'encadrent (GlissePhysics.assistValue, GlisseInput).
-- Règle d'équité (testée par tests/glisse_ressenti.luau) : une aide ne donne JAMAIS de vitesse. Elle tolère plus
-- (chocs, réceptions), stabilise (pivot moins vif, récupération) et plafonne la vitesse ; elle n'ajoute ni poussée ni
-- rendement. Réglages mesurés par le banc de ressenti : docs/RESSENTI_GLISSE.md.
local ASSIST_SPEED_CAP = 70 -- studs/s : plafond ENTIER dès qu'une aide est active (56 % de world.maxSpeed)
local ASSIST_FLIP_ALIGN = 3.0 -- rad/s : rappel du salto vers la position debout au niveau « strong »
GlisseConfig.assist = {
	enabledByDefault = false,
	-- réglage du menu (attribut joueur Ski_Assist) -> niveau 0..1
	levels = { off = 0, light = 0.5, strong = 1 },
	speedCap = ASSIST_SPEED_CAP, -- plafond le plus haut de tous les niveaux aidés (lu par les tests et le grind)
	airFlipAlign = ASSIST_FLIP_ALIGN, -- valeur la plus forte (lue par FreestyleValidator : salto atteignable)
	byLevel = {
		-- Sans aide : valeurs neutres (aucun effet).
		off = {
			stabilityRecoverMult = 1.0, -- × récupération de stabilité
			crashThresholdMult = 1.0, -- × impacts tolérés avant chute
			landYawMult = 1.0, -- × désalignement toléré à la réception
			airAutoAlign = 0, -- rad/s : réalignement aérien automatique sur la trajectoire
			airFlipAlign = 0, -- rad/s : salto relâché ramené debout
			steerRampMult = 1.0, -- × montée du virage au clavier
			turnRateMult = 1.0, -- × pivot maximal (lacet)
			carveHelp = 0, -- rendement de carving ajouté : toujours 0 (ce serait un avantage de vitesse)
		},
		-- Légère (par défaut) : mêmes sensations, un peu plus de marge. Plafond de vitesse entier.
		light = {
			speedCap = ASSIST_SPEED_CAP,
			stabilityRecoverMult = 1.5,
			crashThresholdMult = 1.25,
			landYawMult = 1.2,
			airAutoAlign = 2.0,
			airFlipAlign = 1.5,
			steerRampMult = 0.9,
			turnRateMult = 0.85,
			carveHelp = 0,
		},
		-- Forte (débutant) : pivot nettement moins vif (une touche tenue trop longtemps ne fait plus faire demi-tour),
		-- chocs et réceptions très tolérés, réalignement aérien.
		strong = {
			speedCap = ASSIST_SPEED_CAP,
			stabilityRecoverMult = 2.0,
			crashThresholdMult = 1.5,
			landYawMult = 1.4,
			airAutoAlign = 4.0,
			airFlipAlign = ASSIST_FLIP_ALIGN,
			steerRampMult = 0.8,
			turnRateMult = 0.6,
			carveHelp = 0,
		},
	},
}

-- Commandes ------------------------------------------------------------------------------------------
GlisseConfig.input = {
	keyboardSteerRampUp = 5.0, -- intensité de virage gagnée par seconde au clavier (tapoter 0,1 s = demi-virage)
	keyboardSteerReturn = 7.0, -- retour au centre
	keyboardAxisRamp = 5.0, -- montée de la recherche de vitesse / du frein au clavier
	analogDeadzone = 0.12,
	analogExpo = 1.5, -- courbe de réponse (1 = linéaire)
	touchDeadzone = 0.15,
	touchJoystickRadius = 70, -- pixels
	steerSmoothing = 20, -- lissage final de toutes les sources (1/s) : constante de temps 50 ms
}

-- Caméra ----------------------------------------------------------------------------------------------
GlisseConfig.camera = {
	sensitivityMin = 0.25, -- réglage « Sensibilité caméra » (attribut Ski_CameraSensitivity, mêmes bornes que Config/UI)
	sensitivityMax = 2,
	baseDistance = 12,
	distancePerSpeed = 0.05,
	maxDistance = 19,
	airExtraDistance = 3,
	baseHeight = 4.2,
	pitch = math.rad(14),
	baseFov = 70,
	fovKick = 14, -- FOV ajouté à vitesse max
	rollFactor = 0.45, -- part du roulis du skieur reprise par la caméra
	maxRoll = math.rad(9),
	followRate = 7, -- poursuite de la distance, du roulis et de la hauteur (1/s)
	-- Cap : ressort critique (vitesse et accélération angulaires bornées, aucun à-coup quand la cible saute)
	yawSmoothTime = 0.28, -- s : temps de réponse du cap (plus grand = caméra plus posée, plus de retard en virage)
	yawMaxSpeed = 3.2, -- rad/s : vitesse angulaire max de la caméra (le pivot max du skieur est 2,6)
	-- Anticipation du virage : le regard précède le cap vers la sortie (taux de lacet × temps, borné)
	lookAheadTime = 0.22, -- s
	lookAheadMax = math.rad(12),
	lookAheadRate = 5, -- 1/s : lissage de l'anticipation
	lookAheadMinSpeed = 12, -- studs/s : en dessous, pas d'anticipation (pivot sur place)
	-- Retour doux après un relevé ou une réception : le cap se recale plus lentement pendant settleTime
	settleTime = 0.8, -- s
	settleSlow = 1.5, -- temps de réponse du cap × (1 + settleSlow) au début du retour
	airReturnTime = 0.5, -- s : retour du recul / de la hauteur / du tangage après une réception
	-- Amortissement vertical (bosses, ruptures de pente) : le point visé suit la hauteur du skieur avec un retard borné
	verticalRate = 9, -- 1/s au sol
	verticalTrendRate = 3, -- 1/s : lissage de la vitesse verticale suivie sans retard (pente régulière)
	verticalAirRate = 14, -- 1/s en l'air (le saut reste cadré)
	verticalMaxLag = 2.0, -- studs : écart max entre le point visé et le skieur
	verticalSnap = 30, -- studs : au-delà (téléportation), recalage immédiat
	-- Relief : la caméra est relevée au-dessus du sol (jamais dans le terrain), pas collée au skieur
	groundClearance = 3.0, -- studs au-dessus du relief (visé, lissé)
	hardClearance = 1.2, -- studs : plancher garanti à chaque image
	liftUpRate = 20, -- 1/s : montée
	liftDownRate = 3, -- 1/s : redescente
	maxLift = 30, -- studs
	groundProbeUp = 8, -- studs : départ du rayon vertical au-dessus de la caméra
	groundProbeDown = 60, -- studs : portée du rayon vertical
	-- Obstacles (arbres, bâtiments) : rapprochement immédiat, retour lent ; obstacle fin ignoré
	minDistance = 3, -- studs
	occludeMargin = 0.8, -- studs devant l'obstacle
	occludeReleaseSpeed = 10, -- studs/s : retour à la distance normale
	occludeMinSize = 4, -- studs : en dessous (tronc, piquet), la caméra ne se rapproche pas
	occludeRadius = 0.5, -- studs : rayon du lancer de sphère
	enterBlendTime = 0.45, -- s : fondu depuis la caméra précédente à l'entrée en glisse (0 = coupure)
	enterCutDistance = 60, -- studs : au-delà, pas de fondu d'entrée (téléportation)
	fovRate = 3,
	shakeAmount = 0.12, -- vibrations (neige bosselée, réception)
	landShake = 0.5,
	speedShake = 0.18, -- vibration à pleine vitesse (studs)
	speedShakeFrom = 0.55, -- part de la vitesse max à partir de laquelle la vibration commence
	orbitRecenterDelay = 1.4, -- secondes sans orbite manuelle avant recentrage
	orbitRecenterRate = 2.5,
	orbitPitchMin = math.rad(-10),
	orbitPitchMax = math.rad(55),
	velocityBlendSpeed = 25, -- au-delà, la caméra suit la vitesse plutôt que l'orientation
	-- Options de confort (réduction des mouvements)
	reduced = {
		verticalAirRate = 9, -- champ de bosses : à 14, chaque petit envol secouait plus la caméra qu'en mode normal
		fovKick = 0,
		rollFactor = 0,
		shakeAmount = 0,
		landShake = 0,
		speedShake = 0,
		followRate = 5,
		yawSmoothTime = 0.4, -- cap plus posé
		yawMaxSpeed = 2.2,
		lookAheadTime = 0, -- aucune anticipation (la caméra ne bouge que si le skieur tourne)
		liftUpRate = 14,
		airReturnTime = 0.8,
		liftDownRate = 2,
	},
}

-- Animation procédurale -------------------------------------------------------------------------------
GlisseConfig.pose = {
	crouchBase = 0.25, -- flexion de base (0..1)
	crouchTuck = 0.85,
	crouchCharge = 1.0, -- flexion pendant la charge d'ollie
	crouchImpactGain = 0.02, -- flexion ajoutée par studs/s d'impact
	crouchFlip = 0.95, -- flexion max pendant un salto (position groupée)
	leanMax = math.rad(38), -- inclinaison max dans les virages
	leanRate = 8,
	crouchRate = 10,
	wobbleAmount = math.rad(7), -- oscillation à stabilité faible
	othersMaxDistance = 220, -- au-delà, les autres skieurs ne sont pas animés (performance mobile)
}

-- Conventions de piste (session Montagne, docs/INTERFACES.md « Tracks ») ---------------------------------------------
-- Une seule définition des noms lus par la glisse ; cohérence avec TrackBuilder vérifiée par tests/glisse_pistes.luau.
GlisseConfig.tracks = {
	folder = "Tracks", -- Workspace.Tracks
	gateTag = "TrackGate", -- portes (CollectionService), LookVector = sens de la descente
	spawnTag = "TrackSpawn", -- plateforme de départ
	kindAttr = "Kind", -- attribut des portes : valeurs de gateKinds
	trackIdAttr = "TrackId",
	gateKinds = { start = "start", split = "checkpoint", finish = "finish" }, -- type interne -> valeur Montagne
	-- piste d'essai Glisse (DevTrack) : portes nommées et point de départ
	devGateNames = { start = "ChronoStart", split = "ChronoSplit", finish = "ChronoFinish" },
	devStartName = "GlisseStart",
	-- retour au départ : autorisé seulement sur une piste, à moins de cette hauteur de la neige (studs)
	maxHeightAboveTrack = 15,
	-- attribut SERVEUR (personnage ou joueur) posé pendant un trajet en remontée ; demandé à Montagne (LiftService)
	liftAttr = "OnLift", -- attribut de PERSONNAGE posé par LiftService (seul écrivain)
	raceLockAttr = "RaceLocked", -- attribut de PERSONNAGE posé par Compétitions pendant le compte à rebours (seul écrivain)
}

-- Zones de piste en données (Config/Tracks, champ `zones`) -> type de neige (GlisseZones) ------------------------
-- Règles par type de zone, du seuil d'intensité le plus haut au plus bas ; la première satisfaite l'emporte.
GlisseConfig.trackZones = {
	deepSnow = {
		{ minIntensity = 0.5, snow = "profonde" },
		{ minIntensity = 0, snow = "poudreuse" },
	},
	moguls = { { minIntensity = 0, snow = "bosselee" } },
}
GlisseConfig.trackZoneMargin = 4 -- studs ajoutés aux boîtes englobantes des zones (tolérance de projection)

-- Freestyle : figures, combos, validation serveur (GlisseTricks pur ; FreestyleValidator côté serveur) ---------------
-- Points de figure = valeur interne de score (pas une monnaie). La récompense passe par Progression.reportPlan
-- (activité « freestyle », montants dans Config/Rewards) à partir du score VALIDÉ PAR LE SERVEUR.
GlisseConfig.tricks = {
	minAirTime = 0.35, -- s : en dessous, pas de figure (petit saut)
	bigAirTime = 0.68, -- s : vol qui compte sans rotation (un ollie simple, 0,66 s au plus en pente, n'y suffit pas ; un tremplin bien pris, si)
	spinTolerance = math.rad(40), -- rotation acceptée à ± cette marge d'un multiple de 180°
	spins = { [180] = 100, [360] = 250, [540] = 450, [720] = 700, [900] = 1000, [1080] = 1400 },
	maxSpinDeg = 1080,
	flips = { [1] = 600, [2] = 1500 }, -- salto simple / double (backflip ou frontflip)
	flipTolerance = math.rad(45), -- un tour est compté à ± cette marge de 360°
	maxFlips = 2,
	grabs = { -- nom interne -> points (le nom affiché vient de Locale, clé trick.grab.<nom>)
		mute = 80,
		indy = 80,
		nose = 100,
		tail = 100,
		method = 140,
	},
	grabMinHold = 0.25, -- s de maintien pour compter un grab
	maxGrabsPerSession = 10, -- grabs comptés par session (déclaratifs : non vérifiables par le serveur)
	airPointsPerSecond = 120, -- au-delà de minAirTime
	switchBonus = 0.15, -- fraction ajoutée pour une réception en switch
	sketchyQuality = 0.35, -- qualité de réception sous laquelle la figure vaut moitié
	maxTrickScore = 3000,
	combo = {
		window = 2.5, -- s entre une réception et le décollage suivant pour enchaîner
		multPerTrick = 0.25, -- multiplicateur : 1 + 0,25 par figure après la première
		maxMult = 3,
		maxTricks = 8, -- au-delà, les figures s'additionnent sans augmenter le multiplicateur
	},
	maxRunScore = 20000, -- plafond de score par session freestyle
	runParScore = 6000, -- score donnant factor = 1 pour Progression (0..1, borné)
}

-- Mise en page du HUD de glisse (GlisseHudLayout) : calée sous Ski_TopRightInset et hors de la bande des indices ------
GlisseConfig.hudLayout = {
	margin = 12,
	gap = 6,
	hintBand = { 80, 150 }, -- y occupés par les indices d'Interface (HintView, 88-140 + marge)
	defaultInset = 124, -- bas des boutons Menu / Quitter si l'attribut Ski_TopRightInset est absent
	topRightWidth = 220, -- largeur réservée aux boutons Menu / Quitter
	narrowWidth = 500, -- en dessous : panneau compact, message sous le panneau
	panelWidth = 150,
	panelWidthNarrow = 112,
	buttonHeight = 34, -- souris / manette
	buttonHeightTouch = 44, -- doigt : cible minimale
	discWidth = 80, -- bouton Ski / Snowboard (tactile) sur écran très bas : à gauche des deux boutons d'action
	trickSizeLow = 66, -- écran très bas (téléphone en paysage, barres système déduites)
	toastHeight = 32,
	toastMinWidth = 240,
	toastMaxWidth = 560,
	helpHeight = 34,
	infoWidth = 320,
	infoHeight = 34, -- ligne d'état + barre de stabilité
	jumpSize = 96,
	trickSize = 72,
	scoreWidth = 320,
	scoreHeight = 200,
	scoreMinHeight = 100,
}

-- Chiffres de score flottants (GlisseScoreFx, client) : paliers de couleur et de taille ------------------------------
GlisseConfig.scoreFx = {
	tiers = {
		{ min = 0, rgb = { 255, 255, 255 }, scale = 1.0 },
		{ min = 300, rgb = { 120, 220, 255 }, scale = 1.15 },
		{ min = 700, rgb = { 255, 210, 70 }, scale = 1.3 },
		{ min = 1500, rgb = { 255, 110, 200 }, scale = 1.5 },
	},
	life = 1.4, -- s : durée d'un chiffre flottant
	pop = 0.25, -- s : rebond d'apparition
	overshoot = 0.6, -- amplitude du rebond (≈ +8 % au-delà de la taille finale)
	rise = 70, -- px de montée
	fade = 0.4, -- s : fondu final
	maxPopups = 4, -- chiffres affichés en même temps (mobile)
}

-- Session freestyle côté serveur (zone de snowpark, échantillonnage, plausibilité) ----------------------------------
GlisseConfig.freestyle = {
	zoneTag = "FreestyleZone", -- pièces (CollectionService) délimitant un snowpark ; volume = boîte de la pièce
	sampleRate = 30, -- Hz d'échantillonnage serveur pendant une session
	airHeight = 1.2, -- studs au-dessus du sol (raycast serveur) pour considérer le joueur en l'air
	bodySupportMinNormal = 0.3, -- surface skiable (talus à 72° au plus) : une paroi verticale n'est pas un appui
	bodySupportMinUp = 0.35, -- axe du corps incliné de 70° au plus : appui lu dans l'axe du corps (talus de bord de piste)
	minAirSamples = 5, -- échantillons en l'air minimum pour valider une phase (ajustement parabolique)
	gravityTolerance = 0.2, -- accélération verticale ajustée = -gravité ± 20 % (vol long à gravité réduite refusé)
	fitMaxResidual = 1.5, -- studs : écart max d'un échantillon à la parabole ajustée
	-- vol à la vitesse plafond (world.maxSpeed) : la gravité apparente tombe à G·cos²(pente de la trajectoire) ; la borne basse
	-- suit, pour les tronçons descendants parcourus à au moins capSpeedShare × maxSpeed, dans la limite de capReliefMax
	capSpeedShare = 0.85,
	capReliefMax = 0.5,
	spinRateTolerance = 0.25, -- vitesse de rotation max = (airSpinRate + airYawRate) × 1,25
	maxAirTime = 4, -- s : au-delà, phase rejetée
	idleEndSeconds = 3, -- hors de la zone pendant ce temps -> fin de session
	flipReachMargin = 1.1, -- salto max = atteignable (mise en rotation, vitesse max, assistance) × 1,1 + slack
	flipReachSlack = 0.5, -- rad
	jumpTolerance = 1.25, -- vitesse verticale au décollage <= jumpMax × 1,25 + vitesse horizontale × sin(lèvre + lipSlack) + vySlack
	lipSlack = math.rad(12), -- marge sur la pente de lèvre mesurée (échantillon d'avant le décollage)
	vySlack = 8, -- studs/s
	flipLandTolerance = 1.6, -- salto : angle résiduel toléré à la réception = maxLandFlip × 1,6 (pentes, échantillonnage)
	settleSeconds = 0.5, -- après une téléportation serveur : pas de phase en l'air avant ce délai ET un appui au sol
	maxRunSeconds = 180,
	-- Une descente complète et rapide du park dure 18 s : au seuil général de 20 s, le bon joueur n'était pas payé. Temps de
	-- référence transmis à Économie comme le temps d'or d'une piste (seuil = 0,6 × référence ; le délai entre deux sessions reste).
	refSeconds = 25,
	minRunSeconds = 15, -- durée minimale pour une récompense (= Economy.minRunSecondsFor(refSeconds), vérifié par test)
	minRewardScore = 300,
	grabObserveSlack = 0.15, -- s : retard toléré entre le décollage vu par le joueur et par le serveur
	grabRemoteMaxHold = 3, -- s (borne de l'argument de la remote GlisseTrickGrab)
	horizontalMaxResidual = 3.0, -- studs : en l'air, x/z doivent suivre une droite (déplacement latéral téléporté rejeté)
	maxMissionTricksPerSession = 20, -- événements de mission trick_landed par session (anti-farm)
	contentKey = "snowpark", -- contenu commun pour l'anti-répétition (alterner les zones ne remet pas à zéro)
}

-- Délai serveur entre deux récompenses d'une même activité de glisse (anti-enchaînement de sessions) ---------------
-- délai = Config/Rewards.Activities[activité].cycleMinutes × 60 × fraction.
GlisseConfig.rewardCycleFraction = 0.75

-- Descente libre mesurée par le serveur (DescentValidator / DescentService) -> Progression « descent » -------------
GlisseConfig.descent = {
	sampleRate = 10, -- Hz
	maxHeightAboveTrack = 30, -- studs (sauts tolérés)
	offTrackSeconds = 3, -- hors piste plus longtemps -> fin de descente
	speedTolerance = 1.3, -- progression max par échantillon = maxSpeed × dt × 1,3 + stepSlack
	stepSlack = 4,
	maxRunSeconds = 600,
	minRunSeconds = 20, -- plafond du seuil (= Economy.AntiFarm.minRunSeconds)
	minRunGoldFraction = 0.6, -- seuil par piste = max(minRunFloor, min(20, floor(0,6 × temps d'or))) (règle Économie)
	minRunFloor = 8,
	minFraction = 0.25, -- part minimale de la piste parcourue pour une récompense
	unpaidMinFraction = 0.6, -- part minimale de la piste pour qu'une descente NON payée compte (missions, défi du jour, succès)
	minProgressSpeed = 2, -- studs/s le long de la piste : en dessous, l'intervalle ne compte pas dans la durée
	startWindow = 60, -- studs depuis le départ pour une descente « complète »
	finishZone = 12, -- studs avant la fin de l'axe : aucune descente ne COMMENCE dans cette zone ni sur l'aire d'arrivée
	footFinishZone = 80, -- studs : arrivée dans le village acceptée seulement depuis ce dernier tronçon (zone à 51-66 studs de la fin)
	footFinishSeconds = 1, -- s : âge maximal du dernier point mesuré sur la piste
	minPace = 0.5, -- borne basse du facteur de régularité (temps moyen / temps réel)
}

-- Effets visuels locaux (projections, nuage de poudreuse, traces) --------------------------------------------------
GlisseConfig.effects = {
	sprayRate = 120, -- particules/s à intensité 1
	powder = { poudreuse = 1.0, profonde = 1.4, fraiche = 0.4 }, -- intensité du nuage de poudreuse par neige
	powderRate = 70, -- particules/s du nuage à vitesse de référence
	powderRefSpeed = 50,
	landBurst = 10, -- particules à la réception (+ 0,4 par studs/s d'impact, + landBurstPerSpeed par studs/s de vitesse)
	landBurstPerSpeed = 0.15,
	carvePowder = 0.5, -- nuage de poudre ajouté au carving (fraction du débit de poudreuse), toutes neiges
	landBurstPowderMult = 2.5,
	trailMinSpeed = 6, -- studs/s : traces visibles au-dessus
	trailLifetime = 2.5, -- s
	trailWidth = 0.35,
	trailTransparency = { damee = 0.7, glacee = 0.9, artificielle = 0.8, default = 0.45 }, -- marques plus nettes en neige molle
}

-- Chrono local d'essai ---------------------------------------------------------------------------------
GlisseConfig.chrono = {
	minRunTime = 3, -- un passage d'arrivée plus rapide est ignoré (anti double déclenchement)
}

-- Banc d'essai (piste de test générée seulement si aucune piste n'existe dans Workspace.Tracks) -------
GlisseConfig.devTrack = {
	enabled = true,
	origin = { 0, 400, 0 },
	width = 90,
	segments = {
		-- longueur (studs), pente (degrés), type de neige
		{ 120, 8, "damee" },
		{ 220, 18, "damee" },
		{ 160, 24, "glacee" },
		{ 160, 14, "bosselee" },
		{ 200, 20, "poudreuse" },
		{ 140, 12, "profonde" },
		{ 160, 22, "artificielle" },
		{ 120, 16, "fraiche" },
		{ 100, -6, "damee" }, -- remontée : perte de vitesse
		{ 120, 4, "damee" },
	},
}

-- Réseau (remotes cosmétiques déclarées dans ReplicatedStorage.Remotes.Definitions) ---------------------------
GlisseConfig.net = {
	stateMinInterval = 0.1, -- intervalle mini entre deux envois d'état (le RemoteRouter limite aussi côté serveur)
	-- Retour au départ (destination imposée par le serveur, voir ServerScriptService.Glisse.GlissePolicy)
	restartAllowSeconds = 2.0, -- fenêtre de téléportation AntiExploit : aller-retour réseau + 1 échantillon (0,5 s)
	restartArrivalRadius = 90, -- studs : autour de l'arrivée de sa dernière descente, « Recommencer » renvoie à cette piste
	restartCooldown = 5, -- délai minimal entre deux retours au départ ; jamais de prolongation d'une fenêtre ouverte
	restartArriveRadius = 20, -- studs : à la fin de la fenêtre, le joueur doit être près du départ, sinon recalage
	restartPollInterval = 0.1, -- s : contrôle serveur de l'arrivée pendant la fenêtre
	restartArmTimeout = 10, -- s : demande réservée mais jamais armée (chargement bloqué) -> abandonnée
	restartAckTimeout = 3, -- s : sans réponse (refus : délai, à pied), le client peut redemander
	externalMoveMin = 10, -- studs : écart minimal entre la CFrame écrite et la CFrame lue pour un déplacement serveur
	voidMargin = 200, -- studs au-dessus de FallenPartsDestroyHeight : chute dans le vide (retour au départ de secours)
	voidCooldown = 2, -- s : délai minimal entre deux secours dans le vide (le délai normal ne s'applique pas)
	voidServerMargin = 300, -- idem côté serveur : marge élargie (la position répliquée a du retard sur une chute rapide)
	zoneCheckInterval = 0.25, -- s : contrôle client des zones sans glisse / remontée / match
}

-- Rails et boîtes du snowpark (GlisseGrind) ----------------------------------------------------------------------
-- Pièce taguée `tag` (CollectionService), attribut Kind = "rail" | "box" ; ligne de glisse = dessus, plus grand axe.
GlisseConfig.grind = {
	tag = "GrindRail",
	nearRadius = 60, -- studs : rails pris en compte autour du skieur (client)
	minLength = 6, -- studs
	railHalfWidth = 0.6, -- largeur utile d'un rail (une boîte : sa propre largeur)
	edgeMargin = 0.03, -- pas d'entrée dans les 3 % d'extrémité
	captureRadius = 1.2, -- studs latéraux au-delà de la largeur
	captureBelow = 0.8, -- studs sous la ligne (réception un peu basse)
	captureAbove = 2.5, -- studs au-dessus
	minSpeed = 12, -- studs/s
	maxRiseSpeed = 8, -- studs/s : pas d'entrée en montant franchement (on passe au-dessus)
	entryCos = math.cos(math.rad(35)), -- arrivée alignée à 35° près (dans un sens ou l'autre)
	friction = 6, -- décélération (studs/s²)
	dragK = 0.002,
	driftNoise = 1.6, -- perturbation d'équilibre
	driftRate = 0.9,
	driftGrowth = 0.35, -- l'équilibre se corse avec la durée
	balanceControl = 2.2, -- correction par le virage
	exitJump = 18, -- studs/s vers le haut au saut de sortie
	reentryBlock = 0.4, -- s sans reprise du même rail après une sortie
	exitSidePush = 6, -- studs/s de côté en perdant l'équilibre
	minDuration = 0.3, -- s : en dessous, pas de figure
	maxDuration = 6, -- s comptées au plus
	railPointsPerSecond = 260,
	boxPointsPerSecond = 200,
	-- serveur (FreestyleValidator) : progression minimale le long du rail et vitesse plausible
	serverLateral = 0.5, -- studs au-delà de la largeur utile (réplication)
	serverBelow = 0.4, -- studs sous le dessus (jamais la neige à côté du rail)
	serverAbove = 1.2, -- studs au-dessus du dessus
	entryAboveSnow = 0.3, -- entrée : l'échantillon d'avant doit être en l'air (ou au-dessus de la neige)
	railCooldown = 8, -- s avant de pouvoir être noté de nouveau sur le même rail
	mergeGap = 0.5, -- s : reprise du même rail dans ce délai = suite du même grind (saut de sortie retombé dessus)
	settleTime = 0.2, -- s de mise en place avant le contrôle de vitesse par échantillon
	minSampleSpeedFrac = 0.4, -- vitesse min par échantillon = minSpeed × 0,4
	climbSlack = 4, -- studs/s : en montée, la vitesse ne peut pas dépasser la plus faible mesurée + ceci
	minProgressSpeed = 7, -- studs/s moyens le long du rail
	maxSpeedTolerance = 1.25, -- × world.maxSpeed
}

-- Accessibilité : assistance de virage (réglage Ski_TurnAssist) -------------------------------------------------------
GlisseConfig.turnAssist = {
	maxSteer = 0.75, -- amplitude max de la commande de virage
	smoothingMult = 0.55, -- lissage plus fort (virages progressifs)
}

-- Arrêt neige (dérapage / chasse-neige jusqu'à l'arrêt) : gerbe et son --------------------------------------------------
GlisseConfig.snowStop = {
	minPeak = 22, -- studs/s : vitesse de départ minimale du freinage
	endSpeed = 4, -- studs/s : arrêt constaté
	maxTime = 2.5, -- s : freinage franc (pas un ralentissement interminable)
	burst = 26, -- particules de la gerbe (+ 0,4 par studs/s de vitesse initiale)
}

-- Aspiration (drafting) derrière un autre coureur, en course seulement (GlisseDraft) ----------------------------------
GlisseConfig.draft = {
	raceAttr = "InRace", -- attribut de PERSONNAGE posé par Compétitions pendant une course (seul écrivain)
	maxDragReduction = 0.3, -- traînée réduite d'au plus 30 % (jamais de poussée, plafond de vitesse inchangé)
	range = 14, -- studs derrière le coureur de tête
	minRange = 2.5, -- trop près : pas d'aspiration (contact)
	coneCos = math.cos(math.rad(14)), -- cône d'aspiration autour de la trajectoire du coureur de tête
	minSpeed = 35, -- studs/s des deux coureurs
	rise = 2.5, -- 1/s : montée de l'aspiration
	fall = 5, -- 1/s : retombée
}

-- Menu ouvert pendant la glisse : freinage doux jusqu'à l'arrêt (jamais de chute provoquée) ------------------------------
GlisseConfig.menuBrake = {
	ramp = 0.35, -- niveau de frein gagné par seconde
	max = 0.85, -- niveau de frein maximal (1 = frein à fond)
}

-- Tutoriel (UIController.notifyAction) : gestes reconnus pendant la glisse --------------------------------------------
GlisseConfig.tutorial = {
	turnInput = 0.5, -- |virage| minimal
	turnMinSpeed = 4, -- studs/s
	turnHold = 0.4, -- s au-dessus du seuil : environ 0,5 s de geste avec la montée de la commande (une brève interruption ne remet pas à zéro)
	brakeInput = 0.5,
	brakeMinSpeed = 2,
	brakeHold = 0.4,
	renotify = 1.0, -- s entre deux notifications d'un même geste
}

-- Messages du HUD de glisse (file avec priorité et fondu, GlisseMessages) ---------------------------------------------
GlisseConfig.hudMessages = {
	priorities = { finish = 5, newBest = 5, denied = 4, crash = 4, combo = 3, freestyle = 3, start = 3, trick = 2, switch = 1, info = 1 },
	durations = { finish = 3, newBest = 3.5, denied = 2.5, crash = 2, combo = 2, freestyle = 3.5, start = 1.6, trick = 1.8, switch = 1.4 },
	defaultDuration = 2.2,
	fadeIn = 0.15,
	fadeOut = 0.45,
	maxQueue = 3,
}

-- Audio de glisse (GlisseAudio, SoundGroup « Effects » réglé par le volume des effets du menu) -------------------------
-- roles : rôle de glisse -> clé de Config/Sounds (identifiants et volumes de base `vol` : Config/Sounds, source unique).
-- Une clé absente ou d'id 0 = silence sans erreur. Liste et réglages : docs/SONS_GLISSE.md.
GlisseConfig.audio = {
	soundGroup = "Effects",
	roles = {
		windLow = "vent_leger_loop",
		windHigh = "vent_fort_loop",
		glide = "glisse_loop",
		carve = "carre_loop",
		skid = "derapage_loop",
		takeoff = "decollage",
		land = "reception",
		crash = "chute",
		gateStart = "depart_go",
		gateSplit = "checkpoint",
		gateFinish = "arrivee",
		snowStop = "reception", -- arrêt neige (gerbe)
		comboBanked = "piece", -- combo validé
		comboLost = "ui_erreur", -- combo perdu à la chute
		step1 = "pas_neige_1",
		step2 = "pas_neige_2",
		step3 = "pas_neige_3",
	},
	windMinSpeed = 8, -- studs/s : en dessous, pas de vent
	windRefSpeed = 100, -- studs/s : vent à plein volume
	windCrossover = 0.55, -- part de la vitesse de référence où le vent fort relaie le vent léger
	windAirBoost = 1.2,
	carveMinSpeed = 6,
	smoothing = 8, -- 1/s : lissage des volumes en boucle (fondus)
	stepMinSpeed = 2, -- studs/s : pas dans la neige à pied au-dessus
	stepDistance = 4.5, -- studs entre deux pas
	stepMinInterval = 0.22,
	stepMaxInterval = 0.7,
}

-- Effet léger des AUTRES skieurs (projections, local, aucun réseau) ---------------------------------------------------
GlisseConfig.othersEffects = {
	rateFactor = 0.35, -- fraction du débit de projections du joueur local
	maxDistance = 220, -- studs : au-delà, aucun effet
	updateInterval = 0.1, -- s
	minSpeed = 6, -- studs/s
}

return GlisseConfig
