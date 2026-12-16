-- Config/MapLayout : disposition de la carte plein écran (PAS de minimap). Coordonnées normalisées 0..1 (x vers la droite,
-- y vers le bas) sur l'image/le schéma de la station. Schéma : session Interface ; DONNÉES : session Montagne.
-- FICHIER GÉNÉRÉ par tools/gen_maplayout.luau à partir de Config/Tracks, Lifts, Village (ne pas éditer à la main ; tests/maplayout.luau
-- vérifie la cohérence). Seules les pistes et remontées OUVERTES (hors dev, `enabled`) figurent sur la carte : aucune zone inachevée.
--
-- TrackPaths[trackId]  = { {x, y}, ... }  tracé de la piste (>= 2 points), trackId de Config.Tracks.List
-- Lifts[i]             = { id, type, nameKey, from = {x,y}, to = {x,y} }   type ∈ Config.UI.LiftTypes
-- Pois[i]              = { id, type, nameKey, pos = {x,y} }                type ∈ Config.UI.PoiTypes
-- Zones[i]             = { id, nameKey, rect = { x, y, w, h } }            zone à découvrir (brouillard tant qu'inconnue)
-- World                = emprise monde (studs) couverte par la carte : x_norm = (X - minX) / (maxX - minX), y_norm = (Z - minZ) / (maxZ - minZ)
-- Les nameKey existent dans Config.Locale (LocaleUI + LocaleWorld, vérifié par tests/ui_locale.luau).

local MapLayout = {}

MapLayout.World = { minX = 2460, maxX = 3460, minZ = 2500, maxZ = 4040 }

MapLayout.TrackPaths = {
	-- Piste d'essai (développement) : tracé provisoire hors de l'emprise de la station.
	piste_test = { { 0.30, 0.15 }, { 0.38, 0.35 }, { 0.30, 0.55 }, { 0.42, 0.80 } },
	verte_ecureuils = {
		{ 0.1100, 0.0649 },
		{ 0.1108, 0.1100 },
		{ 0.1050, 0.1548 },
		{ 0.0877, 0.1983 },
		{ 0.0652, 0.2407 },
		{ 0.0586, 0.2854 },
		{ 0.0721, 0.3294 },
		{ 0.0781, 0.3739 },
		{ 0.0674, 0.4183 },
		{ 0.0473, 0.4614 },
		{ 0.0409, 0.5061 },
		{ 0.0400, 0.5195 },
	},
	verte_prairie = {
		{ 0.2250, 0.0714 },
		{ 0.2295, 0.1164 },
		{ 0.2289, 0.1614 },
		{ 0.2170, 0.2056 },
		{ 0.2006, 0.2492 },
		{ 0.2002, 0.2941 },
		{ 0.2168, 0.3376 },
		{ 0.2254, 0.3821 },
		{ 0.2195, 0.4268 },
		{ 0.2057, 0.4709 },
		{ 0.2049, 0.5159 },
		{ 0.2050, 0.5260 },
	},
	verte_sousbois = {
		{ 0.3400, 0.0779 },
		{ 0.3491, 0.1226 },
		{ 0.3532, 0.1675 },
		{ 0.3468, 0.2122 },
		{ 0.3365, 0.2565 },
		{ 0.3410, 0.3014 },
		{ 0.3606, 0.3444 },
		{ 0.3730, 0.3886 },
		{ 0.3724, 0.4335 },
		{ 0.3649, 0.4782 },
		{ 0.3692, 0.5231 },
		{ 0.3700, 0.5325 },
	},
	verte_retour = { { 0.2150, 0.6039 }, { 0.2829, 0.6149 }, { 0.3496, 0.6285 }, { 0.4154, 0.6439 }, { 0.4811, 0.6592 }, { 0.5350, 0.6669 } },
	verte_petitpas = { { 0.0800, 0.6623 }, { 0.0941, 0.7066 }, { 0.0871, 0.7517 }, { 0.0825, 0.7966 }, { 0.0950, 0.8312 } },
	verte_veillee = { { 0.3000, 0.7078 }, { 0.3185, 0.7515 }, { 0.3150, 0.7965 }, { 0.3092, 0.8417 }, { 0.3206, 0.8861 }, { 0.3300, 0.9091 } },
}

MapLayout.Lifts = {
	{ id = "tapis_flocon", type = "carpet", nameKey = "lift.tapis_flocon.name", from = { 0.3900, 0.9253 }, to = { 0.3900, 0.7208 } },
	{ id = "tapis_petitpas", type = "carpet", nameKey = "lift.tapis_petitpas.name", from = { 0.1750, 0.8409 }, to = { 0.1750, 0.6753 } },
	{ id = "teleski_ecureuils", type = "tbar", nameKey = "lift.teleski_ecureuils.name", from = { 0.4400, 0.5487 }, to = { 0.4000, 0.0519 } },
}

MapLayout.Pois = {
	{ id = "village", type = "village", nameKey = "map.poi.village.name", pos = { 0.7400, 0.7143 } },
	{ id = "vip", type = "lodge", nameKey = "map.poi.vip.name", pos = { 0.8900, 0.6429 } },
}

MapLayout.Zones = {
	{ id = "village", nameKey = "map.zone.village.name", rect = { x = 0.4900, y = 0.5844, w = 0.5000, h = 0.2597 } },
	{ id = "prairie", nameKey = "map.zone.prairie.name", rect = { x = 0.0250, y = 0.0260, w = 0.5700, h = 0.9545 } },
}

return MapLayout
