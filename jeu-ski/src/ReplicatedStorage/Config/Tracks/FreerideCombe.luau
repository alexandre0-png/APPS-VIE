--!strict
-- Combe Est : itinéraire freeride (hors piste, non balisé, non damé) du secteur Mélèzes. Fichier GÉNÉRÉ par tools/gen_tracks_lot3.py (ne pas éditer à la main : régénérer).
-- Valeurs de gameplay (temps, médailles) recalées sur la simulation de glisse (tools/recalibrate_times.luau).
return {
	id = "freeride_combe",
	name = "Combe Est",
	nameKey = "track.freeride_combe.name",
	difficulty = "freeride",
	sector = "face_est",
	loadAtStart = true,
	seed = 20260416,
	groomed = false, -- neige non damée
	unmarked = true, -- pas de piquets de bord de piste : seuls l'entrée et les limites sont signalées

	length = 1105, -- studs, départ → arrivée (validé contre la géométrie par tests/tracks.luau)
	drop = 220,
	avgTimeSec = 32,

	trace = {
		{ x = 4335, y = 700, z = 710 },
		{ x = 4335, y = 700, z = 770 },
		{ x = 4318, y = 692, z = 864 },
		{ x = 4282, y = 675, z = 957 },
		{ x = 4255, y = 641, z = 1051 },
		{ x = 4262, y = 607, z = 1145 },
		{ x = 4250, y = 589, z = 1238 },
		{ x = 4196, y = 572, z = 1332 },
		{ x = 4162, y = 540, z = 1425 },
		{ x = 4167, y = 507, z = 1519 },
		{ x = 4156, y = 489, z = 1613 },
		{ x = 4120, y = 483, z = 1706 },
		{ x = 4099, y = 480, z = 1800 },
		{ x = 4099, y = 480, z = 1860 },
		{ x = 4099, y = 482, z = 1910 },
	},
	start = { pointIndex = 2, halfWidth = 16 },
	finish = { pointIndex = 13, halfWidth = 44 },

	bounds = {
		pisteHalfWidth = 44,
		playableHalfWidth = 62,
		sideBank = 3,
		ridgeHeight = 30,
		ridgeRamp = 14,
		outOfBounds = "respawnLastCheckpoint",
	},

	minCheckpointGap = 60,
	checkpoints = {
		{ id = "cp1", s = 300, halfWidth = 48 },
		{ id = "cp2", s = 600, halfWidth = 48 },
		{ id = "cp3", s = 900, halfWidth = 48 },
	},

	features = {},
	zones = {
		{ id = "powder1", kind = "deepSnow", s0 = 240, s1 = 520, lat0 = -30, lat1 = 6, depth = 1.4, intensity = 0.8, roughness = 1.0 },
		{ id = "rocks1", kind = "rocks", s0 = 640, s1 = 760, lat0 = 12, lat1 = 40, roughness = 2.2 },
		{ id = "powder2", kind = "deepSnow", s0 = 820, s1 = 990, lat0 = -6, lat1 = 30, depth = 1.4, intensity = 0.8, roughness = 1.0 },
	},

	objectives = {
		{ id = "finish", kind = "finish" },
		{ id = "allCheckpoints", kind = "checkpoints" },
		{ id = "medal", kind = "time" },
	},
	medals = { gold = 27, silver = 37, bronze = 51 },
	reward = { key = "descent" },

	decor = { treeBandMin = 8, treeBandMax = 70, treeSpacing = 18, treeJitter = 6 },
}
