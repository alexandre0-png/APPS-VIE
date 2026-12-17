--!strict
-- Piste du Chamois : piste rouge du secteur Mélèzes. Fichier GÉNÉRÉ par tools/gen_tracks_lot3.py (ne pas éditer à la main : régénérer).
-- Valeurs de gameplay (temps, médailles) recalées sur la simulation de glisse (tools/recalibrate_times.luau).
return {
	id = "rouge_chamois",
	name = "Piste du Chamois",
	nameKey = "track.rouge_chamois.name",
	difficulty = "red",
	sector = "melezes",
	loadAtStart = true,
	seed = 20260413,

	length = 1099, -- studs, départ → arrivée (validé contre la géométrie par tests/tracks.luau)
	drop = 220,
	avgTimeSec = 21,

	trace = {
		{ x = 3960, y = 700, z = 710 },
		{ x = 3960, y = 700, z = 770 },
		{ x = 3943, y = 680, z = 864 },
		{ x = 3907, y = 657, z = 957 },
		{ x = 3880, y = 632, z = 1051 },
		{ x = 3887, y = 608, z = 1145 },
		{ x = 3875, y = 588, z = 1238 },
		{ x = 3821, y = 570, z = 1332 },
		{ x = 3787, y = 546, z = 1425 },
		{ x = 3792, y = 521, z = 1519 },
		{ x = 3781, y = 501, z = 1613 },
		{ x = 3745, y = 488, z = 1706 },
		{ x = 3724, y = 480, z = 1800 },
		{ x = 3724, y = 480, z = 1860 },
		{ x = 3724, y = 482, z = 1910 },
	},
	start = { pointIndex = 2, halfWidth = 16 },
	finish = { pointIndex = 13, halfWidth = 30 },

	bounds = {
		pisteHalfWidth = 30,
		playableHalfWidth = 42,
		sideBank = 3,
		ridgeHeight = 30,
		ridgeRamp = 14,
		outOfBounds = "respawnLastCheckpoint",
	},

	minCheckpointGap = 60,
	checkpoints = {
		{ id = "cp1", s = 300, halfWidth = 34 },
		{ id = "cp2", s = 600, halfWidth = 34 },
		{ id = "cp3", s = 900, halfWidth = 34 },
	},

	features = {
		{ id = "jump1", kind = "tabletop", s = 480, rampLength = 18, tableLength = 14, landingLength = 28, height = 3.2, halfWidth = 9, taper = 8 },
		{ id = "jump2", kind = "tabletop", s = 900, rampLength = 18, tableLength = 14, landingLength = 28, height = 3.0, halfWidth = 9, taper = 8 },
	},
	zones = {},

	objectives = {
		{ id = "finish", kind = "finish" },
		{ id = "allCheckpoints", kind = "checkpoints" },
		{ id = "medal", kind = "time" },
	},
	medals = { gold = 20, silver = 24, bronze = 33 },
	reward = { key = "descent" },

	decor = { treeBandMin = 8, treeBandMax = 70, treeSpacing = 18, treeJitter = 6 },
}
