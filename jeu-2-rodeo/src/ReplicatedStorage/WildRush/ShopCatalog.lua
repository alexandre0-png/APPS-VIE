-- ShopCatalog : catalogue Robux (donnees seulement). Source : Jeu-2-Rodeo-PROGRESSION-SAVANE-ET-ROBUX.md.
-- Id (Roblox) = produits crees le 2026-12-05 ; mis en vente le 2026-12-07 sur demande de l'utilisateur (« publie en live »).
-- Aucun prix code ici : les prix sont sur Roblox (Jeu-2-Rodeo-PRODUITS-ROBUX.md).
-- Regle : les animaux, iles et progression restent gratuits. Un Game Pass ou un produit ne donne jamais de niveau.
local Skins, Launch
if script and script.Parent then
	Skins = require(script.Parent:WaitForChild("Skins"))
	Launch = require(script.Parent:WaitForChild("Launch"))
else
	Skins = require("./Skins")
	Launch = require("./Launch")
end

local ShopCatalog = {}

-- Kind : "GamePass" (avantage permanent) ou "DeveloperProduct" (achat repetable).
-- Grant : ce que le serveur accorde (pieces, revive). Id = nil tant que non branche. PriceHint = indication de la spec.
ShopCatalog.Products = {
	{
		Key = "VIP",
		Kind = "GamePass",
		Name = "VIP permanent",
		PriceHint = 399,
		Perks = { "+5 % de pièces gagnées en course, pour toujours" }, -- seul avantage livre (Entitlements.VIP)
		Id = 2108156743,
	},
	{
		Key = "DoubleXP",
		Kind = "GamePass",
		Sale = false, -- effet masqué par Launch (SEASON_COUNTER) ; remettre Sale=true avec le drapeau
		Name = "Double Saison",
		PriceHint = 199,
		Perks = { "points de saison ×2 sur la piste de saison (cosmétique)" }, -- D5 : l'XP est devenue des points de saison
		Id = 2111070690,
	},
	{
		Key = "DoubleZoo",
		Kind = "GamePass",
		Name = "Double pièces du zoo",
		PriceHint = 249,
		Perks = { "×2 sur les pièces que ton zoo te rapporte à l’encaissement", "permanent : un seul achat" },
		Id = 2108198771,
	},
	{
		Key = "MountSlot",
		Kind = "GamePass",
		Sale = false, -- sans effet livre : retire de la vente tant que l'avantage n'existe pas
		Name = "Emplacement de monture supplémentaire",
		PriceHint = 149,
		Perks = { "1 emplacement de monture de plus (pas encore livré)" },
		Id = 2111012680,
	},
	{
		Key = "CustomPack",
		Kind = "GamePass",
		Sale = false, -- sans effet livre : retire de la vente tant que l'avantage n'existe pas
		Name = "Pack de personnalisation",
		PriceHint = 149,
		Perks = { "accessoires cosmétiques (pas encore livrés)" },
		Id = 2109445720,
	},
	{
		Key = "DailyBonus",
		Kind = "GamePass",
		Sale = false, -- sans effet livre : retire de la vente tant que l\'avantage n\'existe pas
		Name = "Bonus de récompenses quotidiennes",
		PriceHint = 99,
		Perks = { "bonus cosmétique sur les récompenses du jour (pas encore livré)" },
		Id = 2109943625,
	},
	{
		Key = "SeasonPremium",
		Kind = "GamePass",
		Sale = false, -- sans effet livre : retire de la vente tant que l\'avantage n\'existe pas
		Name = "Pass saisonnier premium",
		PriceHint = 499,
		Id = 2110436759,
		Perks = { "skins rares", "animations", "effets de lasso", "décorations de zoo", "titres (pas encore livrés)" },
	},
	{
		Key = "CoinsStarter",
		Kind = "DeveloperProduct",
		Name = "Pack débutant",
		PriceHint = 99,
		Grant = { Coins = 2500 },
		Id = 3740428272,
	},
	{
		Key = "CoinsExplorer",
		Kind = "DeveloperProduct",
		Name = "Pack explorateur",
		PriceHint = 299,
		Grant = { Coins = 10000 },
		Id = 3740428274,
	},
	{
		Key = "Coins500",
		Kind = "DeveloperProduct",
		Name = "500 pièces",
		PriceHint = 29,
		Grant = { Coins = 500 },
		Id = 3740428281,
	},
	{
		Key = "Coins2500",
		Kind = "DeveloperProduct",
		Name = "2 500 pièces",
		PriceHint = 99,
		Grant = { Coins = 2500 },
		Id = 3740428286,
	},
	{
		Key = "Coins10000",
		Kind = "DeveloperProduct",
		Name = "10 000 pièces",
		PriceHint = 299,
		Grant = { Coins = 10000 },
		Id = 3740428289,
	},
	{
		Key = "Coins30000",
		Kind = "DeveloperProduct",
		Name = "30 000 pièces",
		PriceHint = 699,
		Grant = { Coins = 30000 },
		Id = 3740428295,
	},
	{
		Key = "ZooPack",
		Kind = "DeveloperProduct",
		Sale = false, -- effet masqué par Launch (ZOO_TABS_ADVANCED : objets posables seulement dans CONSTRUIRE) ; remettre Sale=true avec le drapeau
		Name = "Pack zoo premium",
		PriceHint = 499,
		Grant = { Zoo = "zoo_pack" },
		Perks = {
			"2 fontaines, 4 arbres de cristal, 2 arches de glace",
			"1 sol doré, 1 porte dorée, 1 statue de dragon, 1 boutique photo",
			"cosmétique pur",
		},
		Id = 3740428277,
	},
	{
		Key = "Revive",
		Kind = "DeveloperProduct",
		Name = "Seconde chance", -- D4 : reste a 45 R$, 3 par course au maximum (seconde chance en pieces comprise)
		PriceHint = 45,
		Grant = { Revive = true },
		Perks = {
			"tu repars loin de l’obstacle, protégé 3 secondes",
			"3 par course au maximum, seconde chance en pièces comprise",
		},
		Id = 3740428299,
	},
	{
		Key = "SkinGold",
		Kind = "DeveloperProduct",
		Name = "Skin doré",
		PriceHint = 99,
		Grant = { Skins = { "gold" } },
		Id = 3740428317,
	},
	{
		Key = "SkinNeon",
		Kind = "DeveloperProduct",
		Name = "Skin néon",
		PriceHint = 149,
		Grant = { Skins = { "neon" } },
		Id = 3740428326,
	},
	{
		Key = "SkinCrystal",
		Kind = "DeveloperProduct",
		Name = "Skin cristallin",
		PriceHint = 199,
		Grant = { Skins = { "crystal" } },
		Id = 3740428331,
	},
	{
		Key = "MythicAnimal",
		Kind = "DeveloperProduct",
		Name = "Teinte mythique",
		PriceHint = 399,
		Grant = { Skins = { "mythic_animal" } },
		Id = 3740428333,
	},
	{
		Key = "SkinPack3",
		Kind = "DeveloperProduct",
		Name = "Pack de 3 skins",
		PriceHint = 299,
		Grant = { Skins = { "gold", "neon", "crystal" } },
		Id = 3740428340,
	},
	{
		Key = "BossClassique",
		Kind = "DeveloperProduct",
		Name = "Lion ancestral classique",
		PriceHint = 99,
		Grant = { Skins = { "boss_classique" } },
		Id = 3740428343,
	},
	{
		Key = "BossRare",
		Kind = "DeveloperProduct",
		Name = "Lion ancestral rare",
		PriceHint = 199,
		Grant = { Skins = { "boss_rare" } },
		Id = 3740428345,
	},
	{
		Key = "BossEpique",
		Kind = "DeveloperProduct",
		Name = "Lion ancestral épique",
		PriceHint = 299,
		Grant = { Skins = { "boss_epique" } },
		Id = 3740428351,
	},
	{
		Key = "BossLegendaire",
		Kind = "DeveloperProduct",
		Name = "Lion ancestral légendaire",
		PriceHint = 499,
		Grant = { Skins = { "boss_legendaire" } },
		Id = 3740428357,
	},
	-- Credit de renommage du zoo : le nom est valide et applique cote serveur (ZooActions "rename"), jamais cru du client.
	{
		Key = "ZooRename",
		Kind = "DeveloperProduct",
		Sale = false, -- effet masqué par Launch (ZOO_TABS_ADVANCED : renommage dans la partie avancée du zoo) ; remettre Sale=true avec le drapeau
		Name = "Changement de nom du zoo",
		PriceHint = 49,
		Grant = { ZooNameCredit = true },
		Perks = { "1 changement de nom pour ton zoo", "le nom est vérifié avant d’être appliqué" },
		Id = 3740428310,
	},
	-- Mule de mission (avantage de confort, jamais de niveau) : MuleUntil (os.time) repousse de MuleDays jours ;
	-- tant qu'elle est active : missions sans delai de renouvellement et recompenses de completion x2 (plafonnees).
	-- Produits crees cote Roblox le 2026-12-07, HORS VENTE sur la plateforme (isForSale=false) jusqu'a « publie en live ».
	{
		Key = "MissionMule",
		Kind = "DeveloperProduct",
		Name = "Mule de mission",
		PriceHint = 799,
		Grant = { MuleDays = 36500 }, -- permanent
		Perks = { "pièces des missions du jour et de la semaine ×2", "5 000 pièces au plus par récompense" },
		Id = 3741273028,
	},
	-- Pack Premier Rodeo : achat unique par joueur (OneTimePacks du profil), seulement les NewPlayerDays premiers
	-- jours du compte (FirstSeen). Meme regle appliquee a l'invite (Purchases.eligible) et au recu (Purchases.decide).
	{
		Key = "FirstRodeoPack",
		Kind = "DeveloperProduct",
		Name = "Pack Premier Rodéo",
		PriceHint = 349,
		-- D6 : 10 000 pieces (etait 100 000) + 7 jours de Mule + decor exclusif du zoo (cosmetique pur, ZooData.BonusDecor :
		-- livre une seule fois par le zoo, au recu et, au besoin, a la connexion suivante).
		Grant = { MuleDays = 7, Coins = 10000, BonusDecor = "FirstRodeoPack" },
		-- La ligne « decoration » n'est annoncee que si le decor est visible (ZOO_TABS_ADVANCED : pose dans CONSTRUIRE) :
		-- voir la boucle FIRST_RODEO_DECOR_PERK plus bas. Le decor reste livre dans l'inventaire du zoo (sans effet visible).
		Perks = {
			"pièces des missions du jour et de la semaine ×2 pendant 7 jours",
			"une seule fois par joueur",
			"réservé aux 7 premiers jours du compte",
		},
		OncePerPlayer = true,
		NewPlayerDays = 7,
		Id = 3741273029,
	},
}

