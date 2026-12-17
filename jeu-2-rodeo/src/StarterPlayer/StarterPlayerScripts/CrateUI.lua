-- CrateUI : ecran « Recompenses » de la carte (lot 6) : caisses de niveau a ouvrir (bouton OUVRIR + animation) et liste
-- PERSISTANTE des niveaux valides avec leur recompense. N'est jamais ecrase par un message : tout vient de l'etat du
-- serveur (Progress.view.Crates / LevelHistory) et du dernier resultat d'ouverture, qui reste affiche jusqu'a la fermeture.
-- Le client ne decide de rien : il envoie la cle de la caisse (remote OpenCrate) et anime la reponse (CrateResult).
-- Contenu fixe (pieces) : aucune probabilite, rien n'est vendu.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local Theme = require(WildRush:WaitForChild("Theme"))
local LevelCrates = require(WildRush:WaitForChild("LevelCrates"))
local UIImageKit = require(WildRush:WaitForChild("UIImageKit"))
local ZStack = require(WildRush:WaitForChild("ZStack"))
local MapModel = require(script.Parent:WaitForChild("MapModel"))
local MenuKit = require(WildRush:WaitForChild("MenuKit")) -- interieur des panneaux (cartes, icones, etats vides)
local MenuSkin = require(WildRush:WaitForChild("MenuSkin")) -- identite des menus (planches, billets, ruban, tampons)

local CrateUI = {}
CrateUI.__index = CrateUI

