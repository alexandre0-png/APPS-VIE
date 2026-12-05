-- Tests Lune des capacites par espece : validite, effets, probabilites, bonus du zoo, errance.
local process = require("@lune/process")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Capacity = require("../src/ReplicatedStorage/WildRush/Capacity")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local animals = AnimalConfig.Animals
local kinds, allValid, stats, wanderOk = {}, true, {}, true
local count = 0
for name, a in pairs(animals) do
	count += 1
	if not Capacity.valid(a) then
		allValid = false
		print("  capacite invalide : " .. name)
	end
	kinds[a.Capacity.Kind] = (kinds[a.Capacity.Kind] or 0) + 1
	check(name .. " : libelle de capacite", type(a.Capacity.Label) == "string" and #a.Capacity.Label > 0)
	check(name .. " : errance bornee", type(a.Wander) == "table" and a.Wander.Amp > 0 and a.Wander.Amp <= 8 and a.Wander.Freq > 0 and a.Wander.Freq <= 2)
	local key = a.Speed .. "/" .. a.AngerTime .. "/" .. a.TameTime
	stats[key] = (stats[key] or 0) + 1
end
check("8 especes avec capacite valide", count == 8 and allValid)
check("les 3 types de capacite sont utilises (au moins 2 especes chacun)", kinds.CoinBonus >= 2 and kinds.ChestChance >= 2 and kinds.TradeBonus >= 2)
local distinct = 0
for _ in pairs(stats) do
	distinct += 1
end
check("stats differentes d'une espece a l'autre (vitesse/colere/apprivoisement)", distinct >= 7)

-- invalides
check("capacite absente : invalide", not Capacity.valid({}) and not Capacity.valid(nil))
check("type inconnu : invalide", not Capacity.valid({ Capacity = { Kind = "Magic", Value = 0.1 } }))
check("valeur hors bornes : invalide", not Capacity.valid({ Capacity = { Kind = "CoinBonus", Value = 0.5 } }) and not Capacity.valid({ Capacity = { Kind = "CoinBonus", Value = 0 } }))
check("valeur NaN : invalide", not Capacity.valid({ Capacity = { Kind = "CoinBonus", Value = 0 / 0 } }))

-- pieces : multiplicateur
check("buffle : +3 % de pieces", math.abs(Capacity.coinMultiplier(animals.Buffalo) - 1.03) < 1e-9)
check("elephant (pas de bonus pieces) : x1", Capacity.coinMultiplier(animals.Elephant) == 1)
check("nil : x1", Capacity.coinMultiplier(nil) == 1)

-- coffres : frequence observee proche de la probabilite
local hits, n = 0, 40000
for i = 1, n do
	local roll = (i * 0.618034) % 1
	hits += Capacity.chestCount(animals.Zebra, roll)
end
local rate = hits / n
check("zebre : coffre ~5 % (observe " .. string.format("%.3f", rate) .. ")", math.abs(rate - 0.05) < 0.005)
check("buffle : jamais de coffre", Capacity.chestCount(animals.Buffalo, 0) == 0)
check("roll NaN : aucun coffre", Capacity.chestCount(animals.Zebra, 0 / 0) == 0)

-- zoo : bonus passif par espece decouverte, sans doublon, plafonne
local m1 = Capacity.tradeMultiplier(animals, { "Elephant" })
check("zoo : +5 % avec l'elephant", math.abs(m1 - 1.05) < 1e-9)
check("zoo : doublons ignores", math.abs(Capacity.tradeMultiplier(animals, { "Elephant", "Elephant" }) - 1.05) < 1e-9)
check("zoo : rien de decouvert = x1", Capacity.tradeMultiplier(animals, {}) == 1)
check("zoo : plafond +50 %", Capacity.tradeMultiplier(animals, { "Elephant", "Crocodile", "Elephant" }) <= 1.5)
check("zoo : especes inconnues ignorees", Capacity.tradeMultiplier(animals, { "Dragon" }) == 1)

print(string.format("capacity : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
