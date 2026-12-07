-- Tests Lune : ZooSave (sauvegarde versionnee, donnees corrompues ou hostiles, migration, fusion monotone) et SaveRetry/DataStore simule.
local process = require("@lune/process")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")
local Layout = require("../src/ReplicatedStorage/WildRush/ZooLayout")
local Visitors = require("../src/ReplicatedStorage/WildRush/Visitors")
local Calendar = require("../src/ReplicatedStorage/WildRush/ZooCalendar")
local Shop = require("../src/ReplicatedStorage/WildRush/ZooShop")
local ZooSave = require("../src/ReplicatedStorage/WildRush/ZooSave")
local ZooStats = require("../src/ReplicatedStorage/WildRush/ZooStats")
local SaveRetry = require("../src/ReplicatedStorage/WildRush/SaveRetry")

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
local T0 = DAY * 300

-- un zoo "riche" : habitats, niveaux, decor, plan, inventaire, visiteurs, calendrier
local function rich()
	local s = ZooState.new(T0)
	for _, id in ipairs({ "Buffalo", "Zebra", "Lion", "Gorilla", "Tiger" }) do
		Habitats.unlock(s, id)
	end
	s.habitats.Lion.level = 4
	s.inventory.tree_acacia = 3
	s.inventory.fountain = 1
	s.inventory.lamp = 2
	Habitats.addDecor(s, "Lion", "tree_acacia")
	Layout.autoPlaceAll(s)
	Layout.place(s, "fountain", 15, 12, 0)
	s.ticket = 9
	Calendar.claim(s, 1, T0)
	Visitors.advance(s, T0 + 7200, ZooState.rng(5))
	s.inventory.lamp = 2
	return s
end

local function sameJson(a, b)
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b
	end
	for k, v in pairs(a) do
		if not sameJson(v, b[k]) then
			return false
		end
	end
	for k in pairs(b) do
		if a[k] == nil then
			return false
		end
	end
	return true
end

-- NIVEAUX 6 A 9 ----------------------------------------------------------------------------------------------
do
	local hi = ZooState.new(T0)
	for i, id in ipairs({ "Buffalo", "Zebra", "Lion", "Gorilla", "Tiger" }) do
		Habitats.unlock(hi, id)
		hi.habitats[id].level = ({ 1, 5, 6, 8, 9 })[i]
	end
	local round, st = ZooSave.deserialize(ZooSave.serialize(hi), T0)
	check(
		"niveaux 1, 5, 6, 8, 9 : aller-retour exact",
		st == "current"
			and round.habitats.Buffalo.level == 1
			and round.habitats.Zebra.level == 5
			and round.habitats.Lion.level == 6
			and round.habitats.Gorilla.level == 8
			and round.habitats.Tiger.level == 9
	)
	local clamped = ZooSave.deserialize({ habitats = { Lion = { level = 10 }, Zebra = { level = 7.9 } } }, T0)
	check(
		"niveau 10 ramene a 9, niveau fractionnaire tronque",
		clamped.habitats.Lion.level == 9 and clamped.habitats.Zebra.level == 7
	)
	local merged = ZooSave.merge(round, ZooSave.serialize(hi), T0)
	check("fusion : niveaux 6 a 9 conserves", merged.habitats.Tiger.level == 9 and merged.habitats.Lion.level == 6)
end

