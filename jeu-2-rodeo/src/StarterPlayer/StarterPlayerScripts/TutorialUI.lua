-- TutorialUI : bulle MINIMALE du tutoriel (client). Une seule bulle a la fois, <= 8 mots, en haut de l'ecran pendant la
-- course ; un petit bouton PASSER discret ; le « Bravo ! » de fin avant le retour au hub.
-- Le client ne valide JAMAIS une etape : il affiche l'etat envoye par le serveur (action « Tutorial ») et n'envoie que
-- « Skip » (PASSER) et « Help » via le remote Guide.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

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

local BRAVO_SECONDS = 2.2 -- duree du « Bravo ! » avant le retour au hub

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

-- Support du joueur : « Pc » (clavier), « Touch » (telephone, tablette) ou « Pad » (manette).
-- D'abord le DERNIER type d'entree utilise (portable tactile, PC avec manette), sinon les capacites de l'appareil.
function TutorialUI.device(): string
	local okLast, last = pcall(function()
		local t = UserInputService:GetLastInputType()
		if t == Enum.UserInputType.Touch then
			return "Touch"
		end
		local name = tostring(t)
		if name:find("Gamepad") then
			return "Pad"
		end
		if name:find("Keyboard") or name:find("Mouse") then
			return "Pc"
		end
		return nil
	end)
	if okLast and last then
		return last
	end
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

-- deps = { GuideRemote, OnBravoDone = function (retour au hub), SetMessageVisible = function(bool) }
function TutorialUI.new(deps)
	local self = setmetatable({}, TutorialUI)
	self.deps = deps
	self.state = nil -- derniere vue envoyee par le serveur
	self.running = false -- une course est en cours
	self.bravoUntil = nil
	self.token = 0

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
	local stroke = Instance.new("UIStroke")
	stroke.Color = YELLOW
	stroke.Thickness = 2
	stroke.Parent = strip
	self.strip = strip
	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.BackgroundTransparency = 1
	text.Position = UDim2.new(0, 10, 0, 0)
	text.Size = UDim2.new(1, -20, 1, 0)
	text.TextColor3 = YELLOW
	text.TextWrapped = true
	text.TextScaled = false
	text.TextXAlignment = Enum.TextXAlignment.Center
	text.TextYAlignment = Enum.TextYAlignment.Center
	styleText(text)
	text.Parent = strip
	self.text = text

	-- PASSER : petit, translucide, coin haut droit (a gauche de la pause) ; toujours present tant que le tutoriel dure
	local skip = Instance.new("TextButton")
	skip.Name = "Skip"
	skip.Text = "PASSER"
	skip.BackgroundColor3 = DARK
	skip.BackgroundTransparency = 0.4
	skip.TextColor3 = WHITE
	skip.TextTransparency = 0.2
	skip.TextScaled = true
	skip.Visible = false
	styleText(skip)
	local limit = Instance.new("UITextSizeConstraint")
	limit.MinTextSize = 14
	limit.MaxTextSize = 18
	limit.Parent = skip
	round(skip, 8)
	skip.Parent = gui
	skip.Activated:Connect(function()
		deps.GuideRemote:FireServer("Skip")
	end)
	self.skipButton = skip
	-- changement de support en cours de partie (manette branchee, toucher sur un portable) : bulle reecrite
	pcall(function()
		UserInputService.LastInputTypeChanged:Connect(function()
			if self.strip.Visible then
				self:Refresh()
			end
		end)
	end)
	return self
end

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

-- Mise en page du HUD (HudLayout.compute) fournie par le client : PASSER a cote de la pause, bulle sous les compteurs.
function TutorialUI:SetHud(layout)
	self.hud = layout
	self:Refresh()
end

function TutorialUI:PlaceSkip()
	local L = self.hud
	if not L then
		return
	end
	-- sous la pause (a droite) : jamais sur le total de pieces ni sur la croix d'un panneau ; >= 44 px de haut
	local r = HudLayout.skip(L)
	local skip = self.skipButton
	skip.AnchorPoint = Vector2.new(0, 0)
	skip.Position = UDim2.new(0, r.x, 0, r.y)
	skip.Size = UDim2.new(0, r.w, 0, r.h)
