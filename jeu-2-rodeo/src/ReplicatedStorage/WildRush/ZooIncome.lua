-- ZooIncome : formule UNIQUE du revenu du zoo (logique PURE, serveur). Source : Jeu-2-Rodeo-ECONOMIE-PROGRESSION-V2.md §7
-- et decisions validees D2 / D3 / D10.
--   Revenu/h = somme des habitats [ BASE_H[rarete] x ILE[ile] x NIVEAU[niveau] x (1 + bonus variantes <= 50 %) ]
--              x (1 + services <= 30 % + decor <= 15 %)
-- Plus il y a d'animaux installes, plus le zoo rapporte (somme sur tous les habitats) ; un niveau de plus rapporte TOUJOURS
-- plus (NIVEAU strictement croissant). Les visiteurs sont un affichage : ils ne fixent pas le montant. Aucun gain hors ligne.
local ZooData, ZooState
if script and script.Parent then
	ZooData = require(script.Parent:WaitForChild("ZooData"))
	ZooState = require(script.Parent:WaitForChild("ZooState"))
else
	ZooData = require("./ZooData")
	ZooState = require("./ZooState")
end

local ZooIncome = {}

ZooIncome.BASE_H = { Common = 24, Uncommon = 36, Rare = 60, Epic = 96, Legendary = 156 } -- pieces/h au niveau 1
ZooIncome.LEVEL_MULT = { 1, 1.5, 2, 2.6, 3.2, 3.9, 4.6, 5.4, 6.3 }
-- Multiplicateur de revenu par ile (5 iles de course : Savane 1, Jungle 1,2, Montagne = Glacier 1,45, Neige = Polar 1,7,
-- Antique = Olympe + Grande Muraille 2). Les iles en sommeil prennent la valeur de la plus proche.
ZooIncome.ISLAND = {
	Savanna = 1,
	Jungle = 1.2,
	Desert = 1.3,
	PurpleCanyon = 1.3,
	Snow = 1.45,
	Glacier = 1.45,
	Outback = 1.7,
	Polar = 1.7,
	Jurassic = 1.7,
	Fantasy = 2,
	Ocean = 2,
	Olympus = 2,
	Garden = 2,
	GreatWall = 2,
}
-- Couts d'amelioration (§4.1) : UPGRADE_BASE x COST_ISLAND x COST_FACTOR, arrondi a 10.
ZooIncome.UPGRADE_BASE = { Common = 80, Uncommon = 120, Rare = 200, Epic = 320, Legendary = 520 }
-- Courbe allegee (IMPL-HABITATS-NIVEAUX, 2026-12-16) : total x57 la base au lieu de x103,5 (1, 2, 3,5, 6, 10, 16, 25, 40
-- avant). Les ameliorations d'habitats comptent dans le passage de niveau : chaque niveau doit rester finançable au rythme
-- des courses. Copie de tools/economy_sim.py COST_FACTOR (verifie par --section luasync). Une baisse ne rembourse rien.
ZooIncome.COST_FACTOR = { [2] = 1, [3] = 2, [4] = 3, [5] = 4.5, [6] = 6.5, [7] = 9, [8] = 13, [9] = 18 }
ZooIncome.COST_ISLAND = {
	Savanna = 1,
	Jungle = 1.5,
	Desert = 1.7,
	PurpleCanyon = 1.85,
	Snow = 2,
	Glacier = 2.2,
	Outback = 3,
	Polar = 3,
	Jurassic = 3.5,
	Fantasy = 4,
	Ocean = 4,
	Olympus = 4,
	Garden = 4,
	GreatWall = 4,
}
-- Bonus de variantes possedees (par rarete de variante), plafonne a +50 % par habitat.
ZooIncome.VARIANT_BONUS = { Uncommon = 0.03, Rare = 0.06, Epic = 0.10, Legendary = 0.20 }
ZooIncome.VARIANT_CAP = 0.5
-- Services : bonus cumule selon le nombre d'objets du meme type (1, 2, 3 ou plus), plafond total 30 %.
ZooIncome.SERVICE_STEPS = { snacks = { 0.03, 0.05, 0.08 }, gifts = { 0.03, 0.05, 0.08 }, photo = { 0.03, 0.05, 0.08 } }
ZooIncome.TOILET_STEPS = { 0.02, 0.04, 0.06 }
ZooIncome.SERVICE_CAP = 0.30
ZooIncome.DECOR_PER_POINT = 0.0025 -- +0,25 % par point d'attractivite
ZooIncome.DECOR_CAP = 0.15
ZooIncome.VISITOR_PER_COINS_H = 60 -- 1 visiteur visible par tranche de 60 pieces/h
ZooIncome.VISITOR_MAX = 40

