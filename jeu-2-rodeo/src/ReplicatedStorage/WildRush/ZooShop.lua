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
Shop.RESERVED = { "roblox", "admin", "moderat", "staff", "support", "official", "officiel" }
Shop.MAX_RECEIPTS = 1000
Shop.MAX_RECEIPT_ID = 48

-- Catalogue pour l'interface : prix en pieces, ou mention Robux (clairement indiquee).
function Shop.catalog(state)
	local out = {}
	for _, d in ipairs(ZooData.Decorations) do
		if not d.Unlimited then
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
	if d.Price <= 0 then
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

-- Jetons de renommage disponibles : recus de renommage confirmes moins renommages deja faits.
function Shop.renameTokens(state)
	return math.max(0, (state.renamesBought or 0) - (state.renamesUsed or 0))
end

-- Nom valide : 3 a 24 caracteres, lettres (accents compris), chiffres, espace, tiret, apostrophe ; pas d'espaces en trop.
function Shop.validName(name)
	if type(name) ~= "string" or #name > 4 * ZooData.NameMaxLength then
		return nil -- entree bornee avant tout traitement
	end
	local trimmed = name:gsub("^ +", ""):gsub(" +$", ""):gsub(" +", " ") -- seuls les espaces simples sont admis (retours a la ligne et tabulations refuses plus bas)
	local length = utf8.len(trimmed)
	if length == nil or length < ZooData.NameMinLength or length > ZooData.NameMaxLength then
		return nil
	end
	for _, code in utf8.codes(trimmed) do
		local ok = (code >= 48 and code <= 57)
			or (code >= 65 and code <= 90)
			or (code >= 97 and code <= 122)
			or code == 32
			or code == 45
			or code == 39
			or (code >= 192 and code <= 255 and code ~= 215 and code ~= 247)
		if not ok then
			return nil
		end
	end
	local lower = trimmed:lower()
	for _, word in ipairs(Shop.RESERVED) do
		if lower:find(word, 1, true) then
			return nil -- pas d'usurpation (equipe, moderation)
		end
	end
	return trimmed
end

-- Renomme le zoo en consommant un jeton. `filtered` : texte deja filtre par le serveur (TextService) ou nil si refuse.
function Shop.rename(state, name, filter)
	local clean = Shop.validName(name)
	if clean == nil then
		return false, "bad_name"
	end
	if Shop.renameTokens(state) < 1 then
		return false, "no_rename_token"
	end
	state.renamesUsed = (state.renamesUsed or 0) + 1 -- jeton reserve AVANT le filtre : deux demandes simultanees ne le depensent pas deux fois
	if filter then
		local filtered = filter(clean)
		if filtered == nil or Shop.validName(filtered) == nil then
			state.renamesUsed -= 1
			return false, "name_filtered"
		end
		clean = filtered
	end
	state.name = clean
	return true, nil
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
	if product and product.RenameToken then
		state.renamesBought = math.min((state.renamesBought or 0) + 1, 1e6) -- compteur propre : survit a l'elagage des recus
	end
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
