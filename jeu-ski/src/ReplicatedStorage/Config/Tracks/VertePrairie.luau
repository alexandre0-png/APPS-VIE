--!strict
-- La Prairie : piste verte du secteur Prairie (large et régulière).
-- Valeurs de gameplay (temps, médailles) provisoires, à recaler avec la Glisse. Voir docs/PLAN-STATION.md §3-5.
return {
	id = "verte_prairie",
	name = "La Prairie",
	nameKey = "track.verte_prairie.name",
	difficulty = "green",
	sector = "debutant",
	loadAtStart = true,
	seed = 20260202,

	length = 716, -- studs, départ → arrivée (validé contre la géométrie par tests/tracks.luau)
	drop = 100,
	avgTimeSec = 18, -- recalé sur la simulation de glisse (tools/banc_pistes.luau : moyenne ski/snowboard)

	trace = {
		{ x = 2685, y = 235, z = 2550 },
		{ x = 2685, y = 235, z = 2610 },
		{ x = 2690, y = 223, z = 2698 },
		{ x = 2685, y = 211, z = 2785 },
		{ x = 2662, y = 198, z = 2872 },
		{ x = 2661, y = 185, z = 2960 },
		{ x = 2683, y = 172, z = 3048 },
		{ x = 2683, y = 159, z = 3135 },
		{ x = 2666, y = 147, z = 3222 },
		{ x = 2665, y = 135, z = 3310 },
		{ x = 2665, y = 135, z = 3370 },
		{ x = 2665, y = 137, z = 3420 },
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
		{ id = "bump1", kind = "bump", s = 300, length = 20, height = 1.6, halfWidth = 12, taper = 6 },
	},
	-- Portes de slalom (chicane sur la longue ligne droite s 440-690) : Compétitions `slalom` exige >= 3 portes.
	gates = {
		{ id = "g1", s = 470, halfWidth = 7, offset = 9 },
		{ id = "g2", s = 500, halfWidth = 7, offset = -9 },
		{ id = "g3", s = 530, halfWidth = 7, offset = 9 },
		{ id = "g4", s = 560, halfWidth = 7, offset = -9 },
		{ id = "g5", s = 590, halfWidth = 7, offset = 9 },
		{ id = "g6", s = 620, halfWidth = 7, offset = -9 },
		{ id = "g7", s = 650, halfWidth = 7, offset = 9 },
		{ id = "g8", s = 680, halfWidth = 7, offset = -9 },
	},
	zones = {},

	objectives = {
		{ id = "finish", kind = "finish" },
		{ id = "allCheckpoints", kind = "checkpoints" },
		{ id = "medal", kind = "time" },
	},
	medals = { gold = 18, silver = 21, bronze = 29 }, -- or = ski simulé + 5 %, argent = moyenne + 15 %, bronze = moyenne + 60 %
	reward = { key = "descent" },

	decor = { treeBandMin = 8, treeBandMax = 70, treeSpacing = 18, treeJitter = 6 },
}
