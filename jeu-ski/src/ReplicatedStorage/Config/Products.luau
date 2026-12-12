-- Config/Products : passes et produits Robux, module UNIQUE des ids (CDC-SYNTHESE ; proposition détaillée : docs/PRODUITS-ROBUX.md).
-- RIEN N'EST EN VENTE : id = 0 (non créé sur Roblox) et onSale = false partout. La mise en vente exige un ordre
-- explicite de l'utilisateur ; tout prix > ConfirmAboveRobux exige sa confirmation produit par produit.
-- Aucun produit ne donne de vitesse, de puissance, de hasard payant ni d'objet utilisable seulement avec Robux
-- dans une épreuve : les objets vendus sont cosmétiques (Config/Items) ou du confort (emplacements de tenues).
-- Prix en Robux = valeurs PROPOSÉES, à valider par l'utilisateur.

local Products = {}

-- Passes (achat unique, vérifiés côté serveur par UserOwnsGamePassAsync : GamePassService).
Products.GamePasses = {
	-- Fusionne VIP Station, VIP Premium, salon VIP, animations, emplacements d'équipement, personnalisation avancée.
	station_vip = {
		id = 0,
		robux = 299,
		onSale = false,
		perks = { outfitSlots = 6, lounge = true, customColors = true },
		items = { "helmet_vip", "bag_vip", "poles_vip", "emote_vip", "badge_vip" },
	},
	-- Fusionne Double XP et +50 % pièces. Multiplicateurs bornés par Economy.MaxMultiplier (tests/config.luau)
	-- et par les plafonds journaliers d'Economy (aucun contournement du plafond anti-farm).
	double_progress = {
		id = 0,
		robux = 299,
		onSale = false,
		multiplier = { xp = 2, coins = 1.5 },
	},
}

-- Produits consommables (ProcessReceipt idempotent : DeveloperProductService). grant = montants versés (Economy.grant "purchase").
Products.DevProducts = {
	coins_5000 = { id = 0, robux = 79, onSale = false, grant = { coins = 5000 } },
	coins_12000 = { id = 0, robux = 149, onSale = false, grant = { coins = 12000 } },
	coins_30000 = { id = 0, robux = 299, onSale = false, grant = { coins = 30000 } },
}

-- Packs et Season Pass premium (produits développeur ; contenu affiché AVANT l'achat par l'interface).
Products.Bundles = {
	starter = {
		id = 0,
		robux = 99,
		onSale = false,
		grant = { coins = 2000 },
		items = { "jacket_pack_start", "helmet_pack_start", "goggles_pack_start" },
	},
	mountain = {
		id = 0,
		robux = 249,
		onSale = false,
		grant = { coins = 8000 },
		items = {
			"ski_pack_mountain",
			"board_pack_mountain",
			"bag_pack_mountain",
			"trail_pack_mountain",
			"badge_pack_mountain",
		},
	},
	-- Active la piste premium de la saison courante (Config/Season). > 300 R$ : confirmation de l'utilisateur requise.
	season_pass_premium = { id = 0, robux = 399, onSale = false, season = true },
}

-- Seuil au-delà duquel l'utilisateur doit confirmer chaque produit avant mise en vente.
Products.ConfirmAboveRobux = 300

return Products
