-- EndScreenUI : ecran de fin de course (client). Titre, distance / record, pieces, quelques lignes qui comptent jusqu'a leur
-- valeur (RunSummary), tableau des objectifs SEULEMENT s'ils ont avance, et deux gros boutons : REJOUER et HUB.
-- MONTURE et MON ZOO n'apparaissent qu'avec le drapeau Launch END_BUTTONS_EXTRA. Tout vient du message serveur
-- « RunEnded » (Breakdown reel) et de la vue « Progress ». Portrait : presque plein ecran, boutons >= 48 px.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local Theme = require(WildRush:WaitForChild("Theme"))
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local RunSummary = require(WildRush:WaitForChild("RunSummary"))
local HudText = require(WildRush:WaitForChild("HudText"))
local Launch = require(WildRush:WaitForChild("Launch"))
local HudLayout = require(WildRush:WaitForChild("HudLayout"))
local ZStack = require(WildRush:WaitForChild("ZStack")) -- contenu au-dessus du panneau (ScreenGui en ZIndex Global)
local UiKit = require(script.Parent:WaitForChild("UiKit"))
local QuestModel = require(script.Parent:WaitForChild("QuestModel"))
local MenuKit = require(WildRush:WaitForChild("MenuKit")) -- interieur des panneaux (carte vedette, icones des lignes)
local MenuSkin = require(WildRush:WaitForChild("MenuSkin")) -- identite des menus (planches, billets, ruban, tampons)

local EndScreenUI = {}
EndScreenUI.__index = EndScreenUI

local COLORS = {
	White = Color3.fromRGB(255, 255, 255),
	Gold = Color3.fromRGB(255, 215, 90),
	Green = Color3.fromRGB(120, 220, 130),
}

local function textLabel(parent, name, position, size, color)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Position = position
	label.Size = size
	label.BackgroundTransparency = 1
	label.TextColor3 = color or COLORS.White
	label.TextScaled = true
	UiKit.styleText(label)
	UiKit.limitText(label, UiKit.MIN_TEXT, 34)
	label.Parent = parent
	return label
end

