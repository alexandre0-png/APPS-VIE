--!strict
-- Descente du Lac : piste rouge du secteur Mélèzes. Fichier GÉNÉRÉ par tools/gen_tracks_lot3.py (ne pas éditer à la main : régénérer).
-- Valeurs de gameplay (temps, médailles) recalées sur la simulation de glisse (tools/recalibrate_times.luau).
return {
	id = "rouge_lac",
	name = "Descente du Lac",
	nameKey = "track.rouge_lac.name",
	difficulty = "red",
	sector = "melezes",
	loadAtStart = true,
	seed = 20260415,

	length = 1096, -- studs, départ → arrivée (validé contre la géométrie par tests/tracks.luau)
	drop = 220,
	avgTimeSec = 21,

	trace = {
		{ x = 4210, y = 700, z = 710 },
		{ x = 4210, y = 700, z = 770 },
		{ x = 4192, y = 682, z = 864 },
		{ x = 4157, y = 661, z = 957 },
		{ x = 4131, y = 636, z = 1051 },
		{ x = 4136, y = 611, z = 1145 },
		{ x = 4123, y = 592, z = 1238 },
		{ x = 4072, y = 574, z = 1332 },
		{ x = 4039, y = 552, z = 1425 },
		{ x = 4042, y = 527, z = 1519 },
		{ x = 4029, y = 506, z = 1613 },
		{ x = 3995, y = 490, z = 1706 },
		{ x = 3974, y = 480, z = 1800 },
		{ x = 3974, y = 480, z = 1860 },
		{ x = 3974, y = 482, z = 1910 },
	},
	start = { pointIndex = 2, halfWidth = 16 },
	finish = { pointIndex = 13, halfWidth = 34 },

	bounds = {
		pisteHalfWidth = 34,
		playableHalfWidth = 46,
		sideBank = 3,
		ridgeHeight = 30,
		ridgeRamp = 14,
		outOfBounds = "respawnLastCheckpoint",
	},

	minCheckpointGap = 60,
	checkpoints = {
		{ id = "cp1", s = 300, halfWidth = 38 },
		{ id = "cp2", s = 600, halfWidth = 38 },
		{ id = "cp3", s = 900, halfWidth = 38 },
	},

	features = {
		{ id = "bump1", kind = "bump", s = 420, length = 26, height = 2.6, halfWidth = 16, taper = 8 },
		{ id = "jump1", kind = "tabletop", s = 565, rampLength = 18, tableLength = 14, landingLength = 28, height = 3.0, halfWidth = 10, taper = 8 },
	},
	zones = {},

	objectives = {
		{ id = "finish", kind = "finish" },
		{ id = "allCheckpoints", kind = "checkpoints" },
		{ id = "medal", kind = "time" },
	},
	medals = { gold = 20, silver = 24, bronze = 34 },
	reward = { key = "descent" },

	decor = { treeBandMin = 8, treeBandMax = 70, treeSpacing = 18, treeJitter = 6 },
}
