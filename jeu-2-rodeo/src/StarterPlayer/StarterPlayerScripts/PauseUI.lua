-- PauseUI (client) : ecran de PAUSE SOLO. Le bouton « II » demande la pause au serveur (remote Pause, true) ; le
-- serveur decide (PauseRules) et repond par l'evenement Update « Pause » : paused (voile, « PAUSE », pauses restantes,
-- REPRENDRE), countdown (gros 3-2-1, course encore gelee), running (tout se masque), refused (message court).
-- Le client n'affiche que ce que le serveur annonce : jamais de pause locale, aucune regle ici.
-- NON VERIFIE hors Studio : rendu reel (mocks seulement).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local PauseRules = require(WildRush:WaitForChild("PauseRules"))
local UiKit = require(script.Parent:WaitForChild("UiKit"))
local DeviceProfile = require(WildRush:WaitForChild("DeviceProfile"))
local ButtonGuard = require(WildRush:WaitForChild("ButtonGuard"))

-- Support actuel (DeviceProfile, dernier type d'entree) : la consigne de reprise suit l'appareil.
local function inputKind(): string
	local ok, kind = pcall(function()
		local caps = DeviceProfile.capsFrom(game:GetService("UserInputService"), nil, nil)
		return DeviceProfile.inputKind(caps.Last, caps)
	end)
	return ok and kind or "Pc"
end

local PauseUI = {}
PauseUI.__index = PauseUI

-- deps : { Request = (want: boolean) -> (), Toast = (text) -> (), OnState = (state: string, data) -> () }
function PauseUI.new(gui, deps)
	local self = setmetatable({}, PauseUI)
	self.Deps = deps or {}
	self.State = "running"
	self.Guard = ButtonGuard.new() -- anti-rebond : « II », REPRENDRE, P, Entree, B (retour v103, IMPL-BOUTONS)
	local veil = Instance.new("Frame")
	veil.Name = "PauseVeil"
	veil.BackgroundColor3 = Color3.fromRGB(10, 14, 24)
	veil.BackgroundTransparency = 0.45
	veil.BorderSizePixel = 0
	veil.Size = UDim2.new(1, 0, 1, 0)
	veil.Active = true -- avale les touches : aucun geste de course ne passe sous le voile
	veil.ZIndex = 30
	veil.Visible = false
	veil.Parent = gui
	self.Veil = veil
	local title = UiKit.text(veil, "PauseTitle", "PAUSE", 44, UiKit.WHITE, Enum.TextXAlignment.Center)
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.new(0.5, 0, 0.36, 0)
	title.Size = UDim2.new(0.8, 0, 0, 56)
	title.ZIndex = 31
	self.Title = title
	local info = UiKit.text(veil, "PauseInfo", "", 18, UiKit.WHITE, Enum.TextXAlignment.Center)
	info.AnchorPoint = Vector2.new(0.5, 0.5)
	info.Position = UDim2.new(0.5, 0, 0.44, 0)
	info.Size = UDim2.new(0.8, 0, 0, 26)
	info.ZIndex = 31
	self.Info = info
	local resume = UiKit.bigButton(veil, "ResumeButton", "REPRENDRE", "Play", true, 24)
	resume.AnchorPoint = Vector2.new(0.5, 0.5)
	resume.Position = UDim2.new(0.5, 0, 0.56, 0)
	resume.Size = UDim2.new(0, 220, 0, 64)
	resume.ZIndex = 31
	resume.Activated:Connect(function()
		if self.State == "paused" then
			self:Request(false)
		end
	end)
	self.Resume = resume
	-- consigne de reprise PAR APPAREIL (« P ou Entrée », « A : reprendre », « Touche REPRENDRE »), 18 px
	local hint = UiKit.text(veil, "PauseHint", "", 18, UiKit.WHITE, Enum.TextXAlignment.Center)
	hint.AnchorPoint = Vector2.new(0.5, 0.5)
	hint.Position = UDim2.new(0.5, 0, 0.64, 0)
	hint.Size = UDim2.new(0.8, 0, 0, 26)
	hint.ZIndex = 31
	hint.Visible = false
	self.Hint = hint
	local digit = UiKit.text(veil, "PauseCountdown", "", 96, UiKit.WHITE, Enum.TextXAlignment.Center)
	digit.AnchorPoint = Vector2.new(0.5, 0.5)
	digit.Position = UDim2.new(0.5, 0, 0.45, 0)
	digit.Size = UDim2.new(0.6, 0, 0, 120)
	digit.ZIndex = 32
	digit.Visible = false
	self.Digit = digit
	return self
end

function PauseUI:Request(want: boolean)
	-- une seule demande par sens dans la fenetre (double clic, touche + bouton) ; le serveur reste seul juge
	if not self.Guard:try(want and "Pause" or "Resume", ButtonGuard.WINDOW.Pause) then
		return
	end
	if self.Deps.Request then
		pcall(self.Deps.Request, want)
	end
end

function PauseUI:IsPaused(): boolean
	return self.State ~= "running"
end

-- Bouton « II » : demande de pause (le serveur peut refuser).
function PauseUI:Ask()
	if self.State == "running" then
		self:Request(true)
	end
end

function PauseUI:Show(state)
	self.State = state
	self.Veil.Visible = state ~= "running"
	self.Title.Visible = state == "paused"
	self.Info.Visible = state == "paused"
	self.Resume.Visible = state == "paused"
	self.Hint.Visible = state == "paused"
	if state == "paused" then
		self.Hint.Text = DeviceProfile.text("Resume", inputKind()) or ""
	end
	self.Digit.Visible = state == "countdown"
	if self.Deps.OnState then
		pcall(self.Deps.OnState, state)
	end
end

-- Compte a rebours affiche localement d'apres la duree annoncee par le serveur (la reprise reste decidee par lui).
function PauseUI:Countdown(seconds)
	local token = {}
	self.CountToken = token
	local total = math.max(tonumber(seconds) or PauseRules.Countdown, 0)
	local t0 = os.clock()
	task.spawn(function()
		while self.CountToken == token and self.State == "countdown" do
			local d = PauseRules.countdownDigit(total - (os.clock() - t0))
			self.Digit.Text = d > 0 and tostring(d) or ""
			task.wait(0.05)
		end
	end)
	self.Digit.Text = tostring(PauseRules.countdownDigit(total))
end

-- Evenement serveur « Pause ».
function PauseUI:OnServer(data)
	if type(data) ~= "table" then
		return
	end
	local state = data.State
	if state == "paused" then
		local left = tonumber(data.Left) or 0
		self.Info.Text = left > 0 and string.format("Pauses restantes : %d", left) or "Dernière pause de la course"
		self:Show("paused")
	elseif state == "countdown" then
		self:Show("countdown")
		self:Countdown(data.Seconds)
	elseif state == "running" then
		self.CountToken = nil
		self:Show("running")
	elseif state == "refused" then
		local text = PauseRules.Reasons[data.Reason or ""]
		if text and self.Deps.Toast then
			pcall(self.Deps.Toast, text)
		end
	end
end

-- Fin de course, bateau : tout est masque sans rien demander au serveur.
function PauseUI:Reset()
	self.CountToken = nil
	if self.State ~= "running" then
		self:Show("running")
	end
end

return PauseUI
