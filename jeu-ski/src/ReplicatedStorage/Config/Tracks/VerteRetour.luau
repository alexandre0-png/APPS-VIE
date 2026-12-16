--!strict
-- Retour au Village : piste verte du secteur Prairie (plaine des Écureuils → village, très douce).
-- Valeurs de gameplay (temps, médailles) provisoires, à recaler avec la Glisse. Voir docs/PLAN-STATION.md §3-5.
return {
	id = "verte_retour",
	name = "Retour au Village",
	nameKey = "track.verte_retour.name",
	difficulty = "green",
	sector = "debutant",
	loadAtStart = true,
	seed = 20260205,

	length = 335, -- studs, départ → arrivée (validé contre la géométrie par tests/tracks.luau)
	drop = 15,
	avgTimeSec = 30, -- recalé sur la simulation de glisse (tools/banc_pistes.luau : moyenne ski/snowboard)

	trace = {
		{ x = 2615, y = 135, z = 3430 },
		{ x = 2675, y = 135, z = 3430 },
		{ x = 2760, y = 133, z = 3452 },
		{ x = 2850, y = 129, z = 3482 },
		{ x = 2930, y = 124, z = 3512 },
		{ x = 2995, y = 120, z = 3527 },
		{ x = 3030, y = 120, z = 3532 },
		{ x = 3055, y = 121, z = 3533 },
	},
	start = { pointIndex = 2, halfWidth = 16 },
	finish = { pointIndex = 6, halfWidth = 22 },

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
		{ id = "cp1", s = 110, halfWidth = 26 },
		{ id = "cp2", s = 220, halfWidth = 26 },
	},

	features = {},
	zones = {},

	objectives = {
		{ id = "finish", kind = "finish" },
		{ id = "allCheckpoints", kind = "checkpoints" },
		{ id = "medal", kind = "time" },
	},
	medals = { gold = 19, silver = 35, bronze = 49 }, -- or = ski simulé + 5 %, argent = moyenne + 15 %, bronze = moyenne + 60 %
	reward = { key = "descent" },

	decor = { treeBandMin = 8, treeBandMax = 70, treeSpacing = 18, treeJitter = 6 },
}
