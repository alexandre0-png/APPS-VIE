-- Config/Items : catalogue d'équipements (SQUELETTE DE TEST, contenu définitif fourni par les sessions Économie/Boutique).
-- price en pièces, obligatoirement dans la fourchette de Prices.Tiers[tier] (vérifié par tests/config.luau).

local Items = {}

Items.List = {
	{ id = "ski_starter", slot = "skis", tier = "beginner", price = 0, nameKey = "item.ski_starter" },
	{ id = "board_starter", slot = "snowboard", tier = "beginner", price = 0, nameKey = "item.board_starter" },
	{ id = "ski_allmountain", slot = "skis", tier = "standard", price = 900, nameKey = "item.ski_allmountain" },
	{
		id = "board_freestyle",
		slot = "snowboard",
		tier = "intermediate",
		price = 2500,
		nameKey = "item.board_freestyle",
	},
	{ id = "jacket_alpine", slot = "jacket", tier = "standard", price = 600, nameKey = "item.jacket_alpine" },
}

Items.StarterIds = { "ski_starter", "board_starter" }

return Items
