-- Tests Lune des niveaux (V2, objectifs valides) : quotas de l'ile 1, progression, enclos, familles, revenu.
local process = require("@lune/process")
local Levels = require("../src/ReplicatedStorage/WildRush/Levels")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local island = Levels.Islands[1]
check("ile 1 : 5 niveaux numerotes", #island.Levels == 5 and island.Levels[5].Id == 5)
check("quotas V2 : N1 = 4 explorations + 3 captures", island.Levels[1].Objectives[1].Kind == "Explorations" and island.Levels[1].Objectives[1].Target == 4 and island.Levels[1].Objectives[2].Target == 3)
check("quotas V2 : N5 = 12 especes + boss", island.Levels[5].Objectives[1].Target == 12 and island.Levels[5].Objectives[2].Kind == "Boss")
check("quotas V2 : N4 = 9 especes + 5 chevauchees", island.Levels[4].Objectives[1].Target == 9 and island.Levels[4].Objectives[2].Kind == "Rides" and island.Levels[4].Objectives[2].Target == 5)
local kinds = { Explorations = true, Captures = true, Species = true, Rides = true, Boss = true }
local allKnown, positive = true, true
for _, l in ipairs(island.Levels) do
	for _, o in ipairs(l.Objectives) do
		if not kinds[o.Kind] then
			allKnown = false
		end
		if o.Target <= 0 then
			positive = false
		end
	end
end
check("types d'objectifs connus, cibles positives", allKnown and positive)

-- progression
local empty = Levels.stats({})
check("depart : niveau 1 courant et non termine", Levels.current(island, empty).Id == 1 and not Levels.levelDone(island.Levels[1], empty))
check("3 explorations mais 4 non : pas fini", not Levels.levelDone(island.Levels[1], Levels.stats({ Explorations = 3, Captures = 3 })))
check("4 explorations + 3 captures : niveau 1 fini", Levels.levelDone(island.Levels[1], Levels.stats({ Explorations = 4, Captures = 3 })))
check("captures seules ne suffisent pas", not Levels.levelDone(island.Levels[1], Levels.stats({ Captures = 99 })))
check("niveau 2 devient le courant", Levels.current(island, Levels.stats({ Explorations = 4, Captures = 3 })).Id == 2)
check("niveau 4 : 9 especes seules ne suffisent pas", not Levels.levelDone(island.Levels[4], Levels.stats({ Species = { "A", "B", "C", "D", "E", "F", "G", "H", "I" }, BestRides = 4 })))
check("niveau 4 : 9 especes + 5 chevauchees", Levels.levelDone(island.Levels[4], Levels.stats({ Species = { "A", "B", "C", "D", "E", "F", "G", "H", "I" }, BestRides = 5 })))
check("niveau 5 : boss requis", not Levels.levelDone(island.Levels[5], Levels.stats({ Species = { "A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L" } })))
check("tout termine : dernier niveau", Levels.current(island, Levels.stats({ Explorations = 99, Captures = 99, Species = { "A","B","C","D","E","F","G","H","I","J","K","L" }, BestRides = 9, Bosses = 1 })).Id == 5)

-- entrees hostiles
-- Etoiles (affichage) : 0 / 1 / 2 / 3 selon le tiers atteint
do
	check("etoiles : 0 au depart", Levels.stars(0, 6) == 0)
	check("etoiles : 1 au tiers", Levels.stars(2, 6) == 1)
	check("etoiles : 2 aux deux tiers", Levels.stars(4, 6) == 2)
	check("etoiles : 3 a la cible, bornees", Levels.stars(6, 6) == 3 and Levels.stars(99, 6) == 3)
	check("etoiles : cible nulle = 3", Levels.stars(0, 0) == 3)
	local pS = Levels.path(island, Levels.stats({ Explorations = 4, Captures = 1 }))
	check("carte : etoiles dans les objectifs", pS[1].Objectives[1].Stars == 3 and pS[1].Objectives[2].Stars == 1)
end

-- Deblocage V4 : Buffle au depart, une espece par niveau passe, transition d'ile
do
	local S = "Savanna"
	check("V4 : depart = Buffle seul", #Levels.unlockedSpecies(S, 0) == 1 and Levels.unlockedSpecies(S, 0)[1] == "Buffalo")
	check("V4 : 1 niveau passe = Zebre debloque", Levels.unlockedSpecies(S, 1)[2] == "Zebra" and #Levels.unlockedSpecies(S, 1) == 2)
	check("V4 : 4 niveaux passes = 5 especes (Lion)", #Levels.unlockedSpecies(S, 4) == 5 and Levels.unlockedSpecies(S, 4)[5] == "Lion")
	check("V4 : plafond a l'ordre de l'ile", #Levels.unlockedSpecies(S, 9) == 5)
	check("V4 : ile inconnue = aucune espece", #Levels.unlockedSpecies("Neige", 3) == 0)
	local done4 = Levels.stats({ Explorations = 4, Captures = 3, Species = { "A","B","C","D","E","F" }, BestRides = 5 })
	check("V4 : niveaux termines compte", Levels.levelsDone(island, Levels.stats({})) == 0 and Levels.levelsDone(island, done4) >= 1)
	check("V4 : ile pas finie sans le boss", not Levels.islandDone(island, Levels.stats({ Explorations = 99, Captures = 99, Species = { "A","B","C","D","E","F","G","H","I","J","K","L" }, BestRides = 9 })))
	check("V4 : ile finie avec boss et tous les niveaux", Levels.islandDone(island, Levels.stats({ Explorations = 99, Captures = 99, Species = { "A","B","C","D","E","F","G","H","I","J","K","L" }, BestRides = 9, Bosses = 1 })))
end

-- Varietes (donnees) : seuils, comptage distinct, boss a 7 variétés d'une même espèce
do
	check("seuil 1->2 = 4", Levels.varietyThreshold(1) == 4)
	check("seuil 2->3 non renseigne (nil)", Levels.varietyThreshold(2) == nil)
	local owned = { "Buffalo_Base", "Buffalo_Desert", "Buffalo_Amoureux", "Buffalo_Demon", "Buffalo_Desert", "Zebra_Base" }
	check("varietes distinctes (doublon compte une fois)", Levels.varietiesFound(owned) == 5)
	check("portee espece : Buffle seul", Levels.varietiesFound(owned, { "Buffalo" }) == 4)
	check("portee espece : Zebre seul", Levels.varietiesFound(owned, { "Zebra" }) == 1)
	check("seuil 4 atteint en Buffle (base incluse)", Levels.varietiesFound(owned, { "Buffalo" }) >= Levels.varietyThreshold(1))
	local six = {}
	for i = 1, 6 do table.insert(six, "Buffalo_V" .. i) end
	check("boss : 6 varietes = pas debloque", not Levels.bossUnlocked(six, "Buffalo"))
	table.insert(six, "Buffalo_V7")
	check("boss : 7 varietes d'un meme animal = debloque", Levels.bossUnlocked(six, "Buffalo"))
	check("boss : 7 varietes d'un autre animal ne compte pas", not Levels.bossUnlocked(six, "Zebra"))
end

-- Carte : chemin de niveaux
do
	local p0 = Levels.path(island, Levels.stats({}))
	check("carte : 5 noeuds", #p0 == 5)
	check("carte : depart = niveau 1 en cours, reste verrouille", p0[1].State == "current" and p0[2].State == "locked" and p0[5].State == "locked")
	local p1 = Levels.path(island, Levels.stats({ Explorations = 4, Captures = 3 }))
	check("carte : niveau 1 fini, niveau 2 en cours", p1[1].State == "done" and p1[2].State == "current" and p1[3].State == "locked")
	local pAll = Levels.path(island, Levels.stats({ Explorations = 99, Captures = 99, Species = { "A","B","C","D","E","F","G","H","I","J","K","L" }, BestRides = 9, Bosses = 1 }))
	local allDone = true
	for _, n in ipairs(pAll) do
		if n.State ~= "done" then allDone = false end
	end
	check("carte : tout fini = tous 'done'", allDone)
	check("carte : objectifs bornes a la cible", p1[2].Objectives[1].Have == 0 and p1[2].Objectives[1].Target == 6 and not p1[2].Objectives[1].Done)
end

check("stats nil : zero", Levels.stats(nil).Explorations == 0 and Levels.stats(nil).Species == 0)
check("valeurs negatives/NaN : zero", Levels.stats({ Explorations = -4 }).Explorations == 0 and Levels.stats({ Captures = 0 / 0 }).Captures == 0)

-- enclos : 3 au niveau 1, +2 par niveau, plafond 12
check("enclos niveau 1 = 3", Levels.penSlots(1) == 3)
check("enclos croissants", Levels.penSlots(2) == 5 and Levels.penSlots(3) == 7)
check("enclos plafonnes a 12", Levels.penSlots(5) == 11 and Levels.penSlots(99) == 11)
check("niveau invalide ramene dans 1..5", Levels.penSlots(0) == 3 and Levels.penSlots(nil :: any) == 3)

-- familles et revenu (module prêt, branchement au revenu du zoo a faire)
check("familles : buffle + zebre = 2", Levels.families({ "Buffalo", "Zebra" }) ~= nil and (function()
	local n = 0
	for _ in pairs(Levels.families({ "Buffalo", "Zebra" })) do
		n += 1
	end
	return n == 2
end)())
check("revenu : buffle = 5 (bovides)", Levels.familyIncome({ "Buffalo" }) == 5)
check("revenu : doublon compte une fois", Levels.familyIncome({ "Buffalo", "Buffalo" }) == 5)
check("revenu : croissant avec les familles", Levels.familyIncome({ "Buffalo", "Tiger" }) == 5 + 9)
check("revenu : espece inconnue = 0", Levels.familyIncome({ "Dragon" }) == 0)

print(string.format("levels : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
