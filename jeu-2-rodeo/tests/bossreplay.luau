-- D4 : plafond quotidien des victoires rejouees remunerees (LionBoss) + nettoyage et fusion du compteur (Profile, SaveMerge).
local process = require("@lune/process")
local LionBoss = require("../src/ReplicatedStorage/WildRush/LionBoss")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local DAY = 20000
local function winData()
	-- Premier boss deja vaincu : toute victoire suivante est une rejouee.
	return { Coins = 0, Trophies = { "LionAncestral" }, ExclusiveAnimals = { "LionAncestral" } }
end
local rewardCoins = LionBoss.BOSSES.LionAncestral.Reward.Coins

local data = winData()
for i = 1, LionBoss.MAX_REPLAYS_PER_DAY do
	LionBoss.applyVictory(data, nil, "LionAncestral", DAY)
end
check(
	"3 rejouees remunerees dans la journee (lot 4)",
	LionBoss.MAX_REPLAYS_PER_DAY == 3 and data.Coins == rewardCoins * 3 and data.BossReplay.Count == 3
)
local before = data.Coins
LionBoss.applyVictory(data, nil, "LionAncestral", DAY)
check("4e rejouee du jour : pas de pieces", data.Coins == before and data.BossReplay.Count == 3)
LionBoss.applyVictory(data, nil, "LionAncestral", DAY + 1)
check(
	"lendemain : compteur remis a zero et remunere",
	data.Coins == before + rewardCoins and data.BossReplay.Day == DAY + 1 and data.BossReplay.Count == 1
)

local fresh = { Coins = 0 }
LionBoss.applyVictory(fresh, nil, "LionAncestral", DAY)
check(
	"premiere victoire du boss final : non comptee (recompense = niveau 5)",
	fresh.Coins == 0 and fresh.BossReplay.Count == 0
)
local mini = { Coins = 0 }
LionBoss.applyVictory(mini, nil, "BuffleAlpha", DAY)
check(
	"premiere victoire d'un defi facultatif : remuneree et non comptee",
	mini.Coins == 300 and mini.BossReplay.Count == 0
)

local clean = Profile.sanitize({ Coins = 0, BossReplay = { Day = 19000.7, Count = 999999 } })
check("profil : compteur nettoye (entier, borne)", clean.BossReplay.Day == 19000 and clean.BossReplay.Count == 1000)
local bad = Profile.sanitize({ Coins = 0, BossReplay = "nope" })
check("profil : compteur invalide remis a zero", bad.BossReplay.Day == 0 and bad.BossReplay.Count == 0)

local merged = SaveMerge.merge(
	Profile,
	{ Coins = 0, BossReplay = { Day = DAY, Count = 2 } },
	{ Coins = 0, BossReplay = { Day = DAY, Count = 4 } }
)
check(
	"fusion meme jour : plus grand compte",
	merged ~= nil and merged.BossReplay.Count == 4 and merged.BossReplay.Day == DAY
)
local newer = SaveMerge.merge(
	Profile,
	{ Coins = 0, BossReplay = { Day = DAY + 1, Count = 1 } },
	{ Coins = 0, BossReplay = { Day = DAY, Count = 5 } }
)
check(
	"fusion jour different : le plus recent",
	newer ~= nil and newer.BossReplay.Day == DAY + 1 and newer.BossReplay.Count == 1
)

print(("bossreplay : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
