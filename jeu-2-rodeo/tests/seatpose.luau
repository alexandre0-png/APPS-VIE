-- Tests Lune de la pose de la selle et du cavalier sur le DOS (audit final E2 : SeatPose).
-- Fractions estimees : la vraie hauteur du dos des FBX n'est PAS mesuree ici (a relever en Studio).
local fs = require("@lune/fs")
local process = require("@lune/process")
local SeatPose = require("../src/ReplicatedStorage/WildRush/SeatPose")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local AnimProfiles = require("../src/ReplicatedStorage/WildRush/AnimProfiles")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local function near(a, b, eps)
	return math.abs(a - b) <= (eps or 1e-6)
end

-- 1. Tableau unique
check(
	"archetypes couverts",
	(function()
		for arch in pairs(AnimProfiles.Archetypes) do
			if type(SeatPose.SeatFraction[arch]) ~= "number" then
				return false
			end
		end
		return true
	end)()
)
check(
	"quadrupedes 0,72 ; zebre v6 mesure 0,62",
	SeatPose.SeatFraction.Quad == 0.72 and SeatPose.fraction("Zebra") == 0.62
)
check("elan 0,62 ; girafe v6 mesuree 0,57", SeatPose.fraction("Giraffe") == 0.57 and SeatPose.fraction("Moose") == 0.62)
check("elephant v7 mesure 0,84 (oreilles plus hautes)", SeatPose.fraction("Elephant") == 0.84)
check(
	"fractions dans [0,45 ; 0,9]",
	(function()
		for _, f in pairs(SeatPose.SeatFraction) do
			if f < 0.45 or f > 0.9 then
				return false
			end
		end
		return true
	end)()
)
check("espece inconnue : fraction par defaut", SeatPose.fraction("Inconnu") == SeatPose.Default)
check("hauteur invalide : dos 0", SeatPose.backY("Lion", 0 / 0) == 0 and SeatPose.backY("Lion", -1) == 0)

-- 2. Pose pour 10 especes representatives : la selle est sur le DOS, plus au sommet de la boite englobante
local TEN = { "Giraffe", "Gorilla", "Ostrich", "Elephant", "Buffalo", "Zebra", "Lion", "Crocodile", "Moose", "Horse" }
for _, species in ipairs(TEN) do
	local h = Assets.AnimalHeight[species]
	local back = SeatPose.backY(species, h)
	local seat = SeatPose.seatY(species, h, GameConfig.SeatHeight)
	check(species .. " : hauteur de jeu connue", type(h) == "number")
	check(
		string.format("%s : dos (%.2f) sous le sommet (%.2f) d'au moins 10 %%", species, back, h),
		back <= h * 0.9 + 1e-9
	)
	check(species .. " : dos au-dessus de la mi-hauteur du modele", back >= h * 0.45)
	check(species .. " : SeatY = dos + SeatHeight", near(seat, back + GameConfig.SeatHeight))
	check(species .. " : ancienne pose (sommet + SeatHeight) abaissee", seat < h + GameConfig.SeatHeight - 0.25)
end
-- girafe : le cavalier ne flotte plus ~4 studs au-dessus du dos
local giraffeBack = SeatPose.backY("Giraffe", Assets.AnimalHeight.Giraffe)
check(string.format("girafe V5 : dos ~4,6 (%.2f), plus 9,1", giraffeBack), giraffeBack > 4.3 and giraffeBack < 5.2)
check("autruche v6 : long cou, dos a 0,62", SeatPose.fraction("Ostrich") == 0.62)

-- 3. Coherence AnimalHeight / RideHeight : la racine serveur (RideHeight + SeatHeight) et la selle visuelle (dos)
-- restent proches ; RideFX compense l'ecart cote client (sol retrouve avec RideHeight, cavalier assis a SeatY).
local bad = {}
for species, h in pairs(Assets.AnimalHeight) do
	local a = AnimalConfig.Animals[species]
	if a then
		local gap = a.RideHeight - SeatPose.backY(species, h)
		if gap < -0.5 or gap > 2.5 then
			table.insert(bad, string.format("%s %.2f", species, gap))
		end
	end
end
check("RideHeight - dos dans [-0,5 ; 2,5] pour toutes les especes : " .. table.concat(bad, ", "), #bad == 0)

-- 4. Le serveur et RideFX lisent la meme selle
local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
check(
	"serveur : SeatY d'une monture approuvee = SeatPose.seatY (plus height + SeatHeight)",
	server:find('SetAttribute("SeatY", SeatPose.seatY(name, realHeight, GameConfig.SeatHeight))', 1, true) ~= nil
		and server:find('SetAttribute("SeatY", height + GameConfig.SeatHeight)', 1, true) == nil
)
check(
	"serveur : selle posee a SeatY - SeatHeight (le dos)",
	server:find('ModelFactory.addSaddle(model, model:GetAttribute("SeatY") - GameConfig.SeatHeight)', 1, true) ~= nil
)
check(
	"serveur : getMount ne plante plus si l'espece manque (Animals[name] garde)",
	server:find("(def and def.RideHeight) or 6", 1, true) ~= nil
)
local ride = fs.readFile("src/StarterPlayer/StarterPlayerScripts/RideFX.lua")
check("RideFX : cavalier assis a SeatY (attribut du serveur)", ride:find('mount:GetAttribute("SeatY")', 1, true) ~= nil)

print(string.format("seatpose : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
