-- MissionsUI : ecran Missions « bloc-notes » (bleu a pince, onglets en bas : Quotidiennes / Hebdomadaires / Succes, croix rose).
-- Bandeau orange « Mule de mission » avec le prix en R$ ; carte de compte a rebours (minuit UTC / lundi UTC) ; puis les
-- missions du jour, de la semaine ou les succes. Dessine uniquement ce que le serveur envoie (Progress.view) : le client n'envoie que
-- l'identifiant a reclamer ; les durees affichees sont des durees restantes decomptees localement (jamais une date).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local Theme = require(WildRush:WaitForChild("Theme"))
local ShopCatalog = require(WildRush:WaitForChild("ShopCatalog"))
local Launch = require(WildRush:WaitForChild("Launch"))
local HudText = require(WildRush:WaitForChild("HudText"))
local Model = require(script.Parent:WaitForChild("MissionsModel"))
local UIImageKit = require(WildRush:WaitForChild("UIImageKit")) -- images Blender (UIImages), repli sur le dessin
local ZStack = require(WildRush:WaitForChild("ZStack")) -- croix toujours au-dessus de la feuille (ZIndex Global)
local HudLayout = require(WildRush:WaitForChild("HudLayout")) -- zone sure commune des panneaux (retour v98 S2)
local UiKit = require(script.Parent:WaitForChild("UiKit"))
local ButtonGuard = require(WildRush:WaitForChild("ButtonGuard")) -- anti-rebond de RECLAMER (IMPL-BOUTONS)

local MissionsUI = {}
MissionsUI.__index = MissionsUI

