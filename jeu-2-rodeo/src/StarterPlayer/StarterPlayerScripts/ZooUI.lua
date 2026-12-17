-- ZooUI : interface client du zoo evolutif (PC + mobile). Dessine uniquement ce que le serveur envoie (ZooView) et
-- n'envoie que des intentions { action, identifiants, cases } sur le remote ZooAction. Aucun montant, prix ni temps
-- ne part du client : un bouton grise est un confort, le serveur revalide tout.
-- Un seul « MON ZOO ». Sortie basique (drapeau Launch ZOO_TABS_ADVANCED = false) : deux onglets, ZOO (recette a
-- encaisser, coffre, nettoyage, zones du bateau a ouvrir) et HABITATS (ameliorer). Avec le drapeau : renommage, style,
-- statistiques, decoration, CONSTRUIRE, BOUTIQUE et CALENDRIER reviennent (code inchange, seulement masque).
-- REFONTE C2 (references zoo_ref_habitat.jpg / zoo_ref_avantages.jpg ; contre-exemple zoo_notre_ecran_v80.jpg) : le zoo
-- 3D est la scene, le panneau est POSE EN BAS (HudLayout.bottomSheet) et ne la cache pas ; style unique (Theme.UI) :
-- recette a encaisser en gros, habitats en cartes, ecran « Habitat des X » (◀ ▶ dessines, « n/m domptés », revenu,
-- « Niveau n » + 9 segments hexagonaux, AMÉLIORER ou « Niveau max », Avantages, Retour brun, Jouer vert) et ecran
-- « Avantages » (Lv 9 -> Lv 1 en cartes cyan, textes de HabitatPerks).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local ZooData = require(WildRush:WaitForChild("ZooData"))
local Model = require(WildRush:WaitForChild("ZooUIModel"))
local Theme = require(WildRush:WaitForChild("Theme"))
local Strings = require(WildRush:WaitForChild("Strings"))
local Launch = require(WildRush:WaitForChild("Launch"))
local HudLayout = require(WildRush:WaitForChild("HudLayout"))
local MenuModel = require(WildRush:WaitForChild("MenuModel"))
local Variants = require(WildRush:WaitForChild("Variants"))
local HabitatPerks = require(WildRush:WaitForChild("HabitatPerks"))
local UIImageKit = require(WildRush:WaitForChild("UIImageKit")) -- images Blender (UIImages), repli sur le dessin
local VariantSeen = require(WildRush:WaitForChild("VariantSeen")) -- variantes « vues » (etiquettes NOUVEAU, D2)
local MenuKit = require(WildRush:WaitForChild("MenuKit")) -- interieur des panneaux (cartes, portraits, barres, pastilles)
local MenuSkin = require(WildRush:WaitForChild("MenuSkin")) -- identite des menus (planches, billets, ruban, tampons)
local IslandProgress = require(WildRush:WaitForChild("IslandProgress")) -- ile d'une espece (bandeau d'objectif)
local AnimalConfig = require(WildRush:WaitForChild("AnimalConfig")) -- couleur de base (portrait de repli)
local Catalog = require(WildRush:WaitForChild("Catalog")) -- rarete d'une espece (cadre et gemme du portrait)

local ZooUI = {}
ZooUI.__index = ZooUI

ZooUI.REFRESH_SECONDS = 8
ZooUI.MAP_PIXELS = 300
ZooUI.BASE_Z = 20

-- ZIndex d'un descendant du panneau : BASE_Z + nombre de parents jusqu'a la racine.
function ZooUI.zFor(instance, root)
	local depth, node = 0, instance
	while node ~= nil and node ~= root do
		depth += 1
		node = node.Parent
	end
	return ZooUI.BASE_Z + depth
end
ZooUI.MIN_INTERVAL = 0.2 -- secondes entre deux actions (le serveur ignore en dessous de 0,15 s)

