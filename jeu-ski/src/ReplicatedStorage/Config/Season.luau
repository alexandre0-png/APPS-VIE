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
	-- (au changement de saison, les récompenses atteintes et non réclamées restent récupérables : voir Season.Archive).
	-- Avant de changer `id`, fixer `endsAt` à l'avance et archiver la saison dans Season.Archive.
	noSaleDays = 3,
	tiers = 50,
	pointsPerTier = 150,
}

-- Saisons terminées : définition conservée pour que les récompenses atteintes mais non réclamées restent récupérables
-- (aucune progression perdue au changement de saison). Procédure : au lancement de S2, copier ici { tiers, pointsPerTier, Free, Premium }
-- de S1 sous la clé "S1", puis remplacer Current/Free/Premium. Aucune récompense n'expire.
Season.Archive = {}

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
-- Piste gratuite : pièces sur les paliers impairs (100 + 4 par palier) et quelques objets. Piste premium : COSMÉTIQUES SEULEMENT.
local FreeItems = {
	[5] = "accessory_s1_pin",
	[10] = "emote_s1_toast",
	[15] = "gloves_s1_wool",
	[20] = "badge_s1",
	[25] = "goggles_s1_mist",
	[30] = "trail_s1_flurry",
	[40] = "poles_s1_pine",
	[50] = "title_s1",
}
Season.Free = {}
for tier = 1, Season.Current.tiers do
	if FreeItems[tier] then
		Season.Free[tier] = { item = FreeItems[tier] }
	elseif tier % 2 == 1 then
		Season.Free[tier] = { coins = 100 + 4 * (tier - 1) }
	end
end

Season.Premium = {
	[1] = { item = "trail_s1_frostbloom" },
	[6] = { item = "helmet_s1_frost" },
	[10] = { item = "goggles_s1_aurora" },
	[14] = { item = "gloves_s1_ice" },
	[18] = { item = "jacket_s1_glacier" },
	[22] = { item = "pants_s1_glacier" },
	[26] = { item = "bag_s1_alpine" },
	[30] = { item = "ski_s1_bloom" },
	[34] = { item = "accessory_s1_scarf" },
	[38] = { item = "poles_s1_bloom" },
	[42] = { item = "trail_s1_snowfall" },
	[46] = { item = "badge_s1_gold" },
	[50] = { item = "board_s1_bloom" },
}

return Season
