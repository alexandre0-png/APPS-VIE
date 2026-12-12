-- UIController/Toast : message court en bas de l'écran (retours système, notifications serveur localisées).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UI = require(ReplicatedStorage.Config.UI)
local Theme = require(script.Parent.Theme)
local W = require(script.Parent.Widgets)

local Toast = {}

-- host : ScreenGui existant ; retourne show(text).
function Toast.attach(ctx, host: ScreenGui)
	local holder = W.frame(host, {
		Name = "Toasts",
		Size = UDim2.new(0.6, 0, 0, ctx.px(120)),
		Position = UDim2.new(0.5, 0, 1, -ctx.px(96)),
		AnchorPoint = Vector2.new(0.5, 1),
	})
	W.list(holder, true, 6, Enum.HorizontalAlignment.Center).VerticalAlignment = Enum.VerticalAlignment.Bottom
	local shown = 0
	return function(text: string)
		shown += 1
		local row = W.frame(holder, {
			Name = "Toast",
			Size = UDim2.new(1, 0, 0, math.max(ctx.px(40), 28)),
			BackgroundColor3 = Theme.c.Panel,
			LayoutOrder = shown,
		})
		W.corner(row, 8)
		W.label(ctx, row, {
			text = text,
			size = 18,
			alignX = Enum.TextXAlignment.Center,
			sizeUDim = UDim2.fromScale(1, 1),
			height = 40,
		})
		W.padding(row, 6)
		task.delay(UI.Anim.ToastSeconds, function()
			if row.Parent then
				if ctx.reduceMotion() then
					row:Destroy()
				else
					local tween = TweenService:Create(row, TweenInfo.new(0.25), { BackgroundTransparency = 1 })
					tween.Completed:Connect(function()
						row:Destroy()
					end)
					tween:Play()
				end
			end
		end)
	end
end

return Toast
