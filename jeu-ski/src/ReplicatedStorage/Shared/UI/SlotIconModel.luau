--!strict
-- Shared/UI/SlotIconModel : correspondance pure emplacement d'objet (Config/Items.Slots) -> id d'icône de Config/SlotIcons.Images.
-- Aucune dépendance Roblox, jamais d'erreur sur une entrée inconnue (retourne nil : l'écran garde alors le nom seul).
-- Les emplacements fixations/chaussures sont déjà distingués par discipline dans Items.Slots (bindings_ski / bindings_board,
-- boots_ski / boots_board) : l'id d'emplacement sert donc d'id d'icône. Les ids génériques « bindings » / « boots » (sans variante)
-- se résolvent par la discipline, ou par le préfixe de l'objet (« bindski_… », « bootboard_… ») à défaut.
-- Absence explicite : aucun emplacement de Items.Slots n'est sans icône ; toute valeur inconnue donne nil.
local SlotIconModel = {}

-- Ids d'icône connus (doivent exister dans SlotIcons.Images : vérifié par tests/ui_slot_icons.luau).
local KNOWN: { [string]: boolean } = {
	accessory = true,
	badge = true,
	bag = true,
	bindings_board = true,
	bindings_ski = true,
	boots_board = true,
	boots_ski = true,
	emote = true,
	gloves = true,
	goggles = true,
	helmet = true,
	jacket = true,
	pants = true,
	poles = true,
	skis = true,
	snowboard = true,
	title = true,
	trail = true,
}

-- Teintes de liseré par rareté (mêmes valeurs foncées que Screens/ShopScreen : contraste >= 4,5:1 sur les cartes claires).
-- La rareté reste aussi écrite (texte + icône) à côté : la couleur n'est jamais le seul signal.
local RARITY_RGB: { [string]: { number } } = {
	common = { 70, 82, 100 },
	uncommon = { 20, 105, 50 },
	rare = { 25, 80, 185 },
	epic = { 110, 40, 180 },
	legendary = { 130, 78, 0 },
}

function SlotIconModel.rarityRgb(rarity: any): { number }
	local rgb = if type(rarity) == "string" then RARITY_RGB[rarity] else nil
	return rgb or RARITY_RGB.common
end

SlotIconModel.MaxRowIcons = 4 -- icônes d'une rangée de résumé (tenues), puis « +N »

local GENERIC = { bindings = true, boots = true }
local ITEM_PREFIX = { bindski_ = "ski", bindboard_ = "board", bootski_ = "ski", bootboard_ = "board" }

local function variant(itemId: any, discipline: any): string?
	if discipline == "ski" then
		return "ski"
	elseif discipline == "snowboard" or discipline == "board" then
		return "board"
	end
	if type(itemId) == "string" then
		for prefix, v in ITEM_PREFIX do
			if string.sub(itemId, 1, #prefix) == prefix then
				return v
			end
		end
	end
	return nil
end

-- slot : id d'emplacement ; itemId / discipline facultatifs (désambiguïsation). Retourne l'id d'icône ou nil.
function SlotIconModel.slotIconId(slot: any, itemId: any?, discipline: any?): string?
	if type(slot) ~= "string" then
		return nil
	end
	if KNOWN[slot] then
		return slot
	end
	if GENERIC[slot] then
		local v = variant(itemId, discipline)
		if v then
			local id = slot .. "_" .. v
			if KNOWN[id] then
				return id
			end
		end
	end
	return nil
end

-- Icônes d'une rangée de résumé de tenue. entries = { { itemId = string }, ... }, items = Config/Items (byId), maximum facultatif.
-- Retourne { icons = { { slotId, rarity } ... <= maximum }, more = objets du total non montrés }. Total = nombre d'entrées valides
-- en base (count) si fourni, sinon #entries ; un objet retiré du catalogue ou sans icône n'est pas montré (compté dans more).
function SlotIconModel.rowIcons(entries: any, items: any, count: any?, maximum: number?): { icons: { { slotId: string, rarity: string } }, more: number }
	local limit = maximum or SlotIconModel.MaxRowIcons
	local icons = {}
	local total = 0
	if type(entries) == "table" then
		for _, e in entries do
			total += 1
			local item = if type(e) == "table" and type(e.itemId) == "string" then items.byId(e.itemId) else nil
			if item and #icons < limit then
				local id = SlotIconModel.slotIconId(item.slot, item.id)
				if id then
					table.insert(icons, { slotId = id, rarity = if type(item.rarity) == "string" then item.rarity else "common" })
				end
			end
		end
	end
	if type(count) == "number" and count > total then
		total = count
	end
	return { icons = icons, more = math.max(0, total - #icons) }
end

return SlotIconModel
