-- UIController/Widgets : fabrique de composants (cadres, textes, boutons) dimensionnés par la mise en page adaptative.
-- ctx = { profile, size(base), font(base), t(key, params), reduceMotion() }. Aucun texte en dur : les textes viennent de ctx.t.
local TweenService = game:GetService("TweenService")
local Theme = require(script.Parent.Theme)

local W = {}
local c = Theme.c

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
	local p = UDim.new(0, px)
	return W.create("UIPadding", { PaddingTop = p, PaddingBottom = p, PaddingLeft = p, PaddingRight = p }, parent)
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
	local p = props or {}
	if p.BackgroundColor3 == nil then
		p.BackgroundTransparency = 1
	end
	p.BorderSizePixel = 0
	return W.create("Frame", p, parent)
end

-- Texte adapté à sa boîte (TextScaled borné : jamais sous la police minimale lisible).
function W.label(ctx, parent: Instance, props: { [string]: any })
	local maxSize = ctx.font(props.size or 18)
	local label = W.create("TextLabel", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = props.text or "",
		TextColor3 = props.color or c.Text,
		FontFace = if props.bold then Theme.fontBold else Theme.fontRegular,
		TextScaled = true,
		TextWrapped = true,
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
	return label
end

-- Bouton. props : text, onClick, sizeUDim, kind ("primary" | "flat" | "toggleOn"), disabled, order, name.
-- Une cible tactile ne descend jamais sous le plancher (ctx.size). Navigable à la manette (Selectable) avec anneau de focus.
function W.button(ctx, parent: Instance, props: { [string]: any })
	local disabled = props.disabled == true
	local function colors(kind: string): (Color3, Color3)
		if disabled then
			return c.Disabled, c.DisabledText
		elseif kind == "primary" then
			return c.Accent, c.AccentText
		elseif kind == "toggleOn" then
			return c.Accent, c.AccentText
		end
		return c.PanelAlt, c.Text
	end
	local bg, fg = colors(props.kind or "flat")
	local btn = W.create("TextButton", {
		Name = props.name or "Button",
		AutoButtonColor = false,
		BackgroundColor3 = bg,
		BorderSizePixel = 0,
		Text = props.text or "",
		TextColor3 = fg,
		FontFace = Theme.fontBold,
		TextScaled = true,
		TextWrapped = true,
		Size = props.sizeUDim or UDim2.new(1, 0, 0, ctx.size(48)),
		Position = props.position or UDim2.new(),
		LayoutOrder = props.order or 0,
		Selectable = not disabled,
		Active = not disabled,
		Visible = props.visible ~= false,
	}, parent)
	W.corner(btn, 8)
	W.padding(btn, math.max(4, math.floor(ctx.size(6) / 2)))
	W.create("UITextSizeConstraint", {
		MinTextSize = ctx.minFont,
		MaxTextSize = math.max(ctx.font(props.size or 20), ctx.minFont),
	}, btn)
	local ring = W.stroke(btn, c.Focus, 3)
	ring.Enabled = false
	btn.SelectionGained:Connect(function()
		ring.Enabled = true
	end)
	btn.SelectionLost:Connect(function()
		ring.Enabled = false
	end)
	if not disabled then
		local kind = props.kind or "flat"
		btn:SetAttribute("Rest", bg)
		local function tweenTo(color: Color3)
			if ctx.reduceMotion() then
				btn.BackgroundColor3 = color
			else
				TweenService:Create(btn, TweenInfo.new(0.1), { BackgroundColor3 = color }):Play()
			end
		end
		-- La couleur de repos est lue à chaque survol : un écran qui recolore le bouton (onglet courant, option
		-- choisie) la met à jour avec W.paint, sinon le fond reviendrait à l'ancienne couleur sous un texte inadapté.
		-- Pas de survol au tactile : MouseEnter se déclenche au toucher sans MouseLeave et laisserait le bouton éclairci.
		if ctx.profile.platform ~= "touch" then
			btn.MouseEnter:Connect(function()
				ctx.sound("ui_hover")
				local rest = btn:GetAttribute("Rest") or bg
				tweenTo(rest:Lerp(c.Text, 0.12))
			end)
			btn.MouseLeave:Connect(function()
				tweenTo(btn:GetAttribute("Rest") or bg)
			end)
		end
		-- Effet d'appui : léger rétrécissement tant que le bouton est enfoncé (sans animation si « réduire les effets »).
		local press = W.create("UIScale", { Scale = 1 }, btn)
		local function pressTo(scale: number)
			if ctx.reduceMotion() then
				press.Scale = 1
			else
				TweenService:Create(press, TweenInfo.new(0.08), { Scale = scale }):Play()
			end
		end
		btn.MouseButton1Down:Connect(function()
			pressTo(0.96)
		end)
		btn.MouseButton1Up:Connect(function()
			pressTo(1)
		end)
		btn.InputEnded:Connect(function()
			pressTo(1)
		end)
		if props.onClick then
			btn.Activated:Connect(function(...)
				ctx.sound("ui_click")
				props.onClick(...)
			end)
		end
		-- (kind conservé pour d'éventuels états futurs)
		btn:SetAttribute("Kind", kind)
	end
	return btn
end

-- Recolore un bouton (fond + texte) et mémorise la couleur de repos du survol.
function W.paint(btn: TextButton, background: Color3, textColor: Color3)
	btn.BackgroundColor3 = background
	btn.TextColor3 = textColor
	btn:SetAttribute("Rest", background)
end

-- Zone défilante verticale.
function W.scroll(parent: Instance, props: { [string]: any }?)
	local p = props or {}
	return W.create("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = p.sizeUDim or UDim2.fromScale(1, 1),
		Position = p.position or UDim2.new(),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = p.scrollBar or 6,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ElasticBehavior = Enum.ElasticBehavior.Never,
		Name = p.name or "Scroll",
	}, parent)
end

return W
