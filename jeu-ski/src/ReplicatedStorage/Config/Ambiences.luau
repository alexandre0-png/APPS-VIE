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
local Ambiences = {}

Ambiences.Default = "day"
Ambiences.TransitionSeconds = 20 -- transition entre deux ambiances (interpolation côté client)
Ambiences.TickSeconds = 1 / 15 -- pas d'interpolation (15 Hz : assez fluide pour des changements lents)

-- Rotation serveur : suite de { id, minutes }. Un cycle complet ~ 1 h, la nuit reste courte (jeu de jour avant tout).
Ambiences.Rotation = {
	{ id = "day", minutes = 18 },
	{ id = "high_altitude", minutes = 10 },
	{ id = "snowfall", minutes = 8 },
	{ id = "sunset", minutes = 8 },
	{ id = "night", minutes = 8 },
	{ id = "fog", minutes = 6 },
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
	sky = { SunAngularSize = "number", MoonAngularSize = "number", StarCount = "number" },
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
}

-- Six ambiances. Valeurs de départ physiquement plausibles (soleil alpin, neige très réfléchissante) :
-- à régler à l'œil dans Studio (rien n'est validé visuellement).
Ambiences.Presets = {
	day = { -- grand beau, ciel bleu profond, neige éclatante sans brûler les blancs
		lighting = {
			ClockTime = 13,
			GeographicLatitude = 45,
			Brightness = 3,
			ExposureCompensation = -0.3,
			EnvironmentDiffuseScale = 1,
			EnvironmentSpecularScale = 1,
			ShadowSoftness = 0.15,
			Ambient = { 70, 78, 92 },
			OutdoorAmbient = { 120, 135, 160 },
			ColorShift_Top = { 255, 247, 235 },
			ColorShift_Bottom = { 0, 0, 0 },
		},
		atmosphere = { Density = 0.28, Offset = 0.15, Glare = 0.4, Haze = 0.8, Color = { 199, 216, 240 }, Decay = { 110, 140, 190 } },
		sky = { SunAngularSize = 11, MoonAngularSize = 8, StarCount = 0 },
		bloom = { Intensity = 0.35, Size = 24, Threshold = 1.6 },
		colorCorrection = { Brightness = 0, Contrast = 0.06, Saturation = 0.04, TintColor = { 255, 255, 255 } },
		sunRays = { Intensity = 0.04, Spread = 0.6 },
		depthOfField = { FarIntensity = 0.08, FocusDistance = 120, InFocusRadius = 220, NearIntensity = 0 },
		snow = { rate = 0, speed = 10, size = 0.2 },
	},
	high_altitude = { -- air sec et froid au sommet : ciel plus sombre, contraste fort, ombres nettes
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
		atmosphere = { Density = 0.18, Offset = 0.05, Glare = 0.6, Haze = 0.3, Color = { 180, 205, 245 }, Decay = { 80, 110, 175 } },
		sky = { SunAngularSize = 9, MoonAngularSize = 8, StarCount = 0 },
		bloom = { Intensity = 0.3, Size = 20, Threshold = 1.8 },
		colorCorrection = { Brightness = -0.02, Contrast = 0.12, Saturation = 0.02, TintColor = { 242, 247, 255 } },
		sunRays = { Intensity = 0.06, Spread = 0.5 },
		depthOfField = { FarIntensity = 0.05, FocusDistance = 150, InFocusRadius = 300, NearIntensity = 0 },
		snow = { rate = 0, speed = 10, size = 0.2 },
	},
	sunset = { -- soleil rasant orangé, neige rose, ombres longues bleutées
		lighting = {
			ClockTime = 17.6,
			GeographicLatitude = 45,
			Brightness = 2.2,
			ExposureCompensation = 0,
			EnvironmentDiffuseScale = 0.9,
			EnvironmentSpecularScale = 1,
			ShadowSoftness = 0.25,
			Ambient = { 75, 62, 70 },
			OutdoorAmbient = { 140, 110, 120 },
			ColorShift_Top = { 255, 176, 112 },
			ColorShift_Bottom = { 60, 40, 70 },
		},
		atmosphere = { Density = 0.35, Offset = 0.2, Glare = 1.6, Haze = 1.6, Color = { 255, 196, 160 }, Decay = { 150, 95, 120 } },
		sky = { SunAngularSize = 16, MoonAngularSize = 8, StarCount = 200 },
		bloom = { Intensity = 0.55, Size = 32, Threshold = 1.2 },
		colorCorrection = { Brightness = 0.01, Contrast = 0.08, Saturation = 0.1, TintColor = { 255, 238, 225 } },
		sunRays = { Intensity = 0.12, Spread = 0.8 },
		depthOfField = { FarIntensity = 0.1, FocusDistance = 120, InFocusRadius = 200, NearIntensity = 0 },
		snow = { rate = 0, speed = 10, size = 0.2 },
	},
	fog = { -- brouillard épais : visibilité ~ 60-100 m, lumière plate, aucun soleil visible
		lighting = {
			ClockTime = 12,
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
		atmosphere = { Density = 0.72, Offset = 0.6, Glare = 0, Haze = 2.5, Color = { 210, 214, 220 }, Decay = { 180, 186, 194 } },
		sky = { SunAngularSize = 0, MoonAngularSize = 0, StarCount = 0 },
		bloom = { Intensity = 0.2, Size = 40, Threshold = 2 },
		colorCorrection = { Brightness = 0.02, Contrast = -0.08, Saturation = -0.15, TintColor = { 245, 248, 252 } },
		sunRays = { Intensity = 0, Spread = 0 },
		depthOfField = { FarIntensity = 0.25, FocusDistance = 60, InFocusRadius = 80, NearIntensity = 0 },
		snow = { rate = 20, speed = 6, size = 0.15 },
	},
	snowfall = { -- chutes de neige : ciel couvert, lumière diffuse, flocons denses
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
		sky = { SunAngularSize = 0, MoonAngularSize = 0, StarCount = 0 },
		bloom = { Intensity = 0.25, Size = 32, Threshold = 1.8 },
		colorCorrection = { Brightness = 0, Contrast = -0.04, Saturation = -0.12, TintColor = { 240, 245, 255 } },
		sunRays = { Intensity = 0, Spread = 0 },
		depthOfField = { FarIntensity = 0.18, FocusDistance = 80, InFocusRadius = 120, NearIntensity = 0 },
		snow = { rate = 180, speed = 14, size = 0.25 },
	},
	night = { -- nuit claire, lune, étoiles ; les éclairages artificiels (village, pistes) relèvent de Montagne
		lighting = {
			ClockTime = 22.5,
			GeographicLatitude = 45,
			Brightness = 0.6,
			ExposureCompensation = 0.6,
			EnvironmentDiffuseScale = 0.6,
			EnvironmentSpecularScale = 0.8,
			ShadowSoftness = 0.3,
			Ambient = { 28, 34, 52 },
			OutdoorAmbient = { 48, 58, 88 },
			ColorShift_Top = { 160, 180, 230 },
			ColorShift_Bottom = { 0, 0, 0 },
		},
		atmosphere = { Density = 0.3, Offset = 0.1, Glare = 0, Haze = 0.6, Color = { 60, 72, 105 }, Decay = { 30, 38, 66 } },
		sky = { SunAngularSize = 0, MoonAngularSize = 14, StarCount = 3000 },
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
Ambiences.QualityProfiles = {
	[1] = { post = {}, specular = 0.3, diffuse = 0.7, snowScale = 0.2 },
	[2] = { post = { colorCorrection = true }, specular = 0.6, diffuse = 0.9, snowScale = 0.45 },
	[3] = { post = { colorCorrection = true, bloom = true, sunRays = true }, specular = 1, diffuse = 1, snowScale = 0.8 },
	[4] = { post = { colorCorrection = true, bloom = true, sunRays = true, depthOfField = true }, specular = 1, diffuse = 1, snowScale = 1 },
}
-- « Réduire les effets » (accessibilité) : pas de flou de profondeur, ni de rayons, flocons réduits.
Ambiences.ReduceEffects = { disable = { depthOfField = true, sunRays = true, bloom = true }, snowScale = 0.25 }

return Ambiences
