-- ModuleScript : ReplicatedStorage/Shared/UiIcons (retours Studio n° 4 : « il n'y a que des cubes de couleur » dans les menus)
-- Cause : les lignes des menus posaient un EMOJI dans une case teintée ; le filtre de glyphes (UiStyle.safeText) retire l'emoji (la police l'affichait
-- en « ▯ »), il ne restait que la case : un cube de couleur. Ce module décrit des ICÔNES DESSINÉES (formes simples : rectangles arrondis, ellipses,
-- anneaux, hexagones, texte sûr) dans un carré unité, et dit quelle icône remplace chaque emoji, chaque clé d'image (Config.ICONS) et chaque
-- amélioration. DONNÉES ET CALCULS PURS (aucun service Roblox, aucune Instance) : le rendu est fait par StarterPlayerScripts/UiKit (Frames, UICorner,
-- UIStroke, UIGradient). Testé par tests/retours4_ui.luau (formes dans le carré, couleurs connues, emojis des menus tous couverts).
-- Style : compatible lupa (pas de `+=`, pas de `continue`).
local UiIcons = {}

-- Palette des icônes (RGB 0-255). « tint » est remplacé par la couleur passée à l'appel (rareté d'un œuf, d'un pet, d'une médaille).
UiIcons.COLORS = {
	gold = { 255, 205, 64 },
	goldD = { 176, 112, 14 },
	goldL = { 255, 240, 170 },
	white = { 250, 250, 255 },
	cream = { 255, 244, 214 },
	dark = { 34, 30, 46 },
	black = { 22, 22, 30 },
	red = { 236, 72, 72 },
	redD = { 140, 28, 40 },
	green = { 90, 214, 120 },
	greenD = { 28, 118, 60 },
	blue = { 84, 160, 255 },
	blueD = { 28, 66, 150 },
	cyan = { 110, 214, 255 },
	purple = { 170, 120, 255 },
	purpleD = { 86, 48, 168 },
	brown = { 168, 106, 58 },
	brownD = { 92, 54, 24 },
	gray = { 186, 194, 214 },
	grayD = { 88, 94, 118 },
	orange = { 255, 150, 60 },
	pink = { 255, 150, 196 },
	skin = { 255, 208, 164 },
	tan = { 226, 196, 150 },
	tint = { 255, 205, 64 },
}

