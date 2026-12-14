-- ShopUI : boutique avec apercus 3D (ViewportFrame), onglets, grille adaptative PC + mobile.
-- Dessine ShopModel (logique pure testee sous Lune) ; n'accorde JAMAIS rien : un achat ouvre seulement l'invite Roblox
-- (MarketplaceService), l'article est accorde par le serveur sur recu confirme (Purchases / ProcessReceipt).
-- Budget : seules les cartes de la page courante ont un ViewportFrame (2 rangees, au plus 8) ; une seule boucle de rotation
-- lente, branchee tant que la boutique est ouverte, et tout est detruit a la fermeture.
-- Les modeles reels sont lus dans ReplicatedStorage.WildRushShopPreview (nom = cle du produit ou espece) ; sinon forme de repli.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local Theme = require(WildRush:WaitForChild("Theme"))
local ShopCatalog = require(WildRush:WaitForChild("ShopCatalog"))
local ShopModel = require(WildRush:WaitForChild("ShopModel"))
local ShopPreview = require(WildRush:WaitForChild("ShopPreview"))
local Launch = require(WildRush:WaitForChild("Launch"))
local UIImageKit = require(WildRush:WaitForChild("UIImageKit")) -- images Blender (UIImages), repli sur le dessin
local ZStack = require(WildRush:WaitForChild("ZStack")) -- croix, titre et pied au-dessus du panneau (ZIndex Global)
local HudLayout = require(WildRush:WaitForChild("HudLayout")) -- zone sure commune des panneaux (retour v98 S2)
local UiKit = require(script.Parent:WaitForChild("UiKit"))

local ShopUI = {}
ShopUI.__index = ShopUI

ShopUI.SPIN_SPEED = 0.6 -- radians par seconde : rotation lente
ShopUI.POLL_SECONDS = 1.5 -- relecture de la vue serveur tant que la boutique est ouverte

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
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = instance
end
local function limit(obj, minSize, maxSize)
	local c = Instance.new("UITextSizeConstraint")
	c.MinTextSize = minSize
	c.MaxTextSize = maxSize
	c.Parent = obj
end

local WHITE = rgb(Theme.Palette.White)
local BG = rgb(Theme.UI.Panel) -- style unique des menus (refonte C2)
local CARD = rgb(Theme.UI.PanelDeep)
local STAGE = rgb(Theme.UI.Card):Lerp(rgb(Theme.UI.PanelDeep), 0.35)
local GREEN = rgb(Theme.Buttons.Play.Face)
local BLUE = rgb(Theme.Buttons.Blue.Face)
local RED = rgb(Theme.Buttons.Red.Face)
local GOLD = rgb(Theme.Palette.GuideYellow)
local ROBUX = rgb(Theme.Palette.CheckGreen)
local GREY = Color3.fromRGB(90, 90, 90)
local TAB_ON = rgb(Theme.Buttons.Gold.Face)
local TAB_OFF = rgb(Theme.Buttons.Blue.Face)

local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = props.size
	l.Position = props.pos or UDim2.new(0, 0, 0, 0)
	l.Text = props.text or ""
	l.TextColor3 = props.color or WHITE
	l.TextScaled = true
	l.TextXAlignment = props.align or Enum.TextXAlignment.Left
	l.TextWrapped = props.wrap == true
	l.Name = props.name or "Label"
	styleText(l)
	limit(l, Theme.MinText, math.max(props.maxText or 22, Theme.MinText)) -- lisible sur telephone : >= 16 px
	l.Parent = parent
	return l
end

local function button(parent, text, size, pos, color, onClick)
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = pos
	b.BackgroundColor3 = color
	b.Text = text
	b.TextColor3 = WHITE
	b.TextScaled = true
	b.AutoButtonColor = true
	styleText(b)
	limit(b, Theme.MinText, 22)
	round(b, Theme.Radius.Button)
	local edge = Instance.new("UIStroke")
	edge.Color = rgb(Theme.UI.PanelEdge)
	edge.Thickness = 2
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Parent = b
	b.Parent = parent
	if onClick then
		b.Activated:Connect(onClick)
	end
	return b
end

