-- Tests Lune : Satisfaction, Visitors (arrivee, billet, parcours, budget, revenus) et ZooStats (historique 7/30 jours, menu).
local process = require("@lune/process")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")
local Layout = require("../src/ReplicatedStorage/WildRush/ZooLayout")
local Satisfaction = require("../src/ReplicatedStorage/WildRush/Satisfaction")
local Visitors = require("../src/ReplicatedStorage/WildRush/Visitors")
local ZooStats = require("../src/ReplicatedStorage/WildRush/ZooStats")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local T0 = 86400 * 100 -- jour 100, minuit

local function starter(species: { string }?)
	local s = ZooState.new(T0)
	for _, id in ipairs(species or { "Buffalo", "Zebra", "Giraffe", "Elephant" }) do
		Habitats.unlock(s, id)
	end
	Layout.autoPlaceAll(s)
	return s
end

-- SATISFACTION ----------------------------------------------------------------------------------------------
local empty = ZooState.new(T0)
local e = Satisfaction.compute(empty)
check(
	"zoo vide : score faible, accessibilite 0",
	e.score < 20 and e.factors.accessibility == 0 and e.factors.diversity == 0
)
local weights = 0
for _, w in pairs(Satisfaction.Weights) do
	weights += w
end
check("poids : somme = 1", math.abs(weights - 1) < 1e-9)
local s1 = starter()
local base = Satisfaction.compute(s1)
check(
	"7 facteurs presents et bornes",
	(function()
		for _, name in ipairs({
			"diversity",
			"rarity",
			"quality",
			"decoration",
			"cleanliness",
			"accessibility",
			"shops",
		}) do
			local v = base.factors[name]
			if type(v) ~= "number" or v < 0 or v > 1 then
				return false
			end
		end
		return base.score >= 0 and base.score <= 100
	end)()
)
local s2 = starter()
for _, h in pairs(s2.habitats) do
	h.level = 5
end
check("qualite : niveaux eleves = meilleure note", Satisfaction.compute(s2).score > base.score)
local s3 = starter()
s3.clean = 0
check("proprete : sale = moins bien", Satisfaction.compute(s3).score < base.score)
local s4 = starter()
s4.inventory.shop_snacks = 1
Layout.place(s4, "shop_snacks", 15, 12, 0)
check("boutiques : une boutique ameliore la note", Satisfaction.compute(s4).factors.shops > base.factors.shops)
local s5 = starter()
s5.inventory.fountain = 1
Layout.place(s5, "fountain", 15, 12, 0)
check("decoration du zoo ameliore la note", Satisfaction.compute(s5).score > base.score)
local s6 = starter({ "Buffalo", "Zebra", "Giraffe", "Elephant", "Lion", "Ostrich", "Vulture", "Leopard" })
check(
	"diversite : plus d'especes = meilleure diversite",
	Satisfaction.compute(s6).factors.diversity > base.factors.diversity
)
local s7 = starter()
local pathItem
for _, it in ipairs(s7.layout.items) do
	if it.id == "path_basic" and it.x == 2 and it.z == 4 then
		pathItem = it
	end
end
Layout.remove(s7, pathItem.uid)
check(
	"accessibilite : allee coupee = note en baisse",
	Satisfaction.compute(s7).score < base.score and Satisfaction.compute(s7).factors.accessibility == 0
)
local s8 = starter({ "Buffalo", "Zebra" })
local s9 = starter({ "Lion", "Cheetah" })
check(
	"rarete : espaces rares = meilleur facteur",
	Satisfaction.compute(s9).factors.rarity > Satisfaction.compute(s8).factors.rarity
)

