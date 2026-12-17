-- Shared/UI/PreviewModel : « essayer avant d'acheter » sur le personnage. Pur (Items et Config/Shop injectés).
-- Calcule l'équipement affiché à partir de l'équipement réel et des objets essayés ; AUCUN effet sur les données du
-- joueur (purement visuel, côté client). Compatibilité identique à InventoryCore:loadout : un objet de ski n'est pas
-- affiché en snowboard et inversement.

local PreviewModel = {}

-- equipped : { [clé] = itemId } réel ; tryIds : objets essayés ; discipline : "ski" | "snowboard".
-- Retour : { loadout = { [clé] = itemId }, applied = { itemId }, skipped = { { id, reason } } }
function PreviewModel.compose(items, shop, equipped, tryIds: { string }, discipline: string)
	local loadout = {}
	for key, id in equipped do
		local item = items.byId(id)
		if item then
			local d = items.Slots[item.slot].discipline
			if d == "both" or d == discipline then
				loadout[key] = id
			end
		end
	end
	local applied, skipped = {}, {}
	local maxItems = shop.Preview.maxPreviewItems
	for _, id in tryIds do
		local item = if type(id) == "string" then items.byId(id) else nil
		if not item then
			table.insert(skipped, { id = tostring(id), reason = "unknown" })
		elseif #applied >= maxItems then
			table.insert(skipped, { id = id, reason = "too_many" })
		else
			local slot = items.Slots[item.slot]
			if slot.discipline ~= "both" and slot.discipline ~= discipline then
				table.insert(skipped, { id = id, reason = "other_discipline" })
			else
				-- Emplacement visé : la première clé du type (emotes : la première clé libre de l'aperçu).
				local target = slot.keys[1]
				for _, k in slot.keys do
					if loadout[k] == nil then
						target = k
						break
					end
				end
				for k, v in loadout do
					if v == id then
						loadout[k] = nil -- un même objet n'occupe qu'un emplacement
					end
				end
				loadout[target] = id
				table.insert(applied, id)
			end
		end
	end
	return { loadout = loadout, applied = applied, skipped = skipped }
end

-- Objets à essayer pour un produit (cosmétiques du pack ou du passe).
function PreviewModel.itemsOfProduct(def): { string }
	return table.clone(def.items or {})
end

return PreviewModel
