-- UIController/MenuView : coque du menu principal en glace (Jouer, Carte, Équipement, Boutique, Missions, Événements, Saison,
-- Classements, Profil, Paramètres). Un écran sans service affiche l'état « bientôt » : aucune action, aucun achat possible.
-- Navigable au pointeur, au tactile (cibles >= 56 px), au clavier et à la manette (sélection native + chaîne explicite).
-- Ouverture : fondu + léger zoom (0,16 s), sans animation si « réduire les effets ».
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")

local UI = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UI"))
local State = require(script.Parent:WaitForChild("State"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local W = require(script.Parent:WaitForChild("Widgets"))
local SoonScreen = require(script.Parent.Screens.SoonScreen)

local MenuView = {}
local p = Theme.p

-- menu : modèle (Shared/UI/Menu) ; env : { renderers = { [id] = function(container, ctx) -> cleanup? } }
function MenuView.build(ctx, menu, env)
	local gui = W.create("ScreenGui", {
		Name = "SkiMenu",
		ResetOnSpawn = false,
		DisplayOrder = 20,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))

	local iconOf: { [string]: string } = {}
	for _, entry in UI.Menu.Screens do
		iconOf[entry.id] = entry.icon
	end

	local margin = ctx.px(10)

	-- Bouton d'ouverture (toujours présent quand le menu est fermé)
	local openButton = W.button(ctx, gui, {
		text = ctx.t("ui.menu.open.btn"),
		icon = "icon_menu",
		sizeUDim = UDim2.new(0, ctx.size(150), 0, ctx.size(52)),
		position = UDim2.new(1, -margin, 0, margin),
		name = "OpenMenu",
		onClick = function()
			menu:open()
		end,
	})
	openButton.AnchorPoint = Vector2.new(1, 0)

	-- Plein écran du menu : voile bleu nuit + panneau de glace
	local overlay = W.create("CanvasGroup", {
		Name = "Overlay",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = p.navy,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		GroupTransparency = 1,
		Visible = false,
		Active = true,
	}, gui)

	-- Téléphone couché : le bandeau de titre ne grossit pas avec la taille du texte, la hauteur va à l'écran affiché.
	local titleH = if ctx.profile.short then math.min(ctx.px(80), 48) else ctx.px(80)
	local titleTop = margin + math.ceil(W.titleBarOverflow(titleH))
	local panelTop = titleTop + math.floor(titleH * 0.5)
	local panel, panelBody = W.panel(ctx, overlay, {
		variant = "ice",
		name = "Window",
		position = UDim2.new(0, margin, 0, panelTop),
		sizeUDim = UDim2.new(1, -2 * margin, 1, -(panelTop + margin)),
		scale = 0.5 * ctx.profile.scale,
		inset = 0.55,
	})
	local zoom = W.create("UIScale", { Scale = 1 }, panel)

	-- Bandeau de titre (nom de l'écran courant), portefeuille à gauche, fermeture à droite.
	local titleBar, titleLabel = W.titleBar(ctx, overlay, "", {
		height = titleH,
		sizeUDim = UDim2.new(0.46, 0, 0, titleH),
		position = UDim2.new(0.5, 0, 0, titleTop),
		anchor = Vector2.new(0.5, 0),
		name = "TitleBar",
	})
	titleBar.ZIndex = 5
	W.create("UISizeConstraint", { MaxSize = Vector2.new(ctx.px(520), titleH), MinSize = Vector2.new(ctx.px(220), titleH) }, titleBar)
	for _, d in titleBar:GetDescendants() do
		-- L'ombre d'un titre (copie sœur « Shadow ») reste sous son texte : le label la recale lui-même.
		if d:IsA("GuiObject") and d.Name ~= "Shadow" then
			d.ZIndex += 4
		end
	end

	local walletH = ctx.px(50)
	local walletRoot, walletBody = W.panel(ctx, overlay, {
		variant = "dark",
		name = "Wallet",
		position = UDim2.new(0, margin * 2, 0, titleTop + math.floor((titleH - walletH) / 2)),
		sizeUDim = UDim2.new(0, ctx.px(250), 0, walletH),
		scale = 0.22 * ctx.profile.scale,
		inset = 0.7,
	})
	walletRoot.ZIndex = 6
	local walletList = W.list(walletBody, false, ctx.px(8))
	walletList.VerticalAlignment = Enum.VerticalAlignment.Center
	local iconPx = math.floor(walletH * 0.6)
	W.icon(walletBody, "icon_coin", { size = iconPx, order = 1, name = "CoinIcon" })
	local coinsLabel = W.label(ctx, walletBody, { text = "0", size = 22, number = true, sizeUDim = UDim2.new(0.4, 0, 1, 0), order = 2, name = "Coins" })
	W.icon(walletBody, "icon_star", { size = iconPx, order = 3, name = "TokenIcon" })
	local tokensLabel = W.label(ctx, walletBody, { text = "0", size = 22, number = true, sizeUDim = UDim2.new(0.3, 0, 1, 0), order = 4, name = "Tokens" })

	local closeButton = W.iconButton(ctx, overlay, {
		icon = "icon_close",
		size = ctx.size(54),
		position = UDim2.new(1, -margin * 2, 0, titleTop),
		anchor = Vector2.new(1, 0),
		name = "Close",
		onClick = function()
			menu:close()
		end,
	})
	closeButton.ZIndex = 6

	-- Corps : navigation à gauche, contenu (verre sombre) à droite. Le haut est réservé à la moitié basse du bandeau de titre.
	local top = math.floor(titleH * 0.45)
	local navWidth = ctx.profile.navWidth
	local gap = ctx.profile.gap
	local nav = W.scroll(panelBody, {
		sizeUDim = UDim2.new(0, navWidth, 1, -top),
		position = UDim2.new(0, 0, 0, top),
		name = "Nav",
	})
	nav.ClipsDescendants = false
	W.list(nav, true, ctx.px(10))
	W.create("UIPadding", { PaddingTop = UDim.new(0, ctx.px(12)), PaddingBottom = UDim.new(0, ctx.px(8)) }, nav)
	local contentRoot, content = W.panel(ctx, panelBody, {
		variant = "dark",
		name = "Content",
		sizeUDim = UDim2.new(1, -(navWidth + gap + margin), 1, -top),
		position = UDim2.new(0, navWidth + gap + margin, 0, top),
		scale = 0.35 * ctx.profile.scale,
		inset = 0.7,
	})
	content.ClipsDescendants = true
	contentRoot.ClipsDescendants = false

	-- Boutons de navigation (un par écran, ordre du modèle)
	local navButtons = {}
	local navTags = {}
	for i, entry in menu:list() do
		local btn = W.button(ctx, nav, {
			text = ctx.t("ui.nav." .. entry.id .. ".btn"),
			icon = if ctx.profile.compact and not ctx.profile.landscape then nil else iconOf[entry.id], -- liste étroite : le nom entier d'abord
			sizeUDim = UDim2.new(1, -ctx.px(8), 0, ctx.size(60)),
			order = i,
			name = "Nav_" .. entry.id,
			size = 22,
			onClick = function()
				menu:select(entry.id)
			end,
		})
		navButtons[entry.id] = btn
		local tag = W.label(ctx, btn:FindFirstChild("Content") :: Instance, {
			text = ctx.t("ui.soon.tag"),
			size = 14,
			color = p.gold,
			alignX = Enum.TextXAlignment.Center,
			sizeUDim = UDim2.new(1, 0, 0.3, 0),
			position = UDim2.new(0, 0, 0.62, 0),
			name = "SoonTag",
		})
		tag.ZIndex = 4
		navTags[entry.id] = tag
		btn.SelectionGained:Connect(function()
			menu:setFocus(entry.id)
		end)
	end

	-- Pastilles « à récupérer » (env.badges = { missions = true }) : sur le bouton Menu et sur l'entrée concernée.
	local function dot(parent: Instance): Frame
		local side = ctx.px(16)
		local d = W.frame(parent, {
			Name = "Badge",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -ctx.px(6), 0, ctx.px(4)),
			Size = UDim2.fromOffset(side, side),
			BackgroundColor3 = p.gold,
			BackgroundTransparency = 0,
			ZIndex = 8,
			Visible = false,
		})
		W.corner(d, side)
		W.stroke(d, p.navy, 2)
		return d
	end
	local openDot = dot(openButton)
	local navDots = {}
	for id, btn in navButtons do
		navDots[id] = dot(btn)
	end
	local function refreshBadges()
		local any = false
		for id, d in navDots do
			d.Visible = env.badges ~= nil and env.badges[id] == true
			any = any or d.Visible
		end
		openDot.Visible = any
	end
	refreshBadges()

	local renderedId = nil
	local renderedStatus = nil
	local cleanup = nil
	local function clearContent()
		if cleanup then
			local fn = cleanup
			cleanup = nil
			fn()
		end
	end

	local function renderScreen(id: string)
		clearContent()
		renderedId = id
		renderedStatus = menu:status(id)
		local renderer = env.renderers[id]
		-- Chaque écran est rendu dans un hôte qui apparaît en fondu (transition cohérente entre écrans ; immédiat si « réduire les effets »).
		local host = W.create("CanvasGroup", {
			Name = "ScreenHost",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			GroupTransparency = if ctx.reduceMotion() then 0 else 1,
		}, content)
		local inner
		if renderedStatus == "available" and renderer then
			inner = renderer(host, ctx)
		else
			-- Service enregistré sans écran fourni, ou service absent : « bientôt », aucune action.
			inner = SoonScreen.render(host, ctx, id)
		end
		cleanup = function()
			if inner then
				inner()
			end
			host:Destroy()
		end
		if not ctx.reduceMotion() then
			TweenService:Create(host, TweenInfo.new(UI.Anim.Fast, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { GroupTransparency = 0 }):Play()
		end
		-- chaîne de navigation manette : liste -> contenu
		local firstSelectable = nil
		for _, d in content:GetDescendants() do
			if d:IsA("GuiButton") and d.Selectable then
				firstSelectable = d
				break
			end
		end
		for _, btn in navButtons do
			btn.NextSelectionRight = firstSelectable
		end
		if firstSelectable then
			firstSelectable.NextSelectionLeft = navButtons[id]
		end
	end

	-- Compteurs du portefeuille : décompte animé vers la nouvelle valeur, avec rebond à l'arrivée (immédiat si « réduire les effets »).
	local shown = { coins = 0, tokens = 0 }
	local cancels: { () -> () } = {}
	local function setWallet(animate: boolean)
		for _, cancel in cancels do
			cancel()
		end
		cancels = {}
		local toCoins, toTokens = State.wallet.coins, State.wallet.tokens
		local fromCoins, fromTokens = if animate then shown.coins else toCoins, if animate then shown.tokens else toTokens
		shown.coins, shown.tokens = toCoins, toTokens
		table.insert(cancels, W.countTo(ctx, coinsLabel, fromCoins, toCoins, ctx.number))
		table.insert(cancels, W.countTo(ctx, tokensLabel, fromTokens, toTokens, ctx.number))
	end

	local fading = false
	local building = true -- menu déjà ouvert à la construction (taille du texte, langue) : il réapparaît tel quel, sans son ni zoom
	local function refresh()
		-- Les commandes de glisse (Controls) se taisent tant que le menu est ouvert.
		Players.LocalPlayer:SetAttribute("Ski_MenuOpen", menu.isOpen)
		-- Ouverture / fermeture : fondu + léger zoom (instantané si « réduire les effets »).
		if menu.isOpen ~= overlay.Visible and not building then
			ctx.sound(if menu.isOpen then "ui_open" else "ui_close")
		end
		local info = TweenInfo.new(UI.Anim.Open, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		if menu.isOpen then
			if not overlay.Visible then
				setWallet(false)
				if not ctx.reduceMotion() and not building then
					zoom.Scale = 0.94
				end
			end
			overlay.Visible = true
			if ctx.reduceMotion() or building then
				overlay.GroupTransparency = 0
				zoom.Scale = 1
			else
				TweenService:Create(overlay, info, { GroupTransparency = 0 }):Play()
				TweenService:Create(zoom, info, { Scale = 1 }):Play()
			end
		elseif overlay.Visible then
			if ctx.reduceMotion() then
				overlay.Visible = false
				clearContent()
			else
				fading = true
				local tween = TweenService:Create(overlay, info, { GroupTransparency = 1 })
				TweenService:Create(zoom, info, { Scale = 0.96 }):Play()
				tween.Completed:Connect(function()
					fading = false
					if not menu.isOpen then
						overlay.Visible = false
						clearContent() -- le contenu reste affiché pendant le fondu, vidé ensuite
					end
				end)
				tween:Play()
			end
		end
		openButton.Visible = not menu.isOpen
		if not menu.isOpen then
			if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(overlay) then
				GuiService.SelectedObject = nil
			end
			if not fading then
				clearContent()
			end
			renderedId = nil
			return
		end
		for id, btn in navButtons do
			local isCurrent = id == menu.current
			local soon = menu:status(id) == "soon"
			W.setVariant(btn, if isCurrent then "gold" else "ice")
			W.setDim(btn, soon and not isCurrent)
			local name = W.buttonLabel(btn)
			if name then
				name.Size = if soon then UDim2.new(name.Size.X.Scale, name.Size.X.Offset, 0.6, 0) else UDim2.new(name.Size.X.Scale, name.Size.X.Offset, 0.82, 0)
				name.Position = if soon then UDim2.new(name.Position.X.Scale, name.Position.X.Offset, 0.04, 0) else UDim2.new(name.Position.X.Scale, name.Position.X.Offset, 0.09, 0)
			end
			navTags[id].Visible = soon
		end
		W.setTitle(ctx, titleLabel, ctx.t("ui.nav." .. menu.current .. ".btn"))
		if renderedId ~= menu.current or renderedStatus ~= menu:status(menu.current) then
			renderScreen(menu.current)
		end
	end

	local walletConn = State.changed:connect(function(kind)
		if kind == "wallet" and menu.isOpen then
			setWallet(true)
		end
	end)

	local view = { gui = gui }
	view.refreshBadges = refreshBadges
	menu.onChange = refresh

	-- Manette : les écrans se redessinent (achat, équipement, filtre) en détruisant le bouton sélectionné, ce qui laisse la
	-- sélection vide. On la redonne au premier bouton du contenu (sinon à l'entrée de navigation courante), au plus 4 fois par seconde.
	local lastFocusCheck = 0
	local focusConn = RunService.Heartbeat:Connect(function()
		if not menu.isOpen or ctx.profile.platform ~= "pad" or GuiService.SelectedObject ~= nil then
			return
		end
		local now = os.clock()
		if now - lastFocusCheck < 0.25 then
			return
		end
		lastFocusCheck = now
		for _, d in content:GetDescendants() do
			if d:IsA("GuiButton") and d.Selectable and d.Visible then
				GuiService.SelectedObject = d
				return
			end
		end
		if menu.current and navButtons[menu.current] then
			GuiService.SelectedObject = navButtons[menu.current]
		end
	end)

	-- Sélection initiale à la manette quand le menu s'ouvre.
	function view.focusCurrent()
		if menu.isOpen and ctx.profile.platform == "pad" and menu.current and navButtons[menu.current] then
			GuiService.SelectedObject = navButtons[menu.current]
		end
	end

	function view.destroy()
		Players.LocalPlayer:SetAttribute("Ski_MenuOpen", false)
		menu.onChange = nil
		walletConn.disconnect()
		focusConn:Disconnect()
		for _, cancel in cancels do
			cancel()
		end
		clearContent()
		gui:Destroy()
	end

	refresh()
	building = false
	return view
end

return MenuView
