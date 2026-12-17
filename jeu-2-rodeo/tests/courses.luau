-- Tests Lune du lot 5 « Gains de course et variantes » (economie V2, sections 5, 10 et 11) et du lot 5B « Caisses d'argent »
-- (decision D11 : l'argent de course vient uniquement des caisses). Les gains moyens d'un debutant / intermediaire / avance
-- sont recalcules avec les vrais modules du jeu (Economy, Segments, GameConfig) et compares aux valeurs de
-- tools/economy_sim.py (--section runs, graine 20261211) : le total des caisses redistribue le revenu moyen d'avant D11.
local Economy = require("../src/ReplicatedStorage/WildRush/Economy")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local Variants = require("../src/ReplicatedStorage/WildRush/Variants")
local Spawner = require("../src/ReplicatedStorage/WildRush/Spawner")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Catalog = require("../src/ReplicatedStorage/WildRush/Catalog")
local Segments = require("../src/ReplicatedStorage/WildRush/Segments")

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
check(
	"ids cibles : Glacier = Desert, Polar = PurpleCanyon, Olympus = GreatWall = Snow",
	Economy.zoneMult("Glacier") == 1.9
		and Economy.zoneMult("Polar") == 2.5
		and Economy.zoneMult("Olympus") == 3.2
		and Economy.zoneMult("GreatWall") == 3.2
)
for i = 2, #ISLANDS do
	check(
		ISLANDS[i][1] .. " > " .. ISLANDS[i - 1][1],
		Economy.zoneMult(ISLANDS[i][1]) > Economy.zoneMult(ISLANDS[i - 1][1])
	)
	check(
		ISLANDS[i][1] .. " : plafond de course plus haut",
		Economy.maxCoinsPerRun(ISLANDS[i][1]) > Economy.maxCoinsPerRun(ISLANDS[i - 1][1])
	)
end
-- D11 : valeur d'une caisse = base x ile x facteur de distance (tableau du document, section 5)
local CFG = Economy.CONFIG
check(
	"base 30, facteur 1 -> 2,5 sur 1 500 m, 6 caisses par 1 000 m",
	CFG.CrateBase == 30 and CFG.CrateDistanceMax == 2.5 and CFG.CrateDistanceRamp == 1500 and CFG.CratesPerKm == 6
)
for _, entry in ipairs(ISLANDS) do
	check(
		entry[1] .. " : caisse de depart = 30 x " .. entry[2],
		Economy.crateValue(0, entry[1]) == math.floor(30 * entry[2] + 1e-6)
	)
	check(
		entry[1] .. " : caisse a 1 500 m = 75 x " .. entry[2],
		Economy.crateValue(1500, entry[1]) == math.floor(75 * entry[2] + 1e-6)
	)
	check(
		entry[1] .. " : caisse bornee au-dela de 1 500 m",
		Economy.crateValue(9000, entry[1]) == Economy.crateValue(1500, entry[1])
	)
	local previous = -1
	local grows = true
	for d = 0, 1600, 100 do
		local v = Economy.crateValue(d, entry[1])
		grows = grows and v >= previous
		previous = v
	end
	check(entry[1] .. " : la valeur ne decroit jamais avec la distance", grows)
	check(
		entry[1] .. " : la valeur croit avec la distance (0 m < 750 m < 1 500 m)",
		Economy.crateValue(0, entry[1]) < Economy.crateValue(750, entry[1])
			and Economy.crateValue(750, entry[1]) < Economy.crateValue(1500, entry[1])
	)
end
for _, d in ipairs({ 0, 400, 1000, 1500, 4000 }) do
	for i = 2, #ISLANDS do
		check(
			"a " .. d .. " m : " .. ISLANDS[i][1] .. " > " .. ISLANDS[i - 1][1],
			Economy.crateValue(d, ISLANDS[i][1]) > Economy.crateValue(d, ISLANDS[i - 1][1])
		)
	end
end
-- captures : 0 piece (elles gardent XP, collection et progression)
check("captures : 0 piece (Economy.CAPTURE_COINS)", Economy.CAPTURE_COINS == 0 and Economy.captureReward == nil)
local V = GameConfig.Variants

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
check(
	"poids de rencontre 60 / 25 / 10 / 4 / 1",
	weights.Common == 60
		and weights.Uncommon == 25
		and weights.Rare == 10
		and weights.Epic == 4
		and weights.Legendary == 1
)
local sav = encounterOdds("Savanna")
check("Savane : Buffle et Zebre 30 % chacun", near(sav[1], 0.303, 0.01) and near(sav[2], 0.303, 0.01))
check("Savane : Lion et Guepard 2 %", near(sav[9], 0.0202, 0.02) and near(sav[10], 0.0202, 0.02))
check("Jungle : l'Hippopotame, seul Peu commun, sort a 26 %", near(encounterOdds("Jungle")[6], 0.263, 0.01))
check("Montagne : l'Aigle 4 %", near(encounterOdds("Desert")[9], 0.04, 0.03))
check(
	"Antique : Hydre et Dragon chinois 0,5 %",
	near(encounterOdds("Snow")[11], 0.0049, 0.05) and near(encounterOdds("Snow")[12], 0.0049, 0.05)
)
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
check(
	"Spawner reel (Savane) : communs ~ 60 % (+-8 pts)",
	totalSeen > 1000 and math.abs(counts.Common / totalSeen - 0.60) < 0.08
)
check(
	"Spawner reel (Savane) : epiques rares (< 8 %)",
	counts.Epic / math.max(1, totalSeen) < 0.08 and counts.Legendary == 0
)
-- lot 3 « iles » : les 31 especes ORIGINELLES des iles 3 a 5 (Glacier 9, Polar 10, Antique 12, section 10.2) entrent au
-- catalogue (31 -> 62) ; aucune espece hors du Dex n'est creee. Raretes reelles = tableau 10.2 (verifie ci-dessous).
local nCatalog = 0
for _ in pairs(AnimalConfig.Animals) do
	nCatalog += 1
end
-- atelier felins : + 3 especes deja modelisees (Flamant Savane, Bison Glacier, Chameau Grande Muraille) = 65
check(
	"especes de course : 31 + 31 originelles des iles 3 a 5 + 3 (AnimalConfig = 65)",
	nCatalog == 65 and #Variants.Species == 65
)
do
	local code = { Common = "C", Uncommon = "U", Rare = "R", Epic = "E", Legendary = "L" }
	-- tableau 10.2 + especes ajoutees apres le document (atelier felins : Bison Peu commun, Chameau Commun)
	local function docPlus(list: { string }, extra: { string }): string
		local out = table.clone(list)
		for _, c in ipairs(extra) do
			table.insert(out, c)
		end
		table.sort(out, function(x, y)
			return string.find("CURELX", x, 1, true) < string.find("CURELX", y, 1, true)
		end)
		return table.concat(out, "")
	end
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
	check(
		"raretes reelles Montagne (Glacier) = tableau 10.2 + Bison",
		raritiesOf({ "Glacier" }) == docPlus(DOC_SPECIES.Desert, { "U" })
	)
	check(
		"raretes reelles Neige (Polar) = tableau 10.2",
		raritiesOf({ "Polar" }) == table.concat(DOC_SPECIES.PurpleCanyon, "")
	)
	check(
		"raretes reelles Antique (Olympe + Grande Muraille) = tableau 10.2 + Chameau",
		raritiesOf({ "Olympus", "GreatWall" }) == docPlus(DOC_SPECIES.Snow, { "C" })
	)
end
check("Catalog : libelle « Peu commun »", Catalog.Rarities.Uncommon.DisplayName == "Peu commun")

-- Variantes : 9 par espece, 5 paliers 1 / 2 / 3 / 2 / 1, probabilites et recompenses (section 11)
local tiers = { Common = 0, Uncommon = 0, Rare = 0, Epic = 0, Legendary = 0 }
for _, v in ipairs(Variants.List.Buffalo) do
	tiers[v.Rarity] += 1
end
check(
	"9 variantes : 1 / 2 / 3 / 2 / 1",
	#Variants.List.Buffalo == 9
		and tiers.Common == 1
		and tiers.Uncommon == 2
		and tiers.Rare == 3
		and tiers.Epic == 2
		and tiers.Legendary == 1
)
local function tierOdds(progress: number, owned): { [string]: number }
	local out = { Common = 0, Uncommon = 0, Rare = 0, Epic = 0, Legendary = 0 }
	for id, p in pairs(Variants.odds("Buffalo", progress, owned, GameConfig)) do
		out[Variants.get(id).Rarity] += p
	end
	return out
end
local o0, o3, o6 = tierOdds(0), tierOdds(0.5), tierOdds(1)
-- Regle changee (retour v95, R9 « trop de variantes des le debut ») : rampe de debut GameConfig.Variants.StartScale /
-- StartCurve sur les variantes non communes. Ancien tableau 11 : debut 42,4 / 33,9 / 19,1 / 4,2 / 0,4 ; 3 000 m : Normale
-- 34,8, Mythique 0,7. Nouveau : debut 86,0 / 8,3 / 4,6 / 1,0 / 0,1 ; 3 000 m : Normale 55,4, Mythique 0,48 ;
-- >= 6 000 m : INCHANGE (29,6 / Mythique 0,9).
check("variantes debut de course : Normale 86,0 %", near(o0.Common, 0.860, 0.01))
check(
	"variantes debut de course : Insolite 8,3 %, Rare 4,6 %",
	near(o0.Uncommon, 0.0825, 0.03) and near(o0.Rare, 0.0464, 0.03)
)
check(
	"variantes debut de course : Precieuse 1,0 %, Mythique 0,1 %",
	near(o0.Epic, 0.0103, 0.03) and near(o0.Legendary, 0.00103, 0.05)
)
check(
	"variantes a 3 000 m : Normale 55,4 %, Mythique 0,48 %",
	near(o3.Common, 0.554, 0.02) and near(o3.Legendary, 0.00477, 0.08)
)
check(
	"variantes a 6 000 m : Normale 29,6 %, Mythique 0,9 %",
	near(o6.Common, 0.296, 0.02) and near(o6.Legendary, 0.009, 0.08)
)
check("la Mythique reste rare : < 1 % meme en fin de course", o6.Legendary < 0.01)
-- (l'ancien plafond « Mythique < 3 fois sa chance de depart » ne tient plus : la chance de DEPART a ete divisee par ~4 ;
-- la borne absolue « < 1 % en fin de course » ci-dessus reste le garde-fou)
check("debut : la variante de base domine nettement (>= 80 %)", o0.Common >= 0.8)
do
	local intro = { Common = 0, Uncommon = 0, Rare = 0, Epic = 0, Legendary = 0 }
	for id, p in pairs(Variants.odds("Buffalo", 1, nil, GameConfig, nil, "intro")) do
		intro[Variants.get(id).Rarity] += p
	end
	check(
		"joueur debutant (gate intro) : base + une seule Insolite, aucune Rare ni mieux",
		intro.Rare == 0 and intro.Epic == 0 and intro.Legendary == 0 and intro.Uncommon > 0
	)
	-- equilibrage v112 (T2) : 8 especes possedees n'ouvrent plus les raretes (avant : gateFor(0, 8) == nil) ; paliers
	-- « intro » jusqu'a la fin du niveau 3 de la Savane, « mid » (Insolites) ensuite, tout apres une ile terminee
	check(
		"gate : intro jusqu'a la Savane 3, mid ensuite, tout apres une ile terminee",
		Variants.gateFor(0, 3, GameConfig) == "intro"
			and Variants.gateFor(0, 8, GameConfig, 3) == "intro"
			and Variants.gateFor(0, 8, GameConfig, 4) == "mid"
			and Variants.gateFor(1, 3, GameConfig) == nil
			and Variants.gateFor(1, 3, GameConfig, 99) == nil
	)
	check(
		"progression : le niveau d'exploration ajoute de la progression (borne)",
		Variants.progress(0, 0, GameConfig, 5) > Variants.progress(0, 0, GameConfig, 1)
			and Variants.progress(0, 0, GameConfig, 99) == Variants.progress(0, 0, GameConfig, 5)
	)
end
check(
	"multiplicateurs de capture 1 / 1,5 / 2 / 4 / 10",
	V.RewardMult.Common == 1
		and V.RewardMult.Uncommon == 1.5
		and V.RewardMult.Rare == 2
		and V.RewardMult.Epic == 4
		and V.RewardMult.Legendary == 10
)
-- cumul : les multiplicateurs de variante ne s'additionnent pas a ceux d'ile, ils se multiplient une seule fois
check(
	"noms des paliers de variante",
	-- volet ecritures : une seule echelle de rarete (celle des especes, au feminin) au lieu de Normale/Insolite/Mythique
	V.RarityNames.Common == "Commune"
		and V.RarityNames.Uncommon == "Peu commune"
		and V.RarityNames.Epic == "Épique"
		and V.RarityNames.Legendary == "Légendaire"
)
-- une variante ne multiplie pas les especes : Dex et Variants gardent 31 especes de course
check("variante possedee non sur-proposee", V.OwnedBoost == 1)

-- ====================================================================================================================
-- 3. Caisses d'argent (D11) : generation, densite et revenu moyen par course
-- ====================================================================================================================
-- Densite des caisses generees : ~6 par 1 000 m (Economy.CratesPerKm), sur toutes les iles, jamais dans un obstacle.
do
	local animals = AnimalConfig.Animals
	local totalCrates, totalMeters = 0, 0
	local perZone, metersZone = {}, {}
	local valid = true
	for seed = 1, 40 do
		local gen = Segments.newGenerator(seed * 7919, animals, GameConfig)
		local chain = {}
		for _ = 1, 50 do -- 5 iles x 10 segments de 150 m
			table.insert(chain, gen:Next())
		end
		local okChain = Segments.validateChain(chain, GameConfig)
		valid = valid and okChain
		for _, seg in ipairs(chain) do
			totalCrates += #seg.Crates
			totalMeters += GameConfig.SegmentLength
			perZone[seg.Zone] = (perZone[seg.Zone] or 0) + #seg.Crates
			metersZone[seg.Zone] = (metersZone[seg.Zone] or 0) + GameConfig.SegmentLength
			check("aucune piece au sol dans un segment (plus de CoinChance)", (seg :: any).Coins == nil)
			for _, c in ipairs(seg.Crates) do
				valid = valid
					and c.Z <= seg.StartZ
					and c.Z > seg.EndZ
					and c.Zone == seg.Zone
					and c.Y == GameConfig.CrateY
					and math.abs(c.X) <= GameConfig.GroundWidth / 2
			end
		end
	end
	local density = totalCrates / (totalMeters / 1000)
	check("generation : pistes valides, caisses dans leur segment et sur le terrain", valid)
	check(
		"generation : ~6 caisses par 1 000 m (mesure " .. string.format("%.2f", density) .. ")",
		math.abs(density - CFG.CratesPerKm) <= 0.5 and GameConfig.CratesPerKm == CFG.CratesPerKm
	)
	for zone, n in pairs(perZone) do
		local d = n / (metersZone[zone] / 1000)
		check(
			"generation : " .. zone .. " entre 5 et 7 caisses par 1 000 m (mesure " .. string.format("%.2f", d) .. ")",
			d >= 5 and d <= 7
		)
	end
	check(
		"GameConfig : plus de reglages de pieces au sol",
		(GameConfig :: any).CoinChance == nil
			and (GameConfig :: any).CoinGroupMin == nil
			and (GameConfig :: any).CoinRadius == nil
	)
end

-- Modele d'une course (identique a tools/economy_sim.py, _avg_breakdown) calcule avec les modules du jeu : revenu moyen des
-- caisses = densite nominale x taux de ramassage x valeur de la caisse integree sur la distance (vrai Economy.crateValue).
local PROFILES = {
	Debutant = { dist = 1000, fail = 0.30 },
	Intermediaire = { dist = 2000, fail = 0.15 },
	Avance = { dist = 3400, fail = 0.08 },
}
local DIFFICULTY = { Savanna = 1.0, Jungle = 0.92, Desert = 0.85, PurpleCanyon = 0.80, Snow = 0.75 }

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

-- pieces de caisses attendues sur une course de d metres : integrale numerique (pas de 10 m), garde-fou compris
local function crateIncome(d: number, island: string): number
	local total = 0
	local step = 10
	local x = 0
	while x < d do
		local len = math.min(step, d - x)
		total += CFG.CratesPerKm / 1000 * len * CFG.CrateCollectRate * Economy.crateValue(x + len / 2, island)
		x += len
	end
	return math.min(total, Economy.maxCoinsPerRun(island))
end

local function averageRun(profile, island: string): number
	local N = 400
	local success = 1 - profile.fail
	local mu = profile.dist * DIFFICULTY[island]
	local sum = 0
	for k = 1, N do
		sum += success / N * crateIncome(erlangQuantile((k - 0.5) / N, mu), island)
		sum += profile.fail / N * crateIncome(100 + 300 * (k - 0.5) / N, island) -- course ratee : 100 a 400 m
	end
	return sum
end

-- revenu moyen d'avant D11 (distance + pieces ramassees + captures + caisses de piste, hors missions) : valeurs de
-- tools/economy_sim.py, legacy_income ; les caisses d'argent redistribuent ce total
local DOC = {
	{ "Savanna", "Debutant", 141, true },
	{ "Savanna", "Intermediaire", 358 },
	{ "Savanna", "Avance", 731 },
	{ "Jungle", "Debutant", 178 },
	{ "Jungle", "Intermediaire", 447, true },
	{ "Jungle", "Avance", 918 },
	{ "Desert", "Debutant", 234 },
	{ "Desert", "Intermediaire", 574, true },
	{ "Desert", "Avance", 1186 },
	{ "PurpleCanyon", "Debutant", 293 },
	{ "PurpleCanyon", "Intermediaire", 709 },
	{ "PurpleCanyon", "Avance", 1469, true },
	{ "Snow", "Debutant", 363 },
	{ "Snow", "Intermediaire", 864 },
	{ "Snow", "Avance", 1790, true },
}
local TOL_MAIN, TOL_ALL, TOL_MEAN = 0.08, 0.20, 0.06 -- joueur du chemin principal / tous les profils / ecart moyen
local results = {}
local errSum = 0
for _, row in ipairs(DOC) do
	local island, name, target = row[1], row[2], row[3]
	local got = averageRun(PROFILES[name], island)
	local label = island .. " / " .. name
	check(
		label
			.. " : caisses ~ "
			.. target
			.. " (+-"
			.. (row[4] and "8" or "20")
			.. " %, mesure "
			.. string.format("%.0f", got)
			.. ")",
		near(got, target, row[4] and TOL_MAIN or TOL_ALL)
	)
	errSum += math.abs(got / target - 1)
	results[label] = got
end
check(
	"revenu moyen conserve : ecart moyen des 15 combinaisons <= 6 % (mesure "
		.. string.format("%.1f", 100 * errSum / #DOC)
		.. " %)",
	errSum / #DOC <= TOL_MEAN
)
-- gains moyens : plus on est fort, plus on gagne ; plus on avance d'ile, plus on gagne a profil egal
for _, entry in ipairs(ISLANDS) do
	local island = entry[1]
	check(
		island .. " : debutant < intermediaire < avance",
		results[island .. " / Debutant"] < results[island .. " / Intermediaire"]
			and results[island .. " / Intermediaire"] < results[island .. " / Avance"]
	)
end
for i = 2, #ISLANDS do
	check(
		ISLANDS[i][1] .. " rapporte plus que " .. ISLANDS[i - 1][1] .. " (debutant)",
		results[ISLANDS[i][1] .. " / Debutant"] > results[ISLANDS[i - 1][1] .. " / Debutant"]
	)
end
check("Jungle > Savane (avance)", results["Jungle / Avance"] > results["Savanna / Avance"])
-- plus on fait de metres, plus une caisse rapporte : le gain par metre augmente avec la distance de course
for _, entry in ipairs(ISLANDS) do
	local island = entry[1]
	local short, long = crateIncome(500, island) / 500, crateIncome(1500, island) / 1500
	check(island .. " : gain par metre croissant avec la distance (500 m < 1 500 m)", short < long)
end

-- Plafonds respectes : le gain moyen reste tres inferieur au garde-fou, et le garde-fou borne bien l'abus
for _, entry in ipairs(ISLANDS) do
	local island = entry[1]
	check(
		island .. " : un avance moyen gagne < 60 % du plafond",
		results[island .. " / Avance"] < 0.6 * Economy.maxCoinsPerRun(island)
	)
	-- course de 5 000 m d'un intermediaire (6 caisses par km, 60 % ramassees) : sous le plafond
	check(
		island .. " : course tres longue sous le plafond (" .. string.format("%.0f", crateIncome(5000, island)) .. ")",
		crateIncome(5000, island) < Economy.maxCoinsPerRun(island)
	)
	check(
		island .. " : abus borne au plafond de course",
		crateIncome(1e6, island) == Economy.maxCoinsPerRun(island)
			and Economy.maxCoinsPerRun(island) <= Economy.CONFIG.MaxCoinsPerRunBase * entry[2]
	)
end

print(string.format("courses : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	error("tests courses en echec")
end
