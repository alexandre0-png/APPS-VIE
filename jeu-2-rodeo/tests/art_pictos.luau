-- Tests Lune du lot pictos (pictogrammes d'interface, retours T9/T10/T11) : liste exhaustive des cles, PNG presents et
-- bien formes (RGBA carre, 256 ou 512 px selon le groupe), id « Approved » de type Image dans
-- art/out/pictos/ids_pictos.json, meme valeur dans UIImages.Icons (une seule table), lisibilite mesuree a 32 px par
-- blender/v5_pictos_post.py (manifest_pictos.json : part opaque, couverture, contraste), doc des cles a jour.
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

-- cle -> taille attendue du PNG final (px)
local EXPECTED: { [string]: number } = {
	-- statuts des iles (carte)
	ile_actuelle = 256,
	ile_terminee = 256,
	ile_a_venir = 256,
	-- objectifs et recompenses
	objectif_termine = 256,
	objectif_en_cours = 256,
	recompense_prete = 256,
	boss_crane = 256,
	obj_courir = 256,
	obj_sauter = 256,
	obj_variantes = 256,
	-- compteurs
	explorations = 256,
	especes_rencontrees = 256,
	especes_capturees = 256,
	distance = 256,
	pieces_minute = 256,
	jeton_amelioration = 256,
	niveau_habitat = 256,
	-- avantages d'habitat
	perk_eclair = 256,
	perk_aimant = 256,
	perk_lasso_grand = 256,
	perk_saut = 256,
	perk_bouclier = 256,
	perk_sac_pieces = 256,
	-- etats d'amelioration
	amelioration_possible = 256,
	niveau_max = 256,
	-- raretes
	rarete_commun = 256,
	rarete_rare = 256,
	rarete_epique = 256,
	rarete_legendaire = 256,
	-- menus
	caisse = 512,
	calendrier = 256,
	mission_journaliere = 256,
	mission_hebdo = 256,
	succes = 256,
	-- biomes (mini iles)
	biome_savane = 512,
	biome_jungle = 512,
	biome_montagne = 512,
	biome_banquise = 512,
	biome_ruines = 512,
	-- cadres de rarete
	cadre_commun = 512,
	cadre_rare = 512,
	cadre_epique = 512,
	cadre_legendaire = 512,
	-- medaillons de niveau
	niveau_1 = 256,
	niveau_2 = 256,
	niveau_3 = 256,
	niveau_4 = 256,
	niveau_5 = 256,
	niveau_6 = 256,
	niveau_7 = 256,
	niveau_8 = 256,
	niveau_9 = 256,
	-- pastilles d'etat
	etat_pret = 256,
	etat_bloque = 256,
	etat_termine = 256,
}

local DIR = "art/out/pictos/"
check("ids_pictos.json present", fs.isFile(DIR .. "ids_pictos.json"))
check("manifest_pictos.json present", fs.isFile(DIR .. "manifest_pictos.json"))
check("planche de controle presente", fs.isFile(DIR .. "pictos_planche.png"))
check("planche 32 px presente", fs.isFile(DIR .. "pictos_planche_32.png"))
local ids = serde.decode("json", fs.readFile(DIR .. "ids_pictos.json"))
local man = serde.decode("json", fs.readFile(DIR .. "manifest_pictos.json"))
local iconIds = serde.decode("json", fs.readFile("art/out/icones/ids_icones.json"))

local function u32(s: string, i: number): number
	local a, b, c, d = string.byte(s, i, i + 3)
	return ((a * 256 + b) * 256 + c) * 256 + d
end

-- PNG : signature, IHDR, largeur/hauteur, type couleur 6 (RGBA)
local function pngInfo(path: string): (boolean, number, number, number)
	local s = fs.readFile(path)
	if #s < 33 or string.sub(s, 1, 8) ~= "\137PNG\r\n\26\n" or string.sub(s, 13, 16) ~= "IHDR" then
		return false, 0, 0, 0
	end
	return true, u32(s, 17), u32(s, 21), string.byte(s, 26)
end

local count = 0
local seenId = {}
for _, e in iconIds do
	if e.assetId then
		seenId[tostring(e.assetId)] = "icones"
	end
end
local docPath = "../obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-PICTOS.md"
local doc = if fs.isFile(docPath) then fs.readFile(docPath) else ""
check("doc IMPL-PICTOS presente", doc ~= "")

for n, size in EXPECTED do
	count += 1
	check("pas de collision avec les icones : " .. n, iconIds[n] == nil)
	local png = DIR .. n .. ".png"
	check("PNG present : " .. n, fs.isFile(png))
	if fs.isFile(png) then
		local ok, w, h, ct = pngInfo(png)
		check("PNG valide : " .. n, ok)
		check(("taille %dx%d : %s"):format(size, size, n), w == size and h == size)
		check("RGBA (transparence) : " .. n, ct == 6)
	end
	local e = ids[n]
	check("id present : " .. n, e ~= nil and e.assetId ~= nil)
	if e then
		check("Approved : " .. n, e.moderation == "Approved")
		check("type Image : " .. n, e.assetType == "Image")
		local idStr = tostring(e.assetId)
		check("id numerique : " .. n, string.match(idStr, "^%d+$") ~= nil)
		check("id unique : " .. n, seenId[idStr] == nil)
		seenId[idStr] = n
		check("UIImages.Icons." .. n .. " = id approuve", UIImages.Icons[n] == "rbxassetid://" .. idStr)
		check("UIImages.get(" .. n .. ")", UIImages.get(n) == UIImages.Icons[n])
	end
	-- lisibilite (mesures sur le PNG final et sa reduction a 32 px)
	local m = man[n]
	check("mesures presentes : " .. n, m ~= nil)
	if m then
		check("manifest taille = PNG : " .. n, m.w == size and m.h == size)
		check("pas transparent : " .. n .. " (opaque " .. tostring(m.opaque) .. ")", m.opaque >= 0.15)
		check("pas un carre plein : " .. n, m.opaque <= 0.85)
		check("silhouette assez grande a 32 px : " .. n .. " (" .. tostring(m.cover32) .. ")", m.cover32 >= 0.18)
		check("contraste interne a 32 px >= 90 : " .. n .. " (" .. tostring(m.lumRange32) .. ")", m.lumRange32 >= 90)
		check("contour sombre present a 32 px : " .. n, m.lumMin32 <= 110)
	end
	check("doc : cle " .. n .. " documentee", string.find(doc, "`" .. n .. "`", 1, true) ~= nil)
end
check("55 pictos attendus", count == 55)

-- liste exhaustive : rien de plus dans le JSON ni dans le manifest
for k in ids do
	check("JSON : cle attendue " .. k, EXPECTED[k] ~= nil)
end
for k in man do
	check("manifest : cle attendue " .. k, EXPECTED[k] ~= nil)
end

-- UIImages : une seule table Icons (jamais redeclaree) ; fichier genere
local src = fs.readFile("src/ReplicatedStorage/WildRush/UIImages.lua")
local _, nDecl = string.gsub(src, "UIImages%.Icons%s*=%s*{", "")
check("UIImages.Icons declaree une seule fois", nDecl == 1)
check("UIImages.lua genere (mention du generateur)", string.find(src, "gen_uiimages.py", 1, true) ~= nil)
check(
	"generateur lit ids_pictos.json",
	string.find(fs.readFile("tools/blender/gen_uiimages.py"), "ids_pictos.json", 1, true) ~= nil
)

print(("art_pictos : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