local FONT = (function()
	local ok, font = pcall(function()
		return Enum.Font[Theme.fontName("Body")]
	end)
	return ok and font or Enum.Font.GothamBold
end)()
local function rgb(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end
local WHITE = rgb(Theme.Palette.White)
local DARK = rgb(Theme.Palette.Outline)
local YELLOW = rgb(Theme.Palette.GuideYellow)
local BRICK = rgb(Theme.Palette.Brick)
local GREEN = rgb(Theme.Buttons.Play.Face)
local OCHRE = rgb(Theme.Palette.Ochre)
local PANEL = rgb(Theme.UI.Panel) -- style unique des menus (refonte C2)

local function styleText(obj)
	obj.Font = FONT
	obj.TextStrokeColor3 = DARK
	obj.TextStrokeTransparency = Theme.TextStrokeTransparency
end
local function round(instance, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end
local function text(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.TextColor3 = props.color or WHITE
	l.TextScaled = true
	l.TextWrapped = true
	l.TextXAlignment = props.align or Enum.TextXAlignment.Left
	l.Text = props.text or ""
	l.Position = props.position
	l.Size = props.size
	l.ZIndex = props.z or 21
	styleText(l)
	local c = Instance.new("UITextSizeConstraint")
	c.MinTextSize = math.max(Theme.MinText, MenuKit.minText()) -- 16 px, 18 px sur console
	c.MaxTextSize = math.max(props.max or 22, c.MinTextSize)
	c.Parent = l
	l.Parent = parent
	return l
end
local function button(parent, label, color, position, size)
	local b = Instance.new("TextButton")
	b.Text = label
	b.Position = position
	b.Size = size
	b.BackgroundColor3 = color
	b.TextColor3 = WHITE
	b.TextScaled = true
	b.ZIndex = 22
	styleText(b)
	local c = Instance.new("UITextSizeConstraint")
	c.MinTextSize = math.max(Theme.MinText, MenuKit.minText())
	c.MaxTextSize = 24
	c.Parent = b
	b.Parent = parent
	round(b, Theme.Radius.Button)
	local edge = Instance.new("UIStroke")
	edge.Color = rgb(Theme.UI.PanelEdge)
	edge.Thickness = 2
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Parent = b
	return b
end
local function scroller(parent, name, position, size)
	local f = Instance.new("ScrollingFrame")
	f.Name = name
	f.Position = position
	f.Size = size
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.ScrollBarThickness = 6
	f.CanvasSize = UDim2.new(0, 0, 0, 0)
	f.AutomaticCanvasSize = Enum.AutomaticSize.Y
	f.ZIndex = 21
	f.Parent = parent
	local rows = Instance.new("UIListLayout")
	rows.Padding = UDim.new(0, 8)
	rows.SortOrder = Enum.SortOrder.LayoutOrder
	rows.Parent = f
	return f
end
local function clear(frame)
	for _, child in ipairs(frame:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

-- parent : l'ecran de la carte (Frame). deps = { open = fn(key)? } ; par defaut le remote OpenCrate est utilise.
function CrateUI.new(parent, deps)
	local self = setmetatable({ deps = deps or {}, crates = {}, history = {}, pending = false, token = 0 }, CrateUI)

	-- bouton d'acces, pose sur la mer de la carte (en haut a droite)
	local open = button(
		parent,
		MapModel.rewardsButtonText({}),
		rgb(Theme.Button.Purple),
		UDim2.new(0.62, 0, 0.03, 0),
		UDim2.new(0.35, 0, 0.09, 0)
	)
	open.Name = "RewardsButton"
	open.ZIndex = 12
	open.Activated:Connect(function()
		self:Show()
	end)
	self.openButton = open

	-- Ecran (menus interieur) : en-tete (coffre + « Récompenses » + croix), ligne de resultat, scene d'ouverture, cartes
	-- des caisses a ouvrir (icone, texte, OUVRIR), cartes des niveaux valides, FERMER. Mise en page en pixels
	-- (CrateUI:Layout, a l'ouverture et a chaque mise a jour) : deux colonnes sur grand ecran, une colonne sur telephone.
	local panel = Instance.new("Frame")
	panel.Name = "RewardsPanel"
	panel.Size = UDim2.new(1, 0, 1, 0)
	panel.BackgroundColor3 = PANEL
	panel.ZIndex = 20
	panel.Visible = false
	panel.Active = true -- rien ne traverse vers la carte dessous
	panel.Parent = parent
	round(panel, 16)
	local edge = Instance.new("UIStroke")
	edge.Color = rgb(Theme.UI.PanelEdge)
	edge.Thickness = Theme.Stroke.Panel
	edge.Parent = panel
	MenuSkin.panel(panel) -- identite : planches, cadre a equerres de laiton
	self.panel = panel

	self.headerIcon = MenuKit.icon(panel, "HeaderIcon", "coffre_ferme", Theme.Buttons.Gold.Face, nil, "$")
	self.titleLabel = text(panel, {
		text = "RÉCOMPENSES",
		position = UDim2.new(),
		size = UDim2.new(),
		max = 30,
		color = YELLOW,
	})
	self.titleLabel.Name = "Title"
	self.result = text(panel, {
		text = "",
		position = UDim2.new(),
		size = UDim2.new(),
		max = 22,
		color = YELLOW,
	})
	self.result.Name = "ResultLine"

	-- scene d'ouverture : la caisse dessinee (corps, couvercle, lueur) et le gain
	local stage = Instance.new("Frame")
	stage.Name = "Stage"
	stage.BackgroundColor3 = rgb(Theme.UI.PanelDeep)
	stage.BackgroundTransparency = 0
	stage.ZIndex = 21
	stage.Parent = panel
	round(stage, 14)
	local stageEdge = Instance.new("UIStroke")
	stageEdge.Color = rgb(Theme.UI.PanelEdge)
	stageEdge.Thickness = 2
	stageEdge.Parent = stage
	local glow = Instance.new("Frame")
	glow.Name = "Glow"
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.new(0.5, 0, 0.58, 0)
	glow.Size = UDim2.new(0.7, 0, 0.7, 0)
	glow.SizeConstraint = Enum.SizeConstraint.RelativeYY
	glow.BackgroundColor3 = YELLOW
	glow.BackgroundTransparency = 1
	glow.ZIndex = 21
	glow.Parent = stage
	round(glow, 999)
	local box = Instance.new("Frame")
	box.Name = "Crate"
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.new(0.5, 0, 0.66, 0)
	box.Size = UDim2.new(0.5, 0, 0.32, 0)
	box.BackgroundColor3 = OCHRE
	box.ZIndex = 22
	box.Parent = stage
	round(box, 6)
	local lid = Instance.new("Frame")
	lid.Name = "Lid"
	lid.AnchorPoint = Vector2.new(0.5, 1)
	lid.Position = UDim2.new(0.5, 0, 0, 0)
	lid.Size = UDim2.new(1.08, 0, 0.3, 0)
	lid.BackgroundColor3 = BRICK
	lid.ZIndex = 23
	lid.Parent = box
	round(lid, 6)
	self.gain = text(stage, {
		text = "",
		position = UDim2.new(0.05, 0, 0.04, 0),
		size = UDim2.new(0.9, 0, 0.26, 0),
		max = 30,
		color = YELLOW,
		align = Enum.TextXAlignment.Center,
		z = 24,
	})
	self.gain.Name = "Gain"
	self.stage, self.glow, self.box, self.lid = stage, glow, box, lid

	self.crateHead = MenuKit.section(panel, "CrateSection", "Caisses à ouvrir", nil, 18)
	self.crateList = scroller(panel, "CrateList", UDim2.new(), UDim2.new())
	self.historyHead = MenuKit.section(panel, "HistorySection", "Niveaux validés", nil, 18)
	self.historyList = scroller(panel, "HistoryList", UDim2.new(), UDim2.new())
	local close = button(panel, "FERMER", rgb(Theme.Buttons.Back.Face), UDim2.new(), UDim2.new())
	close.Name = "RewardsClose"
	close.Activated:Connect(function()
		self:Close()
	end)
	self.closeBottom = close
	-- croix de fermeture en haut a droite (retour v95 R11 : meme geste sur tous les panneaux), 52 px
	local cross = button(panel, "X", rgb(Theme.Buttons.Red.Face), UDim2.new(1, -60, 0, 6), UDim2.fromOffset(52, 52))
	cross.Name = "Close"
	UIImageKit.closeImage(cross)
	cross.Activated:Connect(function()
		self:Close()
	end)
	self.cross = cross
	ZStack.watch(panel)

	-- reponse du serveur : le resultat est affiche et conserve (aucun autre message ne l'efface)
	task.spawn(function()
		local remotes = WildRush:WaitForChild("Remotes", 10)
		local result = remotes and remotes:WaitForChild("CrateResult", 10)
		if result then
			result.OnClientEvent:Connect(function(payload)
				self:OnResult(payload)
			end)
		end
	end)
	return self
end

-- Mise en page en pixels dans le panneau (taille reelle du panneau). Grand ecran (>= 640 px) : caisses a gauche, scene
-- a droite, niveaux valides dessous ; telephone : scene, caisses, niveaux, en une colonne. FERMER en bas.
function CrateUI:Layout()
	local size = self.panel.AbsoluteSize
	local W, H = math.max(size.X, 260), math.max(size.Y, 260)
	local m = 12
	local minT = math.max(Theme.MinText, MenuKit.minText())
	local function put(obj, x, y, w, h)
		obj.Position = UDim2.fromOffset(x, y)
		obj.Size = UDim2.fromOffset(math.max(0, w), math.max(0, h))
	end
	put(self.headerIcon, m, 10, 44, 44)
	put(self.titleLabel, m + 52, 10, W - 2 * m - 52 - 60, 44)
	put(self.cross, W - 60, 6, 52, 52)
	put(self.result, m, 62, W - 2 * m, minT + 10)
	local top = 62 + minT + 16
	local bottomH = 52
	put(self.closeBottom, m, H - bottomH - m, W - 2 * m, bottomH)
	local avail = H - top - bottomH - 2 * m
	local wide = W >= 640
	local secH = 28
	if wide then
		local leftW = math.floor((W - 3 * m) * 0.6)
		local rightW = W - 3 * m - leftW
		local upper = math.floor(avail * 0.55)
		put(self.crateHead, m, top, leftW, secH)
		put(self.crateList, m, top + secH + 4, leftW, upper - secH - 4)
		put(self.stage, 2 * m + leftW, top, rightW, upper)
		local hy = top + upper + m
		put(self.historyHead, m, hy, W - 2 * m, secH)
		put(self.historyList, m, hy + secH + 4, W - 2 * m, top + avail - (hy + secH + 4))
	else
		local stageH = math.clamp(math.floor(avail * 0.26), 90, 160)
		put(self.stage, m, top, W - 2 * m, stageH)
		local rest = avail - stageH - m
		local crateH = math.floor(rest * 0.55)
		local y = top + stageH + m
		put(self.crateHead, m, y, W - 2 * m, secH)
		put(self.crateList, m, y + secH + 4, W - 2 * m, crateH - secH - 4)
		y += crateH + 4
		put(self.historyHead, m, y, W - 2 * m, secH)
		put(self.historyList, m, y + secH + 4, W - 2 * m, top + avail - (y + secH + 4))
	end
	self.listW = (wide and math.floor((W - 3 * m) * 0.6) or (W - 2 * m)) - 10
	self.historyW = W - 2 * m - 10
end

function CrateUI:Show()
	self.panel.Visible = true
	self:Layout()
	self:Update({ Crates = self.crates, LevelHistory = self.history })
	MenuKit.popIn(self.panel)
end

function CrateUI:Close()
	self.token += 1 -- annule une animation en cours
	self.panel.Visible = false
end

function CrateUI:IsOpen()
	return self.panel.Visible
end

-- Manette (audit v106) : premier OUVRIR visible de la liste des caisses, sinon FERMER.
function CrateUI:PadTarget()
	local best
	for _, b in ipairs(self.crateList:GetChildren()) do
		local open = b:FindFirstChildWhichIsA("GuiButton")
		if open and open.Visible ~= false and (best == nil or (b.LayoutOrder or 0) < (best.order or 0)) then
			best = { button = open, order = b.LayoutOrder or 0 }
		end
	end
	return best and best.button or self.closeBottom
end

-- Demande d'ouverture : une seule a la fois (le serveur reste l'autorite, il refuse de toute facon une caisse absente).
function CrateUI:Request(key)
	if self.pending then
		return false
	end
	self.pending = true
	task.delay(3, function()
		self.pending = false -- pas de reponse : on rend la main
	end)
	if self.deps.open then
		self.deps.open(key)
	else
		local remotes = WildRush:FindFirstChild("Remotes")
		local remote = remotes and remotes:FindFirstChild("OpenCrate")
		if remote then
			remote:FireServer(key)
		end
	end
	return true
end

local function applyFrame(self, f)
	self.box.Rotation = f.angle
	self.box.Size = UDim2.new(0.5 * f.scale, 0, 0.32 * f.scale, 0)
	self.lid.Rotation = -55 * f.lid
	self.lid.Position = UDim2.new(0.5 - 0.35 * f.lid, 0, 0, 0)
	self.glow.BackgroundTransparency = 1 - 0.7 * f.glow
end

-- Reponse du serveur : texte persistant + animation d'ouverture (palier connu), puis gain affiche.
function CrateUI:OnResult(payload)
	self.pending = false
	local line = MapModel.openResultText(payload, LevelCrates.Names)
	if line == nil then
		return
	end
	self.result.Text = line
	if type(payload) ~= "table" or not payload.Ok then
		return
	end
	self.token += 1
	local token = self.token
	self.gain.Text = ""
	task.spawn(function()
		local last = 0
		for _, f in ipairs(MapModel.openingFrames(payload.Tier)) do
			if f.t > last then
				task.wait(f.t - last)
				last = f.t
			end
			if self.token ~= token then
				return
			end
			applyFrame(self, f)
		end
		if self.token == token then
			self.gain.Text = string.format("+%d pièces", payload.Coins or 0)
		end
	end)
end

-- Etat du serveur (Progress.view) : listes redessinees ; le dernier resultat d'ouverture n'est pas touche.
function CrateUI:Update(progress)
	self.crates = progress and progress.Crates or {}
	self.history = progress and progress.LevelHistory or {}
	self.openButton.Text = MapModel.rewardsButtonText(self.crates)
	if self.panel.Visible then
		self:Layout()
	end
	local minT = math.max(Theme.MinText, MenuKit.minText())
	local listW = math.max(220, self.listW or 300)
	clear(self.crateList)
	-- caisses : carte (icone de coffre, texte de la caisse, OUVRIR) ; le texte complet vient de MapModel.crateRow
	for i, crate in ipairs(self.crates) do
		local bw = math.clamp(math.floor(listW * 0.3), 96, 150)
		local rowH = math.max(64, 2 * minT + 24)
		local row = MenuKit.card(self.crateList, "Crate_" .. tostring(crate.Key), nil, rgb(Theme.UI.Card))
		row.LayoutOrder = i
		row.Size = UDim2.fromOffset(listW, rowH)
		MenuKit.picto( -- carte de caisse : picto « caisse » (lot pictos)
			row,
			"CrateIcon",
			"caisse",
			Theme.Buttons.Gold.Face,
			{ x = 8, y = math.floor((rowH - 44) / 2), w = 44, h = 44 },
			"$"
		)
		local t = text(row, {
			text = MapModel.crateRow(crate),
			position = UDim2.fromOffset(60, 6),
			size = UDim2.fromOffset(listW - 60 - bw - 18, rowH - 12),
			max = 20,
			color = rgb(Theme.UI.CardText),
		})
		t.TextStrokeTransparency = 1
		local b = button(
			row,
			"OUVRIR",
			GREEN,
			UDim2.fromOffset(listW - bw - 10, math.floor((rowH - 46) / 2)),
			UDim2.fromOffset(bw, 46)
		)
		b.Name = "Open_" .. tostring(crate.Key)
		b.Activated:Connect(function()
			self:Request(crate.Key)
		end)
	end
	if #self.crates == 0 then
		local none = MenuKit.card(self.crateList, "NoCrate", nil, rgb(Theme.UI.PanelDeep), { lip = 0 })
		none.LayoutOrder = 1
		none.Size = UDim2.fromOffset(listW, 2 * minT + 28)
		none:SetAttribute("Empty", "crates")
		MenuKit.icon(
			none,
			"EmptyIcon",
			"coffre_ouvert",
			Theme.UI.CardDull,
			{ x = 10, y = math.floor((2 * minT + 28 - 40) / 2), w = 40, h = 40 },
			"0"
		)
		local et = MenuKit.line(none, "EmptyTitle", MenuKit.Style.EMPTY_TITLE, minT + 2, rgb(Theme.UI.TitleText))
		et.Position = UDim2.fromOffset(58, 4)
		et.Size = UDim2.fromOffset(listW - 66, minT + 8)
		local el = text(none, {
			text = "Aucune caisse en attente.",
			position = UDim2.fromOffset(58, minT + 12),
			size = UDim2.fromOffset(listW - 66, minT + 10),
			max = 18,
			color = rgb(Theme.UI.TextMuted),
		})
		el.Name = "EmptyLine"
	end
	clear(self.historyList)
	-- niveaux valides : carte (trophee, texte « Île · Niveau n : +x pièces + caisse »)
	local hw = math.max(220, self.historyW or 300)
	for i, entry in ipairs(self.history) do
		local rowH = 2 * minT + 16
		local row = MenuKit.card(self.historyList, "Level_" .. i, nil, rgb(Theme.UI.PanelDeep), { lip = 3 })
		row.LayoutOrder = i
		row.Size = UDim2.fromOffset(hw, rowH)
		MenuKit.picto(
			row,
			"LevelIcon",
			"trophee",
			Theme.UI.Coin,
			{ x = 8, y = math.floor((rowH - 30) / 2), w = 30, h = 30 },
			"v"
		)
		text(row, {
			text = MapModel.historyLine(entry, LevelCrates.Names),
			position = UDim2.fromOffset(46, 4),
			size = UDim2.fromOffset(hw - 56, rowH - 8),
			max = 18,
		})
	end
	if #self.history == 0 then
		local none = MenuKit.card(self.historyList, "NoHistory", nil, rgb(Theme.UI.PanelDeep), { lip = 0 })
		none.LayoutOrder = 1
		none.Size = UDim2.fromOffset(hw, minT + 20)
		local l = MenuKit.line(
			none,
			"EmptyHistory",
			MenuKit.Style.empty("history").Line,
			minT,
			rgb(Theme.UI.TextMuted),
			Enum.TextXAlignment.Center
		)
		l.Position = UDim2.fromOffset(8, 0)
		l.Size = UDim2.fromOffset(hw - 16, minT + 20)
	end
end

return CrateUI
