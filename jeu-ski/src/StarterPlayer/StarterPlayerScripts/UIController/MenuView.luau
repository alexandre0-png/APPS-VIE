-- UIController/MenuView : coque du menu principal (Jouer, Carte, Équipement, Boutique, Missions, Événements, Saison,
-- Classements, Profil, Paramètres). Un écran sans service affiche l'état « bientôt » : aucune action, aucun achat possible.
-- Navigable au pointeur, au tactile (cibles >= 56 px), au clavier et à la manette (sélection native + chaîne explicite).
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")

local UI = require(ReplicatedStorage.Config.UI)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)
local W = require(script.Parent.Widgets)
local SoonScreen = require(script.Parent.Screens.SoonScreen)

local MenuView = {}
local c = Theme.c

-- menu : modèle (Shared/UI/Menu) ; env : { renderers = { [id] = function(container, ctx) -> cleanup? }, getWalletText? }
function MenuView.build(ctx, menu, env)
	local gui = W.create("ScreenGui", {
		Name = "SkiMenu",
		ResetOnSpawn = false,
		DisplayOrder = 20,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))

	local margin = ctx.size(8)

	-- Bouton d'ouverture (toujours présent quand le menu est fermé)
	local openButton = W.button(ctx, gui, {
		text = ctx.t("ui.menu.open.btn"),
		sizeUDim = UDim2.new(0, ctx.size(120), 0, ctx.size(52)),
		position = UDim2.new(1, -margin, 0, margin),
		name = "OpenMenu",
		onClick = function()
			menu:open()
		end,
	})
	openButton.AnchorPoint = Vector2.new(1, 0)

	-- Plein écran du menu
	local overlay = W.create("CanvasGroup", {
		Name = "Overlay",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = c.Background,
		BackgroundTransparency = 0.02,
		BorderSizePixel = 0,
		GroupTransparency = 1,
		Visible = false,
		Active = true,
	}, gui)
	W.padding(overlay, margin)

	local headerH = ctx.size(56)
	local header = W.frame(overlay, { Name = "Header", Size = UDim2.new(1, 0, 0, headerH) })
	local titleLabel = W.label(ctx, header, {
		text = "",
		size = 30,
		bold = true,
		sizeUDim = UDim2.new(0.5, 0, 1, 0),
		name = "Title",
	})
	local walletLabel = W.label(ctx, header, {
		text = "",
		size = 18,
		color = c.TextDim,
		alignX = Enum.TextXAlignment.Right,
		sizeUDim = UDim2.new(0.5, -ctx.size(130), 1, 0),
		position = UDim2.new(0.5, 0, 0, 0),
		name = "Wallet",
	})
	W.button(ctx, header, {
		text = ctx.t("ui.common.close.btn"),
		sizeUDim = UDim2.new(0, ctx.size(120), 1, 0),
		position = UDim2.new(1, -ctx.size(120), 0, 0),
		name = "Close",
		onClick = function()
			menu:close()
		end,
	})

	local bodyTop = headerH + margin
	local navWidth = ctx.profile.navWidth
	local nav = W.scroll(overlay, {
		sizeUDim = UDim2.new(0, navWidth, 1, -bodyTop),
		position = UDim2.new(0, 0, 0, bodyTop),
		name = "Nav",
	})
	W.list(nav, true, ctx.profile.gap)
	local content = W.frame(overlay, {
		Name = "Content",
		Size = UDim2.new(1, -(navWidth + margin), 1, -bodyTop),
		Position = UDim2.new(0, navWidth + margin, 0, bodyTop),
		BackgroundColor3 = c.Panel,
		ClipsDescendants = true,
	})
	W.corner(content, 10)

	-- Boutons de navigation (un par écran, ordre du modèle)
	local navButtons = {}
	local navTags = {}
	local navNames = {} -- étiquettes de nom (le texte du bouton est vide : nom et « bientôt » sur deux lignes)
	for i, entry in menu:list() do
		local btn = W.button(ctx, nav, {
			text = ctx.t("ui.nav." .. entry.id .. ".btn"),
			sizeUDim = UDim2.new(1, -ctx.size(4), 0, ctx.size(64)),
			order = i,
			name = "Nav_" .. entry.id,
			size = 22,
			onClick = function()
				menu:select(entry.id)
			end,
		})
		btn.Text = ""
		navButtons[entry.id] = btn
		local nameLabel = W.label(ctx, btn, {
			text = ctx.t("ui.nav." .. entry.id .. ".btn"),
			size = 22,
			bold = true,
			color = c.Text,
			sizeUDim = UDim2.fromScale(1, 1),
			name = "NavName",
		})
		navNames[entry.id] = nameLabel
		local tag = W.label(ctx, btn, {
			text = ctx.t("ui.soon.tag"),
			size = 14,
			color = c.Focus,
			sizeUDim = UDim2.new(1, 0, 0.36, 0),
			position = UDim2.new(0, 0, 0.64, 0),
			name = "SoonTag",
		})
		navTags[entry.id] = tag
		btn.SelectionGained:Connect(function()
			menu:setFocus(entry.id)
		end)
	end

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
		if renderedStatus == "available" and renderer then
			cleanup = renderer(content, ctx)
		else
			-- Service enregistré sans écran fourni, ou service absent : « bientôt », aucune action.
			cleanup = SoonScreen.render(content, ctx, id)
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

	local fading = false
	local function refresh()
		-- Les commandes de glisse (Controls) se taisent tant que le menu est ouvert.
		Players.LocalPlayer:SetAttribute("Ski_MenuOpen", menu.isOpen)
		-- Fondu d'ouverture / fermeture (instantané si « réduire les effets »).
		if menu.isOpen ~= overlay.Visible then
			ctx.sound(if menu.isOpen then "ui_open" else "ui_close")
		end
		if menu.isOpen then
			overlay.Visible = true
			if ctx.reduceMotion() then
				overlay.GroupTransparency = 0
			else
				TweenService:Create(overlay, TweenInfo.new(UI.Anim.Fast), { GroupTransparency = 0 }):Play()
			end
		elseif overlay.Visible then
			if ctx.reduceMotion() then
				overlay.Visible = false
				clearContent()
			else
				fading = true
				local tween = TweenService:Create(overlay, TweenInfo.new(UI.Anim.Fast), { GroupTransparency = 1 })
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
			W.paint(btn, if isCurrent then c.Accent else c.PanelAlt, if isCurrent then c.AccentText else c.Text)
			navNames[id].TextColor3 = if isCurrent then c.AccentText else (if soon then c.TextDim else c.Text)
			navNames[id].Size = if soon then UDim2.new(1, 0, 0.64, 0) else UDim2.fromScale(1, 1)
			navTags[id].Visible = soon
			navTags[id].TextColor3 = if isCurrent then c.AccentText else c.Focus
		end
		titleLabel.Text = ctx.t("ui.nav." .. menu.current .. ".btn")
		walletLabel.Text = string.format("%s %d   %s %d", ctx.t("ui.profile.coins.label"), State.wallet.coins, ctx.t("ui.profile.tokens.label"), State.wallet.tokens)
		if renderedId ~= menu.current or renderedStatus ~= menu:status(menu.current) then
			renderScreen(menu.current)
		end
	end

	local walletConn = State.changed:connect(function(kind)
		if kind == "wallet" and menu.isOpen then
			walletLabel.Text = string.format("%s %d   %s %d", ctx.t("ui.profile.coins.label"), State.wallet.coins, ctx.t("ui.profile.tokens.label"), State.wallet.tokens)
		end
	end)

	local view = { gui = gui }
	menu.onChange = refresh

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
		clearContent()
		gui:Destroy()
	end

	refresh()
	return view
end

return MenuView
