-- MapUI : ecran Carte (refonte C2, regle R43 « carte visuelle et lisible, plus de page de texte »). Retour v91 : « la
-- carte est moche, on ne comprend rien, il manque trop de visuel ». Un seul ecran scrollable, style unique (Theme.UI) :
--   en-tete : bandeau « Carte des îles » + grand ✕ dessine (>= 48 px) ; bouton Récompenses (caisses, pastille rouge) ;
--   5 grandes cartes d'ile ILLUSTREES (MapModel.Biomes : herbe et acacias, jungle, montagnes enneigees, banquise,
--   colonnes de marbre ; formes en Frame, aucun asset), reliees par un chemin : nom, etat (verrouillee avec cadenas
--   dessine / ouverte / terminee), « Niveau n/5 » + barre de 5 segments, boss final, pastille de recompense ;
--   sous l'ile active : les 5 niveaux en pastilles reliees, « Prochain arrêt », recompense, checklist et Jouer.
-- Polices fixes >= 16 px (MapModel.layout). Dessine seulement la vue du serveur (Progress) ; n'envoie rien.
-- NON VERIFIE hors Studio : le rendu reel ; structure et textes testes sous Lune (runtime.luau, menus.luau ; mocks).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local Theme = require(WildRush:WaitForChild("Theme"))
local Islands = require(WildRush:WaitForChild("Islands"))
local MapModel = require(script.Parent:WaitForChild("MapModel"))
local QuestModel = require(script.Parent:WaitForChild("QuestModel"))
local CrateUI = require(script.Parent:WaitForChild("CrateUI"))
local UiKit = require(script.Parent:WaitForChild("UiKit"))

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

local rgb = UiKit.rgb
local UI = UiKit.UI
local WHITE = UiKit.WHITE
local GREEN = rgb(Theme.Palette.CheckGreen)
local PATH = rgb(Theme.Palette.PathYellow)
local LOCK = rgb(Theme.Palette.LockGrey)
local Z = 10

-- Texte a taille FIXE (>= 16 px) avec contour sombre ; props = { name, text, size, color, align, order, dim, position }.
local function text(parent, props)
	local l = UiKit.text(parent, props.name or "Text", props.text or "", props.size or 18, props.color, props.align)
	l.Position = props.position or UDim2.new(0, 0, 0, 0)
	l.Size = props.dim or UDim2.new(1, 0, 0, (props.size or 18) + 8)
	l.LayoutOrder = props.order or 0
	l.ZIndex = (parent.ZIndex or Z) + 1
	return l
end

-- Pose les ZIndex d'un sous-arbre (parent + profondeur, <= 18) : en mode Global, rien ne passe derriere le panneau.
-- L'ecran des recompenses (CrateUI, ZIndex 20 a 22) garde les siens : il reste au-dessus des cartes d'ile.
local function stack(root, base)
	root.ZIndex = base
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("GuiObject") then
			local depth, node, own = 0, d, true
			while node and node ~= root do
				own = own and node.Name ~= "RewardsPanel"
				depth += 1
				node = node.Parent
			end
			if own then
				d.ZIndex = base + depth
			end
		end
	end
end