end

-- Bulle compacte : largeur bornee a l'ecran (jamais coupee en portrait), texte lisible, hauteur selon le nombre de lignes.
function TutorialUI:Layout()
	local strip = self.strip
	local vw, vh = viewportSize(self.gui)
	local L = self.hud or HudLayout.compute(vw, vh, nil)
	local len = utf8.len(self.text.Text) or #self.text.Text
	local box = Guide.bubbleBox(vw, vh, len)
	self.text.TextSize = box.textSize
	strip.Size = UDim2.new(0, box.w, 0, box.h)
	strip.AnchorPoint = Vector2.new(0.5, 0)
	strip.Position = UDim2.new(0.5, 0, 0, L.TutorialTop) -- sous les compteurs et la colere ; le parcours reste visible
end

-- Texte de l'instant : « Bravo ! » a la fin, sinon la consigne de l'etape courante (rien pour une etape silencieuse),
-- et seulement PENDANT la course (jamais au hub).
function TutorialUI:CurrentText()
	if self.bravoUntil and os.clock() < self.bravoUntil then
		return Guide.BRAVO
	end
	if self.flashUntil and os.clock() < self.flashUntil and self.running then
		return self.flashText
	end
	local state = self.state
	if state == nil or state.Finished or not self.running then
		return nil
	end
	return Guide.text(Guide.STEPS[state.Step], TutorialUI.device())
end

function TutorialUI:Refresh()
	local text = self:CurrentText()
	local state = self.state
	local show = text ~= nil and not self.hidden
	self.strip.Visible = show
	if show then
		self.text.Text = text
		self:Layout()
	end
	local active = state ~= nil and not state.Finished and state.CanSkip == true
	self.skipButton.Visible = active and not self.hidden and self.bravoUntil == nil
	self:PlaceSkip()
	-- en course d'entrainement, la bulle remplace le message de la course (aucun empilement au centre de l'ecran)
	if self.deps.SetMessageVisible then
		self.deps.SetMessageVisible(not (self.running and state ~= nil and not state.Finished))
	end
end

-- Etat envoye par le serveur (action « Tutorial »).
function TutorialUI:OnState(data)
	if type(data) ~= "table" then
		return
	end
	self.state = data
	self:Refresh()
end

-- Fin de la course d'entrainement : « Bravo ! » quelques secondes, puis retour au hub normal (OnBravoDone).
function TutorialUI:ShowBravo()
	self.token += 1
	local token = self.token
	self.bravoUntil = os.clock() + BRAVO_SECONDS
	self:Refresh()
	task.delay(BRAVO_SECONDS, function()
		if self.token ~= token then
			return
		end
		self.bravoUntil = nil
		self:Refresh()
		self.deps.OnBravoDone()
	end)
end

-- Message bref DANS la bulle (ex. « RATÉ : DE RETOUR EN SELLE ») pendant la course d'entrainement, a la place de la
-- consigne. Retourne false hors entrainement (l'appelant affiche alors son message habituel).
function TutorialUI:Flash(text, seconds)
	local state = self.state
	if not (self.running and state ~= nil and not state.Finished) or self.bravoUntil then
		return false
	end
	self.flashText = tostring(text or "")
	self.flashUntil = os.clock() + (seconds or 1.5)
	self.flashToken = (self.flashToken or 0) + 1
	local token = self.flashToken
	self:Refresh()
	task.delay(seconds or 1.5, function()
		if self.flashToken == token then
			self.flashUntil = nil
			self:Refresh()
		end
	end)
	return true
end

-- Course en cours (true) ou retour au hub (false).
function TutorialUI:SetRunning(running)
	self.running = running == true
	self:Refresh()
end

-- Photo : tout l'affichage du tutoriel est masque.
function TutorialUI:SetHidden(hidden)
	self.hidden = hidden == true
	self.gui.Enabled = not self.hidden
end

return TutorialUI
