-- ModuleScript : ReplicatedStorage/Shared/Layout
-- Disposition PURE de l'interface fixe (HUD) : tout est ancré aux bords (compteurs et objectif à gauche, bannière et notifications en haut
-- à droite, conseils en bas à gauche, boutons de menu en colonne en bas à droite) ; la zone centrale reste libre pour voir le personnage.
-- Testée avec une matrice d'appareils (tests/run.luau). Unités : pixels « de conception » ; le HUD est mis à l'échelle par `scale`.
local Layout = {}

Layout.MIN_SCALE = 0.85 -- en dessous, les boutons passent sous 44 px (cible tactile minimale)
Layout.MAX_SCALE = 1.25
Layout.EDGE = 8
Layout.NAV_BUTTON = 52
Layout.NAV_GAP = 4
-- Zone centrale à garder libre (en fraction de l'écran) : le personnage et la caméra.
Layout.CENTER = { x0 = 0.32, x1 = 0.68, y0 = 0.32, y1 = 0.75 }

function Layout.scaleFor(vw, vh)
	local s = math.min(vw / 900, vh / 520)
	if s ~= s then
		s = 1
	end
	return math.max(Layout.MIN_SCALE, math.min(Layout.MAX_SCALE, s))
end

-- Retour Studio : hauteur de la barre Roblox (menu, chat, micro : 58 px réels avec l'interface actuelle). Le HUD (ScreenInsets = CoreUISafeInsets)
-- commence normalement SOUS elle ; si la zone de l'interface n'a pas été réduite (réglage absent, ancien client), topPad la dégage quand même.
Layout.TOP_BAR = 58
Layout.COMPACT_H = 470 -- hauteur de conception sous laquelle la vitesse se range à droite des pièces
Layout.TOOLS = { w = 160, h = 74, gap = 6 } -- boutons de base (porte + fraîcheur de l'œuf), sous la colonne de gauche (Layout.tools)
-- Marge haute à AJOUTER (px réels) : cut = hauteur que la zone sûre a déjà retirée à l'écran (viewport - zone de l'interface). Jamais négative.
function Layout.topPad(cut)
	if type(cut) ~= "number" or cut ~= cut then
		return Layout.TOP_BAR
	end
	return math.max(0, Layout.TOP_BAR - math.max(0, cut))
end

-- Rectangles { x, y, w, h } en pixels de conception pour une zone d'interface de vw x vh pixels réels. topPad (px réels, défaut 0) : décalage vertical
-- des éléments du HAUT (compteurs, objectif, bannière, notifications) pour ne jamais passer sous la barre Roblox. Retourne (rects, scale, dw, dh).
function Layout.rects(vw, vh, navCount, topPad)
	navCount = navCount or 6
	local s = Layout.scaleFor(vw, vh)
	local dw, dh = vw / s, vh / s
	local e = Layout.EDGE
	local top = e + ((type(topPad) == "number" and topPad > 0) and topPad / s or 0)
	local navH = navCount * Layout.NAV_BUTTON + (navCount - 1) * Layout.NAV_GAP
	local navW = Layout.NAV_BUTTON
	local rightW = math.min(330, math.max(180, dw - 196 - 3 * e)) -- bannière et notifications : à droite des compteurs
	local nav = { x = dw - e - navW, y = dh - e - navH, w = navW, h = navH }
	-- Notifications : sous la bannière, à droite des compteurs ; décalées à gauche de la colonne de menu si celle-ci monte jusqu'à elles.
	local toastsTop, toastsH = top + 46, 76
	local right = (nav.y < toastsTop + toastsH) and (nav.x - e) or (dw - e)
	local toastsW = math.min(240, right - (e + 196 + e))
	-- Retour Studio : écran bas (téléphone en paysage, dh < COMPACT_H) : le compteur de vitesse passe À DROITE des pièces (une rangée) au lieu
	-- d'empiler 4 blocs à gauche (la vitesse chevauchait l'objectif et les boutons de base).
	local compact = dh < Layout.COMPACT_H
	local col = compact and 0 or 58
	local r = {
		pillCoins = { x = e, y = top, w = 196, h = 52 },
		pillSpeed = compact and { x = e + 202, y = top, w = 196, h = 52 } or { x = e, y = top + 58, w = 196, h = 52 },
		objective = { x = e, y = top + col + 60, w = 196, h = 78 },
		carry = { x = e, y = top + col + 146, w = 170, h = 26 },
		hp = { x = e, y = dh - e - 44 - 28, w = 170, h = 22 }, -- au-dessus des conseils, bas gauche (jamais au centre)
		banner = { x = dw - e - rightW, y = top, w = rightW, h = 40 },
		toasts = { x = right - toastsW, y = toastsTop, w = toastsW, h = toastsH },
		nav = nav,
		hint = { x = e, y = dh - e - 44, w = math.min(260, dw - navW - 3 * e - 8), h = 44 },
		offer = { x = e, y = dh - e - 44, w = math.min(260, dw - navW - 3 * e - 8), h = 44 }, -- offre d'achat non bloquante : prend la place du conseil (jamais les deux)
	}
	return r, s, dw, dh
end

-- Retour Studio : boutons de base (porte, fraîcheur de l'œuf porté) juste sous le bloc « œuf porté » de la colonne de gauche.
function Layout.tools(r)
	local c = r.carry
	return { x = c.x, y = c.y + c.h + Layout.TOOLS.gap, w = Layout.TOOLS.w, h = Layout.TOOLS.h }
end

local function overlap(a, b)
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end
Layout.overlap = overlap

-- Zone centrale à garder libre, en pixels de conception pour cet écran.
function Layout.centerRect(vw, vh)
	local s = Layout.scaleFor(vw, vh)
	local c = Layout.CENTER
	return { x = c.x0 * vw / s, y = c.y0 * vh / s, w = (c.x1 - c.x0) * vw / s, h = (c.y1 - c.y0) * vh / s }
end

-- Lot 26 (P4-6) : colonne de boutons ronds de droite (✨ évolution, ⚔️ arène), à 30 % de la hauteur, boutons de 44 px RÉELS (ces boutons sont
-- dans des ScreenGui non mis à l'échelle). Positions verticales fixes (décalage en px depuis 30 % de la hauteur) ; position horizontale `right` (px depuis
-- le bord droit) : 8 px, ou juste à gauche de la colonne de menu quand elle la chevaucherait (téléphone en paysage : le menu monte jusqu'en haut).
Layout.SIDE = { size = 44, gap = 4, scaleY = 0.3, y = { EvolveButton = -96, ArenaButton = -48 } }
function Layout.side(vw, vh, navCount)
	local r, s, dw = Layout.rects(vw, vh, navCount)
	local S = Layout.SIDE
	local y0 = S.scaleY * vh
	local top, bottom = y0 + S.y.EvolveButton, y0 + S.y.ArenaButton + S.size
	local right = Layout.EDGE
	if bottom + S.gap > r.nav.y * s then
		right = (dw - r.nav.x) * s + Layout.EDGE
	end
	return { right = right, top = top, bottom = bottom, x = vw - right - S.size, size = S.size, scaleY = S.scaleY, y = S.y }
end

return Layout
