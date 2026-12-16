-- LightingProfiles : profils d'eclairage par biome (logique PURE, aucun service Roblox : testable sous Lune).
-- Valeurs de depart de l'audit (AUDIT-V2-ART-ANIMATION.md, 3.3), a regler a l'oeil dans Studio.
-- Les couleurs sont des triplets RGB 0-255 ; le client les convertit (BiomeLighting.lua).
-- Un profil : ClockTime, Brightness, Ambient, OutdoorAmbient, ShadowSoftness, EnvDiffuse, EnvSpecular,
--   Atmosphere { Density, Offset, Color, Decay, Haze, Glare }, ColorCorrection { Tint, Saturation, Contrast, Brightness },
--   Bloom { Intensity, Size, Threshold }.
-- Retours v95 (R10, « qualite graphique des courses moyenne ») : style chaud et brillant de la planche cible
-- (art_planche_style_cible.jpg) : soleil plus lumineux, ombres eclaircies (OutdoorAmbient), teinte solaire chaude
-- (ColorShiftTop), saturation un peu relevee, exposition legere, nuages doux (Clouds) et rayons de soleil discrets
-- (SunRays) ; repli mobile : ni Bloom, ni SunRays, ni nuages (forQuality). Champs ajoutes :
--   ColorShiftTop / ColorShiftBottom (RGB), Exposure (ExposureCompensation), SunRays { Intensity, Spread },
--   Clouds { Cover, Density, Color } (Cover 0 = nuages coupes).
-- Graphismes 2 (camera 40 deg / FOV 38 : plus de ciel, de lointain et d'ombres a l'ecran) : soleil par ile
--   Sun { Latitude (Lighting.GeographicLatitude : hauteur et direction du soleil a heure figee), Size (Sky.SunAngularSize) },
--   grading modere par ile (ColorCorrection : teinte, saturation +0,02, contraste 0,05 -> 0,07 : formes plus nettes, ombres
--   lisibles), nuages un peu plus clairsemes (le ciel reste lisible), exposition savane 0,12 -> 0,10 (sable moins brule).
local LightingProfiles = {}

