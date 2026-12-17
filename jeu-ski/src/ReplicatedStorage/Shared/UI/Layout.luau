-- Shared/UI/Layout : mise en page adaptative (téléphone, tablette, console, PC). Pur ; la config est injectée.

local Layout = {}

-- viewport : { x, y } en pixels ; platform : "touch" | "pad" | "kb" ; cfg : Config.UI.Layout.
-- textScale (réglage « Taille du texte », 0,85 à 1,3, défaut 1) agrandit ou réduit toute l'interface (marges et boîtes incluses : aucun texte coupé).
function Layout.profile(cfg, viewportX: number, viewportY: number, platform: string, textScale: number?)
	local rawScale = math.min(viewportX / cfg.ReferenceSize.x, viewportY / cfg.ReferenceSize.y)
	local user = if type(textScale) == "number" and textScale == textScale and textScale > 0 then math.clamp(textScale, 0.5, 2) else 1
	local scale = math.clamp(rawScale * user, cfg.MinScale, cfg.MaxScale)
	local minSize = if platform == "touch" then cfg.MinTouchSize else cfg.MinPointerSize
	return {
		platform = platform,
		scale = scale,
		compact = viewportX < cfg.CompactWidth,
		minSize = minSize,
		navWidth = (if viewportX < cfg.CompactWidth then cfg.NavListWidthCompact else cfg.NavListWidth) * scale,
		gap = math.max(2, math.floor(cfg.Gap * scale)),
		-- console/manette : cibles et focus plus grands (lecture à distance)
		focusBoost = if platform == "pad" then 1.15 else 1,
	}
end

-- Taille réelle (px) d'un élément de taille de base `base` : mise à l'échelle puis plancher tactile/pointeur.
function Layout.size(profile, base: number): number
	return math.max(base * profile.scale * profile.focusBoost, profile.minSize)
end

-- Hauteur d'une ligne de navigation.
function Layout.navButtonHeight(cfg, profile): number
	return Layout.size(profile, cfg.NavButtonHeight)
end

-- Taille de police réelle (px), jamais sous le minimum lisible.
function Layout.font(cfg, profile, base: number): number
	return math.max(base * profile.scale, cfg.MinFont)
end

return Layout
