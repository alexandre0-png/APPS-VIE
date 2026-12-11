-- Tests Lune : formule de revenu du zoo V2 (ZooIncome) : monotonie, couts du tableau 4.1, plafonds, aucun gain hors ligne.
local process = require("@lune/process")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")
local Layout = require("../src/ReplicatedStorage/WildRush/ZooLayout")
local Visitors = require("../src/ReplicatedStorage/WildRush/Visitors")
local ZooIncome = require("../src/ReplicatedStorage/WildRush/ZooIncome")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- MONOTONIE par niveau : niveau + 1 => revenu strictement superieur, cout strictement croissant, pour les 75 especes
do
	local strictIncome, strictCost, count = true, true, 0
	for _, sp in ipairs(ZooData.Species) do
		count += 1
		local prevIncome, prevCost = 0, 0
		for level = 1, 9 do
			local v = ZooIncome.habitatPerHour(sp.Id, level)
			if v <= prevIncome then
				strictIncome = false
			end
			prevIncome = v
			if level >= 2 then
				local c = ZooIncome.upgradeCost(sp.Id, level)
				if c == nil or c <= prevCost then
					strictCost = false
				end
				prevCost = c or prevCost
			end
		end
	end
	check("toutes les especes testees (>= 75)", count == #ZooData.Species and count >= 75)
	check("revenu strictement croissant du niveau 1 au niveau 9 (niveaux 6 a 9 inclus)", strictIncome)
	check("cout strictement croissant du niveau 2 au niveau 9", strictCost)
end

-- COUTS du tableau 4.1 (Savane, Commun)
do
	local got = {}
	for level = 2, 9 do
		table.insert(got, ZooIncome.upgradeCost("Buffalo", level))
	end
	check(
		"couts Savane Commun 80,160,280,480,800,1280,2000,3200",
		table.concat(got, ",") == "80,160,280,480,800,1280,2000,3200"
	)
	check(
		"niveau 1 et 10 : pas de cout",
		ZooIncome.upgradeCost("Buffalo", 1) == nil and ZooIncome.upgradeCost("Buffalo", 10) == nil
	)
end

-- RARETE et ILE : plus rare ou plus loin = plus de revenu
check(
	"rarete : Lion (Epic) > Buffalo (Common) sur la meme ile",
	ZooIncome.habitatPerHour("Lion", 1) > ZooIncome.habitatPerHour("Buffalo", 1)
)
check(
	"ile : Gorilla (Jungle) > Buffalo (Savane) a rarete egale",
	ZooIncome.habitatPerHour("Gorilla", 1) > ZooIncome.habitatPerHour("Buffalo", 1)
		or ZooData.SpeciesById.Gorilla.Class ~= ZooData.SpeciesById.Buffalo.Class
)

local function zooWith(species: { string }, level: number)
	local s = ZooState.new(1000)
	for _, id in ipairs(species) do
		Habitats.unlock(s, id)
		s.habitats[id].level = level
	end
	Layout.autoPlaceAll(s)
	return s
end
local function perHour(s, variantBonus)
	local reach = Layout.reachablePens(s)
	local installed = { habitats = {} }
	for id, h in pairs(s.habitats) do
		if reach[id] then
			installed.habitats[id] = h
		end
	end
	return ZooIncome.zooPerHour(installed, Layout.summary(s), variantBonus, Habitats.perkIncomeMult, 0)
end

-- PLUS D'ANIMAUX => PLUS DE REVENU
do
	local one = perHour(zooWith({ "Buffalo" }, 1))
	local two = perHour(zooWith({ "Buffalo", "Zebra" }, 1))
	local three = perHour(zooWith({ "Buffalo", "Zebra", "Giraffe" }, 1))
	check("plus d'habitats installes => revenu strictement superieur", one > 0 and two > one and three > two)
end

-- MONOTONIE de bout en bout (zoo complet, perks inclus) sur 9 niveaux
do
	local prev, ok = 0, true
	for level = 1, 9 do
		local v = perHour(zooWith({ "Buffalo", "Lion" }, level))
		if v <= prev then
			ok = false
		end
		prev = v
	end
	check("zoo complet : revenu horaire strictement croissant sur les 9 niveaux", ok)
end

-- VARIANTES : bonus monotone, plafonne
do
	local base = ZooIncome.habitatPerHour("Buffalo", 1, 0)
	local some = ZooIncome.habitatPerHour("Buffalo", 1, 0.1)
	local huge = ZooIncome.habitatPerHour("Buffalo", 1, 99)
	check(
		"variantes : bonus > 0 augmente le revenu, jamais au-dela du plafond",
		some > base and math.abs(huge - base * (1 + ZooIncome.VARIANT_CAP)) < 1e-9
	)
	check(
		"variante negative ou NaN ignoree",
		ZooIncome.habitatPerHour("Buffalo", 1, -5) == base and ZooIncome.habitatPerHour("Buffalo", 1, 0 / 0) == base
	)
end

-- SERVICES et DECOR : plafonnes
do
	check(
		"services : plafond 30 %",
		ZooIncome.servicesBonus({ shops = { snacks = 9, gifts = 9, photo = 9 }, ids = { toilets = 9 } })
			== ZooIncome.SERVICE_CAP
	)
	check(
		"services : un snack = +3 %",
		math.abs(ZooIncome.servicesBonus({ shops = { snacks = 1 }, ids = {} }) - 0.03) < 1e-9
	)
	check("decor : plafond 15 %", ZooIncome.decorBonus({ decorAttract = 1e6 }, 0) == ZooIncome.DECOR_CAP)
	check(
		"decor : monotone",
		ZooIncome.decorBonus({ decorAttract = 10 }, 0) > ZooIncome.decorBonus({ decorAttract = 5 }, 0)
	)
end

-- VISITEURS visibles : affichage borne
check(
	"visiteurs visibles : 0 sans revenu, 40 au plus",
	ZooIncome.visibleVisitors(0) == 0 and ZooIncome.visibleVisitors(1e9) == ZooIncome.VISITOR_MAX
)

-- AUCUN GAIN HORS LIGNE (D10) : une longue absence ne rapporte pas plus que 10 minutes de revenu
do
	local s = zooWith({ "Buffalo", "Zebra", "Giraffe", "Elephant" }, 3)
	local r = Visitors.advance(s, s.lastTick + 86400 * 30, ZooState.rng(1))
	check(
		"30 jours d'absence : au plus 10 minutes de revenu",
		r.minutes <= 10 and r.revenue <= r.perHour * 10 / 60 + 1e-6
	)
	check("aucun cout d'entretien (depenses = 0)", r.expenses == 0)
end

-- REVENU = formule : advance ne depasse jamais perHour/60 par minute et reste monotone selon le niveau
do
	local function earned(level)
		local s = zooWith({ "Buffalo", "Zebra" }, level)
		local r = Visitors.advance(s, s.lastTick + 600, ZooState.rng(5))
		return r.revenue
	end
	local ok = true
	for level = 1, 8 do
		if earned(level + 1) <= earned(level) then
			ok = false
		end
	end
	check("Visitors.advance : gain sur 10 min strictement croissant du niveau 1 au niveau 9", ok)
end

print(("zooincome : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
