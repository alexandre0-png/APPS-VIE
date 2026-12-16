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

MapLayout.World = { minX = 2460, maxX = 3920, minZ = 680, maxZ = 4040 }

MapLayout.TrackPaths = {
	-- Piste d'essai (développement) : tracé provisoire hors de l'emprise de la station.
	piste_test = { { 0.30, 0.15 }, { 0.38, 0.35 }, { 0.30, 0.55 }, { 0.42, 0.80 } },
	verte_ecureuils = {
		{ 0.0753, 0.5714 },
		{ 0.0759, 0.5921 },
		{ 0.0719, 0.6126 },
		{ 0.0600, 0.6325 },
		{ 0.0446, 0.6520 },
		{ 0.0401, 0.6725 },
		{ 0.0494, 0.6926 },
		{ 0.0535, 0.7130 },
		{ 0.0462, 0.7334 },
		{ 0.0324, 0.7531 },
		{ 0.0280, 0.7736 },
		{ 0.0274, 0.7798 },
	},
	verte_prairie = {
		{ 0.1541, 0.5744 },
		{ 0.1572, 0.5950 },
		{ 0.1568, 0.6156 },
		{ 0.1487, 0.6359 },
		{ 0.1374, 0.6559 },
		{ 0.1371, 0.6764 },
		{ 0.1485, 0.6964 },
		{ 0.1544, 0.7168 },
		{ 0.1503, 0.7373 },
		{ 0.1409, 0.7575 },
		{ 0.1403, 0.7781 },
		{ 0.1404, 0.7827 },
	},
	verte_sousbois = {
		{ 0.2329, 0.5774 },
		{ 0.2391, 0.5978 },
		{ 0.2419, 0.6184 },
		{ 0.2376, 0.6389 },
		{ 0.2305, 0.6592 },
		{ 0.2336, 0.6798 },
		{ 0.2470, 0.6995 },
		{ 0.2555, 0.7198 },
		{ 0.2551, 0.7403 },
		{ 0.2500, 0.7609 },
		{ 0.2529, 0.7814 },
		{ 0.2534, 0.7857 },
	},
	verte_retour = { { 0.1473, 0.8185 }, { 0.1937, 0.8235 }, { 0.2394, 0.8297 }, { 0.2845, 0.8368 }, { 0.3295, 0.8438 }, { 0.3664, 0.8473 } },
	verte_petitpas = { { 0.0548, 0.8452 }, { 0.0645, 0.8655 }, { 0.0597, 0.8862 }, { 0.0565, 0.9068 }, { 0.0651, 0.9226 } },
	verte_veillee = { { 0.2055, 0.8661 }, { 0.2181, 0.8861 }, { 0.2157, 0.9067 }, { 0.2118, 0.9274 }, { 0.2196, 0.9478 }, { 0.2260, 0.9583 } },
	bleue_meleze = {
		{ 0.6575, 0.0268 },
		{ 0.6558, 0.0472 },
		{ 0.6500, 0.0674 },
		{ 0.6355, 0.0868 },
		{ 0.6096, 0.1038 },
		{ 0.5901, 0.1224 },
		{ 0.5850, 0.1424 },
		{ 0.6042, 0.1610 },
		{ 0.6161, 0.1808 },
		{ 0.6085, 0.2005 },
		{ 0.5805, 0.2168 },
		{ 0.5538, 0.2336 },
		{ 0.5331, 0.2518 },
		{ 0.5352, 0.2721 },
		{ 0.5396, 0.2925 },
		{ 0.5360, 0.3127 },
		{ 0.5212, 0.3320 },
		{ 0.5206, 0.3333 },
	},
	bleue_cime = {
		{ 0.7466, 0.0268 },
		{ 0.7449, 0.0472 },
		{ 0.7390, 0.0674 },
		{ 0.7245, 0.0868 },
		{ 0.6987, 0.1038 },
		{ 0.6791, 0.1224 },
		{ 0.6741, 0.1424 },
		{ 0.6932, 0.1610 },
		{ 0.7051, 0.1808 },
		{ 0.6976, 0.2005 },
		{ 0.6695, 0.2168 },
		{ 0.6429, 0.2336 },
		{ 0.6221, 0.2518 },
		{ 0.6242, 0.2721 },
		{ 0.6286, 0.2925 },
		{ 0.6250, 0.3127 },
		{ 0.6102, 0.3320 },
		{ 0.6096, 0.3333 },
	},
	bleue_combe = {
		{ 0.8356, 0.0268 },
		{ 0.8339, 0.0472 },
		{ 0.8280, 0.0674 },
		{ 0.8136, 0.0868 },
		{ 0.7877, 0.1038 },
		{ 0.7682, 0.1224 },
		{ 0.7631, 0.1424 },
		{ 0.7823, 0.1610 },
		{ 0.7942, 0.1808 },
		{ 0.7866, 0.2005 },
		{ 0.7586, 0.2168 },
		{ 0.7319, 0.2336 },
		{ 0.7112, 0.2518 },
		{ 0.7132, 0.2721 },
		{ 0.7176, 0.2925 },
		{ 0.7141, 0.3127 },
		{ 0.6992, 0.3320 },
		{ 0.6986, 0.3333 },
	},
	bleue_vallee = {
		{ 0.7123, 0.3899 },
		{ 0.7167, 0.4101 },
		{ 0.7336, 0.4291 },
		{ 0.7541, 0.4475 },
		{ 0.7707, 0.4665 },
		{ 0.7731, 0.4866 },
		{ 0.7544, 0.5052 },
		{ 0.7242, 0.5208 },
		{ 0.6894, 0.5345 },
		{ 0.6520, 0.5468 },
		{ 0.6147, 0.5592 },
		{ 0.5782, 0.5720 },
		{ 0.5450, 0.5864 },
		{ 0.5199, 0.6035 },
		{ 0.5175, 0.6235 },
		{ 0.5385, 0.6416 },
		{ 0.5687, 0.6573 },
		{ 0.6025, 0.6713 },
		{ 0.6361, 0.6856 },
		{ 0.6672, 0.7009 },
		{ 0.6906, 0.7185 },
		{ 0.6960, 0.7385 },
		{ 0.6824, 0.7579 },
		{ 0.6595, 0.7757 },
		{ 0.6344, 0.7929 },
		{ 0.6131, 0.8110 },
		{ 0.6096, 0.8155 },
	},
	snowpark_lepark = {
		{ 0.2260, 0.2262 },
		{ 0.2293, 0.2466 },
		{ 0.2329, 0.2670 },
		{ 0.2321, 0.2874 },
		{ 0.2278, 0.3077 },
		{ 0.2254, 0.3281 },
		{ 0.2281, 0.3486 },
		{ 0.2316, 0.3689 },
		{ 0.2329, 0.3780 },
	},
}

