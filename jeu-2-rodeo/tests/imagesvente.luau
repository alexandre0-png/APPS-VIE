-- Tests Lune des images de vente (lot v9_vente) : 27 images 512x512 PNG RGBA (une par produit du catalogue), ids d'assets
-- Approved dans ids_produits.json et identiques a ShopImages, textes de vente sans faute connue ni hasard, prix inchanges.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local ShopCatalog = require("../src/ReplicatedStorage/WildRush/ShopCatalog")
local ShopImages = require("../src/ReplicatedStorage/WildRush/ShopImages")
local ShopModel = require("../src/ReplicatedStorage/WildRush/ShopModel")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local DIR = "publication/images/produits/"
local function be32(s, i)
	local a, b, c, d = string.byte(s, i, i + 3)
	return a * 16777216 + b * 65536 + c * 256 + d
end

-- Prix de reference (PriceHint) : aucun prix ne change dans ce lot.
local PRICES = {
	VIP = 399,
	DoubleXP = 199,
	DoubleZoo = 249,
	MountSlot = 149,
	CustomPack = 149,
	DailyBonus = 99,
	SeasonPremium = 499,
	CoinsStarter = 99,
	CoinsExplorer = 299,
	Coins500 = 29,
	Coins2500 = 99,
	Coins10000 = 299,
	Coins30000 = 699,
	ZooPack = 499,
	Revive = 45,
	SkinGold = 99,
	SkinNeon = 149,
	SkinCrystal = 199,
	MythicAnimal = 399,
	SkinPack3 = 299,
	BossClassique = 99,
	BossRare = 199,
	BossEpique = 299,
	BossLegendaire = 499,
	ZooRename = 49,
	MissionMule = 799,
	FirstRodeoPack = 349,
}
local count = 0
for _ in pairs(PRICES) do
	count += 1
end
check("27 produits de reference", count == 27 and #ShopCatalog.Products == 27)

local ids = serde.decode("json", fs.readFile(DIR .. "ids_produits.json"))
local seen = {}
for _, p in ipairs(ShopCatalog.Products) do
	local k = p.Key
	check(k .. " : prix inchange (" .. tostring(PRICES[k]) .. ")", p.PriceHint == PRICES[k])
	local path = DIR .. k .. ".png"
	check(k .. " : image presente", fs.isFile(path))
	if fs.isFile(path) then
		local d = fs.readFile(path)
		check(
			k .. " : PNG 512x512 RGBA",
			string.sub(d, 1, 8) == "\137PNG\r\n\26\n"
				and be32(d, 17) == 512
				and be32(d, 21) == 512
				and string.byte(d, 26) == 6
		)
		check(k .. " : poids < 1 Mo", #d < 1000000)
	end
	local rec = ids[k]
	check(k .. " : id d'asset Approved", rec ~= nil and rec.moderation == "Approved" and rec.assetType == "Image")
	local id = rec and tonumber(rec.assetId)
	check(k .. " : id identique dans ShopImages", id ~= nil and ShopImages.Ids[k] == id)
	check(k .. " : id unique", id ~= nil and not seen[id])
	if id then
		seen[id] = true
	end
	check(k .. " : ShopImages.get", ShopImages.get(k) == "rbxassetid://" .. tostring(id))
end
check("planche contact presente", fs.isFile(DIR .. "planche_produits.png"))
check("ShopImages : cle inconnue -> nil", ShopImages.get("Inconnu") == nil and ShopImages.get(nil :: any) == nil)

-- Textes : pas de faute connue, pas de hasard, pas de fausse urgence.
local BAD = {
	"pieces",
	"piece ",
	"ameliore",
	"deja",
	"revive",
	"revivre",
	"  ",
	" ,",
	" .",
	"!!",
	"aléatoire",
	"mystère",
	"tirage",
	"dernière chance",
	"dernier jour",
	"vite",
	"limité",
	"gratuit",
	"pay to win",
	"garanti",
}
for _, p in ipairs(ShopCatalog.Products) do
	local parts = { p.Name }
	for _, line in ipairs(ShopModel.contents(p)) do
		table.insert(parts, line)
	end
	local text = table.concat(parts, " | ")
	local low = string.lower(text)
	local ok = true
	for _, w in ipairs(BAD) do
		if string.find(low, w, 1, true) then
			ok = false
			print("  mot suspect « " .. w .. " » dans " .. p.Key .. " : " .. text)
		end
	end
	check(p.Key .. " : texte de vente propre", ok)
	check(p.Key .. " : nom court (<= 40 caracteres)", (utf8.len(p.Name) or 99) <= 40)
	check(p.Key .. " : au moins une ligne de contenu", #ShopModel.contents(p) >= 1)
end

-- Chiffres des textes = chiffres du code
local function has(key, needle)
	return string.find(table.concat(ShopModel.contents(ShopCatalog.byKey(key)), " | "), needle, 1, true) ~= nil
end
check("Revive : 3 s de protection et 3 par course", has("Revive", "3 secondes") and has("Revive", "3 par course"))
check("Mule : x2 et 5 000 pieces au plus", has("MissionMule", "×2") and has("MissionMule", "5 000"))
check(
	"Pack Premier Rodeo : 10 000 pieces et 7 jours",
	has("FirstRodeoPack", "10\u{00A0}000") and has("FirstRodeoPack", "7 jours")
)
check("VIP : +5 %", has("VIP", "+5 %"))
check(
	"Pack de 3 skins : les trois skins listes",
	has("SkinPack3", "Skin doré") and has("SkinPack3", "Skin néon") and has("SkinPack3", "Skin cristallin")
)

-- LISTING.md : une ligne FR/EN par produit
local listing = fs.readFile("publication/LISTING.md")
for _, p in ipairs(ShopCatalog.Products) do
	check(
		p.Key .. " : ligne de vente dans LISTING.md (7b)",
		string.find(listing, "| " .. p.Key .. " | " .. p.Name .. " |", 1, true) ~= nil
	)
end

print(string.format("imagesvente : %d OK, %d echec(s)", passed, failed))
