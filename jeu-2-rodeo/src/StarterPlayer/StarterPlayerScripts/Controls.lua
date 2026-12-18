-- Controls : commandes de course du client (clavier, manette, tactile, souris). N'envoie que des intentions au serveur
-- (Move, Jump, Tame), qui valide tout. Regles (TouchGesture, pur) :
--   PC      : A / D ou fleches = esquiver ; Espace = sauter ; Espace en l'air = plonger. E : alias silencieux.
--   Tactile : glisser a gauche / droite = esquiver ; glisser vers le HAUT = sauter ; toucher en l'air = plonger ;
--             bouton SAUT (coin bas droit, hors de la zone de deplacement) = sauter, tenu en l'air = plonger.
--             Un pouce pose immobile ne fait JAMAIS sauter (cause de morts involontaires).
--   Manette : stick gauche ou croix = esquiver ; A (ou R2) = sauter ; X (ou A) en l'air = plonger.
--   Pause   : P (clavier) ; bouton « II » (tactile, souris) ; menu Roblox ouvert (Echap, bouton Menu de la manette) en course
--             = demande de pause (deps.onPause, le serveur peut refuser). Reprise : P / Entree, ou A sur REPRENDRE (PadNav).
-- Appareil (DeviceProfile, selecteur unique) : support actuel (LastInputType) envoye au serveur (action Guide « Input ») ;
-- seule la tolerance de visee du plongeon en depend (bornee), jamais une regle de jeu.
-- Hygiene des entrees : perte de focus de la fenetre = tout remis a zero ; gestes remis a nil a chaque debut / fin de course ;
-- stick et touches separes ; clic sur un element d'interface = jamais un geste ; commandes Roblox par defaut (joystick,
-- bouton de saut) toujours coupees : le personnage est ancre au bateau et nos gestes les remplacent en course.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TouchGesture = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("TouchGesture"))
local Guide = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("Guide"))
local DeviceProfile = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("DeviceProfile"))
local HudLayout = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("HudLayout"))
local Theme = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("Theme"))

local Controls = {}
Controls.__index = Controls

local JUMP_REPEAT = DeviceProfile.DEBOUNCE.Touch -- s : deux sauts au glisser jamais plus rapproches (0,35)
local PAD_DEAD = 0.35
local K = Enum.KeyCode

local function isJumpKey(key)
	return key == K.Space or key == K.ButtonR2 or key == K.ButtonA
end
local function isLassoKey(key)
	return key == K.E or key == K.ButtonX
end

-- Texte d'aide EXACT par plateforme (ce que le code gere reellement, regle de defaite comprise), deux lignes.
-- Source unique : Guide.HELP (pur, teste sous Lune). kind = "Pc" | "Touch" | "Pad".
Controls.HELP = Guide.HELP
-- Rappel unique « Retombe sur un animal ! » (Guide.ruleReminder, pur) : relaye ici pour ne pas ajouter de require au client.
Controls.ruleReminder = Guide.ruleReminder
Controls.RULE_REMINDER_SECONDS = Guide.RULE_REMINDER_SECONDS

