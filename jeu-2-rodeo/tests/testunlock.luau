-- Tests du mode test (TestUnlock) : logique pure, sans Roblox.
local process = require("@lune/process")
local ROOT = "../src/ReplicatedStorage/WildRush/"
local TestUnlock = require(ROOT .. "TestUnlock")
local Dex = require(ROOT .. "Dex")
local Variants = require(ROOT .. "Variants")
local Hub = require(ROOT .. "Hub")
local Skins = require(ROOT .. "Skins")
local LionBoss = require(ROOT .. "LionBoss")
local Profile = require(ROOT .. "Profile")

local ok_count, fail_count = 0, 0
local function check(name, cond)
	if cond then
		ok_count += 1
	else
		fail_count += 1
		print("ECHEC : " .. name)
	end
end

local data = TestUnlock.apply(
	{ Coins = 0 },
	{ Dex = Dex, Variants = Variants, Hub = Hub, Skins = Skins, LionBoss = LionBoss }
)
check("especes decouvertes avant sauvegarde", #data.Discovered == #Dex.Species)
local saved = Profile.sanitize(data)
check(
	"sauvegarde : au plus MAX_LIST especes (limite connue, test seulement)",
	#saved.Discovered == math.min(#Dex.Species, Profile.MAX_LIST)
)
check("toutes les zones du hub", #data.ZoneUnlocked == #Hub.Zones and #data.HubZones == #Hub.Zones)
check("jungle ouverte", data.JungleUnlocked == true)
-- lot 3 : les 5 iles de progression + les regions du Dex (l'Antique n'est pas une region : 14 + 1)
check(
	"toutes les iles",
	#data.UnlockedIslands == #Dex.IslandOrder + 1 and table.find(data.UnlockedIslands, "Antique") ~= nil
)
check("tous les skins", #data.Skins == #Skins.List)
check("pieces suffisantes", data.Coins >= 1e9)
check("boss trophees", #data.Trophies == #data.ExclusiveAnimals and #data.Trophies >= 1)
local kept = TestUnlock.apply(
	{ Coins = 5e9, Revives = 99 },
	{ Dex = Dex, Variants = Variants, Hub = Hub, Skins = Skins, LionBoss = LionBoss }
)
check("ne diminue pas les pieces existantes", kept.Coins == 5e9 and kept.Revives == 99)
print(("testunlock : %d OK, %d echec(s)"):format(ok_count, fail_count))
if fail_count > 0 then
	process.exit(1)
end
