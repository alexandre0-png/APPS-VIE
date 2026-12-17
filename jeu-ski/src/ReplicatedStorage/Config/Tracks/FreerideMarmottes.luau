--!strict
-- Couloir des Marmottes : itinéraire freeride (hors piste, non balisé, non damé) du secteur Mélèzes. Fichier GÉNÉRÉ par tools/gen_tracks_lot3.py (ne pas éditer à la main : régénérer).
-- Valeurs de gameplay (temps, médailles) recalées sur la simulation de glisse (tools/recalibrate_times.luau).
return {
	id = "freeride_marmottes",
	name = "Couloir des Marmottes",
	nameKey = "track.freeride_marmottes.name",
	difficulty = "freeride",
	sector = "face_est",
	loadAtStart = true,
	seed = 20260417,
	groomed = false, -- neige non damée
	unmarked = true, -- pas de piquets de bord de piste : seuls l'entrée et les limites sont signalées

	length = 1106, -- studs, départ → arrivée (validé contre la géométrie par tests/tracks.luau)
	drop = 220,
	avgTimeSec = 29,

	trace = {
		{ x = 4460, y = 700, z = 710 },
		{ x = 4460, y = 700, z = 770 },
		{ x = 4443, y = 693, z = 864 },
		{ x = 4407, y = 676, z = 957 },
		{ x = 4380, y = 642, z = 1051 },
		{ x = 4387, y = 607, z = 1145 },
		{ x = 4375, y = 590, z = 1238 },
		{ x = 4321, y = 574, z = 1332 },
		{ x = 4287, y = 541, z = 1425 },
		{ x = 4292, y = 506, z = 1519 },
		{ x = 4281, y = 488, z = 1613 },
		{ x = 4245, y = 483, z = 1706 },
		{ x = 4224, y = 480, z = 1800 },
		{ x = 4224, y = 480, z = 1860 },
		{ x = 4224, y = 482, z = 1910 },
	},
	start = { pointIndex = 2, halfWidth = 16 },
	finish = { pointIndex = 13, halfWidth = 36 },

	bounds = {
		pisteHalfWidth = 36,
		playableHalfWidth = 54,
		sideBank = 3,
		ridgeHeight = 30,
		ridgeRamp = 14,
		outOfBounds = "respawnLastCheckpoint",
	},

	minCheckpointGap = 60,
	checkpoints = {
		{ id = "cp1", s = 300, halfWidth = 40 },
		{ id = "cp2", s = 600, halfWidth = 40 },
		{ id = "cp3", s = 900, halfWidth = 40 },
	},

	features = {},
	zones = {
		{ id = "powder1", kind = "deepSnow", s0 = 300, s1 = 560, lat0 = -26, lat1 = 4, depth = 1.6, intensity = 0.9, roughness = 1.2 },
		{ id = "rocks1", kind = "rocks", s0 = 700, s1 = 840, lat0 = -34, lat1 = -10, roughness = 2.4 },
	},

	objectives = {
		{ id = "finish", kind = "finish" },
		{ id = "allCheckpoints", kind = "checkpoints" },
		{ id = "medal", kind = "time" },
	},
	medals = { gold = 26, silver = 34, bronze = 47 },
	reward = { key = "descent" },

	decor = { treeBandMin = 8, treeBandMax = 70, treeSpacing = 18, treeJitter = 6 },
}
