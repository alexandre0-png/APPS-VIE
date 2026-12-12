-- ZooUI : interface client du zoo evolutif (PC + mobile). Dessine uniquement ce que le serveur envoie (ZooView) et
-- n'envoie que des intentions { action, identifiants, cases } sur le remote ZooAction. Aucun montant, prix ni temps
-- ne part du client : un bouton grise est un confort, le serveur revalide tout.
-- Un seul « MON ZOO ». Sortie basique (drapeau Launch ZOO_TABS_ADVANCED = false) : deux onglets, ZOO (recette a
-- encaisser, coffre, nettoyage, zones du bateau a ouvrir) et HABITATS (ameliorer). Avec le drapeau : renommage, style,
-- statistiques, decoration, CONSTRUIRE, BOUTIQUE et CALENDRIER reviennent (code inchange, seulement masque).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local ZooData = require(WildRush:WaitForChild("ZooData"))
local Model = require(WildRush:WaitForChild("ZooUIModel"))
local Theme = require(WildRush:WaitForChild("Theme"))
local Launch = require(WildRush:WaitForChild("Launch"))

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

local WHITE = rgb(Theme.Palette.White)
local BG = rgb(Theme.Palette.Outline) -- fond des panneaux (contour sombre)
local ROW = BG:Lerp(WHITE, 0.08) -- lignes : contour sombre un peu eclairci
local BLUE = rgb(Theme.Button.Blue)
local GREEN = rgb(Theme.Button.Green)
local RED = rgb(Theme.Button.Red)
local GREY = Color3.fromRGB(80, 80, 80) -- etat desactive (hors palette)
local GOLD = rgb(Theme.Palette.GuideYellow) -- pieces, selection, curseur
local MESSAGE = rgb(Theme.Palette.GuideYellow) -- messages de retour
local GRASS = rgb(Theme.Palette.Olive) -- fond du plan du zoo
local CYAN = rgb(Theme.Palette.Cyan) -- ligne d'avantage atteinte
local CYAN_DULL = rgb(Theme.Palette.CyanDull) -- ligne d'avantage future
local SLATE = rgb(Theme.Palette.SlateBlue) -- panneau de l'ecran d'habitat
local BRICK = rgb(Theme.Palette.Brick) -- bouton Retour
local DARK = rgb(Theme.Palette.Outline) -- texte sombre sur fond clair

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
	limit.MinTextSize = 14
	limit.MaxTextSize = 24
	limit.Parent = l
	styleText(l)
	if opts.plain then
		l.TextStrokeTransparency = 1 -- texte sombre sur fond clair : pas de contour
	end
	l.TextXAlignment = opts.align or Enum.TextXAlignment.Left
	l.Parent = parent
	return l
end

