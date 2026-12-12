-- UIController/HudView : HUD de descente épuré (vitesse, discipline, chrono, score/combo, rang, prochain point de contrôle).
-- Aucune minimap. Les widgets affichés dépendent du mode (Config.UI.Hud.Modes). Les valeurs viennent de l'état HUD
-- (modèle pur Shared/UI/Hud) alimenté par Glisse/Compétitions ; la vitesse est mesurée localement si personne ne la fournit.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Hud = require(ReplicatedStorage.Shared.UI.Hud)
local UI = require(ReplicatedStorage.Config.UI)
local Theme = require(script.Parent.Theme)
local W = require(script.Parent.Widgets)

local HudView = {}
local c = Theme.c

-- ctx : contexte UI ; hud : état (Shared/UI/Hud) ; env : { speedFallback = function() -> studs/s, now = function() }.
function HudView.build(ctx, hud, env)
	local gui = W.create("ScreenGui", {
		Name = "SkiHud",
		ResetOnSpawn = false,
		DisplayOrder = 5,
		IgnoreGuiInset = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))

	local function panel(name: string, anchor: Vector2, position: UDim2, size: UDim2): Frame
		local f = W.frame(gui, {
			Name = name,
			AnchorPoint = anchor,
			Position = position,
			Size = size,
			BackgroundColor3 = c.Background,
			BackgroundTransparency = 0.35,
		})
		W.corner(f, 10)
		W.padding(f, math.max(4, ctx.px(6)))
		return f
	end

	local margin = ctx.px(8)
	local rowH = 28

	-- Haut gauche : discipline, chrono, rang
	local tl = panel(
		"TopLeft",
		Vector2.zero,
		UDim2.new(0, margin, 0, margin),
		UDim2.new(0, ctx.px(190), 0, ctx.px(rowH * 3 + 18))
	)
	W.list(tl, true, 2)
	local disciplineLabel =
		W.label(ctx, tl, { text = "", size = 18, color = c.TextDim, height = rowH, order = 1, name = "Discipline" })
	local timerLabel =
		W.label(ctx, tl, { text = "", size = 34, bold = true, height = rowH + 6, order = 2, name = "Timer" })
	local rankLabel = W.label(ctx, tl, { text = "", size = 18, height = rowH, order = 3, name = "Rank" })

	-- Haut centre : point de contrôle
	local top = panel(
		"Checkpoint",
		Vector2.new(0.5, 0),
		UDim2.new(0.5, 0, 0, margin),
		UDim2.new(0, ctx.px(240), 0, ctx.px(rowH * 2 + 10))
	)
	W.list(top, true, 2)
	local cpTitle = W.label(ctx, top, {
		text = "",
		size = 16,
		color = c.TextDim,
		height = rowH - 6,
		order = 1,
		alignX = Enum.TextXAlignment.Center,
		name = "Title",
	})
	local cpValue = W.label(ctx, top, {
		text = "",
		size = 24,
		bold = true,
		height = rowH + 4,
		order = 2,
		alignX = Enum.TextXAlignment.Center,
		name = "Value",
	})

	-- Droite : score + combo
	local right = panel(
		"Score",
		Vector2.new(1, 0.5),
		UDim2.new(1, -margin, 0.5, 0),
		UDim2.new(0, ctx.px(170), 0, ctx.px(rowH * 3 + 14))
	)
	W.list(right, true, 2)
	local scoreTitle = W.label(ctx, right, {
		text = "",
		size = 16,
		color = c.TextDim,
		height = rowH - 6,
		order = 1,
		alignX = Enum.TextXAlignment.Right,
		name = "Title",
	})
	local scoreValue = W.label(ctx, right, {
		text = "",
		size = 30,
		bold = true,
		height = rowH + 4,
		order = 2,
		alignX = Enum.TextXAlignment.Right,
		name = "Value",
	})
	local comboValue = W.label(ctx, right, {
		text = "",
		size = 26,
		bold = true,
		color = c.Focus,
		height = rowH,
		order = 3,
		alignX = Enum.TextXAlignment.Right,
		name = "Combo",
	})
	local comboScale = W.create("UIScale", { Scale = 1 }, comboValue)

	-- Bas centre : vitesse
	local bottom = panel(
		"Speed",
		Vector2.new(0.5, 1),
		UDim2.new(0.5, 0, 1, -margin),
		UDim2.new(0, ctx.px(180), 0, ctx.px(rowH + 30))
	)
	local speedValue = W.label(ctx, bottom, {
		text = "",
		size = 40,
		bold = true,
		alignX = Enum.TextXAlignment.Center,
		sizeUDim = UDim2.new(1, 0, 0.7, 0),
		name = "Value",
	})
	W.label(ctx, bottom, {
		text = UI.Hud.SpeedUnitLabel,
		size = 16,
		color = c.TextDim,
		alignX = Enum.TextXAlignment.Center,
		sizeUDim = UDim2.new(1, 0, 0.3, 0),
		position = UDim2.new(0, 0, 0.7, 0),
		name = "Unit",
	})

	local last = {}
	local function setText(label: TextLabel, key: string, text: string)
		if last[key] ~= text then
			last[key] = text
			label.Text = text
		end
	end

	local externalAt = -math.huge
	local lastCombo = 0

	local view = { gui = gui }

	function view.markExternalSpeed()
		externalAt = env.now()
	end

	-- Mise à jour par image : ne réécrit un texte que s'il change.
	local function refresh()
		local now = env.now()
		local visible = Hud.visible(hud)
		tl.Visible = visible.discipline == true or visible.timer == true or visible.rank == true
		disciplineLabel.Visible = visible.discipline == true
		timerLabel.Visible = visible.timer == true
		rankLabel.Visible = visible.rank == true and hud.rank ~= nil
		top.Visible = visible.checkpoint == true and hud.checkpoint ~= nil
		right.Visible = visible.score == true or visible.combo == true
		scoreTitle.Visible = visible.score == true
		scoreValue.Visible = visible.score == true
		comboValue.Visible = visible.combo == true and hud.combo > 1
		bottom.Visible = visible.speed == true

		if visible.speed then
			if now - externalAt > 0.5 then
				Hud.setSpeed(hud, env.speedFallback())
			end
			setText(speedValue, "speed", string.format("%d", Hud.speedValue(hud)))
		end
		setText(disciplineLabel, "disc", ctx.t("ui.hud.discipline_" .. hud.discipline .. ".label"))
		setText(timerLabel, "timer", Hud.formatTime(UI.Hud, Hud.elapsed(hud, now)))
		if hud.rank then
			setText(rankLabel, "rank", ctx.t("ui.hud.rank.label") .. "  " .. Hud.formatRank(hud.rank))
		end
		if hud.checkpoint then
			setText(cpTitle, "cpt", ctx.t("ui.hud.checkpoint.label"))
			local meters = Hud.checkpointMeters(UI.Hud, hud.checkpoint)
			local text = Hud.formatCheckpoint(hud.checkpoint)
			if meters then
				text = text .. "  ·  " .. string.format("%d m", meters)
			end
			setText(cpValue, "cpv", text)
		end
		setText(scoreTitle, "sct", ctx.t("ui.hud.score.label"))
		setText(scoreValue, "scv", string.format("%d", hud.score))
		setText(comboValue, "cbv", ctx.t("ui.hud.combo.label") .. " " .. Hud.formatCombo(hud.combo))
		if hud.combo ~= lastCombo then
			if hud.combo > lastCombo and not ctx.reduceMotion() then
				comboScale.Scale = 1.25
				TweenService:Create(comboScale, TweenInfo.new(UI.Anim.Normal), { Scale = 1 }):Play()
			end
			lastCombo = hud.combo
		end
	end

	local conn = RunService.RenderStepped:Connect(refresh)
	function view.destroy()
		conn:Disconnect()
		gui:Destroy()
	end
	function view.setVisible(v: boolean)
		gui.Enabled = v
	end
	refresh()
	return view
end

return HudView
