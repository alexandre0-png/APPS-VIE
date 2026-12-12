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
local UiKit = require(script.Parent:WaitForChild("UiKit"))
local QuestModel = require(script.Parent:WaitForChild("QuestModel"))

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
	frame.BackgroundColor3 = UiKit.DARK
	frame.BackgroundTransparency = 0.05
	frame.Visible = false
	frame.ZIndex = 5
	frame.Active = true -- les touches sur l'ecran de fin ne traversent pas vers le jeu
	frame.Parent = gui
	UiKit.round(frame, 16)
	self.frame = frame
	self.title = textLabel(frame, "Title", UDim2.new(0.04, 0, 0.02, 0), UDim2.new(0.92, 0, 0.09, 0))
	self.distance = textLabel(frame, "Distance", UDim2.new(0.04, 0, 0.12, 0), UDim2.new(0.92, 0, 0.07, 0))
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
	rowsLayout.Parent = stats
	self.stats = stats

	local board = Instance.new("Frame")
	board.Name = "QuestBoard"
	board.Position = UDim2.new(0.05, 0, 0.59, 0)
	board.Size = UDim2.new(0.9, 0, 0.24, 0)
	board.BackgroundColor3 = UiKit.DARK
	board.Visible = false
	board.Parent = frame
	UiKit.round(board, 14)
	self.board = board

	local function endButton(name, label, color)
		local b = UiKit.button(frame, name, label, UDim2.new(0, 0, 0, 0), UDim2.new(0, 10, 0, 10), color)
		b.TextScaled = false
		return b
	end
	self.retry = endButton("EndRetry", "REJOUER", UiKit.rgb(Theme.Button.Green))
	self.hub = endButton("EndHub", "RETOUR AU ZOO", UiKit.rgb(Theme.Button.Blue)) -- meme mot que le voile d'attente
	self.extra = Launch.on("END_BUTTONS_EXTRA")
	self.mount = endButton("EndMount", "MONTURE", UiKit.rgb(Theme.Button.Blue))
	self.zoo = endButton("EndZoo", "MON ZOO", UiKit.rgb(Theme.Button.Green))
	self.mount.Visible, self.zoo.Visible = self.extra, self.extra
	self.retry.Activated:Connect(deps.onRetry)
	self.hub.Activated:Connect(deps.onHub)
	self.mount.Activated:Connect(deps.onMount)
	self.zoo.Activated:Connect(deps.onZoo)

	RunService.Heartbeat:Connect(function()
		local st = self.state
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
function EndScreenUI:Layout(tutorialH)
	local size = self.gui.AbsoluteSize
	local portrait = size.X < size.Y
	local frame = self.frame
	if tutorialH then
		local top = tutorialH.Message.y
		frame.Position = UDim2.new(0.03, 0, 0, top)
		frame.Size = UDim2.new(0.94, 0, 0, math.max(tutorialH.ControlsTop - 8 - top, 120))
	elseif portrait then
		frame.Position = UDim2.new(0.03, 0, 0.06, 0)
		frame.Size = UDim2.new(0.94, 0, 0.88, 0)
	else
		frame.Position = UDim2.new(0.2, 0, 0.05, 0)
		frame.Size = UDim2.new(0.6, 0, 0.9, 0)
	end
	local h = math.max(math.floor((frame.Size.Y.Scale * size.Y + frame.Size.Y.Offset) * 0.11), 48)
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
		local bw = w * (frame.Size.X.Scale * size.X + frame.Size.X.Offset)
		local len = math.max(utf8.len(b.Text) or #b.Text, 1)
		b.TextSize = math.clamp(math.min(math.floor(h * 0.42), math.floor(bw / (len * 0.62))), 14, 32)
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
		for i = 1, #rows do
			local row = Instance.new("Frame")
			row.Name = "Row" .. i
			row.LayoutOrder = i
			row.Size = UDim2.new(1, -8, 0, 30)
			row.BackgroundTransparency = 1
			row.Parent = self.stats
			local name = textLabel(row, "Label", UDim2.new(0, 0, 0, 0), UDim2.new(0.6, 0, 1, 0))
			name.TextXAlignment = Enum.TextXAlignment.Left
			local value = textLabel(row, "Value", UDim2.new(0.6, 0, 0, 0), UDim2.new(0.4, 0, 1, 0))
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
		title.Text = "NIVEAU SUIVANT DÉBLOQUÉ ! " .. title.Text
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
	self.frame.Visible = true
end

return EndScreenUI
