--!strict
-- Descent/ExplorationPois : points d'intérêt à découvrir (récompense d'exploration unique par point, via Progression).
-- Positions : session Montagne (FICHIER GÉNÉRÉ par tools/gen_exploration.luau, sol réel du champ composite + 3 studs ; ne pas éditer à la main,
-- tests/exploration.luau vérifie la cohérence). Économie fixe seulement `value`.
-- Entrée : { id, nameKey, pos = { X, Y, Z } (studs), radius, value [0,1] (0 = 100 pièces, 1 = 300 pièces), sector? }.
local Exploration = {}

Exploration.DefaultRadius = 24 -- studs, découverte quand le joueur est à moins de ce rayon
Exploration.List = {
	{ id = "belvedere_prairie", nameKey = "poi.belvedere_prairie.name", pos = { X = 2545, Y = 239.2, Z = 2585 }, radius = 24, value = 0.15, sector = "debutant" },
	{ id = "clairiere_ecureuils", nameKey = "poi.clairiere_ecureuils.name", pos = { X = 2564, Y = 166.8, Z = 3109 }, radius = 24, value = 0.35, sector = "debutant" },
	{ id = "sentier_veillee", nameKey = "poi.sentier_veillee.name", pos = { X = 2940, Y = 127.0, Z = 3860 }, radius = 24, value = 0.20, sector = "debutant" },
	{ id = "sentier_nursery", nameKey = "poi.sentier_nursery.name", pos = { X = 2700, Y = 134.0, Z = 3880 }, radius = 24, value = 0.20, sector = "debutant" },
	{ id = "arene_neige", nameKey = "poi.arene_neige.name", pos = { X = 3800, Y = 123.0, Z = 3600 }, radius = 24, value = 0.30, sector = "village" },
	{ id = "gare_melezes", nameKey = "poi.gare_melezes.name", pos = { X = 3320, Y = 486.8, Z = 1900 }, radius = 24, value = 0.45, sector = "melezes" },
	{ id = "cachette_combe", nameKey = "poi.cachette_combe.name", pos = { X = 3487, Y = 548.8, Z = 1475 }, radius = 24, value = 0.75, sector = "melezes" },
	{ id = "sommet_melezes", nameKey = "poi.sommet_melezes.name", pos = { X = 3615, Y = 703.0, Z = 780 }, radius = 24, value = 0.70, sector = "melezes" },
	{ id = "refuge_sommet", nameKey = "poi.refuge_sommet.name", pos = { X = 3200, Y = 703.0, Z = 790 }, radius = 24, value = 0.55, sector = "melezes" },
	{ id = "belvedere_panorama", nameKey = "poi.belvedere_panorama.name", pos = { X = 3240, Y = 572.5, Z = 1381 }, radius = 24, value = 0.60, sector = "melezes" },
	{ id = "combe_secrete", nameKey = "poi.combe_secrete.name", pos = { X = 4113, Y = 548.2, Z = 1403 }, radius = 24, value = 0.90, sector = "face_est" },
	{ id = "lac_gele", nameKey = "poi.lac_gele.name", pos = { X = 3974, Y = 483.0, Z = 2024 }, radius = 24, value = 0.50, sector = "melezes" },
	{ id = "vallee_belvedere", nameKey = "poi.vallee_belvedere.name", pos = { X = 3250, Y = 281.2, Z = 2782 }, radius = 24, value = 0.60, sector = "melezes" },
} :: { { id: string, nameKey: string, pos: { X: number, Y: number, Z: number }, radius: number?, value: number, sector: string? } }

return Exploration
