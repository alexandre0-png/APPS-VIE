-- Config/Prices : paliers de prix des équipements en pièces (VALEURS DE TEST, CDC-SYNTHESE).
-- Prestige = purement visuel (aucun avantage de performance).

local Prices = {}

Prices.Tiers = {
	beginner = { min = 0, max = 0 },
	standard = { min = 500, max = 1500 },
	intermediate = { min = 2000, max = 4000 },
	advanced = { min = 5000, max = 9000 },
	expert = { min = 10000, max = 18000 },
	prestige = { min = 20000, max = 35000, cosmeticOnly = true },
}

Prices.TierOrder = { "beginner", "standard", "intermediate", "advanced", "expert", "prestige" }

return Prices