-- deps = { getProgress(), onRetry(), onHub(), onMount(), onZoo(), zooEnabled() }
function EndScreenUI.new(gui, deps)
	local self = setmetatable({ deps = deps, gui = gui, rows = {}, state = {} }, EndScreenUI)
	local frame = Instance.new("Frame")
	frame.Name = "EndScreen"
	frame.BackgroundColor3 = UiKit.UI.PanelDeep -- style unique des menus (refonte C2), fond plus sombre : texte contraste
	-- retour v98 S3 (« panneau bleu-gris fantomatique, texte presque illisible ») : fond PLEIN (0, etait 0.04) et
	-- contenu empile au-dessus (ZStack plus bas). Cause : sous le ScreenGui en ZIndex Global, le panneau etait a ZIndex 5
	-- et ses textes / boutons a ZIndex 1, donc dessines DERRIERE lui et vus a travers ses 4 % de transparence.
	frame.BackgroundTransparency = 0
	frame:SetAttribute("OpaqueBg", 0)
	frame.Visible = false
	frame.ZIndex = 5
	frame.Active = true -- les touches sur l'ecran de fin ne traversent pas vers le jeu
	frame.Parent = gui
	UiKit.round(frame, Theme.Radius.Panel)
	UiKit.stroke(frame, Theme.Stroke.Panel, UiKit.UI.PanelEdge)
	MenuSkin.panel(frame) -- identite : planches, cadre a equerres de laiton
	self.frame = frame
	self.title = textLabel(frame, "Title", UDim2.new(0.04, 0, 0.02, 0), UDim2.new(0.92, 0, 0.09, 0))
	-- carte vedette (menus interieur) : la distance en grand et le gain de pieces avec l'icone de piece ; trophee si record
	self.hero = MenuKit.card(frame, "HeroCard", nil, UiKit.UI.Panel)
	self.heroIcon = MenuKit.picto(frame, "HeroIcon", "distance", Theme.Buttons.Blue.Face, nil, "m")
	self.recordIcon = MenuKit.picto(frame, "RecordIcon", "trophee", Theme.UI.Coin, nil, "!")
	self.recordIcon.Visible = false
	self.distance = textLabel(frame, "Distance", UDim2.new(0.04, 0, 0.12, 0), UDim2.new(0.92, 0, 0.07, 0))
	self.coinIcon = MenuKit.icon(frame, "CoinIcon", "piece", Theme.UI.Coin, nil, "$")
	self.coins = textLabel(frame, "Coins", UDim2.new(0.04, 0, 0.19, 0), UDim2.new(0.92, 0, 0.065, 0), COLORS.Gold)
	local stats = Instance.new("ScrollingFrame") -- defile si l'ecran est petit : jamais de debordement
	stats.Name = "Stats"
	stats.Position = UDim2.new(0.05, 0, 0.27, 0)
	stats.Size = UDim2.new(0.9, 0, 0.3, 0)
	stats.BackgroundTransparency = 1
	stats.BorderSizePixel = 0
	stats.ScrollBarThickness = 6
	stats.CanvasSize = UDim2.new(0, 0, 0, 0)
	stats.AutomaticCanvasSize = Enum.AutomaticSize.Y
	stats.Parent = frame
	local rowsLayout = Instance.new("UIListLayout")
	rowsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowsLayout.Padding = UDim.new(0, 4)
	rowsLayout.Parent = stats
	self.stats = stats

	local board = Instance.new("Frame")
	board.Name = "QuestBoard"
	board.Position = UDim2.new(0.05, 0, 0.59, 0)
	board.Size = UDim2.new(0.9, 0, 0.24, 0)
	board.BackgroundColor3 = UiKit.UI.PanelDeep
	board.Visible = false
	board.Parent = frame
	UiKit.round(board, 14)
	MenuSkin.well(board) -- identite : creux de cuir cousu
	self.board = board

	local function endButton(name, label, color)
		local b = UiKit.button(frame, name, label, UDim2.new(0, 0, 0, 0), UDim2.new(0, 10, 0, 10), color)
		b.TextScaled = false
		UiKit.stroke(b, 2, UiKit.UI.PanelEdge)
		return b
	end
	self.retry = endButton("EndRetry", "REJOUER", UiKit.rgb(Theme.Buttons.Play.Face))
	self.hub = endButton("EndHub", "RETOUR AU ZOO", UiKit.rgb(Theme.Buttons.Back.Face)) -- meme mot que le voile d'attente
	self.extra = Launch.on("END_BUTTONS_EXTRA")
	self.mount = endButton("EndMount", "MONTURE", UiKit.rgb(Theme.Button.Blue))
	self.zoo = endButton("EndZoo", "MON ZOO", UiKit.rgb(Theme.Button.Green))
	self.mount.Visible, self.zoo.Visible = self.extra, self.extra
	ZStack.watch(frame) -- titres, lignes, objectifs et boutons toujours devant le fond (ZIndex >= panneau + 1)
	self.retry.Activated:Connect(deps.onRetry)
	self.hub.Activated:Connect(deps.onHub)
	self.mount.Activated:Connect(deps.onMount)
	self.zoo.Activated:Connect(deps.onZoo)

	RunService.Heartbeat:Connect(function()
		local st = self.state
		-- etat final force (retour v98 S3) : apres l'ouverture, fond plein et echelle 1 meme si le tween a ete annule
		if frame.Visible and st.ShownAt and os.clock() - st.ShownAt >= Theme.OpenTime + 0.05 then
			st.ShownAt = nil
			UiKit.settle(frame)
		end
		if st.Anim and st.Summary and frame.Visible then
			local t = (os.clock() - st.Anim) / RunSummary.COUNT_TIME
			self:RenderRows(math.clamp(t, 0, 1))
			if t >= 1 then
				st.Anim = nil
			end
		end
	end)
	self:Layout(nil)
	return self
end

function EndScreenUI:IsVisible()
	return self.frame.Visible
end

