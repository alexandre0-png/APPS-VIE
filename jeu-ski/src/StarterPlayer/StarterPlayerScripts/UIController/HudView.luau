-- UIController/HudView : HUD de descente épuré (vitesse, discipline, chrono, score/combo, rang, prochain point de contrôle).
-- Aucune minimap. Les widgets affichés dépendent du mode (Config.UI.Hud.Modes). Les valeurs viennent de l'état HUD
-- (modèle pur Shared/UI/Hud) alimenté par Glisse/Compétitions ; la vitesse est mesurée localement si personne ne la fournit.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Hud = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("Hud"))
local UI = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UI"))
local PerfBudget = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("PerfBudget"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local W = require(script.Parent:WaitForChild("Widgets"))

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

	-- Cartes de glace sombre (kit « Hiver ») : le contenu se place dans le corps, la racine sert à la visibilité.
	local function panel(name: string, anchor: Vector2, position: UDim2, size: UDim2): (Frame, Frame)
		local root, body = W.panel(ctx, gui, {
			variant = "dark",
			name = name,
			anchor = anchor,
			position = position,
			sizeUDim = size,
			scale = 0.28 * ctx.profile.scale,
			inset = 0.8,
		})
		for _, child in root:GetChildren() do
			if child:IsA("ImageLabel") then
				child.ImageTransparency = 0.12
			end
		end
		return root, body
	end

	local margin = ctx.px(10)
	local rowH = 28

	-- Haut gauche : discipline, chrono, rang
	local tl, tlBody = panel("TopLeft", Vector2.zero, UDim2.new(0, margin, 0, margin), UDim2.new(0, ctx.px(210), 0, ctx.px(rowH * 3 + 40)))
	W.list(tlBody, true, 2)
	local disciplineLabel = W.label(ctx, tlBody, { text = "", size = 18, color = c.TextDim, height = rowH, order = 1, name = "Discipline" })
	local timerLabel = W.label(ctx, tlBody, { text = "", size = 34, style = "numberBig", height = rowH + 6, order = 2, name = "Timer" })
	local rankLabel = W.label(ctx, tlBody, { text = "", size = 18, bold = true, height = rowH, order = 3, name = "Rank" })

	-- Haut centre : point de contrôle
	local top, topBody = panel("Checkpoint", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, margin), UDim2.new(0, ctx.px(260), 0, ctx.px(rowH * 2 + 30)))
	W.list(topBody, true, 2)
	local cpTitle = W.label(ctx, topBody, {
		text = "",
		size = 16,
		color = c.TextDim,
		height = rowH - 6,
		order = 1,
		alignX = Enum.TextXAlignment.Center,
		name = "Title",
	})
	local cpValue = W.label(ctx, topBody, {
		text = "",
		size = 24,
		number = true,
		height = rowH + 4,
		order = 2,
		alignX = Enum.TextXAlignment.Center,
		name = "Value",
	})

	-- Droite : score + combo
	local right, rightBody = panel("Score", Vector2.new(1, 0.5), UDim2.new(1, -margin, 0.5, 0), UDim2.new(0, ctx.px(190), 0, ctx.px(rowH * 3 + 36)))
	W.list(rightBody, true, 2)
	local scoreTitle = W.label(ctx, rightBody, {
		text = "",
		size = 16,
		color = c.TextDim,
		height = rowH - 6,
		order = 1,
		alignX = Enum.TextXAlignment.Right,
		name = "Title",
	})
	local scoreValue = W.label(ctx, rightBody, {
		text = "",
		size = 30,
		style = "numberBig",
		height = rowH + 4,
		order = 2,
		alignX = Enum.TextXAlignment.Right,
		name = "Value",
	})
	local comboValue = W.label(ctx, rightBody, {
		text = "",
		size = 26,
		number = true,
		color = Theme.p.gold,
		height = rowH,
		order = 3,
		alignX = Enum.TextXAlignment.Right,
		name = "Combo",
	})
	local comboScale = W.create("UIScale", { Scale = 1 }, comboValue)

	-- Bas centre : vitesse
	local bottom, bottomBody = panel("Speed", Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -margin), UDim2.new(0, ctx.px(200), 0, ctx.px(rowH + 52)))
	local speedValue = W.label(ctx, bottomBody, {
		text = "",
		size = 40,
		style = "numberBig",
		alignX = Enum.TextXAlignment.Center,
		sizeUDim = UDim2.new(1, 0, 0.68, 0),
		name = "Value",
	})
	W.label(ctx, bottomBody, {
		text = UI.Hud.SpeedUnitLabel,
		size = 16,
		color = c.TextDim,
		alignX = Enum.TextXAlignment.Center,
		sizeUDim = UDim2.new(1, 0, 0.32, 0),
		position = UDim2.new(0, 0, 0.68, 0),
		name = "Unit",
	})

	-- Boussole discrète sous la carte du point de contrôle : flèche qui indique la direction du prochain point (relative à la caméra).
	local compassSide = ctx.px(34)
	local compass = W.frame(gui, {
		Name = "Compass",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, margin + ctx.px(rowH * 2 + 30) + ctx.px(6)),
		Size = UDim2.fromOffset(compassSide, compassSide),
		Visible = false,
	})
	local compassArrow = W.icon(compass, "icon_arrow", { size = compassSide, name = "Arrow", color = Theme.p.gold })
	compassArrow.AnchorPoint = Vector2.new(0.5, 0.5)
	compassArrow.Position = UDim2.fromScale(0.5, 0.5)
	-- Repère du débutant : nom du tapis et distance à marcher sous la flèche. Hors course, la carte du point de contrôle est absente :
	-- la boussole prend sa place, sauf sur écran étroit où elle passerait sous la carte de gauche.
	local compassHome = compass.Position
	local viewportX = if workspace.CurrentCamera then workspace.CurrentCamera.ViewportSize.X else 1280
	local viewportY = if workspace.CurrentCamera then workspace.CurrentCamera.ViewportSize.Y else 720
	local lowScreen = viewportY < 420 -- téléphone en paysage : la carte du tutoriel monte jusque sous la flèche, le texte passe à côté
	local guideW, guideH = math.min(math.max(ctx.px(320), 230), math.floor(viewportX * 0.8)), math.max(ctx.px(24), 18)
	local leftEdge = margin + ctx.px(210)
	local rightEdge = viewportX - margin - ctx.size(150)
	local fits = viewportX / 2 - guideW / 2 > leftEdge and viewportX / 2 + guideW / 2 < rightEdge
	local guideTop = if fits then margin else margin + math.max(ctx.px(rowH * 3 + 40), ctx.size(52)) + ctx.px(4)
	local guideLabel = W.label(ctx, compass, {
		text = "",
		size = 18,
		bold = true,
		alignX = if lowScreen then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
		sizeUDim = UDim2.fromOffset(guideW, guideH),
		position = if lowScreen then UDim2.new(1, 6, 0.5, 0) else UDim2.new(0.5, 0, 1, 0),
		anchor = if lowScreen then Vector2.new(0, 0.5) else Vector2.new(0.5, 0),
		name = "Guide",
		visible = false,
	})

	-- Chiffres flottants de score : +N qui monte et s'efface près du score (jamais plus de 4 à la fois, absent si « réduire les effets »).
	local floating = 0
	local function popGain(gain: number)
		if ctx.reduceMotion() or floating >= 4 then
			return
		end
		floating += 1
		local label = W.label(ctx, gui, {
			text = "+" .. ctx.number(gain),
			style = "price",
			size = 30,
			alignX = Enum.TextXAlignment.Center,
			sizeUDim = UDim2.fromOffset(ctx.px(140), ctx.px(40)),
			position = UDim2.new(1, -margin - ctx.px(95), 0.5, -ctx.px(90)),
			anchor = Vector2.new(0.5, 0.5),
			name = "Gain",
		})
		label.ZIndex = 10
		local info = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(label, info, { Position = label.Position - UDim2.fromOffset(0, ctx.px(46)), TextTransparency = 1 }):Play()
		for _, d in label:GetDescendants() do
			if d:IsA("UIStroke") then
				TweenService:Create(d, info, { Transparency = 1 }):Play()
			end
		end
		task.delay(1, function()
			floating -= 1
			label:Destroy()
		end)
	end
	local lastScore = 0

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

	local function refreshTimer()
		setText(timerLabel, "timer", Hud.formatTime(UI.Hud, Hud.elapsed(hud, env.now())))
	end

	-- Textes et cartes, PerfBudget.Hud.textHz fois par seconde : ne réécrit un texte que s'il change.
	local function refreshTexts()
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
		refreshTimer()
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
		local gain = Hud.scoreGain(lastScore, hud.score, 1e6)
		if gain then
			popGain(gain)
		end
		lastScore = hud.score
		setText(scoreTitle, "sct", ctx.t("ui.hud.score.label"))
		setText(scoreValue, "scv", ctx.number(hud.score))
		setText(comboValue, "cbv", ctx.t("ui.hud.combo.label") .. " " .. Hud.formatCombo(hud.combo))
		if hud.combo ~= lastCombo then
			if hud.combo > lastCombo and not ctx.reduceMotion() then
				comboScale.Scale = 1.25
				TweenService:Create(comboScale, TweenInfo.new(UI.Anim.Normal), { Scale = 1 }):Play()
			end
			lastCombo = hud.combo
		end
	end

	-- Boussole, à chaque image : angle de la cible par rapport au regard de la caméra. `texts` : réécrire aussi la distance.
	local function refreshCompass(texts: boolean)
		local showCompass = false
		local target, isGuide = Hud.compassTarget(hud)
		if target then
			local camera = workspace.CurrentCamera
			local character = Players.LocalPlayer.Character
			local body = character and character:FindFirstChild("HumanoidRootPart")
			if camera and body and body:IsA("BasePart") then
				local look = camera.CFrame.LookVector
				local angle = Hud.compassAngle(look.X, look.Z, body.Position.X, body.Position.Z, target.x, target.z)
				if angle then
					showCompass = true
					compassArrow.Rotation = angle - 90 -- l'icône pointe vers la droite à 0°
				end
			end
		end
		compass.Visible = showCompass
		if showCompass then
			guideLabel.Visible = isGuide
			compass.Position = if isGuide then UDim2.new(0.5, 0, 0, guideTop) else compassHome
			if isGuide and texts then
				local meters = Hud.checkpointMeters(UI.Hud, target)
				setText(guideLabel, "guide", ctx.t("ui.guide.distance.label", { name = ctx.t(env.guideNameKey), m = meters or 0 }))
			end
		end
	end

	local PERIOD = 1 / PerfBudget.Hud.textHz
	local acc = 0
	local function refresh(dt: number)
		acc += dt
		local texts = acc >= PERIOD
		if texts then
			acc = math.min(acc - PERIOD, PERIOD)
			refreshTexts()
		elseif timerLabel.Visible and (Players.LocalPlayer:GetAttribute("Ski_Quality") or 3) >= PerfBudget.Hud.chronoFrameFrom then
			refreshTimer() -- centièmes fluides en qualité haute
		end
		refreshCompass(texts)
	end

	local conn = RunService.RenderStepped:Connect(refresh)
	function view.destroy()
		conn:Disconnect()
		gui:Destroy()
	end
	function view.setVisible(v: boolean)
		gui.Enabled = v
	end
	refresh(PERIOD)
	return view
end

return HudView
