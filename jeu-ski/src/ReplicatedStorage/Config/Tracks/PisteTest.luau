--!strict
-- Piste d'essai du prototype de glisse (P0). Bleue, ~1,2 k studs, pente régulière, 4 virages, 1 bosse, 1 saut, 1 zone de neige profonde.
-- DEV UNIQUEMENT : devOnly = true → jamais exposée dans une build joueur (pas de zone inachevée accessible).
-- Valeurs de gameplay (temps, médailles, intensité de la neige profonde) = point de départ, à recaler après le prototype de glisse.
return {
	id = "piste_test",
	name = "Piste d'essai",
	nameKey = "track.piste_test.name",
	difficulty = "blue",
	devOnly = true,
	loadAtStart = true,
	seed = 20260101,

	-- Mesures (validées contre la géométrie par tests/tracks.luau, tolérance 2 %).
	length = 1209, -- studs, départ → arrivée le long de l'axe
	drop = 206, -- studs
	avgTimeSec = 27, -- recalé sur la simulation de glisse (tools/banc_pistes.luau : moyenne ski/snowboard)

	-- Axe : points de contrôle {x,y,z}, spline Catmull-Rom. Le sens de la descente est +z.
	-- [1] aire de départ (plate) · [2] LIGNE DE DÉPART · [3..13] descente · [14] LIGNE D'ARRIVÉE · [15] run-out plat · [16] contre-pente.
	trace = {
		{ x = 0, y = 300, z = -60 },
		{ x = 0, y = 300, z = 0 },
		{ x = 0, y = 291, z = 90 },
		{ x = 35, y = 270, z = 190 },
		{ x = 75, y = 247, z = 290 },
		{ x = 60, y = 224, z = 390 },
		{ x = 5, y = 204, z = 480 },
		{ x = -45, y = 186, z = 570 },
		{ x = -40, y = 170, z = 660 },
		{ x = 0, y = 152, z = 750 },
		{ x = 10, y = 133, z = 850 },
		{ x = -10, y = 117, z = 950 },
		{ x = -30, y = 104, z = 1040 },
		{ x = -30, y = 94, z = 1130 },
		{ x = -30, y = 94, z = 1190 },
		{ x = -30, y = 98, z = 1240 },
	},
	start = { pointIndex = 2, halfWidth = 14 },
	finish = { pointIndex = 14, halfWidth = 20 },

	-- Limites (studs, distance à l'axe) : piste damée → bord adouci (sideBank) → limite jouable → crête infranchissable (ridge).
	bounds = {
		pisteHalfWidth = 22,
		playableHalfWidth = 34,
		sideBank = 3,
		ridgeHeight = 30,
		ridgeRamp = 14,
		outOfBounds = "respawnLastCheckpoint", -- décision serveur (voir INTERFACES.md)
	},

	-- Points de contrôle (ordre obligatoire, s croissant). Le dernier doit être à >= minCheckpointGap de l'arrivée.
	minCheckpointGap = 60,
	checkpoints = {
		{ id = "cp1", s = 280, halfWidth = 26 },
		{ id = "cp2", s = 440, halfWidth = 26 },
		{ id = "cp3", s = 700, halfWidth = 26 },
		{ id = "cp4", s = 930, halfWidth = 26 },
	},

	-- Reliefs (s en studs depuis le départ). Ligne de contournement conservée de chaque côté.
	features = {
		{ id = "bump1", kind = "bump", s = 160, length = 22, height = 2.5, halfWidth = 12, taper = 6 },
		{
			id = "jump1",
			kind = "tabletop",
			s = 480,
			rampLength = 18,
			tableLength = 14,
			landingLength = 28,
			height = 3.5,
			halfWidth = 8,
			taper = 6,
		},
	},

	-- Zones à comportement spécial (consommées par la Glisse ; `intensity` 0..1 est un point de départ).
	-- lat > 0 = droite dans le sens de la descente.
	zones = {
		{
			id = "powder1",
			kind = "deepSnow",
			s0 = 960,
			s1 = 1050,
			lat0 = 4,
			lat1 = 20,
			depth = 1.2,
			intensity = 0.6,
			roughness = 0.8,
		},
	},

	-- Objectifs (identifiants pour Missions/Compétitions ; pas de valeurs économiques ici).
	objectives = {
		{ id = "finish", kind = "finish" },
		{ id = "allCheckpoints", kind = "checkpoints" },
		{ id = "medal", kind = "time" }, -- seuils dans `medals`
	},
	medals = { gold = 26, silver = 31, bronze = 43 }, -- or = ski simulé + 5 %, argent = moyenne + 15 %, bronze = moyenne + 60 %

	-- Récompense : seule la clé est ici ; la valeur vit dans Config/Rewards (Économie), versée via Economy.grant (Technique).
	reward = { key = "descent" },

	decor = { treeBandMin = 8, treeBandMax = 70, treeSpacing = 16, treeJitter = 6 },
}
