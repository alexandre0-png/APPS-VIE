-- Config/Colors : couleurs personnalisées (avantage du passe Station VIP). Palette FIXE de 8 teintes, purement cosmétique,
-- choix par emplacement (veste, casque, pantalon). Aucun effet sur la performance. rgb = 0..255.

local Colors = {}

-- Passe requis (clé de Config/Products.GamePasses), vérifié côté serveur.
Colors.Pass = "station_vip"

Colors.Slots = { "jacket", "helmet", "pants" }

Colors.Palette = {
	{ id = "c1", nameKey = "color.snow", rgb = { 240, 245, 250 } },
	{ id = "c2", nameKey = "color.alpine_red", rgb = { 200, 40, 45 } },
	{ id = "c3", nameKey = "color.glacier_blue", rgb = { 60, 140, 210 } },
	{ id = "c4", nameKey = "color.pine_green", rgb = { 40, 110, 70 } },
	{ id = "c5", nameKey = "color.sunset_orange", rgb = { 235, 125, 40 } },
	{ id = "c6", nameKey = "color.aurora_violet", rgb = { 135, 85, 190 } },
	{ id = "c7", nameKey = "color.graphite", rgb = { 55, 60, 68 } },
	{ id = "c8", nameKey = "color.gold", rgb = { 215, 175, 55 } },
}

-- Valeur envoyée pour retirer une couleur (revenir à la couleur d'origine de l'objet).
Colors.None = "none"

return Colors
