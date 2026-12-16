--!strict
-- Sous-Bois : piste verte du secteur Prairie (virages serrés sous les mélèzes).
-- Valeurs de gameplay (temps, médailles) provisoires, à recaler avec la Glisse. Voir docs/PLAN-STATION.md §3-5.
return {
	id = "verte_sousbois",
	name = "Sous-Bois",
	nameKey = "track.verte_sousbois.name",
	difficulty = "green",
	sector = "debutant",
	loadAtStart = true,
	seed = 20260203,

	length = 714, -- studs, départ → arrivée (validé contre la géométrie par tests/tracks.luau)
	drop = 100,
	avgTimeSec = 18, -- recalé sur la simulation de glisse (tools/banc_pistes.luau : moyenne ski/snowboard)

	trace = {
		{ x = 2800, y = 235, z = 2560 },
		{ x = 2800, y = 235, z = 2620 },
		{ x = 2811, y = 223, z = 2708 },
		{ x = 2812, y = 211, z = 2795 },
		{ x = 2797, y = 198, z = 2882 },
		{ x = 2802, y = 185, z = 2970 },
		{ x = 2828, y = 172, z = 3058 },
		{ x = 2834, y = 159, z = 3145 },
		{ x = 2825, y = 147, z = 3232 },
		{ x = 2830, y = 135, z = 3320 },
		{ x = 2830, y = 135, z = 3380 },
		{ x = 2830, y = 137, z = 3430 },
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
		{ id = "bump1", kind = "bump", s = 450, length = 20, height = 1.6, halfWidth = 12, taper = 6 },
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
