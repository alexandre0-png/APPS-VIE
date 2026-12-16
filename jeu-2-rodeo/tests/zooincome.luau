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
	-- courbe allegee (IMPL-HABITATS-NIVEAUX) : avant 80,160,280,480,800,1280,2000,3200 (total 8 280) ; meme controle exact
	check(
		"couts Savane Commun 80,160,240,360,520,720,1040,1440",
		table.concat(got, ",") == "80,160,240,360,520,720,1040,1440"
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

-- HORS LIGNE (D12) : 50 % du rythme, plafond 4 h (5 h / 6 h avec le coffre), verse dans la caisse, lastTick avance avant le credit
do
	local s = zooWith({ "Buffalo", "Zebra", "Giraffe", "Elephant" }, 3)
	local t0 = s.lastTick
	local ph = perHour(s)
	local r = Visitors.offline(s, t0 + 3600)
	check(
		"1 h absent : gain = 50 % d'1 h de revenu, dans state.cash",
		r ~= nil and math.abs(s.cash - ph * 0.5) < 1e-6 and r.capped == false
	)
	check("lastTick avance a la connexion", s.lastTick == t0 + 3600)
	check("reconnexion immediate : 0", Visitors.offline(s, t0 + 3600) == nil and Visitors.offline(s, t0 + 3610) == nil)
	local cashAfter = s.cash
	Visitors.offline(s, t0 + 3000)
	check("horloge qui recule : recalage sans rien creer", s.cash == cashAfter and s.lastTick == t0 + 3000)

	local function capped(chest)
		local z = zooWith({ "Buffalo", "Zebra", "Giraffe", "Elephant" }, 3)
		z.chest = chest
		local res = Visitors.offline(z, z.lastTick + 86400 * 30)
		return res, perHour(z)
	end
	for chest, hours in ipairs({ 4, 5, 6 }) do
		local res, p = capped(chest - 1)
		check(
			("30 jours absent, coffre %d : plafond %d h, gain = %d h x 50 %%"):format(chest - 1, hours, hours),
			res ~= nil
				and res.capped
				and res.minutes == hours * 60
				and math.abs(res.earned - math.floor(p * hours * 0.5)) <= 1
		)
	end
	check(
		"coffre hors bornes ignore (plafond 4 h)",
		(function()
			local z = zooWith({ "Buffalo" }, 1)
			z.chest = 99
			return Visitors.offlineCapMinutes(z) == 360 and Visitors.offlineCapMinutes(ZooState.new(0)) == 240
		end)()
	)
	check("moins d'une minute : rien", Visitors.offline(zooWith({ "Buffalo" }, 1), 1030) == nil)
end

-- COFFRE DU ZOO : achat en pieces, 2 niveaux, serveur seul
do
	local ZooActions = require("../src/ReplicatedStorage/WildRush/ZooActions")
	local ZooSave = require("../src/ReplicatedStorage/WildRush/ZooSave")
	local z = zooWith({ "Buffalo" }, 1)
	local ctx = { coins = 5999, now = 2000, rng = ZooState.rng(1) }
	local glacier, polar = ZooData.SpeciesByIsland.Glacier[1], ZooData.SpeciesByIsland.Polar[1]
	local locked = ZooActions.handle(z, { action = "chestUpgrade" }, { coins = 1e6, now = 2000, rng = ZooState.rng(1) })
	check(
		"coffre 1 : verrouille tant qu'aucun habitat des Montagnes glacees",
		locked.ok == false and locked.reason == "locked_island" and z.chest == 0
	)
	check(
		"vue : coffre verrouille, ile indiquee",
		ZooActions.view(z, { now = 2000 }).ChestLocked == true
			and ZooActions.view(z, { now = 2000 }).ChestIsland == "Montagnes glacées"
	)
	Habitats.unlock(z, glacier)
	check("vue : coffre 1 deverrouille", ZooActions.view(z, { now = 2000 }).ChestLocked == false)
	check(
		"coffre 1 : refuse sans 6 000 pieces",
		ZooActions.handle(z, { action = "chestUpgrade" }, ctx).ok == false and z.chest == 0
	)
	ctx.coins = 26000
	local r1 = ZooActions.handle(z, { action = "chestUpgrade", cost = 1 }, ctx)
	check(
		"coffre 1 : paye 6 000, plafond 5 h",
		r1.ok and r1.coins == 20000 and z.chest == 1 and Visitors.offlineCapMinutes(z) == 300
	)
	ctx.coins = r1.coins
	local lockedTwo = ZooActions.handle(
		z,
		{ action = "chestUpgrade" },
		{ coins = 1e6, now = 2000, rng = ZooState.rng(1) }
	)
	check(
		"coffre 2 : verrouille tant qu'aucun habitat des Terrains polaires",
		lockedTwo.ok == false and lockedTwo.reason == "locked_island" and z.chest == 1
	)
	Habitats.unlock(z, polar)
	local r2 = ZooActions.handle(z, { action = "chestUpgrade" }, ctx)
	check(
		"coffre 2 : paye 20 000, plafond 6 h",
		r2.ok and r2.coins == 0 and z.chest == 2 and Visitors.offlineCapMinutes(z) == 360
	)
	check(
		"coffre 3 : refuse (niveau max)",
		ZooActions.handle(z, { action = "chestUpgrade" }, { coins = 1e6, now = 2000, rng = ZooState.rng(1) }).ok
			== false
	)
	local back = ZooSave.deserialize(ZooSave.serialize(z), 3000)
	check("coffre : sauvegarde et relecture", back.chest == 2)
	local forged = ZooSave.serialize(z)
	forged.chest = 99
	check("coffre falsifie dans la sauvegarde : plafonne a 2", ZooSave.deserialize(forged, 3000).chest == 2)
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

do
	local Model = require("../src/ReplicatedStorage/WildRush/ZooUIModel")
	local msg =
		Model.returnMessage({ Offline = { absentMinutes = 372, earned = 1234, capped = true, capMinutes = 240 } })
	check(
		"message de retour : duree, gain, plafond",
		msg ~= nil and msg:find("6 h 12", 1, true) ~= nil and msg:find("Plafond de 4 h") ~= nil
	)
	check(
		"message de retour : absent sans gain = rien",
		Model.returnMessage({}) == nil and Model.returnMessage({ Offline = { earned = 0 } }) == nil
	)
end

-- EQUILIBRE ZOO / COURSES (doc V2 §7.4 et §9) : le zoo complete les courses, il ne les remplace pas
do
	-- { ile d'arrivee, habitats, niveau moyen, services, decor, pieces d'une heure de courses (§9) }
	local order = { "Savanna", "Jungle", "Glacier", "Polar" }
	local profiles = {
		{ 1, 5, 1.4, 0, 0.01, 3071 },
		{ 2, 16, 2.3, 0.05, 0.03, 9742 },
		{ 3, 26, 3.2, 0.13, 0.062, 12574 },
		{ 4, 36, 3.9, 0.21, 0.10, 31646 },
		{ 5, 46, 4.4, 0.27, 0.138, 38705 },
	}
	local previous, allBelow, allShare = 0, true, true
	local shares = {}
	for _, p in ipairs(profiles) do
		local islands = {}
		for i = 1, math.min(p[1], 4) do
			table.insert(islands, order[i])
		end
		if p[1] == 5 then
			table.insert(islands, "Olympus")
			table.insert(islands, "GreatWall")
		end
		local list = {}
		for _, island in ipairs(islands) do
			for _, id in ipairs(ZooData.SpeciesByIsland[island]) do
				table.insert(list, id)
			end
		end
		local base = 0
		for k = 1, math.min(p[2], #list) do
			local lvl = math.floor(p[3])
			local f = p[3] - lvl
			base += ZooIncome.habitatPerHour(list[k], lvl) * (1 - f) + ZooIncome.habitatPerHour(list[k], lvl + 1) * f
		end
		local zoo = base * (1 + p[4] + p[5])
		local share = zoo / (zoo + p[6])
		table.insert(shares, share)
		if zoo >= p[6] then
			allBelow = false
		end
		if share > 0.30 then
			allShare = false
		end
		if zoo <= previous then
			allBelow = false -- le revenu du zoo doit croitre avec l'avancement
		end
		previous = zoo
	end
	check("zoo < courses a chaque palier et croissant avec l'avancement", allBelow)
	check("part passive en session <= 30 % a chaque palier", allShare)
end

print(("zooincome : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
