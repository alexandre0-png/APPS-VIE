-- MapUI : ecran Carte des iles. Refonte « carte visuelle » (2026-12-16, retour « Pas assez visuel » : un enorme bandeau
-- RÉCOMPENSES, une ligne de texte, puis une seule grande carte d'ile a faire defiler). Maintenant, une VRAIE carte :
--   barre de titre : « Carte des îles », bouton coffre compact (pastille = caisses a ouvrir), croix >= 48 px ;
--   bandeau fin : 3 compteurs avec icones (explorations, rencontrees, capturees) de l'ile en cours ;
--   la carte : mer en degrade avec vagues, les 5 iles VISIBLES ENSEMBLE (zigzag vertical en portrait, rangee en
--   paysage / PC), formes distinctes par biome et mini-scene (acacias, arbres ronds, montagnes, banquise, temple et
--   muraille), chemin en pointilles dans l'ordre de progression, ile actuelle en valeur (halo, drapeau, petit bateau,
--   pulsation breve a l'ouverture), iles futures grisees avec cadenas et condition en une ligne ;
--   sur chaque ile : nom court, anneau « n/5 » (5 segments), pastilles d'especes (image UIImages.Species si dispo, sinon
--   couleur ; silhouette « ? » si inconnue ; coche si capturee), couronne de boss, pastille des caisses pretes ;
--   toucher une ile (ou A a la manette) : fiche detaillee (illustration, niveaux, objectifs avec barres, especes,
--   recompenses, « Y aller » seulement pour l'ile en cours, croix). Manette : les iles forment un cycle (PadNav).
-- Mise en page pure : MapAtlas (ReplicatedStorage). Dessine seulement la vue du serveur (Progress) ; n'envoie rien.
-- Regles : ile verrouillee = especes en silhouette, ni boss ni recompense ; jamais de variante rare sur la carte.
-- NON VERIFIE hors Studio : le rendu reel ; structure, textes et geometrie testes sous Lune (cartevisuelle.luau,
-- runtime.luau sur faux Instances).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local Theme = require(WildRush:WaitForChild("Theme"))
local Islands = require(WildRush:WaitForChild("Islands"))
local MapAtlas = require(WildRush:WaitForChild("MapAtlas"))
local MapModel = require(script.Parent:WaitForChild("MapModel"))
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
local GOLD = rgb(Theme.Buttons.Gold.Face)
local SEA_TOP = Color3.fromRGB(96, 196, 236)
local SEA_DEEP = Color3.fromRGB(30, 98, 172)
local Z = 10

-- Texte a taille FIXE (>= 16 px) avec contour sombre ; props = { name, text, size, color, align, order, dim, position }.
local function text(parent, props)
	local l = UiKit.text(parent, props.name or "Text", props.text or "", props.size or 18, props.color, props.align)
	l.Position = props.position or UDim2.new(0, 0, 0, 0)
	l.Size = props.dim or UDim2.new(1, 0, 0, (props.size or 18) + 8)
	l.LayoutOrder = props.order or 0
	return l
end

local function frame(parent, name, pos, size)
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.Active = false
	f.Position = pos or UDim2.new(0, 0, 0, 0)
	f.Size = size or UDim2.fromScale(1, 1)
	f.Parent = parent
	return f
end

local function place(obj, r)
	obj.Position = UDim2.fromOffset(r.x, r.y)
	obj.Size = UDim2.fromOffset(r.w, r.h)
end

-- Pictogramme (UIImages, lot pictos) dans un cadre « name » au rectangle r ; repli si l'image manque : disque colore
-- avec une lettre (jamais une pastille unie muette). Retour : cadre, true si c'est l'image.
local function picto(parent, name, key, r, color, glyph)
	local holder = frame(parent, name)
	place(holder, r)
	holder:SetAttribute("Picto", key or "")
	if key and UiKit.image(holder, "Image", key) then
		return holder, true
	end
	holder:SetAttribute("PictoFallback", true)
	holder.BackgroundTransparency = 0
	holder.BackgroundColor3 = (type(color) == "table" and color[1]) and rgb(color) or (color or UI.Coin)
	UiKit.round(holder, 999)
	UiKit.stroke(holder, 2, UI.PanelEdge)
	local g = text(holder, { name = "Glyph", text = glyph or "?", size = 16, align = Enum.TextXAlignment.Center })
	g.Size = UDim2.fromScale(1, 1)
	g.TextWrapped = false
	return holder, false
end

-- Degrade vertical (UIGradient) ; ignore si ColorSequence manque (banc d'essai).
local function gradient(obj, top, bottom)
	pcall(function()
		local g = Instance.new("UIGradient")
		g.Rotation = 90
		g.Color = ColorSequence.new(top, bottom)
		g.Parent = obj
	end)
end

-- ZIndex de l'ecran (ScreenGui en ZIndexBehavior Global) : chaque zone a sa base (+ profondeur + attribut « ZLift » des
-- ancetres, pour poser la scene sur la terre et les etiquettes sur la scene) ; l'ecran des recompenses (CrateUI, ZIndex
-- 20 a 22) garde les siens. Les iles restent sous 20, la fiche (ouverte seule) au-dessus de tout.
local function zoneBase(name)
	if name == "IslandSheet" then
		return Z + 14, 40
	elseif name == "Sea" or string.sub(name, 1, 4) == "Wave" then
		return Z + 1, 12
	elseif string.sub(name, 1, 5) == "Link_" then
		return Z + 2, 13
	elseif string.sub(name, 1, 7) == "Island_" then
		return Z + 3, 19
	elseif name == "Boat" then
		return Z + 2, 13 -- sur la mer, sous les iles (jamais par-dessus le bouton d'une ile)
	elseif name == "PathMarks" then
		return Z + 2, 13
	elseif name == "Tooltip" then
		return Z + 9, 19 -- infobulle : au-dessus du bandeau et des iles, sous les caisses et la fiche
	end
	return nil
end
local function stack(root, base)
	root.ZIndex = base
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("GuiObject") then
			local depth, node, own = 0, d, true
			local zoneZ, zoneCap, zoneDepth, lift = nil, nil, 0, 0
			while node and node ~= root do
				own = own and node.Name ~= "RewardsPanel"
				lift += tonumber(node:GetAttribute("ZLift")) or 0
				local zb, cap = zoneBase(node.Name)
				if zb then
					zoneZ, zoneCap, zoneDepth = zb, cap, depth
				end
				depth += 1
				node = node.Parent
			end
			if own then
				d.ZIndex = zoneZ and math.min(zoneZ + zoneDepth + lift, zoneCap) or base + depth + lift
			end
		end
	end
end

-- Texte minimal de l'appareil (DeviceProfile : 18 sur TV) ; 16 par defaut.
local function deviceMinText()
	local ok, v = pcall(function()
		local DeviceProfile = require(WildRush:WaitForChild("DeviceProfile"))
		return DeviceProfile.fromServices(
			game:GetService("UserInputService"),
			game:GetService("GuiService"),
			workspace.CurrentCamera
		).MinText
	end)
	return (ok and tonumber(v)) or 16
end

-- Cadenas (image Blender « cadenas » ou dessin anse + corps) ; veil = voile sombre derriere (illustration de la fiche).
local function lockOverlay(parent, veil, size)
	local holder = frame(parent, veil and "LockVeil" or "LockLayer")
	holder:SetAttribute("ZLift", veil and 1 or 3)
	if veil then
		holder.BackgroundTransparency = 0.45
		holder.BackgroundColor3 = UI.Veil
	end
	local px = size or 56
	if UiKit.image(holder, "LockImage", "cadenas", UDim2.fromScale(0.5, 0.45), UDim2.fromOffset(px, px)) then
		return holder
	end
	local lock = frame(holder, "Lock", UDim2.fromScale(0.5, 0.45), UDim2.fromOffset(px, px))
	lock.AnchorPoint = Vector2.new(0.5, 0.5)
	local shackle =
		UiKit.shape(lock, "Shackle", UI.Veil, UDim2.fromScale(0.5, 0.34), UDim2.fromScale(0.56, 0.56), 0, 999)
	shackle.BackgroundTransparency = 1
	UiKit.stroke(shackle, math.max(3, math.floor(px / 10)), Color3.fromRGB(220, 224, 232))
	UiKit.shape(
		lock,
		"LockBody",
		Color3.fromRGB(220, 224, 232),
		UDim2.fromScale(0.5, 0.66),
		UDim2.fromScale(0.8, 0.6),
		0,
		6
	)
	return holder
end

-- Couronne de boss (image « couronne » ou dessin) ; doree si le boss final est vaincu, grise sinon.
-- Boss pas encore vaincu : picto « boss_crane » (menus pictos) ; vaincu : « couronne ».
local function crown(parent, r, beaten)
	local holder = frame(parent, "Crown")
	place(holder, r)
	local img = UiKit.image(holder, "CrownImage", beaten and "couronne" or "boss_crane")
	if img then
		holder:SetAttribute("Picto", beaten and "couronne" or "boss_crane")
		return holder
	end
	img = UiKit.image(holder, "CrownImage", "couronne")
	if img then
		img.ImageColor3 = beaten and WHITE or Color3.fromRGB(120, 124, 132)
		img.ImageTransparency = beaten and 0 or 0.15
		return holder
	end
	local c = beaten and GOLD or Color3.fromRGB(150, 154, 162)
	UiKit.shape(holder, "Base", c, UDim2.fromScale(0.5, 0.74), UDim2.fromScale(0.9, 0.34), 0, 3)
	for i, x in ipairs({ 0.2, 0.5, 0.8 }) do
		UiKit.shape(holder, "Point" .. i, c, UDim2.fromScale(x, 0.46), UDim2.fromScale(0.3, 0.3), 45, 2)
	end
	return holder
end

-- Pastille rouge avec un nombre (caisses pretes).
local function countBadge(parent, name, r, count, textSize)
	local b = frame(parent, name)
	place(b, r)
	b.BackgroundTransparency = 0
	b.BackgroundColor3 = UI.Badge
	UiKit.round(b, 999)
	UiKit.stroke(b, 2, WHITE)
	local t =
		text(b, { name = "Count", text = tostring(count), size = textSize or 16, align = Enum.TextXAlignment.Center })
	t.Size = UDim2.fromScale(1, 1)
	t.TextWrapped = false
	return b
end

-- Pastille d'espece (carte et fiche) : silhouette « ? », couleur de base ou image ; coche verte si capturee.
local function speciesDot(parent, name, sp, r, withMark)
	local dot = frame(parent, name)
	place(dot, r)
	dot.BackgroundTransparency = 0
	dot.BackgroundColor3 = rgb(sp.Color or MapAtlas.SILHOUETTE)
	UiKit.round(dot, 999)
	local size = math.min(r.w, r.h)
	if sp.State == "unknown" then
		dot.BackgroundColor3 = rgb(MapAtlas.SILHOUETTE)
		UiKit.stroke(dot, 1, Color3.fromRGB(120, 130, 146))
		-- silhouette : picto « question » (repli : le signe « ? » en texte)
		if not UiKit.image(dot, "UnknownImage", "question", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.8, 0.8)) then
			if size >= 18 then
				local q = text(dot, { name = "Unknown", text = "?", size = 16, align = Enum.TextXAlignment.Center })
				q.Size = UDim2.fromScale(1, 1)
				q.TextColor3 = Color3.fromRGB(170, 180, 196)
			end
		end
		return dot
	end
	if size >= MapAtlas.MIN_PORTRAIT and sp.Image then
		local img = Instance.new("ImageLabel")
		img.Name = "Picture"
		img.BackgroundTransparency = 1
		img.Image = sp.Image
		img.ScaleType = Enum.ScaleType.Fit
		img.Size = UDim2.fromScale(0.9, 0.9)
		img.Position = UDim2.fromScale(0.05, 0.05)
		img.Parent = dot
	end
	if sp.State == "captured" then
		UiKit.stroke(dot, 2, GREEN)
		if withMark and size >= 14 then
			local mark = frame(dot, "Check", UDim2.new(1, 0, 1, 0), UDim2.fromScale(0.5, 0.5))
			mark.AnchorPoint = Vector2.new(0.7, 0.7)
			mark.BackgroundTransparency = 0
			mark.BackgroundColor3 = GREEN
			UiKit.round(mark, 999)
			if not UiKit.image(mark, "CheckImage", "coche") then
				UiKit.shape(mark, "TickA", WHITE, UDim2.fromScale(0.38, 0.58), UDim2.fromScale(0.3, 0.14), 45, 2)
				UiKit.shape(mark, "TickB", WHITE, UDim2.fromScale(0.58, 0.48), UDim2.fromScale(0.5, 0.14), -50, 2)
			end
		end
	else
		UiKit.stroke(dot, 1, WHITE)
	end
	return dot
