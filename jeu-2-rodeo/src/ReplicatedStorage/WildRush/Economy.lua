--!strict
-- Économie : logique pure. Pièces = monnaie de progression (gratuite). Gemmes = cosmétiques et
-- accélérations uniquement, jamais gagnées en course ; seulement via récompenses de mission ou achat.

local Economy = {}

local CONFIG = {
	MaxCoins = 1000000000000, -- aligne sur Profile.MAX_COINS (1e12)
	MaxGems = 100000,
	-- gains de course
	CoinsPerMeter = 0.2,
	CaptureReward = { Common = 25, Rare = 75 }, -- aligné sur AnimalConfig.Reward
	MaxCoinsPerRun = 500, -- plafond serveur par course
	MaxDistancePerRun = 5000, -- mètres pris en compte au maximum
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

-- Gains de course, calculés côté serveur. captures = { "Common", "Rare", ... } (raretés).
-- Valeurs invalides ignorées (jamais négatives). Aucune gemme.
function Economy.runReward(distance: number, captures: { string }): { coins: number, gems: number }
	local d = 0
	if type(distance) == "number" and distance == distance and distance > 0 then
		d = math.min(distance, CONFIG.MaxDistancePerRun)
	end
	local coins = math.floor(d * CONFIG.CoinsPerMeter)
	if type(captures) == "table" then
		local n = 0
		for _, rarity in captures do
			if n >= CONFIG.MaxCapturesPerRun then
				break
			end
			coins += CONFIG.CaptureReward[rarity] or 0
			n += 1
		end
	end
	return { coins = math.min(coins, CONFIG.MaxCoinsPerRun), gems = 0 }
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
