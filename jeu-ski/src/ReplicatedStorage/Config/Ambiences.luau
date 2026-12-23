-- Config/Ambiences : éclairage et ambiances (direction artistique photoréaliste, docs/DIRECTION-ARTISTIQUE.md).
-- Données seules, sans API Roblox : couleurs en { r, g, b } 0..255 (converties par le client), testables sous Lune.
--
-- Architecture :
--  - Lighting.Technology = Future est posé dans default.project.json (propriété non modifiable par script).
--  - Le serveur (ServerScriptService/Ambience) choisit l'ambiance commune et la publie dans deux attributs de
--    ReplicatedStorage : Ski_Ambience (id) et Ski_AmbienceAt (GetServerTimeNow du changement). Aucune remote :
--    le client ne peut ni choisir ni forcer une ambiance pour les autres.
--  - Le client (StarterPlayerScripts/Ambience) résout preset + profil qualité (Shared/AmbienceCore), puis applique
--    Lighting, Atmosphere, Sky, post-traitements (instances nommées Ski_*, marquées SkiAmbience) et chute de neige,
--    avec une transition interpolée.
--  - Les post-traitements marqués SkiAmbience appartiennent au contrôleur d'ambiance ; SettingsApply ne les touche pas.
--
-- Ciel, nuages, nuit (ajout « ciel et nuit ») :
--  - sky.* : Sky (étoiles, tailles du soleil et de la lune, CelestialBodiesShown) ; textures de skybox dans SkyTextures ;
--  - clouds.* : Workspace.Terrain.Clouds (Cover, Density, Color, Enabled), désactivés au profil qualité 1 ;
--  - lamps (0..1, par ambiance) : niveau des éclairages artificiels, lu par StarterPlayerScripts/Ambience/NightLights
--    (tags NightLamp, NightWindow, NightSign) ; nuit = 1, coucher = 0,6, le reste = 0.
-- Toutes les valeurs de couleur et d'exposition sont des points de départ inspirés de photos alpines, réglés sans rendu :
-- RIEN n'est validé visuellement (voir docs/AMBIANCE-STUDIO.md).
local Ambiences = {}

Ambiences.Default = "day"
Ambiences.TransitionSeconds = 20 -- transition entre deux ambiances (interpolation côté client)
Ambiences.CycleMinutes = 58 -- durée d'un cycle complet (min) : la rotation ci-dessous est mise à l'échelle (10..240)
Ambiences.TickSeconds = 1 / 15 -- pas d'interpolation (15 Hz : assez fluide pour des changements lents)

-- Rotation serveur : suite de { id, minutes } = proportions de CycleMinutes (la somme des minutes sert de référence : changer
-- CycleMinutes accélère ou ralentit tout le cycle sans toucher aux proportions). Ordre naturel : brume matinale (fog) -> jour ->
-- haute altitude -> chutes de neige (tempête) -> coucher -> nuit -> brume matinale. La nuit reste courte (jeu de jour avant tout).
Ambiences.Rotation = {
	{ id = "day", minutes = 18 },
	{ id = "high_altitude", minutes = 10 },
	{ id = "snowfall", minutes = 8 },
	{ id = "sunset", minutes = 8 },
	{ id = "night", minutes = 8 },
	{ id = "fog", minutes = 6 },
}

