-- ItemPricing : prix en pièces d'un objet du catalogue, dérivé de Config/Prices (une seule définition des prix).
-- Logique pure : le module Prices est passé en paramètre (Roblox : module Prices du dossier Config ; tests : chargé sous Lune).

local ItemPricing = {}

-- Règle (décision centrale 2026-12-14) : un emplacement absent de Prices.SlotWeights prend le poids de l'emplacement
-- de catégorie équivalente ; aucun poids propre à la Boutique.
--   véhicule (ski, snowboard, effet de glisse attaché à la planche) -> vehicle
--   chaussures et fixations (matériel de liaison)                   -> boots
--   haut et bas du corps, sac                                       -> jacket
--   gants et bâtons (matériel tenu en main)                         -> gloves
--   casque, accessoire, emote (petits cosmétiques d'entrée)         -> helmet
ItemPricing.SlotGroup = {
	skis = "vehicle",
	snowboard = "vehicle",
	trail = "vehicle",
	boots_ski = "boots",
	boots_board = "boots",
	bindings_ski = "boots",
	bindings_board = "boots",
	jacket = "jacket",
	pants = "jacket",
	bag = "jacket",
	gloves = "gloves",
	poles = "gloves",
	goggles = "goggles",
	helmet = "helmet",
	accessory = "helmet",
	emote = "helmet",
}

-- Retour : prix entier en pièces, ou nil si l'objet ne se vend pas en pièces (source <> "shop") ou si l'emplacement est inconnu.
function ItemPricing.priceOf(prices, item): number?
	if item.source ~= "shop" then
		return nil
	end
	local group = ItemPricing.SlotGroup[item.slot]
	if group == nil or prices.SlotWeights[group] == nil or prices.Tiers[item.tier] == nil then
		return nil
	end
	return prices.priceOf(item.tier, group)
end

return ItemPricing
