-- Tests Lune du catalogue des especes (valeurs centralisees dans AnimalConfig) et des capacites.
local process = require("@lune/process")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Capacity = require("../src/ReplicatedStorage/WildRush/Capacity")
local Rules = require("../src/ReplicatedStorage/WildRush/Rules")
local cfg = require("../src/ReplicatedStorage/WildRush/GameConfig")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local A = AnimalConfig.Animals
local near = function(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

-- catalogue : 8 especes, valeurs de la proposition de gestion (vitesse, colere, capture, zoo)
check("8 especes au catalogue", (function()
	local n = 0
	for _ in pairs(A) do
		n += 1
	end
	return n == 8
end)())
local expected = {
	Buffalo = { Speed = 38, AngerTime = 12, TameTime = 2, ZooIncome = 2 },
	Zebra = { Speed = 48, AngerTime = 9, TameTime = 2, ZooIncome = 2 },
	Giraffe = { Speed = 40, AngerTime = 13, TameTime = 3, ZooIncome = 4 },
	Elephant = { Speed = 30, AngerTime = 16, TameTime = 4, ZooIncome = 8 },
	Gorilla = { Speed = 38, AngerTime = 14, TameTime = 2, ZooIncome = 3 },
	Crocodile = { Speed = 36, AngerTime = 13, TameTime = 2, ZooIncome = 3 },
	Tiger = { Speed = 55, AngerTime = 10, TameTime = 4, ZooIncome = 9 },
	Rhino = { Speed = 42, AngerTime = 15, TameTime = 4, ZooIncome = 9 },
}
for name, e in pairs(expected) do
	local a = A[name]
	check(name .. " : vitesse, colere, capture, zoo conformes au catalogue", a ~= nil and a.Speed == e.Speed and a.AngerTime == e.AngerTime and a.TameTime == e.TameTime and a.ZooIncome == e.ZooIncome)
end

-- capacites : une par espece, valide, types du catalogue
local kindOf = {
	Buffalo = "CoinBonus", Zebra = "LateralSpeed", Giraffe = "JumpBonus", Elephant = "BreakChance",
	Gorilla = "BreakChance", Crocodile = "WaterSafe", Tiger = "SprintBurst", Rhino = "BreakChance",
}
local allValid = true
for name, kind in pairs(kindOf) do
	if not Capacity.valid(A[name]) or A[name].Capacity.Kind ~= kind then
		allValid = false
		print("  capacite : " .. name)
	end
end
check("capacite valide et du bon type pour les 8 especes", allValid)
check("valeurs : buffle +3 %, zebre +10 %, girafe x1,3, tigre +30 %, casse 1 sur 2", near(A.Buffalo.Capacity.Value, 0.03) and near(A.Zebra.Capacity.Value, 0.10) and near(A.Giraffe.Capacity.Value, 0.30) and near(A.Tiger.Capacity.Value, 0.30) and near(A.Elephant.Capacity.Value, 0.5))

-- comportements et etiquettes
local behaviours = { Buffalo = "Graze", Zebra = "Flee", Rhino = "Charge", Elephant = "Graze", Tiger = "Graze" }
local okB = true
for name, b in pairs(behaviours) do
	if A[name].Behavior ~= b then
		okB = false
	end
end
check("comportements : zebre fuit, rhinoceros charge, les autres paisibles", okB)
local labels = true
for _, a in pairs(A) do
	if type(a.Capacity.Label) ~= "string" or #a.Capacity.Label == 0 then
		labels = false
	end
	if type(a.Wander) ~= "table" or a.Wander.Amp <= 0 or a.Wander.Amp > 8 then
		labels = false
	end
end
check("libelles et errance presents et bornes", labels)

-- capacites invalides
check("capacite absente : invalide", not Capacity.valid({}) and not Capacity.valid(nil))
check("type inconnu : invalide", not Capacity.valid({ Capacity = { Kind = "Magic", Value = 0.1 } }))
check("valeur > 1 : invalide", not Capacity.valid({ Capacity = { Kind = "BreakChance", Value = 1.5 } }))
check("valeur 0 ou NaN : invalide", not Capacity.valid({ Capacity = { Kind = "CoinBonus", Value = 0 } }) and not Capacity.valid({ Capacity = { Kind = "CoinBonus", Value = 0 / 0 } }))

-- regles : saut, casse, lateral, sprint
check("saut girafe : hauteur x1,3", near(Rules.jumpPeak(A.Giraffe, cfg), cfg.JumpHeight * 1.3))
check("saut buffle : hauteur normale", near(Rules.jumpPeak(A.Buffalo, cfg), cfg.JumpHeight))
check("capacityValue : espece sans ce type = 0", Rules.capacityValue(A.Buffalo, "BreakChance") == 0 and Rules.capacityValue(nil, "X") == 0)
local crashes, breaks = 0, 0
for i = 1, 1000 do
	local o = { Breakable = true }
	if Rules.resolveObstacle(o, A.Elephant, i / 1001) == "break" then
		breaks += 1
	end
end
check("elephant casse 1 obstacle sur 2 (" .. breaks .. "/1000)", math.abs(breaks / 1000 - 0.5) < 0.02)
check("buffle ne casse jamais", Rules.resolveObstacle({ Breakable = true }, A.Buffalo, 0) == "crash")
check("obstacle non cassable : crash", Rules.resolveObstacle({ Breakable = false }, A.Elephant, 0) == "crash")
check("espece sans chance de casse mais Breaks : casse toujours", Rules.resolveObstacle({ Breakable = true }, { Breaks = true }, 0.99) == "break")

-- piece : coffre et bonus de pieces (fonctions generiques)
check("pieces : buffle x1,03", near(Capacity.coinMultiplier(A.Buffalo), 1.03))
check("pieces : espece sans bonus pieces = 1", Capacity.coinMultiplier(A.Elephant) == 1)
check("coffre : roll sous la chance", Capacity.chestCount({ Capacity = { Kind = "ChestChance", Value = 0.05 } }, 0.01) == 1)
check("coffre : roll au-dessus = 0", Capacity.chestCount({ Capacity = { Kind = "ChestChance", Value = 0.05 } }, 0.5) == 0)
check("zoo : bonus passif d'espece (type TradeBonus generique)", near(Capacity.tradeMultiplier({ X = { Capacity = { Kind = "TradeBonus", Value = 0.05 } } }, { "X", "X" }), 1.05))
check("zoo : plafond +50 %", Capacity.tradeMultiplier({ X = { Capacity = { Kind = "TradeBonus", Value = 0.9 } } }, { "X" }) == 1.5)

print(string.format("capacity : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
