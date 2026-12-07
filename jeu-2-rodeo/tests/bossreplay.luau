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
	"5 rejouees remunerees dans la journee",
	data.Coins == rewardCoins * LionBoss.MAX_REPLAYS_PER_DAY and data.BossReplay.Count == 5
)
local before = data.Coins
LionBoss.applyVictory(data, nil, "LionAncestral", DAY)
check("6e rejouee du jour : pas de pieces", data.Coins == before and data.BossReplay.Count == 5)
LionBoss.applyVictory(data, nil, "LionAncestral", DAY + 1)
check(
	"lendemain : compteur remis a zero et remunere",
	data.Coins == before + rewardCoins and data.BossReplay.Day == DAY + 1 and data.BossReplay.Count == 1
)

local fresh = { Coins = 0 }
LionBoss.applyVictory(fresh, nil, "LionAncestral", DAY)
check("premiere victoire : toujours remuneree et non comptee", fresh.Coins > 0 and fresh.BossReplay.Count == 0)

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

-- BossReplay sans Count (ou invalide) : traite comme 0, jamais d'erreur
do
	local d = winData()
	d.BossReplay = { Day = DAY }
	local ok = pcall(LionBoss.applyVictory, d, nil, "LionAncestral", DAY)
	check("BossReplay = {Day} sans Count : pas d'erreur", ok)
	check("BossReplay sans Count : rejouee remuneree, Count = 1", d.Coins == rewardCoins and d.BossReplay.Count == 1)
	local d2 = winData()
	d2.BossReplay = { Day = DAY, Count = "x" }
	local ok2 = pcall(LionBoss.applyVictory, d2, nil, "LionAncestral", DAY)
	check("Count non numerique : traite comme 0", ok2 and d2.BossReplay.Count == 1)
	local d3 = winData()
	d3.BossReplay = { Day = DAY, Count = 0 / 0 }
	check(
		"Count NaN : traite comme 0",
		pcall(LionBoss.applyVictory, d3, nil, "LionAncestral", DAY) and d3.BossReplay.Count == 1
	)
	local d5 = winData()
	d5.BossReplay = { Day = DAY, Count = -1e9 }
	check(
		"Count = -1e9 : borne a 0, rejouee comptee 1",
		pcall(LionBoss.applyVictory, d5, nil, "LionAncestral", DAY)
			and d5.BossReplay.Count == 1
			and d5.Coins == rewardCoins
	)
	local d4 = winData()
	d4.BossReplay = { Day = DAY - 1 }
	check(
		"jour precedent sans Count : nouveau jour",
		pcall(LionBoss.applyVictory, d4, nil, "LionAncestral", DAY) and d4.BossReplay.Count == 1
	)
end

print(("bossreplay : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