local function step(steps, n)
	if n <= 0 then
		return 0
	end
	return steps[math.min(n, #steps)]
end

-- Revenu par heure d'UN habitat, sans services ni decor.
function ZooIncome.habitatPerHour(id, level, variantBonus)
	local sp = ZooData.SpeciesById[id]
	if not sp or not ZooState.isNumber(level) or level < 1 then
		return 0
	end
	level = math.min(math.floor(level), #ZooIncome.LEVEL_MULT)
	local island = ZooIncome.ISLAND[sp.Island] or 1
	local bonus = ZooState.clamp(ZooState.isNumber(variantBonus) and variantBonus or 0, 0, ZooIncome.VARIANT_CAP)
	return ZooIncome.BASE_H[sp.Class] * island * ZooIncome.LEVEL_MULT[level] * (1 + bonus)
end

-- Cout pour atteindre `level` (2..9) ; nil sinon.
function ZooIncome.upgradeCost(id, level)
	local sp = ZooData.SpeciesById[id]
	if not sp or not ZooState.isNumber(level) or level < 2 or level > 9 or level ~= math.floor(level) then
		return nil
	end
	local v = ZooIncome.UPGRADE_BASE[sp.Class] * (ZooIncome.COST_ISLAND[sp.Island] or 4) * ZooIncome.COST_FACTOR[level]
	return math.floor(v / 10 + 0.5) * 10
end

-- Bonus des variantes possedees : ownedIds = liste d'ids ; rarityOf(id) -> (espece, rarete) ou nil. Retourne { [espece] = bonus }.
function ZooIncome.variantBonuses(ownedIds, rarityOf)
	local out = {}
	if type(ownedIds) ~= "table" or type(rarityOf) ~= "function" then
		return out
	end
	for _, vid in ipairs(ownedIds) do
		local species, rarity = rarityOf(vid)
		local bonus = rarity and ZooIncome.VARIANT_BONUS[rarity]
		if species and bonus then
			out[species] = math.min((out[species] or 0) + bonus, ZooIncome.VARIANT_CAP)
		end
	end
	return out
end

-- Bonus de services (boutiques, toilettes) et de decor ; summary = Layout.summary(state), habitatDecor = points des enclos.
function ZooIncome.servicesBonus(summary)
	local total = 0
	for shop, count in pairs(summary.shops or {}) do
		local steps = ZooIncome.SERVICE_STEPS[shop]
		if steps then
			total += step(steps, count)
		end
	end
	total += step(ZooIncome.TOILET_STEPS, (summary.ids and summary.ids.toilets) or 0)
	return math.min(total, ZooIncome.SERVICE_CAP)
end

function ZooIncome.decorBonus(summary, habitatDecorPoints)
	local points = (summary.decorAttract or 0) + (habitatDecorPoints or 0)
	return math.min(points * ZooIncome.DECOR_PER_POINT, ZooIncome.DECOR_CAP)
end

-- Revenu total par heure. variantBonus : { [espece] = bonus }. perkMult(id, level) : multiplicateur d'aptitude (billets) ou nil.
-- Retourne total, details { base, services, decor }.
function ZooIncome.zooPerHour(state, summary, variantBonus, perkMult, habitatDecorPoints)
	local base = 0
	for id, h in pairs(state.habitats) do
		local v = ZooIncome.habitatPerHour(id, h.level, variantBonus and variantBonus[id])
		if perkMult then
			v *= perkMult(id, h.level)
		end
		base += v
	end
	local services = ZooIncome.servicesBonus(summary)
	local decor = ZooIncome.decorBonus(summary, habitatDecorPoints)
	return base * (1 + services + decor), { base = base, services = services, decor = decor }
end

-- Visiteurs visibles (affichage) pour un revenu horaire.
function ZooIncome.visibleVisitors(perHour)
	return math.min(ZooIncome.VISITOR_MAX, math.floor(math.max(perHour, 0) / ZooIncome.VISITOR_PER_COINS_H))
end

return ZooIncome