-- Plateforme utilisee EN CE MOMENT (dernier type d'entree) ; repli sur les capacites de l'appareil (DeviceProfile).
function Controls.inputKind(): string
	local gs = nil
	pcall(function()
		gs = game:GetService("GuiService")
	end)
	local caps = DeviceProfile.capsFrom(UserInputService, gs, nil)
	return DeviceProfile.inputKind(caps.Last, caps)
end
Controls.text = DeviceProfile.text -- consignes par appareil (cible du plongeon, pause, retour)

-- deps = { Move, Jump, Tame (RemoteEvents), isActive(), isFlying(), guis = { ScreenGui... } (clics sur l'interface) }
function Controls.new(deps)
	local self = setmetatable({}, Controls)
	self.deps = deps
	self.direction = 0
	self.keyLeft, self.keyRight = false, false
	self.padLeft, self.padRight, self.dpadLeft, self.dpadRight = false, false, false, false
	self.touchLeft, self.touchRight = false, false
	self.touch = nil -- doigt principal (direction, saut au glisser)
	self.extra = nil -- second doigt (plongeon en l'air)
	self.mouse = nil
	self.flightStart = nil
	self.hold = { On = false, Pending = false, Since = 0, Flying = false, Token = 0 }
	self.defaultControls = nil
	self.reported = nil -- dernier support envoye au serveur
	self:LoadDefaultControls()
	self:Connect()
	pcall(function()
		self:BuildJumpButton()
	end)
	self:ReportInput()
	return self
end

-- Envoie le support actuel au serveur s'il a change (deps.Guide : remote Guide, action « Input »). Le serveur le borne.
function Controls:ReportInput()
	local kind = Controls.inputKind()
	if kind == self.reported or not self.deps.Guide then
		return kind
	end
	self.reported = kind
	pcall(function()
		self.deps.Guide:FireServer("Input", kind)
	end)
	return kind
end

-- Demande de pause / reprise (deps.onPause(want)) : seulement en course.
function Controls:Pause(want: boolean)
	if self.deps.onPause then
		pcall(self.deps.onPause, want)
	end
end

-- Commandes Roblox par defaut : chargees en tache de fond ; la coupure est rejouee des qu'elles arrivent (audit F S1-1).
function Controls:LoadDefaultControls()
	task.spawn(function()
		local ok, controls = pcall(function()
			local scripts = Players.LocalPlayer:WaitForChild("PlayerScripts", 10)
			local module = scripts and scripts:WaitForChild("PlayerModule", 10)
			return module and require(module):GetControls()
		end)
		if ok and controls then
			self.defaultControls = controls
			self:DisableDefaultControls()
		end
	end)
end

function Controls:DisableDefaultControls()
	local controls = self.defaultControls
	if controls then
		pcall(function()
			controls:Disable()
		end)
	end
end

function Controls:Active()
	return self.deps.isActive() == true
end

function Controls:Flying()
	return self.deps.isFlying() == true
end

function Controls:SendDirection()
	local left = self.keyLeft or self.padLeft or self.dpadLeft or self.touchLeft
	local right = self.keyRight or self.padRight or self.dpadRight or self.touchRight
	local dir = 0
	if left and not right then
		dir = -1
	elseif right and not left then
		dir = 1
	end
	if dir ~= self.direction then
		self.direction = dir
		self.deps.Move:FireServer(dir)
	end
end

function Controls:Jump()
	if self:Active() then
		self.deps.Jump:FireServer()
	end
end

-- Bouton SAUT tactile (retour v122 : « une touche saut, differente de la zone de deplacement »). Pose dans la zone du bouton
-- de saut de Roblox (coin bas droit, HudLayout.jumpZone), visible seulement sur appareil tactile pendant une course.
-- En selle : appui = saut. En l'air : appui tenu = plongeon (meme maintien Tame que le toucher en l'air).
-- Un toucher sur ce bouton est « traite » par l'interface : il ne devient jamais un geste de deplacement.
function Controls:BuildJumpButton()
	local player = Players.LocalPlayer
	local playerGui = player and player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "JumpButtonGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 20
	gui.Enabled = false
	local view = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(800, 600)
	local zone = HudLayout.jumpZone(view.X, view.Y)
	local size = math.max(zone.w or zone.W or 96, 96)
	local button = Instance.new("TextButton")
	button.Name = "JumpButton"
	button.AnchorPoint = Vector2.new(1, 1)
	button.Size = UDim2.fromOffset(size, size)
	button.Position = UDim2.new(1, -24, 1, -24)
	button.BackgroundColor3 = Color3.fromRGB(246, 196, 64)
	button.BackgroundTransparency = 0.05
	button.AutoButtonColor = true
	button.Text = "SAUT"
	button.TextColor3 = Color3.fromRGB(60, 36, 16)
	button.Font = Enum.Font[Theme.fontName("Title")]
	button.TextSize = math.floor(size * 0.26)
	button.ZIndex = 5
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = button
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 4
	stroke.Color = Color3.fromRGB(96, 58, 24)
	stroke.Parent = button
	button.Parent = gui
	gui.Parent = playerGui
	self.jumpGui = gui
	self.jumpButton = button
	self.jumpFinger = nil
	-- appui / relache lus sur UserInputService (une seule famille de gestionnaires dans le jeu : tests/boutons) : le doigt
	-- pose dans le rectangle du bouton est le doigt de saut.
	UserInputService.TouchStarted:Connect(function(input)
		if not gui.Enabled or not self:Active() then
			return
		end
		local pos, abs, size = input.Position, button.AbsolutePosition, button.AbsoluteSize
		if pos.X < abs.X or pos.X > abs.X + size.X or pos.Y < abs.Y or pos.Y > abs.Y + size.Y then
			return
		end
		self.jumpFinger = input
		if self:Flying() then
			self:SetHold(true) -- plongeon
		else
			self:Jump()
		end
	end)
	UserInputService.TouchEnded:Connect(function(input)
		if self.jumpFinger == input then
			self.jumpFinger = nil
			self:SetHold(false)
		end
	end)
end

-- Visible : appareil tactile ET course en cours (jamais dans les menus ni au zoo).
function Controls:UpdateJumpButton()
	local gui = self.jumpGui
	if not gui then
		return
	end
	local want = self:Active() and Controls.inputKind() == "Touch"
	if gui.Enabled ~= want then
		gui.Enabled = want
	end
end

-- Maintien du « lasso » (Tame) : en selle l'appui fait sauter (touche E) ; en l'air il fait plonger. Un appui bref en l'air
-- reste maintenu au moins FlightTapHold (le serveur demande 0,08 a 0,15 s).
function Controls:SetHold(value)
	local hold = self.hold
	if value then
		if hold.Pending then
			hold.Pending = false
			hold.Token += 1
			hold.Since, hold.Flying = os.clock(), self:Flying()
			return
		end
		if hold.On then
			return
		end
		hold.On = true
		hold.Since, hold.Flying = os.clock(), self:Flying()
		if self:Active() then
			self.deps.Tame:FireServer(true)
		end
		return
	end
	if not hold.On or hold.Pending then
		return
	end
	local wait = TouchGesture.releaseDelay(hold.Since, os.clock(), hold.Flying)
	if wait <= 0 then
		hold.On = false
		self.deps.Tame:FireServer(false)
		return
	end
	hold.Pending = true
	hold.Token += 1
	local token = hold.Token
	task.delay(wait, function()
		if token == hold.Token and hold.Pending then
			hold.Pending, hold.On = false, false
			self.deps.Tame:FireServer(false)
		end
	end)
end

-- Debut du vol (saut ou canon) : seuls les touchers commences APRES peuvent plonger.
function Controls:OnLeap()
	self.flightStart = os.clock()
end

-- Tout remettre a zero : fin / debut de course, perte de focus, menu Roblox.
function Controls:Reset()
	local hold = self.hold
	if hold.On and not hold.Pending then
		self.deps.Tame:FireServer(false)
	end
	hold.On, hold.Pending = false, false
	hold.Token += 1 -- annule une relache differee en attente
	self.keyLeft, self.keyRight = false, false
	self.padLeft, self.padRight, self.dpadLeft, self.dpadRight = false, false, false, false
	self.touchLeft, self.touchRight = false, false
	self.touch, self.extra, self.mouse = nil, nil, nil
	self.flightStart = nil
	if self.direction ~= 0 then
		self.direction = 0
		self.deps.Move:FireServer(0)
	end
end

-- Fin de course : etat local remis a zero sans rien envoyer (le serveur a deja termine la course).
function Controls:Clear()
	local hold = self.hold
	hold.On, hold.Pending = false, false
	hold.Token += 1
	self.keyLeft, self.keyRight = false, false
	self.padLeft, self.padRight, self.dpadLeft, self.dpadRight = false, false, false, false
	self.touchLeft, self.touchRight = false, false
	self.touch, self.extra, self.mouse = nil, nil, nil
	self.flightStart = nil
	self.direction = 0
end

-- Un clic / toucher sur un element d'interface visible (HUD, bouton, panneau) n'est jamais un geste de jeu.
function Controls:OverGui(position)
	if not position then
		return false
	end
	local ok, over = pcall(function()
		local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
		if not playerGui or not playerGui.GetGuiObjectsAtPosition then
			return false
		end
		for _, obj in ipairs(playerGui:GetGuiObjectsAtPosition(position.X, position.Y)) do
			-- retour v103 (IMPL-BOUTONS) : seuls les boutons et les calques qui avalent les clics (Active) comptent ; un
			-- bandeau decoratif (aide des commandes, message, jauge, voile en fondu) ne bloque plus le plongeon a la souris
			if obj.Visible and (obj:IsA("GuiButton") or (obj.Active == true and obj.BackgroundTransparency < 1)) then
				return true
			end
		end
		return false
	end)
	return ok and over == true
end

function Controls:Context()
	if not self:Active() then
		return nil
	end
	return { Flying = self:Flying(), FlightStart = self.flightStart }
end

function Controls:Connect()
	local uis = UserInputService
	-- plongeon en l'air : un geste (doigt ou clic) commence apres le decollage et tenu HoldFlight
	RunService.Heartbeat:Connect(function()
		self:UpdateJumpButton()
		local ctx = self:Context()
		if not ctx then
			return
		end
		local now = os.clock()
		for _, g in ipairs({
			self.touch and self.touch.Gesture or false,
			self.extra and self.extra.Gesture or false,
			self.mouse or false,
		}) do
			if g and TouchGesture.ready(g, now, ctx) then
				TouchGesture.fire(g)
				self:SetHold(true)
			end
		end
	end)

	uis.TouchStarted:Connect(function(input, processed)
		if processed then
			return
		end
		local x, y = input.Position.X, input.Position.Y
		local finger = { Input = input, X0 = x, Y0 = y, XS = x, JumpAt = -math.huge }
		finger.Gesture = TouchGesture.new("Touch", x, y, os.clock())
		if self.touch == nil or self.touch.Input.UserInputState == Enum.UserInputState.End then
			self.touch = finger
		elseif self.extra == nil then
			self.extra = finger -- second doigt : plongeon en l'air sans lever le premier
		end
	end)
	uis.TouchMoved:Connect(function(input)
		local extra = self.extra
		if extra and extra.Input == input then
			if TouchGesture.move(extra.Gesture, input.Position.X, input.Position.Y) and extra.Gesture.Fired then
				self:SetHold(false)
			end
			return
		end
		local touch = self.touch
		if not touch or touch.Input ~= input then
			return
		end
		local x, y = input.Position.X, input.Position.Y
		if TouchGesture.move(touch.Gesture, x, y) and touch.Gesture.Fired then
			self:SetHold(false)
		end
		local cfg = TouchGesture.Config
		-- saut : glisser surtout vertical depuis le debut du segment (XS, Y0)
		local rawDx, rawDy = x - touch.XS, y - touch.Y0
		if TouchGesture.classify(rawDx, rawDy) == "up" and os.clock() - touch.JumpAt > JUMP_REPEAT then
			touch.JumpAt = os.clock()
			touch.Y0, touch.XS = y, x -- permet d'enchainer plusieurs sauts sans lever le doigt
			self:Jump()
		end
		-- direction : joystick relatif (le point de depart suit le doigt : un petit recul inverse la direction) ;
		-- pendant un glisser surtout vertical, aucune voie ne change
		touch.X0 = math.clamp(touch.X0, x - cfg.SwipeX * 1.2, x + cfg.SwipeX * 1.2)
		local dx = x - touch.X0
		if TouchGesture.mostlyUp(rawDx, rawDy) then
			self.touchLeft, self.touchRight = false, false
		else
			self.touchLeft = dx <= -cfg.SwipeX
			self.touchRight = dx >= cfg.SwipeX
			if math.abs(rawDx) >= cfg.SwipeX then
				touch.Y0, touch.XS = y, x -- un glisser lateral recommence le segment vertical
			end
		end
		self:SendDirection()
	end)
	uis.TouchEnded:Connect(function(input)
		local extra = self.extra
		if extra and extra.Input == input then
			if extra.Gesture.Fired then
				self:SetHold(false)
			end
			self.extra = nil
			return
		end
		local touch = self.touch
		if not touch or touch.Input ~= input then
			return
		end
		if touch.Gesture.Fired then
			self:SetHold(false)
		end
		self.touch = self.extra -- le second doigt devient le principal
		self.extra = nil
		self.touchLeft, self.touchRight = false, false
		self:SendDirection()
	end)

	uis.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local key = input.KeyCode
		if key == K.P then
			self:Pause(nil) -- bascule : pause en course, reprise pendant la pause (deps.onPause decide)
			return
		elseif key == K.Return or key == K.KeypadEnter then
			self:Pause(false) -- reprise (sans effet hors pause)
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			local pos = input.Position
			if not self:OverGui(pos) then
				self.mouse = TouchGesture.new("Mouse", pos and pos.X or 0, pos and pos.Y or 0, os.clock())
			end
		elseif key == K.A or key == K.Left then
			self.keyLeft = true
			self:SendDirection()
		elseif key == K.D or key == K.Right then
			self.keyRight = true
			self:SendDirection()
		elseif key == K.DPadLeft then
			self.dpadLeft = true
			self:SendDirection()
		elseif key == K.DPadRight then
			self.dpadRight = true
			self:SendDirection()
		elseif isJumpKey(key) then
			-- saut ; deja en l'air, la meme touche plonge vers l'animal vise
			if self:Flying() then
				self:SetHold(true)
			else
				self:Jump()
			end
		elseif isLassoKey(key) then
			-- alias : en selle = saut ; en l'air = plongeon
			if TouchGesture.keyAllowed(self:Context()) then
				self:SetHold(true)
			end
		end
	end)
	uis.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			local pos = input.Position
			if self.mouse and pos and TouchGesture.move(self.mouse, pos.X, pos.Y) and self.mouse.Fired then
				self:SetHold(false)
			end
		elseif input.KeyCode == K.Thumbstick1 then
			local x = input.Position.X
			self.padLeft = x < -PAD_DEAD
			self.padRight = x > PAD_DEAD
			if self:Active() then
				self:SendDirection()
			end
		end
	end)
	uis.InputEnded:Connect(function(input)
		local key = input.KeyCode
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			if self.mouse and self.mouse.Fired then
				self:SetHold(false)
			end
			self.mouse = nil
		elseif key == K.A or key == K.Left then
			self.keyLeft = false
			self:SendDirection()
		elseif key == K.D or key == K.Right then
			self.keyRight = false
			self:SendDirection()
		elseif key == K.DPadLeft then
			self.dpadLeft = false
			self:SendDirection()
		elseif key == K.DPadRight then
			self.dpadRight = false
			self:SendDirection()
		elseif isLassoKey(key) or isJumpKey(key) then
			self:SetHold(false)
		end
	end)
	-- touches coincees apres Alt-Tab / perte de focus : tout est relache (audit F S2-3)
	pcall(function()
		uis.WindowFocusReleased:Connect(function()
			self:Reset()
		end)
	end)
	-- changement de support (manette branchee, toucher sur un portable tactile) : tolerance de visee mise a jour
	pcall(function()
		uis.LastInputTypeChanged:Connect(function()
			self:ReportInput()
		end)
	end)
	-- menu Roblox ouvert en course (Echap, bouton Menu de la manette, bouton Roblox du tactile) : demande de pause et
	-- gestes relaches (jamais de touche coincee derriere le menu)
	pcall(function()
		game:GetService("GuiService").MenuOpened:Connect(function()
			if self:Active() then
				self:Reset()
				self:Pause(true)
			end
		end)
	end)
end

return Controls