-- Contenu exact affiche avant achat : un produit de skins liste ses skins (fixe, aucun hasard) et dit sur quoi ils s'equipent.
for _, p in ipairs(ShopCatalog.Products) do
	if p.Grant and p.Grant.Skins and p.Perks == nil then
		local names, anySpecies, onlySpecies = {}, false, nil
		for _, id in ipairs(p.Grant.Skins) do
			local skin = Skins.find(id)
			table.insert(names, skin and skin.Name or id)
			if skin and skin.Species == "*" then
				anySpecies = true
			elseif skin then
				onlySpecies = skin.Species
			end
		end
		local first = #names == 1 and ("1 skin : " .. names[1]) or ("contient : " .. table.concat(names, ", "))
		local where = anySpecies and "s’équipe sur n’importe quelle espèce"
			or ("s’équipe sur le " .. tostring(onlySpecies))
		p.Perks = { first, where, "cosmétique, aucun effet de progression" }
	end
end

-- Ligne « decoration » du Pack Premier Rodeo : affichee seulement quand le decor est visible pour le joueur.
ShopCatalog.FIRST_RODEO_DECOR_PERK = "décoration exclusive du zoo : Totem du premier rodéo (cosmétique)"
if Launch.on("ZOO_TABS_ADVANCED") then
	for _, p in ipairs(ShopCatalog.Products) do
		if p.Key == "FirstRodeoPack" then
			table.insert(p.Perks, 3, ShopCatalog.FIRST_RODEO_DECOR_PERK)
		end
	end
