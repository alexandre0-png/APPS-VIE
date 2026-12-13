-- Tests Lune du catalogue (iles 1 et 2). Lancer depuis la racine du depot :
--   tools/run_tests.sh (tests/catalog.luau)
local process = require("@lune/process")
local Catalog = require("../src/ReplicatedStorage/WildRush/Catalog")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local errors = Catalog.validate()
for _, e in ipairs(errors) do
	print("  validate : " .. e)
end
check("validate() renvoie 0 erreur", #errors == 0)

-- validate detecte bien les defauts (donnees corrompues temporairement).
local first = Catalog.Species[1]
local saved = first.Capture
first.Capture = 6
check("validate detecte capture hors 1-5", #Catalog.validate() > 0)
first.Capture = saved
local savedRarity = first.Rarity
first.Rarity = "Mythic"
check("validate detecte rarete inconnue", #Catalog.validate() > 0)
first.Rarity = savedRarity
local savedSpeed = first.Speed
first.Speed = -1
check("validate detecte valeur negative", #Catalog.validate() > 0)
first.Speed = savedSpeed
table.insert(Catalog.Species, { Id = first.Id } :: any)
check("validate detecte id en double", #Catalog.validate() > 0)
table.remove(Catalog.Species)
check("donnees restaurees", #Catalog.validate() == 0)

-- Concordance vitesse / colere avec AnimalConfig.
local compared = 0
for id, a in pairs(AnimalConfig.Animals) do
	local s = Catalog.get(id)
	if s then
		compared += 1
		check(id .. " : vitesse identique a AnimalConfig", s.Speed == a.Speed)
		check(id .. " : colere identique a AnimalConfig", s.AngerTime == a.AngerTime)
		check(id .. " : ile identique a AnimalConfig", s.Island == a.Zone)
	else
		check(id .. " : present dans le catalogue", false)
	end
end
-- lot 3 : + 31 especes originelles (Glacier 9, Polar 10, Antique 12) ; les 11 des regions en sommeil restent
-- atelier felins : + 3 especes du lot « animaux autres » (Flamant savane, Bison Glacier, Chameau Grande Muraille) = 65
check("les 65 especes de AnimalConfig sont comparees (31 + 31 des iles 3 a 5 + 3)", compared == 65)

-- Iles.
check("ile 1 : au moins 4 especes", #Catalog.byIsland("Savanna") >= 4)
check("ile 2 : au moins 4 especes", #Catalog.byIsland("Jungle") >= 4)
check(
	"ile 1 : 11 especes (Buffle, Zebre, Girafe, Elephant, Lion + autruche, vautour, leopard, hyene, guepard, flamant)",
	#Catalog.byIsland("Savanna") == 11
)
check("ile 2 : 10 especes (4 d'origine + 6 ajoutees)", #Catalog.byIsland("Jungle") == 10)
check("ile 3 Desert : 4 especes", #Catalog.byIsland("Desert") == 4)
check("ile 4 Canyon violet : 3 especes", #Catalog.byIsland("PurpleCanyon") == 3)
check("ile 5 Neige : 4 especes", #Catalog.byIsland("Snow") == 4)
-- lot 3 : Catalog.Islands = zones de course actives (Islands) ; Desert, Canyon violet, Neige en sommeil (especes gardees)
check(
	"ordre des zones du catalogue = ordre de course",
	table.concat(Catalog.Islands, ",") == "Savanna,Jungle,Glacier,Polar,Olympus,GreatWall"
)
check(
	"regions en sommeil : Desert, Canyon violet, Neige",
	table.concat(Catalog.DormantIslands, ",") == "Desert,PurpleCanyon,Snow"
)
check(
	"ile 3 Glacier : 10 especes (+ Bison) ; ile 4 Polar : 10 ; Antique : Olympe 4 + Grande Muraille 9 (+ Chameau)",
	#Catalog.byIsland("Glacier") == 10
		and #Catalog.byIsland("Polar") == 10
		and #Catalog.byIsland("Olympus") == 4
		and #Catalog.byIsland("GreatWall") == 9
)
check("ile inconnue : liste vide", #Catalog.byIsland("Nope") == 0)
check("get inconnu : nil", Catalog.get("Dragon") == nil)
check("get Lion", Catalog.get("Lion") ~= nil and (Catalog.get("Lion") :: any).DisplayName == "Lion")

-- Progression des raretes.
local epics = {}
for _, s in ipairs(Catalog.byIsland("Savanna")) do
	if s.Rarity == "Epic" then
		table.insert(epics, s.Id)
	end
end
check("ile 1 : Epique = Lion et Guepard", #epics == 2 and epics[1] == "Lion" and epics[2] == "Cheetah")
check(
	"ile 1 : pas de Legendaire",
	(function()
		for _, s in ipairs(Catalog.byIsland("Savanna")) do
			if s.Rarity == "Legendary" then
				return false
			end
		end
		return true
	end)()
)
-- Coherence : rare/epique => capture >= 4 ; Lion le plus dur de l'ile 1.
local coherent = true
for _, s in ipairs(Catalog.Species) do
	if Catalog.Rarities[s.Rarity].Order >= 3 and s.Capture < 4 then
		coherent = false
	end
end
check("rare ou epique => capture 4 ou 5", coherent)
check("Lion : capture 5", (Catalog.get("Lion") :: any).Capture == 5)

print(string.format("catalog : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
