-- Tests Lune : fusion monotone de sauvegarde (SaveMerge) + scenarios de sauvegarde avec SaveRetry et Profile.
local process = require("@lune/process")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")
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

local mine =
	{ Version = 2, Coins = 50, BestDistance = 300, Discovered = { "Buffalo", "Zebra" }, ZoneUnlocked = { "Savanna" } }

local m = SaveMerge.merge(Profile, mine, nil)
check("rien de stocke : profil assaini ecrit", m ~= nil and m.Coins == 50 and m.Version == 2)

local stored = {
	Version = 2,
	Coins = 999,
	BestDistance = 900,
	Discovered = { "Buffalo", "Tiger" },
	ZoneUnlocked = { "Savanna", "Jungle" },
}
m = SaveMerge.merge(Profile, mine, stored)
check("record conserve (stocke plus grand)", m.BestDistance == 900)
check("pieces de la session courante", m.Coins == 50)
check(
	"decouvertes en union",
	table.find(m.Discovered, "Zebra") ~= nil
		and table.find(m.Discovered, "Tiger") ~= nil
		and table.find(m.Discovered, "Buffalo") ~= nil
)
check("zones en union", table.find(m.ZoneUnlocked, "Jungle") ~= nil)
check("pas de doublon", #m.Discovered == 3)
local ok, reason = Profile.validateTransition(stored, m)
check("transition valide (rien ne regresse)", ok, "")
check("raisons vides", #reason == 0)

local newer = SaveMerge.merge(Profile, mine, { Version = 99, Coins = 5 })
check("version superieure : ecriture annulee", newer == nil)
local _, why = SaveMerge.merge(Profile, mine, { Version = 99 })
check("raison explicite", why == "version_superieure")

local v1 = { Coins = 10, BestDistance = 5000, Discovered = { "Giraffe" }, ZoneUnlocked = { "Savanna" } }
m = SaveMerge.merge(Profile, mine, v1)
check(
	"ancien profil V1 fusionne",
	m.BestDistance == 5000 and table.find(m.Discovered, "Giraffe") ~= nil and m.Version == 2
)

local garbage = SaveMerge.merge(Profile, { Coins = 0 / 0, BestDistance = "x", Discovered = "oops" }, stored)
check(
	"donnees corrompues assainies",
	garbage.Coins == 0 and garbage.BestDistance == 900 and garbage.Discovered[1] == "Buffalo"
)

local big = { Coins = 1e30, BestDistance = 1e30, Discovered = { "Buffalo" }, ZoneUnlocked = { "Savanna" } }
m = SaveMerge.merge(Profile, big, nil)
check("valeurs bornees (anti-triche)", m.Coins <= Profile.MAX_COINS and m.BestDistance <= Profile.MAX_DISTANCE)

local many = {}
for i = 1, 200 do
	table.insert(many, "A" .. i)
end
m = SaveMerge.merge(Profile, { Discovered = many }, { Discovered = many })
check("liste bornee", #m.Discovered <= Profile.MAX_LIST)

-- Scenario : serveur concurrent. Le stockage garde le meilleur des deux ecritures.
local db = { value = nil :: any }
local adapter = {}
function adapter:save(_key, data)
	local merged = SaveMerge.merge(Profile, data, db.value)
	if merged == nil then
		error("refuse")
	end
	db.value = merged
end
SaveRetry.save(
	adapter,
	"k",
	{ Coins = 5, BestDistance = 100, Discovered = { "Buffalo", "Zebra" }, ZoneUnlocked = { "Savanna" } }
)
SaveRetry.save(
	adapter,
	"k",
	{ Coins = 7, BestDistance = 40, Discovered = { "Buffalo", "Tiger" }, ZoneUnlocked = { "Savanna" } }
)
check("ecritures concurrentes : record garde", db.value.BestDistance == 100)
check("ecritures concurrentes : decouvertes cumulees", #db.value.Discovered == 3)
check("derniere valeur de pieces", db.value.Coins == 7)

-- Version future : aucune ecriture ne passe, meme apres reessais
db.value = { Version = 5, Coins = 1 }
local res = SaveRetry.save(adapter, "k", { Coins = 9 }, { attempts = 3 })
check("version future jamais ecrasee", not res.ok and res.gaveUp and db.value.Version == 5 and db.value.Coins == 1)

-- Chargement echoue : statut "failed" => jamais de sauvegarde ensuite (verifie par le statut)
local broken = {}
function broken:load(_key)
	error("503")
end
local lr = SaveRetry.load(broken, "k", { attempts = 2 })
check("chargement echoue signale", lr.status == "failed" and lr.data == nil)

-- Zoo : un habitat deja stocke n'est jamais perdu
do
	local mine = { Coins = 5, Zoo = { version = 1, habitats = { Buffalo = { level = 2, stored = 0, lastTick = 10 } } } }
	local stored = {
		Version = 2,
		Coins = 1,
		Zoo = {
			version = 1,
			habitats = {
				Buffalo = { level = 1, stored = 0, lastTick = 1 },
				Tiger = { level = 1, stored = 0, lastTick = 1 },
			},
		},
	}
	local merged = SaveMerge.merge(Profile, mine, stored)
	check("merge zoo : habitat stocke conserve", merged.Zoo.habitats.Tiger ~= nil)
	check("merge zoo : la session courante l'emporte sur un doublon", merged.Zoo.habitats.Buffalo.level == 2)
	check(
		"merge zoo : sans zoo stocke, rien d'ajoute",
		SaveMerge.merge(Profile, mine, { Version = 2 }).Zoo.habitats.Buffalo.level == 2
	)
	check(
		"merge zoo : session sans zoo reprend le stocke",
		SaveMerge.merge(Profile, { Coins = 1 }, stored).Zoo.habitats.Tiger ~= nil
	)
end

-- Variantes : jamais perdues par une ecriture tardive
do
	local merged = SaveMerge.merge(
		Profile,
		{ Coins = 1, Variants = { "Buffalo_Base", "Tiger_Dore" } },
		{ Version = 2, Variants = { "Buffalo_Base", "Zebra_Royal" } }
	)
	check(
		"merge variantes : union",
		table.find(merged.Variants, "Tiger_Dore") ~= nil and table.find(merged.Variants, "Zebra_Royal") ~= nil
	)
end

-- Champs savane : pieces et especes capturees ne reculent pas, RunMax garde le meilleur
do
	local a = {
		Version = 2,
		Coins = 1,
		CoinsEarned = 500,
		CapturedSpecies = { "Lion" },
		RunMax = { DistinctAnimals = 3, Distance = 900, Swaps = 1 },
	}
	local b = {
		Version = 2,
		Coins = 1,
		CoinsEarned = 300,
		CapturedSpecies = { "Zebra" },
		RunMax = { DistinctAnimals = 5, Distance = 100, Swaps = 0 },
	}
	local m = SaveMerge.merge(Profile, a, b)
	check("fusion : CoinsEarned = max", m.CoinsEarned == 500)
	check(
		"fusion : especes capturees en union",
		table.find(m.CapturedSpecies, "Lion") ~= nil and table.find(m.CapturedSpecies, "Zebra") ~= nil
	)
	check(
		"fusion : RunMax = max champ par champ",
		m.RunMax.DistinctAnimals == 5 and m.RunMax.Distance == 900 and m.RunMax.Swaps == 1
	)
end

print(string.format("savemerge : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
