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

local CrateUI = {}
CrateUI.__index = CrateUI

local FONT = (function()
	local ok, font = pcall(function()
		return Enum.Font[Theme.Font]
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
	c.MinTextSize = Theme.MinText
	c.MaxTextSize = math.max(props.max or 22, Theme.MinText)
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
	c.MinTextSize = Theme.MinText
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
	rows.Padding = UDim.new(0, 4)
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

	local panel = Instance.new("Frame")
	panel.Name = "RewardsPanel"
	panel.Size = UDim2.new(1, 0, 1, 0)
	panel.BackgroundColor3 = PANEL
	panel.ZIndex = 20
	panel.Visible = false
	panel.Parent = parent
	round(panel, 16)
	self.panel = panel

	text(panel, {
		text = "RÉCOMPENSES",
		position = UDim2.new(0.03, 0, 0.02, 0),
		size = UDim2.new(0.6, 0, 0.09, 0),
		max = 30,
		color = YELLOW,
	})
	self.result = text(panel, {
		text = "",
		position = UDim2.new(0.03, 0, 0.11, 0),
		size = UDim2.new(0.94, 0, 0.07, 0),
		max = 22,
		color = YELLOW,
	})
	self.result.Name = "ResultLine"

	-- scene d'ouverture : la caisse dessinee (corps, couvercle, lueur) et le gain
	local stage = Instance.new("Frame")
	stage.Name = "Stage"
	stage.Position = UDim2.new(0.62, 0, 0.2, 0)
	stage.Size = UDim2.new(0.35, 0, 0.5, 0)
	stage.BackgroundColor3 = DARK
	stage.BackgroundTransparency = 0.4
	stage.ZIndex = 21
	stage.Parent = panel
	round(stage, 12)
	local glow = Instance.new("Frame")
	glow.Name = "Glow"
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.new(0.5, 0, 0.5, 0)
	glow.Size = UDim2.new(0.9, 0, 0.9, 0)
	glow.BackgroundColor3 = YELLOW
	glow.BackgroundTransparency = 1
	glow.ZIndex = 21
	glow.Parent = stage
	round(glow, 80)
	local box = Instance.new("Frame")
	box.Name = "Crate"
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.new(0.5, 0, 0.6, 0)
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
		position = UDim2.new(0.05, 0, 0.05, 0),
		size = UDim2.new(0.9, 0, 0.2, 0),
		max = 26,
		color = YELLOW,
		align = Enum.TextXAlignment.Center,
		z = 24,
	})
	self.gain.Name = "Gain"
	self.stage, self.glow, self.box, self.lid = stage, glow, box, lid

	text(panel, {
		text = "Caisses à ouvrir (contenu fixe)",
		position = UDim2.new(0.03, 0, 0.19, 0),
		size = UDim2.new(0.56, 0, 0.06, 0),
		max = 20,
	})
	self.crateList = scroller(panel, "CrateList", UDim2.new(0.03, 0, 0.26, 0), UDim2.new(0.56, 0, 0.26, 0))
	text(panel, {
		text = "Niveaux validés",
		position = UDim2.new(0.03, 0, 0.54, 0),
		size = UDim2.new(0.56, 0, 0.06, 0),
		max = 20,
	})
	self.historyList = scroller(panel, "HistoryList", UDim2.new(0.03, 0, 0.61, 0), UDim2.new(0.94, 0, 0.27, 0))
	local close = button(panel, "FERMER", BRICK, UDim2.new(0.62, 0, 0.9, 0), UDim2.new(0.35, 0, 0.08, 0))
	close.Name = "RewardsClose"
	close.Activated:Connect(function()
		self:Close()
	end)
	-- croix de fermeture en haut a droite (retour v95 R11 : meme geste sur tous les panneaux), 52 px
	local cross = button(panel, "X", BRICK, UDim2.new(1, -60, 0, 6), UDim2.fromOffset(52, 52))
	cross.Name = "Close"
	UIImageKit.closeImage(cross)
	cross.Activated:Connect(function()
		self:Close()
	end)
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

function CrateUI:Show()
	self.panel.Visible = true
end

function CrateUI:Close()
	self.token += 1 -- annule une animation en cours
	self.panel.Visible = false
end

function CrateUI:IsOpen()
	return self.panel.Visible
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
	clear(self.crateList)
	for i, crate in ipairs(self.crates) do
		local row = Instance.new("Frame")
		row.LayoutOrder = i
		row.Size = UDim2.new(1, -10, 0, 52) -- bouton OUVRIR >= 44 px
		row.BackgroundTransparency = 1
		row.ZIndex = 21
		row.Parent = self.crateList
		text(row, {
			text = MapModel.crateRow(crate),
			position = UDim2.new(0, 0, 0, 0),
			size = UDim2.new(0.68, 0, 1, 0),
			max = 18,
		})
		local b = button(row, "OUVRIR", GREEN, UDim2.new(0.7, 0, 0.05, 0), UDim2.new(0.29, 0, 0.9, 0))
		b.Name = "Open_" .. tostring(crate.Key)
		b.Activated:Connect(function()
			self:Request(crate.Key)
		end)
	end
	if #self.crates == 0 then
		local none = text(self.crateList, {
			text = "Aucune caisse en attente.",
			position = UDim2.new(0, 0, 0, 0),
			size = UDim2.new(1, -10, 0, 30),
			max = 18,
		})
		none.LayoutOrder = 1
	end
	clear(self.historyList)
	for i, entry in ipairs(self.history) do
		local line = text(self.historyList, {
			text = MapModel.historyLine(entry, LevelCrates.Names),
			position = UDim2.new(0, 0, 0, 0),
			size = UDim2.new(1, -10, 0, 26),
			max = 18,
		})
		line.LayoutOrder = i
	end
end

return CrateUI
