--!strict
-- Config/Village : plateau du village central et implantation des bâtiments (placeholders ; modèles Blender à venir via ModelName).
-- Repère monde, studs. Les offsets (dx, dz) sont relatifs au centre ; size = {largeur x, hauteur, profondeur z}, yaw en degrés.
return {
	id = "village",
	center = { x = 3200, y = 120, z = 3600 },
	halfSize = { x = 250, z = 200 }, -- plateau plat 500 × 400
	basin = { ramp = 60, ridgeHeight = 45, slope = 0.25 }, -- cuvette : crête infranchissable tout autour (aucune zone inachevée accessible)
	seed = 20260102,

	plaza = { dx = 0, dz = 20, sizeX = 130, sizeZ = 100 },
	spawn = { dx = 0, dz = 50 }, -- dans la place ; la couche Technique décide de l'usage (SpawnLocation fournie en repli)

	-- Gare basse de la télécabine : doit coïncider avec Config/Lifts.telecabine_village.bottom (testé).
	gondolaStation = { liftId = "telecabine_village", dx = -50, dz = -100, sizeX = 70, sizeZ = 40 },

	-- Couloir ouest (dz -90..-30 environ) laissé libre : la piste verte_retour entre dans le village par là.
	-- hub : point d'entrée pour l'interface (office des pistes, location, boutique). Pas d'achat ni d'économie ici.
	buildings = {
		{
			id = "office",
			name = "Office des pistes",
			model = "Office_Pistes",
			hub = "office",
			dx = -115,
			dz = -20,
			size = { 60, 30, 44 },
			yaw = 0,
		},
		{
			id = "rental",
			name = "Location de matériel",
			model = "Shop_Rental",
			hub = "rental",
			dx = 115,
			dz = -20,
			size = { 60, 30, 44 },
			yaw = 0,
		},
		{
			id = "lodge",
			name = "Salon VIP",
			-- Salon creux construit par VillageBuilder (intérieur accessible, accès réservé Station VIP côté serveur) : pas de `model`
			-- (le modèle plein Lodge_VIP boucherait l'intérieur) ; `skin` = modèle de l'extérieur seul, posé autour des murs.
			lounge = true,
			skin = "Salon_VIP",
			hub = "vip",
			dx = 200, -- à l'est de l'arrivée de la Vallée (ligne d'arrivée : dx 128 à 172), baie vitrée côté montagne
			dz = -130,
			size = { 60, 30, 44 },
			yaw = 0,
		},
		{
			id = "chalet_w1",
			name = "Chalet",
			model = "Chalet_A",
			dx = -190,
			dz = -150,
			size = { 40, 28, 32 },
			yaw = 90,
		},
		{ id = "chalet_w3", name = "Chalet", model = "Chalet_C", dx = -190, dz = 0, size = { 56, 30, 40 }, yaw = 90 },
		{ id = "chalet_w4", name = "Chalet", model = "Chalet_A", dx = -190, dz = 60, size = { 40, 28, 32 }, yaw = 90 },
		{ id = "chalet_e1", name = "Chalet", model = "Chalet_B", dx = 190, dz = -40, size = { 32, 24, 28 }, yaw = -90 },
		{ id = "chalet_e2", name = "Chalet", model = "Chalet_C", dx = 190, dz = 20, size = { 56, 30, 40 }, yaw = -90 },
		{ id = "chalet_e3", name = "Chalet", model = "Chalet_A", dx = 190, dz = 80, size = { 40, 28, 32 }, yaw = -90 },
		{
			id = "chalet_s1",
			name = "Chalet",
			model = "Chalet_B",
			dx = -120,
			dz = 150,
			size = { 32, 24, 28 },
			yaw = 180,
		},
		{ id = "chalet_s3", name = "Chalet", model = "Chalet_A", dx = 60, dz = 150, size = { 40, 28, 32 }, yaw = 180 },
	},
	hubs = { office = true, rental = true, vip = true },

	-- « Monde vivant » : rues axe-alignées (offsets du centre). `a`..`b` : bornes le long de l'axe, `at` : coordonnée fixe, width en studs.
	-- axis "x" : la rue court le long de X à z = at ; axis "z" : le long de Z à x = at. Dallage posé au niveau du plateau (déneigé).
	streets = {
		{ id = "rue_principale", axis = "x", at = 100, a = -165, b = 165, width = 18 },
		{ id = "ruelle_ouest", axis = "z", at = -110, a = 8, b = 91, width = 12 },
		{ id = "ruelle_est", axis = "z", at = 110, a = 8, b = 91, width = 12 },
		{ id = "avenue", axis = "z", at = 0, a = 70, b = 91, width = 16 },
		{ id = "promenade", axis = "x", at = -65, a = -20, b = 107, width = 14 }, -- au-delà, la piste de la Vallée recouvrait les pavés (1,5 à 4 studs)
		{ id = "allee_nord", axis = "z", at = 0, a = -124, b = -30, width = 14 },
	},
	-- Structures ajoutées par quartier (faces = rue ou « plaza » : le lacet est calculé et arrondi au quart de tour ; porte vers la cible).
	-- Centre : hôtels, restaurants, boutiques ; périphérie : chalets et mazots ; front de neige : école, garderie, patinoire ; nord : remisage.
	districts = {
		{ id = "centre", color = { 196, 160, 120 } },
		{ id = "peripherie", color = { 120, 88, 60 } },
		{ id = "front_neige", color = { 150, 150, 160 } },
	},
	extra = {
		-- Hôtels et restaurants le long des ruelles.
		{ id = "hotel_a", name = "Hôtel des Cimes", model = "Hotel_A", kind = "hotel", district = "centre", dx = -140, dz = 43.5, size = { 70.5, 53.8, 45 }, faces = "ruelle_ouest" },
		{ id = "hotel_b", name = "Hôtel du Glacier", model = "Hotel_B", kind = "hotel", district = "centre", dx = 142, dz = 43.5, size = { 71, 44.9, 41.1 }, faces = "ruelle_est" },
		-- Boutiques entre les ruelles et la place.
		{ id = "boutique_w1", name = "Boutique", model = "Boutique_A", kind = "shop", district = "centre", dx = -88, dz = 30, size = { 22, 18, 24 }, faces = "ruelle_ouest" },
		{ id = "boutique_w2", name = "Boutique", model = "Boutique_B", kind = "shop", district = "centre", dx = -88, dz = 62, size = { 22, 18, 24 }, faces = "ruelle_ouest" },
		{ id = "boutique_e1", name = "Boutique", model = "Boutique_B", kind = "shop", district = "centre", dx = 88, dz = 30, size = { 22, 18, 24 }, faces = "ruelle_est" },
		{ id = "boutique_e2", name = "Boutique", model = "Boutique_A", kind = "shop", district = "centre", dx = 88, dz = 62, size = { 22, 18, 24 }, faces = "ruelle_est" },
		{
			id = "resto_s1",
			name = "Restaurant La Terrasse",
			model = "Restaurant_Terrasse",
			kind = "restaurant",
			district = "centre",
			dx = -30,
			dz = 152,
			size = { 53.5, 28.4, 45.2 },
			faces = "rue_principale",
		},
		{
			id = "resto_s2",
			name = "Restaurant Le Fournil",
			model = "Restaurant_Terrasse",
			kind = "restaurant",
			district = "centre",
			dx = 142,
			dz = 152,
			size = { 53.5, 28.4, 45.2 },
			faces = "rue_principale",
		},
		{ id = "chalet_w5", name = "Chalet", model = "Chalet_A", kind = "chalet", district = "peripherie", dx = -190, dz = 110, size = { 40, 28, 32 }, faces = "rue_principale" },
		{ id = "mazot_n1", name = "Mazot", model = "Mazot_B", kind = "mazot", district = "peripherie", dx = -45, dz = -150, size = { 15, 16.7, 14.9 }, yaw = 90, path = false },
		{ id = "mazot_n2", name = "Mazot", model = "Mazot_A", kind = "mazot", district = "peripherie", dx = 45, dz = -150, size = { 18, 16.6, 16.9 }, yaw = -90, path = false },
		-- Rangée sud : chalets et mazots le long de la rue principale.
		{ id = "chalet_s0", name = "Chalet", model = "Chalet_B", kind = "chalet", district = "peripherie", dx = -190, dz = 150, size = { 32, 24, 28 }, faces = "rue_principale", path = false },
		{ id = "chalet_s5", name = "Chalet", model = "Chalet_B", kind = "chalet", district = "peripherie", dx = 200, dz = 150, size = { 32, 24, 28 }, faces = "rue_principale" },
		{ id = "mazot_s1", name = "Mazot", model = "Mazot_A", kind = "mazot", district = "peripherie", dx = -81, dz = 150, size = { 18, 16.6, 16.9 }, faces = "rue_principale" },
		{ id = "mazot_s2", name = "Mazot", model = "Mazot_B", kind = "mazot", district = "peripherie", dx = 19, dz = 150, size = { 15, 16.7, 14.9 }, faces = "rue_principale" },
		{ id = "mazot_s3", name = "Mazot", model = "Mazot_A", kind = "mazot", district = "peripherie", dx = 95, dz = 150, size = { 18, 16.6, 16.9 }, faces = "rue_principale" },
		-- Front de neige (nord de la promenade) : école de ski, garderie, remisage des dameuses, patinoire.
		{ id = "ecole_ski", name = "École de ski", model = "Ecole_Ski", kind = "school", district = "front_neige", dx = 55, dz = -96, size = { 45.4, 25.2, 36.1 }, faces = "promenade" },
		{ id = "garderie", name = "Garderie", model = "Garderie", kind = "nursery", district = "front_neige", dx = 100, dz = -94, size = { 26, 20, 26 }, faces = "promenade" },
		{ id = "remisage", name = "Remisage des dameuses", model = "Remisage_Dameuses", kind = "garage", district = "front_neige", dx = -85, dz = -155, size = { 44, 18, 30 }, yaw = 90, path = false },
		{ id = "mairie", name = "Maison du village", model = "Chalet_C", kind = "chalet", district = "centre", dx = 0, dz = -150, size = { 56, 30, 40 }, faces = "allee_nord" },
		{ id = "chalet_e0", name = "Chalet", model = "Chalet_B", kind = "chalet", district = "peripherie", dx = 200, dz = -80, size = { 32, 24, 28 }, yaw = -90, path = false },
	},
	-- Sapins plantés (jardinière de pierre sur la place) et guirlandes lumineuses : polylignes de mâts, ampoules allumées la nuit (NightLights).
	-- Offsets du centre ; hors des rues, de la fontaine et du chemin des débutants (tests/village.luau).
	plantings = {
		{ model = "Tree_Spruce_F", dx = 32, dz = -14, planter = true },
		{ model = "Tree_Spruce_E", dx = -50, dz = -16, planter = true },
		{ model = "Tree_Spruce_E", dx = -50, dz = 56, planter = true },
		{ model = "Tree_Spruce_E", dx = 50, dz = 56, planter = true },
		{ model = "Tree_Spruce_D", dx = -152, dz = -66 },
		{ model = "Tree_Spruce_E", dx = -138, dz = -76 },
		{ model = "Tree_Fir_A", dx = -160, dz = 118 },
		{ model = "Tree_Spruce_E", dx = -152, dz = 128 },
		{ model = "Tree_Spruce_D", dx = 38, dz = 122 },
		{ model = "Tree_Spruce_E", dx = 104, dz = 124 },
		{ model = "Tree_Fir_A", dx = 42, dz = -132 },
	},
	garlands = {
		{ height = 13, closed = true, points = { { -63, -28 }, { 0, -28 }, { 63, -28 }, { 63, 20 }, { 63, 68 }, { 12, 68 }, { -12, 68 }, { -63, 68 }, { -63, 20 } } },
	},
	-- Surfaces planes sans bâtiment (pas de collision de bâtiment ; décor plat) : patinoire et parking.
	flats = {
		{ id = "patinoire", kind = "rink", dx = 87, dz = -160, size = { 52, 1, 36 }, name = "Patinoire", gate = { at = -6, width = 7 } },
	},

	-- Signalétique d'orientation (offsets du centre ; `y` = altitude du sol hors plateau). `from` : point d'où l'on lit le panneau (la face
	-- le regarde) ; `to` : direction à suivre. La flèche est CALCULÉE (VillageKit.arrow) : elle ne peut pas être fausse.
	-- `lift` : niveau d'accès réel de la remontée, écrit dans le sous-titre ({n}).
	signs = {
		{ id = "sign_beginner_plaza", dx = -16, dz = 30, from = { 0, 50 }, to = { -152, 100 }, key = "sign.beginners", subKey = "sign.beginners.both" },
		{ id = "sign_beginner_south", dx = -165, dz = 172, from = { -152, 120 }, to = { -200, 190 }, key = "sign.beginners", subKey = "lift.tapis_petitpas.name" },
		{ id = "sign_beginner_west", dx = -196, dz = -48, from = { -120, -48 }, to = { -285, -88 }, key = "sign.beginners", subKey = "lift.teleski_ecureuils.name" },
		{ id = "sign_beginner_fork", dx = -334, dz = 336, y = 130.5, from = { -280, 276 }, to = { -410, 325 }, key = "sign.beginners", subKey = "lift.tapis_petitpas.name" },
		{ id = "sign_gondola", dx = -45, dz = -35, from = { 0, 50 }, to = { -50, -100 }, key = "sign.gondola", subKey = "sign.level", lift = "telecabine_village" },
		{ id = "sign_office", dx = -58, dz = 8, from = { 0, 50 }, to = { -115, -20 }, key = "sign.office" },
		{ id = "sign_rental", dx = 58, dz = 8, from = { 0, 50 }, to = { 115, -20 }, key = "sign.rental" },
		{ id = "sign_vip", dx = 62, dz = -45, from = { 0, 50 }, to = { 200, -100 }, key = "sign.vip" },
	},
	-- Chemin à pied de l'apparition au pied du tapis « Le Petit Pas » (coordonnées monde) : rue principale, sortie sud-ouest, sentiers de
	-- la Veillée et de la nursery. Suivi par le repère du débutant (Shared/UI/GuideModel) ; pentes et bâtiments vérifiés par tests/onboarding.
	beginnerRoute = {
		liftId = "tapis_petitpas",
		points = {
			{ 3200, 3650 },
			{ 3185, 3700 },
			{ 3048, 3700 },
			{ 3042, 3775 },
			{ 3000, 3790 },
			{ 2940, 3860 },
			{ 2866, 3920 },
			{ 2836, 3925 },
			{ 2746, 3925 },
			{ 2735, 3923 },
			{ 2700, 3880 },
			{ 2655, 3835 },
			{ 2637, 3800 },
		},
	},
}