-- deps = { onClose = fn, onPlay = fn, formatObjective = fn(o) -> texte }
function MapUI.new(gui, deps)
	local self = setmetatable({ deps = deps, open = false, progress = nil, gui = gui }, MapUI)

	local screen = UiKit.panel(gui, "MapScreen")
	screen.Visible = false
	screen.ZIndex = Z
	self.screen = screen

	local bar, title = UiKit.titleBar(screen, "TitleBar", "Carte des îles", 26)
	title.Name = "Title"
	self.titleBar, self.title = bar, title
	-- grand ✕ dessine (deux barres croisees) ; nom « Back » (manette : B ferme)
	local close = UiKit.bigButton(screen, "Back", "", "Red", true, 20)
	-- croix Blender (UIImages « croix ») si approuvee, sinon deux barres croisees (meme croix que les autres panneaux)
	for i, rot in ipairs(UiKit.closeImage(close) and {} or { 45, -45 }) do
		UiKit.shape(close, "Cross" .. i, WHITE, UDim2.fromScale(0.5, 0.46), UDim2.fromScale(0.62, 0.14), rot, 3)
	end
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
	scroll.Parent = screen
	local rows = Instance.new("UIListLayout")
	rows.Padding = UDim.new(0, 0)
	rows.SortOrder = Enum.SortOrder.LayoutOrder
	rows.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rows.Parent = scroll
	self.scroll = scroll

	-- ecran « Recompenses » (lot 6) : caisses de niveau a ouvrir et liste persistante ; bouton d'acces en tete de
	-- colonne, style unique (gros bouton dore) avec pastille rouge quand une caisse attend.
	self.rewards = CrateUI.new(screen)
	local rewardsButton = self.rewards.openButton
	if rewardsButton then
		rewardsButton.Parent = scroll
		rewardsButton.LayoutOrder = -1
		self.rewardsBadge = UiKit.badge(rewardsButton, 20)
	end

	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if self.open then
			self:Render(true, self.progress)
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
	local L = MapModel.layout(size.X, size.Y, UiKit.insets().top) -- jamais sur la barre Roblox (v98 S2)
	self.layoutInfo = L
	local screen = self.screen
	screen.Position = UDim2.fromOffset(L.PanelX, L.PanelY)
	screen.Size = UDim2.fromOffset(L.PanelW, L.PanelH)
	self.title.TextSize = L.TitleSize
	self.titleBar.Position = UDim2.fromOffset(L.Margin, 6)
	self.titleBar.Size = UDim2.new(1, -(L.Close + 3 * L.Margin), 0, L.Close)
	self.close.Position = UDim2.new(1, -(L.Close + L.Margin), 0, 6)
	self.close.Size = UDim2.fromOffset(L.Close, L.Close)
	self.scroll.Position = UDim2.fromOffset(L.Margin, L.HeaderH + 8)
	self.scroll.Size = UDim2.new(1, -2 * L.Margin, 1, -(L.HeaderH + 8 + L.Margin))
	local rb = self.rewards.openButton
	if rb then
		rb.Size = UDim2.new(1, -10, 0, math.max(52, L.BodySize * 2 + 8))
		rb.TextScaled = false
		rb.TextSize = L.BodySize + 2
		rb.BackgroundColor3 = rgb(Theme.Buttons.Gold.Face)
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
	strip.Size = UDim2.new(1, 0, 0, 52)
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
			path.Parent = strip
		end
		local current = node.State == "current"
		local step = UiKit.text(strip, "Step" .. tostring(node.Id or i), "", body, WHITE, Enum.TextXAlignment.Center)
		step.AnchorPoint = Vector2.new(0.5, 0.5)
		step.Position = UDim2.new(0.08 + 0.84 * t, 0, 0.5, 0)
		step.Size = UDim2.fromOffset(current and 48 or 42, current and 48 or 42)
		step.BackgroundTransparency = 0
		step.BackgroundColor3 = node.State == "done" and GREEN or (current and PATH or LOCK)
		step.Text = MapModel.stepGlyph(node.State, node.Id or i)
		UiKit.round(step, 999)
		UiKit.stroke(step, current and 4 or 2, current and WHITE or UI.PanelEdge)
	end
	return strip
end

-- Illustration d'une ile (MapModel.Biomes) dans `art` : ciel, sol, formes du biome.
local function drawBiome(art, id)
	local biome = MapModel.Biomes[id]
	if not biome then
		return
	end
	art.BackgroundColor3 = rgb(biome.Sky)
	local ground = Instance.new("Frame")
	ground.Name = "Art_Ground"
	ground.BackgroundColor3 = rgb(biome.Ground)
	ground.BorderSizePixel = 0
	ground.Position = UDim2.fromScale(0, 0.55)
	ground.Size = UDim2.fromScale(1, 0.45)
	ground.Parent = art
	for i, sh in ipairs(biome.Shapes) do
		UiKit.shape(
			art,
			"Art_" .. sh.Kind .. i,
			rgb(sh.Color),
			UDim2.fromScale(sh.X, sh.Y),
			UDim2.fromScale(sh.W, sh.H),
			sh.Rot,
			sh.Round > 0 and sh.Round or nil
		)
	end
end

-- Cadenas (image Blender ou dessin anse en anneau + corps) sur un voile sombre : ile verrouillee.
local function lockOverlay(art)
	local veil = Instance.new("Frame")
	veil.Name = "LockVeil"
	veil.BackgroundColor3 = UI.Veil
	veil.BackgroundTransparency = 0.45
	veil.BorderSizePixel = 0
	veil.Size = UDim2.fromScale(1, 1)
	veil.Parent = art
	-- cadenas Blender (UIImages) s'il est approuve, sinon dessin anse + corps
	if UiKit.image(veil, "LockImage", "cadenas", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(64, 64)) then
		return
	end
	local shackle = UiKit.shape(veil, "Shackle", UI.Veil, UDim2.fromScale(0.5, 0.4), UDim2.fromOffset(34, 34), 0, 999)
	shackle.BackgroundTransparency = 1
	UiKit.stroke(shackle, 6, Color3.fromRGB(220, 224, 232))
	UiKit.shape(
		veil,
		"LockBody",
		Color3.fromRGB(220, 224, 232),
		UDim2.fromScale(0.5, 0.56),
		UDim2.fromOffset(48, 38),
		0,
		8
	)
