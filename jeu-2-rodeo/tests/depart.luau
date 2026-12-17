-- Tests Lune du DEPART (regles R11, R12 cote regles) : la monture part a vitesse basse pendant le tir du canon, aucune
-- collision mortelle pendant les 3 premieres secondes (zone de depart degagee), camera de course reculee de 12 %.
-- L'animation visuelle du canon n'est pas concernee (autre lot).
local fs = require("@lune/fs")
local process = require("@lune/process")
local cfg = require("../src/ReplicatedStorage/WildRush/GameConfig")
local CameraRig = require("../src/ReplicatedStorage/WildRush/CameraRig")
local Rules = require("../src/ReplicatedStorage/WildRush/Rules")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

check("protection du depart : 3 s", cfg.Protect.StartSeconds == 3)
check("vitesse au tir du canon : basse (<= 50 % de la vitesse de depart)", cfg.Protect.CannonSpeedFactor <= 0.5)
check("vitesse de depart (courbe) : 60 % de la base", Rules.speedFactor(0, cfg) == 0.6)
check("camera de course : reculee de 12 %", math.abs(CameraRig.RaceZoomOut - 1.12) < 1e-9)
check("camera : largeur visible x1,12 (66 -> 73,9)", math.abs(CameraRig.VisibleWidth - 66 * 1.12) < 1e-9)
-- v98 (S5) : borne haute 160 -> 230 (champ 38 au lieu de 55 : la meme largeur visible demande une camera plus loin) ; on
-- verifie toujours que les DEUX bornes sont multipliees par 1,12 (refonte A)
check(
	"camera : bornes de distance x1,12",
	math.abs(CameraRig.MaxDistance - CameraRig.Profile.MaxDistance * 1.12) < 1e-9
		and math.abs(CameraRig.MinDistance - CameraRig.Profile.MinDistance * 1.12) < 1e-9
		and CameraRig.Profile.MaxDistance == 230
)
do
	local portrait = CameraRig.rig(390, 844)
	-- distance de reference (avant la refonte) : VisibleWidth 66 => ~152 studs en portrait
	local ratio = portrait.Distance / (CameraRig.distanceFor(390 / 844, CameraRig.BaseFov) / CameraRig.RaceZoomOut)
	check("portrait : distance camera x1,12", math.abs(ratio - 1.12) < 1e-6)
end
local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
check(
	"serveur : protection posee au tir du canon",
	server:find("run.Protect = GameConfig.Protect.StartSeconds", 1, true) ~= nil
)
check("serveur : vitesse basse au tir du canon", server:find("GameConfig.Protect.CannonSpeedFactor", 1, true) ~= nil)

print(string.format("depart : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
