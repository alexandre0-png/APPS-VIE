-- Theme : palette et police de l'interface (direction artistique savane, obsidian-studio/Jeux/Jeu-2-Rodeo-DIRECTION-ARTISTIQUE.md).
-- Module PUR : aucune API Roblox ici (donc testable sous Lune). Les couleurs sont des triplets RGB 0-255 ;
-- le client les convertit avec Color3.fromRGB(c[1], c[2], c[3]).
-- La police est donnee par son NOM ; le client la convertit avec Enum.Font[Theme.Font] (repli possible si le nom est inconnu).
local Theme = {}

Theme.Palette = {
	Olive = { 107, 125, 52 }, -- herbe vert olive
	Ochre = { 196, 140, 70 }, -- sol ocre
	Brick = { 176, 71, 44 }, -- canyon rouge brique
	White = { 255, 255, 255 }, -- texte
	Outline = { 34, 24, 16 }, -- contour sombre (fond des panneaux et contour du texte)
	GuidePurple = { 128, 70, 176 }, -- bulle du guide (violet)
	GuideYellow = { 255, 214, 64 }, -- texte du guide (jaune)
	Pink = { 230, 110, 170 }, -- barre de dompte (rose)
	-- Carte d'ile (mer, trajet jaune, etapes)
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

-- POLICES PAR ROLE (volet « ecritures », 2026-12-16, doc Jeu-2-Rodeo-IMPL-ECRITURES.md) : noms d'Enum.Font. Le client
-- resout avec Enum.Font[Theme.fontName(role)] (repli Theme.Font.Fallback si le nom est inconnu).
--   * FredokaOne : ronde, epaisse, joyeuse (style du jeu de reference), casse mixte lisible, couvre tout le francais
--     (é è ê à ç œ « » … ’ et l'espace insecable U+00A0 ; PAS la fine insecable U+202F ni les fleches/symboles).
--   * GothamBold (Montserrat gras) : texte secondaire et petites etiquettes 3D : lettres ouvertes, plus net a 16 px
--     que la Fredoka (dont les « e », « a » se bouchent sous un contour sombre).
-- Les chiffres de la Fredoka ne sont pas tabulaires (le « 1 » est etroit) : les compteurs ont une boite de largeur
-- fixe calculee sur le chiffre le plus large (Theme.numberWidth), ancree d'un cote : la valeur bouge sans decaler rien.
Theme.Font = {
	Title = "FredokaOne", -- titres de panneaux, annonces (« CAPTURÉ ! »)
	Body = "FredokaOne", -- texte courant des menus, bulles du tutoriel, messages
	Button = "FredokaOne", -- libelles de boutons
	Number = "FredokaOne", -- compteurs (pieces, distance, n/N)
	Small = "GothamBold", -- aides d'appareil, legendes, texte secondaire 16 px
	Label3D = "FredokaOne", -- etiquettes au-dessus des animaux (NOUVEAU, noms de variantes, enclos)
	Fallback = "GothamBold", -- si le nom n'existe pas dans Enum.Font
}

-- Nom d'Enum.Font d'un role (inconnu -> Body).
function Theme.fontName(role: string?): string
	local name = Theme.Font[role or "Body"]
	return type(name) == "string" and name or Theme.Font.Body
end

-- LARGEUR ESTIMEE d'un texte d'une ligne, en em (multiplier par la taille en px). Mesures de la Fredoka (unites/em,
-- graisse 600, fontTools) majorees de ~6 % (Fredoka One plus grasse + contour) : minuscule 0,53 -> 0,56, majuscule
-- 0,63 -> 0,67, chiffre <= 0,58, espace 0,24 -> 0,26, i l j . , : ; ! ’ <= 0,30, m w 0,80 -> 0,84. Montserrat gras
-- (role Small) est ~12 % plus large. Sert aux tests de mise en page (remplace l'ancien 0,52 em fixe par caractere,
-- trop large pour les minuscules et trop etroit pour les MAJUSCULES).
local EM_NARROW = 0.3
local EM = {
	[" "] = 0.26,
	["\u{00A0}"] = 0.26,
	t = 0.44,
	f = 0.42,
	r = 0.44,
	m = 0.84,
	w = 0.8,
	M = 0.86,
	W = 1.0,
	["%"] = 0.82,
	["…"] = 0.76,
	["«"] = 0.64,
	["»"] = 0.64,
	["?"] = 0.5,
}
for _, ch in ipairs({ "i", "l", "j", ".", ",", ":", ";", "!", "’", "'", "|", "I" }) do
	EM[ch] = EM_NARROW
end
local UPPER_ACCENTS = "ÀÂÄÇÉÈÊËÎÏÔÖÙÛÜŒ"
function Theme.textEm(text: any, role: string?): number
	local em = 0
	for _, code in utf8.codes(tostring(text or "")) do
		local ch = utf8.char(code)
		if EM[ch] then
			em += EM[ch]
		elseif ch:match("^%d$") then
			em += 0.58
		elseif ch:match("^%u$") or (#ch > 1 and string.find(UPPER_ACCENTS, ch, 1, true)) then
			em += 0.67
		else
			em += 0.56
		end
	end
	if Theme.fontName(role) == "GothamBold" then
		em *= 1.12
	end
	return em
end
function Theme.textWidth(text: any, size: number, role: string?): number
	return math.ceil(Theme.textEm(text, role) * size) + 2 -- + contour
end
-- Boite d'un compteur de `digits` chiffres (chiffre le plus large) : la largeur ne depend pas de la valeur.
function Theme.numberWidth(digits: number, size: number): number
	return math.ceil(math.max(1, digits) * 0.58 * size) + 2
end

-- Epaisseur du contour sombre autour du texte (0 = opaque).
Theme.TextStrokeTransparency = 0

-- IDENTITE DES MENUS « affiche de rodeo / billet de fete foraine » (2026-12-17, obsidian-studio/Jeux/Jeu-2-Rodeo-IDENTITE-MENUS.md) :
-- planches de bois chaud (Panel), cuir sombre (PanelDeep, PanelEdge), papier creme des billets (Card), ruban rouge des
-- titres (TitleText creme), laiton / or comme SEUL accent d'un panneau (Coin, Segment). Les cles sont celles de la
-- refonte C2 (tous les ecrans les lisent) : changer une couleur ici change TOUS les menus ensemble. Les calques d'images
-- (MenuSkin) se posent par-dessus ; sans image, ces couleurs et le contour suffisent (repli 100 % code).
Theme.UI = {
	Panel = { 96, 62, 40 }, -- planche de bois chaud (fond des panneaux)
	PanelDeep = { 58, 38, 25 }, -- cuir sombre : bandeaux, zones creusees
	PanelEdge = { 30, 18, 12 }, -- cuir tres sombre : bords, contours, levres
	Card = { 246, 232, 200 }, -- papier creme du billet
	CardDull = { 196, 178, 146 }, -- billet inactif / verrouille (papier terni)
	CardText = { 58, 36, 22 }, -- encre brune sur le papier
	TitleText = { 255, 240, 200 }, -- creme du ruban et des titres
	Text = { 255, 255, 255 }, -- texte clair sur bois
	TextMuted = { 238, 224, 198 }, -- texte secondaire creme (contraste >= 4,5 sur Panel)
	Coin = { 255, 206, 64 }, -- pieces, or
	Badge = { 214, 52, 40 }, -- pastille rouge de notification (rouge ruban vif)
	Veil = { 20, 12, 8 }, -- voile derriere un panneau plein ecran
	Segment = { 244, 190, 64 }, -- segment atteint : laiton
	SegmentOff = { 52, 34, 22 }, -- segment futur : cuir
	Ribbon = { 178, 52, 40 }, -- rouge du ruban de titre
	Brass = { 214, 164, 64 }, -- laiton (rivets, equerres, liseres)
}

-- Boutons a relief (Face = dessus, Edge = levre du dessous, plus sombre) : encres de fete foraine, un peu denses.
Theme.Buttons = {
	Play = { Face = { 96, 160, 72 }, Edge = { 48, 98, 40 } }, -- vert sapin « Jouer »
	Back = { Face = { 160, 104, 66 }, Edge = { 92, 56, 34 } }, -- cuir « Retour »
	Blue = { Face = { 66, 124, 168 }, Edge = { 32, 72, 108 } }, -- denim
	Gold = { Face = { 232, 176, 52 }, Edge = { 150, 102, 24 } },
	Purple = { Face = { 134, 88, 156 }, Edge = { 82, 52, 100 } },
	Red = { Face = { 198, 64, 48 }, Edge = { 122, 32, 26 } },
	Off = { Face = { 122, 108, 92 }, Edge = { 78, 66, 54 } }, -- desactive
}

Theme.Radius = { Panel = 12, Card = 8, Button = 10, Badge = 999 }
Theme.Stroke = { Panel = 3, Card = 2, Title = 2 }
Theme.MinText = 16 -- aucune police de menu sous 16 px
Theme.MinTouch = 44 -- aucune cible tactile sous 44 px
Theme.OpenTime = 0.16 -- animation d'ouverture courte (s)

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

-- CONTRASTE (WCAG 2.x) entre deux couleurs RGB 0-255 : (L1 + 0,05) / (L2 + 0,05), de 1 a 21.
local function channel(v)
	v = v / 255
	return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
end
function Theme.luminance(c): number
	return 0.2126 * channel(c[1]) + 0.7152 * channel(c[2]) + 0.0722 * channel(c[3])
end
function Theme.contrast(a, b): number
	local la, lb = Theme.luminance(a), Theme.luminance(b)
	if la < lb then
		la, lb = lb, la
	end
	return (la + 0.05) / (lb + 0.05)
end

-- PAIRES TEXTE / FOND principales (verifiees par tests/ecritures.luau : contraste >= 4,5). Stroke = contour sombre du
-- texte : un texte clair a contour opaque se lit contre son contour (cas des boutons colores et de la scene 3D).
Theme.TextPairs = {
	{ Name = "Texte sur panneau", Fg = Theme.UI.Text, Bg = Theme.UI.Panel },
	{ Name = "Texte secondaire sur panneau", Fg = Theme.UI.TextMuted, Bg = Theme.UI.PanelDeep },
	{ Name = "Titre sur bandeau", Fg = Theme.UI.TitleText, Bg = Theme.UI.PanelDeep },
	{ Name = "Texte sombre sur carte", Fg = Theme.UI.CardText, Bg = Theme.UI.Card },
	{ Name = "Texte sombre sur carte inactive", Fg = Theme.UI.CardText, Bg = Theme.UI.CardDull },
	{ Name = "Pieces sur bandeau", Fg = Theme.UI.Coin, Bg = Theme.UI.PanelDeep },
	{
		Name = "Guide jaune sur violet",
		Fg = Theme.Palette.GuideYellow,
		Bg = Theme.Palette.GuidePurple,
		Stroke = Theme.Palette.Outline,
	},
	{
		Name = "HUD blanc sur scene",
		Fg = Theme.Palette.White,
		Bg = Theme.Palette.Ochre,
		Stroke = Theme.Palette.Outline,
	},
	{ Name = "Bouton Jouer", Fg = Theme.UI.Text, Bg = Theme.Buttons.Play.Face, Stroke = Theme.UI.PanelEdge },
	{ Name = "Bouton Retour", Fg = Theme.UI.Text, Bg = Theme.Buttons.Back.Face, Stroke = Theme.UI.PanelEdge },
	{ Name = "Bouton bleu", Fg = Theme.UI.Text, Bg = Theme.Buttons.Blue.Face, Stroke = Theme.UI.PanelEdge },
	{ Name = "Bouton or", Fg = Theme.UI.Text, Bg = Theme.Buttons.Gold.Face, Stroke = Theme.UI.PanelEdge },
	{ Name = "Bouton desactive", Fg = Theme.UI.Text, Bg = Theme.Buttons.Off.Face, Stroke = Theme.UI.PanelEdge },
	{ Name = "Pastille rouge", Fg = Theme.UI.Text, Bg = Theme.UI.Badge, Stroke = Theme.UI.PanelEdge },
}

-- Couleurs d'un bouton a relief ; enabled = false donne le gris desactive.
function Theme.buttonColors(kind: string?, enabled: boolean?)
	if enabled == false then
		return Theme.Buttons.Off
	end
	return Theme.Buttons[kind or "Blue"] or Theme.Buttons.Blue
end

return Theme
