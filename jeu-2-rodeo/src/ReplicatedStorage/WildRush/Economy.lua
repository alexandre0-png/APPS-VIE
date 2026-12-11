--!strict
-- Économie : logique pure. UNE SEULE monnaie : les pièces (lot 8, D5). Les gemmes sont supprimées : tout ancien solde et
-- toute récompense en gemmes sont convertis à 1 gemme = 100 pièces (GEM_TO_COINS). L'XP n'est plus une monnaie : ce sont
-- des « points de saison » non dépensables (SeasonPass.points), aucun achat n'en consomme.

local Economy = {}

local CONFIG = {
	MaxCoins = 1000000000000, -- aligne sur Profile.MAX_COINS (1e12)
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
}
Economy.CONFIG = CONFIG

export type Wallet = { coins: number }

-- Conversion unique des gemmes (D5) : 1 gemme = 100 pièces.
Economy.GEM_TO_COINS = 100

function Economy.newWallet(): Wallet
	return { coins = 0 }
end

-- Pièces équivalentes à un nombre de gemmes (entier >= 0 ; toute valeur invalide donne 0).
function Economy.gemsToCoins(gems: any): number
	if type(gems) ~= "number" or gems ~= gems or gems <= 0 or gems == math.huge then
		return 0
	end
	return math.floor(gems) * Economy.GEM_TO_COINS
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

-- Applique une récompense de mission { coins, gems } : les gemmes d'une ancienne définition sont converties en pièces.
function Economy.applyMissionReward(wallet: Wallet, reward: { coins: number?, gems: number? })
	local total = math.max(0, math.floor(reward.coins or 0)) + Economy.gemsToCoins(reward.gems)
	if total > 0 then
		Economy.addCoins(wallet, total)
	end
end

return Economy
