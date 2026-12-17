-- Config/Season : Season Pass (piste gratuite + piste premium), UNE saison à la fois. Valeurs de test.
-- Les récompenses des deux pistes sont publiques : l'interface les affiche avant tout achat.
-- La progression vient de l'activité en jeu (points décidés par le serveur, jamais par le client) ;
-- aucun palier ne s'achète (pas de saut de palier payant).

local Season = {}

Season.Current = {
	id = "S1",
	nameKey = "season.s1.name",
	-- 0 = aucune date de fin annoncée : l'interface n'affiche AUCUN compte à rebours (pas de fausse urgence).
	endsAt = 0,
	-- Le Season Pass premium n'est plus vendu pendant les `noSaleDays` derniers jours d'une saison dont la fin est annoncée
	-- (la piste premium repart à zéro au changement de saison). Avant de changer `id`, fixer `endsAt` à l'avance.
	noSaleDays = 3,
	tiers = 30,
	pointsPerTier = 100,
}

-- Points de saison par activité (clés de Config.Rewards.Activities, plus mission_daily / mission_weekly). Appelant : SeasonPassService.onActivity (serveur).
Season.PointsByActivity = {
	descent = 4,
	race = 12,
	slalom = 8,
	freestyle = 8,
	battle = 10,
	exploration = 10,
	mission_daily = 25, -- missions : hors Config.Rewards (raison "mission:<id>" d'Economy), points propres à la saison
	mission_weekly = 80,
}

-- Plafond de points de saison par jour UTC (anti-farm) : 300 points = 3 paliers/jour au maximum.
Season.DailyPointsCap = 300

-- Récompenses par palier. { coins = n } ou { item = "<id Items>" }. Pièces versées par Economy.grant "season_reward".
Season.Free = {
	[1] = { coins = 100 },
	[3] = { coins = 150 },
	[5] = { coins = 200 },
	[8] = { coins = 200 },
	[10] = { item = "emote_s1_toast" },
	[13] = { coins = 250 },
	[16] = { coins = 250 },
	[20] = { item = "badge_s1" },
	[24] = { coins = 300 },
	[27] = { coins = 300 },
	[30] = { item = "title_s1" },
}

Season.Premium = {
	[1] = { item = "trail_s1_frostbloom" },
	[4] = { coins = 300 },
	[8] = { coins = 300 },
	[12] = { item = "jacket_s1_glacier" },
	[16] = { coins = 400 },
	[20] = { item = "ski_s1_bloom" },
	[24] = { coins = 400 },
	[30] = { item = "board_s1_bloom" },
}

return Season
