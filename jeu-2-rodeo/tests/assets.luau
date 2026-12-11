-- Tests Lune des identifiants approuves : formes numeriques, etape du bateau selon les enclos.
local process = require("@lune/process")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local function allNumbers(t): boolean
	for _, v in pairs(t) do
		if type(v) == "table" then
			if not allNumbers(v) then
				return false
			end
		elseif type(v) ~= "number" then
			return false
		end
	end
	return true
end
check(
	"identifiants numeriques (visiteurs, decor, carte, bateau, enclos, canon)",
	allNumbers(Assets.Visitors)
		and allNumbers(Assets.Decor)
		and allNumbers(Assets.Maps)
		and allNumbers(Assets.Boat)
		and allNumbers(Assets.Pen)
		and type(Assets.Cannon) == "number"
)
check(
	"3 etapes de bateau (2, 4, 6 emplacements)",
	#Assets.Boat == 3 and Assets.Boat[1].Slots == 2 and Assets.Boat[3].Slots == 6
)
check("etape : 1-2 enclos -> etape 1", Assets.boatStageFor(1) == 1 and Assets.boatStageFor(2) == 1)
check("etape : 3-4 enclos -> etape 2", Assets.boatStageFor(3) == 2 and Assets.boatStageFor(4) == 2)
check("etape : 5-6 enclos -> etape 3", Assets.boatStageFor(5) == 3 and Assets.boatStageFor(6) == 3)
check("etape : plus de 6 -> derniere etape", Assets.boatStageFor(9) == 3)
check("3 enclos approuves (niveaux 1 a 3)", #Assets.Pen == 3)

print(string.format("assets : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
