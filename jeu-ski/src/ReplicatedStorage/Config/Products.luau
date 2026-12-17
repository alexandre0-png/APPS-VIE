-- Config/Products : passes et produits Robux, module UNIQUE des ids (CDC-SYNTHESE ; proposition détaillée : docs/PRODUITS-ROBUX.md).
-- EN VENTE depuis le 2026-12-16 sur l'ordre explicite de l'utilisateur (« publie en live ») : onSale = true ici et isForSale = true côté Roblox
-- (univers 10785783231). Mettre onSale = false ici coupe l'achat côté serveur même si Roblox le propose. L'expérience reste privée tant que sa visibilité n'est pas changée.
-- Aucun produit ne donne de vitesse, de puissance, de hasard payant ni d'objet utilisable seulement avec Robux
-- dans une épreuve : les objets vendus sont cosmétiques (Config/Items) ou du confort (emplacements de tenues).
-- Prix en Robux = valeurs PROPOSÉES, à valider par l'utilisateur.

local Products = {}

-- Passes (achat unique, vérifiés côté serveur par UserOwnsGamePassAsync : GamePassService).
Products.GamePasses = {
	-- Fusionne VIP Station, VIP Premium, salon VIP, animations, emplacements d'équipement, personnalisation avancée.
	station_vip = {
		nameKey = "product.station_vip.name",
		descKey = "product.station_vip.desc",
		iconFile = "assets/icones/station_vip.png", -- source ; iconAsset = image téléversée et approuvée (assets/icones/ids.json)
		iconAsset = "rbxassetid://124602960010039",
		id = 2124996002,
		robux = 299,
		onSale = true,
		-- Tout ce qui est annoncé existe (tests/colors.luau : « honnêteté de la vente »). outfitSlots : 6 tenues. customColors :
		-- palette Config/Colors, sélecteur (écran Tenues) et rendu (AvatarRenderer). lounge : salon Lodge_VIP (Boutique.hasVip).
		perks = { outfitSlots = 6, lounge = true, customColors = true },
		items = { "helmet_vip", "bag_vip", "poles_vip", "emote_vip", "badge_vip" },
	},
	-- Fusionne Double XP et +50 % pièces. Multiplicateurs bornés par Economy.MaxMultiplier (tests/config.luau)
	-- et par les plafonds journaliers d'Economy (aucun contournement du plafond anti-farm).
	double_progress = {
		nameKey = "product.double_progress.name",
		descKey = "product.double_progress.desc",
		iconFile = "assets/icones/double_progress.png", -- source ; iconAsset = image téléversée et approuvée (assets/icones/ids.json)
		iconAsset = "rbxassetid://99507258345410",
		id = 2123943525,
		robux = 299,
		onSale = true,
		multiplier = { xp = 2, coins = 1.5 },
		-- Ne s'applique QU'À ces activités (descente libre, exploration). Jamais aux classements, records ni récompenses
		-- de compétition ou de bataille : GamePassService.multiplier(player, monnaie, activité) renvoie 1 ailleurs.
		appliesTo = { "descent", "exploration" },
	},
}

-- Produits consommables de pièces : AUCUN pour l'instant (décision centrale 2026-12-14 : les pièces ne servent qu'au
-- cosmétique et au confort, pas de vente de pièces). Table conservée (ReasonTable lit DevProducts[*].grant).
Products.DevProducts = {}

-- Packs cosmétiques et Season Pass premium (produits développeur ; contenu affiché AVANT l'achat par l'interface).
Products.Bundles = {
	starter = {
		nameKey = "product.starter.name",
		descKey = "product.starter.desc",
		iconFile = "assets/icones/starter.png", -- source ; iconAsset = image téléversée et approuvée (assets/icones/ids.json)
		iconAsset = "rbxassetid://75032578494119",
		id = 3746939836,
		robux = 99,
		onSale = true,
		items = { "jacket_pack_start", "helmet_pack_start", "goggles_pack_start" },
	},
	mountain = {
		nameKey = "product.mountain.name",
		descKey = "product.mountain.desc",
		iconFile = "assets/icones/mountain.png", -- source ; iconAsset = image téléversée et approuvée (assets/icones/ids.json)
		iconAsset = "rbxassetid://102156257110391",
		id = 3746939837,
		robux = 249,
		onSale = true,
		items = {
			"ski_pack_mountain",
			"board_pack_mountain",
			"bag_pack_mountain",
			"trail_pack_mountain",
			"badge_pack_mountain",
		},
	},
	-- Active la piste premium de la saison courante (Config/Season). > 300 R$ : confirmation de l'utilisateur requise.
	season_pass_premium = {
		nameKey = "product.season_pass_premium.name",
		descKey = "product.season_pass_premium.desc",
		iconFile = "assets/icones/season_pass.png", -- source ; iconAsset = image téléversée et approuvée (assets/icones/ids.json)
		iconAsset = "rbxassetid://115199592831158",
		id = 3746939835,
		robux = 399,
		onSale = true,
		season = true,
	},
}

-- Seuil au-delà duquel l'utilisateur doit confirmer chaque produit avant mise en vente.
Products.ConfirmAboveRobux = 1e9 -- plus de plafond de confirmation (instruction de l'utilisateur, 2026-12-16)

return Products
