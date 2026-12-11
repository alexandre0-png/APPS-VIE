-- Tests Lune du lot « Progression par ile » : compteurs par ile (IslandStats), especes rencontrees (Seen) distinctes des
-- captures, migration des anciens profils, fusion entre serveurs, objectifs lus sur l'ile courante.
local process = require("@lune/process")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")
local IslandProgress = require("../src/ReplicatedStorage/WildRush/IslandProgress")
local Objectives = require("../src/ReplicatedStorage/WildRush/Objectives")
local Tables = require("../src/ReplicatedStorage/WildRush/ProgressionTables")
local Catalog = require("../src/ReplicatedStorage/WildRush/Catalog")
local Q = require("../src/StarterPlayer/StarterPlayerScripts/QuestModel")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local function speciesOf(island: string): { string }
	local out = {}
	for _, s in ipairs(Catalog.byIsland(island)) do
		table.insert(out, s.Id)
	end
	return out
end
-- lot 3 « iles » : l'ile suivant la Jungle est Glacier (Montagnes glacees ; Desert est en sommeil)
local SAV, JUN, DES = speciesOf("Savanna"), speciesOf("Jungle"), speciesOf("Glacier")

-- 1. Defaut et assainissement --------------------------------------------------------------------------------------------
local d = Profile.default()
check(
	"defaut : Seen = animal de depart, IslandStats vide",
	#d.Seen == 1 and d.Seen[1] == "Buffalo" and next(d.IslandStats) == nil
)
check("champs serveur uniquement", Profile.SERVER_ONLY.Seen and Profile.SERVER_ONLY.IslandStats)
local bad = Profile.sanitize({
	Version = 2,
	Seen = { "Lion", "Lion", 5, "" },
	IslandStats = {
		Savanna = {
			Explorations = -3,
			Captures = 0 / 0,
			CoinsEarned = math.huge,
			RunMax = { Distance = 5e9, Swaps = "x" },
		},
		[12] = { Explorations = 4 },
		[""] = { Explorations = 4 },
	},
})
check("Seen : sans doublon ni invalide, animal de depart force", #bad.Seen == 2 and table.find(bad.Seen, "Lion") ~= nil)
check(
	"IslandStats : bornes et types",
	bad.IslandStats.Savanna.Explorations == 0
		and bad.IslandStats.Savanna.Captures == 0
		and bad.IslandStats.Savanna.CoinsEarned == Profile.MAX_COINS
		and bad.IslandStats.Savanna.RunMax.Distance == Profile.MAX_DISTANCE
		and bad.IslandStats.Savanna.RunMax.Swaps == 0
		and bad.IslandStats[12] == nil
		and bad.IslandStats[""] == nil
)
local many = {}
for i = 1, 40 do
	many["Ile" .. i] = { Explorations = i }
end
local capped = 0
for _ in pairs(Profile.sanitize({ IslandStats = many }).IslandStats) do
	capped += 1
end
check("IslandStats : 16 iles au plus", capped == Profile.MAX_ISLANDS)
local once = Profile.sanitize({ Explorations = 7, CoinsEarned = 90 })
local twice = Profile.sanitize(once)
check(
	"sanitize idempotent (migration comprise)",
	#Profile.diff(once, twice) == 0 and twice.IslandStats.Savanna.Explorations == 7
)

-- 2. Migration : Savane et Jungle gardent, les autres iles partent de zero --------------------------------------------------
local legacy = {
	Version = 2,
	Explorations = 40,
	Captures = 30,
	CoinsEarned = 12000,
	RunMax = { DistinctAnimals = 8, Distance = 3000, Swaps = 10, Survival = 60, CleanRuns = 3 },
	Discovered = { "Buffalo", "Zebra", JUN[1] },
	CapturedSpecies = { "Zebra" },
	JungleUnlocked = true,
	UnlockedIslands = { "Jungle", "Glacier" },
}
local m = Profile.sanitize(legacy)
check(
	"migration : Savane garde les compteurs globaux",
	m.IslandStats.Savanna.Explorations == 40
		and m.IslandStats.Savanna.CoinsEarned == 12000
		and m.IslandStats.Savanna.RunMax.Distance == 3000
)
check(
	"migration : Jungle (ouverte) garde la progression",
	m.IslandStats.Jungle ~= nil
		and m.IslandStats.Jungle.Explorations == 40
		and m.IslandStats.Jungle.RunMax.CleanRuns == 3
)
check(
	"migration : ile suivante (ouverte) a zero",
	m.IslandStats.Glacier == nil and IslandProgress.read(m, "Glacier").Explorations == 0
)
check(
	"migration : Seen demarre avec Discovered et CapturedSpecies",
	table.find(m.Seen, "Zebra") ~= nil and table.find(m.Seen, JUN[1]) ~= nil
)
check("migration : globaux inchanges", m.Explorations == 40 and m.CoinsEarned == 12000)
local early = Profile.sanitize({ Version = 2, Explorations = 5, JungleUnlocked = false })
check(
	"migration : Jungle fermee reste a zero (aucune avance gratuite)",
	early.IslandStats.Jungle == nil and early.IslandStats.Savanna.Explorations == 5
)
check(
	"migration : version 1 aussi",
	Profile.migrate({ Coins = 3, Explorations = 2 }).IslandStats.Savanna.Explorations == 2
)

-- 3. Pas de progression gratuite sur l'ile suivante ------------------------------------------------------------------------
local desertTable = Tables.Legacy.Glacier
local stDesert = IslandProgress.state(m, "Glacier", false)
check(
	"ile suivante : compteurs a zero malgre une Jungle terminee",
	stDesert.Explorations == 0
		and stDesert.CoinsEarned == 0
		and stDesert.SpeciesDiscovered == 0
		and stDesert.SpeciesCaptured == 0
		and stDesert.RunMax.Distance == 0
)
check(
	"ile suivante : niveau 1 non termine, aucun objectif coche",
	Objectives.islandStatus(desertTable, stDesert).Current == 1
		and not Objectives.levelStatus(desertTable.Levels[1], stDesert).Done
)
local anyDone = false
for _, item in ipairs(Objectives.levelStatus(desertTable.Levels[1], stDesert).Items) do
	if item.Have > 0 then
		anyDone = true
	end
end
check("ile suivante : aucun avancement", not anyDone)
local stJungle = IslandProgress.state(m, "Jungle", false)
check(
	"Jungle : lit SES compteurs (explorations migrees, espece rencontree)",
	stJungle.Explorations == 40 and stJungle.SpeciesDiscovered == 1 and stJungle.SpeciesCaptured == 0
)

-- 4. Rencontrer != capturer -------------------------------------------------------------------------------------------------
local p = Profile.sanitize({})
check("markSeen : espece de l'ile rencontree", IslandProgress.markSeen(p, JUN[2]) == true)
check("markSeen : une seule fois par espece", IslandProgress.markSeen(p, JUN[2]) == false)
check(
	"markSeen : espece inconnue refusee",
	IslandProgress.markSeen(p, "EspeceInconnue") == false and IslandProgress.markSeen(p, 5) == false
)
local sj = IslandProgress.state(p, "Jungle", false)
check(
	"rencontrer ne capture pas",
	sj.SpeciesDiscovered == 1 and sj.SpeciesCaptured == 0 and #p.CapturedSpecies == 0 and #p.Discovered == 1
)
check("rencontrer ne compte pas pour une autre ile", IslandProgress.state(p, "Savanna", false).SpeciesDiscovered == 1) -- Buffalo de depart
IslandProgress.recordCapture(p, "Jungle", JUN[3], 2, 40)
local sj2 = IslandProgress.state(p, "Jungle", false)
check(
	"capturer : capturee ET rencontree",
	sj2.SpeciesCaptured == 1 and sj2.SpeciesDiscovered == 2 and sj2.Captures == 1 and sj2.CoinsEarned == 40
)
check("capturer : ne touche pas l'ile voisine", IslandProgress.state(p, "Savanna", false).Captures == 0)
local full = Profile.sanitize({})
for i = 1, Profile.MAX_LIST + 20 do
	table.insert(full.Seen, "X" .. i)
end
full.Seen = Profile.sanitize({ Seen = full.Seen }).Seen
check(
	"Seen borne a MAX_LIST",
	#full.Seen <= Profile.MAX_LIST and IslandProgress.markSeen(full, JUN[1]) == (#full.Seen < Profile.MAX_LIST)
)
local spec = { Name = JUN[1], X = 0, Z = -30 }
check(
	"portee : 30 m = rencontre, 60 m = trop loin",
	IslandProgress.inSeenRange(0, 0, spec) and not IslandProgress.inSeenRange(0, 0, { Name = "A", X = 0, Z = -60 })
)
check(
	"portee : spec invalide refuse",
	not IslandProgress.inSeenRange(0, 0, {}) and not IslandProgress.inSeenRange(0, 0, nil)
)

-- 5. Compteurs de course par ile ------------------------------------------------------------------------------------------------
local r = Profile.sanitize({})
IslandProgress.recordRunEnd(
	r,
	"Jungle",
	{ Distance = 1200, DistinctAnimals = 4, Swaps = 5, Duration = 50, Revived = false, Coins = 100 }
)
IslandProgress.recordExploration(r, "Jungle")
IslandProgress.recordRunEnd(
	r,
	"Jungle",
	{ Distance = 500, DistinctAnimals = 2, Swaps = 1, Duration = 20, Revived = true, Coins = 10 }
)
IslandProgress.recordExploration(r, "Jungle")
local jr = IslandProgress.read(r, "Jungle")
check(
	"course : meilleurs resultats (maximum) et compteurs",
	jr.Explorations == 2
		and jr.CoinsEarned == 110
		and jr.RunMax.Distance == 1200
		and jr.RunMax.DistinctAnimals == 4
		and jr.RunMax.Swaps == 5
		and jr.RunMax.Survival == 50
		and jr.RunMax.CleanRuns == 1
)
check(
	"course : la Savane n'a rien recu",
	IslandProgress.read(r, "Savanna").Explorations == 0 and r.IslandStats.Savanna == nil
)
check(
	"ile invalide refusee",
	IslandProgress.recordExploration(r, "") == false and IslandProgress.recordExploration(r, 5) == false
)
for i = 1, 30 do
	IslandProgress.recordExploration(r, "Ile" .. i)
end
local nIslands = 0
for _ in pairs(r.IslandStats) do
	nIslands += 1
end
check("trop d'iles : borne a 16", nIslands <= Profile.MAX_ISLANDS)
check("profil ecrit passe par sanitize sans perte", Profile.sanitize(r).IslandStats.Jungle.CoinsEarned == 110)

-- 6. Fusion entre serveurs ----------------------------------------------------------------------------------------------------
local mine = Profile.sanitize({
	Version = 2,
	Seen = { "Buffalo", JUN[1] },
	IslandStats = { Jungle = { Explorations = 5, CoinsEarned = 100, RunMax = { Distance = 900 } } },
})
local stored = Profile.sanitize({
	Version = 2,
	Seen = { "Buffalo", JUN[2], DES[1] },
	IslandStats = {
		Jungle = { Explorations = 3, CoinsEarned = 400, RunMax = { Distance = 1500, CleanRuns = 2 } },
		Glacier = { Explorations = 9 },
	},
})
local merged = SaveMerge.merge(Profile, mine, stored)
check(
	"fusion : maximum par champ et par ile",
	merged.IslandStats.Jungle.Explorations == 5
		and merged.IslandStats.Jungle.CoinsEarned == 400
		and merged.IslandStats.Jungle.RunMax.Distance == 1500
		and merged.IslandStats.Jungle.RunMax.CleanRuns == 2
)
check(
	"fusion : l'ile de l'autre serveur est conservee",
	merged.IslandStats.Glacier ~= nil and merged.IslandStats.Glacier.Explorations == 9
)
check(
	"fusion : Seen = union",
	table.find(merged.Seen, JUN[1]) and table.find(merged.Seen, JUN[2]) and table.find(merged.Seen, DES[1])
)
check(
	"fusion : rien ne recule (session en retard)",
	SaveMerge.merge(Profile, stored, mine).IslandStats.Jungle.Explorations == 5
)
local storedLegacy = { Version = 2, Explorations = 12, JungleUnlocked = true }
local mergedLegacy = SaveMerge.merge(
	Profile,
	Profile.sanitize({ Version = 2, IslandStats = { Savanna = { Explorations = 15 } } }),
	storedLegacy
)
check(
	"fusion : stocke ancien (sans IslandStats) migre puis fusionne",
	mergedLegacy.IslandStats.Savanna.Explorations == 15 and mergedLegacy.IslandStats.Jungle.Explorations == 12
)
check("fusion : sans stocke, profil assaini", SaveMerge.merge(Profile, mine, nil).IslandStats.Jungle.Explorations == 5)
local oldT = Profile.sanitize({ Seen = { "Buffalo", "Zebra" } })
local shrink = Profile.sanitize({ Seen = { "Buffalo" } })
local ok = Profile.validateTransition(oldT, shrink)
check("transition : Seen ne rapetisse pas", ok == false)

-- 7. Objectifs lus sur l'ile courante --------------------------------------------------------------------------------------------
local jungle = Tables.Legacy.Jungle
local pj = Profile.sanitize({})
for _, id in ipairs(JUN) do
	IslandProgress.markSeen(pj, id)
end
check(
	"objectif « decouvrir » : rencontrer suffit, sans capture",
	Objectives.progress({ Kind = "SpeciesDiscovered", Target = 4 }, IslandProgress.state(pj, "Jungle", false)) >= 4
		and select(
				1,
				Objectives.progress({ Kind = "SpeciesCaptured", Target = 3 }, IslandProgress.state(pj, "Jungle", false))
			)
			== 0
)
local lvl1 = Objectives.levelStatus(jungle.Levels[1], IslandProgress.state(pj, "Jungle", false))
check("Jungle niveau 1 : « decouvrir » coche, le reste non", not lvl1.Done)

-- 8. Interface -------------------------------------------------------------------------------------------------------------------
local line = Q.islandSummary({ Explorations = 7, Seen = 5, Captured = 3, SpeciesTotal = 10 })
check(
	"interface : explorations, rencontrees, capturees",
	line:find("7 explorations", 1, true)
		and line:find("5/10 rencontrées", 1, true)
		and line:find("3/10 capturées", 1, true)
)
check(
	"interface : singulier et valeur absente",
	Q.islandSummary({ Explorations = 1 }):find("1 exploration ", 1, true) ~= nil and Q.islandSummary(nil) == ""
)

print(string.format("islandprogress : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