-- VISITEURS : arrivee, billet, budget ------------------------------------------------------------------------
local z = starter()
local reach = Layout.reachablePens(z)
local attract = Visitors.attractiveness(z, reach)
check("attractivite > 0 (enclos atteignables)", attract > 0)
local lowRate = Visitors.arrivalRate(z, 10)
local highRate = Visitors.arrivalRate(z, 400)
check("arrivees : plus attractif = plus de visiteurs", highRate > lowRate and highRate <= Visitors.MAX_RATE)
check(
	"duree : plus attractif = visite plus longue, bornee",
	Visitors.baseDuration(400) > Visitors.baseDuration(10)
		and Visitors.baseDuration(1e9) == 45
		and Visitors.baseDuration(0) == 4
)
z.ticket = 5
local cheap = Visitors.arrivalRate(z, attract)
z.ticket = 50
check("billet cher : moins de visiteurs", Visitors.arrivalRate(z, attract) < cheap)
z.ticket = 5

local rng = ZooState.rng(42)
local v = Visitors.spawn(z, attract, rng)
check("visiteur : type connu, budget, duree", v.budget > 0 and v.duration >= 4 * 0.8 and ZooData.VisitorTypes[1] ~= nil)
local ctx = { reachable = reach, load = {}, satisfaction = 60, shops = {} }
local rec = Visitors.visit(z, { type = "family", budget = 200, duration = 12 }, ctx, rng)
check(
	"visite : billet paye, arrets, parcours, revenu",
	rec.enteredZoo
		and rec.ticket == 5
		and #rec.stops > 0
		and #rec.path >= #rec.stops
		and rec.paid == rec.ticket + rec.stopRevenue + rec.shopRevenue
)
check("visite : jamais plus que le budget", rec.paid <= 200)
local broke = Visitors.visit(
	z,
	{ type = "student", budget = 3, duration = 12 },
	{ reachable = reach, load = {}, satisfaction = 60, shops = {} },
	rng
)
check("budget < billet : repart sans payer", broke.enteredZoo == false and broke.ticket == 0 and (broke.paid or 0) == 0)
local poor = Visitors.visit(
	z,
	{ type = "student", budget = z.ticket + 0.4, duration = 30 },
	{ reachable = reach, load = {}, satisfaction = 60, shops = {} },
	rng
)
check("budget epuise : arret du parcours, satisfaction en baisse", poor.ranOut == true and poor.paid <= z.ticket + 0.4)
-- un enclos plein bloque
local fullLoad = {}
for id in pairs(reach) do
	fullLoad[id] = 999
end
local blocked = Visitors.visit(
	z,
	{ type = "family", budget = 500, duration = 30 },
	{ reachable = reach, load = fullLoad, satisfaction = 60, shops = {} },
	rng
)
check(
	"enclos plein : aucun arret, visiteurs bloques",
	#blocked.stops == 0 and blocked.blocked > 0 and blocked.stopRevenue == 0
)
-- boutiques
local shopZoo = starter()
shopZoo.inventory.shop_snacks = 1
Layout.place(shopZoo, "shop_snacks", 15, 12, 0)
local sum = Layout.summary(shopZoo)
local sold = 0
for i = 1, 200 do
	local r = Visitors.visit(
		shopZoo,
		{ type = "family", budget = 300, duration = 12 },
		{ reachable = Layout.reachablePens(shopZoo), load = {}, satisfaction = 60, shops = sum.shops },
		ZooState.rng(i)
	)
	sold += r.shopRevenue
end
check("boutique : des achats ont lieu", sold > 0)
-- enclos inaccessibles : jamais visites
local cut = starter()
local gateAdj
for _, it in ipairs(cut.layout.items) do
	if it.id == "path_basic" and it.x == 2 and it.z == 4 then
		gateAdj = it
	end
end
Layout.remove(cut, gateAdj.uid)
local res = Visitors.advance(cut, T0 + 3600, ZooState.rng(5))
check("aucun enclos accessible : aucun arret ni revenu d'habitat", res.revenue >= 0 and (function()
	local d = ZooStats.window(cut, T0 + 3600, 1)
	return d.stops == 0 and next(d.visits) == nil
end)())