end

-- deps = { onClose = fn, onPlay = fn, formatObjective = fn(o) -> texte }
function MapUI.new(gui, deps)
	local self = setmetatable({ deps = deps, open = false, progress = nil, gui = gui, sheetId = nil }, MapUI)
	self.buttons = {}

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

	-- bandeau fin : 3 compteurs a pictogramme (explorations, especes rencontrees, especes capturees). Ce sont des
	-- boutons : toucher (ou A / selection a la manette) affiche une infobulle qui dit ce que compte le nombre.
	self.counters = {}
	for _, key in ipairs({ "Explorations", "Seen", "Captured" }) do
		local chip = Instance.new("TextButton")
		chip.Name = "Counter_" .. key
		chip.Text = ""
		chip.AutoButtonColor = false
		chip.BorderSizePixel = 0
		chip.BackgroundColor3 = UI.PanelDeep
		chip.Parent = screen
		UiKit.round(chip, 10)
		UiKit.stroke(chip, 2, UI.PanelEdge)
		local icon = frame(chip, "Icon", UDim2.new(0, 6, 0.5, 0), UDim2.fromOffset(28, 28))
		icon.AnchorPoint = Vector2.new(0, 0.5)
		local image = MapAtlas.COUNTER_ICONS[key]
		if not UiKit.image(icon, "Image", image) then
			local color = ({ Explorations = PATH, Seen = UI.Segment, Captured = GREEN })[key]
			UiKit.shape(icon, "Dot", color, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.8, 0.8), 0, 999)
		end
		local value = text(chip, { name = "Value", text = "", size = 16, align = Enum.TextXAlignment.Left })
		value.TextWrapped = false
		value.TextTruncate = Enum.TextTruncate.AtEnd
		local slot = { chip = chip, icon = icon, value = value, tip = "" }
		self.counters[key] = slot
		chip.Activated:Connect(function()
			self:ShowTip(slot.tip)
		end)
		pcall(function()
			chip.SelectionGained:Connect(function()
				self:ShowTip(slot.tip)
			end)
		end)
	end

	-- legende repliable de la carte (4 pictos + mot) : bouton « ? » au bout du bandeau
	local legendButton = Instance.new("TextButton")
	legendButton.Name = "LegendButton"
	legendButton.Text = ""
	legendButton.AutoButtonColor = false
	legendButton.BorderSizePixel = 0
	legendButton.BackgroundColor3 = UI.PanelDeep
	legendButton.Parent = screen
	UiKit.round(legendButton, 10)
	UiKit.stroke(legendButton, 2, UI.PanelEdge)
	if
		not UiKit.image(legendButton, "LegendImage", "question", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.72, 0.72))
	then
		legendButton.Text = "?"
		legendButton.TextSize = 22
		legendButton.TextColor3 = WHITE
		legendButton.Font = UiKit.FONT or Enum.Font.GothamBold
	end
	legendButton.Activated:Connect(function()
		self:ToggleLegend()
	end)
	self.legendButton = legendButton
	self.legendOpen = false

	-- bandeau « Prochaine etape » : objectifs a pictos, 5 marches de l'ile, ile suivante, message d'etat
	local goal = Instance.new("ScrollingFrame")
	goal.Name = "NextGoal"
	goal.BorderSizePixel = 0
	goal.BackgroundColor3 = UI.PanelDeep
	goal.BackgroundTransparency = 0
	goal.ScrollBarThickness = 6
	goal.ScrollingDirection = Enum.ScrollingDirection.Y
	goal.CanvasSize = UDim2.new(0, 0, 0, 0)
	goal.ClipsDescendants = true
	goal.Parent = screen
	UiKit.round(goal, Theme.Radius.Card)
	UiKit.stroke(goal, 2, UI.PanelEdge)
	self.goal = goal

	-- infobulle (compteurs, objectifs) : une ligne ou deux en haut de la carte, cachee apres 3 s
	local tip = text(screen, { name = "Tooltip", text = "", size = 16, align = Enum.TextXAlignment.Center })
	tip.BackgroundTransparency = 0.05
	tip.BackgroundColor3 = UI.Veil
	tip.Visible = false
	UiKit.round(tip, 10)
	UiKit.stroke(tip, 2, UI.Coin)
	self.tooltip = tip
	self.tipToken = 0

	-- la carte : toile defilante (defilement court seulement si la place manque)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "IslandList"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.ClipsDescendants = true
	scroll.Parent = screen
	UiKit.round(scroll, Theme.Radius.Card)
	self.scroll = scroll

	-- fiche detaillee d'une ile (cachee) : au-dessus de la carte, la barre de titre reste visible
	local sheet = UiKit.panel(screen, "IslandSheet", UI.PanelDeep)
	sheet.Visible = false
	self.sheet = sheet
	local sheetTitle = text(sheet, { name = "SheetTitle", text = "", size = 22, color = UI.TitleText })
	sheetTitle.TextWrapped = false
	sheetTitle.TextTruncate = Enum.TextTruncate.AtEnd
	self.sheetTitle = sheetTitle
	local sheetClose = UiKit.bigButton(sheet, "DetailClose", "", "Red", true, 20)
	for i, rot in ipairs(UiKit.closeImage(sheetClose) and {} or { 45, -45 }) do
		UiKit.shape(sheetClose, "Cross" .. i, WHITE, UDim2.fromScale(0.5, 0.46), UDim2.fromScale(0.62, 0.14), rot, 3)
	end
	sheetClose.Activated:Connect(function()
		self:CloseSheet()
	end)
	self.sheetClose = sheetClose
	local body = Instance.new("ScrollingFrame")
	body.Name = "SheetBody"
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.ScrollBarThickness = 6
	body.AutomaticCanvasSize = Enum.AutomaticSize.Y
	body.ScrollingDirection = Enum.ScrollingDirection.Y
	body.CanvasSize = UDim2.new(0, 0, 0, 0)
	body.Parent = sheet
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = body
	self.sheetBody = body

	-- ecran « Recompenses » (caisses de niveau) : bouton d'acces COMPACT dans la barre de titre (coffre + pastille du
	-- nombre de caisses). Son texte « RÉCOMPENSES (n) » (CrateUI) est garde, mais transparent : le coffre le remplace.
	self.rewards = CrateUI.new(screen)
	local rb = self.rewards.openButton
	if rb then
		rb.Parent = screen
		rb.TextScaled = false
		rb.TextSize = 16
		rb.BackgroundColor3 = GOLD
		if not UiKit.image(rb, "ChestIcon", "coffre_ferme", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.82, 0.82)) then
			local chest = frame(rb, "ChestIcon", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.7, 0.6))
			chest.AnchorPoint = Vector2.new(0.5, 0.5)
			UiKit.shape(
				chest,
				"Body",
				Color3.fromRGB(150, 96, 56),
				UDim2.fromScale(0.5, 0.66),
				UDim2.fromScale(1, 0.62),
				0,
				4
			)
			UiKit.shape(
				chest,
				"Lid",
				Color3.fromRGB(120, 74, 40),
				UDim2.fromScale(0.5, 0.26),
				UDim2.fromScale(1, 0.4),
				0,
				6
			)
			UiKit.shape(chest, "Clasp", GOLD, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.2, 0.3), 0, 3)
		end
		-- l'ecran des caisses passe devant la carte, jamais sous la fiche : on enveloppe Show (un seul gestionnaire
		-- d'activation par bouton, celui de CrateUI : IMPL-BOUTONS)
		local crateShow = self.rewards.Show
		self.rewards.Show = function(crates, ...)
			self:CloseSheet()
			return crateShow(crates, ...)
		end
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

