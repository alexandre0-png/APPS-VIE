--!strict
-- Les Écureuils : piste verte du secteur Prairie (la plus longue, 2 virages amples).
-- Valeurs de gameplay (temps, médailles) provisoires, à recaler avec la Glisse. Voir docs/PLAN-STATION.md §3-5.
return {
	id = "verte_ecureuils",
	name = "Les Écureuils",
	nameKey = "track.verte_ecureuils.name",
	difficulty = "green",
	sector = "debutant",
	loadAtStart = true,
	seed = 20260201,

	length = 721, -- studs, départ → arrivée (validé contre la géométrie par tests/tracks.luau)
	drop = 100,
	avgTimeSec = 19, -- recalé sur la simulation de glisse (tools/banc_pistes.luau : moyenne ski/snowboard)

	trace = {
		{ x = 2570, y = 235, z = 2540 },
		{ x = 2570, y = 235, z = 2600 },
		{ x = 2570, y = 223, z = 2688 },
		{ x = 2558, y = 211, z = 2775 },
		{ x = 2527, y = 198, z = 2862 },
		{ x = 2519, y = 185, z = 2950 },
		{ x = 2538, y = 172, z = 3038 },
		{ x = 2532, y = 159, z = 3125 },
		{ x = 2507, y = 147, z = 3212 },
		{ x = 2500, y = 135, z = 3300 },
		{ x = 2500, y = 135, z = 3360 },
		{ x = 2500, y = 137, z = 3410 },
	},
	start = { pointIndex = 2, halfWidth = 16 },
	finish = { pointIndex = 10, halfWidth = 22 },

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
		{ id = "cp1", s = 180, halfWidth = 26 },
		{ id = "cp2", s = 360, halfWidth = 26 },
		{ id = "cp3", s = 540, halfWidth = 26 },
	},

	features = {
		{ id = "bump1", kind = "bump", s = 290, length = 20, height = 1.6, halfWidth = 12, taper = 6 },
	},
	zones = {},

	objectives = {
		{ id = "finish", kind = "finish" },
		{ id = "allCheckpoints", kind = "checkpoints" },
		{ id = "medal", kind = "time" },
	},
	medals = { gold = 18, silver = 21, bronze = 30 }, -- or = ski simulé + 5 %, argent = moyenne + 15 %, bronze = moyenne + 60 %
	reward = { key = "descent" },

	decor = { treeBandMin = 8, treeBandMax = 70, treeSpacing = 18, treeJitter = 6 },
}
