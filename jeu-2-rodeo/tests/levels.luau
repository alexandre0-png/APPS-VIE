-- Tests Lune des niveaux : donnees de l'ile 1 et enclos du bateau (penSlots / allPenSlots, lus par Progress).
-- Nettoyage v107 : les tests de l'ancien moteur (stats, seuils, chemin, familles, revenu) sont partis avec ce code mort.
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

-- enclos : 3 au niveau 1, +2 par niveau, plafond 12
check("enclos niveau 1 = 3", Levels.penSlots(1) == 3)
check("enclos croissants", Levels.penSlots(2) == 5 and Levels.penSlots(3) == 7)
check("enclos Savane plafonnes a 11 (niveau 5)", Levels.penSlots(5) == 11 and Levels.penSlots(99) == 11)
check("hors Savane : tous les enclos (plafond 24)", Levels.allPenSlots() == Levels.PenMax and Levels.PenMax >= 21)
check("niveau invalide ramene dans 1..5", Levels.penSlots(0) == 3 and Levels.penSlots(nil :: any) == 3)

print(string.format("levels : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
