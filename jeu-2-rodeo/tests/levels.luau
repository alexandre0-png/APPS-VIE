-- Tests Lune des niveaux (objectifs validés) : progression par quotas, enclos, familles, revenu.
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
check("chaque niveau a au moins un objectif", (function()
	for _, l in ipairs(island.Levels) do
		if #l.Objectives == 0 then
			return false
		end
	end
	return true
end)())
check("cibles strictement positives", (function()
	for _, l in ipairs(island.Levels) do
		for _, o in ipairs(l.Objectives) do
			if o.Target <= 0 then
				return false
			end
		end
	end
	return true
end)())

-- niveau 1 : 3 visites et 3 especes
local empty = Levels.stats({})
check("depart : niveau 1 courant", Levels.current(island, empty).Id == 1)
check("depart : niveau 1 non termine", not Levels.levelDone(island.Levels[1], empty))
local two = Levels.stats({ Visits = 3, Species = { "Buffalo", "Zebra" } })
check("3 visites mais 2 especes : pas fini", not Levels.levelDone(island.Levels[1], two))
local done1 = Levels.stats({ Visits = 3, Species = { "Buffalo", "Zebra", "Elephant" } })
check("niveau 1 : 3 visites + 3 especes = fini", Levels.levelDone(island.Levels[1], done1))
check("niveau 2 devient le courant", Levels.current(island, done1).Id == 2)

-- progression : tout termine -> dernier niveau reste courant
local all = Levels.stats({ Visits = 99, Species = { "Buffalo", "Zebra", "Elephant", "Giraffe", "Gorilla", "Crocodile", "Tiger", "Rhino" }, Bosses = 5 })
check("tout termine : dernier niveau", Levels.current(island, all).Id == 5)

-- entrees hostiles
check("stats nil : zero", Levels.stats(nil).Visits == 0 and Levels.stats(nil).Species == 0)
check("visites negatives/NaN : zero", Levels.stats({ Visits = -4 }).Visits == 0 and Levels.stats({ Visits = 0 / 0 }).Visits == 0)
check("espece hors liste ignoree pour les familles", Levels.stats({ Species = { "Dragon" } }).Families == 0)

-- familles : une espece par famille, doublons comptes une fois
check("familles : buffle + zebre = 2", Levels.stats({ Species = { "Buffalo", "Zebra" } }).Families == 2)
check("familles : doublon de buffle = 1", Levels.stats({ Species = { "Buffalo", "Buffalo" } }).Families == 1)
check("familles : 8 especes = 8 familles", Levels.stats({ Species = { "Buffalo", "Zebra", "Elephant", "Giraffe", "Gorilla", "Crocodile", "Tiger", "Rhino" } }).Families == 8)

-- enclos : 3 au niveau 1, +2 par niveau, plafond 12
check("enclos niveau 1 = 3", Levels.penSlots(1) == 3)
check("enclos croissants", Levels.penSlots(2) == 5 and Levels.penSlots(3) == 7)
check("enclos plafonnes a 12", Levels.penSlots(5) == 11 and Levels.penSlots(99) == 11)
check("niveau invalide ramene dans 1..5", Levels.penSlots(0) == 3 and Levels.penSlots(nil :: any) == 3)

-- revenu : familles presentes seulement, une fois chacune
check("revenu : aucun animal = 0", Levels.familyIncome({}) == 0)
check("revenu : buffle = 5 (bovides)", Levels.familyIncome({ "Buffalo" }) == 5)
check("revenu : doublon compte une fois", Levels.familyIncome({ "Buffalo", "Buffalo" }) == 5)
check("revenu : croissant avec les familles", Levels.familyIncome({ "Buffalo", "Tiger" }) == 5 + 9)
check("revenu : espece inconnue = 0", Levels.familyIncome({ "Dragon" }) == 0)

print(string.format("levels : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
