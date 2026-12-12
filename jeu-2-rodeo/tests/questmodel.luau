-- Tests Lune de l'interface des quetes (logique pure du client) : resume de carte, titre, annonce d'ouverture de zone,
-- selecteur de skins par ile.
local process = require("@lune/process")
local Q = require("../src/StarterPlayer/StarterPlayerScripts/QuestModel")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local Variants = require("../src/ReplicatedStorage/WildRush/Variants")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Tables = require("../src/ReplicatedStorage/WildRush/ProgressionTables")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local fmt = function(o)
	return o.Kind
end
local nine = {}
for i = 1, 9 do
	table.insert(nine, { Kind = "K" .. i, Done = i <= 6 })
end
check("restants : 3 objectifs sur 9", #Q.remaining(nine) == 3 and Q.remaining(nine)[1].Kind == "K7")
local text = Q.summary("Niveau", nine, fmt)
check("resume : decompte « 3 restants »", text:find("3 restants", 1, true) ~= nil)
check("resume : objectifs termines absents", text:find("K1", 1, true) == nil and text:find("K7", 1, true) ~= nil)
check("resume : suite signalee au-dela de 2", text:find("+1", 1, true) ~= nil)
local detail = Q.detail("Niveau", nine, fmt)
check("detail : les 3 restants seulement", detail:find("K9", 1, true) ~= nil and detail:find("K6", 1, true) == nil)
check("resume : tout fait", Q.summary("N", { { Kind = "A", Done = true } }, fmt):find("FAITS", 1, true) ~= nil)
check(
	"resume : singulier",
	Q.summary("N", { { Kind = "A" } }, fmt):find("1 restant ", 1, true) ~= nil
		or Q.summary("N", { { Kind = "A" } }, fmt):find("1 restant\n", 1, true) ~= nil
)
check("la Jungle a bien des niveaux a 9 objectifs", #Tables.buildJungle(false, false).Levels[5].Objectives == 9)

local title =
	Q.title({ Id = 2, Done = false, Island = "Jungle", Name = "Rivière aux hippopotames" }, GameConfig.ZoneNames)
check(
	"titre : ile + niveau + nom",
	title:find("JUNGLE", 1, true) ~= nil
		and title:find("NIVEAU 2", 1, true) ~= nil
		and title:find("HIPPOPOTAMES", 1, true) ~= nil
)
check("titre : sans ile connue", Q.title({ Id = 1, Done = true }, GameConfig.ZoneNames):find("FINI", 1, true) ~= nil)
check(
	"nom d'ile : Desert / repli Savane",
	Q.islandName("Desert", GameConfig.ZoneNames) == "CANYON DÉSERTIQUE"
		and Q.islandName(nil, GameConfig.ZoneNames) == "SAVANE"
)

-- annonce d'ouverture
-- lot 3 « iles » : le client passe la liste des iles de progression (GameConfig.Islands) ; les iles 3 a 5 sont Glacier,
-- Polar et Antique ; une ile en sommeil (Desert...) n'est plus annoncee.
local ISL = GameConfig.Islands
check("Unlocks Jungle", Q.unlockText("Jungle", GameConfig.ZoneNames, ISL) == "JUNGLE DÉBLOQUÉE !")
check("Unlocks Glacier", Q.unlockText("Glacier", GameConfig.ZoneNames, ISL) == "MONTAGNES GLACÉES DÉBLOQUÉE !")
check("Unlocks Polar", Q.unlockText("Polar", GameConfig.ZoneNames, ISL) == "TERRAINS POLAIRES DÉBLOQUÉE !")
check("Unlocks Antique", Q.unlockText("Antique", GameConfig.ZoneNames, ISL) == "ANTIQUE DÉBLOQUÉE !")
check("Unlocks Desert : ile en sommeil, pas d'annonce", Q.unlockText("Desert", GameConfig.ZoneNames, ISL) == nil)
check("pas d'Unlocks : aucune annonce", Q.unlockText(nil, GameConfig.ZoneNames, ISL) == nil)

-- selecteur de skins : chaque espece apparait dans exactement une zone (zones actives puis regions en sommeil, comme le
-- client : les especes deja capturees des regions en sommeil restent equipables)
local covered = {}
local biggest = 0
local pickerZones = table.clone(GameConfig.Zones)
for _, z in ipairs(GameConfig.DormantZones) do
	table.insert(pickerZones, z)
end
for _, island in ipairs(pickerZones) do
	local list = Q.speciesOfIsland(Variants.Species, AnimalConfig.Animals, island)
	biggest = math.max(biggest, #list)
	for _, s in ipairs(list) do
		covered[s] = (covered[s] or 0) + 1
	end
end
local all = true
for _, s in ipairs(Variants.Species) do
	if AnimalConfig.Animals[s] and covered[s] ~= 1 then
		all = false
	end
end
check("selecteur de skins : chaque espece dans une seule ile", all)
check("selecteur de skins : listes courtes (< 31 especes)", biggest > 0 and biggest < #Variants.Species)

-- objectifs en texte simple (sans etoiles ni symboles), milliers et unites en espace insecable
check(
	"objectif : texte simple, format unique",
	Q.formatObjective({ Kind = "RunDistance", Min = 1500, Have = 600, Target = 1500 })
		== "Distance 1\u{00A0}500\u{00A0}m : 600/1\u{00A0}500"
)
check(
	"objectif : plus de « seuil a venir »",
	Q.formatObjective({ Kind = "Captures", Have = 3 }) == "Captures : 3"
)

print(string.format("questmodel : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