local FONT = (function()
	local ok, font = pcall(function()
		return Enum.Font[Theme.Font]
	end)
	return ok and font or Enum.Font.GothamBold
end)()
local function rgb(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end
local function styleText(obj)
	obj.Font = FONT
	obj.TextStrokeColor3 = rgb(Theme.Palette.Outline)
	obj.TextStrokeTransparency = Theme.TextStrokeTransparency
end
local function round(instance, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end
local function limit(obj, minSize, maxSize)
	local c = Instance.new("UITextSizeConstraint")
	c.MinTextSize = minSize
	c.MaxTextSize = maxSize
	c.Parent = obj
end

local PAD = rgb(Theme.UI.Panel) -- style unique des menus (refonte C2)
local PAPER = rgb(Theme.UI.Card)
local INK = rgb(Theme.UI.CardText)
local TAB_ON = rgb(Theme.Buttons.Gold.Face)
local TAB_OFF = rgb(Theme.Buttons.Blue.Face)
local PINK = rgb(Theme.Palette.Pink)
local ORANGE = rgb(Theme.Palette.Orange)
local GREEN = rgb(Theme.Buttons.Play.Face)
local GREY = rgb(Theme.Buttons.Off.Face)
local WHITE = rgb(Theme.Palette.White)
local DARK = rgb(Theme.Palette.Outline)

local function text(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.TextColor3 = props.color or INK
	l.TextScaled = true
	l.TextWrapped = true
	l.TextXAlignment = props.align or Enum.TextXAlignment.Left
	l.Text = props.text or ""
	l.Position = props.position
	l.Size = props.size
	if props.stroke then
		styleText(l)
	else
		l.Font = FONT
	end
	limit(l, Theme.MinText, math.max(props.max or 22, Theme.MinText))
	l.Parent = parent
	return l
end

local function button(parent, label, color, position, size, onClick)
	local b = Instance.new("TextButton")
	b.Text = label
	b.Position = position
	b.Size = size
	b.BackgroundColor3 = color
	b.TextColor3 = WHITE
	b.TextScaled = true
	styleText(b)
	limit(b, Theme.MinText, 24)
	b.Parent = parent
	round(b, Theme.Radius.Button)
	local edge = Instance.new("UIStroke")
	edge.Color = rgb(Theme.UI.PanelEdge)
	edge.Thickness = 2
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Parent = b
	if onClick then
		b.Activated:Connect(onClick)
	end
	return b
end

-- deps = { onClaim = fn(id), onRefresh = fn(), onClose = fn(), getCoins = fn() -> number }
function MissionsUI.new(gui, deps)
	local self = setmetatable({ deps = deps, tab = "daily", open = false, progress = nil, receivedAt = 0 }, MissionsUI)
	self.guard = ButtonGuard.new() -- RECLAMER : une demande par mission par fenetre (double clic = un seul envoi)

	-- Retour v98 S2 (capture : panneau sur la barre Roblox, rectangle gris flou en haut, mise en page brouillonne) :
	--   * panneau pose par MissionsUI:Layout (HudLayout.panel) : toujours SOUS la barre Roblox, marges egales ;
	--   * la « pince » grise (Frame PadClip a cheval sur le bord haut) est SUPPRIMEE : c'etait le rectangle gris flou ;
	--   * une seule barre de titre : « Missions » a gauche, pieces, croix a droite ; puis la liste defilante ; onglets en bas.
	local pad = Instance.new("Frame")
	pad.Name = "MissionsPad"
	pad.BackgroundColor3 = PAD
	pad.BackgroundTransparency = 0
	pad.Active = true -- un toucher sur le panneau ne traverse pas vers le bateau
	pad.Visible = false
	pad.ZIndex = 8
	pad.Parent = gui
	round(pad, Theme.Radius.Panel)
	local padEdge = Instance.new("UIStroke")
	padEdge.Color = rgb(Theme.UI.PanelEdge)
	padEdge.Thickness = Theme.Stroke.Panel
	padEdge.Parent = pad
	self.pad = pad
	self.gui = gui

	local header = Instance.new("Frame")
	header.Name = "TitleBar"
	header.BackgroundColor3 = rgb(Theme.UI.PanelDeep)
	header.BorderSizePixel = 0
	header.Parent = pad
	round(header, Theme.Radius.Card)
	self.header = header
	self.title = text(header, {
		text = "Missions",
		color = rgb(Theme.UI.TitleText),
		stroke = true,
		position = UDim2.new(0, 12, 0, 0),
		size = UDim2.new(0.5, -12, 1, 0),
		max = 34,
	})
	self.title.Name = "Title"
	self.coins = text(header, {
		text = "",
		color = rgb(Theme.Palette.GuideYellow),
		stroke = true,
		align = Enum.TextXAlignment.Right,
		position = UDim2.new(0.5, 0, 0, 0),
		size = UDim2.new(0.5, -12, 1, 0),
		max = 24,
	})
	self.coins.Name = "Coins"
	local close = button(pad, "X", PINK, UDim2.new(1, -56, 0, 6), UDim2.fromOffset(48, 48), function()
		if self.deps.onClose then
			self.deps.onClose()
		end
	end)
	close.Name = "Close"
	UIImageKit.closeImage(close)
	self.close = close
	ZStack.watch(pad)

	-- feuille (contenu defilant)
	local paper = Instance.new("Frame")
	paper.Name = "Paper"
	paper.BackgroundColor3 = PAPER
	paper.Parent = pad
	self.paper = paper
	round(paper, 10)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Content"
	scroll.Position = UDim2.new(0, 8, 0, 8)
	scroll.Size = UDim2.new(1, -16, 1, -16)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 8
	scroll.ScrollBarImageColor3 = rgb(Theme.UI.PanelEdge)
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = paper
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll
	self.scroll = scroll

	-- onglets en bas
	self.tabButtons = {}
	for i, tab in ipairs(Model.TABS) do
		local b = button(
			pad,
			tab.Label,
			TAB_OFF,
			UDim2.new(0.03 + (i - 1) * 0.33, 0, 0.87, 0),
			UDim2.new(0.31, 0, 0.1, 0),
			function()
				self.tab = tab.Id
				self:Render()
			end
		)
		b.Name = "Tab_" .. tab.Id
		self.tabButtons[tab.Id] = b
	end

	-- decompte local des durees (une fois par seconde tant que l'ecran est ouvert)
	task.spawn(function()
		while true do
			task.wait(1)
			if self.open then
				self:Tick()
			end
		end
	end)
	return self
end

-- Mise en page (HudLayout.panel) : barre de titre, feuille, onglets (si plusieurs). Rappelee a l'ouverture et au rendu.
function MissionsUI:Layout(tabsShown)
	local size = self.gui.AbsoluteSize
	local P = HudLayout.panel(size.X, size.Y, UiKit.insets(), { frac = 0.7, maxW = 780, maxH = 700 })
	UiKit.place(self.pad, P)
	local m = P.Margin
	UiKit.place(self.header, { x = m, y = P.Title.y, w = P.w - 3 * m - P.Close.w, h = P.Close.h })
	UiKit.place(self.close, P.Close)
	local tabH = (tabsShown or 1) > 1 and P.ButtonH or 0
	local bodyH = P.Body.h - (tabH > 0 and (tabH + m) or 0)
	UiKit.place(self.paper, { x = P.Body.x, y = P.Body.y, w = P.Body.w, h = bodyH })
	self.layoutInfo = { P = P, TabY = P.Body.y + bodyH + m, TabH = tabH }
	return self.layoutInfo
end

function MissionsUI:IsOpen()
	return self.open
end

function MissionsUI:Open(progress)
	self.open = true
	self.pad.Visible = true
	if progress ~= nil and progress ~= self.progress then
		self.progress = progress -- nouvelle vue du serveur : on repart d'une duree restante fraiche
		self.receivedAt = os.clock()
	end
	self:Render()
end

function MissionsUI:Close()
	self.open = false
	self.pad.Visible = false
end

-- Nouvelle vue du serveur : on repart d'une duree restante fraiche.
function MissionsUI:OnProgress(progress)
	self.progress = progress
	self.receivedAt = os.clock()
	if self.open then
		self:Render()
	end
end

function MissionsUI:Elapsed()
	return os.clock() - self.receivedAt
end

-- Mise a jour par seconde des textes de duree (sans reconstruire la liste).
function MissionsUI:Tick()
	local board = self.progress and self.progress.Board
	if not board then
		return
	end
	if self.countdownLabel then
		local textValue, left = Model.countdown(board, self:Elapsed(), self.tab)
		if textValue then
			self.countdownLabel.Text = textValue
		end
		if left and left <= 0 then
			self.receivedAt = os.clock() -- le jour / la semaine a change : on redemande la vue (renouvellement cote serveur)
			if self.deps.onRefresh then
				self.deps.onRefresh()
			end
		end
	end
end

local function purchase(productKey)
	local product = ShopCatalog.byKey(productKey)
	if not product or product.Id == nil or not ShopCatalog.ForSale then
		return -- produit pas encore branche : jamais achetable
	end
	local ok, market = pcall(function()
		return game:GetService("MarketplaceService")
	end)
	if ok and market then
		pcall(market.PromptProductPurchase, market, Players.LocalPlayer, product.Id)
	end
end

local function card(scroll, order, height, color)
	local c = Instance.new("Frame")
	c.LayoutOrder = order
	c.Size = UDim2.new(1, -12, 0, height)
	c.BackgroundColor3 = color
	c.Parent = scroll
	round(c, 12)
	return c
end

-- Bandeau orange : Mule de mission, gros bouton vert avec le prix, badge.
function MissionsUI:Banner(order, banner)
	local c = card(self.scroll, order, 84, ORANGE)
	text(c, {
		text = banner.Title,
		color = WHITE,
		stroke = true,
		position = UDim2.new(0.03, 0, 0.06, 0),
		size = UDim2.new(0.5, 0, 0.42, 0),
		max = 26,
	})
	text(c, {
		text = banner.Subtitle,
		color = WHITE,
		stroke = true,
		position = UDim2.new(0.03, 0, 0.5, 0),
		size = UDim2.new(0.5, 0, 0.42, 0),
		max = 16,
	})
	local badge = text(c, {
		text = banner.Badge,
		color = rgb(Theme.Palette.GuideYellow),
		stroke = true,
		align = Enum.TextXAlignment.Center,
		position = UDim2.new(0.55, 0, 0.1, 0),
		size = UDim2.new(0.12, 0, 0.8, 0),
		max = 28,
	})
	badge.Name = "Badge"
	local buy = button(
		c,
		banner.CanBuy and (banner.ButtonText .. "  " .. banner.PriceText) or banner.ButtonText,
		banner.CanBuy and GREEN or GREY,
		UDim2.new(0.69, 0, 0.12, 0),
		UDim2.new(0.29, 0, 0.76, 0),
		function()
			if banner.CanBuy then
				purchase(banner.ProductKey)
			end
		end
	)
	buy.Name = "MuleBuy"
	buy.AutoButtonColor = banner.CanBuy
	return c
end

function MissionsUI:Render()
	local scroll = self.scroll
	for _, child in ipairs(scroll:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	self.countdownLabel = nil
	-- onglets : Quotidiennes toujours ; Hebdomadaires et Succès seulement avec les drapeaux Launch (sortie basique : aucun)
	local shown = {}
	for _, tab in ipairs(Model.TABS) do
		if
			tab.Id == "daily"
			or (tab.Id == "weekly" and Launch.on("MISSIONS_WEEKLY"))
			or (tab.Id == "missions" and Launch.on("ACHIEVEMENTS"))
		then
			table.insert(shown, tab.Id)
		end
	end
	if not table.find(shown, self.tab) then
		self.tab = "daily"
	end
	local single = #shown == 1
	local L = self:Layout(#shown)
	local P, gap = L.P, L.P.Margin
	local tabW = math.floor((P.Body.w - gap * (#shown - 1)) / #shown)
	for id, b in pairs(self.tabButtons) do
		local i = table.find(shown, id)
		b.Visible = i ~= nil and not single
		if i then
			b.Position = UDim2.fromOffset(P.Body.x + (i - 1) * (tabW + gap), L.TabY)
			b.Size = UDim2.fromOffset(tabW, math.max(L.TabH, 48))
		end
		b.BackgroundColor3 = id == self.tab and TAB_ON or TAB_OFF
		b.TextColor3 = id == self.tab and DARK or WHITE
	end
	self.coins.Text = "PIÈCES : " .. HudText.coins(self.deps.getCoins and self.deps.getCoins() or 0)
	local progress = self.progress
	if not progress then
		text(scroll, { text = "Chargement…", position = UDim2.new(0, 0, 0, 0), size = UDim2.new(1, 0, 0, 40) })
		return
	end
	local board = progress.Board or {}
	local order = 0
	if self.tab == "daily" and Launch.on("PURCHASE_BANNERS_IN_MISSIONS") then
		order += 1
		self:Banner(order, Model.muleBanner(board))
		local offer = Model.firstRodeoOffer(board, self:Elapsed())
		if offer then
			order += 1
			self:Banner(order, {
				Title = offer.Title,
				Subtitle = offer.Subtitle,
				Badge = "7 j",
				PriceText = offer.PriceText,
				ButtonText = offer.ButtonText,
				CanBuy = offer.CanBuy,
				ProductKey = offer.ProductKey,
			})
		end
	end
	-- carte de compte a rebours (missions : delai de renouvellement ; defis : minuit UTC)
	local countdown = Model.countdown(board, self:Elapsed(), self.tab)
	if countdown then
		order += 1
		local c = card(scroll, order, 48, rgb(Theme.UI.PanelDeep))
		self.countdownLabel = text(c, {
			text = countdown,
			color = WHITE,
			stroke = true,
			position = UDim2.new(0.03, 0, 0.1, 0),
			size = UDim2.new(0.94, 0, 0.8, 0),
			max = 20,
		})
	end
	local rows = Model.rows(progress, self.tab)
	if #rows == 0 then
		order += 1
		text(scroll, {
			text = "Rien à faire pour le moment.",
			position = UDim2.new(0, 0, 0, 0),
			size = UDim2.new(1, 0, 0, 40),
		}).LayoutOrder =
			order
	end
	for _, row in ipairs(rows) do
		order += 1
		local c = card(scroll, order, 84, row.status == "claimed" and PAPER:Lerp(GREY, 0.25) or PAPER:Lerp(PAD, 0.12))
		text(c, {
			text = row.label,
			position = UDim2.new(0.03, 0, 0.06, 0),
			size = UDim2.new(0.62, 0, 0.44, 0),
			max = 24,
		})
		text(c, {
			text = row.progressText .. "   ·   " .. row.rewardText,
			position = UDim2.new(0.03, 0, 0.5, 0),
			size = UDim2.new(0.62, 0, 0.3, 0),
			max = 18,
		})
		-- barre de progression
		local bar = Instance.new("Frame")
		bar.Position = UDim2.new(0.03, 0, 1, -14)
		bar.Size = UDim2.new(0.62, 0, 0, 8)
		bar.BackgroundColor3 = DARK
		bar.BackgroundTransparency = 0.6
		bar.Parent = c
		round(bar, 3)
		local fill = Instance.new("Frame")
		fill.Size = UDim2.new(row.fraction, 0, 1, 0)
		fill.BackgroundColor3 = GREEN
		fill.Parent = bar
		round(fill, 3)
		local claim = button(
			c,
			row.buttonText,
			row.canClaim and GREEN or GREY,
			UDim2.new(0.68, 0, 0.5, -26),
			UDim2.new(0.3, 0, 0, 52),
			function()
				if
					row.canClaim
					and self.deps.onClaim
					and self.guard:try("Claim:" .. tostring(row.id), ButtonGuard.WINDOW.Claim)
				then
					self.deps.onClaim(row.id)
				end
			end
		)
		claim.AutoButtonColor = row.canClaim
	end
end

return MissionsUI
