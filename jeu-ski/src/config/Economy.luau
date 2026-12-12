-- Config/Economy : règles de l'économie (VALEURS DE TEST). Aucune valeur économique en dur ailleurs.

local Economy = {}

-- Monnaies gérées par Economy.grant / Economy.spend (identifiants internes, non traduits).
Economy.Currencies = { "coins", "tokens", "xp" }

-- Solde d'un nouveau joueur.
Economy.StartingBalances = { coins = 0, tokens = 0, xp = 0 }

-- Plafond absolu de solde (au-delà : versement tronqué et journalisé).
Economy.MaxBalance = { coins = 10000000, tokens = 100000, xp = 1000000000 }

-- Plafonds anti-farm par jour UTC, toutes activités confondues (hors raisons exemptées : achats, remboursements).
Economy.DailyCaps = { coins = 12000, tokens = 120, xp = 8000 }

-- Multiplicateur maximal accepté sur une récompense d'activité (ex. passe +50 % pièces x événement double).
-- Un versement > max(Rewards) * MaxMultiplier est refusé (indique un bug ou une triche côté appelant).
Economy.MaxMultiplier = 3

-- Raisons système (hors activités). maxPerGrant : plafond par versement ; exemptDailyCap : non compté dans DailyCaps.
-- La raison "purchase" prend son plafond dans Config.Products (pack le plus gros) : voir ReasonTable.
Economy.SystemReasons = {
	purchase = { exemptDailyCap = true },
	refund = { exemptDailyCap = true, maxPerGrant = { coins = 35000, tokens = 100 } },
	-- Récompenses de paliers du Season Pass (Config/Season) : jamais tronquées par le plafond journalier.
	season_reward = { exemptDailyCap = true, maxPerGrant = { coins = 1000 } },
	admin_test = { exemptDailyCap = true, maxPerGrant = { coins = 10000, tokens = 100, xp = 10000 }, studioOnly = true },
}

-- Raisons de dépense acceptées par Economy.spend.
Economy.SpendReasons = {
	shop_item = true,
	competition_entry = true,
	customization = true,
	admin_test = true,
}

-- Journal : nombre d'entrées gardées en mémoire par joueur et nombre persisté dans PlayerData.
Economy.JournalSizeMemory = 200
Economy.JournalSizePersisted = 30
-- Identifiants de transaction mémorisés pour l'idempotence (grant avec txId).
-- Au-delà, un appelant qui réessaie très tard pourrait verser deux fois : utiliser des txId uniques et réessayer vite.
Economy.RecentTxKept = 200

return Economy
