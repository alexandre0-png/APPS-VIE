-- UIController/Widgets : fabrique de composants du kit « Hiver » (panneaux de glace, boutons biseautés, onglets, jauges, cœurs).
-- ctx = { profile, size(base), px(base), font(base), t(key, params), sound(name), reduceMotion(), minFont }. Aucun texte en dur.
-- Contrat : les anciennes fabriques (frame, label, button, scroll, paint) gardent leur signature ; les nouvelles
-- (panel, card, titleBar, iconButton, icon, tabs, input, toggle, bar, hearts, skin) renvoient l'instance racine puis, si utile, un contrôleur.
-- Les boutons n'utilisent plus btn.Text : passer par W.setText(btn, texte) et W.setVariant(btn, variante).
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Theme = require(script.Parent.Theme)
local UI = require(ReplicatedStorage.Config.UI)
local SkinModel = require(ReplicatedStorage.Shared.UI.SkinModel)
local TextModel = require(ReplicatedStorage.Shared.UI.TextModel)

local W = {}
local c = Theme.c
local p = Theme.p

function W.create(className: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(className)
	for k, v in props do
		(inst :: any)[k] = v
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

function W.corner(parent: Instance, radius: number)
	return W.create("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

function W.stroke(parent: Instance, color: Color3, thickness: number, transparency: number?)
	return W.create("UIStroke", {
		Color = color,
		Thickness = thickness,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

function W.padding(parent: Instance, px: number)
	local pad = UDim.new(0, px)
	return W.create("UIPadding", { PaddingTop = pad, PaddingBottom = pad, PaddingLeft = pad, PaddingRight = pad }, parent)
end

function W.list(parent: Instance, vertical: boolean, gap: number, align: Enum.HorizontalAlignment?)
	return W.create("UIListLayout", {
		FillDirection = if vertical then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Top,
	}, parent)
end

function W.frame(parent: Instance, props: { [string]: any }?)
	local f = props or {}
	if f.BackgroundColor3 == nil then
		f.BackgroundTransparency = 1
	end
	f.BorderSizePixel = 0
	return W.create("Frame", f, parent)
end

-- Contour bleu nuit des textes clairs (lisibles sur la glace) ; thickness en px.
function W.outline(label: Instance, thickness: number?)
	return W.create("UIStroke", {
		Color = p.textOutline,
		Thickness = thickness or 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		LineJoinMode = Enum.LineJoinMode.Round,
	}, label)
end

----------------------------------------------------------------------------------------------------
-- Textes (docs/TYPOGRAPHIE.md)
local function hasLayout(parent: Instance): boolean
	return parent:FindFirstChildOfClass("UIListLayout") ~= nil or parent:FindFirstChildOfClass("UIGridLayout") ~= nil
end

-- Ombre navy décalée derrière un texte (copie synchronisée). Ignorée si le parent a une mise en page automatique (la copie y prendrait une place).
local function attachShadow(label: TextLabel, offset: number)
	local parent = label.Parent
	if not parent or offset <= 0 or hasLayout(parent) then
		return
	end
	local shadow = W.create("TextLabel", {
		Name = "Shadow",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = label.Text,
		FontFace = label.FontFace,
		TextScaled = true,
		TextWrapped = true,
		RichText = label.RichText,
		TextColor3 = p.textOutline,
		TextXAlignment = label.TextXAlignment,
		TextYAlignment = label.TextYAlignment,
		AnchorPoint = label.AnchorPoint,
		Active = false,
	}, parent)
	W.create("UITextSizeConstraint", { MinTextSize = 1, MaxTextSize = 200 }, shadow)
	local function sync()
		shadow.Text = label.Text
		shadow.RichText = label.RichText
		shadow.Size = label.Size
		shadow.Position = label.Position + UDim2.fromOffset(0, offset)
		shadow.ZIndex = math.max(0, label.ZIndex - 1)
		shadow.Visible = label.Visible
		shadow.TextTransparency = 0.5 + 0.5 * label.TextTransparency
		local constraint = label:FindFirstChildOfClass("UITextSizeConstraint")
		local own = shadow:FindFirstChildOfClass("UITextSizeConstraint")
		if constraint and own then
			own.MaxTextSize = constraint.MaxTextSize
			own.MinTextSize = constraint.MinTextSize
		end
	end
	for _, prop in { "Text", "RichText", "Size", "Position", "ZIndex", "Visible", "TextTransparency" } do
		label:GetPropertyChangedSignal(prop):Connect(sync)
	end
	label.Destroying:Connect(function()
		shadow:Destroy()
	end)
	sync()
end

-- props : text, size, color, bold, title (FredokaOne), number (FredokaOne), dark (texte bleu sans contour, pour cartes claires),
-- style ("title" | "heading" | "section" | "button" | "price" | "body" | "bodyDark" | "caption" | "numberBig" : police, dégradé, contour
-- et ombre du style ; `size` surcharge la taille de base), outline (false pour désactiver), alignX/alignY, height, sizeUDim, position,
-- anchor, order, name, visible, rich (RichText : le texte DOIT être échappé par TextModel.escapeRich dès qu'il vient d'un joueur : pseudos, noms).
function W.label(ctx, parent: Instance, props: { [string]: any })
	local style = Theme.textStyle(props.style)
	local baseSize: number = props.size or (if style then style.size else 18)
	local maxSize = ctx.font(baseSize)
	local dark = props.dark == true or (style ~= nil and style.dark == true)
	local gradient = if style and style.gradient and props.color == nil then style.gradient else nil
	local color: Color3 = props.color or (if gradient then Color3.new(1, 1, 1) elseif dark then p.textDark else p.text)
	local face = if style then Theme.fontFor(style.font) elseif props.title then Theme.fontTitle elseif props.number then Theme.fontNumber elseif props.bold then Theme.fontBold else Theme.fontRegular
	local label = W.create("TextLabel", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = props.text or "",
		TextColor3 = color,
		FontFace = face,
		TextScaled = true,
		TextWrapped = true,
		RichText = props.rich == true,
		LineHeight = if style and style.lineHeight then style.lineHeight else 1,
		TextTransparency = if style and style.alpha then style.alpha else 0,
		TextXAlignment = props.alignX or Enum.TextXAlignment.Left,
		TextYAlignment = props.alignY or Enum.TextYAlignment.Center,
		Size = props.sizeUDim or UDim2.new(1, 0, 0, ctx.px(props.height or 28)),
		Position = props.position or UDim2.new(),
		AnchorPoint = props.anchor or Vector2.zero,
		LayoutOrder = props.order or 0,
		Name = props.name or "Label",
		Visible = props.visible ~= false,
	}, parent)
	W.create("UITextSizeConstraint", { MinTextSize = ctx.minFont, MaxTextSize = math.max(maxSize, ctx.minFont) }, label)
	if gradient then
		W.create("UIGradient", { Color = Theme.gradient(gradient), Rotation = 90 }, label)
	end
	if props.outline ~= false and (gradient ~= nil or (not dark and Theme.luminance(color) > 0.55)) then
		local styleSize = if style then style.size else nil
		local thickness = TextModel.stroke(maxSize, if style then style.stroke else nil, styleSize and ctx.font(styleSize), UI.Typography.StrokeRatio)
		local stroke = W.outline(label, thickness)
		if gradient then
			-- le contour reste marine même quand le remplissage est en dégradé
			W.create("UIGradient", { Color = ColorSequence.new(p.textOutline) }, stroke)
		end
		if style and style.shadow then
			attachShadow(label, TextModel.shadow(maxSize, style.shadow, ctx.font(style.size)))
		end
	end
	return label
end

-- Majuscules localisées d'un texte (ß -> SS, accents conservés) pour les sous-titres de section.
function W.upper(text: string): string
	return TextModel.upper(text)
end

-- Chiffre + unité plus petite (RichText). Le label doit avoir rich = true.
function W.numberWithUnit(ctx, amount: number, unit: string, baseSize: number): string
	return TextModel.withUnit(TextModel.number(amount, ctx.lang()), unit, ctx.font(baseSize), UI.Typography.UnitRatio)
end

-- Animations d'entrée en cours : valeurs d'arrivée mémorisées pour qu'un rejeu en plein fondu ne fige pas un titre à demi transparent.
local titleEnters: { [Instance]: { tweens: { Tween }, position: UDim2, transparency: number, strokeTransparency: number } } = setmetatable({}, { __mode = "k" }) :: any

-- Entrée d'un titre : fondu (texte et contour) + montée de quelques px (sans animation si « réduire les effets » ;
-- sans montée dans une mise en page automatique, qui impose la position).
function W.enterTitle(ctx, label: TextLabel)
	if ctx.reduceMotion() then
		return
	end
	local stroke = label:FindFirstChildOfClass("UIStroke")
	local state = titleEnters[label]
	if state then
		for _, tween in state.tweens do
			tween:Cancel()
		end
	else
		state = { tweens = {}, position = label.Position, transparency = label.TextTransparency, strokeTransparency = if stroke then stroke.Transparency else 0 }
		titleEnters[label] = state
	end
	local enter = UI.Typography.TitleEnter
	local info = TweenInfo.new(enter.seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local rise = label.Parent ~= nil and not hasLayout(label.Parent)
	label.TextTransparency = 1
	if rise then
		label.Position = state.position + UDim2.fromOffset(0, ctx.px(enter.rise))
	end
	local goal: { [string]: any } = { TextTransparency = state.transparency }
	if rise then
		goal.Position = state.position
	end
	local main = TweenService:Create(label, info, goal)
	local tweens = { main }
	if stroke then
		stroke.Transparency = 1
		table.insert(tweens, TweenService:Create(stroke, info, { Transparency = state.strokeTransparency }))
	end
	state.tweens = tweens
	main.Completed:Connect(function(status: Enum.PlaybackState)
		-- Une annulation (rejeu) déclenche aussi Completed : seule la fin réelle libère l'état.
		if status == Enum.PlaybackState.Completed and titleEnters[label] == state then
			titleEnters[label] = nil
		end
	end)
	for _, tween in tweens do
		tween:Play()
	end
end

-- Change le texte d'un titre et rejoue son entrée.
function W.setTitle(ctx, label: TextLabel, text: string)
	if label.Text == text then
		return
	end
	label.Text = text
	W.enterTitle(ctx, label)
end

-- Compteur animé : défile de `from` à `to` (format(n) -> texte) avec un léger rebond d'échelle à l'arrivée. Retourne cancel().
-- Sans animation si « réduire les effets ».
function W.countTo(ctx, label: TextLabel, from: number, to: number, format: (number) -> string): () -> ()
	if ctx.reduceMotion() or from == to then
		label.Text = format(to)
		local leftover = label:FindFirstChild("Bounce")
		if leftover and leftover:IsA("UIScale") then
			leftover.Scale = 1 -- un compteur annulé en plein rebond ne laisse pas le chiffre agrandi
		end
		return function() end
	end
	local bounce = label:FindFirstChild("Bounce")
	local scale = if bounce and bounce:IsA("UIScale") then bounce else W.create("UIScale", { Name = "Bounce", Scale = 1 }, label)
	local cancelled = false
	local seconds = UI.Anim.Counter
	local startedAt = os.clock()
	task.spawn(function()
		while not cancelled and label.Parent do
			local t = (os.clock() - startedAt) / seconds
			label.Text = format(SkinModel.countValue(from, to, t))
			scale.Scale = TextModel.bounce((t - 0.7) / 0.3, UI.Typography.CounterBounce)
			if t >= 1 then
				break
			end
			RunService.RenderStepped:Wait()
		end
		if not cancelled then
			label.Text = format(to)
		end
		scale.Scale = 1
	end)
	return function()
		cancelled = true
	end
end

----------------------------------------------------------------------------------------------------
-- Habillage image (9-slice)
local WHITE = Color3.new(1, 1, 1)

local function applyFallback(img: ImageLabel, name: string)
	img.Image = ""
	img.Position = UDim2.new()
	img.Size = UDim2.fromScale(1, 1)
	img.BackgroundColor3 = Theme.fallbackColor(name)
	img.BackgroundTransparency = 0
	if not img:FindFirstChild("FallbackCorner") then
		local corner = W.corner(img, 10)
		corner.Name = "FallbackCorner"
		local stroke = W.stroke(img, p.navy, 2)
		stroke.Name = "FallbackStroke"
	end
	img:SetAttribute("Fallback", true)
end

-- Applique une image du kit à un ImageLabel/ImageButton. `scale` = échelle de découpe ; si `fill` est vrai, l'image couvre tout le parent
-- en dépassant vers le haut de la neige (padTop). Met à jour Image, découpe et position.
local function setSkinImage(img: ImageLabel, name: string, scale: number)
	if img:GetAttribute("Fallback") == true then
		-- Repli : le cadre uni suit la variante / l'état demandé (doré, rouge, survol…) faute d'image.
		img.BackgroundColor3 = Theme.fallbackColor(name)
		return
	end
	local def = Theme.def(name)
	if not def then
		return
	end
	img.Image = Theme.image(name)
	local rect = SkinModel.sliceRect(def)
	if rect then
		img.ScaleType = Enum.ScaleType.Slice
		img.SliceCenter = Rect.new(rect[1], rect[2], rect[3], rect[4])
		img.SliceScale = scale
	else
		img.ScaleType = Enum.ScaleType.Stretch
	end
	local over = SkinModel.topOverflow(def, scale)
	img.Position = UDim2.new(0, 0, 0, over)
	img.Size = UDim2.new(1, 0, 1, -over)
end

-- Crée l'habillage `name` dans `parent` (cadre logique = corps, la neige déborde au-dessus). Retourne l'ImageLabel.
-- scale = échelle de découpe exprimée pour des images 1x (convertie selon la densité du kit) ; opts.absolute = échelle réelle. opts : tint, z, name.
function W.skin(parent: Instance, name: string, scale: number, opts: { [string]: any }?): ImageLabel
	local o = opts or {}
	local img = W.create("ImageLabel", {
		Name = o.name or "Skin",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ImageColor3 = o.tint or WHITE,
		ZIndex = o.z or 1,
		Active = false,
	}, parent)
	setSkinImage(img, name, if o.absolute then scale else SkinModel.actualScale(name, Theme.def(name), scale))
	if Theme.def(name) == nil then
		applyFallback(img, name)
	else
		Theme.track(img, name, function()
			applyFallback(img, name)
		end)
	end
	return img
end

----------------------------------------------------------------------------------------------------
-- Panneaux
-- Marges intérieures (px écran) d'un habillage pour une échelle 1x donnée (densité du kit prise en compte).
function W.insets(name: string, v1Scale: number, factor: number)
	local def = Theme.def(name)
	return SkinModel.insets(def or {}, SkinModel.actualScale(name, def, v1Scale), factor)
end

-- props : variant ("ice" | "frost" | "dark" | "toast"), sizeUDim, position, anchor, order, name, scale (découpe, défaut 0,5 x échelle écran),
-- inset (fraction des marges de découpe utilisée comme marge intérieure, défaut 0,7), visible.
-- Retourne (racine, corps) : le contenu se place dans le corps (marges intérieures appliquées).
function W.panel(ctx, parent: Instance, props: { [string]: any })
	local variant = props.variant or "ice"
	local imageName = "panel_" .. variant
	if variant == "toast" then
		imageName = "toast"
	end
	local scale = props.scale or (0.5 * ctx.profile.scale)
	local root = W.frame(parent, {
		Name = props.name or "Panel",
		Size = props.sizeUDim or UDim2.fromScale(1, 1),
		Position = props.position or UDim2.new(),
		AnchorPoint = props.anchor or Vector2.zero,
		LayoutOrder = props.order or 0,
		Visible = props.visible ~= false,
	})
	W.skin(root, imageName, scale, { z = 1 })
	local ins = W.insets(imageName, scale, props.inset or 0.7)
	local body = W.frame(root, { Name = "Body", Size = UDim2.fromScale(1, 1), ZIndex = 2 })
	W.create("UIPadding", {
		PaddingLeft = UDim.new(0, math.floor(ins.left)),
		PaddingRight = UDim.new(0, math.floor(ins.right)),
		PaddingTop = UDim.new(0, math.floor(ins.top)),
		PaddingBottom = UDim.new(0, math.floor(ins.bottom)),
	}, body)
	return root, body
end

-- Carte compacte (liste, objet, mission) : panneau clair ou sombre, découpe réduite.
function W.card(ctx, parent: Instance, props: { [string]: any })
	local q = table.clone(props)
	q.variant = q.variant or "frost"
	q.scale = q.scale or (0.3 * ctx.profile.scale)
	q.inset = q.inset or 0.8
	q.name = q.name or "Card"
	return W.panel(ctx, parent, q)
end

-- Débordement (px écran, positif) de la neige du bandeau de titre au-dessus de son cadre : à ajouter à la marge haute.
function W.titleBarOverflow(height: number): number
	local def = Theme.def("title_bar")
	if not def then
		return 0
	end
	return (def.padTop or 0) * SkinModel.scaleForBody(def, height)
end

-- Bandeau de titre avec neige et stalactites : (racine, étiquette). `height` = hauteur du corps (la neige déborde au-dessus).
function W.titleBar(ctx, parent: Instance, text: string, props: { [string]: any }?)
	local o = props or {}
	local height = o.height or ctx.px(88)
	local barDef = Theme.def("title_bar")
	local s = if barDef then SkinModel.scaleForBody(barDef, height) else 1
	local root = W.frame(parent, {
		Name = o.name or "TitleBar",
		Size = o.sizeUDim or UDim2.new(1, 0, 0, height),
		Position = o.position or UDim2.new(),
		AnchorPoint = o.anchor or Vector2.zero,
		LayoutOrder = o.order or 0,
	})
	W.skin(root, "title_bar", s, { z = 1, absolute = true })
	local label = W.label(ctx, root, {
		text = text,
		style = "title",
		size = o.fontSize,
		alignX = Enum.TextXAlignment.Center,
		sizeUDim = UDim2.new(0.84, 0, 0.56, 0),
		position = UDim2.new(0.08, 0, 0.22, 0),
		name = "Title",
	})
	label.ZIndex = 2
	return root, label
end

----------------------------------------------------------------------------------------------------
-- Icônes
-- props : size (px écran), color (teinte), position, anchor, order, name, z.
function W.icon(parent: Instance, name: string, props: { [string]: any }?): ImageLabel
	local o = props or {}
	local img = W.create("ImageLabel", {
		Name = o.name or "Icon",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Image = Theme.image(name),
		ImageColor3 = if Theme.untinted[name] then WHITE else (o.color or WHITE),
		ScaleType = Enum.ScaleType.Fit,
		Size = o.sizeUDim or UDim2.fromOffset(o.size or 24, o.size or 24),
		Position = o.position or UDim2.new(),
		AnchorPoint = o.anchor or Vector2.zero,
		LayoutOrder = o.order or 0,
		ZIndex = o.z or 2,
		Active = false,
	}, parent)
	-- Image absente ou non approuvée : pastille dorée à la place (jamais de trou invisible).
	Theme.track(img, name, function()
		img.Image = ""
		img.BackgroundTransparency = 0
		img.BackgroundColor3 = p.gold
		if not img:FindFirstChild("FallbackCorner") then
			local corner = W.create("UICorner", { CornerRadius = UDim.new(0.5, 0) }, img)
			corner.Name = "FallbackCorner"
		end
	end)
	return img
end

-- Logo « SKI & SNOW BATTLE » (lettres de glace 3D). props : available (largeur libre, px), maxWidth (px), order, position, anchor, name.
-- Jamais sous Typography.LogoMinWidth : sinon, ou si l'image échoue (en modération, absente), repli texte stylé (nom propre, jamais traduit).
-- Retourne le cadre (Size = largeur x hauteur calculées).
function W.logo(ctx, parent: Instance, props: { [string]: any })
	local typo = UI.Typography
	local available = props.available or props.maxWidth or typo.LogoMinWidth
	local width = TextModel.logoWidth(available, typo.LogoMinWidth, props.maxWidth or available)
	local textMode = width == nil
	local w = width or math.max(available, 1)
	local h = math.floor(w / typo.LogoAspect)
	local root = W.frame(parent, {
		Name = props.name or "Logo",
		Size = UDim2.fromOffset(w, h),
		Position = props.position or UDim2.new(),
		AnchorPoint = props.anchor or Vector2.zero,
		LayoutOrder = props.order or 0,
	})
	local text = W.label(ctx, root, {
		text = typo.BrandName,
		style = "title",
		alignX = Enum.TextXAlignment.Center,
		sizeUDim = UDim2.fromScale(1, 1),
		name = "LogoText",
		visible = textMode,
	})
	text.ZIndex = 2
	if not textMode then
		local img = W.create("ImageLabel", {
			Name = "LogoImage",
			BackgroundTransparency = 1,
			Image = Theme.image("logo"),
			ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 1,
			Active = false,
		}, root)
		Theme.track(img, "logo", function()
			img.Visible = false
			text.Visible = true
		end)
	end
	return root
end

----------------------------------------------------------------------------------------------------
-- Boutons
local function newSelectionNone(btn: GuiObject)
	local none = W.create("Frame", { Name = "SelectionNone", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }, btn)
	btn.SelectionImageObject = none
end

-- Bouton à 3 états (défaut, survol / focus manette, appui avec enfoncement du contenu).
-- props : text, onClick, sizeUDim, kind ("flat" | "primary" | "toggleOn" | "gold" | "danger" | "ice"), disabled, order, name, icon (nom d'icône),
-- size (police de base), position, anchor, visible.
-- Une cible tactile ne descend jamais sous le plancher (ctx.size). Navigable à la manette (Selectable) avec anneau de focus doré.
function W.button(ctx, parent: Instance, props: { [string]: any })
	local disabled = props.disabled == true
	local btn = W.create("TextButton", {
		Name = props.name or "Button",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = "",
		Size = props.sizeUDim or UDim2.new(1, 0, 0, ctx.size(48)),
		Position = props.position or UDim2.new(),
		AnchorPoint = props.anchor or Vector2.zero,
		LayoutOrder = props.order or 0,
		Selectable = not disabled,
		Active = not disabled,
		Visible = props.visible ~= false,
	}, parent)
	newSelectionNone(btn)
	local variant = SkinModel.variantOf(props.kind)
	btn:SetAttribute("Variant", variant)
	btn:SetAttribute("Kind", props.kind or "flat")

	local skin = W.skin(btn, SkinModel.buttonImage(variant), 0.5, { z = 1 })
	local content = W.frame(btn, { Name = "Content", Size = UDim2.fromScale(1, 1), ZIndex = 2 })
	local padX = math.max(6, ctx.px(10))
	local hasIcon = props.icon ~= nil
	local iconPx = math.floor(ctx.size(48) * 0.5)
	if hasIcon then
		W.icon(content, props.icon, {
			size = iconPx,
			position = UDim2.new(0, padX, 0.5, 0),
			anchor = Vector2.new(0, 0.5),
			name = "Icon",
			z = 3,
			color = if disabled then Color3.fromRGB(190, 200, 214) else WHITE,
		})
	end
	local left = if hasIcon then padX * 2 + iconPx else padX
	local label = W.label(ctx, content, {
		text = props.text or "",
		size = props.size or 20,
		bold = true,
		alignX = Enum.TextXAlignment.Center,
		sizeUDim = UDim2.new(1, -(left + padX), 0.82, 0),
		position = UDim2.new(0, left, 0.09, 0),
		color = if disabled then Color3.fromRGB(205, 214, 226) else p.text,
		name = "Label",
	})
	label.ZIndex = 3
	local ring = W.create("UIStroke", {
		Color = p.gold,
		Thickness = 3,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Enabled = false,
	}, btn)
	W.corner(btn, 14)

	-- Échelle de découpe : le corps de l'image épouse exactement la hauteur réelle du bouton.
	local state = "rest"
	local function show(st: string)
		state = st
		local name = SkinModel.buttonImage(btn:GetAttribute("Variant") or variant, if st == "rest" then nil else st)
		local def = Theme.def(name) or Theme.def(SkinModel.buttonImage(variant))
		local h = btn.AbsoluteSize.Y
		local s = if h > 0 then SkinModel.scaleForBody(def, h) else 0.5
		setSkinImage(skin, name, s)
		local off = if st == "press" then math.floor(SkinModel.pressOffset(def, s) + 0.5) else 0
		content.Position = UDim2.new(0, 0, 0, off)
		skin.ImageColor3 = if disabled or btn:GetAttribute("Dim") == true then Color3.fromRGB(150, 160, 178) else WHITE
	end
	btn:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		show(state)
	end)
	btn:GetAttributeChangedSignal("Dim"):Connect(function()
		show(state)
	end)
	show("rest")

	if not disabled then
		local hovering = false
		local focused = false
		local function rest()
			show(if hovering or focused then "hover" else "rest")
		end
		-- Pas de survol au tactile : MouseEnter se déclenche au toucher sans MouseLeave et laisserait le bouton éclairci.
		if ctx.profile.platform ~= "touch" then
			btn.MouseEnter:Connect(function()
				hovering = true
				ctx.sound("ui_hover")
				if state ~= "press" then
					show("hover")
				end
			end)
			btn.MouseLeave:Connect(function()
				hovering = false
				if state ~= "press" then
					rest()
				end
			end)
		end
		btn.SelectionGained:Connect(function()
			focused = true
			ring.Enabled = true
			show("hover")
		end)
		btn.SelectionLost:Connect(function()
			focused = false
			ring.Enabled = false
			rest()
		end)
		btn.MouseButton1Down:Connect(function()
			show("press")
		end)
		btn.MouseButton1Up:Connect(rest)
		btn.InputEnded:Connect(function(input)
			if state == "press" and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
				rest()
			end
		end)
		if props.onClick then
			btn.Activated:Connect(function(...)
				ctx.sound("ui_click")
				props.onClick(...)
			end)
		end
		btn:SetAttribute("Refresh", true)
	end
	return btn
end

-- Étiquette d'un bouton (pour modifier texte ou couleur).
function W.buttonLabel(btn: Instance): TextLabel?
	local content = btn:FindFirstChild("Content")
	local label = content and content:FindFirstChild("Label")
	return if label and label:IsA("TextLabel") then label else nil
end

function W.setText(btn: Instance, text: string)
	local label = W.buttonLabel(btn)
	if label then
		label.Text = text
	end
end

-- Change la variante visuelle d'un bouton : "ice" | "gold" | "red" (état de repos). Sans effet si l'image est en repli.
function W.setVariant(btn: Instance, variant: string)
	if btn:GetAttribute("Variant") == variant then
		return
	end
	btn:SetAttribute("Variant", variant)
	local skin = btn:FindFirstChild("Skin")
	local def = Theme.def(SkinModel.buttonImage(variant))
	if skin and skin:IsA("ImageLabel") and def then
		local h = (btn :: GuiObject).AbsoluteSize.Y
		local s = if h > 0 then SkinModel.scaleForBody(def, h) else 0.5
		setSkinImage(skin, SkinModel.buttonImage(variant), s)
	end
end

-- Atténue un bouton sans le désactiver (entrée « bientôt » d'une liste) : image grisée, aucune autre différence.
function W.setDim(btn: Instance, dim: boolean)
	btn:SetAttribute("Dim", dim)
end

-- Active ou désactive un bouton déjà créé (envoi en cours, solde insuffisant) : plus de clic ni de focus manette, image grisée.
function W.setDisabled(btn: Instance, disabled: boolean)
	if btn:IsA("GuiButton") then
		btn.Active = not disabled
		btn.Selectable = not disabled
	end
	btn:SetAttribute("Dim", disabled)
end

-- Compatibilité : « recolore » un bouton. La couleur d'accent donne la variante dorée, la couleur de danger la rouge, le reste la glace.
function W.paint(btn: Instance, background: Color3, _textColor: Color3?)
	local variant = "ice"
	if background == c.Accent then
		variant = "gold"
	elseif background == c.Danger then
		variant = "red"
	end
	W.setVariant(btn, variant)
end

-- Bouton rond à icône (fermer, aide, réglages…). props : icon, onClick, size (px écran, plancher tactile), name, tint, order, position, anchor.
function W.iconButton(ctx, parent: Instance, props: { [string]: any })
	local side = math.floor(math.max(props.size or ctx.size(48), ctx.profile.minSize))
	local btn = W.create("TextButton", {
		Name = props.name or "IconButton",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = "",
		Size = UDim2.fromOffset(side, side),
		Position = props.position or UDim2.new(),
		AnchorPoint = props.anchor or Vector2.zero,
		LayoutOrder = props.order or 0,
		Visible = props.visible ~= false,
	}, parent)
	newSelectionNone(btn)
	local roundDef = Theme.def("round")
	local roundScale = side / (if roundDef and roundDef.size then roundDef.size[1] else 96)
	local skin = W.skin(btn, "round", roundScale, { z = 1, absolute = true })
	local icon = W.icon(btn, props.icon or "icon_close", {
		sizeUDim = UDim2.fromScale(0.52, 0.52),
		position = UDim2.fromScale(0.5, 0.5),
		anchor = Vector2.new(0.5, 0.5),
		color = props.tint,
		z = 3,
	})
	W.corner(btn, side)
	local ring = W.create("UIStroke", { Color = p.gold, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Enabled = false }, btn)
	local state = "rest"
	local function show(st: string)
		state = st
		local name = if st == "hover" then "round_hover" elseif st == "press" then "round_press" else "round"
		setSkinImage(skin, name, roundScale)
		icon.Position = UDim2.new(0.5, 0, 0.5, if st == "press" then math.floor(side * 0.06) else 0)
	end
	local hovering, focused = false, false
	local function rest()
		show(if hovering or focused then "hover" else "rest")
	end
	if ctx.profile.platform ~= "touch" then
		btn.MouseEnter:Connect(function()
			hovering = true
			ctx.sound("ui_hover")
			if state ~= "press" then
				show("hover")
			end
		end)
		btn.MouseLeave:Connect(function()
			hovering = false
			if state ~= "press" then
				rest()
			end
		end)
	end
	btn.SelectionGained:Connect(function()
		focused = true
		ring.Enabled = true
		show("hover")
	end)
	btn.SelectionLost:Connect(function()
		focused = false
		ring.Enabled = false
		rest()
	end)
	btn.MouseButton1Down:Connect(function()
		show("press")
	end)
	btn.MouseButton1Up:Connect(rest)
	btn.InputEnded:Connect(function(input)
		if state == "press" and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			rest()
		end
	end)
	if props.onClick then
		btn.Activated:Connect(function(...)
			ctx.sound("ui_click")
			props.onClick(...)
		end)
	end
	return btn
end

----------------------------------------------------------------------------------------------------
-- Onglets : props : items = { { id, text } }, current, onSelect(id), height (px), gap, name, sizeUDim, position, order.
-- Retourne (racine, contrôleur { set(id), current() }).
function W.tabs(ctx, parent: Instance, props: { [string]: any })
	local items = props.items
	local height = props.height or ctx.size(46)
	local root = W.frame(parent, {
		Name = props.name or "Tabs",
		Size = props.sizeUDim or UDim2.new(1, 0, 0, height),
		Position = props.position or UDim2.new(),
		LayoutOrder = props.order or 0,
	})
	local gap = props.gap or ctx.px(6)
	local layout = W.list(root, false, gap)
	layout.HorizontalFlex = Enum.UIFlexAlignment.Fill
	local current = props.current or (items[1] and items[1].id)
	local buttons: { [string]: { btn: TextButton, skin: ImageLabel, label: TextLabel } } = {}
	local function paint()
		for id, entry in buttons do
			local on = id == current
			local name = if on then "tab_on" else "tab_off"
			local def = Theme.def(name)
			local h = entry.btn.AbsoluteSize.Y
			local s = if h > 0 and def then SkinModel.scaleForBody(def, h) else 0.5
			setSkinImage(entry.skin, name, s)
			entry.label.TextColor3 = if on then p.textDark else p.text
			local stroke = entry.label:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Enabled = not on
			end
		end
	end
	local ctl = {}
	for i, item in items do
		local btn = W.create("TextButton", {
			Name = "Tab_" .. item.id,
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Text = "",
			Size = UDim2.new(1 / #items, -gap, 0, height),
			LayoutOrder = i,
		}, root)
		newSelectionNone(btn)
		local ring = W.create("UIStroke", { Color = p.gold, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Enabled = false }, btn)
		W.corner(btn, 12)
		btn.SelectionGained:Connect(function()
			ring.Enabled = true
		end)
		btn.SelectionLost:Connect(function()
			ring.Enabled = false
		end)
		local skin = W.skin(btn, "tab_off", 0.5, { z = 1 })
		local label = W.label(ctx, btn, {
			text = item.text,
			size = 18,
			bold = true,
			alignX = Enum.TextXAlignment.Center,
			sizeUDim = UDim2.new(0.9, 0, 0.7, 0),
			position = UDim2.new(0.05, 0, 0.18, 0),
			name = "Label",
		})
		label.ZIndex = 3
		buttons[item.id] = { btn = btn, skin = skin, label = label }
		btn:GetPropertyChangedSignal("AbsoluteSize"):Connect(paint)
		btn.Activated:Connect(function()
			ctx.sound("ui_click")
			if current ~= item.id then
				current = item.id
				paint()
			end
			if props.onSelect then
				props.onSelect(item.id)
			end
		end)
		if ctx.profile.platform ~= "touch" then
			btn.MouseEnter:Connect(function()
				if current ~= item.id then
					ctx.sound("ui_hover")
				end
			end)
		end
	end
	paint()
	function ctl.set(id: string)
		if buttons[id] and current ~= id then
			current = id
			paint()
		end
	end
	function ctl.current(): string?
		return current
	end
	return root, ctl
end

----------------------------------------------------------------------------------------------------
-- Champ de saisie : props : placeholder, text, onChanged(text) (à la validation), maxLength, sizeUDim, position, order, name.
-- Retourne la TextBox.
function W.input(ctx, parent: Instance, props: { [string]: any })
	local height = ctx.size(44)
	local holder = W.frame(parent, {
		Name = props.name or "Input",
		Size = props.sizeUDim or UDim2.new(1, 0, 0, height),
		Position = props.position or UDim2.new(),
		LayoutOrder = props.order or 0,
	})
	local inputDef = Theme.def("input")
	W.skin(holder, "input", height / (if inputDef and inputDef.size then inputDef.size[2] else 72), { z = 1, absolute = true })
	local box = W.create("TextBox", {
		Name = "Box",
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		Text = props.text or "",
		PlaceholderText = props.placeholder or "",
		PlaceholderColor3 = Color3.fromRGB(110, 140, 185),
		TextColor3 = p.textDark,
		FontFace = Theme.fontBold,
		TextSize = ctx.font(20),
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -ctx.px(28), 1, 0),
		Position = UDim2.new(0, ctx.px(14), 0, 0),
		ZIndex = 3,
	}, holder)
	if props.maxLength then
		box:GetPropertyChangedSignal("Text"):Connect(function()
			-- Coupe en caractères (UTF-8), pas en octets : pas de caractère accentué tronqué en deux.
			local len = utf8.len(box.Text)
			if len == nil or len > props.maxLength then
				local cut = utf8.offset(box.Text, props.maxLength + 1)
				box.Text = if cut then string.sub(box.Text, 1, cut - 1) else string.sub(box.Text, 1, props.maxLength)
			end
		end)
	end
	if props.onChanged then
		box.FocusLost:Connect(function()
			props.onChanged(box.Text)
		end)
	end
	return box
end

----------------------------------------------------------------------------------------------------
-- Interrupteur : props : value, onChanged(bool), height (px), name, order, position, anchor.
-- Retourne (racine, contrôleur { set(bool), get() }).
function W.toggle(ctx, parent: Instance, props: { [string]: any })
	local height = props.height or ctx.size(36)
	local btn = W.create("ImageButton", {
		Name = props.name or "Toggle",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(height * 2, height),
		Position = props.position or UDim2.new(),
		AnchorPoint = props.anchor or Vector2.zero,
		LayoutOrder = props.order or 0,
		ScaleType = Enum.ScaleType.Fit,
	}, parent)
	newSelectionNone(btn)
	local value = props.value == true
	local function paint()
		local name = if value then "toggle_on" else "toggle_off"
		btn.Image = Theme.image(name)
		-- Repli (image en échec, même détecté après coup) : fond uni qui suit la valeur.
		if Theme.isFailed("toggle_on") or Theme.isFailed("toggle_off") then
			btn.BackgroundTransparency = 0
			btn.BackgroundColor3 = Theme.fallbackColor(name)
		end
	end
	paint()
	Theme.track(btn, "toggle_on", paint)
	local ring = W.create("UIStroke", { Color = p.gold, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Enabled = false }, btn)
	W.corner(btn, height)
	btn.SelectionGained:Connect(function()
		ring.Enabled = true
	end)
	btn.SelectionLost:Connect(function()
		ring.Enabled = false
	end)
	local ctl = {}
	function ctl.set(v: boolean)
		value = v
		paint()
	end
	function ctl.get(): boolean
		return value
	end
	btn.Activated:Connect(function()
		ctx.sound("ui_click")
		value = not value
		paint()
		if props.onChanged then
			props.onChanged(value)
		end
	end)
	return btn, ctl
end

----------------------------------------------------------------------------------------------------
-- Jauge : props : value (0..1), variant ("blue" | "gold" | "red"), sizeUDim, position, anchor, order, name.
-- Retourne (racine, contrôleur { set(fraction, animate?), get() }). Le remplissage s'anime (sans animation si « réduire les effets »).
function W.bar(ctx, parent: Instance, props: { [string]: any })
	local height = ctx.px(22)
	local root = W.frame(parent, {
		Name = props.name or "Bar",
		Size = props.sizeUDim or UDim2.new(1, 0, 0, height),
		Position = props.position or UDim2.new(),
		AnchorPoint = props.anchor or Vector2.zero,
		LayoutOrder = props.order or 0,
	})
	local s = 0.5 * ctx.profile.scale
	W.skin(root, "bar_track", s, { z = 1 })
	local fillName = SkinModel.barFillImage(props.variant)
	local fill = W.skin(root, fillName, s, { z = 2, name = "Fill" })
	local minW = (SkinModel.minSize(Theme.def(fillName) or {}, SkinModel.actualScale(fillName, Theme.def(fillName), s)))
	W.create("UISizeConstraint", { MinSize = Vector2.new(minW, 0) }, fill)
	local ctl = {}
	local activeTween: Tween? = nil
	local current = SkinModel.fraction(props.value or 0, 1)
	local function apply(f: number)
		fill.Visible = f > 0.002
		fill.Size = UDim2.new(f, 0, 1, 0)
	end
	-- La neige (padTop) n'existe pas pour les barres : taille exacte du cadre.
	fill.Position = UDim2.new()
	apply(current)
	function ctl.set(value: number, animate: boolean?)
		local f = SkinModel.fraction(value, 1)
		current = f
		if activeTween then
			activeTween:Cancel()
			activeTween = nil
		end
		if animate and not ctx.reduceMotion() then
			fill.Visible = true
			local tween = TweenService:Create(fill, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.new(f, 0, 1, 0) })
			activeTween = tween
			tween.Completed:Connect(function(state)
				if state == Enum.PlaybackState.Completed and activeTween == tween then
					activeTween = nil
					apply(f) -- masque le remplissage à 0 (sa largeur minimale resterait visible)
				end
			end)
			tween:Play()
		else
			apply(f)
		end
	end
	function ctl.get(): number
		return current
	end
	return root, ctl
end

----------------------------------------------------------------------------------------------------
-- Cœurs (vie en bataille) : props : max (demi-cœurs), value (demi-cœurs), size (px), name, order, position, anchor.
-- Retourne (racine, contrôleur { set(valueHalves, maxHalves?) }).
function W.hearts(ctx, parent: Instance, props: { [string]: any })
	local side = props.size or ctx.px(34)
	local root = W.frame(parent, {
		Name = props.name or "Hearts",
		Size = UDim2.new(0, 0, 0, side),
		AutomaticSize = Enum.AutomaticSize.X,
		Position = props.position or UDim2.new(),
		AnchorPoint = props.anchor or Vector2.zero,
		LayoutOrder = props.order or 0,
	})
	W.list(root, false, math.max(2, math.floor(side * 0.08)))
	local maxHalves = props.max or 6
	local icons: { ImageLabel } = {}
	local ctl = {}
	local function rebuild()
		for _, icon in icons do
			icon:Destroy()
		end
		icons = {}
		for i = 1, math.max(0, math.ceil(maxHalves / 2)) do
			local icon = W.icon(root, "heart_full", { size = side, order = i, name = "Heart" })
			table.insert(icons, icon)
		end
	end
	function ctl.set(valueHalves: number, newMax: number?)
		if newMax and newMax ~= maxHalves then
			maxHalves = newMax
			rebuild()
		end
		local names = SkinModel.hearts(maxHalves, valueHalves)
		for i, icon in icons do
			icon.Image = Theme.image(names[i])
		end
	end
	rebuild()
	ctl.set(props.value or maxHalves)
	return root, ctl
end

----------------------------------------------------------------------------------------------------
-- États d'écran : chargement (flocon qui tourne), vide, erreur (avec « Réessayer » optionnel).
-- props : kind ("loading" | "empty" | "error"), text, retryText + onRetry (erreur seulement), sizeUDim, position, anchor, order, name.
-- Retourne (racine, contrôleur { setText(texte) }). Le flocon ne tourne pas si « réduire les effets ».
function W.stateView(ctx, parent: Instance, props: { [string]: any })
	local kind = props.kind or "empty"
	local root = W.frame(parent, {
		Name = props.name or "State_" .. kind,
		Size = props.sizeUDim or UDim2.fromScale(1, 1),
		Position = props.position or UDim2.new(),
		AnchorPoint = props.anchor or Vector2.zero,
		LayoutOrder = props.order or 0,
	})
	local column = W.frame(root, {
		Name = "Column",
		Size = UDim2.new(0.8, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
	})
	local layout = W.list(column, true, ctx.px(10), Enum.HorizontalAlignment.Center)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	local iconName = if kind == "error" then "icon_lock" else "icon_snowflake"
	local icon = W.icon(column, iconName, {
		size = ctx.px(56),
		order = 1,
		name = "Icon",
		color = if kind == "error" then Color3.fromRGB(255, 170, 170) elseif kind == "empty" then Color3.fromRGB(200, 215, 235) else nil,
	})
	if kind == "loading" and not ctx.reduceMotion() then
		icon.Rotation = 0
		local tween = TweenService:Create(icon, TweenInfo.new(2.4, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Rotation = 360 })
		tween:Play()
		icon.Destroying:Connect(function()
			tween:Cancel()
		end)
	end
	local label = W.label(ctx, column, {
		text = props.text or "",
		style = "body",
		alignX = Enum.TextXAlignment.Center,
		sizeUDim = UDim2.new(1, 0, 0, ctx.px(48)),
		order = 2,
		name = "Text",
	})
	if kind == "error" and props.onRetry then
		W.button(ctx, column, {
			text = props.retryText or "",
			kind = "gold",
			sizeUDim = UDim2.new(0, ctx.size(200), 0, ctx.size(48)),
			order = 3,
			name = "Retry",
			onClick = props.onRetry,
		})
	end
	local ctl = {}
	function ctl.setText(text: string)
		label.Text = text
	end
	return root, ctl
end

----------------------------------------------------------------------------------------------------
-- Bannière d'en-tête d'un écran (rendu Blender, ratio 5:1) : image absente de UIAssets ou en échec = aucune bannière (retourne nil).
-- props : height (px, défaut 110 mises à l'échelle), order, name. Coins arrondis ; le centre 60 % reste la zone sûre.
function W.banner(ctx, parent: Instance, imageName: string, props: { [string]: any }?): ImageLabel?
	local o = props or {}
	local art = Theme.art(imageName)
	local image = art or (if Theme.def(imageName) ~= nil and not Theme.isFailed(imageName) then Theme.image(imageName) else nil)
	if not image then
		return nil
	end
	local img = W.create("ImageLabel", {
		Name = o.name or "Banner",
		BackgroundColor3 = p.navy,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		Image = image,
		ScaleType = Enum.ScaleType.Crop,
		Size = UDim2.new(1, 0, 0, o.height or ctx.px(110)),
		LayoutOrder = o.order or 0,
		Active = false,
	}, parent)
	W.corner(img, 12)
	Theme.trackId(img, image, function()
		img.Visible = false
	end)
	-- voile sombre en bas de la bannière : les titres posés dessus restent lisibles
	local scrim = W.frame(img, { Name = "Scrim", Size = UDim2.fromScale(1, 1), BackgroundColor3 = p.navy, ZIndex = 2 })
	scrim.BackgroundTransparency = 0.55
	W.corner(scrim, 12)
	W.create("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) }) }, scrim)
	return img
end

----------------------------------------------------------------------------------------------------
-- Icône d'emplacement d'équipement avec liseré de rareté (rendu 3D). props : size (px), rarityColor (liseré), position, anchor, order, name.
-- Retourne l'ImageLabel, ou nil quand l'icône est absente/inconnue/en échec : l'appelant garde alors le nom seul (repli).
function W.slotIcon(ctx, parent: Instance, slotId: any, props: { [string]: any }?): Frame?
	local o = props or {}
	local image = Theme.slotIcon(slotId)
	if not image then
		return nil
	end
	local side = o.size or ctx.px(40)
	local frame = W.frame(parent, {
		Name = o.name or "SlotIcon",
		Size = UDim2.fromOffset(side, side),
		Position = o.position or UDim2.new(),
		AnchorPoint = o.anchor or Vector2.zero,
		LayoutOrder = o.order or 0,
		BackgroundColor3 = Color3.fromRGB(235, 243, 252),
	})
	frame.BackgroundTransparency = 0.1
	W.corner(frame, math.max(6, math.floor(side * 0.2)))
	-- liseré de rareté : couleur + épaisseur (jamais la couleur seule : le nom de rareté reste affiché à côté)
	W.stroke(frame, o.rarityColor or p.textDark, math.max(2, math.floor(side * 0.06)))
	local img = W.create("ImageLabel", {
		Name = "Icon",
		BackgroundTransparency = 1,
		Image = image,
		ScaleType = Enum.ScaleType.Fit,
		Size = UDim2.fromScale(0.84, 0.84),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 2,
		Active = false,
	}, frame)
	Theme.trackId(img, image, function()
		frame.Visible = false
	end)
	return frame
end

----------------------------------------------------------------------------------------------------
-- Zone défilante verticale.
function W.scroll(parent: Instance, props: { [string]: any }?)
	local o = props or {}
	return W.create("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = o.sizeUDim or UDim2.fromScale(1, 1),
		Position = o.position or UDim2.new(),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = o.scrollBar or 6,
		ScrollBarImageColor3 = p.text,
		ScrollBarImageTransparency = 0.25,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ElasticBehavior = Enum.ElasticBehavior.Never,
		Name = o.name or "Scroll",
	}, parent)
end

return W