-- Mise en page : plein ecran en portrait (0.94), centree en paysage ; boutons en bas, >= 48 px de haut.
-- tutorialH : mise en page du bateau quand une etape du tutoriel attend un bouton du bateau (l'ecran se range AU-DESSUS).
function EndScreenUI:Layout()
	local size = self.gui.AbsoluteSize
	local frame = self.frame
	-- zone sure (retour v98 S2/S3) : jamais sous la barre Roblox ; portrait presque plein ecran, paysage centre
	local P = HudLayout.panel(size.X, size.Y, UiKit.insets(), { frac = 0.62, maxW = 760, maxH = 640 })
	frame.Position = UDim2.fromOffset(P.x, P.y)
	frame.Size = UDim2.fromOffset(P.w, P.h)
	local W, H = P.w, P.h
	local h = math.max(math.floor(H * 0.11), 48)
	-- menus interieur : titre, carte vedette (distance en grand, pieces), lignes du resume, objectifs, boutons (pixels)
	local m = 12
	local titleH = math.clamp(math.floor(H * 0.09), 30, 52)
	local heroY = 8 + titleH + 4
	local heroH = math.clamp(math.floor(H * 0.17), 60, 112)
	local function put(obj, x, y, w, hh)
		obj.Position = UDim2.fromOffset(x, y)
		obj.Size = UDim2.fromOffset(math.max(0, w), math.max(0, hh))
	end
	put(self.title, m, 8, W - 2 * m, titleH)
	put(self.hero, m, heroY, W - 2 * m, heroH)
	local is = math.min(heroH - 16, 64)
	put(self.heroIcon, m + 10, heroY + math.floor((heroH - is) / 2), is, is)
	put(self.recordIcon, m + 10, heroY + math.floor((heroH - is) / 2), is, is)
	local tx = m + 10 + is + 10
	local tw = W - tx - m - 10
	local distH = math.floor((heroH - 10) * 0.56)
	put(self.distance, tx, heroY + 4, tw, distH)
	local coinS = math.min(heroH - distH - 12, 28)
	put(self.coinIcon, tx, heroY + 6 + distH + math.floor((heroH - distH - 12 - coinS) / 2), coinS, coinS)
	put(self.coins, tx + coinS + 6, heroY + 6 + distH, tw - coinS - 6, heroH - distH - 12)
	local btnY = H - (h + 12)
	local statsY = heroY + heroH + 8
	local remaining = btnY - 8 - statsY
	local statsH = math.floor(remaining * 0.55)
	put(self.stats, m, statsY, W - 2 * m, statsH)
	put(self.board, m, statsY + statsH + 6, W - 2 * m, btnY - 8 - (statsY + statsH + 6))
	self.rowW = W - 2 * m - 10
	local buttons = { self.retry, self.hub }
	if self.extra then
		table.insert(buttons, self.mount)
		table.insert(buttons, self.zoo)
	end
	local n = #buttons
	local gap = 0.03
	local w = (0.92 - gap * (n - 1)) / n
	for i, b in ipairs(buttons) do
		b.Position = UDim2.new(0.04 + (i - 1) * (w + gap), 0, 1, -(h + 12))
		b.Size = UDim2.new(w, 0, 0, h)
		-- taille bornee aussi par la largeur : « RETOUR AU ZOO » tient sur un telephone en portrait
		local bw = w * P.w
		local len = math.max(utf8.len(b.Text) or #b.Text, 1)
		b.TextSize = math.clamp(math.min(math.floor(h * 0.42), math.floor(bw / (len * 0.62))), 16, 32)
		b.TextSize = math.max(b.TextSize, math.min(MenuKit.minText(), math.floor(bw / (len * 0.62))))
	end
end

function EndScreenUI:Hide()
	self.frame.Visible = false
end

function EndScreenUI:Reset(before, prevBest)
	self.state = { Before = before, PrevBest = prevBest }
	self.frame.Visible = false
	self.board.Visible = false
end

-- Lignes (RunSummary.rows) : etiquettes creees une fois, textes mis a jour pendant le compte.
function EndScreenUI:RenderRows(t)
	local summary = self.state.Summary
	if not summary then
		return
	end
	local rows = RunSummary.rows(summary, t, { Season = Launch.on("SEASON_COUNTER") })
	if #self.rows ~= #rows then
		for _, child in ipairs(self.stats:GetChildren()) do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		self.rows = {}
		local ROW_ICON = {
			-- pictos du lot pictos (menus pictos) : distance, missions du jour, captures
			["DISTANCE"] = "distance",
			["CAISSES DE PIÈCES"] = "caisse_argent",
			["MISSIONS"] = "mission_journaliere",
			["HABITATS"] = "zoo_maison",
			["TOTAL PIÈCES"] = "piece",
			["CAPTURES"] = "especes_capturees",
			["POINTS DE SAISON"] = "etoile",
		}
		for i = 1, #rows do
			-- ligne du resume : bande sombre arrondie, icone, libelle a gauche, valeur a droite
			local row = Instance.new("Frame")
			row.Name = "Row" .. i
			row.LayoutOrder = i
			row.Size = UDim2.new(0, self.rowW or 300, 0, 34)
			row.BackgroundColor3 = UiKit.UI.Panel
			row.BackgroundTransparency = 0.35
			row.BorderSizePixel = 0
			row.Parent = self.stats
			UiKit.round(row, 10)
			MenuKit.picto(
				row,
				"Icon",
				ROW_ICON[rows[i].Label] or "etoile",
				Theme.UI.CardDull,
				{ x = 5, y = 3, w = 28, h = 28 },
				"+"
			)
			local name = textLabel(row, "Label", UDim2.fromOffset(38, 2), UDim2.new(0.62, -38, 1, -4))
			name.TextXAlignment = Enum.TextXAlignment.Left
			local value = textLabel(row, "Value", UDim2.new(0.62, 0, 0, 2), UDim2.new(0.38, -8, 1, -4))
			value.TextXAlignment = Enum.TextXAlignment.Right
			self.rows[i] = { Label = name, Value = value }
		end
	end
	for i, row in ipairs(rows) do
		local color = COLORS[row.Color] or COLORS.White
		local labels = self.rows[i]
		labels.Label.Text, labels.Label.TextColor3 = row.Label, color
		labels.Value.Text, labels.Value.TextColor3 = row.Value, color
	end
end

-- Tableau des objectifs du niveau : visible seulement si un objectif a avance ou si le niveau est passe.
function EndScreenUI:RenderQuests()
	local board = self.board
	for _, child in ipairs(board:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local progress = self.deps.getProgress()
	local level = progress and progress.Level
	local summary = self.state.Summary
	local gains = {}
	local moved = summary ~= nil and summary.LevelUp == true
	for _, g in ipairs(summary and summary.Objectives or {}) do
		gains[g.Kind] = g.Gain
		moved = moved or (g.Gain or 0) > 0
	end
	board.Visible = self.state.Ended ~= nil and level ~= nil and moved
	if not board.Visible then
		return
	end
	local title = textLabel(board, "QuestTitle", UDim2.new(0.03, 0, 0.03, 0), UDim2.new(0.94, 0, 0.22, 0))
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = QuestModel.title(level, GameConfig.ZoneNames)
	if summary.LevelUp then
		title.Text = "NIVEAU SUIVANT DÉBLOQUÉ ! " .. title.Text
	end
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "QuestList"
	scroll.Position = UDim2.new(0.03, 0, 0.27, 0)
	scroll.Size = UDim2.new(0.94, 0, 0.7, 0)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = board
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll
	for i, o in ipairs(level.Objectives or {}) do
		local gain = gains[o.Kind] or 0
		local line = textLabel(scroll, "Quest" .. i, UDim2.new(0, 0, 0, 0), UDim2.new(1, -8, 0, 30))
		line.LayoutOrder = i
		line.TextXAlignment = Enum.TextXAlignment.Left
		line.TextColor3 = gain > 0 and COLORS.Gold or (o.Done and COLORS.Green or Color3.fromRGB(230, 230, 230))
		line.Text = QuestModel.formatObjective(o) .. (gain > 0 and string.format("  +%d", gain) or "")
	end
end

-- Construit le resume (RunEnded + vues Progress avant / apres) et l'affiche ; rappele quand « Progress » arrive.
function EndScreenUI:Refresh()
	local st = self.state
	if not st.Ended then
		return
	end
	st.Summary = RunSummary.build(st.Ended, st.Before, self.deps.getProgress(), st.PrevBest)
	local summary = st.Summary
	self.title.Text = summary.Title
	self.distance.Text = string.format(
		"%s · %s %s",
		RunSummary.meters(summary.Distance),
		summary.NewRecord and "NOUVEAU RECORD" or "RECORD",
		RunSummary.meters(summary.Best)
	)
	self.distance.TextColor3 = summary.NewRecord and COLORS.Gold or COLORS.White
	self.recordIcon.Visible = summary.NewRecord == true -- trophee a la place de la fleche quand le record tombe
	self.heroIcon.Visible = summary.NewRecord ~= true
	self.coins.Text =
		string.format("+%s PIÈCES (TOTAL %s)", HudText.coins(summary.Total), HudText.coins(summary.Wallet))
	local t = 1
	if st.Anim then
		t = math.clamp((os.clock() - st.Anim) / RunSummary.COUNT_TIME, 0, 1)
	end
	self:RenderRows(t)
	self:RenderQuests()
end

function EndScreenUI:Show(data)
	self.state.Ended = data
	self.state.Anim = os.clock()
	self.zoo.Text = self.deps.zooEnabled() and "MON ZOO" or "ZOO (FERMÉ)"
	self:Refresh()
	self:Open()
end

-- Ouverture : visible, opaque, cliquable tout de suite ; courte animation d'echelle dont l'etat final est force.
function EndScreenUI:Open()
	local frame = self.frame
	frame.BackgroundTransparency = 0
	frame.Visible = true
	ZStack.fix(frame)
	self.state.ShownAt = os.clock()
	UiKit.popIn(frame)
end

return EndScreenUI
