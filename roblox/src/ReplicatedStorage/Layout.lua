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
-- des éléments du HAUT (compteurs, objectif, bannière, notifications) pour ne jamais passer sous la barre Roblox. Retourne (rects, scale, dw, dh, extra).
-- UI adaptative : `prof` (facultatif) = profil d'appareil de UiStyle.deviceProfile (classe, échelle, marge, zones tactiles réservées). Sans profil, ou
-- bureau / console : disposition historique (colonne de menu en bas à droite). Téléphone / tablette : Layout.touchRects (coins du joystick et du saut libres).
-- extra = { skip, tools, away, msg, profile } : bouton « Passer › », boutons de base, carte « gains d'absence », emplacement des messages passagers.
function Layout.rects(vw, vh, navCount, topPad, prof)
	navCount = navCount or 6
	if type(prof) == "table" and prof.touch == true then
		return Layout.touchRects(vw, vh, navCount, topPad, prof)
	end
	local s = Layout.scaleFor(vw, vh)
	if type(prof) == "table" and type(prof.scale) == "number" and prof.scale == prof.scale then
		s = math.max(Layout.MIN_SCALE, prof.scale)
	end
	local dw, dh = vw / s, vh / s
	local e = (type(prof) == "table" and type(prof.edge) == "number") and prof.edge or Layout.EDGE -- console : marge de télévision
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
	nav.dir, nav.cols, nav.rows, nav.gap = "v", 1, navCount, Layout.NAV_GAP
	return r, s, dw, dh, Layout.extras(r, dw, e, "desk")
end

