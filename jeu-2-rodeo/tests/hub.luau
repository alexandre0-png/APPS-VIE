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
-- Regle des objectifs : `done` = iles aux 5 niveaux valides
local savDone = { Savanna = true }
local jungleDone = { Savanna = true, Jungle = true }
check(
	"Jungle : pieces insuffisantes",
	Hub.status("Jungle", { "Savanna" }, 3999, 9, jungleDone).Reason == "not_enough_coins"
)
check(
	"Jungle : ameliorations manquantes",
	Hub.status("Jungle", { "Savanna" }, 4000, 1, jungleDone).Reason == "upgrades_missing"
)
check(
	"Jungle : objectifs + pieces + ameliorations ok",
	Hub.status("Jungle", { "Savanna" }, 4000, 2, jungleDone).CanUnlock
)
check("libelle francais", Hub.status("Jungle", { "Savanna" }, 0, 0, jungleDone).Label == Hub.Reasons.not_enough_coins)
check(
	"objectifs de l'ile non termines : refus meme avec pieces et ameliorations a volonte",
	(function()
		local st = Hub.status("Jungle", { "Savanna" }, 99999, 99, savDone)
		return not st.CanUnlock
			and st.Reason == "objectives_missing"
			and st.Island == "Jungle"
			and st.Label == Hub.Reasons.objectives_missing .. " : Jungle"
	end)()
)
check(
	"sans information d'iles terminees : jamais d'ouverture par defaut",
	not Hub.status("Jungle", { "Savanna" }, 99999, 99).CanUnlock
		and not Hub.status("Jungle", { "Savanna" }, 99999, 99, {}).CanUnlock
)
check("texte de la raison", Hub.Reasons.objectives_missing == "objectifs de l’île non terminés")
check(
	"ile terminee isolee ne saute pas la zone precedente",
	Hub.status("Glacier", { "Savanna" }, 99999, 99, { Glacier = true, Jungle = true }).Reason == "previous_locked"
)
check(
	"objectifs : zone suivante exige SON ile (pas celle d'avant)",
	Hub.status("Glacier", { "Savanna", "Jungle" }, 99999, 99, jungleDone).Reason == "objectives_missing"
		and Hub.status("Glacier", { "Savanna", "Jungle" }, 99999, 99, { Glacier = true }).CanUnlock
)
check(
	"zones 2 a 5 liees a leur ile, Savane d'office",
	Hub.zoneById("Jungle").Island == "Jungle"
		and Hub.zoneById("Glacier").Island == "Glacier"
		and Hub.zoneById("Polar").Island == "Polar"
		and Hub.zoneById("Antique").Island == "Antique"
		and Hub.status("Savanna", { "Savanna" }, 0, 0).Reason == "unlocked"
)
-- zones « bientot » : non achetables, meme avec tout
for _, id in ipairs({ "Arctic", "Aquatic" }) do
	local allDone = { Savanna = true, Jungle = true, Glacier = true, Polar = true, Antique = true }
	local prev = { "Savanna", "Jungle", "Glacier", "Polar", "Antique" }
	local st = Hub.status(id, prev, 1e9, 99, allDone)
	check(id .. " : bientot, non achetable", not st.CanUnlock and st.Reason == "coming_soon" and st.Soon == true)
	check(id .. " : libelle bientot", st.Label == "bientôt")
	check(
		id .. " : unlock refuse, solde et liste inchanges",
		(function()
			local ok, reason, coins, list = Hub.unlock(prev, id, 1e9, 99, allDone)
			return not ok and reason == "coming_soon" and coins == 1e9 and list == prev
		end)()
	)
end
-- sauvegarde existante : une zone « bientot » deja ouverte le reste (aucune perte, rang du bateau conserve)
do
	local all7 = { "Savanna", "Jungle", "Glacier", "Polar", "Antique", "Arctic", "Aquatic" }
	local a, b = Hub.status("Arctic", all7, 0, 0), Hub.status("Aquatic", all7, 0, 0)
	check("zone bientot deja ouverte : reste ouverte", a.Unlocked and a.Reason == "unlocked" and b.Unlocked)
	check("rang du bateau deja obtenu conserve (7)", Hub.tier(all7) == 7)
	check(
		"zones deja ouvertes : jamais refermees quand les objectifs manquent",
		Hub.status("Jungle", all7, 0, 0, {}).Unlocked
	)
end
check(
	"statusList : 7 entrees dont 2 bientot",
	(function()
		local l = Hub.statusList({ "Savanna" }, 0, 0, {})
		local soon = 0
		for _, e in ipairs(l) do
			if e.Soon then
				soon += 1
			end
		end
		return #l == 7 and soon == 2
	end)()
)

