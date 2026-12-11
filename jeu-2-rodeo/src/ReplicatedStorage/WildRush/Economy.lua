--!strict
-- Économie : logique pure. Pièces = monnaie de progression (gratuite). Gemmes = cosmétiques et
-- accélérations uniquement, jamais gagnées en course ; seulement via récompenses de mission ou achat.

local Economy = {}

local CONFIG = {
	MaxCoins = 1000000000000, -- aligne sur Profile.MAX_COINS (1e12)
	MaxGems = 100000,
	-- Gains de course (decision D11, lot 5B) : l'argent de course vient UNIQUEMENT des CAISSES D'ARGENT posees sur la piste.
	-- Ni paiement au metre, ni paiement des captures (0 piece ; elles gardent XP, collection et progression), ni pieces au sol.
	-- Valeur d'une caisse = CrateBase x multiplicateur d'ile x facteur de distance (croissant avec les metres de la course
	-- en cours, borne). Calibrage (tools/economy_sim.py, tests/courses.luau) : CratesPerKm caisses posees par 1 000 m,
	-- CrateCollectRate part ramassee en moyenne -> le revenu moyen par course reste celui du document (section 5.2).
	CrateBase = 30, -- pieces d'une caisse en Savane au depart de la course (facteur de distance 1)
	CratesPerKm = 6, -- densite nominale (la generation, GameConfig.CrateChance, vise cette valeur : verifie par les tests)
	CrateCollectRate = 0.6, -- hypothese du calibrage : part des caisses posees que le joueur traverse
	CrateMultShare = 0.1, -- part du revenu sur laquelle l'avantage d'habitat « Collecteur » (CrateMult) agit (ancienne part ramassee)
	CrateDistanceMax = 2.5, -- facteur de distance maximal (borne haute)
	CrateDistanceRamp = 1500, -- metres de course pour atteindre ce maximum (croissance lineaire de 1 a CrateDistanceMax)
	-- Multiplicateur de gains par zone de course. Les ids courants (Savanna, Jungle, Desert, PurpleCanyon, Snow) suivent
	-- la conversion par rang du document (Desert -> Glacier, PurpleCanyon -> Polar, Snow -> Antique) ; les ids cibles
	-- (Glacier, Polar, Olympus, GreatWall) sont deja la pour l'etape « iles ». Zone inconnue = 1.
	IslandMult = {
		Savanna = 1,
		Jungle = 1.4,
		Desert = 1.9,
		Glacier = 1.9,
		PurpleCanyon = 2.5,
		Polar = 2.5,
		Snow = 3.2,
		Olympus = 3.2,
		GreatWall = 3.2,
	},
	-- Garde-fou serveur par course : MaxCoinsPerRunBase x multiplicateur d'ile (environ 1,8 fois le gain d'une course de
	-- 5 000 m d'un joueur intermediaire). Il borne le total des caisses encaissees pendant la course ; il ne sert qu'a
	-- stopper un abus.
	MaxCoinsPerRunBase = 2000,
	-- Plafond des pieces BONUS d'habitat par course (PerkRuntime.newLedger) : inchange, independant de l'ile.
	MaxCoinsPerRun = 500,
	-- prix : currency = "coins" | "gems"
	Prices = {
		habitat_1 = { currency = "coins", price = 500 },
		habitat_2 = { currency = "coins", price = 2000 },
		habitat_3 = { currency = "coins", price = 8000 }, -- élément de fin de progression
		animal_zebra = { currency = "coins", price = 300 },
		animal_elephant = { currency = "coins", price = 1500 },
		skin_saddle_red = { currency = "gems", price = 20 }, -- cosmétique
		boost_revive = { currency = "gems", price = 10 }, -- accélération
	},
	GemSources = { mission = true, purchase = true },
}
Economy.CONFIG = CONFIG

export type Wallet = { coins: number, gems: number }

function Economy.newWallet(): Wallet
	return { coins = 0, gems = 0 }
end

local function validAmount(n: any): boolean
	return type(n) == "number" and n == n and n > 0 and n < math.huge and n == math.floor(n)
