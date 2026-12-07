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

-- D2 : pieces, Revives, credits de nom en delta depuis le chargement
do
	local base = SaveMerge.baseline({ Coins = 100, Revives = 2, ZooNameCredits = 1 })
	check("baseline", base.Coins == 100 and base.Revives == 2 and base.ZooNameCredits == 1)
	-- l'autre serveur a ajoute 50 pieces et 1 revive ; cette session a depense 30 pieces et 1 revive
	local stored = { Version = 2, Coins = 150, Revives = 3, ZooNameCredits = 1 }
	local mine = { Version = 2, Coins = 70, Revives = 1, ZooNameCredits = 1 }
	local m = SaveMerge.merge(Profile, mine, stored, base)
	check("delta pieces : 150 + (70 - 100) = 120", m.Coins == 120)
	check("delta revives : 3 + (1 - 2) = 2", m.Revives == 2)
	check("delta credits inchange", m.ZooNameCredits == 1)
	-- achat sur l'autre serveur : credit de nom +2 ; session a consomme 1
	m = SaveMerge.merge(
		Profile,
		{ Version = 2, Coins = 100, Revives = 2, ZooNameCredits = 0 },
		{ Version = 2, Coins = 100, Revives = 2, ZooNameCredits = 3 },
		base
	)
	check("credit consomme non ressuscite, achat conserve", m.ZooNameCredits == 2)
	-- plancher a 0
	m = SaveMerge.merge(
		Profile,
		{ Version = 2, Coins = 0, Revives = 0 },
		{ Version = 2, Coins = 10, Revives = 0 },
		base
	)
	check("plancher a zero", m.Coins == 0 and m.Revives == 0)
	-- plafond
	m = SaveMerge.merge(
		Profile,
		{ Version = 2, Coins = 1e12, Revives = 1000 },
		{ Version = 2, Coins = 1e12, Revives = 1000 },
		SaveMerge.baseline({ Coins = 0, Revives = 0 })
	)
	check("plafond respecte", m.Coins <= Profile.MAX_COINS and m.Revives <= 1000)
	-- rien de stocke : valeur de la session
	m = SaveMerge.merge(Profile, mine, nil, base)
	check("sans stocke : session", m.Coins == 70)
	-- sans reference (appel historique) : la session fait foi
	m = SaveMerge.merge(Profile, mine, stored)
	check("sans loaded : session fait foi", m.Coins == 70 and m.Revives == 1)
	-- idempotence apres ecriture : nouvelle reference = ce qui a ete ecrit par la session
	local base2 = SaveMerge.baseline(Profile.sanitize(mine))
	local m2 = SaveMerge.merge(Profile, mine, m, base2)
	check("reecriture sans changement : pas de double comptage", m2.Coins == m.Coins)
	-- stocke corrompu (NaN) traite comme 0
	m = SaveMerge.merge(Profile, mine, { Version = 2, Coins = 0 / 0 }, base)
	check("stocke NaN", m.Coins == 0)
end

