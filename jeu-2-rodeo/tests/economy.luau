local Economy = require("../src/ReplicatedStorage/WildRush/Economy")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local w = Economy.newWallet()
check("gain positif", (Economy.addCoins(w, 100)) and w.coins == 100)
local ok, reason = Economy.addCoins(w, -50)
check("gain negatif refuse", not ok and reason == "montant_invalide" and w.coins == 100)
check("gain zero refuse", not (Economy.addCoins(w, 0)))
check("gain NaN refuse", not (Economy.addCoins(w, 0 / 0)))
check("gain infini refuse", not (Economy.addCoins(w, math.huge)))
check("gain fractionnaire refuse", not (Economy.addCoins(w, 1.5)))
check("gain non numerique refuse", not (Economy.addCoins(w, "10" :: any)))

-- gemmes supprimees (lot 8, D5) : plus de monnaie secondaire, conversion 1 gemme = 100 pieces
check(
	"plus d'API gemmes ni de catalogue de prix en gemmes",
	Economy.addGems == nil and Economy.spend == nil and Economy.canAfford == nil and Economy.CONFIG.Prices == nil
)
check("portefeuille : une seule monnaie", Economy.newWallet().gems == nil and Economy.newWallet().coins == 0)
check(
	"conversion : 1 gemme = 100 pieces",
	Economy.GEM_TO_COINS == 100 and Economy.gemsToCoins(1) == 100 and Economy.gemsToCoins(7) == 700
)
check(
	"conversion : valeurs invalides = 0",
	Economy.gemsToCoins(-3) == 0
		and Economy.gemsToCoins(0 / 0) == 0
		and Economy.gemsToCoins(math.huge) == 0
		and Economy.gemsToCoins("5" :: any) == 0
		and Economy.gemsToCoins(nil) == 0
)

-- gains de course (D11) : l'argent de course vient UNIQUEMENT des caisses d'argent
check(
	"plus de paiement au metre, aux captures ni de pieces au sol",
	Economy.runReward == nil
		and Economy.captureReward == nil
		and Economy.pickupValue == nil
		and Economy.CONFIG.CoinsPerMeter == nil
		and Economy.CONFIG.CaptureReward == nil
)
check("les captures rapportent 0 piece", Economy.CAPTURE_COINS == 0)
local CFG = Economy.CONFIG
check("caisse de depart en Savane = base", Economy.crateValue(0, "Savanna") == CFG.CrateBase)
check(
	"facteur de distance : 1 au depart, maximum a la rampe",
	Economy.crateFactor(0) == 1 and Economy.crateFactor(CFG.CrateDistanceRamp) == CFG.CrateDistanceMax
)
check(
	"facteur de distance borne (jamais au-dela du maximum)",
	Economy.crateFactor(1e12) == CFG.CrateDistanceMax and Economy.crateFactor(math.huge) == CFG.CrateDistanceMax
)
check(
	"facteur de distance : valeurs invalides = 1",
	Economy.crateFactor(-50) == 1
		and Economy.crateFactor(0 / 0) == 1
		and Economy.crateFactor(nil) == 1
		and Economy.crateFactor("x" :: any) == 1
)
check(
	"facteur de distance : lineaire (mi-rampe = 1,75)",
	math.abs(Economy.crateFactor(CFG.CrateDistanceRamp / 2) - 1.75) < 1e-9
)
check(
	"valeur d'une caisse : entier positif",
	Economy.crateValue(777, "Jungle") % 1 == 0 and Economy.crateValue(777, "Jungle") > 0
)
check(
	"valeur de caisse : multiplicateur de monture (borne a 10, invalide = 1)",
	Economy.crateValue(0, "Savanna", 2) == 2 * CFG.CrateBase
		and Economy.crateValue(0, "Savanna", 1e9) == 10 * CFG.CrateBase
		and Economy.crateValue(0, "Savanna", 0 / 0) == CFG.CrateBase
		and Economy.crateValue(0, "Savanna", -3) == 0
)
check(
	"distance negative ou NaN : valeur de depart",
	Economy.crateValue(-100, "Savanna") == CFG.CrateBase and Economy.crateValue(0 / 0, "Savanna") == CFG.CrateBase
)
check(
	"zone inconnue : multiplicateur 1",
	Economy.crateValue(0, "Atlantide") == CFG.CrateBase
		and Economy.zoneMult("Atlantide") == 1
		and Economy.zoneMult(nil) == 1
)
local maxValue = Economy.crateValue(1e9, "Snow")
check("valeur maximale bornee (base x 3,2 x 2,5)", maxValue == math.floor(CFG.CrateBase * 3.2 * 2.5 + 1e-6))
check(
	"le plafond monte avec l'ile",
	Economy.maxCoinsPerRun("Jungle") > Economy.maxCoinsPerRun("Savanna")
		and Economy.maxCoinsPerRun("Snow") > Economy.maxCoinsPerRun("Jungle")
)
-- garde-fou par course : jamais au-dela du plafond, jamais negatif
local capSav = Economy.maxCoinsPerRun("Savanna")
local gain, hit = Economy.crateGain(75, 0, "Savanna")
check("garde-fou : encaissement normal", gain == 75 and hit == false)
gain, hit = Economy.crateGain(75, capSav - 20, "Savanna")
check("garde-fou : encaisse seulement la place restante", gain == 20 and hit == true)
gain, hit = Economy.crateGain(75, capSav, "Savanna")
check("garde-fou atteint : 0 piece", gain == 0 and hit == true)
gain = Economy.crateGain(75, capSav * 10, "Savanna")
check("garde-fou depasse : 0, jamais negatif", gain == 0)
gain = Economy.crateGain(-5, 0, "Savanna")
check("valeur negative : 0", gain == 0)
do
	local total, n = 0, 0
	while true do
		local g, capped = Economy.crateGain(Economy.crateValue(1e9, "Savanna"), total, "Savanna")
		total += g
		n += 1
		if capped or n > 10000 then
			break
		end
	end
	check("abus (caisses a l'infini) : le total s'arrete exactement au garde-fou", total == capSav and n < 10000)
end

check("plafond des pieces bonus d'habitat inchange", Economy.CONFIG.MaxCoinsPerRun == 500)

-- récompense de mission
local w2 = Economy.newWallet()
Economy.applyMissionReward(w2, { coins = 300, gems = 2 })
check("recompense mission : gemmes converties en pieces (300 + 2 x 100)", w2.coins == 500 and w2.gems == nil)
local w3 = Economy.newWallet()
Economy.applyMissionReward(w3, { coins = 100 })
check("recompense mission en pieces seules", w3.coins == 100)

print(string.format("economy : %d reussis, %d echecs", passed, failed))
if failed > 0 then
	error("tests economy en echec")
end
