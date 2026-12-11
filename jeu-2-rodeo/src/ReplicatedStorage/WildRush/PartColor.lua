-- PartColor : lit la couleur dans le nom d'une piece de modele Blender (« Nom__RRGGBB », eventuellement suivi de « .001 »).
-- Roblox ignore les couleurs du FBX sans texture : le chargeur applique cette couleur (AssetLoader.colorize).
-- Module pur (testable sous Lune).
local PartColor = {}

-- Retourne r, g, b (0-255) ou nil si le nom n'a pas de suffixe de couleur.
function PartColor.parse(name: string): (number?, number?, number?)
	local hex = string.match(name, "__(%x%x%x%x%x%x)")
	if not hex then
		return nil, nil, nil
	end
	local r = tonumber(string.sub(hex, 1, 2), 16)
	local g = tonumber(string.sub(hex, 3, 4), 16)
	local b = tonumber(string.sub(hex, 5, 6), 16)
	return r, g, b
end

-- Nom sans suffixe de couleur ni doublon Blender (« Oeil__111111.001 » -> « Oeil »).
function PartColor.baseName(name: string): string
	local base = string.match(name, "^(.-)__%x%x%x%x%x%x") or name
	return (string.gsub(base, "%.%d+$", ""))
end

return PartColor
