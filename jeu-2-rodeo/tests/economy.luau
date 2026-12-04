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

-- gains de course
local r = Economy.runReward(1000, { "Common", "Rare" })
check("gain de course = distance + captures", r.coins == 200 + 25 + 75 and r.gems == 0)
check("distance negative ignoree", Economy.runReward(-100, {}).coins == 0)
check("NaN ignore", Economy.runReward(0 / 0, {}).coins == 0)
check("rarete inconnue ignoree", Economy.runReward(0, { "Mythic" }).coins == 0)
local huge = Economy.runReward(
	1e12,
	{ "Rare", "Rare", "Rare", "Rare", "Rare", "Rare", "Rare", "Rare", "Rare", "Rare", "Rare", "Rare" }
)
check("plafond par course", huge.coins == Economy.CONFIG.MaxCoinsPerRun and huge.gems == 0)

-- cohérence prix / progression : une course ne suffit pas pour la fin de progression
local maxRun = Economy.CONFIG.MaxCoinsPerRun
local endgame = 0
for _, item in Economy.CONFIG.Prices do
	if item.currency == "coins" and item.price > endgame then
		endgame = item.price
	end
end
check("une course n'achete pas la fin de progression", maxRun < endgame)
check("au moins 10 courses pour la fin", endgame / maxRun >= 10)
check("premier achat accessible en peu de courses", Economy.CONFIG.Prices.habitat_1.price <= maxRun * 2)

-- récompense de mission
local w2 = Economy.newWallet()
Economy.applyMissionReward(w2, { coins = 300, gems = 2 })
check("recompense mission appliquee", w2.coins == 300 and w2.gems == 2)

print(string.format("economy : %d reussis, %d echecs", passed, failed))
if failed > 0 then
	error("tests economy en echec")
end