-- Primitive : { k = "b" (rectangle, r = rayon en fraction du petit côté, 0,5 = pilule / cercle) | "o" (anneau : contour seul, st = épaisseur)
-- | "h" (hexagone à côtés plats, w = côté) | "t" (texte sûr), x, y (centre, 0..1), w, h (0..1), c (couleur), r, rot (degrés), a (transparence),
-- st (épaisseur de contour, fraction de la taille) }. Dessinées dans l'ordre (la première est au fond). Contours par sous-couche plus grande et plus
-- sombre (jamais d'UIStroke sur une forme composée : il dessinerait les jointures).
local function b(x, y, w, h, c, r, rot, a)
	return { k = "b", x = x, y = y, w = w, h = h, c = c, r = r or 0, rot = rot or 0, a = a or 0 }
end
local function o(x, y, w, h, c, st, r)
	return { k = "o", x = x, y = y, w = w, h = h, c = c, st = st or 0.08, r = r or 0.5, rot = 0, a = 0 }
end
local function hex(x, y, side, c)
	return { k = "h", x = x, y = y, w = side, h = side * math.sqrt(3), c = c, r = 0, rot = 0, a = 0 }
end
local function t(x, y, w, h, c, s)
	return { k = "t", x = x, y = y, w = w, h = h, c = c, text = s, r = 0, rot = 0, a = 0 }
end
UiIcons.b, UiIcons.o, UiIcons.hex, UiIcons.t = b, o, hex, t

UiIcons.SHAPES = {
	-- monnaie : médaille hexagonale de l'écusson (CurrencyBadge) : contour, bord, face, facette, reflet
	coin = { hex(0.5, 0.53, 0.5, "brownD"), hex(0.5, 0.5, 0.47, "goldD"), hex(0.5, 0.49, 0.4, "gold"), hex(0.5, 0.47, 0.26, "goldL"), b(0.36, 0.3, 0.2, 0.06, "white", 0.5, -30, 0.25) },
	coins = {
		hex(0.36, 0.6, 0.32, "brownD"),
		hex(0.36, 0.58, 0.29, "gold"),
		hex(0.36, 0.56, 0.18, "goldL"),
		hex(0.64, 0.44, 0.32, "brownD"),
		hex(0.64, 0.42, 0.29, "gold"),
		hex(0.64, 0.4, 0.18, "goldL"),
	},
	-- œuf : deux ellipses fondues (bas large, haut étroit) sur un contour sombre ; taches et reflet
	egg = {
		b(0.5, 0.62, 0.74, 0.7, "dark", 0.5),
		b(0.5, 0.42, 0.62, 0.7, "dark", 0.5),
		b(0.5, 0.62, 0.66, 0.62, "tint", 0.5),
		b(0.5, 0.42, 0.54, 0.62, "tint", 0.5),
		b(0.38, 0.6, 0.12, 0.1, "white", 0.5, 0, 0.55),
		b(0.6, 0.72, 0.1, 0.08, "white", 0.5, 0, 0.55),
		b(0.4, 0.32, 0.12, 0.2, "white", 0.5, -15, 0.3),
	},
	star = {
		b(0.5, 0.5, 0.66, 0.66, "goldD", 0.1, 45),
		b(0.5, 0.5, 0.66, 0.66, "goldD", 0.1, 0),
		b(0.5, 0.5, 0.56, 0.56, "gold", 0.1, 45),
		b(0.5, 0.5, 0.56, 0.56, "gold", 0.1, 0),
		b(0.5, 0.5, 0.26, 0.26, "goldL", 0.5),
	},
	sparkle = {
		b(0.5, 0.5, 0.24, 0.92, "gold", 0.5),
		b(0.5, 0.5, 0.92, 0.24, "gold", 0.5),
		b(0.5, 0.5, 0.3, 0.3, "goldL", 0.5),
		b(0.8, 0.22, 0.12, 0.12, "goldL", 0.5),
		b(0.22, 0.78, 0.09, 0.09, "goldL", 0.5),
	},
	trophy = {
		o(0.24, 0.36, 0.22, 0.26, "goldD", 0.07),
		o(0.76, 0.36, 0.22, 0.26, "goldD", 0.07),
		b(0.5, 0.36, 0.58, 0.46, "goldD", 0.32),
		b(0.5, 0.35, 0.5, 0.4, "gold", 0.32),
		b(0.5, 0.65, 0.12, 0.18, "goldD"),
		b(0.5, 0.83, 0.5, 0.13, "brown", 0.3),
		b(0.38, 0.3, 0.08, 0.2, "white", 0.5, 0, 0.45),
	},
	target = {
		b(0.5, 0.5, 0.9, 0.9, "redD", 0.5),
		b(0.5, 0.5, 0.82, 0.82, "red", 0.5),
		b(0.5, 0.5, 0.6, 0.6, "white", 0.5),
		b(0.5, 0.5, 0.38, 0.38, "red", 0.5),
		b(0.5, 0.5, 0.16, 0.16, "white", 0.5),
	},
	check = { b(0.5, 0.5, 0.9, 0.9, "greenD", 0.5), b(0.5, 0.5, 0.82, 0.82, "green", 0.5), b(0.38, 0.58, 0.11, 0.26, "white", 0.5, -45), b(0.58, 0.5, 0.11, 0.46, "white", 0.5, 40) },
	lock = { o(0.5, 0.34, 0.4, 0.46, "grayD", 0.09), b(0.5, 0.64, 0.68, 0.5, "goldD", 0.2), b(0.5, 0.63, 0.6, 0.42, "gold", 0.2), b(0.5, 0.6, 0.1, 0.16, "dark", 0.5), b(0.5, 0.7, 0.05, 0.12, "dark") },
	unlock = { o(0.66, 0.26, 0.4, 0.46, "grayD", 0.09), b(0.5, 0.64, 0.68, 0.5, "goldD", 0.2), b(0.5, 0.63, 0.6, 0.42, "gold", 0.2), b(0.5, 0.6, 0.1, 0.16, "dark", 0.5) },
	scroll = {
		b(0.5, 0.5, 0.62, 0.68, "brownD", 0.06),
		b(0.5, 0.5, 0.56, 0.64, "cream", 0.06),
		b(0.5, 0.2, 0.76, 0.14, "brown", 0.5),
		b(0.5, 0.8, 0.76, 0.14, "brown", 0.5),
		b(0.5, 0.4, 0.36, 0.04, "brownD"),
		b(0.5, 0.5, 0.36, 0.04, "brownD"),
		b(0.46, 0.6, 0.28, 0.04, "brownD"),
	},
	gift = {
		b(0.5, 0.63, 0.74, 0.52, "redD", 0.12),
		b(0.5, 0.62, 0.68, 0.46, "red", 0.12),
		b(0.5, 0.38, 0.82, 0.18, "redD", 0.2),
		b(0.5, 0.37, 0.76, 0.13, "red", 0.2),
		b(0.5, 0.56, 0.13, 0.62, "gold"),
		b(0.38, 0.24, 0.22, 0.15, "gold", 0.5, -25),
		b(0.62, 0.24, 0.22, 0.15, "gold", 0.5, 25),
		b(0.5, 0.27, 0.1, 0.1, "goldD", 0.5),
	},
	calendar = {
		b(0.5, 0.57, 0.8, 0.7, "grayD", 0.14),
		b(0.5, 0.57, 0.74, 0.64, "white", 0.14),
		b(0.5, 0.31, 0.74, 0.16, "red", 0.14),
		b(0.34, 0.2, 0.08, 0.16, "grayD", 0.5),
		b(0.66, 0.2, 0.08, 0.16, "grayD", 0.5),
		b(0.34, 0.55, 0.12, 0.1, "grayD", 0.2),
		b(0.5, 0.55, 0.12, 0.1, "grayD", 0.2),
		b(0.66, 0.55, 0.12, 0.1, "grayD", 0.2),
		b(0.34, 0.71, 0.12, 0.1, "grayD", 0.2),
		b(0.5, 0.71, 0.12, 0.1, "red", 0.2),
	},
	shield = {
		b(0.5, 0.38, 0.72, 0.52, "blueD", 0.18),
		b(0.5, 0.58, 0.52, 0.52, "blueD", 0.14, 45),
		b(0.5, 0.38, 0.62, 0.44, "blue", 0.18),
		b(0.5, 0.57, 0.44, 0.44, "blue", 0.12, 45),
		b(0.5, 0.52, 0.12, 0.6, "white", 0.3, 0, 0.55),
	},
	sword = {
		b(0.58, 0.42, 0.15, 0.66, "grayD", 0.3, 45),
		b(0.58, 0.42, 0.1, 0.6, "gray", 0.3, 45),
		b(0.36, 0.64, 0.38, 0.1, "goldD", 0.5, 45),
		b(0.27, 0.73, 0.1, 0.22, "brown", 0.3, 45),
		b(0.2, 0.8, 0.13, 0.13, "gold", 0.5),
	},
	swords = {
		b(0.5, 0.42, 0.12, 0.72, "gray", 0.3, 45),
		b(0.5, 0.42, 0.12, 0.72, "gray", 0.3, -45),
		b(0.3, 0.68, 0.3, 0.09, "goldD", 0.5, -45),
		b(0.7, 0.68, 0.3, 0.09, "goldD", 0.5, 45),
		b(0.2, 0.8, 0.1, 0.18, "brown", 0.3, -45),
		b(0.8, 0.8, 0.1, 0.18, "brown", 0.3, 45),
	},
	bird = {
		b(0.2, 0.66, 0.24, 0.12, "black", 0.4, 20),
		b(0.48, 0.6, 0.6, 0.44, "black", 0.5),
		b(0.68, 0.36, 0.32, 0.32, "black", 0.5),
		b(0.88, 0.38, 0.18, 0.09, "orange", 0.3, 8),
		b(0.42, 0.56, 0.34, 0.2, "grayD", 0.5, -15),
		b(0.72, 0.33, 0.07, 0.07, "white", 0.5),
	},
	user = { b(0.5, 0.76, 0.7, 0.44, "blueD", 0.5), b(0.5, 0.77, 0.62, 0.38, "blue", 0.5), b(0.5, 0.36, 0.4, 0.4, "brownD", 0.5), b(0.5, 0.36, 0.34, 0.34, "skin", 0.5) },
	sun = {
		b(0.5, 0.5, 0.92, 0.1, "orange", 0.5),
		b(0.5, 0.5, 0.1, 0.92, "orange", 0.5),
		b(0.5, 0.5, 0.92, 0.1, "orange", 0.5, 45),
		b(0.5, 0.5, 0.92, 0.1, "orange", 0.5, -45),
		b(0.5, 0.5, 0.56, 0.56, "goldD", 0.5),
		b(0.5, 0.5, 0.48, 0.48, "gold", 0.5),
		b(0.42, 0.42, 0.12, 0.12, "white", 0.5, 0, 0.45),
	},
	book = {
		b(0.5, 0.56, 0.84, 0.68, "blueD", 0.12),
		b(0.31, 0.52, 0.36, 0.62, "white", 0.08, -5),
		b(0.69, 0.52, 0.36, 0.62, "white", 0.08, 5),
		b(0.5, 0.54, 0.05, 0.64, "grayD"),
		b(0.31, 0.42, 0.22, 0.04, "grayD"),
		b(0.31, 0.52, 0.22, 0.04, "grayD"),
		b(0.69, 0.42, 0.22, 0.04, "grayD"),
		b(0.69, 0.52, 0.22, 0.04, "grayD"),
	},
	bag = {
		o(0.5, 0.24, 0.36, 0.3, "brownD", 0.07),
		b(0.5, 0.6, 0.7, 0.62, "brownD", 0.28),
		b(0.5, 0.6, 0.64, 0.56, "brown", 0.28),
		b(0.5, 0.44, 0.64, 0.24, "brownD", 0.3),
		b(0.5, 0.52, 0.13, 0.13, "gold", 0.2),
	},
	paw = {
		b(0.5, 0.66, 0.46, 0.38, "tint", 0.5),
		b(0.24, 0.44, 0.17, 0.22, "tint", 0.5, -15),
		b(0.4, 0.28, 0.17, 0.22, "tint", 0.5, -5),
		b(0.6, 0.28, 0.17, 0.22, "tint", 0.5, 5),
		b(0.76, 0.44, 0.17, 0.22, "tint", 0.5, 15),
	},
	house = {
		b(0.5, 0.44, 0.58, 0.58, "redD", 0.06, 45),
		b(0.5, 0.44, 0.5, 0.5, "red", 0.06, 45),
		b(0.5, 0.68, 0.62, 0.46, "brownD", 0.06),
		b(0.5, 0.68, 0.56, 0.42, "cream", 0.06),
		b(0.42, 0.77, 0.15, 0.24, "brown", 0.2),
		b(0.64, 0.64, 0.13, 0.13, "cyan", 0.15),
	},
	castle = {
		b(0.5, 0.66, 0.7, 0.5, "grayD", 0.04),
		b(0.5, 0.66, 0.64, 0.46, "gray", 0.04),
		b(0.2, 0.52, 0.18, 0.62, "grayD", 0.04),
		b(0.8, 0.52, 0.18, 0.62, "grayD", 0.04),
		b(0.2, 0.2, 0.2, 0.1, "grayD"),
		b(0.8, 0.2, 0.2, 0.1, "grayD"),
		b(0.5, 0.8, 0.18, 0.24, "brownD", 0.4),
		b(0.5, 0.32, 0.06, 0.24, "brownD"),
		b(0.57, 0.24, 0.12, 0.08, "red"),
	},
	flame = { b(0.5, 0.62, 0.64, 0.6, "orange", 0.5), b(0.5, 0.42, 0.44, 0.44, "orange", 0.12, 45), b(0.5, 0.67, 0.36, 0.36, "gold", 0.5), b(0.5, 0.55, 0.24, 0.24, "gold", 0.12, 45) },
	clover = {
		b(0.62, 0.84, 0.07, 0.26, "greenD", 0.5, -30),
		b(0.36, 0.36, 0.36, 0.36, "green", 0.5),
		b(0.64, 0.36, 0.36, 0.36, "green", 0.5),
		b(0.36, 0.62, 0.36, 0.36, "green", 0.5),
		b(0.64, 0.62, 0.36, 0.36, "green", 0.5),
		b(0.5, 0.49, 0.16, 0.16, "greenD", 0.5),
	},
	meat = {
		b(0.72, 0.72, 0.34, 0.11, "white", 0.5, 45),
		b(0.84, 0.76, 0.14, 0.14, "white", 0.5),
		b(0.76, 0.86, 0.14, 0.14, "white", 0.5),
		b(0.42, 0.42, 0.64, 0.54, "brownD", 0.5, -35),
		b(0.42, 0.42, 0.58, 0.48, "brown", 0.5, -35),
		b(0.36, 0.34, 0.2, 0.1, "white", 0.5, -35, 0.6),
	},
	glove = {
		b(0.32, 0.36, 0.12, 0.34, "purple", 0.5, -8),
		b(0.45, 0.28, 0.12, 0.38, "purple", 0.5),
		b(0.58, 0.3, 0.12, 0.36, "purple", 0.5, 4),
		b(0.7, 0.38, 0.11, 0.3, "purple", 0.5, 10),
		b(0.5, 0.6, 0.5, 0.4, "purple", 0.3),
		b(0.22, 0.6, 0.12, 0.3, "purple", 0.5, -40),
		b(0.5, 0.84, 0.5, 0.12, "purpleD", 0.3),
	},
	speed = {
		b(0.2, 0.46, 0.22, 0.06, "cyan", 0.5),
		b(0.14, 0.58, 0.18, 0.06, "cyan", 0.5),
		b(0.2, 0.7, 0.22, 0.06, "cyan", 0.5),
		b(0.6, 0.58, 0.62, 0.32, "redD", 0.45),
		b(0.6, 0.56, 0.56, 0.26, "red", 0.45),
		b(0.6, 0.74, 0.66, 0.09, "white", 0.5),
		b(0.5, 0.46, 0.18, 0.05, "white"),
	},
	bolt = {
		b(0.6, 0.28, 0.18, 0.44, "goldD", 0.2, 25),
		b(0.5, 0.5, 0.4, 0.13, "goldD", 0.2, -18),
		b(0.4, 0.72, 0.18, 0.44, "goldD", 0.2, 25),
		b(0.6, 0.28, 0.12, 0.38, "gold", 0.2, 25),
		b(0.5, 0.5, 0.34, 0.08, "gold", 0.2, -18),
		b(0.4, 0.72, 0.12, 0.38, "gold", 0.2, 25),
	},
	heart = { b(0.36, 0.4, 0.38, 0.38, "tint", 0.5), b(0.64, 0.4, 0.38, 0.38, "tint", 0.5), b(0.5, 0.56, 0.42, 0.42, "tint", 0.1, 45), b(0.36, 0.36, 0.1, 0.1, "white", 0.5, 0, 0.4) },
	gear = {
		b(0.5, 0.5, 0.9, 0.18, "grayD", 0.2),
		b(0.5, 0.5, 0.18, 0.9, "grayD", 0.2),
		b(0.5, 0.5, 0.9, 0.18, "grayD", 0.2, 45),
		b(0.5, 0.5, 0.18, 0.9, "grayD", 0.2, 45),
		b(0.5, 0.5, 0.66, 0.66, "gray", 0.5),
		b(0.5, 0.5, 0.26, 0.26, "dark", 0.5),
	},
	sound = { b(0.3, 0.5, 0.2, 0.32, "gray", 0.15), b(0.42, 0.5, 0.36, 0.36, "gray", 0.1, 45), b(0.7, 0.5, 0.07, 0.34, "white", 0.5), b(0.84, 0.5, 0.07, 0.54, "white", 0.5) },
	mute = { b(0.3, 0.5, 0.2, 0.32, "gray", 0.15), b(0.42, 0.5, 0.36, 0.36, "gray", 0.1, 45), b(0.76, 0.5, 0.08, 0.4, "red", 0.5, 45), b(0.76, 0.5, 0.08, 0.4, "red", 0.5, -45) },
	map = {
		b(0.28, 0.5, 0.26, 0.74, "cream", 0.04, -4),
		b(0.5, 0.5, 0.24, 0.74, "tan", 0.04),
		b(0.72, 0.5, 0.26, 0.74, "cream", 0.04, 4),
		b(0.36, 0.62, 0.08, 0.08, "red", 0.5),
		b(0.5, 0.52, 0.06, 0.06, "red", 0.5),
		b(0.66, 0.38, 0.16, 0.05, "red", 0.5, 45),
		b(0.66, 0.38, 0.16, 0.05, "red", 0.5, -45),
	},
	feather = { b(0.5, 0.48, 0.36, 0.84, "goldD", 0.5, 35), b(0.5, 0.48, 0.3, 0.78, "gold", 0.5, 35), b(0.5, 0.52, 0.04, 0.88, "goldD", 0.5, 35), b(0.42, 0.4, 0.06, 0.2, "goldL", 0.5, 35, 0.3) },
	crown = {
		b(0.24, 0.48, 0.2, 0.2, "gold", 0.1, 45),
		b(0.5, 0.42, 0.24, 0.24, "gold", 0.1, 45),
		b(0.76, 0.48, 0.2, 0.2, "gold", 0.1, 45),
		b(0.5, 0.66, 0.76, 0.26, "goldD", 0.15),
		b(0.5, 0.65, 0.7, 0.2, "gold", 0.15),
		b(0.5, 0.65, 0.1, 0.1, "red", 0.5),
		b(0.3, 0.65, 0.08, 0.08, "blue", 0.5),
		b(0.7, 0.65, 0.08, 0.08, "blue", 0.5),
	},
	medal = {
		b(0.4, 0.26, 0.15, 0.44, "red", 0.1, -20),
		b(0.6, 0.26, 0.15, 0.44, "blue", 0.1, 20),
		b(0.5, 0.65, 0.56, 0.56, "dark", 0.5),
		b(0.5, 0.64, 0.5, 0.5, "tint", 0.5),
		b(0.5, 0.64, 0.3, 0.3, "white", 0.5, 0, 0.6),
		b(0.42, 0.56, 0.1, 0.1, "white", 0.5, 0, 0.35),
	},
	chest = {
		b(0.5, 0.64, 0.8, 0.48, "brownD", 0.1),
		b(0.5, 0.63, 0.74, 0.42, "brown", 0.1),
		b(0.5, 0.38, 0.82, 0.28, "brownD", 0.4),
		b(0.5, 0.38, 0.76, 0.22, "brown", 0.4),
		b(0.5, 0.5, 0.82, 0.07, "gold"),
		b(0.5, 0.56, 0.15, 0.18, "gold", 0.2),
		b(0.5, 0.58, 0.05, 0.07, "dark"),
	},
	potion = {
		b(0.5, 0.62, 0.64, 0.62, "grayD", 0.5),
		b(0.5, 0.62, 0.58, 0.56, "white", 0.5, 0, 0.55),
		b(0.5, 0.67, 0.5, 0.42, "tint", 0.5),
		b(0.5, 0.28, 0.2, 0.24, "white", 0.15, 0, 0.3),
		b(0.5, 0.14, 0.26, 0.11, "brown", 0.3),
		b(0.4, 0.6, 0.08, 0.14, "white", 0.5, 0, 0.4),
	},
	rain = {
		b(0.36, 0.38, 0.36, 0.32, "white", 0.5),
		b(0.6, 0.33, 0.42, 0.38, "white", 0.5),
		b(0.5, 0.46, 0.7, 0.24, "white", 0.5),
		hex(0.3, 0.72, 0.09, "gold"),
		hex(0.52, 0.8, 0.09, "gold"),
		hex(0.72, 0.7, 0.09, "gold"),
	},
	tag = { b(0.54, 0.52, 0.62, 0.38, "goldD", 0.15, -35), b(0.54, 0.52, 0.56, 0.32, "gold", 0.15, -35), b(0.36, 0.64, 0.09, 0.09, "dark", 0.5) },
	clock = {
		b(0.5, 0.52, 0.84, 0.84, "grayD", 0.5),
		b(0.5, 0.52, 0.76, 0.76, "white", 0.5),
		b(0.5, 0.42, 0.06, 0.24, "dark", 0.5),
		b(0.58, 0.52, 0.22, 0.06, "dark", 0.5),
		b(0.5, 0.52, 0.1, 0.1, "red", 0.5),
	},
	question = { b(0.5, 0.5, 0.86, 0.86, "purpleD", 0.5), b(0.5, 0.5, 0.78, 0.78, "purple", 0.5), t(0.5, 0.52, 0.7, 0.7, "white", "?") },
	exclaim = { b(0.5, 0.5, 0.86, 0.86, "redD", 0.5), b(0.5, 0.5, 0.78, 0.78, "red", 0.5), b(0.5, 0.42, 0.12, 0.36, "white", 0.5), b(0.5, 0.72, 0.13, 0.13, "white", 0.5) },
	bulb = {
		b(0.5, 0.42, 0.62, 0.62, "goldD", 0.5),
		b(0.5, 0.41, 0.56, 0.56, "gold", 0.5),
		b(0.5, 0.76, 0.3, 0.18, "grayD", 0.25),
		b(0.5, 0.88, 0.18, 0.08, "grayD", 0.4),
		b(0.4, 0.32, 0.12, 0.16, "white", 0.5, 0, 0.4),
	},
	trade = { b(0.48, 0.34, 0.6, 0.14, "green", 0.5), b(0.74, 0.34, 0.24, 0.24, "green", 0.1, 45), b(0.52, 0.66, 0.6, 0.14, "blue", 0.5), b(0.26, 0.66, 0.24, 0.24, "blue", 0.1, 45) },
	stop = {
		b(0.5, 0.5, 0.68, 0.68, "redD", 0.1),
		b(0.5, 0.5, 0.68, 0.68, "redD", 0.1, 45),
		b(0.5, 0.5, 0.6, 0.6, "red", 0.1),
		b(0.5, 0.5, 0.6, 0.6, "red", 0.1, 45),
		b(0.5, 0.5, 0.5, 0.13, "white", 0.3),
	},
	chat = {
		b(0.5, 0.44, 0.8, 0.56, "white", 0.4),
		b(0.34, 0.7, 0.18, 0.18, "white", 0.1, 45),
		b(0.34, 0.44, 0.1, 0.1, "grayD", 0.5),
		b(0.5, 0.44, 0.1, 0.1, "grayD", 0.5),
		b(0.66, 0.44, 0.1, 0.1, "grayD", 0.5),
	},
	quiet = { b(0.5, 0.44, 0.8, 0.56, "white", 0.4), b(0.34, 0.7, 0.18, 0.18, "white", 0.1, 45), b(0.5, 0.46, 0.08, 0.66, "red", 0.5, 45) },
	film = {
		b(0.5, 0.62, 0.76, 0.5, "dark", 0.08),
		b(0.5, 0.3, 0.8, 0.15, "white", 0.1, -8),
		b(0.32, 0.31, 0.08, 0.15, "dark", 0, 20),
		b(0.52, 0.28, 0.08, 0.15, "dark", 0, 20),
		b(0.72, 0.25, 0.08, 0.15, "dark", 0, 20),
		b(0.5, 0.62, 0.3, 0.04, "grayD"),
	},
	cap = {
		b(0.5, 0.6, 0.46, 0.26, "dark", 0.3),
		b(0.5, 0.42, 0.84, 0.2, "dark", 0.08),
		b(0.5, 0.4, 0.78, 0.14, "grayD", 0.08),
		b(0.76, 0.58, 0.05, 0.3, "gold"),
		b(0.76, 0.74, 0.1, 0.08, "gold", 0.5),
	},
	bug = {
		b(0.5, 0.26, 0.32, 0.24, "black", 0.5),
		b(0.5, 0.6, 0.66, 0.64, "black", 0.5),
		b(0.5, 0.6, 0.6, 0.58, "red", 0.5),
		b(0.5, 0.6, 0.04, 0.58, "black"),
		b(0.37, 0.52, 0.11, 0.11, "black", 0.5),
		b(0.63, 0.52, 0.11, 0.11, "black", 0.5),
		b(0.39, 0.72, 0.1, 0.1, "black", 0.5),
		b(0.61, 0.72, 0.1, 0.1, "black", 0.5),
	},
	thief = {
		b(0.5, 0.52, 0.76, 0.76, "black", 0.5),
		b(0.5, 0.48, 0.72, 0.18, "skin", 0.4),
		b(0.38, 0.48, 0.1, 0.08, "black", 0.5),
		b(0.62, 0.48, 0.1, 0.08, "black", 0.5),
		b(0.86, 0.36, 0.2, 0.08, "red", 0.5, -20),
	},
	search = { b(0.74, 0.74, 0.12, 0.34, "brown", 0.4, -45), o(0.42, 0.42, 0.56, 0.56, "grayD", 0.1), b(0.42, 0.42, 0.46, 0.46, "cyan", 0.5, 0, 0.45), b(0.34, 0.34, 0.1, 0.1, "white", 0.5, 0, 0.3) },
	hen = {
		b(0.5, 0.62, 0.66, 0.58, "grayD", 0.5),
		b(0.5, 0.62, 0.6, 0.52, "white", 0.5),
		b(0.64, 0.34, 0.34, 0.34, "grayD", 0.5),
		b(0.64, 0.34, 0.3, 0.3, "white", 0.5),
		b(0.62, 0.16, 0.16, 0.12, "red", 0.5),
		b(0.84, 0.36, 0.14, 0.08, "orange", 0.3),
		b(0.68, 0.32, 0.06, 0.06, "dark", 0.5),
		b(0.4, 0.62, 0.3, 0.18, "gray", 0.5, -15),
	},
	chick = {
		b(0.5, 0.72, 0.7, 0.46, "brownD", 0.5),
		b(0.5, 0.71, 0.64, 0.42, "cream", 0.5),
		b(0.5, 0.4, 0.46, 0.46, "gold", 0.5),
		b(0.66, 0.42, 0.14, 0.08, "orange", 0.3),
		b(0.54, 0.36, 0.06, 0.06, "dark", 0.5),
		b(0.32, 0.54, 0.14, 0.14, "cream", 0.1, 45),
		b(0.5, 0.54, 0.14, 0.14, "cream", 0.1, 45),
		b(0.68, 0.54, 0.14, 0.14, "cream", 0.1, 45),
	},
	orb = { b(0.5, 0.84, 0.56, 0.14, "brown", 0.3), b(0.5, 0.46, 0.7, 0.7, "purpleD", 0.5), b(0.5, 0.45, 0.64, 0.64, "purple", 0.5), b(0.38, 0.33, 0.16, 0.16, "white", 0.5, 0, 0.35) },
	music = { b(0.38, 0.72, 0.28, 0.2, "dark", 0.5, -20), b(0.5, 0.44, 0.07, 0.58, "dark"), b(0.62, 0.22, 0.26, 0.1, "dark", 0.3, 30) },
	empty = { o(0.5, 0.5, 0.62, 0.62, "grayD", 0.08, 0.2) },
	gem = { b(0.5, 0.5, 0.62, 0.62, "blueD", 0.08, 45), b(0.5, 0.5, 0.54, 0.54, "cyan", 0.08, 45), b(0.42, 0.42, 0.18, 0.18, "white", 0.1, 45, 0.4) },
	cart = {
		b(0.5, 0.5, 0.64, 0.38, "grayD", 0.12),
		b(0.5, 0.49, 0.58, 0.32, "gray", 0.12),
		b(0.16, 0.3, 0.22, 0.06, "grayD", 0.5, 30),
		b(0.34, 0.8, 0.14, 0.14, "dark", 0.5),
		b(0.66, 0.8, 0.14, 0.14, "dark", 0.5),
	},
	dog = {
		b(0.24, 0.34, 0.2, 0.36, "brownD", 0.5, 20),
		b(0.76, 0.34, 0.2, 0.36, "brownD", 0.5, -20),
		b(0.5, 0.54, 0.62, 0.58, "brown", 0.45),
		b(0.5, 0.66, 0.34, 0.24, "tan", 0.5),
		b(0.5, 0.62, 0.14, 0.1, "black", 0.5),
		b(0.38, 0.46, 0.08, 0.08, "black", 0.5),
		b(0.62, 0.46, 0.08, 0.08, "black", 0.5),
	},
	party = {
		b(0.36, 0.62, 0.3, 0.5, "purple", 0.2, 35),
		b(0.36, 0.62, 0.08, 0.46, "gold", 0, 35),
		b(0.68, 0.26, 0.09, 0.09, "red", 0.5),
		b(0.8, 0.44, 0.08, 0.08, "green", 0.5),
		b(0.58, 0.16, 0.07, 0.07, "cyan", 0.5),
		b(0.78, 0.66, 0.08, 0.08, "gold", 0.5),
		b(0.6, 0.38, 0.12, 0.04, "pink", 0.5, 30),
	},
	dice = {
		b(0.5, 0.5, 0.78, 0.78, "grayD", 0.2),
		b(0.5, 0.5, 0.72, 0.72, "white", 0.2),
		b(0.32, 0.32, 0.13, 0.13, "red", 0.5),
		b(0.5, 0.5, 0.13, 0.13, "red", 0.5),
		b(0.68, 0.68, 0.13, 0.13, "red", 0.5),
	},
	sleep = { t(0.36, 0.62, 0.44, 0.44, "cyan", "z"), t(0.62, 0.38, 0.34, 0.34, "cyan", "z"), t(0.8, 0.2, 0.24, 0.24, "cyan", "z") },
	bell = {
		b(0.5, 0.48, 0.56, 0.6, "goldD", 0.42),
		b(0.5, 0.47, 0.5, 0.54, "gold", 0.42),
		b(0.5, 0.72, 0.78, 0.13, "goldD", 0.5),
		b(0.5, 0.84, 0.14, 0.14, "goldD", 0.5),
		b(0.5, 0.18, 0.1, 0.1, "goldD", 0.5),
	},
	cycle = { o(0.5, 0.5, 0.66, 0.66, "cyan", 0.12), b(0.78, 0.36, 0.22, 0.22, "cyan", 0.1, 45) },
	up = { b(0.5, 0.64, 0.2, 0.46, "green", 0.2), b(0.5, 0.36, 0.44, 0.44, "green", 0.1, 45), b(0.5, 0.86, 0.6, 0.08, "greenD", 0.5) },
	mask = {
		b(0.38, 0.46, 0.48, 0.56, "white", 0.45, -10),
		b(0.64, 0.54, 0.48, 0.56, "gold", 0.45, 10),
		b(0.3, 0.42, 0.08, 0.06, "dark", 0.5),
		b(0.46, 0.4, 0.08, 0.06, "dark", 0.5),
		b(0.58, 0.5, 0.08, 0.06, "dark", 0.5),
		b(0.72, 0.52, 0.08, 0.06, "dark", 0.5),
	},
	ticket = {
		b(0.5, 0.5, 0.84, 0.5, "goldD", 0.12, -10),
		b(0.5, 0.5, 0.78, 0.44, "gold", 0.12, -10),
		b(0.14, 0.56, 0.14, 0.14, "dark", 0.5, 0, 0.3),
		b(0.86, 0.44, 0.14, 0.14, "dark", 0.5, 0, 0.3),
		b(0.5, 0.5, 0.04, 0.34, "goldD", 0, -10),
	},
	leaf = { b(0.5, 0.5, 0.46, 0.86, "greenD", 0.5, 35), b(0.5, 0.5, 0.4, 0.8, "green", 0.5, 35), b(0.5, 0.52, 0.04, 0.8, "greenD", 0, 35) },
	snow = { b(0.5, 0.5, 0.1, 0.86, "cyan", 0.5), b(0.5, 0.5, 0.1, 0.86, "cyan", 0.5, 60), b(0.5, 0.5, 0.1, 0.86, "cyan", 0.5, -60), b(0.5, 0.5, 0.2, 0.2, "white", 0.5) },
	skull = {
		b(0.5, 0.44, 0.7, 0.62, "white", 0.45),
		b(0.5, 0.74, 0.4, 0.2, "white", 0.2),
		b(0.38, 0.46, 0.16, 0.16, "dark", 0.5),
		b(0.62, 0.46, 0.16, 0.16, "dark", 0.5),
		b(0.5, 0.6, 0.06, 0.08, "dark", 0.3),
	},
	camera = {
		b(0.5, 0.56, 0.78, 0.5, "dark", 0.15),
		b(0.36, 0.28, 0.22, 0.1, "dark", 0.3),
		b(0.5, 0.56, 0.32, 0.32, "grayD", 0.5),
		b(0.5, 0.56, 0.22, 0.22, "cyan", 0.5),
		b(0.78, 0.4, 0.08, 0.08, "red", 0.5),
	},
	hammer = { b(0.42, 0.62, 0.1, 0.58, "brown", 0.3, 45), b(0.62, 0.36, 0.4, 0.18, "grayD", 0.2, 45), b(0.62, 0.36, 0.34, 0.12, "gray", 0.2, 45) },
	door = {
		b(0.5, 0.52, 0.6, 0.84, "brownD", 0.15),
		b(0.5, 0.52, 0.52, 0.76, "brown", 0.15),
		b(0.5, 0.36, 0.38, 0.04, "brownD"),
		b(0.5, 0.66, 0.38, 0.04, "brownD"),
		b(0.66, 0.54, 0.09, 0.09, "gold", 0.5),
	},
	cross = { b(0.5, 0.5, 0.14, 0.8, "tint", 0.5, 45), b(0.5, 0.5, 0.14, 0.8, "tint", 0.5, -45) },
	mult = { b(0.5, 0.5, 0.86, 0.86, "goldD", 0.5), b(0.5, 0.5, 0.78, 0.78, "gold", 0.5), t(0.5, 0.5, 0.66, 0.6, "dark", "x2") },
	robux = { hex(0.5, 0.52, 0.48, "greenD"), hex(0.5, 0.5, 0.44, "green"), b(0.5, 0.5, 0.36, 0.36, "greenD", 0.1), b(0.5, 0.5, 0.22, 0.22, "green", 0.1) },
	dot = { b(0.5, 0.5, 0.6, 0.6, "tint", 0.5), b(0.42, 0.42, 0.16, 0.16, "white", 0.5, 0, 0.4) },
	chevron = { b(0.38, 0.5, 0.12, 0.46, "tint", 0.5, -45), b(0.62, 0.5, 0.12, 0.46, "tint", 0.5, 45) }, -- vers le bas (tourner de 180 pour le haut)
	back = { b(0.44, 0.36, 0.12, 0.4, "tint", 0.5, 45), b(0.44, 0.64, 0.12, 0.4, "tint", 0.5, -45) },
	water = { b(0.5, 0.6, 0.56, 0.56, "blue", 0.5), b(0.5, 0.42, 0.4, 0.4, "blue", 0.1, 45), b(0.42, 0.6, 0.1, 0.16, "white", 0.5, 0, 0.4) },
}

-- Emojis (point de code principal) -> icône dessinée (+ teinte facultative). Ce qui n'est pas listé prend l'icône générique « dot » (jamais une case vide).
local G = {
	[0x1FA99] = "coin",
	[0x1F4B0] = "coins",
	[0x1F45B] = "bag",
	[0x1F4B8] = "coins",
	[0x1F95A] = "egg",
	[0x1F423] = "chick",
	[0x1F425] = "chick",
	[0x1F424] = "chick",
	[0x1F414] = "hen",
	[0x2B50] = "star",
	[0x2605] = "star",
	[0x1F31F] = "sparkle",
	[0x2728] = "sparkle",
	[0x1F4AB] = "sparkle",
	[0x2726] = "sparkle",
	[0x1F308] = "sparkle",
	[0x1F607] = "sparkle",
	[0x1F9E3] = "sparkle",
	[0x1F3C6] = "trophy",
	[0x1F3AF] = "target",
	[0x2705] = "check",
	[0x2714] = "check",
	[0x2611] = "check",
	[0x2713] = "check",
	[0x1F512] = "lock",
	[0x1F513] = "unlock",
	[0x1F4DC] = "scroll",
	[0x1F4D2] = "scroll",
	[0x1F381] = "gift",
	[0x1F380] = "gift",
	[0x1F4C5] = "calendar",
	[0x1F4C6] = "calendar",
	[0x1F5D3] = "calendar",
	[0x1F6E1] = "shield",
	[0x1F482] = "shield",
	[0x2694] = "swords",
	[0x1F5E1] = "sword",
	[0x1F94B] = "sword",
	[0x1F426] = "bird",
	[0x1F464] = "user",
	[0x1F920] = "user",
	[0x1F9DB] = "user",
	[0x1F916] = "user",
	[0x1F305] = "sun",
	[0x2600] = "sun",
	[0x1F4D6] = "book",
	[0x1F4DA] = "book",
	[0x1F392] = "bag",
	[0x1F43E] = "paw",
	[0x1F3E0] = "house",
	[0x1F3E1] = "house",
	[0x1F3DA] = "house",
	[0x1F6D6] = "house",
	[0x1F3D8] = "house",
	[0x1F3E2] = "house",
	[0x1FAB5] = "house",
	[0x1F3F0] = "castle",
	[0x1F3EF] = "castle",
	[0x1F525] = "flame",
	[0x1F340] = "clover",
	[0x1F33F] = "leaf",
	[0x1F357] = "meat",
	[0x1F356] = "meat",
	[0x1F9E4] = "glove",
	[0x1F3C3] = "speed",
	[0x1F45F] = "speed",
	[0x26A1] = "bolt",
	[0x2764] = "heart",
	[0x1F49A] = "heart",
	[0x1F5A4] = "heart",
	[0x2699] = "gear",
	[0x1F50A] = "sound",
	[0x1F507] = "mute",
	[0x1F5FA] = "map",
	[0x26F0] = "map",
	[0x1FAB6] = "feather",
	[0x1F451] = "crown",
	[0x1F531] = "crown",
	[0x1F3C5] = "medal",
	[0x1F396] = "medal",
	[0x1F947] = "medal",
	[0x1F948] = "medal",
	[0x1F949] = "medal",
	[0x1F4E6] = "chest",
	[0x1F9F0] = "chest",
	[0x1F9FA] = "chest",
	[0x1F9EA] = "potion",
	[0x1F327] = "rain",
	[0x2601] = "rain",
	[0x1F4A7] = "water",
	[0x1F30A] = "water",
	[0x1F3F7] = "tag",
	[0x23F3] = "clock",
	[0x231B] = "clock",
	[0x23F1] = "clock",
	[0x1F552] = "clock",
	[0x2753] = "question",
	[0x2754] = "question",
	[0x1F9E9] = "question",
	[0x2757] = "exclaim",
	[0x26A0] = "exclaim",
	[0x1F6A8] = "exclaim",
	[0x1F621] = "exclaim",
	[0x1F4A1] = "bulb",
	[0x1F526] = "bulb",
	[0x1F3EE] = "bulb",
	[0x1F91D] = "trade",
	[0x1F6D1] = "stop",
	[0x1F4AC] = "chat",
	[0x1F92B] = "quiet",
	[0x1F3AC] = "film",
	[0x1F393] = "cap",
	[0x1F41E] = "bug",
	[0x1F977] = "thief",
	[0x1F575] = "search",
	[0x1F50D] = "search",
	[0x1F52E] = "orb",
	[0x1F3B5] = "music",
	[0x2B1C] = "empty",
	[0x25AB] = "empty",
	[0x1F48E] = "gem",
	[0x1F539] = "gem",
	[0x1F538] = "gem",
	[0x1F536] = "gem",
	[0x1F4A0] = "gem",
	[0x1F47D] = "gem",
	[0x1F6D2] = "cart",
	[0x1F415] = "dog",
	[0x1F436] = "dog",
	[0x1F389] = "party",
	[0x1F44B] = "party",
	[0x270C] = "party",
	[0x1F483] = "party",
	[0x1F4A5] = "star",
	[0x1F3B2] = "dice",
	[0x1F4A4] = "sleep",
	[0x1F514] = "bell",
	[0x1F300] = "cycle",
	[0x1F501] = "cycle",
	[0x21A9] = "back",
	[0x2B06] = "up",
	[0x1F4C8] = "up",
	[0x1F3AD] = "mask",
	[0x1F3AB] = "ticket",
	[0x2744] = "snow",
	[0x1F9CA] = "snow",
	[0x1F480] = "skull",
	[0x2620] = "skull",
	[0x1F4F9] = "camera",
	[0x1F528] = "hammer",
	[0x1F6AA] = "door",
	[0x2716] = "mult",
	[0x274C] = "cross",
	[0x1F534] = "dot",
	[0x1F7E4] = "dot",
	[0x25C0] = "back",
	[0x2190] = "back",
	[0x1F311] = "dot",
}
UiIcons.GLYPH = G
-- Animaux des pets (silhouettes sans image) : patte.
for _, cp in ipairs({ 0x1F439, 0x1F430, 0x1F431, 0x1F98A, 0x1F43C, 0x1F989, 0x1F427, 0x1F981, 0x1F42F, 0x1F984, 0x1F432, 0x1F996, 0x1F419, 0x1F991, 0x1F409, 0x1F43B, 0x1F43A }) do
	G[cp] = "paw"
end
-- Teintes propres à certains emojis (médailles d'or, d'argent, de bronze ; cœurs ; points de couleur).
UiIcons.GLYPH_TINT = {
	[0x1F947] = { 255, 205, 64 },
	[0x1F948] = { 200, 208, 224 },
	[0x1F949] = { 214, 138, 80 },
	[0x1F3C5] = { 255, 205, 64 },
	[0x1F396] = { 255, 205, 64 },
	[0x2764] = { 236, 72, 72 },
	[0x1F49A] = { 90, 214, 120 },
	[0x1F5A4] = { 60, 60, 72 },
	[0x1F534] = { 236, 72, 72 },
	[0x1F7E4] = { 150, 96, 56 },
	[0x274C] = { 236, 72, 72 },
	[0x1F9EA] = { 90, 214, 120 },
}

-- Clés d'images (Config.ICONS) -> icône dessinée de repli (image pas encore publiée par le serveur, ou identifiant refusé).
UiIcons.IMAGE_KEY = {
	r_coffre = "chest",
	r_parchemin_xp = "scroll",
	ui_epee = "sword",
	ui_etoile = "star",
	r_cadeau = "gift",
	r_calendrier = "calendar",
	ui_trophee = "trophy",
	ui_bouclier = "shield",
	ui_cadenas = "lock",
	ui_coeur = "heart",
	r_boost_revenu = "up",
	r_boost_vitesse = "speed",
	r_coins_s = "coin",
	r_coins_m = "coins",
	r_coins_l = "coins",
	r_jeton_combat = "medal",
	r_cosmetique_traine = "sparkle",
	r_plume = "feather",
	r_titre = "tag",
	r_mystere = "question",
	PetChien_v2 = "paw",
}

-- Améliorations (Config.UPGRADES, clé) -> icône et couleur d'accent de la carte.
UiIcons.UPGRADE = {
	slots = { icon = "house", accent = { 255, 170, 90 } },
	tm = { icon = "speed", accent = { 110, 214, 255 } },
	fing = { icon = "glove", accent = { 184, 148, 255 } },
	bag = { icon = "bag", accent = { 226, 170, 110 } },
	inc = { icon = "flame", accent = { 255, 140, 80 } },
	luck = { icon = "clover", accent = { 96, 226, 140 } },
	food = { icon = "meat", accent = { 255, 154, 120 } },
	lock = { icon = "lock", accent = { 255, 205, 64 } },
	crest = { icon = "shield", accent = { 120, 196, 255 } },
}
-- Catégories de la boutique Robux (Config.SHOP_CATEGORIES) -> icône dessinée (carte sans image publiée).
UiIcons.SHOP_CAT = { eggs = "egg", luck = "speed", coins = "coins", base = "shield", combat = "swords", season = "trophy", packs = "chest", cosmetics = "sparkle" }

local function firstCode(s)
	if type(s) ~= "string" or s == "" then
		return nil, 0
	end
	local cp, len = nil, 0
	pcall(function()
		for p, c in utf8.codes(s) do
			cp = c
			local nxt = string.find(s, "[\1-\127\194-\244]", p + 1)
			len = (nxt or (#s + 1)) - 1
			break
		end
	end)
	return cp, len
end
-- Vrai si le point de code est du texte « sûr » (lettre, chiffre, ponctuation française) : il s'affiche tel quel, ce n'est pas une icône.
local function textCode(cp)
	return type(cp) == "number" and (cp < 0x80 or (cp >= 0xA0 and cp <= 0x17F) or (cp >= 0x2010 and cp <= 0x2027) or cp == 0x2039 or cp == 0x203A)
end
UiIcons.textCode = textCode

-- Icône d'un emoji isolé (« 🥚 », « ⚔️ », « 🥇 ») : (clé, teinte RGB ou nil) ; nil si c'est du texte affichable (« 3 », « ‹ », « R$ ») ou une chaîne vide.
function UiIcons.fromGlyph(s)
	local cp = firstCode(s)
	if cp == nil or textCode(cp) then
		return nil, nil
	end
	return G[cp] or "dot", UiIcons.GLYPH_TINT[cp]
end

-- Texte commençant par un emoji (« 📖 INDEX 3/91 », « 💡 « Vendre »… ») : (clé de l'icône, reste du texte sans l'emoji ni les espaces). Sans emoji en tête :
-- (nil, texte inchangé). Les sélecteurs de variante (U+FE0F) et les liaisons (U+200D) qui suivent l'emoji sont retirés avec lui.
function UiIcons.leading(s)
	local cp, len = firstCode(s)
	if cp == nil or textCode(cp) then
		return nil, s
	end
	local rest = string.sub(s, len + 1)
	rest = string.gsub(rest, "^\239\184\143", "") -- U+FE0F
	rest = string.gsub(rest, "^\226\128\141", "") -- U+200D
	rest = string.gsub(rest, "^%s+", "")
	return G[cp] or "dot", rest
end

-- Icône dessinée d'une ligne de menu : clé d'image connue -> son équivalent dessiné ; sinon l'emoji ; sinon rien (nil). Retourne (clé, teinte, rareté d'œuf).
function UiIcons.forRow(iconKey, icon)
	if type(iconKey) == "string" and iconKey ~= "" then
		local m = UiIcons.IMAGE_KEY[iconKey]
		if m then
			return m, nil, nil
		end
		local tier = string.match(iconKey, "^oeuf_r(%d+)$") or string.match(iconKey, "^egg_r(%d+)$")
		if tier then
			return "egg", nil, tonumber(tier) -- l'appelant teinte l'œuf à la couleur de la rareté
		end
	end
	return UiIcons.fromGlyph(icon)
end

-- Couleur d'une primitive (teinte de l'appel pour « tint »). Retourne un triplet RGB.
function UiIcons.color(name, tint)
	if name == "tint" and type(tint) == "table" and type(tint[1]) == "number" then
		return tint
	end
	return UiIcons.COLORS[name] or UiIcons.COLORS.gray
end

-- Boîte englobante d'une primitive (en tenant compte de la rotation), pour les tests : { x0, y0, x1, y1 }.
function UiIcons.bounds(p)
	local w, h = p.w, p.h
	if p.k == "h" then
		w, h = 2 * p.w, p.h -- hexagone : deux côtés de large, côté x racine(3) de haut
	end
	local a = math.rad(p.rot or 0)
	local cw, sw = math.abs(math.cos(a)), math.abs(math.sin(a))
	local bw, bh = w * cw + h * sw, w * sw + h * cw
	return { p.x - bw / 2, p.y - bh / 2, p.x + bw / 2, p.y + bh / 2 }
end

---------------------------------------------------------------- Œufs de la boutique : même rendu que les œufs du carrousel (Config.EggFx.looks)
-- Motif 2D fidèle à l'apparence 3D d'un œuf (couleur, matériau verre, détails : taches, pixels, rayures, cristaux, couronne, fissures, anneau, étoiles,
-- éclats, ailes) : liste de primitives dans un carré unité, à poser derrière le ViewportFrame (repli quand le modèle 3D du monde n'est pas chargé :
-- StreamingEnabled, téléphone, carrousel pas encore construit). look = Config.EggFx.looks[...] avec les couleurs en Color3 ou en RGB.
local function rgbOf(c, def)
	if type(c) == "table" and type(c[1]) == "number" then
		return c
	end
	if c ~= nil and (type(c) == "userdata" or type(c) == "table") then
		local ok, r, g, bb = pcall(function()
			return c.R, c.G, c.B
		end)
		if ok and type(r) == "number" then
			return { math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(bb * 255 + 0.5) }
		end
	end
	return def
end
UiIcons.rgbOf = rgbOf
function UiIcons.eggArt(look, fallback)
	local base = rgbOf(look and look.color, rgbOf(fallback, { 220, 220, 230 }))
	local out = {}
	local function add(p, c)
		p.rgb = c
		out[#out + 1] = p
	end
	local glow = rgbOf(look and look.light, base)
	add(b(0.5, 0.56, 0.92, 0.92, "tint", 0.5, 0, 0.82), glow) -- halo de rareté (lumière de l'œuf)
	add(b(0.5, 0.62, 0.66, 0.62, "tint", 0.5), { 20, 18, 30 }) -- contour
	add(b(0.5, 0.43, 0.54, 0.64, "tint", 0.5), { 20, 18, 30 })
	add(b(0.5, 0.62, 0.6, 0.56, "tint", 0.5, 0, (look and look.glass) and 0.25 or 0), base)
	add(b(0.5, 0.43, 0.48, 0.58, "tint", 0.5, 0, (look and look.glass) and 0.25 or 0), base)
	local d = type(look) == "table" and type(look.details) == "table" and look.details or {}
	local function col(x)
		return rgbOf(x and x.color, { 255, 255, 255 })
	end
	if d.spots then
		add(b(0.4, 0.58, 0.12, 0.1, "tint", 0.5), col(d.spots))
		add(b(0.6, 0.7, 0.1, 0.08, "tint", 0.5), col(d.spots))
		add(b(0.58, 0.44, 0.08, 0.07, "tint", 0.5), col(d.spots))
	end
	if d.pixels then
		add(b(0.4, 0.62, 0.09, 0.09, "tint"), col(d.pixels))
		add(b(0.6, 0.52, 0.09, 0.09, "tint"), col(d.pixels))
		add(b(0.52, 0.74, 0.08, 0.08, "tint"), col(d.pixels))
	end
	if d.stripes then
		add(b(0.5, 0.52, 0.56, 0.06, "tint", 0.5), col(d.stripes))
		add(b(0.5, 0.66, 0.6, 0.06, "tint", 0.5), col(d.stripes))
	end
	if d.crystals then
		add(b(0.36, 0.56, 0.1, 0.1, "tint", 0.1, 45), col(d.crystals))
		add(b(0.64, 0.64, 0.1, 0.1, "tint", 0.1, 45), col(d.crystals))
		add(b(0.52, 0.4, 0.08, 0.08, "tint", 0.1, 45), col(d.crystals))
	end
	if d.cracks then
		add(b(0.44, 0.5, 0.04, 0.2, "tint", 0.5, 25), col(d.cracks))
		add(b(0.58, 0.66, 0.04, 0.18, "tint", 0.5, -30), col(d.cracks))
	end
	if d.shards then
		add(b(0.42, 0.58, 0.08, 0.12, "tint", 0.1, 30), col(d.shards))
		add(b(0.6, 0.48, 0.07, 0.11, "tint", 0.1, -20), col(d.shards))
	end
	if d.ring then
		add(o(0.5, 0.58, 0.8, 0.22, "tint", 0.04), col(d.ring))
	end
	if d.stars then
		add(b(0.42, 0.5, 0.09, 0.09, "tint", 0.1, 45), col(d.stars))
		add(b(0.6, 0.64, 0.08, 0.08, "tint", 0.1, 45), col(d.stars))
	end
	if d.crown then
		add(b(0.42, 0.16, 0.08, 0.08, "tint", 0.1, 45), col(d.crown))
		add(b(0.5, 0.13, 0.1, 0.1, "tint", 0.1, 45), col(d.crown))
		add(b(0.58, 0.16, 0.08, 0.08, "tint", 0.1, 45), col(d.crown))
	end
	if d.wings then
		add(b(0.18, 0.5, 0.2, 0.32, "tint", 0.5, -25, 0.15), col(d.wings))
		add(b(0.82, 0.5, 0.2, 0.32, "tint", 0.5, 25, 0.15), col(d.wings))
	end
	if d.halo then
		add(o(0.5, 0.1, 0.4, 0.1, "tint", 0.03), col(d.halo))
	end
	-- emblème (rune-œuf du jeu) et reflet
	add(b(0.5, 0.56, 0.12, 0.15, "tint", 0.5, 0, 0.25), rgbOf(look and look.emblem, { 255, 255, 255 }))
	add(b(0.4, 0.32, 0.1, 0.18, "white", 0.5, -15, 0.35), { 255, 255, 255 })
	return out
end

-- Toutes les icônes sont valides ? Retourne la liste des problèmes (vide = conforme) : forme hors du carré (tolérance 0,02), couleur inconnue, type inconnu.
function UiIcons.problems()
	local bad = {}
	for key, list in pairs(UiIcons.SHAPES) do
		if type(list) ~= "table" or #list == 0 then
			bad[#bad + 1] = key .. " : vide"
		else
			for i, p in ipairs(list) do
				if p.k ~= "b" and p.k ~= "o" and p.k ~= "h" and p.k ~= "t" then
					bad[#bad + 1] = key .. "#" .. i .. " : type"
				elseif UiIcons.COLORS[p.c] == nil then
					bad[#bad + 1] = key .. "#" .. i .. " : couleur " .. tostring(p.c)
				else
					local bb = UiIcons.bounds(p)
					if bb[1] < -0.02 or bb[2] < -0.02 or bb[3] > 1.02 or bb[4] > 1.02 then
						bad[#bad + 1] = key .. "#" .. i .. " : hors du carré"
					end
				end
			end
		end
	end
	for cp, key in pairs(G) do
		if UiIcons.SHAPES[key] == nil then
			bad[#bad + 1] = string.format("U+%X -> %s : icône absente", cp, tostring(key))
		end
	end
	for _, tbl in ipairs({ UiIcons.IMAGE_KEY, UiIcons.SHOP_CAT }) do
		for k, key in pairs(tbl) do
			if UiIcons.SHAPES[key] == nil then
				bad[#bad + 1] = tostring(k) .. " -> " .. tostring(key) .. " : icône absente"
			end
		end
	end
	for k, u in pairs(UiIcons.UPGRADE) do
		if UiIcons.SHAPES[u.icon] == nil then
			bad[#bad + 1] = "amélioration " .. k .. " : icône absente"
		end
	end
	return bad
end

return UiIcons
