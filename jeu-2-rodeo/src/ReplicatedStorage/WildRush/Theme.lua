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

-- STYLE UNIQUE DES MENUS (refonte C2, references zoo_ref_habitat.jpg / zoo_ref_avantages.jpg) : panneaux bleu-gris
-- arrondis a bord sombre, cartes cyan clair a bord sombre, titres en casse mixte epais avec contour, gros boutons a
-- relief deux tons (vert « Jouer », brun « Retour »), pastilles rouges de notification. Tous les ecrans 2D des menus
-- (zoo, habitat, avantages, album, carte, missions, boutique, caisses, « Continuer ? », fin de course) lisent ces jetons.
Theme.UI = {
	Panel = { 78, 98, 120 }, -- fond des panneaux (bleu-gris)
	PanelDeep = { 58, 74, 94 }, -- bandeau de titre, zones creusees
	PanelEdge = { 34, 44, 58 }, -- bord sombre des panneaux et des cartes
	Card = { 160, 238, 248 }, -- carte cyan clair
	CardDull = { 118, 156, 170 }, -- carte inactive / verrouillee
	CardText = { 30, 42, 56 }, -- texte sombre sur carte claire
	TitleText = { 176, 244, 252 }, -- titre cyan sur bandeau sombre
	Text = { 255, 255, 255 }, -- texte clair sur panneau
	TextMuted = { 206, 218, 230 }, -- texte secondaire sur panneau
	Coin = { 255, 206, 64 }, -- pieces
	Badge = { 230, 46, 46 }, -- pastille rouge de notification
	Veil = { 12, 18, 28 }, -- voile derriere un panneau plein ecran
	Shadow = { 0, 0, 0 }, -- ombre douce
	Segment = { 150, 236, 248 }, -- segment de niveau atteint
	SegmentOff = { 50, 64, 80 }, -- segment de niveau futur
}

-- Boutons a relief (Face = dessus, Edge = levre du dessous, plus sombre).
Theme.Buttons = {
	Play = { Face = { 104, 200, 84 }, Edge = { 56, 130, 46 } }, -- vert « Jouer »
	Back = { Face = { 200, 112, 82 }, Edge = { 128, 62, 42 } }, -- brun « Retour »
	Blue = { Face = { 70, 150, 222 }, Edge = { 36, 92, 150 } },
	Gold = { Face = { 240, 186, 52 }, Edge = { 170, 120, 24 } },
	Purple = { Face = { 146, 92, 206 }, Edge = { 92, 54, 140 } },
	Red = { Face = { 214, 64, 54 }, Edge = { 140, 34, 28 } },
	Off = { Face = { 112, 120, 130 }, Edge = { 70, 76, 84 } }, -- desactive
}

Theme.Radius = { Panel = 18, Card = 14, Button = 14, Badge = 999 }
Theme.Stroke = { Panel = 3, Card = 2, Title = 2 }
Theme.MinText = 16 -- aucune police de menu sous 16 px
Theme.MinTouch = 44 -- aucune cible tactile sous 44 px
Theme.OpenTime = 0.16 -- animation d'ouverture courte (s)
Theme.ShadowOffset = 4 -- ombre douce decalee (px)
Theme.ShadowTransparency = 0.65

-- Tailles de police des menus (px) selon la hauteur de l'ecran : jamais sous Theme.MinText.
-- kind = "Title" | "Big" | "Body" | "Small" | "Button".
local SIZE = {
	Title = { 0.036, 24, 36 },
	Big = { 0.05, 28, 48 },
	Body = { 0.024, 18, 22 },
	Small = { 0.02, 16, 18 },
	Button = { 0.03, 20, 34 },
}
function Theme.textSize(kind: string, viewH: number?): number
	local s = SIZE[kind] or SIZE.Body
	local h = (type(viewH) == "number" and viewH == viewH and viewH > 0) and viewH or 800
	return math.max(Theme.MinText, math.clamp(math.floor(h * s[1]), s[2], s[3]))
end

-- Couleurs d'un bouton a relief ; enabled = false donne le gris desactive.
function Theme.buttonColors(kind: string?, enabled: boolean?)
	if enabled == false then
		return Theme.Buttons.Off
	end
	return Theme.Buttons[kind or "Blue"] or Theme.Buttons.Blue
end

return Theme
