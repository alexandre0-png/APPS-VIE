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

-- dépenses
ok, reason = Economy.spend(w, "habitat_1")
check("depense sans fonds refusee", not ok and reason == "fonds_insuffisants" and w.coins == 100)
ok, reason = Economy.spend(w, "inconnu")
check("article inconnu refuse", not ok and reason == "article_inconnu")
Economy.addCoins(w, 400)
check("depense avec fonds", (Economy.spend(w, "habitat_1")) and w.coins == 0)
check("pas de solde negatif", not (Economy.spend(w, "habitat_1")) and w.coins == 0)

-- gemmes
check("gemmes en course refusees", not (Economy.addGems(w, 5, "run")))
check("gemmes mission ok", (Economy.addGems(w, 5, "mission")) and w.gems == 5)
check("gemmes negatives refusees", not (Economy.addGems(w, -1, "purchase")))
check("cosmetique en gemmes", not (Economy.spend(w, "skin_saddle_red")) and w.gems == 5)
Economy.addGems(w, 20, "purchase")
check("cosmetique achete", (Economy.spend(w, "skin_saddle_red")) and w.gems == 5)
check("pieces ne paient pas les gemmes", Economy.canAfford({ coins = 99999, gems = 0 }, "boost_revive") == false)

-- gains de course (D11) : l'argent de course vient UNIQUEMENT des caisses d'argent
check("plus de paiement au metre, aux captures ni de pieces au sol", Economy.runReward == nil and Economy.captureReward == nil and Economy.pickupValue == nil and Economy.CONFIG.CoinsPerMeter == nil and Economy.CONFIG.CaptureReward == nil)
check("les captures rapportent 0 piece", Economy.CAPTURE_COINS == 0)
local CFG = Economy.CONFIG
check("caisse de depart en Savane = base", Economy.crateValue(0, "Savanna") == CFG.CrateBase)
check("facteur de distance : 1 au depart, maximum a la rampe", Economy.crateFactor(0) == 1 and Economy.crateFactor(CFG.CrateDistanceRamp) == CFG.CrateDistanceMax)
check("facteur de distance borne (jamais au-dela du maximum)", Economy.crateFactor(1e12) == CFG.CrateDistanceMax and Economy.crateFactor(math.huge) == CFG.CrateDistanceMax)
check("facteur de distance : valeurs invalides = 1", Economy.crateFactor(-50) == 1 and Economy.crateFactor(0 / 0) == 1 and Economy.crateFactor(nil) == 1 and Economy.crateFactor("x" :: any) == 1)
check("facteur de distance : lineaire (mi-rampe = 1,75)", math.abs(Economy.crateFactor(CFG.CrateDistanceRamp / 2) - 1.75) < 1e-9)
check("valeur d'une caisse : entier positif", Economy.crateValue(777, "Jungle") % 1 == 0 and Economy.crateValue(777, "Jungle") > 0)
check("valeur de caisse : multiplicateur de monture (borne a 10, invalide = 1)", Economy.crateValue(0, "Savanna", 2) == 2 * CFG.CrateBase and Economy.crateValue(0, "Savanna", 1e9) == 10 * CFG.CrateBase and Economy.crateValue(0, "Savanna", 0 / 0) == CFG.CrateBase and Economy.crateValue(0, "Savanna", -3) == 0)
check("distance negative ou NaN : valeur de depart", Economy.crateValue(-100, "Savanna") == CFG.CrateBase and Economy.crateValue(0 / 0, "Savanna") == CFG.CrateBase)
check("zone inconnue : multiplicateur 1", Economy.crateValue(0, "Atlantide") == CFG.CrateBase and Economy.zoneMult("Atlantide") == 1 and Economy.zoneMult(nil) == 1)
local maxValue = Economy.crateValue(1e9, "Snow")
check("valeur maximale bornee (base x 3,2 x 2,5)", maxValue == math.floor(CFG.CrateBase * 3.2 * 2.5 + 1e-6))
check("le plafond monte avec l'ile", Economy.maxCoinsPerRun("Jungle") > Economy.maxCoinsPerRun("Savanna") and Economy.maxCoinsPerRun("Snow") > Economy.maxCoinsPerRun("Jungle"))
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

-- cohérence prix / progression : une course ne suffit pas pour la fin de progression (plafond de course le plus bas = Savane)
local maxRun = Economy.maxCoinsPerRun("Savanna")
local endgame = 0
for _, item in Economy.CONFIG.Prices do
	if item.currency == "coins" and item.price > endgame then
		endgame = item.price
	end
end
check("une course n'achete pas la fin de progression", maxRun < endgame)
-- le garde-fou (2 000 en Savane) est un plafond d'abus : un debutant gagne environ 135 par course (tests/courses.luau)
check("au moins 3 courses plafonnees pour la fin", endgame / maxRun >= 3)
check("premier achat accessible en peu de courses", Economy.CONFIG.Prices.habitat_1.price <= maxRun * 2)
check("plafond des pieces bonus d'habitat inchange", Economy.CONFIG.MaxCoinsPerRun == 500)

-- récompense de mission
local w2 = Economy.newWallet()
Economy.applyMissionReward(w2, { coins = 300, gems = 2 })
check("recompense mission appliquee", w2.coins == 300 and w2.gems == 2)

print(string.format("economy : %d reussis, %d echecs", passed, failed))
if failed > 0 then
	error("tests economy en echec")
end
