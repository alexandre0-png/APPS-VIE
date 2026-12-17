-- Screens/SettingsScreen : volumes séparés, sensibilité caméra, assistance, réduction d'effets/mouvements, qualité 4 niveaux, langue.
-- Curseurs utilisables au pointeur/tactile (glisser) ET à la manette/clavier (boutons − / +). Les valeurs sont validées
-- par le modèle partagé (Shared/UI/Settings, via le contrôleur) puis appliquées et envoyées au serveur par le contrôleur (env.setSetting).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local UI = require(ReplicatedStorage.Config.UI)
local Locale = require(ReplicatedStorage.Config.Locale)
local State = require(script.Parent.Parent.State)
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local SettingsScreen = {}
local c = Theme.c

-- env : { setSetting(key, value), setLanguage(code), resetSettings(), replayTutorial() }
function SettingsScreen.render(container: Instance, ctx, env)
	local spec = UI.Settings.Spec
	local scroll = W.scroll(container, { name = "SettingsScroll" })
	W.padding(scroll, ctx.size(10))
	W.list(scroll, true, ctx.size(8))
	local updaters = {}
	local connections = {}
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	local function groupTitle(text: string)
		W.label(ctx, scroll, { text = text, size = 24, bold = true, color = c.Accent, height = 36, order = nextOrder() })
	end

	local function rowFrame(labelText: string): Frame
		local row = W.frame(scroll, {
			Size = UDim2.new(1, 0, 0, ctx.size(54)),
			BackgroundColor3 = c.Panel,
			LayoutOrder = nextOrder(),
			Name = "Row",
		})
		W.corner(row, 8)
		W.padding(row, 6)
		W.label(ctx, row, { text = labelText, size = 20, sizeUDim = UDim2.new(0.4, -4, 1, 0), name = "Name" })
		return row
	end

	local function controlArea(row: Frame): Frame
		return W.frame(row, { Size = UDim2.new(0.6, 0, 1, 0), Position = UDim2.new(0.4, 0, 0, 0), Name = "Control" })
	end

	local function sliderRow(key: string)
		local s = spec[key]
		local row = rowFrame(ctx.t("ui.settings." .. key .. ".label"))
		local area = controlArea(row)
		local btnW = ctx.size(48)
		local valueW = ctx.size(64)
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
			bold = true,
			alignX = Enum.TextXAlignment.Right,
			sizeUDim = UDim2.new(0, valueW, 1, 0),
			position = UDim2.new(1, -valueW, 0, 0),
			name = "Value",
		})
		-- Zone de capture tactile (hauteur >= cible minimale) autour de la piste visuelle.
		local hit = W.frame(area, {
			Size = UDim2.new(1, -(btnW * 2 + valueW + 16), 1, 0),
			Position = UDim2.new(0, btnW + 8, 0, 0),
			Name = "SliderHit",
			Active = true,
		})
		local track = W.frame(hit, {
			Size = UDim2.new(1, 0, 0, math.max(10, ctx.px(14))),
			Position = UDim2.new(0, 0, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			BackgroundColor3 = c.PanelAlt,
			Name = "Track",
		})
		W.corner(track, 8)
		local fill = W.frame(track, { Size = UDim2.fromScale(0, 1), BackgroundColor3 = c.Accent, Name = "Fill" })
		W.corner(fill, 8)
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
			fill.Size = UDim2.fromScale((v - s.min) / (s.max - s.min), 1)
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

	local function choiceRow(key: string)
		local s = spec[key]
		local row = rowFrame(ctx.t("ui.settings." .. key .. ".label"))
		local area = controlArea(row)
		W.list(area, false, 4)
		local buttons = {}
		for i, option in s.options do
			buttons[i] = W.button(ctx, area, {
				text = optionText(key, option),
				sizeUDim = UDim2.new(1 / #s.options, -4, 1, 0),
				order = i,
				name = "Option" .. i,
				onClick = function()
					env.setSetting(key, option)
				end,
			})
		end
		table.insert(updaters, function()
			for i, option in s.options do
				local selected = State.settings[key] == option
				W.paint(buttons[i], if selected then c.Accent else c.PanelAlt, if selected then c.AccentText else c.Text)
			end
		end)
	end

	local function toggleRow(key: string)
		local row = rowFrame(ctx.t("ui.settings." .. key .. ".label"))
		local area = controlArea(row)
		local btn = W.button(ctx, area, {
			text = "",
			sizeUDim = UDim2.new(0, ctx.size(140), 1, 0),
			position = UDim2.new(1, -ctx.size(140), 0, 0),
			name = "Toggle",
			onClick = function()
				env.setSetting(key, not State.settings[key])
			end,
		})
		table.insert(updaters, function()
			local on = State.settings[key] == true
			W.setText(btn, if on then ctx.t("ui.common.on.btn") else ctx.t("ui.common.off.btn"))
			W.paint(btn, if on then c.Accent else c.PanelAlt, if on then c.AccentText else c.Text)
		end)
	end

	for _, group in UI.Settings.Groups do
		groupTitle(ctx.t("ui.settings.group_" .. group.id .. ".title"))
		for _, key in group.keys do
			local kind = spec[key].kind
			if kind == "slider" then
				sliderRow(key)
			elseif kind == "toggle" then
				toggleRow(key)
			else
				choiceRow(key)
			end
		end
	end

	-- Langue
	groupTitle(ctx.t("ui.settings.group_language.title"))
	local langBox = W.frame(scroll, { Size = UDim2.new(1, 0, 0, ctx.size(48) * 2 + 12), LayoutOrder = nextOrder(), Name = "Languages" })
	W.create("UIGridLayout", {
		CellSize = UDim2.new(1 / 3, -6, 0, ctx.size(48)),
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
			local selected = State.language == code
			W.paint(btn, if selected then c.Accent else c.PanelAlt, if selected then c.AccentText else c.Text)
		end
	end)

	-- Actions
	local actions = W.frame(scroll, { Size = UDim2.new(1, 0, 0, ctx.size(52)), LayoutOrder = nextOrder(), Name = "Actions" })
	W.list(actions, false, 8)
	W.button(ctx, actions, {
		text = ctx.t("ui.settings.tutorial_replay.btn"),
		sizeUDim = UDim2.new(0.5, -4, 1, 0),
		order = 1,
		name = "ReplayTutorial",
		onClick = env.replayTutorial,
	})
	W.button(ctx, actions, {
		text = ctx.t("ui.common.defaults.btn"),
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
