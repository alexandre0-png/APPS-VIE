-- UIController/Toast : message court en bas de l'écran (retours système, notifications serveur localisées), sur une carte de glace.
-- Hauteur automatique (les textes longs, en allemand par exemple, passent à la ligne sans déborder). Entrée en fondu + rebond
-- léger, sortie en fondu (sans animation si « réduire les effets »). Erreur : carte teintée de rouge.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UI = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UI"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local W = require(script.Parent:WaitForChild("Widgets"))

local Toast = {}

local ERROR_TINT = Color3.fromRGB(255, 160, 160)

-- host : ScreenGui existant ; retourne show(text, isError?) -> TextLabel (le texte peut être modifié ensuite : compteurs animés).
function Toast.attach(ctx, host: ScreenGui)
	-- Portrait : la colonne monte (les boutons tactiles de Glisse et la bulle du tutoriel occupent le bas).
	local camera = workspace.CurrentCamera
	local portrait = camera ~= nil and camera.ViewportSize.Y > camera.ViewportSize.X
	local short = camera ~= nil and camera.ViewportSize.Y < 500 -- paysage téléphone : reste au-dessus de la vitesse de Glisse
	local holder = W.frame(host, {
		Name = "Toasts",
		Size = UDim2.new(if portrait then 0.55 else 0.34, 0, 0, ctx.px(250)),
		Position = UDim2.new(0, ctx.px(12), if portrait then 0.3 elseif short then 0.45 else 0.58, 0),
		AnchorPoint = Vector2.new(0, 0.5),
	})
	-- Colonne à gauche, au milieu de l'écran : ni la piste (centre), ni le HUD (haut, droite, bas centre), ni les commandes tactiles (bas).
	W.create("UISizeConstraint", { MaxSize = Vector2.new(ctx.px(380), math.huge) }, holder)
	local layout = W.list(holder, true, ctx.px(14), Enum.HorizontalAlignment.Left)
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	local shown = 0
	return function(text: string, isError: boolean?): TextLabel
		shown += 1
		local row = W.frame(holder, {
			Name = "Toast",
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = shown,
		})
		local skin = W.skin(row, "toast", 0.4 * ctx.profile.scale, { z = 1, tint = if isError then ERROR_TINT else nil })
		local pad = W.frame(row, { Name = "Pad", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 2 })
		W.create("UIPadding", {
			PaddingTop = UDim.new(0, ctx.px(12)),
			PaddingBottom = UDim.new(0, ctx.px(14)),
			PaddingLeft = UDim.new(0, ctx.px(26)),
			PaddingRight = UDim.new(0, ctx.px(26)),
		}, pad)
		local label = W.create("TextLabel", {
			Name = "Text",
			BackgroundTransparency = 1,
			Text = text,
			TextColor3 = Theme.p.text,
			FontFace = Theme.fontBold,
			TextSize = ctx.font(18),
			TextWrapped = true,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, 0, 0, 0),
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 3,
		}, pad)
		local stroke = W.outline(label, 2)
		local still = ctx.reduceMotion()
		local pop = W.create("UIScale", { Scale = 1 }, row)
		local info = TweenInfo.new(UI.Anim.Normal, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		if not still then
			skin.ImageTransparency = 1
			label.TextTransparency = 1
			stroke.Transparency = 1
			pop.Scale = 0.92
			TweenService:Create(skin, info, { ImageTransparency = 0 }):Play()
			TweenService:Create(label, info, { TextTransparency = 0 }):Play()
			TweenService:Create(stroke, info, { Transparency = 0 }):Play()
			TweenService:Create(pop, TweenInfo.new(UI.Anim.Normal, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end
		task.delay(UI.Anim.ToastSeconds, function()
			if not row.Parent then
				return
			end
			if still then
				row:Destroy()
				return
			end
			TweenService:Create(label, info, { TextTransparency = 1 }):Play()
			TweenService:Create(stroke, info, { Transparency = 1 }):Play()
			local tween = TweenService:Create(skin, info, { ImageTransparency = 1 })
			tween.Completed:Connect(function()
				row:Destroy()
			end)
			tween:Play()
		end)
		return label
	end
end

return Toast
