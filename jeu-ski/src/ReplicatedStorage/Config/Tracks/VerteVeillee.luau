--!strict
-- Veillée : piste nocturne éclairée (tapis Le Flocon), large et régulière
-- Valeurs de gameplay (temps, médailles) provisoires, à recaler avec la Glisse. Voir docs/PLAN-STATION.md §3-5.
return {
	id = "verte_veillee",
	name = "Veillée",
	nameKey = "track.verte_veillee.name",
	difficulty = "green",
	sector = "debutant",
	loadAtStart = true,
	seed = 20260207,

	length = 317, -- studs, départ → arrivée (validé contre la géométrie par tests/tracks.luau)
	drop = 22,
	avgTimeSec = 17, -- recalé sur la simulation de glisse (tools/banc_pistes.luau : moyenne ski/snowboard)

	trace = {
		{ x = 2760, y = 152, z = 3530 },
		{ x = 2760, y = 152, z = 3590 },
		{ x = 2780, y = 147, z = 3668 },
		{ x = 2773, y = 141, z = 3745 },
		{ x = 2770, y = 135, z = 3822 },
		{ x = 2790, y = 130, z = 3900 },
		{ x = 2790, y = 130, z = 3960 },
		{ x = 2790, y = 132, z = 4010 },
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
		{ id = "cp1", s = 100, halfWidth = 26 },
		{ id = "cp2", s = 210, halfWidth = 26 },
	},

	features = {},
	zones = {},
	night = true, -- nocturne : éclairée (lampes `NightLamp`), accès via `track.night` (Config/Progression)
	lit = true,

	objectives = {
		{ id = "finish", kind = "finish" },
		{ id = "allCheckpoints", kind = "checkpoints" },
		{ id = "medal", kind = "time" },
	},
	medals = { gold = 14, silver = 19, bronze = 26 }, -- or = ski simulé + 5 %, argent = moyenne + 15 %, bronze = moyenne + 60 %
	reward = { key = "descent" },

	decor = { treeBandMin = 8, treeBandMax = 70, treeSpacing = 18, treeJitter = 6 },
}
