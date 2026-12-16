--!strict
-- Cime des Mélèzes : piste bleue du secteur Mélèzes (télésiège Les Mélèzes)
-- Valeurs de gameplay (temps, médailles) provisoires, à recaler avec la Glisse. Voir docs/PLAN-STATION.md §3-5.
return {
	id = "bleue_cime",
	name = "Cime des Mélèzes",
	nameKey = "track.bleue_cime.name",
	difficulty = "blue",
	sector = "melezes",
	loadAtStart = true,
	seed = 20260302,

	length = 1124, -- studs, départ → arrivée (validé contre la géométrie par tests/tracks.luau)
	drop = 220,
	avgTimeSec = 22, -- recalé sur la simulation de glisse (tools/banc_pistes.luau : moyenne ski/snowboard)

	trace = {
		{ x = 3550, y = 700, z = 710 },
		{ x = 3550, y = 700, z = 770 },
		{ x = 3545, y = 681, z = 864 },
		{ x = 3525, y = 662, z = 957 },
		{ x = 3468, y = 640, z = 1051 },
		{ x = 3442, y = 620, z = 1145 },
		{ x = 3478, y = 600, z = 1238 },
		{ x = 3488, y = 582, z = 1332 },
		{ x = 3426, y = 559, z = 1425 },
		{ x = 3370, y = 537, z = 1519 },
		{ x = 3373, y = 518, z = 1613 },
		{ x = 3378, y = 500, z = 1706 },
		{ x = 3350, y = 480, z = 1800 },
		{ x = 3350, y = 480, z = 1860 },
		{ x = 3350, y = 482, z = 1910 },
	},
	start = { pointIndex = 2, halfWidth = 16 },
	finish = { pointIndex = 13, halfWidth = 22 },

	bounds = {
		pisteHalfWidth = 22,
		playableHalfWidth = 34,
		sideBank = 3,
		ridgeHeight = 30,
		ridgeRamp = 14,
		outOfBounds = "respawnLastCheckpoint",
	},

	minCheckpointGap = 60,
	checkpoints = {
		{ id = "cp1", s = 300, halfWidth = 26 },
		{ id = "cp2", s = 600, halfWidth = 26 },
		{ id = "cp3", s = 900, halfWidth = 26 },
	},

	features = {
		{
			id = "jump1",
			kind = "tabletop",
			s = 650,
			rampLength = 18,
			tableLength = 14,
			landingLength = 28,
			height = 3.2,
			halfWidth = 8,
			taper = 6,
		},
	},
	-- Portes de slalom (chicane sur la longue ligne droite s 440-690) : Compétitions `slalom` exige >= 3 portes.
	zones = {},

	objectives = {
		{ id = "finish", kind = "finish" },
		{ id = "allCheckpoints", kind = "checkpoints" },
		{ id = "medal", kind = "time" },
	},
	medals = { gold = 21, silver = 25, bronze = 35 }, -- or = ski simulé + 5 %, argent = moyenne + 15 %, bronze = moyenne + 60 %
	reward = { key = "descent" },

	decor = { treeBandMin = 8, treeBandMax = 70, treeSpacing = 18, treeJitter = 6 },
}
