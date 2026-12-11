-- Tests Lune des zones de la savane : entree, annonce unique, depart jamais annonce.
local process = require("@lune/process")
local Zones = require("../src/ReplicatedStorage/WildRush/Zones")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local Z = Zones.Savanna
check("4 zones de savane, ordre croissant", #Z == 4 and Z[1].From == 0 and Z[4].From > Z[3].From)
check("zone a 0 m : plaine", Zones.at(Z, 0).Id == "Plaine")
check("zone a 999 m : toujours la plaine", Zones.at(Z, 999).Id == "Plaine")
check("zone a 1000 m : point d'eau", Zones.at(Z, 1000).Id == "PointDeau")
check("zone a 5000 m : savane seche", Zones.at(Z, 5000).Id == "SavaneSeche")
check("zone a -5 m : aucune", Zones.at(Z, -5) == nil)

-- entree dans une zone : une seule annonce
check(
	"franchir 1000 m : point d'eau annoncee",
	#Zones.reached(Z, 900, 1000) == 1 and Zones.reached(Z, 900, 1000)[1].Id == "PointDeau"
)
check("pas de nouvelle annonce sans franchir de seuil", #Zones.reached(Z, 1000, 1500) == 0)
check("franchir plusieurs seuils d'un coup : toutes annoncees", #Zones.reached(Z, 0, 2500) == 2)
check("depart jamais annonce", #Zones.reached(Z, -1, 0) == 0 and #Zones.reached(Z, 0, 500) == 0)
check("reculer ou stagner : rien", #Zones.reached(Z, 2500, 2400) == 0 and #Zones.reached(Z, 10, 10) == 0)
check("valeurs invalides : rien", #Zones.reached(Z, nil, 100) == 0 and #Zones.reached(Z, 0, "x") == 0)

print(("zones : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
