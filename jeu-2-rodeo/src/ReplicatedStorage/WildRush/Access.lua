-- Access : acces aux zones de course (logique PURE). Chaque ile apres la Savane est fermee tant que le dernier boss de
-- l'ile precedente n'a pas ete vaincu (Lion ancestral pour la Jungle, puis boss ancestral de chaque ile) : la victoire
-- l'ajoute a data.UnlockedIslands (LionBoss.applyVictory), jamais retire (la sauvegarde fusionne la liste par union).
-- La Jungle garde en plus le drapeau historique JungleUnlocked (sauvegardes existantes).
-- Iles de progression (Islands) et zones de course : l'Antique ouvre ses deux zones (Olympus, GreatWall). Une ile EN SOMMEIL
-- (Desert, PurpleCanyon, Snow) n'est jamais ouverte en course ; un ancien deblocage vaut l'ile de meme rang (conversion par
-- rang, faite aussi a l'assainissement du profil : Islands.convertList).
local Islands
if script and script.Parent then
	Islands = require(script.Parent:WaitForChild("Islands"))
else
	Islands = require("./Islands")
end

local Access = {}

Access.FIRST = "Savanna" -- toujours ouverte
Access.JUNGLE = "Jungle"

function Access.jungleUnlocked(data: any): boolean
	return type(data) == "table" and data.JungleUnlocked == true
end

-- Une ile de progression (ou une de ses zones de course) est-elle ouverte pour ce joueur ?
function Access.isOpen(zone: string, data: any): boolean
	local island = Islands.ofZone(zone)
	if not Islands.isActive(island) then
		return false -- sommeil ou ile future : jamais en course
	end
	if island == Access.FIRST then
		return true
	end
	if island == Access.JUNGLE and Access.jungleUnlocked(data) then
		return true
	end
	if type(data) ~= "table" or type(data.UnlockedIslands) ~= "table" then
		return false
	end
	return table.find(Islands.convertList(data.UnlockedIslands), island) ~= nil
end

-- Zones de course ouvertes pour ce joueur, dans l'ordre de GameConfig.Zones ; la premiere zone reste toujours ouverte.
function Access.zones(cfg: any, data: any): { string }
	local out = {}
	for i, zone in ipairs(cfg.Zones) do
		if i == 1 or Access.isOpen(zone, data) then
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
