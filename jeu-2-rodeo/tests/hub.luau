-- Tests Lune du zoo-bateau : zones sequentielles, couts, ameliorations, rang du bateau, especes affichees.
local process = require("@lune/process")
local Hub = require("../src/ReplicatedStorage/WildRush/Hub")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- donnees
-- 5 zones d'origine + Canyon violet et Neige (iles de course) = 7
check("7 zones, Savane en premier, cout 0", #Hub.Zones == 7 and Hub.Zones[1].Id == "Savanna" and Hub.Zones[1].Cost == 0)
local monotone = true
for i = 2, #Hub.Zones do
	if Hub.Zones[i].Cost <= Hub.Zones[i - 1].Cost or Hub.Zones[i].Upgrades <= Hub.Zones[i - 1].Upgrades then
		monotone = false
	end
end
check("couts et ameliorations croissants", monotone)
check("D9 : un seul habitat au depart, le Buffle", #Hub.StarterSpecies == 1 and Hub.StarterSpecies[1] == "Buffalo")
check("anciens joueurs : les 4 animaux de base conserves", #Hub.LegacyStarterSpecies == 4)
check(
	"nouveau joueur : Buffle seul",
	Hub.starterSpeciesFor({ Explorations = 0, Captures = 0, CoinsEarned = 0 }, false) == Hub.StarterSpecies
)
check("nouveau joueur sans donnees : Buffle seul", Hub.starterSpeciesFor(nil, false) == Hub.StarterSpecies)
check(
	"joueur ayant deja joue : 4 habitats",
	Hub.starterSpeciesFor({ Explorations = 1 }, false) == Hub.LegacyStarterSpecies
)
check(
	"capture ou pieces gagnees : 4 habitats",
	Hub.starterSpeciesFor({ Captures = 2 }, false) == Hub.LegacyStarterSpecies
		and Hub.starterSpeciesFor({ CoinsEarned = 5 }, false) == Hub.LegacyStarterSpecies
)
check(
	"zoo deja sauvegarde ou ancien zoo du profil : 4 habitats",
	Hub.starterSpeciesFor({}, true) == Hub.LegacyStarterSpecies
		and Hub.starterSpeciesFor({ Zoo = { Buffalo = {} } }, false) == Hub.LegacyStarterSpecies
)
check(
	"animaux de base dans la zone Savane",
	(function()
		for _, s in ipairs(Hub.LegacyStarterSpecies) do
			if not table.find(Hub.Zones[1].Species, s) then
				return false
			end
		end
		return true
	end)()
)

-- statut
local s = Hub.status("Savanna", { "Savanna" }, 0, 0)
check("Savane deja ouverte", s.Unlocked and s.Reason == "unlocked")
check("zone inconnue", Hub.status("Mars", { "Savanna" }, 9999, 9999).Reason == "unknown_zone")
-- lot 3 : la zone 3 du bateau s'appelle Glacier (renommee par rang, Desert -> Glacier)
check(
	"zone suivante : zone precedente fermee",
	Hub.status("Glacier", { "Savanna" }, 99999, 99999).Reason == "previous_locked"
)
check("Jungle : pieces insuffisantes", Hub.status("Jungle", { "Savanna" }, 399, 9).Reason == "not_enough_coins")
check("Jungle : ameliorations manquantes", Hub.status("Jungle", { "Savanna" }, 400, 1).Reason == "upgrades_missing")
check("Jungle : pieces et ameliorations ok", Hub.status("Jungle", { "Savanna" }, 400, 2).CanUnlock)
check("libelle francais", Hub.status("Jungle", { "Savanna" }, 0, 0).Label == Hub.Reasons.not_enough_coins)

-- ouverture
local ok, reason, coins, list = Hub.unlock({ "Savanna" }, "Jungle", 1000, 2)
check("ouverture : ok", ok and reason == "ok")
check("ouverture : cout debite exactement", coins == 600)
check("ouverture : zone ajoutee", table.find(list, "Jungle") ~= nil and #list == 2)
local original = { "Savanna" }
Hub.unlock(original, "Jungle", 1000, 2)
check("ouverture : liste d'entree non modifiee", #original == 1)
check("ouverture refusee : solde inchange", select(3, Hub.unlock({ "Savanna" }, "Jungle", 100, 2)) == 100)
check("ouverture refusee : liste inchangee", #select(4, Hub.unlock({ "Savanna" }, "Jungle", 100, 2)) == 1)
check("pas de saut de zone", not Hub.unlock({ "Savanna" }, "Desert", 99999, 99))
check("zone deja ouverte : pas de double", not Hub.unlock({ "Savanna", "Jungle" }, "Jungle", 99999, 99))

-- enchainement complet, cout total
local owned, bank, up = { "Savanna" }, 20000, 20
for _, zone in ipairs(Hub.Zones) do
	if zone.Id ~= "Savanna" then
		local okz, _, nb, nl = Hub.unlock(owned, zone.Id, bank, up)
		check("enchainement " .. zone.Id, okz)
		bank, owned = nb, nl
	end
end
check("sept zones ouvertes", #owned == 7)
check("cout total exact (400+1200+1900+2400+3000+7000)", bank == 20000 - 15900)

-- rang et echelle du bateau
check("rang = zones ouvertes", Hub.tier({ "Savanna" }) == 1 and Hub.tier(owned) == 7)
check("rang minimum 1 (liste vide)", Hub.tier(nil) == 1 and Hub.tier({}) == 1)
check(
	"echelle croissante et bornee",
	Hub.boatScale(1) == 1 and Hub.boatScale(5) > Hub.boatScale(3) and Hub.boatScale(99) == Hub.boatScale(#Hub.Zones)
)

-- especes affichees
check("especes : Savane seule = 4", #Hub.speciesOf({ "Savanna" }) == 4)
check("especes : Savane + Jungle = 8", #Hub.speciesOf({ "Savanna", "Jungle" }) == 8)

-- ameliorations : niveaux au-dela du 1
check(
	"ameliorations : habitats niveau 3 + niveau 1 = 2",
	Hub.upgradeCount({ habitats = { A = { level = 3 }, B = { level = 1 } } }) == 2
)
check(
	"ameliorations : donnees invalides tolerees",
	Hub.upgradeCount(nil) == 0 and Hub.upgradeCount({ habitats = { X = "x" } }) == 0
)

-- grille d'enclos : 24 emplacements, les 12 premiers inchanges, tous distincts, tous les enclos des zones tiennent
local oldXS, oldZS = { -25.5, -8.5, 8.5, 25.5 }, { -12, 0, 12 }
local same = true
for i = 1, 12 do
	local x, z = Hub.penOffset(i)
	if x ~= oldXS[(i - 1) % 4 + 1] or z ~= oldZS[math.floor((i - 1) / 4) + 1] then
		same = false
	end
end
check("12 premiers enclos aux positions d'origine", same)
local seen, distinct = {}, true
for i = 1, Hub.MaxPens do
	local x, z = Hub.penOffset(i)
	local key = x .. "," .. z
	if seen[key] then
		distinct = false
	end
	seen[key] = true
end
check("24 positions distinctes", Hub.MaxPens == 24 and distinct)
local total = 0
for _, zone in ipairs(Hub.Zones) do
	total += math.max(#zone.Species, 1)
end
check("tous les enclos possibles (zones vides comprises) <= MaxPens", total == 21 and total <= Hub.MaxPens)
check(
	"annexe : aucune jusqu'a 12 enclos, 3 rangees pour 24",
	Hub.annexRows(11) == 0
		and Hub.annexRows(12) == 0
		and Hub.annexRows(13) == 1
		and Hub.annexRows(21) == 3
		and Hub.annexRows(99) == 3
)

print(string.format("hub : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
