--!strict
-- Config/FreestyleZones : zones de concours de freestyle (snowparks). FICHIER GÉNÉRÉ par tools/gen_freestyle_zones.luau (ne pas éditer ;
-- tests/freestyle_zones.luau vérifie la cohérence). Format de Competitions.Freestyle.Zones : { id, spawns = { {X,Y,Z} } } (+ trackId).
-- `id` = nom de la part taguée FreestyleZone (ParkBuilder) = contenu de récompense « snowpark:<id> ». Liste PURE (aucune fonction).
-- À brancher par Compétitions : Freestyle.Zones = require(script.Parent.FreestyleZones).
return {
	{
		id = "le_park",
		trackId = "snowpark_lepark",
		spawns = {
			{ X = 2810.6, Y = 584.2, Z = 1421.9 },
			{ X = 2804.6, Y = 584.2, Z = 1421.9 },
			{ X = 2798.6, Y = 584.2, Z = 1422.0 },
			{ X = 2792.6, Y = 584.2, Z = 1422.0 },
			{ X = 2786.6, Y = 584.2, Z = 1422.1 },
			{ X = 2780.6, Y = 584.2, Z = 1422.1 },
			{ X = 2774.6, Y = 584.2, Z = 1422.2 },
			{ X = 2768.6, Y = 584.2, Z = 1422.2 },
		},
	},
}
