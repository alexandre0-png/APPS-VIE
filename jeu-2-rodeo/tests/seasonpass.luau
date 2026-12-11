-- Tests Lune du pass saisonnier et des skins de boss (logique pure).
local process = require("@lune/process")
local SeasonPass = require("../src/ReplicatedStorage/WildRush/SeasonPass")
local BossSkins = require("../src/ReplicatedStorage/WildRush/BossSkins")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

check("palier : 0 XP = palier 0", SeasonPass.tierOf(0) == 0)
check("palier : 199 XP = palier 0, 200 XP = palier 1", SeasonPass.tierOf(199) == 0 and SeasonPass.tierOf(200) == 1)
check("palier plafonne a 30", SeasonPass.tierOf(10 ^ 9) == SeasonPass.TIERS)
check("XP negatif ou invalide = palier 0", SeasonPass.tierOf(-5) == 0 and SeasonPass.tierOf("x") == 0)
check(
	"saison 1 au depart, saison 2 apres 30 jours",
	SeasonPass.seasonOf(1000, 1000) == 1 and SeasonPass.seasonOf(1000 + 30 * 86400, 1000) == 2
)

local st = { Season = 1, SeasonXP = 600, Claimed = {} }
check("gratuit : 3 paliers reclamables, pas de premium", #SeasonPass.claimable(st, false) == 3)
check("premium : 6 recompenses (3 gratuites + 3 premium)", #SeasonPass.claimable(st, true) == 6)
check(
	"reclamation : credite une fois",
	SeasonPass.claim(st, 1, "Free", false) == SeasonPass.FREE_COINS and SeasonPass.claim(st, 1, "Free", false) == 0
)
check("premium refuse sans le pass", SeasonPass.claim(st, 2, "Premium", false) == 0)
check("premium accorde avec le pass", SeasonPass.claim(st, 2, "Premium", true) == SeasonPass.PREMIUM_COINS)
check("palier non atteint refuse", SeasonPass.claim(st, 9, "Free", true) == 0)

local roll = SeasonPass.rollover({ Season = 1, SeasonXP = 600, Claimed = { ["1:Free"] = true } }, 2)
check(
	"nouvelle saison : XP et reclamations remis a zero",
	roll.Season == 2 and roll.SeasonXP == 0 and next(roll.Claimed) == nil
)
check(
	"meme saison : rien ne change",
	SeasonPass.rollover({ Season = 2, SeasonXP = 5, Claimed = { ["1:Free"] = true } }, 2).SeasonXP == 5
)

check(
	"skins de boss : 5 skins, prix de la spec",
	#BossSkins.List == 5 and BossSkins.find("classique").Price == 99 and BossSkins.find("legendaire").Price == 499
)
check("deblocage : 0 victoire = aucun skin", #BossSkins.unlocked(0) == 0)
check("deblocage : 3 victoires = classique + rare", #BossSkins.unlocked(3) == 2)
check("skin inconnu absent", BossSkins.find("dore") == nil)

print(("seasonpass : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
