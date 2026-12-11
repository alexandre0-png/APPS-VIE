-- TestUnlock : mode test (GameConfig.TestUnlockAll). Logique pure : ouvre tout le contenu d'un profil charge.
-- Appele au chargement de la sauvegarde, puis sauvegarde normalement (le mode reste reversible via GameConfig).
local Islands
if script and script.Parent then
	Islands = require(script.Parent:WaitForChild("Islands"))
else
	Islands = require("./Islands")
end

local TestUnlock = {}

local BIG_COINS = 1e9

-- sources = { Dex, Variants, Hub, Skins, LionBoss, Profile }
function TestUnlock.apply(data, sources)
	local species, variants, zones, skins, bosses = {}, {}, {}, {}, {}
	for _, s in ipairs(sources.Dex.Species) do
		table.insert(species, s.Id)
	end
	for id in pairs(sources.Variants.ById) do
		table.insert(variants, id)
	end
	for _, z in ipairs(sources.Hub.Zones) do
		table.insert(zones, z.Id)
	end
	for _, s in ipairs(sources.Skins.List) do
		table.insert(skins, s.Id)
	end
	for id in pairs(sources.LionBoss.BOSSES) do
		table.insert(bosses, id)
	end
	data.Discovered = species
	data.Variants = variants
	data.ZoneUnlocked = zones
	data.HubZones = table.clone(zones)
	data.JungleUnlocked = true
	local islands = {}
	for _, id in ipairs(Islands.Order) do -- iles de progression (l'Antique n'est pas une region du Dex)
		table.insert(islands, id)
	end
	for _, id in ipairs(sources.Dex.IslandOrder) do
		if not table.find(islands, id) then
			table.insert(islands, id)
		end
	end
	data.UnlockedIslands = islands
	data.Trophies = bosses
	data.ExclusiveAnimals = table.clone(bosses)
	data.Skins = skins
	data.Coins = math.max(data.Coins or 0, BIG_COINS)
	data.ZooNameCredits = math.max(data.ZooNameCredits or 0, 10)
	data.Revives = math.max(data.Revives or 0, 10)
	return data
end

return TestUnlock
