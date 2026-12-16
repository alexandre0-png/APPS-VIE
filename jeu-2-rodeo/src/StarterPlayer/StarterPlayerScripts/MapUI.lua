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
		return Z + 8, 19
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
local function crown(parent, r, beaten)
	local holder = frame(parent, "Crown")
	place(holder, r)
	local img = UiKit.image(holder, "CrownImage", "couronne")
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
		if size >= 18 then
			local q = text(dot, { name = "Unknown", text = "?", size = 16, align = Enum.TextXAlignment.Center })
			q.Size = UDim2.fromScale(1, 1)
			q.TextColor3 = Color3.fromRGB(170, 180, 196)
		end
		return dot
	end
	if size >= 18 and sp.Image then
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

	-- bandeau fin : 3 compteurs avec icones
	self.counters = {}
	for _, key in ipairs({ "Explorations", "Seen", "Captured" }) do
		local chip = frame(screen, "Counter_" .. key)
		chip.BackgroundTransparency = 0
		chip.BackgroundColor3 = UI.PanelDeep
		UiKit.round(chip, 10)
		UiKit.stroke(chip, 2, UI.PanelEdge)
		local icon = frame(chip, "Icon", UDim2.new(0, 6, 0.5, 0), UDim2.fromOffset(22, 22))
		icon.AnchorPoint = Vector2.new(0, 0.5)
		local image = ({ Explorations = "carte", Seen = "patte", Captured = "coche" })[key]
		if not UiKit.image(icon, "Image", image) then
			local color = ({ Explorations = PATH, Seen = UI.Segment, Captured = GREEN })[key]
			UiKit.shape(icon, "Dot", color, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.8, 0.8), 0, 999)
		end
		local value = text(chip, { name = "Value", text = "", size = 16, align = Enum.TextXAlignment.Left })
		value.TextWrapped = false
		value.TextTruncate = Enum.TextTruncate.AtEnd
		self.counters[key] = { chip = chip, icon = icon, value = value }
	end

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
	self.sheetId = nil
	self.sheet.Visible = false
	self.rewards:Close()
	self.screen.Visible = false
end

