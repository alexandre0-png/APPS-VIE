-- Theme : palette et police de l'interface (direction artistique savane, obsidian-studio/Jeux/Jeu-2-Rodeo-DIRECTION-ARTISTIQUE.md).
-- Module PUR : aucune API Roblox ici (donc testable sous Lune). Les couleurs sont des triplets RGB 0-255 ;
-- le client les convertit avec Color3.fromRGB(c[1], c[2], c[3]).
-- La police est donnee par son NOM ; le client la convertit avec Enum.Font[Theme.Font] (repli possible si le nom est inconnu).
local Theme = {}

Theme.Palette = {
	Olive = { 107, 125, 52 }, -- herbe vert olive
	Ochre = { 196, 140, 70 }, -- sol ocre
	Brick = { 176, 71, 44 }, -- canyon rouge brique
	SkyBlue = { 110, 190, 235 }, -- bleu ciel
	White = { 255, 255, 255 }, -- texte
	Outline = { 34, 24, 16 }, -- contour sombre (fond des panneaux et contour du texte)
	GuidePurple = { 128, 70, 176 }, -- bulle du guide (violet)
	GuideYellow = { 255, 214, 64 }, -- texte du guide (jaune)
	Pink = { 230, 110, 170 }, -- barre de dompte (rose)
	Yellow = { 240, 190, 60 }, -- barre de lasso (jaune)
	Cyan = { 150, 228, 238 }, -- lignes d'avantage d'habitat (cyan clair)
	CyanDull = { 108, 146, 158 }, -- niveaux pas encore atteints (cyan terne)
	SlateBlue = { 84, 108, 130 }, -- panneau gris-bleu de l'ecran « Habitat des X »
	-- Bloc-notes des missions (bleu a pince, papier creme) et carte d'ile (mer, ile grise, trajet jaune)
	PadBlue = { 52, 104, 176 }, -- couverture du bloc-notes
	PadPaper = { 246, 240, 222 }, -- feuille
	PadClip = { 170, 176, 188 }, -- pince metal
	PadInk = { 52, 40, 30 }, -- texte sur la feuille
	TabYellow = { 244, 196, 56 }, -- onglet actif
	TabBlue = { 70, 130, 210 }, -- onglet inactif
	Sea = { 62, 142, 204 }, -- fond de mer de la carte
	IslandGrey = { 150, 152, 150 }, -- ile de la carte
	PathYellow = { 248, 206, 72 }, -- trajet entre les etapes
	CheckGreen = { 76, 184, 92 }, -- case cochee, objectif termine
	LockGrey = { 96, 98, 106 }, -- etape verrouillee
	Orange = { 236, 142, 44 }, -- banniere de la Mule de mission
}

-- Boutons d'action : bleu, vert, rouge, violet (grands pour le tactile).
Theme.Button = {
	Blue = { 46, 120, 200 },
	Green = { 60, 150, 70 },
	Red = { 200, 55, 45 },
	Purple = { 125, 70, 170 },
}

-- Police de titre : nom d'Enum.Font. Le client fait Enum.Font[Theme.Font].
Theme.Font = "FredokaOne"

-- Epaisseur du contour sombre autour du texte (0 = opaque).
Theme.TextStrokeTransparency = 0

return Theme
