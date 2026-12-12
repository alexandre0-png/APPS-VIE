-- WILD RUSH - client : interface (PC + mobile), commandes et camera. Il n'envoie que des intentions au serveur ;
-- toutes les valeurs affichees (pieces, distance, colere, progression du lasso) viennent du serveur.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local Remotes = WildRush:WaitForChild("Remotes")
local AnimalConfig = require(WildRush:WaitForChild("AnimalConfig"))
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local Variants = require(WildRush:WaitForChild("Variants"))
local Rules = require(WildRush:WaitForChild("Rules"))
local ShopCatalog = require(WildRush:WaitForChild("ShopCatalog"))
local ShopRotation = require(WildRush:WaitForChild("ShopRotation"))
local Skins = require(WildRush:WaitForChild("Skins"))
local Theme = require(WildRush:WaitForChild("Theme"))
local EquipSkinRemote = Remotes:WaitForChild("EquipSkin")
local TouchGesture = require(WildRush:WaitForChild("TouchGesture"))
local RunSummary = require(WildRush:WaitForChild("RunSummary"))
local CameraRig = require(WildRush:WaitForChild("CameraRig"))
local CameraStabilizer = require(WildRush:WaitForChild("CameraStabilizer"))
local HudLayout = require(WildRush:WaitForChild("HudLayout"))
local HubCamera = require(WildRush:WaitForChild("HubCamera"))
local ReviveView = require(WildRush:WaitForChild("ReviveView"))
local HudText = require(WildRush:WaitForChild("HudText"))
-- GuiService : facultatif (insets de l'ecran, menu Roblox) ; absent du banc d'essai
local GuiService = (function()
	local ok, service = pcall(function()
		return game:GetService("GuiService")
	end)
	return ok and service or nil
end)()
local QuestModel = require(script.Parent:WaitForChild("QuestModel"))

-- Environnement (decor et eclairage par biome) : modules facultatifs, jamais bloquants pour le jeu.
local EnvModules = {}
local EnvByName = {}
for _, name in ipairs({ "SceneryClient", "BiomeLighting" }) do
	local okEnv, module = pcall(function()
		return require(script.Parent:WaitForChild(name, 10))
	end)
	if okEnv and module then
		table.insert(EnvModules, module)
		EnvByName[name] = module
		pcall(module.start, player)
	else
		warn("[WildRush] module d'environnement indisponible : " .. name .. " : " .. tostring(module))
	end
end
-- Diagnostic du rendu de course (Output « [RenderDiag] ... ») : facultatif, jamais bloquant.
local RenderDiag = (function()
	local ok, module = pcall(function()
		return require(script.Parent:WaitForChild("RenderDiag", 10))
	end)
	return ok and module or nil
end)()
local function setEnvironment(mode)
	for _, module in ipairs(EnvModules) do
		pcall(module.setMode, mode)
	end
end

-- Habillage seul (palette et police) : aucune regle de jeu ne depend d'ici.
local FONT = (function()
	local ok, font = pcall(function()
		return Enum.Font[Theme.Font]
	end)
	return ok and font or Enum.Font.GothamBold
end)()
local function rgb(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end
local function styleText(obj)
	obj.Font = FONT
	obj.TextStrokeColor3 = rgb(Theme.Palette.Outline)
	obj.TextStrokeTransparency = Theme.TextStrokeTransparency
end

local MoveRemote = Remotes:WaitForChild("Move")
local JumpRemote = Remotes:WaitForChild("Jump")
local TameRemote = Remotes:WaitForChild("Tame")
local UpdateRemote = Remotes:WaitForChild("Update")
local RunRemote = Remotes:WaitForChild("Run")
local GuideRemote = Remotes:WaitForChild("Guide")
local ZooUpgradeRemote = Remotes:WaitForChild("ZooUpgrade")
local ZooCollectRemote = Remotes:WaitForChild("ZooCollect")
local MissionClaimRemote = Remotes:WaitForChild("MissionClaim")
local ProgressRequestRemote = Remotes:WaitForChild("ProgressRequest")
local HubEnterRemote = Remotes:WaitForChild("HubEnter")
local ZoneUnlockRemote = Remotes:WaitForChild("ZoneUnlock")
local ZooActionRemote = Remotes:WaitForChild("ZooAction")
local ZooUI = require(script.Parent:WaitForChild("ZooUI"))
local ShopUI = require(script.Parent:WaitForChild("ShopUI"))
local MapUI = require(script.Parent:WaitForChild("MapUI"))
local MissionsUI = require(script.Parent:WaitForChild("MissionsUI"))
local TutorialUI = require(script.Parent:WaitForChild("TutorialUI"))
local AlbumRemote = Remotes:WaitForChild("Album")
local hubMode, hubCenter = false, nil
local inRun = false -- course en cours (HUD de course) ; faux au bateau et sur l'ecran de fin
local zooEnabled = true -- faux pendant la pause du zoo (cahier de progression)
local FlightFX = require(script.Parent:WaitForChild("FlightFX"))
local fx = FlightFX.new(Players.LocalPlayer)
-- animation procedurale des animaux riggues (cosmetique, local) : une erreur ici ne doit jamais bloquer le client
task.spawn(function()
	local ok, err = pcall(function()
		require(script.Parent:WaitForChild("AnimalAnimator")).start()
	end)
	if not ok then
		warn("AnimalAnimator : " .. tostring(err))
	end
end)
-- cavalier et monture : lissage de la pose repliquee (~20 Hz), selle, balancement, pose assise (RideFX, cosmetique et local).
-- Module facultatif : s'il echoue au chargement, le jeu reste jouable avec la pose brute du serveur.
local rideFX = nil
local rideActive = false -- course en cours (pose cavalier appliquee)
do
	local okRide, RideFXModule = pcall(function()
		return require(script.Parent:WaitForChild("RideFX", 10))
	end)
	if okRide and RideFXModule then
		rideFX = RideFXModule.new(Players.LocalPlayer, {
			IsActive = function()
				return rideActive
			end,
			IsFlying = function()
				return fx.Active == true
			end,
		})
		RunService:BindToRenderStep("WildRushRide", Enum.RenderPriority.Camera.Value - 2, function(dt)
			local okStep, err = pcall(rideFX.Step, rideFX, dt)
			if not okStep then
				rideFX = nil -- une erreur de rendu desactive l'effet, jamais le jeu
				pcall(function()
					RunService:UnbindFromRenderStep("WildRushRide")
				end)
				warn("RideFX : " .. tostring(err))
			end
		end)
	else
		warn("RideFX indisponible : " .. tostring(RideFXModule))
	end
end
local BASE_FOV = CameraRig.BaseFov
local fovTarget = BASE_FOV
-- secousse de camera VOLONTAIRE (canon, colere pleine) : sinusoide amortie courte (CameraStabilizer.shake), jamais aleatoire
local shakeState = CameraStabilizer.new()
local discovery = nil -- { Pos, Until } : ralenti de decouverte en cours (cosmetique ; la course continue cote serveur)
local discoveriesThisSession = 0 -- decouvertes d'especes vues par ce client : la premiere a le ralenti long
local photoMode = false -- prise de photo : vue figee, HUD cache
local mountName = nil -- nom affiche de la monture courante (pour l'album)

-- SONS : identifiants dans GameConfig.Sounds (vides tant que les sons ne sont pas televerses) ; rien ne joue sans id.
local function playSound(name)
	local id = GameConfig.Sounds and GameConfig.Sounds[name]
	if not id or id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxassetid://" .. tostring(id)
	sound.Volume = 0.6
	sound.Parent = SoundService
	Debris:AddItem(sound, 10) -- filet de securite : un son qui ne charge pas ne fuit pas
	sound.Ended:Connect(function()
		sound:Destroy()
	end)
	sound:Play()
end

-- INTERFACE

local gui = Instance.new("ScreenGui")
gui.Name = "WildRushUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = player:WaitForChild("PlayerGui")

local function round(instance, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local function createLabel(name, text, position, size)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Text = text
	label.Position = position
	label.Size = size
	label.BackgroundColor3 = rgb(Theme.Palette.Outline)
	label.BackgroundTransparency = 0.15
	label.TextColor3 = rgb(Theme.Palette.White)
	label.TextScaled = true
	styleText(label)
	label.Parent = gui
	round(label, 12)
	return label
end

local function createButton(name, text, position, size, color)
	local button = Instance.new("TextButton")
	button.Name = name
	button.Text = text
	button.Position = position
	button.Size = size
	button.BackgroundColor3 = color or rgb(Theme.Button.Green)
	button.TextColor3 = rgb(Theme.Palette.White)
	button.TextScaled = true
	styleText(button)
	button.AutoButtonColor = true
	button.Parent = gui
	round(button, 14)
	return button
end

local function createBar(name, position, size, color)
	local back = Instance.new("Frame")
	back.Name = name
	back.Position = position
	back.Size = size
	back.BackgroundColor3 = rgb(Theme.Palette.Outline)
	back.BackgroundTransparency = 0.2
	back.Parent = gui
	round(back, 8)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.new(0, 0, 1, 0)
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Parent = back
	round(fill, 8)
	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.Size = UDim2.new(1, 0, 1, 0)
	text.BackgroundTransparency = 1
	text.TextColor3 = rgb(Theme.Palette.White)
	text.TextScaled = true
	styleText(text)
	text.Text = ""
	text.Parent = back
	return back, fill, text
end

-- HUD minimal (reference mobile) : distance en gros texte blanc a contour sombre, compteurs discrets dessous, sans cadre.
-- Les positions viennent de HudLayout (pixels, sous la barre Roblox) : voir layoutHud plus bas.
local coinsLabel = createLabel("Coins", "PIÈCES : 0", UDim2.new(0, 12, 0, 110), UDim2.new(0, 180, 0, 24))
local distanceLabel = createLabel("Distance", "0m", UDim2.new(0, 12, 0, 60), UDim2.new(0, 200, 0, 50))
local function plainHudText(label, align)
	label.BackgroundTransparency = 1
	label.TextScaled = false
	label.TextXAlignment = align or Enum.TextXAlignment.Left
	label.TextStrokeTransparency = 1
	local corner = label:FindFirstChildOfClass("UICorner")
	if corner then
		corner:Destroy()
	end
	local stroke = Instance.new("UIStroke") -- contour noir de 2 px
	stroke.Color = rgb(Theme.Palette.Outline)
	stroke.Thickness = 2
	stroke.Parent = label
end
plainHudText(coinsLabel)
plainHudText(distanceLabel)
coinsLabel.TextColor3 = Color3.fromRGB(255, 214, 64)
-- gain recent « (+3) » sous le total en course (apparait a chaque gain, quelques secondes, puis s'efface)
local coinsHud = { Value = 0, Token = 0 } -- regroupe le total de pieces et son gain recent (limite de 200 locals)
coinsHud.Label = createLabel("CoinsGain", "", UDim2.new(0, 0, 0, 0), UDim2.new(0, 120, 0, 20))
plainHudText(coinsHud.Label, Enum.TextXAlignment.Right)
coinsHud.Label.TextColor3 = Color3.fromRGB(255, 226, 110)
coinsHud.Label.Visible = false
coinsHud.State = HudText.newGain()
-- en course : total seul, aligne a droite (haut droite) ; au bateau : « PIÈCES : n » a gauche
function coinsHud.Render()
	if inRun then
		coinsLabel.Text = HudText.coins(coinsHud.Value)
		coinsLabel.TextXAlignment = Enum.TextXAlignment.Right
	else
		coinsLabel.Text = "PIÈCES : " .. HudText.coins(coinsHud.Value)
		coinsLabel.TextXAlignment = Enum.TextXAlignment.Left
	end
end
function coinsHud.Hide()
	coinsHud.Token += 1
	coinsHud.Label.Visible = false
end
function coinsHud.Show(text)
	coinsHud.Token += 1
	local token = coinsHud.Token
	coinsHud.Label.Text = text
	coinsHud.Label.TextTransparency = 0
	coinsHud.Label.Visible = true
	local stroke = coinsHud.Label:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Transparency = 0
	end
	task.delay(HudText.GainWindow, function()
		if coinsHud.Token ~= token then
			return
		end
		local info = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(coinsHud.Label, info, { TextTransparency = 1 }):Play()
		if stroke then
			TweenService:Create(stroke, info, { Transparency = 1 }):Play()
		end
		task.delay(0.45, function()
			if coinsHud.Token == token then
				coinsHud.Label.Visible = false
			end
		end)
	end)
end
distanceLabel.Visible = false -- visible seulement en course et sur l'ecran de fin
local animalLabel = createLabel("Animal", "", UDim2.new(0.38, 0, 0.075, 0), UDim2.new(0.24, 0, 0.04, 0))
animalLabel.Visible = false
local mountNameToken = 0
-- Nom de la monture : petit et bref (2,5 s) a chaque changement, jamais en permanence a l'ecran.
local function showMountName(text)
	mountNameToken += 1
	local token = mountNameToken
	animalLabel.Text = text
	animalLabel.Visible = true
	task.delay(2.5, function()
		if mountNameToken == token then
			animalLabel.Visible = false
		end
	end)
end
local messageLabel =
	createLabel("Message", "BIENVENUE DANS WILD RUSH", UDim2.new(0.25, 0, 0.115, 0), UDim2.new(0.5, 0, 0.05, 0))

local angerBar, angerFill, angerText =
	createBar("Anger", UDim2.new(0.7, 0, 0.11, 0), UDim2.new(0.28, 0, 0.035, 0), Color3.fromRGB(80, 190, 80))
angerText.Text = "COLÈRE"
local tameBar, tameFill, tameText =
	createBar("TameBar", UDim2.new(0.3, 0, 0.22, 0), UDim2.new(0.4, 0, 0.04, 0), rgb(Theme.Palette.Pink))
tameBar.Visible = false

local playButton = createButton("Play", "JOUER", UDim2.new(0.35, 0, 0.42, 0), UDim2.new(0.3, 0, 0.13, 0))
local bossButton = createButton(
	"BossButton",
	"BOSS : VERROUILLÉ",
	UDim2.new(0.35, 0, 0.57, 0),
	UDim2.new(0.3, 0, 0.08, 0),
	Color3.fromRGB(90, 90, 90)
)
-- OFFRE DE REVIVE : apparait a chaque defaite (3 revives par course au plus). Deux voies : produit Robux (valide par recu)
-- et seconde chance en PIECES (une par course ; le serveur decide : solde, limites, debit et reapparition ensemble).
-- Presentation comme la reference : panneau violet « Continuer ? », compte a rebours en grand chiffre, deux boutons
-- (revive Robux a gauche, seconde chance en PIECES a droite avec son prix), croix pour refuser. Contenu : ReviveView (pur).
local reviveFrame = Instance.new("Frame")
reviveFrame.Name = "ReviveOffer"
reviveFrame.AnchorPoint = Vector2.new(0.5, 0.5)
reviveFrame.Position = UDim2.new(0.5, 0, 0.62, 0)
reviveFrame.Size = UDim2.new(0, 400, 0, 260)
reviveFrame.BackgroundColor3 = rgb(Theme.Palette.GuidePurple)
reviveFrame.BackgroundTransparency = 0.08
reviveFrame.Visible = false
reviveFrame.ZIndex = 20
reviveFrame.Parent = gui
round(reviveFrame, 16)
do
	local frameStroke = Instance.new("UIStroke")
	frameStroke.Color = rgb(Theme.Palette.Outline)
	frameStroke.Thickness = 3
	frameStroke.Parent = reviveFrame
end
local function reviveText(name, position, size, textColor)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Position = position
	label.Size = size
	label.TextColor3 = textColor or rgb(Theme.Palette.White)
	label.TextScaled = false
	label.TextWrapped = true
	label.TextStrokeTransparency = 1
	label.Font = FONT
	label.ZIndex = 21
	local stroke = Instance.new("UIStroke")
	stroke.Color = rgb(Theme.Palette.Outline)
	stroke.Thickness = 2
	stroke.Parent = label
	label.Parent = reviveFrame
	return label
end
local reviveTitle = reviveText("ReviveTitle", UDim2.new(0.1, 0, 0.02, 0), UDim2.new(0.8, 0, 0.2, 0))
local reviveCount = reviveText("ReviveCount", UDim2.new(0.3, 0, 0.2, 0), UDim2.new(0.4, 0, 0.28, 0))
local reviveSub = reviveText("ReviveSub", UDim2.new(0.05, 0, 0.48, 0), UDim2.new(0.9, 0, 0.1, 0))
local function reviveButton(name, color)
	local b = Instance.new("TextButton")
	b.Name = name
	b.BackgroundColor3 = color
	b.TextColor3 = rgb(Theme.Palette.White)
	b.TextScaled = false
	b.TextYAlignment = Enum.TextYAlignment.Bottom
	b.Font = FONT
	b.AutoButtonColor = true
	b.Active = true
	b.ZIndex = 21
	b.Parent = reviveFrame
	round(b, 12)
	local stroke = Instance.new("UIStroke")
	stroke.Color = rgb(Theme.Palette.Outline)
	stroke.Thickness = 2
	stroke.Parent = b
	local caption = Instance.new("TextLabel")
	caption.Name = "Caption"
	caption.BackgroundTransparency = 1
	caption.Position = UDim2.new(0, 4, 0, 3)
	caption.Size = UDim2.new(1, -8, 0.4, 0)
	caption.TextColor3 = rgb(Theme.Palette.White)
	caption.TextScaled = false
	caption.TextSize = 13
	caption.Font = FONT
	caption.TextWrapped = true
	caption.ZIndex = 22
	caption.Parent = b
	return b, caption
end
local reviveBuy, reviveBuyCaption = reviveButton("ReviveBuy", Color3.fromRGB(150, 95, 215))
local reviveCoins, reviveCoinsCaption = reviveButton("ReviveCoins", Color3.fromRGB(70, 130, 210))
local reviveSkip = Instance.new("TextButton") -- croix rouge dans le coin : refuser
reviveSkip.Name = "ReviveSkip"
reviveSkip.Text = "X"
reviveSkip.AnchorPoint = Vector2.new(0.5, 0.5)
reviveSkip.Position = UDim2.new(1, -8, 0, 8)
reviveSkip.Size = UDim2.new(0, 44, 0, 44)
reviveSkip.BackgroundColor3 = rgb(Theme.Button.Red)
reviveSkip.TextColor3 = rgb(Theme.Palette.White)
reviveSkip.TextScaled = true
reviveSkip.Font = FONT
reviveSkip.Active = true
reviveSkip.ZIndex = 23
reviveSkip.Parent = reviveFrame
round(reviveSkip, 22)
do
	local skipStroke = Instance.new("UIStroke")
	skipStroke.Color = rgb(Theme.Palette.Outline)
	skipStroke.Thickness = 2
	skipStroke.Parent = reviveSkip
end
local reviveProductId, reviveToken = nil, 0
-- fond de jeu assombri (voile) + flou temporaire de la camera pendant l'offre ; animation d'entree du panneau (UIScale)
local reviveFx = {} -- voile, flou, echelle et icones de l'offre (regroupes : limite de 200 locals)
do
	local reviveVeil = Instance.new("Frame")
	reviveVeil.Name = "ReviveVeil"
	reviveVeil.Size = UDim2.new(1, 0, 1, 0)
	reviveVeil.BackgroundColor3 = Color3.fromRGB(20, 14, 34)
	reviveVeil.BackgroundTransparency = 1
	reviveVeil.BorderSizePixel = 0
	reviveVeil.Active = true -- avale les touches : le jeu derriere est fige visuellement
	reviveVeil.Visible = false
	reviveVeil.ZIndex = 19
	reviveVeil.Parent = gui
	local reviveScale = Instance.new("UIScale")
	reviveScale.Parent = reviveFrame
	local reviveBlur = Instance.new("BlurEffect")
	reviveBlur.Name = "WRReviveBlur"
	reviveBlur.Size = 0
	reviveBlur.Enabled = false
	reviveBlur.Parent = game:GetService("Lighting")
	-- icones des deux boutons : disque dore (pieces) et losange vert (Robux) a gauche, sans image ni police speciale
	local function reviveBadge(button, color, round)
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 30)
		pad.Parent = button
		local badge = Instance.new("Frame")
		badge.Name = "Badge"
		badge.AnchorPoint = Vector2.new(0, 0.5)
		badge.Position = UDim2.new(0, -26, 0.62, 0)
		badge.Size = UDim2.fromOffset(20, 20)
		badge.BackgroundColor3 = color
		badge.Rotation = round and 0 or 45
		badge.ZIndex = 22
		badge.Parent = button
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(round and 0.5 or 0, round and 0 or 4)
		corner.Parent = badge
		local stroke = Instance.new("UIStroke")
		stroke.Color = rgb(Theme.Palette.Outline)
		stroke.Thickness = 2
		stroke.Parent = badge
	end
	reviveBadge(reviveCoins, Color3.fromRGB(255, 210, 60), true)
	reviveBadge(reviveBuy, Color3.fromRGB(90, 200, 100), false)
	local blurToken = 0
	function reviveFx.setBackdrop(on)
		blurToken += 1
		local token = blurToken
		local info = TweenInfo.new(on and 0.35 or 0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		if on then
			reviveVeil.Visible = true
			reviveBlur.Enabled = true
			TweenService:Create(reviveVeil, info, { BackgroundTransparency = 0.5 }):Play()
			TweenService:Create(reviveBlur, info, { Size = 16 }):Play()
			reviveScale.Scale = 0.8
			TweenService
				:Create(
					reviveScale,
					TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
					{ Scale = 1 }
				)
				:Play()
		else
			TweenService:Create(reviveVeil, info, { BackgroundTransparency = 1 }):Play()
			TweenService:Create(reviveBlur, info, { Size = 0 }):Play()
			task.delay(0.25, function()
				if blurToken == token then
					reviveVeil.Visible = false
					reviveBlur.Enabled = false
				end
			end)
		end
	end
end

-- Tailles en pixels selon l'ecran (portrait : presque toute la largeur) ; appele aussi a chaque changement de taille.
local function layoutRevive()
	local size = gui.AbsoluteSize
	local view = ReviveView.layout(size.X, size.Y)
	reviveFrame.Size = UDim2.new(0, view.Panel.w, 0, view.Panel.h)
	reviveTitle.TextSize = view.TitleSize
	reviveCount.TextSize = view.CountSize
	reviveSub.TextSize = math.max(12, math.floor(view.Panel.h * 0.06))
	local bh = view.ButtonH
	reviveBuy.Position = UDim2.new(0.04, 0, 1, -(bh + 12))
	reviveBuy.Size = UDim2.new(0.44, 0, 0, bh)
	reviveCoins.Position = UDim2.new(0.52, 0, 1, -(bh + 12))
	reviveCoins.Size = UDim2.new(0.44, 0, 0, bh)
	local label = math.clamp(math.floor(bh * 0.46), 18, 30)
	reviveBuy.TextSize = label
	reviveCoins.TextSize = label
end

local function hideReviveOffer()
	reviveToken += 1
	if reviveFrame.Visible then
		reviveFx.setBackdrop(false)
	end
	reviveFrame.Visible = false
end

local function showReviveOffer(info)
	layoutRevive()
	reviveProductId = info.ProductId
	local deadline = os.clock() + (info.Seconds or 25)
	local function render()
		local view = ReviveView.model(info, ReviveView.remaining(deadline, os.clock()))
		reviveTitle.Text = view.Title
		reviveCount.Text = view.CountText
		reviveCount.TextColor3 = view.Urgent and Color3.fromRGB(255, 120, 100) or rgb(Theme.Palette.White)
		reviveSub.Text = view.Sub
		reviveBuy.Visible = view.Buy.Visible
		reviveBuy.Text = view.Buy.Text
		reviveBuyCaption.Text = view.Buy.Caption
		-- prix en pieces affiche AVANT confirmation ; grise (et refusee par le serveur) si le solde ou les limites l'interdisent
		reviveCoins.Visible = view.Coins.Visible
		reviveCoins.Text = view.Coins.Text .. " PIÈCES"
		reviveCoinsCaption.Text = view.Coins.Caption
		reviveCoins.BackgroundColor3 = view.Coins.Enabled and Color3.fromRGB(205, 150, 40) or Color3.fromRGB(90, 90, 90)
		-- le texte du bouton ne deborde jamais : taille bornee par la largeur du bouton (44 % du panneau)
		local buttonW = reviveFrame.Size.X.Offset * 0.44 - 12 - 30 -- moins le rembourrage de l'icone
		for _, b in ipairs({ reviveBuy, reviveCoins }) do
			local chars = math.max(utf8.len(b.Text) or #b.Text, 1)
			b.TextSize = math.clamp(
				math.floor(buttonW / (chars * 0.62)),
				14,
				math.clamp(math.floor(reviveFrame.Size.Y.Offset * 0.14), 18, 30)
			)
		end
		return view.Count
	end
	render()
	if not reviveFrame.Visible then
		reviveFx.setBackdrop(true)
	end
	reviveFrame.Visible = true
	reviveToken += 1
	local token = reviveToken
	task.spawn(function()
		while reviveToken == token and reviveFrame.Visible do
			if render() <= 0 then
				break
			end
			task.wait(0.25)
		end
	end)
end

reviveBuy.Activated:Connect(function()
	if reviveProductId then
		game:GetService("MarketplaceService")
			:PromptProductPurchase(game:GetService("Players").LocalPlayer, reviveProductId)
	end
end)
reviveCoins.Activated:Connect(function()
	RunRemote:FireServer("ReviveCoins") -- demande seulement : le serveur controle et debite
end)
reviveSkip.Activated:Connect(function()
	hideReviveOffer()
	RunRemote:FireServer("DeclineRevive")
end)

local targetLabel = createLabel("Target", "AUCUNE CIBLE", UDim2.new(0.35, 0, 0.3, 0), UDim2.new(0.3, 0, 0.06, 0))
targetLabel.Visible = false
-- Bandes noires du ralenti de decouverte (haut et bas de l'ecran), cachees hors decouverte.
local letterTop = Instance.new("Frame")
letterTop.Name = "LetterTop"
letterTop.Position = UDim2.new(0, 0, 0, 0)
letterTop.Size = UDim2.new(1, 0, 0.12, 0)
letterTop.BackgroundColor3 = Color3.new(0, 0, 0)
letterTop.BorderSizePixel = 0
letterTop.Visible = false
letterTop.Parent = gui
local letterBottom = Instance.new("Frame")
letterBottom.Name = "LetterBottom"
letterBottom.Position = UDim2.new(0, 0, 0.88, 0)
letterBottom.Size = UDim2.new(1, 0, 0.12, 0)
letterBottom.BackgroundColor3 = Color3.new(0, 0, 0)
letterBottom.BorderSizePixel = 0
letterBottom.Visible = false
letterBottom.Parent = gui
-- Bandeau des couloirs du boss : une case par couloir (gauche a droite), rouge qui clignote = charge a venir.
local laneStrip = Instance.new("Frame")
laneStrip.Name = "LaneStrip"
laneStrip.Position = UDim2.new(0.3, 0, 0.1, 0)
laneStrip.Size = UDim2.new(0.4, 0, 0.07, 0)
laneStrip.BackgroundTransparency = 1
laneStrip.Visible = false
laneStrip.Parent = gui
local laneCells = {}
for i = 1, GameConfig.LaneCount do
	local cell = Instance.new("Frame")
	cell.Name = "Lane" .. i
	cell.Size = UDim2.new(1 / GameConfig.LaneCount - 0.01, 0, 1, 0)
	cell.Position = UDim2.new((i - 1) / GameConfig.LaneCount, 0, 0, 0)
	cell.BackgroundColor3 = Color3.fromRGB(60, 170, 70)
	cell.BorderSizePixel = 0
	cell.Parent = laneStrip
	round(cell, 6)
	laneCells[i] = cell
end
local laneInfo = nil -- { Lanes = ensemble, T0, Time, Charging }
-- Retour a l'etat normal du bandeau : sans cela, les cases restent blanches/rouges apres la charge.
local function clearLanes()
	laneInfo = nil
	laneStrip.Visible = false
	for _, cell in ipairs(laneCells) do
		cell.BackgroundColor3 = Color3.fromRGB(60, 170, 70)
	end
end
-- Ligne d'etat du combat de boss : phase, coeurs du joueur, vie du boss, epreuve de monture demandee.
local bossInfo = createLabel("BossInfo", "", UDim2.new(0.2, 0, 0.17, 0), UDim2.new(0.6, 0, 0.05, 0))
bossInfo.Visible = false
local bossState = { Name = nil, Stage = 0, Stages = 3, Hp = 0, Hearts = 0, Trial = nil }
local function renderBossInfo()
	local hearts = string.rep("♥", math.max(bossState.Hearts, 0))
	local text = string.format(
		"%s  PHASE %d/%d   BOSS %s   TOI %s",
		string.upper(tostring(bossState.Name or "BOSS")),
		bossState.Stage,
		bossState.Stages,
		string.rep("█", math.max(bossState.Hp, 0)),
		hearts
	)
	if bossState.Trial then
		text ..= string.format(
			"   ÉPREUVE %d/%d : MONTE UN ANIMAL %s",
			bossState.Trial.Step or 1,
			bossState.Trial.Steps or 1,
			tostring(bossState.Trial.NeedLabel or bossState.Trial.Need)
		)
	end
	bossInfo.Text = text
	bossInfo.Visible = true
end
local seasonLabel = createLabel("Gems", "SAISON : 0", UDim2.new(0, 12, 0, 134), UDim2.new(0, 180, 0, 24))
plainHudText(seasonLabel)
-- BOUTONS DU BATEAU (retour v76 : « trop de trucs, illisible ») : 5 boutons-icones de meme taille, libelle court sous
-- l'icone, poses en rangee par HudLayout.hub (jamais de chevauchement, >= 44 px). Noms d'instances inchanges.
local hubButtons = {}
do
	local HUB_BUTTON_COLOR = {
		Zoo = rgb(Theme.Button.Green),
		Missions = rgb(Theme.Button.Purple),
		Collection = rgb(Theme.Button.Purple),
		Map = rgb(Theme.Button.Blue),
		Shop = rgb(Theme.Button.Purple),
	}
	for _, def in ipairs(HudLayout.HubButtons) do
		local name = def.Id == "Map" and "MapButton" or (def.Id .. "Button")
		local button =
			createButton(name, def.Icon, UDim2.new(0, 0, 0, 0), UDim2.new(0, 56, 0, 70), HUB_BUTTON_COLOR[def.Id])
		button.TextScaled = false
		button.TextYAlignment = Enum.TextYAlignment.Top
		local caption = Instance.new("TextLabel")
		caption.Name = "Caption"
		caption.Text = def.Label
		caption.BackgroundTransparency = 1
		caption.AnchorPoint = Vector2.new(0.5, 1)
		caption.Position = UDim2.new(0.5, 0, 1, -2)
		caption.Size = UDim2.new(1, -4, 0, 16)
		caption.TextColor3 = rgb(Theme.Palette.White)
		caption.TextScaled = true
		styleText(caption)
		caption.Parent = button
		hubButtons[def.Id] = button
	end
end
local zooButton = hubButtons.Zoo
local missionsButton = hubButtons.Missions
local collectionButton = hubButtons.Collection
local mapButton = hubButtons.Map
local shopButton = hubButtons.Shop

-- Pastille « sauvegarde indisponible » : une ligne discrete en haut, non bloquante (aucun clic capte), sans chevauchement.
local savePill = createLabel("SavePill", HudLayout.SaveUnavailableText, UDim2.new(0, 0, 0, 0), UDim2.new(0, 300, 0, 22))
savePill.BackgroundColor3 = Color3.fromRGB(150, 45, 40)
savePill.BackgroundTransparency = 0.25
savePill.TextScaled = false
savePill.TextWrapped = false
savePill.TextTruncate = Enum.TextTruncate.AtEnd
savePill.Active = false
savePill.Visible = false
-- etat du bateau regroupe (le script principal est proche de la limite de 200 variables locales de Luau)
local hubState = {
	saveFailed = false,
	tutorialHidesMessage = false,
	messageToken = 0,
	layout = nil, -- HudLayout.hub courant
	layoutMountPicker = nil,
	boxes = {}, -- boites des pieces du bateau (HubCamera)
	boxParts = {},
	boxesAt = 0,
	frame = nil, -- cadrage HubCamera retenu
	frameAt = 0,
	faded = nil, -- { [BasePart] = true } : pieces rendues translucides localement
}
-- Scene du zoo hors course (HubZoo) : cavalier cache, animaux qui se promenent, fondu vers la course, diagnostic [HubDiag].
hubState.zoo = (function()
	local ok, module = pcall(function()
		local m = require(script.Parent:WaitForChild("HubZoo", 10))
		m.start(player, RenderDiag)
		return m
	end)
	if not ok then
		warn("[WildRush] HubZoo indisponible : " .. tostring(module))
	end
	return ok and module or nil
end)()
local setHubControls -- defini plus bas (boutons du bateau + JOUER + objectif du boss)
-- Message : au bateau il n'apparait que pour une nouvelle et s'efface au bout de 5 s ; jamais un cadre vide.
messageLabel:GetPropertyChangedSignal("Text"):Connect(function()
	hubState.messageToken += 1
	local token = hubState.messageToken
	messageLabel.Visible = messageLabel.Text ~= "" and not hubState.tutorialHidesMessage
	if hubMode then
		task.delay(5, function()
			if hubState.messageToken == token and hubMode then
				messageLabel.Visible = false
			end
		end)
	end
end)

-- Tutoriel minimal (bulle courte, PASSER, « Bravo ! ») : le serveur valide les etapes ; ici, affichage seulement.
local tutorialUI = TutorialUI.new({
	GuideRemote = GuideRemote,
	OnBravoDone = function()
		HubEnterRemote:FireServer() -- retour au hub normal apres le « Bravo ! »
	end,
	SetMessageVisible = function(visible)
		hubState.tutorialHidesMessage = not visible
		messageLabel.Visible = visible and messageLabel.Text ~= ""
	end,
})

-- Au bateau, la bulle du tutoriel (ancree en bas d'ecran par TutorialUI) recouvrirait la rangee d'icones et JOUER, donc
-- les cibles de ses propres halos : on la pose juste AU-DESSUS de la pile du bas (HudLayout.hub.ControlsTop).
do
	local baseLayout = tutorialUI.Layout
	if type(baseLayout) == "function" then
		tutorialUI.Layout = function(self, ...)
			baseLayout(self, ...)
			local H = hubState.layout
			if not self.running and H and self.strip then
				self.strip.AnchorPoint = Vector2.new(0.5, 1)
				self.strip.Position = UDim2.new(0.5, 0, 0, H.ControlsTop - 6)
			end
		end
	end
end

-- Bouton PHOTO (visible seulement pendant la course) : fige la vue, cache le HUD, flash, rend le HUD.
local photoButton = createButton(
	"PhotoButton",
	"PHOTO",
	UDim2.new(0.02, 0, 0.36, 0),
	UDim2.new(0.09, 0, 0.07, 0),
	rgb(Theme.Button.Red)
)
photoButton.Visible = false

-- Bouton pause « II » (haut a droite). Le serveur n'a pas de pause de course : il ouvre le menu Roblox (la course continue).
local pauseButton = Instance.new("TextButton")
pauseButton.Name = "PauseButton"
pauseButton.Text = "II"
pauseButton.BackgroundTransparency = 1
pauseButton.TextColor3 = rgb(Theme.Palette.White)
pauseButton.TextScaled = true
styleText(pauseButton)
pauseButton.TextStrokeTransparency = 1
pauseButton.Visible = false
pauseButton.Parent = gui
do
	local pauseStroke = Instance.new("UIStroke")
	pauseStroke.Color = rgb(Theme.Palette.Outline)
	pauseStroke.Thickness = 2
	pauseStroke.Parent = pauseButton
end
pauseButton.Activated:Connect(function()
	if GuiService then
		pcall(function()
			GuiService:SetMenuIsOpen(true)
		end)
	end
end)

-- MISE EN PAGE DU HUD : tout est calcule par HudLayout (pixels, sous la barre Roblox), relu quand la taille change.
local function readInsets()
	local top, left, right = 0, 0, 0
	if GuiService then
		pcall(function()
			local topLeft, bottomRight = GuiService:GetGuiInset()
			top, left, right = topLeft.Y, topLeft.X, bottomRight.X
		end)
		pcall(function()
			local safe = GuiService:GetSafeZoneOffsets()
			if type(safe) == "table" then
				top = math.max(top, tonumber(safe.top) or 0)
				left = math.max(left, tonumber(safe.left) or 0)
				right = math.max(right, tonumber(safe.right) or 0)
			end
		end)
	end
	local bottom = 0
	if GuiService then
		-- barre Roblox (nouvelle interface) : hauteur reelle de la zone de ses boutons ; zone sure basse (barre d'accueil)
		pcall(function()
			local bar = GuiService.TopbarInset
			if bar and bar.Max then
				top = math.max(top, bar.Max.Y)
			end
		end)
		pcall(function()
			local _, bottomRight = GuiService:GetGuiInset()
			bottom = math.max(bottom, bottomRight.Y)
		end)
	end
	if top <= 0 then
		top = 58 -- barre Roblox par defaut
	end
	return { top = top, left = left, right = right, bottom = bottom }
end
local hudLayout = nil
local function applyRect(obj, r)
	obj.Position = UDim2.new(0, r.x, 0, r.y)
	obj.Size = UDim2.new(0, r.w, 0, r.h)
end
local function layoutHud()
	local size = gui.AbsoluteSize
	local L = HudLayout.compute(size.X, size.Y, readInsets())
	hudLayout = L
	applyRect(distanceLabel, L.Distance)
	distanceLabel.TextSize = L.DistanceSize
	applyRect(coinsLabel, inRun and L.CoinsTop or L.Coins)
	coinsLabel.TextSize = L.SmallSize
	applyRect(coinsHud.Label, L.CoinsGain)
	coinsHud.Label.TextSize = math.max(12, math.floor(L.SmallSize * 0.9))
	-- en course la place du compteur (a gauche) est libre : la saison monte sous la distance
	applyRect(
		seasonLabel,
		inRun and { x = L.Season.x, y = L.Distance.bottom, w = L.Season.w, h = L.Season.h } or L.Season
	)
	seasonLabel.TextSize = L.SmallSize
	coinsHud.Render()
	applyRect(pauseButton, L.Pause)
	applyRect(angerBar, L.Anger)
	applyRect(photoButton, L.Photo)
	applyRect(messageLabel, L.Message)
	messageLabel.TextWrapped = true
	applyRect(animalLabel, L.Animal)
	applyRect(bossInfo, L.Boss)
	applyRect(laneStrip, L.Lanes)
	-- BATEAU : compteurs, pastille, message, rangee d'icones et pile JOUER (HudLayout.hub, pur ; aucun chevauchement)
	local H = HudLayout.hub(size.X, size.Y, readInsets(), { touch = UserInputService.TouchEnabled == true })
	hubState.layout = H
	if not inRun then
		applyRect(coinsLabel, H.Coins)
		applyRect(seasonLabel, H.Season)
		applyRect(messageLabel, H.Message)
	end
	applyRect(savePill, H.SavePill)
	savePill.TextSize = H.PillTextSize
	for _, def in ipairs(HudLayout.HubButtons) do
		local button = hubButtons[def.Id]
		local r = H.Buttons[def.Id]
		applyRect(button, r)
		button.TextSize = math.floor(H.IconSize * 0.62)
		local caption = button:FindFirstChild("Caption")
		if caption then
			caption.Size = UDim2.new(1, -4, 0, H.LabelSize)
		end
	end
	applyRect(playButton, H.Play)
	applyRect(bossButton, H.BossLine)
	bossButton.TextScaled = false
	bossButton.TextSize = H.BossTextSize
	if hubState.layoutMountPicker then
		hubState.layoutMountPicker(H)
	end
	L.HubControlsTop = H.ControlsTop -- haut de la pile du bas au bateau : la bulle du tutoriel doit rester au-dessus
	tutorialUI:SetHud(L)
	layoutRevive()
end
layoutHud()
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutHud)
-- Flash blanc : ScreenGui separe, pour rester visible pendant que le HUD est cache.
local flashGui = Instance.new("ScreenGui")
flashGui.Name = "WildRushFlash"
flashGui.IgnoreGuiInset = true
flashGui.ResetOnSpawn = false
flashGui.Parent = player:WaitForChild("PlayerGui")
local flash = Instance.new("Frame")
flash.Name = "Flash"
flash.Size = UDim2.new(1, 0, 1, 0)
flash.BackgroundColor3 = Color3.new(1, 1, 1)
flash.BackgroundTransparency = 1
flash.BorderSizePixel = 0
flash.Parent = flashGui

-- Ecran de fin de course : distance, record, caisses, captures, points de saison, objectifs avances, boutons REJOUER / HUB /
-- MONTURE / ZOO. Tout vient du message serveur « RunEnded » (Breakdown reel) et de la vue « Progress » ; les nombres comptent
-- jusqu'a leur valeur finale (RunSummary.COUNT_TIME).
local endScreen = Instance.new("Frame")
endScreen.Name = "EndScreen"
endScreen.Position = UDim2.new(0.15, 0, 0.04, 0)
endScreen.Size = UDim2.new(0.7, 0, 0.9, 0)
endScreen.BackgroundColor3 = rgb(Theme.Palette.Outline)
endScreen.BackgroundTransparency = 0.05
endScreen.Visible = false
endScreen.Parent = gui
round(endScreen, 16)

local function endLabel(name, position, size, color, font)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Position = position
	label.Size = size
	label.BackgroundTransparency = 1
	label.TextColor3 = color or Color3.new(1, 1, 1)
	label.TextScaled = true
	styleText(label)
	label.Font = font or FONT
	label.Parent = endScreen
	return label
end
local endTitle = endLabel("Title", UDim2.new(0.03, 0, 0.01, 0), UDim2.new(0.94, 0, 0.08, 0))
local endDistance = endLabel("Distance", UDim2.new(0.03, 0, 0.09, 0), UDim2.new(0.94, 0, 0.07, 0), nil)
local endCoins =
	endLabel("Coins", UDim2.new(0.03, 0, 0.16, 0), UDim2.new(0.94, 0, 0.07, 0), Color3.fromRGB(255, 215, 90))
local endStats = Instance.new("Frame")
endStats.Name = "Stats"
endStats.Position = UDim2.new(0.05, 0, 0.24, 0)
endStats.Size = UDim2.new(0.9, 0, 0.3, 0)
endStats.BackgroundTransparency = 1
endStats.Parent = endScreen
do
	local rowsLayout = Instance.new("UIListLayout")
	rowsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowsLayout.Parent = endStats
end

local function endButton(name, x, color)
	local button = Instance.new("TextButton")
	button.Name = name
	button.Position = UDim2.new(x, 0, 0.89, 0)
	button.Size = UDim2.new(0.225, 0, 0.09, 0)
	button.BackgroundColor3 = color
	button.TextColor3 = Color3.new(1, 1, 1)
	button.TextScaled = true
	styleText(button)
	button.Parent = endScreen
	round(button, 12)
	return button
end
local endRetry = endButton("EndRetry", 0.02, rgb(Theme.Button.Blue))
endRetry.Text = "REJOUER"
local endHub = endButton("EndHub", 0.265, rgb(Theme.Button.Green))
endHub.Text = "HUB"
local endMount = endButton("EndMount", 0.51, rgb(Theme.Button.Blue))
endMount.Text = "MONTURE"
local endZoo = endButton("EndZoo", 0.755, rgb(Theme.Button.Green))
endRetry.Activated:Connect(function()
	RunRemote:FireServer()
end)

local questShown = false
local questBoard = Instance.new("Frame")
questBoard.Name = "QuestBoard"
questBoard.Position = UDim2.new(0.05, 0, 0.55, 0)
questBoard.Size = UDim2.new(0.9, 0, 0.32, 0)
questBoard.BackgroundColor3 = rgb(Theme.Palette.Outline)
questBoard.BackgroundTransparency = 0
questBoard.Visible = false
questBoard.Parent = endScreen
round(questBoard, 14)

-- PANNEAU ZOO / MISSIONS (donnees fournies par le serveur : le client n'envoie que des identifiants)
local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.Position = UDim2.new(0.2, 0, 0.12, 0)
panel.Size = UDim2.new(0.6, 0, 0.76, 0)
panel.BackgroundColor3 = rgb(Theme.Palette.Outline)
panel.BackgroundTransparency = 0.05
panel.Visible = false
panel.Parent = gui
round(panel, 16)
local panelTitle = Instance.new("TextLabel")
panelTitle.Name = "Title"
panelTitle.Size = UDim2.new(0.7, 0, 0.1, 0)
panelTitle.Position = UDim2.new(0.03, 0, 0.01, 0)
panelTitle.BackgroundTransparency = 1
panelTitle.TextColor3 = rgb(Theme.Palette.White)
panelTitle.TextScaled = true
styleText(panelTitle)
panelTitle.TextXAlignment = Enum.TextXAlignment.Left
panelTitle.Parent = panel
local closeButton = Instance.new("TextButton")
closeButton.Name = "Close"
closeButton.Text = "X"
closeButton.Size = UDim2.new(0.08, 0, 0.09, 0)
closeButton.Position = UDim2.new(0.9, 0, 0.01, 0)
closeButton.BackgroundColor3 = rgb(Theme.Button.Red)
closeButton.TextColor3 = Color3.new(1, 1, 1)
closeButton.TextScaled = true
styleText(closeButton)
closeButton.Parent = panel
round(closeButton, 10)
local list = Instance.new("ScrollingFrame")
list.Name = "List"
list.Position = UDim2.new(0.02, 0, 0.12, 0)
list.Size = UDim2.new(0.96, 0, 0.86, 0)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 8
list.CanvasSize = UDim2.new(0, 0, 0, 0)
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.Parent = panel
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 8)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = list

local lastProgress = nil
-- ecran de fin : Before = vue Progress au depart, Ended = message RunEnded, Summary = RunSummary.build, Anim = debut du compte
local endState = { Before = nil, PrevBest = nil, Ended = nil, Summary = nil, Anim = nil }

-- CHOIX DE LA MONTURE avant le canon : petit selecteur au-dessus de JOUER (variantes possedees). Le serveur revalide.
local StartMountRemote = Remotes:WaitForChild("StartMount")
local mountPicker = Instance.new("Frame")
mountPicker.Name = "MountPicker"
mountPicker.Position = UDim2.new(0.3, 0, 0.345, 0)
mountPicker.Size = UDim2.new(0.4, 0, 0.065, 0)
mountPicker.BackgroundTransparency = 1
mountPicker.Visible = false
mountPicker.Parent = gui
local mountPrev =
	createButton("MountPrev", "◀", UDim2.new(0, 0, 0, 0), UDim2.new(0.14, 0, 1, 0), rgb(Theme.Button.Blue))
local mountNext =
	createButton("MountNext", "▶", UDim2.new(0.86, 0, 0, 0), UDim2.new(0.14, 0, 1, 0), rgb(Theme.Button.Blue))
local mountPickLabel = createLabel("MountPick", "MONTURE", UDim2.new(0.16, 0, 0, 0), UDim2.new(0.68, 0, 1, 0))
for _, obj in ipairs({ mountPrev, mountNext, mountPickLabel }) do
	obj.Parent = mountPicker
end
-- pose du selecteur (au-dessus de JOUER) : fleches carrees de 44 px au moins, nom de la monture entre les deux
hubState.layoutMountPicker = function(H)
	local r = H.MountPicker
	applyRect(mountPicker, r)
	local arrow = math.max(r.h, HudLayout.MinTouch)
	mountPrev.Position = UDim2.new(0, 0, 0, 0)
	mountPrev.Size = UDim2.new(0, arrow, 1, 0)
	mountNext.Position = UDim2.new(1, -arrow, 0, 0)
	mountNext.Size = UDim2.new(0, arrow, 1, 0)
	mountPickLabel.Position = UDim2.new(0, arrow + 4, 0, 0)
	mountPickLabel.Size = UDim2.new(1, -2 * (arrow + 4), 1, 0)
end
if hubState.layout then
	hubState.layoutMountPicker(hubState.layout)
end

local function ownedMounts()
	local list = {}
	for _, id in ipairs(lastProgress and lastProgress.Variants or {}) do
		local v = Variants.ById[id]
		if v and AnimalConfig.Animals[v.Species] then
			table.insert(list, v)
		end
	end
	table.sort(list, function(a, b)
		if a.Species ~= b.Species then
			return a.Species < b.Species
		end
		return a.Id < b.Id
	end)
	return list
end

local function currentMountIndex(list)
	local wanted = lastProgress and lastProgress.StartMount
	if type(wanted) ~= "string" or wanted == "" then
		wanted = Variants.baseId(AnimalConfig.StartingAnimal)
	end
	for i, v in ipairs(list) do
		if v.Id == wanted then
			return i
		end
	end
	return 1
end

local function updateMountPicker()
	local list = ownedMounts()
	local v = list[currentMountIndex(list)]
	if v then
		local cfg = AnimalConfig.Animals[v.Species]
		mountPickLabel.Text = string.upper(cfg.DisplayName or v.Species)
			.. (v.Key ~= "Base" and (" · " .. string.upper(v.Name)) or "")
	end
	mountPrev.Visible, mountNext.Visible = #list > 1, #list > 1
end

local function stepMount(delta)
	local list = ownedMounts()
	if #list < 2 or not lastProgress then
		return
	end
	local i = (currentMountIndex(list) - 1 + delta) % #list + 1
	lastProgress.StartMount = list[i].Id -- affichage immediat ; le serveur valide et renvoie la progression
	StartMountRemote:FireServer(list[i].Id)
	updateMountPicker()
end
mountPrev.Activated:Connect(function()
	stepMount(-1)
end)
mountNext.Activated:Connect(function()
	stepMount(1)
end)
playButton:GetPropertyChangedSignal("Visible"):Connect(function()
	mountPicker.Visible = playButton.Visible
end)
-- Zoo evolutif : l'interface n'affiche que la vue du serveur (ZooView) et n'envoie que des intentions (ZooAction).
local zooUI = ZooUI.new(gui, ZooActionRemote, function()
	return lastProgress and lastProgress.Coins or 0
end)
local panelMode = nil -- "zoo" | "missions" | "collection" | "map" | "shop" | nil
local shopCategory = 1
local skinSpeciesIndex = 1 -- espece choisie (dans l'ile choisie) pour l'equipement des skins
local skinIslandIndex = 1 -- zone choisie (GameConfig.Zones puis GameConfig.DormantZones)
local armedShop = nil -- produit en attente de confirmation (au-dessus de 100 R$)

-- Carte de l'ile : nœuds reliés par un chemin vertical (etat : done / current / locked).
local STATE_COLOR = {
	done = Color3.fromRGB(60, 140, 80),
	current = Color3.fromRGB(225, 185, 45),
	locked = Color3.fromRGB(85, 85, 85),
}
local KIND_NAME = {
	Explorations = "Explorations",
	SpeciesDiscovered = "Espèces rencontrées",
	SpeciesCaptured = "Espèces capturées",
	VariantsDiscovered = "Variétés",
	CoinsEarned = "Pièces gagnées",
	BossDefeated = "Boss",
	RunDistinctAnimals = "Animaux montés (1 partie)",
	RunDistinctSpecies = "Espèces (1 partie)",
	RunDistance = "Distance",
	RunSwaps = "Changements de monture",
	RunSurvival = "Survie",
	CleanRuns = "Sans seconde chance",
	HabitatsAtLevel = "Habitats",
	IslandSpecies = "Espèces de l'île",
	Captures = "Captures",
	Species = "Espèces",
	Rides = "Chevauchées",
	Boss = "Boss",
}
-- Progression : « n/cible », ou « n (seuil à venir) » tant que le seuil du niveau n'est pas donné.
local function progText(o)
	if o.Target then
		return string.format("%d/%d", o.Have, o.Target)
	end
	return string.format("%d (seuil à venir)", o.Have)
end
local function starText(n)
	return string.rep("★", n) .. string.rep("☆", 3 - n)
end

-- Ecrans dedies (modules MapUI et MissionsUI) : la carte (trajet jaune, checklist) et le bloc-notes des missions.
local closePanel -- defini plus bas (les ecrans l'appellent via leurs boutons Retour / croix)
-- Seuil par exploration (lot 4) : « Distance ≥ 1500 m », « Survie ≥ 45 s », « Animaux montés (1 partie) ≥ 6 »…
local KIND_UNIT = { RunDistance = " m", RunSurvival = " s" }
local function formatObjective(o)
	local name = KIND_NAME[o.Kind] or o.Kind
	if o.Min and o.Min > 0 and o.Kind ~= "CleanRuns" then
		if o.Kind == "HabitatsAtLevel" then
			name = string.format("%s niv. %d", name, o.Min)
		else
			name = string.format("%s ≥ %d%s", name, o.Min, KIND_UNIT[o.Kind] or "")
		end
	end
	return string.format("%s %s %s", name, starText(o.Stars or 0), progText(o))
end
local mapUI = MapUI.new(gui, {
	formatObjective = formatObjective,
	onClose = function()
		closePanel()
	end,
	onPlay = function()
		closePanel()
		RunRemote:FireServer()
	end,
})
local missionsUI = MissionsUI.new(gui, {
	onClaim = function(id)
		MissionClaimRemote:FireServer(id)
	end,
	onRefresh = function()
		ProgressRequestRemote:FireServer()
	end,
	onClose = function()
		closePanel()
	end,
	getCoins = function()
		return lastProgress and lastProgress.Coins or 0
	end,
})

-- Panneau de quetes : objectifs du niveau courant avec leurs etoiles (fin de course).
local function renderQuests()
	for _, child in ipairs(questBoard:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	questBoard.Visible = questShown and lastProgress ~= nil and lastProgress.Level ~= nil
	local level = lastProgress and lastProgress.Level
	if not level then
		return
	end
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(0.94, 0, 0.2, 0)
	title.Position = UDim2.new(0.03, 0, 0.03, 0)
	title.BackgroundTransparency = 1
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextScaled = true
	styleText(title)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = QuestModel.title(level, GameConfig.ZoneNames)
	if endState.Summary and endState.Summary.LevelUp then
		title.Text = "NIVEAU SUIVANT DÉBLOQUÉ !  " .. title.Text
	end
	title.Parent = questBoard
	local gains = {}
	for _, g in ipairs(endState.Summary and endState.Summary.Objectives or {}) do
		gains[g.Kind] = g.Gain
	end
	-- liste defilante : quel que soit le nombre d'objectifs (jusqu'a 9 en Jungle), chaque ligne garde une hauteur lisible
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "QuestList"
	scroll.Position = UDim2.new(0.03, 0, 0.25, 0)
	scroll.Size = UDim2.new(0.94, 0, 0.72, 0)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 8
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = questBoard
	local rows = Instance.new("UIListLayout")
	rows.Padding = UDim.new(0, 4)
	rows.SortOrder = Enum.SortOrder.LayoutOrder
	rows.Parent = scroll
	for i, o in ipairs(level.Objectives) do
		local line = Instance.new("TextLabel")
		line.LayoutOrder = i
		line.Size = UDim2.new(1, -12, 0, 34)
		line.BackgroundTransparency = 1
		line.TextColor3 = o.Done and Color3.fromRGB(120, 220, 130) or Color3.fromRGB(230, 230, 230)
		if gains[o.Kind] and gains[o.Kind] > 0 then
			line.TextColor3 = Color3.fromRGB(255, 215, 90) -- objectif qui a avance pendant cette course
		end
		line.TextScaled = true
		styleText(line)
		line.TextXAlignment = Enum.TextXAlignment.Left
		line.Text = string.format("%s   %s   %s", KIND_NAME[o.Kind] or o.Kind, starText(o.Stars or 0), progText(o))
		if gains[o.Kind] and gains[o.Kind] > 0 then
			line.Text ..= string.format("   ▲ +%d", gains[o.Kind])
		end
		local limit = Instance.new("UITextSizeConstraint")
		limit.MinTextSize = 14
		limit.MaxTextSize = 24
		limit.Parent = line
		line.Parent = scroll
	end
end

-- Lignes de l'ecran de fin (RunSummary.rows) : etiquettes creees une fois, textes mis a jour pendant le compte.
local END_COLORS = {
	White = Color3.fromRGB(255, 255, 255),
	Gold = Color3.fromRGB(255, 215, 90),
	Green = Color3.fromRGB(120, 220, 130),
}
local endRowLabels = {}
local function renderEndRows(t)
	local summary = endState.Summary
	if not summary then
		return
	end
	local rows = RunSummary.rows(summary, t)
	if #endRowLabels ~= #rows then
		for _, child in ipairs(endStats:GetChildren()) do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		endRowLabels = {}
		for i = 1, #rows do
			local row = Instance.new("Frame")
			row.Name = "Row" .. i
			row.LayoutOrder = i
			row.Size = UDim2.new(1, 0, 0.12, 0)
			row.BackgroundTransparency = 1
			row.Parent = endStats
			local name = Instance.new("TextLabel")
			name.Name = "Label"
			name.Size = UDim2.new(0.6, 0, 1, 0)
			name.BackgroundTransparency = 1
			name.TextScaled = true
			name.TextXAlignment = Enum.TextXAlignment.Left
			styleText(name)
			name.Parent = row
			local value = Instance.new("TextLabel")
			value.Name = "Value"
			value.Position = UDim2.new(0.6, 0, 0, 0)
			value.Size = UDim2.new(0.4, 0, 1, 0)
			value.BackgroundTransparency = 1
			value.TextScaled = true
			value.TextXAlignment = Enum.TextXAlignment.Right
			styleText(value)
			value.Parent = row
			endRowLabels[i] = { Label = name, Value = value }
		end
	end
	for i, row in ipairs(rows) do
		local color = END_COLORS[row.Color] or END_COLORS.White
		local labels = endRowLabels[i]
		labels.Label.Text, labels.Label.TextColor3 = row.Label, color
		labels.Value.Text, labels.Value.TextColor3 = row.Value, color
	end
end

-- Construit le resume depuis RunEnded + les vues Progress (avant / apres) et l'affiche ; rappele quand « Progress » arrive.
local function refreshEndSummary()
	local ended = endState.Ended
	if not ended then
		return
	end
	endState.Summary = RunSummary.build(ended, endState.Before, lastProgress, endState.PrevBest)
	local summary = endState.Summary
	endTitle.Text = summary.Title
	endDistance.Text = string.format(
		"DISTANCE : %d m   %s : %d m",
		summary.Distance,
		summary.NewRecord and "NOUVEAU RECORD" or "RECORD",
		summary.Best
	)
	endCoins.Text = string.format("+%d PIÈCES   (TOTAL %d)", summary.Total, summary.Wallet)
	endDistance.TextColor3 = summary.NewRecord and END_COLORS.Gold or END_COLORS.White
	local t = 1
	if endState.Anim then
		t = math.clamp((os.clock() - endState.Anim) / RunSummary.COUNT_TIME, 0, 1)
	end
	renderEndRows(t)
end

-- Compte a rebours des chiffres : mis a jour a chaque image tant que l'ecran de fin s'anime.
RunService.Heartbeat:Connect(function()
	if endState.Anim and endState.Summary and endScreen.Visible then
		local t = (os.clock() - endState.Anim) / RunSummary.COUNT_TIME
		renderEndRows(math.clamp(t, 0, 1))
		if t >= 1 then
			endState.Anim = nil
		end
	end
end)

local STATE_TEXT = { done = "FINI", current = "EN COURS", locked = "VERROUILLÉ" }

local function clearList()
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function addRow(order, text, buttonText, onClick, enabled)
	local row = Instance.new("Frame")
	row.Name = "Row" .. order
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -12, 0, 56)
	row.BackgroundColor3 = Color3.fromRGB(45, 52, 45)
	row.Parent = list
	round(row, 10)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(0.68, 0, 1, 0)
	label.Position = UDim2.new(0.02, 0, 0, 0)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.TextWrapped = true
	styleText(label)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = text
	label.Parent = row
	if buttonText then
		local button = Instance.new("TextButton")
		button.Size = UDim2.new(0.28, 0, 0.8, 0)
		button.Position = UDim2.new(0.71, 0, 0.1, 0)
		button.Text = buttonText
		button.TextScaled = true
		styleText(button)
		button.TextColor3 = Color3.new(1, 1, 1)
		button.BackgroundColor3 = enabled and Color3.fromRGB(45, 125, 190) or Color3.fromRGB(80, 80, 80)
		button.AutoButtonColor = enabled
		button.Parent = row
		round(button, 8)
		if enabled then
			button.Activated:Connect(onClick)
		end
	end
end

local function addNode(order, node)
	local row = Instance.new("Frame")
	row.Name = "Node" .. node.Id
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -12, 0, 72)
	row.BackgroundColor3 = Color3.fromRGB(45, 52, 45)
	row.Parent = list
	round(row, 10)
	local badge = Instance.new("TextLabel")
	badge.Size = UDim2.new(0.12, 0, 0.7, 0)
	badge.Position = UDim2.new(0.02, 0, 0.15, 0)
	badge.BackgroundColor3 = STATE_COLOR[node.State] or STATE_COLOR.locked
	badge.TextColor3 = Color3.new(1, 1, 1)
	badge.Text = tostring(node.Id)
	badge.TextScaled = true
	styleText(badge)
	badge.Parent = row
	round(badge, 30)
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(0.84, 0, 0.45, 0)
	title.Position = UDim2.new(0.16, 0, 0.05, 0)
	title.BackgroundTransparency = 1
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextScaled = true
	styleText(title)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = string.format("%s  [%s]", node.Name, STATE_TEXT[node.State] or "")
	title.Parent = row
	local parts = {}
	for _, o in ipairs(node.Objectives or {}) do
		table.insert(parts, string.format("%s %s %s", KIND_NAME[o.Kind] or o.Kind, starText(o.Stars or 0), progText(o)))
	end
	local goals = Instance.new("TextLabel")
	goals.Size = UDim2.new(0.84, 0, 0.4, 0)
	goals.Position = UDim2.new(0.16, 0, 0.52, 0)
	goals.BackgroundTransparency = 1
	goals.TextColor3 = Color3.fromRGB(210, 215, 210)
	goals.TextScaled = true
	styleText(goals)
	goals.TextXAlignment = Enum.TextXAlignment.Left
	goals.Text = table.concat(parts, "   ")
	goals.Parent = row
end

local function addLink(order)
	local holder = Instance.new("Frame")
	holder.Name = "Link" .. order
	holder.LayoutOrder = order
	holder.Size = UDim2.new(1, -12, 0, 14)
	holder.BackgroundTransparency = 1
	holder.Parent = list
	local line = Instance.new("Frame")
	line.Size = UDim2.new(0, 6, 1, 0)
	line.Position = UDim2.new(0.09, -3, 0, 0)
	line.BackgroundColor3 = Color3.fromRGB(120, 120, 120)
	line.BorderSizePixel = 0
	line.Parent = holder
end

local function renderPanel()
	clearList()
	-- carte et missions ont leur propre ecran ; la liste du panneau ne sert qu'au repli (carte sans etape connue) et aux autres modes
	local mapShown = mapUI:Render(panelMode == "map", lastProgress)
	if panelMode == "missions" then
		missionsUI:Open(lastProgress)
	else
		missionsUI:Close()
	end
	panel.Visible = panelMode ~= nil and not mapShown and panelMode ~= "missions"
	if not panelMode then
		return
	end
	if not lastProgress then
		panelTitle.Text = "CHARGEMENT…"
		return
	end
	if panelMode == "zoo" then
		panelTitle.Text = "MON ZOO"
		if lastProgress.Zones then
			addRow(
				199,
				string.format(
					"BATEAU : rang %d, %d améliorations d'habitats",
					lastProgress.Tier or 1,
					lastProgress.Upgrades or 0
				)
			)
			for i, zone in ipairs(lastProgress.Zones) do
				local text = string.format("%s  (%d pièces, %d améliorations)", zone.Name, zone.Cost, zone.Need)
				if zone.Unlocked then
					addRow(200 + i, text .. "  ✔")
				elseif zone.CanUnlock then
					addRow(200 + i, text, "OUVRIR", function()
						ZoneUnlockRemote:FireServer(zone.Id)
					end, true)
				elseif zone.Soon then
					addRow(200 + i, zone.Name .. "  " .. tostring(zone.Label)) -- « bientôt » : ni coût ni achat
				else
					-- le serveur donne la raison ; « objectifs de l'île non terminés : <île> » quand l'île n'est pas finie
					addRow(200 + i, text .. "  " .. tostring(zone.Label))
				end
			end
		end
		addRow(-1, "ZOO ÉVOLUTIF : visiteurs, habitats, construction, boutique, calendrier", "OUVRIR", function()
			panelMode = nil
			panel.Visible = false
			zooUI:Open()
		end, true)
		local total, names = 0, {}
		for species, habitat in pairs(lastProgress.Zoo) do
			total += habitat.Pending
			table.insert(names, species)
		end
		table.sort(names)
		addRow(0, string.format("Revenu en attente : %d pièces", total), "ENCAISSER", function()
			ZooCollectRemote:FireServer()
		end, total > 0)
		for i, species in ipairs(names) do
			local habitat = lastProgress.Zoo[species]
			local info = AnimalConfig.Animals[species]
			local text = string.format(
				"%s   niv. %d   +%d/min",
				info and info.DisplayName or species,
				habitat.Level,
				habitat.Income
			)
			if habitat.NextCost then
				addRow(i, text, "NIV+ " .. habitat.NextCost, function()
					ZooUpgradeRemote:FireServer(species)
				end, lastProgress.Coins >= habitat.NextCost)
			else
				addRow(i, text .. "   (MAX)")
			end
		end
	elseif panelMode == "shop" then
		panelTitle.Text = "BOUTIQUE : " .. string.upper(ShopCatalog.Categories[shopCategory])
		for i, name in ipairs(ShopCatalog.Categories) do
			addRow(i, name .. (i == shopCategory and "  ◀" or ""), "VOIR", function()
				shopCategory = i
				renderPanel()
			end, true)
		end
		local row = #ShopCatalog.Categories
		-- offres du jour : rotation 24 h, identique pour tous les joueurs ce jour-la
		local owned = {}
		for _, key in ipairs(lastProgress.OwnedPasses or {}) do
			owned[key] = true
		end
		local function onSaleProducts()
			local list = {}
			for _, q in ipairs(ShopCatalog.Products) do
				if ShopCatalog.onSale(q) then
					table.insert(list, q)
				end
			end
			return list
		end
		local nowSec = os.time()
		local dayKey = ShopRotation.dayKey(nowSec)
		local hoursLeft = math.ceil((ShopRotation.PERIOD - (nowSec % ShopRotation.PERIOD)) / 3600)
		row += 1
		addRow(row, "OFFRES DU JOUR (renouvellement dans " .. hoursLeft .. " h)")
		for _, offer in ipairs(ShopRotation.pick(onSaleProducts(), dayKey, 3)) do
			row += 1
			addRow(row, offer.Name .. "  " .. tostring(offer.PriceHint or "—") .. " R$", "VOIR", function()
				shopCategory = table.find(ShopCatalog.Categories, ShopCatalog.categoryOf(offer)) or shopCategory
				renderPanel()
			end, true)
		end
		for _, p in ipairs(ShopCatalog.Products) do
			if ShopCatalog.categoryOf(p) == ShopCatalog.Categories[shopCategory] then
				row += 1
				local price = p.PriceHint and (tostring(p.PriceHint) .. " R$") or "—"
				local ownedSkins = lastProgress and lastProgress.Skins or {}
				local alreadyOwned = p.Kind == "GamePass" and owned[p.Key] == true
				if not alreadyOwned and p.Grant ~= nil and p.Grant.Skins ~= nil then
					alreadyOwned = true
					for _, id in ipairs(p.Grant.Skins) do
						if not Skins.owns(ownedSkins, id) then
							alreadyOwned = false
						end
					end
				end
				local buttonText = alreadyOwned and "POSSÉDÉ"
					or (ShopCatalog.onSale(p) and "ACHETER" or (p.Sale == false and "INDISPONIBLE" or "BIENTÔT"))
				addRow(
					row,
					p.Name
						.. "  "
						.. price
						.. (alreadyOwned and "  ✔ POSSÉDÉ" or "")
						.. (p.Perks and ("  · " .. table.concat(p.Perks, ", ")) or ""),
					buttonText,
					function()
						-- Confirmation obligatoire au-dessus de 100 R$ : second clic.
						if ShopCatalog.needsConfirm(p) and armedShop ~= p.Key then
							armedShop = p.Key
							messageLabel.Text = "CONFIRMER L'ACHAT ("
								.. tostring(p.PriceHint)
								.. " R$) : CLIQUER À NOUVEAU"
							return
						end
						armedShop = nil
						-- Achat : uniquement si la boutique est ouverte (ForSale) et le produit branche.
						local okMarket, MarketplaceService = pcall(function()
							return game:GetService("MarketplaceService")
						end)
						if okMarket and p.Id then
							local player = game:GetService("Players").LocalPlayer
							if p.Kind == "GamePass" then
								MarketplaceService:PromptGamePassPurchase(player, p.Id)
							else
								MarketplaceService:PromptProductPurchase(player, p.Id)
							end
						end
					end,
					ShopCatalog.onSale(p) and not alreadyOwned
				)
			end
		end
		if ShopCatalog.Categories[shopCategory] == "Animaux et skins" then
			-- Equipement : espece au choix, puis un bouton par skin possede et compatible.
			-- navigation par ile (sinon la liste cycle sur les 31 especes) puis par espece de l'ile
			-- zones de course actives puis regions en sommeil : les especes deja capturees y restent equipables
			local islands = table.clone(GameConfig.Zones)
			for _, zone in ipairs(GameConfig.DormantZones or {}) do
				table.insert(islands, zone)
			end
			skinIslandIndex = math.clamp(skinIslandIndex, 1, #islands)
			local island = islands[skinIslandIndex]
			local speciesList = QuestModel.speciesOfIsland(Variants.Species, AnimalConfig.Animals, island)
			if #speciesList == 0 then
				speciesList = Variants.Species
			end
			skinSpeciesIndex = math.clamp(skinSpeciesIndex, 1, #speciesList)
			local species = speciesList[skinSpeciesIndex]
			row += 1
			addRow(row, "ÎLE : " .. QuestModel.upper(GameConfig.ZoneNames[island] or island), "ÎLE SUIV.", function()
				skinIslandIndex = skinIslandIndex % #islands + 1
				skinSpeciesIndex = 1
				renderPanel()
			end, true)
			row += 1
			local speciesInfo = AnimalConfig.Animals[species]
			addRow(row, "ÉQUIPER SUR : " .. (speciesInfo and speciesInfo.DisplayName or species), "CHANGER", function()
				skinSpeciesIndex = skinSpeciesIndex % #speciesList + 1
				renderPanel()
			end, true)
			local ownedSkins = lastProgress and lastProgress.Skins or {}
			local equipped = lastProgress and lastProgress.EquippedSkins or {}
			for _, skin in ipairs(Skins.List) do
				if Skins.canEquip(ownedSkins, species, skin.Id) then
					row += 1
					local isOn = equipped[species] == skin.Id
					addRow(
						row,
						skin.Name .. (isOn and "  ◀ ÉQUIPÉ" or ""),
						isOn and "RETIRER" or "ÉQUIPER",
						function()
							EquipSkinRemote:FireServer(species, (not isOn) and skin.Id or nil)
						end,
						true
					)
				end
			end
		end
	elseif panelMode == "collection" then
		local owned = {}
		for _, id in ipairs(lastProgress.Variants or {}) do
			owned[id] = true
		end
		local have, total = 0, 0
		for _, species in ipairs(Variants.Species) do
			local ownedCount, count = Variants.ownedCount(lastProgress.Variants, species)
			have += ownedCount
			total += count
		end
		panelTitle.Text = string.format("COLLECTION  %d/%d", have, total)
		local row = 1
		-- album : photos sauvegardees (serveur), les plus recentes d'abord ; remplacer = la plus recente par la monture actuelle
		local album = lastProgress.Album or {}
		addRow(row, string.format("ALBUM PHOTOS : %d/50", #album))
		row += 1
		addRow(row, "REMPLACER LA PLUS RÉCENTE PAR LA MONTURE ACTUELLE", "REMPL.", function()
			AlbumRemote:FireServer("Replace", #album)
		end, #album > 0) -- le serveur refuse si aucune course n'est en cours
		for i = #album, math.max(1, #album - 4), -1 do
			row += 1
			local e = album[i]
			addRow(
				row,
				string.format("PHOTO : %s  (%d m)", string.upper(e.Species), e.Distance or 0),
				"SUPPR.",
				function()
					AlbumRemote:FireServer("Delete", i)
				end,
				true
			)
		end
		for _, species in ipairs(Variants.Species) do
			local ownedCount, count = Variants.ownedCount(lastProgress.Variants, species)
			local info = AnimalConfig.Animals[species]
			row += 1
			addRow(row, string.format("— %s : %d/%d —", string.upper(info.DisplayName), ownedCount, count))
			for _, variant in ipairs(Variants.List[species]) do
				row += 1
				local rarityName = GameConfig.Variants.RarityNames[variant.Rarity]
				if owned[variant.Id] then
					addRow(row, string.format("%s  [%s]  ✔", variant.Name, rarityName))
				else
					addRow(row, string.format("???  [%s]", rarityName))
				end
			end
		end
	elseif panelMode == "map" then
		panelTitle.Text = "CARTE : " .. QuestModel.islandName(lastProgress.Island, GameConfig.ZoneNames)
		if not mapShown then
			for i, node in ipairs(lastProgress.Map or {}) do
				if i > 1 then
					addLink(i * 2 - 1)
				end
				addNode(i * 2, node)
			end
		end
	end
end

local function openPanel(mode)
	panelMode = mode
	renderPanel()
	ProgressRequestRemote:FireServer()
end

closePanel = function()
	panelMode = nil
	panel.Visible = false
	mapUI:Hide()
	missionsUI:Close()
end
zooButton.Activated:Connect(function()
	HubEnterRemote:FireServer()
	openPanel("zoo")
end)
endHub.Activated:Connect(function()
	endScreen.Visible = false
	HubEnterRemote:FireServer()
end)
endMount.Activated:Connect(function()
	-- le selecteur de monture (MountPicker) est visible avec le bouton JOUER : on degage l'ecran de fin pour le montrer
	endScreen.Visible = false
	setHubControls(true)
	messageLabel.Text = "CHOISIS TA MONTURE ◀ ▶ PUIS REJOUER"
end)
endZoo.Activated:Connect(function()
	if zooEnabled then
		endScreen.Visible = false
		HubEnterRemote:FireServer()
		openPanel("zoo")
	end
end)
-- Boutique 3D (ShopUI) ; l'ancien panneau "shop" reste utilise pour l'equipement des skins.
local shopUI = ShopUI.new(gui, {
	getProgress = function()
		return lastProgress
	end,
	requestProgress = function()
		ProgressRequestRemote:FireServer()
	end,
	onEquip = function()
		openPanel("shop")
	end,
})
shopButton.Activated:Connect(function()
	shopUI:Open()
end)
missionsButton.Activated:Connect(function()
	openPanel("missions")
end)
mapButton.Activated:Connect(function()
	openPanel("map")
end)
collectionButton.Activated:Connect(function()
	openPanel("collection")
end)
bossButton.Activated:Connect(function()
	if lastProgress and lastProgress.BossUnlocked then
		RunRemote:FireServer("Boss")
	else
		messageLabel.Text = string.format(
			"MISSION BOSS : TERMINE LE NIVEAU 5 (%d/%d)",
			lastProgress and lastProgress.BossOwned or 0,
			lastProgress and lastProgress.BossNeeded or 7
		)
	end
end)
closeButton.Activated:Connect(closePanel)

local active = false
local direction = 0
local keyLeft, keyRight, touchLeft, touchRight = false, false, false, false

-- COMMANDES

-- Commandes Roblox par defaut (joystick et bouton de saut tactiles encombrants) : coupees PENDANT la course (nos gestes /
-- touches les remplacent), remises sur le bateau pour marcher.
local defaultControls = nil
task.spawn(function()
	local ok, controls = pcall(function()
		local scripts = player:WaitForChild("PlayerScripts", 10)
		local module = scripts and scripts:WaitForChild("PlayerModule", 10)
		return module and require(module):GetControls()
	end)
	if ok then
		defaultControls = controls
	end
end)
local function setDefaultControls(enabled)
	if defaultControls then
		pcall(function()
			if enabled then
				defaultControls:Enable()
			else
				defaultControls:Disable()
			end
		end)
	end
end

local function sendDirection()
	local left = keyLeft or touchLeft
	local right = keyRight or touchRight
	local dir = 0
	if left and not right then
		dir = -1
	elseif right and not left then
		dir = 1
	end
	if dir ~= direction then
		direction = dir
		MoveRemote:FireServer(dir)
	end
end

local function jump()
	if active then
		JumpRemote:FireServer()
	end
end

-- Commande unique : en selle, appuyer = sauter de la monture ; en l'air, maintenir = lancer le lasso sur la cible.
-- PHOTO : fige la vue, cache le HUD, flash blanc, rend le HUD. La photo est demandee au serveur (album sauvegarde).
local function takePhoto()
	if photoMode or not active then
		return
	end
	photoMode = true
	gui.Enabled = false
	tutorialUI:SetHidden(true)
	playSound("Photo")
	flash.BackgroundTransparency = 0
	TweenService:Create(flash, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		BackgroundTransparency = 1,
	}):Play()
	AlbumRemote:FireServer("Add")
	task.delay(0.45, function()
		photoMode = false
		gui.Enabled = true
		tutorialUI:SetHidden(false)
		messageLabel.Text = "PHOTO PRISE"
		if panelMode then
			renderPanel()
		end
	end)
end
photoButton.Activated:Connect(takePhoto)

-- Maintien du « bouton lasso » (E, X, clic, toucher, et Espace / A / R2 en l'air) : en selle, l'appui fait sauter ; en
-- l'air, le maintien fait plonger vers l'animal choisi par le serveur. Un appui bref en l'air reste maintenu au moins
-- TouchGesture.Config.FlightTapHold (le serveur demande 0,08 a 0,15 s) : un toucher rapide suffit.
local hold = { On = false, Pending = false, Since = 0, Flying = false, Token = 0 } -- une table : limite de 200 locales
local function setHold(value)
	if value then
		if hold.Pending then
			-- nouvel appui pendant une relache differee : le maintien continue (aucun message en plus)
			hold.Pending = false
			hold.Token += 1
			hold.Since, hold.Flying = os.clock(), fx.Active == true
			return
		end
		if hold.On then
			return
		end
		hold.On = true
		hold.Since, hold.Flying = os.clock(), fx.Active == true
		if active then
			TameRemote:FireServer(true)
		end
		return
	end
	if not hold.On or hold.Pending then
		return
	end
	local wait = TouchGesture.releaseDelay(hold.Since, os.clock(), hold.Flying)
	if wait <= 0 then
		hold.On = false
		TameRemote:FireServer(false)
		return
	end
	hold.Pending = true
	hold.Token += 1
	local token = hold.Token
	task.delay(wait, function()
		if token == hold.Token and hold.Pending then
			hold.Pending, hold.On = false, false
			TameRemote:FireServer(false)
		end
	end)
end

playButton.MouseButton1Click:Connect(function()
	RunRemote:FireServer()
end)

-- COMMANDES TACTILES (aucun bouton a l'ecran) : un doigt pose = joystick relatif ; glisser vers la gauche / la droite =
-- deplacement lateral (la direction suit le doigt : on change de sens en reculant de quelques pixels) ; glisser vers le
-- haut = saut (toujours permis, sans cible : retour v87). Appui long strict en selle (0.5 s tactile, 0.4 s souris) sans
-- bouger le doigt = saut aussi ; EN L'AIR, un toucher / clic bref = plongeon vers l'animal le plus proche devant ou en
-- dessous (le serveur choisit la cible et la surligne). Un doigt qui glisse annule l'appui. Le serveur valide tout.
local SWIPE_X, SWIPE_UP, JUMP_REPEAT = TouchGesture.Config.SwipeX, TouchGesture.Config.SwipeUp, 0.35

local function gestureContext(_now)
	if not active then
		return nil
	end
	return { Flying = fx.Active == true }
end

local touch = nil
local mouseGesture = nil
-- saut (en selle) ou plongeon (en l'air) quand un geste (tactile ou souris) a tenu assez longtemps, immobile
RunService.Heartbeat:Connect(function()
	if not active then
		return
	end
	local now = os.clock()
	local flying = fx.Active == true
	for _, g in ipairs({ touch and touch.Gesture or false, mouseGesture or false }) do
		if g and not g.Fired and not g.Moved and now - g.T0 >= TouchGesture.holdTime(g.Kind, flying) then
			if TouchGesture.ready(g, now, gestureContext(now)) then
				TouchGesture.fire(g)
				setHold(true)
			end
		end
	end
end)

UserInputService.TouchStarted:Connect(function(input, processed)
	if processed or touch then
		return
	end
	touch = {
		Input = input,
		X0 = input.Position.X,
		Y0 = input.Position.Y,
		Moved = false,
		JumpAt = -math.huge,
		Gesture = TouchGesture.new("Touch", input.Position.X, input.Position.Y, os.clock()),
	}
end)
UserInputService.TouchMoved:Connect(function(input)
	if not touch or touch.Input ~= input then
		return
	end
	local x, y = input.Position.X, input.Position.Y
	local dx, dy = x - touch.X0, y - touch.Y0
	-- zone morte de l'appui long : sortir de la zone annule le lasso de ce toucher (et le relache s'il etait parti)
	if TouchGesture.move(touch.Gesture, x, y) and touch.Gesture.Fired then
		setHold(false)
	end
	if math.abs(dx) > SWIPE_X or -dy > SWIPE_X then
		touch.Moved = true
		touch.Gesture.Moved = true -- un swipe n'est jamais un appui long
		if touch.Gesture.Fired then
			setHold(false)
		end
	end
	-- re-ancrage : le point de depart suit le doigt, donc un petit recul suffit pour inverser la direction
	touch.X0 = math.clamp(touch.X0, x - SWIPE_X * 1.2, x + SWIPE_X * 1.2)
	dx = x - touch.X0
	touchLeft = dx < -SWIPE_X
	touchRight = dx > SWIPE_X
	if -dy > SWIPE_UP and os.clock() - touch.JumpAt > JUMP_REPEAT then
		touch.JumpAt = os.clock()
		touch.Y0 = y -- permet d'enchainer plusieurs sauts sans lever le doigt
		jump()
	end
	sendDirection()
end)
UserInputService.TouchEnded:Connect(function(input)
	if not touch or touch.Input ~= input then
		return
	end
	if touch.Gesture.Fired then
		setHold(false)
	end
	touch = nil
	touchLeft, touchRight = false, false
	sendDirection()
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	local key = input.KeyCode
	if key == Enum.KeyCode.A or key == Enum.KeyCode.Left then
		keyLeft = true
		sendDirection()
	elseif key == Enum.KeyCode.D or key == Enum.KeyCode.Right then
		keyRight = true
		sendDirection()
	elseif key == Enum.KeyCode.Space or key == Enum.KeyCode.ButtonR2 or key == Enum.KeyCode.ButtonA then
		-- saut (manette : R2 / RT ou A) ; deja en l'air, la meme touche plonge vers l'animal vise
		if fx.Active == true then
			setHold(true)
		else
			jump()
		end
	elseif key == Enum.KeyCode.E or key == Enum.KeyCode.ButtonX then
		-- bouton lasso : en selle = saut (TOUJOURS permis, sans cible, retour v87) ; en l'air = plongeon
		if TouchGesture.keyAllowed(gestureContext(os.clock())) then
			setHold(true)
		end
	end
end)

-- PC : clic gauche MAINTENU 0.4 s sans bouger la souris = saut (un clic court ne fait rien) ; en l'air, un clic bref = plongeon
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.UserInputType == Enum.UserInputType.MouseButton1 then
		local pos = input.Position
		mouseGesture = TouchGesture.new("Mouse", pos and pos.X or 0, pos and pos.Y or 0, os.clock())
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if mouseGesture and input.UserInputType == Enum.UserInputType.MouseMovement then
		local pos = input.Position
		if pos and TouchGesture.move(mouseGesture, pos.X, pos.Y) and mouseGesture.Fired then
			setHold(false)
		end
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		if mouseGesture and mouseGesture.Fired then
			setHold(false)
		end
		mouseGesture = nil
	end
end)

UserInputService.InputEnded:Connect(function(input)
	local key = input.KeyCode
	if key == Enum.KeyCode.A or key == Enum.KeyCode.Left then
		keyLeft = false
		sendDirection()
	elseif key == Enum.KeyCode.D or key == Enum.KeyCode.Right then
		keyRight = false
		sendDirection()
	elseif
		key == Enum.KeyCode.E
		or key == Enum.KeyCode.ButtonX
		or key == Enum.KeyCode.Space
		or key == Enum.KeyCode.ButtonR2
		or key == Enum.KeyCode.ButtonA
	then
		setHold(false)
	end
end)

-- Manette : stick gauche
UserInputService.InputChanged:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.Thumbstick1 then
		local x = input.Position.X
		keyLeft = x < -0.35
		keyRight = x > 0.35
		sendDirection()
	end
end)

-- CAMERA : vue du dessus inclinee (~60 degres), derriere et au-dessus du cavalier, cap fixe vers l'avant (CameraRig, pur).
-- Le cavalier reste dans le tiers inferieur de l'ecran ; la distance s'adapte au portrait mobile comme au paysage PC.

-- Boites des pieces du bateau de CE joueur (WildRushWorld/Hubs/Boat<UserId>) pour le test d'occultation du bateau.
function hubState.refreshBoxes()
	local boxes, parts = {}, {}
	local ok = pcall(function()
		local world = workspace:FindFirstChild("WildRushWorld")
		local hubs = world and world:FindFirstChild("Hubs")
		local boat = hubs and hubs:FindFirstChild("Boat" .. tostring(player.UserId))
		if not boat then
			return
		end
		for _, part in ipairs(boat:GetDescendants()) do
			if part:IsA("BasePart") and part.Transparency < 0.95 then
				local cf, size = part.CFrame, part.Size
				local isBall = part:IsA("Part") and part.Shape == Enum.PartType.Ball
				if isBall then
					table.insert(boxes, {
						ball = true,
						x = cf.Position.X,
						y = cf.Position.Y,
						z = cf.Position.Z,
						r = math.min(size.X, size.Y, size.Z) / 2,
					})
				else
					local _, _, _, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
					table.insert(
						boxes,
						HubCamera.boxFromPart(
							cf.Position.X,
							cf.Position.Y,
							cf.Position.Z,
							size.X / 2,
							size.Y / 2,
							size.Z / 2,
							{ r00, r01, r02, r10, r11, r12, r20, r21, r22 }
						)
					)
				end
				table.insert(parts, part)
			end
		end
	end)
	if ok then
		hubState.boxes, hubState.boxParts = boxes, parts
	end
end
function hubState.fadeBlockers(indices)
	local want = {}
	for _, i in ipairs(indices or {}) do
		local part = hubState.boxParts[i]
		if part then
			want[part] = true
		end
	end
	for part in pairs(hubState.faded or {}) do
		if not want[part] then
			pcall(function()
				part.LocalTransparencyModifier = 0
			end)
		end
	end
	for part in pairs(want) do
		pcall(function()
			part.LocalTransparencyModifier = 0.75
		end)
	end
	hubState.faded = next(want) and want or nil
end

-- Cavalier et monture toujours OPAQUES pour ce joueur en course : le controleur de transparence par defaut de Roblox (camera
-- Custom au point d'apparition, zoom tres proche) peut laisser LocalTransparencyModifier a 1 sur le personnage quand la camera
-- passe en Scriptable (il ne tourne plus ensuite). Remise a 0 deux fois par seconde (personnage + monture WRMount).
local riderVisibility = { Next = 0 }
function riderVisibility.reset(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") or d:IsA("Decal") then
			if d.LocalTransparencyModifier ~= 0 then
				d.LocalTransparencyModifier = 0
			end
		end
	end
end
function riderVisibility.step(character, dt)
	riderVisibility.Next -= dt
	if riderVisibility.Next > 0 or not character then
		return
	end
	riderVisibility.Next = 0.5
	pcall(function()
		riderVisibility.reset(character)
		local mount = rideFX and rideFX:FindMount()
		if mount then
			riderVisibility.reset(mount)
		end
	end)
end

local camera = workspace.CurrentCamera
local cameraSnap = true -- recalage immediat de la camera aux transitions (bateau <-> course) : jamais de plongeon de 160 studs
local cameraState = CameraRig.newState()
local cameraRigCfg, cameraRigFor = nil, nil
local cameraRecoverUntil = 0 -- apres le ralenti de decouverte : retour progressif vers la vue de course
RunService:BindToRenderStep("WildRushCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
	camera = workspace.CurrentCamera
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not camera then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	if photoMode then
		return -- vue figee pendant la prise de photo
	end
	if hubMode and hubCenter then
		-- ZOO (hors course) : vue de dessus-inclinee (~45 degres) centree sur les enclos, pas sur le cavalier (fige et cache
		-- au hub, HubZoo) ; aucune piece entre la camera et le centre du zoo (HubCamera.frameZoo, pur). Les pieces qui genent
		-- encore (cas extreme) deviennent translucides pour ce joueur seulement.
		local now = os.clock()
		if cameraSnap or now >= hubState.frameAt or not hubState.frame then
			hubState.frameAt = now + 0.25
			if cameraSnap or now >= hubState.boxesAt then
				hubState.boxesAt = now + 2
				hubState.refreshBoxes()
			end
			local vs = camera.ViewportSize
			local vw, vh = gui.AbsoluteSize.X, gui.AbsoluteSize.Y
			if vs and vs.X > 50 and vs.Y > 50 then
				vw, vh = vs.X, vs.Y
			end
			local c = hubCenter
			hubState.frame =
				HubCamera.frameZoo({ x = c.X, y = c.Y, z = c.Z }, hubState.span or 62, hubState.boxes, vw, vh)
			hubState.fadeBlockers(hubState.frame.Blockers)
		end
		local fr = hubState.frame
		local look = Vector3.new(fr.Look.x, fr.Look.y, fr.Look.z)
		local desired = CFrame.lookAt(Vector3.new(fr.Position.x, fr.Position.y, fr.Position.z), look)
		camera.CFrame = cameraSnap and desired or camera.CFrame:Lerp(desired, math.clamp(dt * 6, 0, 1))
		camera.Focus = CFrame.new(look) -- camera scriptee : le moteur detaille l'eclairage et les ombres autour du Focus
		cameraSnap = false
		camera.FieldOfView = hubState.frame.Fov
		return
	end
	if hubState.faded then
		hubState.fadeBlockers({}) -- sortie du bateau : les pieces rendues translucides redeviennent normales
	end
	-- reglages selon la taille de l'ecran (recalcules seulement quand elle change)
	local vs = camera.ViewportSize
	local vw, vh = 0, 0
	if vs and vs.X > 50 and vs.Y > 50 then
		vw, vh = vs.X, vs.Y
	else
		local abs = gui.AbsoluteSize
		vw, vh = abs.X, abs.Y
	end
	local key = vw * 10007 + vh
	if cameraRigFor ~= key then
		cameraRigCfg, cameraRigFor = CameraRig.rig(vw, vh), key
	end
	if cameraSnap then
		CameraRig.snap(cameraState)
	end
	-- cible : pose lissee de RideFX (meme source que la monture et le cavalier, sans balancement cosmetique), mise a jour
	-- dans la meme image juste avant (RenderPriority.Camera - 2) ; sinon la racine (bateau, ejection, RideFX indisponible)
	local focus = rideFX and rideFX.Focus
	local rp = root.Position
	local target = focus or { x = rp.X, y = rp.Y, z = rp.Z }
	local pose = CameraRig.step(cameraState, target, dt, cameraRigCfg)
	local desired = CFrame.lookAt(
		Vector3.new(pose.Position.x, pose.Position.y, pose.Position.z),
		Vector3.new(pose.Look.x, pose.Look.y, pose.Look.z)
	)
	local targetFov = fovTarget
	local blend = false
	if discovery then
		if os.clock() >= discovery.Until then
			discovery = nil
			cameraRecoverUntil = os.clock() + 0.8
			letterTop.Visible = false
			letterBottom.Visible = false
		else
			-- zoom sur l'animal capture pendant le ralenti (la course continue derriere)
			local animalPos = discovery.Pos
			desired = CFrame.lookAt(animalPos + Vector3.new(0, 4, 12), animalPos + Vector3.new(0, 1.5, 0))
			targetFov = GameConfig.Discovery.ZoomFov
			blend = true
		end
	end
	blend = blend or os.clock() < cameraRecoverUntil
	if cameraSnap then
		camera.CFrame = desired
		camera.FieldOfView = targetFov
	elseif blend then
		camera.CFrame = camera.CFrame:Lerp(desired, math.clamp(dt * 8, 0, 1))
	else
		camera.CFrame = desired -- le lissage est deja fait par CameraRig
	end
	cameraSnap = false
	local shakeX, shakeY = CameraStabilizer.shakeOffset(shakeState, dt)
	if shakeX ~= 0 or shakeY ~= 0 then
		camera.CFrame = camera.CFrame * CFrame.new(shakeX, shakeY, 0)
	end
	camera.FieldOfView = camera.FieldOfView + (targetFov - camera.FieldOfView) * math.clamp(dt * 6, 0, 1)
	-- Focus : sans lui, une camera Scriptable garde le Focus du point d'apparition (lobby / bateau, 160+ studs plus haut) et le
	-- moteur y concentre l'eclairage, les ombres et le detail ; on le pose sur le point vise de la course.
	camera.Focus = CFrame.new(pose.Look.x, pose.Look.y, pose.Look.z)
	riderVisibility.step(character, dt)
	if laneInfo then
		local remaining = laneInfo.Charging and 0 or math.max(laneInfo.Time - (os.clock() - laneInfo.T0), 0)
		local blink = laneInfo.Charging or remaining < 0.45 or math.floor(os.clock() * 6) % 2 == 0
		for i, cell in ipairs(laneCells) do
			if laneInfo.Lanes[i] then
				cell.BackgroundColor3 = laneInfo.Charging and Color3.fromRGB(255, 255, 255)
					or (blink and Color3.fromRGB(230, 40, 35) or Color3.fromRGB(130, 30, 30))
			else
				cell.BackgroundColor3 = Color3.fromRGB(60, 170, 70)
			end
		end
	end
	fx:Ambient(root, dt, rideActive and not hubMode)
	local valid, changed = fx:Update(root)
	if changed then
		targetLabel.Text = valid and "CIBLE : APPUIE POUR PLONGER !" or "AUCUNE CIBLE"
		targetLabel.BackgroundColor3 = valid and Color3.fromRGB(60, 110, 30) or Color3.fromRGB(30, 35, 30)
	end
end)

-- DETAILS DE LA REFERENCE (tous LOCAUX et cosmetiques, modules facultatifs : un echec de chargement les desactive sans
-- toucher au jeu) : marqueurs de danger « ! », chapeau / poncho / anneau de lasso du cavalier, faune d'ambiance.
do
	local function optional(name)
		local ok, mod = pcall(function()
			return require(script.Parent:WaitForChild(name, 10))
		end)
		if not ok then
			warn(name .. " indisponible : " .. tostring(mod))
			return nil
		end
		return mod
	end
	local function rootPart()
		local character = player.Character
		return character and character:FindFirstChild("HumanoidRootPart")
	end
	local DangerFXModule, RiderGearModule, FaunaModule =
		optional("DangerFX"), optional("RiderGear"), optional("AmbientFauna")
	local danger = DangerFXModule
		and DangerFXModule.new(player, gui, {
			getRoot = rootPart,
			getCamera = function()
				return workspace.CurrentCamera
			end,
			isBlocked = function()
				return not rideActive or hubMode or fx.Active == true or not inRun
			end,
		})
	local gear = RiderGearModule
		and RiderGearModule.new(player, {
			isRiding = function()
				return rideActive and not hubMode
			end,
			isLassoing = function()
				return fx.Active == true
			end,
			isLassable = function()
				return fx.Active == true and fx.Valid == true
			end,
		})
	local fauna = FaunaModule
		and FaunaModule.new(player, {
			getRoot = rootPart,
			isActive = function()
				return rideActive and not hubMode and inRun
			end,
			getGroundY = function()
				return fx.GroundY
			end,
			getObstacles = function()
				local cache = danger and danger.Cache
				return cache and cache.Set
			end,
		})
	-- apres RideFX (Camera - 2) : l'anneau suit la pose lissee, le bras leve l'emporte sur la pose assise
	RunService:BindToRenderStep("WildRushDetails", Enum.RenderPriority.Camera.Value - 1, function(dt)
		local now = os.clock()
		if danger then
			local ok, err = pcall(danger.Update, danger, dt, now)
			if not ok then
				danger = nil
				warn("DangerFX : " .. tostring(err))
			end
		end
		if gear then
			local ok, err = pcall(gear.Step, gear, dt)
			if not ok then
				gear = nil
				warn("RiderGear : " .. tostring(err))
			end
		end
		if fauna then
			local ok, err = pcall(fauna.Update, fauna, dt)
			if not ok then
				pcall(fauna.Destroy, fauna)
				fauna = nil
				warn("AmbientFauna : " .. tostring(err))
			end
		end
	end)
end

-- VISIBILITE : HUD de course force cache au bateau et sur l'ecran de fin (HudLayout.raceHud, pur) ; boutons du bateau.
hubState.raceHud = {
	Distance = distanceLabel,
	Anger = angerBar,
	Pause = pauseButton,
	Photo = photoButton,
	Tame = tameBar,
	Lanes = laneStrip,
	BossInfo = bossInfo,
	Target = targetLabel,
	Animal = animalLabel,
}
function hubState.applyRaceHud(mode)
	for name, visible in pairs(HudLayout.raceHud(mode)) do
		local obj = hubState.raceHud[name]
		if obj and visible ~= nil then
			obj.Visible = visible
		end
	end
end
-- Boutons du bateau + JOUER + objectif du boss (le selecteur de monture suit JOUER).
setHubControls = function(on)
	for id, button in pairs(hubButtons) do
		button.Visible = on and (id ~= "Zoo" or zooEnabled)
	end
	playButton.Visible = on
	bossButton.Visible = on
end
function hubState.refreshSavePill()
	if hubState.ephemeral and not hubState.saveFailed then
		savePill.Text = "Mode test Studio : rien n'est sauvegardé"
		savePill.BackgroundColor3 = Color3.fromRGB(50, 90, 150)
	else
		savePill.Text = HudLayout.SaveUnavailableText
		savePill.BackgroundColor3 = Color3.fromRGB(150, 45, 40)
	end
	savePill.Visible = (hubState.saveFailed or hubState.ephemeral == true) and not inRun
end
hubState.applyRaceHud("hub")

-- Ecran de fin : il a ses propres boutons (REJOUER, HUB, MONTURE, ZOO), donc rien par-dessus. Exception : une etape du
-- tutoriel attend un bouton du bateau (halo) ; on garde alors la rangee et JOUER, et l'ecran de fin se range AU-DESSUS
-- (jamais de chevauchement).
function hubState.syncEndScreen(state)
	local st = state or tutorialUI.state
	local tutorialHub = type(st) == "table" and st.Finished ~= true and st.Place == "Hub"
	local H = hubState.layout
	if tutorialHub and H then
		setHubControls(true)
		local top = H.Message.y
		endScreen.Position = UDim2.new(0.03, 0, 0, top)
		endScreen.Size = UDim2.new(0.94, 0, 0, math.max(H.ControlsTop - 8 - top, 120))
	else
		setHubControls(false)
		endScreen.Position = UDim2.new(0.15, 0, 0.04, 0)
		endScreen.Size = UDim2.new(0.7, 0, 0.9, 0)
	end
end

-- INFORMATIONS SERVEUR

local function setCoins(value)
	coinsHud.Value = tonumber(value) or 0
	coinsHud.Render()
	if inRun then
		local text = HudText.track(coinsHud.State, coinsHud.Value, os.clock())
		if text then
			coinsHud.Show(text)
		end
	else
		HudText.reset(coinsHud.State, coinsHud.Value)
		coinsHud.Hide()
	end
end

local function setAnger(ratio)
	ratio = math.clamp(tonumber(ratio) or 0, 0, 1)
	angerFill.Size = UDim2.new(ratio, 0, 1, 0)
	angerFill.BackgroundColor3 = Color3.fromRGB(80, 190, 80):Lerp(Color3.fromRGB(220, 50, 40), ratio)
end

local function onRunEnded(data)
	bossInfo.Visible = false
	bossState.Trial = nil
	active = false
	rideActive = false
	clearLanes()
	hold.On, hold.Pending = false, false
	hold.Token += 1 -- annule une relache differee en attente
	fx:End()
	fovTarget = BASE_FOV
	discovery = nil
	letterTop.Visible = false
	letterBottom.Visible = false
	photoButton.Visible = false
	pauseButton.Visible = false
	targetLabel.Visible = false
	keyLeft, keyRight, touchLeft, touchRight = false, false, false, false
	direction = 0
	tameBar.Visible = false
	playButton.Visible = true
	zooButton.Visible = zooEnabled
	missionsButton.Visible = true
	shopButton.Visible = true
	mapButton.Visible = true
	collectionButton.Visible = true
	bossButton.Visible = true
	tutorialUI:SetRunning(false)
	inRun = false
	hubState.applyRaceHud("end")
	distanceLabel.Visible = true -- l'ecran de fin rappelle la distance
	hubState.refreshSavePill()
	layoutHud()
	if data.Tutorial and data.Reason == "TutorialDone" then
		-- arrivee (ou PASSER) de la course d'entrainement : « Bravo ! » puis retour au hub (ni ecran de fin ni bouton de course)
		playButton.Visible, zooButton.Visible, missionsButton.Visible, shopButton.Visible = false, false, false, false
		mapButton.Visible, collectionButton.Visible, bossButton.Visible = false, false, false
		playSound("Capture")
		setCoins(data.Coins)
		distanceLabel.Text = HudLayout.distanceText(data.Distance)
		tutorialUI:ShowBravo()
		return
	end
	playSound("Crash")
	questShown = true
	ProgressRequestRemote:FireServer()
	renderQuests()
	playButton.Text = "REJOUER"
	endState.Ended = data
	endState.Anim = os.clock()
	refreshEndSummary()
	local why = endState.Summary.Title
	endZoo.Text = zooEnabled and "ZOO" or "ZOO (PAUSE)"
	endZoo.BackgroundColor3 = zooEnabled and Color3.fromRGB(60, 120, 80) or Color3.fromRGB(80, 80, 80)
	endScreen.Visible = true
	hubState.syncEndScreen()
	distanceLabel.Text = HudLayout.distanceText(data.Distance)
	setCoins(data.Coins)
	messageLabel.Text = string.format(
		"%s  %dm  (+%d pièces)  RECORD : %d",
		why,
		data.Distance or 0,
		endState.Summary.Total,
		data.Best or 0
	)
end

-- Annonce de capture rare : texte court au-dessus de l'animal, couleur de la rarete (Rare et plus seulement).
local RARITY_COLOR = {
	Common = Color3.fromRGB(190, 190, 190),
	Uncommon = Color3.fromRGB(110, 210, 120),
	Rare = Color3.fromRGB(90, 160, 255),
	Epic = Color3.fromRGB(180, 110, 240),
	Legendary = Color3.fromRGB(255, 200, 60),
}
local ANNOUNCE_MIN = { Rare = true, Epic = true, Legendary = true }

local function announceCapture(data)
	local anchor = Instance.new("Part")
	anchor.Name = "CaptureAnnounce"
	anchor.Anchored = true
	anchor.CanCollide = false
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
	styleText(text)
	text.TextStrokeTransparency = 0
	text.TextColor3 = RARITY_COLOR[data.Rarity] or RARITY_COLOR.Common
	text.Text = string.format(
		"CAPTURE %s ! %s",
		string.upper(data.RarityName or data.Rarity or ""),
		string.upper(data.DisplayName or "")
	)
	text.Parent = billboard
	task.delay(2.5, function()
		anchor:Destroy()
	end)
end

-- Decouverte d'espece : ralenti visuel court (zoom sur l'animal, bandes noires). Purement cosmetique cote client.
local function startDiscovery(data)
	local duration = Rules.discoveryDuration(true, discoveriesThisSession == 0, GameConfig)
	discoveriesThisSession += 1
	messageLabel.Text = "NOUVELLE ESPECE : " .. string.upper(data.DisplayName or data.Animal or "?")
	if duration and data.Pos then
		discovery = { Pos = data.Pos, Until = os.clock() + duration }
		letterTop.Visible = true
		letterBottom.Visible = true
	end
end

UpdateRemote.OnClientEvent:Connect(function(action, data)
	if action == "Loaded" then
		zooEnabled = not data.ZooPaused
		zooButton.Visible = zooEnabled and not active
		setCoins(data.Coins)
		hubState.saveFailed = data.SaveFailed == true
		hubState.ephemeral = data.Ephemeral == true -- mode test Studio : profil temporaire, banniere discrete
		hubState.refreshSavePill() -- pastille discrete en haut (une ligne), plus de grande banniere
		messageLabel.Text = "BIENVENUE ! RECORD : " .. tostring(data.Best or 0)
	elseif action == "Progress" then
		lastProgress = data
		updateMountPicker()
		setCoins(data.Coins)
		seasonLabel.Text = "SAISON : " .. tostring(data.SeasonPoints or 0) -- points de saison (ex-XP), non depensables
		if data.BossUnlocked then
			bossButton.Text = "MISSION BOSS : " .. string.upper(tostring(data.BossName or "LION ANCESTRAL"))
			bossButton.BackgroundColor3 = Color3.fromRGB(190, 60, 45)
		else
			bossButton.Text =
				string.format("OBJECTIF BOSS : NIVEAU 5 (%d/%d)", data.BossOwned or 0, data.BossNeeded or 1)
			bossButton.BackgroundColor3 = Color3.fromRGB(90, 90, 90)
		end
		if panelMode then
			renderPanel()
		end
		if zooUI:IsOpen() then
			zooUI:Render()
		end
		renderQuests()
		if endState.Ended and endScreen.Visible then
			refreshEndSummary() -- points de saison et objectifs avances : connus quand la vue Progress arrive apres la course
			renderQuests()
		end
	elseif action == "Tutorial" then
		if endScreen.Visible then
			hubState.syncEndScreen(data) -- avant OnState : le halo du tutoriel exige un bouton visible
		end
		tutorialUI:OnState(data)
	elseif action == "ZooView" then
		zooUI:OnView(data)
	elseif action == "ZooResult" then
		zooUI:OnResult(data)
	elseif action == "MissionsDone" then
		playSound("Mission")
		messageLabel.Text = "MISSION TERMINÉE ! OUVRE MISSIONS POUR RÉCLAMER"
	elseif action == "Hub" then
		hubMode = data.Enabled == true
		if hubMode then
			setEnvironment("hub")
			if RenderDiag then
				pcall(RenderDiag.stop)
			end
		end
		hubCenter = data.Center
		hubState.span = data.Span
		cameraSnap = true
		hubState.frame = nil
		if hubState.zoo then
			pcall(hubState.zoo.setMode, hubMode and "hub" or "run", hubMode and data or nil)
		end
		if hubMode then
			inRun = false
			hubState.applyRaceHud("hub") -- au bateau : ni distance, ni colere, ni lasso, ni photo
			hubState.refreshSavePill()
			layoutHud()
		end
		pauseButton.Visible = false
		distanceLabel.Visible = false
		setDefaultControls(hubMode)
		playButton.Visible = hubMode
		playButton.Text = "JOUER"
		if hubMode then
			tutorialUI:SetRunning(false)
		end
		zooButton.Visible = zooEnabled and not active
		missionsButton.Visible = not active
		shopButton.Visible = not active
		mapButton.Visible = not active
		collectionButton.Visible = not active
		bossButton.Visible = not active
		photoButton.Visible = false
		if hubMode then
			messageLabel.Text = "" -- au bateau, l'ecran reste degage : le message n'apparait que pour une nouvelle
			messageLabel.Visible = false
		end
	elseif action == "RunStarted" then
		setEnvironment("run")
		if hubState.zoo then
			pcall(hubState.zoo.transition) -- fondu court zoo -> course (le canon tire juste apres)
		end
		cameraSnap = true
		riderVisibility.Next = 0 -- cavalier et monture rendus opaques des la premiere image
		if RenderDiag then
			local tutorialRun = data.Tutorial == true
			pcall(RenderDiag.start, {
				Player = player,
				GetRig = function()
					return cameraRigCfg
				end,
				GetState = function()
					return { InRun = inRun, HubMode = hubMode, Tutorial = tutorialRun }
				end,
				Scenery = EnvByName.SceneryClient,
				Lighting = EnvByName.BiomeLighting,
			})
		end
		inRun = true
		layoutHud()
		hubState.applyRaceHud("run")
		hubState.refreshSavePill()
		pauseButton.Visible = true
		distanceLabel.Visible = true
		distanceLabel.Text = HudLayout.distanceText(0)
		setDefaultControls(false)
		if zooUI:IsOpen() then
			zooUI:Close() -- pas de zoo ouvert pendant une course
		end
		hubMode = false
		active = true
		rideActive = true
		questShown = false
		questBoard.Visible = false
		endScreen.Visible = false
		endState.Ended, endState.Summary, endState.Anim = nil, nil, nil
		endState.Before = lastProgress -- vue Progress avant la course : points de saison et objectifs de depart
		endState.PrevBest = tonumber(data.Best)
		hideReviveOffer() -- une offre restee ouverte ne doit pas survivre au depart d'une nouvelle course
		HudText.reset(coinsHud.State) -- le total de depart est la base : aucun faux gain « (+N) »
		coinsHud.Hide()
		closePanel()
		zooButton.Visible = false
		missionsButton.Visible = false
		shopButton.Visible = false
		mapButton.Visible = false
		collectionButton.Visible = false
		bossButton.Visible = false
		playButton.Visible = false
		playSound("Start")
		photoButton.Visible = true
		tutorialUI:SetRunning(true)
		mountName = data.DisplayName
		showMountName(string.upper(data.DisplayName))
		setCoins(data.Coins)
		setAnger(0)
		messageLabel.Text = UserInputService.TouchEnabled
				and "GLISSE ← → · HAUT = SAUT · APPUI LONG SUR UNE CIBLE = LASSO"
			or "A/D · ESPACE = SAUT · E OU CLIC MAINTENU (0,4 s) SUR UNE CIBLE = LASSO"
	elseif action == "Hud" then
		distanceLabel.Text = HudLayout.distanceText(data.Distance)
		setCoins(data.Coins)
		setAnger(data.Anger)
		if data.Tame then
			tameBar.Visible = true
			tameFill.Size = UDim2.new(math.clamp(data.Tame, 0, 1), 0, 1, 0)
		else
			tameBar.Visible = false
		end
	elseif action == "Cannon" then
		playSound("Cannon")
		CameraStabilizer.shake(shakeState, 0.6, 0.45)
		fx:Burst(data.Pos)
		messageLabel.Text = "BOUM ! EN SELLE !"
	elseif action == "Tantrum" then
		-- colere pleine : la monture se secoue (RideFX/RideAnim via l'attribut Tantrum) ; la course CONTINUE, jauge a zero
		CameraStabilizer.shake(shakeState, 0.3, 0.5) -- court et doux
		setAnger(0)
		angerText.Text = "ÇA SECOUE !"
		task.delay(tonumber(data and data.Duration) or 1.2, function()
			angerText.Text = "COLÈRE"
		end)
		if data and typeof(data.Pos) == "Vector3" then
			fx:Impact(data.Pos) -- petit eclat de cubes et de poussiere aux sabots
		end
		messageLabel.Text = "TA MONTURE SE SECOUE ! TIENS BON !"
	elseif action == "Leap" then
		playSound("Leap")
		fx:Begin(data.Radius)
		fovTarget = BASE_FOV + math.clamp((data.Speed or 38) * 0.3, 8, 22) * 0.4
		targetLabel.Visible = true
		targetLabel.Text = "AUCUNE CIBLE"
		targetLabel.BackgroundColor3 = Color3.fromRGB(30, 35, 30)
		if not data.Cannon then
			messageLabel.Text = "EN L'AIR ! APPUIE POUR PLONGER SUR UN ANIMAL"
		end
	elseif action == "Target" then
		-- cible du plongeon choisie par le serveur : surlignee en jaune (Highlight unique de FlightFX)
		fx:SetTarget(data.Valid and typeof(data.Pos) == "Vector3" and data.Pos or nil)
		if data.Valid then
			playSound("Target")
		end
	elseif action == "Brake" then
		if data.On then
			messageLabel.Text = "AU-DESSUS D'UN ANIMAL : POSE-TOI !"
		end
	elseif action == "Remount" then
		-- retombee sans animal : de retour en selle, la course continue (plus de defaite pour un lasso rate)
		fx:End()
		fovTarget = BASE_FOV
		targetLabel.Visible = false
		messageLabel.Text = "RATÉ ! DE RETOUR EN SELLE"
	elseif action == "Rope" then
		playSound("Lasso")
		fx:ThrowRope(data.TargetPos, data.RopeTime)
		messageLabel.Text = "LASSO LANCÉ !"
	elseif action == "Missed" then
		playSound("Crash")
		fx:End()
		do
			local missChar = player.Character
			local missRoot = missChar and missChar:FindFirstChild("HumanoidRootPart")
			if missRoot then
				fx:Impact(missRoot.Position - Vector3.new(0, 2, 0)) -- eclats d'herbe a l'impact
			end
		end
		fovTarget = BASE_FOV
		targetLabel.Visible = false
		messageLabel.Text = "RATÉ ! TU TOMBES…"
	elseif action == "Captured" then
		playSound("Capture")
		if ANNOUNCE_MIN[data.Rarity] and data.Pos then
			announceCapture(data)
		end
		fx:End(data.Pos)
		fovTarget = BASE_FOV
		targetLabel.Visible = false
		tameBar.Visible = false
		showMountName(string.upper(data.VariantName or data.DisplayName))
		setCoins(data.Coins)
		setAnger(0)
		-- D11 : une capture ne rapporte plus de pieces (l'argent vient des caisses)
		messageLabel.Text = string.format(
			"%s%s [%s]",
			data.New and "NOUVELLE VARIANTE : " or "MONTURE : ",
			string.upper(data.VariantName or data.DisplayName),
			string.upper(data.RarityName or "")
		)
		mountName = data.DisplayName or mountName
		if data.NewSpecies == true then
			startDiscovery(data) -- apres le message de variante : le message d'espece l'emporte
		end
	elseif action == "CrateHit" then
		-- caisse d'argent touchee : la course continue ; pieces qui jaillissent et compteur flottant (effet local)
		if data.Pos then
			fx:CrateHit(data.Pos, data.Amount)
		end
		if data.Coins then
			setCoins(data.Coins)
		end
	elseif action == "Message" then
		messageLabel.Text = tostring(data)
	elseif action == "ReviveOffer" then
		showReviveOffer(data)
	elseif action == "Revived" then
		hideReviveOffer()
		playSound("Capture")
		fx:End()
		fovTarget = BASE_FOV
		targetLabel.Visible = false
		tameBar.Visible = false
		setAnger(0)
		if data.Coins then
			setCoins(data.Coins)
		end
		messageLabel.Text = data.Free and "ON RÉESSAIE : TU REPRENDS UN PEU AVANT !"
			or ("RÉAPPARITION ! (" .. tostring(data.Remaining or 0) .. " restante(s))")
	elseif action == "TrackZone" then
		messageLabel.Text = "ZONE : " .. string.upper(tostring(data.Name or ""))
	elseif action == "Zone" then
		messageLabel.Text = "NOUVELLE ZONE : " .. string.upper(tostring(data))
	elseif action == "Boss" then
		if data.Phase == "Start" then
			bossState = {
				Name = data.Name,
				Stage = 0,
				Stages = data.Stages or 3,
				Hp = 0,
				Hearts = data.Hearts or 3,
				Trial = nil,
			}
			renderBossInfo()
			messageLabel.Text = "⚠ " .. string.upper(tostring(data.Name)) .. " ARRIVE !"
		elseif data.Phase == "Stage" then
			bossState.Stage, bossState.Stages, bossState.Hp, bossState.Trial =
				data.Stage or 1, data.Stages or 3, data.Hp or 0, nil
			renderBossInfo()
			messageLabel.Text = string.format("PHASE %d : %s", data.Stage or 1, string.upper(tostring(data.Name or "")))
		elseif data.Phase == "Telegraph" or data.Phase == "Feint" then
			local set = {}
			for _, lane in ipairs(data.Lanes or {}) do
				set[lane] = true
			end
			local time = data.Time
			if data.Phase == "Feint" and laneInfo then
				time = math.max(laneInfo.Time - (os.clock() - laneInfo.T0), 0.4)
			end
			laneInfo = { Lanes = set, T0 = os.clock(), Time = time or 1.4, Charging = false }
			laneStrip.Visible = true
			if data.Phase == "Feint" then
				messageLabel.Text = "FEINTE ! LES COULOIRS CHANGENT !"
			elseif data.Aim == "aimed" then
				messageLabel.Text = "LE LION TE VISE : BOUGE !"
			else
				messageLabel.Text = "CHARGE : QUITTE LES COULOIRS ROUGES !"
			end
		elseif data.Phase == "Charge" then
			if laneInfo then
				laneInfo.Charging = true
				-- fin de la charge : retour au vert apres un court delai ; le jeton evite d'ecraser un nouvel evenement
				local info = laneInfo
				task.delay(0.9, function()
					if laneInfo == info then
						clearLanes()
					end
				end)
			end
			playSound("BossCharge")
			messageLabel.Text = "ÉCRASEMENT !"
		elseif data.Phase == "Trial" then
			clearLanes()
			bossState.Trial = data
			renderBossInfo()
			messageLabel.Text =
				string.format("ÉPREUVE : SAUTE-LASSO SUR UN ANIMAL %s !", tostring(data.NeedLabel or data.Need))
		elseif data.Phase == "TrialResult" then
			bossState.Trial = nil
			renderBossInfo()
			messageLabel.Text = data.Ok and "MONTURE JUSTE : LE LION ENCAISSE !" or "MAUVAISE MONTURE : TU ES BLESSÉ !"
		elseif data.Phase == "Damage" then
			bossState.Hp = data.Hp or 0
			renderBossInfo()
		elseif data.Phase == "Wound" then
			bossState.Hearts = data.Hearts or 0
			renderBossInfo()
		elseif data.Phase == "PhaseBreak" then
			clearLanes()
			bossState.Trial = nil
			renderBossInfo()
			messageLabel.Text = "LE LION RUGIT… CHOISIS TA MONTURE !"
		elseif data.Phase == "Defeated" then
			clearLanes()
			bossInfo.Visible = false
			playSound("BossDefeated")
			setCoins(data.Coins)
			local r = data.Rewards
			if r and r.First then
				-- ouverture annoncee seulement pour l'ile de course reellement ouverte par ce boss (r.Unlocks du serveur)
				local unlockText = QuestModel.unlockText(r.Unlocks, GameConfig.ZoneNames, GameConfig.Islands)
				messageLabel.Text = string.format(
					"BOSS VAINCU ! +%d PIÈCES · TROPHÉE · %s" .. (unlockText and (" · " .. unlockText) or ""),
					data.Reward or 0,
					string.upper(tostring(r.AnimalName or "ANIMAL EXCLUSIF"))
				)
			else
				messageLabel.Text = string.format("BOSS VAINCU ! +%d PIÈCES", data.Reward or 0)
			end
		end
	elseif action == "RunEnded" then
		hideReviveOffer()
		onRunEnded(data)
	end
end)

print("WILD RUSH CLIENT READY")
