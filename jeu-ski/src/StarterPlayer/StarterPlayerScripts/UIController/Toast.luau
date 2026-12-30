-- UIController/Toast (au plus UI.Toast.MaxVisible à la fois, voir Shared/UI/ToastQueue) : message court en bas de l'écran (retours système, notifications serveur localisées), sur une carte de glace.
-- Hauteur automatique (les textes longs, en allemand par exemple, passent à la ligne sans déborder). Entrée en fondu + rebond
-- léger, sortie en fondu (sans animation si « réduire les effets »). Erreur : carte teintée de rouge.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UI = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UI"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local W = require(script.Parent:WaitForChild("Widgets"))
local ToastQueue = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("ToastQueue"))

local Toast = {}

local ERROR_TINT = Color3.fromRGB(255, 160, 160)

local queue = ToastQueue.new(UI.Toast) -- gardée quand l'interface est reconstruite : les messages en attente ne sont pas perdus

-- host : ScreenGui existant ; retourne show(text, isError?, opts?).
-- opts : { key?, onShow(label)?, onDrop()?, onClick()? } ; onShow reçoit l'étiquette affichée (compteurs animés) ; onClick : le message
-- se touche. Le son part à l'affichage, pas à la demande.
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
	local rows: { [any]: Instance } = {}
	local waiting = false
	local pump
	queue:resetVisible()

	local function display(item: any)
		local text: string, isError: boolean = item.text, item.isError == true
		shown += 1
		local row = W.frame(holder, {
			Name = "Toast",
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = shown,
		})
		rows[item] = row
		-- fin d'affichage : la place est libérée pour le message suivant (sans effet si le message a déjà été chassé)
		local function close()
			if rows[item] == row then
				rows[item] = nil
				queue:done(item)
				row:Destroy()
				pump()
			end
		end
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
				close()
				return
			end
			TweenService:Create(label, info, { TextTransparency = 1 }):Play()
			TweenService:Create(stroke, info, { Transparency = 1 }):Play()
			local tween = TweenService:Create(skin, info, { ImageTransparency = 1 })
			tween.Completed:Connect(close)
			tween:Play()
		end)
		if item.onClick then
			local tap = W.create("TextButton", {
				Name = "Open",
				BackgroundTransparency = 1,
				Text = "",
				Size = UDim2.fromScale(1, 1),
				ZIndex = 4,
				Selectable = false,
				AutoButtonColor = false,
			}, row)
			tap.Activated:Connect(function()
				close()
				item.onClick()
			end)
		end
		ctx.sound(if isError then "ui_erreur" else "toast")
		if item.onShow then
			item.onShow(label)
		end
	end

	pump = function()
		if waiting or not host.Parent then
			return
		end
		local now = os.clock()
		if host.Parent:FindFirstChild("SkiLoading") then
			-- écran de chargement au-dessus : rien ne serait lu, les messages attendent qu'il se lève
			waiting = true
			queue:hold(now)
			task.delay(0.5, function()
				waiting = false
				pump()
			end)
			return
		end
		local evicted = queue:evict(now)
		if evicted then
			local row = rows[evicted]
			rows[evicted] = nil
			if row then
				row:Destroy()
			end
		end
		local item = queue:take(now)
		while item do
			display(item)
			item = queue:take(now)
		end
	end
	task.defer(pump) -- messages restés en file avant une reconstruction

	return function(text: string, isError: boolean?, opts: any)
		local o = opts or {}
		queue:push({ text = text, isError = isError == true, key = o.key, onShow = o.onShow, onDrop = o.onDrop, onClick = o.onClick }, os.clock())
		pump()
	end
end

return Toast
