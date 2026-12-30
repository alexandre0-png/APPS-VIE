-- Shared/UI/OutfitsModel : normalisation des retours serveur des tenues (OutfitsState, SaveOutfit, ApplyOutfit) et résumé d'un
-- emplacement pour l'onglet « Tenues » de la Boutique. Pur (Items injecté, aucune instance Roblox) : tests/ui_outfits_history.luau.
-- Le serveur reste l'autorité (emplacements, possession) ; le client n'envoie que des index. Toute donnée inattendue est écartée
-- ou ramenée à une valeur sûre : jamais d'erreur levée.

local OutfitsModel = {}

OutfitsModel.MaxSlots = 12 -- borne dure (même plafond que les arguments des remotes SaveOutfit / ApplyOutfit)
OutfitsModel.BaseSlots = 3 -- emplacements de base ; au-delà : bonus Station VIP (affiché seulement si le serveur en annonce plus)
OutfitsModel.MaxKeyLen = 32
OutfitsModel.MaxIdLen = 64
OutfitsModel.PreviewNames = 3 -- noms d'objets listés dans le résumé d'un emplacement

local function isCount(n: any): boolean
	return type(n) == "number" and n == n and n >= 0 and n < math.huge
end

-- Nombre d'emplacements annoncé par le serveur, entier borné à 1..MaxSlots ; nil si invalide.
function OutfitsModel.clampSlots(n: any): number?
	if not isCount(n) then
		return nil
	end
	local v = math.floor(n)
	if v < 1 then
		return nil
	end
	return math.min(v, OutfitsModel.MaxSlots)
end

-- Emplacement VIP : au-delà de BaseSlots, et seulement si le serveur annonce plus que la base (aucun verrou inventé).
function OutfitsModel.isBonus(index: number, slots: number): boolean
	return slots > OutfitsModel.BaseSlots and index > OutfitsModel.BaseSlots
end

-- Entrées { { key, itemId } } d'une tenue brute ({ [clé] = itemId }), types validés, triées dans l'ordre du catalogue
-- (ordre des emplacements d'Items, puis ordre des clés), clés inconnues ensuite par ordre alphabétique : rendu stable.
local function entriesOf(raw: any, items): { { key: string, itemId: string } }
	local out = {}
	if type(raw) ~= "table" then
		return out
	end
	for key, itemId in raw do
		if type(key) == "string" and #key > 0 and #key <= OutfitsModel.MaxKeyLen and type(itemId) == "string" and #itemId > 0 and #itemId <= OutfitsModel.MaxIdLen then
			table.insert(out, { key = key, itemId = itemId })
		end
	end
	local rank = {}
	if items and items.SlotOrder and items.Slots then
		for i, slot in items.SlotOrder do
			local def = items.Slots[slot]
			if def and def.keys then
				for j, key in def.keys do
					rank[key] = i * 100 + j
				end
			end
		end
	end
	table.sort(out, function(a, b)
		local ra, rb = rank[a.key] or math.huge, rank[b.key] or math.huge
		if ra ~= rb then
			return ra < rb
		end
		return a.key < b.key
	end)
	return out
end

-- OutfitsState / SaveOutfit -> { slots = N, list = { [1..N] = { index, entries, count } } } ou nil si inexploitable.
-- Clés d'emplacement acceptées en texte ("1") ou en nombre ; les index hors 1..slots sont ignorés.
function OutfitsModel.normalizeState(raw: any, items)
	if type(raw) ~= "table" then
		return nil
	end
	local slots = OutfitsModel.clampSlots(raw.slots)
	if not slots then
		return nil
	end
	local outfits = if type(raw.outfits) == "table" then raw.outfits else {}
	local list = {}
	for i = 1, slots do
		local entries = entriesOf(outfits[tostring(i)] or outfits[i], items)
		list[i] = { index = i, entries = entries, count = #entries }
	end
	return { slots = slots, list = list }
end

-- Résultat de SaveOutfit : { ok = true, state = <normalizeState> | nil } ou { ok = false, err = clé }.
-- state = nil avec ok = true : le serveur a accepté mais n'a pas renvoyé de liste exploitable (l'écran la redemande).
function OutfitsModel.normalizeSave(raw: any, items)
	if type(raw) ~= "table" then
		return { ok = false }
	end
	if raw.ok ~= true then
		return { ok = false, err = if type(raw.err) == "string" then raw.err else nil }
	end
	return { ok = true, state = OutfitsModel.normalizeState(raw, items) }
end

-- Résultat de ApplyOutfit : { ok = true, skipped = <nombre d'objets ignorés>, slots? } ou { ok = false, err }.
function OutfitsModel.normalizeApply(raw: any)
	if type(raw) ~= "table" then
		return { ok = false }
	end
	if raw.ok ~= true then
		return { ok = false, err = if type(raw.err) == "string" then raw.err else nil }
	end
	local skipped = 0
	if type(raw.skipped) == "table" then
		local seen = {}
		for _, id in raw.skipped do
			if type(id) == "string" and not seen[id] then
				seen[id] = true
				skipped += 1
			end
		end
	end
	-- colors : couleurs effectives après application (brutes : ColorsModel les valide), nil si le serveur n'en dit rien
	return { ok = true, skipped = math.min(skipped, 99), slots = OutfitsModel.clampSlots(raw.slots), colors = if type(raw.colors) == "table" then raw.colors else nil }
end

-- Résumé d'un emplacement : { empty, count, names = { <= PreviewNames noms }, more = objets non listés }.
-- nameOf(item) -> texte localisé ; un objet retiré du catalogue compte dans `count` mais n'a pas de nom (compté dans `more`).
function OutfitsModel.summary(outfit, items, nameOf: (any) -> string)
	local names, shown = {}, 0
	local count = if outfit then outfit.count else 0
	if outfit then
		for _, e in outfit.entries do
			local item = items.byId(e.itemId)
			if item and shown < OutfitsModel.PreviewNames then
				table.insert(names, nameOf(item))
				shown += 1
			end
		end
	end
	return { empty = count == 0, count = count, names = names, more = count - shown }
end

return OutfitsModel
