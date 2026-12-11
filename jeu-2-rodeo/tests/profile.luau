local Profile = require("../src/ReplicatedStorage/WildRush/Profile")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local function eq(a: any, b: any): boolean
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b
	end
	for k, v in pairs(a) do
		if not eq(v, b[k]) then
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

-- default
local d = Profile.default()
check(
	"default version",
	d.Version == 2 and d.Coins == 0 and d.Discovered[1] == "Buffalo" and d.ZoneUnlocked[1] == "Savanna"
)

-- migration v1 -> v2 sans perte
local v1 =
	{ Coins = 250, Discovered = { "Buffalo", "Zebra" }, BestDistance = 1234, ZoneUnlocked = { "Savanna", "Canyon" } }
local m, st = Profile.migrate(v1)
check("v1 statut", st == "migrated")
check("v1 version", m.Version == 2)
check("v1 coins", m.Coins == 250)
check("v1 distance", m.BestDistance == 1234)
check("v1 discovered", eq(m.Discovered, { "Buffalo", "Zebra" }))
check("v1 zones", eq(m.ZoneUnlocked, { "Savanna", "Canyon" }))
check("entrée non modifiée", v1.Version == nil and #v1.Discovered == 2)

-- double migration identique
local m2, st2 = Profile.migrate(m)
check("double migration statut", st2 == "current")
check("double migration égale", eq(m, m2))
check("sanitize idempotent", eq(Profile.sanitize(m), m))

-- ne réinitialise jamais un champ valide : champs partiels
local p = Profile.migrate({ Coins = 77 })
check("partiel : coins gardés", p.Coins == 77)
check("partiel : défauts ailleurs", p.BestDistance == 0 and p.ZoneUnlocked[1] == "Savanna")

-- valeurs négatives, NaN, inf, texte
local bad = Profile.sanitize({ Coins = -5, BestDistance = 0 / 0, Discovered = "x", ZoneUnlocked = 12 })
check("négatif -> 0", bad.Coins == 0)
check("NaN -> 0", bad.BestDistance == 0)
check("liste invalide -> défaut", eq(bad.Discovered, { "Buffalo" }) and eq(bad.ZoneUnlocked, { "Savanna" }))
check("-inf -> 0", Profile.sanitize({ Coins = -math.huge }).Coins == 0)
check("texte -> 0", Profile.sanitize({ Coins = "999" }).Coins == 0)

-- hors bornes
check("inf borné", Profile.sanitize({ Coins = math.huge }).Coins == Profile.MAX_COINS)
check("énorme borné", Profile.sanitize({ Coins = 1e30 }).Coins == Profile.MAX_COINS)
check("distance bornée", Profile.sanitize({ BestDistance = 1e30 }).BestDistance == Profile.MAX_DISTANCE)
check("décimal -> entier", Profile.sanitize({ Coins = 10.9 }).Coins == 10)

-- listes sans doublons, types mixtes
local l = Profile.sanitize({ Discovered = { "Zebra", "Zebra", 5, "", "Buffalo", "Zebra" } })
check("doublons retirés", eq(l.Discovered, { "Zebra", "Buffalo" }))
local big = {}
for i = 1, 200 do
	big[i] = "A" .. i
end
check("liste bornée", #Profile.sanitize({ Discovered = big }).Discovered <= Profile.MAX_LIST)
check("starter forcé", Profile.sanitize({ ZoneUnlocked = { "Canyon" } }).ZoneUnlocked[1] == "Savanna")

-- version future non écrasée
local fut = { Version = 3, Coins = 5, NewField = { a = 1 } }
local fm, fst = Profile.migrate(fut)
check("future statut", fst == "future")
check("future intacte", eq(fm, fut) and fm.NewField.a == 1)
check("future non sauvegardable", not Profile.canSave(fst))
check("current sauvegardable", Profile.canSave("current") and Profile.canSave("migrated") and Profile.canSave("new"))

-- nil / invalide
check("nil -> new", select(2, Profile.migrate(nil)) == "new")
check("version texte -> migrated", select(2, Profile.migrate({ Version = "x", Coins = 3 })) == "migrated")

-- diff / transitions
local a = Profile.default()
local b = Profile.default()
b.Coins = 10
b.Discovered = { "Buffalo", "Zebra" }
check("diff", eq(Profile.diff(a, b), { "Coins", "Discovered" }))
check("diff vide", #Profile.diff(a, Profile.default()) == 0)
check(
	"client interdit",
	eq(Profile.clientForbiddenFields({ Coins = 9999, foo = 1, BestDistance = 1 }), { "BestDistance", "Coins" })
)
check("client ok", #Profile.clientForbiddenFields({ foo = 1 }) == 0)
check("transition valide", (Profile.validateTransition(a, b)))
local shrink = Profile.default()
shrink.Discovered = {}
check("transition rétrécit", not (Profile.validateTransition(b, shrink)))
local lower = Profile.default()
lower.BestDistance = 5
local hi = Profile.default()
hi.BestDistance = 50
check("distance en baisse refusée", not (Profile.validateTransition(hi, lower)))
local nanc = Profile.default()
nanc.Coins = 0 / 0
check("coins NaN refusé", not (Profile.validateTransition(a, nanc)))

-- Champs Gems / Zoo / Missions (branchement Zoo, Missions, Economy)
local withBlobs = Profile.sanitize({
	Coins = 5,
	Gems = 7.9,
	Zoo = { version = 1, habitats = { Buffalo = { level = 2, stored = 3, lastTick = 100 } } },
	Missions = { version = 1, dayKey = 5, daily = { "d_distance" }, progress = { d_distance = 10 }, claimed = {} },
})
check(
	"Gems : converti en pieces (D5, 1 gemme = 100 pieces), solde remis a 0",
	withBlobs.Gems == 0 and withBlobs.Coins == 5 + 7 * 100
)
check("Zoo conservé", withBlobs.Zoo ~= nil and withBlobs.Zoo.habitats.Buffalo.level == 2)
check("Missions conservées", withBlobs.Missions ~= nil and withBlobs.Missions.progress.d_distance == 10)
check(
	"Gems négatifs/NaN => 0",
	Profile.sanitize({ Gems = -5 }).Gems == 0 and Profile.sanitize({ Gems = 0 / 0 }).Gems == 0
)
check(
	"Gems +inf => plafond converti, jamais au-dela de MAX_COINS",
	Profile.sanitize({ Gems = math.huge }).Coins == Profile.MAX_GEMS * 100
		and Profile.sanitize({ Coins = Profile.MAX_COINS, Gems = 5 }).Coins == Profile.MAX_COINS
)
check(
	"conversion idempotente (deux assainissements = un seul credit)",
	Profile.sanitize(Profile.sanitize({ Coins = 1, Gems = 3 })).Coins == 301
)
check(
	"nouveau profil : GemsConverted et 0 gemme",
	Profile.default().GemsConverted == true and Profile.default().Gems == 0
)
check("Zoo non table ignoré", Profile.sanitize({ Zoo = "x", Missions = 5 }).Zoo == nil)
local hostile = Profile.sanitize({ Zoo = { a = 0 / 0, b = math.huge, c = function() end, d = { { { { { 1 } } } } } } })
check(
	"blob : NaN/inf/fonction retirés, profondeur bornée",
	hostile.Zoo.a == nil and hostile.Zoo.b == nil and hostile.Zoo.c == nil and hostile.Zoo.d[1][1] == nil
)
local big = {}
for i = 1, 500 do
	big["k" .. i] = i
end
local n = 0
for _ in pairs(Profile.sanitize({ Zoo = big }).Zoo) do
	n += 1
end
check("blob : nombre de clés borné", n <= Profile.BLOB_MAX_KEYS)
check("blob : idempotent", eq(Profile.sanitize(withBlobs), withBlobs))
check(
	"diff voit Gems/Zoo/Missions",
	#Profile.diff({ Gems = 0 }, { Gems = 1 }) == 1 and Profile.SERVER_ONLY.Zoo and Profile.SERVER_ONLY.Missions
)
check(
	"Gems hors bornes refusés",
	not (
			Profile.validateTransition(
				{ Version = 2, Coins = 0, BestDistance = 0, Discovered = {}, ZoneUnlocked = {} },
				{ Version = 2, Coins = 0, BestDistance = 0, Gems = -1, Discovered = {}, ZoneUnlocked = {} }
			)
		)
)

-- Variantes : liste bornee, base obligatoire, migration depuis les profils sans Variants
local nv = Profile.sanitize({ Discovered = { "Buffalo", "Zebra" } })
check(
	"migration : une variante de base par espece decouverte",
	table.find(nv.Variants, "Buffalo_Base") ~= nil and table.find(nv.Variants, "Zebra_Base") ~= nil
)
check("default : Variants = Buffalo_Base", Profile.default().Variants[1] == "Buffalo_Base")
local keep = Profile.sanitize({ Variants = { "Tiger_Dore", "Tiger_Dore", 5, "", "Buffalo_Base" } })
check(
	"Variants : doublons et invalides retires",
	table.find(keep.Variants, "Buffalo_Base") ~= nil
		and table.find(keep.Variants, "Tiger_Dore") ~= nil
		and #keep.Variants == 2
)
local many = {}
for i = 1, 300 do
	many[i] = "V" .. i
end
check("Variants : liste bornee a MAX_VARIANTS", #Profile.sanitize({ Variants = many }).Variants <= Profile.MAX_VARIANTS)
check("Variants : idempotent", eq(Profile.sanitize(keep), keep))
check("transition : une variante perdue est refusee", not (Profile.validateTransition({
	Version = 2,
	Coins = 0,
	BestDistance = 0,
	Discovered = {},
	ZoneUnlocked = {},
	Variants = { "Buffalo_Base", "Tiger_Dore" },
}, {
	Version = 2,
	Coins = 0,
	BestDistance = 0,
	Discovered = {},
	ZoneUnlocked = {},
	Variants = { "Buffalo_Base" },
})))

-- Champs savane (additifs, version 2 conservee) : valeurs par defaut, assainissement, anciennes sauvegardes
do
	local d = Profile.default()
	check(
		"savane : defauts CoinsEarned 0, CapturedSpecies vide, RunMax a zero",
		d.CoinsEarned == 0 and #d.CapturedSpecies == 0 and d.RunMax.DistinctAnimals == 0 and d.RunMax.Distance == 0
	)
	local old = Profile.sanitize({ Version = 2, Coins = 5, Discovered = { "Buffalo" } })
	check(
		"ancienne sauvegarde : champs ajoutes par defaut",
		old.CoinsEarned == 0 and #old.CapturedSpecies == 0 and old.RunMax.Swaps == 0
	)
	local bad = Profile.sanitize({
		Version = 2,
		CoinsEarned = -4,
		CapturedSpecies = { "Lion", "Lion", 5, "" },
		RunMax = { DistinctAnimals = -2, Distance = 900, Swaps = "x" },
	})
	check("CoinsEarned negatif ramene a zero", bad.CoinsEarned == 0)
	check(
		"CapturedSpecies : sans doublon ni valeur invalide, sans espece de secours",
		#bad.CapturedSpecies == 1 and bad.CapturedSpecies[1] == "Lion"
	)
	check(
		"RunMax : bornes et types",
		bad.RunMax.DistinctAnimals == 0 and bad.RunMax.Distance == 900 and bad.RunMax.Swaps == 0
	)
end

print(("profile : %d OK, %d échec(s)"):format(passed, failed))
if failed > 0 then
	error("tests profile en échec")
end
