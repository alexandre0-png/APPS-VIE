-- Tests Lune du rythme des niveaux : bornes, croissance, progression, iles, entrees invalides.
local process = require("@lune/process")
local Pacing = require("../src/ReplicatedStorage/WildRush/Pacing")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local zero = Pacing.progressFrom(0, 0, 0, 0)
local c = Pacing.Config

-- debut : niveau 1 de l'ile 1 court, niveau 5 de l'ile 1 : quelques minutes a 15 min
check("ile 1, niveau 1, debut : 4 min", Pacing.levelMinutes(1, 1, zero) == 4)
check("ile 1, niveau 5, debut : <= 15 min", Pacing.levelMinutes(1, 5, zero) <= 15)
check("ile 1, niveau 5, debut : >= 10 min", Pacing.levelMinutes(1, 5, zero) >= 10)

-- croissance dans l'ile avec le niveau
local monoLevel = true
for l = 2, c.LevelsPerIsland do
	if Pacing.levelMinutes(1, l, zero) <= Pacing.levelMinutes(1, l - 1, zero) then
		monoLevel = false
	end
end
check("duree croissante avec le niveau", monoLevel)

-- progression : chaque progres allonge le niveau
local base = Pacing.levelMinutes(1, 3, zero)
check("une amelioration allonge", Pacing.levelMinutes(1, 3, Pacing.progressFrom(5, 0, 0, 0)) > base)
check("une espece allonge", Pacing.levelMinutes(1, 3, Pacing.progressFrom(0, 4, 0, 0)) > base)
check("un boss allonge plus qu'une espece", Pacing.levelMinutes(1, 3, Pacing.progressFrom(0, 0, 1, 0)) > Pacing.levelMinutes(1, 3, Pacing.progressFrom(0, 1, 0, 0)))
check("facteur plafonne", Pacing.stretch(Pacing.progressFrom(999, 999, 999, 999)) == c.MaxStretch)
check("facteur minimal = 1", Pacing.stretch(zero) == 1)

-- iles : plus longues que la precedente, niveaux avances jusqu'a 2 h
check("ile 2 plus longue que ile 1 (meme niveau)", Pacing.levelMinutes(2, 3, zero) > Pacing.levelMinutes(1, 3, zero))
check("ile 3 niveau 5 avance : entre 60 et 120 min", (function()
	local m = Pacing.levelMinutes(3, 5, Pacing.progressFrom(14, 8, 2, 8))
	return m >= 60 and m <= 120
end)())
check("plafond 120 min", Pacing.levelMinutes(9, 5, Pacing.progressFrom(14, 8, 3, 8)) == 120)

-- bornes et entrees invalides
check("plancher 2 min", Pacing.levelMinutes(1, 1, zero) >= c.MinMinutes)
check("niveau hors bornes ramene dans 1..5", Pacing.levelMinutes(1, 99, zero) == Pacing.levelMinutes(1, 5, zero) and Pacing.levelMinutes(1, -4, zero) == Pacing.levelMinutes(1, 1, zero))
check("ile 0 traitee comme ile 1", Pacing.levelMinutes(0, 2, zero) == Pacing.levelMinutes(1, 2, zero))
check("progression NaN / nil : sans allongement", Pacing.stretch(nil) == 1 and Pacing.stretch({ Upgrades = 0 / 0 }) == 1)
check("valeurs negatives ignorees", Pacing.stretch({ Upgrades = -10 }) == 1)
check("entree entiere : minutes entieres", math.floor(Pacing.levelMinutes(2, 4, Pacing.progressFrom(3, 2, 1, 1))) == Pacing.levelMinutes(2, 4, Pacing.progressFrom(3, 2, 1, 1)))

print(string.format("pacing : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
