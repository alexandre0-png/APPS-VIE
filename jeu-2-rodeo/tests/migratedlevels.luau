-- Tests Lune : niveaux marques par la migration (sans versement) distingues des niveaux payes dans « Niveaux validés ».
local process = require("@lune/process")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")
local LevelRewards = require("../src/ReplicatedStorage/WildRush/LevelRewards")
local LevelCrates = require("../src/ReplicatedStorage/WildRush/LevelCrates")
local Tables = require("../src/ReplicatedStorage/WildRush/ProgressionTables")
local MapModel = require("../src/StarterPlayer/StarterPlayerScripts/MapModel")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

check("defaut : LevelMigrated vide", next(Profile.default().LevelMigrated) == nil)

-- 1. Migration : niveaux 1 et 2 de la Savane deja valides sous l'ancienne regle -> marques SANS versement
local data = { Coins = 0 }
local ok = LevelRewards.migrate(data, {
	islands = { "Savanna" },
	legacy = { Savanna = { Levels = { Tables.Islands.Savanna.Levels[1], Tables.Islands.Savanna.Levels[2] } } },
	state = function()
		return {
			Explorations = 99,
			SpeciesCaptured = 99,
			SpeciesDiscovered = 99,
			BossDefeated = false,
			RunMax = { Distance = 600 }, -- tables v95 : niveaux 1-2 de la Savane = courses de 300 et 500 m
			RunCounts = { Distance = { ["300"] = 1, ["500"] = 1 }, Swaps = {} },
			HabitatLevels = { 2 },
			HabitatBySpecies = { Buffalo = 2 }, -- IMPL-HABITATS-NIVEAUX : Savane 2 = habitat Buffle niveau 2 (nomme)
			VariantsDiscovered = 0,
			CoinsEarned = 0,
		}
	end,
	cleared = function()
		return false
	end,
})
check("migration effectuee, aucune piece versee", ok and data.Coins == 0)
check(
	"niveaux migres : valides ET marques migres",
	LevelRewards.isClaimed(data, "Savanna", 1)
		and LevelRewards.isMigrated(data, "Savanna", 1)
		and LevelRewards.isMigrated(data, "Savanna", 2)
		and not LevelRewards.isMigrated(data, "Savanna", 3)
)

-- 2. Niveau paye ensuite : non migre
local paidReward = LevelRewards.claim(data, "Savanna", 3)
check("niveau 3 paye ensuite", paidReward ~= nil and data.Coins == paidReward.Coins)
check("niveau paye : pas marque migre", not LevelRewards.isMigrated(data, "Savanna", 3))
-- mark() sur un niveau deja paye ne le requalifie pas
LevelRewards.mark(data, "Savanna", 3)
check("mark sur niveau paye : reste paye", not LevelRewards.isMigrated(data, "Savanna", 3))

-- 3. Liste : migres sans pieces ni caisse, payes avec
local h = LevelRewards.history(data)
local by = {}
for _, e in ipairs(h) do
	by[e.Level] = e
end
check("liste : 3 niveaux", #h == 3)
check(
	"liste : niveaux migres = Migrated, 0 piece, aucune caisse",
	by[1].Migrated == true and by[1].Coins == 0 and by[1].Crate == nil and by[2].Migrated == true and by[2].Crate == nil
)
check(
	"liste : niveau paye = pieces et caisse, pas migre",
	not by[3].Migrated and by[3].Coins > 0 and by[3].Crate ~= nil
)
-- le niveau 2 aurait donne une caisse Amelioree s'il avait ete paye : la liste migree n'en promet aucune
check(
	"niveau 2 migre : aucune caisse annoncee (alors qu'un niveau 2 paye en aurait une)",
	LevelRewards.reward("Savanna", 2).Crate ~= nil and by[2].Crate == nil
)

-- 4. Texte de l'interface
local line1 = MapModel.historyLine(by[1], LevelCrates.Names)
check(
	"texte migre : « validé (ancienne sauvegarde) », sans pieces ni caisse",
	line1:find("validé (ancienne sauvegarde)", 1, true) ~= nil
		and not line1:find("pièces", 1, true)
		and not line1:find("caisse", 1, true)
)
local line3 = MapModel.historyLine(by[3], LevelCrates.Names)
check("texte paye : pieces et caisse", line3:find("pièces", 1, true) ~= nil and line3:find("caisse", 1, true) ~= nil)

-- 5. Persistance : assainissement, fusion (union), jamais perdu
local clean = Profile.sanitize({
	LevelClaimed = { Savanna = { ["1"] = true, ["2"] = true } },
	LevelMigrated = { Savanna = { ["1"] = true, ["99"] = true, ["x"] = true }, Bad = 5 },
})
check(
	"profil : LevelMigrated assaini",
	clean.LevelMigrated.Savanna["1"] == true
		and clean.LevelMigrated.Savanna["99"] == nil
		and clean.LevelMigrated.Bad == nil
)
local mine =
	Profile.sanitize({ LevelClaimed = { Savanna = { ["1"] = true } }, LevelMigrated = { Savanna = { ["1"] = true } } })
local stored = Profile.sanitize({
	LevelClaimed = { Savanna = { ["1"] = true, ["2"] = true } },
	LevelMigrated = { Savanna = { ["2"] = true } },
})
local merged = SaveMerge.merge(Profile, mine, stored)
check(
	"fusion : union des niveaux migres",
	merged.LevelMigrated.Savanna["1"] == true and merged.LevelMigrated.Savanna["2"] == true
)
check(
	"fusion : sans LevelMigrated nulle part = vide",
	next(SaveMerge.merge(Profile, Profile.sanitize({}), Profile.sanitize({})).LevelMigrated) == nil
)

print(string.format("migratedlevels : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