-- ALLER-RETOUR ---------------------------------------------------------------------------------------------
local s = rich()
local saved = ZooSave.serialize(s)
check("version ecrite", saved.version == ZooSave.VERSION)
local back, status = ZooSave.deserialize(saved, T0 + 7200)
check("statut courant", status == "current" and ZooSave.canSave(status))
check(
	"habitats et niveaux conserves",
	back.habitats.Lion.level == 4 and back.habitats.Buffalo ~= nil and #back.habitats.Lion.decor == 1
)
check(
	"plan conserve (meme nombre d'objets, enclos et fontaine)",
	#back.layout.items == #s.layout.items and Layout.penOf(back, "Lion") ~= nil
)
check("inventaire conserve", back.inventory.lamp == 2 and (back.inventory.fountain or 0) == (s.inventory.fountain or 0))
check(
	"reglages et caisse conserves",
	back.ticket == 9
		and math.abs(back.cash - s.cash) < 1e-6
		and back.reputation == s.reputation
		and back.clean == s.clean
)
check("historique conserve", back.stats.totals.visitors == s.stats.totals.visitors and next(back.stats.days) ~= nil)
check("calendrier conserve", back.calendar.claimed["1"] == true and back.calendar.cycle == 1)
check("accessibilite identique apres rechargement", Layout.accessibility(back) == Layout.accessibility(s))
check(
	"serialize idempotent",
	sameJson(ZooSave.serialize(back), ZooSave.serialize((ZooSave.deserialize(ZooSave.serialize(back), T0 + 7200))))
)

-- DONNEES INVALIDES OU HOSTILES -----------------------------------------------------------------------------
local _, st = ZooSave.deserialize(nil, T0)
check("nil = nouveau", st == "new")
check(
	"chaine/nombre = nouveau",
	select(2, ZooSave.deserialize("x", T0)) == "new" and select(2, ZooSave.deserialize(42, T0)) == "new"
)
local fut, fst = ZooSave.deserialize({ version = 99, habitats = { Lion = { level = 5 } } }, T0)
check(
	"version future : non sauvegardable, rien lu",
	fst == "future" and not ZooSave.canSave(fst) and next(fut.habitats) == nil
)
local old, ost = ZooSave.deserialize({ habitats = { Lion = { level = 2 } } }, T0)
check("sans version : migration tolerante", ost == "migrated" and old.habitats.Lion.level == 2)
local bad = ZooSave.deserialize({
	version = 1,
	habitats = {
		Lion = { level = 99, decor = { "tree_acacia", "lamp", "ghost", 5 }, style = "<script>" },
		Dragonne = { level = 3 },
		Zebra = { level = 0 / 0 },
		Tiger = { level = -4 },
		Buffalo = "oups",
	},
	inventory = { lamp = 1e12, ghost = 5, bench = -3, path_basic = 9, fountain = 0 / 0, [5] = 1 },
	cash = -50,
	clean = 7,
	reputation = 1e9,
	ticket = 9999,
	lastTick = T0 + 1e6,
	calendar = { start = T0 + 1e9, cycle = -3, claimed = { ["1"] = true, ["77"] = true, x = true }, bought = "no" },
	robuxGrants = { r1 = "deco_floor_gold", r2 = "fake_product", [""] = "deco_gate_gold" },
	stats = {
		days = { ["5"] = { visitors = 0 / 0, revenue = -9, visits = { Lion = 2, Fantome = 99 } } },
		totals = { visitors = "a" },
	},
}, T0)
check(
	"niveau hors bornes ramene dans [1,9] (plafond passe de 5 a 9)",
	bad.habitats.Lion.level == 9 and bad.habitats.Zebra.level == 1 and bad.habitats.Tiger.level == 1
)
check("espece inconnue et entree non-table ignorees", bad.habitats.Dragonne == nil and bad.habitats.Buffalo == nil)
check(
	"decor invalide filtre, style inconnu ramene a la valeur par defaut",
	#bad.habitats.Lion.decor == 1 and bad.habitats.Lion.style == "safari"
)
check(
	"inventaire borne, objets inconnus/illimites/negatifs ignores",
	bad.inventory.lamp == ZooState.MAX_COUNT
		and bad.inventory.ghost == nil
		and bad.inventory.bench == nil
		and bad.inventory.path_basic == nil
		and bad.inventory.fountain == nil
)
check(
	"caisse, proprete, reputation, billet bornes",
	bad.cash == 0 and bad.clean == 1 and bad.reputation == 100 and bad.ticket == ZooState.TICKET_MAX
)
check("lastTick jamais dans le futur", bad.lastTick == T0)
check(
	"calendrier : debut dans le futur ramene a maintenant, cycle >= 1, jours valides seulement",
	bad.calendar.start == T0
		and bad.calendar.cycle == 1
		and bad.calendar.claimed["1"]
		and bad.calendar.claimed["77"] == nil
		and next(bad.calendar.bought) == nil
)
check(
	"recus Robux : produits connus seulement",
	bad.robuxGrants.r1 == "deco_floor_gold" and bad.robuxGrants.r2 == nil and bad.robuxGrants[""] == nil
)
check(
	"stats nettoyees (NaN, negatifs, especes inconnues)",
	(function()
		local d = bad.stats.days["5"]
		return d ~= nil
			and d.visitors == 0
			and d.revenue == 0
			and d.visits.Lion == 2
			and d.visits.Fantome == nil
			and bad.stats.totals.visitors == 0
	end)()
)
check("entree toujours presente apres chargement", Layout.findGate(bad) ~= nil)

