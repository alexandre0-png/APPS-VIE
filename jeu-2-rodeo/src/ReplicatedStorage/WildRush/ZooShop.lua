-- ZooShop : boutique du zoo (logique PURE). Achats en pieces ; les objets Robux ne s'obtiennent que par un achat
-- confirme cote serveur (grantPurchase, appele par le gestionnaire de recu). AUCUN identifiant de Game Pass ou de
-- produit ici : seules des cles logiques (ProductKey) sont connues, les identifiants restent a brancher cote Studio.
local ZooData, ZooState
if script and script.Parent then
	ZooData = require(script.Parent:WaitForChild("ZooData"))
	ZooState = require(script.Parent:WaitForChild("ZooState"))
else
	ZooData = require("./ZooData")
	ZooState = require("./ZooState")
end

local Shop = {}

Shop.MAX_QTY = 20
Shop.MAX_RECEIPTS = 1000
Shop.MAX_RECEIPT_ID = 128

-- Catalogue pour l'interface : prix en pieces, ou mention Robux (clairement indiquee).
function Shop.catalog(state)
	local out = {}
	for _, d in ipairs(ZooData.Decorations) do
		if not d.Unlimited and not d.Exclusive then -- decors exclusifs : jamais en boutique
			table.insert(out, {
				Id = d.Id,
				Name = d.Name,
				Kind = d.Kind,
				Style = d.Style,
				Price = d.Price,
				Robux = d.Robux == true,
				Owned = state.inventory[d.Id] or 0,
			})
		end
	end
	return out
end

-- Achat en pieces. Retourne { ok, reason, coins, cost }.
function Shop.buy(state, itemId, qty, coins)
	local d = type(itemId) == "string" and ZooData.DecorationById[itemId] or nil
	if d == nil or d.Unlimited then
		return { ok = false, reason = "bad_item", coins = coins }
	end
	if d.Robux then
		return { ok = false, reason = "robux_only", coins = coins }
	end
	if d.Price <= 0 or d.Exclusive then
		return { ok = false, reason = "not_for_sale", coins = coins }
	end
	if not ZooState.isNumber(qty) or qty ~= math.floor(qty) or qty < 1 or qty > Shop.MAX_QTY then
		return { ok = false, reason = "bad_qty", coins = coins }
	end
	if (state.inventory[itemId] or 0) + qty > ZooState.MAX_COUNT then
		return { ok = false, reason = "inventory_full", coins = coins }
	end
	local cost = d.Price * qty
	if not ZooState.isNumber(coins) or coins < cost then
		return { ok = false, reason = "not_enough_coins", coins = coins, cost = cost }
	end
	state.inventory[itemId] = (state.inventory[itemId] or 0) + qty
	return { ok = true, coins = coins - cost, cost = cost }
end

-- Objet Robux d'une cle de produit logique (nil si inconnue).
function Shop.itemForProductKey(key)
	if type(key) ~= "string" then
		return nil
	end
	if ZooData.Products[key] then
		return key -- produit compose (lot ou jeton) : pas un objet unique
	end
	for _, d in ipairs(ZooData.Decorations) do
		if d.Robux and d.ProductKey == key then
			return d.Id
		end
	end
	return nil
end

-- Rattrapage des decors exclusifs lies a un achat unique (profil.OneTimePacks) : livre ceux qui manquent (aucun effet si le
-- drapeau est deja pose). Retourne le nombre de decors livres. Sert a la connexion (zoo indisponible au moment du recu).
function Shop.reconcilePacks(state, oneTimePacks)
	local n = 0
	if type(oneTimePacks) == "table" then
		for _, key in ipairs(oneTimePacks) do
			if ZooData.BonusFromPack[key] and ZooState.grantBonus(state, key) then
				n += 1
			end
		end
	end
	return n
end

-- Ramene la table de recus a `max` entrees (ordre alphabetique des identifiants : deterministe).
function Shop.pruneReceipts(grants, max)
	local ids = {}
	for id in pairs(grants) do
		table.insert(ids, id)
	end
	if #ids <= max then
		return
	end
	-- les recus de produits payants du zoo sont gardes en dernier (jamais elagues tant qu'il reste autre chose)
	table.sort(ids, function(a, b)
		local pa, pb = ZooData.Products[grants[a]] ~= nil, ZooData.Products[grants[b]] ~= nil
		if pa ~= pb then
			return not pa
		end
		return a < b
	end)
	for i = 1, #ids - max do
		grants[ids[i]] = nil
	end
end

-- Attribue un achat Robux CONFIRME (recu valide cote serveur). Idempotent par identifiant de recu.
-- Retourne ok, raison. Ne retire jamais de Robux : l'attribution est le seul effet.
function Shop.grantPurchase(state, productKey, receiptId)
	if type(receiptId) ~= "string" or #receiptId == 0 or #receiptId > Shop.MAX_RECEIPT_ID then
		return false, "bad_receipt"
	end
	local item = Shop.itemForProductKey(productKey)
	if item == nil then
		return false, "unknown_product"
	end
	if state.robuxGrants[receiptId] then
		return true, "duplicate" -- deja attribue : le recu peut etre confirme sans re-donner l'objet
	end
	Shop.pruneReceipts(state.robuxGrants, Shop.MAX_RECEIPTS - 1) -- un achat confirme n'est jamais refuse : on oublie les plus anciens
	state.robuxGrants[receiptId] = productKey
	local product = ZooData.Products[productKey]
	if product then
		for id, n in pairs(product.Items or {}) do
			state.inventory[id] = math.min((state.inventory[id] or 0) + n, ZooState.MAX_COUNT)
		end
	else
		state.inventory[item] = math.min((state.inventory[item] or 0) + 1, ZooState.MAX_COUNT)
	end
	return true, nil
end

return Shop
