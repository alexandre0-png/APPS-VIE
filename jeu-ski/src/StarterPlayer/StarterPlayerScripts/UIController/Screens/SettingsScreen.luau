-- Screens/SettingsScreen : volumes séparés, sensibilité caméra, assistance, réduction d'effets/mouvements, qualité 4 niveaux, langue.
-- Curseurs utilisables au pointeur/tactile (glisser) ET à la manette/clavier (boutons − / +). Les valeurs sont validées
-- par le modèle partagé (Shared/UI/Settings, via le contrôleur) puis appliquées et envoyées au serveur par le contrôleur (env.setSetting).
-- Manette : la piste d'un curseur est sélectionnable et se règle au D-pad gauche / droite ; « Par défaut » demande une confirmation inline
-- (jamais de popup) puis affiche un retour immédiat. Aucune animation ajoutée (rien à désactiver avec « réduire les effets »).
-- Au doigt, un curseur n'agit qu'après un mouvement horizontal net (Shared/UI/SliderGesture) : faire défiler la page ne règle rien.
-- « Taille du texte » reconstruit l'interface : elle n'est appliquée qu'au relâchement, et la page revient au même endroit.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local UI = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UI"))
local Locale = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Locale"))
local Settings = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("Settings"))
local SkinModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("SkinModel"))
local SliderGesture = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("SliderGesture"))
local State = require(script.Parent.Parent.State)
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local SettingsScreen = {}

