-- Tests Lune du kit de publication (publication/) : longueurs des textes Roblox, presence des fichiers et des images
-- aux bonnes dimensions (en-tete PNG ou JPEG lu directement), mots interdits (autres jeux), prix Robux cites = PriceHint
-- du catalogue, et table des produits de LISTING.md identique a ShopCatalog (cle, type, nom, Id, prix, etat de vente).
-- Lance depuis jeu-2-rodeo/ (tools/run_tests.sh).
local fs = require("@lune/fs")
local process = require("@lune/process")
local ShopCatalog = require("../src/ReplicatedStorage/WildRush/ShopCatalog")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local DIR = "publication/"
local function read(path: string): string?
	if not fs.isFile(path) then
		return nil
	end
	return fs.readFile(path)
end

local function trim(s: string): string
	return (string.gsub(s, "^%s+", ""):gsub("%s+$", ""))
end

local function ulen(s: string): number
	return utf8.len(s) or #s
end

-- 1. Fichiers du kit -------------------------------------------------------------------------------------------------
local files = {}
for _, name in ipairs({ "LISTING.md", "IMAGES.md", "CHECKLIST_PUBLICATION.md", "PLAN_MISES_A_JOUR.md" }) do
	local txt = read(DIR .. name)
	check("fichier present et non vide : " .. name, txt ~= nil and #txt > 500)
	files[name] = txt or ""
end
local listing = files["LISTING.md"]
local images = files["IMAGES.md"]

-- Blocs balises <!-- CLE -->...<!-- FIN -->
local function blocks(txt: string): { [string]: string }
	local out = {}
	for key, body in string.gmatch(txt, "<!%-%- ([%w_]+) %-%->(.-)<!%-%- FIN %-%->") do
		out[key] = trim(body)
	end
	return out
end
local B = blocks(listing)

-- 2. Longueurs Roblox ------------------------------------------------------------------------------------------------
for _, key in ipairs({ "NOM_RECOMMANDE", "NOM_ALT1", "NOM_ALT2", "NOM_EN" }) do
	check("nom present : " .. key, B[key] ~= nil and #B[key] > 0)
	check("nom <= 50 caracteres : " .. key, B[key] ~= nil and ulen(B[key]) <= 50)
end
for _, key in ipairs({ "DESC_COURTE_FR", "DESC_COURTE_EN" }) do
	check("description courte presente : " .. key, B[key] ~= nil and ulen(B[key]) >= 60)
	check("description courte <= 160 caracteres : " .. key, B[key] ~= nil and ulen(B[key]) <= 160)
end
for _, key in ipairs({ "DESC_LONGUE_FR", "DESC_LONGUE_EN" }) do
	check("description longue presente : " .. key, B[key] ~= nil and ulen(B[key]) >= 400)
	check("description longue <= 1000 caracteres : " .. key, B[key] ~= nil and ulen(B[key]) <= 1000)
end
do
	local n = 0
	for _ in string.gmatch(B.TAGS or "", "[^,]+") do
		n += 1
	end
	check("mots-cles : entre 1 et 10", n >= 1 and n <= 10)
	local pts = 0
	for _ in string.gmatch(B.POINTS_FORTS or "", "\n%- ") do
		pts += 1
	end
	pts += (string.sub(B.POINTS_FORTS or "", 1, 2) == "- ") and 1 or 0
	check("fonctionnalites mises en avant : 5 a 8 puces", pts >= 5 and pts <= 8)
	check("texte de mise a jour FR et EN presents", B.MAJ_FR ~= nil and B.MAJ_EN ~= nil and #B.MAJ_FR > 100)
end

-- 3. Mots interdits (autres jeux) dans les textes publics et les legendes ---------------------------------------------
local FORBIDDEN = {
	"rodeo stampede",
	"rodéo stampede",
	"stampede",
	"adopt me",
	"pet simulator",
	"brookhaven",
	"blox fruits",
	"jailbreak",
	"grow a garden",
	"bee swarm",
	"zoo tycoon",
	"subway surfers",
	"temple run",
	"minecraft",
	"fortnite",
	"pokémon",
	"pokemon",
}
local publicText = {}
for key, body in pairs(B) do
	if key ~= "PRODUITS" then
		table.insert(publicText, body)
	end
end
for _, body in pairs(blocks(images)) do
	table.insert(publicText, body)
end
local joined = string.lower(table.concat(publicText, "\n"))
check("textes publics extraits (listing + legendes d'images)", #publicText >= 13)
for _, word in ipairs(FORBIDDEN) do
	check("aucun nom d'un autre jeu dans les textes publics : " .. word, string.find(joined, word, 1, true) == nil)
end
check("aucune promesse publicitaire (gratuit, -50 %)", string.find(joined, "%-%d+ ?%%") == nil)

-- 4. Prix Robux cites = PriceHint du catalogue -------------------------------------------------------------------------
local hints = {}
for _, p in ipairs(ShopCatalog.Products) do
	hints[p.PriceHint] = true
end
hints[ShopCatalog.CONFIRM_ABOVE] = true -- seuil de confirmation d'achat cite tel quel (pas un prix)
for name, txt in pairs(files) do
	for num in string.gmatch(txt, "(%d+) R%$") do
		check(name .. " : prix " .. num .. " R$ present au catalogue (PriceHint)", hints[tonumber(num)] == true)
	end
end

-- 5. Table des produits = ShopCatalog -----------------------------------------------------------------------------------
local rows = {}
local nrows = 0
for line in string.gmatch((B.PRODUITS or "") .. "\n", "([^\n]*)\n") do
	local cols = {}
	for c in string.gmatch(line, "|([^|]*)") do
		table.insert(cols, trim(c))
	end
	if #cols >= 7 and cols[1] ~= "Key" and not string.find(cols[1], "^%-") then
		rows[cols[1]] = cols
		nrows += 1
	end
end
check("table des produits : autant de lignes que ShopCatalog", nrows == #ShopCatalog.Products)
for _, p in ipairs(ShopCatalog.Products) do
	local r = rows[p.Key]
	check("produit cite dans LISTING : " .. p.Key, r ~= nil)
	if r then
		check(p.Key .. " : type", r[2] == p.Kind)
		check(p.Key .. " : nom", r[3] == p.Name)
		check(p.Key .. " : Id", tonumber(r[4]) == p.Id)
		check(p.Key .. " : prix = PriceHint", r[5] == tostring(p.PriceHint) .. " R$")
		local codeSale = p.Id ~= nil and p.Sale ~= false
		check(p.Key .. " : etat de vente dans le code", r[6] == (codeSale and "en vente" or "hors vente"))
	end
end

-- 6. Images : presence, format, dimensions, poids -------------------------------------------------------------------------
local function be32(s: string, i: number): number
	local a, b, c, d = string.byte(s, i, i + 3)
	return ((a * 256 + b) * 256 + c) * 256 + d
end
local function be16(s: string, i: number): number
	local a, b = string.byte(s, i, i + 1)
	return a * 256 + b
end
-- Renvoie format, largeur, hauteur (nil si en-tete illisible).
local function imageSize(data: string): (string?, number?, number?)
	if string.sub(data, 1, 8) == "\137PNG\r\n\26\n" and string.sub(data, 13, 16) == "IHDR" then
		return "png", be32(data, 17), be32(data, 21)
	end
	if string.sub(data, 1, 2) == "\255\216" then
		local i = 3
		while i < #data do
			if string.byte(data, i) ~= 255 then
				return nil
			end
			local marker = string.byte(data, i + 1)
			local len = be16(data, i + 2)
			-- SOF0..SOF15 sauf DHT (C4), JPG (C8), DAC (CC)
			if marker >= 0xC0 and marker <= 0xCF and marker ~= 0xC4 and marker ~= 0xC8 and marker ~= 0xCC then
				return "jpg", be16(data, i + 7), be16(data, i + 5)
			end
			i += 2 + len
		end
	end
	return nil
end
local function find(stem: string): (string?, string?)
	for _, ext in ipairs({ ".png", ".jpg" }) do
		local p = DIR .. "images/" .. stem .. ext
		if fs.isFile(p) then
			return p, stem .. ext
		end
	end
	return nil
end

local EXPECTED = {
	{ "icone_512", 512, 512 },
	{ "vignette_01_bateau", 1920, 1080 },
	{ "vignette_02_course", 1920, 1080 },
	{ "vignette_03_elephant", 1920, 1080 },
	{ "vignette_04_zoo_variantes", 1920, 1080 },
	{ "vignette_05_carte", 1920, 1080 },
	{ "vignette_06_lion", 1920, 1080 },
	{ "vignette_07_jungle", 1920, 1080 },
	{ "vignette_08_logo", 1920, 1080 },
}
for _, e in ipairs(EXPECTED) do
	local path, file = find(e[1])
	check("image presente : " .. e[1], path ~= nil)
	if path then
		local data = fs.readFile(path)
		local fmt, w, h = imageSize(data)
		check(file .. " : en-tete PNG/JPEG lisible", fmt ~= nil)
		check(file .. " : extension = format", fmt ~= nil and string.sub(file, -3) == fmt)
		check(
			string.format("%s : %dx%d (lu %sx%s)", file, e[2], e[3], tostring(w), tostring(h)),
			w == e[2] and h == e[3]
		)
		check(file .. " : poids < 1 Mo", #data < 1000000)
		check(file .. " : cite dans IMAGES.md", string.find(images, file, 1, true) ~= nil)
	end
end
do
	local data = read(DIR .. "images/planche.png")
	local fmt, w, h = nil, nil, nil
	if data then
		fmt, w, h = imageSize(data)
	end
	check("planche contact presente (PNG)", fmt == "png" and (w or 0) > 800 and (h or 0) > 400)
	check("planche citee dans IMAGES.md", string.find(images, "planche.png", 1, true) ~= nil)
end
check(
	"IMAGES.md : tailles Roblox citees",
	string.find(images, "512×512", 1, true) ~= nil and string.find(images, "1920×1080", 1, true) ~= nil
)

-- 7. Rien de public : le kit rappelle l'etat prive et l'ordre « publie en live » ------------------------------------------
check("CHECKLIST : acces prive rappele", string.find(files["CHECKLIST_PUBLICATION.md"], "PRIVÉ", 1, true) ~= nil)
check(
	"CHECKLIST : public seulement sur « publie en live »",
	string.find(files["CHECKLIST_PUBLICATION.md"], "publie en live", 1, true) ~= nil
)
check(
	"CHECKLIST : DIAGNOSTICS a passer a false",
	string.find(files["CHECKLIST_PUBLICATION.md"], "DIAGNOSTICS", 1, true) ~= nil
)

print(string.format("publication : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
