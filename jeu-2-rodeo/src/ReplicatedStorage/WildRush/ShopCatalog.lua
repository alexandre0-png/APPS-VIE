-- ShopCatalog : catalogue Robux (donnees seulement). Source : Jeu-2-Rodeo-PROGRESSION-SAVANE-ET-ROBUX.md.
-- AUCUN prix ni identifiant ici : Id (Roblox) est a brancher, Price (Robux) n'est applique qu'apres accord explicite par produit.
-- Regle : les animaux, iles et progression restent gratuits. Un Game Pass ou un produit ne donne jamais de niveau.
local ShopCatalog = {}

-- Kind : "GamePass" (avantage permanent) ou "DeveloperProduct" (achat repetable).
-- Grant : ce que le serveur accorde (pieces, revive). Id = nil tant que non branche. PriceHint = indication de la spec.
ShopCatalog.Products = {
	{ Key = "VIP", Kind = "GamePass", Name = "VIP permanent", PriceHint = 399, Perks = { "badge VIP", "zone VIP au zoo", "tenues", "effets", "bonus modéré de pièces", "animations exclusives" } },
	{ Key = "DoubleXP", Kind = "GamePass", Name = "Double XP", PriceHint = 199, Perks = { "double XP en exploration" } },
	{ Key = "DoubleZoo", Kind = "GamePass", Name = "Double pièces du zoo", PriceHint = 249, Perks = { "double revenus éligibles du zoo" } },
	{ Key = "MountSlot", Kind = "GamePass", Name = "Emplacement de monture supplémentaire", PriceHint = 149, Perks = { "1 emplacement de monture de plus" } },
	{ Key = "CustomPack", Kind = "GamePass", Name = "Pack de personnalisation", PriceHint = 149, Perks = { "accessoires et cosmétiques" } },
	{ Key = "DailyBonus", Kind = "GamePass", Name = "Bonus de récompenses quotidiennes", PriceHint = 99, Perks = { "bonus cosmétique et récompenses" } },
	{ Key = "CoinsStarter", Kind = "DeveloperProduct", Name = "Pack débutant", PriceHint = 99, Grant = { Coins = 2500 } },
	{ Key = "CoinsExplorer", Kind = "DeveloperProduct", Name = "Pack explorateur", PriceHint = 299, Grant = { Coins = 10000 } },
	{ Key = "Coins500", Kind = "DeveloperProduct", Name = "500 pièces", PriceHint = 29, Grant = { Coins = 500 } },
	{ Key = "Coins2500", Kind = "DeveloperProduct", Name = "2 500 pièces", PriceHint = 99, Grant = { Coins = 2500 } },
	{ Key = "Coins10000", Kind = "DeveloperProduct", Name = "10 000 pièces", PriceHint = 299, Grant = { Coins = 10000 } },
	{ Key = "Coins30000", Kind = "DeveloperProduct", Name = "30 000 pièces", PriceHint = 699, Grant = { Coins = 30000 } },
	{ Key = "Revive", Kind = "DeveloperProduct", Name = "Revive", PriceHint = nil, Grant = { Revive = true } },
}

ShopCatalog.Kinds = { GamePass = true, DeveloperProduct = true }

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
