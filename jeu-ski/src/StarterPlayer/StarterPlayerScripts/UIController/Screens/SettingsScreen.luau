-- Screens/SettingsScreen : volumes séparés, sensibilité caméra, assistance, réduction d'effets/mouvements, qualité 4 niveaux, langue.
-- Curseurs utilisables au pointeur/tactile (glisser) ET à la manette/clavier (boutons − / +). Les valeurs sont validées
-- par le modèle partagé (Shared/UI/Settings, via le contrôleur) puis appliquées et envoyées au serveur par le contrôleur (env.setSetting).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local UI = require(ReplicatedStorage.Config.UI)
local Locale = require(ReplicatedStorage.Config.Locale)
local SkinModel = require(ReplicatedStorage.Shared.UI.SkinModel)
local State = require(script.Parent.Parent.State)
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local SettingsScreen = {}

-- env : { setSetting(key, value), setLanguage(code), resetSettings(), replayTutorial() }
function SettingsScreen.render(container: Instance, ctx, env)
	local spec = UI.Settings.Spec
	local scroll = W.scroll(container, { name = "SettingsScroll" })
	W.padding(scroll, ctx.px(10))
	W.list(scroll, true, ctx.px(14))
	local updaters = {}
	local connections = {}
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	-- Dimensions des groupes : une carte de glace claire par groupe (titre + rangées), hauteur calculée sur les marges du kit.
	local rowH = ctx.size(54)
	local rowGap = ctx.px(6)
	local titleH = ctx.px(30)
	local insets = W.insets("panel_frost", 0.3 * ctx.profile.scale, 0.8)

	-- Carte de groupe : retourne le corps (liste verticale : titre puis contenu).
	local function groupCard(titleText: string, contentHeight: number): Frame
		local height = math.ceil(insets.top + insets.bottom + titleH + rowGap + contentHeight)
		local _, body = W.card(ctx, scroll, {
			sizeUDim = UDim2.new(1, 0, 0, height),
			order = nextOrder(),
			name = "Group",
		})
		W.list(body, true, rowGap)
		W.label(ctx, body, { text = titleText, size = 24, title = true, dark = true, height = 30, order = 0, name = "GroupTitle" })
		return body
	end

	local function rowsHeight(count: number): number
		return count * rowH + math.max(0, count - 1) * rowGap
	end

	-- Téléphone (menu compact) : la zone de commande prend 70 % de la rangée pour que la piste du curseur reste utilisable.
	local labelFrac = if ctx.profile.compact then 0.3 else 0.4

	local function rowFrame(body: Frame, labelText: string, withIcon: boolean?): (Frame, ImageLabel?)
		local row = W.frame(body, {
			Size = UDim2.new(1, 0, 0, rowH),
			LayoutOrder = nextOrder(),
			Name = "Row",
		})
		local icon = nil
		local offset = 0
		if withIcon then
			local side = ctx.px(28)
			icon = W.icon(row, "icon_sound_on", {
				size = side,
				position = UDim2.new(0, 0, 0.5, 0),
				anchor = Vector2.new(0, 0.5),
				name = "SoundIcon",
			})
			offset = side + ctx.px(6)
		end
		W.label(ctx, row, {
			text = labelText,
			size = 20,
			dark = true,
			bold = true,
			position = UDim2.new(0, offset, 0, 0),
			sizeUDim = UDim2.new(labelFrac, -4 - offset, 1, 0),
			name = "Name",
		})
		return row, icon
	end

	local function controlArea(row: Frame): Frame
		return W.frame(row, { Size = UDim2.new(1 - labelFrac, 0, 1, 0), Position = UDim2.new(labelFrac, 0, 0, 0), Name = "Control" })
	end

	local function sliderRow(body: Frame, key: string)
		local s = spec[key]
		local row, soundIcon = rowFrame(body, ctx.t("ui.settings." .. key .. ".label"), string.sub(key, 1, 7) == "volume_")
		local area = controlArea(row)
		local btnW = ctx.size(48)
		local valueW = ctx.px(56)
		local minus = W.button(ctx, area, {
			text = "−",
			sizeUDim = UDim2.new(0, btnW, 1, 0),
			name = "Minus",
			onClick = function()
				env.setSetting(key, State.settings[key] - s.step)
			end,
		})
		local plus = W.button(ctx, area, {
			text = "+",
			sizeUDim = UDim2.new(0, btnW, 1, 0),
			position = UDim2.new(1, -(btnW + valueW + 4), 0, 0),
			name = "Plus",
			onClick = function()
				env.setSetting(key, State.settings[key] + s.step)
			end,
		})
		local valueLabel = W.label(ctx, area, {
			text = "",
			size = 20,
			number = true,
			dark = true,
			alignX = Enum.TextXAlignment.Right,
			sizeUDim = UDim2.new(0, valueW, 1, 0),
			position = UDim2.new(1, -valueW, 0, 0),
			name = "Value",
		})
		-- Zone de capture tactile (hauteur >= cible minimale) autour de la piste visuelle.
		local hit = W.frame(area, {
			Size = UDim2.new(1, -(btnW * 2 + valueW + 16), 1, 0), -- jamais négative : la piste est bornée plus bas
			Position = UDim2.new(0, btnW + 8, 0, 0),
			Name = "SliderHit",
			Active = true,
		})
		local knobSize = math.max(ctx.px(34), 28) -- visuel ; la zone tactile est la rangée entière (SliderHit)
		local track = W.frame(hit, {
			Size = UDim2.new(1, -knobSize, 0, math.max(10, ctx.px(22))),
			Position = UDim2.new(0, knobSize / 2, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			Name = "Track",
		})
		local skinScale = 0.5 * ctx.profile.scale
		W.skin(track, "bar_track", skinScale, { z = 1, name = "TrackSkin" })
		local fill = W.skin(track, "bar_fill", skinScale, { z = 2, name = "Fill" })
		W.create("UISizeConstraint", { MinSize = Vector2.new(SkinModel.minSize(Theme.def("bar_fill") or {}, SkinModel.actualScale("bar_fill", Theme.def("bar_fill"), skinScale)), 0) }, fill)
		fill.Position = UDim2.new()
		local knob = W.icon(track, "slider_knob", {
			size = knobSize,
			anchor = Vector2.new(0.5, 0.5),
			position = UDim2.fromScale(0, 0.5),
			name = "Knob",
			z = 3,
		})
		local dragging = false
		local function setFromX(x: number)
			local frac = math.clamp((x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
			env.setSetting(key, s.min + frac * (s.max - s.min))
		end
		table.insert(
			connections,
			hit.InputBegan:Connect(function(input: InputObject)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					dragging = true
					setFromX(input.Position.X)
				end
			end)
		)
		table.insert(
			connections,
			UserInputService.InputChanged:Connect(function(input: InputObject)
				if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
					setFromX(input.Position.X)
				end
			end)
		)
		table.insert(
			connections,
			UserInputService.InputEnded:Connect(function(input: InputObject)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					dragging = false
				end
			end)
		)
		table.insert(updaters, function()
			local v = State.settings[key]
			local frac = math.clamp((v - s.min) / (s.max - s.min), 0, 1)
			fill.Visible = frac > 0.002
			fill.Size = UDim2.fromScale(frac, 1)
			knob.Position = UDim2.fromScale(frac, 0.5)
			if soundIcon then
				soundIcon.Image = Theme.image(if v <= 0.001 then "icon_sound_off" else "icon_sound_on")
			end
			if s.max <= 1 then
				valueLabel.Text = string.format("%d%%", math.floor(v * 100 + 0.5))
			else
				valueLabel.Text = string.format("%.2f", v)
			end
			minus.Active = v > s.min
			plus.Active = v < s.max
		end)
	end

	local function optionText(key: string, option: any): string
		if key == "assist" then
			return ctx.t("ui.settings.assist_" .. option .. ".btn")
		end
		return ctx.t("ui.settings.quality_" .. UI.Settings.QualityNames[option] .. ".btn")
	end

	local function choiceRow(body: Frame, key: string)
		local s = spec[key]
		local row = rowFrame(body, ctx.t("ui.settings." .. key .. ".label"))
		local area = controlArea(row)
		W.list(area, false, 4)
		local buttons = {}
		for i, option in s.options do
			buttons[i] = W.button(ctx, area, {
				text = optionText(key, option),
				sizeUDim = UDim2.new(1 / #s.options, -4, 1, 0),
				order = i,
				size = 18,
				name = "Option" .. i,
				onClick = function()
					env.setSetting(key, option)
				end,
			})
		end
		table.insert(updaters, function()
			for i, option in s.options do
				W.setVariant(buttons[i], if State.settings[key] == option then "gold" else "ice")
			end
		end)
	end

	local function toggleRow(body: Frame, key: string)
		local row = rowFrame(body, ctx.t("ui.settings." .. key .. ".label"))
		local area = controlArea(row)
		local toggleH = ctx.size(48)
		local stateLabel = W.label(ctx, area, {
			text = "",
			size = 18,
			dark = true,
			bold = true,
			alignX = Enum.TextXAlignment.Right,
			sizeUDim = UDim2.new(1, -(toggleH * 2 + 8), 1, 0),
			name = "State",
		})
		local _, toggle = W.toggle(ctx, area, {
			value = State.settings[key] == true,
			height = toggleH,
			position = UDim2.new(1, 0, 0.5, 0),
			anchor = Vector2.new(1, 0.5),
			name = "Toggle",
			onChanged = function(value: boolean)
				env.setSetting(key, value)
			end,
		})
		table.insert(updaters, function()
			local on = State.settings[key] == true
			toggle.set(on)
			stateLabel.Text = if on then ctx.t("ui.common.on.btn") else ctx.t("ui.common.off.btn")
		end)
	end

	for _, group in UI.Settings.Groups do
		local body = groupCard(ctx.t("ui.settings.group_" .. group.id .. ".title"), rowsHeight(#group.keys))
		for _, key in group.keys do
			local kind = spec[key].kind
			if kind == "slider" then
				sliderRow(body, key)
			elseif kind == "toggle" then
				toggleRow(body, key)
			else
				choiceRow(body, key)
			end
		end
	end

	-- Langue
	local langRows = math.ceil(#Locale.Languages / 3)
	local langCell = ctx.size(48)
	local langHeight = langRows * langCell + math.max(0, langRows - 1) * 6
	local langBody = groupCard(ctx.t("ui.settings.group_language.title"), langHeight)
	local langBox = W.frame(langBody, { Size = UDim2.new(1, 0, 0, langHeight), LayoutOrder = 1, Name = "Languages" })
	W.create("UIGridLayout", {
		CellSize = UDim2.new(1 / 3, -6, 0, langCell),
		CellPadding = UDim2.fromOffset(6, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, langBox)
	local langButtons = {}
	for i, code in Locale.Languages do
		langButtons[code] = W.button(ctx, langBox, {
			text = UI.LanguageNames[code] or code,
			order = i,
			name = "Lang_" .. code,
			onClick = function()
				env.setLanguage(code)
			end,
		})
	end
	table.insert(updaters, function()
		for code, btn in langButtons do
			W.setVariant(btn, if State.language == code then "gold" else "ice")
		end
	end)

	-- Actions
	local actions = W.frame(scroll, { Size = UDim2.new(1, 0, 0, ctx.size(52)), LayoutOrder = nextOrder(), Name = "Actions" })
	W.list(actions, false, 8)
	W.button(ctx, actions, {
		text = ctx.t("ui.settings.tutorial_replay.btn"),
		sizeUDim = UDim2.new(0.5, -4, 1, 0),
		order = 1,
		icon = "icon_help",
		name = "ReplayTutorial",
		onClick = env.replayTutorial,
	})
	W.button(ctx, actions, {
		text = ctx.t("ui.common.defaults.btn"),
		kind = "danger",
		sizeUDim = UDim2.new(0.5, -4, 1, 0),
		order = 2,
		name = "Defaults",
		onClick = env.resetSettings,
	})

	local function refresh()
		for _, fn in updaters do
			fn()
		end
	end
	refresh()
	local stateConn = State.changed:connect(function(kind)
		if kind == "settings" or kind == "language" or kind == "profile" then
			refresh()
		end
	end)

	return function()
		stateConn.disconnect()
		for _, conn in connections do
			conn:Disconnect()
		end
		scroll:Destroy()
	end
end

return SettingsScreen
