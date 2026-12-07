-- Tests Lune : ZooActions (point d'entree unique des demandes client) : validation, ignorance des champs client, vue.
local process = require("@lune/process")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")
local Layout = require("../src/ReplicatedStorage/WildRush/ZooLayout")
local Actions = require("../src/ReplicatedStorage/WildRush/ZooActions")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local DAY = 86400
local T0 = DAY * 400
local function zoo()
	local s = ZooState.new(T0)
	for _, id in ipairs({ "Buffalo", "Zebra", "Giraffe", "Elephant" }) do
		Habitats.unlock(s, id)
	end
	Layout.autoPlaceAll(s)
	return s
end
local function ctx(coins, now)
	return { coins = coins, now = now or T0, rng = ZooState.rng(3) }
end

-- actions inconnues / requetes mal formees
local s = zoo()
for _, req in ipairs({
	"x",
	5,
	{},
	{ action = 5 },
	{ action = "giveCoins", amount = 1e9 },
	{ action = "__index" },
	{ action = "tick;drop" },
}) do
	local r = Actions.handle(s, req, ctx(100))
	check(
		"requete refusee : " .. tostring(type(req) == "table" and req.action or req),
		r.ok == false and r.reason == "unknown_action" and r.coins == 100
	)
end
check(
	"horloge serveur invalide refusee",
	Actions.handle(s, { action = "tick" }, { coins = 1, now = 0 / 0, rng = ZooState.rng(1) }).reason == "bad_time"
)

-- amelioration : le client n'envoie que l'espece ; niveau, prix, montant ignores
local cost = Habitats.upgradeCost("Buffalo", 2)
local r = Actions.handle(
	s,
	{ action = "upgrade", species = "Buffalo", level = 5, cost = 1, coins = 1e9, price = 0 },
	ctx(cost)
)
check("amelioration : prix serveur, niveau serveur", r.ok and r.level == 2 and r.coins == 0 and r.cost == cost)
r = Actions.handle(s, { action = "upgrade", species = "Buffalo", coins = 1e9 }, ctx(5))
check(
	"amelioration : solde client ignore (solde serveur)",
	r.ok == false and r.reason == "not_enough_coins" and s.habitats.Buffalo.level == 2
)
check(
	"amelioration : espece verrouillee / inconnue",
	Actions.handle(s, { action = "upgrade", species = "Lion" }, ctx(1e9)).reason == "locked"
		and Actions.handle(s, { action = "upgrade", species = { 1 } }, ctx(1e9)).reason == "unknown_species"
)

-- amelioration jusqu'au niveau 9 (plafond passe de 5 a 9), jamais au-dela
do
	local zz = ZooState.new(T0)
	Habitats.unlock(zz, "Zebra")
	local coins = 1e12
	for expected = 2, 9 do
		local rr = Actions.handle(zz, { action = "upgrade", species = "Zebra" }, ctx(coins))
		check(
			"amelioration niveau " .. expected,
			rr.ok and rr.level == expected and zz.habitats.Zebra.level == expected
		)
		coins = rr.coins
	end
	local over = Actions.handle(zz, { action = "upgrade", species = "Zebra" }, ctx(coins))
	check("niveau 9 : plus d'amelioration", over.ok == false and over.reason == "max_level" and over.coins == coins)
end

-- boutique, decoration, plan
r = Actions.handle(s, { action = "buy", item = "tree_acacia", qty = 2 }, ctx(1000))
check("achat : 2 acacias", r.ok and r.coins == 1000 - 180 and s.inventory.tree_acacia == 2)
check("achat : quantite par defaut 1", Actions.handle(s, { action = "buy", item = "lamp" }, ctx(1000)).cost == 70)
check(
	"decorer un habitat",
	Actions.handle(s, { action = "decorate", species = "Buffalo", item = "tree_acacia" }, ctx(0)).ok
		and #s.habitats.Buffalo.decor == 1
)
check(
	"retirer la decoration",
	Actions.handle(s, { action = "undecorate", species = "Buffalo", index = 1 }, ctx(0)).ok
		and #s.habitats.Buffalo.decor == 0
)
r = Actions.handle(s, { action = "place", item = "lamp", x = 10, z = 12, r = 1 }, ctx(0))
check("poser un objet", r.ok and r.uid ~= nil and s.inventory.lamp == 0)
check("deplacer", Actions.handle(s, { action = "move", uid = r.uid, x = 11, z = 12 }, ctx(0)).ok)
check("tourner", Actions.handle(s, { action = "rotate", uid = r.uid }, ctx(0)).ok)
check("supprimer", Actions.handle(s, { action = "remove", uid = r.uid }, ctx(0)).ok and s.inventory.lamp == 1)
check(
	"deplacer : uid texte refuse",
	Actions.handle(s, { action = "move", uid = "1; drop", x = 1, z = 1 }, ctx(0)).ok == false
)
check(
	"poser : coordonnees hostiles refusees",
	Actions.handle(s, { action = "place", item = "lamp", x = 1e308, z = 0 / 0 }, ctx(0)).ok == false
)
check(
	"autoPlace d'une espece non debloquee refuse",
	Actions.handle(s, { action = "autoPlace", species = "Lion" }, ctx(0)).reason == "locked"
)
check("autoPlace global ok", Actions.handle(s, { action = "autoPlace" }, ctx(0)).ok)
-- billet
check("billet : valeur valide", Actions.handle(s, { action = "setTicket", price = 12 }, ctx(0)).ok and s.ticket == 12)
check(
	"billet : valeurs invalides refusees",
	(function()
		for _, p in ipairs({ -1, 51, 1.5, 0 / 0, math.huge, "5", true }) do
			if Actions.handle(s, { action = "setTicket", price = p }, ctx(0)).ok then
				return false
			end
		end
		return s.ticket == 12
	end)()
)
-- proprete
check("nettoyage inutile refuse", Actions.handle(s, { action = "clean" }, ctx(1e9)).reason == "already_clean")
s.clean = 0.2
local cc = Actions.cleanCost(s)
check(
	"nettoyage : pieces insuffisantes",
	Actions.handle(s, { action = "clean" }, ctx(cc - 1)).reason == "not_enough_coins" and s.clean == 0.2
)
r = Actions.handle(s, { action = "clean" }, ctx(cc + 3))
check("nettoyage : cout serveur", r.ok and r.coins == 3 and s.clean == 1)
-- visiteurs + collecte
r = Actions.handle(s, { action = "tick" }, ctx(0, T0 + 3600))
check("tick : visiteurs et caisse", r.ok and r.summary.visitors > 0 and s.cash > 0)
local cash = math.floor(s.cash)
r = Actions.handle(s, { action = "collect", gained = 1e9 }, ctx(50))
check("collecte : seul le serveur compte", r.ok and r.gained == cash and r.coins == 50 + cash)
check("collecte vide = 0", Actions.handle(s, { action = "collect" }, ctx(50)).gained == 0)
-- calendrier
check("calendrier : reclamer le jour 1", Actions.handle(s, { action = "calendarClaim", day = 1 }, ctx(0, T0 + 3600)).ok)
check(
	"calendrier : jour a venir refuse",
	Actions.handle(s, { action = "calendarClaim", day = 20 }, ctx(0, T0 + 3600)).reason == "not_yet"
)
check(
	"calendrier : achat jour 2 en pieces",
	Actions.handle(s, { action = "calendarBuy", day = 2 }, ctx(500, T0 + DAY + 5)).coins == 500 - 88
)
check(
	"calendrier : offre Robux refusee en pieces",
	Actions.handle(s, { action = "calendarBuy", day = 6 }, ctx(1e9, T0 + 8 * DAY)).reason == "robux_only"
)
-- remplacement d'entree
check(
	"remplacer l'entree sans la posseder refuse",
	Actions.handle(s, { action = "swapGate", item = "gate_gold" }, ctx(1e9)).reason == "not_owned"
)
-- vue
local view = Actions.view(s, { now = T0 + 3600, active = 4 })
check(
	"vue : menu, habitats, plan, inventaire, calendrier",
	view.Menu.VisitorsNow == 4
		and view.Habitats.Buffalo.Niveau == 2
		and view.Habitats.Buffalo.Preview ~= nil
		and view.Layout.Size == 20
		and #view.Layout.Items > 0
		and view.Calendar.Entries ~= nil
		and view.Inventory ~= nil
)
check(
	"vue : accessibilite et cout de nettoyage",
	view.Accessibility == 1
		and view.CleanCost > 0
		and view.Habitats.Buffalo.Reachable == true
		and view.Habitats.Buffalo.Placed == true
)
check(
	"vue : copie (modifier la vue ne modifie pas l'etat)",
	(function()
		view.Inventory.lamp = 9999
		return s.inventory.lamp ~= 9999
	end)()
)

-- liste fermee d'actions
check(
	"toutes les actions listees sont gerees",
	(function()
		for _, name in ipairs(Actions.Known) do
			local res = Actions.handle(zoo(), { action = name }, ctx(0))
			if res.reason == "unknown_action" then
				return false
			end
		end
		return true
	end)()
)

print(("zooactions : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
