-- ShopPreview : description PURE (donnees seulement) de l'apercu 3D d'un article de boutique.
-- Le client (ShopUI) transforme cette description en ViewportFrame : modele reel s'il est disponible dans
-- ReplicatedStorage.WildRushShopPreview (nom = Template), sinon forme de repli construite avec les pieces de Parts.
-- Aucun hasard, aucun appel Roblox : testable sous Lune.
local Skins
if script and script.Parent then
	Skins = require(script.Parent:WaitForChild("Skins"))
else
	Skins = require("./Skins")
end

local ShopPreview = {}

ShopPreview.FOLDER = "WildRushShopPreview" -- dossier de ReplicatedStorage ou le serveur peut deposer les vrais modeles
ShopPreview.DEFAULT_COLOR = { 200, 200, 200 }
-- Espece montree (et recoloree par ShopUI) pour un skin applicable a toute espece (Species "*").
ShopPreview.TIER_SPECIES = "Lion"
-- Borne du dossier d'apercus rempli par le serveur (jamais plus de modeles que cela).
ShopPreview.MAX_MODELS = 16

local COIN = { 255, 205, 60 }
local PASS = { 110, 190, 235 }

-- Pieces de repli : { Shape, Size, Pos, ColorKey } ; ColorKey = "Main" (couleur de l'article) | "Dark" | "Light".
local function part(shape, size, pos, key)
	return { Shape = shape, Size = size, Pos = pos, Color = key or "Main" }
end

ShopPreview.Fallbacks = {
	-- silhouette d'animal (montures / skins) : corps, tete, quatre pattes
	mount = {
		part("Block", { 2, 1.4, 3.2 }, { 0, 1.6, 0 }),
		part("Block", { 1.1, 1.1, 1.2 }, { 0, 2.3, 2 }, "Light"),
		part("Block", { 0.4, 1.2, 0.4 }, { -0.7, 0.6, 1.2 }, "Dark"),
		part("Block", { 0.4, 1.2, 0.4 }, { 0.7, 0.6, 1.2 }, "Dark"),
		part("Block", { 0.4, 1.2, 0.4 }, { -0.7, 0.6, -1.2 }, "Dark"),
		part("Block", { 0.4, 1.2, 0.4 }, { 0.7, 0.6, -1.2 }, "Dark"),
	},
	-- pile de pieces
	coins = {
		part("Cylinder", { 0.4, 2.4, 2.4 }, { 0, 0.2, 0 }),
		part("Cylinder", { 0.4, 2.4, 2.4 }, { 0.2, 0.6, 0.1 }, "Light"),
		part("Cylinder", { 0.4, 2.4, 2.4 }, { -0.1, 1, -0.1 }),
	},
	-- coffre ouvert au contenu connu (pack a contenu fixe)
	pack = {
		part("Block", { 3, 1.6, 2 }, { 0, 0.8, 0 }, "Dark"),
		part("Block", { 3.2, 0.5, 2.2 }, { 0, 1.85, 0 }),
		part("Block", { 0.5, 0.6, 0.3 }, { 0, 1.5, 1.05 }, "Light"),
	},
	-- laissez-passer (Game Pass) : plaque avec une etoile
	pass = {
		part("Block", { 3.4, 2.2, 0.4 }, { 0, 1.4, 0 }),
		part("Sphere", { 1.1, 1.1, 1.1 }, { 0, 1.4, 0.4 }, "Light"),
	},
	-- seconde chance : coeur stylise (deux spheres + cube pivote)
	revive = {
		part("Sphere", { 1.6, 1.6, 1.6 }, { -0.7, 1.7, 0 }),
		part("Sphere", { 1.6, 1.6, 1.6 }, { 0.7, 1.7, 0 }),
		part("Block", { 1.6, 1.6, 1.6 }, { 0, 1.1, 0 }, "Light"),
	},
	-- ecriteau (renommage)
	tag = {
		part("Block", { 3, 1.2, 0.3 }, { 0, 1.4, 0 }),
		part("Block", { 0.3, 1.6, 0.3 }, { -1.6, 0.8, 0 }, "Dark"),
		part("Block", { 0.3, 1.6, 0.3 }, { 1.6, 0.8, 0 }, "Dark"),
	},
}

-- Genre d'apercu par produit (une entree par cle du catalogue ; le reste retombe sur le genre du produit).
local KIND_OF = {
	VIP = "pass",
	DoubleXP = "pass",
	DoubleZoo = "pass",
	MountSlot = "mount",
	CustomPack = "pack",
	DailyBonus = "pass",
	SeasonPremium = "pass",
	CoinsStarter = "coins",
	CoinsExplorer = "coins",
	Coins500 = "coins",
	Coins2500 = "coins",
	Coins10000 = "coins",
	Coins30000 = "coins",
	ZooPack = "pack",
	Revive = "revive",
	ZooRename = "tag",
	MissionMule = "mount",
	FirstRodeoPack = "pack",
}

-- Nom du modele reel cherche dans le dossier d'apercus : nom de l'article (cle du catalogue) ; pour un skin,
-- espece de l'animal montre (le skin ne fait que le recolorer).
local function colorOf(product)
	local grant = product.Grant
	if grant and grant.Skins and grant.Skins[1] then
		local skin = Skins.find(grant.Skins[1])
		if skin then
			return { skin.Color[1], skin.Color[2], skin.Color[3] }, skin
		end
	end
	local kind = KIND_OF[product.Key]
	if kind == "coins" then
		return { COIN[1], COIN[2], COIN[3] }
	elseif kind == "pass" then
		return { PASS[1], PASS[2], PASS[3] }
	end
	return { ShopPreview.DEFAULT_COLOR[1], ShopPreview.DEFAULT_COLOR[2], ShopPreview.DEFAULT_COLOR[3] }
end

local function shade(c, f)
	return {
		math.clamp(math.floor(c[1] * f), 0, 255),
		math.clamp(math.floor(c[2] * f), 0, 255),
		math.clamp(math.floor(c[3] * f), 0, 255),
	}
end

-- Description d'apercu d'un produit : { Kind, Template, Species, Colors = {Main,Dark,Light}, Parts, Skins = {ids} }.
-- Un produit avec plusieurs skins (pack) liste tous ses skins : l'interface peut les montrer cote a cote.
function ShopPreview.describe(product)
	if type(product) ~= "table" then
		return nil
	end
	local main, skin = colorOf(product)
	local kind = KIND_OF[product.Key]
	local species
	if skin then
		kind = "mount"
		species = skin.Species ~= "*" and skin.Species or ShopPreview.TIER_SPECIES
	end
	kind = kind or "pack"
	local skinIds = {}
	if product.Grant and product.Grant.Skins then
		for _, id in ipairs(product.Grant.Skins) do
			table.insert(skinIds, id)
		end
	end
	return {
		Kind = kind,
		Template = product.Key,
		Species = species,
		Colors = { Main = main, Dark = shade(main, 0.6), Light = shade(main, 1.25) },
		Parts = ShopPreview.Fallbacks[kind],
		Skins = skinIds,
	}
end

-- Noms (especes) des modeles d'apercu que le serveur depose dans le dossier FOLDER : une entree par espece de skin
-- vendu ou possible (skins d'espece + espece montree pour les skins « toutes especes »). Ordre alphabetique, borne.
function ShopPreview.names()
	local seen, out = {}, {}
	for _, skin in ipairs(Skins.List) do
		local sp = skin.Species ~= "*" and skin.Species or ShopPreview.TIER_SPECIES
		if type(sp) == "string" and not seen[sp] then
			seen[sp] = true
			table.insert(out, sp)
		end
	end
	table.sort(out)
	while #out > ShopPreview.MAX_MODELS do
		table.remove(out)
	end
	return out
end

-- Couleurs d'un skin donne (pour un pack : une pastille par skin). nil si inconnu.
function ShopPreview.skinColors(id)
	local skin = Skins.find(id)
	if not skin then
		return nil
	end
	local main = { skin.Color[1], skin.Color[2], skin.Color[3] }
	return { Main = main, Dark = shade(main, 0.6), Light = shade(main, 1.25) }
end

return ShopPreview
