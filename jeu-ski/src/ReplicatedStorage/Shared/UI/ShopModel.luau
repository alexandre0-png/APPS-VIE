-- Shared/UI/ShopModel : catalogue de la boutique en pièces et écran Équipement. Pur (Items et priceOf injectés).
-- Aucune décision économique : le prix affiché vient de Config/Prices (via ItemPricing) et le serveur valide chaque achat.

local ShopModel = {}

local function isCompatible(slotDef, discipline: string): boolean
	return slotDef.discipline == "both" or slotDef.discipline == discipline
end

-- Nom affiché : clé traduite si l'objet en a une, sinon « <emplacement> <nom propre> » (noms propres non traduits).
function ShopModel.displayName(item, t: (string) -> string): string
	if item.nameKey then
		return t(item.nameKey)
	end
	return t("slot." .. item.slot) .. " " .. item.name
end

-- Objets vendables en pièces, triés par emplacement (ordre du catalogue) puis par prix. owned : { [id] = true }.
function ShopModel.entries(items, priceOf: (any) -> number?, owned: { [string]: boolean })
	local rank = {}
	for i, slot in items.SlotOrder do
		rank[slot] = i
	end
	local out = {}
	for _, item in items.List do
		if item.source == "shop" then
			local price = priceOf(item)
			if price then
				table.insert(out, {
					id = item.id,
					slot = item.slot,
					item = item,
					rarity = item.rarity,
					price = price,
					owned = owned[item.id] == true,
				})
			end
		end
	end
	table.sort(out, function(a, b)
		if rank[a.slot] ~= rank[b.slot] then
			return (rank[a.slot] or 99) < (rank[b.slot] or 99)
		end
		if a.price ~= b.price then
			return a.price < b.price
		end
		return a.id < b.id
	end)
	return out
end

-- Emplacements ayant au moins un objet en vente (ordre du catalogue).
function ShopModel.slotsWithEntries(items, entries): { string }
	local present, out = {}, {}
	for _, e in entries do
		present[e.slot] = true
	end
	for _, slot in items.SlotOrder do
		if present[slot] then
			table.insert(out, slot)
		end
	end
	return out
end

-- Vue « Tous » : ce que le joueur peut acheter maintenant (non possédé, à sa portée, du moins cher au plus cher), puis le reste dans l'ordre du
-- catalogue. Le tri est fait à l'ouverture de la liste, pas à chaque achat : la carte achetée reste sous le doigt.
function ShopModel.affordableFirst(entries, coins: number)
	local now, later = {}, {}
	for _, e in entries do
		table.insert(if not e.owned and e.price <= coins then now else later, e)
	end
	local rank = {}
	for i, e in now do
		rank[e.id] = i
	end
	table.sort(now, function(a, b)
		if a.price ~= b.price then
			return a.price < b.price
		end
		return rank[a.id] < rank[b.id]
	end)
	return table.move(later, 1, #later, #now + 1, now)
end

-- Remet `entries` dans l'ordre d'identifiants `order` (ordre affiché avant un achat ou un gain).
function ShopModel.keepOrder(entries, order: { string })
	local rank = {}
	for i, id in order do
		rank[id] = i
	end
	local out = table.clone(entries)
	table.sort(out, function(a, b)
		return (rank[a.id] or math.huge) < (rank[b.id] or math.huge)
	end)
	return out
end

-- Où porter un objet possédé : clé pour EquipItem, et vrai s'il est déjà porté.
function ShopModel.wear(items, item, equipped: { [string]: string }): (string, boolean)
	local row = { keys = items.Slots[item.slot].keys, equipped = equipped }
	return ShopModel.equipKey(row, item.id), ShopModel.isEquipped(row, item.id) ~= nil
end

function ShopModel.filterBySlot(entries, slot: string?)
	if not slot then
		return entries
	end
	local out = {}
	for _, e in entries do
		if e.slot == slot then
			table.insert(out, e)
		end
	end
	return out
end

-- Équipement : emplacements compatibles avec la discipline, objets possédés, clés équipées.
-- Retour : liste de { slot, keys, owned = { item… }, equipped = { [key] = itemId } }.
function ShopModel.equipment(items, inventory: { [string]: boolean }, equipped: { [string]: string }, discipline: string)
	local out = {}
	for _, slot in items.SlotOrder do
		local def = items.Slots[slot]
		if def and isCompatible(def, discipline) then
			local owned = {}
			for _, item in items.List do
				if item.slot == slot and inventory[item.id] == true then
					table.insert(owned, item)
				end
			end
			if #owned > 0 then
				local current = {}
				for _, key in def.keys do
					current[key] = equipped[key]
				end
				table.insert(out, { slot = slot, keys = def.keys, owned = owned, equipped = current })
			end
		end
	end
	return out
end

-- Clé à passer à EquipItem pour un emplacement à plusieurs clés (emotes) : déjà équipé, sinon première libre, sinon la première.
function ShopModel.equipKey(slotRow, itemId: string): string
	for _, key in slotRow.keys do
		if slotRow.equipped[key] == itemId then
			return key
		end
	end
	for _, key in slotRow.keys do
		if slotRow.equipped[key] == nil then
			return key
		end
	end
	return slotRow.keys[1]
end

function ShopModel.isEquipped(slotRow, itemId: string): string?
	for _, key in slotRow.keys do
		if slotRow.equipped[key] == itemId then
			return key
		end
	end
	return nil
end

-- Clé de Locale d'une erreur serveur (« unknown_item » ou « shop.err.x » -> « shop.err.x ») ; repli générique.
function ShopModel.errorKey(err: any, known: (string) -> boolean): string
	if type(err) == "string" then
		local key = if string.sub(err, 1, 5) == "shop." or string.sub(err, 1, 7) == "season." then err else "shop.err." .. err
		if known(key) then
			return key
		end
	end
	return "ui.common.error.body"
end

return ShopModel
