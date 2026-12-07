-- Tests de la premiere session guidee (logique pure).
local process = require("@lune/process")
local Guide = require("../src/ReplicatedStorage/WildRush/Guide")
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

check("premiere etape : lasso", Guide.nextStep({}).Id == "Lasso")
local d1, s1 = Guide.complete({}, "Lasso")
check("lasso termine", s1 == "Lasso" and d1.Lasso == true)
check("etape suivante : chevauchee", Guide.nextStep(d1).Id == "Ride")
local d2, s2 = Guide.complete(d1, "Tamed")
check("evenement hors etape ignore", s2 == nil and d2.Tame == nil)
local d3 = Guide.complete(d1, "Ride")
local d4 = Guide.complete(d3, "Tamed")
check("dompte apres chevauchee", Guide.nextStep(d4).Id == "Photo")
local d5 = Guide.complete(d4, "Photo")
check("guide termine", Guide.finished(d5) == true)
check("entree d'origine non modifiee", d1.Ride == nil)
local base = Profile.sanitize({ Coins = 0 })
check("profil : GuideDone vide par defaut", base.GuideDone ~= nil and #base.GuideDone == 0)
local withGuide = Profile.sanitize({ Coins = 0, GuideDone = { "Lasso", "Ride", 42, "Lasso" } })
check("profil : GuideDone nettoye (textes uniques)", #withGuide.GuideDone == 2 and withGuide.GuideDone[1] == "Lasso")
local merged = SaveMerge.merge(Profile, { Coins = 0, GuideDone = { "Photo" } }, { Coins = 0, GuideDone = { "Lasso" } })
check("fusion : etapes des deux sauvegardes gardees", merged ~= nil and #merged.GuideDone == 2)
print(("guide : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
