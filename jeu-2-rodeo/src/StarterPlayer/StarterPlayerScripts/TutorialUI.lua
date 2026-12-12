-- TutorialUI : bulle du guide, menu d'aide et recapitulatif de la course d'entrainement (client).
-- Le client ne valide JAMAIS une etape : il affiche l'etat envoye par le serveur (action « Tutorial ») et n'envoie que
-- « Ack » (SUITE / COMPRIS), « Skip » (PASSER, si le serveur l'autorise), « Practice » et « Help » via le remote Guide.
-- Une seule action a la fois, petite : en course elle se place en HAUT de l'ecran (le parcours reste visible), au bateau en bas.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local Theme = require(WildRush:WaitForChild("Theme"))
local Guide = require(WildRush:WaitForChild("Guide"))
local HudLayout = require(WildRush:WaitForChild("HudLayout"))

local TutorialUI = {}
TutorialUI.__index = TutorialUI

local FONT = (function()
	local ok, font = pcall(function()
		return Enum.Font[Theme.Font]
	end)
	return ok and font or Enum.Font.GothamBold
end)()
local function rgb(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end
local PURPLE = rgb(Theme.Palette.GuidePurple)
local YELLOW = rgb(Theme.Palette.GuideYellow)
local DARK = rgb(Theme.Palette.Outline)
local WHITE = rgb(Theme.Palette.White)
local GREEN = rgb(Theme.Button.Green)
local GREY = Color3.fromRGB(110, 110, 120)

local DONE_SECONDS = 4 -- duree du message de reussite avant de passer a l'action suivante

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
local function limit(obj, minSize, maxSize)
	local c = Instance.new("UITextSizeConstraint")
	c.MinTextSize = minSize
	c.MaxTextSize = maxSize
	c.Parent = obj
end
local function minHeight(obj, pixels)
	local c = Instance.new("UISizeConstraint")
	c.MinSize = Vector2.new(0, pixels)
	c.Parent = obj
end

local function label(parent, name, text, position, size, color)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Text = text
	l.Position = position
	l.Size = size
	l.TextColor3 = color or WHITE
	l.TextScaled = true
	l.TextWrapped = true
	styleText(l)
	limit(l, 10, 26)
	l.Parent = parent
	return l
end

local function button(parent, name, text, position, size, color, onClick)
	local b = Instance.new("TextButton")
	b.Name = name
	b.Text = text
	b.Position = position
	b.Size = size
	b.BackgroundColor3 = color
	b.TextColor3 = WHITE
	b.TextScaled = true
	styleText(b)
	limit(b, 10, 22)
	minHeight(b, 32)
	round(b, 10)
	b.Parent = parent
	b.Activated:Connect(onClick)
	return b
end

-- Support du joueur : « Pc » (clavier), « Touch » (telephone, tablette) ou « Pad » (manette seule).
function TutorialUI.device(): string
	local ok, result = pcall(function()
		if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
			return "Touch"
		end
		if UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
			return "Pad"
		end
		return "Pc"
	end)
	return ok and result or "Pc"
end

-- deps = { GuideRemote, Targets = { Play = bouton, Zoo = bouton }, OnRecapDone = function (retour au bateau),
--          SetMessageVisible = function(bool) }
function TutorialUI.new(deps)
	local self = setmetatable({}, TutorialUI)
	self.deps = deps
	self.state = nil -- derniere vue envoyee par le serveur
	self.running = false -- une course est en cours
	self.doneText = nil
	self.doneUntil = 0
	self.token = 0
	self.halo = nil

	local gui = Instance.new("ScreenGui")
	gui.Name = "WildRushTutorial"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 20 -- au-dessus du zoo et des panneaux
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	self.gui = gui

	-- bulle : fond violet, texte jaune (direction artistique), une seule consigne
	local strip = Instance.new("Frame")
	strip.Name = "GuideBubble"
	strip.BackgroundColor3 = PURPLE
	strip.BackgroundTransparency = 0.08
	strip.Visible = false
	strip.Parent = gui
	round(strip, 12)
	minHeight(strip, 56) -- jamais plus petite qu'une consigne lisible, meme sur un petit telephone
	local stroke = Instance.new("UIStroke")
	stroke.Color = YELLOW
	stroke.Thickness = 2
	stroke.Parent = strip
	self.strip = strip
	self.step = label(strip, "Step", "", UDim2.new(0.02, 0, 0.04, 0), UDim2.new(0.5, 0, 0.24, 0), YELLOW)
	self.step.TextXAlignment = Enum.TextXAlignment.Left
	self.text = label(strip, "Text", "", UDim2.new(0.03, 0, 0.28, 0), UDim2.new(0.94, 0, 0.68, 0), YELLOW)
	self.ackButton = button(
		strip,
		"Ack",
		"SUITE",
		UDim2.new(0.75, 0, 0.12, 0),
		UDim2.new(0.23, 0, 0.76, 0),
		GREEN,
		function()
			deps.GuideRemote:FireServer("Ack")
		end
	)
	self.skipButton = button(
		strip,
		"Skip",
		"PASSER",
		UDim2.new(0.75, 0, 0.12, 0),
		UDim2.new(0.23, 0, 0.76, 0),
		GREY,
		function()
			deps.GuideRemote:FireServer("Skip")
		end
	)
	self.ackButton.Visible = false
	self.skipButton.Visible = false

	-- bouton d'aide discret (coin haut droit)
	local help = Instance.new("TextButton")
	help.Name = "HelpButton"
	help.Text = "?"
	help.AnchorPoint = Vector2.new(1, 0)
	help.Position = UDim2.new(0.985, 0, 0.02, 0)
	help.Size = UDim2.new(0.04, 0, 0.07, 0)
	help.BackgroundColor3 = PURPLE
	help.BackgroundTransparency = 0.25
	help.TextColor3 = YELLOW
	help.TextScaled = true
	styleText(help)
	limit(help, 14, 28)
	minHeight(help, 36)
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = help
	round(help, 18)
	help.Parent = gui
	help.Activated:Connect(function()
		self:ToggleHelp()
	end)
	self.helpButton = help

	self:BuildHelp()
	self:BuildRecap()
	return self
end

-- AIDE : une entree par etape (rappel des explications), sans relancer le tutoriel ----------------------------------

function TutorialUI:BuildHelp()
	local panel = Instance.new("Frame")
	panel.Name = "HelpPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.new(0.5, 0, 0.5, 0)
	panel.Size = UDim2.new(0.62, 0, 0.78, 0)
	panel.BackgroundColor3 = DARK
	panel.BackgroundTransparency = 0.03
	panel.Visible = false
	panel.Parent = self.gui
	round(panel, 16)
	label(panel, "Title", "AIDE : COMMENT JOUER", UDim2.new(0.04, 0, 0.02, 0), UDim2.new(0.7, 0, 0.08, 0), YELLOW)
	button(
		panel,
		"Close",
		"X",
		UDim2.new(0.86, 0, 0.02, 0),
		UDim2.new(0.11, 0, 0.08, 0),
		rgb(Theme.Button.Red),
		function()
			self:CloseHelp()
		end
	)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "List"
	scroll.Position = UDim2.new(0.03, 0, 0.12, 0)
	scroll.Size = UDim2.new(0.94, 0, 0.68, 0)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarThickness = 6
	scroll.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll
	self.helpList = scroll
	self.practiceButton = button(
		panel,
		"Practice",
		"REVOIR L'ENTRAÎNEMENT",
		UDim2.new(0.2, 0, 0.84, 0),
		UDim2.new(0.6, 0, 0.1, 0),
		rgb(Theme.Button.Blue),
		function()
			self.deps.GuideRemote:FireServer("Practice")
			self:CloseHelp()
		end
	)
	self.helpPanel = panel
end

function TutorialUI:RenderHelp()
	for _, child in ipairs(self.helpList:GetChildren()) do
		if child.ClassName == "TextLabel" then
			child:Destroy()
		end
	end
	local state = self.state
	local device = TutorialUI.device()
	for _, entry in ipairs(Guide.helpEntries(device)) do
		local row = Instance.new("TextLabel")
		row.Name = "Help" .. entry.Number
		row.LayoutOrder = entry.Number
		row.Size = UDim2.new(1, -8, 0, 0)
		row.AutomaticSize = Enum.AutomaticSize.Y
		row.BackgroundColor3 = PURPLE
		row.BackgroundTransparency = 0.35
		row.TextColor3 = WHITE
		row.TextWrapped = true
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.TextSize = 18
		row.RichText = false
		row.Text = string.format("%d. %s : %s", entry.Number, entry.Title, entry.Text)
		styleText(row)
		round(row, 8)
		row.Parent = self.helpList
	end
	-- l'entrainement ne se rejoue qu'une fois le tutoriel termine, depuis le bateau (jamais pendant une course)
	self.practiceButton.Visible = state ~= nil and state.Finished == true and not self.running
end

function TutorialUI:ToggleHelp()
	if self.helpPanel.Visible then
		self:CloseHelp()
	else
		self:RenderHelp()
		self.helpPanel.Visible = true
		self.deps.GuideRemote:FireServer("Help")
	end
end

function TutorialUI:CloseHelp()
	self.helpPanel.Visible = false
end

-- RECAPITULATIF de la course d'entrainement -----------------------------------------------------------------------

function TutorialUI:BuildRecap()
	local panel = Instance.new("Frame")
	panel.Name = "RecapPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.new(0.5, 0, 0.45, 0)
	panel.Size = UDim2.new(0.5, 0, 0.62, 0)
	panel.BackgroundColor3 = DARK
	panel.BackgroundTransparency = 0.03
	panel.Visible = false
	panel.Parent = self.gui
	round(panel, 16)
	label(panel, "Title", "COURSE TERMINÉE !", UDim2.new(0.05, 0, 0.03, 0), UDim2.new(0.9, 0, 0.13, 0), YELLOW)
	self.recapLines = {}
	for i = 1, 4 do
		self.recapLines[i] = label(
			panel,
			"Line" .. i,
			"",
			UDim2.new(0.06, 0, 0.19 + (i - 1) * 0.13, 0),
			UDim2.new(0.88, 0, 0.11, 0),
			WHITE
		)
		self.recapLines[i].TextXAlignment = Enum.TextXAlignment.Left
	end
	self.recapNote = label(panel, "Note", "", UDim2.new(0.06, 0, 0.72, 0), UDim2.new(0.88, 0, 0.12, 0), YELLOW)
	self.recapButton = button(
		panel,
		"Next",
		"SUITE",
		UDim2.new(0.25, 0, 0.86, 0),
		UDim2.new(0.5, 0, 0.11, 0),
		GREEN,
		function()
			self:HideRecap()
			if self.recapPractice then
				self.deps.OnRecapDone()
			else
				self.deps.GuideRemote:FireServer("Ack") -- le serveur n'accepte « Ack » que sur l'etape du recapitulatif
			end
		end
	)
	self.recapPanel = panel
end

-- data = RunEnded : { Recap = { Distance, Encountered, Captured, Coins, Total }, Practice }
function TutorialUI:ShowRecap(data)
	local recap = data.Recap or {}
	local captured = recap.Captured or {}
	self.recapLines[1].Text = string.format("DISTANCE : %d m", recap.Distance or 0)
	self.recapLines[2].Text = string.format("ANIMAUX RENCONTRÉS : %d", recap.Encountered or 0)
	self.recapLines[3].Text = "CAPTURÉS : " .. (#captured > 0 and table.concat(captured, ", ") or "aucun")
	if data.Practice then
		self.recapLines[4].Text = "ENTRAÎNEMENT : AUCUNE RÉCOMPENSE"
		self.recapNote.Text = "Rien n'est enregistré : tu peux t'entraîner autant que tu veux."
	else
		self.recapLines[4].Text =
			string.format("RÉCOMPENSES : +%d PIÈCES (TOTAL %d)", recap.Coins or 0, recap.Total or 0)
		self.recapNote.Text = "Les animaux capturés rejoignent ton zoo. Direction le zoo pour les installer !"
	end
	self.recapPractice = data.Practice == true
	self.recapButton.Text = self.recapPractice and "RETOUR AU BATEAU" or "SUITE"
	self.recapPanel.Visible = true
	self:Refresh()
end

function TutorialUI:HideRecap()
	self.recapPanel.Visible = false
	self:Refresh()
end

-- BULLE -------------------------------------------------------------------------------------------------------------

-- Taille de l'ecran en pixels (ScreenGui plein ecran) ; repli prudent si inconnue.
local function viewportSize(gui)
	local ok, w, h = pcall(function()
		local size = gui.AbsoluteSize
		return size.X, size.Y
	end)
	if ok and type(w) == "number" and type(h) == "number" and w > 100 and h > 100 then
		return w, h
	end
	return 800, 600
end

-- Mise en page du HUD (HudLayout.compute) fournie par le client : bouton d'aide place a cote de la pause, bulle sous les compteurs.
function TutorialUI:SetHud(layout)
	self.hud = layout
	if self.strip.Visible then
		self:Layout()
	end
	self:PlaceHelp()
end

function TutorialUI:PlaceHelp()
	local L = self.hud
	local help = self.helpButton
	if not L then
		return
	end
	-- en course : a gauche du bouton pause ; au bateau (pas de pause) : a la place de la pause
	local r = self.running and L.Help or L.Pause
	help.AnchorPoint = Vector2.new(0, 0)
	help.Position = UDim2.new(0, r.x, 0, r.y)
	help.Size = UDim2.new(0, r.w, 0, r.h)
end

-- Bulle compacte : largeur bornee a l'ecran (jamais coupee en portrait), taille du texte reduite si la consigne est longue.
function TutorialUI:Layout()
	local strip = self.strip
	local vw, vh = viewportSize(self.gui)
	local L = self.hud or HudLayout.compute(vw, vh, nil)
	local margin = L.Margin
	local hasButton = self.ackButton.Visible or self.skipButton.Visible
	local textLen = utf8.len(self.text.Text) or #self.text.Text
	local avail = math.min(vw - 2 * margin, self.running and 560 or 640)
	local box = HudLayout.bubble(vh, avail, textLen, hasButton)
	self.text.TextScaled = false
	self.text.TextSize = box.textSize
	self.text.TextYAlignment = Enum.TextYAlignment.Top
	self.text.TextXAlignment = Enum.TextXAlignment.Left
	self.step.TextScaled = false
	self.step.TextSize = math.max(10, box.textSize - 5)
	self.step.Size = UDim2.new(0.5, 0, 0, 16)
	self.step.Position = UDim2.new(0.03, 0, 0, 4)
	self.text.Position = UDim2.new(0.03, 0, 0, 20)
	self.text.Size = UDim2.new(hasButton and 0.66 or 0.94, 0, 1, -24)
	strip.Size = UDim2.new(0, box.w, 0, box.h)
	if self.running then
		-- en course : en haut, sous les compteurs et la colere ; le parcours reste visible
		strip.AnchorPoint = Vector2.new(0.5, 0)
		strip.Position = UDim2.new(0.5, 0, 0, L.TutorialTop)
	else
		strip.AnchorPoint = Vector2.new(0.5, 1)
		strip.Position = UDim2.new(0.5, 0, 0.975, 0)
	end
	-- panneaux d'aide et de recapitulatif : presque toute la largeur en portrait
	local portrait = vw < vh
	self.helpPanel.Size = UDim2.new(portrait and 0.94 or 0.62, 0, 0.78, 0)
	self.recapPanel.Size = UDim2.new(portrait and 0.94 or 0.5, 0, 0.62, 0)
end

-- Texte de l'instant : message de reussite pendant quelques secondes, puis consigne de l'etape courante.
function TutorialUI:CurrentText()
	local state = self.state
	if state == nil or state.Finished then
		return nil
	end
	if self.doneText and os.clock() < self.doneUntil then
		return self.doneText, true
	end
	local step = Guide.STEPS[state.Step]
	if step == nil then
		return nil
	end
	local text = Guide.text(step, TutorialUI.device())
	if (state.Fails or 0) >= 2 and step.Place == "Run" then
		text = text .. " (Réessaie : tu reprends juste avant.)"
	end
	return text, false
end

function TutorialUI:SetHalo(target)
	if self.halo and self.halo.Parent then
		self.halo:Destroy()
	end
	self.halo = nil
	if target == nil then
		return
	end
	local ok = pcall(function()
		local stroke = Instance.new("UIStroke")
		stroke.Name = "GuideHalo"
		stroke.Color = YELLOW
		stroke.Thickness = 4
		stroke.Parent = target
		self.halo = stroke
		TweenService:Create(
			stroke,
			TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Thickness = 9 }
		):Play()
	end)
	if not ok then
		self.halo = nil
	end
end

function TutorialUI:Refresh()
	local text, isDone = self:CurrentText()
	local recapOpen = self.recapPanel.Visible
	local show = text ~= nil and not recapOpen and not self.hidden
	self.strip.Visible = show
	self.helpButton.Visible = not self.hidden and self.state ~= nil
	-- en course d'entrainement, la bulle remplace le message de la course (aucun empilement au centre de l'ecran)
	if self.deps.SetMessageVisible then
		self.deps.SetMessageVisible(
			not (self.running and self.state ~= nil and not self.state.Finished and self.state.Place == "Run")
		)
	end
	self:PlaceHelp()
	if not show then
		self:SetHalo(nil)
		return
	end
	local state = self.state
	self.text.Text = text
	self.step.Text = isDone and "BIEN JOUÉ !" or string.format("ÉTAPE %d/%d", state.Step, state.Count or Guide.COUNT)
	local ack = (not isDone) and state.Ack == true
	local skip = (not isDone) and not ack and state.CanSkip == true
	self.ackButton.Visible = ack
	self.skipButton.Visible = skip
	self:Layout()
	local target = (not isDone) and state.Hint and self.deps.Targets[state.Hint] or nil
	if target and not target.Visible then
		target = nil
	end
	if target ~= (self.halo and self.halo.Parent) then
		self:SetHalo(target)
	end
end

-- Etat envoye par le serveur (action « Tutorial »). data.Done = numero de l'etape qui vient d'etre validee.
function TutorialUI:OnState(data)
	if type(data) ~= "table" then
		return
	end
	self.state = data
	if data.Done then
		local step = Guide.STEPS[data.Done]
		local text = step and step.Done or nil
		if text and data.Detail then
			text = string.format(
				"%s %s : vitesse %d, résistance %d s.",
				text,
				string.upper(tostring(data.Detail.Name or "")),
				data.Detail.Speed or 0,
				data.Detail.Resist or 0
			)
		end
		self.doneText = text
		self.doneUntil = os.clock() + DONE_SECONDS
		self.token += 1
		local token = self.token
		task.delay(DONE_SECONDS + 0.1, function()
			if self.token == token then
				self:Refresh()
			end
		end)
	end
	self:Refresh()
end

-- Course en cours (true) ou retour au bateau (false) : la bulle change de place.
function TutorialUI:SetRunning(running)
	self.running = running == true
	if self.running then
		self:CloseHelp()
	end
	self:Refresh()
end

-- Etapes qui se jouent dans le zoo evolutif (visite, encaisser, installer, ameliorer) : ZOO ouvre directement son interface.
function TutorialUI:WantsZooUI(): boolean
	local state = self.state
	return state ~= nil
		and not state.Finished
		and (state.Step == 2 or state.Step == 3 or state.Step == 11 or state.Step == 12)
end

-- Photo : tout l'affichage du tutoriel est masque.
function TutorialUI:SetHidden(hidden)
	self.hidden = hidden == true
	self.gui.Enabled = not self.hidden
end

return TutorialUI
