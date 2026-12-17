--!strict
-- Le Petit Pas : piste d'initiation (tapis Le Petit Pas), très douce
-- Valeurs de gameplay (temps, médailles) provisoires, à recaler avec la Glisse. Voir docs/PLAN-STATION.md §3-5.
return {
	id = "verte_petitpas",
	name = "Le Petit Pas",
	nameKey = "track.verte_petitpas.name",
	difficulty = "green",
	sector = "debutant",
	loadAtStart = true,
	seed = 20260206,

	length = 265, -- studs, départ → arrivée (validé contre la géométrie par tests/tracks.luau)
	drop = 20,
	avgTimeSec = 13, -- recalé sur la simulation de glisse (tools/banc_pistes.luau : moyenne ski/snowboard)

	trace = {
		{ x = 2540, y = 152, z = 3460 },
		{ x = 2540, y = 152, z = 3520 },
		{ x = 2554, y = 147, z = 3585 },
		{ x = 2548, y = 142, z = 3650 },
		{ x = 2541, y = 137, z = 3715 },
		{ x = 2555, y = 132, z = 3780 },
		{ x = 2555, y = 132, z = 3840 },
		{ x = 2555, y = 134, z = 3890 },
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
		{ id = "cp1", s = 90, halfWidth = 26 },
		{ id = "cp2", s = 180, halfWidth = 26 },
	},

	features = {},
	-- « Jardin des neiges » : portes de slalom pour jouer (largeur confortable, décalage doux), bonshommes de neige au bord (WorldLife.Garden).
	gates = {
		{ id = "g1", s = 70, halfWidth = 8, offset = 7 },
		{ id = "g2", s = 100, halfWidth = 8, offset = -7 },
		{ id = "g3", s = 130, halfWidth = 8, offset = 7 },
		{ id = "g4", s = 160, halfWidth = 8, offset = -7 },
		{ id = "g5", s = 190, halfWidth = 8, offset = 7 },
	},
	zones = {},

	objectives = {
		{ id = "finish", kind = "finish" },
		{ id = "allCheckpoints", kind = "checkpoints" },
		{ id = "medal", kind = "time" },
	},
	medals = { gold = 12, silver = 15, bronze = 21 }, -- or = ski simulé + 5 %, argent = moyenne + 15 %, bronze = moyenne + 60 %
	reward = { key = "descent" },

	decor = { treeBandMin = 8, treeBandMax = 70, treeSpacing = 18, treeJitter = 6 },
}
