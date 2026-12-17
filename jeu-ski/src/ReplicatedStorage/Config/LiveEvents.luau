--!strict
-- Config/LiveEvents : événements en direct SANS avantage payant, identiques pour tous les joueurs. Horloge UTC unique (os.time),
-- aucune date inventée : un événement sans fenêtre réelle n'existe pas. Montants : Config/Economy.LiveRewards (une seule définition).
-- Logique : ServerScriptService/Live/LiveCore (pure, testée sous Lune).
local LiveEvents = {}

-- Week-end double XP : tous les samedis et dimanches UTC (ISO : lundi = 1 ... dimanche = 7), XP d'activité seulement
-- (jamais les pièces). Il s'ajoute aux passes de façon additive, borné par Economy.MaxMultiplier.
LiveEvents.XpWeekend = {
	enabled = true,
	id = "xp_weekend",
	nameKey = "live.xp_weekend.name",
	xpMultiplier = 2,
	startIsoDay = 6, -- samedi 00:00 UTC
	durationDays = 2, -- jusqu'à lundi 00:00 UTC
}

-- Défi quotidien : une piste publique différente chaque jour UTC ; terminer une descente ou course validée dessus.
LiveEvents.DailyChallenge = {
	enabled = true,
	id = "daily_challenge",
	nameKey = "live.daily_challenge.name",
	events = { "descent_finished", "race_finished" },
}

-- Course communautaire : une piste par semaine (lundi 00:00 UTC), meilleur temps validé de chaque joueur, classement partagé.
LiveEvents.WeeklyRace = {
	enabled = true,
	id = "weekly_race",
	nameKey = "live.weekly_race.name",
	events = { "race_finished" },
	boardSize = 20, -- places affichées
	minSeconds = 5, -- temps plausible minimal : en dessous, la soumission est refusée
	maxSeconds = 3600,
}

-- Pistes exclues du roulement (couleurs) : le snowpark n'a pas de chronométrage comparable.
LiveEvents.ExcludedDifficulties = { snowpark = true }

return LiveEvents