end

-- Grande carte illustree d'une ile ; pour l'ile active, ajoute le detail du niveau courant.
function MapUI:IslandCard(row, L, map)
	-- chemin vers l'ile precedente (trait epais, jaune si l'ile est atteinte)
	if row.Index > 1 then
		local link = Instance.new("Frame")
		link.Name = "Link_" .. row.Id
		link.BackgroundTransparency = 1
		link.Size = UDim2.new(1, -10, 0, 30)
		link.LayoutOrder = row.Index * 10 - 1
		link.Parent = self.scroll
		for k = 0, 2 do
			local dash = Instance.new("Frame")
			dash.Name = "Dash" .. k
			dash.AnchorPoint = Vector2.new(0.5, 0)
			dash.Position = UDim2.new(row.Index % 2 == 0 and 0.35 or 0.65, 0, 0, 2 + k * 10)
			dash.Size = UDim2.fromOffset(10, 7)
			dash.BackgroundColor3 = row.State == "locked" and LOCK or PATH
			dash.BorderSizePixel = 0
			dash.Parent = link
			UiKit.round(dash, 3)
		end
	end
	local card = UiKit.card(self.scroll, "Island_" .. row.Id, row.Active and UI.Card or UI.PanelDeep)
	card.Size = UDim2.new(1, -10, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.LayoutOrder = row.Index * 10
	local stroke = card:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = row.Active and rgb(Theme.Palette.PathYellow) or UI.PanelEdge
		stroke.Thickness = row.Active and 4 or 2
	end
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 10)
	pad.Parent = card
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 6)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = card

	-- illustration du biome + bandeau du nom + pastille d'etat + pastille de recompense
	local artH = math.floor(math.clamp(L.CardW * 0.42, 130, 210))
	local art = Instance.new("Frame")
	art.Name = "Art"
	art.BorderSizePixel = 0
	art.ClipsDescendants = true
	art.Size = UDim2.new(1, 0, 0, artH)
	art.LayoutOrder = 1
	art.Parent = card
	UiKit.round(art, Theme.Radius.Card)
	drawBiome(art, row.Id)
	if row.State == "locked" then
		lockOverlay(art)
	end
	local name = text(art, {
		name = "IslandName",
		text = string.format("%d. %s", row.Index, row.Name),
		size = L.BodySize + 4,
		position = UDim2.fromOffset(10, 6),
		dim = UDim2.new(0.62, 0, 0, L.BodySize + 14),
	})
	name.BackgroundTransparency = 0.25
	name.BackgroundColor3 = UI.PanelEdge
	name.TextXAlignment = Enum.TextXAlignment.Center
	UiKit.round(name, 10)
	local badge = text(art, {
		name = "State",
		text = row.StateText,
		size = math.max(16, L.BodySize - 2),
		align = Enum.TextXAlignment.Center,
		position = UDim2.new(1, -10, 0, 6),
		dim = UDim2.new(0.34, 0, 0, L.BodySize + 10),
	})
	badge.AnchorPoint = Vector2.new(1, 0)
	badge.BackgroundTransparency = 0
	badge.BackgroundColor3 = rgb(MapModel.StateColor[row.State])
	badge.TextColor3 = row.State == "open" and UI.CardText or WHITE -- contraste (audit M5)
	badge.TextStrokeTransparency = row.State == "open" and 1 or 0
	UiKit.round(badge, 10)
	local reward = row.Active and MapModel.rewardBadge(map) or nil
	if reward then
		local coin = text(art, {
			name = "RewardBadge",
			text = reward,
			size = L.BodySize,
			align = Enum.TextXAlignment.Center,
			position = UDim2.new(1, -10, 1, -8),
			dim = UDim2.fromOffset(96, L.BodySize + 14),
		})
		coin.AnchorPoint = Vector2.new(1, 1)
		coin.BackgroundTransparency = 0
		coin.BackgroundColor3 = UI.Badge
		UiKit.round(coin, 999)
		UiKit.stroke(coin, 2, WHITE)
	end

	-- niveau n/5 + barre de 5 segments, boss final
	local info = Instance.new("Frame")
	info.Name = "Info"
	info.BackgroundTransparency = 1
	info.Size = UDim2.new(1, 0, 0, L.BodySize + 12)
	info.LayoutOrder = 2
	info.Parent = card
	local ink = row.Active and UI.CardText or WHITE
	local level = text(info, {
		name = "LevelText",
		text = row.LevelText,
		size = L.BodySize,
		color = ink,
		dim = UDim2.new(0.36, 0, 1, 0),
	})
	level.TextStrokeTransparency = row.Active and 1 or 0
	local segs = Instance.new("Frame")
	segs.Name = "LevelBar"
	segs.BackgroundTransparency = 1
	segs.Position = UDim2.new(0.38, 0, 0.2, 0)
	segs.Size = UDim2.new(0.62, 0, 0.6, 0)
	segs.Parent = info
	local parts = MapModel.levelSegments(row.Done, 5)
	for i, sg in ipairs(parts) do
		UiKit.hexSegment(
			segs,
			"Seg" .. i,
			sg.Filled,
			UDim2.new((i - 1) / #parts + 0.02, 0, 0, 0),
			UDim2.new(1 / #parts - 0.05, 0, 1, 0)
		)
	end
	local boss = text(card, {
		name = "LevelBoss",
		text = row.BossText,
		size = L.BodySize,
		color = ink,
		order = 3,
		dim = UDim2.new(1, 0, 0, 0),
	})
	boss.TextStrokeTransparency = row.Active and 1 or 0
	boss.AutomaticSize = Enum.AutomaticSize.Y

	if row.Active and type(map) == "table" and #map > 0 then
		local detail = UiKit.panel(card, "Detail", UI.Panel)
		detail.Size = UDim2.new(1, 0, 0, 0)
		detail.AutomaticSize = Enum.AutomaticSize.Y
		detail.LayoutOrder = 4
		local dpad = Instance.new("UIPadding")
		dpad.PaddingLeft = UDim.new(0, 10)
		dpad.PaddingRight = UDim.new(0, 10)
		dpad.PaddingTop = UDim.new(0, 8)
		dpad.PaddingBottom = UDim.new(0, 10)
		dpad.Parent = detail
		local dl = Instance.new("UIListLayout")
		dl.Padding = UDim.new(0, 4)
		dl.SortOrder = Enum.SortOrder.LayoutOrder
		dl.Parent = detail
		levelStrip(detail, map, L.BodySize, 1)
		local current = MapModel.currentStep(map)
		text(detail, {
			name = "NextStop",
			text = MapModel.nextStopTitle(map),
			size = L.BodySize + 2,
			color = UI.Coin,
			order = 2,
		})
		local rewardLine = current and MapModel.rewardLine(current.Reward) or nil
		if rewardLine then
			local r = text(detail, {
				name = "Reward",
				text = rewardLine,
				size = L.BodySize,
				color = UI.Coin,
				order = 3,
				dim = UDim2.new(1, 0, 0, 0),
			})
			r.AutomaticSize = Enum.AutomaticSize.Y
		end
		local items = MapModel.checklist(current and current.Objectives or {}, self.deps.formatObjective)
		for i, item in ipairs(items) do
			local line = text(detail, {
				name = "Check" .. i,
				text = (item.done and "OK - " or "- ") .. item.text,
				size = L.BodySize,
				color = item.done and GREEN or WHITE,
				order = 3 + i,
				dim = UDim2.new(1, 0, 0, 0),
			})
			line.AutomaticSize = Enum.AutomaticSize.Y
		end
		local play = UiKit.bigButton(detail, "Play", "Jouer", "Play", true, L.BodySize + 8)
		play.Size = UDim2.new(1, 0, 0, math.max(56, L.BodySize * 2 + 12))
		play.LayoutOrder = 100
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
	local wasOpen = self.open
	self.open = true
	self.screen.Visible = true
	local L = self:Layout()
	self.rewards:Update(progress)
	if self.rewardsBadge then
		self.rewardsBadge.Visible = MapModel.crateTotal(progress.Crates) > 0
	end
	clearRows(self.scroll)
	local stats = QuestModel.islandSummary(progress.IslandStats)
	if stats and stats ~= "" then
		local s = text(self.scroll, {
			name = "IslandStats",
			text = stats,
			size = L.BodySize,
			color = UI.Coin,
			order = 0,
			dim = UDim2.new(1, -10, 0, 0),
		})
		s.AutomaticSize = Enum.AutomaticSize.Y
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
	stack(self.screen, Z)
	if not wasOpen then
		UiKit.popIn(self.screen)
	end
	return true
end

return MapUI