function MapUI:SheetOpen()
	return self.open and self.sheetId ~= nil
end

function MapUI:Hide()
	self.open = false
	self:HideTip()
	self.sheetId = nil
	self.sheet.Visible = false
	self.rewards:Close()
	self.screen.Visible = false
end

-- Taille et position de l'ecran et de ses blocs (MapAtlas.layout, pur ; zone sure HudLayout.panel).
function MapUI:Layout()
	local size = self.gui.AbsoluteSize
	-- jamais sur la barre Roblox (v98 S2) : insets reels UiKit.insets() (barre, encoches, marge TV)
	local g = self.goalData
	local L = MapAtlas.layout(size.X, size.Y, UiKit.insets(), {
		minText = deviceMinText(),
		goal = g and {
			title = g.Title,
			message = g.Message,
			objectives = #g.Objectives,
			legend = self.legendOpen,
		} or { legend = self.legendOpen },
	})
	self.layoutInfo = L
	place(self.screen, L.Panel)
	self.title.TextSize = L.TitleSize
	place(self.titleBar, L.Title)
	place(self.close, L.Close)
	local rb = self.rewards.openButton
	if rb then
		place(rb, L.Rewards)
		rb.TextTransparency = 1
		rb.TextStrokeTransparency = 1
	end
	place(self.scroll, L.Map)
	place(self.legendButton, L.LegendButton)
	place(self.goal, L.Goal)
	self.goal.CanvasSize = UDim2.fromOffset(0, math.max(L.GoalInfo.H, L.Goal.h))
	local tipH = 2 * (L.SmallSize + 2) + 10
	place(self.tooltip, MapAtlas.rect(L.Map.x + 6, L.Map.y + 6, L.Map.w - 12, tipH))
	self.tooltip.TextSize = L.SmallSize
	local sh = L.Sheet
	place(self.sheet, sh)
	local c = L.Close.w
	self.sheetTitle.TextSize = L.BodySize + 2
	self.sheetTitle.Position = UDim2.fromOffset(L.Margin, 6)
	self.sheetTitle.Size = UDim2.fromOffset(math.max(sh.w - c - 3 * L.Margin, 60), c)
	self.sheetClose.Position = UDim2.fromOffset(sh.w - c - L.Margin, 6)
	self.sheetClose.Size = UDim2.fromOffset(c, c)
	self.sheetBody.Position = UDim2.fromOffset(L.Margin, c + 12)
	self.sheetBody.Size = UDim2.fromOffset(sh.w - 2 * L.Margin, math.max(sh.h - c - 12 - L.Margin, 40))
	return L
end

