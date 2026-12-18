-- UIController/TutorialView : carte de tutoriel progressive (12 étapes), courte, interactive, passable à tout moment.
-- Proposition à l'arrivée (Commencer / Passer), puis une carte par étape avec progression, indice de commande selon la
-- plateforme, « Suivant » (étapes sans action, informatives, ou délai de secours) et « Passer le tutoriel » toujours visible.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UI"))
local State = require(script.Parent:WaitForChild("State"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local W = require(script.Parent:WaitForChild("Widgets"))

local TutorialView = {}

-- tutorial : modèle (Shared/UI/Tutorial) ; env : { chooseDiscipline(d) }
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

	-- Portrait tactile : les boutons de saut et de figures de Glisse (pixels fixes, jusqu'à 222 px du bas) restent libres.
	local bottomOffset = if touch and viewport.Y > viewport.X then math.max(ctx.px(130), 232) else ctx.px(130)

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
	-- Manette : Select passe le tutoriel (B seulement pendant la proposition) (les boutons restent aussi atteignables au D-pad en mode sélection).
	local skipHint = W.label(ctx, panelBody, {
		text = ctx.t("ui.tuto.skip_pad.hint"),
		style = "caption",
		height = LINE.skip,
		order = 7,
		visible = padHint,
		name = "SkipHint",
	})

	local shown = false
	local lastFraction = -1
	local function setLayout(showProgress: boolean, showHint: boolean)
		progress.Visible = showProgress
		bar.Visible = showProgress
		hint.Visible = showHint
		local bodyH = bodyHeightFor(body.Text)
		body.Size = UDim2.new(1, 0, 0, bodyH)
		card.Size = UDim2.new(0, cardW, 0, heightFor(showProgress, showHint, bodyH))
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

	local built = nil -- signature de ce qui est affiché (évite de reconstruire les boutons chaque tick)

	local function refresh()
		if not tutorial:isVisible() then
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
		skipHint.Text = ctx.t("ui.tuto.skip_pad.hint")
		if tutorial.status == "offer" then
			local sig = "offer|" .. ctx.lang()
			progress.Text = ""
			title.Text = ctx.t("ui.tuto.offer.title")
			body.Text = ctx.t("ui.tuto.offer.body")
			hint.Text = ""
			setLayout(false, false)
			if built ~= sig then
				built = sig
				clearButtons()
				W.button(ctx, buttons, {
					text = ctx.t("ui.tuto.start.btn"),
					kind = "gold",
					sizeUDim = UDim2.new(0.5, -4, 1, 0),
					order = 1,
					name = "Start",
					onClick = function()
						tutorial:start()
					end,
				})
				W.button(ctx, buttons, {
					text = ctx.t("ui.tuto.skip.btn"),
					sizeUDim = UDim2.new(0.5, -4, 1, 0),
					order = 2,
					name = "SkipAll",
					onClick = function()
						tutorial:skip()
					end,
				})
			end
			return
		end

		local v = tutorial:view()
		local step = tutorial:step()
		progress.Text = ctx.t("ui.tuto.progress.label", { n = v.index, total = v.total }) .. (if v.info then "  ·  " .. ctx.t("ui.soon.tag") else "")
		title.Text = ctx.t(v.titleKey)
		body.Text = ctx.t(v.bodyKey)
		setLayout(true, v.hint ~= nil and not v.info)
		hint.Text = if v.hint then hintText(step) else ""
		local fraction = if v.total > 0 then v.index / v.total else 0
		if fraction ~= lastFraction then
			barCtl.set(fraction, lastFraction >= 0)
			lastFraction = fraction
		end
		local sig = string.format("%s|%s|%s", v.id, tostring(v.canContinue), ctx.lang())
		if built ~= sig then
			built = sig
			clearButtons()
			local count = 1 -- « Passer » toujours présent
			if v.id == "discipline" then
				count += 2
			end
			if v.canContinue then
				count += 1
			end
			local width = UDim2.new(1 / count, -4, 1, 0)
			local order = 0
			if v.id == "discipline" then
				for _, d in { "ski", "snowboard" } do
					order += 1
					W.button(ctx, buttons, {
						text = ctx.t("ui.discipline." .. d .. ".btn"),
						kind = "gold",
						sizeUDim = width,
						order = order,
						name = "Discipline_" .. d,
						onClick = function()
							env.chooseDiscipline(d)
						end,
					})
				end
			end
			if v.canContinue then
				order += 1
				W.button(ctx, buttons, {
					text = ctx.t("ui.common.next.btn"),
					kind = "gold",
					sizeUDim = width,
					order = order,
					name = "Next",
					onClick = function()
						tutorial:advance()
					end,
				})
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
	end

	ContextActionService:BindActionAtPriority("SkiTutorialSkip", function(_, state: Enum.UserInputState, input: InputObject)
		-- B est la prise (grab) en jeu : il ne passe le tutoriel que pendant la proposition ; Select le passe à tout moment.
		if input.KeyCode == Enum.KeyCode.ButtonB and tutorial.status ~= "offer" then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin and tutorial:isVisible() and card.Visible and Players.LocalPlayer:GetAttribute("Ski_MenuOpen") ~= true then
			ctx.sound("ui_click")
			tutorial:skip()
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonSelect, Enum.KeyCode.ButtonB)

	local view = { gui = gui }
	view.refresh = refresh
	function view.destroy()
		ContextActionService:UnbindAction("SkiTutorialSkip")
		gui:Destroy()
	end
	refresh()
	return view
end

return TutorialView