-- Marqueur de sauvegarde : un reessai apres un UpdateAsync commit mais rapporte en echec ne rejoue pas le delta
do
	local base = SaveMerge.baseline({ Coins = 100, Revives = 2, ZooNameCredits = 1 })
	local mineP = { Version = 2, Coins = 70, Revives = 1, ZooNameCredits = 1 }
	local db = { value = { Version = 2, Coins = 150, Revives = 3, ZooNameCredits = 1 } :: any }
	local commits, calls = 0, 0
	local adapter2 = {}
	function adapter2:save(_key, data)
		calls += 1
		local merged = SaveMerge.merge(Profile, data, db.value, base, "stamp-A")
		db.value = merged
		commits += 1
		if calls == 1 then
			error("timeout apres commit")
		end
	end
	local r = SaveRetry.save(adapter2, "k", mineP, { attempts = 3 })
	check("retry apres commit : ok au 2e essai", r.ok and r.attempts == 2 and commits == 2)
	check("retry apres commit : delta applique UNE fois (120)", db.value.Coins == 120 and db.value.Revives == 2)
	check("marqueur ecrit dans le stocke", table.find(db.value.SaveStamps, "stamp-A") ~= nil)
	check("marqueur sans doublon", #db.value.SaveStamps == 1)

	-- ecriture intermediaire d'un autre serveur : le marqueur survit (carry-over) et le retry reste idempotent
	local other = SaveMerge.merge(
		Profile,
		{ Version = 2, Coins = 130, Revives = 2 },
		db.value,
		SaveMerge.baseline({ Coins = 120, Revives = 2 }),
		"stamp-B"
	)
	check(
		"autre serveur : marqueurs cumules",
		table.find(other.SaveStamps, "stamp-A") ~= nil and table.find(other.SaveStamps, "stamp-B") ~= nil
	)
	local retry = SaveMerge.merge(Profile, mineP, other, base, "stamp-A")
	check("retry apres ecriture intermediaire : pas de rejeu (130)", retry.Coins == 130 and retry.Revives == 2)

	-- nouvelle sauvegarde (nouveau marqueur) : delta applique normalement
	local fresh = SaveMerge.merge(
		Profile,
		{ Version = 2, Coins = 90, Revives = 2 },
		other,
		SaveMerge.baseline({ Coins = 130, Revives = 2 }),
		"stamp-C"
	)
	check("nouveau marqueur : delta applique (130 + (90-130) = 90)", fresh.Coins == 90)

	-- bornes : liste limitee, valeurs invalides ignorees
	local st = { Version = 2, Coins = 1, SaveStamps = { "a", 5, "b", string.rep("x", 100) } }
	local capped = SaveMerge.merge(Profile, { Coins = 1 }, st, nil, "z")
	check("marqueurs invalides ignores", #capped.SaveStamps == 3 and capped.SaveStamps[3] == "z")
	local manyStamps = {}
	for i = 1, 20 do
		table.insert(manyStamps, "s" .. i)
	end
	capped = SaveMerge.merge(Profile, { Coins = 1 }, { Version = 2, SaveStamps = manyStamps }, nil, "z")
	check(
		"marqueurs bornes a MAX_STAMPS",
		#capped.SaveStamps <= SaveMerge.MAX_STAMPS and capped.SaveStamps[#capped.SaveStamps] == "z"
	)
	check("MAX_STAMPS = 16", SaveMerge.MAX_STAMPS == 16 and #capped.SaveStamps == 16)
	-- sans marqueur : comportement historique inchange
	check(
		"sans marqueur : pas de champ",
		SaveMerge.merge(Profile, mineP, { Version = 2, Coins = 150 }, base).SaveStamps == nil
	)
	-- le profil fusionne reste lisible et valide
	check("migrate tolere SaveStamps", Profile.migrate(db.value) ~= nil)
	check("transition valide avec marqueur", (Profile.validateTransition(db.value, other)))
end

-- M1 : 5 essais echoues apres un commit, puis nouvelle sauvegarde (liste en attente)
do
	local function simulate(committed: boolean)
		local db = { value = { Version = 2, Coins = 100, Revives = 0 } }
		local loadedBase = SaveMerge.baseline({ Coins = 100, Revives = 0 })
		local pending = {}
		local function save(snap, fails: boolean, doCommit: boolean)
			local stamp = "st" .. tostring(math.random(1, 1e9)) .. tostring(os.clock())
			local attempts = fails and 5 or 1
			for _ = 1, attempts do
				local m = SaveMerge.merge(
					Profile,
					snap,
					db.value,
					SaveMerge.resolveLoaded(db.value, pending, loadedBase),
					stamp
				)
				if doCommit then
					db.value = m
				end
			end
			if fails then
				SaveMerge.addPending(pending, stamp, SaveMerge.baseline(snap))
			else
				loadedBase = SaveMerge.baseline(snap)
				pending = {}
			end
		end
		save({ Version = 2, Coins = 150, Revives = 0 }, true, committed) -- +50, 5 echecs
		save({ Version = 2, Coins = 170, Revives = 0 }, false, true) -- +20 supplementaires
		return db.value.Coins, #pending
	end
	local coins, left = simulate(true)
	check("5 echecs apres commit puis sauvegarde : 170, pas de doublement", coins == 170)
	check("liste en attente videe apres succes", left == 0)
	local coins2 = simulate(false)
	check("rien de commite puis sauvegarde : delta normal (100 + 70 = 170)", coins2 == 170)
	local capList = {}
	for i = 1, 20 do
		SaveMerge.addPending(capList, "p" .. i, {})
	end
	check(
		"liste en attente bornee a 8, plus recents gardes",
		#capList == 8 and capList[8].stamp == "p20" and capList[1].stamp == "p13"
	)
	check(
		"resolveLoaded sans marqueur : ancien loaded",
		SaveMerge.resolveLoaded({ SaveStamps = { "x" } }, capList, "L") == "L"
	)
end

print(string.format("savemerge : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
