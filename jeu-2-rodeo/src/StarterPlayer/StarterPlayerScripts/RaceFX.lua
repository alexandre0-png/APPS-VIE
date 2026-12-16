-- RaceFX : petits effets d'interface de la course (client, cosmetiques et locaux) :
--   * annonce 3D de CHAQUE capture (texte court au-dessus de l'animal, couleur de la rarete) : retours v95 (R7), la
--     capture se voit de la meme facon que l'espece soit nouvelle ou deja possedee (avant : Rare et plus seulement) ;
--   * ralenti « decouverte » (zoom camera + bandes noires) : seulement avec le drapeau Launch DISCOVERY_ZOOM ;
--   * bouton PHOTO (flash blanc, HUD cache 0,45 s) : seulement avec le drapeau Launch PHOTO.
-- Aucune regle de jeu ici : la course continue cote serveur quoi qu'il arrive.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local Theme = require(WildRush:WaitForChild("Theme"))
local Strings = require(WildRush:WaitForChild("Strings"))
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local Launch = require(WildRush:WaitForChild("Launch"))
local UiKit = require(script.Parent:WaitForChild("UiKit"))

local RaceFX = {}
RaceFX.__index = RaceFX

local RARITY_COLOR = {
	Common = Color3.fromRGB(190, 190, 190),
	Uncommon = Color3.fromRGB(110, 210, 120),
	Rare = Color3.fromRGB(90, 160, 255),
	Epic = Color3.fromRGB(180, 110, 240),
	Legendary = Color3.fromRGB(255, 200, 60),
}
local RARITY_NAMED = { Rare = true, Epic = true, Legendary = true } -- la rarete n'est ecrite qu'a partir de Rare

-- Annonce 3D « CAPTURÉ ! » (pur) : seulement pour une NOUVEAUTE de collection (retours v98 S11 : une espece ne se capture
-- qu'une fois). Dans le jeu de reference, chaque variante est un animal a part qu'on apprivoise une fois : une nouvelle
-- variante d'une espece deja possedee est donc annoncee aussi ; un animal deja possede ne l'est jamais.
function RaceFX.shouldAnnounce(data): boolean
	return type(data) == "table" and (data.NewSpecies == true or data.New == true)
end

-- Texte de l'annonce (pur) : la rarete s'ajoute des Rare.
function RaceFX.announceText(data): string
	if type(data) == "table" and RARITY_NAMED[data.Rarity] then
		return "CAPTURE " .. Strings.upper(data.RarityName or data.Rarity) .. " !"
	end
	return "CAPTURÉ !"
end

local function band(gui, name, y)
	local f = Instance.new("Frame")
	f.Name = name
	f.Position = UDim2.new(0, 0, y, 0)
	f.Size = UDim2.new(1, 0, 0.12, 0)
	f.BackgroundColor3 = Color3.new(0, 0, 0)
	f.BorderSizePixel = 0
	f.Visible = false
	f.Parent = gui
	return f
end

-- deps = { isActive(), onPhoto(), setHidden(bool) (HUD et tutoriel), onPhotoDone() }
function RaceFX.new(gui, deps)
	local self = setmetatable({ deps = deps, gui = gui, discoveries = 0 }, RaceFX)
	self.top, self.bottom = band(gui, "LetterTop", 0), band(gui, "LetterBottom", 0.88)
	self.discovery = nil -- { Pos, Until }
	self.recoverUntil = 0
	self.photoMode = false
	self.photoButton = UiKit.button(
		gui,
		"PhotoButton",
		"PHOTO",
		UDim2.new(0.02, 0, 0.36, 0),
		UDim2.new(0, 64, 0, 44),
		UiKit.rgb(Theme.Button.Red)
	)
	self.photoButton.Visible = false
	self.photoButton.Activated:Connect(function()
		self:TakePhoto()
	end)
	-- flash blanc : ScreenGui separe, pour rester visible pendant que le HUD est cache
	local flashGui = Instance.new("ScreenGui")
	flashGui.Name = "WildRushFlash"
	flashGui.IgnoreGuiInset = true
	flashGui.ResetOnSpawn = false
	flashGui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local flash = Instance.new("Frame")
	flash.Name = "Flash"
	flash.Size = UDim2.new(1, 0, 1, 0)
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.Parent = flashGui
	self.flash = flash
	return self
end

-- Bouton PHOTO visible seulement en course ET si le drapeau PHOTO est allume.
function RaceFX:SetRunning(running)
	self.photoButton.Visible = running == true and Launch.on("PHOTO")
end

function RaceFX:LayoutPhoto(r)
	self.photoButton.Position = UDim2.new(0, r.x, 0, r.y)
	self.photoButton.Size = UDim2.new(0, math.max(r.w, 64), 0, math.max(r.h, 44))
end

function RaceFX:TakePhoto()
	if self.photoMode or not self.deps.isActive() or not Launch.on("PHOTO") then
		return
	end
	self.photoMode = true
	self.deps.setHidden(true)
	self.flash.BackgroundTransparency = 0
	TweenService:Create(self.flash, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		BackgroundTransparency = 1,
	}):Play()
	self.deps.onPhoto()
	task.delay(0.45, function()
		self.photoMode = false
		self.deps.setHidden(false)
		self.deps.onPhotoDone()
	end)
end

function RaceFX:Announce(data)
	if not (type(data) == "table" and typeof(data.Pos) == "Vector3") then
		return
	end
	local anchor = Instance.new("Part")
	anchor.Name = "CaptureAnnounce"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false -- audit final E14 : jamais touchee par les rayons de sol de FlightFX
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.Position = data.Pos + Vector3.new(0, 7, 0)
	anchor.Parent = workspace
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.new(0, 340, 0, 56)
	billboard.AlwaysOnTop = true
	billboard.Adornee = anchor
	billboard.Parent = anchor
	local text = Instance.new("TextLabel")
	text.Size = UDim2.new(1, 0, 1, 0)
	text.BackgroundTransparency = 1
	text.TextScaled = true
	UiKit.styleText(text)
	text.Font = UiKit.font("Title") -- annonce « CAPTURÉ ! » : police de titre
	text.TextColor3 = RARITY_COLOR[data.Rarity] or RARITY_COLOR.Common
	text.Text = RaceFX.announceText(data)
	text.Parent = billboard
	task.delay(1.6, function()
		anchor:Destroy()
	end)
end

-- Decouverte d'espece : ralenti court (zoom + bandes noires) si DISCOVERY_ZOOM ; sinon rien (le toast suffit).
function RaceFX:StartDiscovery(data)
	local first = self.discoveries == 0
	self.discoveries += 1
	if not Launch.on("DISCOVERY_ZOOM") then
		return
	end
	local cfg = GameConfig.Discovery or {}
	local duration = first and cfg.FirstSeconds or cfg.NextSeconds
	if duration and data.Pos then
		self.discovery = { Pos = data.Pos, Until = os.clock() + duration }
		self.top.Visible, self.bottom.Visible = true, true
	end
end

function RaceFX:StopDiscovery()
	self.discovery = nil
	self.top.Visible, self.bottom.Visible = false, false
end

-- Pour la camera : point a regarder pendant le ralenti (ou nil) et vrai pendant le retour progressif.
function RaceFX:CameraFocus()
	local d = self.discovery
	if d and os.clock() >= d.Until then
		self:StopDiscovery()
		self.recoverUntil = os.clock() + 0.8
		d = nil
	end
	return d and d.Pos or nil, os.clock() < self.recoverUntil
end

return RaceFX
