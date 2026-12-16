-- ModuleScript : StarterPlayerScripts/CurrencyBadge
-- Refonte des menus v4 (retour Studio du 2026-12-16) : écusson de monnaie du HUD, DESSINÉ par le code (aucune image, aucun emoji).
-- Remplace la « gélule noire à liseré doré » et sa pièce ronde : une médaille HEXAGONALE dorée en relief (contour sombre, bord, face, facette claire,
-- reflet) posée à gauche sur une plaque arrondie en dégradé bleu nuit, valeur en gros, « +N/s » en petit dessous. Géométrie : UiStyle.coinBadge / hexRects
-- (purs, testés). Tout reste DANS le cadre fourni (taille réglée par Layout.pillCoins) : rien ne déborde sur la barre Roblox ni sur l'objectif.
-- Aucune erreur ne sort d'ici (pcall) : retourne nil si la construction échoue (le client garde alors un simple texte).
local CurrencyBadge = {}

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function rgb(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- Hexagone plein (3 rectangles tournés, sans liseré : un UIStroke montrerait les jointures) centré en (cx, cy), côté `side`.
local function hexagon(UiStyle, parent, cx, cy, side, color, z, name)
	local holder = make("Frame", { Name = name, BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0), Position = UDim2.fromOffset(cx, cy), ZIndex = z, Active = false }, parent)
	local rects = UiStyle.hexRects(side)
	for i, r in ipairs(rects) do
		make("Frame", {
			Name = "Hex" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(0, 0),
			Size = UDim2.fromOffset(r.w, r.h),
			Rotation = r.rot,
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			ZIndex = z,
			Active = false,
		}, holder)
	end
	return holder
end

-- Construit l'écusson dans `frame` (cadre transparent du HUD, w x h px de conception). deps = { UiStyle, font, bodyFont }.
-- Retourne { value = TextLabel, rate = TextLabel, plate = Frame, medal = Frame } ou nil.
function CurrencyBadge.build(frame, deps)
	local ok, out = pcall(function()
		local US = deps.UiStyle
		local C = US.COLORS
		local w, h = frame.AbsoluteSize.X, frame.AbsoluteSize.Y
		if w < 80 then
			w, h = frame.Size.X.Offset, frame.Size.Y.Offset
		end
		local g = US.coinBadge(w, h)
		frame.BackgroundTransparency = 1
		-- plaque : dégradé bleu nuit, liseré doré discret, reflet en haut (relief), coins arrondis
		local plate = make("Frame", {
			Name = "CoinPlate",
			Position = UDim2.fromOffset(g.plate.x, g.plate.y),
			Size = UDim2.new(1, -g.plate.x, 1, -2 * g.plate.y),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			ZIndex = 1,
			Active = false,
		}, frame)
		make("UICorner", { CornerRadius = UDim.new(0, US.COIN_BADGE.plateR) }, plate)
		make("UIGradient", { Color = ColorSequence.new(rgb(US.mix(C.cardHi, US.ACCENT.shop, 0.12)), rgb(C.pill)), Rotation = 90 }, plate)
		make("UIStroke", { Color = rgb(US.ACCENT.shop), Thickness = 1.5, Transparency = 0.35 }, plate)
		local gloss = make("Frame", {
			Name = "Gloss",
			Position = UDim2.fromOffset(4, 2),
			Size = UDim2.new(1, -8, 0.42, 0),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.9,
			BorderSizePixel = 0,
			ZIndex = 2,
			Active = false,
		}, plate)
		make("UICorner", { CornerRadius = UDim.new(0, US.COIN_BADGE.plateR - 4) }, gloss)
		-- médaille hexagonale en relief : contour (plus grand, sombre), bord doré foncé, face dorée, facette claire, reflet
		local m = g.medal
		local medal = make("Frame", { Name = "CoinMedal", BackgroundTransparency = 1, Position = UDim2.fromOffset(m.x, m.y), Size = UDim2.fromOffset(m.w, m.h), ZIndex = 3, Active = false }, frame)
		local cx, cy = m.w / 2, m.h / 2
		local L = US.COIN_BADGE.layers -- décalages du côté (px) : contour, bord, face, facette
		local gold = US.ACCENT.shop
		hexagon(US, medal, cx, cy + 1, m.side + L[1] * 0.6, rgb({ 70, 40, 4 }), 3, "Outline")
		hexagon(US, medal, cx, cy, m.side + L[2], rgb(US.shade(gold, -0.28)), 4, "Rim")
		hexagon(US, medal, cx, cy - 0.5, m.side + L[3], rgb(gold), 5, "Face")
		hexagon(US, medal, cx, cy - 1.5, m.side + L[4], rgb(US.shade(gold, 0.42)), 6, "Facet")
		local shine = make("Frame", {
			Name = "Shine",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(cx - m.side * 0.32, cy - m.side * 0.42),
			Size = UDim2.fromOffset(math.max(3, m.side * 0.5), 3),
			Rotation = -30,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.25,
			BorderSizePixel = 0,
			ZIndex = 7,
			Active = false,
		}, medal)
		make("UICorner", { CornerRadius = UDim.new(1, 0) }, shine)
		-- textes : valeur (titre gras, ombre douce) et gains par seconde en petit dessous
		local value = make("TextLabel", {
			Name = "CoinValue",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(g.value.x, g.value.y),
			Size = UDim2.new(1, -g.value.x - 8, 0, g.value.h),
			Text = "0",
			Font = deps.font,
			TextSize = g.text.value,
			TextColor3 = rgb(C.text),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextStrokeTransparency = 0.55,
			ZIndex = 8,
			Active = false,
		}, frame)
		local rate = make("TextLabel", {
			Name = "CoinRate",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(g.rate.x, g.rate.y),
			Size = UDim2.new(1, -g.rate.x - 8, 0, g.rate.h),
			Text = "",
			Font = deps.bodyFont or deps.font,
			TextSize = g.text.rate,
			TextColor3 = rgb(C.green),
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 8,
			Active = false,
		}, frame)
		return { value = value, rate = rate, plate = plate, medal = medal }
	end)
	return ok and out or nil
end

return CurrencyBadge
