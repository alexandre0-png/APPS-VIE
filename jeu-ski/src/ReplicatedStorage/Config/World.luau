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
		{ id = "melezes_gare", name = "Gare intermédiaire des Mélèzes", cx = 3703, cz = 1900, halfX = 708, halfZ = 105, y = 480 },
		{ id = "melezes_sommet", name = "Sommet des Mélèzes", cx = 3895, cz = 780, halfX = 765, halfZ = 50, y = 700 },
		{ id = "park_sommet", name = "Départ du Park", cx = 2860, cz = 1400, halfX = 150, halfZ = 45, y = 580 },
		{ id = "park_base", name = "Base du Park", cx = 2880, cz = 1990, halfX = 110, halfZ = 50, y = 480 },
		{ id = "arene_neige", name = "Arène de neige", cx = 3800, cz = 3600, halfX = 110, halfZ = 90, y = 120 },
		{ id = "veillee_base", name = "Base de la Veillée", cx = 2800, cz = 3925, halfX = 70, halfZ = 35, y = 130 },
	},
	-- Sentiers piétons (polyligne {x,y,z}, demi-largeur jouable) : relient le village aux plaines de base non desservies par une piste de retour.
	-- Chaque extrémité est posée sur un plateau (même altitude) ; pente maximale 0,2 (testé).
	paths = {
		-- `ground` : les deux premiers sentiers percent le talus de part et d'autre de l'arrivée de la Veillée (un rempart de 10 studs
		-- coupait la marche du débutant entre la base du Flocon et le tapis « Le Petit Pas ») ; ils s'arrêtent au bord de la zone jouable
		-- de la piste, qui reste exacte. Le sentier de la nursery va jusqu'au pied du tapis.
		{
			id = "sentier_veillee",
			name = "Sentier de la Veillée",
			halfWidth = 10,
			ground = true,
			points = { { x = 3000, y = 120, z = 3790 }, { x = 2940, y = 124, z = 3860 }, { x = 2860, y = 130, z = 3925 }, { x = 2836, y = 130, z = 3925 } },
		},
		{
			id = "sentier_nursery",
			name = "Sentier de la nursery",
			halfWidth = 10,
			ground = true,
			points = { { x = 2746, y = 130, z = 3925 }, { x = 2735, y = 130, z = 3925 }, { x = 2700, y = 131, z = 3880 }, { x = 2655, y = 132, z = 3835 }, { x = 2637, y = 132, z = 3800 } },
		},
		-- Haut du tapis « Le Petit Pas » → départ de sa piste, et haut du tapis « Le Flocon » → départ de la Veillée : un talus de 9 studs
		-- séparait l'arrivée du tapis de la piste ; à skis, le débutant y restait bloqué.
		{
			id = "sentier_petitpas_haut",
			name = "Accès au départ du Petit Pas",
			halfWidth = 10,
			ground = true,
			points = { { x = 2618, y = 152, z = 3538 }, { x = 2600, y = 152, z = 3530 }, { x = 2586, y = 152, z = 3522 } },
		},
		{
			id = "sentier_flocon_haut",
			name = "Accès au départ de la Veillée",
			halfWidth = 10,
			ground = true,
			points = { { x = 2832, y = 152, z = 3606 }, { x = 2820, y = 152, z = 3602 }, { x = 2806, y = 152, z = 3594 } },
		},
		{ id = "sentier_park", name = "Sentier du Park", halfWidth = 10, points = { { x = 3100, y = 480, z = 1985 }, { x = 3045, y = 480, z = 1992 }, { x = 2985, y = 480, z = 1990 } } },
		{ id = "sentier_arene", name = "Sentier de l'arène", halfWidth = 10, points = { { x = 3430, y = 120, z = 3620 }, { x = 3600, y = 120, z = 3610 }, { x = 3695, y = 120, z = 3600 } } },
	},
	corridor = { halfWidth = 8, clearance = 10 }, -- couloir de remontée : sol 10 studs sous la ligne (câble)
}
