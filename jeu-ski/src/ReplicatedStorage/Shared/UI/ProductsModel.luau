-- Shared/UI/ProductsModel : écran des produits Robux (5 produits) : lignes affichables, machine d'états du bouton d'achat,
-- libellés. Pur (Products et Items injectés), testé sous Lune. Aucune décision économique : le serveur valide tout ;
-- robux / priceLabel = prix de BASE (Config/Products), repli de PriceModel qui lit le prix réel du joueur (prix régionaux).

local ProductsModel = {}

-- Ordre d'affichage (passes, saison, packs).
ProductsModel.Order = { "station_vip", "double_progress", "season_pass_premium", "starter", "mountain" }

ProductsModel.State = {
	IDLE = "idle",
	LOADING = "loading", -- fenêtre d'achat Roblox ouverte
	CONFIRMING = "confirming", -- payé, confirmation serveur en cours (jusqu'à ~90 s pour un passe)
	SUCCESS = "success", -- confirmé : animation de succès courte
	OWNED = "owned",
	FAILED = "failed", -- non confirmé : « Réessayer »
	UNAVAILABLE = "unavailable", -- hors vente
}
local S = ProductsModel.State

-- state : { owned : { [key] = true } } renvoyé par la remote ProductsState.
-- blocked : { [clé] = true } (prix réel différent du prix configuré : vente bloquée par le serveur) ;
-- season : { nameKey, endsAt, saleOpen } (fin de saison affichée pour le Season Pass premium ; endsAt 0 = aucune fin annoncée).
function ProductsModel.rows(products, items, owned: { [string]: boolean }?, blocked: { [string]: boolean }?, season: any?)
	local out = {}
	for _, key in ProductsModel.Order do
		local def = products.GamePasses[key] or products.Bundles[key]
		if def then
			local kind = if products.GamePasses[key] then "gamepass" else "product"
			local contents = {}
			for _, id in def.items or {} do
				local item = items.byId(id)
				if item then
					table.insert(contents, { id = id, slot = item.slot, rarity = item.rarity, nameKey = item.nameKey, name = item.name })
				end
			end
			table.insert(out, {
				key = key,
				id = def.id,
				kind = kind,
				robux = def.robux,
				priceLabel = "R$ " .. tostring(def.robux),
				onSale = def.onSale == true and def.id ~= 0 and not (blocked and blocked[key]) and not (def.season and season and season.saleOpen == false),
				seasonNameKey = if def.season and season then season.nameKey else nil,
				seasonEndsAt = if def.season and season and type(season.endsAt) == "number" and season.endsAt > 0 then season.endsAt else nil,
				seasonEnding = def.season and season ~= nil and season.saleOpen == false,
				nameKey = def.nameKey,
				descKey = def.descKey,
				iconFile = def.iconFile,
				-- Repli : sans image valide (id absent ou mal formé), l'interface affiche un repère de couleur.
				iconAsset = if type(def.iconAsset) == "string" and string.match(def.iconAsset, "^rbxassetid://%d+$") then def.iconAsset else nil,
				contents = contents,
				canPreview = #contents > 0, -- « Essayer » : cosmétiques seulement
				owned = owned ~= nil and owned[key] == true,
			})
		end
	end
	return out
end

function ProductsModel.initial(row): string
	if row.owned then
		return S.OWNED
	elseif not row.onSale then
		return S.UNAVAILABLE
	end
	return S.IDLE
end

-- Événements : "click" | "busy" (achat déjà en attente côté serveur) | "cancel" (fenêtre fermée sans achat) | "purchased" (payé) | "granted" | "failed" | "timeout" |
-- "settle" (fin de l'animation de succès) | "owned" (synchronisation serveur).
-- Retour : nouvel état, action ("prompt" = envoyer PromptPurchase, un seul envoi par clic accepté).
function ProductsModel.step(state: string, event: string): (string, string?)
	if event == "owned" then
		return S.OWNED, nil
	end
	if event == "click" then
		if state == S.IDLE or state == S.FAILED then
			return S.LOADING, "prompt"
		end
		return state, nil -- double clic, achat en cours, déjà possédé, indisponible : ignoré
	end
	if state == S.LOADING then
		if event == "busy" then
			return S.CONFIRMING, nil -- un achat de ce produit est déjà en attente : on attend son issue
		elseif event == "cancel" then
			return S.IDLE, nil
		elseif event == "purchased" then
			return S.CONFIRMING, nil
		elseif event == "granted" then
			return S.SUCCESS, nil
		elseif event == "failed" or event == "timeout" then
			return S.FAILED, nil
		end
	elseif state == S.CONFIRMING then
		if event == "granted" then
			return S.SUCCESS, nil
		elseif event == "failed" or event == "timeout" then
			return S.FAILED, nil
		end
	elseif state == S.SUCCESS and event == "settle" then
		return S.OWNED, nil
	end
	return state, nil
end

-- Événement du client à partir du statut envoyé par le serveur (remote PurchaseResult).
function ProductsModel.eventOfStatus(status: string): string?
	if status == "cancelled" then
		return "cancel"
	elseif status == "pending" then
		return "purchased"
	elseif status == "granted" then
		return "granted"
	elseif status == "failed" then
		return "failed"
	elseif status == "busy" then
		return "busy"
	end
	return nil
end

-- Aspect du bouton : { textKey, enabled, spinner, equip }.
function ProductsModel.button(state: string)
	if state == S.IDLE then
		return { textKey = "shop.robux.buy", enabled = true, spinner = false }
	elseif state == S.LOADING then
		return { textKey = "shop.robux.loading", enabled = false, spinner = true }
	elseif state == S.CONFIRMING then
		return { textKey = "shop.robux.confirming", enabled = false, spinner = true }
	elseif state == S.SUCCESS then
		return { textKey = "shop.robux.success", enabled = false, spinner = false, celebrate = true }
	elseif state == S.OWNED then
		return { textKey = "shop.robux.owned", enabled = false, spinner = false }
	elseif state == S.FAILED then
		return { textKey = "shop.robux.retry", enabled = true, spinner = false, errorKey = "shop.robux.error" }
	end
	return { textKey = "shop.robux.unavailable", enabled = false, spinner = false }
end

return ProductsModel
