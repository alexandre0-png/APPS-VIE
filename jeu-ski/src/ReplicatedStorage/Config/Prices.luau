--!strict
-- Prix en pièces de l'équipement. Prix en Robux : session Boutique (hors périmètre).
-- price = round50(tier.min + (tier.max - tier.min) * slotWeight). Le prestige reste cosmétique (power = 0).

local Prices = {}

Prices.TierOrder = { "starter", "standard", "intermediate", "advanced", "expert", "prestige" }

-- power : rang de performance 0..4 consommé par Glisse (0 = purement visuel). Plafond de bonus décidé par Glisse.
Prices.Tiers = {
	starter = { min = 0, max = 0, power = 0, cosmeticOnly = false },
	standard = { min = 500, max = 1500, power = 1, cosmeticOnly = false },
	intermediate = { min = 2000, max = 4000, power = 2, cosmeticOnly = false },
	advanced = { min = 5000, max = 9000, power = 3, cosmeticOnly = false },
	expert = { min = 10000, max = 18000, power = 4, cosmeticOnly = false },
	prestige = { min = 20000, max = 35000, power = 0, cosmeticOnly = true },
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
