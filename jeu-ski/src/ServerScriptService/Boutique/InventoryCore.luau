-- InventoryCore : possession, équipement, compatibilité et tenues. Logique PURE (aucun service Roblox), testée sous Lune.
-- Données : inventory[itemId] = true ; equipped[clé d'emplacement] = itemId ; outfits["1".."N"] = { [clé] = itemId }.
-- Règle des mutateurs PlayerData : valider AVANT de modifier (une erreur en cours de mutation laisse l'état à moitié écrit).
-- La rareté est visuelle : rien ici ne lit de statistique.

local InventoryCore = {}
InventoryCore.__index = InventoryCore

InventoryCore.Errors = {
	UNKNOWN_ITEM = "unknown_item",
	NOT_OWNED = "not_owned",
	BAD_SLOT = "bad_slot",
	OUTFIT_SLOT = "outfit_slot",
}

local E = InventoryCore.Errors

-- catalog : module Config/Items (List, Slots, StarterIds, byId, slotOfKey).
function InventoryCore.new(catalog)
	return setmetatable({ catalog = catalog }, InventoryCore)
end

function InventoryCore:owns(inv, itemId: string): boolean
	return type(itemId) == "string" and inv[itemId] == true and self.catalog.byId(itemId) ~= nil
end

-- Ajoute un objet. Retour : "added" | "owned" | "unknown".
function InventoryCore:grant(inv, itemId: string): string
	if type(itemId) ~= "string" or self.catalog.byId(itemId) == nil then
		return "unknown"
	end
	if inv[itemId] == true then
		return "owned"
	end
	inv[itemId] = true
	return "added"
end

-- Clé d'emplacement visée : `key` si fournie (doit appartenir au type d'objet), sinon la première clé libre
-- (puis la première clé du type, remplacée). Retour : ok, err?, key?
function InventoryCore:canEquip(inv, equipped, itemId: string, key: string?)
	local item = type(itemId) == "string" and self.catalog.byId(itemId) or nil
	if not item then
		return false, E.UNKNOWN_ITEM
	end
	if inv[itemId] ~= true then
		return false, E.NOT_OWNED
	end
	local keys = self.catalog.Slots[item.slot].keys
	if key ~= nil then
		if self.catalog.slotOfKey(key) ~= item.slot then
			return false, E.BAD_SLOT
		end
		return true, nil, key
	end
	for _, k in keys do
		if equipped[k] == itemId then
			return true, nil, k -- déjà équipé : même emplacement
		end
	end
	for _, k in keys do
		if equipped[k] == nil then
			return true, nil, k
		end
	end
	return true, nil, keys[1]
end

-- Équipe un objet possédé. Un même objet n'occupe qu'un emplacement (emotes : déplacé). Retour : ok, err?, key?
function InventoryCore:equip(inv, equipped, itemId: string, key: string?)
	local ok, err, target = self:canEquip(inv, equipped, itemId, key)
	if not ok then
		return false, err
	end
	for k, id in equipped do
		if id == itemId and k ~= target then
			equipped[k] = nil
		end
	end
	equipped[target] = itemId
	return true, nil, target
end

function InventoryCore:unequip(equipped, key: string)
	if type(key) ~= "string" or self.catalog.slotOfKey(key) == nil then
		return false, E.BAD_SLOT
	end
	equipped[key] = nil
	return true
end

-- Objets de départ + retrait des équipements invalides (objet retiré du catalogue, non possédé, mauvaise clé).
-- Équipe les objets de départ sur les emplacements vides. Retour : true si quelque chose a changé.
function InventoryCore:sanitize(inv, equipped): boolean
	local changed = false
	for _, id in self.catalog.StarterIds do
		if inv[id] ~= true then
			inv[id] = true
			changed = true
		end
	end
	for key, id in equipped do
		local item = self.catalog.byId(id)
		if item == nil or inv[id] ~= true or self.catalog.slotOfKey(key) ~= item.slot then
			equipped[key] = nil
			changed = true
		end
	end
	for _, id in self.catalog.StarterIds do
		local item = self.catalog.byId(id)
		local key = self.catalog.Slots[item.slot].keys[1]
		local taken = false
		for _, k in self.catalog.Slots[item.slot].keys do
			if equipped[k] ~= nil then
				taken = true
			end
		end
		if not taken then
			equipped[key] = id
			changed = true
		end
	end
	return changed
end

-- Emplacements pertinents pour une discipline : "ski" | "snowboard". Retour : { [clé] = itemId }.
-- Compatibilité : un objet de ski n'est jamais renvoyé pour le snowboard et inversement ; les cosmétiques "both" le sont toujours.
function InventoryCore:loadout(equipped, discipline: string)
	local out = {}
	for key, id in equipped do
		local item = self.catalog.byId(id)
		if item then
			local d = self.catalog.Slots[item.slot].discipline
			if d == "both" or d == discipline then
				out[key] = id
			end
		end
	end
	return out
end

-- ===== Tenues : instantanés de `equipped`, clés "1".."N" =====

local function validOutfitIndex(index, maxSlots: number): boolean
	return type(index) == "number" and index >= 1 and index <= maxSlots and math.floor(index) == index
end

function InventoryCore:saveOutfit(outfits, index: number, equipped, maxSlots: number)
	if not validOutfitIndex(index, maxSlots) then
		return false, E.OUTFIT_SLOT
	end
	local snapshot = table.clone(equipped)
	outfits[tostring(index)] = snapshot
	return true
end

-- Applique une tenue : seules les entrées valides (objet possédé, connu, bon emplacement) sont appliquées ;
-- les entrées invalides laissent l'emplacement inchangé ; les emplacements absents de la tenue sont vidés.
-- Retour : ok, err?, skipped (liste d'itemId ignorés)
function InventoryCore:applyOutfit(outfits, index: number, inv, equipped, maxSlots: number)
	if not validOutfitIndex(index, maxSlots) then
		return false, E.OUTFIT_SLOT, {}
	end
	local outfit = outfits[tostring(index)]
	if type(outfit) ~= "table" then
		return false, E.OUTFIT_SLOT, {}
	end
	local result, skipped = {}, {}
	for key, id in outfit do
		local item = type(id) == "string" and self.catalog.byId(id) or nil
		if item and inv[id] == true and self.catalog.slotOfKey(key) == item.slot then
			result[key] = id
		else
			table.insert(skipped, tostring(id))
			if equipped[key] ~= nil then
				result[key] = equipped[key]
			end
		end
	end
	-- Un même objet n'occupe qu'un emplacement (cas : entrée invalide qui conserve l'équipement courant d'un emote
	-- placé ailleurs par la tenue) : on garde la première occurrence par ordre alphabétique des clés.
	local keys = {}
	for key in result do
		table.insert(keys, key)
	end
	table.sort(keys)
	local seen = {}
	for _, key in keys do
		if seen[result[key]] then
			result[key] = nil
		else
			seen[result[key]] = true
		end
	end
	for key in equipped do
		equipped[key] = nil
	end
	for key, id in result do
		equipped[key] = id
	end
	return true, nil, skipped
end

return InventoryCore