local function button(parent, text, position, size, color, enabled, onClick)
	local b = Instance.new("TextButton")
	b.Position = position
	b.Size = size
	b.Text = text
	b.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MinTextSize = 14
	limit.MaxTextSize = 24
	limit.Parent = b
	styleText(b)
	b.TextColor3 = WHITE
	b.BackgroundColor3 = enabled and color or GREY
	b.AutoButtonColor = enabled
	b.Parent = parent
	round(b, 8)
	if enabled and onClick then
		b.Activated:Connect(onClick)
	end
	return b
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
	self.detailMode = "perks" -- "perks" (9 niveaux) ou "decor" (decoration)
	self.selectedUid = nil
	self.selectedItem = nil -- objet de zoo choisi pour la pose
	self.cursor = { x = 4, z = 6 }
	self.token = 0

	local root = Instance.new("Frame")
	root.Name = "ZooRoot"
	root.Position = UDim2.new(0.04, 0, 0.05, 0)
	root.Size = UDim2.new(0.92, 0, 0.9, 0)
	root.BackgroundColor3 = BG
	root.BackgroundTransparency = 0.1 -- sombre mais jamais opaque : le decor reste devine derriere
	root.Visible = false
	root.Active = true -- un toucher sur le panneau ne traverse jamais vers JOUER
	root.ZIndex = ZooUI.BASE_Z
	root.Parent = gui
	round(root, 16)
	self.root = root
	-- Empilement : sous un ScreenGui en ZIndexBehavior Global, un enfant a ZIndex 1 passe DERRIERE le panneau (ZIndex 20)
	-- et le joueur ne voit qu'un rectangle noir. Chaque descendant recoit donc BASE_Z + sa profondeur (sans effet en Sibling).
	root.DescendantAdded:Connect(function(d)
		if d:IsA("GuiObject") then
			d.ZIndex = ZooUI.zFor(d, root)
		end
	end)

	self.title = label(root, "MON ZOO", UDim2.new(0.03, 0, 0.012, 0), UDim2.new(0.4, 0, 0.065, 0))
	self.title.Name = "Title"
	self.coinsLabel = label(
		root,
		"",
		UDim2.new(0.45, 0, 0.012, 0),
		UDim2.new(0.55, -64, 0.065, 0),
		{ color = GOLD, align = Enum.TextXAlignment.Right }
	)
	self.coinsLabel.Name = "Coins"
	local close = button(root, "X", UDim2.new(1, -56, 0, 6), UDim2.fromOffset(48, 48), RED, true, function()
		self:Close()
	end)
	close.Name = "Close"

	self.tabBar = Instance.new("Frame")
	self.tabBar.Name = "Tabs"
	self.tabBar.Position = UDim2.new(0.02, 0, 0.085, 0)
	self.tabBar.Size = UDim2.new(0.96, 0, 0.065, 0)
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
	self.content.Position = UDim2.new(0.02, 0, 0.16, 0)
	self.content.Size = UDim2.new(0.96, 0, 0.72, 0)
	self.content.BackgroundTransparency = 1
	self.content.BorderSizePixel = 0
	self.content.ScrollBarThickness = 8
	self.content.CanvasSize = UDim2.new(0, 0, 0, 0)
	self.content.AutomaticCanvasSize = Enum.AutomaticSize.Y
	self.content.Parent = root
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = self.content

	self.message = label(root, "", UDim2.new(0.03, 0, 0.9, 0), UDim2.new(0.94, 0, 0.08, 0), { color = MESSAGE })
	self.message.Name = "Message"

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
	self.openedAt = os.clock()
	self:SetMessage("")
	self.root.Visible = true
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
end

