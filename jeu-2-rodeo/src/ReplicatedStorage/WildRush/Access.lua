-- Access : acces aux zones de course (logique PURE). La jungle est fermee tant que le Lion ancestral n'a pas ete vaincu ;
-- sa defaite pose JungleUnlocked = true, jamais retire (la sauvegarde fusionne ce drapeau par OU).
local Access = {}

Access.JUNGLE = "Jungle"

function Access.jungleUnlocked(data: any): boolean
	return type(data) == "table" and data.JungleUnlocked == true
end

-- Zones de course ouvertes pour ce joueur, dans l'ordre de GameConfig.Zones ; la premiere zone reste toujours ouverte.
function Access.zones(cfg: any, data: any): { string }
	local out = {}
	for i, zone in ipairs(cfg.Zones) do
		if i == 1 or zone ~= Access.JUNGLE or Access.jungleUnlocked(data) then
			table.insert(out, zone)
		end
	end
	return out
end

-- Configuration de course propre au joueur : GameConfig avec Zones restreintes (le reste est lu dans GameConfig).
function Access.config(cfg: any, data: any)
	return setmetatable({ Zones = Access.zones(cfg, data) }, { __index = cfg })
end

return Access
