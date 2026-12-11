-- Tests Lune des niveaux (declencheur : especes de l'ile, seuils par niveau) : quotas de l'ile 1, progression, enclos, familles, revenu.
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
check(
	"niveaux : objectif unique = especes de l'ile",
	(function()
		for _, l in ipairs(island.Levels) do
			if #l.Objectives ~= 1 or l.Objectives[1].Kind ~= "IslandSpecies" then
				return false
			end
		end
		return true
	end)()
)

-- Seuil 1 -> 2 : 4 especes de l'ile ; niveaux 2 a 5 sans seuil : ne se terminent pas
local ISLAND = { "Buffalo", "Zebra", "Giraffe", "Elephant", "Lion" }
local function withSpecies(n: number, extra: { string }?)
	local list = {}
	for i = 1, n do
		table.insert(list, ISLAND[i])
	end
	for _, e in ipairs(extra or {}) do
		table.insert(list, e)
	end
	return Levels.stats({ Species = list })
end
check("stats : especes de l'ile comptees", withSpecies(3).IslandSpecies == 3)
check(
	"stats : especes hors ile non comptees",
	Levels.stats({ Species = { "Buffalo", "Gorilla", "Tiger" } }).IslandSpecies == 1
)
check(
	"depart : niveau 1 courant, 0 espece",
	Levels.current(island, withSpecies(0)).Id == 1 and not Levels.levelDone(island.Levels[1], withSpecies(0))
)
check("3 especes : niveau 1 pas fini", not Levels.levelDone(island.Levels[1], withSpecies(3)))
check("4 especes : niveau 1 fini (seuil 4)", Levels.levelDone(island.Levels[1], withSpecies(4)))
check("niveau 2 devient le courant", Levels.current(island, withSpecies(4)).Id == 2)
check(
	"niveau 2 sans seuil : ne se termine jamais",
	not Levels.levelDone(island.Levels[2], withSpecies(99, { "Gorilla", "Tiger" }))
)
check(
	"objectif niveau 1 : cible 4, avance 2, 1 etoile",
	(function()
		local o = Levels.objectives(island.Levels[1], withSpecies(2))[1]
		return o.Target == 4 and o.Have == 2 and not o.Done and o.Stars == 1
	end)()
)
check(
	"objectif niveau 2 sans seuil : cible nil",
	(function()
		local o = Levels.objectives(island.Levels[2], withSpecies(2))[1]
		return o.Target == nil and o.Have == 2 and not o.Done and o.Stars == 0
	end)()
)
check("stars : cible nil = 0", Levels.stars(3, nil) == 0)

-- Deblocage V4 : Buffle au depart, une espece par niveau passe, transition d'ile
do
	local S = "Savanna"
	check(
		"V4 : depart = Buffle seul",
		#Levels.unlockedSpecies(S, 0) == 1 and Levels.unlockedSpecies(S, 0)[1] == "Buffalo"
	)
	check(
		"V4 : 1 niveau passe = Zebre debloque",
		Levels.unlockedSpecies(S, 1)[2] == "Zebra" and #Levels.unlockedSpecies(S, 1) == 2
	)
	check(
		"V4 : 4 niveaux passes = 5 especes (Lion)",
		#Levels.unlockedSpecies(S, 4) == 5 and Levels.unlockedSpecies(S, 4)[5] == "Lion"
	)
	check("V4 : plafond a l'ordre de l'ile", #Levels.unlockedSpecies(S, 9) == 5)
	check("V4 : ile inconnue = aucune espece", #Levels.unlockedSpecies("Neige", 3) == 0)
	check("V4 : sans seuil 2 a 5, ile pas finie", not Levels.islandDone(island, withSpecies(5)))
	-- fixture de test : seuils fictifs 2 a 5, restaure ensuite (les vrais seuils restent non donnes)
	local saved = {}
	for k, v in pairs(Levels.VarietyThresholds) do
		saved[k] = v
	end
	Levels.VarietyThresholds = { [1] = 4, [2] = 5, [3] = 5, [4] = 5, [5] = 5 }
	check("V4 : fixture, niveaux passes un a un, ile finie", Levels.islandDone(island, withSpecies(5)))
	Levels.VarietyThresholds = saved
	check("V4 : seuils reels restaures", Levels.varietyThreshold(2) == nil)
end

-- Varietes (donnees) : seuils, comptage distinct, boss a 7 variétés d'une même espèce
do
	check("seuil 1->2 = 4", Levels.varietyThreshold(1) == 4)
	check("seuil 2->3 non renseigne (nil)", Levels.varietyThreshold(2) == nil)
	local owned =
		{ "Buffalo_Base", "Buffalo_Desert", "Buffalo_Amoureux", "Buffalo_Demon", "Buffalo_Desert", "Zebra_Base" }
	check("varietes distinctes (doublon compte une fois)", Levels.varietiesFound(owned) == 5)
	check("portee espece : Buffle seul", Levels.varietiesFound(owned, { "Buffalo" }) == 4)
	check("portee espece : Zebre seul", Levels.varietiesFound(owned, { "Zebra" }) == 1)
	check(
		"seuil 4 atteint en Buffle (base incluse)",
		Levels.varietiesFound(owned, { "Buffalo" }) >= Levels.varietyThreshold(1)
	)
	local six = {}
	for i = 1, 6 do
		table.insert(six, "Buffalo_V" .. i)
	end
	check("boss : 6 varietes = pas debloque", not Levels.bossUnlocked(six, "Buffalo"))
	table.insert(six, "Buffalo_V7")
	check("boss : 7 varietes d'un meme animal = debloque", Levels.bossUnlocked(six, "Buffalo"))
	check("boss : 7 varietes d'un autre animal ne compte pas", not Levels.bossUnlocked(six, "Zebra"))
end

-- Carte : chemin de niveaux
do
	local p0 = Levels.path(island, withSpecies(0))
	check("carte : 5 noeuds", #p0 == 5)
	check(
		"carte : depart = niveau 1 en cours, reste verrouille",
		p0[1].State == "current" and p0[2].State == "locked" and p0[5].State == "locked"
	)
	local p1 = Levels.path(island, withSpecies(4))
	check(
		"carte : niveau 1 fini, niveau 2 en cours",
		p1[1].State == "done" and p1[2].State == "current" and p1[3].State == "locked"
	)
	check("carte : objectif niveau 2 sans seuil", p1[2].Objectives[1].Target == nil)
end

check(
	"stats nil : zero",
	Levels.stats(nil).Explorations == 0 and Levels.stats(nil).Species == 0 and Levels.stats(nil).IslandSpecies == 0
)
check(
	"valeurs negatives/NaN : zero",
	Levels.stats({ Explorations = -4 }).Explorations == 0 and Levels.stats({ Captures = 0 / 0 }).Captures == 0
)

-- enclos : 3 au niveau 1, +2 par niveau, plafond 12
check("enclos niveau 1 = 3", Levels.penSlots(1) == 3)
check("enclos croissants", Levels.penSlots(2) == 5 and Levels.penSlots(3) == 7)
check("enclos Savane plafonnes a 11 (niveau 5)", Levels.penSlots(5) == 11 and Levels.penSlots(99) == 11)
check("hors Savane : tous les enclos (plafond 24)", Levels.allPenSlots() == Levels.PenMax and Levels.PenMax >= 21)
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
