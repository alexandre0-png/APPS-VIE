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
	-- Tirage limité aux pistes accessibles à un débutant : couleurs listées, niveau d'accès (Config/Progression) <= maxLevel.
	difficulties = { green = true, blue = true },
	maxLevel = 5,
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

-- Récompense de rang de la semaine écoulée : le joueur la réclame lui-même au passage suivant, sans date limite (l'état de la
-- semaine est conservé dans progression.live.past, comme Season.Archive). Rang lu dans le classement PARTAGÉ seulement : sans
-- lecture réelle du classement, aucune récompense de rang (le repli local ne compte pas). Pièces : Economy.LiveRewards.weeklyRank.
-- Cosmétiques seulement (Config/Items, source "reward") : aucune statistique, aucun hasard, mêmes règles pour tous.
-- tiers : du meilleur au moins bon ; maxRank = dernier rang inclus ; le dernier palier (sans maxRank) = participation.
LiveEvents.WeeklyRank = {
	enabled = true,
	settleSeconds = 3600, -- après la fin de la semaine : laisse les autres serveurs vider leurs écritures (BindToClose 15 s)
	tiers = {
		{ id = "top1", maxRank = 1, items = { "badge_weekly_podium", "title_weekly_champion" } },
		{ id = "top3", maxRank = 3, items = { "badge_weekly_podium" } },
		{ id = "top10", maxRank = 10, items = {} },
		{ id = "participation", items = {} },
	},
}

-- Pistes exclues du roulement (couleurs) : le snowpark n'a pas de chronométrage comparable.
LiveEvents.ExcludedDifficulties = { snowpark = true }

return LiveEvents
