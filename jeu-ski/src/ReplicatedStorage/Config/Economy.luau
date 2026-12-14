-- Config/Economy : règles de l'économie (VALEURS DE TEST). Aucune valeur économique en dur ailleurs.

local Economy = {}

-- Monnaies gérées par Economy.grant / Economy.spend (identifiants internes, non traduits).
Economy.Currencies = { "coins", "tokens", "xp" }

-- Solde d'un nouveau joueur.
Economy.StartingBalances = { coins = 0, tokens = 0, xp = 0 }

-- Plafond absolu de solde (au-delà : versement tronqué et journalisé).
Economy.MaxBalance = { coins = 10000000, tokens = 100000, xp = 1000000000 }

-- Anti-farm (valeurs Économie). Les multiplicateurs de répétition s'appliquent au même contenu (piste + mode) dans la fenêtre.
-- Le plafond souple est appliqué par Progression/Payout.luau ; le plafond dur est DailyCaps.coins (appliqué par Economy.grant).
Economy.AntiFarm = {
	windowSeconds = 3600,
	repeatMultiplier = { 1.0, 0.8, 0.6, 0.4, 0.25 }, -- 1re, 2e, 3e, 4e, 5e et suivantes
	dailyCoinSoftCap = 10000, -- pièces d'activités par jour UTC avant réduction
	softCapMultiplier = 0.3, -- taux au-delà du plafond souple
	dailyCoinHardCap = 16000, -- au-delà : 0 pièce d'activité (missions de carrière, premières fois et tutoriel exclus)
	dailyTokenCap = 40,
	dailyReputationCap = 150,
	minRunSeconds = 20, -- une participation plus courte ne rapporte rien (validation serveur)
}

-- Plafonds par jour UTC, toutes activités confondues (hors raisons exemptées : achats, remboursements, carrière).
-- Pièces et jetons dérivent de AntiFarm (une seule définition) ; l'XP reste un garde-fou technique.
Economy.DailyCaps = { coins = Economy.AntiFarm.dailyCoinHardCap, tokens = Economy.AntiFarm.dailyTokenCap, xp = 8000 }

-- Droit d'inscription aux compétitions pro (licence "pro") : puits de pièces, pièces uniquement, aucun avantage.
-- Frais = round(feeRate * gain moyen de l'activité) ; dépensé via Economy.spend(player, "competition_entry", ...).
Economy.ProEntry = { feeRate = 0.05, activities = { "race", "slalom" }, license = "pro" }

-- Missions : un créneau quotidien par entrée, N missions hebdomadaires distinctes.
Economy.DailyMissionSlots = { "easy", "medium", "hard" }
Economy.WeeklyMissionCount = 3

-- Multiplicateur maximal accepté sur une récompense d'activité (ex. passe +50 % pièces x événement double).
-- Un versement > max(Rewards) * MaxMultiplier est refusé (indique un bug ou une triche côté appelant).
Economy.MaxMultiplier = 3

-- Raisons système (hors activités). maxPerGrant : plafond par versement ; exemptDailyCap : non compté dans DailyCaps.
-- La raison "purchase" prend son plafond dans Config.Products (pack le plus gros) : voir ReasonTable.
Economy.SystemReasons = {
	purchase = { exemptDailyCap = true },
	refund = { exemptDailyCap = true, maxPerGrant = { coins = 35000, tokens = 100 } },
	-- Récompenses de paliers du Season Pass (Config/Season, session Boutique) : jamais tronquées par les plafonds journaliers.
	season_reward = { exemptDailyCap = true, maxPerGrant = { coins = 1000 } },
	admin_test = { exemptDailyCap = true, maxPerGrant = { coins = 10000, tokens = 100, xp = 10000 }, studioOnly = true },
}

-- Raisons de dépense acceptées par Economy.spend.
Economy.SpendReasons = {
	shop_item = true,
	competition_entry = true,
	customization = true,
	cosmetic = true,
	admin_test = true,
}

-- Journal : nombre d'entrées gardées en mémoire par joueur et nombre persisté dans PlayerData.
Economy.JournalSizeMemory = 200
Economy.JournalSizePersisted = 30
-- Identifiants de transaction mémorisés pour l'idempotence (grant avec txId).
-- Au-delà, un appelant qui réessaie très tard pourrait verser deux fois : utiliser des txId uniques et réessayer vite.
Economy.RecentTxKept = 200

return Economy
