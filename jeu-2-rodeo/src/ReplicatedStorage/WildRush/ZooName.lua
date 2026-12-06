-- ZooName : validation du nom du zoo (logique pure, cote serveur). Longueur 1 a 20 ; filtre de mots interdits (liste courte, DEFAUT).
local ZooName = {}

ZooName.MIN = 1
ZooName.MAX = 20
ZooName.BANNED = { "merde", "con", "putain", "nazi", "hitler" } -- DEFAUT : liste a completer

-- Renvoie true, ou false + raison.
function ZooName.validate(name): (boolean, string?)
	if type(name) ~= "string" then
		return false, "nom invalide"
	end
	local trimmed = string.gsub(name, "^%s+", "")
	trimmed = string.gsub(trimmed, "%s+$", "")
	if #trimmed < ZooName.MIN or #trimmed > ZooName.MAX then
		return false, "longueur entre " .. ZooName.MIN .. " et " .. ZooName.MAX .. " caracteres"
	end
	local lower = string.lower(trimmed)
	for _, word in ipairs(ZooName.BANNED) do
		if string.find(lower, word, 1, true) then
			return false, "nom refuse"
		end
	end
	return true, nil
end

return ZooName
