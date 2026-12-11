-- Tests Lune du lot 5 « Gains de course et variantes » (economie V2, sections 5, 10 et 11).
-- Les gains moyens d'un debutant / intermediaire / avance sont recalcules avec les vrais modules du jeu (Economy,
-- Variants, GameConfig) et compares aux valeurs de tools/economy_sim.py (--section runs, graine 20261211).
local Economy = require("../src/ReplicatedStorage/WildRush/Economy")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local Variants = require("../src/ReplicatedStorage/WildRush/Variants")
local Spawner = require("../src/ReplicatedStorage/WildRush/Spawner")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Catalog = require("../src/ReplicatedStorage/WildRush/Catalog")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local function near(a: number, b: number, tol: number): boolean
	return math.abs(a - b) <= tol * math.abs(b)
end

-- ====================================================================================================================
-- 1. Multiplicateurs d'ile, bonus de distance, plafonds
-- ====================================================================================================================
local ISLANDS = { -- ordre du document : id de zone courant (rang), multiplicateur du document
	{ "Savanna", 1.0 },
	{ "Jungle", 1.4 },
	{ "Desert", 1.9 }, -- Montagne (Glacier) : ancien id par rang
	{ "PurpleCanyon", 2.5 }, -- Neige (Polar)
	{ "Snow", 3.2 }, -- Antique
}
for _, entry in ipairs(ISLANDS) do
	check(entry[1] .. " : multiplicateur " .. entry[2], Economy.zoneMult(entry[1]) == entry[2])
end
check("ids cibles : Glacier = Desert, Polar = PurpleCanyon, Olympus = GreatWall = Snow", Economy.zoneMult("Glacier") == 1.9 and Economy.zoneMult("Polar") == 2.5 and Economy.zoneMult("Olympus") == 3.2 and Economy.zoneMult("GreatWall") == 3.2)
for i = 2, #ISLANDS do
	check(ISLANDS[i][1] .. " > " .. ISLANDS[i - 1][1], Economy.zoneMult(ISLANDS[i][1]) > Economy.zoneMult(ISLANDS[i - 1][1]))
	check(ISLANDS[i][1] .. " : plafond de course plus haut", Economy.maxCoinsPerRun(ISLANDS[i][1]) > Economy.maxCoinsPerRun(ISLANDS[i - 1][1]))
end
-- bonus de distance : 0,08 x mult, distance plafonnee a 5 000 m (tableau 5.2 : 500 m, 1 500 m, 3 000 m, 5 000 m)
for _, entry in ipairs(ISLANDS) do
	for _, d in ipairs({ 500, 1500, 3000, 5000, 9000 }) do
		local expect = math.floor(math.min(d, 5000) * 0.08 * entry[2])
		check(entry[1] .. " " .. d .. " m : bonus de distance", Economy.runReward(d, {}, entry[1]).distanceCoins == expect)
	end
end
-- course traversant plusieurs iles : chaque troncon est paye a son multiplicateur ; plafond de distance sur le total
local legs = Economy.runReward(2000, {}, { { Zone = "Savanna", Meters = 1000 }, { Zone = "Jungle", Meters = 1000 } })
check("troncons : 1000 m Savane + 1000 m Jungle", legs.distanceCoins == math.floor(80 + 80 * 1.4) and legs.mult == 1.4)
local capped = Economy.runReward(6000, {}, { { Zone = "Savanna", Meters = 4000 }, { Zone = "Jungle", Meters = 2000 } })
check("troncons : 5 000 m maximum payes", capped.distanceCoins == math.floor(4000 * 0.08 + 1000 * 0.08 * 1.4))
check("troncons invalides ignores", Economy.runReward(1000, {}, { { Zone = "Jungle", Meters = -5 }, { Zone = "Jungle", Meters = 0 / 0 }, "x" :: any }).distanceCoins == 0)
-- captures par rarete (x variante x ile) ; variante connue = 25 %
local V = GameConfig.Variants
for rarity, base in pairs({ Common = 25, Uncommon = 40, Rare = 60, Epic = 100, Legendary = 200 }) do
	check("capture " .. rarity .. " = " .. base, Economy.captureReward(rarity, 1, false, "Savanna") == base)
	check("capture " .. rarity .. " en Jungle x1,4", Economy.captureReward(rarity, 1, false, "Jungle") == math.floor(base * 1.4))
	check("capture " .. rarity .. " deja connue = 25 %", Economy.captureReward(rarity, 1, true, "Savanna") == math.floor(base * 0.25))