end

-- Dependances produit -> drapeau Launch : l'effet du produit n'est visible que si le drapeau est vrai. Un produit liste
-- ici doit porter Sale = false tant que son drapeau est faux (verifie par tests/shoplaunch.luau).
ShopCatalog.LaunchDeps = {
	DoubleXP = "SEASON_COUNTER", -- points de saison : compteur et ligne de fin masques
	ZooPack = "ZOO_TABS_ADVANCED", -- objets du zoo : posables seulement dans CONSTRUIRE
	ZooRename = "ZOO_TABS_ADVANCED", -- renommage : partie avancee de l'ecran du zoo
	SeasonPremium = "SEASON_COUNTER", -- piste de saison
}

ShopCatalog.MAX_MULE_DAYS = 36500 -- 100 ans : borne de MuleDays (permanent = 36500)
ShopCatalog.MAX_GRANT_COINS = 1000000 -- borne d'un octroi de pieces par produit
ShopCatalog.Kinds = { GamePass = true, DeveloperProduct = true }

-- Un produit est achetable seulement si la boutique est ouverte, s'il est branche (Id) et s'il livre un effet (Sale ~= false).
function ShopCatalog.onSale(product): boolean
	return ShopCatalog.ForSale == true and product ~= nil and product.Id ~= nil and product.Sale ~= false
