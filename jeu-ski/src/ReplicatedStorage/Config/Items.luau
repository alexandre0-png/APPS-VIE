-- Config/Items : catalogue d'équipements (SQUELETTE DE TEST, contenu définitif fourni par les sessions Économie/Boutique).
-- Pas de prix ici : le prix en pièces vient de Prices.priceOf(tier, slot) (une seule définition, session Économie).
-- slot ∈ Prices.SlotWeights ; vehicle = ski ou snowboard (champ kind).

local Items = {}

Items.List = {
	{ id = "ski_starter", slot = "vehicle", kind = "ski", tier = "starter", nameKey = "item.ski_starter" },
	{ id = "board_starter", slot = "vehicle", kind = "snowboard", tier = "starter", nameKey = "item.board_starter" },
	{ id = "ski_allmountain", slot = "vehicle", kind = "ski", tier = "standard", nameKey = "item.ski_allmountain" },
	{ id = "board_freestyle", slot = "vehicle", kind = "snowboard", tier = "intermediate", nameKey = "item.board_freestyle" },
	{ id = "jacket_alpine", slot = "jacket", tier = "standard", nameKey = "item.jacket_alpine" },
}

Items.StarterIds = { "ski_starter", "board_starter" }

return Items
