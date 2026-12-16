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
--   log(level, msg)? journal des anomalies (exception, remboursement échoué)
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
	-- Exécution protégée : une exception ne doit ni bloquer le joueur (busy) ni laisser un débit sans objet.
	local spent, added = false, false
	local okCall, success, failure = pcall(function()
		local ok, err = d.spend(player, price)
		if not ok then
			return false, err
		end
		spent = true
		local a, e = d.addItem(player, itemId)
		if a then
			added = true
			return true
		end
		return false, e
	end)
	self.busy[player] = nil
	if okCall and success then
		return true, nil, price
	end
	if not spent then
		if okCall and failure == "insufficient_funds" then
			self.last[player] = nil -- un refus de fonds ne déclenche pas le délai entre achats
			return false, E.INSUFFICIENT_FUNDS
		end
		if not okCall and d.log then
			d.log("error", "achat " .. itemId .. " : exception avant débit : " .. tostring(success))
		end
		return false, if okCall then (failure or E.NOT_LOADED) else E.NOT_LOADED
	end
	-- Débité : si l'objet est tout de même possédé (exception après l'ajout), l'achat est réussi ; sinon remboursement.
	if added or d.owns(player, itemId) == true then
		return true, nil, price
	end
	local okRefund, refunded = pcall(d.refund, player, price, "shopref:" .. d.newId())
	if (not okRefund or not refunded) and d.log then
		d.log("error", "achat " .. itemId .. " : REMBOURSEMENT ÉCHOUÉ (" .. price .. " pièces), à rembourser manuellement")
	end
	return false, if okCall then (failure or E.NOT_LOADED) else E.NOT_LOADED
end

return ShopCore