-- plan hostile : collisions, hors grille, doublons, objets inconnus
local hostile = ZooSave.deserialize({
	version = 1,
	habitats = { Lion = { level = 1 } },
	inventory = {},
	layout = {
		nextUid = 0 / 0,
		items = {
			{ uid = 1, id = "gate_basic", x = 0, z = 4, r = 0 },
			{ uid = 2, id = "gate_gold", x = 10, z = 10, r = 0 }, -- deuxieme entree
			{ uid = 3, id = "lamp", x = 5, z = 5, r = 0 },
			{ uid = 4, id = "lamp", x = 5, z = 5, r = 0 }, -- collision
			{ uid = 5, id = "lamp", x = 500, z = 5, r = 0 }, -- hors grille
			{ uid = 6, id = "lamp", x = 1.5, z = 5, r = 0 }, -- case fractionnaire
			{ uid = 7, id = "ghost", x = 7, z = 7, r = 0 },
			{ uid = 8, id = "pen", x = 8, z = 1, r = 0, species = "Lion" },
			{ uid = 9, id = "pen", x = 12, z = 1, r = 0, species = "Lion" }, -- deuxieme enclos de l'espece
			{ uid = 10, id = "pen", x = 12, z = 8, r = 0, species = "Zebra" }, -- habitat non debloque
			{ uid = 11, id = "tree_acacia", x = 9, z = 9, r = 0 }, -- decor d'habitat sur la grille
			"junk",
		},
	},
}, T0)
local kinds = {}
for _, it in ipairs(hostile.layout.items) do
	kinds[it.id] = (kinds[it.id] or 0) + 1
end
check(
	"plan hostile : une entree, une lampe, un enclos Lion, rien d'autre",
	kinds.gate_basic == 1
		and kinds.gate_gold == nil
		and kinds.lamp == 1
		and kinds.pen == 1
		and kinds.ghost == nil
		and kinds.tree_acacia == nil
		and #hostile.layout.items == 3
)
check(
	"plan hostile : les lampes refusees sont rendues a l'inventaire (rien n'est perdu)",
	hostile.inventory.lamp == 3 and hostile.inventory.gate_gold == 1
)
check(
	"plan hostile : uid uniques",
	(function()
		local seen = {}
		for _, it in ipairs(hostile.layout.items) do
			if seen[it.uid] then
				return false
			end
			seen[it.uid] = true
		end
		return hostile.layout.nextUid > 8
	end)()
)

