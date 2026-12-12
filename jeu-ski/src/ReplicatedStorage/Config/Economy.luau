--!strict
-- Règles économiques centrales : monnaies, XP, anti-farm, plafonds, budgets de missions.
-- Seule monnaie : pièces (coins) et jetons de compétition (tokens). La réputation n'est pas une monnaie.
-- Economy.grant (serveur) lit ce module ; aucune valeur n'est dupliquée dans les services.

local Economy = {}

Economy.Currencies = { "coins", "tokens" }

-- XP accordée = pièces de base de l'activité * XPRatio (hors missions, qui ont une XP explicite).
Economy.XPRatio = 0.6

-- Anti-farm. Les multiplicateurs de répétition s'appliquent au même contenu (piste + mode) dans la fenêtre.
Economy.AntiFarm = {
	windowSeconds = 3600,
	repeatMultiplier = { 1.0, 0.8, 0.6, 0.4, 0.25 }, -- 1re, 2e, 3e, 4e, 5e et suivantes
	dailyCoinSoftCap = 10000, -- pièces d'activités par jour UTC avant réduction
	softCapMultiplier = 0.3, -- taux au-delà du plafond souple
	dailyCoinHardCap = 16000, -- au-delà : 0 pièce d'activité (missions et premières fois exclues)
	dailyTokenCap = 40,
	dailyReputationCap = 150,
	minRunSeconds = 20, -- une participation plus courte ne rapporte rien (validation serveur)
}

-- Récompense unique de fin de tutoriel (Economy.grant, raison "onboarding"). Valeur proposée à l'agent central :
-- sans elle, un débutant met ~16 min à s'acheter le 1er équipement standard (cible : <= 12 min).
Economy.Onboarding = { tutorialCoins = 150, tutorialXp = 60 }

-- Budgets de pièces par type de mission (validés par tools/lib/validate_missions.luau).
Economy.MissionBudget = {
	daily = { min = 200, max = 400, xpMax = 250, tokensMax = 3 },
	weekly = { min = 800, max = 1500, xpMax = 1200, tokensMax = 12 },
	career = { min = 150, max = 9000, xpMax = 5000, tokensMax = 25 },
	sponsor = { min = 300, max = 3000, xpMax = 2500, tokensMax = 10 },
}
-- Une mission ne doit pas rapporter plus par minute estimée que la moyenne d'une course (voir Rewards).
Economy.MissionMaxCoinsPerMinuteFactor = 1.0

-- Droit d'inscription aux compétitions pro (licence "pro") : puits de pièces, pièces uniquement, aucun avantage.
-- Frais = round(feeRate * gain moyen de l'activité) ; décision agent central : ~5 %.
Economy.ProEntry = { feeRate = 0.05, activities = { "race", "slalom" }, license = "pro" }

-- Missions quotidiennes tirées par jour et par type de créneau.
Economy.DailyMissionSlots = { "easy", "medium", "hard" }
Economy.WeeklyMissionCount = 3

-- Journal de transactions : taille maximale gardée en mémoire par joueur.
Economy.LedgerSize = 50

-- Plafond d'un solde, protège contre l'overflow et les exploits non détectés.
Economy.MaxBalance = { coins = 5000000, tokens = 100000 }

return Economy
