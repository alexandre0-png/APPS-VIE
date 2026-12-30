-- Sites d'exploration (source Montagne) : points d'intérêt hors de la ligne de descente, récompensés une fois (Économie : value 0..1).
-- kind = "area" (x, z du monde) ou "track" (piste, s, lateral : hors du ruban de piste, dans la zone jouable).
return {
	{ id = "belvedere_prairie", kind = "area", x = 2545, z = 2585, value = 0.15, sector = "debutant" },
	{ id = "clairiere_ecureuils", kind = "track", track = "verte_ecureuils", s = 520, lateral = -29, value = 0.35, sector = "debutant" },
	{ id = "sentier_veillee", kind = "area", x = 2940, z = 3860, value = 0.2, sector = "debutant" },
	{ id = "sentier_nursery", kind = "area", x = 2700, z = 3880, value = 0.2, sector = "debutant" },
	{ id = "arene_neige", kind = "area", x = 3800, z = 3600, value = 0.3, sector = "village" },
	{ id = "gare_melezes", kind = "area", x = 3320, z = 1900, value = 0.45, sector = "melezes" },
	{ id = "cachette_combe", kind = "track", track = "bleue_combe", s = 800, lateral = 30, value = 0.75, sector = "melezes" },
	{ id = "sommet_melezes", kind = "area", x = 3615, z = 780, value = 0.7, sector = "melezes" },
	{ id = "refuge_sommet", kind = "area", x = 3200, z = 790, value = 0.55, sector = "melezes" },
	{ id = "belvedere_panorama", kind = "track", track = "rouge_panorama", s = 640, lateral = -37, value = 0.6, sector = "melezes" },
	{ id = "combe_secrete", kind = "track", track = "freeride_combe", s = 700, lateral = 52, value = 0.9, sector = "face_est" },
	{ id = "lac_gele", kind = "area", x = 3974, z = 2024, value = 0.5, sector = "melezes" },
	{ id = "vallee_belvedere", kind = "track", track = "bleue_vallee", s = 1000, lateral = -31, value = 0.6, sector = "melezes" },
}
