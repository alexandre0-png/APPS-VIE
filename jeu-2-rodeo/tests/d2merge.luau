-- D2 : fusion par delta des valeurs depensables (pieces, resurrections, credits de renommage).
local process = require("@lune/process")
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

-- Gain fait sur ce serveur (+50) pendant qu'un autre serveur a gagne 450 : le stocke doit garder les deux.
local m1 = SaveMerge.merge(Profile, { Coins = 100, _Base = { Coins = 50, Revives = 0, ZooNameCredits = 0 } }, { Coins = 500 })
check("gain sur deux serveurs : les deux sont gardes", m1 ~= nil and m1.Coins == 550)

-- Depense de 1 resurrection ici, le stocke en a ajoute 2 ailleurs : 1 + 2 - 1 = 2 (pas ecrase).
local m2 = SaveMerge.merge(Profile, { Revives = 0, _Base = { Coins = 0, Revives = 1, ZooNameCredits = 0 } }, { Revives = 3 })
check("depense de resurrection : deduite du stocke", m2 ~= nil and m2.Revives == 2)

-- Depense superieure au stocke : jamais en dessous de zero.
local m3 = SaveMerge.merge(Profile, { Coins = 0, _Base = { Coins = 100, Revives = 0, ZooNameCredits = 0 } }, { Coins = 10 })
check("depense superieure au stocke : plancher a zero", m3 ~= nil and m3.Coins == 0)

-- Sans base : comportement precedent (la session fait foi).
local m4 = SaveMerge.merge(Profile, { Coins = 100 }, { Coins = 500 })
check("sans base : la valeur de la session est gardee", m4 ~= nil and m4.Coins == 100)

-- Credits de renommage : gain ici, les autres champs ne bougent pas.
local m5 = SaveMerge.merge(Profile, { ZooNameCredits = 2, Coins = 7, _Base = { Coins = 7, Revives = 0, ZooNameCredits = 1 } }, { ZooNameCredits = 1, Coins = 999 })
check("credit de renommage : delta applique", m5 ~= nil and m5.ZooNameCredits == 2)
check("pieces inchangees ici : delta nul", m5 ~= nil and m5.Coins == 999)

-- Gemmes : delta depense ici (-30), +100 gagnees ailleurs : 500 + 100 - 30 = 570 ; plafond Profile.MAX_GEMS.
local g1 = SaveMerge.merge(Profile, { Gems = 20, _Base = { Coins = 0, Revives = 0, ZooNameCredits = 0, Gems = 50 } }, { Gems = 600 })
check("gemmes : depense deduite du stocke", g1 ~= nil and g1.Gems == 570)
local g2 = SaveMerge.merge(Profile, { Gems = 90, _Base = { Gems = 50 } }, { Gems = Profile.MAX_GEMS })
check("gemmes : plafond MAX_GEMS", g2 ~= nil and g2.Gems == Profile.MAX_GEMS)
local g3 = SaveMerge.merge(Profile, { Gems = 0, _Base = { Gems = 80 } }, { Gems = 10 })
check("gemmes : plancher a zero", g3 ~= nil and g3.Gems == 0)
check("baseOf contient Gems", SaveMerge.baseOf({ Gems = 7.9 }).Gems == 7)

local base = SaveMerge.baseOf({ Coins = 12.7, Revives = -3, ZooNameCredits = 2 })
check("baseOf : entiers bornes", base.Coins == 12 and base.Revives == 0 and base.ZooNameCredits == 2)

print(("d2merge : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
