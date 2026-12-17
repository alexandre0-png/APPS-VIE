-- ColorCore : couleurs personnalisées par emplacement (veste, casque, pantalon). Logique pure, testée sous Lune.
-- État : { [emplacement] = idDeCouleur }. Sans le passe, rien ne peut être choisi et rien n'est appliqué (couleurs
-- stockées conservées mais ignorées : un remboursement ne détruit pas le choix, il le met en veille).

local ColorCore = {}
ColorCore.__index = ColorCore

ColorCore.Errors = { BAD_SLOT = "bad_slot", BAD_COLOR = "bad_color", NO_PASS = "no_pass" }
local E = ColorCore.Errors

-- colors : Config/Colors (Slots, Palette, None).
function ColorCore.new(colors)
	local slots, palette = {}, {}
	for _, s in colors.Slots do
		slots[s] = true
	end
	for _, c in colors.Palette do
		palette[c.id] = true
	end
	return setmetatable({ none = colors.None, slots = slots, palette = palette }, ColorCore)
end

-- Choisit (ou retire, avec `none`) une couleur. Valide AVANT de modifier. Retirer ne demande pas le passe.
function ColorCore:set(state, slot: any, colorId: any, hasPass: boolean)
	if type(slot) ~= "string" or not self.slots[slot] then
		return false, E.BAD_SLOT
	end
	if colorId == self.none then
		state[slot] = nil
		return true
	end
	if type(colorId) ~= "string" or not self.palette[colorId] then
		return false, E.BAD_COLOR
	end
	if not hasPass then
		return false, E.NO_PASS
	end
	state[slot] = colorId
	return true
end

-- Couleurs réellement appliquées : seulement avec le passe, seulement les entrées valides.
function ColorCore:effective(state, hasPass: boolean)
	local out = {}
	if not hasPass or type(state) ~= "table" then
		return out
	end
	for slot, id in state do
		if self.slots[slot] and type(id) == "string" and self.palette[id] then
			out[slot] = id
		end
	end
	return out
end

-- Copie nettoyée (entrées valides seulement), indépendamment du passe : pour sauvegarder dans une tenue.
function ColorCore:snapshot(state)
	local out = {}
	if type(state) ~= "table" then
		return out
	end
	for slot, id in state do
		if self.slots[slot] and type(id) == "string" and self.palette[id] then
			out[slot] = id
		end
	end
	return out
end

return ColorCore
