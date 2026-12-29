--!strict
-- Le Park : snowpark (3 tables de saut + rouleau) du secteur Park (télésiège Le Park), zone de freestyle `le_park`.
-- Temps/médailles recalés sur la simulation (tools/recalibrate_times.luau). Voir docs/PLAN-STATION.md §3-5.
return {
	id = "snowpark_lepark",
	name = "Le Park",
	nameKey = "track.snowpark_lepark.name",
	difficulty = "snowpark",
	sector = "park",
	loadAtStart = true,
	seed = 20260310,

	length = 521, -- studs, départ → arrivée (validé contre la géométrie par tests/tracks.luau)
	drop = 100,
	avgTimeSec = 11, -- recalé sur la simulation de glisse (tools/banc_pistes.luau : moyenne ski/snowboard)

	trace = {
		{ x = 2790, y = 580, z = 1380 },
		{ x = 2790, y = 580, z = 1440 },
		{ x = 2796, y = 563, z = 1525 },
		{ x = 2801, y = 547, z = 1610 },
		{ x = 2794, y = 530, z = 1695 },
		{ x = 2789, y = 513, z = 1780 },
		{ x = 2794, y = 497, z = 1865 },
		{ x = 2800, y = 480, z = 1950 },
		{ x = 2800, y = 480, z = 2010 },
		{ x = 2800, y = 482, z = 2060 },
	},
	start = { pointIndex = 2, halfWidth = 16 },
	finish = { pointIndex = 8, halfWidth = 22 },

	bounds = {
		pisteHalfWidth = 22,
		playableHalfWidth = 34,
		sideBank = 3,
		ridgeHeight = 16,
		ridgeRamp = 36,
		outOfBounds = "respawnLastCheckpoint",
	},

	minCheckpointGap = 60,
	checkpoints = {
		{ id = "cp1", s = 180, halfWidth = 26 },
		{ id = "cp2", s = 360, halfWidth = 26 },
	},

	features = {
		{
			id = "jump1",
			kind = "tabletop",
			s = 90,
			rampLength = 18,
			tableLength = 14,
			landingLength = 28,
			height = 3.5, -- à 3,0 un saut droit propre durait 0,667 s, sous tricks.bigAirTime (0,68 s) : la saisie ne rapportait rien
			halfWidth = 10,
			taper = 6,
		},
		{
			id = "jump2",
			kind = "tabletop",
			s = 210,
			rampLength = 18,
			tableLength = 14,
			landingLength = 28,
			height = 4.5, -- à 4,0 un saut saisi propre était mesuré entre 0,667 et 0,77 s (pas serveur de 0,033 s) : parfois sous tricks.bigAirTime (0,68 s), donc sans point
			halfWidth = 10,
			taper = 6,
		},
		{
			id = "jump3",
			kind = "tabletop",
			s = 330,
			rampLength = 18,
			tableLength = 14,
			landingLength = 28,
			height = 4.5,
			halfWidth = 10,
			taper = 6,
		},
		{ id = "bump1", kind = "bump", s = 445, length = 22, height = 2.2, halfWidth = 14, taper = 6 },
	},
	zones = {},
	park = {
		zoneId = "le_park", -- zone de freestyle (TrackKit.park) : part FreestyleZone + apparitions de concours
		-- Rails et boîtes de grind (contrat Glisse : pièces taguées GrindRail, Kind rail|box) entre les sauts, en quinconce.
		grind = {
			{ id = "rail1", kind = "rail", s = 170, lateral = -9, length = 12, width = 0.6, topHeight = 1.1 },
			{ id = "box1", kind = "box", s = 196, lateral = 9, length = 8, width = 4, topHeight = 1.1 },
			{ id = "rail2", kind = "rail", s = 285, lateral = 9, length = 12, width = 0.6, topHeight = 1.1 },
			{ id = "rail3", kind = "rail", s = 315, lateral = -9, length = 12, width = 0.6, topHeight = 1.1 },
			{ id = "box2", kind = "box", s = 408, lateral = 9, length = 8, width = 4, topHeight = 1.1 }, -- hors de l’axe : au centre, on la percutait de face en sortant du 3e tremplin
			{ id = "rail4", kind = "rail", s = 482, lateral = 8, length = 14, width = 0.6, topHeight = 1.1 },
		},
	},

	objectives = {
		{ id = "finish", kind = "finish" },
		{ id = "allCheckpoints", kind = "checkpoints" },
		{ id = "medal", kind = "time" },
	},
	medals = { gold = 11, silver = 13, bronze = 18 }, -- or = ski simulé + 5 %, argent = moyenne + 15 %, bronze = moyenne + 60 %
	reward = { key = "descent" },
}
