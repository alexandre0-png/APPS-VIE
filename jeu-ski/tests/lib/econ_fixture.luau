-- Fixture des tests de mécanique Economy : valeurs FIGÉES, indépendantes des valeurs économiques réelles
-- (session Économie) pour que les tests vérifient la mécanique (plafonds, troncature, idempotence) et non le réglage.
-- La cohérence des vraies valeurs est vérifiée par tests/config.luau et tests/economy.test.luau.
local Fx = {}

Fx.config = {
	Currencies = { "coins", "tokens" },
	GrantableStats = { "xp", "reputation" },
	StartingBalances = { coins = 0, tokens = 0, xp = 0, reputation = 0 },
	MaxBalance = { coins = 10000000, tokens = 100000, xp = 1000000000 },
	DailyCaps = { coins = 12000, tokens = 120, xp = 8000 },
	MaxMultiplier = 3,
	SpendReasons = { shop_item = true, competition_entry = true, customization = true, admin_test = true },
	JournalSizeMemory = 200,
	JournalSizePersisted = 30,
	RecentTxKept = 64,
}

local function act(caps)
	return { maxPerGrant = caps, exemptDailyCap = false, studioOnly = false }
end

Fx.reasons = {
	descent_small = act({ coins = 210, xp = 120 }),
	race = act({ coins = 540, tokens = 9, xp = 300 }),
	exploration = act({ coins = 900, xp = 450 }),
	mission_weekly = act({ coins = 4500, tokens = 30, xp = 2400 }),
	purchase = { maxPerGrant = { coins = 75000 }, exemptDailyCap = true, studioOnly = false },
	refund = { maxPerGrant = { coins = 35000, tokens = 100 }, exemptDailyCap = true, studioOnly = false },
	admin_test = { maxPerGrant = { coins = 10000, tokens = 100, xp = 10000 }, exemptDailyCap = true, studioOnly = true },
}

return Fx