end
check("capture : Mythique de Legendaire en Antique", Economy.captureReward("Legendary", V.RewardMult.Legendary, false, "Snow") == math.floor(200 * 10 * 3.2))
check("capture : rarete inconnue = 0, variante invalide = x1", Economy.captureReward("Divin", 1, false, "Savanna") == 0 and Economy.captureReward("Common", 0 / 0, false, "Savanna") == 25)
-- le repli ne depasse jamais la capture neuve ; pieces ramassees
check("piece ramassee = capacite x ile", Economy.pickupValue(1, "Jungle") == 1.4 and Economy.pickupValue(1.5, "Savanna") == 1.5)

-- ====================================================================================================================
-- 2. Gains moyens realistes par profil (debutant / intermediaire / avance) : comparaison avec le document
-- ====================================================================================================================
-- Especes de chaque ile et rarete (section 10.2 du document : aucune espece ajoutee, donnees de test).
local SPECIES = {
	Savanna = { 2, 3, 3, 3, 3, 3, 3, 3, 3, 3 }, -- remplace plus bas par les raretes reelles
}
local R = { C = "Common", U = "Uncommon", R = "Rare", E = "Epic", L = "Legendary" }
local DOC_SPECIES = {
	Savanna = { "C", "C", "U", "U", "U", "R", "R", "R", "E", "E" },
	Jungle = { "C", "C", "C", "C", "C", "U", "R", "R", "R", "R" },
	Desert = { "C", "C", "C", "U", "U", "U", "R", "R", "E" }, -- Montagne
	PurpleCanyon = { "C", "C", "C", "C", "U", "U", "U", "R", "R", "E" }, -- Neige
	Snow = { "C", "C", "C", "C", "U", "U", "U", "R", "E", "E", "L", "L" }, -- Antique
}
SPECIES = DOC_SPECIES
local weights = Spawner.CONFIG.RarityWeights
local order = Spawner.CONFIG.RarityOrder
-- probabilite de rencontre d'une espece : poids de rarete reparti sur les raretes presentes, puis entre especes de la rarete
local function encounterOdds(island: string): { number }
	local present, total = {}, 0
	for _, code in ipairs(SPECIES[island]) do
		present[R[code]] = (present[R[code]] or 0) + 1
	end
	for _, rar in ipairs(order) do
		if present[rar] then
			total += weights[rar]
		end
	end
	local out = {}
	for i, code in ipairs(SPECIES[island]) do
		out[i] = weights[R[code]] / total / present[R[code]]
	end
	return out
end

-- Raretes et probabilites de rencontre (section 10.1 et 10.3)
check("poids de rencontre 60 / 25 / 10 / 4 / 1", weights.Common == 60 and weights.Uncommon == 25 and weights.Rare == 10 and weights.Epic == 4 and weights.Legendary == 1)
local sav = encounterOdds("Savanna")
check("Savane : Buffle et Zebre 30 % chacun", near(sav[1], 0.303, 0.01) and near(sav[2], 0.303, 0.01))
check("Savane : Lion et Guepard 2 %", near(sav[9], 0.0202, 0.02) and near(sav[10], 0.0202, 0.02))
check("Jungle : l'Hippopotame, seul Peu commun, sort a 26 %", near(encounterOdds("Jungle")[6], 0.263, 0.01))
check("Montagne : l'Aigle 4 %", near(encounterOdds("Desert")[9], 0.04, 0.03))
check("Antique : Hydre et Dragon chinois 0,5 %", near(encounterOdds("Snow")[11], 0.0049, 0.05) and near(encounterOdds("Snow")[12], 0.0049, 0.05))
for island, list in pairs(SPECIES) do
	local total = 0
	for _, p in ipairs(encounterOdds(island)) do
		total += p
	end
	check(island .. " : probabilites de rencontre = 100 %", near(total, 1, 1e-9))
end
-- les especes reelles du jeu respectent les poids (Spawner.plan sur la Savane et la Jungle, 4 000 segments)
local counts, totalSeen = { Common = 0, Uncommon = 0, Rare = 0, Epic = 0, Legendary = 0 }, 0
do
	local plan = Spawner.plan("Savanna", 20261211, 4000, AnimalConfig.Animals)
	for _, a in ipairs(plan or {}) do
		counts[a.Rarity] += 1
		totalSeen += 1
	end
