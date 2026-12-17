--!strict
-- Panorama des Mélèzes : piste rouge du secteur Mélèzes. Fichier GÉNÉRÉ par tools/gen_tracks_lot3.py (ne pas éditer à la main : régénérer).
-- Valeurs de gameplay (temps, médailles) recalées sur la simulation de glisse (tools/recalibrate_times.luau).
return {
	id = "rouge_panorama",
	name = "Panorama des Mélèzes",
	nameKey = "track.rouge_panorama.name",
	difficulty = "red",
	sector = "melezes",
	loadAtStart = true,
	seed = 20260411,

	length = 1125, -- studs, départ → arrivée (validé contre la géométrie par tests/tracks.luau)
	drop = 220,
	avgTimeSec = 22,

	trace = {
		{ x = 3285, y = 700, z = 710 },
		{ x = 3285, y = 700, z = 770 },
		{ x = 3280, y = 681, z = 864 },
		{ x = 3260, y = 660, z = 957 },
		{ x = 3203, y = 635, z = 1051 },
		{ x = 3177, y = 611, z = 1145 },
		{ x = 3213, y = 593, z = 1238 },
		{ x = 3223, y = 575, z = 1332 },
		{ x = 3161, y = 552, z = 1425 },
		{ x = 3105, y = 527, z = 1519 },
		{ x = 3108, y = 506, z = 1613 },
		{ x = 3113, y = 490, z = 1706 },
		{ x = 3085, y = 480, z = 1800 },
		{ x = 3085, y = 480, z = 1860 },
		{ x = 3085, y = 482, z = 1910 },
	},
	start = { pointIndex = 2, halfWidth = 16 },
	finish = { pointIndex = 13, halfWidth = 32 },

	bounds = {
		pisteHalfWidth = 32,
		playableHalfWidth = 44,
		sideBank = 3,
		ridgeHeight = 30,
		ridgeRamp = 14,
		outOfBounds = "respawnLastCheckpoint",
	},

	minCheckpointGap = 60,
	checkpoints = {
		{ id = "cp1", s = 300, halfWidth = 36 },
		{ id = "cp2", s = 600, halfWidth = 36 },
		{ id = "cp3", s = 900, halfWidth = 36 },
	},

	features = {
		{ id = "jump1", kind = "tabletop", s = 520, rampLength = 18, tableLength = 14, landingLength = 28, height = 3.2, halfWidth = 10, taper = 8 },
		{ id = "bump1", kind = "bump", s = 850, length = 24, height = 2.4, halfWidth = 14, taper = 8 },
	},
	zones = {},

	objectives = {
		{ id = "finish", kind = "finish" },
		{ id = "allCheckpoints", kind = "checkpoints" },
		{ id = "medal", kind = "time" },
	},
	medals = { gold = 21, silver = 25, bronze = 35 },
	reward = { key = "descent" },

	decor = { treeBandMin = 8, treeBandMax = 70, treeSpacing = 18, treeJitter = 6 },
}
