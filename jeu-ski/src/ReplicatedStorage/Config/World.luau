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
		-- Lac gelé en contrebas de l'arrivée de « Descente du Lac » : cuvette irrégulière sous une plaque de glace (Tracks/LandmarkBuilder).
		-- rx, rz : demi-axes ; depth : profondeur de la cuvette ; ice : niveau de la glace sous la neige du plateau.
		{ id = "lac_gele", name = "Lac gelé", cx = 3974, cz = 2078, halfX = 100, halfZ = 62, y = 480, lake = { rx = 79, rz = 46, depth = 5, ice = 1.1 } },
		{ id = "melezes_sommet", name = "Sommet des Mélèzes", cx = 3895, cz = 780, halfX = 765, halfZ = 50, y = 700 },
		{ id = "park_sommet", name = "Départ du Park", cx = 2860, cz = 1400, halfX = 150, halfZ = 45, y = 580 },
		{ id = "park_base", name = "Base du Park", cx = 2880, cz = 1990, halfX = 110, halfZ = 50, y = 480 },
		{ id = "arene_neige", name = "Arène de neige", cx = 3800, cz = 3600, halfX = 110, halfZ = 90, y = 120 },
		{ id = "veillee_base", name = "Base de la Veillée", cx = 2800, cz = 3925, halfX = 70, halfZ = 35, y = 130 },
	},
	-- Sentiers piétons (polyligne {x,y,z}, demi-largeur jouable) : village → plaines, remontées → départs. Pente et inclinaison testées
	-- (tests/acces_pied.luau : 15° au plus, limite de la marche skis aux pieds 16° à ski).
	-- `open` : le sentier rejoint ou traverse une piste. Il ouvre la bordure et le talus sur sa largeur, jamais le damé, et seulement avant le
	-- départ ou après l'arrivée (exception : `joins`, un seul bord de la piste de retour, large et presque plate).
	paths = {
		-- `ground` : sentiers du débutant, à pied de bout en bout (zones sans glisse) ; ils s'arrêtent au bord de la zone jouable d'une piste,
		-- le reste du chemin (`_bord`) reste skiable.
		{
			id = "sentier_veillee",
			name = "Sentier de la Veillée",
			halfWidth = 10,
			ground = true,
			open = true,
			points = { { x = 3000, y = 120, z = 3790 }, { x = 2940, y = 124, z = 3860 }, { x = 2860, y = 130, z = 3925 }, { x = 2836, y = 130, z = 3925 } },
		},
		{ id = "sentier_veillee_bord", name = "Sentier de la Veillée, traversée", halfWidth = 10, open = true, points = { { x = 2836, y = 130, z = 3925 }, { x = 2746, y = 130, z = 3925 } } },
		{
			id = "sentier_nursery",
			name = "Sentier de la nursery",
			halfWidth = 10,
			ground = true,
			open = true,
			points = { { x = 2746, y = 130, z = 3925 }, { x = 2735, y = 130, z = 3925 }, { x = 2700, y = 131, z = 3880 }, { x = 2655, y = 132, z = 3835 }, { x = 2637, y = 132, z = 3800 } },
		},
		-- Haut du tapis « Le Petit Pas » → départ de sa piste, et haut du tapis « Le Flocon » → départ de la Veillée.
		{
			id = "sentier_petitpas_haut",
			name = "Accès au départ du Petit Pas",
			halfWidth = 10,
			ground = true,
			open = true,
			points = { { x = 2618, y = 152, z = 3538 }, { x = 2600, y = 152, z = 3526 }, { x = 2586, y = 152, z = 3514 } },
		},
		{
			id = "sentier_petitpas_bord",
			name = "Départ du Petit Pas, bordure",
			halfWidth = 10,
			open = true,
			points = { { x = 2586, y = 152, z = 3514 }, { x = 2566, y = 152, z = 3494 }, { x = 2550, y = 152, z = 3490 } },
		},
		{
			id = "sentier_flocon_haut",
			name = "Accès au départ de la Veillée",
			halfWidth = 10,
			ground = true,
			open = true,
			points = { { x = 2832, y = 152, z = 3606 }, { x = 2820, y = 152, z = 3596 }, { x = 2806, y = 152, z = 3584 } },
		},
		{
			id = "sentier_flocon_bord",
			name = "Départ de la Veillée, bordure",
			halfWidth = 10,
			open = true,
			points = { { x = 2806, y = 152, z = 3584 }, { x = 2784, y = 152, z = 3562 }, { x = 2770, y = 152, z = 3560 } },
		},
		-- Téléski « Les Écureuils » : du village au bout de la piste de retour, puis de son bord nord à la plaine et au pied du téléski.
		{
			id = "sentier_retour_village",
			name = "Porte ouest du village",
			halfWidth = 10,
			open = true,
			points = { { x = 3134, y = 120, z = 3540 }, { x = 3092, y = 120, z = 3539 }, { x = 3056, y = 121, z = 3535 } },
		},
		{
			id = "sentier_ecureuils",
			name = "Sentier des Écureuils",
			halfWidth = 10,
			open = true,
			joins = "verte_retour",
			points = { { x = 2866, y = 128.1, z = 3486 }, { x = 2867, y = 128.5, z = 3462 }, { x = 2869, y = 135, z = 3384 }, { x = 2892, y = 135, z = 3360 } },
		},
		{
			id = "sentier_ecureuils_pistes",
			name = "Des pistes vertes au téléski",
			halfWidth = 10,
			open = true,
			points = { { x = 2500, y = 134.8, z = 3350 }, { x = 2830, y = 134.6, z = 3355 }, { x = 2894, y = 135, z = 3358 } },
		},
		{ id = "sentier_vallee_bas", name = "Arrivée de la Vallée au village", halfWidth = 10, open = true, points = { { x = 3330, y = 119.3, z = 3445 }, { x = 3286, y = 120, z = 3450 } } },
		-- Hauts de remontée → départs de piste, par l'aire de départ (avant la ligne) : chaque piste traversée ajoutait un mur de 9 à 11 studs.
		{
			id = "sentier_prairie_haut",
			name = "Accès aux départs de la Prairie",
			halfWidth = 10,
			open = true,
			points = { { x = 2850, y = 235, z = 2570 }, { x = 2570, y = 235.4, z = 2570 } },
		},
		{
			id = "sentier_melezes_ouest",
			name = "Accès aux départs ouest des Mélèzes",
			halfWidth = 10,
			open = true,
			points = { { x = 3828, y = 700, z = 768 }, { x = 3808, y = 700.4, z = 748 }, { x = 3680, y = 700.7, z = 748 }, { x = 3285, y = 700.7, z = 748 } },
		},
		{
			id = "sentier_melezes_est",
			name = "Accès aux départs est des Mélèzes",
			halfWidth = 10,
			open = true,
			points = { { x = 3832, y = 700, z = 768 }, { x = 3852, y = 700.4, z = 748 }, { x = 3960, y = 700.7, z = 748 }, { x = 4210, y = 700.6, z = 748 }, { x = 4585, y = 700.3, z = 748 } },
		},
		{
			id = "sentier_park_haut",
			name = "Accès au départ du Park",
			halfWidth = 10,
			open = true,
			points = { { x = 2850, y = 580, z = 1410 }, { x = 2826, y = 580.6, z = 1410 }, { x = 2790, y = 580.6, z = 1410 } },
		},
		-- Plaine de la gare des Mélèzes : arrivées de piste et gare de la télécabine → télésièges, par les plats d'arrivée (après la ligne).
		{
			id = "sentier_gare_ouest",
			name = "Arrivées ouest des Mélèzes",
			halfWidth = 10,
			open = true,
			points = { { x = 3085, y = 479.7, z = 1845 }, { x = 3480, y = 479.7, z = 1845 }, { x = 3524, y = 480, z = 1872 }, { x = 3558, y = 480, z = 1930 } },
		},
		{
			id = "sentier_gare_est",
			name = "Arrivées est des Mélèzes",
			halfWidth = 10,
			open = true,
			points = { { x = 3582, y = 480, z = 1932 }, { x = 3640, y = 480, z = 1890 }, { x = 3724, y = 479.8, z = 1845 }, { x = 4349, y = 479.8, z = 1845 } },
		},
		{ id = "sentier_telecabine_haut", name = "Sortie de la télécabine", halfWidth = 10, open = true, points = { { x = 3150, y = 480, z = 1884 }, { x = 3150, y = 479.7, z = 1845 } } },
		{ id = "sentier_vallee_haut", name = "Accès au départ de la Vallée", halfWidth = 10, open = true, points = { { x = 3556, y = 480, z = 1938 }, { x = 3500, y = 480.7, z = 1966 } } },
		{
			id = "sentier_park_pistes",
			name = "De la gare des Mélèzes au Park",
			halfWidth = 10,
			open = true,
			points = { { x = 3085, y = 479.7, z = 1845 }, { x = 3026, y = 480, z = 1872 }, { x = 3022, y = 480, z = 1990 } },
		},
		{ id = "sentier_park_bas", name = "Arrivée du Park au télésiège", halfWidth = 10, open = true, points = { { x = 2800, y = 479.5, z = 1990 }, { x = 2892, y = 480, z = 1998 } } },
		{ id = "sentier_park", name = "Sentier du Park", halfWidth = 10, open = true, points = { { x = 3100, y = 480, z = 1985 }, { x = 3045, y = 480, z = 1992 }, { x = 2985, y = 480, z = 1990 } } },
		{ id = "sentier_arene", name = "Sentier de l'arène", halfWidth = 10, points = { { x = 3430, y = 120, z = 3620 }, { x = 3600, y = 120, z = 3610 }, { x = 3695, y = 120, z = 3600 } } },
	},
	corridor = { halfWidth = 8, clearance = 10 }, -- couloir de remontée : sol 10 studs sous la ligne (câble)
}