end
check("Spawner reel (Savane) : communs ~ 60 % (+-8 pts)", totalSeen > 1000 and math.abs(counts.Common / totalSeen - 0.60) < 0.08)
check("Spawner reel (Savane) : epiques rares (< 8 %)", counts.Epic / math.max(1, totalSeen) < 0.08 and counts.Legendary == 0)
-- lot 3 « iles » : les 31 especes ORIGINELLES des iles 3 a 5 (Glacier 9, Polar 10, Antique 12, section 10.2) entrent au
-- catalogue (31 -> 62) ; aucune espece hors du Dex n'est creee. Raretes reelles = tableau 10.2 (verifie ci-dessous).
local nCatalog = 0
for _ in pairs(AnimalConfig.Animals) do
	nCatalog += 1
end
check("especes de course : 31 + 31 originelles des iles 3 a 5 (AnimalConfig = 62)", nCatalog == 62 and #Variants.Species == 62)
do
	local code = { Common = "C", Uncommon = "U", Rare = "R", Epic = "E", Legendary = "L" }
	local function raritiesOf(zones: { string }): string
		local out = {}
		for _, z in ipairs(zones) do
			for _, s in ipairs(Catalog.byIsland(z)) do
				table.insert(out, code[s.Rarity])
			end
		end
		table.sort(out, function(x, y)
			return string.find("CURELX", x, 1, true) < string.find("CURELX", y, 1, true)
		end)
		return table.concat(out, "")
	end
	check("raretes reelles Montagne (Glacier) = tableau 10.2", raritiesOf({ "Glacier" }) == table.concat(DOC_SPECIES.Desert, ""))
	check("raretes reelles Neige (Polar) = tableau 10.2", raritiesOf({ "Polar" }) == table.concat(DOC_SPECIES.PurpleCanyon, ""))
	check("raretes reelles Antique (Olympe + Grande Muraille) = tableau 10.2", raritiesOf({ "Olympus", "GreatWall" }) == table.concat(DOC_SPECIES.Snow, ""))
end
check("Catalog : libelle « Peu commun »", Catalog.Rarities.Uncommon.DisplayName == "Peu commun")

-- Variantes : 9 par espece, 5 paliers 1 / 2 / 3 / 2 / 1, probabilites et recompenses (section 11)
local tiers = { Common = 0, Uncommon = 0, Rare = 0, Epic = 0, Legendary = 0 }
for _, v in ipairs(Variants.List.Buffalo) do
	tiers[v.Rarity] += 1
end
check("9 variantes : 1 / 2 / 3 / 2 / 1", #Variants.List.Buffalo == 9 and tiers.Common == 1 and tiers.Uncommon == 2 and tiers.Rare == 3 and tiers.Epic == 2 and tiers.Legendary == 1)
local function tierOdds(progress: number, owned): { [string]: number }
	local out = { Common = 0, Uncommon = 0, Rare = 0, Epic = 0, Legendary = 0 }
	for id, p in pairs(Variants.odds("Buffalo", progress, owned, GameConfig)) do
		out[Variants.get(id).Rarity] += p
	end
	return out
end
local o0, o3, o6 = tierOdds(0), tierOdds(0.5), tierOdds(1)
-- tableau 11 : debut 42,4 / 33,9 / 19,1 / 4,2 / 0,4 ; 3 000 m : 25,4->34,8 ... Mythique 0,7 ; >= 6 000 m : 0,9
check("variantes debut de course : Normale 42,4 %", near(o0.Common, 0.424, 0.01))
check("variantes debut de course : Insolite 33,9 %, Rare 19,1 %", near(o0.Uncommon, 0.339, 0.01) and near(o0.Rare, 0.191, 0.01))
check("variantes debut de course : Precieuse 4,2 %, Mythique 0,4 %", near(o0.Epic, 0.042, 0.02) and near(o0.Legendary, 0.0042, 0.05))
check("variantes a 3 000 m : Normale 34,8 %, Mythique 0,7 %", near(o3.Common, 0.348, 0.02) and near(o3.Legendary, 0.007, 0.08))
check("variantes a 6 000 m : Normale 29,6 %, Mythique 0,9 %", near(o6.Common, 0.296, 0.02) and near(o6.Legendary, 0.009, 0.08))
check("la Mythique reste rare : < 1 % meme en fin de course", o6.Legendary < 0.01)
check("la Mythique n'est jamais 9 fois plus probable qu'au depart", o6.Legendary < o0.Legendary * 3)
check("multiplicateurs de capture 1 / 1,5 / 2 / 4 / 10", V.RewardMult.Common == 1 and V.RewardMult.Uncommon == 1.5 and V.RewardMult.Rare == 2 and V.RewardMult.Epic == 4 and V.RewardMult.Legendary == 10)
check("bonus d'habitat 0 / 3 / 6 / 10 / 20 % (plafond 50 %)", V.ZooBonus.Uncommon == 0.03 and V.ZooBonus.Rare == 0.06 and V.ZooBonus.Epic == 0.10 and V.ZooBonus.Legendary == 0.20 and V.ZooBonusCap == 0.5)
-- cumul : les multiplicateurs de variante ne s'additionnent pas a ceux d'ile, ils se multiplient une seule fois
check("cumul variante x ile : un seul passage de chaque", Economy.captureReward("Rare", V.RewardMult.Epic, false, "Jungle") == math.floor(60 * 4 * 1.4))
check("noms des paliers de variante", V.RarityNames.Common == "Normale" and V.RarityNames.Uncommon == "Insolite" and V.RarityNames.Epic == "Précieuse" and V.RarityNames.Legendary == "Mythique")
-- une variante ne multiplie pas les especes : Dex et Variants gardent 31 especes de course
check("variante possedee non sur-proposee", V.OwnedBoost == 1)

-- Modele d'une course (identique a tools/economy_sim.py, _avg_breakdown) calcule avec les modules du jeu.
local PROFILES = {
	Debutant = { dist = 1000, fail = 0.30, pick = 0.45, swap = 450 },
	Intermediaire = { dist = 2000, fail = 0.15, pick = 0.60, swap = 350 },
	Avance = { dist = 3400, fail = 0.08, pick = 0.75, swap = 280 },
}
local DIFFICULTY = { Savanna = 1.0, Jungle = 0.92, Desert = 0.85, PurpleCanyon = 0.80, Snow = 0.75 }
local TRACK_COINS_PER_KM = 35 -- pieces posees par 1 000 m (CoinChance 0,4, groupes de 3 a 5)
local REPEAT_SHARE = 0.85 -- part des captures dont la variante est deja connue (hypothese du document)

-- quantiles de la loi d'Erlang(3, mu/3) (somme de 3 exponentielles) : distance d'une course reussie
local function erlangQuantile(u: number, mu: number): number
	local theta = mu / 3
	local lo, hi = 0, 60 * theta
	for _ = 1, 60 do
		local mid = (lo + hi) / 2
		local x = mid / theta
		local cdf = 1 - math.exp(-x) * (1 + x + x * x / 2)
		if cdf < u then
			lo = mid
		else
			hi = mid
		end
	end
	return (lo + hi) / 2
end

local function averageRun(profile, island: string)
	local odds = encounterOdds(island)
	local acc = { distance = 0, pickups = 0, captures = 0, meters = 0 }
	local N = 400
	local success = 1 - profile.fail
	local mu = profile.dist * DIFFICULTY[island]
	local function addRun(d: number, weight: number)
		-- bonus de distance : Economy.runReward (vrai code)
		acc.distance += Economy.runReward(d, {}, island).distanceCoins * weight
		-- pieces ramassees : fraction cumulee de pieces, valeur x ile
		acc.pickups += TRACK_COINS_PER_KM * d / 1000 * profile.pick * Economy.pickupValue(1, island) * weight
		-- captures : 1 + d / swap ; valeur moyenne selon rencontres et variantes (probabilites reelles)
		local ncap = 1 + d / profile.swap
		local tier = tierOdds(math.min(1, d / GameConfig.Variants.RampDistance))
		local perCapture = 0
		for i, code in ipairs(SPECIES[island]) do
			for rar, p in pairs(tier) do
				local known = Economy.captureReward(R[code], V.RewardMult[rar], true, island)
				local fresh = Economy.captureReward(R[code], V.RewardMult[rar], false, island)
				perCapture += odds[i] * p * (REPEAT_SHARE * known + (1 - REPEAT_SHARE) * fresh)
			end
		end
		acc.captures += ncap * perCapture * weight
		acc.meters += d * weight
	end
	for k = 1, N do
		addRun(erlangQuantile((k - 0.5) / N, mu), success / N)
		addRun(100 + 300 * (k - 0.5) / N, profile.fail / N) -- course ratee : 100 a 400 m
	end
	return acc
end

-- valeurs du document (tools/economy_sim.py, expected_run) : bonus de distance / ramassees / captures
local DOC = {
	{ "Savanna", "Debutant", 62.4, 12.3, 55.2 },
	{ "Savanna", "Intermediaire", 138.6, 36.7, 125.2 },
	{ "Savanna", "Avance", 231.7, 82.8, 264.8 },
	{ "Jungle", "Debutant", 81.1, 16.0, 67.9 },
	{ "Jungle", "Intermediaire", 179.5, 47.3, 150.6 },
	{ "Jungle", "Avance", 305.5, 107.0, 316.6 },
	{ "Desert", "Debutant", 102.6, 20.2, 95.5 },
	{ "Desert", "Intermediaire", 226.0, 59.5, 207.0 },
	{ "Desert", "Avance", 390.2, 134.4, 432.0 },
	{ "PurpleCanyon", "Debutant", 127.9, 25.2, 121.5 },
	{ "PurpleCanyon", "Intermediaire", 280.5, 73.7, 259.0 },
	{ "PurpleCanyon", "Avance", 488.8, 166.7, 536.8 },
	{ "Snow", "Debutant", 154.7, 30.5, 157.2 },
	{ "Snow", "Intermediaire", 337.4, 88.7, 329.0 },
	{ "Snow", "Avance", 592.6, 200.2, 676.7 },
}
local TOL_PART, TOL_TOTAL = 0.10, 0.07 -- tolerance : 10 % par composante, 7 % sur la somme
local results = {}
for _, row in ipairs(DOC) do
	local island, name = row[1], row[2]
	local got = averageRun(PROFILES[name], island)
	local label = island .. " / " .. name
	check(label .. " : bonus de distance ~ " .. row[3] .. " (+-10 %)", near(got.distance, row[3], TOL_PART))
	check(label .. " : pieces ramassees ~ " .. row[4] .. " (+-10 %)", near(got.pickups, row[4], TOL_PART))
	check(label .. " : captures ~ " .. row[5] .. " (+-10 %)", near(got.captures, row[5], TOL_PART))
	local docTotal = row[3] + row[4] + row[5]
	check(label .. " : total course ~ " .. math.floor(docTotal + 0.5) .. " (+-7 %)", near(got.distance + got.pickups + got.captures, docTotal, TOL_TOTAL))
	results[label] = got.distance + got.pickups + got.captures
end
-- gains moyens : plus on est fort, plus on gagne ; plus on avance d'ile, plus on gagne a profil egal
for _, entry in ipairs(ISLANDS) do
	local island = entry[1]
	check(island .. " : debutant < intermediaire < avance", results[island .. " / Debutant"] < results[island .. " / Intermediaire"] and results[island .. " / Intermediaire"] < results[island .. " / Avance"])
end
for i = 2, #ISLANDS do
	check(ISLANDS[i][1] .. " rapporte plus que " .. ISLANDS[i - 1][1] .. " (debutant)", results[ISLANDS[i][1] .. " / Debutant"] > results[ISLANDS[i - 1][1] .. " / Debutant"])
end
check("Jungle > Savane (avance)", results["Jungle / Avance"] > results["Savanna / Avance"])

-- Plafonds respectes : le gain moyen reste tres inferieur au garde-fou, et le garde-fou borne bien l'abus
for _, entry in ipairs(ISLANDS) do
	local island = entry[1]
	local worst = Economy.runReward(1e9, { "Legendary", "Legendary", "Legendary", "Legendary", "Legendary", "Legendary", "Legendary", "Legendary", "Legendary", "Legendary", "Legendary" }, island)
	check(island .. " : abus borne au plafond de course", worst.coins == Economy.maxCoinsPerRun(island) and worst.coins <= Economy.CONFIG.MaxCoinsPerRunBase * entry[2])
	check(island .. " : un avance moyen gagne < 60 % du plafond", results[island .. " / Avance"] < 0.6 * Economy.maxCoinsPerRun(island))
	-- course de 5 000 m d'un intermediaire (tableau 5.2) : sous le plafond
	local long = Economy.runReward(5000, {}, island).coins + math.floor(TRACK_COINS_PER_KM * 5 * 0.6 * entry[2])
	check(island .. " : course tres longue sous le plafond", long < Economy.maxCoinsPerRun(island))
end

-- Course a plusieurs iles : meme cumul que le serveur (tronçons) et jamais au-dessus du plafond de l'ile la plus haute
local multi = Economy.runReward(5000, { "Epic", "Epic" }, { { Zone = "Savanna", Meters = 2500 }, { Zone = "Jungle", Meters = 2500 } })
check("course Savane puis Jungle : sous le plafond Jungle", multi.coins <= Economy.maxCoinsPerRun("Jungle") and multi.cap == Economy.maxCoinsPerRun("Jungle"))

print(string.format("courses : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	error("tests courses en echec")
end
