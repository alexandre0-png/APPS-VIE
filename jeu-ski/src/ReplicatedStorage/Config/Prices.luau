--!strict
-- Prix en pièces de l'équipement. Prix en Robux : session Boutique (hors périmètre).
-- price = round50(tier.min + (tier.max - tier.min) * slotWeight). Aucun palier ne donne de puissance : le prix ne conditionne aucun avantage de course ni de bataille (zéro pay-to-win).

local Prices = {}

Prices.TierOrder = { "starter", "standard", "intermediate", "advanced", "expert", "prestige" }

-- Les paliers ne portent que des prix : aucun rang de performance (décision centrale 2026-12-14).
Prices.Tiers = {
	starter = { min = 0, max = 0, cosmeticOnly = false },
	standard = { min = 500, max = 1500, cosmeticOnly = false },
	intermediate = { min = 2000, max = 4000, cosmeticOnly = false },
	advanced = { min = 5000, max = 9000, cosmeticOnly = false },
	expert = { min = 10000, max = 18000, cosmeticOnly = false },
	prestige = { min = 20000, max = 35000, cosmeticOnly = true },
}

-- Poids des emplacements dans la fourchette du palier (0 = prix minimal, 1 = prix maximal).
Prices.SlotWeights = {
	helmet = 0,
	goggles = 0.1,
	gloves = 0.15,
	boots = 0.5,
	jacket = 0.6,
	vehicle = 1.0, -- ski ou snowboard
}

-- Ordre d'achat suivi par le simulateur : du moins cher au plus cher dans chaque palier.
Prices.SlotOrder = { "helmet", "goggles", "gloves", "boots", "jacket", "vehicle" }

-- Puits récurrent : collection cosmétique saisonnière achetable en pièces.
Prices.Cosmetics = { itemsPerSeason = 24, min = 800, max = 6000, seasonDays = 30 }

function Prices.priceOf(tier: string, slot: string): number
	local t = Prices.Tiers[tier]
	local w = Prices.SlotWeights[slot]
	local raw = t.min + (t.max - t.min) * w
	return math.floor(raw / 50 + 0.5) * 50
end

function Prices.kitCost(tier: string): number
	local total = 0
	for _, slot in Prices.SlotOrder do
		total += Prices.priceOf(tier, slot)
	end
	return total
end

return Prices