end

-- Gain de pièces : montant entier positif uniquement.
function Economy.addCoins(wallet: Wallet, amount: number): (boolean, string?)
	if not validAmount(amount) then
		return false, "montant_invalide"
	end
	wallet.coins = math.min(CONFIG.MaxCoins, wallet.coins + amount)
	return true, nil
end

function Economy.addGems(wallet: Wallet, amount: number, source: string): (boolean, string?)
	if not validAmount(amount) then
		return false, "montant_invalide"
	end
	if not CONFIG.GemSources[source] then
		return false, "source_refusee" -- pas de gemmes en course
	end
	wallet.gems = math.min(CONFIG.MaxGems, wallet.gems + amount)
	return true, nil
end

-- Multiplicateur de gains d'une zone/ile (1 si inconnue).
function Economy.zoneMult(zone: any): number
	return CONFIG.IslandMult[zone] or 1
end

-- Garde-fou de gains d'une course dans cette zone/ile (entier).
function Economy.maxCoinsPerRun(zone: any): number
	return math.floor(CONFIG.MaxCoinsPerRunBase * Economy.zoneMult(zone))
end

-- Facteur de distance d'une caisse : 1 au depart, croit lineairement jusqu'a CrateDistanceMax a CrateDistanceRamp metres de
-- course, puis reste borne. Distance invalide (nil, NaN, negative) = 0 m.
function Economy.crateFactor(distance: any): number
	local d = 0
	if type(distance) == "number" and distance == distance and distance > 0 then
		d = math.min(distance, CONFIG.CrateDistanceRamp)
	end
	return 1 + (CONFIG.CrateDistanceMax - 1) * d / CONFIG.CrateDistanceRamp
end

-- Valeur en pieces (entier >= 0) d'une caisse ramassee a `distance` metres de course dans la zone `zone`.
-- mult (optionnel) : multiplicateur de la monture (Capacity.coinMultiplier), borne a [0, 10].
function Economy.crateValue(distance: any, zone: any, mult: number?): number
	local m = 1
	if type(mult) == "number" and mult == mult then
		m = math.clamp(mult, 0, 10)
	end
	return math.floor(CONFIG.CrateBase * Economy.zoneMult(zone) * Economy.crateFactor(distance) * m + 1e-6)
end

-- Encaissement d'une caisse sous le garde-fou de la course : `already` = pieces de caisses deja encaissees pendant cette
-- course. Retourne (pieces creditees, garde-fou atteint). Jamais negatif.
function Economy.crateGain(value: number, already: number, zone: any): (number, boolean)
	local room = math.max(0, Economy.maxCoinsPerRun(zone) - math.max(0, already))
	local gain = math.max(0, math.floor(value))
	if gain > room then
		return room, true
	end
	return gain, false
end

-- Les captures ne rapportent aucune piece (D11) : XP, collection et progression seulement.
Economy.CAPTURE_COINS = 0

function Economy.canAfford(wallet: Wallet, itemId: string): boolean
	local item = CONFIG.Prices[itemId]
	return item ~= nil and wallet[item.currency] >= item.price
end

-- Dépense validée : article connu, fonds suffisants, rien n'est débité en cas d'échec.
function Economy.spend(wallet: Wallet, itemId: string): (boolean, string?)
	local item = CONFIG.Prices[itemId]
	if type(itemId) ~= "string" or not item then
		return false, "article_inconnu"
	end
	if wallet[item.currency] < item.price then
		return false, "fonds_insuffisants"
	end
	wallet[item.currency] -= item.price
	return true, nil
end

-- Applique une récompense de mission { coins, gems }.
function Economy.applyMissionReward(wallet: Wallet, reward: { coins: number?, gems: number? })
	if (reward.coins or 0) > 0 then
		Economy.addCoins(wallet, reward.coins :: number)
	end
	if (reward.gems or 0) > 0 then
		Economy.addGems(wallet, reward.gems :: number, "mission")
	end
end

return Economy
