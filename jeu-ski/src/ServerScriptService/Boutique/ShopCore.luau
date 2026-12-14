-- ShopCore : achat d'un objet en PIÈCES (boutique du jeu, aucun Robux ici). Logique pure, dépendances injectées.
-- Ordre : validations -> dépense atomique (Economy.spend) -> ajout à l'inventaire -> remboursement si l'ajout échoue.
-- Le client ne fournit que l'identifiant de l'objet ; le prix vient de Config/Prices via ItemPricing.

local ShopCore = {}
ShopCore.__index = ShopCore

ShopCore.Errors = {
	UNKNOWN_ITEM = "unknown_item",
	NOT_FOR_SALE = "not_for_sale",
	ALREADY_OWNED = "already_owned",
	INSUFFICIENT_FUNDS = "insufficient_funds",
	BUSY = "busy",
	NOT_LOADED = "not_loaded",
}

local E = ShopCore.Errors

-- deps :
--   catalog   : Config/Items
--   priceOf(item) -> pièces | nil   (ItemPricing.priceOf(Prices, item) ; aucun prix dans Config/Items)
--   owns(player, itemId) -> boolean | nil (nil = profil non chargé)
--   addItem(player, itemId) -> ok, err?        (ajoute à l'inventaire)
--   spend(player, coins) -> ok, err?           (Economy.spend "shop_item")
--   refund(player, coins, txId) -> ok          (Economy.grant "refund")
--   newId() -> identifiant unique entre serveurs (GUID) pour le txId de remboursement
--   now() -> secondes ; cooldown (secondes)
function ShopCore.new(deps)
	return setmetatable({
		deps = deps,
		busy = {}, -- [player] = true pendant un achat
		last = {}, -- [player] = horodatage du dernier achat accepté
	}, ShopCore)
end

function ShopCore:forget(player)
	self.busy[player] = nil
	self.last[player] = nil
end

-- Retour : ok, err?, price?
function ShopCore:buy(player, itemId: string)
	local d = self.deps
	local item = type(itemId) == "string" and d.catalog.byId(itemId) or nil
	if not item then
		return false, E.UNKNOWN_ITEM
	end
	local price = d.priceOf(item)
	if item.source ~= "shop" or type(price) ~= "number" or price <= 0 then
		return false, E.NOT_FOR_SALE
	end
	if self.busy[player] then
		return false, E.BUSY
	end
	local now = d.now()
	if self.last[player] and now - self.last[player] < d.cooldown then
		return false, E.BUSY
	end
	local owned = d.owns(player, itemId)
	if owned == nil then
		return false, E.NOT_LOADED
	end
	if owned then
		return false, E.ALREADY_OWNED
	end
	self.busy[player] = true
	self.last[player] = now
	local ok, err = d.spend(player, price)
	if not ok then
		self.busy[player] = nil
		if err == "insufficient_funds" then
			return false, E.INSUFFICIENT_FUNDS
		end
		return false, err or E.NOT_LOADED
	end
	local added, addErr = d.addItem(player, itemId)
	if not added then
		d.refund(player, price, "shopref:" .. d.newId())
		self.busy[player] = nil
		return false, addErr or E.NOT_LOADED
	end
	self.busy[player] = nil
	return true, nil, price
end

return ShopCore
