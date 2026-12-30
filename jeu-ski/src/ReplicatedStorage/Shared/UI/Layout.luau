-- Shared/UI/Layout : mise en page adaptative (téléphone, tablette, console, PC). Pur ; la config est injectée.

local Layout = {}

-- viewport : { x, y } en pixels ; platform : "touch" | "pad" | "kb" ; cfg : Config.UI.Layout.
-- textScale (réglage « Taille du texte », 0,85 à 1,3, défaut 1) agrandit ou réduit toute l'interface (marges et boîtes incluses : aucun texte coupé).
-- Il s'applique APRÈS le plancher MinScale : sur téléphone (échelle brute 0,3 à 0,5, relevée à 0,6) il n'avait sinon aucun effet. L'échelle finale
-- ne descend jamais sous MinScale : au téléphone, « plus petit » que la taille par défaut serait illisible.
-- landscape : plus large que haut ; short : téléphone couché (très peu de hauteur) : les écrans se rangent en colonnes.
function Layout.profile(cfg, viewportX: number, viewportY: number, platform: string, textScale: number?)
	local rawScale = math.min(viewportX / cfg.ReferenceSize.x, viewportY / cfg.ReferenceSize.y)
	local user = if type(textScale) == "number" and textScale == textScale and textScale > 0 then math.clamp(textScale, 0.5, 2) else 1
	local scale = math.clamp(math.clamp(rawScale, cfg.MinScale, cfg.MaxScale) * user, cfg.MinScale, cfg.MaxScale)
	local landscape = viewportX > viewportY
	local minSize = if platform == "touch" then cfg.MinTouchSize else cfg.MinPointerSize
	local compact = viewportX < cfg.CompactWidth
	local navWidth = (if compact then cfg.NavListWidthCompact else cfg.NavListWidth) * scale
	if compact and landscape then
		navWidth = math.max(navWidth, cfg.NavListMinLandscape or 0)
	elseif compact and platform == "touch" then
		navWidth = math.min(navWidth, cfg.NavListMaxPortrait or math.huge)
	end
	return {
		platform = platform,
		scale = scale,
		compact = compact,
		landscape = landscape,
		short = landscape and viewportY < (cfg.ShortHeight or 0),
		textBoost = math.max(1, user), -- agrandit aussi la police plancher (au téléphone, presque tous les textes y sont)
		minSize = minSize,
		navWidth = navWidth,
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
	return math.max(base * profile.scale, cfg.MinFont * (profile.textBoost or 1))
end

return Layout