function ZooUI:SetTab(id)
	self.tab = id
	self.detail = nil
	self.detailMode = "perks"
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
	row.Parent = self.content
	round(row, 10)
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
	self.coinsLabel.Text = string.format("PIÈCES : %s", Model.number(self.getCoins()))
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
		b.BackgroundColor3 = id == self.tab and GREEN or BLUE
	end
	self:Clear()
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
		elseif self.detail then
			self:RenderPerks()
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
	order += 1
	self:Row(order, string.format("Recette du zoo : %s pièces", Model.number(m.Cash)), {
		{
			text = "ENCAISSER",
			enabled = m.CanCollect,
			onClick = function()
				self:Send({ action = "collect" })
			end,
			color = GREEN,
		},
	})
	order = self:RenderZones(order)
	if not advanced then
		return
	end
	-- identite : nom (saisie + renommage valide cote serveur) et theme general
	order += 1
	local nameRow = self:Row(
		order,
		"Nom : "
			.. id.Name
			.. string.format(
				" (renommage%s restant%s : %d)",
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
	self:Row(order, "Style du zoo : " .. id.ThemeName, {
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
		self:Row(order, string.format("%s : %s", line[1], line[2]), nil, 40)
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
	label(chart, "Revenus : 7 derniers jours", UDim2.new(0.02, 0, 0, 0), UDim2.new(0.96, 0, 0.25, 0))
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
		string.format("Coffre du zoo niveau %d : plafond hors ligne %s", m.Chest, Model.duration(m.OfflineCap)),
		m.ChestNextCost
				and {
					{
						text = m.ChestLocked and ("Verrouillé : " .. (m.ChestIsland or ""))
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
function ZooUI:RenderZones(order)
	local zones = self.opts.getZones and self.opts.getZones()
	if type(zones) ~= "table" then
		return order
	end
	for _, zone in ipairs(zones) do
		if zone.Soon and not Launch.on("SOON_ITEMS") then
			continue
		end
		order += 1
		local row = nil
		if zone.Unlocked then
			row = self:Row(order, string.format("Zone %s : ouverte", zone.Name), nil, 44)
		elseif zone.CanUnlock then
			row = self:Row(order, string.format("Zone %s", zone.Name), {
				{
					text = "OUVRIR " .. Model.number(zone.Cost or 0),
					enabled = true,
					onClick = function()
						if self.opts.unlockZone then
							self.opts.unlockZone(zone.Id)
						end
					end,
					color = GREEN,
				},
			}, 56)
		else
			row = self:Row(order, string.format("Zone %s : %s", zone.Name, tostring(zone.Label or "fermée")), nil, 56)
		end
		row.Name = "Zone_" .. tostring(zone.Id)
	end
	return order
end

-- ONGLET HABITATS ----------------------------------------------------------------------------------------

function ZooUI:RenderHabitats()
	self.title.Text = "HABITATS"
	local rows = Model.habitats(self.view, self.getCoins())
	if #rows == 0 then
		self:Row(0, "Aucun habitat : capture une espèce pour ouvrir son enclos.")
		return
	end
	for i, h in ipairs(rows) do
		local advanced = Launch.on("ZOO_TABS_ADVANCED")
		local text = string.format("%s : %s", h.Name, h.Summary)
		if advanced then
			text ..= "\nStyle : " .. h.StyleName
		end
		if h.Upgrade then
			text ..= "\n" .. h.Upgrade
		end
		if h.Warning then
			text ..= "\nAttention : " .. h.Warning
		end
		local buttons = not advanced and {}
			or {
				{
					text = "STYLE",
					enabled = h.NextStyle ~= nil,
					onClick = function()
						self:Send({ action = "setStyle", species = h.Id, style = h.NextStyle })
					end,
				},
				{
					text = "DÉCORER",
					enabled = true,
					onClick = function()
						self.detail = h.Id
						self.detailMode = "decor"
						self:Render()
					end,
				},
			}
		if h.NextCost then
			table.insert(buttons, 1, {
				text = "AMÉLIORER " .. Model.number(h.NextCost),
				enabled = h.CanUpgrade,
				onClick = function()
					self:Send({ action = "upgrade", species = h.Id })
				end,
				color = GREEN,
			})
		else
			text ..= "\n(niveau maximum)"
		end
		local row = self:Row(i, text, buttons, 92)
		-- toucher l'habitat (zone du texte) ouvre l'ecran « Habitat des X » ; les boutons gardent leur zone
		local open = Instance.new("TextButton")
		open.Name = "Open_" .. h.Id
		open.BackgroundTransparency = 1
		open.Text = ""
		open.Position = UDim2.new(0, 0, 0, 0)
		open.Size = UDim2.new(0.96 - (#buttons == 1 and 0.34 or 0.22) * #buttons, 0, 1, 0)
		open.Parent = row
		open.Activated:Connect(function()
			self.detail = h.Id
			self.detailMode = "perks"
			self:Render()
		end)
	end
end

-- Pastille coloree arrondie portant un texte (numero de niveau, coche).
local function badge(parent, name, text, position, size, color, textColor)
	local f = Instance.new("Frame")
	f.Name = name
	f.Position = position
	f.Size = size
	f.BackgroundColor3 = color
	f.Parent = parent
	round(f, 10)
	label(
		f,
		text,
		UDim2.new(0, 0, 0, 0),
		UDim2.new(1, 0, 1, 0),
		{ color = textColor, align = Enum.TextXAlignment.Center }
	)
	return f
end

local PERK_FILL = { current = Color3.fromRGB(255, 240, 170), reached = CYAN, next = CYAN, locked = CYAN_DULL }

-- ECRAN « HABITAT DES X » : bandeau titre, niveau et revenu, 9 lignes Lv 9 -> Lv 1, bouton Retour brique.
function ZooUI:RenderPerks()
	local d = Model.habitatDetail(self.view, self.detail, self.getCoins())
	if not d then
		self.detail = nil
		self:RenderHabitats()
		return
	end
	self.title.Text = "HABITATS"
	local order = 0
	local function upgrade()
		self:Send({ action = "upgrade", species = d.Id })
	end

	-- bandeau titre sombre (texte blanc gras a contour sombre)
	local banner = Instance.new("Frame")
	banner.Name = "HabitatBanner"
	banner.LayoutOrder = order
	banner.Size = UDim2.new(1, -12, 0, 56)
	banner.BackgroundColor3 = DARK
	banner.Parent = self.content
	round(banner, 12)
	local bt = label(
		banner,
		d.Title,
		UDim2.new(0.03, 0, 0.08, 0),
		UDim2.new(0.94, 0, 0.84, 0),
		{ align = Enum.TextXAlignment.Center }
	)
	bt.Name = "HabitatTitle"

	-- panneau gris-bleu : niveau, revenu, amelioration
	order += 1
	local info = Instance.new("Frame")
	info.Name = "HabitatInfo"
	info.LayoutOrder = order
	info.Size = UDim2.new(1, -12, 0, 84)
	info.BackgroundColor3 = SLATE
	info.Parent = self.content
	round(info, 12)
	local lv = label(info, d.LevelText, UDim2.new(0.03, 0, 0.06, 0), UDim2.new(0.3, 0, 0.46, 0), { color = GOLD })
	lv.Name = "LevelText"
	local inc = label(info, d.IncomeText, UDim2.new(0.03, 0, 0.52, 0), UDim2.new(0.55, 0, 0.42, 0))
	inc.Name = "IncomeText"
	local up
	if d.UpgradeText then
		up = button(
			info,
			d.UpgradeText,
			UDim2.new(0.6, 0, 0.14, 0),
			UDim2.new(0.38, 0, 0.72, 0),
			GREEN,
			d.CanUpgrade,
			upgrade
		)
	else
		up = button(info, "NIVEAU MAX", UDim2.new(0.6, 0, 0.14, 0), UDim2.new(0.38, 0, 0.72, 0), GREY, false)
	end
	up.Name = "UpgradeTop"

	-- bascule NIVEAUX / DECORER : seulement avec la partie avancee du zoo (la decoration renvoie a la BOUTIQUE et au
	-- CALENDRIER, masques par ZOO_TABS_ADVANCED = false)
	if Launch.on("ZOO_TABS_ADVANCED") then
		order += 1
		local modes = Instance.new("Frame")
		modes.Name = "HabitatModes"
		modes.LayoutOrder = order
		modes.Size = UDim2.new(1, -12, 0, 44)
		modes.BackgroundTransparency = 1
		modes.Parent = self.content
		button(modes, "NIVEAUX", UDim2.new(0, 0, 0, 0), UDim2.new(0.49, 0, 1, 0), GREEN, false)
		button(modes, "DÉCORER", UDim2.new(0.51, 0, 0, 0), UDim2.new(0.49, 0, 1, 0), BLUE, true, function()
			self.detailMode = "decor"
			self:Render()
		end)
	end

	-- les 9 lignes, Lv 9 en haut
	for _, r in ipairs(d.Rows) do
		order += 1
		local row = Instance.new("Frame")
		row.Name = "Perk_Lv" .. r.Level
		row.LayoutOrder = order
		row.Size = UDim2.new(1, -12, 0, 76)
		row.BackgroundColor3 = PERK_FILL[r.State]
		row.Parent = self.content
		round(row, 14)
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = r.State == "current" and 4 or 2
		stroke.Color = r.State == "current" and GOLD or DARK
		stroke.Transparency = r.State == "locked" and 0.5 or 0
		stroke.Parent = row
		local pastille = r.State == "locked" and GREY or ((r.State == "next") and BLUE or GREEN)
		badge(row, "Level", r.Label, UDim2.new(0.02, 0, 0.14, 0), UDim2.new(0.17, 0, 0.72, 0), pastille, WHITE)
		local right = r.ButtonText and 0.34 or 0.1 -- place reservee a droite : bouton ou coche
		local tx = label(
			row,
			r.Text,
			UDim2.new(0.22, 0, 0.06, 0),
			UDim2.new(0.76 - right, 0, 0.88, 0),
			{ color = DARK, plain = true }
		)
		tx.Name = "PerkText"
		if r.ButtonText then
			local b = button(
				row,
				r.ButtonText,
				UDim2.new(0.64, 0, 0.16, 0),
				UDim2.new(0.34, 0, 0.68, 0),
				GREEN,
				r.ButtonEnabled,
				upgrade
			)
			b.Name = "UpgradeRow"
		elseif r.State == "reached" or r.State == "current" then
			local ck = label(
				row,
				"OK",
				UDim2.new(0.88, 0, 0.1, 0),
				UDim2.new(0.1, 0, 0.8, 0),
				{ color = GREEN, align = Enum.TextXAlignment.Center }
			)
			ck.Name = "Check"
		elseif r.Locked then
			local lock = label(
				row,
				"FERMÉ",
				UDim2.new(0.88, 0, 0.1, 0),
				UDim2.new(0.1, 0, 0.8, 0),
				{ color = DARK, align = Enum.TextXAlignment.Center }
			)
			lock.Name = "Lock"
			lock.TextTransparency = 0.4
		end
	end

	-- grand bouton Retour brique
	order += 1
	local back = button(self.content, "RETOUR", UDim2.new(0, 0, 0, 0), UDim2.new(1, -12, 0, 64), BRICK, true, function()
		self.detail = nil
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
	self.title.Text = "DÉCORER : " .. string.upper(d.Name)
	local order = 0
	self:Row(order, "Retour à la liste des habitats", {
		{
			text = "NIVEAUX",
			enabled = true,
			onClick = function()
				self.detailMode = "perks"
				self:Render()
			end,
		},
		{
			text = "RETOUR",
			enabled = true,
			onClick = function()
				self.detail = nil
				self.detailMode = "perks"
				self:Render()
			end,
		},
	}, 44)
	for _, c in ipairs(d.Current) do
		order += 1
		self:Row(order, "Posé : " .. c.Name, {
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
		self:Row(order, string.format("%s  (x%d, style %s)", a.Name, a.Owned, a.Style or "—"), {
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
		self:Row(order, "Aucune décoration d'enclos possédée : va à la BOUTIQUE ou au CALENDRIER.")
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
	self:Row(order, string.format("Case choisie : %d, %d (grille %dx%d)", self.cursor.x, self.cursor.z, size, size), {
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
			"Sélection : "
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
	self:Row(order, "Objets à poser (choisis puis pose sur la case choisie) :", nil, 36)
	for _, p in ipairs(placeable) do
		order += 1
		local stock = p.Unlimited and "illimité" or ("x" .. p.Owned)
		local chosen = self.selectedItem == p.Id
		self:Row(order, string.format("%s  (%s, %dx%d)%s", p.Name, stock, p.W, p.H, chosen and "  ◀ choisi" or ""), {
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
		self:Row(order, string.format("%d enclos non posé(s) : les visiteurs ne les voient pas.", #unplaced), {
			{
				text = "POSER AUTO",
				enabled = true,
				color = GREEN,
				onClick = function()
					self:Send({ action = "autoPlace" })
				end,
			},
		})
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
		self:Row(order, "Changer l'entrée : " .. g.Name, {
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
		local text = string.format("%s  [%s]  possédé : %d\n%s", r.Name, r.Style or "—", r.Owned, r.Label)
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
	self.title.Text = string.format("CALENDRIER : CYCLE %d", cal.Cycle or 1)
	self:Row(
		0,
		string.format(
			"Jour %d sur 30 — renouvellement dans %d jour(s). Les objets obtenus sont conservés.",
			cal.Today or 1,
			cal.DaysLeft or 0
		),
		nil,
		44
	)
	for _, r in ipairs(cal.Rows) do
		local text = string.format("Jour %d : %s (%s)%s", r.Day, r.Name, r.Theme, r.Today and "  ◀ aujourd'hui" or "")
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