-- AVANCE DANS LE TEMPS ----------------------------------------------------------------------------------------
local g = starter()
local r1 = Visitors.advance(g, T0 + 600, ZooState.rng(7))
local total, totalVisitors = r1.revenue, r1.visitors
for i = 2, 6 do
	local ri = Visitors.advance(g, T0 + 600 * i, ZooState.rng(7 + i))
	total += ri.revenue
	totalVisitors += ri.visitors
end
check(
	"1 h (6 pas de 10 min) : des visiteurs, des revenus, aucune depense (formule V2)",
	r1.minutes == 10 and totalVisitors > 0 and total > 0 and r1.expenses == 0
)
check("1 h : revenu = revenu horaire de la formule", math.abs(total - r1.perHour) < 1e-6 and r1.perHour == 144)
check("lastTick avance de minutes entieres", g.lastTick == T0 + 3600)
check("caisse alimentee par la formule", math.abs(g.cash - total) < 1e-6)
check(
	"echantillons de parcours pour l'animation",
	#r1.samples > 0 and #r1.samples <= Visitors.SAMPLE_VISITS and r1.samples[1].path ~= nil
)
-- determinisme
local ga, gb = starter(), starter()
local ra = Visitors.advance(ga, T0 + 1800, ZooState.rng(99))
local rb = Visitors.advance(gb, T0 + 1800, ZooState.rng(99))
check("meme graine = meme resultat", ra.visitors == rb.visitors and ra.revenue == rb.revenue and ga.cash == gb.cash)
-- pas de temps : fraction de minute
local f = starter()
local rf = Visitors.advance(f, T0 + 59, ZooState.rng(1))
check("moins d'une minute : rien, lastTick intact", rf.minutes == 0 and f.lastTick == T0 and f.cash == 0)
-- horloge qui recule / NaN
local back = starter()
Visitors.advance(back, T0 - 1000, ZooState.rng(1))
check("horloge qui recule : recalage sans revenu", back.lastTick == T0 - 1000 and back.cash == 0)
check("horloge NaN ignoree", Visitors.advance(starter(), 0 / 0, ZooState.rng(1)).minutes == 0)
-- plafond hors ligne
local off = starter()
local ro = Visitors.advance(off, T0 + 86400 * 30, ZooState.rng(3))
check(
	"absence de 30 jours : rattrapage plafonne a 10 minutes (jamais de gain hors ligne)",
	ro.minutes == Visitors.MAX_CATCHUP_MINUTES and off.lastTick == T0 + 86400 * 30
)
check("plafond : revenus bornes a 10 minutes de revenu", ro.revenue <= ro.perHour / 6 + 1e-6)
-- caisse
local c = starter()
Visitors.advance(c, T0 + 3600, ZooState.rng(11))
local cashBefore = c.cash
local got = Visitors.collect(c)
check(
	"collecte : pieces entieres, reste fractionnaire conserve",
	got == math.floor(cashBefore) and math.abs(c.cash - (cashBefore - got)) < 1e-9 and c.cash < 1
)
check("collecte vide = 0", Visitors.collect(c) == 0)
-- decoration : plus d'attractivite -> plus de visiteurs
local plain, decorated = starter(), starter()
decorated.inventory.fountain, decorated.inventory.statue_dragon = 1, 1
Layout.place(decorated, "fountain", 15, 12, 0)
Layout.place(decorated, "statue_dragon", 17, 12, 0)
local rp = Visitors.advance(plain, T0 + 7200, ZooState.rng(21))
local rd = Visitors.advance(decorated, T0 + 7200, ZooState.rng(21))
check("zoo decore : revenu superieur (bonus de decor)", rd.revenue > rp.revenue)
-- proprete : les visiteurs salissent, une poubelle compense
local dirty = starter()
Visitors.advance(dirty, T0 + 7200, ZooState.rng(2))
check("proprete : baisse avec les visiteurs, restee dans [0,1]", dirty.clean < 1 and dirty.clean >= 0)
-- reputation : reste bornee
check("reputation bornee", dirty.reputation >= 0 and dirty.reputation <= 100)
-- billet gratuit vs trop cher
local free = starter()
free.ticket = 0
local rfree = Visitors.advance(free, T0 + 3600, ZooState.rng(8))
local pricey = starter()
pricey.ticket = 50
local rp2 = Visitors.advance(pricey, T0 + 3600, ZooState.rng(8))
check("le prix du billet ne change pas le revenu (formule V2)", math.abs(rfree.revenue - rp2.revenue) < 1e-9)

