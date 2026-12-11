--!strict
-- Économie : logique pure. Pièces = monnaie de progression (gratuite). Gemmes = cosmétiques et
-- accélérations uniquement, jamais gagnées en course ; seulement via récompenses de mission ou achat.

local Economy = {}

local CONFIG = {
	MaxCoins = 1000000000000, -- aligne sur Profile.MAX_COINS (1e12)
	MaxGems = 100000,
	-- gains de course (lot 5, economie V2 section 5) : bonus de distance, captures par rarete, multiplicateur d'ile
	CoinsPerMeter = 0.08, -- bonus de distance (x multiplicateur d'ile) ; remplace 0,2
	-- Capture de base par rarete d'espece (x variante x multiplicateur d'ile ; x RepeatFactor si la variante est connue)
	CaptureReward = { Common = 25, Uncommon = 40, Rare = 60, Epic = 100, Legendary = 200 },
	RepeatFactor = 0.25, -- aligne sur GameConfig.RepeatRewardFactor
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
	-- 5 000 m d'un joueur intermediaire, caisses et missions comprises). Il borne distance + captures listees (runReward)
	-- et les pieces ramassees (cumul par course cote serveur) ; il ne sert qu'a stopper un abus.
	MaxCoinsPerRunBase = 2000,
	-- Plafond des pieces BONUS d'habitat par course (PerkRuntime.newLedger) : inchange, independant de l'ile.
	MaxCoinsPerRun = 500,
	MaxDistancePerRun = 5000, -- metres pris en compte au maximum
	MaxCapturesPerRun = 10,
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

-- Piece posee sur la piste : la fraction cumulee de pieces vaut coinMult (capacite de la monture) x multiplicateur d'ile.
function Economy.pickupValue(coinMult: number, zone: any): number
	return coinMult * Economy.zoneMult(zone)
end

-- Capture : base de la rarete d'espece x variante x multiplicateur d'ile ; reduite si la variante est deja connue. Entier >= 0.
function Economy.captureReward(speciesRarity: string, variantMult: number?, known: boolean, zone: any): number
	local base = CONFIG.CaptureReward[speciesRarity] or 0
	local v = variantMult
	if type(v) ~= "number" or v ~= v or v < 0 then
		v = 1
	end
	local value = base * v * Economy.zoneMult(zone)
	if known then
		value *= CONFIG.RepeatFactor
	end
	return math.floor(value)
end

-- Gains de course, calculés côté serveur. captures = { "Common", "Rare", ... } (raretés d'espèce, valeur de base : les
-- variantes et la capture reelle sont payees a la capture). zone : id de zone (toute la course), OU liste de tronçons
-- { { Zone = id, Meters = m }, ... } dans l'ordre parcouru, OU nil (Savane). Le plafond de distance s'applique au total.
-- Valeurs invalides ignorées (jamais négatives). Aucune gemme.
-- Retour : coins (plafonné), gems, distanceCoins, captureCoins, cap, mult (zone finale).
function Economy.runReward(distance: number, captures: { string }, zone: any?): any
	local d = 0
	if type(distance) == "number" and distance == distance and distance > 0 then
		d = math.min(distance, CONFIG.MaxDistancePerRun)
	end
	local legs: { { Zone: any, Meters: number } } = {}
	local lastZone: any = "Savanna"
	if type(zone) == "table" then
		local left = d
		for _, leg in zone do
			local m = type(leg) == "table" and leg.Meters
			if type(m) == "number" and m == m and m > 0 and left > 0 then
				local part = math.min(m, left)
				left -= part
				table.insert(legs, { Zone = leg.Zone, Meters = part })
			end
			if type(leg) == "table" and leg.Zone ~= nil then
				lastZone = leg.Zone
			end
		end
	else
		lastZone = zone or "Savanna"
		legs = { { Zone = lastZone, Meters = d } }
	end
	local capZone = lastZone
	local distanceCoins = 0
	for _, leg in legs do
		distanceCoins += leg.Meters * CONFIG.CoinsPerMeter * Economy.zoneMult(leg.Zone)
		if Economy.zoneMult(leg.Zone) > Economy.zoneMult(capZone) then
			capZone = leg.Zone
		end
	end
	distanceCoins = math.floor(distanceCoins)
	local captureCoins = 0
	if type(captures) == "table" then
		local n = 0
		for _, rarity in captures do
			if n >= CONFIG.MaxCapturesPerRun then
				break
			end
			captureCoins += math.floor((CONFIG.CaptureReward[rarity] or 0) * Economy.zoneMult(lastZone))
			n += 1
		end
	end
	local cap = Economy.maxCoinsPerRun(capZone)
	return {
		coins = math.min(distanceCoins + captureCoins, cap),
		gems = 0,
		distanceCoins = distanceCoins,
		captureCoins = captureCoins,
		cap = cap,
		mult = Economy.zoneMult(lastZone),
	}
end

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