-- Taille et position de l'ecran et de ses blocs (MapAtlas.layout, pur ; zone sure HudLayout.panel).
function MapUI:Layout()
	local size = self.gui.AbsoluteSize
	-- jamais sur la barre Roblox (v98 S2) : insets reels UiKit.insets() (barre, encoches, marge TV)
	local L = MapAtlas.layout(size.X, size.Y, UiKit.insets(), { minText = deviceMinText() })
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
	local wide = MapAtlas.countersWide(L.Counters[1].w, L.SmallSize)
	for i, c in ipairs(MapAtlas.counters(progress.IslandStats, wide)) do
		local slot = self.counters[c.Key]
		place(slot.chip, L.Counters[i])
		local icon = math.min(L.Counters[i].h - 8, 26)
		slot.icon.Size = UDim2.fromOffset(icon, icon)
		slot.value.Text = c.Text
		slot.value.TextSize = L.SmallSize
		slot.value.Position = UDim2.fromOffset(icon + 10, 0)
		slot.value.Size = UDim2.new(1, -(icon + 14), 1, 0)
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
	if biome then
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
		-- anneau « n/5 » : medaillon + 5 segments autour
		local ring = frame(btn, "Ring")
		place(ring, parts.Ring)
		ring:SetAttribute("ZLift", 3)
		ring.BackgroundTransparency = 0
		ring.BackgroundColor3 = UI.PanelDeep
		UiKit.round(ring, 999)
		UiKit.stroke(ring, 2, isl.State == "done" and GREEN or UI.PanelEdge)
		local dot = math.max(6, math.floor(parts.Ring.w * 0.2))
		for _, d in ipairs(MapAtlas.ringDots(isl.Done, MapAtlas.LEVELS)) do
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
		local rt = text(ring, { name = "RingText", text = isl.RingText, size = 16, align = Enum.TextXAlignment.Center })
		rt.Size = UDim2.fromScale(1, 1)
		rt.TextWrapped = false
		-- especes de l'ile
		local area = frame(btn, "Species")
		place(area, parts.Species)
		area:SetAttribute("ZLift", 3)
		area.BackgroundTransparency = 0.35 -- fond sombre leger : pastilles lisibles sur toutes les terres
		area.BackgroundColor3 = UI.PanelEdge
		UiKit.round(area, 8)
		local grid = MapAtlas.speciesGrid(#isl.Species, parts.Species.w - 4, parts.Species.h - 4)
		for j, sp in ipairs(isl.Species) do
			local c = grid.Cells[j]
			speciesDot(area, "Sp" .. j, sp, MapAtlas.rect(c.x + 2, c.y + 2, c.w, c.h), true)
		end
		if isl.Crates > 0 then
			countBadge(btn, "CrateBadge", parts.Crate, isl.Crates, 16):SetAttribute("ZLift", 4)
		end
	end
	if isl.Active then
		-- drapeau planté sur l'ile actuelle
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
		local scale = Instance.new("UIScale")
		scale.Name = "PulseScale"
		scale.Parent = btn
	end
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
	self.buttons = {}
	local active = 1
	for i, row in ipairs(isl) do
		self.buttons[i] = self:_island(row, A.Islands[i], L)
		if row.Active then
			active = i
		end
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
	local ar = A.Islands[active]
	if ar then
		boat(scroll, MapAtlas.boat(A, active))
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
	-- 2. niveaux
	text(body, { name = "LevelText", text = S.LevelText, size = size, order = nextOrder() })
	levelStrip(body, S.Nodes, size, nextOrder())
	-- 3. boss
	local bossRow = frame(body, "BossRow", nil, UDim2.new(1, -8, 0, size + 14))
	bossRow.LayoutOrder = nextOrder()
	crown(bossRow, MapAtlas.rect(0, 2, size + 8, size + 8), S.BossBeaten)
	local boss = text(bossRow, { name = "LevelBoss", text = S.BossText, size = size })
	boss.Position = UDim2.fromOffset(size + 16, 0)
	boss.Size = UDim2.new(1, -(size + 16), 1, 0)
	-- 4. objectifs du niveau en cours
	if S.NextStop then
		text(body, { name = "NextStop", text = S.NextStop, size = size + 2, color = UI.Coin, order = nextOrder() })
	end
	if #S.Objectives > 0 then
		section(body, "ObjectivesTitle", "Objectifs du niveau", size, nextOrder())
		for i, o in ipairs(S.Objectives) do
			local row = frame(body, "Objective" .. i, nil, UDim2.new(1, -8, 0, small * 2 + 22))
			row.LayoutOrder = nextOrder()
			local label =
				text(row, { name = "Check" .. i, text = o.Text, size = small, color = o.Done and GREEN or WHITE })
			label.Size = UDim2.new(1, -36, 0, small * 2 + 4)
			label.TextYAlignment = Enum.TextYAlignment.Top
			local barBg = frame(row, "Bar", UDim2.new(0, 0, 1, -12), UDim2.new(1, -36, 0, 10))
			barBg.BackgroundTransparency = 0
			barBg.BackgroundColor3 = UI.SegmentOff
			UiKit.round(barBg, 5)
			local fill = frame(barBg, "Fill", nil, UDim2.fromScale(o.Frac, 1))
			fill.BackgroundTransparency = 0
			fill.BackgroundColor3 = o.Done and GREEN or PATH
			UiKit.round(fill, 5)
			local mark = frame(row, "Mark", UDim2.new(1, -28, 0, 2), UDim2.fromOffset(26, 26))
			mark.BackgroundTransparency = 0
			mark.BackgroundColor3 = o.Done and GREEN or UI.SegmentOff
			UiKit.round(mark, 999)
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
		name.Position = UDim2.fromOffset(-4, cell - 10)
		name.Size = UDim2.fromOffset(cell + 8, small + 6)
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
	local L = self:Layout()
	self.rewards:Update(progress)
	self:_rewardsBadge(progress, L)
	self:_counters(progress, L)
	local rows = MapModel.islandRows(progress, {
		order = Islands.Order,
		names = Islands.Names,
		bosses = BOSS_NAMES,
		levels = 5,
	})
	self.islands = MapAtlas.islands(rows, progress, { bosses = BOSS_NAMES })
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
