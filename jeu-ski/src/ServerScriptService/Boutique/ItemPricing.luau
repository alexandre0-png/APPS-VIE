-- ItemPricing : prix en pièces d'un objet du catalogue, dérivé de Config/Prices (une seule définition des prix).
-- Logique pure : le module Prices est passé en paramètre (Roblox : module Prices du dossier Config ; tests : chargé sous Lune).
-- Les emplacements absents de Prices.SlotWeights (bâtons, fixations, sac, accessoire, effet de glisse, emote, pantalon)
-- sont rattachés à un poids local PROPOSÉ à la session Économie (à valider ou à déplacer dans Config/Prices).

local ItemPricing = {}

-- Emplacement du catalogue -> clé de Prices.SlotWeights.
ItemPricing.SlotGroup = {
	skis = "vehicle",
	snowboard = "vehicle",
	boots_ski = "boots",
	boots_board = "boots",
	helmet = "helmet",
	goggles = "goggles",
	gloves = "gloves",
	jacket = "jacket",
	pants = "jacket",
}

-- Poids proposés (0 = prix minimal du palier, 1 = maximal) pour les emplacements sans poids dans Config/Prices.
ItemPricing.ExtraWeights = {
	poles = 0.3,
	bindings_ski = 0.4,
	bindings_board = 0.4,
	bag = 0.5,
	accessory = 0.05,
	trail = 0.8,
	emote = 0.2,
}

local function round50(x: number): number
	return math.floor(x / 50 + 0.5) * 50
end

-- Retour : prix entier en pièces, ou nil si l'objet ne se vend pas en pièces (source <> "shop") ou si l'emplacement est inconnu.
function ItemPricing.priceOf(prices, item): number?
	if item.source ~= "shop" then
		return nil
	end
	local group = ItemPricing.SlotGroup[item.slot]
	if group and prices.SlotWeights[group] ~= nil then
		return prices.priceOf(item.tier, group)
	end
	local w = ItemPricing.ExtraWeights[item.slot]
	local t = prices.Tiers[item.tier]
	if w == nil or t == nil then
		return nil
	end
	return round50(t.min + (t.max - t.min) * w)
end

return ItemPricing
