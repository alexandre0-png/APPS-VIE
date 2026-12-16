-- UIController/Toast : message court en bas de l'écran (retours système, notifications serveur localisées).
-- Hauteur automatique (les textes longs, en allemand par exemple, passent à la ligne sans déborder), entrée et sortie en
-- fondu + glissement (sans animation si « réduire les effets »).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UI = require(ReplicatedStorage.Config.UI)
local Theme = require(script.Parent.Theme)
local W = require(script.Parent.Widgets)

local Toast = {}

-- host : ScreenGui existant ; retourne show(text) -> TextLabel (le texte peut être modifié ensuite : compteurs animés).
function Toast.attach(ctx, host: ScreenGui)
	local holder = W.frame(host, {
		Name = "Toasts",
		Size = UDim2.new(0.6, 0, 0, ctx.px(160)),
		Position = UDim2.new(0.5, 0, 1, -ctx.px(96)),
		AnchorPoint = Vector2.new(0.5, 1),
	})
	local layout = W.list(holder, true, 6, Enum.HorizontalAlignment.Center)
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	local shown = 0
	return function(text: string): TextLabel
		shown += 1
		local row = W.frame(holder, {
			Name = "Toast",
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = Theme.c.Panel,
			LayoutOrder = shown,
		})
		W.corner(row, 8)
		W.padding(row, 8)
		local label = W.create("TextLabel", {
			Name = "Text",
			BackgroundTransparency = 1,
			Text = text,
			TextColor3 = Theme.c.Text,
			FontFace = Theme.fontBold,
			TextSize = ctx.font(18),
			TextWrapped = true,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, 0, 0, 0),
			TextXAlignment = Enum.TextXAlignment.Center,
		}, row)
		local still = ctx.reduceMotion()
		if not still then
			row.BackgroundTransparency = 1
			label.TextTransparency = 1
			local info = TweenInfo.new(UI.Anim.Normal, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			TweenService:Create(row, info, { BackgroundTransparency = 0 }):Play()
			TweenService:Create(label, info, { TextTransparency = 0 }):Play()
		end
		task.delay(UI.Anim.ToastSeconds, function()
			if not row.Parent then
				return
			end
			if still then
				row:Destroy()
				return
			end
			local info = TweenInfo.new(UI.Anim.Normal)
			TweenService:Create(label, info, { TextTransparency = 1 }):Play()
			local tween = TweenService:Create(row, info, { BackgroundTransparency = 1 })
			tween.Completed:Connect(function()
				row:Destroy()
			end)
			tween:Play()
		end)
		return label
	end
end

return Toast
