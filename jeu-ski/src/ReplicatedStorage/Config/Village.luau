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
			model = "Lodge_VIP",
			hub = "vip",
			dx = 150,
			dz = -110,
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
		{ id = "chalet_s2", name = "Chalet", model = "Chalet_C", dx = -30, dz = 150, size = { 56, 30, 40 }, yaw = 180 },
		{ id = "chalet_s3", name = "Chalet", model = "Chalet_A", dx = 60, dz = 150, size = { 40, 28, 32 }, yaw = 180 },
		{ id = "chalet_s4", name = "Chalet", model = "Chalet_B", dx = 140, dz = 150, size = { 32, 24, 28 }, yaw = 180 },
	},
	hubs = { office = true, rental = true, vip = true },
}
