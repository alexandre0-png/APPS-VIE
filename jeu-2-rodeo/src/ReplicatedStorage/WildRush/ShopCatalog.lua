-- ShopCatalog : catalogue Robux (donnees seulement). Source : Jeu-2-Rodeo-PROGRESSION-SAVANE-ET-ROBUX.md.
-- Id (Roblox) = produits CREES le 2026-12-05 et NON EN VENTE : aucun achat possible tant que la mise en vente n'est pas faite.
-- Aucun prix code ici : les prix sont sur Roblox (Jeu-2-Rodeo-PRODUITS-ROBUX.md).
-- Regle : les animaux, iles et progression restent gratuits. Un Game Pass ou un produit ne donne jamais de niveau.
local ShopCatalog = {}

-- Kind : "GamePass" (avantage permanent) ou "DeveloperProduct" (achat repetable).
-- Grant : ce que le serveur accorde (pieces, revive). Id = nil tant que non branche. PriceHint = indication de la spec.
ShopCatalog.Products = {
	{ Key = "VIP", Kind = "GamePass", Name = "VIP permanent", PriceHint = 399, Perks = { "badge VIP", "zone VIP au zoo", "tenues", "effets", "bonus modéré de pièces", "animations exclusives" }, Id = 2108156743 },
	{ Key = "DoubleXP", Kind = "GamePass", Name = "Double XP", PriceHint = 199, Perks = { "double XP en exploration" }, Id = 2111070690 },
	{ Key = "DoubleZoo", Kind = "GamePass", Name = "Double pièces du zoo", PriceHint = 249, Perks = { "double revenus éligibles du zoo" }, Id = 2108198771 },
	{ Key = "MountSlot", Kind = "GamePass", Name = "Emplacement de monture supplémentaire", PriceHint = 149, Perks = { "1 emplacement de monture de plus" }, Id = 2111012680 },
	{ Key = "CustomPack", Kind = "GamePass", Name = "Pack de personnalisation", PriceHint = 149, Perks = { "accessoires et cosmétiques" }, Id = 2109445720 },
	{ Key = "DailyBonus", Kind = "GamePass", Name = "Bonus de récompenses quotidiennes", PriceHint = 99, Perks = { "bonus cosmétique et récompenses" }, Id = 2109943625 },
	{ Key = "SeasonPremium", Kind = "GamePass", Name = "Pass saisonnier premium", PriceHint = 499, Id = 2110436759, Perks = { "skins rares", "animations", "effets de lasso", "decorations de zoo", "titres" } },
	{ Key = "CoinsStarter", Kind = "DeveloperProduct", Name = "Pack débutant", PriceHint = 99, Grant = { Coins = 2500 }, Id = 3740428272 },
	{ Key = "CoinsExplorer", Kind = "DeveloperProduct", Name = "Pack explorateur", PriceHint = 299, Grant = { Coins = 10000 }, Id = 3740428274 },
	{ Key = "Coins500", Kind = "DeveloperProduct", Name = "500 pièces", PriceHint = 29, Grant = { Coins = 500 }, Id = 3740428281 },
	{ Key = "Coins2500", Kind = "DeveloperProduct", Name = "2 500 pièces", PriceHint = 99, Grant = { Coins = 2500 }, Id = 3740428286 },
	{ Key = "Coins10000", Kind = "DeveloperProduct", Name = "10 000 pièces", PriceHint = 299, Grant = { Coins = 10000 }, Id = 3740428289 },
	{ Key = "Coins30000", Kind = "DeveloperProduct", Name = "30 000 pièces", PriceHint = 699, Grant = { Coins = 30000 }, Id = 3740428295 },
	{ Key = "Revive", Kind = "DeveloperProduct", Name = "Revive", PriceHint = nil, Grant = { Revive = true }, Id = 3740428299 },
	-- Credit de renommage du zoo : le nom est valide et applique cote serveur (ZooActions "rename"), jamais cru du client.
	{ Key = "ZooRename", Kind = "DeveloperProduct", Name = "Changement de nom du zoo", PriceHint = 49, Grant = { ZooNameCredit = true }, Id = 3740428310 },
}

ShopCatalog.Kinds = { GamePass = true, DeveloperProduct = true }

-- Categories de la boutique (partie 3 de la spec). ForSale = false tant que « publie en live » n'est pas donne :
-- le bouton d'achat reste desactive (aucune vente possible).
ShopCatalog.Categories = { "VIP", "Game Pass", "Packs", "Animaux et skins", "Pass saisonnier", "Pièces", "Objets cosmétiques" }
ShopCatalog.ForSale = false

-- Categorie d'affichage de chaque produit (une categorie par produit).
local CATEGORY = {
	VIP = "VIP", DoubleXP = "Game Pass", DoubleZoo = "Game Pass", MountSlot = "Game Pass",
	CustomPack = "Game Pass", DailyBonus = "Game Pass",
	SeasonPremium = "Pass saisonnier",
	CoinsStarter = "Packs", CoinsExplorer = "Packs",
	Coins500 = "Pièces", Coins2500 = "Pièces", Coins10000 = "Pièces", Coins30000 = "Pièces",
	Revive = "Objets cosmétiques",
	ZooRename = "Objets cosmétiques",
}
-- Confirmation avant achat : obligatoire au-dessus de 100 R$ (decision de la gestion).
ShopCatalog.CONFIRM_ABOVE = 100
function ShopCatalog.needsConfirm(product): boolean
	return (product.PriceHint or 0) > ShopCatalog.CONFIRM_ABOVE
end

function ShopCatalog.categoryOf(product): string
	return CATEGORY[product.Key] or "Objets cosmétiques"
end

function ShopCatalog.byKey(key: string)
	for _, p in ipairs(ShopCatalog.Products) do
		if p.Key == key then
			return p
		end
	end
	return nil
end

-- Produit lie a un identifiant Roblox (nil si pas encore branche).
function ShopCatalog.byId(id: number)
	if type(id) ~= "number" then
		return nil
	end
	for _, p in ipairs(ShopCatalog.Products) do
		if p.Id == id then
			return p
		end
	end
	return nil
end

-- Validation : liste d'erreurs (vide = valide).
function ShopCatalog.validate(): { string }
	local errors, keys, ids = {}, {}, {}
	for _, p in ipairs(ShopCatalog.Products) do
		if keys[p.Key] then
			table.insert(errors, "cle en double : " .. p.Key)
		end
		keys[p.Key] = true
		if not ShopCatalog.Kinds[p.Kind] then
			table.insert(errors, "type inconnu pour " .. p.Key)
		end
		if p.Id ~= nil then
			if ids[p.Id] then
				table.insert(errors, "identifiant en double : " .. tostring(p.Id))
			end
			ids[p.Id] = true
		end
		if p.Price ~= nil then
			table.insert(errors, "prix code en dur interdit (accord par produit) : " .. p.Key)
		end
		if p.Kind == "GamePass" and p.Grant ~= nil then
			table.insert(errors, "Game Pass sans effet de progression : " .. p.Key)
		end
		if p.Grant and p.Grant.Revive and p.Kind ~= "DeveloperProduct" then
			table.insert(errors, "revive reserve aux produits developpeur : " .. p.Key)
		end
	end
	return errors
end

return ShopCatalog
