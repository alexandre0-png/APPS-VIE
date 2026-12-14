-- Config/Products : passes et produits Robux, module UNIQUE des ids (CDC-SYNTHESE, INDICATIF).
-- RIEN N'EST EN VENTE : id = 0 (non créé) et onSale = false partout. La mise en vente exige un ordre explicite
-- de l'utilisateur ; tout prix > 300 R$ exige sa confirmation produit par produit.
-- Les passes ne donnent jamais de vitesse ni de puissance (pas de pay-to-win).

local Products = {}

Products.GamePasses = {
	vip_station = { id = 0, robux = 299, onSale = false },
	vip_premium = { id = 0, robux = 499, onSale = false },
	double_xp = { id = 0, robux = 249, onSale = false, multiplier = { xp = 2 } },
	coins_boost = { id = 0, robux = 299, onSale = false, multiplier = { coins = 1.5 } },
	equipment_slots = { id = 0, robux = 149, onSale = false },
	animations = { id = 0, robux = 99, onSale = false },
	vip_lounge = { id = 0, robux = 149, onSale = false },
	advanced_customization = { id = 0, robux = 199, onSale = false },
}

-- Produits consommables (ProcessReceipt idempotent, géré par la session Boutique). grant = montants versés.
Products.DevProducts = {
	coins_1000 = { id = 0, robux = 19, onSale = false, grant = { coins = 1000 } },
	coins_5000 = { id = 0, robux = 79, onSale = false, grant = { coins = 5000 } },
	coins_12000 = { id = 0, robux = 149, onSale = false, grant = { coins = 12000 } },
	coins_30000 = { id = 0, robux = 299, onSale = false, grant = { coins = 30000 } },
	coins_75000 = { id = 0, robux = 599, onSale = false, grant = { coins = 75000 } },
}

Products.Bundles = {
	starter = { id = 0, robux = 99, onSale = false },
	mountain = { id = 0, robux = 249, onSale = false },
	ultimate = { id = 0, robux = 499, onSale = false },
	season_pass_premium = { id = 0, robux = 399, onSale = false },
}

-- Seuil au-delà duquel l'utilisateur doit confirmer chaque produit avant mise en vente.
Products.ConfirmAboveRobux = 300

return Products
