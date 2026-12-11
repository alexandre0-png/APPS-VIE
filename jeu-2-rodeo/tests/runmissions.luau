-- Tests Lune des 8 missions en partie : seuils, une fois par partie, Acrobate sans mourir, aucune progression.
local process = require("@lune/process")
local RunMissions = require("../src/ReplicatedStorage/WildRush/RunMissions")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local function has(list, id)
	return table.find(list, id) ~= nil
end

check("8 missions", #RunMissions.List == 8)
check(
	"ids uniques",
	(function()
		local seen = {}
		for _, m in ipairs(RunMissions.List) do
			if seen[m.Id] then
				return false
			end
			seen[m.Id] = true
		end
		return true
	end)()
)
check("recompenses par defaut connues", RunMissions.DEFAULT_REWARD.Coins == 50 and RunMissions.DEFAULT_REWARD.XP == 20)

-- seuils : juste en dessous / juste atteint
check(
	"Survivant : 59 s non, 60 s oui",
	not has(RunMissions.evaluate({ Duration = 59 }), "Survivant")
		and has(RunMissions.evaluate({ Duration = 60 }), "Survivant")
)
check(
	"Cavalier : 4 animaux non, 5 oui",
	not has(RunMissions.evaluate({ DistinctAnimals = 4 }), "Cavalier")
		and has(RunMissions.evaluate({ DistinctAnimals = 5 }), "Cavalier")
)
check(
	"Explorateur : 999 m non, 1000 m oui",
	not has(RunMissions.evaluate({ Distance = 999 }), "Explorateur")
		and has(RunMissions.evaluate({ Distance = 1000 }), "Explorateur")
)
check(
	"Collectionneur : 2 especes non, 3 oui",
	not has(RunMissions.evaluate({ NewSpecies = 2 }), "Collectionneur")
		and has(RunMissions.evaluate({ NewSpecies = 3 }), "Collectionneur")
)
check(
	"Chasseur de distance : 2 499 m non, 2 500 m oui",
	not has(RunMissions.evaluate({ Distance = 2499 }), "ChasseurDeDistance")
		and has(RunMissions.evaluate({ Distance = 2500 }), "ChasseurDeDistance")
)
check(
	"Expert du lasso : 4 captures non, 5 oui",
	not has(RunMissions.evaluate({ Captures = 4 }), "ExpertLasso")
		and has(RunMissions.evaluate({ Captures = 5 }), "ExpertLasso")
)
check(
	"Sans peur : 179 s non, 180 s oui",
	not has(RunMissions.evaluate({ Duration = 179 }), "SansPeur")
		and has(RunMissions.evaluate({ Duration = 180 }), "SansPeur")
)

-- Acrobate : 5 changements, mais pas si la partie se termine par une mort
check("Acrobate : 5 changements vivant = fait", has(RunMissions.evaluate({ Swaps = 5, Died = false }), "Acrobate"))
check(
	"Acrobate : 5 changements puis mort = non fait",
	not has(RunMissions.evaluate({ Swaps = 5, Died = true }), "Acrobate")
)

-- Une partie peut completer plusieurs missions, chacune une seule fois
local all = RunMissions.evaluate({
	Duration = 200,
	DistinctAnimals = 6,
	Distance = 3000,
	NewSpecies = 4,
	Swaps = 6,
	Captures = 6,
	Died = false,
})
check("une partie : les 8 missions possibles sont listees une fois", #all == 8 and #(function()
	local seen, dup = {}, false
	for _, id in ipairs(all) do
		if seen[id] then
			dup = true
		end
		seen[id] = true
	end
	return dup and {} or all
end)() == 8)
check("resume vide : aucune mission", #RunMissions.evaluate({}) == 0 and #RunMissions.evaluate(nil) == 0)
check("valeurs non numeriques ignorees", #RunMissions.evaluate({ Distance = "x", Duration = {} }) == 0)

check("find : mission connue", RunMissions.find("Explorateur") ~= nil and RunMissions.find("Inconnue") == nil)

print(("runmissions : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