-- deps = { getProgress = function() -> vue serveur (Progress.view) ou nil, requestProgress = function() | nil,
--          onEquip = function() | nil (ouvre l'equipement des skins existant) }
function ShopUI.new(gui: ScreenGui, deps)
	local self = setmetatable({}, ShopUI)
	self.gui = gui
	self.deps = deps or {}
	self.tab = nil
	self.page = 1
	self.open = false
	self.spinners = {} -- { camera, center, radius, height, angle }
	self.cardFrames = {}
	self.signature = nil
	self.connections = {}
	return self
end

function ShopUI:IsOpen()
	return self.open
end

-- Detruit les ViewportFrame de la page courante (budget) et arrete leur rotation.
function ShopUI:_clearCards()
	self.spinners = {}
	for _, f in ipairs(self.cardFrames) do
		f:Destroy()
	end
	self.cardFrames = {}
end

function ShopUI:_disconnect()
	for _, c in ipairs(self.connections) do
		c:Disconnect()
	end
	self.connections = {}
end

-- ===== Apercu 3D =====

local function templateFor(preview)
	local folder = ReplicatedStorage:FindFirstChild(ShopPreview.FOLDER)
	if not folder then
		return nil, false
	end
	local byKey = folder:FindFirstChild(preview.Template)
	if byKey then
		return byKey:Clone(), false
	end
	local bySpecies = preview.Species and folder:FindFirstChild(preview.Species)
	if bySpecies then
		return bySpecies:Clone(), true -- modele d'espece : recolore avec la couleur du skin
	end
	return nil, false
end

local function fallbackModel(preview)
	local model = Instance.new("Model")
	local colors = {
		Main = rgb(preview.Colors.Main),
		Dark = rgb(preview.Colors.Dark),
		Light = rgb(preview.Colors.Light),
	}
	for _, def in ipairs(preview.Parts or {}) do
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Material = Enum.Material.SmoothPlastic
		p.Size = Vector3.new(def.Size[1], def.Size[2], def.Size[3])
		p.CFrame = CFrame.new(def.Pos[1], def.Pos[2], def.Pos[3])
		p.Color = colors[def.Color] or colors.Main
		if def.Shape == "Sphere" or def.Shape == "Cylinder" then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = def.Shape == "Sphere" and Enum.MeshType.Sphere or Enum.MeshType.Cylinder
			mesh.Parent = p
		end
		p.Parent = model
	end
	return model
end

-- Cree le ViewportFrame d'une carte. Ne leve jamais d'erreur : en cas d'echec la carte garde son fond (icone texte).
function ShopUI:_viewport(parent, preview, icon)
	local ok, spinner = pcall(function()
		local vf = Instance.new("ViewportFrame")
		vf.Name = "Preview"
		vf.Size = UDim2.new(1, 0, 1, 0)
		vf.BackgroundTransparency = 1
		vf.Ambient = Color3.fromRGB(150, 150, 160)
		vf.LightColor = Color3.fromRGB(255, 244, 225)
		vf.LightDirection = Vector3.new(-1, -1.5, -0.6)
		vf.ZIndex = 26
		local model, tint = templateFor(preview)
		if model then
			for _, d in ipairs(model:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = true
					if tint then
						d.Color = d.Color:Lerp(rgb(preview.Colors.Main), 0.6)
					end
				end
			end
		else
			model = fallbackModel(preview)
		end
		model.Parent = vf
		local cf, size = model:GetBoundingBox()
		local camera = Instance.new("Camera")
		camera.FieldOfView = 40
		camera.Parent = vf
		vf.CurrentCamera = camera
		local radius = math.max(size.X, size.Y, size.Z) * 1.1 / math.tan(math.rad(camera.FieldOfView / 2)) * 0.75
		local sp =
			{ Camera = camera, Center = cf.Position, Radius = radius, Height = size.Y * 0.35, Angle = math.rad(35) }
		camera.CFrame = CFrame.lookAt(
			sp.Center + Vector3.new(math.sin(sp.Angle) * radius, sp.Height, math.cos(sp.Angle) * radius),
			sp.Center
		)
		vf.Parent = parent
		return sp
	end)
	if ok and spinner then
		table.insert(self.spinners, spinner)
		if icon then
			icon:Destroy() -- le rendu 3D remplace l'icone de repli
		end
	end
end

function ShopUI:_startSpin()
	table.insert(
		self.connections,
		RunService.Heartbeat:Connect(function(dt)
			for _, sp in ipairs(self.spinners) do
				sp.Angle += dt * ShopUI.SPIN_SPEED
				sp.Camera.CFrame = CFrame.lookAt(
					sp.Center + Vector3.new(math.sin(sp.Angle) * sp.Radius, sp.Height, math.cos(sp.Angle) * sp.Radius),
					sp.Center
				)
			end
		end)
	)
end

-- ===== Construction =====

function ShopUI:_build()
	local root = Instance.new("Frame")
	root.Name = "ShopUI"
	root.Size = UDim2.new(1, 0, 1, 0)
	root.BackgroundColor3 = Color3.new(0, 0, 0)
	root.BackgroundTransparency = 0.45
	root.ZIndex = 20
	root.Active = true -- bloque les clics vers le jeu
	root.Parent = self.gui
	self.root = root

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	-- position et taille : ShopUI:Layout (HudLayout.panel) : sous la barre Roblox, marges egales, 980 x 640 au plus
	panel.BackgroundColor3 = BG
	local panelEdge = Instance.new("UIStroke")
	panelEdge.Color = rgb(Theme.UI.PanelEdge)
	panelEdge.Thickness = Theme.Stroke.Panel
	panelEdge.Parent = panel
	panel.ZIndex = 21
	round(panel, Theme.Radius.Panel)
	panel.Parent = root
	self.panel = panel
	self:Layout()
	pcall(function()
		self.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			self:Layout()
		end)
	end)

	label(panel, {
		name = "Title",
		text = "BOUTIQUE",
		size = UDim2.new(0.5, -8, 0, 34),
		pos = UDim2.new(0, 16, 0, 10),
		color = GOLD,
		maxText = 28,
	})
	-- croix de fermeture (retour v95 R11) : 52 px, rouge, en haut a droite ; elle etait dessinee DERRIERE le panneau
	-- (ZIndex 1 < 21 sous un ScreenGui Global) : ZStack remonte tout le contenu. Echap et B de manette ferment aussi.
	local close = button(panel, "X", UDim2.new(0, 52, 0, 52), UDim2.new(1, -60, 0, 4), RED, function()
		if self.deps.onClose then
			self.deps.onClose()
		else
			self:Close()
		end
	end)
	close.Name = "Close"
	UIImageKit.closeImage(close)
	self.closeButton = close

	local tabBar = Instance.new("ScrollingFrame")
	tabBar.Name = "Tabs"
	tabBar.Size = UDim2.new(1, -32, 0, 38)
	tabBar.Position = UDim2.new(0, 16, 0, 52)
	tabBar.BackgroundTransparency = 1
	tabBar.ScrollBarThickness = 0
	tabBar.CanvasSize = UDim2.new(0, 0, 0, 0)
	tabBar.AutomaticCanvasSize = Enum.AutomaticSize.X
	tabBar.ScrollingDirection = Enum.ScrollingDirection.X
	tabBar.ZIndex = 22
	tabBar.Parent = panel
	local tl = Instance.new("UIListLayout")
	tl.FillDirection = Enum.FillDirection.Horizontal
	tl.Padding = UDim.new(0, 8)
	tl.Parent = tabBar
	self.tabBar = tabBar

	local grid = Instance.new("Frame")
	grid.Name = "Grid"
	grid.Position = UDim2.new(0, 16, 0, 98)
	grid.Size = UDim2.new(1, -32, 1, -98 - 88) -- pied (44) + ligne de message (24) + marges
	grid.BackgroundTransparency = 1
	grid.ZIndex = 22
	grid.ClipsDescendants = true
	grid.Parent = panel
	self.grid = grid

	local footer = Instance.new("Frame")
	footer.Name = "Footer"
	footer.Size = UDim2.new(1, -32, 0, 44)
	footer.Position = UDim2.new(0, 16, 1, -52)
	footer.BackgroundTransparency = 1
	footer.ZIndex = 22
	footer.Parent = panel
	self.footer = footer
	self.prev = button(footer, "<", UDim2.new(0, 48, 1, 0), UDim2.new(0, 0, 0, 0), BLUE, function()
		self.page -= 1
		self:_render()
	end)
	self.pageLabel = label(footer, {
		name = "Page",
		text = "1/1",
		size = UDim2.new(0, 48, 1, 0),
		pos = UDim2.new(0, 52, 0, 0),
		align = Enum.TextXAlignment.Center,
	})
	self.next = button(footer, ">", UDim2.new(0, 48, 1, 0), UDim2.new(0, 104, 0, 0), BLUE, function()
		self.page += 1
		self:_render()
	end)
	self.equipButton = button(
		footer,
		"ÉQUIPER MES SKINS",
		UDim2.new(0, 190, 1, 0),
		UDim2.new(1, -190, 0, 0),
		GREEN,
		function()
			if self.deps.onEquip then
				self:Close()
				self.deps.onEquip()
			end
		end
	)
	-- message de retour sur sa PROPRE ligne au-dessus du pied : largeur toujours positive (telephone portrait compris)
	self.message = label(panel, {
		name = "Message",
		text = "",
		size = UDim2.new(1, -32, 0, 24),
		pos = UDim2.new(0, 16, 1, -80),
		color = GOLD,
		wrap = true,
		maxText = 16,
	})
	self.message.ZIndex = 22

	panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if self.open then
			self:_render()
		end
	end)
	ZStack.watch(root)
end

function ShopUI:_renderTabs(tabs)
	for _, c in ipairs(self.tabBar:GetChildren()) do
		if c:IsA("TextButton") then
			c:Destroy()
		end
	end
	for _, tab in ipairs(tabs) do
		local on = tab.Id == self.tab
		local b = button(
			self.tabBar,
			tab.Label,
			UDim2.new(0, 110, 1, 0),
			UDim2.new(0, 0, 0, 0),
			on and TAB_ON or TAB_OFF,
			function()
				self.tab = tab.Id
				self.page = 1
				self:_render()
			end
		)
		b.TextColor3 = on and BG or WHITE
	end
end

local STATE_COLOR = {
	available = GREEN,
	owned = GREY,
	locked = GREY,
	soon = GREY,
	off_sale = GREY,
	unavailable = GREY,
}

function ShopUI:_card(card, width, height, x, y)
	local f = Instance.new("Frame")
	f.Name = "Card_" .. card.Key
	f.Size = UDim2.new(0, width, 0, height)
	f.Position = UDim2.new(0, x, 0, y)
	f.BackgroundColor3 = CARD
	f.ZIndex = 23
	round(f, 10)
	f.Parent = self.grid
	table.insert(self.cardFrames, f)

	local stageH = math.floor(height * 0.42)
	local stage = Instance.new("Frame")
	stage.Name = "Stage"
	stage.Size = UDim2.new(1, -12, 0, stageH)
	stage.Position = UDim2.new(0, 6, 0, 6)
	stage.BackgroundColor3 = STAGE
	stage.ZIndex = 24
	round(stage, 8)
	stage.Parent = f
	-- repli visible sous le ViewportFrame (si le rendu echoue, la carte reste lisible)
	local icon = label(stage, {
		name = "Icon",
		text = string.upper(string.sub(card.Name, 1, 1)),
		size = UDim2.new(1, 0, 1, 0),
		align = Enum.TextXAlignment.Center,
		maxText = 48,
	})
	icon.ZIndex = 24
	if card.Preview then
		self:_viewport(stage, card.Preview, icon)
	end

	local textTop = stageH + 10
	label(f, {
		name = "Name",
		text = card.Name,
		size = UDim2.new(1, -12, 0, 22),
		pos = UDim2.new(0, 6, 0, textTop),
		wrap = false,
		maxText = 18,
	}).ZIndex =
		24
	-- prix : Robux (vert, « R$ ») et pieces (or) ne se ressemblent jamais
	local priceColor = card.Price.Kind == "coins" and GOLD or ROBUX
	local badge = Instance.new("Frame")
	badge.Name = "PriceBadge"
	badge.Size = UDim2.new(0, math.min(width - 12, 112), 0, 22)
	badge.Position = UDim2.new(0, 6, 0, textTop + 24)
	badge.BackgroundColor3 = BG
	badge.ZIndex = 24
	round(badge, 11)
	local stroke = Instance.new("UIStroke")
	stroke.Color = priceColor
	stroke.Thickness = 2
	stroke.Parent = badge
	badge.Parent = f
	label(badge, {
		name = "PriceText",
		text = card.Price.Text,
		size = UDim2.new(1, -8, 1, 0),
		pos = UDim2.new(0, 4, 0, 0),
		color = priceColor,
		align = Enum.TextXAlignment.Center,
		maxText = 16,
	}).ZIndex =
		25
	local lines = {}
	for i = 1, math.min(2, #card.Contents) do
		table.insert(lines, card.Contents[i])
	end
	local info = label(f, {
		name = "Contents",
		text = table.concat(lines, " · "),
		size = UDim2.new(1, -12, 0, math.max(14, height - (textTop + 52) - 40)),
		pos = UDim2.new(0, 6, 0, textTop + 50),
		color = WHITE:Lerp(BG, 0.25),
		wrap = true,
		minText = 9,
		maxText = 13,
	})
	info.ZIndex = 24
	info.TextYAlignment = Enum.TextYAlignment.Top
	local action = button(
		f,
		card.StateLabel,
		UDim2.new(1, -12, 0, 32),
		UDim2.new(0, 6, 1, -38),
		STATE_COLOR[card.State] or GREY,
		function()
			if ShopModel.canRequestPurchase(card) then
				self:_confirm(card.Key)
			end
		end
	)
	action.Name = "Action"
	action.ZIndex = 25
	action.Active = card.CanBuy
	action.AutoButtonColor = card.CanBuy
	if not card.CanBuy then
		action.TextTransparency = 0.25
	end
end

function ShopUI:_cards()
	return ShopModel.cards(self.deps.getProgress and self.deps.getProgress() or nil)
end

function ShopUI:_render()
	if not self.open then
		return
	end
	local all = ShopModel.visibleCards(self:_cards(), Launch.on("SOON_ITEMS"))
	local tabs = ShopModel.tabs(all)
	if #tabs == 0 then
		self.message.Text = "Boutique indisponible, réessaie."
		return
	end
	local valid = false
	for _, t in ipairs(tabs) do
		valid = valid or t.Id == self.tab
	end
	if not valid then
		self.tab = tabs[1].Id
		self.page = 1
	end
	self:_renderTabs(tabs)
	self:_clearCards()
	local list = ShopModel.filter(all, self.tab)
	local width = self.grid.AbsoluteSize.X
	local cols = ShopModel.columns(width + ShopModel.MARGIN * 2)
	local cardW = ShopModel.cardWidth(width + ShopModel.MARGIN * 2, cols)
	local rows = ShopModel.ROWS_PER_PAGE
	local gap = ShopModel.GAP
	local cardH = math.max(190, math.floor((self.grid.AbsoluteSize.Y - gap * (rows - 1)) / rows))
	local page = ShopModel.page(list, self.page, ShopModel.perPage(cols))
	self.page = page.Page
	for i, card in ipairs(page.Items) do
		local col = (i - 1) % cols
		local row = math.floor((i - 1) / cols)
		self:_card(card, cardW, cardH, col * (cardW + gap), row * (cardH + gap))
	end
	self.pageLabel.Text = page.Page .. "/" .. page.Pages
	self.prev.Visible = page.Page > 1
	self.next.Visible = page.Page < page.Pages
	self.pageLabel.Visible = page.Pages > 1
	self.equipButton.Visible = self.deps.onEquip ~= nil and self.tab == "skins"
	-- ÉQUIPER MES SKINS a droite, jamais sur la pagination « < 1/2 > » (152 px) : largeur bornee par le pied
	local footerW = self.footer.AbsoluteSize.X
	local equipW = math.clamp(footerW - 160, 90, 190)
	self.equipButton.Size = UDim2.new(0, equipW, 1, 0)
	self.equipButton.Position = UDim2.new(1, -equipW, 0, 0)
	-- signature : evite de tout redessiner si rien n'a change cote serveur
	local progress = self.deps.getProgress and self.deps.getProgress() or nil
	self.signature = ShopUI.signature(progress)
	ZStack.fix(self.root)
end

function ShopUI.signature(progress)
	if type(progress) ~= "table" then
		return "-"
	end
	return table.concat({
		table.concat(progress.OwnedPasses or {}, ","),
		table.concat(progress.Skins or {}, ","),
		tostring(progress.Board and progress.Board.MuleForever),
	}, "|")
end

-- ===== Confirmation et achat =====

function ShopUI:_closeConfirm()
	if self.confirmFrame then
		self.confirmFrame:Destroy()
		self.confirmFrame = nil
	end
end

function ShopUI:_confirm(key)
	self:_closeConfirm()
	local card
	for _, c in ipairs(self:_cards()) do
		if c.Key == key then
			card = c
		end
	end
	if not ShopModel.canRequestPurchase(card) then
		return
	end
	local dim = Instance.new("Frame")
	dim.Name = "Confirm"
	dim.Size = UDim2.new(1, 0, 1, 0)
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 0.4
	dim.ZIndex = 40
	dim.Active = true
	dim.Parent = self.root
	self.confirmFrame = dim
	local box = Instance.new("Frame")
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.new(0.5, 0, 0.5, 0)
	box.Size = UDim2.new(1, -64, 0, 280)
	box.BackgroundColor3 = BG
	box.ZIndex = 41
	round(box, 12)
	local sc = Instance.new("UISizeConstraint")
	sc.MaxSize = Vector2.new(420, 340)
	sc.Parent = box
	box.Parent = dim
	label(box, {
		text = card.Name,
		size = UDim2.new(1, -24, 0, 30),
		pos = UDim2.new(0, 12, 0, 12),
		color = GOLD,
		maxText = 24,
	}).ZIndex =
		42
	label(box, {
		text = card.Price.Text,
		size = UDim2.new(1, -24, 0, 26),
		pos = UDim2.new(0, 12, 0, 46),
		color = card.Price.Kind == "coins" and GOLD or ROBUX,
		maxText = 22,
	}).ZIndex =
		42
	local body = label(box, {
		text = table.concat(card.Contents, "\n") .. "\nAchat facultatif : Roblox te demandera de confirmer.",
		size = UDim2.new(1, -24, 1, -170),
		pos = UDim2.new(0, 12, 0, 80),
		wrap = true,
		minText = 11,
		maxText = 16,
	})
	body.ZIndex = 42
	body.TextYAlignment = Enum.TextYAlignment.Top
	button(box, "ANNULER", UDim2.new(0.5, -18, 0, 44), UDim2.new(0, 12, 1, -56), GREY, function()
		self:_closeConfirm()
	end).ZIndex =
		42
	button(box, "ACHETER", UDim2.new(0.5, -18, 0, 44), UDim2.new(0.5, 6, 1, -56), GREEN, function()
		self:_closeConfirm()
		self:_purchase(key)
	end).ZIndex =
		42
end

-- Ouvre l'invite Roblox. Aucun octroi ici : le serveur accorde sur recu confirme.
function ShopUI:_purchase(key)
	local progress = self.deps.getProgress and self.deps.getProgress() or nil
	local product = ShopCatalog.byKey(key)
	if not product or ShopModel.state(product, progress) ~= "available" then
		self.message.Text = "Cet article n'est pas disponible."
		return
	end
	local ok, MarketplaceService = pcall(function()
		return game:GetService("MarketplaceService")
	end)
	if not (ok and product.Id) then
		self.message.Text = "Achat indisponible pour le moment."
		return
	end
	local player = Players.LocalPlayer
	local fired = pcall(function()
		if product.Kind == "GamePass" then
			MarketplaceService:PromptGamePassPurchase(player, product.Id)
		else
			MarketplaceService:PromptProductPurchase(player, product.Id)
		end
	end)
	self.message.Text = fired and "Valide l'achat dans la fenêtre Roblox." or "Achat impossible pour le moment."
end

-- ===== Ouverture / fermeture =====

-- Panneau dans la zone sure (retour v98 S2) : jamais sur la barre Roblox ; presque tout l'ecran (grille de cartes).
function ShopUI:Layout()
	if not self.panel then
		return
	end
	local size = self.gui.AbsoluteSize
	local P = HudLayout.panel(size.X, size.Y, UiKit.insets(), { frac = 0.96, maxW = 980, maxH = 640, minH = 300 })
	UiKit.place(self.panel, P)
end

function ShopUI:Open()
	if self.open then
		return
	end
	self.open = true
	if not self.root then
		self:_build()
	end
	self.root.Visible = true
	if self.deps.requestProgress then
		self.deps.requestProgress()
	end
	self:_startSpin()
	local acc = 0
	table.insert(
		self.connections,
		RunService.Heartbeat:Connect(function(dt)
			acc += dt
			if acc >= ShopUI.POLL_SECONDS then
				acc = 0
				local progress = self.deps.getProgress and self.deps.getProgress() or nil
				if ShopUI.signature(progress) ~= self.signature then
					self:_render()
				end
			end
		end)
	)
	task.defer(function()
		self:_render() -- apres le premier calcul de taille
	end)
end

function ShopUI:Close()
	if not self.open then
		return
	end
	self.open = false
	self:_closeConfirm()
	self:_disconnect()
	self:_clearCards()
	if self.root then
		self.root:Destroy()
		self.root = nil
	end
end

return ShopUI