-- taille de sauvegarde raisonnable (104 especes, plan plein, 30 jours d'historique)
local big = ZooState.new(T0)
for _, sp in ipairs(ZooData.Species) do
	Habitats.unlock(big, sp.Id)
end
Layout.autoPlaceAll(big)
for d = 1, 30 do
	for _, sp in ipairs(ZooData.Species) do
		big.stats.days[tostring(T0 / DAY - d)] = big.stats.days[tostring(T0 / DAY - d)]
			or {
				visitors = 1,
				revenue = 1,
				expenses = 1,
				tickets = 1,
				stops = 1,
				shops = 1,
				satSum = 1,
				satN = 1,
				visits = {},
			}
		big.stats.days[tostring(T0 / DAY - d)].visits[sp.Id] = d
	end
end
local text = 0
local function size(v)
	if type(v) == "table" then
		for k, x in pairs(v) do
			text += #tostring(k) + 2
			size(x)
		end
	else
		text += #tostring(v) + 1
	end
end
size(ZooSave.serialize(big))
check("sauvegarde pleine bien sous la limite DataStore (4 Mo)", text < 400000)
local bigBack = ZooSave.deserialize(ZooSave.serialize(big), T0)
check(
	"104 habitats et 104 enclos retrouves",
	(function()
		local n = 0
		for _ in pairs(bigBack.habitats) do
			n += 1
		end
		return n == #ZooData.Species and Layout.accessibility(bigBack) == 1
	end)()
)

-- MIGRATION DE L'ANCIEN ZOO ----------------------------------------------------------------------------------
local m = ZooState.new(T0)
local moved = ZooSave.migrateLegacy(m, {
	version = 1,
	habitats = {
		Buffalo = { level = 3, stored = 120.7, lastTick = 5 },
		Tiger = { level = 2, stored = 10 },
		Dragonne = { level = 3 },
		Zebra = "x",
	},
})
check(
	"migration : habitats et niveaux conserves",
	moved == 2 and m.habitats.Buffalo.level == 3 and m.habitats.Tiger.level == 2 and m.habitats.Dragonne == nil
)
check("migration : revenu passif verse a la caisse", m.cash == 130)
check(
	"migration : donnees invalides sans effet",
	ZooSave.migrateLegacy(ZooState.new(T0), nil) == 0 and ZooSave.migrateLegacy(ZooState.new(T0), { habitats = 5 }) == 0
)
local m2 = ZooState.new(T0)
Habitats.unlock(m2, "Buffalo")
m2.habitats.Buffalo.level = 5
ZooSave.migrateLegacy(m2, { habitats = { Buffalo = { level = 2, stored = 0 } } })
check("migration : ne baisse jamais un niveau", m2.habitats.Buffalo.level == 5)

-- FUSION MONOTONE (ecriture tardive / autre serveur) ------------------------------------------------------------------
local mine = ZooState.new(T0)
Habitats.unlock(mine, "Buffalo")
local theirs = ZooState.new(T0)
Habitats.unlock(theirs, "Buffalo")
Habitats.unlock(theirs, "Lion")
theirs.habitats.Buffalo.level = 4
theirs.inventory.fountain = 2
theirs.robuxGrants.rcpt = "deco_gate_gold"
theirs.inventory.gate_gold = 1
local mergedRaw, why = ZooSave.merge(mine, ZooSave.serialize(theirs), T0)
local merged = ZooSave.deserialize(mergedRaw, T0)
check(
	"fusion : habitat et niveau du stockage jamais perdus",
	why == nil and merged.habitats.Lion ~= nil and merged.habitats.Buffalo.level == 4
)
check(
	"fusion : objets possedes jamais perdus",
	merged.inventory.fountain == 2 and merged.inventory.gate_gold == 1 and merged.robuxGrants.rcpt == "deco_gate_gold"
)
-- un objet pose (donc plus dans l'inventaire) n'est pas duplique par la fusion
local placedMine = ZooState.new(T0)
Habitats.unlock(placedMine, "Buffalo")
Layout.ensureDefault(placedMine)
placedMine.inventory.lamp = 1
Layout.place(placedMine, "lamp", 10, 10, 0)
local placedStored = ZooSave.serialize(placedMine)
local mergedPlaced = ZooSave.deserialize(select(1, ZooSave.merge(placedMine, placedStored, T0)), T0)
local lamps = (mergedPlaced.inventory.lamp or 0)
for _, it in ipairs(mergedPlaced.layout.items) do
	if it.id == "lamp" then
		lamps += 1
	end
end
check("fusion : un objet pose n'est pas duplique", lamps == 1)
check(
	"fusion : version future du stockage = ecriture annulee",
	select(2, ZooSave.merge(mine, { version = 50 }, T0)) == "version_superieure"
)
check("fusion avec rien en stock = sauvegarde simple", select(1, ZooSave.merge(mine, nil, T0)) ~= nil)
-- historique : maximum
local ha, hb = ZooState.new(T0), ZooState.new(T0)
ZooStats.record(ha, 100, { visitors = 5, revenue = 50 })
ZooStats.record(hb, 100, { visitors = 9, revenue = 20 })
ZooStats.record(hb, 99, { visitors = 3 })
local mh = ZooSave.deserialize(ZooSave.merge(ha, ZooSave.serialize(hb), T0 + 100 * DAY), T0 + 100 * DAY)
check(
	"fusion : historique = maximum par jour",
	mh.stats.days["100"].visitors == 9 and mh.stats.days["100"].revenue == 50 and mh.stats.days["99"].visitors == 3
)
-- calendrier
local ca, cb = ZooState.new(T0), ZooState.new(T0)
ca.calendar.claimed["1"] = true
cb.calendar.claimed["2"] = true
local mc = ZooSave.deserialize(ZooSave.merge(ca, ZooSave.serialize(cb), T0), T0)
check("fusion : reclamations du meme cycle reunies", mc.calendar.claimed["1"] and mc.calendar.claimed["2"])
cb.calendar.cycle = 3
local mc2 = ZooSave.deserialize(ZooSave.merge(ca, ZooSave.serialize(cb), T0), T0)
check("fusion : cycle le plus avance retenu", mc2.calendar.cycle == 3 and mc2.calendar.claimed["1"] == nil)

-- DATASTORE SIMULE : reessais et erreurs (SaveRetry) ----------------------------------------------------------------
local db, failures = {}, 0
local store = {
	save = function(_, key, data)
		if failures > 0 then
			failures -= 1
			error("DataStore indisponible")
		end
		db[key] = ZooSave.serialize((ZooSave.deserialize(data, T0 + 99999)))
	end,
	load = function(_, key)
		if failures > 0 then
			failures -= 1
			error("lecture impossible")
		end
		return db[key]
	end,
}
local waits = {}
local opts = {
	attempts = 5,
	wait = function(sec)
		table.insert(waits, sec)
	end,
}
failures = 2
local sres = SaveRetry.save(store, "Zoo_1", ZooSave.serialize(s), opts)
check(
	"sauvegarde : reussit apres 2 echecs, delais croissants",
	sres.ok and sres.attempts == 3 and #waits == 2 and waits[2] > waits[1]
)
failures = 99
local fres = SaveRetry.save(store, "Zoo_2", ZooSave.serialize(s), { attempts = 3, wait = function() end })
check("sauvegarde : echec definitif signale, aucune ecriture", fres.gaveUp and not fres.ok and db.Zoo_2 == nil)
failures = 1
local lres = SaveRetry.load(store, "Zoo_1", opts)
check("chargement : reessai puis donnees", lres.status == "ok" and lres.data.habitats.Lion ~= nil)
failures = 99
local lfail = SaveRetry.load(store, "Zoo_1", { attempts = 2, wait = function() end })
check(
	"chargement echoue : statut failed (a ne JAMAIS sauvegarder ensuite)",
	lfail.status == "failed" and lfail.data == nil
)
failures = 0
check("nouveau joueur : statut empty", SaveRetry.load(store, "Zoo_nouveau", opts).status == "empty")

print(("zoosave : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
