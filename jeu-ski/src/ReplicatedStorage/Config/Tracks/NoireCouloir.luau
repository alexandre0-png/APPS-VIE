--!strict
-- Couloir de l'Aiguille : piste noire du secteur Mélèzes. Fichier GÉNÉRÉ par tools/gen_tracks_lot3.py (ne pas éditer à la main : régénérer).
-- Valeurs de gameplay (temps, médailles) recalées sur la simulation de glisse (tools/recalibrate_times.luau).
return {
	id = "noire_couloir",
	name = "Couloir de l'Aiguille",
	nameKey = "track.noire_couloir.name",
	difficulty = "black",
	sector = "aiguille",
	loadAtStart = true,
	seed = 20260412,
	groomed = false, -- neige non damée

	length = 1109, -- studs, départ → arrivée (validé contre la géométrie par tests/tracks.luau)
	drop = 220,
	avgTimeSec = 32,

	trace = {
		{ x = 4585, y = 700, z = 710 },
		{ x = 4585, y = 700, z = 770 },
		{ x = 4568, y = 695, z = 864 },
		{ x = 4532, y = 680, z = 957 },
		{ x = 4505, y = 643, z = 1051 },
		{ x = 4512, y = 605, z = 1145 },
		{ x = 4500, y = 589, z = 1238 },
		{ x = 4446, y = 575, z = 1332 },
		{ x = 4412, y = 539, z = 1425 },
		{ x = 4417, y = 502, z = 1519 },
		{ x = 4406, y = 486, z = 1613 },
		{ x = 4370, y = 483, z = 1706 },
		{ x = 4349, y = 480, z = 1800 },
		{ x = 4349, y = 480, z = 1860 },
		{ x = 4349, y = 482, z = 1910 },
	},
	start = { pointIndex = 2, halfWidth = 14 },
	finish = { pointIndex = 13, halfWidth = 14 },

	bounds = {
		pisteHalfWidth = 14,
		playableHalfWidth = 26,
		sideBank = 3,
		ridgeHeight = 30,
		ridgeRamp = 14,
		outOfBounds = "respawnLastCheckpoint",
	},

	minCheckpointGap = 60,
	checkpoints = {
		{ id = "cp1", s = 300, halfWidth = 18 },
		{ id = "cp2", s = 600, halfWidth = 18 },
		{ id = "cp3", s = 900, halfWidth = 18 },
	},

	features = {
		{ id = "bump1", kind = "bump", s = 330, length = 18, height = 2.0, halfWidth = 5, taper = 5 },
	},
	zones = {},

	objectives = {
		{ id = "finish", kind = "finish" },
		{ id = "allCheckpoints", kind = "checkpoints" },
		{ id = "medal", kind = "time" },
	},
	medals = { gold = 27, silver = 37, bronze = 51 },
	reward = { key = "descent" },

	decor = { treeBandMin = 8, treeBandMax = 70, treeSpacing = 18, treeJitter = 6 },
}