local COMMIT_ON_RELEASE = { text_scale = true } -- réglages qui reconstruisent l'interface : jamais pendant que le doigt tient le curseur
local RESTORE_WINDOW = 1 -- secondes : un nouveau rendu aussi proche du précédent est une reconstruction (taille du texte, langue, rotation)
-- Endroit de la page au moment de la fermeture : ligne la plus haute encore visible et son décalage (l'échelle peut avoir changé entre-temps).
local lastPlace: { row: string, offset: number, at: number }? = nil

-- env : { setSetting(key, value), setLanguage(code), resetSettings(), replayTutorial() }
function SettingsScreen.render(container: Instance, ctx, env)
	local spec = UI.Settings.Spec
	local scroll = W.scroll(container, { name = "SettingsScroll" })
	W.padding(scroll, ctx.px(10))
	W.list(scroll, true, ctx.px(14))
	local updaters = {}
	local refreshActions
	local connections = {}
	local rowsByName: { { name: string, row: GuiObject } } = {}
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	if ctx.profile.platform == "pad" then
		W.label(ctx, scroll, { text = ctx.t("ui.settings.pad.hint"), size = 16, height = 34, order = nextOrder(), name = "PadHint" })
	end

	-- Dimensions des groupes : une carte de glace claire par groupe (titre + rangées), hauteur calculée sur les marges du kit.
	-- Téléphone en portrait : nom au-dessus, commande sur toute la largeur (à côté du nom, « − », « + » et la piste se recouvraient).
	local stacked = ctx.profile.compact and not ctx.profile.landscape
	local nameH = if stacked then ctx.px(30) else 0
	local rowH = ctx.size(54) + nameH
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
		W.label(ctx, body, { text = W.upper(titleText), style = "section", size = 24, dark = true, height = 30, order = 0, name = "GroupTitle" })
		return body
	end

	local function rowsHeight(count: number): number
		return count * rowH + math.max(0, count - 1) * rowGap
	end

	-- Téléphone (menu compact) : la zone de commande prend 70 % de la rangée pour que la piste du curseur reste utilisable.
	local labelFrac = if ctx.profile.compact then 0.3 else 0.4

	local function rowFrame(body: Frame, key: string, withIcon: boolean?): (Frame, ImageLabel?)
		local labelText = ctx.t("ui.settings." .. key .. ".label")
		local row = W.frame(body, {
			Size = UDim2.new(1, 0, 0, rowH),
			LayoutOrder = nextOrder(),
			Name = "Row",
		})
		table.insert(rowsByName, { name = key, row = row })
		local icon = nil
		local offset = 0
		if withIcon then
			local side = ctx.px(28)
			icon = W.icon(row, "icon_sound_on", {
				size = side,
				position = if stacked then UDim2.fromOffset(0, nameH / 2) else UDim2.new(0, 0, 0.5, 0),
				anchor = Vector2.new(0, 0.5),
				name = "SoundIcon",
			})
			offset = side + ctx.px(6)
		end
		W.label(ctx, row, {
			text = labelText,
			style = "bodyDark",
			position = UDim2.new(0, offset, 0, 0),
			sizeUDim = if stacked then UDim2.new(1, -(offset + ctx.px(60)), 0, nameH) else UDim2.new(labelFrac, -4 - offset, 1, 0),
			name = "Name",
		})
		return row, icon
	end

	local function controlArea(row: Frame): Frame
		if stacked then
			return W.frame(row, { Size = UDim2.new(1, 0, 1, -nameH), Position = UDim2.fromOffset(0, nameH), Name = "Control" })
		end
		return W.frame(row, { Size = UDim2.new(1 - labelFrac, 0, 1, 0), Position = UDim2.new(labelFrac, 0, 0, 0), Name = "Control" })
	end

	local function sliderRow(body: Frame, key: string)
		local s = spec[key]
		local row, soundIcon = rowFrame(body, key, string.sub(key, 1, 7) == "volume_")
		local area = controlArea(row)
		local btnW = ctx.size(48)
		local valueW = if stacked then 0 else ctx.px(56) -- empilé : la valeur est sur la ligne du nom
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
		local valueLabel = W.label(ctx, if stacked then row else area, {
			text = "",
			size = 20,
			number = true,
			dark = true,
			alignX = Enum.TextXAlignment.Right,
			sizeUDim = if stacked then UDim2.fromOffset(ctx.px(56), nameH) else UDim2.new(0, valueW, 1, 0),
			position = if stacked then UDim2.new(1, -ctx.px(56), 0, 0) else UDim2.new(1, -valueW, 0, 0),
			name = "Value",
		})
		-- Zone de capture tactile (hauteur >= cible minimale) autour de la piste visuelle.
		local hit = W.frame(area, {
			Size = UDim2.new(1, -(btnW * 2 + valueW + 16), 1, 0), -- jamais négative : la piste est bornée plus bas
			Position = UDim2.new(0, btnW + 8, 0, 0),
			Name = "SliderHit_" .. key,
			Active = true,
			Selectable = true,
		})
		-- Piste atteignable à la manette : le D-pad gauche / droite règle la valeur, la sélection reste sur la piste.
		hit.NextSelectionLeft = hit
		hit.NextSelectionRight = hit
		hit.SelectionImageObject = W.create("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
		local focusRing = W.create("UIStroke", { Color = Theme.p.gold, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Enabled = false }, hit)
		W.corner(hit, 12)
		table.insert(
			connections,
			hit.SelectionGained:Connect(function()
				focusRing.Enabled = true
			end)
		)
		table.insert(
			connections,
			hit.SelectionLost:Connect(function()
				focusRing.Enabled = false
			end)
		)
		table.insert(
			connections,
			UserInputService.InputBegan:Connect(function(input: InputObject)
				if GuiService.SelectedObject ~= hit then
					return
				end
				if input.KeyCode == Enum.KeyCode.DPadLeft then
					env.setSetting(key, State.settings[key] - s.step)
					ctx.sound("ui_click")
				elseif input.KeyCode == Enum.KeyCode.DPadRight then
					env.setSetting(key, State.settings[key] + s.step)
					ctx.sound("ui_click")
				end
			end)
		)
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
		local gesture: any = nil -- geste en cours (SliderGesture)
		local finger: InputObject? = nil -- doigt qui tient CE curseur : les autres doigts sont ignorés
		local dragStart = 0
		local preview: number? = nil -- valeur montrée pendant le geste, pas encore appliquée (COMMIT_ON_RELEASE)
		local show
		local function setFromX(x: number)
			local frac = math.clamp((x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
			local value = s.min + frac * (s.max - s.min)
			if COMMIT_ON_RELEASE[key] then
				preview = Settings.sanitizeValue(UI.Settings, key, value, State.settings[key])
				show()
			else
				env.setSetting(key, value)
			end
		end
		local function isPointer(input: InputObject): boolean
			return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
		end
		table.insert(
			connections,
			hit.InputBegan:Connect(function(input: InputObject)
				if isPointer(input) and gesture == nil then
					local touch = input.UserInputType == Enum.UserInputType.Touch
					finger = if touch then input else nil
					gesture = SliderGesture.begin(input.Position.X, input.Position.Y, touch)
					dragStart = State.settings[key]
					if gesture.state == "drag" then
						setFromX(input.Position.X)
					end
				end
			end)
		)
		table.insert(
			connections,
			UserInputService.InputChanged:Connect(function(input: InputObject)
				if gesture == nil or (if finger then input ~= finger else input.UserInputType ~= Enum.UserInputType.MouseMovement) then
					return
				end
				if SliderGesture.move(gesture, input.Position.X, input.Position.Y) then
					scroll.ScrollingEnabled = false -- le doigt règle : la page ne bouge plus sous lui
					setFromX(input.Position.X)
				end
			end)
		)
		table.insert(
			connections,
			UserInputService.InputEnded:Connect(function(input: InputObject)
				if gesture == nil or not isPointer(input) or (finger ~= nil and input ~= finger) then
					return
				end
				-- geste repris par le système ou par le défilement : ni appui, ni réglage
				local cancelled = input.UserInputState == Enum.UserInputState.Cancel
				if not cancelled and SliderGesture.finish(gesture, input.Position.X, input.Position.Y) then
					setFromX(input.Position.X)
				end
				gesture, finger = nil, nil
				scroll.ScrollingEnabled = true
				if preview ~= nil then
					local value = preview
					preview = nil
					env.setSetting(key, value)
				end
				if State.settings[key] ~= dragStart then
					ctx.sound("ui_click") -- retour sonore au relâchement du curseur
				end
			end)
		)
		show = function()
			local v = if preview ~= nil then preview else State.settings[key]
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
			-- aux bornes : bouton grisé mais toujours sélectionnable (le focus manette ne disparaît pas)
			W.setDim(minus, v <= s.min)
			W.setDim(plus, v >= s.max)
		end
		table.insert(updaters, show)
	end

	local function optionText(key: string, option: any): string
		if key == "assist" then
			return ctx.t("ui.settings.assist_" .. option .. ".btn")
		end
		return ctx.t("ui.settings.quality_" .. UI.Settings.QualityNames[option] .. ".btn")
	end

	local function choiceRow(body: Frame, key: string)
		local s = spec[key]
		local row = rowFrame(body, key)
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
		local row = rowFrame(body, key)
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

	-- Actions : « Par défaut » en deux temps, confirmation inline (pas de popup), retour d'état immédiat.
	local actions = W.frame(scroll, { Size = UDim2.new(1, 0, 0, ctx.size(52)), LayoutOrder = nextOrder(), Name = "Actions" })
	W.list(actions, false, 8)
	local statusLabel = W.label(ctx, scroll, {
		text = "",
		style = "body",
		size = 18,
		height = 30,
		order = nextOrder(),
		alignX = Enum.TextXAlignment.Center,
		name = "ActionStatus",
	})
	local asking = false
	local askToken = 0
	local replay = W.button(ctx, actions, {
		text = ctx.t("ui.settings.tutorial_replay.btn"),
		sizeUDim = UDim2.new(0.5, -4, 1, 0),
		order = 1,
		icon = "icon_help",
		name = "ReplayTutorial",
		onClick = env.replayTutorial,
	})
	local cancel = W.button(ctx, actions, {
		text = ctx.t("ui.common.cancel.btn"),
		sizeUDim = UDim2.new(0.25, -4, 1, 0),
		order = 2,
		name = "CancelDefaults",
		visible = false,
		onClick = function()
			asking = false
			askToken += 1
			statusLabel.Text = ""
			refreshActions()
		end,
	})
	local defaults
	function refreshActions()
		cancel.Visible = asking
		replay.Size = UDim2.new(if asking then 0.25 else 0.5, -4, 1, 0)
		defaults.Size = UDim2.new(0.5, -4, 1, 0)
		W.setText(defaults, if asking then ctx.t("ui.settings.reset_confirm.btn") else ctx.t("ui.common.defaults.btn"))
		if asking then
			statusLabel.Text = ctx.t("ui.settings.reset_ask.hint")
		end
	end
	defaults = W.button(ctx, actions, {
		text = ctx.t("ui.common.defaults.btn"),
		kind = "danger",
		sizeUDim = UDim2.new(0.5, -4, 1, 0),
		order = 3,
		name = "Defaults",
		onClick = function()
			if not asking then
				asking = true
				askToken += 1
				local token = askToken
				refreshActions()
				task.delay(6, function() -- la demande expire seule
					if asking and token == askToken and statusLabel.Parent then
						asking = false
						statusLabel.Text = ""
						refreshActions()
					end
				end)
				return
			end
			asking = false
			askToken += 1
			env.resetSettings()
			statusLabel.Text = ctx.t("ui.settings.reset_done.label")
			refreshActions()
			local token = askToken
			task.delay(3, function()
				if token == askToken and statusLabel.Parent then
					statusLabel.Text = ""
				end
			end)
		end,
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

	-- Reconstruction de l'interface (taille du texte, langue) : la page revient à la ligne que le joueur regardait.
	table.insert(rowsByName, { name = "_languages", row = langBox })
	table.insert(rowsByName, { name = "_actions", row = actions })
	local place = lastPlace
	lastPlace = nil
	if place and os.clock() - place.at < RESTORE_WINDOW then
		local function restore()
			for _, r in rowsByName do
				if r.name == place.row then
					local y = r.row.AbsolutePosition.Y - scroll.AbsolutePosition.Y + scroll.CanvasPosition.Y - place.offset
					scroll.CanvasPosition = Vector2.new(0, math.max(0, y))
				end
			end
		end
		restore()
		-- la hauteur du contenu (AutomaticCanvasSize) n'est connue qu'après la mise en page : la position est reposée quand elle arrive
		local canvasConn = scroll:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(restore)
		table.insert(connections, canvasConn)
		task.defer(function()
			if scroll.Parent then
				restore()
			end
		end)
		task.delay(RESTORE_WINDOW / 2, function()
			canvasConn:Disconnect() -- ensuite, la page appartient au joueur
		end)
	end

	return function()
		local top = scroll.AbsolutePosition.Y
		for _, r in rowsByName do
			local y = r.row.AbsolutePosition.Y
			if y + r.row.AbsoluteSize.Y > top + 1 then
				lastPlace = { row = r.name, offset = y - top, at = os.clock() }
				break
			end
		end
		stateConn.disconnect()
		for _, conn in connections do
			conn:Disconnect()
		end
		scroll:Destroy()
	end
end

return SettingsScreen
