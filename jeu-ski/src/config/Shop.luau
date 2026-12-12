-- Config/Shop : réglages de la boutique en pièces, des tenues et de l'aperçu 3D (VALEURS DE TEST).

local Shop = {}

-- Tenues sauvegardées.
Shop.Outfits = {
	baseSlots = 3, -- tous les joueurs
	maxNameLength = 20,
}

-- Aperçu 3D sur le personnage du joueur (spécification du contrôleur : docs/BOUTIQUE.md). Purement client, aucun achat.
Shop.Preview = {
	turntableDegPerSecond = 28,
	cameraDistance = 9,
	cameraHeight = 2.2,
	fov = 38,
	zoomRange = { 5, 14 },
	maxPreviewItems = 8, -- objets essayés simultanément
}

-- Délai minimal entre deux achats d'un même joueur (secondes) : en plus de la limite de fréquence des remotes.
Shop.PurchaseCooldown = 0.5

return Shop