end

-- Categories de la boutique (partie 3 de la spec). ForSale = true depuis « publie en live » (utilisateur) :
-- le bouton d'achat est actif pour les produits ayant un Id.
ShopCatalog.Categories =
	{ "VIP", "Game Pass", "Packs", "Animaux et skins", "Pass saisonnier", "Pièces", "Objets cosmétiques" }
ShopCatalog.ForSale = true -- mise en vente : « publie en live » donne par l'utilisateur (version 60)

-- Categorie d'affichage de chaque produit (une categorie par produit).
local CATEGORY = {
	VIP = "VIP",
	DoubleXP = "Game Pass",
	DoubleZoo = "Game Pass",
	MountSlot = "Game Pass",
	CustomPack = "Game Pass",
	DailyBonus = "Game Pass",
	SeasonPremium = "Pass saisonnier",
	CoinsStarter = "Packs",
	CoinsExplorer = "Packs",
	Coins500 = "Pièces",
	Coins2500 = "Pièces",
	Coins10000 = "Pièces",
	Coins30000 = "Pièces",
	Revive = "Objets cosmétiques",
	SkinGold = "Animaux et skins",
	SkinNeon = "Animaux et skins",
	SkinCrystal = "Animaux et skins",
	MythicAnimal = "Animaux et skins",
	SkinPack3 = "Animaux et skins",
	BossClassique = "Animaux et skins",
	BossRare = "Animaux et skins",
	BossEpique = "Animaux et skins",
	BossLegendaire = "Animaux et skins",
	ZooRename = "Objets cosmétiques",
	MissionMule = "Packs",
	FirstRodeoPack = "Packs",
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
		if p.Grant and p.Grant.Skins then
			if p.Kind ~= "DeveloperProduct" then
				table.insert(errors, "skins reserves aux produits developpeur : " .. p.Key)
			end
			for _, id in ipairs(p.Grant.Skins) do
				if Skins.find(id) == nil then
					table.insert(errors, "skin inconnu dans " .. p.Key .. " : " .. tostring(id))
				end
			end
		end
		if p.Grant and p.Grant.Revive and p.Kind ~= "DeveloperProduct" then
			table.insert(errors, "revive reserve aux produits developpeur : " .. p.Key)
		end
		if p.Grant and p.Grant.MuleDays ~= nil then
			local d = p.Grant.MuleDays
			if p.Kind ~= "DeveloperProduct" then
				table.insert(errors, "mule reservee aux produits developpeur : " .. p.Key)
			end
			if type(d) ~= "number" or d ~= math.floor(d) or d < 1 or d > ShopCatalog.MAX_MULE_DAYS then
				table.insert(errors, "MuleDays hors bornes (1 a " .. ShopCatalog.MAX_MULE_DAYS .. ") : " .. p.Key)
			end
		end
		if p.Grant and p.Grant.Coins ~= nil then
			local c = p.Grant.Coins
			if type(c) ~= "number" or c ~= math.floor(c) or c < 1 or c > ShopCatalog.MAX_GRANT_COINS then
				table.insert(errors, "Coins hors bornes dans " .. p.Key)
			end
		end
		if p.OncePerPlayer ~= nil and p.OncePerPlayer ~= true then
			table.insert(errors, "OncePerPlayer doit etre vrai ou absent : " .. p.Key)
		end
		if p.NewPlayerDays ~= nil then
			local d = p.NewPlayerDays
			if type(d) ~= "number" or d ~= math.floor(d) or d < 1 or d > 365 then
				table.insert(errors, "NewPlayerDays hors bornes : " .. p.Key)
			end
			if p.OncePerPlayer ~= true then
				table.insert(errors, "NewPlayerDays exige OncePerPlayer : " .. p.Key)
			end
		end
	end
	return errors
end

return ShopCatalog