MapLayout.Lifts = {
	{ id = "tapis_flocon", type = "carpet", nameKey = "lift.tapis_flocon.name", from = { 0.2671, 0.9658 }, to = { 0.2671, 0.8720 } },
	{ id = "tapis_petitpas", type = "carpet", nameKey = "lift.tapis_petitpas.name", from = { 0.1199, 0.9271 }, to = { 0.1199, 0.8512 } },
	{ id = "telecabine_village", type = "gondola", nameKey = "lift.telecabine_village.name", from = { 0.4726, 0.8393 }, to = { 0.4726, 0.3631 } },
	{ id = "telesiege_melezes", type = "chairlift", nameKey = "lift.telesiege_melezes.name", from = { 0.7603, 0.3705 }, to = { 0.9384, 0.0327 } },
	{ id = "telesiege_park", type = "chairlift", nameKey = "lift.telesiege_park.name", from = { 0.3014, 0.3914 }, to = { 0.2740, 0.2188 } },
	{ id = "teleski_ecureuils", type = "tbar", nameKey = "lift.teleski_ecureuils.name", from = { 0.3014, 0.7932 }, to = { 0.2740, 0.5655 } },
}

MapLayout.Pois = {
	{ id = "village", type = "village", nameKey = "map.poi.village.name", pos = { 0.5068, 0.8690 } },
	{ id = "vip", type = "lodge", nameKey = "map.poi.vip.name", pos = { 0.6096, 0.8363 } },
}

MapLayout.Zones = {
	{ id = "village", nameKey = "map.zone.village.name", rect = { x = 0.3356, y = 0.8095, w = 0.3425, h = 0.1190 } },
	{ id = "prairie", nameKey = "map.zone.prairie.name", rect = { x = 0.0171, y = 0.0149, w = 0.9760, h = 0.9762 } },
	{ id = "melezes", nameKey = "map.zone.melezes.name", rect = { x = 0.4178, y = 0.0089, w = 0.5616, h = 0.3854 } },
	{ id = "park", nameKey = "map.zone.park.name", rect = { x = 0.1712, y = 0.2009, w = 0.2055, h = 0.2039 } },
	{ id = "arene", nameKey = "map.zone.arene.name", rect = { x = 0.8425, y = 0.8423, w = 0.1507, h = 0.0536 } },
}

return MapLayout
