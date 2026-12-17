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
-- 14 especes d'origine + 6 de Jungle + 4 Desert + 3 Canyon violet + 4 Neige = 31, puis lot 3 « iles » : + 9 Glacier
-- + 10 Polar + 12 Antique (Olympe 4, Grande Muraille 8) = 62 (les 11 especes des regions en sommeil restent au catalogue)
-- atelier felins : + Flamant (Savane), Bison (Glacier), Chameau (Grande Muraille) = 65
check(
	"65 especes au catalogue",
	(function()
		local n = 0
		for _ in pairs(A) do
			n += 1
		end
		return n == 65
	end)()
)
local expected = {
	-- equilibrage v112 (T3) : vitesse montee du buffle 38 -> 42 (« trop lent »), du zebre 48 -> 36 (« trop rapide »)
	Buffalo = { Speed = 42, AngerTime = 12, TameTime = 2, ZooPerMin = 2 },
	Zebra = { Speed = 36, AngerTime = 9, TameTime = 2, ZooPerMin = 2 },
	Giraffe = { Speed = 40, AngerTime = 13, TameTime = 3, ZooPerMin = 4 },
	Elephant = { Speed = 30, AngerTime = 9, TameTime = 4, ZooPerMin = 8 }, -- v98 S13 : s'enerve vite (avant 16)
	Gorilla = { Speed = 38, AngerTime = 14, TameTime = 2, ZooPerMin = 3 },
	Crocodile = { Speed = 36, AngerTime = 13, TameTime = 2, ZooPerMin = 3 },
	Tiger = { Speed = 55, AngerTime = 10, TameTime = 4, ZooPerMin = 9 },
	Rhino = { Speed = 42, AngerTime = 15, TameTime = 4, ZooPerMin = 9 },
}
for name, e in pairs(expected) do
	local a = A[name]
	check(
		name .. " : vitesse, colere, capture, zoo conformes au catalogue",
		a ~= nil
			and a.Speed == e.Speed
			and a.AngerTime == e.AngerTime
			and a.CaptureLevel == e.TameTime -- difficulte du catalogue (TameTime = difficulte + 1 s, refonte B)
			and a.TameTime == e.TameTime + 1
			and a.ZooPerMin == e.ZooPerMin
	)
end

-- capacites : une par espece, valide, types du catalogue
local kindOf = {
	Buffalo = "CoinBonus",
	Zebra = "LateralSpeed",
	Giraffe = "HighJump",
	Elephant = "BreakWood",
	Gorilla = "BreakObstacle",
	Crocodile = "WaterCrossing",
	Tiger = "LeapSprint",
	Rhino = "ChargeBreak",
}
local allValid = true
for name, kind in pairs(kindOf) do
	if not Capacity.valid(A[name]) or A[name].Capacity.Kind ~= kind then
		allValid = false
		print("  capacite : " .. name)
	end
end
check("capacite valide et du bon type pour les 8 especes", allValid)
check(
	"valeurs : buffle +3 %, zebre +10 %, girafe x1,3, tigre +30 % (3 s), casse 1 sur 2",
	near(A.Buffalo.Capacity.Value, 0.03)
		and near(A.Zebra.Capacity.Value, 0.10)
		and near(A.Giraffe.Capacity.Value, 1.3)
		and near(A.Tiger.Capacity.Value, 0.30)
		and A.Tiger.Capacity.Duration == 3
		and near(A.Elephant.Capacity.Value, 0.5)
)
check("lion present (modele approuve) : entree locale", A.Lion ~= nil)

-- comportements (schemas) et etiquettes
local schemas = {
	Buffalo = "wander",
	Zebra = "flee",
	Elephant = "stay",
	Giraffe = "wander",
	Gorilla = "stay",
	Crocodile = "wander",
	Tiger = "charge",
	Rhino = "charge",
}
local okB = true
for name, b in pairs(schemas) do
	if A[name].Behaviour ~= b then
		okB = false
	end
end
check("schemas : buffle/girafe/crocodile errance, zebre fuite, elephant/gorille stable, tigre/rhinoceros charge", okB)
local labels = true
for _, a in pairs(A) do
	if type(a.Capacity.Label) ~= "string" or #a.Capacity.Label == 0 then
		labels = false
	end
end
check("libelles de capacite presents", labels)

-- capacites invalides
check("capacite absente : invalide", not Capacity.valid({}) and not Capacity.valid(nil))
check("type inconnu : invalide", not Capacity.valid({ Capacity = { Kind = "Magic", Value = 0.1 } }))
check("valeur > 2 : invalide", not Capacity.valid({ Capacity = { Kind = "BreakWood", Value = 2.5 } }))
check(
	"valeur 0 ou NaN : invalide",
	not Capacity.valid({ Capacity = { Kind = "CoinBonus", Value = 0 } })
		and not Capacity.valid({ Capacity = { Kind = "CoinBonus", Value = 0 / 0 } })
)

-- regles : saut, casse
check("saut girafe : hauteur x1,3", near(Rules.jumpPeak(A.Giraffe, cfg), cfg.JumpHeight * 1.3))
check("saut buffle : hauteur normale", near(Rules.jumpPeak(A.Buffalo, cfg), cfg.JumpHeight))
check(
	"capacityValue : espece sans ce type = 0",
	Rules.capacityValue(A.Buffalo, "BreakWood") == 0 and Rules.capacityValue(nil, "X") == 0
)
check(
	"chance de casse : elephant 0,5, buffle 0",
	near(Rules.breakChance(A.Elephant), 0.5) and Rules.breakChance(A.Buffalo) == 0
)
local breaks = 0
for i = 1, 1000 do
	if Rules.resolveObstacle({ Breakable = true }, A.Elephant, i / 1001) == "break" then
		breaks += 1
	end
end
check("elephant casse 1 obstacle sur 2 (" .. breaks .. "/1000)", math.abs(breaks / 1000 - 0.5) < 0.02)
check("buffle ne casse jamais", Rules.resolveObstacle({ Breakable = true }, A.Buffalo, 0) == "crash")
check("obstacle non cassable : crash", Rules.resolveObstacle({ Breakable = false }, A.Elephant, 0) == "crash")
check(
	"espece qui casse sans chance (Breaks seul) : casse toujours",
	Rules.resolveObstacle({ Breakable = true }, { Breaks = true }, 0.99) == "break"
)

-- pieces
check("pieces : buffle x1,03", near(Capacity.coinMultiplier(A.Buffalo), 1.03))
check("pieces : espece sans bonus pieces = 1", Capacity.coinMultiplier(A.Elephant) == 1)
check("capacite inconnue : invalide", not Capacity.valid({ Capacity = { Kind = "ChestChance", Value = 0.05 } }))

print(string.format("capacity : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
