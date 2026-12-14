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
	},
	corridor = { halfWidth = 8, clearance = 10 }, -- couloir de remontée : sol 10 studs sous la ligne (câble)
}