-- Copie profonde.
local function deepCopy(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in pairs(v) do
		out[k] = deepCopy(x)
	end
	return out
end
LightingProfiles.deepCopy = deepCopy

-- Valeurs communes : ombres douces, reflets subtils. Decor v3 (reference) : ambiance pastel desaturee, peu de contraste,
-- brume legere au loin, ombres douces et courtes (soleil haut).
local COMMON = {
	ShadowSoftness = 0.65,
	EnvDiffuse = 0.7,
	EnvSpecular = 0.25,
}
-- Valeurs neutres des champs v95 (profil qui ne les precise pas : aucun effet).
local NEUTRAL = {
	ColorShiftTop = { 0, 0, 0 },
	ColorShiftBottom = { 0, 0, 0 },
	Exposure = 0,
	SunRays = { Intensity = 0, Spread = 0.5 },
	Clouds = { Cover = 0, Density = 0, Color = { 255, 255, 255 } },
	-- graphismes 2 : soleil (Lighting.GeographicLatitude, Sky.SunAngularSize) ; valeurs par defaut de Roblox = aucun effet
	Sun = { Latitude = 41.73, Size = 21 },
}

local function profile(p)
	for k, v in pairs(COMMON) do
		if p[k] == nil then
			p[k] = v
		end
	end
	for k, v in pairs(NEUTRAL) do
		if p[k] == nil then
			p[k] = deepCopy(v)
		end
	end
	p.ColorCorrection.Brightness = p.ColorCorrection.Brightness or 0
	return p
end

LightingProfiles.Zones = {
	-- Savane : debut d'apres-midi chaud et lumineux (planche cible : sable dore, herbe vive, ciel bleu pale). Soleil haut,
	-- ombres courtes eclaircies, teinte solaire doree, saturation relevee, quelques nuages blancs.
	Savanna = profile({
		ClockTime = 14.0,
		Brightness = 2.9,
		Ambient = { 140, 126, 102 },
		OutdoorAmbient = { 186, 170, 142 },
		ColorShiftTop = { 255, 232, 190 },
		ColorShiftBottom = { 96, 80, 56 },
		Exposure = 0.1,
		Atmosphere = {
			Density = 0.26,
			Offset = 0.2,
			Color = { 238, 224, 186 },
			Decay = { 230, 200, 160 },
			Haze = 1.2,
			Glare = 0.1,
		},
		ColorCorrection = { Tint = { 255, 244, 224 }, Saturation = 0.17, Contrast = 0.07 },
		Sun = { Latitude = 28, Size = 16 }, -- soleil haut au sud : ombres courtes vers le cavalier
		Bloom = { Intensity = 0.22, Size = 24, Threshold = 1.2 },
		SunRays = { Intensity = 0.04, Spread = 0.45 },
		Clouds = { Cover = 0.45, Density = 0.4, Color = { 255, 250, 240 } },
	}),
	-- Jungle : lumiere filtree verte et humide, ombres plus marquees mais jamais noires, vert sature
	Jungle = profile({
		ClockTime = 11.0,
		Brightness = 2.6,
		Ambient = { 72, 104, 76 },
		OutdoorAmbient = { 118, 146, 108 },
		ColorShiftTop = { 230, 250, 200 },
		ColorShiftBottom = { 40, 70, 40 },
		Exposure = 0.08,
		Atmosphere = {
			Density = 0.34,
			Offset = 0.10,
			Color = { 180, 215, 170 },
			Decay = { 90, 140, 90 },
			Haze = 1.8,
			Glare = 0,
		},
		ColorCorrection = { Tint = { 236, 255, 228 }, Saturation = 0.19, Contrast = 0.07 },
		Sun = { Latitude = 12, Size = 14 }, -- tropiques : soleil presque au zenith
		Bloom = { Intensity = 0.25, Size = 20, Threshold = 1.2 },
		SunRays = { Intensity = 0.05, Spread = 0.4 },
		Clouds = { Cover = 0.62, Density = 0.5, Color = { 236, 246, 236 } },
	}),
	-- Montagnes glacees : matin d'altitude, air froid et limpide, glace qui brille (teinte froide, ombres bleutees claires)
	Glacier = profile({
		ClockTime = 9.0,
		Brightness = 3.0,
		Ambient = { 112, 126, 152 },
		OutdoorAmbient = { 156, 170, 200 },
		ColorShiftTop = { 236, 244, 255 },
		ColorShiftBottom = { 60, 80, 110 },
		Exposure = 0.05,
		Atmosphere = {
			Density = 0.32,
			Offset = 0.15,
			Color = { 205, 222, 240 },
			Decay = { 150, 175, 215 },
			Haze = 1.6,
			Glare = 0.35,
		},
		ColorCorrection = { Tint = { 234, 242, 255 }, Saturation = 0.12, Contrast = 0.07 },
		Sun = { Latitude = 50, Size = 12 }, -- matin d'altitude : petit soleil vif
		Bloom = { Intensity = 0.35, Size = 24, Threshold = 1.0 },
		SunRays = { Intensity = 0.05, Spread = 0.5 },
		Clouds = { Cover = 0.55, Density = 0.45, Color = { 246, 250, 255 } },
	}),
	-- Terrains polaires : soleil bas, lumiere rasante rosee (aube polaire), neige tres claire sans eblouir
	Polar = profile({
		ClockTime = 8.0,
		Brightness = 2.8,
		Ambient = { 132, 144, 172 },
		OutdoorAmbient = { 176, 188, 214 },
		ColorShiftTop = { 255, 226, 214 },
		ColorShiftBottom = { 80, 90, 130 },
		Exposure = 0.05,
		Atmosphere = {
			Density = 0.34,
			Offset = 0.0,
			Color = { 240, 230, 250 }, -- aube polaire legerement rosee (distincte de la Neige)
			Decay = { 190, 205, 240 },
			Haze = 1.8,
			Glare = 0.1,
		},
		ColorCorrection = { Tint = { 240, 240, 255 }, Saturation = 0.1, Contrast = 0.06 },
		Sun = { Latitude = 64, Size = 24 }, -- soleil polaire bas et large : ombres longues
		Bloom = { Intensity = 0.38, Size = 26, Threshold = 1.0 },
		SunRays = { Intensity = 0.06, Spread = 0.55 },
		Clouds = { Cover = 0.45, Density = 0.35, Color = { 255, 240, 246 } },
	}),
	-- Olympe : plein midi mediterraneen, marbre lumineux, ciel tres clair, saturation douce
	Olympus = profile({
		ClockTime = 13.0,
		Brightness = 3.1,
		Ambient = { 132, 120, 100 },
		OutdoorAmbient = { 180, 168, 142 },
		ColorShiftTop = { 255, 240, 212 },
		ColorShiftBottom = { 90, 80, 64 },
		Exposure = 0.08,
		Atmosphere = {
			Density = 0.24,
			Offset = 0.25,
			Color = { 235, 228, 215 },
			Decay = { 200, 190, 160 },
			Haze = 1.2,
			Glare = 0.4,
		},
		ColorCorrection = { Tint = { 255, 247, 230 }, Saturation = 0.16, Contrast = 0.07 },
		Sun = { Latitude = 37, Size = 16 }, -- plein midi mediterraneen
		Bloom = { Intensity = 0.32, Size = 22, Threshold = 1.05 },
		SunRays = { Intensity = 0.04, Spread = 0.4 },
		Clouds = { Cover = 0.38, Density = 0.3, Color = { 255, 252, 246 } },
	}),
	-- Grande Muraille : fin d'apres-midi doree, collines jade (soleil plus bas : teinte ambre, ombres plus longues)
	GreatWall = profile({
		ClockTime = 17.0,
		Brightness = 2.7,
		Ambient = { 110, 108, 92 },
		OutdoorAmbient = { 156, 150, 128 },
		ColorShiftTop = { 255, 210, 160 },
		ColorShiftBottom = { 70, 70, 60 },
		Exposure = 0.1,
		Atmosphere = {
			Density = 0.34,
			Offset = 0.15,
			Color = { 210, 215, 200 },
			Decay = { 220, 160, 120 },
			Haze = 1.8,
			Glare = 0.15,
		},
		ColorCorrection = { Tint = { 255, 238, 218 }, Saturation = 0.16, Contrast = 0.07 },
		Sun = { Latitude = 40, Size = 20 }, -- fin d'apres-midi : soleil ambre plus large
		Bloom = { Intensity = 0.30, Size = 24, Threshold = 1.1 },
		SunRays = { Intensity = 0.06, Spread = 0.5 },
		Clouds = { Cover = 0.5, Density = 0.4, Color = { 255, 244, 232 } },
	}),
	-- EN SOMMEIL (profils gardes). Canyon rouge (Desert) : plein soleil, poussiere chaude
	Desert = profile({
		ClockTime = 14.5,
		Brightness = 3.0,
		Ambient = { 130, 95, 75 },
		OutdoorAmbient = { 175, 130, 100 },
		Atmosphere = {
			Density = 0.28,
			Offset = 0.30,
			Color = { 240, 190, 150 },
			Decay = { 230, 120, 80 },
			Haze = 1.8,
			Glare = 0.4,
		},
		ColorCorrection = { Tint = { 255, 225, 200 }, Saturation = 0.07, Contrast = 0.05 },
		Bloom = { Intensity = 0.30, Size = 22, Threshold = 1.1 },
	}),
	-- Canyon violet : crepuscule
	PurpleCanyon = profile({
		ClockTime = 18.8,
		Brightness = 2.2,
		Ambient = { 100, 80, 140 },
		OutdoorAmbient = { 130, 110, 170 },
		Atmosphere = {
			Density = 0.34,
			Offset = 0.20,
			Color = { 190, 160, 230 },
			Decay = { 150, 90, 200 },
			Haze = 1.8,
			Glare = 0.2,
		},
		ColorCorrection = { Tint = { 240, 225, 255 }, Saturation = 0.10, Contrast = 0.04 },
		Bloom = { Intensity = 0.40, Size = 28, Threshold = 1.0 },
	}),
	-- Neige : jour froid, brume bleutee
	Snow = profile({
		ClockTime = 10.0,
		Brightness = 2.8,
		Ambient = { 120, 135, 160 },
		OutdoorAmbient = { 160, 175, 200 },
		Atmosphere = {
			Density = 0.34,
			Offset = 0.0,
			Color = { 220, 235, 250 },
			Decay = { 180, 200, 230 },
			Haze = 1.8,
			Glare = 0,
		},
		ColorCorrection = { Tint = { 225, 240, 255 }, Saturation = 0.03, Contrast = 0.02 },
		Bloom = { Intensity = 0.35, Size = 24, Threshold = 1.0 },
	}),
}

-- Hub (zoo volant) : ciel bleu pastel de la reference (zoo_ref_titre.jpg), brume bleutee legere qui fond les nuages voxel
-- lointains, couleurs un peu plus saturees. Heure, luminosite et ambiance : celles du lieu si lisibles (BiomeLighting).
LightingProfiles.Hub = profile({
	ClockTime = 14.0,
	Brightness = 2.4,
	Ambient = { 130, 132, 142 },
	OutdoorAmbient = { 150, 156, 170 },
	Atmosphere = {
		Density = 0.22,
		Offset = 0.25,
		Color = { 172, 206, 240 },
		Decay = { 214, 228, 246 },
		Haze = 0.7,
		Glare = 0.1,
	},
	ColorCorrection = { Tint = { 255, 251, 245 }, Saturation = 0.12, Contrast = 0.03 },
	Bloom = { Intensity = 0.2, Size = 20, Threshold = 1.2 },
})

-- Duree de la transition entre deux biomes (secondes).
LightingProfiles.TransitionSeconds = 4

-- Profil d'une zone (nil si inconnue).
function LightingProfiles.forZone(zone: string)
	return LightingProfiles.Zones[zone]
end

-- Melange de deux profils (t de 0 a 1) : nombres et triplets RGB interpoles ; memes cles attendues des deux cotes.
function LightingProfiles.lerp(a, b, t: number)
	t = math.clamp(t, 0, 1)
	if type(a) == "number" and type(b) == "number" then
		return a + (b - a) * t
	end
	if type(a) == "table" and type(b) == "table" then
		local out = {}
		for k, av in pairs(a) do
			local bv = b[k]
			if bv == nil then
				out[k] = deepCopy(av)
			else
				out[k] = LightingProfiles.lerp(av, bv, t)
			end
		end
		for k, bv in pairs(b) do
			if a[k] == nil then
				out[k] = deepCopy(bv)
			end
		end
		return out
	end
	return deepCopy(b)
end

-- Variante mobile / faible qualite : pas de Bloom, pas de SunRays, pas de nuages (Atmosphere, ColorCorrection, teinte
-- solaire et exposition seules : aucun effet plein ecran en plus) ; ombres douces coupees (ShadowSoftness 0,
-- DeviceProfile.QUALITY.Low.SoftShadows = false : bord net, moins de filtrage sur les telephones d'entree de gamme).
function LightingProfiles.forQuality(p, mobile: boolean)
	local out = deepCopy(p)
	if mobile then
		out.ShadowSoftness = 0
		out.Bloom.Intensity = 0
		if out.SunRays then
			out.SunRays.Intensity = 0
		end
		if out.Clouds then
			out.Clouds.Cover = 0
			out.Clouds.Density = 0
		end
	end
	return out
end

-- Plafonds EN COURSE (retour Studio v80 : « au debut on voit rien, c'est flou ») : la camera de course regarde le sol de 50
-- (paysage) a 160 studs (portrait) ; une brume chaude (Density 0.26, Haze 1.2) + Bloom + teinte voilent la scene dans la couleur
-- de l'Atmosphere. En course : brume presque nulle, pas de Haze/Glare, pas de Bloom, correction neutre (jamais de contraste ni
-- de saturation negatifs, luminosite <= 0). Le hub garde son profil.
-- v95 (R10) : un soupcon de profondeur au loin (Density 0,06, Haze 0,2 : toujours sous les seuils de RenderDiag 0,1 / 0,5) ;
-- Bloom toujours coupe ; exposition et rayons de soleil plafonnes (jamais de voile clair).
LightingProfiles.RunCaps = {
	Density = 0.06,
	Haze = 0.2,
	Glare = 0,
	Bloom = 0,
	CCBrightnessMax = 0,
	CCContrastMin = 0,
	CCSaturationMin = 0,
	ExposureMax = 0.25,
	SunRaysMax = 0.08,
}

-- Profil applique pendant une course : copie du profil de zone avec les plafonds RunCaps (couleurs et soleil inchanges).
function LightingProfiles.forRun(p)
	local out = deepCopy(p)
	local caps = LightingProfiles.RunCaps
	local atm = out.Atmosphere
	if atm then
		atm.Density = math.min(atm.Density or 0, caps.Density)
		atm.Haze = math.min(atm.Haze or 0, caps.Haze)
		atm.Glare = math.min(atm.Glare or 0, caps.Glare)
	end
	if out.Bloom then
		out.Bloom.Intensity = math.min(out.Bloom.Intensity or 0, caps.Bloom)
	end
	out.Exposure = math.min(out.Exposure or 0, caps.ExposureMax)
	if out.SunRays then
		out.SunRays.Intensity = math.min(out.SunRays.Intensity or 0, caps.SunRaysMax)
	end
	local cc = out.ColorCorrection
	if cc then
		cc.Brightness = math.min(cc.Brightness or 0, caps.CCBrightnessMax)
		cc.Contrast = math.max(cc.Contrast or 0, caps.CCContrastMin)
		cc.Saturation = math.max(cc.Saturation or 0, caps.CCSaturationMin)
	end
	return out
end

-- Pas de lissage : avance `current` vers `target` d'une fraction dt / duree (retour : nouveau profil courant).
function LightingProfiles.step(current, target, dt: number, seconds: number?)
	local duration = seconds or LightingProfiles.TransitionSeconds
	local k = duration > 0 and math.clamp(dt / duration, 0, 1) or 1
	-- convergence exponentielle douce : la distance restante diminue de k * 3 (atteint ~95 % en `duration`)
	return LightingProfiles.lerp(current, target, math.clamp(k * 3, 0, 1))
end

return LightingProfiles
