-- UIController/TutorialView : carte de tutoriel progressive (12 étapes), courte, interactive, passable à tout moment.
-- Proposition à l'arrivée (Commencer / Passer), puis une carte par étape avec progression, indice de commande selon la
-- plateforme, « Suivant » (étapes sans action, informatives, ou délai de secours) et « Passer le tutoriel » toujours visible.
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UI"))
local State = require(script.Parent:WaitForChild("State"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local W = require(script.Parent:WaitForChild("Widgets"))

local GlisseModules = ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Glisse")
local HudLayout = require(GlisseModules:WaitForChild("GlisseHudLayout")) :: any
local GlisseConfig = require(GlisseModules:WaitForChild("GlisseConfig")) :: any

local TracksConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Tracks"))

local TutorialView = {}

local TRY_UNLOCK = 2.5 -- s : la course n'a pas démarré (refus du serveur), le bouton revient

-- Téléphone couché : la carte centrale recouvrait « Recommencer », « Chausser » et le bouton de discipline. Bande libre entre le guide
-- (boussole) et la rangée d'actions de Glisse, à droite du chrono, à gauche des boutons Menu / Quitter. nil si l'écran n'est pas dans ce cas.
local function lowBand(ctx, w: number, h: number, topRight: number?): { x: number, y: number, w: number, h: number }?
	local L = HudLayout.compute(GlisseConfig, w, h, topRight, { touch = true })
	if not L.panel.row then
		return nil
	end
	local gap = 6
	local x = ctx.px(10) + ctx.px(210) + gap -- marge puis carte Discipline / chrono du HUD
	local right = w - ctx.size(150) - ctx.px(10) - gap -- largeur des boutons Menu / Quitter
	local bottom = math.min(L.panel.y, L.disc.y, L.grab.y) - gap
	local top = ctx.px(48)
	return { x = x, y = top, w = right - x, h = bottom - top }
end

-- tutorial : modèle (Shared/UI/Tutorial) ; env : { chooseDiscipline(d), try(trackId, mode) }
function TutorialView.build(ctx, tutorial, env)
	local gui = W.create("ScreenGui", {
		Name = "SkiTutorial",
		ResetOnSpawn = false,
		DisplayOrder = 10,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))

	local touch = ctx.profile.platform == "touch"
	-- Largeur bornée à l'écran (téléphone) ; en paysage tactile on laisse libres les coins des commandes de glisse.
	local camera = workspace.CurrentCamera
	local viewport = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	local widthShare = if touch and viewport.X > viewport.Y then 0.62 else 0.92
	local cardW = math.max(ctx.px(240), math.min(ctx.px(520), math.floor(viewport.X * widthShare)))
	local padHint = ctx.profile.platform == "pad"

	-- Hauteur de la bulle : marges du panneau de glace + contenu affiché (progression et indice absents pendant la proposition).
	local gap = math.max(2, ctx.px(4))
	local panelScale = 0.5 * ctx.profile.scale
	local insets = W.insets("panel_ice", panelScale, 0.7)
	local LINE = { progress = 22, bar = 22, title = 34, body = 60, hint = 24, skip = 20 }
	-- Hauteur du corps : au moins LINE.body, plus si le texte (allemand, portugais…) ne tient pas à la police minimale.
	local innerW = math.max(60, cardW - insets.left - insets.right)
	local function bodyHeightFor(text: string): number
		local chars = utf8.len(text) or #text
		local lines = math.ceil(chars * ctx.minFont * 0.55 / innerW)
		return math.max(ctx.px(LINE.body), math.ceil(lines * ctx.minFont * 1.25))
	end
	local function heightFor(showProgress: boolean, showHint: boolean, bodyH: number): number
		local total = insets.top + insets.bottom + ctx.px(LINE.title) + bodyH + ctx.size(48) + gap * 2
		if padHint then
			total += ctx.px(LINE.skip) + gap
		end
		if showProgress then
			total += ctx.px(LINE.progress) + ctx.px(LINE.bar) + gap * 2
		end
		if showHint then
			total += ctx.px(LINE.hint) + gap
		end
		return math.ceil(total)
	end

	-- Portrait tactile : les boutons de saut et de figures de Glisse (GlisseHudLayout : jusqu'à 186 px du bas) restent libres, comme le bouton
	-- de discipline au-dessus de la carte.
	-- Sinon : au-dessus de la carte de vitesse et de l'aide des touches (GlisseHudLayout, 34 px au-dessus de Ski_BottomInset).
	local bottomOffset = if touch and viewport.Y > viewport.X then math.max(ctx.px(130), 192) elseif touch then ctx.px(130) else math.max(ctx.px(130), ctx.px(90) + 46)

	-- CanvasGroup : permet le fondu de toute la bulle (apparition 0,16 s, sans animation si « réduire les mouvements »).
	local card = W.create("CanvasGroup", {
		Name = "Card",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 1),
		-- Bas centre au-dessus de la carte de vitesse du HUD ; les indices contextuels sont masqués pendant le tutoriel.
		Position = UDim2.new(0.5, 0, 1, -bottomOffset),
		Size = UDim2.new(0, cardW, 0, heightFor(true, true, ctx.px(LINE.body))),
		Visible = false,
	}, gui)
	local cardScale = W.create("UIScale", { Scale = 1 }, card)
	local _, panelBody = W.panel(ctx, card, { variant = "ice", name = "Panel" })
	W.list(panelBody, true, gap)

	local progress = W.label(ctx, panelBody, { text = "", style = "caption", height = LINE.progress, order = 1, name = "Progress" })
	local bar, barCtl = W.bar(ctx, panelBody, {
		value = 0,
		variant = "gold",
		sizeUDim = UDim2.new(1, 0, 0, ctx.px(LINE.bar)),
		order = 2,
		name = "ProgressBar",
	})
	local title = W.label(ctx, panelBody, { text = "", style = "heading", size = 26, height = LINE.title, order = 3, name = "Title" })
	local body = W.label(ctx, panelBody, { text = "", style = "body", size = 18, height = LINE.body, order = 4, alignY = Enum.TextYAlignment.Top, name = "Body" })
	local hint = W.label(ctx, panelBody, { text = "", style = "caption", color = Theme.p.gold, height = LINE.hint, order = 5, name = "Hint" })
	local buttons = W.frame(panelBody, { Size = UDim2.new(1, 0, 0, ctx.size(48)), LayoutOrder = 6, Name = "Buttons" })
	W.list(buttons, false, ctx.px(8))
	-- Manette : A valide le bouton principal (sélectionné quand le joueur n'a rien à faire d'autre), croix bas = « Suivant » sur une étape
	-- à action (le stick reste au personnage), Select passe. B ne fait rien ici : passer est définitif et prive de la prime.
	local skipHint = W.label(ctx, panelBody, {
		text = ctx.t("ui.tuto.skip_pad.hint"),
		style = "caption",
		height = LINE.skip,
		order = 7,
		visible = padHint,
		name = "SkipHint",
	})

	-- Présentation « bande basse » : textes à gauche, boutons à droite ; la progression passe dans le titre.
	local low = nil
	local texts: Frame? = nil
	local function buttonsWidth(): number
		return if buttons:FindFirstChild("Discipline_ski") or buttons:FindFirstChild("Try") then 212 else 140
	end
	local function applyLow()
		if not low or not texts then
			return
		end
		local bw = buttonsWidth()
		card.AnchorPoint = Vector2.zero
		card.Position = UDim2.fromOffset(low.x, low.y)
		card.Size = UDim2.fromOffset(low.w, low.h)
		progress.Visible = false
		bar.Visible = false
		texts.Size = UDim2.new(1, -bw - 8, 1, 0)
		buttons.Size = UDim2.new(0, bw, 1, 0)
		title.Size = UDim2.new(1, 0, 0, 22)
		hint.Size = UDim2.new(1, 0, 0, 17)
		-- rangées centrées dans la colonne : les deux disciplines côte à côte, puis « Suivant » et « Passer » (trois rangées débordaient)
		local list = {}
		for _, child in buttons:GetChildren() do
			if child:IsA("GuiObject") then
				table.insert(list, child)
			end
		end
		table.sort(list, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		local rows: { { GuiObject } } = {}
		if bw > 140 then
			local first = if buttons:FindFirstChild("Discipline_ski") then 2 else 1
			rows[1] = table.move(list, 1, first, 1, {})
			rows[2] = table.move(list, first + 1, #list, 1, {})
		else
			for i, b in list do
				rows[i] = { b }
			end
		end
		for i, row in rows do
			for j, b in row do
				b.Position = UDim2.new((j - 1) / #row, if j > 1 then 2 else 0, 0.5, (i - 1) * 48 - #rows * 24 + 2)
				b.Size = UDim2.new(1 / #row, if #row > 1 then -2 else 0, 0, 44)
			end
		end
		body.Size = UDim2.new(1, 0, 1, -22 - 2 - (if hint.Visible then 19 else 0))
	end
	local function measure()
		local size = gui.AbsoluteSize
		if not touch or size.X < 100 or size.Y < 100 or size.X <= size.Y then
			return
		end
		low = lowBand(ctx, size.X, size.Y, Players.LocalPlayer:GetAttribute("Ski_TopRightInset"))
		if low and not texts then
			local column = W.frame(panelBody, { Name = "Texts", LayoutOrder = 1 })
			W.list(column, true, 2)
			for _, label in { title, body, hint } do
				label.Parent = column
			end
			local row = panelBody:FindFirstChildOfClass("UIListLayout")
			if row then
				row.FillDirection = Enum.FillDirection.Horizontal
				row.Padding = UDim.new(0, 8)
			end
			local stack = buttons:FindFirstChildOfClass("UIListLayout")
			if stack then
				stack:Destroy() -- positions posées par applyLow
			end
			texts = column
		end
		applyLow()
	end

	local shown = false
	local lastFraction = -1
	local function setLayout(showProgress: boolean, showHint: boolean)
		progress.Visible = showProgress
		bar.Visible = showProgress
		hint.Visible = showHint
		local bodyH = bodyHeightFor(body.Text)
		body.Size = UDim2.new(1, 0, 0, bodyH)
		card.Size = UDim2.new(0, cardW, 0, heightFor(showProgress, showHint, bodyH))
		applyLow()
	end
	-- Largeur d'un bouton parmi `count` : côte à côte, ou dans la colonne de droite (applyLow).
	local function buttonSize(count: number): UDim2
		if low then
			return UDim2.new(1, 0, 0, 44) -- largeur posée par applyLow
		end
		return UDim2.new(1 / count, -4, 1, 0)
	end
	local function appear()
		if ctx.reduceMotion() then
			card.GroupTransparency = 0
			cardScale.Scale = 1
			return
		end
		card.GroupTransparency = 1
		cardScale.Scale = 0.94
		local info = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(card, info, { GroupTransparency = 0 }):Play()
		TweenService:Create(cardScale, info, { Scale = 1 }):Play()
	end

	local function clearButtons()
		for _, child in buttons:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local function hintText(step): string
		local controls = UI.Controls[step.hint]
		local raw = controls and controls[State.platform] or ""
		return ctx.t("ui.tuto.input.hint", { input = ctx.text:resolve(raw, ctx.lang()) })
	end

	local primary: GuiButton? = nil -- bouton principal affiché (Commencer, première discipline, Suivant)
	local wantsFocus = false -- étape sans geste à faire : la manette peut sélectionner le bouton principal
	local suppressed = false -- carte masquée (récapitulatif de descente, course, résultat)
	local localPlayer = Players.LocalPlayer
	local function dropFocus()
		if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(gui) then
			GuiService.SelectedObject = nil
		end
	end
	-- Sélection manette : jamais menu ouvert, ni en glisse (elle prendrait le stick), ni si une autre interface a déjà la sélection.
	local function updateFocus()
		if State.platform ~= "pad" then
			return
		end
		if wantsFocus and primary and card.Visible and localPlayer:GetAttribute("Ski_MenuOpen") ~= true and localPlayer:GetAttribute("Ski_Riding") ~= true then
			if GuiService.SelectedObject == nil then
				GuiService.SelectedObject = primary
			end
		else
			dropFocus()
		end
	end

	local built = nil -- signature de ce qui est affiché (évite de reconstruire les boutons chaque tick)

	local function refresh()
		if suppressed or not tutorial:isVisible() then
			dropFocus()
			primary = nil
			card.Visible = false
			shown = false
			built = nil
			return
		end
		card.Visible = true
		if not shown then
			shown = true
			appear()
		end
		if tutorial.status == "offer" then
			local sig = "offer|" .. ctx.lang()
			progress.Text = ""
			title.Text = ctx.t("ui.tuto.offer.title")
			body.Text = ctx.t("ui.tuto.offer.body")
			hint.Text = ""
			skipHint.Text = ctx.t("ui.tuto.select_pad.hint")
			wantsFocus = true
			setLayout(false, false)
			if built ~= sig then
				built = sig
				clearButtons()
				primary = W.button(ctx, buttons, {
					text = ctx.t("ui.tuto.start.btn"),
					kind = "gold",
					sizeUDim = buttonSize(2),
					order = 1,
					name = "Start",
					onClick = function()
						tutorial:start()
					end,
				})
				W.button(ctx, buttons, {
					text = ctx.t("ui.tuto.skip.btn"),
					sizeUDim = buttonSize(2),
					order = 2,
					name = "SkipAll",
					onClick = function()
						tutorial:skip()
					end,
				})
			end
			applyLow()
			updateFocus()
			return
		end

		local v = tutorial:view()
		local step = tutorial:step()
		progress.Text = ctx.t("ui.tuto.progress.label", { n = v.index, total = v.total }) .. (if v.info then "  ·  " .. ctx.t("ui.soon.tag") else "")
		-- à pied et sans geste à faire (ou choix de la discipline) : le bouton principal prend la sélection
		wantsFocus = v.id == "discipline" or not v.waitingAction
		skipHint.Text =
			ctx.t(if wantsFocus and localPlayer:GetAttribute("Ski_Riding") ~= true then "ui.tuto.select_pad.hint" elseif v.canContinue then "ui.tuto.next_pad.hint" else "ui.tuto.skip_pad.hint")
		title.Text = (if low and v.id ~= "discipline" then ("%d/%d · "):format(v.index, v.total) else "") .. ctx.t(v.titleKey)
		body.Text = ctx.t(v.bodyKey)
		setLayout(true, v.done or (v.hint ~= nil and not v.info))
		hint.Text = if v.done then ctx.t("ui.tuto.good.hint") elseif v.hint then hintText(step) else ""
		local fraction = if v.total > 0 then v.index / v.total else 0
		if fraction ~= lastFraction then
			barCtl.set(fraction, lastFraction >= 0)
			lastFraction = fraction
		end
		local sig = string.format("%s|%s|%s", v.id, tostring(v.canContinue), ctx.lang())
		if built ~= sig then
			built = sig
			clearButtons()
			primary = nil
			local count = 1 -- « Passer » toujours présent
			if v.id == "discipline" then
				count += 2
			end
			if v.canContinue then
				count += 1
			end
			if v.try then
				count += 1
			end
			local width = buttonSize(count)
			local order = 0
			local try = v.try
			if try then
				-- course proposée : même demande que l'écran Jouer ; acceptée, l'étape passe seule ; refusée, un message et rien ne bloque
				order += 1
				local track = TracksConfig.get(try.track)
				local go
				go = W.button(ctx, buttons, {
					text = ctx.t("ui.tuto.try.btn", { name = if track then ctx.t(track.nameKey) else "?" }),
					kind = "gold",
					sizeUDim = width,
					order = order,
					name = "Try",
					onClick = function()
						W.setDisabled(go, true)
						task.delay(TRY_UNLOCK, function()
							if go.Parent then
								W.setDisabled(go, false)
							end
						end)
						env.try(try.track, try.mode)
					end,
				})
				primary = go
			end
			if v.id == "discipline" then
				for _, d in { "ski", "snowboard" } do
					order += 1
					local pick = W.button(ctx, buttons, {
						text = ctx.t("ui.discipline." .. d .. ".btn"),
						kind = "gold",
						sizeUDim = buttonSize(count),
						order = order,
						name = "Discipline_" .. d,
						onClick = function()
							env.chooseDiscipline(d)
						end,
					})
					primary = primary or pick
				end
			end
			if v.canContinue then
				order += 1
				local nextButton = W.button(ctx, buttons, {
					text = ctx.t("ui.common.next.btn"),
					kind = if v.try then nil else "gold",
					sizeUDim = width,
					order = order,
					name = "Next",
					onClick = function()
						tutorial:advance()
					end,
				})
				primary = primary or nextButton
			end
			order += 1
			W.button(ctx, buttons, {
				text = ctx.t("ui.tuto.skip.btn"),
				sizeUDim = width,
				order = order,
				name = "SkipAll",
				onClick = function()
					tutorial:skip()
				end,
			})
		end
		applyLow() -- la largeur de la colonne dépend des boutons affichés
		updateFocus()
	end

	local SKIP_HOLD = 0.8 -- s de maintien de Select
	local selectHeld: any = nil
	ContextActionService:BindActionAtPriority("SkiTutorialPad", function(_, state: Enum.UserInputState, input: InputObject)
		if input.KeyCode == Enum.KeyCode.ButtonSelect and state ~= Enum.UserInputState.Begin then
			selectHeld = nil
			return Enum.ContextActionResult.Pass
		end
		if state ~= Enum.UserInputState.Begin or not card.Visible or not tutorial:isVisible() or localPlayer:GetAttribute("Ski_MenuOpen") == true then
			return Enum.ContextActionResult.Pass
		end
		if input.KeyCode == Enum.KeyCode.ButtonSelect then
			-- appui LONG : passer le tutoriel est définitif (prime perdue), un appui pour « voir » ne doit pas suffire
			local token = {}
			selectHeld = token
			task.delay(SKIP_HOLD, function()
				if selectHeld == token and tutorial:isVisible() then
					selectHeld = nil
					ctx.sound("ui_click")
					tutorial:skip()
				end
			end)
			return Enum.ContextActionResult.Sink
		end
		-- croix bas : « Suivant » quand il est proposé et que le bouton n'est pas déjà sélectionné (A le valide alors)
		if tutorial.status == "active" and tutorial:canContinue() and GuiService.SelectedObject == nil then
			ctx.sound("ui_click")
			tutorial:advance()
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonSelect, Enum.KeyCode.DPadDown)

	local connections = {
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			built = nil
			measure()
			refresh()
		end),
		Players.LocalPlayer:GetAttributeChangedSignal("Ski_TopRightInset"):Connect(measure),
		localPlayer:GetAttributeChangedSignal("Ski_MenuOpen"):Connect(updateFocus),
		localPlayer:GetAttributeChangedSignal("Ski_Riding"):Connect(function()
			refresh() -- l'indice manette et la sélection dépendent de l'état « skis aux pieds »
		end),
	}

	local view = { gui = gui }
	view.refresh = refresh
	-- Récapitulatif de descente, course ou résultat à l'écran : la carte du tutoriel s'efface, sans changer d'étape.
	function view.setSuppressed(on: boolean)
		if suppressed ~= on then
			suppressed = on
			refresh()
		end
	end
	function view.isShown(): boolean
		return card.Visible
	end
	function view.destroy()
		for _, connection in connections do
			connection:Disconnect()
		end
		dropFocus()
		ContextActionService:UnbindAction("SkiTutorialPad")
		gui:Destroy()
	end
	measure()
	refresh()
	return view
end

return TutorialView
