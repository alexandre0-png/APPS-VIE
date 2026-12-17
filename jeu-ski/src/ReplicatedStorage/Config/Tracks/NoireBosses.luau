--!strict
-- Mur des Bosses : piste noire du secteur Mélèzes. Fichier GÉNÉRÉ par tools/gen_tracks_lot3.py (ne pas éditer à la main : régénérer).
-- Valeurs de gameplay (temps, médailles) recalées sur la simulation de glisse (tools/recalibrate_times.luau).
return {
	id = "noire_bosses",
	name = "Mur des Bosses",
	nameKey = "track.noire_bosses.name",
	difficulty = "black",
	sector = "aiguille",
	loadAtStart = true,
	seed = 20260414,
	groomed = false, -- neige non damée

	length = 1100, -- studs, départ → arrivée (validé contre la géométrie par tests/tracks.luau)
	drop = 220,
	avgTimeSec = 29,

	trace = {
		{ x = 4085, y = 700, z = 710 },
		{ x = 4085, y = 700, z = 770 },
		{ x = 4067, y = 693, z = 864 },
		{ x = 4034, y = 679, z = 957 },
		{ x = 4009, y = 644, z = 1051 },
		{ x = 4009, y = 608, z = 1145 },
		{ x = 3995, y = 591, z = 1238 },
		{ x = 3948, y = 576, z = 1332 },
		{ x = 3917, y = 540, z = 1425 },
		{ x = 3916, y = 503, z = 1519 },
		{ x = 3902, y = 487, z = 1613 },
		{ x = 3870, y = 483, z = 1706 },
		{ x = 3849, y = 480, z = 1800 },
		{ x = 3849, y = 480, z = 1860 },
		{ x = 3849, y = 482, z = 1910 },
	},
	start = { pointIndex = 2, halfWidth = 16 },
	finish = { pointIndex = 13, halfWidth = 24 },

	bounds = {
		pisteHalfWidth = 24,
		playableHalfWidth = 36,
		sideBank = 3,
		ridgeHeight = 30,
		ridgeRamp = 14,
		outOfBounds = "respawnLastCheckpoint",
	},

	minCheckpointGap = 60,
	checkpoints = {
		{ id = "cp1", s = 300, halfWidth = 28 },
		{ id = "cp2", s = 600, halfWidth = 28 },
		{ id = "cp3", s = 900, halfWidth = 28 },
	},

	features = {},
	zones = {
		{ id = "moguls1", kind = "moguls", s0 = 300, s1 = 450, lat0 = -20, lat1 = 8, roughness = 1.6 },
		{ id = "moguls2", kind = "moguls", s0 = 720, s1 = 860, lat0 = -8, lat1 = 20, roughness = 1.6 },
	},

	objectives = {
		{ id = "finish", kind = "finish" },
		{ id = "allCheckpoints", kind = "checkpoints" },
		{ id = "medal", kind = "time" },
	},
	medals = { gold = 27, silver = 33, bronze = 47 },
	reward = { key = "descent" },

	decor = { treeBandMin = 8, treeBandMax = 70, treeSpacing = 18, treeJitter = 6 },
}
