-- Tests Lune du lot art4 (icones et images d'interface) : chaque icone attendue a son PNG, un id « Approved » dans
-- art/out/icones/ids_icones.json, et la meme valeur dans UIImages.lua ; noms et ids uniques ; repli nil sur nom inconnu.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local UIImages = require("../src/ReplicatedStorage/WildRush/UIImages")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("echec : " .. name)
	end
end

local EXPECTED = {
	-- monnaies et recompenses
	"piece",
	"etoile",
	"gemme",
	"couronne",
	"trophee",
	"cle",
	"coffre_ferme",
	"coffre_ouvert",
	"caisse_argent",
	"billet_zoo",
	-- menus
	"zoo_maison",
	"missions",
	"album",
	"carte",
	"boutique",
	"parametres",
	"patte",
	"chapeau_cowboy",
	"pot_peinture",
	"coeur",
	"cadenas",
	"fleche_gauche",
	"fleche_droite",
	"croix",
	"coche",
	"question",
	"exclamation",
	-- notifications
	"notif_pastille",
	"notif_alerte",
	"notif_nouveau",
	-- titre
	"logo_wild_rush",
	"banniere_evenement",
	-- especes
	"espece_buffle",
	"espece_zebre",
	"espece_elephant",
	"espece_girafe",
	"espece_lion",
	"espece_rhinoceros",
	"espece_hippopotame",
	"espece_autruche",
	"espece_crocodile",
	"espece_gorille",
	"espece_tigre",
	"espece_vautour",
}

local DIR = "art/out/icones/"
check("ids_icones.json present", fs.isFile(DIR .. "ids_icones.json"))
local ids = serde.decode("json", fs.readFile(DIR .. "ids_icones.json"))
check("planche contact presente", fs.isFile(DIR .. "icones_planche.png"))

local seenName, seenId = {}, {}
for _, n in EXPECTED do
	check("nom unique dans la liste : " .. n, seenName[n] == nil)
	seenName[n] = true
	check("PNG present : " .. n, fs.isFile(DIR .. n .. ".png"))
	local e = ids[n]
	check("id present : " .. n, e ~= nil and e.assetId ~= nil)
	if e then
		check("Approved : " .. n, e.moderation == "Approved")
		local idStr = tostring(e.assetId)
		check("id numerique : " .. n, string.match(idStr, "^%d+$") ~= nil)
		check("id unique : " .. n, seenId[idStr] == nil)
		seenId[idStr] = true
		check("UIImages.Icons." .. n .. " = id approuve", UIImages.Icons[n] == "rbxassetid://" .. idStr)
		check("UIImages.get(" .. n .. ")", UIImages.get(n) == UIImages.Icons[n])
	end
end

-- UIImages ne contient rien d'autre que des ids approuves d'un des JSON (icones, ou pictos : tests/art_pictos.luau)
local pictoIds = if fs.isFile("art/out/pictos/ids_pictos.json")
	then serde.decode("json", fs.readFile("art/out/pictos/ids_pictos.json"))
	else {}
-- lot identite des menus (tools/blender/v9_identite.py ; tests/identitemenus.luau)
local identIds = if fs.isFile("art/out/identite/ids_identite.json")
	then serde.decode("json", fs.readFile("art/out/identite/ids_identite.json"))
	else {}
for k, v in UIImages.Icons do
	local e = ids[k] or pictoIds[k] or identIds[k]
	check("UIImages." .. k .. " vient du JSON", e ~= nil and v == "rbxassetid://" .. tostring(e.assetId))
	check("UIImages." .. k .. " approuve", e ~= nil and e.moderation == "Approved")
end

-- vignettes par espece du jeu
for _, sp in
	{
		"Buffalo",
		"Zebra",
		"Elephant",
		"Giraffe",
		"Lion",
		"Rhino",
		"Hippo",
		"Ostrich",
		"Crocodile",
		"Gorilla",
		"Tiger",
		"Vulture",
	}
do
	check("UIImages.Species." .. sp, type(UIImages.Species[sp]) == "string")
end

-- repli : nom inconnu -> nil, apply ne touche pas la cible
check("repli nil sur nom inconnu", UIImages.get("icone_inexistante") == nil)
local fake = { Image = "" }
check("apply sans id renvoie false", UIImages.apply(fake, "icone_inexistante") == false and fake.Image == "")
check("apply avec id affecte Image", UIImages.apply(fake, "piece") == true and fake.Image == UIImages.Icons.piece)

print(("art_icones : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
