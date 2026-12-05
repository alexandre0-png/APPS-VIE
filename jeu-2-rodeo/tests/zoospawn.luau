-- Tests Lune : bonus de rencontre des habitats (Spawner.pickSpecies, Segments) : plafonne, jamais une garantie, plan existant inchange.
local process = require("@lune/process")
local Spawner = require("../src/ReplicatedStorage/WildRush/Spawner")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local list = { "Elephant", "Rhino", "Tiger" }

-- sans multiplicateurs : tirage identique a l'ancien (meme consommation du rng)
local identical = true
for seed = 1, 200 do
	local a, b = Spawner.newRng(seed), Spawner.newRng(seed)
	local old = list[a:NextInteger(1, #list)]
	local new = Spawner.pickSpecies(b, list, nil)
	if old ~= new or a:NextNumber() ~= b:NextNumber() then
		identical = false
	end
end
check("sans bonus : tirage identique a l'ancien et rng synchronise", identical)
local ones = true
for seed = 1, 100 do
	local a, b = Spawner.newRng(seed), Spawner.newRng(seed)
	if list[a:NextInteger(1, #list)] ~= Spawner.pickSpecies(b, list, { Elephant = 1, Rhino = 1 }) then
		ones = false
	end
end
check("multiplicateurs a 1 : tirage inchange", ones)
-- plans complets inchanges sans bonus
local plan1 = Spawner.plan("Savanna", 777, 30, AnimalConfig.Animals)
local sameCount = 0
for seg = 0, 29 do
	local a = Spawner.planSegment("Savanna", 777, seg, AnimalConfig.Animals, {}, nil)
	local b = Spawner.planSegment("Savanna", 777, seg, AnimalConfig.Animals, {}, { WeightMultipliers = nil })
	if #a == #b then
		sameCount += 1
	end
end
check("plan existant : meme nombre d'apparitions sans bonus", plan1 ~= nil and sameCount == 30)

-- avec bonus : la frequence monte, bornee ; les autres especes restent possibles
local function freq(mult, species, n)
	local counts = { Elephant = 0, Rhino = 0, Tiger = 0 }
	for seed = 1, n do
		counts[Spawner.pickSpecies(Spawner.newRng(seed * 7 + 1), list, mult)] += 1
	end
	return counts[species] / n, counts
end
local base = freq(nil, "Elephant", 6000)
local boosted, counts = freq({ Elephant = 1.15 }, "Elephant", 6000)
check("bonus +15 % : l'espece cible apparait plus souvent", boosted > base)
check(
	"bonus +15 % : jamais une garantie (les autres especes apparaissent encore)",
	counts.Rhino > 1500 and counts.Tiger > 1500
)
local huge, hugeCounts = freq({ Elephant = 1e9 }, "Elephant", 6000)
check("multiplicateur demesure plafonne a x2 (jamais une garantie)", huge < 0.6 and hugeCounts.Rhino > 1000)
local nan = freq({ Elephant = 0 / 0, Rhino = "x", Tiger = -5 }, "Elephant", 3000)
check("multiplicateurs invalides ignores", math.abs(nan - 1 / 3) < 0.05)

-- bout en bout : etat du zoo -> multiplicateurs
local s = ZooState.new(0)
Habitats.unlock(s, "Elephant")
s.habitats.Elephant.level = 5
check(
	"zoo : bonus uniquement pour les rares du meme groupe",
	Habitats.spawnWeightMultiplier(s, "Rhino") > 1
		and Habitats.spawnWeightMultiplier(s, "Zebra") == 1
		and Habitats.spawnWeightMultiplier(s, "Tiger") == 1
)

print(("zoospawn : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