-- Compteurs du bandeau (IslandStats de l'ile en cours).
function MapUI:_counters(progress, L)
	local wide = MapAtlas.countersWide(L.Counters[1].w - 4, L.SmallSize)
	for i, c in ipairs(MapAtlas.counters(progress.IslandStats, wide)) do
		local slot = self.counters[c.Key]
		place(slot.chip, L.Counters[i])
		slot.tip = c.Tip
		local icon = math.clamp(L.Counters[i].h - 12, 28, 32) -- picto lisible : jamais sous 28 px
		slot.icon.Size = UDim2.fromOffset(icon, icon)
		slot.value.Text = c.Text
		slot.value.TextSize = L.SmallSize
		slot.value.Position = UDim2.fromOffset(icon + 10, 0)
		slot.value.Size = UDim2.new(1, -(icon + 14), 1, 0)
	end
end

-- Infobulle : texte court en haut de la carte, cachee apres 3 s (ou au toucher suivant du meme element).
function MapUI:ShowTip(message)
	local tip = self.tooltip
	if not tip or not message or message == "" then
		return
	end
	if tip.Visible and tip.Text == message then
		tip.Visible = false
		return
	end
	tip.Text = message
	tip.Visible = true
	self.tipToken += 1
	local token = self.tipToken
	pcall(function()
		task.delay(3, function()
			if self.tipToken == token and self.tooltip then
				self.tooltip.Visible = false
			end
		end)
	end)
end

function MapUI:HideTip()
	self.tipToken += 1
	if self.tooltip then
		self.tooltip.Visible = false
	end
end

-- Legende de la carte (4 pictos + mot), ouverte ou repliee par le bouton « ? » du bandeau.
function MapUI:ToggleLegend(force)
	if force == nil then
		self.legendOpen = not self.legendOpen
	else
		self.legendOpen = force == true
	end
	if self.open then
		self:Render(true, self.progress)
	end
	return self.legendOpen
end

function MapUI:LegendOpen()
	return self.legendOpen == true
end

-- Bandeau « Prochaine etape » (MapAtlas.goal / goalLayout) : tete, legende ouverte, 5 marches + ile suivante,
-- message d'etat, puces d'objectifs (boutons a infobulle).
function MapUI:_drawGoal(L)
	local goal = self.goal
	for _, child in ipairs(goal:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	self.goalButtons = {}
	local g = self.goalData
	local G = L.GoalInfo
	if not g then
		return
	end
	local small = G.TextSize
	-- tete : picto de l'ile en cours + « Prochaine etape : Jungle »
	picto(goal, "GoalIcon", g.CurrentIcon or "ile_actuelle", G.HeadIcon, MapAtlas.STATUS.current.Color, "!")
	local title = text(goal, { name = "GoalTitle", text = g.Title, size = G.TitleSize, color = UI.TitleText })
	place(title, G.Title)
	-- legende ouverte (4 entrees)
	-- legende ouverte dans une colonne qui defile : on la fait venir a l'ecran
	pcall(function()
		goal.CanvasPosition = Vector2.new(0, (G.Legend and G.Legend.y + G.Legend.h > L.Goal.h) and G.Legend.y - 4 or 0)
	end)
	if G.Legend then
		local box = frame(goal, "Legend")
		place(box, G.Legend)
		box.BackgroundTransparency = 0
		box.BackgroundColor3 = UI.Panel
		UiKit.round(box, 10)
		for i, e in ipairs(MapAtlas.legend()) do
			local r = G.LegendEntries[i]
			local row = frame(box, "Legend_" .. e.Key)
			place(row, r)
			picto(row, "Icon", e.Image, MapAtlas.rect(0, math.floor((r.h - 28) / 2), 28, 28), e.Color, e.Glyph)
			local l = text(row, { name = "Text", text = e.Text, size = small })
			l.Position = UDim2.fromOffset(34, 0)
			l.Size = UDim2.new(1, -34, 1, 0)
			l.TextWrapped = false
			l.TextTruncate = Enum.TextTruncate.AtEnd
		end
	end
	-- 5 marches de l'ile en cours (niveau_1 .. niveau_5), puis fleche et ile suivante
	for i, st in ipairs(g.Steps) do
		local r = G.Steps[i]
		local stair = frame(goal, "Stair_" .. i)
		place(stair, r)
		stair:SetAttribute("StepState", st.State)
		stair.BackgroundTransparency = 0
		stair.BackgroundColor3 = st.State == "current" and GOLD or UI.Panel
		UiKit.round(stair, 8)
		UiKit.stroke(stair, st.State == "current" and 3 or 1, st.State == "current" and WHITE or UI.PanelEdge)
		local icon, isImage = picto(
			stair,
			"Level",
			st.Image,
			MapAtlas.rect(0, 0, r.w, r.h),
			st.State == "done" and GREEN or LOCK,
			tostring(i)
		)
		local img = icon:FindFirstChild("Image")
		if isImage and img and st.State == "locked" then
			img.ImageTransparency = 0.55 -- niveau a venir : estompe
		end
		if st.State == "done" then
			local s2 = math.max(14, math.floor(r.w * 0.45))
			local mark =
				picto(stair, "Done", "objectif_termine", MapAtlas.rect(r.w - s2 + 4, r.h - s2 + 4, s2, s2), GREEN, "V")
			mark:SetAttribute("PictoBadge", true) -- coin de la marche : signe d'appoint, la marche reste le picto
		end
	end
	picto(goal, "GoalArrow", "fleche_droite", G.Arrow, PATH, ">")
	local nextIcon = picto(goal, "NextIsland", g.NextIcon, G.Next, MapAtlas.STATUS.locked.Color, "?")
	if g.NextLocked then
		local s2 = math.max(14, math.floor(G.Next.w * 0.5))
		local lock =
			picto(nextIcon, "Lock", "cadenas", MapAtlas.rect(G.Next.w - s2 + 4, G.Next.h - s2 + 4, s2, s2), LOCK, "?")
		lock:SetAttribute("PictoBadge", true)
	end
	if G.NextName and g.NextId then
		local nm = text(goal, {
			name = "NextName",
			text = MapAtlas.ShortNames[g.NextId] or g.NextId,
			size = small,
			color = g.NextLocked and UI.TextMuted or UI.TitleText,
		})
		place(nm, G.NextName)
		nm.TextWrapped = false
		nm.TextTruncate = Enum.TextTruncate.AtEnd
	end
	-- message d'etat explicite
	picto(goal, "GoalStateIcon", g.MessageIcon, G.MessageIcon, MapAtlas.STATUS.current.Color, "!")
	local msg = text(goal, {
		name = "GoalMessage",
		text = g.Message,
		size = small,
		color = g.State == "done" and GREEN or UI.Text,
	})
	place(msg, G.Message)
	-- objectifs du niveau en cours (4 au plus)
	if G.ObjectiveRow and #g.Objectives > 0 then
		local row = Instance.new("ScrollingFrame")
		row.Name = "GoalObjectives"
		row.BackgroundTransparency = 1
		row.BorderSizePixel = 0
		row.ScrollBarThickness = 4
		row.ScrollingDirection = Enum.ScrollingDirection.X
		row.CanvasSize = UDim2.fromOffset(G.ObjectiveCanvasW, G.ObjectiveRow.h)
		row.Parent = goal
		place(row, G.ObjectiveRow)
		for i, o in ipairs(g.Objectives) do
			local r = G.Objectives[i]
			if r then
				local chip = Instance.new("TextButton")
				chip.Name = "Goal_" .. tostring(o.Kind) .. "_" .. i
				chip.Text = ""
				chip.AutoButtonColor = false
				chip.BorderSizePixel = 0
				chip.BackgroundColor3 = o.Done and Color3.fromRGB(46, 92, 60) or UI.Panel
				chip.Parent = row
				place(chip, r)
				chip:SetAttribute("Objective", o.Kind)
				UiKit.round(chip, 10)
				UiKit.stroke(chip, 2, o.Done and GREEN or UI.PanelEdge)
				picto(chip, "Icon", o.Image, MapAtlas.rect(4, math.floor((r.h - 32) / 2), 32, 32), o.Color, o.Glyph)
				if o.Done then
					local mark =
						picto(chip, "Done", "objectif_termine", MapAtlas.rect(22, r.h - 22, 18, 18), GREEN, "V")
					mark:SetAttribute("PictoBadge", true)
				end
				local x = 42
				local count =
					text(chip, { name = "Count", text = o.Count, size = small, align = Enum.TextXAlignment.Right })
				count.TextWrapped = false
				count.TextTruncate = Enum.TextTruncate.AtEnd
				if G.ObjectiveWide then
					local cw = math.min(r.w - x - 6, MapAtlas.textWidth(o.Count, small) + 8)
					count.Position = UDim2.fromOffset(r.w - 6 - cw, 2)
					count.Size = UDim2.fromOffset(cw, small + 6)
					local label = text(chip, { name = "Label", text = o.Short, size = small })
					label.Position = UDim2.fromOffset(x, 2)
					label.Size = UDim2.fromOffset(math.max(r.w - x - cw - 10, 10), small + 6)
					label.TextWrapped = false
					label.TextTruncate = Enum.TextTruncate.AtEnd
				else
					count.TextXAlignment = Enum.TextXAlignment.Left
					count.Position = UDim2.fromOffset(x, 2)
					count.Size = UDim2.fromOffset(r.w - x - 6, small + 6)
				end
				local bar = frame(chip, "Bar", UDim2.fromOffset(x, r.h - 14), UDim2.fromOffset(r.w - x - 8, 8))
				bar.BackgroundTransparency = 0
				bar.BackgroundColor3 = UI.SegmentOff
				UiKit.round(bar, 4)
				local fill = frame(bar, "Fill", nil, UDim2.fromScale(o.Frac, 1))
				fill.BackgroundTransparency = 0
				fill.BackgroundColor3 = o.Done and GREEN or PATH
				UiKit.round(fill, 4)
				local tipText = o.Text
				chip.Activated:Connect(function()
					self:ShowTip(tipText)
				end)
				pcall(function()
					chip.SelectionGained:Connect(function()
						self:ShowTip(tipText)
					end)
				end)
				table.insert(self.goalButtons, chip)
			end
		end
	end
end

-- Pastille du bouton coffre : nombre de caisses a ouvrir (cachee a zero).
function MapUI:_rewardsBadge(progress, L)
	local rb = self.rewards.openButton
	if not rb then
		return
	end
	local old = rb:FindFirstChild("CrateCount")
	if old then
		old:Destroy()
	end
	local n = MapModel.crateTotal(progress.Crates)
	if n > 0 then
		local s = math.max(22, math.floor(L.Rewards.w * 0.46))
		countBadge(rb, "CrateCount", MapAtlas.rect(L.Rewards.w - s + 6, -6, s, s), n, 16)
	end
end

-- Une ile de la carte (bouton) dans la toile, au rectangle r.
function MapUI:_island(isl, r, L)
	local btn = Instance.new("TextButton")
	btn.Name = "Island_" .. isl.Id
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.BackgroundTransparency = 1
	btn.BorderSizePixel = 0
	btn.Selectable = true
	-- ancre au centre : la pulsation (UIScale) grossit l'ile sur place
	btn.AnchorPoint = Vector2.new(0.5, 0.5)
	btn.Position = UDim2.fromOffset(r.x + r.w / 2, r.y + r.h / 2)
	btn.Size = UDim2.fromOffset(r.w, r.h)
	btn:SetAttribute("IslandState", isl.State)
	btn.Parent = self.scroll
	btn.Activated:Connect(function()
		self:OpenSheet(isl.Id)
	end)
	local parts = MapAtlas.islandParts(r.w, r.h, L.SmallSize, isl.Condition, isl.ShortName)
	local paint = isl.Locked and MapAtlas.grey or function(c)
		return c
	end
	local biome = MapAtlas.Art[isl.Id]
	local art = frame(btn, "Art")
	place(art, parts.Land)
	-- vignette d'ile Blender (biome_*, lot pictos) si elle existe ; sinon les formes dessinees du biome
	local biomeImage = UiKit.image(art, "BiomeImage", MapAtlas.BIOME_ICON[isl.Id] or "")
	if biomeImage then
		biomeImage:SetAttribute("ZLift", 1)
		art:SetAttribute("Picto", MapAtlas.BIOME_ICON[isl.Id])
		if isl.Locked then
			biomeImage.ImageColor3 = Color3.fromRGB(110, 116, 128) -- ile verrouillee : grisee
			biomeImage.ImageTransparency = 0.15
		end
		if isl.Active then
			local first = biome and biome.Land[1] or { X = 0.5, Y = 0.56, W = 0.96, H = 0.78, Rot = 0, Round = 999 }
			local halo = UiKit.shape(
				art,
				"Halo",
				PATH,
				UDim2.fromScale(first.X, first.Y),
				UDim2.fromScale(first.W * 1.04, first.H * 1.08),
				first.Rot,
				999
			)
			halo.BackgroundTransparency = 0.45
		end
	elseif biome then
		local first = biome.Land[1]
		-- ombre sur la mer, rivage clair, halo dore de l'ile actuelle, puis la terre et la mini-scene
		local shadow = UiKit.shape(
			art,
			"Shadow",
			Color3.fromRGB(10, 40, 80),
			UDim2.new(first.X, 0, first.Y, 6),
			UDim2.fromScale(first.W, first.H),
			first.Rot,
			first.Round
		)
		shadow.BackgroundTransparency = 0.6
		if isl.Active then
			local halo = UiKit.shape(
				art,
				"Halo",
				PATH,
				UDim2.fromScale(first.X, first.Y),
				UDim2.fromScale(first.W * 1.1, first.H * 1.14),
				first.Rot,
				first.Round
			)
			halo.BackgroundTransparency = 0.25
		end
		UiKit.shape(
			art,
			"Shore",
			rgb(paint(biome.Shore)),
			UDim2.fromScale(first.X, first.Y),
			UDim2.fromScale(first.W * 1.04, first.H * 1.06),
			first.Rot,
			first.Round
		)
		for k, sh in ipairs(biome.Land) do
			local land = UiKit.shape(
				art,
				"Land_" .. sh.Kind .. k,
				rgb(paint(sh.Color)),
				UDim2.fromScale(sh.X, sh.Y),
				UDim2.fromScale(sh.W, sh.H),
				sh.Rot,
				sh.Round > 0 and sh.Round or nil
			)
			land:SetAttribute("ZLift", 1)
		end
		for k, sh in ipairs(biome.Scene) do
			local deco = UiKit.shape(
				art,
				"Scene_" .. sh.Kind .. k,
				rgb(paint(sh.Color)),
				UDim2.fromScale(sh.X, sh.Y),
				UDim2.fromScale(sh.W, sh.H),
				sh.Rot,
				sh.Round > 0 and sh.Round or nil
			)
			deco:SetAttribute("ZLift", 2)
		end
	end
	if isl.Locked then
		lockOverlay(art, false, parts.Lock.w)
	end
	-- nom court
	local plate =
		text(btn, { name = "IslandName", text = isl.ShortName, size = L.SmallSize, align = Enum.TextXAlignment.Center })
	place(plate, parts.Name)
	plate:SetAttribute("ZLift", 3)
	plate.TextWrapped = false
	plate.TextTruncate = Enum.TextTruncate.AtEnd
	plate.BackgroundTransparency = 0.15
	plate.BackgroundColor3 = isl.State == "done" and GREEN or (isl.Active and GOLD or UI.PanelEdge)
	UiKit.round(plate, 10)
	crown(btn, parts.Crown, isl.BossBeaten):SetAttribute("ZLift", 3)
	if isl.Locked then
		local cond = text(
			btn,
			{ name = "Condition", text = isl.Condition or "", size = L.SmallSize, align = Enum.TextXAlignment.Center }
		)
		place(cond, parts.Condition)
		cond:SetAttribute("ZLift", 3)
		cond.BackgroundTransparency = 0.2
		cond.BackgroundColor3 = UI.Veil
		UiKit.round(cond, 8)
	else
		-- niveau atteint : picto « niveau_n » (lot pictos) ; repli : anneau « n/5 », medaillon + 5 segments autour
		local ring = frame(btn, "Ring")
		place(ring, parts.Ring)
		ring:SetAttribute("ZLift", 3)
		local levelKey = "niveau_" .. math.clamp(isl.Done or 0, 1, MapAtlas.LEVELS)
		local levelImage = UiKit.image(ring, "LevelImage", levelKey)
		if levelImage then
			ring:SetAttribute("Picto", levelKey)
			if (isl.Done or 0) == 0 then
				levelImage.ImageTransparency = 0.5 -- aucun niveau valide : niveau 1 en cours, estompe
			end
		end
		ring.BackgroundTransparency = levelImage and 1 or 0
		ring.BackgroundColor3 = UI.PanelDeep
		UiKit.round(ring, 999)
		if not levelImage then
			UiKit.stroke(ring, 2, isl.State == "done" and GREEN or UI.PanelEdge)
		end
		local dot = math.max(6, math.floor(parts.Ring.w * 0.2))
		for _, d in ipairs(levelImage and {} or MapAtlas.ringDots(isl.Done, MapAtlas.LEVELS)) do
			local seg = UiKit.shape(
				ring,
				"Seg" .. d.Index,
				d.Filled and PATH or UI.SegmentOff,
				UDim2.fromScale(d.X, d.Y),
				UDim2.fromOffset(dot, dot),
				0,
				999
			)
			UiKit.stroke(seg, 1, UI.PanelEdge)
		end
		if not levelImage then
			local rt =
				text(ring, { name = "RingText", text = isl.RingText, size = 16, align = Enum.TextXAlignment.Center })
			rt.Size = UDim2.fromScale(1, 1)
			rt.TextWrapped = false
		end
		-- especes de l'ile
		local area = frame(btn, "Species")
		place(area, parts.Species)
		area:SetAttribute("ZLift", 3)
		area.BackgroundTransparency = 0.35 -- fond sombre leger : pastilles lisibles sur toutes les terres
		area.BackgroundColor3 = UI.PanelEdge
		UiKit.round(area, 8)
		local grid = MapAtlas.speciesGrid(#isl.Species, parts.Species.w - 4, parts.Species.h - 4)
		if grid.Size >= MapAtlas.MIN_PORTRAIT then
			for j, sp in ipairs(isl.Species) do
				local c = grid.Cells[j]
				speciesDot(area, "Sp" .. j, sp, MapAtlas.rect(c.x + 2, c.y + 2, c.w, c.h), true)
			end
		else
			-- petite ile (telephone) : des portraits de moins de 16 px seraient des points de couleur illisibles (T10) ;
			-- a la place, le picto « especes capturees » et le compte n/N (detail des especes dans la fiche)
			local h = parts.Species.h
			local s2 = math.clamp(h - 6, 20, 32)
			picto(
				area,
				"SpeciesIcon",
				"especes_capturees",
				MapAtlas.rect(3, math.floor((h - s2) / 2), s2, s2),
				GREEN,
				"C"
			)
			local n = text(area, {
				name = "SpeciesCount",
				text = string.format("%d/%d", isl.CapturedCount or 0, #isl.Species),
				size = L.SmallSize,
			})
			n.Position = UDim2.fromOffset(s2 + 6, 0)
			n.Size = UDim2.new(1, -(s2 + 8), 1, 0)
			n.TextWrapped = false
			n.TextTruncate = Enum.TextTruncate.AtEnd
		end
		if isl.Crates > 0 then
			-- caisses pretes : picto « recompense_prete » et leur nombre (avant : pastille rouge unie)
			local cr = parts.Crate
			local holder, isImage = picto(
				btn,
				"CrateBadge",
				"recompense_prete",
				MapAtlas.rect(cr.x, cr.y - 4, math.max(cr.w, 30), math.max(cr.h, 30)),
				MapAtlas.STATUS.crates.Color,
				tostring(isl.Crates)
			)
			holder:SetAttribute("ZLift", 4)
			if isImage and isl.Crates > 1 then
				local n = text(holder, {
					name = "Count",
					text = tostring(isl.Crates),
					size = 16,
					align = Enum.TextXAlignment.Center,
				})
				n.Position = UDim2.new(1, -20, 1, -20)
				n.Size = UDim2.fromOffset(20, 20)
				n.TextWrapped = false
			end
		end
	end
	-- statut en picto (jamais une pastille unie) : ile actuelle / terminee ; le cadenas couvre une ile verrouillee
	local statusKey = (isl.Status == "current" or isl.Status == "done") and MapAtlas.STATUS[isl.Status].Image or nil
	local statusImage = statusKey and UiKit.image(btn, "StatusImage", statusKey)
	if statusImage then
		statusImage.AnchorPoint = Vector2.new(0, 0)
		place(statusImage, parts.Status)
		statusImage:SetAttribute("ZLift", 4)
		statusImage:SetAttribute("Picto", statusKey)
	end
	if isl.Active and not statusImage then
		-- drapeau planté sur l'ile actuelle (repli du picto « ile_actuelle »)
		local flag = frame(btn, "Flag")
		place(flag, parts.Flag)
		flag:SetAttribute("ZLift", 3)
		UiKit.shape(flag, "Pole", Color3.fromRGB(70, 50, 40), UDim2.fromScale(0.1, 0.5), UDim2.new(0, 3, 1, 0), 0)
		UiKit.shape(
			flag,
			"Cloth",
			Color3.fromRGB(226, 60, 50),
			UDim2.fromScale(0.55, 0.2),
			UDim2.fromScale(0.9, 0.36),
			0,
			3
		)
	end
	if isl.Active then
		local scale = Instance.new("UIScale")
		scale.Name = "PulseScale"
		scale.Parent = btn
	end
	-- ordre de progression : numero 1 a 5 devant le nom
	local order = text(btn, {
		name = "Order",
		text = tostring(isl.Index or ""),
		size = L.SmallSize,
		align = Enum.TextXAlignment.Center,
	})
	place(order, parts.Order)
	order:SetAttribute("ZLift", 3)
	order.TextWrapped = false
	order.BackgroundTransparency = 0
	order.BackgroundColor3 = isl.Locked and LOCK or PATH
	order.TextColor3 = isl.Locked and WHITE or UI.CardText
	order.TextStrokeTransparency = isl.Locked and 0 or 1
	UiKit.round(order, 999)
	return btn
end

-- Petit bateau (bois, voile blanche, fanion rouge) pres de l'ile actuelle.
local function boat(parent, r)
	local b = frame(parent, "Boat")
	place(b, r)
	UiKit.shape(b, "Hull", Color3.fromRGB(150, 96, 56), UDim2.fromScale(0.5, 0.8), UDim2.fromScale(0.9, 0.26), 0, 6)
	UiKit.shape(b, "Mast", Color3.fromRGB(90, 60, 40), UDim2.fromScale(0.5, 0.42), UDim2.fromScale(0.06, 0.6), 0)
	UiKit.shape(
		b,
		"Sail",
		Color3.fromRGB(250, 248, 236),
		UDim2.fromScale(0.68, 0.44),
		UDim2.fromScale(0.34, 0.44),
		0,
		3
	)
	UiKit.shape(b, "Pennant", Color3.fromRGB(226, 60, 50), UDim2.fromScale(0.58, 0.1), UDim2.fromScale(0.18, 0.1), 0, 2)
	return b
end

-- Dessine la carte : mer, vagues, chemin, iles, bateau ; relie les iles en cycle pour la manette.
function MapUI:_drawMap(L, opening)
	local scroll = self.scroll
	for _, child in ipairs(scroll:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local A = L.Atlas
	scroll.CanvasSize = UDim2.fromOffset(A.CanvasW, A.CanvasH)
	scroll.ScrollingDirection = A.Vertical and Enum.ScrollingDirection.Y or Enum.ScrollingDirection.X
	local sea = frame(scroll, "Sea", UDim2.new(0, 0, 0, 0), UDim2.fromOffset(A.CanvasW, A.CanvasH))
	sea.BackgroundTransparency = 0
	sea.BackgroundColor3 = SEA_DEEP
	gradient(sea, SEA_TOP, SEA_DEEP)
	for i, w in ipairs(MapAtlas.waves(A.Vertical and 16 or 18)) do
		local wave = UiKit.shape(
			scroll,
			"Wave" .. i,
			WHITE,
			UDim2.fromOffset(math.floor(w.X * A.CanvasW), math.floor(w.Y * A.CanvasH)),
			UDim2.fromOffset(math.floor(w.W * A.CanvasW), 3),
			0,
			2
		)
		wave.BackgroundTransparency = 0.55 + 0.15 * w.Phase
	end
	local isl = self.islands
	-- chemin en pointilles (ordre de progression) : jaune si l'ile d'arrivee est ouverte, gris sinon
	for i = 2, #isl do
		local link = frame(scroll, "Link_" .. isl[i].Id, UDim2.new(0, 0, 0, 0), UDim2.fromOffset(A.CanvasW, A.CanvasH))
		local reached = isl[i].State ~= "locked"
		for k, d in ipairs(MapAtlas.pathDashes(A.Islands[i - 1], A.Islands[i], 12, 9)) do
			local dash = UiKit.shape(
				link,
				"Dash" .. k,
				reached and PATH or LOCK,
				UDim2.fromOffset(d.x, d.y),
				UDim2.fromOffset(d.len, 6),
				d.rot,
				3
			)
			dash.BackgroundTransparency = reached and 0 or 0.25
		end
	end
	-- fleches du chemin (sens de progression 1 -> 5), sur la mer entre deux iles
	local marks = frame(scroll, "PathMarks", UDim2.new(0, 0, 0, 0), UDim2.fromOffset(A.CanvasW, A.CanvasH))
	for i = 2, #isl do
		local r = MapAtlas.pathArrow(A.Islands[i - 1], A.Islands[i], 28)
		if r and r.Cover < 0.75 then
			local arrow = picto(marks, "Arrow_" .. i, "fleche_droite", r, isl[i].Locked and LOCK or PATH, ">")
			arrow.Rotation = r.rot
			local img = arrow:FindFirstChild("Image")
			if img and isl[i].Locked then
				img.ImageColor3 = Color3.fromRGB(150, 154, 162)
			end
		end
	end
	self.buttons = {}
	local active = 1
	for i, row in ipairs(isl) do
		if row.Active then
			active = i
		end
	end
	-- petit bateau pres de l'ile actuelle : pose AVANT les iles (dessine dessous, jamais sur le bouton d'une ile)
	if A.Islands[active] then
		boat(scroll, MapAtlas.boat(A, active))
	end
	for i, row in ipairs(isl) do
		self.buttons[i] = self:_island(row, A.Islands[i], L)
	end
	self.activeIndex = active
	-- manette : cycle des iles (suivante / precedente, dans les deux axes)
	for i, b in ipairs(self.buttons) do
		local nextI, prevI = MapAtlas.padNeighbors(i, #self.buttons)
		b.NextSelectionDown = self.buttons[nextI]
		b.NextSelectionRight = self.buttons[nextI]
		b.NextSelectionUp = self.buttons[prevI]
		b.NextSelectionLeft = self.buttons[prevI]
	end
	-- manette : de la premiere ile, « haut » remonte vers le bandeau (objectifs, compteurs, legende)
	local headerFirst = (self.goalButtons and self.goalButtons[1]) or self.counters.Explorations.chip
	if self.buttons[1] then
		self.buttons[1].NextSelectionUp = headerFirst
	end
	self:_linkHeader()
	local ar = A.Islands[active]
	if ar then
		if opening then
			-- defilement court eventuel : l'ile actuelle est amenee a l'ecran ; puis pulsation breve (2 battements)
			pcall(function()
				local maxX, maxY = math.max(A.CanvasW - L.Map.w, 0), math.max(A.CanvasH - L.Map.h, 0)
				scroll.CanvasPosition =
					Vector2.new(math.clamp(ar.cx - L.Map.w / 2, 0, maxX), math.clamp(ar.cy - L.Map.h / 2, 0, maxY))
			end)
			self:_pulse(self.buttons[active])
		end
	end
end

-- Manette : rangee du bandeau (compteurs, legende) et puces d'objectifs reliees gauche / droite ; « bas » revient
-- sur l'ile en cours. Chaque element montre son infobulle quand il recoit la selection.
function MapUI:_linkHeader()
	local row = {
		self.counters.Explorations.chip,
		self.counters.Seen.chip,
		self.counters.Captured.chip,
		self.legendButton,
	}
	local target = self.buttons[self.activeIndex or 1]
	local chips = self.goalButtons or {}
	for i, b in ipairs(row) do
		b.NextSelectionLeft = row[i - 1] or row[#row]
		b.NextSelectionRight = row[i + 1] or row[1]
		b.NextSelectionDown = chips[1] or target
	end
	for i, b in ipairs(chips) do
		b.NextSelectionLeft = chips[i - 1] or chips[#chips]
		b.NextSelectionRight = chips[i + 1] or chips[1]
		b.NextSelectionUp = row[1]
		b.NextSelectionDown = target
	end
end

function MapUI:_pulse(btn)
	local scale = btn and btn:FindFirstChild("PulseScale")
	if not scale then
		return
	end
	pcall(function()
		scale.Scale = 1
		local tween = game:GetService("TweenService"):Create(
			scale,
			TweenInfo.new(0.3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 1, true),
			{ Scale = 1.07 }
		)
		pcall(function()
			tween.Completed:Connect(function()
				scale.Scale = 1 -- etat final force (tween annule ou non)
			end)
		end)
		tween:Play()
	end)
end

-- Pastilles des niveaux (Step1..n) reliees par des traits (Path1..n-1), sur une ligne.
local function levelStrip(parent, nodes, body, order)
	local strip = frame(parent, "Levels", nil, UDim2.new(1, 0, 0, 52))
	strip.LayoutOrder = order
	local n = #nodes
	for i, node in ipairs(nodes) do
		local t = n == 1 and 0.5 or (i - 1) / (n - 1)
		if i < n then
			local path = frame(
				strip,
				"Path" .. i,
				UDim2.new(0.08 + 0.84 * t, 0, 0.5, 0),
				UDim2.new(0.84 / math.max(n - 1, 1), 0, 0, 8)
			)
			path.AnchorPoint = Vector2.new(0, 0.5)
			path.BackgroundTransparency = nodes[i + 1].State == "locked" and 0.55 or 0
			path.BackgroundColor3 = PATH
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
		-- numero du niveau en picto (niveau_n) ; le signe texte reste en repli
		local key = "niveau_" .. math.clamp(tonumber(node.Id) or i, 1, 9)
		local img = UiKit.image(step, "LevelImage", key, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.86, 0.86))
		if img then
			step.TextTransparency = 1
			step.TextStrokeTransparency = 1
			step.BackgroundColor3 = current and PATH or UI.PanelDeep
			if node.State == "locked" then
				img.ImageTransparency = 0.55
			end
		end
	end
	return strip
end

-- Illustration d'une ile (MapModel.Biomes) dans `art` : ciel, sol, formes du biome (bandeau de la fiche).
local function drawBiome(art, id, locked)
	local biome = MapModel.Biomes[id]
	if not biome then
		return
	end
	local paint = locked and MapAtlas.grey or function(c)
		return c
	end
	art.BackgroundColor3 = rgb(paint(biome.Sky))
	local ground = frame(art, "Art_Ground", UDim2.fromScale(0, 0.55), UDim2.fromScale(1, 0.45))
	ground.BackgroundTransparency = 0
	ground.BackgroundColor3 = rgb(paint(biome.Ground))
	for i, sh in ipairs(biome.Shapes) do
		UiKit.shape(
			art,
			"Art_" .. sh.Kind .. i,
			rgb(paint(sh.Color)),
			UDim2.fromScale(sh.X, sh.Y),
			UDim2.fromScale(sh.W, sh.H),
			sh.Rot,
			sh.Round > 0 and sh.Round or nil
		)
	end
end

local function section(parent, name, label, size, order)
	local t = text(parent, { name = name, text = label, size = size, color = UI.TitleText, order = order })
	t.TextWrapped = false
	return t
end

-- Contenu de la fiche de l'ile self.sheetId (reconstruit a chaque nouvel etat du serveur).
function MapUI:_drawSheet(L)
	local isl
	for _, row in ipairs(self.islands or {}) do
		if row.Id == self.sheetId then
			isl = row
		end
	end
	if not isl then
		self:CloseSheet()
		return
	end
	local map = self.progress and self.progress.Map
	local S = MapAtlas.sheet(isl, map, {
		format = self.deps.formatObjective,
		rewardLine = function(reward)
			return MapModel.rewardLine(reward)
		end,
		nextStop = MapModel.nextStopTitle,
	})
	self.sheetData = S
	self.sheetTitle.Text = S.Title
	local body = self.sheetBody
	for _, child in ipairs(body:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local w = L.Sheet.w - 2 * L.Margin - 8
	local size = L.BodySize
	local small = L.SmallSize
	local order = 0
	local function nextOrder()
		order += 1
		return order
	end
	-- 1. illustration + etat
	local banner = frame(body, "Banner", nil, UDim2.new(1, -8, 0, math.floor(math.clamp(w * 0.34, 96, 170))))
	banner.BackgroundTransparency = 0
	banner.ClipsDescendants = true
	banner.LayoutOrder = nextOrder()
	UiKit.round(banner, Theme.Radius.Card)
	drawBiome(banner, isl.Id, isl.Locked)
	if isl.Locked then
		lockOverlay(banner, true, 56)
	end
	local chip = text(banner, { name = "State", text = S.StateText, size = small, align = Enum.TextXAlignment.Center })
	chip.AnchorPoint = Vector2.new(1, 0)
	chip.Position = UDim2.new(1, -8, 0, 8)
	chip.Size = UDim2.fromOffset(math.max(120, MapAtlas.textWidth(S.StateText, small) + 20), small + 12)
	chip.BackgroundTransparency = 0
	chip.BackgroundColor3 = rgb(MapModel.StateColor[S.State] or MapModel.StateColor.locked)
	chip.TextColor3 = S.State == "open" and UI.CardText or WHITE -- contraste (audit M5)
	chip.TextStrokeTransparency = S.State == "open" and 1 or 0
	UiKit.round(chip, 10)
	-- message d'etat explicite (picto + phrase) : « Verrouillée : finis d'abord la Savane », « Île terminée ! »...
	if S.StateMessage then
		local st = frame(body, "StateLine", nil, UDim2.new(1, -8, 0, math.max(36, 2 * (small + 3) + 6)))
		st.LayoutOrder = nextOrder()
		picto(st, "StateIcon", S.StateIcon, MapAtlas.rect(0, 2, 32, 32), MapAtlas.STATUS.locked.Color, "!")
		local sm = text(st, { name = "StateMessage", text = S.StateMessage, size = small })
		sm.Position = UDim2.fromOffset(40, 0)
		sm.Size = UDim2.new(1, -40, 1, 0)
	end
	-- 2. niveaux
	text(body, { name = "LevelText", text = S.LevelText, size = size, order = nextOrder() })
	levelStrip(body, S.Nodes, size, nextOrder())
	-- 3. boss
	local bossRow = frame(body, "BossRow", nil, UDim2.new(1, -8, 0, math.max(32, size + 14)))
	bossRow.LayoutOrder = nextOrder()
	crown(bossRow, MapAtlas.rect(0, 2, math.max(28, size + 8), math.max(28, size + 8)), S.BossBeaten)
	local boss = text(bossRow, { name = "LevelBoss", text = S.BossText, size = size })
	boss.Position = UDim2.fromOffset(math.max(28, size + 8) + 8, 0)
	boss.Size = UDim2.new(1, -(math.max(28, size + 8) + 8), 1, 0)
	-- 4. objectifs du niveau en cours
	if S.NextStop then
		text(body, { name = "NextStop", text = S.NextStop, size = size + 2, color = UI.Coin, order = nextOrder() })
	end
	if #S.Objectives > 0 then
		section(body, "ObjectivesTitle", "Objectifs du niveau", size, nextOrder())
		for i, o in ipairs(S.Objectives) do
			local row = frame(body, "Objective" .. i, nil, UDim2.new(1, -8, 0, small * 2 + 22))
			row.LayoutOrder = nextOrder()
			-- type d'objectif en picto (obj_*, explorations, niveau_habitat, boss_crane...)
			local ic = MapAtlas.objectiveIcon(o.Kind, o.Done)
			picto(row, "KindIcon", ic.Image, MapAtlas.rect(0, 2, 32, 32), ic.Color, ic.Glyph)
			local label =
				text(row, { name = "Check" .. i, text = o.Text, size = small, color = o.Done and GREEN or WHITE })
			label.Position = UDim2.fromOffset(40, 0)
			label.Size = UDim2.new(1, -76, 0, small * 2 + 4)
			label.TextYAlignment = Enum.TextYAlignment.Top
			local barBg = frame(row, "Bar", UDim2.new(0, 40, 1, -12), UDim2.new(1, -76, 0, 10))
			barBg.BackgroundTransparency = 0
			barBg.BackgroundColor3 = UI.SegmentOff
			UiKit.round(barBg, 5)
			local fill = frame(barBg, "Fill", nil, UDim2.fromScale(o.Frac, 1))
			fill.BackgroundTransparency = 0
			fill.BackgroundColor3 = o.Done and GREEN or PATH
			UiKit.round(fill, 5)
			-- etat : objectif_termine (coche) ou objectif_en_cours (sablier) ; avant : un rond de couleur
			local mark = picto(
				row,
				"Mark",
				o.Done and "objectif_termine" or "objectif_en_cours",
				MapAtlas.rect(0, 2, 28, 28),
				o.Done and GREEN or UI.SegmentOff,
				o.Done and "V" or "…"
			)
			mark.AnchorPoint = Vector2.new(1, 0)
			mark.Position = UDim2.new(1, 0, 0, 2)
		end
	end
	if S.Info then
		local info = text(body, {
			name = "Info",
			text = S.Info,
			size = small,
			color = UI.TextMuted,
			order = nextOrder(),
			dim = UDim2.new(1, -8, 0, small * 2 + 8),
		})
		info.TextYAlignment = Enum.TextYAlignment.Top
	end
	-- 5. especes de l'ile (silhouettes si inconnues ou ile verrouillee)
	local seen = 0
	for _, sp in ipairs(S.Species) do
		seen += sp.State == "captured" and 1 or 0
	end
	section(
		body,
		"SpeciesTitle",
		string.format("Animaux de l’île : %d/%d capturés", seen, #S.Species),
		size,
		nextOrder()
	)
	local cell, cellH = 64, 64 + small + 8
	local cols = math.max(1, math.floor((w - 8) / (cell + 8)))
	local rows = math.ceil(#S.Species / cols)
	local grid = frame(body, "SpeciesGrid", nil, UDim2.new(1, -8, 0, rows * (cellH + 6)))
	grid.LayoutOrder = nextOrder()
	for j, sp in ipairs(S.Species) do
		local c, r = (j - 1) % cols, math.floor((j - 1) / cols)
		local tile =
			frame(grid, "Animal" .. j, UDim2.fromOffset(c * (cell + 8), r * (cellH + 6)), UDim2.fromOffset(cell, cellH))
		speciesDot(tile, "Dot", sp, MapAtlas.rect(6, 0, cell - 12, cell - 12), true)
		local name = text(tile, { name = "Name", text = sp.Name, size = small, align = Enum.TextXAlignment.Center })
		name.Position = UDim2.fromOffset(0, cell - 10)
		name.Size = UDim2.fromOffset(cell, small + 6)
		name.TextWrapped = false
		name.TextTruncate = Enum.TextTruncate.AtEnd
		name.TextColor3 = sp.State == "captured" and WHITE or UI.TextMuted
	end
	-- 6. recompenses
	section(body, "RewardsTitle", "Récompenses", size, nextOrder())
	if S.RewardLine then
		local r = text(body, {
			name = "Reward",
			text = S.RewardLine,
			size = small,
			color = UI.Coin,
			order = nextOrder(),
			dim = UDim2.new(1, -8, 0, 0),
		})
		r.AutomaticSize = Enum.AutomaticSize.Y
	end
	if S.CrateCount > 0 then
		local open = UiKit.bigButton(
			body,
			"OpenCrates",
			string.format("Ouvrir %d caisse%s", S.CrateCount, S.CrateCount > 1 and "s" or ""),
			"Gold",
			true,
			size
		)
		open.Size = UDim2.new(1, -8, 0, math.max(48, size * 2 + 8))
		open.LayoutOrder = nextOrder()
		open.Activated:Connect(function()
			self:CloseSheet()
			self.rewards:Show()
		end)
	end
	-- 7. Y aller (ile en cours seulement)
	if S.CanGo then
		local play = UiKit.bigButton(body, "Play", "Y aller", "Play", true, size + 6)
		play.Size = UDim2.new(1, -8, 0, math.max(56, size * 2 + 12))
		play.LayoutOrder = 100
		play.Activated:Connect(function()
			if self.deps.onPlay then
				self.deps.onPlay()
			end
		end)
		self.playButton = play
	else
		self.playButton = nil
	end
end

-- Ouvre la fiche de l'ile id (toucher, clic ou A sur une ile).
function MapUI:OpenSheet(id)
	if not self.open then
		return
	end
	self.sheetId = id
	self.rewards:Close()
	self.sheet.Visible = true
	self:_drawSheet(self.layoutInfo or self:Layout())
	for _, b in ipairs(self.buttons) do
		b.Selectable = false -- manette : la fiche est modale
	end
	stack(self.screen, Z)
	UiKit.popIn(self.sheet)
end

function MapUI:CloseSheet()
	self.sheetId = nil
	self.sheet.Visible = false
	for _, b in ipairs(self.buttons or {}) do
		b.Selectable = true
	end
end

-- Manette (PadNav) : contexte et bouton a selectionner. Carte : l'ile actuelle ; fiche : « Y aller » sinon la croix.
-- Ecran « Recompenses » (caisses) ouvert par-dessus la carte (audit v106 : la manette restait sur une ile cachee
-- derriere lui, A ouvrait une fiche et B fermait toute la carte).
function MapUI:RewardsOpen()
	return self.open and self.rewards ~= nil and self.rewards:IsOpen()
end

function MapUI:PadContext()
	if self:RewardsOpen() then
		return "maprewards"
	end
	return self:SheetOpen() and "mapsheet" or "map"
end

function MapUI:PadTarget()
	if self:RewardsOpen() then
		return self.rewards:PadTarget()
	end
	if self:SheetOpen() then
		return self.playButton or self.sheetClose
	end
	return self.buttons[self.activeIndex or 1]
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
	local rows = MapModel.islandRows(progress, {
		order = Islands.Order,
		names = Islands.Names,
		bosses = BOSS_NAMES,
		levels = 5,
	})
	self.islands = MapAtlas.islands(rows, progress, { bosses = BOSS_NAMES })
	self.goalData = MapAtlas.goal(self.islands, map, { format = self.deps.formatObjective })
	local L = self:Layout()
	self.rewards:Update(progress)
	self:_rewardsBadge(progress, L)
	self:_counters(progress, L)
	self:_drawGoal(L)
	self:_drawMap(L, not wasOpen)
	if self.sheetId then
		self:_drawSheet(L)
		for _, b in ipairs(self.buttons) do
			b.Selectable = false
		end
	end
	stack(self.screen, Z)
	if not wasOpen then
		UiKit.popIn(self.screen)
	end
	return true
end

return MapUI