-- Textures de ciel : un cubemap par ambiance (assets/sky, rendu Blender, source assets/src/make_sky.py ; docs/REALISME.md § 6).
-- Clés autorisées : voir AmbienceCore.SkyTextureFields ; valeurs au format "rbxassetid://<nombre>" (validé par les tests).
-- Table vide = ciel par défaut de Roblox (repli). RIEN n'est vu en Studio.
-- <ciels> (généré par assets/src/gen_sky_config.py, ne pas modifier à la main)
Ambiences.SkyTextures = {
	day = {
		SkyboxBk = "rbxassetid://90129187706932",
		SkyboxDn = "rbxassetid://132848608695455",
		SkyboxFt = "rbxassetid://131267096830172",
		SkyboxLf = "rbxassetid://134369341002587",
		SkyboxRt = "rbxassetid://101886737740907",
		SkyboxUp = "rbxassetid://115024107961822",
	},
	high_altitude = {
		SkyboxBk = "rbxassetid://94223265946950",
		SkyboxDn = "rbxassetid://133184217913081",
		SkyboxFt = "rbxassetid://84575200510704",
		SkyboxLf = "rbxassetid://83708228175061",
		SkyboxRt = "rbxassetid://105580933093740",
		SkyboxUp = "rbxassetid://98780106806003",
	},
	sunset = {
		SkyboxBk = "rbxassetid://75175500338000",
		SkyboxDn = "rbxassetid://84053884901975",
		SkyboxFt = "rbxassetid://114117874366083",
		SkyboxLf = "rbxassetid://134627757321744",
		SkyboxRt = "rbxassetid://111882492919155",
		SkyboxUp = "rbxassetid://109562668247137",
	},
	night = {
		SkyboxBk = "rbxassetid://129477467381281",
		SkyboxDn = "rbxassetid://124647433811852",
		SkyboxFt = "rbxassetid://132776549600095",
		SkyboxLf = "rbxassetid://79197567305026",
		SkyboxRt = "rbxassetid://125204187914650",
		SkyboxUp = "rbxassetid://90902845450564",
	},
	fog = {
		SkyboxBk = "rbxassetid://84613932498751",
		SkyboxDn = "rbxassetid://108844669142674",
		SkyboxFt = "rbxassetid://128947241962286",
		SkyboxLf = "rbxassetid://114215727892275",
		SkyboxRt = "rbxassetid://81671166029730",
		SkyboxUp = "rbxassetid://117618791725765",
	},
	snowfall = {
		SkyboxBk = "rbxassetid://134828209591996",
		SkyboxDn = "rbxassetid://88026957879479",
		SkyboxFt = "rbxassetid://138100598017868",
		SkyboxLf = "rbxassetid://131681052311600",
		SkyboxRt = "rbxassetid://88254166123200",
		SkyboxUp = "rbxassetid://111706804927085",
	},
}
-- </ciels>

-- Lacet du ciel photo en degrés (Sky.SkyboxOrientation.Y) : aligne le halo peint (coucher : azimut 270° depuis -Z vers +X, soit -X)
-- sur le soleil du moteur. À régler en Studio.
Ambiences.SkyYawDegrees = 0

-- Neige (émetteur local qui suit la caméra) : bornes fixes, le budget par qualité est dans QualityProfiles.
Ambiences.Snow = {
	LifetimeMin = 4, -- secondes
	LifetimeMax = 6, -- durée de vie maximale : sert au calcul du plafond (flocons simultanés <= rate x LifetimeMax)
	HeightAbove = 40, -- hauteur de la plaque d'émission au-dessus de la caméra (studs)
	Texture = "rbxasset://textures/particles/sparkles_main.dds", -- texture intégrée au moteur (aucun asset à fournir)
}

-- Éclairages de nuit : mise à jour de la sélection (Hz), durée du fondu, portée de sélection, teinte des surfaces émissives.
Ambiences.Night = {
	UpdateHz = 2,
	MaxRecords = 600, -- éléments suivis au maximum (lampes + fenêtres + enseignes) ; au-delà, ignorés avec un avertissement unique
	FadeSeconds = 1.5,
	MaxDistance = 350, -- au-delà, un éclairage n'est jamais allumé (studs)
	WarmColor = { 255, 214, 150 }, -- couleur des fenêtres et enseignes allumées (Material Neon)
	OnThreshold = 0.55, -- Ski_Night passe à vrai au-dessus de ce niveau de lampes...
	OffThreshold = 0.45, -- ...et repasse à faux en dessous de celui-ci (hystérésis)
	Tags = { lamp = "NightLamp", window = "NightWindow", sign = "NightSign" },
}

