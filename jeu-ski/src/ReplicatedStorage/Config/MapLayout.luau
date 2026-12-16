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

MapLayout.World = { minX = 2460, maxX = 3920, minZ = 2500, maxZ = 4040 }

MapLayout.TrackPaths = {
	-- Piste d'essai (développement) : tracé provisoire hors de l'emprise de la station.
	piste_test = { { 0.30, 0.15 }, { 0.38, 0.35 }, { 0.30, 0.55 }, { 0.42, 0.80 } },
	verte_ecureuils = {
		{ 0.0753, 0.0649 },
		{ 0.0759, 0.1100 },
		{ 0.0719, 0.1548 },
		{ 0.0600, 0.1983 },
		{ 0.0446, 0.2407 },
		{ 0.0401, 0.2854 },
		{ 0.0494, 0.3294 },
		{ 0.0535, 0.3739 },
		{ 0.0462, 0.4183 },
		{ 0.0324, 0.4614 },
		{ 0.0280, 0.5061 },
		{ 0.0274, 0.5195 },
	},
	verte_prairie = {
		{ 0.1541, 0.0714 },
		{ 0.1572, 0.1164 },
		{ 0.1568, 0.1614 },
		{ 0.1487, 0.2056 },
		{ 0.1374, 0.2492 },
		{ 0.1371, 0.2941 },
		{ 0.1485, 0.3376 },
		{ 0.1544, 0.3821 },
		{ 0.1503, 0.4268 },
		{ 0.1409, 0.4709 },
		{ 0.1403, 0.5159 },
		{ 0.1404, 0.5260 },
	},
	verte_sousbois = {
		{ 0.2329, 0.0779 },
		{ 0.2391, 0.1226 },
		{ 0.2419, 0.1675 },
		{ 0.2376, 0.2122 },
		{ 0.2305, 0.2565 },
		{ 0.2336, 0.3014 },
		{ 0.2470, 0.3444 },
		{ 0.2555, 0.3886 },
		{ 0.2551, 0.4335 },
		{ 0.2500, 0.4782 },
		{ 0.2529, 0.5231 },
		{ 0.2534, 0.5325 },
	},
	verte_retour = { { 0.1473, 0.6039 }, { 0.1937, 0.6149 }, { 0.2394, 0.6285 }, { 0.2845, 0.6439 }, { 0.3295, 0.6592 }, { 0.3664, 0.6669 } },
	verte_petitpas = { { 0.0548, 0.6623 }, { 0.0645, 0.7066 }, { 0.0597, 0.7517 }, { 0.0565, 0.7966 }, { 0.0651, 0.8312 } },
	verte_veillee = { { 0.2055, 0.7078 }, { 0.2181, 0.7515 }, { 0.2157, 0.7965 }, { 0.2118, 0.8417 }, { 0.2196, 0.8861 }, { 0.2260, 0.9091 } },
}

MapLayout.Lifts = {
	{ id = "tapis_flocon", type = "carpet", nameKey = "lift.tapis_flocon.name", from = { 0.2671, 0.9253 }, to = { 0.2671, 0.7208 } },
	{ id = "tapis_petitpas", type = "carpet", nameKey = "lift.tapis_petitpas.name", from = { 0.1199, 0.8409 }, to = { 0.1199, 0.6753 } },
	{ id = "teleski_ecureuils", type = "tbar", nameKey = "lift.teleski_ecureuils.name", from = { 0.3014, 0.5487 }, to = { 0.2740, 0.0519 } },
}

MapLayout.Pois = {
	{ id = "village", type = "village", nameKey = "map.poi.village.name", pos = { 0.5068, 0.7143 } },
	{ id = "vip", type = "lodge", nameKey = "map.poi.vip.name", pos = { 0.6096, 0.6429 } },
}

MapLayout.Zones = {
	{ id = "village", nameKey = "map.zone.village.name", rect = { x = 0.3356, y = 0.5844, w = 0.3425, h = 0.2597 } },
	{ id = "prairie", nameKey = "map.zone.prairie.name", rect = { x = 0.0171, y = 0.0260, w = 0.9760, h = 0.9545 } },
	{ id = "arene", nameKey = "map.zone.arene.name", rect = { x = 0.8425, y = 0.6558, w = 0.1507, h = 0.1169 } },
}

return MapLayout