-- ouverture
-- couts v95 (R11) : Jungle 4 000 (etait 400)
local ok, reason, coins, list = Hub.unlock({ "Savanna" }, "Jungle", 10000, 2, jungleDone)
check("ouverture : ok", ok and reason == "ok")
check("ouverture : cout debite exactement", coins == 6000)
check("ouverture : zone ajoutee", table.find(list, "Jungle") ~= nil and #list == 2)
local original = { "Savanna" }
Hub.unlock(original, "Jungle", 10000, 2, jungleDone)
check("ouverture : liste d'entree non modifiee", #original == 1)
check("ouverture refusee : solde inchange", select(3, Hub.unlock({ "Savanna" }, "Jungle", 100, 2, jungleDone)) == 100)
check("ouverture refusee : liste inchangee", #select(4, Hub.unlock({ "Savanna" }, "Jungle", 100, 2, jungleDone)) == 1)
check("pas de saut de zone", not Hub.unlock({ "Savanna" }, "Desert", 99999, 99, jungleDone))
check("zone deja ouverte : pas de double", not Hub.unlock({ "Savanna", "Jungle" }, "Jungle", 99999, 99, jungleDone))

-- enchainement complet : zones 1 a 5 via objectifs simules (5 niveaux valides par ile), zones 6 et 7 refusees « bientot »
local owned, bank, up = { "Savanna" }, 100000, 20
local allDone = { Savanna = true, Jungle = true, Glacier = true, Polar = true, Antique = true }
for _, zone in ipairs(Hub.Zones) do
	if zone.Id ~= "Savanna" and not zone.Soon then
		check("enchainement " .. zone.Id .. " refuse sans objectifs", not (Hub.unlock(owned, zone.Id, bank, up, {})))
		local okz, _, nb, nl = Hub.unlock(owned, zone.Id, bank, up, allDone)
		check("enchainement " .. zone.Id, okz)
		bank, owned = nb, nl
	end
end
check("cinq zones ouvertes", #owned == 5)
check("cout total exact (4000+10000+16000+24000, couts v95)", bank == 100000 - 54000)
for _, id in ipairs({ "Arctic", "Aquatic" }) do
	local okz, reason = Hub.unlock(owned, id, 1e9, 99, allDone)
	check("zone " .. id .. " : refusee « bientot »", not okz and reason == "coming_soon")
end
check("toujours cinq zones apres refus", #owned == 5)

-- rang et echelle du bateau
check("rang = zones ouvertes", Hub.tier({ "Savanna" }) == 1 and Hub.tier(owned) == 5)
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

-- grille d'enclos (refonte C1) : 3 colonnes x 8 rangees, meme grille que ZooDeck (T8 : pas de 17 x DeckScale)
local ZooDeck = require("../src/ReplicatedStorage/WildRush/ZooDeck")
local same = true
for i = 1, Hub.MaxPens do
	local x, z = Hub.penOffset(i)
	local zx, zz = ZooDeck.penCenter(i)
	if x ~= zx or z ~= zz then
		same = false
	end
end
check("grille Hub.penOffset = ZooDeck.penCenter (24 parcelles)", same and Hub.MaxPens == ZooDeck.MaxPens)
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
check("plus d'annexe : le pont procedural couvre toutes les rangees", Hub.annexRows(13) == 0 and Hub.annexRows(99) == 0)

-- v95 (R6) : enclos du bateau : « ??? » seulement pour les especes debloquables maintenant
do
	local function discoverable(species)
		return species == "Zebra"
	end
	local e = Hub.penEntries({ "Savanna" }, { Buffalo = { level = 2 } }, discoverable)
	check(
		"enclos : Buffle capture + Zebre ??? seulement (Elephant et Girafe caches au debut)",
		#e == 2
			and e[1].Species == "Buffalo"
			and e[1].Captured
			and e[1].Level == 2
			and e[2].Species == "Zebra"
			and not e[2].Captured
	)
	local all = Hub.penEntries({ "Savanna" }, { Buffalo = { level = 1 } }, nil)
	-- enclos manquants (v116) : les « ??? » viennent de TOUTES les especes de l'ile (Dex, 11 en Savane), plus de
	-- l'echantillon de 4 de Hub.Zones (l'Autruche n'y etait pas et n'avait jamais d'enclos) : 11 au lieu de 4.
	check("enclos : sans filtre ni limite, les 11 especes de la Savane", #all == 11)
	local cap = Hub.penEntries({ "Savanna" }, { Giraffe = { level = 1 } }, function()
		return false
	end)
	check("enclos : une espece capturee est toujours affichee", #cap == 1 and cap[1].Species == "Giraffe")
end

print(string.format("hub : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
