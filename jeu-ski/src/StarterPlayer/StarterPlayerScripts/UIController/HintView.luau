-- UIController/HintView : indice contextuel au premier usage d'une mécanique (freestyle, remontée, carte, course).
-- Une carte à la fois, sous la boussole du HUD ; disparaît seule (UI.Hints.ShowSeconds) ou au toucher ; jamais pendant le tutoriel
-- ni menu ouvert (sauf indice inMenu). Fondu d'entrée/sortie, sans animation si « réduire les effets ».
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UI = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UI"))
local HintModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("HintModel"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local State = require(script.Parent:WaitForChild("State"))
local W = require(script.Parent:WaitForChild("Widgets"))

local HintView = {}

-- model : HintModel ; env : { menuOpen() -> boolean, tutorialActive() -> boolean, onShown(id)? (persistance serveur) }
function HintView.build(ctx, model, env)
	local gui = W.create("ScreenGui", {
		Name = "SkiHints",
		ResetOnSpawn = false,
		DisplayOrder = 6,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))

	-- Téléphone : au moins 380 × 58 px (bornés par l'écran), sinon les textes de trois lignes étaient coupés à la police minimale.
	local width = math.min(math.max(ctx.px(460), 380), math.floor(workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X * 0.9 or 460))
	local height = math.max(ctx.px(86), 58)
	local group = W.create("CanvasGroup", {
		Name = "Hint",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, ctx.px(10 + 86 + 6 + 34 + 12)),
		Size = UDim2.fromOffset(width, height),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Visible = false,
	}, gui)
	local _, body = W.panel(ctx, group, { variant = "dark", name = "Card", scale = 0.28 * ctx.profile.scale, inset = 0.8 })
	local row = W.frame(body, { Name = "Row", Size = UDim2.fromScale(1, 1) })
	local iconPx = ctx.px(44)
	local icon = W.icon(row, "icon_help", { size = iconPx, position = UDim2.new(0, 0, 0.5, 0), anchor = Vector2.new(0, 0.5), color = Theme.p.gold })
	local text = W.label(ctx, row, {
		text = "",
		style = "body",
		size = 18,
		sizeUDim = UDim2.new(1, -(iconPx + ctx.px(10)), 1, 0),
		position = UDim2.new(0, iconPx + ctx.px(10), 0, 0),
		name = "Text",
	})
	-- Toucher / cliquer ferme l'indice (non sélectionnable à la manette : il ne vole pas le focus).
	local tap = W.create("TextButton", {
		Name = "Dismiss",
		BackgroundTransparency = 1,
		Text = "",
		Size = UDim2.fromScale(1, 1),
		ZIndex = 20,
		Selectable = false,
		AutoButtonColor = false,
	}, group)

	local shownId: string? = nil
	local function show(id: string)
		local def = UI.Hints.Defs[id]
		if not def then
			return
		end
		shownId = id
		if env.onShown then
			env.onShown(id)
		end
		text.Text = ctx.t(if def.keys then def.keys[State.platform] or def.key else def.key)
		icon.Image = Theme.image(def.icon or "icon_help")
		group.Visible = true
		ctx.sound("toast")
		if ctx.reduceMotion() then
			group.GroupTransparency = 0
		else
			group.GroupTransparency = 1
			TweenService:Create(group, TweenInfo.new(UI.Anim.Normal, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { GroupTransparency = 0 }):Play()
		end
	end
	local function hide()
		shownId = nil
		if ctx.reduceMotion() then
			group.Visible = false
			return
		end
		local tween = TweenService:Create(group, TweenInfo.new(UI.Anim.Normal), { GroupTransparency = 1 })
		tween.Completed:Once(function()
			if shownId == nil then
				group.Visible = false
			end
		end)
		tween:Play()
	end

	tap.Activated:Connect(function()
		HintModel.dismiss(model, os.clock())
	end)

	local lastTick = 0
	local conn = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now - lastTick < 0.25 then
			return
		end
		lastTick = now
		local id = HintModel.tick(model, now, { tutorialActive = env.tutorialActive(), menuOpen = env.menuOpen() })
		if id then
			show(id)
		elseif shownId and model.current == nil then
			hide()
		end
		-- un indice hors menu est masqué pendant qu'on ouvre le menu (jamais de superposition de fenêtres)
		if shownId and env.menuOpen() and not (UI.Hints.Defs[shownId] and UI.Hints.Defs[shownId].inMenu) then
			HintModel.dismiss(model, now)
		end
	end)

	local view = { gui = gui }
	function view.isShown(): boolean
		return group.Visible
	end
	function view.destroy()
		conn:Disconnect()
		gui:Destroy()
	end
	return view
end

return HintView
