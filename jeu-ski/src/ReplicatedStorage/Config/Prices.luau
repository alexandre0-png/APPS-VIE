-- Config/Prices : prix en pièces de l'équipement (VALEURS DE TEST, CDC-SYNTHESE). Prix en Robux : Config/Products.
-- price = round50(tier.min + (tier.max - tier.min) * slotWeight). Prestige = purement visuel (power = 0).

local Prices = {}

-- power : rang de performance 0..4 transmis à Glisse (0 = purement visuel). Le plafond d'effet appartient à Glisse.
Prices.Tiers = {
	beginner = { min = 0, max = 0, power = 0 },
	standard = { min = 500, max = 1500, power = 1 },
	intermediate = { min = 2000, max = 4000, power = 2 },
	advanced = { min = 5000, max = 9000, power = 3 },
	expert = { min = 10000, max = 18000, power = 4 },
	prestige = { min = 20000, max = 35000, power = 0, cosmeticOnly = true },
}

Prices.TierOrder = { "beginner", "standard", "intermediate", "advanced", "expert", "prestige" }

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

-- Puits récurrent : collection cosmétique saisonnière achetable en pièces (cosmétique pur, aucun avantage de performance).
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