-- Habillage seul (palette et police de Theme, comme WildRushClient) : aucune regle de zoo ne depend d'ici.
local FONT = (function()
	local ok, font = pcall(function()
		return Enum.Font[Theme.fontName("Body")]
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

local WHITE = rgb(Theme.Palette.White)
local UI = Theme.UI
local BG = rgb(UI.Panel) -- fond du panneau (bleu-gris, style unique des menus)
local EDGE = rgb(UI.PanelEdge) -- bord sombre
local ROW = rgb(UI.PanelDeep) -- lignes et cartes sombres
local BLUE = rgb(Theme.Buttons.Blue.Face)
local GREEN = rgb(Theme.Buttons.Play.Face)
local RED = rgb(Theme.Buttons.Red.Face)
local GREY = rgb(Theme.Buttons.Off.Face) -- etat desactive
local GOLD = rgb(UI.Coin) -- pieces, selection, curseur
local MESSAGE = rgb(Theme.Palette.GuideYellow) -- messages de retour
local GRASS = rgb(Theme.Palette.Olive) -- fond du plan du zoo
local CYAN = rgb(UI.Card) -- carte d'avantage atteinte
local CYAN_DULL = rgb(UI.CardDull) -- carte d'avantage future
local SLATE = rgb(UI.PanelDeep) -- bloc d'information de l'ecran d'habitat
local BRICK = rgb(Theme.Buttons.Back.Face) -- bouton Retour (brun)
local DARK = rgb(UI.CardText) -- texte sombre sur carte claire
local TITLE = rgb(UI.TitleText) -- titre cyan sur bandeau sombre
-- levre sombre (relief deux tons) de chaque couleur de bouton
local EDGE_OF = {
	[BLUE] = rgb(Theme.Buttons.Blue.Edge),
	[GREEN] = rgb(Theme.Buttons.Play.Edge),
	[RED] = rgb(Theme.Buttons.Red.Edge),
	[GREY] = rgb(Theme.Buttons.Off.Edge),
	[BRICK] = rgb(Theme.Buttons.Back.Edge),
}

local function round(instance, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local function label(parent, text, position, size, opts)
	opts = opts or {}
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = position
	l.Size = size
	l.Text = text
	l.TextColor3 = opts.color or WHITE
	l.TextScaled = true
	l.TextWrapped = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MinTextSize = math.max(opts.min or Theme.MinText, MenuKit.minText()) -- 16 px, 18 px sur console
	limit.MaxTextSize = math.max(opts.max or 24, limit.MinTextSize)
	limit.Parent = l
	styleText(l)
	if opts.plain then
		l.TextStrokeTransparency = 1 -- texte sombre sur fond clair : pas de contour
	end
	l.TextXAlignment = opts.align or Enum.TextXAlignment.Left
	l.Parent = parent
	return l
end

-- Bouton a relief deux tons (face + levre sombre + bord), style unique des menus ; desactive = gris.
local function button(parent, text, position, size, color, enabled, onClick)
	local b = Instance.new("TextButton")
	b.Position = position
	b.Size = size
	b.Text = text
	b.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MinTextSize = math.max(Theme.MinText, MenuKit.minText())
	limit.MaxTextSize = 26
	limit.Parent = b
	styleText(b)
	b.TextColor3 = WHITE
	local face = enabled and color or GREY
	b.BackgroundColor3 = face
	b.BorderSizePixel = 0
	b.AutoButtonColor = enabled
	b.Active = enabled == true -- Active suit l'etat (IMPL-BOUTONS) : un bouton gris n'a aucun gestionnaire
	b.Parent = parent
	round(b, Theme.Radius.Button)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = EDGE_OF[face] or EDGE
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = b
	local lip = Instance.new("Frame")
	lip.Name = "Lip"
	lip.BackgroundColor3 = EDGE_OF[face] or EDGE
	lip.BorderSizePixel = 0
	lip.Active = false
	lip.AnchorPoint = Vector2.new(0, 1)
	lip.Position = UDim2.new(0, 0, 1, 0)
	lip.Size = UDim2.new(1, 0, 0, 5)
	lip.Parent = b
	round(lip, Theme.Radius.Button)
	MenuSkin.button(b)
	if enabled and onClick then
		b.Activated:Connect(onClick)
	end
	return b
end

-- Carte (fond, bord sombre, arrondi) posee dans la liste du contenu.
local function card(parent, name, order, height, color)
	local f = Instance.new("Frame")
	f.Name = name
	f.LayoutOrder = order
	f.Size = UDim2.new(1, -12, 0, height)
	f.BackgroundColor3 = color or ROW
	f.BorderSizePixel = 0
	f.Parent = parent
	round(f, Theme.Radius.Card)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = Theme.Stroke.Card
	stroke.Color = EDGE
	stroke.Parent = f
	return f
end

-- Chevron dessine (deux barres) dans un bouton : aucune police requise (◀ ▶ de la reference).
local function chevron(parent, dir)
	if UIImageKit.arrow(parent, dir) then
		return
	end
	for i, rot in ipairs({ dir < 0 and -45 or 45, dir < 0 and 45 or -45 }) do
		local bar = Instance.new("Frame")
		bar.Name = "Chevron" .. i
		bar.BackgroundColor3 = WHITE
		bar.BorderSizePixel = 0
		bar.Active = false
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.fromScale(dir < 0 and 0.46 or 0.54, i == 1 and 0.36 or 0.6)
		bar.Size = UDim2.fromScale(0.5, 0.12)
		bar.Rotation = rot
		bar.Parent = parent
		round(bar, 3)
	end
end

-- Barre de niveau en segments hexagonaux (MenuModel.segments) : rectangle + deux losanges aux extremites.
local function segmentBar(parent, level, max)
	local bar = Instance.new("Frame")
	bar.Name = "LevelBar"
	bar.BackgroundTransparency = 1
	bar.Parent = parent
	for _, sg in ipairs(MenuModel.segments(level, max)) do
		local color = sg.Filled and rgb(UI.Segment) or rgb(UI.SegmentOff)
		local seg = Instance.new("Frame")
		seg.Name = "Seg" .. sg.Index
		seg.BackgroundColor3 = color
		seg.BorderSizePixel = 0
		seg.Position = UDim2.new(sg.X + sg.W * 0.12, 0, 0.12, 0)
		seg.Size = UDim2.new(sg.W * 0.76, 0, 0.76, 0)
		seg.Parent = bar
		for k, x in ipairs({ 0, 1 }) do
			local tip = Instance.new("Frame")
			tip.Name = k == 1 and "TipL" or "TipR"
			tip.BackgroundColor3 = color
			tip.BorderSizePixel = 0
			tip.AnchorPoint = Vector2.new(0.5, 0.5)
			tip.Position = UDim2.fromScale(x, 0.5)
			tip.Size = UDim2.fromScale(0.7071, 0.7071)
			tip.SizeConstraint = Enum.SizeConstraint.RelativeYY
			tip.Rotation = 45
			tip.Parent = seg
		end
	end
	return bar
end

-- gui : ScreenGui ; remote : RemoteEvent ZooAction ; getCoins : () -> nombre (solde affiche, fourni par Progress).
-- opts = { getZones() -> liste des zones du bateau (vue Progress), unlockZone(id) }
function ZooUI.new(gui, remote, getCoins, opts)
	local self = setmetatable({}, ZooUI)
	self.opts = opts or {}
	self.remote = remote
	self.getCoins = getCoins or function()
		return 0
	end
	self.tab = "menu"
	self.view = nil
	self.open = false
	self.detail = nil -- espece dont on affiche l'ecran « Habitat des X »
	self.detailMode = "habitat" -- "habitat" (ecran Habitat des X), "perks" (Avantages Lv 9 -> 1) ou "decor"
	self.penCard = nil -- enclos « ??? » ou parcelle libre touche dans la scene 3D (OpenPen)
	self.fresh, self.freshFor = nil, nil -- variantes nouvelles affichees sur l'ecran d'habitat de freshFor
	self.selectedUid = nil
	self.selectedItem = nil -- objet de zoo choisi pour la pose
	self.cursor = { x = 4, z = 6 }
	self.token = 0

	local root = Instance.new("Frame")
	root.Name = "ZooRoot"
	root.Position = UDim2.new(0.02, 0, 0.46, 0) -- recalcule par Layout (panneau du bas, HudLayout.bottomSheet)
	root.Size = UDim2.new(0.96, 0, 0.52, 0)
	root.BackgroundColor3 = BG
	root.BackgroundTransparency = 0.06 -- presque opaque : lisible ; la scene 3D reste visible AU-DESSUS du panneau
	root.Visible = false
	root.Active = true -- un toucher sur le panneau ne traverse jamais vers JOUER
	root.ZIndex = ZooUI.BASE_Z
	root.Parent = gui
	round(root, Theme.Radius.Panel)
	local rootStroke = Instance.new("UIStroke")
	rootStroke.Thickness = Theme.Stroke.Panel
	rootStroke.Color = EDGE
	rootStroke.Parent = root
	MenuSkin.panel(root) -- identite : planches, cadre a equerres de laiton
	self.root = root
	self.gui = gui
	-- Empilement : sous un ScreenGui en ZIndexBehavior Global, un enfant a ZIndex 1 passe DERRIERE le panneau (ZIndex 20)
	-- et le joueur ne voit qu'un rectangle noir. Chaque descendant recoit donc BASE_Z + sa profondeur (sans effet en Sibling).
	root.DescendantAdded:Connect(function(d)
		if d:IsA("GuiObject") then
			d.ZIndex = ZooUI.zFor(d, root)
		end
	end)

	self.title =
		label(root, "MON ZOO", UDim2.fromOffset(14, 8), UDim2.new(0.42, -14, 0, 40), { color = TITLE, max = 28 })
	self.title.Name = "Title"
	MenuSkin.titleRibbon(self.title) -- identite : ruban rouge sous « MON ZOO »
	-- solde : icone de piece + montant (menus interieur), a gauche de la croix
	self.coinsLabel = label(
		root,
		"",
		UDim2.new(0.42, 0, 0, 8),
		UDim2.new(0.58, -110, 0, 40),
		{ color = GOLD, align = Enum.TextXAlignment.Right, max = 26 }
	)
	self.coinsLabel.Name = "Coins"
	self.coinIcon = MenuKit.icon(root, "CoinsIcon", "piece", UI.Coin, nil, "$")
	self.coinIcon.Position = UDim2.new(1, -102, 0, 12)
	self.coinIcon.Size = UDim2.fromOffset(32, 32)
	local close = button(root, "", UDim2.new(1, -58, 0, 6), UDim2.fromOffset(50, 46), RED, true, function()
		self:Close()
	end)
	close.Name = "Close"
	for i, rot in ipairs(UIImageKit.closeImage(close) and {} or { 45, -45 }) do
		local bar = Instance.new("Frame")
		bar.Name = "Cross" .. i
		bar.BackgroundColor3 = WHITE
		bar.BorderSizePixel = 0
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.fromScale(0.5, 0.45)
		bar.Size = UDim2.fromScale(0.56, 0.13)
		bar.Rotation = rot
		bar.Parent = close
		round(bar, 3)
	end

	self.tabBar = Instance.new("Frame")
	self.tabBar.Name = "Tabs"
	self.tabBar.Position = UDim2.fromOffset(10, 56)
	self.tabBar.Size = UDim2.new(1, -20, 0, 46)
	self.tabBar.BackgroundTransparency = 1
	self.tabBar.Parent = root
	self.tabButtons = {}
	for i, tab in ipairs(Model.TABS) do
		local b = button(
			self.tabBar,
			tab.Name,
			UDim2.new((i - 1) / #Model.TABS, 2, 0, 0),
			UDim2.new(1 / #Model.TABS, -4, 1, 0),
			BLUE,
			true,
			function()
				self:SetTab(tab.Id)
			end
		)
		b.Name = "Tab_" .. tab.Id
		self.tabButtons[tab.Id] = b
	end

	self.content = Instance.new("ScrollingFrame")
	self.content.Name = "Content"
	self.content.Position = UDim2.fromOffset(10, 110)
	self.content.Size = UDim2.new(1, -20, 1, -150)
	self.content.BackgroundTransparency = 1
	self.content.BorderSizePixel = 0
	self.content.ScrollBarThickness = 8
	self.content.CanvasSize = UDim2.new(0, 0, 0, 0)
	self.content.AutomaticCanvasSize = Enum.AutomaticSize.Y
	self.content.Parent = root
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = self.content
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = self.content

	self.message = label(root, "", UDim2.new(0, 14, 1, -38), UDim2.new(1, -28, 0, 32), { color = MESSAGE })
	self.message.Name = "Message"
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if self.open then
			self:Layout()
		end
	end)

	-- Panneau d'etat (chargement / indisponible) : texte lisible et bouton « Réessayer », jamais un cadre vide.
	local stateFrame = Instance.new("Frame")
	stateFrame.Name = "State"
	stateFrame.Position = UDim2.new(0.1, 0, 0.25, 0)
	stateFrame.Size = UDim2.new(0.8, 0, 0.45, 0)
	stateFrame.BackgroundColor3 = ROW
	stateFrame.BackgroundTransparency = 0.1
	stateFrame.Visible = false
	stateFrame.Parent = root
	round(stateFrame, 12)
	self.stateFrame = stateFrame
	self.stateText = label(
		stateFrame,
		"",
		UDim2.new(0.05, 0, 0.08, 0),
		UDim2.new(0.9, 0, 0.5, 0),
		{ align = Enum.TextXAlignment.Center }
	)
	self.stateText.Name = "StateText"
	self.retryButton = button(
		stateFrame,
		"Réessayer",
		UDim2.new(0.3, 0, 0.68, 0),
		UDim2.new(0.4, 0, 0.22, 0),
		BLUE,
		true,
		function()
			self:Retry()
		end
	)
	self.retryButton.Name = "Retry"
	return self
end

function ZooUI:IsOpen()
	return self.open
end

-- Zone sure (retour v98 S2) : UiKit.insets (barre Roblox reelle) ; module charge sans attente (ZooUI peut etre charge
-- seul, sans UiKit a cote) ; repli 58 px (barre Roblox par defaut).
local function safeInsets()
	local ok, res = pcall(function()
		local mod = script.Parent and script.Parent:FindFirstChild("UiKit")
		return mod and require(mod).insets() or nil
	end)
	return (ok and type(res) == "table") and res or { top = 58 }
end

-- Panneau du bas (HudLayout.bottomSheet, pur) : la scene 3D du zoo reste visible au-dessus.
function ZooUI:Layout()
	local size = self.gui and self.gui.AbsoluteSize
	if not size then
		return
	end
	local r = HudLayout.bottomSheet(size.X, size.Y, safeInsets(), self.detail and 0.62 or 0.5) -- inset reel (v98 S2)
	self.root.Position = UDim2.fromOffset(r.x, r.y)
	self.root.Size = UDim2.fromOffset(r.w, r.h)
	self.sheetW = r.w
end

-- Largeur en pixels d'une carte de la liste (contenu = panneau - 20 px, carte = contenu - 12 px) : les cartes posent
-- leur interieur en pixels (MenuKit), jamais en proportions qui deborderaient sur un telephone.
function ZooUI:CardW()
	return math.max(220, (self.sheetW or 600) - 32)
end

-- Envoi d'une intention (le serveur valide tout).
function ZooUI:Send(request)
	local t = os.clock()
	if request.action ~= "view" and t - (self.lastSend or -1) < ZooUI.MIN_INTERVAL then
		self:SetMessage("Un instant…") -- le serveur ignore les demandes trop rapprochees : on previent au lieu de les perdre
		return false
	end
	if request.action ~= "view" then
		self.lastSend = t -- la simple consultation a l'ouverture ne doit pas bloquer le premier clic
	end
	self.remote:FireServer(request)
	return true
end

-- Secondes ecoulees depuis l'ouverture (ou la derniere tentative) sans vue recue.
function ZooUI:Waited()
	return os.clock() - (self.openedAt or os.clock())
end

-- Apres VIEW_TIMEOUT sans vue, le panneau passe de « chargement » a « indisponible » (avec Réessayer).
function ZooUI:WatchTimeout()
	local token = self.token
	task.delay(Model.VIEW_TIMEOUT + 0.05, function()
		if self.open and self.token == token and self.view == nil then
			self:Render()
		end
	end)
end

function ZooUI:Retry()
	self.view = nil
	self.openedAt = os.clock()
	self:Send({ action = "view" })
	self:Render()
	self:WatchTimeout()
end

function ZooUI:Open()
	self.open = true
	self:Layout()
	self.openedAt = os.clock()
	self:SetMessage("")
	self.root.Visible = true
	MenuKit.popIn(self.root) -- ouverture courte, echelle finale forcee
	self.token += 1
	self:Send({ action = "view" })
	self:Render()
	self:WatchTimeout()
	local token = self.token
	task.spawn(function()
		while self.open and self.token == token do
			task.wait(ZooUI.REFRESH_SECONDS)
			if self.open and self.token == token then
				self:Send({ action = "view" })
			end
		end
	end)
end

function ZooUI:Close()
	self.open = false
	self.token += 1
	self.root.Visible = false
	self.penCard = nil
	self.fresh, self.freshFor = nil, nil
end

-- ENCLOS CLIQUABLES (D1) : ouverture depuis un enclos de la scene 3D (PenSelect). info = PenPickRules.info :
--   Kind "animal" -> ecran « Habitat des X » (detail + detailMode, API exposee par la refonte C2) ; info.Fresh = variantes
--   qui etaient nouvelles (etiquettes NOUVEAU, deja marquees vues par l'appelant) ;
--   Kind "locked" / "free" -> carte simple (titre, condition de deblocage, OK) sans aucune donnee du serveur.
-- Cout reseau nul : la vue du zoo deja recue est reutilisee (aucune demande, aucun rafraichissement periodique) ; une seule
-- demande « view » si aucune vue n'a jamais ete recue. Le serveur repousse la vue apres chaque action (Ameliorer).
function ZooUI:OpenPen(info)
	if type(info) ~= "table" then
		return false
	end
	self.penCard = nil
	self.selectedItem = nil
	if info.Kind == "animal" and type(info.Species) == "string" then
		self.tab = "habitats"
		self.detail = info.Species
		self.detailMode = "habitat"
		self.fresh, self.freshFor = info.Fresh or {}, info.Species
	else
		self.penCard = info
		self.detail = nil
		self.detailMode = "habitat"
	end
	self.open = true
	self.openedAt = os.clock()
	self:SetMessage("")
	self.root.Visible = true
	self.token += 1
	if self.view == nil and self.penCard == nil then
		self:Send({ action = "view" })
		self:WatchTimeout()
	end
	self:Render()
	return true
end

-- Carte d'un enclos verrouille (« ??? » + condition, sans nom ni variante) ou d'une parcelle libre.
-- Menus interieur : medaillon (cadenas pour un enclos verrouille, maison pour une parcelle libre), titre en grand,
-- condition courte, gros bouton OK. Aucune donnee du serveur, aucune espece revelee.
function ZooUI:RenderPenCard()
	local info = self.penCard
	self.title.Text = "HABITAT"
	local W = self:CardW()
	local box = card(self.content, "PenCard", 1, 168, SLATE)
	local disc = MenuKit.shape(box, "PenBadge", ROW, { x = 14, y = 14, w = 72, h = 72 }, 999)
	MenuKit.stroke(disc, 3, EDGE)
	if info.Kind == "locked" then
		MenuKit.lock(disc, "PenIcon", { x = 16, y = 14, w = 40, h = 44 })
	else
		MenuKit.icon(disc, "PenIcon", "zoo_maison", UI.Card, { x = 12, y = 12, w = 48, h = 48 }, "+")
	end
	local sz = MenuKit.sizes()
	local t = label(
		box,
		tostring(info.Title or "?"),
		UDim2.fromOffset(100, 14),
		UDim2.fromOffset(math.max(80, W - 114), 44),
		{ color = TITLE, max = sz.Value }
	)
	t.Name = "PenTitle"
	local text = label(
		box,
		table.concat(type(info.Lines) == "table" and info.Lines or {}, "\n"),
		UDim2.fromOffset(100, 62),
		UDim2.fromOffset(math.max(80, W - 114), 92),
		{ max = 22 }
	)
	text.Name = "PenText"
	text.TextYAlignment = Enum.TextYAlignment.Top
	local ok = button(self.content, "OK", UDim2.new(), UDim2.new(1, -12, 0, 60), BLUE, true, function()
		self:Close()
	end)
	ok.Name = "PenOk"
	ok.LayoutOrder = 2
end

function ZooUI:SetTab(id)
	self.tab = id
	self.penCard = nil
	self.detail = nil
	self.detailMode = "habitat"
	self.selectedItem = nil
	self:SetMessage("")
	self:Render()
end

function ZooUI:SetMessage(text)
	self.message.Text = text or ""
end

-- Reponse du serveur a une action.
function ZooUI:OnResult(res)
	if res and res.Action == "rename" and res.Ok then
		self.nameDraft = nil
	end
	self:SetMessage(Model.resultText(res))
end

-- Nouvelle vue du serveur.
function ZooUI:OnView(view)
	self.view = view
	if self.selectedUid and not self:FindItem(self.selectedUid) then
		self.selectedUid = nil
	end
	if self.selectedItem then
		local still = false
		for _, p in ipairs(Model.placeable(view)) do
			if p.Id == self.selectedItem then
				still = true
			end
		end
		if not still then
			self.selectedItem = nil
		end
	end
	if self.open then
		self:Render()
	end
end

function ZooUI:FindItem(uid)
	for _, item in ipairs(self.view and self.view.Layout and self.view.Layout.Items or {}) do
		if item.uid == uid then
			return item
		end
	end
	return nil
end

-- LIGNES ---------------------------------------------------------------------------------------------------

function ZooUI:Clear()
	for _, child in ipairs(self.content:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

-- Ligne de texte avec jusqu'a trois boutons : buttons = { { text, enabled, onClick, color? } }.
function ZooUI:Row(order, text, buttons, height)
	local row = Instance.new("Frame")
	row.Name = "Row" .. order
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -12, 0, height or 56)
	row.BackgroundColor3 = ROW
	row.BorderSizePixel = 0
	row.Parent = self.content
	round(row, Theme.Radius.Card)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = Theme.Stroke.Card
	stroke.Color = EDGE
	stroke.Parent = row
	local count = buttons and #buttons or 0
	local per = count == 1 and 0.34 or 0.22 -- un seul bouton : plus large (texte lisible sur telephone)
	local textWidth = count == 0 and 0.96 or (0.96 - per * count)
	label(row, text, UDim2.new(0.02, 0, 0, 0), UDim2.new(textWidth, 0, 1, 0))
	for i, b in ipairs(buttons or {}) do
		button(
			row,
			b.text,
			UDim2.new(0.98 - per * (count - i + 1), 0, 0.12, 0),
			UDim2.new(per - 0.02, 0, 0.76, 0),
			b.color or BLUE,
			b.enabled,
			b.onClick
		)
	end
	return row
end

function ZooUI:Render()
	-- pas de reconstruction pendant la saisie du nom : elle detruirait la boite et fermerait le clavier
	local typing = self.content:FindFirstChild("NameBox", true)
	if self.tab == "menu" and typing and typing:IsFocused() then
		return
	end
	local scroll = self.content.CanvasPosition -- le defilement et l'appui en cours survivent au rafraichissement
	self:RenderNow()
	if scroll then
		self.content.CanvasPosition = scroll
	end
end

-- Onglets visibles : ZOO et HABITATS ; les autres seulement avec le drapeau ZOO_TABS_ADVANCED (relu a chaque rendu).
function ZooUI.visibleTabs()
	local out = {}
	for _, tab in ipairs(Model.TABS) do
		if Launch.on("ZOO_TABS_ADVANCED") or tab.Id == "menu" or tab.Id == "habitats" then
			table.insert(out, tab)
		end
	end
	return out
end

function ZooUI:RenderNow()
	self.coinsLabel.Text = Model.number(self.getCoins())
	local tabs = ZooUI.visibleTabs()
	local shown = {}
	for i, tab in ipairs(tabs) do
		shown[tab.Id] = true
		local b = self.tabButtons[tab.Id]
		b.Position = UDim2.new((i - 1) / #tabs, 2, 0, 0)
		b.Size = UDim2.new(1 / #tabs, -4, 1, 0)
	end
	if not shown[self.tab] then
		self.tab = "menu"
	end
	for id, b in pairs(self.tabButtons) do
		b.Visible = shown[id] == true
		local color = id == self.tab and GOLD or BLUE
		b.BackgroundColor3 = color
		local lip = b:FindFirstChild("Lip")
		if lip then
			lip.BackgroundColor3 = id == self.tab and rgb(Theme.Buttons.Gold.Edge) or EDGE_OF[BLUE]
		end
	end
	self:Layout()
	self:Clear()
	if self.penCard then
		self.tabBar.Visible = false
		self.content.Visible = true
		self.stateFrame.Visible = false
		self:RenderPenCard()
		return
	end
	local state = Model.panelState(self.view, self:Waited())
	local ready = state.Kind == "ready"
	self.tabBar.Visible = ready
	self.content.Visible = ready
	self.stateFrame.Visible = not ready
	if not ready then
		self.title.Text = state.Title
		self.stateText.Text = state.Text
		self.retryButton.Visible = state.CanRetry
		return
	end
	if state.Banner then
		self:Row(-1, state.Banner, nil, 30)
	end
	if self.tab == "menu" then
		self:RenderMenu()
	elseif self.tab == "habitats" then
		if self.detail and self.detailMode == "decor" and Launch.on("ZOO_TABS_ADVANCED") then
			self:RenderDecor()
		elseif self.detail and self.detailMode == "perks" then
			self:RenderPerks()
		elseif self.detail then
			self:RenderHabitat()
		else
			self:RenderHabitats()
		end
	elseif self.tab == "build" then
		self:RenderBuild()
	elseif self.tab == "shop" then
		self:RenderShop()
	elseif self.tab == "calendar" then
		self:RenderCalendar()
	end
end

-- ONGLET ZOO ---------------------------------------------------------------------------------------------

-- Bandeau des jetons d'amelioration (P3) en tete du zoo (onglets Zoo et Habitats) : icone et « n jetons
-- d'amelioration (jusqu'au niveau 4) ». Rien sans jeton. Retour : dernier ordre utilise.
function ZooUI:TokenBand(order)
	local band = Model.tokenBand(self.view)
	if not band then
		return order
	end
	order += 1
	local W = self:CardW()
	local f = card(self.content, "TokenBand", order, 64, ROW)
	MenuKit.picto(f, "TokenIcon", "jeton_amelioration", UI.Coin, { x = 10, y = 12, w = 40, h = 40 }, "J")
	local t = label(f, band.Text, UDim2.fromOffset(58, 4), UDim2.fromOffset(W - 68, 56), { color = GOLD, max = 20 })
	t.Name = "TokenText"
	return order
end

function ZooUI:RenderMenu()
	self.title.Text = "MON ZOO"
	local m = Model.menu(self.view)
	local id = Model.identity(self.view)
	local order = 0
	local advanced = Launch.on("ZOO_TABS_ADVANCED")
	if m.ReturnMessage then
		order += 1
		self:Row(order, m.ReturnMessage, {})
	end
	order = self:TokenBand(order)
	-- recette a encaisser EN GROS : grande piece, « Recette du zoo » (petit), montant (grand), ENCAISSER (gros bouton
	-- vert) avec la pastille « PRÊT » quand il y a quelque chose a encaisser (menus interieur)
	order += 1
	local W = self:CardW()
	local bw = math.clamp(math.floor(W * 0.38), 120, 220)
	local stacked = W - 80 - bw - 20 < 150 -- telephone : ENCAISSER passe sous le montant, sur toute la largeur
	local tw = stacked and (W - 90) or math.max(80, W - 80 - bw - 20)
	local cash = card(self.content, "Cash", order, stacked and 164 or 100, ROW)
	local coin = MenuKit.icon(cash, "CoinIcon", "piece", UI.Coin, { x = 10, y = 18, w = 60, h = 60 }, "$")
	coin.Active = false
	label(cash, "Recette du zoo", UDim2.fromOffset(80, 8), UDim2.fromOffset(tw, 26), { color = TITLE, max = 20 })
	local amount = label(
		cash,
		Model.number(m.Cash) .. " pièces",
		UDim2.fromOffset(80, 36),
		UDim2.fromOffset(tw, 52),
		{ color = GOLD, max = 44, min = 22 }
	)
	amount.Name = "CashAmount"
	local bx, by = W - bw - 10, m.CanCollect and 30 or 18
	if stacked then
		bw, bx, by = W - 20 - (m.CanCollect and 100 or 0), 10, 94
	end
	local collect = button(
		cash,
		"ENCAISSER",
		UDim2.fromOffset(bx, by),
		UDim2.fromOffset(bw, 60),
		GREEN,
		m.CanCollect,
		function()
			self:Send({ action = "collect" })
		end
	)
	collect.Name = "Collect"
	if m.CanCollect then
		local pr = stacked and { x = W - 100, y = by + 18, w = 90, h = 24 }
			or { x = bx + math.floor((bw - 90) / 2), y = 4, w = 90, h = 24 }
		MenuKit.pill(cash, "CollectReady", "ready", pr)
	end
	-- habitats en cartes (toucher = ecran « Habitat des X »)
	order = self:RenderHabitatCards(order, false)
	order = self:RenderZones(order)
	if not advanced then
		return
	end
	-- identite : nom (saisie + renommage valide cote serveur) et theme general
	order += 1
	local nameRow = self:Row(
		order,
		"Nom : "
			.. id.Name
			.. string.format(
				" (renommage%s restant%s : %d)",
				id.Credits > 1 and "s" or "",
				id.Credits > 1 and "s" or "",
				id.Credits
			),
		nil,
		56
	)
	local box = Instance.new("TextBox")
	box.Name = "NameBox"
	box.Position = UDim2.new(0.5, 0, 0.12, 0)
	box.Size = UDim2.new(0.28, 0, 0.76, 0)
	box.PlaceholderText = "Nouveau nom (1-20)"
	box.Text = self.nameDraft or "" -- le brouillon survit aux rafraichissements (Clear detruit la boite)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		self.nameDraft = box.Text
	end)
	box.ClearTextOnFocus = false
	box.TextScaled = true
	box.Font = FONT
	box.TextColor3 = WHITE
	box.BackgroundColor3 = BG
	box.Parent = nameRow
	round(box, 8)
	button(nameRow, "RENOMMER", UDim2.new(0.8, 0, 0.12, 0), UDim2.new(0.18, 0, 0.76, 0), GREEN, true, function()
		self:Send({ action = "rename", name = box.Text })
	end)
	order += 1
	self:Row(order, "Style du zoo : " .. id.ThemeName, {
		{
			text = "CHANGER",
			enabled = id.NextTheme ~= nil,
			onClick = function()
				self:Send({ action = "setTheme", style = id.NextTheme })
			end,
		},
	}, 44)
	for _, line in ipairs(m.Lines) do
		order += 1
		self:Row(order, string.format("%s : %s", line[1], line[2]), nil, 40)
	end
	-- mini-graphique : revenus des 7 derniers jours
	order += 1
	local chart = Instance.new("Frame")
	chart.Name = "Chart7"
	chart.LayoutOrder = order
	chart.Size = UDim2.new(1, -12, 0, 90)
	chart.BackgroundColor3 = ROW
	chart.Parent = self.content
	round(chart, 10)
	label(chart, "Revenus : 7 derniers jours", UDim2.new(0.02, 0, 0, 0), UDim2.new(0.96, 0, 0.25, 0))
	for i, ratio in ipairs(m.Bars) do
		local bar = Instance.new("Frame")
		bar.Name = "Bar" .. i
		local h = math.max(0.03, ratio) * 0.62
		bar.Size = UDim2.new(0.1, 0, h, 0)
		bar.Position = UDim2.new(0.04 + (i - 1) * 0.13, 0, 0.95 - h, 0)
		bar.BackgroundColor3 = GREEN
		bar.Parent = chart
	end
	order += 1
	self:Row(
		order,
		string.format("Réserve hors ligne (niv. %d) : %s au plus", m.Chest, Model.duration(m.OfflineCap)),
		m.ChestNextCost
				and {
					{
						text = m.ChestLocked and ("Verrouillé : " .. (m.ChestIsland or ""))
							or ("AMÉLIORER " .. Model.number(m.ChestNextCost)),
						enabled = not m.ChestLocked,
						onClick = function()
							self:Send({ action = "chestUpgrade" })
						end,
						color = GREEN,
					},
				}
			or {}
	)
	order += 1
	self:Row(order, string.format("Nettoyer le zoo (%s pièces)", Model.number(m.CleanCost)), {
		{
			text = "NETTOYER",
			enabled = m.CanClean and self.getCoins() >= m.CleanCost,
			onClick = function()
				self:Send({ action = "clean" })
			end,
		},
	})
end

-- Zones du bateau (vue Progress du serveur) : ouvrir une zone passe par ici (un seul « MON ZOO »).
-- Les zones « bientôt » ne s'affichent qu'avec le drapeau Launch SOON_ITEMS.
-- Menus interieur : carte par zone (icone carte, nom, etat en pastille) ; zone fermee : cadenas + condition en une
-- ligne ; zone a ouvrir : bouton vert OUVRIR avec son cout en pieces.
function ZooUI:RenderZones(order)
	local zones = self.opts.getZones and self.opts.getZones()
	if type(zones) ~= "table" then
		return order
	end
	local W = self:CardW()
	for _, zone in ipairs(zones) do
		if zone.Soon and not Launch.on("SOON_ITEMS") then
			continue
		end
		order += 1
		local row = card(self.content, "Zone_" .. tostring(zone.Id), order, 72, ROW)
		MenuKit.icon(row, "ZoneIcon", "carte", Theme.Palette.Olive, { x = 10, y = 12, w = 48, h = 48 }, "Z")
		local bw = zone.CanUnlock and math.clamp(math.floor(W * 0.34), 110, 190) or 0
		local textW = math.max(60, W - 72 - (bw > 0 and bw + 12 or 10))
		local name = MenuKit.line(row, "ZoneName", "Île " .. tostring(zone.Name), 20, TITLE)
		MenuKit.place(name, { x = 68, y = 8, w = textW, h = 28 })
		if zone.Unlocked then
			MenuKit.pill(row, "ZoneState", "ready", { x = 68, y = 38, w = math.min(textW, 110), h = 24 }, "OUVERTE")
		elseif zone.CanUnlock then
			local b = button(
				row,
				"OUVRIR " .. Model.number(zone.Cost or 0),
				UDim2.fromOffset(W - bw - 10, 12),
				UDim2.fromOffset(bw, 48),
				GREEN,
				true,
				function()
					if self.opts.unlockZone then
						self.opts.unlockZone(zone.Id)
					end
				end
			)
			b.Name = "Unlock"
			MenuKit.pill(row, "ZoneState", "can", { x = 68, y = 38, w = math.min(textW, 110), h = 24 })
		else
			MenuKit.lockLine(row, "ZoneLock", tostring(zone.Label or "fermée"), { x = 68, y = 38, w = textW, h = 26 })
		end
	end
	return order
end

-- ONGLET HABITATS ----------------------------------------------------------------------------------------

function ZooUI:RenderHabitats()
	self.title.Text = "HABITATS"
	self.fresh, self.freshFor = nil, nil -- liste des habitats : la prochaine ouverture d'un habitat relit les nouveautes
	local order = self:RenderHabitatCards(self:TokenBand(0), true)
	-- consigne courte adaptee a l'appareil (souris, toucher, manette) sous la liste
	if Model.habitats(self.view, self.getCoins())[1] then
		local hint = label(
			self.content,
			MenuKit.hint("Open") .. " pour voir son habitat",
			UDim2.new(),
			UDim2.new(1, -12, 0, 28),
			{
				color = rgb(UI.TextMuted),
				align = Enum.TextXAlignment.Center,
				max = 18,
			}
		)
		hint.Name = "Hint"
		hint.LayoutOrder = order + 1
	end
end

-- Portrait de l'espece d'un habitat (image UIImages.Species, sinon couleur de base du catalogue et initiale).
local function habitatPortrait(parent, name, speciesId, r)
	local cfg = AnimalConfig.Animals[speciesId]
	local name1 = Model.speciesName(speciesId)
	return MenuKit.portrait(parent, name, speciesId, r, {
		color = cfg and cfg.Color or nil,
		initial = type(name1) == "string" and string.sub(name1, 1, 1) or nil,
	})
end

-- Rarete de l'espece (Catalog) : Common .. Legendary.
local function speciesRarity(speciesId)
	local sp = Catalog.get(speciesId)
	return sp and sp.Rarity or "Common"
end

-- Portrait ENCADRE (menus pictos, T9) : dans la case box, le portrait (box / 1,4) et, par-dessus, le cadre de rarete
-- cadre_* (1,4 x le portrait : son centre transparent degage tout le portrait).
local function framedPortrait(parent, name, speciesId, box)
	local side = math.min(box.w, box.h)
	local ps = math.floor(side / MenuKit.Style.FRAME_SCALE)
	local pr = {
		x = box.x + math.floor((box.w - ps) / 2),
		y = box.y + math.floor((box.h - ps) / 2),
		w = ps,
		h = ps,
	}
	local portrait = habitatPortrait(parent, name, speciesId, pr)
	local frame = MenuKit.rarityFrame(parent, "RarityFrame", speciesRarity(speciesId), pr)
	if frame then
		frame.ZIndex = portrait.ZIndex + 2
	end
	return portrait, frame
end

-- Cartes d'habitat (menus interieur) : portrait de l'espece, nom, « Niveau n » + 9 segments, gain en pieces/min avec
-- l'icone de piece, pastille « POSSIBLE » sous le portrait quand l'amelioration est payable ; withUpgrade = bouton
-- AMÉLIORER (cout) a droite. Toucher la carte (zone gauche) ouvre l'ecran « Habitat des X ». Liste vide : etat vide
-- illustre. Retourne le dernier LayoutOrder utilise.
function ZooUI:RenderHabitatCards(order, withUpgrade)
	local rows = Model.habitats(self.view, self.getCoins())
	local W = self:CardW()
	if #rows == 0 then
		order += 1
		local box = card(self.content, "HabitatsEmpty", order, 168, ROW)
		MenuKit.empty(box, "EmptyState", "habitats", { x = 10, y = 10, w = W - 20, h = 148 })
		return order
	end
	local advanced = Launch.on("ZOO_TABS_ADVANCED")
	local s = W < 320 and 52 or 64 -- portrait
	for _, h in ipairs(rows) do
		order += 1
		local warnH = h.Warning and 26 or 0
		local height = math.max(s + 44, advanced and withUpgrade and 120 or 100) + warnH
		local c = card(self.content, "Habitat_" .. h.Id, order, height, CYAN)
		local right = withUpgrade and math.clamp(math.floor(W * 0.34), 112, 190) or 30
		local x0 = 10 + s + 10
		local tw = math.max(60, W - x0 - right - 16)
		framedPortrait(c, "Portrait", h.Id, { x = 10, y = 10, w = s, h = s })
		if h.CanUpgrade then
			MenuKit.pill(c, "UpgradeHint", "can", { x = 4, y = s + 14, w = s + 12, h = 22 }, "POSSIBLE")
		end
		local name = MenuKit.line(c, "HabitatName", h.Name, 20, DARK, nil, true)
		MenuKit.place(name, { x = x0, y = 8, w = tw, h = 26 })
		-- niveau : picto « niveau_habitat » + « Niv. n » + 9 segments (icone d'abord, texte court)
		MenuKit.picto(c, "LevelIcon", "niveau_habitat", UI.Segment, { x = x0, y = 34, w = 28, h = 28 }, "N")
		local lv = MenuKit.line(c, "Level", string.format("Niv. %d", h.Level or 1), 16, DARK, nil, true)
		local lvW = math.min(64, math.floor(tw * 0.34))
		MenuKit.place(lv, { x = x0 + 32, y = 36, w = lvW, h = 24 })
		local bar = segmentBar(c, h.Level or 1, 9)
		bar.Position = UDim2.fromOffset(x0 + 32 + lvW + 4, 38)
		bar.Size = UDim2.fromOffset(math.max(40, tw - lvW - 36), 20)
		-- gain : picto « pieces_minute » + « +N pieces/min »
		local incomeBox = Instance.new("Frame")
		incomeBox.Name = "IncomeBox"
		incomeBox.BackgroundTransparency = 1
		incomeBox.Parent = c
		MenuKit.place(incomeBox, { x = x0, y = 64, w = tw, h = 28 })
		MenuKit.picto(incomeBox, "IncomeIcon", "pieces_minute", UI.Coin, { x = 0, y = 0, w = 28, h = 28 }, "$")
		local income = MenuKit.line(
			incomeBox,
			"Income",
			string.format("+%s pièces/min", Model.number(h.IncomeWithPerks or h.Income or 0)),
			18,
			DARK,
			nil,
			true
		)
		MenuKit.place(income, { x = 32, y = 0, w = math.max(20, tw - 32), h = 28 })
		if h.Warning then
			local warn = MenuKit.lockLine(
				c,
				"WarningLine",
				h.Warning,
				{ x = x0, y = height - warnH - 6, w = W - x0 - 10, h = warnH },
				16,
				rgb(UI.Badge)
			)
			warn:FindFirstChild("Condition").TextStrokeTransparency = 1
		end
		local open = Instance.new("TextButton")
		open.Name = "Open_" .. h.Id
		open.BackgroundTransparency = 1
		open.Text = ""
		open.Size = UDim2.new(1, -(right + 12), 1, 0)
		open.Parent = c
		open.ZIndex = c.ZIndex + 8 -- zone tactile transparente AU-DESSUS du portrait et des segments (rien ne la couvre)
		open.Activated:Connect(function()
			self.detail = h.Id
			self.detailMode = "habitat"
			self:Render()
		end)
		if not withUpgrade then
			MenuKit.icon(
				c,
				"OpenArrow",
				"fleche_droite",
				UI.PanelDeep,
				{ x = W - 34, y = math.floor(height / 2) - 14, w = 26, h = 28 },
				">"
			)
		else
			local rx = W - right - 10
			if h.NextCost then
				local up = button(
					c,
					"AMÉLIORER " .. Model.number(h.NextCost),
					UDim2.fromOffset(rx, 10),
					UDim2.fromOffset(right, 54),
					GREEN,
					h.CanUpgrade,
					function()
						self:Send({ action = "upgrade", species = h.Id })
					end
				)
				up.Name = "Upgrade"
			else
				MenuKit.pill(c, "MaxPill", "max", { x = rx, y = 20, w = right, h = 32 }, "Niveau max")
			end
			if advanced then
				local half = math.floor((right - 6) / 2)
				button(
					c,
					"STYLE",
					UDim2.fromOffset(rx, 70),
					UDim2.fromOffset(half, 44),
					BLUE,
					h.NextStyle ~= nil,
					function()
						self:Send({ action = "setStyle", species = h.Id, style = h.NextStyle })
					end
				)
				button(
					c,
					"DÉCORER",
					UDim2.fromOffset(rx + half + 6, 70),
					UDim2.fromOffset(half, 44),
					BLUE,
					true,
					function()
						self.detail = h.Id
						self.detailMode = "decor"
						self:Render()
					end
				)
			end
		end
	end
	return order
end

-- Bandeau de titre « Habitat des X » : chevrons dessines ◀ ▶ (habitat precedent / suivant, en boucle), portrait de
-- l'espece a cote du titre (si la place le permet).
function ZooUI:HabitatBanner(order, d)
	local W = self:CardW()
	local banner = card(self.content, "HabitatBanner", order, 64, ROW)
	local rows = Model.habitats(self.view, self.getCoins())
	local nav = #rows > 1
	local left = nav and 60 or 10
	if W >= 300 then
		framedPortrait(banner, "Portrait", d.Id, { x = left, y = 4, w = 56, h = 56 })
		left += 60
	end
	local bt = label(
		banner,
		d.Title,
		UDim2.fromOffset(left, 4),
		UDim2.fromOffset(math.max(60, W - left - (nav and 60 or 10)), 56),
		{ color = TITLE, align = Enum.TextXAlignment.Center, max = 30 }
	)
	bt.Name = "HabitatTitle"
	if nav then
		local index = 1
		for i, h in ipairs(rows) do
			if h.Id == d.Id then
				index = i
			end
		end
		for _, dir in ipairs({ -1, 1 }) do
			local b = button(
				banner,
				"",
				dir < 0 and UDim2.fromOffset(5, 6) or UDim2.fromOffset(W - 55, 6),
				UDim2.fromOffset(50, 50),
				BLUE,
				true,
				function()
					self.detail = rows[(index - 1 + dir) % #rows + 1].Id
					self:Render()
				end
			)
			b.Name = dir < 0 and "PrevHabitat" or "NextHabitat"
			chevron(b, dir)
		end
	end
	return banner
end

-- Objectif de niveau d'ile lie a cet habitat (ZooUIModel.habitatGoalInfo ; vue Progress fournie par opts.getLevel) :
-- bandeau « Objectif : … » avec une barre n/N et un trophee, ou rien.
function ZooUI:GoalInfo(speciesId)
	local getLevel = self.opts.getLevel
	if type(getLevel) ~= "function" then
		return nil
	end
	local ok, level, island = pcall(getLevel)
	if not ok or type(level) ~= "table" then
		return nil
	end
	return Model.habitatGoalInfo(level.Objectives, speciesId, island, IslandProgress.islandOfSpecies)
end

-- ECRAN « HABITAT DES X » (reference zoo_ref_habitat.jpg) : titre ◀ ▶ avec portrait, bandeau d'objectif d'ile (s'il
-- existe), « n/m domptés » et revenu (icones), variantes, « Niveau n » + 9 segments hexagonaux, prochaine amelioration,
-- AMÉLIORER (prix, pastille « POSSIBLE ») ou « Niveau max », Avantages, puis Retour (brun) et Jouer (vert).
function ZooUI:RenderHabitat()
	local d = Model.habitatDetail(self.view, self.detail, self.getCoins())
	if not d then
		self.detail = nil
		self:RenderHabitats()
		return
	end
	self.title.Text = "HABITATS"
	local W = self:CardW()
	local order = 0
	self:HabitatBanner(order, d)

	local goal = self:GoalInfo(d.Id)
	if goal then
		order += 1
		local g = card(self.content, "HabitatGoal", order, 72, rgb(Theme.Buttons.Gold.Edge))
		-- objectif d'habitat en picto (niveau_habitat : niveau a atteindre ou ameliorations d'habitats)
		MenuKit.picto(g, "GoalIcon", "niveau_habitat", UI.Coin, { x = 10, y = 12, w = 46, h = 46 }, "!")
		local gt = MenuKit.line(g, "GoalText", goal.Text, 18, WHITE)
		MenuKit.place(gt, { x = 66, y = 6, w = W - 76, h = 26 })
		MenuKit.segBar(g, "GoalBar", goal.Have, goal.Target, { x = 66, y = 38, w = W - 76, h = 20 }, { color = GOLD })
	end

	-- ligne d'info : « 3/9 buffles domptés » (patte) a gauche, revenu (piece) a droite
	order += 1
	local info = card(self.content, "HabitatInfo", order, 56, SLATE)
	local owned, total = Variants.ownedCount(self.opts.getVariants and self.opts.getVariants() or {}, d.Id)
	local forms = HabitatPerks.nameForms(d.Id)
	local half = math.floor((W - 20) * 0.5)
	MenuKit.picto(info, "TamedIcon", "especes_capturees", Theme.Palette.Ochre, { x = 8, y = 12, w = 30, h = 30 }, "P")
	local tamed = label(
		info,
		MenuModel.tamedText(math.max(owned, 1), total, forms and forms.Singular or d.Name, forms and forms.Plural),
		UDim2.fromOffset(44, 6),
		UDim2.fromOffset(half - 44, 42),
		{ max = 20 }
	)
	tamed.Name = "Tamed"
	MenuKit.picto(info, "IncomeIcon", "pieces_minute", UI.Coin, { x = 14 + half, y = 12, w = 30, h = 30 }, "$")
	local inc = label(
		info,
		d.IncomeText,
		UDim2.fromOffset(50 + half, 6),
		UDim2.fromOffset(W - half - 60, 42),
		{ color = GOLD, align = Enum.TextXAlignment.Right, max = 20 }
	)
	inc.Name = "IncomeText"

	-- D2c : variantes possedees, « NOUVEAU » sur celles pas encore vues ; regarder cet habitat les rend vues (une fois)
	local ownedList = self.opts.getVariants and self.opts.getVariants() or {}
	if self.freshFor ~= d.Id then
		self.freshFor = d.Id
		self.fresh = VariantSeen.consume(VariantSeen.shared, ownedList, d.Id)
	end
	local chips = Model.variantChips(ownedList, d.Id, self.fresh)
	if #chips > 0 then
		order += 1
		local rowsN = math.ceil(#chips / 2)
		local vbox = card(self.content, "HabitatVariants", order, 16 + rowsN * 42, SLATE)
		local grid = Instance.new("UIGridLayout")
		grid.CellSize = UDim2.new(0.5, -10, 0, 36)
		grid.CellPadding = UDim2.fromOffset(6, 6)
		grid.SortOrder = Enum.SortOrder.LayoutOrder
		grid.Parent = vbox
		local pad = Instance.new("UIPadding")
		pad.PaddingTop, pad.PaddingLeft = UDim.new(0, 8), UDim.new(0, 8)
		pad.Parent = vbox
		for i, c in ipairs(chips) do
			local chip = Instance.new("Frame")
			chip.Name = "Variant_" .. c.Id
			chip.LayoutOrder = i
			chip.BackgroundColor3 = ROW
			chip.BorderSizePixel = 0
			chip.Parent = vbox
			round(chip, 10)
			local n =
				label(chip, c.Name, UDim2.fromOffset(8, 2), UDim2.new(c.New and 0.6 or 1, -10, 1, -4), { max = 18 })
			n.Name = "VariantName"
			if c.New then
				local tag = label(chip, "NOUVEAU", UDim2.new(0.6, 0, 0, 5), UDim2.new(0.4, -5, 1, -10), {
					align = Enum.TextXAlignment.Center,
					max = 16,
				})
				tag.Name = "NewTag"
				tag.BackgroundTransparency = 0
				tag.BackgroundColor3 = Color3.fromRGB(230, 36, 36) -- meme rouge que l'etiquette de course
				round(tag, 999)
			end
		end
	end

	-- menus pictos (T9) : variantes en vignettes colorees (couleur principale de la variante) avec la gemme de leur
	-- rarete (rarete_*) ; le nom passe a droite de la vignette. Ne touche ni a l'ordre ni a l'etiquette « NOUVEAU ».
	local vbox = self.content:FindFirstChild("HabitatVariants")
	for _, c in ipairs(#chips > 0 and chips or {}) do
		local chip = vbox and vbox:FindFirstChild("Variant_" .. c.Id)
		if chip then
			local v = Variants.get(c.Id)
			local main = v and v.Colors and v.Colors.Main
			local sw = MenuKit.shape(
				chip,
				"Swatch",
				typeof(main) == "Color3" and main or (type(main) == "table" and rgb(main) or ROW),
				{ x = 2, y = 2, w = 32, h = 32 },
				8
			)
			MenuKit.stroke(sw, 2, EDGE)
			MenuKit.gem(sw, "Gem", c.Rarity, { x = 2, y = 2, w = 28, h = 28 })
			local vn = chip:FindFirstChild("VariantName")
			if vn then
				vn.Position = UDim2.fromOffset(40, 2)
				vn.Size = UDim2.new(c.New and 0.6 or 1, -42, 1, -4)
			end
		end
	end

	-- niveau : picto « niveau_habitat », pastille « Niveau n », puis niveau actuel -> suivant en pictos (niveau_n,
	-- fleche, niveau_n+1 ; niveau_max au bout) et barre de 9 segments hexagonaux
	order += 1
	local levelBox = card(self.content, "HabitatLevel", order, 100, SLATE)
	local groupW = 36 + 124 + (d.Maxed and 44 or 112)
	local gx = math.max(6, math.floor((W - groupW) / 2))
	MenuKit.picto(levelBox, "LevelIcon", "niveau_habitat", UI.Segment, { x = gx, y = 8, w = 32, h = 32 }, "N")
	local pill = label(
		levelBox,
		string.format("Niveau %d", d.Level),
		UDim2.fromOffset(gx + 36, 8),
		UDim2.fromOffset(120, 34),
		{ align = Enum.TextXAlignment.Center, max = 24 }
	)
	pill.Name = "LevelText"
	pill.BackgroundTransparency = 0
	pill.BackgroundColor3 = ROW
	round(pill, 999)
	local pillStroke = Instance.new("UIStroke")
	pillStroke.Thickness = 2
	pillStroke.Color = EDGE
	pillStroke.Parent = pill
	local px = gx + 36 + 124
	if d.Maxed then
		MenuKit.picto(levelBox, "LevelMax", "niveau_max", UI.Coin, { x = px, y = 6, w = 40, h = 36 }, "M")
	else
		local key = "niveau_" .. math.clamp(d.Level, 1, 9)
		local nextKey = "niveau_" .. math.clamp(d.Level + 1, 1, 9)
		MenuKit.picto(levelBox, "LevelNow", key, UI.Segment, { x = px, y = 8, w = 32, h = 32 }, tostring(d.Level))
		MenuKit.picto(levelBox, "LevelArrow", "fleche_droite", UI.Coin, { x = px + 38, y = 10, w = 28, h = 28 }, ">")
		MenuKit.picto(
			levelBox,
			"LevelNext",
			nextKey,
			UI.SegmentOff,
			{ x = px + 72, y = 8, w = 32, h = 32 },
			tostring(d.Level + 1)
		)
	end
	local bar = segmentBar(levelBox, d.Level, d.MaxLevel)
	bar.Position = UDim2.new(0, 10, 0, 48)
	bar.Size = UDim2.new(1, -20, 0, 42)

	-- D1 : ce que fait la prochaine amelioration (texte de HabitatPerks), avant le bouton et son cout
	order += 1
	local nextBox = card(self.content, "HabitatNext", order, 64, SLATE)
	-- picto de l'avantage du prochain niveau (perk_eclair, perk_aimant, perk_lasso_grand, perk_saut, perk_bouclier,
	-- perk_sac_pieces, coffre...)
	local perkLevels = HabitatPerks.levels(d.Id) or {}
	local nextEntry = perkLevels[math.min(d.Level + 1, #perkLevels)]
	MenuKit.picto(
		nextBox,
		"NextIcon",
		d.Maxed and "niveau_max" or MenuKit.Style.perkIcon(nextEntry),
		UI.Coin,
		{ x = 10, y = 14, w = 34, h = 34 },
		"+"
	)
	local nextText = label(nextBox, Model.nextPerkText(d), UDim2.fromOffset(52, 6), UDim2.fromOffset(W - 62, 50), {
		max = 20,
	})
	nextText.Name = "NextPerk"

	-- amelioration (prix) ou « Niveau max »
	order += 1
	if d.UpgradeText then
		local box = Instance.new("Frame")
		box.Name = "UpgradeBox"
		box.LayoutOrder = order
		box.BackgroundTransparency = 1
		box.Size = UDim2.new(1, -12, 0, 64)
		box.Parent = self.content
		local pillW = d.CanUpgrade and math.min(120, math.floor(W * 0.3)) or 0
		local up = button(
			box,
			d.UpgradeText,
			UDim2.new(),
			UDim2.fromOffset(W - (pillW > 0 and pillW + 8 or 0), 64),
			GREEN,
			d.CanUpgrade,
			function()
				self:Send({ action = "upgrade", species = d.Id })
			end
		)
		up.Name = "UpgradeTop"
		if pillW > 0 then
			MenuKit.pill(box, "UpgradeHint", "can", { x = W - pillW, y = 18, w = pillW, h = 28 }, "POSSIBLE")
		end
		if not d.CanUpgrade and d.Missing > 0 then
			order += 1
			local miss = label(
				self.content,
				string.format("Il manque %s pièces.", Model.number(d.Missing)),
				UDim2.new(),
				UDim2.new(1, -12, 0, 26),
				{ color = GOLD, align = Enum.TextXAlignment.Center, max = 20 }
			)
			miss.LayoutOrder = order
		end
	else
		local maxBox = card(self.content, "MaxLevel", order, 64, SLATE)
		MenuKit.picto(maxBox, "MaxIcon", "niveau_max", UI.Coin, { x = 10, y = 10, w = 48, h = 44 }, "M")
		label(maxBox, "Niveau max", UDim2.fromOffset(64, 4), UDim2.new(1, -74, 1, -8), {
			color = TITLE,
			align = Enum.TextXAlignment.Center,
			max = 34,
		})
	end

	-- jeton d'amelioration gratuit (P3) : seulement si un jeton de l'ile peut monter cet habitat (niveau < 4)
	if d.TokenOk then
		order += 1
		local tokenButton = button(
			self.content,
			d.TokenText,
			UDim2.new(),
			UDim2.new(1, -12, 0, 56),
			BLUE,
			true,
			function()
				self:Send({ action = "useToken", species = d.Id })
			end
		)
		tokenButton.Name = "TokenButton"
		tokenButton.LayoutOrder = order
		-- picto du jeton d'amelioration a gauche du libelle
		local tk = MenuKit.picto(
			tokenButton,
			"TokenIcon",
			"jeton_amelioration",
			UI.Coin,
			{ x = 8, y = 10, w = 36, h = 36 },
			"J"
		)
		tk.ZIndex = tokenButton.ZIndex + 1
	end

	-- Avantages (liste Lv 9 -> Lv 1) ; DECORER seulement avec la partie avancee du zoo
	order += 1
	local modes = Instance.new("Frame")
	modes.Name = "HabitatModes"
	modes.LayoutOrder = order
	modes.Size = UDim2.new(1, -12, 0, 52)
	modes.BackgroundTransparency = 1
	modes.Parent = self.content
	local advanced = Launch.on("ZOO_TABS_ADVANCED")
	local perks = button(
		modes,
		"Avantages",
		UDim2.new(),
		UDim2.new(advanced and 0.49 or 1, 0, 1, 0),
		BLUE,
		true,
		function()
			self.detailMode = "perks"
			self:Render()
		end
	)
	perks.Name = "PerksButton"
	if advanced then
		button(modes, "DÉCORER", UDim2.new(0.51, 0, 0, 0), UDim2.new(0.49, 0, 1, 0), BLUE, true, function()
			self.detailMode = "decor"
			self:Render()
		end)
	end

	-- Retour (brun) et Jouer (vert), larges et epais (reference)
	order += 1
	local nav = Instance.new("Frame")
	nav.Name = "HabitatNav"
	nav.LayoutOrder = order
	nav.Size = UDim2.new(1, -12, 0, 66)
	nav.BackgroundTransparency = 1
	nav.Parent = self.content
	local back = button(nav, "Retour", UDim2.new(), UDim2.new(0.34, 0, 1, 0), BRICK, true, function()
		self.detail = nil
		self:Render()
	end)
	back.Name = "Back"
	local play = button(nav, "Jouer", UDim2.new(0.37, 0, 0, 0), UDim2.new(0.63, 0, 1, 0), GREEN, true, function()
		if self.opts.onPlay then
			self.opts.onPlay()
		end
	end)
	play.Name = "PlayButton"
end

local PERK_FILL = { current = Color3.fromRGB(255, 240, 170), reached = CYAN, next = CYAN, locked = CYAN_DULL }

-- ECRAN « AVANTAGES » (reference zoo_ref_avantages.jpg) : titre, 9 cartes Lv 9 -> Lv 1 : medaillon « Lv n », texte de
-- l'avantage (HabitatPerks), coche pour un niveau atteint, cadenas pour un niveau futur, contour dore sur le niveau
-- actuel ; bouton AMÉLIORER sur le prochain niveau ; Retour brun vers l'ecran d'habitat.
function ZooUI:RenderPerks()
	local d = Model.habitatDetail(self.view, self.detail, self.getCoins())
	if not d then
		self.detail = nil
		self:RenderHabitats()
		return
	end
	self.title.Text = "HABITATS"
	local W = self:CardW()
	local order = 0
	self:HabitatBanner(order, d)
	for _, r in ipairs(d.Rows) do
		order += 1
		local row = card(self.content, "Perk_Lv" .. r.Level, order, 78, PERK_FILL[r.State])
		local stroke = row:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Thickness = r.State == "current" and 4 or 2
			stroke.Color = r.State == "current" and GOLD or EDGE
			stroke.Transparency = r.State == "locked" and 0.4 or 0
		end
		local medal = MenuKit.shape(row, "LevelBadge", r.Locked and GREY or ROW, { x = 8, y = 13, w = 52, h = 52 }, 999)
		MenuKit.stroke(medal, 2, r.State == "current" and GOLD or EDGE)
		-- numero du niveau en picto (niveau_n) ; repli : le texte « Niv. n »
		local lvPicto = UIImageKit.UIImages.get("niveau_" .. r.Level)
				and MenuKit.picto(
					medal,
					"LevelImage",
					"niveau_" .. r.Level,
					UI.Segment,
					{ x = 4, y = 4, w = 44, h = 44 }
				)
			or nil
		local lv = label(medal, r.Label, UDim2.fromOffset(2, 2), UDim2.new(1, -4, 1, -4), {
			align = Enum.TextXAlignment.Center,
			max = 20,
		})
		lv.Name = "Level"
		if lvPicto then
			lv.TextTransparency = 1
			lv.TextStrokeTransparency = 1
		end
		-- picto de l'avantage (eclair, aimant, lasso, saut, bouclier, sac de pieces...) en coin du medaillon (le texte garde toute sa largeur)
		local entry = (HabitatPerks.levels(d.Id) or {})[r.Level]
		local perkIcon = MenuKit.picto(
			row,
			"PerkIcon",
			MenuKit.Style.perkIcon(entry),
			UI.Coin,
			{ x = 40, y = 44, w = 28, h = 28 },
			"+"
		)
		if r.Locked then
			local img = perkIcon:FindFirstChild("Image")
			if img then
				img.ImageTransparency = 0.45
			end
		end
		local right = r.ButtonText and math.clamp(math.floor(W * 0.34), 110, 180) or 40
		local tx = label(
			row,
			r.Text,
			UDim2.fromOffset(72, 6),
			UDim2.fromOffset(math.max(60, W - 72 - right - 12), 66),
			{ color = DARK, plain = true, max = 20 }
		)
		tx.Name = "PerkText"
		if r.Locked then
			tx.TextTransparency = 0.25
		end
		if r.ButtonText then
			local b = button(
				row,
				r.ButtonText,
				UDim2.fromOffset(W - right - 10, 12),
				UDim2.fromOffset(right, 54),
				GREEN,
				r.ButtonEnabled,
				function()
					self:Send({ action = "upgrade", species = d.Id })
				end
			)
			b.Name = "UpgradeRow"
		elseif r.Locked then
			MenuKit.picto(row, "LockIcon", "etat_bloque", GREY, { x = W - 40, y = 24, w = 30, h = 30 }, "?")
		else
			MenuKit.picto(
				row,
				"DoneIcon",
				"etat_termine",
				Theme.Palette.CheckGreen,
				{ x = W - 40, y = 24, w = 30, h = 30 },
				"v"
			)
		end
	end
	order += 1
	local back = button(self.content, "Retour", UDim2.new(), UDim2.new(1, -12, 0, 64), BRICK, true, function()
		self.detailMode = "habitat"
		self:Render()
	end)
	back.Name = "Back"
	back.LayoutOrder = order
end

function ZooUI:RenderDecor()
	local d = Model.habitatDecor(self.view, self.detail)
	if not d then
		self.detail = nil
		self:RenderHabitats()
		return
	end
	self.title.Text = "DÉCORER : " .. Strings.upper(d.Name)
	local order = 0
	self:Row(order, "Retour à la liste des habitats", {
		{
			text = "NIVEAUX",
			enabled = true,
			onClick = function()
				self.detailMode = "habitat"
				self:Render()
			end,
		},
		{
			text = "RETOUR",
			enabled = true,
			onClick = function()
				self.detail = nil
				self.detailMode = "habitat"
				self:Render()
			end,
		},
	}, 44)
	for _, c in ipairs(d.Current) do
		order += 1
		self:Row(order, "Posé : " .. c.Name, {
			{
				text = "RETIRER",
				enabled = true,
				color = RED,
				onClick = function()
					self:Send({ action = "undecorate", species = self.detail, index = c.Index })
				end,
			},
		})
	end
	for _, a in ipairs(d.Available) do
		order += 1
		self:Row(order, string.format("%s (x%d, style %s)", a.Name, a.Owned, a.Style or "—"), {
			{
				text = "POSER",
				enabled = not d.Full,
				onClick = function()
					self:Send({ action = "decorate", species = self.detail, item = a.Id })
				end,
			},
		})
	end
	if #d.Available == 0 then
		order += 1
		self:Row(order, "Aucune décoration d’habitat : trouve-en à la boutique ou au calendrier.")
	end
end

-- ONGLET CONSTRUIRE --------------------------------------------------------------------------------------

function ZooUI:RenderBuild()
	self.title.Text = "CONSTRUIRE"
	if not (self.view.Layout and self.view.Layout.Items and self.view.Layout.Size) then
		self:Row(0, "Plan du zoo indisponible pour le moment.")
		return
	end
	local size = self.view.Layout.Size
	local px = ZooUI.MAP_PIXELS
	local cell = px / size
	local order = 0

	order += 1
	local mapHolder = Instance.new("Frame")
	mapHolder.Name = "MapHolder"
	mapHolder.LayoutOrder = order
	mapHolder.Size = UDim2.new(1, -12, 0, px + 12)
	mapHolder.BackgroundColor3 = ROW
	mapHolder.Parent = self.content
	round(mapHolder, 10)
	local map = Instance.new("Frame")
	map.Name = "Map"
	map.Position = UDim2.new(0, 6, 0, 6)
	map.Size = UDim2.new(0, px, 0, px)
	map.BackgroundColor3 = GRASS
	map.Parent = mapHolder
	for _, r in ipairs(Model.mapRects(self.view)) do
		local b = Instance.new("TextButton")
		b.Name = "Item" .. r.uid
		b.Position = UDim2.new(0, r.x * cell, 0, r.z * cell)
		b.Size = UDim2.new(0, r.w * cell, 0, r.h * cell)
		b.BackgroundColor3 = Color3.fromRGB(r.color[1], r.color[2], r.color[3])
		b.BorderSizePixel = r.uid == self.selectedUid and 3 or 1
		b.BorderColor3 = r.uid == self.selectedUid and GOLD or BG
		b.Text = r.kind == "pen" and string.sub(r.label, 1, (utf8.offset(r.label, 4) or (#r.label + 1)) - 1) or ""
		b.TextScaled = true
		styleText(b)
		b.TextColor3 = WHITE
		b.Parent = map
		b.Activated:Connect(function()
			self.selectedUid = r.uid
			self.cursor = { x = r.x, z = r.z }
			self:Render()
		end)
	end
	local cursor = Instance.new("Frame")
	cursor.Name = "Cursor"
	cursor.Position = UDim2.new(0, self.cursor.x * cell, 0, self.cursor.z * cell)
	cursor.Size = UDim2.new(0, math.max(cell, 4), 0, math.max(cell, 4))
	cursor.BackgroundColor3 = GOLD
	cursor.BackgroundTransparency = 0.4
	cursor.Parent = map

	-- curseur
	order += 1
	local function move(dx, dz)
		self.cursor = Model.moveCursor(self.cursor, dx, dz, size)
		self:Render()
	end
	self:Row(order, string.format("Case choisie : %d, %d (grille %dx%d)", self.cursor.x, self.cursor.z, size, size), {
		{
			text = "◀",
			enabled = true,
			onClick = function()
				move(-1, 0)
			end,
		},
		{
			text = "▶",
			enabled = true,
			onClick = function()
				move(1, 0)
			end,
		},
	}, 48)
	order += 1
	self:Row(order, "Haut / bas de la case", {
		{
			text = "▲",
			enabled = true,
			onClick = function()
				move(0, -1)
			end,
		},
		{
			text = "▼",
			enabled = true,
			onClick = function()
				move(0, 1)
			end,
		},
	}, 44)

	-- objet selectionne : deplacer, tourner, supprimer
	local sel = self.selectedUid and self:FindItem(self.selectedUid)
	order += 1
	if sel then
		local fixed = ZooData.DecorationById[sel.id] and ZooData.DecorationById[sel.id].Kind == "gate"
		self:Row(
			order,
			"Sélection : "
				.. Model.itemName(sel.id)
				.. (sel.species and (" (" .. Model.speciesName(sel.species) .. ")") or ""),
			{
				{
					text = "DÉPLACER ICI",
					enabled = not fixed,
					onClick = function()
						self:Send({ action = "move", uid = sel.uid, x = self.cursor.x, z = self.cursor.z })
					end,
				},
				{
					text = "TOURNER",
					enabled = not fixed,
					onClick = function()
						self:Send({ action = "rotate", uid = sel.uid })
					end,
				},
				{
					text = "RETIRER",
					enabled = not fixed,
					color = RED,
					onClick = function()
						self:Send({ action = "remove", uid = sel.uid })
					end,
				},
			},
			56
		)
	else
		self:Row(order, "Touche un objet de la carte pour le déplacer, le tourner ou le retirer.", nil, 44)
	end

	-- pose d'un objet possede
	order += 1
	local placeable = Model.placeable(self.view)
	self:Row(order, "Objets à poser (choisis puis pose sur la case choisie) :", nil, 36)
	for _, p in ipairs(placeable) do
		order += 1
		local stock = p.Unlimited and "illimité" or ("x" .. p.Owned)
		local chosen = self.selectedItem == p.Id
		self:Row(order, string.format("%s (%s, %dx%d)%s", p.Name, stock, p.W, p.H, chosen and "  ◀ choisi" or ""), {
			{
				text = chosen and "POSER ICI" or "CHOISIR",
				enabled = true,
				color = chosen and GREEN or BLUE,
				onClick = function()
					if chosen then
						self:Send({ action = "place", item = p.Id, x = self.cursor.x, z = self.cursor.z, r = 0 })
					else
						self.selectedItem = p.Id
						self:Render()
					end
				end,
			},
		}, 48)
	end

	-- enclos non poses, entrees possedees
	local unplaced = Model.unplaced(self.view)
	if #unplaced > 0 then
		order += 1
		self:Row(
			order,
			#unplaced > 1
					and string.format("%d habitats pas encore posés : les visiteurs ne les voient pas.", #unplaced)
				or "1 habitat pas encore posé : les visiteurs ne le voient pas.",
			{
				{
					text = "POSER AUTO",
					enabled = true,
					color = GREEN,
					onClick = function()
						self:Send({ action = "autoPlace" })
					end,
				},
			}
		)
	end
	local gate
	for _, item in ipairs(self.view.Layout.Items) do
		local d = ZooData.DecorationById[item.id]
		if d and d.Kind == "gate" then
			gate = item
		end
	end
	for _, g in ipairs(Model.gates(self.view, gate and gate.id)) do
		order += 1
		self:Row(order, "Changer l’entrée : " .. g.Name, {
			{
				text = "CHANGER",
				enabled = true,
				onClick = function()
					self:Send({ action = "swapGate", item = g.Id })
				end,
			},
		})
	end
end

-- ONGLET BOUTIQUE ----------------------------------------------------------------------------------------

function ZooUI:RenderShop()
	self.title.Text = "BOUTIQUE"
	local coins = self.getCoins()
	for i, r in ipairs(Model.shop(self.view, coins)) do
		local text = string.format("%s [%s] possédé : %d\n%s", r.Name, r.Style or "—", r.Owned, r.Label)
		local buttons = nil
		if r.Robux then
			buttons = { { text = "R$ BIENTÔT", enabled = false } }
		elseif r.Price > 0 then
			buttons = {
				{
					text = "ACHETER",
					enabled = r.CanBuy,
					color = GREEN,
					onClick = function()
						self:Send({ action = "buy", item = r.Id, qty = 1 })
					end,
				},
			}
		end
		self:Row(i, text, buttons, 64)
	end
end

-- ONGLET CALENDRIER --------------------------------------------------------------------------------------

function ZooUI:RenderCalendar()
	local cal = Model.calendar(self.view, self.getCoins())
	self.title.Text = string.format("CALENDRIER : CYCLE %d", cal.Cycle or 1)
	self:Row(
		0,
		string.format(
			"Jour %d/30 : nouveau cycle dans %d j. Tes objets restent à toi.",
			cal.Today or 1,
			cal.DaysLeft or 0
		),
		nil,
		44
	)
	for _, r in ipairs(cal.Rows) do
		local text =
			string.format("Jour %d : %s (%s)%s", r.Day, r.Name, r.Theme, r.Today and "  ◀ aujourd’hui" or "")
		if r.Note then
			text ..= "\n" .. r.Note
		end
		local buttons = {
			{
				text = r.Button,
				enabled = r.Enabled,
				color = r.Action == "calendarClaim" and GREEN or BLUE,
				onClick = function()
					self:Send({ action = r.Action, day = r.Day })
				end,
			},
		}
		if r.RewardAction then
			table.insert(buttons, 1, {
				text = r.RewardButton,
				enabled = true,
				color = GREEN,
				onClick = function()
					self:Send({ action = r.RewardAction, day = r.Day })
				end,
			})
		end
		self:Row(r.Day, text, buttons, 60)
	end
end

return ZooUI
