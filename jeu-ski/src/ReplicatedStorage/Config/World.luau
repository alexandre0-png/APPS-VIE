--!strict
-- Config/World : plateaux plats du massif (aires de départ, plaines de base) et paramètres des couloirs de remontée.
-- Repère monde, studs. `y` = altitude du plateau. Chaque plateau est à l'altitude des pistes qui y débutent/finissent (testé).
return {
	plains = {
		{
			id = "prairie_sommet",
			name = "Départ de la Prairie",
			cx = 2700,
			cz = 2600,
			halfX = 170,
			halfZ = 45,
			y = 235,
		},
		{ id = "prairie_base", name = "Plaine des Écureuils", cx = 2700, cz = 3345, halfX = 215, halfZ = 45, y = 135 },
		{ id = "nursery_top", name = "Départ de la nursery", cx = 2585, cz = 3535, halfX = 65, halfZ = 32, y = 152 },
		{ id = "nursery_base", name = "Base de la nursery", cx = 2590, cz = 3805, halfX = 70, halfZ = 35, y = 132 },
		{ id = "veillee_top", name = "Départ de la Veillée", cx = 2800, cz = 3605, halfX = 80, halfZ = 30, y = 152 },
		{ id = "melezes_gare", name = "Gare intermédiaire des Mélèzes", cx = 3320, cz = 1900, halfX = 250, halfZ = 105, y = 480 },
		{ id = "melezes_sommet", name = "Sommet des Mélèzes", cx = 3640, cz = 780, halfX = 250, halfZ = 50, y = 700 },
		{ id = "park_sommet", name = "Départ du Park", cx = 2860, cz = 1400, halfX = 150, halfZ = 45, y = 580 },
		{ id = "park_base", name = "Base du Park", cx = 2880, cz = 1990, halfX = 110, halfZ = 50, y = 480 },
		{ id = "arene_neige", name = "Arène de neige", cx = 3800, cz = 3600, halfX = 110, halfZ = 90, y = 120 },
		{ id = "veillee_base", name = "Base de la Veillée", cx = 2800, cz = 3925, halfX = 70, halfZ = 35, y = 130 },
	},
	-- Sentiers piétons (polyligne {x,y,z}, demi-largeur jouable) : relient le village aux plaines de base non desservies par une piste de retour.
	-- Chaque extrémité est posée sur un plateau (même altitude) ; pente maximale 0,2 (testé).
	paths = {
		{ id = "sentier_veillee", name = "Sentier de la Veillée", halfWidth = 10, points = { { x = 3000, y = 120, z = 3790 }, { x = 2940, y = 124, z = 3860 }, { x = 2860, y = 130, z = 3925 } } },
		{ id = "sentier_nursery", name = "Sentier de la nursery", halfWidth = 10, points = { { x = 2735, y = 130, z = 3925 }, { x = 2700, y = 131, z = 3880 }, { x = 2655, y = 132, z = 3835 } } },
		{ id = "sentier_park", name = "Sentier du Park", halfWidth = 10, points = { { x = 3080, y = 480, z = 1900 }, { x = 3030, y = 480, z = 1945 }, { x = 2985, y = 480, z = 1960 } } },
		{ id = "sentier_arene", name = "Sentier de l'arène", halfWidth = 10, points = { { x = 3430, y = 120, z = 3620 }, { x = 3600, y = 120, z = 3610 }, { x = 3695, y = 120, z = 3600 } } },
	},
	corridor = { halfWidth = 8, clearance = 10 }, -- couloir de remontée : sol 10 studs sous la ligne (câble)
}