-- Météo vivante (AmbienceCore.weatherAt) : dérivée de l'ambiance et de l'heure serveur, donc identique chez tous les joueurs,
-- sans remote. Par ambiance : densité de neige lente (snow), vent avec rafales (wind), brouillard qui monte et descend (fog),
-- éclaircies périodiques (clearing). Les facteurs ne dépassent jamais les bornes ci-dessous ; la neige reste sous le plafond dur.
Ambiences.Weather = {
	SmoothSeconds = 6, -- constante de temps du lissage client (aucun saut à un changement d'ambiance)
	FogRange = { 0.4, 1.6 }, -- bornes du facteur de brouillard (Density/Haze)
	Profiles = {
		-- snow : amplitude 0..1 (baisse maximale de densité), periodSeconds >= 30, phase 0..1
		-- wind : base 0..1, gust 0..1 (ajout en rafale), gustPeriod >= 5 s, directionDeg 0..360, directionSwing 0..180, directionPeriod >= 60 s
		-- fog : amplitude 0..0.6 (+/- autour de 1), periodSeconds >= 30, phase 0..1
		-- clearing : periodSeconds >= 60, durationSeconds 0..period, rampSeconds > 0, depth 0..1 (baisse de neige), cloudDepth 0..1, offsetSeconds
		day = {
			snow = { amplitude = 0, periodSeconds = 300, phase = 0.1 },
			wind = { base = 0.1, gust = 0.25, gustPeriod = 43, directionDeg = 250, directionSwing = 35, directionPeriod = 900 },
			fog = { amplitude = 0.1, periodSeconds = 700, phase = 0.2 },
			clearing = { periodSeconds = 900, durationSeconds = 0, rampSeconds = 30, depth = 0, cloudDepth = 0, offsetSeconds = 0 },
		},
		high_altitude = {
			snow = { amplitude = 0, periodSeconds = 300, phase = 0.4 },
			wind = { base = 0.25, gust = 0.45, gustPeriod = 37, directionDeg = 290, directionSwing = 30, directionPeriod = 800 },
			fog = { amplitude = 0.08, periodSeconds = 650, phase = 0.5 },
			clearing = { periodSeconds = 900, durationSeconds = 0, rampSeconds = 30, depth = 0, cloudDepth = 0, offsetSeconds = 0 },
		},
		sunset = {
			snow = { amplitude = 0, periodSeconds = 300, phase = 0.7 },
			wind = { base = 0.08, gust = 0.2, gustPeriod = 47, directionDeg = 230, directionSwing = 25, directionPeriod = 900 },
			fog = { amplitude = 0.12, periodSeconds = 600, phase = 0.9 },
			clearing = { periodSeconds = 900, durationSeconds = 0, rampSeconds = 30, depth = 0, cloudDepth = 0, offsetSeconds = 0 },
		},
		fog = {
			snow = { amplitude = 0.3, periodSeconds = 420, phase = 0.3 },
			wind = { base = 0.05, gust = 0.12, gustPeriod = 53, directionDeg = 200, directionSwing = 40, directionPeriod = 1000 },
			fog = { amplitude = 0.3, periodSeconds = 360, phase = 0.6 }, -- brume qui monte et descend nettement
			clearing = { periodSeconds = 420, durationSeconds = 90, rampSeconds = 30, depth = 0.5, cloudDepth = 0.25, offsetSeconds = 120 },
		},
		snowfall = {
			snow = { amplitude = 0.45, periodSeconds = 300, phase = 0 }, -- chute de neige par vagues lentes
			wind = { base = 0.35, gust = 0.55, gustPeriod = 29, directionDeg = 270, directionSwing = 45, directionPeriod = 700 },
			fog = { amplitude = 0.2, periodSeconds = 420, phase = 0.1 },
			clearing = { periodSeconds = 360, durationSeconds = 70, rampSeconds = 25, depth = 0.75, cloudDepth = 0.4, offsetSeconds = 200 }, -- éclaircies
		},
		night = {
			snow = { amplitude = 0, periodSeconds = 300, phase = 0.5 },
			wind = { base = 0.06, gust = 0.15, gustPeriod = 61, directionDeg = 240, directionSwing = 20, directionPeriod = 1100 },
			fog = { amplitude = 0.08, periodSeconds = 800, phase = 0.3 },
			clearing = { periodSeconds = 900, durationSeconds = 0, rampSeconds = 30, depth = 0, cloudDepth = 0, offsetSeconds = 0 },
		},
	},
}

-- Vent : accélération maximale appliquée aux flocons (studs/s^2) et décalage de la plaque de neige au vent (studs).
Ambiences.Wind = { MaxAccel = 28, CanopyShift = 18 }

-- Détection d'intérieur (neige coupée sous un toit) : raycast vertical depuis la caméra, au plus Hz fois par seconde.
-- Une pièce taguée « Interior » (ou dont un ancêtre l'est) au-dessus compte jusqu'à RayLength ; sans tag, un toit solide
-- compte seulement s'il est à moins de RoofDistance ; une pièce taguée sous la caméra (sol de gare couverte) compte jusqu'à FloorHeight ;
-- MaxCasts = raycasts maximum par sens et par lecture (les pièces transparentes ou non solides sont traversées). Dans l'ordre : toit (les arbres hauts ne coupent pas la neige). Confirm = lectures
-- identiques consécutives avant de changer d'état (hystérésis) ; FadeSeconds = fondu du débit de neige.
Ambiences.Interior = { Hz = 4, RayLength = 40, RoofDistance = 14, FloorHeight = 30, MaxCasts = 3, Confirm = 2, FadeSeconds = 1.5, Tag = "Interior" }

-- Événements d'ambiance pilotés par le serveur (Shared/AmbiencePlanner, dérivés de l'heure serveur : une seule source de vérité) :
--  - Sunrise / Sunset : entrée dans l'ambiance `ambience` avec une transition dédiée plus lente (transitionSeconds) ;
--  - Storm : tempête pendant l'ambiance `ambience` (neige pleine, vent fort `wind`, brouillard +fogBoost), annoncée warningSeconds
--    avant par un toast (Notify, clé noticeKey : le texte indique la durée, un test le vérifie), intensité montant en rampSeconds ;
--  - clearingSeconds avant la fin de la tempête : éclaircie avec halo discret (Halo : sunRays, bloom, saturation, teinte), qualités 3-4.
-- Publiés par le serveur : Ski_Storm (none / warning / storm / clearing), Ski_StormAt (début de la tempête, 0 si aucune),
-- Ski_StormUntil (fin), Ski_Event / Ski_EventAt (dernier événement). Aucune remote nouvelle (Notify existe déjà).
Ambiences.Events = {
	Sunrise = { ambience = "fog", transitionSeconds = 60 },
	Sunset = { ambience = "sunset", transitionSeconds = 45 },
	Storm = { ambience = "snowfall", warningSeconds = 120, rampSeconds = 30, clearingSeconds = 90, wind = 0.85, fogBoost = 0.35, noticeKey = "ambiance.storm_warning" },
	Halo = { MaxSunRays = 0.1, MaxBloom = 0.06, MaxSaturation = 0.06, Tint = { 255, 236, 205 }, TintMix = 0.5, CloudLift = 0.4 },
}

-- Brume de basse altitude : facteur 0..1 selon la hauteur de la caméra au-dessus du sol (rayon vers le bas),
-- 1 sous LowHeight, 0 au-dessus de HighHeight. Gains sur Atmosphere.Haze / Density (multipliés par le profil lowFog).
Ambiences.LowFog = { LowHeight = 4, HighHeight = 45, HazeGain = 0.7, DensityGain = 0.15, RayLength = 120 }

-- Scintillement de neige au soleil : ajoute au plus MaxBloom à l'intensité du Bloom, par jour dégagé et soleil haut
-- (élévation en degrés entre MinElevation et FullElevation), nul si la neige tombe (débit >= SnowCutoff). Qualité 3-4 seulement.
Ambiences.Sparkle = { MaxBloom = 0.12, MinElevation = 15, FullElevation = 40, SnowCutoff = 30 }

-- Givre d'écran en tempête (FrostOverlay) : dégradés sur les bords, intensité = neige x vent x (1 - intérieur).
-- WindThreshold : vent en dessous duquel il n'y a pas de givre. SnowRef : débit relatif (rate / plafond) donnant la neige pleine.
Ambiences.Frost = { MaxOpacity = 0.4, FadeSeconds = 6, WindThreshold = 0.3, SnowRef = 0.12, EdgeFraction = 0.16, Color = { 228, 238, 255 } }

-- Aurore douce (nuit) : le Decay de l'atmosphère glisse lentement vers une teinte verte puis violette (mélange <= Strength).
Ambiences.Aurora = { Strength = 0.12, PeriodSeconds = 150, ColorA = { 70, 200, 150 }, ColorB = { 140, 90, 210 } }

-- Sons d'ambiance par météo : chaque couche pointe une clé de Config/Sounds (clé absente ou id 0 = silence, aucune erreur).
-- Weights[ambiance] = poids 0..1 des boucles de fond et gain de vent ; le vent léger/fort dépend de l'intensité du vent.
-- Le volume final = vol de la clé x poids x (1 - intérieur x (1 - InteriorGain)), fondu en FadeSeconds, au plus soundLayers couches.
Ambiences.Audio = {
	FadeSeconds = 4,
	InteriorGain = 0.35,
	StrongFrom = 0.45, -- vent à partir duquel la boucle de vent fort apparaît
	StrongFull = 0.85, -- vent où la boucle de vent léger a disparu
	LightFull = 0.3, -- vent où la boucle de vent léger atteint son plein volume
	Group = "Ambience", -- SoundGroup de SoundService (créé par SettingsApply, créé ici s'il manque : même nom, pas de doublon)
	Layers = {
		montagne = { key = "ambiance_montagne_loop" },
		nuit = { key = "ambiance_nuit_loop" },
		ventLeger = { key = "vent_leger_loop" },
		ventFort = { key = "vent_fort_loop" },
	},
	Weights = {
		day = { montagne = 1, nuit = 0, wind = 0.8 },
		high_altitude = { montagne = 0.7, nuit = 0, wind = 1 },
		sunset = { montagne = 0.6, nuit = 0.25, wind = 0.7 },
		fog = { montagne = 0.3, nuit = 0, wind = 0.8 },
		snowfall = { montagne = 0.2, nuit = 0, wind = 1 },
		night = { montagne = 0, nuit = 0.4, wind = 0.6 }, -- nuit presque silencieuse
	},
}

-- Champs autorisés (le client n'applique que ceux-ci : une faute de frappe dans un preset est détectée par les tests).
Ambiences.Fields = {
	lighting = {
		ClockTime = "number",
		GeographicLatitude = "number",
		Brightness = "number",
		ExposureCompensation = "number",
		EnvironmentDiffuseScale = "number",
		EnvironmentSpecularScale = "number",
		ShadowSoftness = "number",
		Ambient = "color",
		OutdoorAmbient = "color",
		ColorShift_Top = "color",
		ColorShift_Bottom = "color",
	},
	atmosphere = { Density = "number", Offset = "number", Glare = "number", Haze = "number", Color = "color", Decay = "color" },
	sky = { SunAngularSize = "number", MoonAngularSize = "number", StarCount = "number", CelestialBodiesShown = "bool" },
	-- Nuages volumétriques de Workspace.Terrain.Clouds (propriétés Cover, Density, Color, Enabled).
	clouds = { Cover = "number", Density = "number", Color = "color", Enabled = "bool" },
	bloom = { Intensity = "number", Size = "number", Threshold = "number" },
	colorCorrection = { Brightness = "number", Contrast = "number", Saturation = "number", TintColor = "color" },
	sunRays = { Intensity = "number", Spread = "number" },
	depthOfField = { FarIntensity = "number", FocusDistance = "number", InFocusRadius = "number", NearIntensity = "number" },
	snow = { rate = "number", speed = "number", size = "number" },
}

-- Bornes de sécurité (valeurs Roblox valides ; un preset hors bornes est refusé par les tests et borné à l'application).
Ambiences.Bounds = {
	["colorCorrection.Brightness"] = { -1, 1 },
	ClockTime = { 0, 24 },
	GeographicLatitude = { -90, 90 },
	Brightness = { 0, 10 },
	ExposureCompensation = { -3, 3 },
	EnvironmentDiffuseScale = { 0, 1 },
	EnvironmentSpecularScale = { 0, 1 },
	ShadowSoftness = { 0, 1 },
	Density = { 0, 1 },
	Offset = { 0, 1 },
	Glare = { 0, 10 },
	Haze = { 0, 10 },
	SunAngularSize = { 0, 60 },
	MoonAngularSize = { 0, 60 },
	StarCount = { 0, 5000 },
	Intensity = { 0, 1 }, -- Bloom/SunRays (Bloom accepte plus, on se limite à 1 pour éviter le rendu « plastique »)
	Size = { 0, 56 },
	Threshold = { 0, 4 },
	Contrast = { -1, 1 },
	Saturation = { -1, 1 },
	Spread = { 0, 1 },
	FarIntensity = { 0, 1 },
	NearIntensity = { 0, 1 },
	FocusDistance = { 0, 500 },
	InFocusRadius = { 0, 500 },
	rate = { 0, 400 }, -- particules de neige / s autour de la caméra (avant échelle qualité)
	speed = { 0, 60 },
	size = { 0, 2 },
	Cover = { 0, 1 }, -- Clouds.Cover : part du ciel couverte
}

-- Six ambiances. Valeurs de départ physiquement plausibles (soleil alpin, neige très réfléchissante) :
-- à régler à l'œil dans Studio (rien n'est validé visuellement).
Ambiences.Presets = {
	day = { -- grand beau, ciel bleu profond, neige éclatante sans brûler les blancs
		lamps = 0, -- niveau des éclairages artificiels 0..1 (lampadaires, fenêtres, enseignes)
		aurora = 0, -- aurore douce 0..1 (nuit seulement), teinte très discrète, coupée aux basses qualités
		lighting = {
			ClockTime = 13,
			GeographicLatitude = 45,
			Brightness = 3,
			ExposureCompensation = -0.3,
			EnvironmentDiffuseScale = 1,
			EnvironmentSpecularScale = 1,
			ShadowSoftness = 0.15,
			Ambient = { 64, 76, 98 }, -- ombre froide bleutée (neige à l'ombre = bleu, pas gris)
			OutdoorAmbient = { 112, 132, 165 },
			ColorShift_Top = { 255, 247, 235 },
			ColorShift_Bottom = { 0, 0, 0 },
		},
		atmosphere = { Density = 0.28, Offset = 0.15, Glare = 0.4, Haze = 0.8, Color = { 199, 216, 240 }, Decay = { 110, 140, 190 } },
		sky = { SunAngularSize = 11, MoonAngularSize = 8, StarCount = 0, CelestialBodiesShown = true },
		clouds = { Cover = 0.25, Density = 0.45, Color = { 245, 248, 255 }, Enabled = true },
		bloom = { Intensity = 0.35, Size = 24, Threshold = 1.6 },
		colorCorrection = { Brightness = 0, Contrast = 0.06, Saturation = 0.04, TintColor = { 255, 255, 255 } },
		sunRays = { Intensity = 0.04, Spread = 0.6 },
		depthOfField = { FarIntensity = 0.08, FocusDistance = 120, InFocusRadius = 220, NearIntensity = 0 },
		snow = { rate = 0, speed = 10, size = 0.2 },
	},
	high_altitude = { -- air sec et froid au sommet : ciel plus sombre, contraste fort, ombres nettes
		lamps = 0, -- niveau des éclairages artificiels 0..1 (lampadaires, fenêtres, enseignes)
		aurora = 0, -- aurore douce 0..1 (nuit seulement), teinte très discrète, coupée aux basses qualités
		lighting = {
			ClockTime = 11.5,
			GeographicLatitude = 46,
			Brightness = 3.4,
			ExposureCompensation = -0.45,
			EnvironmentDiffuseScale = 1,
			EnvironmentSpecularScale = 1,
			ShadowSoftness = 0.05,
			Ambient = { 60, 70, 92 },
			OutdoorAmbient = { 105, 125, 165 },
			ColorShift_Top = { 240, 246, 255 },
			ColorShift_Bottom = { 0, 0, 0 },
		},
		atmosphere = { Density = 0.14, Offset = 0.05, Glare = 0.6, Haze = 0.2, Color = { 170, 200, 248 }, Decay = { 70, 105, 180 } },
		sky = { SunAngularSize = 9, MoonAngularSize = 8, StarCount = 0, CelestialBodiesShown = true },
		clouds = { Cover = 0.08, Density = 0.3, Color = { 238, 245, 255 }, Enabled = true },
		bloom = { Intensity = 0.3, Size = 20, Threshold = 1.8 },
		colorCorrection = { Brightness = -0.02, Contrast = 0.12, Saturation = 0.02, TintColor = { 242, 247, 255 } },
		sunRays = { Intensity = 0.06, Spread = 0.5 },
		depthOfField = { FarIntensity = 0.05, FocusDistance = 150, InFocusRadius = 300, NearIntensity = 0 },
		snow = { rate = 0, speed = 10, size = 0.2 },
	},
	sunset = { -- soleil rasant orangé, neige rose, ombres longues bleutées
		lamps = 0.6, -- niveau des éclairages artificiels 0..1 (lampadaires, fenêtres, enseignes)
		aurora = 0, -- aurore douce 0..1 (nuit seulement), teinte très discrète, coupée aux basses qualités
		lighting = {
			ClockTime = 17.6,
			GeographicLatitude = 45,
			Brightness = 2.2,
			ExposureCompensation = 0,
			EnvironmentDiffuseScale = 0.9,
			EnvironmentSpecularScale = 1,
			ShadowSoftness = 0.25,
			Ambient = { 70, 66, 90 }, -- ombres bleutées face au soleil ambre
			OutdoorAmbient = { 132, 112, 138 },
			ColorShift_Top = { 255, 176, 112 },
			ColorShift_Bottom = { 60, 40, 70 },
		},
		atmosphere = { Density = 0.35, Offset = 0.2, Glare = 1.6, Haze = 1.6, Color = { 255, 190, 150 }, Decay = { 168, 92, 112 } },
		sky = { SunAngularSize = 16, MoonAngularSize = 8, StarCount = 200, CelestialBodiesShown = true },
		clouds = { Cover = 0.2, Density = 0.4, Color = { 255, 196, 165 }, Enabled = true },
		bloom = { Intensity = 0.55, Size = 32, Threshold = 1.2 },
		colorCorrection = { Brightness = 0.01, Contrast = 0.08, Saturation = 0.1, TintColor = { 255, 238, 225 } },
		sunRays = { Intensity = 0.12, Spread = 0.8 },
		depthOfField = { FarIntensity = 0.1, FocusDistance = 120, InFocusRadius = 200, NearIntensity = 0 },
		snow = { rate = 0, speed = 10, size = 0.2 },
	},
	fog = { -- brouillard épais : visibilité ~ 60-100 m, lumière plate, aucun soleil visible
		lamps = 0, -- niveau des éclairages artificiels 0..1 (lampadaires, fenêtres, enseignes)
		aurora = 0, -- aurore douce 0..1 (nuit seulement), teinte très discrète, coupée aux basses qualités
		lighting = {
			ClockTime = 8, -- brume matinale : soleil encore bas et caché (aucun soleil visible), enchaînement naturel nuit -> brume -> jour
			GeographicLatitude = 45,
			Brightness = 1.6,
			ExposureCompensation = 0.2,
			EnvironmentDiffuseScale = 0.7,
			EnvironmentSpecularScale = 0.4,
			ShadowSoftness = 1,
			Ambient = { 120, 124, 130 },
			OutdoorAmbient = { 160, 165, 172 },
			ColorShift_Top = { 220, 224, 230 },
			ColorShift_Bottom = { 0, 0, 0 },
		},
		atmosphere = { Density = 0.72, Offset = 0.6, Glare = 0, Haze = 2.5, Color = { 214, 218, 224 }, Decay = { 186, 192, 200 } },
		sky = { SunAngularSize = 0, MoonAngularSize = 0, StarCount = 0, CelestialBodiesShown = false },
		clouds = { Cover = 0.9, Density = 0.8, Color = { 205, 209, 216 }, Enabled = true },
		bloom = { Intensity = 0.2, Size = 40, Threshold = 2 },
		colorCorrection = { Brightness = 0.02, Contrast = -0.08, Saturation = -0.15, TintColor = { 245, 248, 252 } },
		sunRays = { Intensity = 0, Spread = 0 },
		depthOfField = { FarIntensity = 0.25, FocusDistance = 60, InFocusRadius = 80, NearIntensity = 0 },
		snow = { rate = 20, speed = 6, size = 0.15 },
	},
	snowfall = { -- chutes de neige : ciel couvert, lumière diffuse, flocons denses
		lamps = 0, -- niveau des éclairages artificiels 0..1 (lampadaires, fenêtres, enseignes)
		aurora = 0, -- aurore douce 0..1 (nuit seulement), teinte très discrète, coupée aux basses qualités
		lighting = {
			ClockTime = 12.5,
			GeographicLatitude = 45,
			Brightness = 1.8,
			ExposureCompensation = 0.1,
			EnvironmentDiffuseScale = 0.8,
			EnvironmentSpecularScale = 0.5,
			ShadowSoftness = 0.9,
			Ambient = { 105, 110, 122 },
			OutdoorAmbient = { 150, 156, 170 },
			ColorShift_Top = { 225, 230, 240 },
			ColorShift_Bottom = { 0, 0, 0 },
		},
		atmosphere = { Density = 0.5, Offset = 0.35, Glare = 0, Haze = 2, Color = { 200, 207, 220 }, Decay = { 150, 160, 180 } },
		sky = { SunAngularSize = 0, MoonAngularSize = 0, StarCount = 0, CelestialBodiesShown = false },
		clouds = { Cover = 0.95, Density = 0.85, Color = { 172, 178, 192 }, Enabled = true },
		bloom = { Intensity = 0.25, Size = 32, Threshold = 1.8 },
		colorCorrection = { Brightness = 0, Contrast = -0.04, Saturation = -0.12, TintColor = { 240, 245, 255 } },
		sunRays = { Intensity = 0, Spread = 0 },
		depthOfField = { FarIntensity = 0.18, FocusDistance = 80, InFocusRadius = 120, NearIntensity = 0 },
		snow = { rate = 180, speed = 14, size = 0.25 },
	},
	night = { -- nuit claire, lune, étoiles ; les éclairages artificiels (village, pistes) relèvent de Montagne
		lamps = 1, -- niveau des éclairages artificiels 0..1 (lampadaires, fenêtres, enseignes)
		aurora = 1, -- aurore douce 0..1 (nuit seulement), teinte très discrète, coupée aux basses qualités
		lighting = {
			ClockTime = 22.5,
			GeographicLatitude = 45,
			Brightness = 0.7,
			ExposureCompensation = 0.6,
			EnvironmentDiffuseScale = 0.6,
			EnvironmentSpecularScale = 0.8,
			ShadowSoftness = 0.3,
			Ambient = { 32, 40, 62 }, -- bleu nuit : la neige reste lisible sous la lune
			OutdoorAmbient = { 56, 68, 104 },
			ColorShift_Top = { 160, 180, 230 },
			ColorShift_Bottom = { 0, 0, 0 },
		},
		atmosphere = { Density = 0.3, Offset = 0.1, Glare = 0, Haze = 0.6, Color = { 60, 72, 105 }, Decay = { 30, 38, 66 } },
		sky = { SunAngularSize = 0, MoonAngularSize = 14, StarCount = 3000, CelestialBodiesShown = true },
		clouds = { Cover = 0.1, Density = 0.25, Color = { 58, 68, 98 }, Enabled = true },
		bloom = { Intensity = 0.6, Size = 28, Threshold = 0.9 },
		colorCorrection = { Brightness = 0, Contrast = 0.05, Saturation = -0.2, TintColor = { 220, 230, 255 } },
		sunRays = { Intensity = 0, Spread = 0 },
		depthOfField = { FarIntensity = 0.06, FocusDistance = 100, InFocusRadius = 200, NearIntensity = 0 },
		snow = { rate = 0, speed = 10, size = 0.2 },
	},
}

-- Profils qualité (indices = UI.Quality 1..4 : bas, moyen, haut, ultra). Mobile par défaut = 2 (UI.QualityDefaultByPlatform).
-- post = post-traitements autorisés à ce niveau (les autres désactivés) ; specular = facteur sur EnvironmentSpecularScale
-- (reflets PBR coûteux sur mobile) ; snowScale = facteur sur la densité de flocons ; atmosphere toujours active (peu coûteuse).
-- Champs d'un profil : post, specular, diffuse, snowScale (0..1) ; haze (facteur sur Atmosphere.Haze) ; clouds (nuages actifs) ;
-- snowMaxParticles (plafond DUR de flocons simultanés) ; snowRadius (demi-côté de la plaque de neige, studs) ;
-- nightLightsMax / nightEmissiveMax (éclairages PointLight / surfaces Neon allumés en même temps autour de la caméra) ;
-- frost (givre d'écran), sparkle (scintillement de neige), halo (halo d'éclaircie après tempête), aurora (aurore douce) : booléens ; weatherHz (mises à jour de la météo
-- par seconde, <= 4) ; soundLayers (boucles d'ambiance audibles en même temps) ; lowFog (facteur sur la brume de basse altitude).
Ambiences.QualityProfiles = {
	[1] = {
		post = {},
		specular = 0.3,
		diffuse = 0.7,
		snowScale = 0.2,
		haze = 0.5,
		clouds = false,
		snowMaxParticles = 240,
		snowRadius = 45,
		nightLightsMax = 4,
		nightEmissiveMax = 24,
		frost = false,
		sparkle = false,
		halo = false,
		aurora = false,
		weatherHz = 1,
		soundLayers = 2,
		lowFog = 0.3,
	},
	[2] = {
		post = { colorCorrection = true },
		specular = 0.6,
		diffuse = 0.9,
		snowScale = 0.45,
		haze = 0.75,
		clouds = true,
		snowMaxParticles = 500,
		snowRadius = 55,
		nightLightsMax = 8,
		nightEmissiveMax = 48,
		frost = true,
		sparkle = false,
		halo = false,
		aurora = true,
		weatherHz = 2,
		soundLayers = 3,
		lowFog = 0.7,
	},
	[3] = {
		post = { colorCorrection = true, bloom = true, sunRays = true },
		specular = 1,
		diffuse = 1,
		snowScale = 0.8,
		haze = 1,
		clouds = true,
		snowMaxParticles = 900,
		snowRadius = 70,
		nightLightsMax = 16,
		nightEmissiveMax = 100,
		frost = true,
		sparkle = true,
		halo = true,
		aurora = true,
		weatherHz = 3,
		soundLayers = 4,
		lowFog = 1,
	},
	[4] = {
		post = { colorCorrection = true, bloom = true, sunRays = true, depthOfField = true },
		specular = 1,
		diffuse = 1,
		snowScale = 1,
		haze = 1,
		clouds = true,
		snowMaxParticles = 1200,
		snowRadius = 70,
		nightLightsMax = 32,
		nightEmissiveMax = 200,
		frost = true,
		sparkle = true,
		halo = true,
		aurora = true,
		weatherHz = 4,
		soundLayers = 4,
		lowFog = 1,
	},
}
-- « Réduire les effets » (accessibilité) : pas de flou de profondeur, ni de rayons, flocons réduits.
Ambiences.ReduceEffects = { disable = { depthOfField = true, sunRays = true, bloom = true }, snowScale = 0.25 }

return Ambiences
