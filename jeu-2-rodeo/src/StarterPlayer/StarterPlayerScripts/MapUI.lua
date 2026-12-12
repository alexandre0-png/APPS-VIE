-- MapUI : ecran Carte. Retour joueur v76 : « la carte, on voit rien » (ancienne version : mer + ile grise + trajet dessine
-- sur une petite vue, textes mis a l'echelle, illisible sur telephone). Nouvelle version, une seule colonne scrollable :
--   en-tete : titre « CARTE DES ÎLES » + grand bouton fermer ✕ (>= 48 px) ;
--   bouton RÉCOMPENSES (caisses de niveau, CrateUI) ;
--   5 cartes d'ile dans l'ordre (Savane, Jungle, Montagnes glacees, Terrains polaires, Antique) : nom, etat
--   VERROUILLÉE / OUVERTE / TERMINÉE (pastille de couleur + texte), « Niveau n/5 », « Boss : ... » ;
--   sous l'ile active : les 5 niveaux en pastilles (✔ / numero / gris), « Prochain arrêt », recompense, checklist, JOUER.
-- Police >= 18 px (MapModel.layout), texte blanc sur fond sombre opaque (contraste fort). Dessine seulement la vue du
-- serveur (Progress) ; n'envoie rien (Jouer et fermer sont des rappels).
-- NON VERIFIE hors Studio : le rendu reel (jamais vu) ; la structure et les textes sont testes sous Lune (runtime.luau).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local Theme = require(WildRush:WaitForChild("Theme"))
local Islands = require(WildRush:WaitForChild("Islands"))
local MapModel = require(script.Parent:WaitForChild("MapModel"))
local QuestModel = require(script.Parent:WaitForChild("QuestModel"))
local CrateUI = require(script.Parent:WaitForChild("CrateUI"))

-- noms des boss finaux (facultatif : un echec de chargement laisse « Boss : ? »)
local BOSS_NAMES = {}
pcall(function()
	local BossRoster = require(WildRush:WaitForChild("BossRoster"))
	local LionBoss = require(WildRush:WaitForChild("LionBoss"))
	for _, id in ipairs(Islands.Order) do
		local final = BossRoster.final(id)
		local def = final and LionBoss.BOSSES[final]
		BOSS_NAMES[id] = def and def.Name or final
	end
end)

local MapUI = {}
MapUI.__index = MapUI

local FONT = (function()
	local ok, font = pcall(function()
		return Enum.Font[Theme.Font]
	end)
	return ok and font or Enum.Font.GothamBold
end)()
local function rgb(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end
local function round(instance, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local DARK = rgb(Theme.Palette.Outline)
local CARD = Color3.fromRGB(58, 46, 36)
local CARD_ACTIVE = Color3.fromRGB(70, 60, 30)
local WHITE = rgb(Theme.Palette.White)
local YELLOW = rgb(Theme.Palette.GuideYellow)
local GREEN = rgb(Theme.Palette.CheckGreen)
local PATH = rgb(Theme.Palette.PathYellow)
local LOCK = rgb(Theme.Palette.LockGrey)
local BRICK = rgb(Theme.Palette.Brick)
local BUTTON_GREEN = rgb(Theme.Button.Green)

-- Texte a taille FIXE (jamais mis a l'echelle sous 18 px) ; contour sombre leger.
local function text(parent, props)
	local l = Instance.new("TextLabel")
	l.Name = props.name or "Text"
	l.BackgroundTransparency = 1
	l.TextColor3 = props.color or WHITE
	l.TextScaled = false
	l.TextSize = props.size or 18
	l.TextWrapped = true
	l.TextXAlignment = props.align or Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Center
	l.Text = props.text or ""
	l.Font = FONT
	l.TextStrokeColor3 = DARK
	l.TextStrokeTransparency = 0.4
	l.Position = props.position or UDim2.new(0, 0, 0, 0)
	l.Size = props.dim or UDim2.new(1, 0, 0, (props.size or 18) + 8)
	l.LayoutOrder = props.order or 0
	l.Parent = parent
	return l
end

local function button(parent, name, label, color, size)
	local b = Instance.new("TextButton")
	b.Name = name
	b.Text = label
	b.BackgroundColor3 = color
	b.TextColor3 = WHITE
	b.TextScaled = false
	b.TextSize = size
	b.Font = FONT
	b.TextStrokeColor3 = DARK
	b.TextStrokeTransparency = 0.3
	b.AutoButtonColor = true
	b.Parent = parent
	round(b, 12)
	return b
end

-- deps = { onClose = fn, onPlay = fn, formatObjective = fn(o) -> texte }
function MapUI.new(gui, deps)
	local self = setmetatable({ deps = deps, open = false, progress = nil, gui = gui }, MapUI)

	local screen = Instance.new("Frame")
	screen.Name = "MapScreen"
	screen.BackgroundColor3 = DARK
	screen.BackgroundTransparency = 0
	screen.Visible = false
	screen.ZIndex = 10
	screen.Parent = gui
	round(screen, 16)
	local edge = Instance.new("UIStroke")
	edge.Color = YELLOW
	edge.Thickness = 3
	edge.Parent = screen
	self.screen = screen

	self.title = text(screen, { name = "Title", text = "CARTE DES ÎLES", size = 28, color = YELLOW })
	self.title.ZIndex = 11
	local close = button(screen, "Back", "X", BRICK, 30)
	close.ZIndex = 12
	close.Activated:Connect(function()
		if self.deps.onClose then
			self.deps.onClose()
		end
	end)
	self.close = close

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "IslandList"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 8
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ZIndex = 11
	scroll.Parent = screen
	local rows = Instance.new("UIListLayout")
	rows.Padding = UDim.new(0, 10)
	rows.SortOrder = Enum.SortOrder.LayoutOrder
	rows.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rows.Parent = scroll
	self.scroll = scroll

	-- ecran « Recompenses » (lot 6) : caisses de niveau a ouvrir et liste persistante ; son bouton d'acces est range
	-- en tete de la colonne (plus pose par-dessus le titre).
	self.rewards = CrateUI.new(screen)
	local rewardsButton = self.rewards.openButton
	if rewardsButton then
		rewardsButton.Parent = scroll
		rewardsButton.LayoutOrder = -1
		rewardsButton.ZIndex = 12
	end

	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if self.open then
			self:Layout()
		end
	end)
	return self
end

function MapUI:IsOpen()
	return self.open
end

function MapUI:Hide()
	self.open = false
	self.rewards:Close()
	self.screen.Visible = false
end

-- Taille et position de l'ecran et de ses blocs, selon la taille de l'ecran (MapModel.layout, pur).
function MapUI:Layout()
	local size = self.gui.AbsoluteSize
	local L = MapModel.layout(size.X, size.Y)
	self.layoutInfo = L
	local screen = self.screen
	screen.Position = UDim2.fromOffset(L.PanelX, L.PanelY)
	screen.Size = UDim2.fromOffset(L.PanelW, L.PanelH)
	self.title.TextSize = L.TitleSize
	self.title.Position = UDim2.fromOffset(L.Margin, 4)
	self.title.Size = UDim2.new(1, -(L.Close + 3 * L.Margin), 0, L.HeaderH)
	self.close.TextSize = math.floor(L.Close * 0.55)
	self.close.Position = UDim2.new(1, -(L.Close + L.Margin), 0, 4)
	self.close.Size = UDim2.fromOffset(L.Close, L.Close)
	self.scroll.Position = UDim2.fromOffset(L.Margin, L.HeaderH + 8)
	self.scroll.Size = UDim2.new(1, -2 * L.Margin, 1, -(L.HeaderH + 8 + L.Margin))
	local rb = self.rewards.openButton
	if rb then
		rb.Size = UDim2.new(1, -10, 0, math.max(48, L.BodySize * 2))
		rb.TextScaled = false
		rb.TextSize = L.BodySize
	end
	return L
end

local function clearRows(scroll)
	for _, child in ipairs(scroll:GetChildren()) do
		if child:IsA("GuiObject") and child.Name ~= "RewardsButton" then
			child:Destroy()
		end
	end
end

-- Pastilles des niveaux de l'ile active (Step1..n) reliees par des traits (Path1..n-1), sur une ligne.
local function levelStrip(parent, map, body, order)
	local strip = Instance.new("Frame")
	strip.Name = "Levels"
	strip.BackgroundTransparency = 1
	strip.Size = UDim2.new(1, 0, 0, 48)
	strip.LayoutOrder = order
	strip.Parent = parent
	local n = #map
	for i, node in ipairs(map) do
		local t = n == 1 and 0.5 or (i - 1) / (n - 1)
		if i < n then
			local path = Instance.new("Frame")
			path.Name = "Path" .. i
			path.AnchorPoint = Vector2.new(0, 0.5)
			path.Position = UDim2.new(0.08 + 0.84 * t, 0, 0.5, 0)
			path.Size = UDim2.new(0.84 / math.max(n - 1, 1), 0, 0, 8)
			path.BackgroundColor3 = PATH
			path.BackgroundTransparency = map[i + 1].State == "locked" and 0.55 or 0
			path.BorderSizePixel = 0
			path.ZIndex = 12
			path.Parent = strip
		end
		local current = node.State == "current"
		local step = Instance.new("TextLabel")
		step.Name = "Step" .. tostring(node.Id or i)
		step.AnchorPoint = Vector2.new(0.5, 0.5)
		step.Position = UDim2.new(0.08 + 0.84 * t, 0, 0.5, 0)
		step.Size = UDim2.fromOffset(current and 46 or 40, current and 46 or 40)
		step.BackgroundColor3 = node.State == "done" and GREEN or (current and PATH or LOCK)
		step.TextColor3 = WHITE
		step.TextScaled = false
		step.TextSize = body
		step.Font = FONT
		step.TextStrokeColor3 = DARK
		step.TextStrokeTransparency = 0.2
		step.Text = MapModel.stepGlyph(node.State, node.Id or i)
		step.ZIndex = 13
		step.Parent = strip
		round(step, 10)
		local ring = Instance.new("UIStroke")
		ring.Color = current and WHITE or DARK
		ring.Thickness = current and 4 or 2
		ring.Parent = step
	end
	return strip
end

-- Carte d'une ile ; pour l'ile active, ajoute le detail du niveau courant.
function MapUI:IslandCard(row, L, map)
	local card = Instance.new("Frame")
	card.Name = "Island_" .. row.Id
	card.BackgroundColor3 = row.Active and CARD_ACTIVE or CARD
	card.Size = UDim2.new(1, -10, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.LayoutOrder = row.Index
	card.ZIndex = 11
	card.Parent = self.scroll
	round(card, 12)
	local stroke = Instance.new("UIStroke")
	stroke.Color = rgb(MapModel.StateColor[row.State])
	stroke.Thickness = row.Active and 4 or 2
	stroke.Parent = card
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 12)
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 10)
	pad.Parent = card
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 4)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = card

	-- ligne 1 : « 1. SAVANE » + pastille d'etat
	local head = Instance.new("Frame")
	head.Name = "Head"
	head.BackgroundTransparency = 1
	head.Size = UDim2.new(1, 0, 0, L.BodySize + 14)
	head.LayoutOrder = 1
	head.Parent = card
	local name = text(head, {
		name = "IslandName",
		text = string.format("%d. %s", row.Index, MapModel.upper(row.Name)),
		size = L.BodySize + 2,
		dim = UDim2.new(0.6, 0, 1, 0),
	})
	name.ZIndex = 12
	local badge = text(head, {
		name = "State",
		text = row.StateText,
		size = L.BodySize - 2 >= 18 and L.BodySize - 2 or 18,
		align = Enum.TextXAlignment.Center,
		position = UDim2.new(0.6, 0, 0, 0),
		dim = UDim2.new(0.4, 0, 1, 0),
	})
	badge.BackgroundTransparency = 0
	badge.BackgroundColor3 = rgb(MapModel.StateColor[row.State])
	badge.ZIndex = 12
	round(badge, 10)
	-- ligne 2 : niveau et boss
	local info = text(card, {
		name = "LevelBoss",
		text = row.LevelText .. "   ·   " .. row.BossText,
		size = L.BodySize,
		color = row.State == "locked" and Color3.fromRGB(200, 200, 200) or WHITE,
		order = 2,
		dim = UDim2.new(1, 0, 0, 0),
	})
	info.AutomaticSize = Enum.AutomaticSize.Y
	info.ZIndex = 12

	if row.Active and type(map) == "table" and #map > 0 then
		levelStrip(card, map, L.BodySize, 3)
		local current = MapModel.currentStep(map)
		local nextStop = text(card, {
			name = "NextStop",
			text = MapModel.nextStopTitle(map),
			size = L.BodySize,
			color = YELLOW,
			order = 4,
		})
		nextStop.ZIndex = 12
		local reward = current and MapModel.rewardLine(current.Reward) or nil
		if reward then
			local r = text(card, {
				name = "Reward",
				text = reward,
				size = L.BodySize,
				color = YELLOW,
				order = 5,
				dim = UDim2.new(1, 0, 0, 0),
			})
			r.AutomaticSize = Enum.AutomaticSize.Y
			r.ZIndex = 12
		end
		local items = MapModel.checklist(current and current.Objectives or {}, self.deps.formatObjective)
		for i, item in ipairs(items) do
			local line = text(card, {
				name = "Check" .. i,
				text = (item.done and "OK - " or "- ") .. item.text,
				size = L.BodySize,
				color = item.done and GREEN or WHITE,
				order = 5 + i,
				dim = UDim2.new(1, 0, 0, 0),
			})
			line.AutomaticSize = Enum.AutomaticSize.Y
			line.ZIndex = 12
		end
		local play = button(card, "Play", "JOUER", BUTTON_GREEN, L.BodySize + 6)
		play.Size = UDim2.new(1, 0, 0, math.max(52, L.BodySize * 2 + 8))
		play.LayoutOrder = 100
		play.ZIndex = 12
		play.Activated:Connect(function()
			if self.deps.onPlay then
				self.deps.onPlay()
			end
		end)
	end
	return card
end

-- Affiche (ou masque) l'ecran. Renvoie true si l'ecran de carte est affiche (sinon l'appelant garde la liste de repli :
-- aucune etape connue).
function MapUI:Render(show, progress)
	self.progress = progress
	local map = progress and progress.Map
	if not show or type(map) ~= "table" or #map == 0 then
		self:Hide()
		return false
	end
	self.open = true
	self.screen.Visible = true
	local L = self:Layout()
	self.rewards:Update(progress)
	clearRows(self.scroll)
	local stats = QuestModel.islandSummary(progress.IslandStats)
	if stats and stats ~= "" then
		local s = text(self.scroll, {
			name = "IslandStats",
			text = stats,
			size = L.BodySize,
			color = YELLOW,
			order = 0,
			dim = UDim2.new(1, -10, 0, 0),
		})
		s.AutomaticSize = Enum.AutomaticSize.Y
		s.ZIndex = 12
	end
	local rows = MapModel.islandRows(progress, {
		order = Islands.Order,
		names = Islands.Names,
		bosses = BOSS_NAMES,
		levels = 5,
	})
	for _, row in ipairs(rows) do
		self:IslandCard(row, L, map)
	end
	return true
end

return MapUI
