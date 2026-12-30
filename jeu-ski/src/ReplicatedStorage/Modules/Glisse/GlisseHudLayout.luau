--!strict
-- GlisseHudLayout : placement PUR des éléments du HUD de glisse (testé sous Lune, tests/glisse_hud_layout.luau).
-- Toutes les positions sont en pixels dans l'espace de l'écran du HUD (ScreenGui), origine en haut à gauche.
-- Zones réservées à l'interface (session Interface) :
--   - bande des indices (HintView) : y de cfg.hudLayout.hintBand[1] à [2], toute la largeur ;
--   - boutons Menu / Quitter : coin haut-droit jusqu'à Ski_TopRightInset (y du bord inférieur).
-- compute(cfg, w, h, inset?, opts) -> { toast, panel, score, info, help?, jump?, trick?, grab?, disc? } = { x, y, w, h }
--   disc = bouton Ski / Snowboard, tactile seulement : sous les deux boutons d'action, ou à leur gauche sur écran très bas (le bas centre est
--   pris par la carte de vitesse officielle) ; à pied (opts.finger), à la place de « Recommencer », masqué à pied.
--   opts = { touch: bool (boutons tactiles affichés), finger: bool (écran tactile, à pied : cibles au doigt sans les boutons de glisse), help: bool (aide affichée),
--            bottomInset: px réservés en bas au centre par la carte de vitesse officielle (l'aide se place au-dessus) }

--   panel.row = true : boutons d'action côte à côte (écran très bas) ; panel.button = { w, h } d'un bouton

local Layout = {}

local function rect(x: number, y: number, w: number, h: number): any
	return { x = math.floor(x + 0.5), y = math.floor(y + 0.5), w = math.floor(w + 0.5), h = math.floor(h + 0.5) }
end

function Layout.overlaps(a: any, b: any): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

function Layout.inside(a: any, w: number, h: number): boolean
	return a.x >= 0 and a.y >= 0 and a.x + a.w <= w and a.y + a.h <= h
end

-- Téléphone en paysage, barres système déduites (≈ 280 px utiles) : la colonne « actions au-dessus du saut » ne tient pas. Les deux
-- actions passent côte à côte à gauche du saut, le message à leur gauche, le score entre l'état et les boutons de figure.
local function computeLow(lc: any, w: number, h: number, top: number, topRight: number): any
	local m, gap = lc.margin, lc.gap
	local bh, bw = lc.buttonHeightTouch, lc.panelWidthNarrow
	local j, s = lc.jumpSize, lc.trickSizeLow
	local out: any = {}
	out.jump = rect(w - m - j, h - m - j, j, j)
	out.trick = rect(out.jump.x - gap - s, h - m - s, s, s)
	out.grab = rect(out.trick.x - gap - s, out.trick.y, s, s)
	local pw = bw * 2 + gap
	-- au-dessus des boutons de figure, remontée sous le bouton Quitter si l'écran est encore plus bas
	-- à gauche des boutons Menu / Quitter si l'écran est trop bas pour passer dessous
	local py = math.min(top, out.trick.y - gap - bh)
	local px = out.jump.x - gap - pw
	if py < topRight then
		px = math.min(px, w - lc.topRightWidth - gap - pw)
	end
	out.panel = rect(px, py, pw, bh)
	out.panel.row = true
	out.panel.button = { w = bw, h = bh }
	out.disc = rect(px - gap - lc.discWidth, py, lc.discWidth, bh)
	out.toast = rect(m, top, math.max(60, out.disc.x - gap - m), lc.toastHeight)
	local infoW = math.min(150, w * 0.2)
	out.info = rect(m, h - m - lc.infoHeight, infoW, lc.infoHeight)
	local sTop = math.max(out.toast.y + out.toast.h, out.disc.y + out.disc.h) + gap
	local sx = out.info.x + out.info.w + gap
	out.score = rect(sx, sTop, math.max(0, math.min(out.grab.x, out.panel.x) - gap - sx), math.min(lc.scoreHeight, math.max(0, h - m - sTop)))
	return out
end

function Layout.compute(cfg: any, w: number, h: number, inset: number?, opts: any?): any
	local lc = cfg.hudLayout
	opts = opts or {}
	local m = lc.margin
	local topRight = if type(inset) == "number" and inset == inset then math.clamp(inset, 0, h * 0.5) else lc.defaultInset
	-- tout ce qui est en haut commence sous la bande des indices ET sous les boutons Menu / Quitter
	local top = math.max(topRight, lc.hintBand[2]) + lc.gap
	local out: any = {}

	-- Actions (Recommencer, À pied / Chausser) : colonne droite, sous les boutons d'Interface
	local narrow = w < lc.narrowWidth
	local panelW = if narrow then lc.panelWidthNarrow else lc.panelWidth
	local buttonH = if opts.touch or opts.finger then lc.buttonHeightTouch else lc.buttonHeight
	local panelH = buttonH * 2 + lc.gap
	local discRow = if opts.touch then buttonH + lc.gap else 0 -- troisième bouton de la colonne, en glisse au doigt
	if opts.touch and top + panelH + discRow + lc.gap > h - m - lc.jumpSize then
		return computeLow(lc, w, h, top, topRight)
	end
	out.panel = rect(w - m - panelW, top, panelW, panelH)
	out.panel.button = { w = panelW, h = buttonH }
	if opts.finger and not opts.touch then
		-- à pied au doigt : « Chausser » seul dans le panneau, la discipline juste dessous
		out.panel = rect(out.panel.x, top, panelW, buttonH)
		out.panel.button = { w = panelW, h = buttonH }
		out.disc = rect(out.panel.x, top + buttonH + lc.gap, panelW, buttonH)
	end
	if opts.touch then
		out.disc = rect(out.panel.x, top + panelH + lc.gap, panelW, buttonH)
	end
	local columnBottom = top + panelH + discRow -- bas de la colonne, bouton de discipline compris

	-- Message éphémère : centré entre les colonnes ; sur écran étroit, sous le panneau d'actions
	local free = w - 2 * (panelW + 2 * m)
	if free >= lc.toastMinWidth then
		local tw = math.min(free, lc.toastMaxWidth)
		out.toast = rect((w - tw) / 2, top, tw, lc.toastHeight)
	else
		local tw = math.min(w - 2 * m, lc.toastMaxWidth)
		out.toast = rect((w - tw) / 2, columnBottom + lc.gap, tw, lc.toastHeight)
	end

	-- Bas d'écran : aide (clavier / manette), au-dessus l'état de la glisse (neige, stabilité)
	local bottom = h - m
	if opts.help then
		local reserved = if type(opts.bottomInset) == "number" and opts.bottomInset > m then opts.bottomInset + lc.gap else 0
		out.help = rect(w * 0.05, math.min(bottom, h - reserved) - lc.helpHeight, w * 0.9, lc.helpHeight)
		bottom = out.help.y - lc.gap
	end
	-- Tactile : saut (grand), figure et grab (au-dessus), colonne droite basse
	local touchTop = h
	if opts.touch then
		local j, s = lc.jumpSize, lc.trickSize
		out.jump = rect(w - m - j, h - m - j, j, j)
		out.trick = rect(w - m - s, out.jump.y - lc.gap - s, s, s)
		out.grab = rect(out.trick.x - lc.gap - s, out.trick.y, s, s)
		if out.trick.y < columnBottom + lc.gap then
			-- écran bas (mobile paysage) : figure et grab sur la ligne du saut, à sa gauche (jamais sous le panneau)
			out.trick = rect(out.jump.x - lc.gap - s, h - m - s, s, s)
			out.grab = rect(out.trick.x - lc.gap - s, out.trick.y, s, s)
		end
		touchTop = math.min(out.trick.y, out.jump.y)
	end
	local infoW = math.min(lc.infoWidth, w * 0.5 - m)
	if opts.touch then
		infoW = math.min(infoW, out.grab.x - 2 * m) -- jamais sous les boutons tactiles
	end
	out.info = rect(m, bottom - lc.infoHeight, infoW, lc.infoHeight)

	-- Score (chiffres flottants + combo) : centré, sous le message, au-dessus de l'état ; évite les boutons tactiles
	local sTop = out.toast.y + out.toast.h + lc.gap
	local sBottom = out.info.y - lc.gap
	local maxW = math.min(lc.scoreWidth, w - 2 * m)
	if opts.touch and sBottom > touchTop then
		if touchTop - lc.gap - sTop >= lc.scoreMinHeight then
			sBottom = touchTop - lc.gap -- assez de hauteur au-dessus des boutons tactiles : la zone s'y arrête
		else
			-- sinon elle se resserre pour ne pas passer au-dessus de la colonne tactile
			local half = math.max(0, out.grab.x - lc.gap - w / 2)
			maxW = math.min(maxW, 2 * half)
		end
	end
	local sh = math.clamp(sBottom - sTop, 0, lc.scoreHeight)
	out.score = rect((w - maxW) / 2, sTop, maxW, sh)
	return out
end

-- Rectangles des zones réservées à l'interface (pour les tests et le débogage).
function Layout.reserved(cfg: any, w: number, inset: number?): { any }
	local lc = cfg.hudLayout
	local topRight = if type(inset) == "number" then inset else lc.defaultInset
	return {
		rect(0, lc.hintBand[1], w, lc.hintBand[2] - lc.hintBand[1]),
		rect(w - lc.topRightWidth, 0, lc.topRightWidth, topRight),
	}
end

return Layout
