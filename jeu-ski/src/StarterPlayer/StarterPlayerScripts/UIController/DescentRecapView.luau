-- UIController/DescentRecapView : carte de récap de fin de descente (DescentResult enrichi : distance, vitesse max, figures, bonus, gains,
-- niveau et barre d'XP, licences et rangs débloqués). Non bloquante : disparaît seule (6 s) ou au toucher, jamais pendant le menu.
-- Tout vient du serveur (Shared/UI/DescentModel.recap) ; ici : mise en page, animation de la barre et du niveau, aucun calcul de gain.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local UI = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UI"))
local DescentModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("DescentModel"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local W = require(script.Parent:WaitForChild("Widgets"))

local DescentRecapView = {}

local SHOW_SECONDS = 6

-- env : { menuOpen() -> boolean, playSound(name), otherTrack(trackId)? -> clé du nom d'une piste jamais faite (« piste répétée ») }
function DescentRecapView.build(ctx, env)
	local gui = W.create("ScreenGui", {
		Name = "SkiRecap",
		ResetOnSpawn = false,
		DisplayOrder = 7,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))

	local view = { gui = gui }
	local token = 0
	local current: Instance? = nil

	local function close()
		token += 1
		local card = current
		current = nil
		if card then
			card:Destroy()
		end
	end

	-- Lu par UIController : la carte du tutoriel et la ligne d'objectif s'effacent pendant le récapitulatif.
	function view.isShown(): boolean
		return current ~= nil
	end

	-- recap : sortie de DescentModel.recap ; trackId : piste que le joueur vient de descendre.
	function view.show(recap, trackId: string?)
		if env.menuOpen() then
			return
		end
		close()
		local myToken = token
		local rows = DescentModel.recapRows(recap)
		local width = math.min(ctx.px(430), math.floor((workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X or 800) * 0.9))
		local rowH, gap = ctx.px(28), ctx.px(6)
		local extras = (if recap.levelsGained > 0 then 1 else 0) + (if #recap.newLicenses > 0 then 1 else 0) + (if #recap.ranksReached > 0 then 1 else 0) + (if recap.reasonRepeat then 1 else 0)
		local height = ctx.px(40) + ctx.px(30) + ctx.px(26) + #rows * (rowH + gap) + ctx.px(40) + extras * (ctx.px(26) + gap) + ctx.px(40)
		local viewportY = if workspace.CurrentCamera then workspace.CurrentCamera.ViewportSize.Y else 720
		height = math.min(height, math.floor(viewportY * 0.9))
		local group = W.create("CanvasGroup", {
			Name = "Recap",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.42),
			Size = UDim2.fromOffset(width, height),
			BackgroundTransparency = 1,
			GroupTransparency = if ctx.reduceMotion() then 0 else 1,
		}, gui)
		current = group
		local _, body = W.panel(ctx, group, { variant = "ice", name = "Card", scale = 0.4 * ctx.profile.scale, inset = 0.7 })
		local column = W.frame(body, { Name = "Column", Size = UDim2.fromScale(1, 1) })
		W.list(column, true, gap, Enum.HorizontalAlignment.Center)

		local order = 0
		local function nextOrder(): number
			order += 1
			return order
		end
		W.label(ctx, column, {
			text = ctx.t("ui.recap.title.title"),
			style = "heading",
			size = 28,
			alignX = Enum.TextXAlignment.Center,
			sizeUDim = UDim2.new(1, 0, 0, ctx.px(38)),
			order = nextOrder(),
			name = "Title",
		})
		if recap.record then
			W.label(ctx, column, {
				text = ctx.t("ui.recap.record.tag"),
				style = "price",
				size = 24,
				alignX = Enum.TextXAlignment.Center,
				sizeUDim = UDim2.new(1, 0, 0, ctx.px(28)),
				order = nextOrder(),
				name = "Record",
			})
		end
		-- niveau + barre d'XP (avant -> après, animée ; après un passage de niveau la barre repart de zéro)
		W.label(ctx, column, {
			text = ctx.t("ui.recap.level.label", { n = recap.level }),
			style = "section",
			size = 20,
			alignX = Enum.TextXAlignment.Center,
			sizeUDim = UDim2.new(1, 0, 0, ctx.px(24)),
			order = nextOrder(),
			name = "Level",
		})
		local barRoot, bar = W.bar(ctx, column, { value = recap.xpFractionBefore, variant = "gold", sizeUDim = UDim2.new(0.9, 0, 0, ctx.px(20)), order = nextOrder() })
		barRoot.Name = "XpBar"
		task.delay(0.35, function()
			if token == myToken and barRoot.Parent then
				bar.set(recap.xpFractionAfter, true)
			end
		end)

		for _, row in rows do
			local line = W.frame(column, { Name = "Row", Size = UDim2.new(1, 0, 0, rowH), LayoutOrder = nextOrder() })
			W.icon(line, row.icon, { size = rowH, position = UDim2.new(0, 0, 0.5, 0), anchor = Vector2.new(0, 0.5) })
			W.label(ctx, line, {
				text = ctx.t(row.labelKey),
				style = "body",
				size = 18,
				sizeUDim = UDim2.new(0.55, -rowH - ctx.px(6), 1, 0),
				position = UDim2.new(0, rowH + ctx.px(6), 0, 0),
				name = "Label",
			})
			local text
			if row.unit == "m" then
				text = ctx.number(row.value * UI.Hud.StudToMeter) .. " m"
			elseif row.unit == "kmh" then
				text = ctx.number(row.value * UI.Hud.StudToMeter * UI.Hud.MsToKmh) .. " " .. UI.Hud.SpeedUnitLabel
			elseif row.unit == "s" then
				text = string.format("%d:%02d", row.value // 60, row.value % 60)
			else
				text = (if row.labelKey == "ui.recap.tricks.label" then "" else "+") .. ctx.number(row.value)
			end
			W.label(ctx, line, {
				text = text,
				style = "body",
				number = true,
				size = 20,
				alignX = Enum.TextXAlignment.Right,
				sizeUDim = UDim2.new(0.45, 0, 1, 0),
				position = UDim2.new(0.55, 0, 0, 0),
				name = "Value",
			})
		end

		-- gains versés (valeurs serveur)
		local gains = W.frame(column, { Name = "Gains", Size = UDim2.new(1, 0, 0, ctx.px(34)), LayoutOrder = nextOrder() })
		local gainList = W.list(gains, false, ctx.px(14), Enum.HorizontalAlignment.Center)
		gainList.VerticalAlignment = Enum.VerticalAlignment.Center
		local function gain(iconName: string, value: number, unitKey: string?)
			if value <= 0 then
				return
			end
			W.icon(gains, iconName, { size = ctx.px(28), order = nextOrder() })
			W.label(ctx, gains, {
				text = "+" .. ctx.number(value) .. (if unitKey then " " .. ctx.t(unitKey) else ""),
				style = "price",
				size = 24,
				sizeUDim = UDim2.new(0, ctx.px(120), 1, 0),
				order = nextOrder(),
				name = "Gain",
			})
		end
		gain("icon_coin", recap.gains.coins, nil)
		gain("icon_star", recap.gains.xp, "ui.profile.xp.label")

		local function extra(iconName: string, key: string, params: { [string]: any }?)
			local line = W.frame(column, { Name = "Extra", Size = UDim2.new(1, 0, 0, ctx.px(26)), LayoutOrder = nextOrder() })
			W.icon(line, iconName, { size = ctx.px(24), position = UDim2.new(0, 0, 0.5, 0), anchor = Vector2.new(0, 0.5), color = Theme.p.gold })
			W.label(ctx, line, {
				text = ctx.t(key, params),
				style = "caption",
				size = 16,
				sizeUDim = UDim2.new(1, -ctx.px(30), 1, 0),
				position = UDim2.new(0, ctx.px(30), 0, 0),
				name = "Text",
			})
		end
		if recap.levelsGained > 0 then
			extra("icon_crown", "ui.recap.levelup.title")
		end
		if #recap.newLicenses > 0 then
			extra("icon_lock", "ui.recap.license.label")
		end
		if #recap.ranksReached > 0 then
			extra("icon_trophy", "ui.recap.rank.label")
		end
		if recap.reasonRepeat then
			local other = if env.otherTrack then env.otherTrack(trackId) else nil
			if other then
				extra("icon_help", "ui.recap.repeat_try.hint", { name = ctx.t(other) })
			else
				extra("icon_help", "ui.recap.repeat.hint")
			end
		end

		if recap.levelsGained > 0 or #recap.newLicenses > 0 then
			env.playSound("niveau")
		end
		if not ctx.reduceMotion() then
			TweenService:Create(group, TweenInfo.new(UI.Anim.Normal, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { GroupTransparency = 0 }):Play()
		end
		-- toucher = fermer ; fermeture automatique
		local tap = W.create("TextButton", {
			Name = "Dismiss",
			BackgroundTransparency = 1,
			Text = "",
			Size = UDim2.fromScale(1, 1),
			ZIndex = 20,
			Selectable = false,
			AutoButtonColor = false,
		}, group)
		tap.Activated:Connect(close)
		task.delay(SHOW_SECONDS, function()
			if token == myToken then
				close()
			end
		end)
	end

	function view.destroy()
		token += 1
		gui:Destroy()
	end
	return view
end

return DescentRecapView