-- UI adaptative : éléments placés hors de la table historique (pour ne pas changer les anciens tests) : « Passer › » (58 x 44, à droite de l'objectif),
-- boutons de base (Layout.tools), carte « gains pendant ton absence » (en haut au centre entre la colonne de gauche et la bannière, sinon à la place du
-- conseil), emplacement des messages passagers `msg` (notifications ET bandeau de zone : un seul à la fois, voir Client / Ambience).
function Layout.extras(r, dw, e, profile)
	local o = r.objective
	local skip = { x = o.x + o.w + 4, y = o.y, w = 58, h = 44 }
	local leftEdge = math.max(skip.x + skip.w, r.pillSpeed.x + r.pillSpeed.w) + e
	local span = r.banner.x - e - leftEdge
	local away
	if span >= 220 then
		local w = math.min(300, span)
		away = { x = leftEdge + (span - w) / 2, y = r.pillCoins.y, w = w, h = 44 }
	else
		away = { x = r.hint.x, y = r.hint.y, w = r.hint.w, h = r.hint.h }
	end
	local t = r.toasts
	return { skip = skip, tools = Layout.tools(r), away = away, msg = { x = t.x, y = t.y, w = t.w, h = t.h }, profile = profile, target = 44 }
end

-- UI adaptative : disposition TACTILE (téléphone, tablette). Unités de conception (px réels = px de conception x échelle).
-- * coins réservés (REFONTE_V3_REFERENCES §1.2) : bas-gauche (joystick) et bas-droite (saut), en px réels dans prof.joy / prof.jump : aucun élément dedans ;
-- * cibles du rail espacées de prof.gap (>= 8 px réels) ;
-- * profil « haut » (tablette, téléphone en portrait) : colonne de gauche comme au bureau, rail en colonne(s) à droite AU-DESSUS du bouton de saut ;
-- * profil « bas » (téléphone en paysage, zone de 300 px de haut environ) : une rangée en haut (pièces, vitesse, objectif, Passer), rail en barre
--   horizontale centrée en bas ENTRE le joystick et le saut, bannière d'événement et notifications en haut à droite.
Layout.TOUCH_PILL = { phone = 150, tablet = 196 }
Layout.TARGET_TOUCH = 52 -- cible tactile en px de conception : 52 x 0,85 (échelle plancher) = 44 px réels
Layout.TOOLS_TOUCH_H = Layout.TARGET_TOUCH + 6 + 24 -- porte (52) + fraîcheur de l'œuf (24)
-- Zone du personnage sur un téléphone en paysage (caméra au-dessus et derrière lui : il occupe le bas du centre) : haut abaissé à 40 %.
Layout.CENTER_SHORT = { x0 = 0.32, x1 = 0.68, y0 = 0.40, y1 = 0.75 }
Layout.TOUCH_OBJ = { phone = 170, tablet = 196 }
local function railGrid(n, rowsMax, B, g)
	local rows = math.max(1, math.min(n, rowsMax))
	local cols = math.ceil(n / rows)
	rows = math.ceil(n / cols)
	return cols, rows, cols * B + (cols - 1) * g, rows * B + (rows - 1) * g
end
function Layout.touchRects(vw, vh, navCount, topPad, prof)
	local n = math.max(1, math.floor(navCount or 6))
	local s = math.max(Layout.MIN_SCALE, (type(prof.scale) == "number" and prof.scale == prof.scale) and prof.scale or Layout.scaleFor(vw, vh))
	local dw, dh = vw / s, vh / s
	local e = (type(prof.edge) == "number" and prof.edge or Layout.EDGE)
	local g = (type(prof.gap) == "number" and prof.gap or 10)
	local B = Layout.NAV_BUTTON
	local top = e + ((type(topPad) == "number" and topPad > 0) and topPad / s or 0)
	local joy = type(prof.joy) == "table" and prof.joy or { 150, 150 }
	local jump = type(prof.jump) == "table" and prof.jump or { 150, 150 }
	local joyW, joyH, jumpW, jumpH = joy[1] / s, joy[2] / s, jump[1] / s, jump[2] / s
	local pw = Layout.TOUCH_PILL[prof.class] or 196
	local ow = Layout.TOUCH_OBJ[prof.class] or 196
	local r = {}
	r.pillCoins = { x = e, y = top, w = pw, h = 52 }
	r.pillSpeed = { x = e + pw + 6, y = top, w = pw, h = 52 }
	-- profil « haut » si la colonne de gauche (objectif, œuf porté, boutons de base) et le conseil tiennent au-dessus du joystick
	local T = Layout.TARGET_TOUCH
	local toolsH = Layout.TOOLS_TOUCH_H
	local tallBottom = top + 58 + 78 + 8 + 26 + 6 + toolsH
	local hintY = dh - joyH - e - T
	local navBottom = dh - jumpH - e
	local cols1 = railGrid(n, math.floor((navBottom - top + g) / (B + g)), B, g)
	local profile = (hintY - 28 - e >= tallBottom + e and cols1 <= 2) and "touchTall" or "touchShort"
	local nav, skip
	if profile == "touchTall" then
		local cols, rows, nw, nh = railGrid(n, math.floor((navBottom - top + g) / (B + g)), B, g)
		nav = { x = dw - e - nw, y = navBottom - nh, w = nw, h = nh, dir = "v", cols = cols, rows = rows, gap = g }
		r.objective = { x = e, y = top + 58, w = ow, h = 78 }
		skip = { x = e + ow + 4, y = top + 58, w = 58, h = T }
		r.carry = { x = e, y = top + 144, w = 170, h = 26 }
		local tools = { x = e, y = top + 176, w = Layout.TOOLS.w, h = toolsH }
		local hw = math.min(260, nav.x - 2 * e)
		r.hint = { x = e, y = hintY, w = hw, h = T }
		r.hp = { x = e, y = hintY - 28, w = 170, h = 22 }
		-- bannière et notifications : en haut à droite s'il y a la place, sinon empilées dans la colonne de gauche sous les boutons de base
		local leftEdge = math.max(r.pillSpeed.x + pw, skip.x + skip.w) + e
		local rightW = math.min(330, dw - e - leftEdge)
		if rightW >= 180 then
			r.banner = { x = dw - e - rightW, y = top, w = rightW, h = 40 }
			local tTop = top + 46
			local right = (nav.y < tTop + 76 + e) and (nav.x - e) or (dw - e)
			local tw = math.min(240, right - leftEdge)
			r.toasts = { x = right - tw, y = tTop, w = tw, h = 76 }
		else
			local y0 = tools.y + tools.h + e
			local w = math.min(260, nav.x - 2 * e)
			r.banner = { x = e, y = y0, w = w, h = 40 }
			r.toasts = { x = e, y = y0 + 46, w = math.min(240, w), h = 76 }
		end
		r.nav, r.offer = nav, { x = r.hint.x, y = r.hint.y, w = r.hint.w, h = r.hint.h }
		local ex = Layout.extras(r, dw, e, profile)
		ex.skip, ex.tools, ex.target = skip, tools, T
		return r, s, dw, dh, ex
	end
	-- profil « bas » : rangée du haut
	r.objective = { x = e + 2 * (pw + 6), y = top, w = ow, h = 78 }
	skip = { x = r.objective.x + ow + 4, y = top, w = 58, h = T }
	local rowRight = skip.x + skip.w
	r.carry = { x = e, y = top + 58, w = 170, h = 26 }
	local tools = { x = e, y = top + 88, w = Layout.TOOLS.w, h = toolsH }
	-- rail : barre horizontale centrée entre le joystick et le saut ; sinon colonne(s) à droite au-dessus du saut
	local x0, x1 = joyW + e, dw - jumpW - e
	local barW = n * B + (n - 1) * g
	if barW <= x1 - x0 then
		nav = { x = x0 + (x1 - x0 - barW) / 2, y = dh - e - B, w = barW, h = B, dir = "h", cols = n, rows = 1, gap = g }
	else
		local cols, rows, nw, nh = railGrid(n, math.floor((navBottom - top - 52 - e + g) / (B + g)), B, g)
		nav = { x = dw - e - nw, y = navBottom - nh, w = nw, h = nh, dir = "v", cols = cols, rows = rows, gap = g }
	end
	local rx = rowRight + e
	local rw = math.max(120, (nav.dir == "v" and nav.y < top + 46 + 76 + e) and (nav.x - e - rx) or (dw - e - rx))
	r.banner = { x = rx, y = top, w = math.min(330, rw), h = 40 }
	r.hp = { x = rx, y = top + 46, w = math.min(170, rw), h = 22 } -- barre de vie sous la bannière (plus bas, elle mordait sur le personnage)
	local tw = math.min(240, rw)
	r.toasts = { x = rx + math.min(330, rw) - tw, y = top + 74, w = tw, h = 76 }
	local hx = e + 170 + e
	r.hint = { x = hx, y = top + 78 + 4, w = math.max(120, math.min(260, rx - e - hx)), h = T }
	r.offer = { x = r.hint.x, y = r.hint.y, w = r.hint.w, h = r.hint.h }
	r.nav = nav
	local ex = Layout.extras(r, dw, e, profile)
	ex.skip, ex.tools, ex.target = skip, tools, T
	ex.away = { x = r.hint.x, y = r.hint.y, w = r.hint.w, h = r.hint.h }
	return r, s, dw, dh, ex
end

-- Zones tactiles réservées en px de conception (bas-gauche joystick, bas-droite saut) pour un profil tactile ; {} sinon.
function Layout.reserved(vw, vh, s, prof)
	if type(prof) ~= "table" or prof.touch ~= true then
		return {}
	end
	local dw, dh = vw / s, vh / s
	local j, k = prof.joy or { 150, 150 }, prof.jump or { 150, 150 }
	return {
		joystick = { x = 0, y = dh - j[2] / s, w = j[1] / s, h = j[2] / s },
		jump = { x = dw - k[1] / s, y = dh - k[2] / s, w = k[1] / s, h = k[2] / s },
	}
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

-- UI adaptative : zone du personnage pour un profil donné (s = échelle réellement appliquée) ; nil en portrait tactile (écran étroit : le personnage
-- est au centre mais la colonne de gauche occupe forcément la moitié de la largeur ; règle « aucun chevauchement » et coins réservés seulement).
function Layout.centerFor(vw, vh, s, profile)
	if profile == "touchTall" and vh > vw then
		return nil
	end
	local c = (profile == "touchShort") and Layout.CENTER_SHORT or Layout.CENTER
	return { x = c.x0 * vw / s, y = c.y0 * vh / s, w = (c.x1 - c.x0) * vw / s, h = (c.y1 - c.y0) * vh / s }
end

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