-- STATS : historique 7 / 30 jours et menu -----------------------------------------------------------------------
local st = ZooState.new(T0)
check("record : jour NaN refuse", ZooStats.record(st, 0 / 0, { visitors = 1 }) == false)
ZooStats.record(
	st,
	100,
	{ visitors = 10, revenue = 200, expenses = 50, satSum = 700, satN = 10, visits = { Lion = 6, Zebra = 3 } }
)
ZooStats.record(st, 100, { visitors = 5, revenue = 100, visits = { Lion = 2, Zebra = 9 }, satSum = 250, satN = 5 })
ZooStats.record(st, 95, { visitors = 7, revenue = 70, expenses = 90 })
ZooStats.record(st, 80, { visitors = 4, revenue = 40 })
local day = ZooStats.window(st, T0, 1)
check(
	"jour : somme des enregistrements",
	day.visitors == 15 and day.revenue == 300 and day.expenses == 50 and day.profit == 250
)
check("jour : satisfaction moyenne ponderee", day.satisfaction == math.floor(950 / 15 * 10 + 0.5) / 10)
local week = ZooStats.window(st, T0, 7)
check(
	"7 jours : inclut le jour 95, exclut le jour 80",
	week.visitors == 22 and week.revenue == 370 and week.expenses == 140
)
local month = ZooStats.window(st, T0, 30)
check("30 jours : inclut le jour 80", month.visitors == 26 and month.revenue == 410)
local best, n = ZooStats.mostPopular(month)
check("habitat le plus populaire", best == "Zebra" and n == 12)
local menu = ZooStats.menu(st, T0, 3)
check(
	"menu : visiteurs actuels et du jour, revenus, depenses, benefices",
	menu.VisitorsNow == 3
		and menu.VisitorsToday == 15
		and menu.RevenueToday == 300
		and menu.ExpensesToday == 50
		and menu.ProfitToday == 250
)
check("menu : habitat populaire, satisfaction", menu.MostPopular == "Zebra" and menu.Satisfaction > 0)
check(
	"menu : series 7 et 30 jours",
	#menu.Series7 == 7 and #menu.Series30 == 30 and menu.Series7[7].Day == 100 and menu.Series7[7].Visitors == 15
)
check("menu : totaux cumules", menu.Totals.Visitors == 26 and menu.Totals.Revenue == 410)
-- purge : seuls 30 jours conserves
local old = ZooState.new(T0)
for d = 1, 45 do
	ZooStats.record(old, d, { visitors = 1 })
end
local count = 0
for _ in pairs(old.stats.days) do
	count += 1
end
check(
	"historique purge a 30 jours",
	count == 30 and old.stats.days["45"] ~= nil and old.stats.days["15"] == nil and old.stats.days["16"] ~= nil
)
check(
	"jour trop ancien refuse apres purge",
	ZooStats.record(old, 2, { visitors = 1 }) == false or old.stats.days["2"] == nil
)
check(
	"entrees negatives ou NaN ignorees",
	(function()
		local x = ZooState.new(T0)
		ZooStats.record(x, 5, { visitors = -4, revenue = 0 / 0, visits = { Lion = -3 } })
		local d = ZooStats.window(x, 5 * 86400, 1)
		return d.visitors == 0 and d.revenue == 0 and next(d.visits) == nil
	end)()
)

print(("visitors : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
