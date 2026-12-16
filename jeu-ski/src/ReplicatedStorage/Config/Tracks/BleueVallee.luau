--!strict
-- La Vallée : piste bleue de retour : gare intermédiaire → village (descente de la vallée)
-- Valeurs de gameplay (temps, médailles) provisoires, à recaler avec la Glisse. Voir docs/PLAN-STATION.md §3-5.
return {
	id = "bleue_vallee",
	name = "La Vallée",
	nameKey = "track.bleue_vallee.name",
	difficulty = "blue",
	sector = "melezes",
	loadAtStart = true,
	seed = 20260304,

	length = 1766, -- studs, départ → arrivée (validé contre la géométrie par tests/tracks.luau)
	drop = 360,
	avgTimeSec = 32, -- recalé sur la simulation de glisse (tools/banc_pistes.luau : moyenne ski/snowboard)

	trace = {
		{ x = 3500, y = 480, z = 1930 },
		{ x = 3500, y = 480, z = 1990 },
		{ x = 3509, y = 463, z = 2069 },
		{ x = 3544, y = 445, z = 2149 },
		{ x = 3580, y = 427, z = 2228 },
		{ x = 3590, y = 410, z = 2308 },
		{ x = 3555, y = 392, z = 2387 },
		{ x = 3477, y = 369, z = 2467 },
		{ x = 3374, y = 342, z = 2546 },
		{ x = 3278, y = 315, z = 2626 },
		{ x = 3220, y = 295, z = 2705 },
		{ x = 3218, y = 278, z = 2784 },
		{ x = 3268, y = 259, z = 2864 },
		{ x = 3347, y = 235, z = 2943 },
		{ x = 3425, y = 212, z = 3023 },
		{ x = 3471, y = 193, z = 3102 },
		{ x = 3473, y = 176, z = 3182 },
		{ x = 3438, y = 158, z = 3261 },
		{ x = 3388, y = 138, z = 3341 },
		{ x = 3350, y = 120, z = 3420 },
		{ x = 3350, y = 120, z = 3480 },
		{ x = 3350, y = 122, z = 3530 },
	},
	start = { pointIndex = 2, halfWidth = 16 },
	finish = { pointIndex = 20, halfWidth = 22 },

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
		{ id = "cp1", s = 400, halfWidth = 26 },
		{ id = "cp2", s = 800, halfWidth = 26 },
		{ id = "cp3", s = 1200, halfWidth = 26 },
		{ id = "cp4", s = 1600, halfWidth = 26 },
	},

	features = {
		{ id = "bump1", kind = "bump", s = 480, length = 22, height = 2.2, halfWidth = 12, taper = 6 },
		{
			id = "jump1",
			kind = "tabletop",
			s = 1050,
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
	medals = { gold = 31, silver = 37, bronze = 52 }, -- or = ski simulé + 5 %, argent = moyenne + 15 %, bronze = moyenne + 60 %
	reward = { key = "descent" },

	decor = { treeBandMin = 8, treeBandMax = 70, treeSpacing = 18, treeJitter = 6 },
}
