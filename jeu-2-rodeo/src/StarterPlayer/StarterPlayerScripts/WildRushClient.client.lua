-- WILD RUSH - client : orchestre l'interface (PC + mobile), les commandes et la camera. Il n'envoie que des intentions au
-- serveur ; toutes les valeurs affichees (pieces, distance, progression) viennent du serveur.
-- Sortie basique : en course, HUD permanent = distance, total de pieces « (+3) » (bouton pause : drapeau PAUSE_BUTTON) ; seuls des toasts brefs (<= 1,2 s)
-- annoncent un evenement important, un seul a la fois. Les fonctions annexes se rallument par les drapeaux de Launch.
-- Les ecrans sont dans des modules (ReviveUI, EndScreenUI, HubPanel, BossHud, Controls, RaceFX, UiKit) : ce script garde
-- peu de variables locales racine (limite Roblox : 200 ; test tests/clientlocals.luau).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local Remotes = WildRush:WaitForChild("Remotes")
local AnimalConfig = require(WildRush:WaitForChild("AnimalConfig"))
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local Variants = require(WildRush:WaitForChild("Variants"))
local CameraRig = require(WildRush:WaitForChild("CameraRig"))
local CameraStabilizer = require(WildRush:WaitForChild("CameraStabilizer"))
local HudLayout = require(WildRush:WaitForChild("HudLayout"))
local HubCamera = require(WildRush:WaitForChild("HubCamera"))
local HudText = require(WildRush:WaitForChild("HudText"))
local ErrorText = require(WildRush:WaitForChild("ErrorText"))
local Launch = require(WildRush:WaitForChild("Launch"))
local Hub = require(WildRush:WaitForChild("Hub"))
local Theme = require(WildRush:WaitForChild("Theme"))
-- GuiService : facultatif (insets de l'ecran, menu Roblox) ; absent du banc d'essai
local GuiService = (function()
	local ok, service = pcall(function()
		return game:GetService("GuiService")
	end)
	return ok and service or nil
end)()
local Scripts = script.Parent
local UiKit = require(Scripts:WaitForChild("UiKit"))
local QuestModel = require(Scripts:WaitForChild("QuestModel"))

-- Environnement (decor et eclairage par biome) : modules facultatifs, jamais bloquants pour le jeu.
local Env = { Modules = {}, ByName = {} }
for _, name in ipairs({ "SceneryClient", "BiomeLighting" }) do
	local okEnv, module = pcall(function()
		return require(Scripts:WaitForChild(name, 10))
	end)
	if okEnv and module then
		table.insert(Env.Modules, module)
		Env.ByName[name] = module
		pcall(module.start, player)
	else
		warn("[WildRush] module d'environnement indisponible : " .. name .. " : " .. tostring(module))
	end
end
function Env.set(mode)
	for _, module in ipairs(Env.Modules) do
		pcall(module.setMode, mode)
	end
end
-- Diagnostic du rendu de course (Output « [RenderDiag] ... ») : drapeau Launch DIAGNOSTICS, jamais bloquant.
local RenderDiag = Launch.on("DIAGNOSTICS")
		and (function()
			local ok, module = pcall(function()
				return require(Scripts:WaitForChild("RenderDiag", 10))
			end)
			return ok and module or nil
		end)()
	or nil

local RunRemote = Remotes:WaitForChild("Run")
local UpdateRemote = Remotes:WaitForChild("Update")
local ProgressRequestRemote = Remotes:WaitForChild("ProgressRequest")
local HubEnterRemote = Remotes:WaitForChild("HubEnter")
local ZooUI = require(Scripts:WaitForChild("ZooUI"))
local ShopUI = require(Scripts:WaitForChild("ShopUI"))
local MapUI = require(Scripts:WaitForChild("MapUI"))
local MissionsUI = require(Scripts:WaitForChild("MissionsUI"))
local TutorialUI = require(Scripts:WaitForChild("TutorialUI"))
local ReviveUI = require(Scripts:WaitForChild("ReviveUI"))
local EndScreenUI = require(Scripts:WaitForChild("EndScreenUI"))
local HubPanel = require(Scripts:WaitForChild("HubPanel"))
local BossHud = require(Scripts:WaitForChild("BossHud"))
local Controls = require(Scripts:WaitForChild("Controls"))
local RaceFX = require(Scripts:WaitForChild("RaceFX"))
local hubMode, hubCenter = false, nil
local inRun = false -- course en cours (HUD de course) ; faux au bateau et sur l'ecran de fin
local active = false -- commandes de course actives
local zooEnabled = true -- faux pendant la pause du zoo (cahier de progression)
local lastProgress = nil
local FlightFX = require(Scripts:WaitForChild("FlightFX"))
local fx = FlightFX.new(player)
-- cercle de chargement de la capture (refonte B) : ancre sur la monture (cavalier assis) ou sur le boss
local tameRing = require(Scripts:WaitForChild("TameRing")).new({
	GetAnchor = function(boss)
		if boss then
			local world = workspace:FindFirstChild("WildRushWorld")
			local tracks = world and world:FindFirstChild("Tracks")
			local mine = tracks and tracks:FindFirstChild(tostring(player.UserId))
			local folder = mine and mine:FindFirstChild("Boss")
			local model = folder and folder:FindFirstChildWhichIsA("Model")
			if model then
				return model:GetPivot().Position
			end
		end
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		return root and root.Position or nil
	end,
})
-- animation procedurale des animaux riggues (cosmetique, local) : une erreur ici ne doit jamais bloquer le client
task.spawn(function()
	local ok, err = pcall(function()
		require(Scripts:WaitForChild("AnimalAnimator")).start()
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
		return require(Scripts:WaitForChild("RideFX", 10))
	end)
	if okRide and RideFXModule then
		rideFX = RideFXModule.new(player, {
			IsActive = function()
				return rideActive
			end,
			IsFlying = function()
				return fx.Active == true
			end,
			-- atterrissage en selle : petite poussiere au sol (LandingPose : compression, rebond ; camera intacte)
			OnLand = function(_kind, ground, dust)
				fx:LandDust(ground, dust)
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
-- secousse de camera VOLONTAIRE (canon, secousse de la monture) : sinusoide amortie courte, jamais aleatoire
local shakeState = CameraStabilizer.new()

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

-- HUD minimal (reference mobile) : distance en gros texte blanc a contour sombre, total de pieces en haut a droite.
-- Les positions viennent de HudLayout (pixels, sous la barre Roblox) : voir layoutHud plus bas.
local hud = {}
hud.Coins = UiKit.hudText(gui, "Coins", "PIÈCES : 0")
hud.Coins.TextColor3 = Color3.fromRGB(255, 214, 64)
hud.Distance = UiKit.hudText(gui, "Distance", HudLayout.distanceText(0))
hud.Distance.Visible = false -- visible seulement en course et sur l'ecran de fin
hud.Season = UiKit.hudText(gui, "Gems", "SAISON : 0") -- compteur de saison : drapeau Launch SEASON_COUNTER
hud.Season.Visible = false
-- gain recent « (+3) » sous le total en course (apparait a chaque gain, quelques secondes, puis s'efface)
local coinsHud = { Value = 0, Token = 0 }
coinsHud.Label = UiKit.hudText(gui, "CoinsGain", "", Enum.TextXAlignment.Right)
coinsHud.Label.TextColor3 = Color3.fromRGB(255, 226, 110)
coinsHud.Label.Visible = false
coinsHud.State = HudText.newGain()
-- en course : total seul, aligne a droite (haut droite) ; au bateau : « PIÈCES : n » a gauche
function coinsHud.Render()
	if inRun then
		hud.Coins.Text = HudText.coins(coinsHud.Value)
		hud.Coins.TextXAlignment = Enum.TextXAlignment.Right
	else
		hud.Coins.Text = HudText.coins(coinsHud.Value) -- au bateau : piece dessinee + nombre (HubMenu:StyleCoins)
		hud.Coins.TextXAlignment = Enum.TextXAlignment.Left
	end
	if coinsHud.Style then
		coinsHud.Style(not inRun)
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

-- TOAST : un seul message a la fois, au-dessus de TOUT (panneaux, voile « Continuer ? ») ; jamais un bandeau permanent.
-- En course : <= 1,2 s (evenements importants seulement) ; au bateau : 3 s (retour d'une action).
local toast = { Token = 0, HiddenByTutorial = false }
toast.Label = UiKit.label(gui, "Message", "", UDim2.new(0.25, 0, 0.115, 0), UDim2.new(0.5, 0, 0.05, 0))
toast.Label.Visible = false
toast.Label.ZIndex = 60
toast.Label.TextWrapped = true
toast.Label.Active = false
function toast.Show(text, seconds)
	toast.Token += 1
	local token = toast.Token
	toast.Label.Text = ErrorText.shorten(tostring(text or ""))
	toast.Label.Visible = toast.Label.Text ~= "" and not toast.HiddenByTutorial
	task.delay(seconds or (inRun and 1.2 or 3), function()
		if toast.Token == token then
			toast.Label.Visible = false
		end
	end)
end
function toast.Clear()
	toast.Token += 1
	toast.Label.Text = ""
	toast.Label.Visible = false
end
-- Message serveur arrive pendant la course d'entrainement (cache par la bulle, ex. « Bonus de depart ») : garde pour
-- etre montre au retour au zoo, 4 s (audit G5 : le joueur ne le voyait jamais).
function toast.ShowPending()
	local text = toast.Pending
	toast.Pending = nil
	if text then
		toast.Show(text, 4)
	end
end

-- Jauge COLERE : drapeau Launch ANGER_BAR (la secousse de la monture reste toujours, seule la barre disparait).
local anger = { Token = 0 }
anger.Bar = Instance.new("Frame")
anger.Bar.Name = "Anger"
anger.Bar.BackgroundColor3 = UiKit.DARK
anger.Bar.BackgroundTransparency = 0.2
anger.Bar.Visible = false
anger.Bar.Parent = gui
UiKit.round(anger.Bar, 8)
anger.Fill = Instance.new("Frame")
anger.Fill.Name = "Fill"
anger.Fill.Size = UDim2.new(0, 0, 1, 0)
anger.Fill.BackgroundColor3 = Color3.fromRGB(80, 190, 80)
anger.Fill.BorderSizePixel = 0
anger.Fill.Parent = anger.Bar
UiKit.round(anger.Fill, 8)
anger.Text = Instance.new("TextLabel")
anger.Text.Name = "Text"
anger.Text.Size = UDim2.new(1, 0, 1, 0)
anger.Text.BackgroundTransparency = 1
anger.Text.TextColor3 = UiKit.WHITE
anger.Text.TextScaled = true
UiKit.styleText(anger.Text)
anger.Text.Text = "COLÈRE"
anger.Text.Parent = anger.Bar
function anger.Set(ratio)
	ratio = math.clamp(tonumber(ratio) or 0, 0, 1)
	anger.Fill.Size = UDim2.new(ratio, 0, 1, 0)
	anger.Fill.BackgroundColor3 = Color3.fromRGB(80, 190, 80):Lerp(Color3.fromRGB(220, 50, 40), ratio)
end
function anger.Tantrum(duration)
	anger.Set(0)
	anger.Token += 1
	local token = anger.Token
	anger.Text.Text = "ÇA SECOUE !"
	task.delay(duration, function()
		if anger.Token == token then
			anger.Text.Text = "COLÈRE"
		end
	end)
end

-- Bandeau « CIBLE » en vol : drapeau Launch TARGET_BANNER (le surlignage jaune de l'animal suffit).
local targetLabel = UiKit.label(gui, "Target", "", UDim2.new(0.35, 0, 0.3, 0), UDim2.new(0.3, 0, 0.06, 0))
targetLabel.Visible = false
-- Aide des commandes (une ligne discrete en bas, debut des premieres courses) : texte EXACT par plateforme (Controls.HELP).
local helpLine = UiKit.label(gui, "ControlsHelp", "", UDim2.new(0.05, 0, 0.86, 0), UDim2.new(0.9, 0, 0, 30))
helpLine.Visible = false
helpLine.Active = false
-- changement d'appareil d'entree en cours de partie (manette branchee, toucher sur un portable) : l'aide et la consigne
-- de cible visibles sont reecrites tout de suite pour le nouveau support (DeviceProfile.TEXT, Guide.HELP)
pcall(function()
	game:GetService("UserInputService").LastInputTypeChanged:Connect(function()
		local kind = Controls.inputKind()
		if helpLine.Visible then
			helpLine.Text = Controls.HELP[kind] or Controls.HELP.Pc
		end
		if targetLabel.Text ~= "" and targetLabel.Text ~= "AUCUNE CIBLE" then
			targetLabel.Text = Controls.text("Target", kind)
		end
	end)
end)

local playButton = UiKit.button(gui, "Play", "JOUER", UDim2.new(0.35, 0, 0.42, 0), UDim2.new(0.3, 0, 0.13, 0))
local bossButton = UiKit.button(
	gui,
	"BossButton",
	"BOSS : VERROUILLÉ",
	UDim2.new(0.35, 0, 0.57, 0),
	UDim2.new(0.3, 0, 0.08, 0),
	Color3.fromRGB(90, 90, 90)
)
bossButton.Visible = false
playButton.Visible = false

-- BOUTONS DU BATEAU (refonte C2) : colonne laterale de tuiles a icone dessinee + pastilles rouges + « + » des pieces
-- (module HubMenu ; positions HudLayout.hub, sans chevauchement, >= 44 px). Noms d'instances inchanges.
local hubMenu = require(Scripts:WaitForChild("HubMenu")).new(gui)
local hubButtons = hubMenu.buttons
function coinsHud.Style(inHub)
	hubMenu:StyleCoins(hud.Coins, inHub)
end

-- Pastille « sauvegarde indisponible » : une ligne discrete en haut, non bloquante (aucun clic capte), sans chevauchement.
local savePill =
	UiKit.label(gui, "SavePill", HudLayout.SaveUnavailableText, UDim2.new(0, 0, 0, 0), UDim2.new(0, 300, 0, 22))
savePill.BackgroundColor3 = Color3.fromRGB(150, 45, 40)
savePill.BackgroundTransparency = 0.1 -- retour v98 S14 : bandeau net (etait 0.25, flou sur la scene)
UiKit.stroke(savePill, 2, UiKit.UI.PanelEdge).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
savePill.TextScaled = false
savePill.TextWrapped = false
savePill.TextTruncate = Enum.TextTruncate.AtEnd
savePill.Active = false
savePill.Visible = false
-- etat du bateau regroupe (limite de variables locales racine)
local hubState = {
	saveFailed = false,
	layout = nil, -- HudLayout.hub courant
	boxes = {}, -- boites des pieces du bateau (HubCamera)
	boxParts = {},
	boxesAt = 0,
	frame = nil, -- cadrage HubCamera retenu
	frameAt = 0,
	faded = nil, -- { [BasePart] = true } : pieces rendues translucides localement
	returning = nil, -- instant du clic « HUB » tant que le bateau n'est pas pret (indicateur de retour)
	runs = 0, -- courses lancees pendant la session (aide des commandes aux premieres seulement)
	panelMode = nil, -- "missions" | "map" | nil (ecrans MissionsUI / MapUI)
	-- anti-rebond des demandes au serveur (retour v103 « les boutons bugent », IMPL-BOUTONS) : JOUER, REJOUER, BOSS,
	-- Jouer des panneaux, coffre gratuit ; un double clic n'envoie qu'une demande (le serveur reste seul juge)
	guard = require(WildRush:WaitForChild("ButtonGuard")).new(),
}
-- Demande de depart directe (panneaux, REJOUER) : une seule par fenetre ButtonGuard.WINDOW.Run.
function hubState.requestRun(mode)
	if hubState.guard:try("Run") then
		RunRemote:FireServer(mode)
	end
end
-- Scene du zoo hors course (HubZoo) : cavalier cache, animaux qui se promenent, fondu vers la course, diagnostic [HubDiag].
hubState.zoo = (function()
	local ok, module = pcall(function()
		local m = require(Scripts:WaitForChild("HubZoo", 10))
		m.start(player, Launch.on("DIAGNOSTICS") and RenderDiag or nil)
		m.setFrameSource(function() -- [HubDiag] : valeurs du cadrage retenu (HubCamera.Profile, angle du bateau)
			return hubState.frame
		end)
		return m
	end)
	if not ok then
		warn("[WildRush] HubZoo indisponible : " .. tostring(module))
	end
	return ok and module or nil
end)()
-- Indicateur de retour au zoo (bouton HUB) : jamais d'ecran vide pendant la reconstruction du bateau.
hubState.returnVeil = UiKit.label(gui, "ReturnVeil", "RETOUR AU ZOO…", UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 1, 0))
hubState.returnVeil.BackgroundTransparency = 0.35
hubState.returnVeil.Visible = false
hubState.returnVeil.Active = true
hubState.returnVeil.ZIndex = 40

-- Tutoriel minimal (bulle courte, PASSER, « Bravo ! ») : le serveur valide les etapes ; ici, affichage seulement.
local tutorialUI = TutorialUI.new({
	GuideRemote = Remotes:WaitForChild("Guide"),
	OnBravoDone = function()
		HubEnterRemote:FireServer() -- retour au hub normal apres le « Bravo ! »
	end,
	SetMessageVisible = function(visible)
		toast.HiddenByTutorial = not visible
		toast.Label.Visible = visible and toast.Label.Visible and toast.Label.Text ~= ""
	end,
})

-- Bouton pause « II » (haut a droite, drapeau Launch PAUSE_BUTTON) : PAUSE SOLO validee par le serveur (remote Pause,
-- PauseRules : course gelee pour ce joueur seul, limites, reprise 3-2-1). Ecran : PauseUI.
local pauseButton = Instance.new("TextButton")
pauseButton.Name = "PauseButton"
pauseButton.Text = "II"
pauseButton.BackgroundTransparency = 1
pauseButton.TextColor3 = UiKit.WHITE
pauseButton.TextScaled = true
UiKit.styleText(pauseButton)
pauseButton.TextStrokeTransparency = 1
pauseButton.Visible = false
pauseButton.Parent = gui
UiKit.stroke(pauseButton, 2)
local pauseUI = require(Scripts:WaitForChild("PauseUI")).new(gui, {
	Request = function(want)
		local remote = Remotes:FindFirstChild("Pause")
		if remote then
			remote:FireServer(want == true)
		end
	end,
	Toast = function(text)
		toast.Show(text, 1.6)
	end,
	OnState = function(state)
		pauseButton.Visible = inRun and Launch.on("PAUSE_BUTTON") and state == "running"
		pcall(function()
			require(Scripts:WaitForChild("AnimalAnimator")).setFrozen(state ~= "running")
		end)
	end,
})
pauseButton.Activated:Connect(function()
	if inRun and active then
		pauseUI:Ask()
	end
end)

-- MODULES D'ECRAN
local controls = Controls.new({
	Move = Remotes:WaitForChild("Move"),
	Jump = Remotes:WaitForChild("Jump"),
	Tame = Remotes:WaitForChild("Tame"),
	isActive = function()
		return active
	end,
	isFlying = function()
		return fx.Active == true
	end,
	Guide = Remotes:WaitForChild("Guide"), -- support d'entree (tolerance de visee bornee, DeviceProfile)
	-- P / Entree / menu Roblox : pause solo (want = nil : bascule) ; le serveur decide (PauseRules)
	onPause = function(want)
		if not (inRun and active) then
			return
		end
		if want == nil then
			want = not pauseUI:IsPaused()
		end
		if want then
			pauseUI:Ask()
		elseif pauseUI.State == "paused" then
			pauseUI:Request(false)
		end
	end,
})
local bossHud = BossHud.new(gui)
local raceFX = RaceFX.new(gui, {
	isActive = function()
		return active
	end,
	onPhoto = function()
		Remotes:WaitForChild("Album"):FireServer("Add")
	end,
	setHidden = function(hidden)
		gui.Enabled = not hidden
		tutorialUI:SetHidden(hidden)
	end,
	onPhotoDone = function()
		toast.Show("PHOTO PRISE")
	end,
})
local reviveUI = ReviveUI.new(gui, {
	onBuy = function(productId)
		if Launch.on("DIAGNOSTICS") then
			print("[Revive] client clic REPRENDRE (Robux) produit " .. tostring(productId))
		end
		RunRemote:FireServer("ReviveBuy") -- le serveur prolonge l'offre pendant la fenetre d'achat Roblox
		game:GetService("MarketplaceService"):PromptProductPurchase(player, productId)
	end,
	onCoins = function()
		if Launch.on("DIAGNOSTICS") then
			print("[Revive] client clic SECONDE CHANCE (pieces)")
		end
		RunRemote:FireServer("ReviveCoins") -- demande seulement : le serveur controle et debite
	end,
	onSkip = function()
		RunRemote:FireServer("DeclineRevive")
	end,
})
local endScreenUI -- defini plus bas (ses boutons ramenent au bateau)

-- MISE EN PAGE DU HUD : tout est calcule par HudLayout (pixels, sous la barre Roblox), relu quand la taille change.
-- (retour v98 S1/S2 : une seule lecture de la zone sure, UiKit.insets, partagee par le HUD et tous les panneaux)
local readInsets = UiKit.insets
local function applyRect(obj, r)
	obj.Position = UDim2.new(0, r.x, 0, r.y)
	obj.Size = UDim2.new(0, r.w, 0, r.h)
end

-- CHOIX DE LA MONTURE avant le canon : petit selecteur au-dessus de JOUER (variantes possedees). Le serveur revalide.
local mountPicker = Instance.new("Frame")
mountPicker.Name = "MountPicker"
mountPicker.BackgroundTransparency = 1
mountPicker.Visible = false
mountPicker.Parent = gui
hubState.mount = {
	Prev = UiKit.button(
		mountPicker,
		"MountPrev",
		"<",
		UDim2.new(0, 0, 0, 0),
		UDim2.new(0, 44, 1, 0),
		UiKit.rgb(Theme.Button.Blue)
	),
	Next = UiKit.button(
		mountPicker,
		"MountNext",
		">",
		UDim2.new(1, -44, 0, 0),
		UDim2.new(0, 44, 1, 0),
		UiKit.rgb(Theme.Button.Blue)
	),
	Label = UiKit.label(mountPicker, "MountPick", "MONTURE", UDim2.new(0, 48, 0, 0), UDim2.new(1, -96, 1, 0)),
}
function hubState.mount.layout(H)
	local m = hubState.mount
	local r = H.MountPicker
	applyRect(mountPicker, r)
	local arrow = math.max(r.h, HudLayout.MinTouch)
	m.Prev.Size = UDim2.new(0, arrow, 1, 0)
	m.Next.Position = UDim2.new(1, -arrow, 0, 0)
	m.Next.Size = UDim2.new(0, arrow, 1, 0)
	m.Label.Position = UDim2.new(0, arrow + 4, 0, 0)
	m.Label.Size = UDim2.new(1, -2 * (arrow + 4), 1, 0)
end
function hubState.mount.owned()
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
function hubState.mount.index(list)
	local wanted = lastProgress and lastProgress.StartMount
	if type(wanted) ~= "string" or wanted == "" then
		wanted = Variants.baseId(AnimalConfig.StartingAnimal)
	end
	-- R3 (v95) : seules les variantes POSSEDEES (progression serveur) sont listees ; un choix absent de la liste (non
	-- possede) retombe sur le buffle de depart, pas sur la premiere espece par ordre alphabetique
	local fallback = 1
	for i, v in ipairs(list) do
		if v.Id == wanted then
			return i
		elseif v.Id == Variants.baseId(AnimalConfig.StartingAnimal) then
			fallback = i
		end
	end
	return fallback
end
function hubState.mount.update()
	local m = hubState.mount
	local list = m.owned()
	local v = list[m.index(list)]
	if v then
		-- retour v95 : la variante se montre en simple PASTILLE de couleur a cote du nom de l'espece (pas une liste a part)
		local cfg = AnimalConfig.Animals[v.Species]
		m.Label.Text = QuestModel.upper(cfg.DisplayName or v.Species)
		local dot = m.Label:FindFirstChild("VariantDot")
		if not dot then
			dot = UiKit.shape(
				m.Label,
				"VariantDot",
				UiKit.WHITE,
				UDim2.new(0, 14, 0.5, 0),
				UDim2.fromOffset(18, 18),
				0,
				9
			)
			UiKit.stroke(dot, 2, UiKit.UI.PanelEdge)
		end
		dot.BackgroundColor3 = UiKit.rgb(v.Colors.Main)
		dot.Visible = v.Key ~= "Base"
	end
	m.Prev.Visible, m.Next.Visible = #list > 1, #list > 1
end
function hubState.mount.step(delta)
	local m = hubState.mount
	local list = m.owned()
	if #list < 2 or not lastProgress then
		return
	end
	local i = (m.index(list) - 1 + delta) % #list + 1
	lastProgress.StartMount = list[i].Id -- affichage immediat ; le serveur valide et renvoie la progression
	Remotes:WaitForChild("StartMount"):FireServer(list[i].Id)
	m.update()
end
hubState.mount.Prev.Activated:Connect(function()
	hubState.mount.step(-1)
end)
hubState.mount.Next.Activated:Connect(function()
	hubState.mount.step(1)
end)

local function layoutHud()
	local size = gui.AbsoluteSize
	local L = HudLayout.compute(size.X, size.Y, readInsets())
	applyRect(hud.Distance, L.Distance)
	hud.Distance.TextSize = L.DistanceSize
	applyRect(hud.Coins, inRun and L.CoinsTop or L.Coins)
	hud.Coins.TextSize = L.SmallSize
	applyRect(coinsHud.Label, L.CoinsGain)
	coinsHud.Label.TextSize = math.max(16, math.floor(L.SmallSize * 0.9))
	-- en course la place du compteur (a gauche) est libre : la saison monte sous la distance
	applyRect(
		hud.Season,
		inRun and { x = L.Season.x, y = L.Distance.bottom, w = L.Season.w, h = L.Season.h } or L.Season
	)
	hud.Season.TextSize = L.SmallSize
	coinsHud.Render()
	applyRect(pauseButton, L.Pause)
	applyRect(anger.Bar, L.Anger)
	raceFX:LayoutPhoto(L.Photo)
	applyRect(toast.Label, L.Message)
	applyRect(targetLabel, L.Animal)
	bossHud:Layout(L)
	-- BATEAU : compteurs, pastille, message, rangee de boutons et pile JOUER (HudLayout.hub, pur ; aucun chevauchement).
	-- Pas de reserve pour le bouton de saut Roblox : nos commandes Roblox sont coupees au bateau.
	local H = HudLayout.hub(size.X, size.Y, readInsets(), { touch = false })
	hubState.layout = H
	if not inRun then
		applyRect(hud.Coins, H.Coins)
		hud.Coins.TextSize = math.max(20, L.SmallSize)
		applyRect(hud.Season, H.Season)
		applyRect(toast.Label, H.Message.h >= 28 and H.Message or L.Message)
	end
	applyRect(savePill, H.SavePill)
	savePill.TextSize = H.PillTextSize
	hubMenu:Layout(H)
	applyRect(playButton, H.Play)
	applyRect(bossButton, H.BossLine)
	bossButton.TextScaled = false
	bossButton.TextSize = math.max(H.BossTextSize, 16)
	hubState.mount.layout(H)
	if hubState.guide then
		hubState.guide:Layout(inRun and L.Objective or H.Tracker, inRun and L.SmallSize or H.TrackerTextSize, H.Help)
	end
	local helpBottom = readInsets().bottom or 0 -- zone sure du bas (marge TV de la console, DeviceProfile)
	applyRect(helpLine, { x = L.Margin, y = size.Y - helpBottom - L.Margin - 56, w = size.X - 2 * L.Margin, h = 52 })
	L.HubControlsTop = H.ControlsTop -- haut de la pile du bas au bateau : la bulle du tutoriel doit rester au-dessus
	tutorialUI:SetHud(L)
	reviveUI:Layout()
	if endScreenUI then
		endScreenUI:Layout()
	end
end

-- Zoo : un seul « MON ZOO » (ZooUI). L'interface n'affiche que la vue du serveur (ZooView) et n'envoie que des intentions.
local zooUI = ZooUI.new(gui, Remotes:WaitForChild("ZooAction"), function()
	return lastProgress and lastProgress.Coins or 0
end, {
	getZones = function()
		return lastProgress and lastProgress.Zones
	end,
	unlockZone = function(id)
		Remotes:WaitForChild("ZoneUnlock"):FireServer(id)
	end,
	getVariants = function()
		return lastProgress and lastProgress.Variants or {}
	end,
	getLevel = function() -- objectifs du niveau d'ile (bandeau « Objectif : … n/N » de l'ecran d'habitat)
		return lastProgress and lastProgress.Level, lastProgress and lastProgress.Island
	end,
	onPlay = function() -- bouton Jouer de l'ecran d'habitat : meme demande que JOUER au bateau
		hubState.closePanels()
		hubState.requestRun(nil)
	end,
})
-- CALENDRIER DE RETOUR : panneau dedie (vue ZooView.Return du serveur), n'envoie que { action = "returnClaim", day }
local calendarUI = require(Scripts:WaitForChild("CalendarUI")).new(gui, {
	send = function(request)
		Remotes:WaitForChild("ZooAction"):FireServer(request)
	end,
	onClose = function()
		hubState.closePanels()
	end,
	toast = function(msg) -- refus explique localement (jour deja pris, futur, pas de reponse) : jamais de silence
		toast.Show(msg, 2.5)
	end,
})
local hubPanel = HubPanel.new(gui, {
	onClose = function()
		hubState.closePanels()
	end,
	equipSkin = function(species, skinId)
		Remotes:WaitForChild("EquipSkin"):FireServer(species, skinId)
	end,
})
-- ALBUM (refonte C2, R42) : grille de vignettes des especes (apercus 3D, silhouettes), filtres par ile, fiche detaillee.
local albumUI = require(Scripts:WaitForChild("AlbumUI")).new(gui, {
	onClose = function()
		hubState.closePanels()
	end,
})
-- Ecrans dedies (modules MapUI et MissionsUI) : la carte visuelle des 5 iles (fiche par ile) et le bloc-notes des missions.
local mapUI = MapUI.new(gui, {
	formatObjective = QuestModel.formatObjective,
	onClose = function()
		hubState.closePanels()
	end,
	onPlay = function()
		hubState.closePanels()
		hubState.requestRun(nil)
	end,
})
local missionsUI = MissionsUI.new(gui, {
	onClaim = function(id)
		Remotes:WaitForChild("MissionClaim"):FireServer(id)
	end,
	onRefresh = function()
		ProgressRequestRemote:FireServer()
	end,
	onClose = function()
		hubState.closePanels()
	end,
	getCoins = function()
		return lastProgress and lastProgress.Coins or 0
	end,
})
-- Boutique 3D (ShopUI) ; « ÉQUIPER MES SKINS » ouvre le panneau d'equipement (HubPanel « skins »).
local shopUI = ShopUI.new(gui, {
	getProgress = function()
		return lastProgress
	end,
	requestProgress = function()
		ProgressRequestRemote:FireServer()
	end,
	onEquip = function()
		hubState.openPanel("skins")
	end,
	onClose = function() -- croix de la boutique : meme fermeture que les autres panneaux (controles du bateau resynchronises)
		hubState.closePanels()
	end,
})

-- GUIDAGE (retour v95 R4) : tracker d'objectif + pulsation du bouton utile, accueil des menus (cartes, « ? Aide »),
-- carte de la premiere variante. Module facultatif : sans lui le jeu reste jouable.
hubState.guide = (function()
	local ok, module = pcall(function()
		return require(Scripts:WaitForChild("HubGuideUI", 10)).new(gui, {
			getTarget = function(id)
				if id == "Play" then
					return playButton
				elseif id == "Coins" then
					return hubMenu.plus
				elseif id == "Chest" then
					return hubMenu.chest -- coffre gratuit (Retention) : bouton de la barre du haut
				end
				return hubMenu.buttons[id]
			end,
			onSeen = function(flag)
				Remotes:WaitForChild("Guide"):FireServer("Seen", flag)
			end,
			getTop = function()
				return readInsets().top
			end,
			getGuiInset = function() -- retour v98 S1 : decalage reel d'AbsolutePosition (barre Roblox)
				local ok, tl = pcall(function()
					return (GuiService:GetGuiInset())
				end)
				return ok and tl and tl.Y or nil
			end,
		})
	end)
	if not ok then
		warn("[WildRush] HubGuideUI indisponible : " .. tostring(module))
	end
	return ok and module or nil
end)()
function hubState.guideSync(show)
	local g = hubState.guide
	if not g then
		return
	end
	local H = hubState.layout
	local toastBusy = H and H.TrackerShared and toast.Label.Visible
	local raceShown = inRun and active
	pcall(function()
		g:Update(lastProgress, hubState.badges, (show and not toastBusy) or raceShown, show, not raceShown)
		if show and g.flags and not g:IsOpen() and lastProgress then
			-- premiere variante non Base possedee et drapeau « VariantIntro » non pose : carte une seule fois par profil,
			-- montree au bateau (jamais en course ni sur l'ecran de fin) ; la base de comparaison n'avance qu'ici
			local now = lastProgress.Variants
			if hubState.variantBase ~= now then
				g:MaybeVariant(hubState.variantBase or {}, now, Variants.ById, true)
				hubState.variantBase = now
			end
		end
		if show then
			local tut = tutorialUI.state
			g:MaybeOffer(type(tut) ~= "table" or tut.Finished == true, hubMode, hubState.anyPanel())
		end
	end)
end

-- Boutons du bateau + JOUER + ligne du boss (le selecteur de monture suit JOUER). Un panneau ouvert les masque tous.
function hubState.setControls(on)
	hubMenu:SetVisible(on, zooEnabled)
	playButton.Visible = on
	mountPicker.Visible = on
	local bossUnlocked = lastProgress ~= nil and lastProgress.BossUnlocked == true
	bossButton.Visible = on and (bossUnlocked or Launch.on("BOSS_LINE_PERMANENT"))
end
function hubState.anyPanel()
	return zooUI:IsOpen()
		or shopUI:IsOpen()
		or hubPanel:IsOpen()
		or albumUI:IsOpen()
		or calendarUI:IsOpen()
		or hubState.panelMode ~= nil
end
-- Etat unique des controles du bateau : visibles seulement au bateau, sans panneau, sans ecran de fin ni retour en cours.
function hubState.sync()
	-- audit G6 : tutoriel annonce par le serveur et course d'entrainement pas encore partie (~0,6 s) : hub non cliquable.
	-- Borne a TUTORIAL_HOLD s (jamais de hub bloque si la course ne part pas ; PASSER reste disponible).
	local tutorialHold = hubState.tutorialHold ~= nil
		and os.clock() < hubState.tutorialHold
		and not (type(tutorialUI.state) == "table" and tutorialUI.state.Finished == true)
	local show = (hubMode and not inRun and not hubState.anyPanel() and hubState.returning == nil)
		and not (endScreenUI and endScreenUI:IsVisible())
		and not tutorialHold
	hubState.setControls(show)
	-- retour v98 S3 : sur l'ecran de fin, le compteur de pieces du bateau est cache (le panneau donne le total) ;
	-- il chevauchait la distance en haut a gauche
	hud.Coins.Visible = not (endScreenUI and endScreenUI:IsVisible())
	if hubState.refreshSavePill then
		hubState.refreshSavePill()
	end
	hubState.guideSync(show)
	if hubState.padNav then
		hubState.padNav:Sync() -- manette : selection du bouton principal de l'ecran courant (PadNav)
	end
end
hubState.TUTORIAL_HOLD = 5 -- s : duree maximale du masquage du hub avant le depart de l'entrainement
function hubState.holdForTutorial()
	local wasHolding = hubState.tutorialHold ~= nil and os.clock() < hubState.tutorialHold
	hubState.tutorialHold = os.clock() + hubState.TUTORIAL_HOLD
	if not wasHolding then
		hubState.closePanels() -- un panneau ouvert juste avant est referme (closePanels resynchronise)
	end
end
-- Garde-fou du depart de l'entrainement (retour v124 : joueur reste sur le sol de secours, sans course ni bateau). Si le
-- tutoriel est annonce et qu'aucune course n'est partie 4 s apres, le client DEMANDE la course (remote Run : le serveur
-- decide seul du mode, « Tutorial » tant que l'etat serveur n'est pas termine). Une demande toutes les 4 s, 6 au plus,
-- seulement avant la toute premiere course de la session, jamais sur l'ecran de fin ni avec un panneau ouvert.
function hubState.tutorialWatchdog()
	local state = tutorialUI.state
	local waiting = hubState.runs == 0
		and not inRun
		and type(state) == "table"
		and state.Finished ~= true
		and not (endScreenUI and endScreenUI:IsVisible())
	if not waiting then
		hubState.tutorialWaitSince = nil
		return
	end
	local now = os.clock()
	hubState.tutorialWaitSince = hubState.tutorialWaitSince or now
	if
		now - hubState.tutorialWaitSince >= 4
		and now - (hubState.tutorialAskedAt or -math.huge) >= 4
		and (hubState.tutorialAsks or 0) < 6
	then
		hubState.tutorialAskedAt = now
		hubState.tutorialAsks = (hubState.tutorialAsks or 0) + 1
		hubState.requestRun() -- anti-rebond ButtonGuard comme JOUER
	end
end
function hubState.renderPanels()
	local mapShown = mapUI:Render(hubState.panelMode == "map", lastProgress)
	if hubState.panelMode == "missions" then
		missionsUI:Open(lastProgress)
	else
		missionsUI:Close()
	end
	if hubPanel:IsOpen() then
		hubPanel:Render(lastProgress, mapShown)
	end
	if albumUI:IsOpen() then
		albumUI:Render(lastProgress) -- recree les apercus seulement si l'album a change (signature)
	end
end
function hubState.openPanel(mode)
	hubState.closePanels()
	if mode == "zoo" then
		zooUI:Open()
	elseif mode == "shop" then
		shopUI:Open()
	elseif mode == "collection" then
		albumUI:Open(lastProgress)
	elseif mode == "calendar" then
		calendarUI:Open()
	elseif mode == "missions" or mode == "map" then
		hubState.panelMode = mode
		if mode == "map" then
			hubPanel:Open("map", lastProgress) -- repli si l'ecran de carte n'a pas d'etape
		end
	else
		hubPanel:Open(mode, lastProgress)
	end
	hubState.renderPanels()
	hubState.sync()
	ProgressRequestRemote:FireServer()
end
function hubState.closePanels()
	hubState.panelMode = nil
	hubPanel:Close()
	albumUI:Close()
	calendarUI:Close()
	mapUI:Hide()
	missionsUI:Close()
	if zooUI:IsOpen() then
		zooUI:Close()
	end
	if shopUI:IsOpen() then
		shopUI:Close()
	end
	hubState.sync()
end
-- fermetures par les croix des modules (ZooUI, ShopUI) : les controles du bateau reviennent tout de suite
for _, ui in ipairs({ zooUI, shopUI }) do
	local baseClose = ui.Close
	ui.Close = function(self, ...)
		baseClose(self, ...)
		hubState.sync()
	end
end
-- ENCLOS CLIQUABLES (D1/D2, IMPL-ENCLOS-CLIC) : clic, toucher ou manette sur un enclos du bateau -> ecran « Habitat des
-- X » de ZooUI (enclos verrouille / libre : carte simple) ; plus d'etiquette NOUVEAU dans les enclos (T4). Aucun
-- reseau ; rien quand l'interface est touchee ou qu'un panneau est ouvert (JOUER visible = bateau selectionnable).
hubState.pens = (function()
	local ok, module = pcall(function()
		local uis = game:GetService("UserInputService")
		return require(Scripts:WaitForChild("PenSelect", 10)).start({
			player = player,
			gui = gui,
			UserInputService = uis,
			RunService = RunService,
			inHub = function()
				return hubMode and not inRun
			end,
			canPick = function()
				return hubMode and not inRun and playButton.Visible
			end,
			isPanelOpen = function()
				return zooUI:IsOpen()
			end,
			open = function(info)
				hubState.closePanels()
				zooUI:OpenPen(info)
				hubState.sync()
			end,
			page = function(info)
				HubEnterRemote:FireServer(info.Next) -- pont suivant (> 24 enclos, IMPL-ENCLOS-MANQUANTS)
			end,
			getVariants = function()
				return lastProgress and lastProgress.Variants or {}
			end,
			guiAt = function(x, y)
				local pg = player:FindFirstChildOfClass("PlayerGui")
				return pg and pg:GetGuiObjectsAtPosition(x, y) or {}
			end,
			isMouse = function()
				local okT, t = pcall(function()
					return uis:GetLastInputType()
				end)
				return not okT or t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.MouseButton1
			end,
			sync = function()
				hubState.sync()
			end,
		})
	end)
	if not ok then
		warn("[WildRush] PenSelect indisponible : " .. tostring(module))
	end
	return ok and module or nil
end)()
-- MANETTE (audit G2) : selection posee sur le bouton principal de l'ecran (JOUER, REJOUER, seconde chance, panneau) ;
-- A active, B ferme le panneau ou refuse le revive ; rien quand le dernier type d'entree n'est pas une manette.
hubState.padNav = (function()
	if not GuiService then
		return nil -- banc d'essai sans GuiService : aucune selection possible
	end
	local ok, module = pcall(function()
		local PadNavM = require(Scripts:WaitForChild("PadNav", 10))
		local nav = PadNavM.new({
			GuiService = GuiService,
			UserInputService = game:GetService("UserInputService"),
			resolve = function()
				if pauseUI.State == "paused" and pauseUI.Resume.Visible then
					return "pause", pauseUI.Resume, pauseUI.Veil -- pause solo : A sur REPRENDRE (sinon la manette restait bloquee)
				elseif hubState.guide and hubState.guide:IsOpen() and hubState.guide.next then
					return "guide", hubState.guide.next, hubState.guide.card -- accueil des menus : A = Suivant, B = Passer
				elseif reviveUI:IsVisible() then
					local main = (reviveUI.coins.Visible and reviveUI.coinsEnabled and reviveUI.coins)
						or (reviveUI.buy.Visible and reviveUI.buy)
						or reviveUI.skip
					return "revive", main, reviveUI.frame
				elseif endScreenUI and endScreenUI:IsVisible() then
					return "end", endScreenUI.retry, endScreenUI.frame
				elseif zooUI:IsOpen() then
					return "zoo", PadNavM.pickButton(zooUI.root), zooUI.root
				elseif shopUI:IsOpen() then
					return "shop", PadNavM.pickButton(shopUI.root), shopUI.root
				elseif albumUI:IsOpen() then
					return "album", PadNavM.pickButton(albumUI.root), albumUI.root
				elseif calendarUI:IsOpen() then
					return "calendar", calendarUI.claim, calendarUI.root
				elseif hubState.panelMode == "missions" then
					return "missions", PadNavM.pickButton(missionsUI.pad), missionsUI.pad
				elseif mapUI:IsOpen() then
					return mapUI:PadContext(), mapUI:PadTarget(), mapUI.screen -- carte : l'ile actuelle (cycle des iles) ; fiche : Y aller
				elseif hubPanel:IsOpen() then
					return "panel", PadNavM.pickButton(hubPanel.panel), hubPanel.panel
				elseif hubState.pens and hubState.pens:PadTarget() then
					return "pens", hubState.pens:PadTarget() -- enclos choisi aux gachettes : A ouvre, B rend JOUER
				elseif hubMode and not inRun and playButton.Visible then
					return "hub", playButton
				end
				return nil, nil -- course (A = saut) ou transition
			end,
			onBack = function(context)
				if context == "revive" then
					RunRemote:FireServer("DeclineRevive") -- meme demande que la croix de « Continuer ? »
					return true
				elseif context == "pause" then
					pauseUI:Request(false) -- B pendant la pause : reprise (compte a rebours du serveur)
					return true
				elseif context == "guide" then
					return false -- B passe la carte du guide (gestionnaire Echap / B ci-dessous)
				elseif context == "pens" then
					hubState.pens:ClearPad()
				elseif context == "mapsheet" then
					mapUI:CloseSheet() -- B ferme d'abord la fiche d'ile, puis (second appui) la carte
					return true
				elseif context == "maprewards" then
					mapUI.rewards:Close() -- B ferme l'ecran des caisses, la carte reste
					return true
				elseif context ~= "hub" and context ~= "end" then
					hubState.closePanels()
					return true
				end
				return false
			end,
		})
		return nav:Start()
	end)
	if not ok then
		warn("[WildRush] PadNav indisponible : " .. tostring(module))
	end
	return ok and module or nil
end)()
-- Echap (clavier, retour v95 R11) : ferme le panneau ouvert (Zoo, Missions, Carte, Album, Caisses, Boutique), comme la
-- croix et le B de la manette. Roblox peut aussi ouvrir son menu sur Echap : le panneau est ferme dans tous les cas.
pcall(function()
	game:GetService("UserInputService").InputBegan:Connect(function(input)
		local isBack = input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB
		if isBack and hubState.guide and hubState.guide:IsOpen() then
			hubState.guide:_advance("skip") -- carte du guide ouverte : Echap / B la passent
		elseif input.KeyCode == Enum.KeyCode.Escape and mapUI:RewardsOpen() then
			mapUI.rewards:Close() -- ecran des caisses ouvert : Echap le ferme, la carte reste
		elseif input.KeyCode == Enum.KeyCode.Escape and mapUI:SheetOpen() then
			mapUI:CloseSheet() -- fiche d'ile ouverte : Echap la ferme, la carte reste
		elseif input.KeyCode == Enum.KeyCode.Escape and hubState.anyPanel() then
			hubState.closePanels()
		end
	end)
end)
-- filet de securite : l'etat des controles est recalcule 4 fois par seconde (jamais de JOUER sous un panneau)
do
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 0.25 then
			acc = 0
			hubState.sync()
			hubState.tutorialWatchdog()
		end
	end)
end

endScreenUI = EndScreenUI.new(gui, {
	getProgress = function()
		return lastProgress
	end,
	zooEnabled = function()
		return zooEnabled
	end,
	onRetry = function()
		hubState.requestRun(nil) -- REJOUER : l'ecran reste affiche jusqu'au depart, un double clic n'envoie qu'une demande
	end,
	onHub = function()
		-- jamais d'ecran vide : indicateur « RETOUR AU ZOO… » jusqu'a l'evenement Hub (8 s au plus, puis l'ecran revient)
		endScreenUI:Hide()
		local stamp = os.clock()
		hubState.returning = stamp
		hubState.returnVeil.Visible = true
		HubEnterRemote:FireServer()
		task.delay(8, function()
			if hubState.returning == stamp then
				hubState.returning = nil
				hubState.returnVeil.Visible = false
				if not hubMode and not inRun then
					endScreenUI:Open() -- ouverture complete (opaque, etat final force)
				end
				hubState.sync()
			end
		end)
	end,
	onMount = function()
		endScreenUI:Hide()
		HubEnterRemote:FireServer() -- le selecteur de monture est au bateau, au-dessus de JOUER
	end,
	onZoo = function()
		if zooEnabled then
			endScreenUI:Hide()
			HubEnterRemote:FireServer()
			hubState.openPanel("zoo")
		end
	end,
})

layoutHud()
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutHud)

hubButtons.Zoo.Activated:Connect(function()
	hubState.openPanel("zoo")
end)
hubButtons.Shop.Activated:Connect(function()
	hubState.openPanel("shop")
end)
hubMenu.plus.Activated:Connect(function()
	hubState.openPanel("shop")
end)
hubButtons.Missions.Activated:Connect(function()
	hubState.openPanel("missions")
end)
hubButtons.Map.Activated:Connect(function()
	hubState.openPanel("map")
end)
hubButtons.Collection.Activated:Connect(function()
	hubState.openPanel("collection")
end)
hubButtons.Calendar.Activated:Connect(function()
	hubState.openPanel("calendar")
end)
-- COFFRE GRATUIT (Retention) : seule l'intention part ; montant, minuteur et verrous sont decides par le serveur
hubMenu.chest.Activated:Connect(function()
	if not hubState.guard:try("Chest") then
		return -- double clic : une seule demande
	end
	Remotes:WaitForChild("ZooAction"):FireServer({ action = "freeChest" })
end)
bossButton.Activated:Connect(function()
	if lastProgress and lastProgress.BossUnlocked then
		hubState.launchRun("Boss")
	else
		toast.Show(
			string.format(
				"BOSS : TERMINE L’ÎLE (%d/%d OBJECTIFS)",
				lastProgress and lastProgress.BossOwned or 0,
				lastProgress and lastProgress.BossNeeded or 1
			)
		)
	end
end)
-- DEPART AU CANON (refonte C1, LaunchCannon) : au zoo, JOUER joue l'animation du canon de la proue puis demande le depart
-- (remote Run inchange, le serveur decide) ; sans canon ou hors zoo : demande directe comme avant.
hubState.launch = (function()
	local ok, module = pcall(function()
		local m = require(Scripts:WaitForChild("LaunchCannon", 10))
		m.start(player, {
			request = function(mode)
				RunRemote:FireServer(mode)
			end,
			onFire = function()
				playSound("Cannon")
			end,
			setUiHidden = function(hidden)
				gui.Enabled = not hidden
			end,
			cover = function(alpha, time)
				if hubState.zoo and hubState.zoo.veilTo then
					hubState.zoo.veilTo(alpha, time)
				end
			end,
		})
		return m
	end)
	if not ok then
		warn("[WildRush] LaunchCannon indisponible : " .. tostring(module))
	end
	return ok and module or nil
end)()
function hubState.launchRun(mode)
	if not hubState.guard:try("Run") then
		return -- double clic sur JOUER / BOSS : la premiere demande (ou le canon) est deja partie
	end
	if hubMode and not inRun and hubState.launch then
		local ok, played = pcall(hubState.launch.play, mode)
		if ok and played then
			return
		end
	end
	RunRemote:FireServer(mode)
end
playButton.Activated:Connect(function()
	hubState.launchRun(nil)
end)

-- CAMERA : vue du dessus inclinee (CameraRig.Profile : 40 degres, champ 38, retours v98 S5), derriere et au-dessus du cavalier,
-- cap fixe vers l'avant (CameraRig, pur). Cavalier a ~0,60 de la hauteur d'ecran ; distance selon portrait mobile / paysage PC.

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
		-- parcelles affichees (cadrage du zoo : HubCamera.frameZoo, opts.Slots)
		hubState.slots = boat:GetAttribute("PenSlots") or boat:GetAttribute("PenCount")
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

-- Classe d'ecran du cadrage du zoo (DeviceProfile : console = zone sure 5 %) ; repli sur la taille d'ecran (HubCamera).
function hubState.deviceClass()
	local ok, cls = pcall(function()
		local DeviceProfile = require(WildRush:WaitForChild("DeviceProfile"))
		return DeviceProfile.fromServices(game:GetService("UserInputService"), GuiService, workspace.CurrentCamera).Class
	end)
	return ok and cls or nil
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

local cam = {
	snap = true, -- recalage immediat aux transitions (bateau <-> course) : jamais de plongeon de 160 studs
	state = CameraRig.newState(),
	rig = nil,
	rigFor = nil,
}
RunService:BindToRenderStep("WildRushCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	-- toujours Scriptable, meme sans personnage (respawn) : jamais de flash de la camera par defaut de Roblox
	camera.CameraType = Enum.CameraType.Scriptable
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or raceFX.photoMode then
		return -- pas de racine : CFrame inchangee ; photo : vue figee
	end
	if hubMode and hubCenter then
		-- ZOO (hors course) : vue de trois-quarts (HubCamera.Profile : elevation ~32 degres en paysage, ~42 en portrait),
		-- bateau en long cadre dans la ZONE LIBRE de l'interface (HudLayout.hubFree) ; aucune piece entre la camera et le
		-- zoo (HubCamera.frameZoo, pur) ; les pieces qui genent encore deviennent translucides pour ce joueur seulement.
		-- Mouvement lent (HubCamera.motion : roulis / tangage <= 1,5 degre, rotation lente, respiration) sans bruit.
		local now = os.clock()
		if cam.snap or now >= hubState.frameAt or not hubState.frame then
			hubState.frameAt = now + 0.25
			if cam.snap or now >= hubState.boxesAt then
				hubState.boxesAt = now + 2
				hubState.refreshBoxes()
			end
			local vs = camera.ViewportSize
			local vw, vh = gui.AbsoluteSize.X, gui.AbsoluteSize.Y
			if vs and vs.X > 50 and vs.Y > 50 then
				vw, vh = vs.X, vs.Y
			end
			if cam.snap or not hubState.camClass then
				hubState.camClass = hubState.deviceClass() or "?"
			end
			local c = hubCenter
			hubState.frame = HubCamera.frameZoo(
				{ x = c.X, y = c.Y, z = c.Z },
				hubState.span or 62,
				hubState.boxes,
				vw,
				vh,
				{
					Slots = hubState.slots,
					Free = nil, -- bateau centre sur tout l'ecran (retour v122 : angle de base)
					Class = hubState.camClass,
				}
			)
			hubState.fadeBlockers(hubState.frame.Blockers)
		end
		local fr = HubCamera.animate(hubState.frame, HubCamera.motion(now, hubState.frame.Class))
		local look = Vector3.new(fr.Look.x, fr.Look.y, fr.Look.z)
		local desired = CFrame.lookAt(Vector3.new(fr.Position.x, fr.Position.y, fr.Position.z), look)
			* CFrame.Angles(0, 0, fr.Roll or 0)
		camera.CFrame = cam.snap and desired or camera.CFrame:Lerp(desired, math.clamp(dt * 6, 0, 1))
		camera.Focus = CFrame.new(look) -- camera scriptee : le moteur detaille l'eclairage et les ombres autour du Focus
		cam.snap = false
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
	if cam.rigFor ~= key then
		cam.rig, cam.rigFor = CameraRig.rig(vw, vh), key
	end
	if cam.snap then
		CameraRig.snap(cam.state)
	end
	-- cible : pose lissee de RideFX (meme source que la monture et le cavalier, sans balancement cosmetique), mise a jour
	-- dans la meme image juste avant (RenderPriority.Camera - 2) ; sinon la racine (bateau, ejection, RideFX indisponible)
	local focus = rideFX and rideFX.Focus
	local rp = root.Position
	local target = focus or { x = rp.X, y = rp.Y, z = rp.Z }
	local pose = CameraRig.step(cam.state, target, dt, cam.rig)
	local desired = CFrame.lookAt(
		Vector3.new(pose.Position.x, pose.Position.y, pose.Position.z),
		Vector3.new(pose.Look.x, pose.Look.y, pose.Look.z)
	)
	local targetFov = fovTarget - BASE_FOV + cam.rig.Fov -- champ du profil (portrait / paysage) + elan du saut
	local animalPos, recovering = raceFX:CameraFocus()
	if animalPos then
		-- zoom sur l'animal capture pendant le ralenti (drapeau DISCOVERY_ZOOM ; la course continue derriere)
		desired = CFrame.lookAt(animalPos + Vector3.new(0, 4, 12), animalPos + Vector3.new(0, 1.5, 0))
		targetFov = GameConfig.Discovery.ZoomFov
	end
	if cam.snap then
		camera.CFrame = desired
		camera.FieldOfView = targetFov
	elseif animalPos or recovering then
		camera.CFrame = camera.CFrame:Lerp(desired, math.clamp(dt * 8, 0, 1))
	else
		camera.CFrame = desired -- le lissage est deja fait par CameraRig
	end
	cam.snap = false
	local shakeX, shakeY = CameraStabilizer.shakeOffset(shakeState, dt)
	if shakeX ~= 0 or shakeY ~= 0 then
		camera.CFrame = camera.CFrame * CFrame.new(shakeX, shakeY, 0)
	end
	camera.FieldOfView = camera.FieldOfView + (targetFov - camera.FieldOfView) * math.clamp(dt * 6, 0, 1)
	-- Focus : sans lui, une camera Scriptable garde le Focus du point d'apparition (lobby / bateau, 160+ studs plus haut) et le
	-- moteur y concentre l'eclairage, les ombres et le detail ; on le pose sur le point vise de la course.
	camera.Focus = CFrame.new(pose.Look.x, pose.Look.y, pose.Look.z)
	riderVisibility.step(character, dt)
	bossHud:Step()
	fx:Ambient(root, dt, rideActive and not hubMode)
	local valid, changed = fx:Update(root)
	if changed then
		targetLabel.Text = valid and Controls.text("Target", Controls.inputKind()) or "AUCUNE CIBLE" -- par appareil
	end
end)

-- DETAILS DE LA REFERENCE (tous LOCAUX et cosmetiques, modules facultatifs : un echec de chargement les desactive sans
-- toucher au jeu) : chapeau / poncho / anneau de lasso du cavalier.
do
	local function optional(name)
		local ok, mod = pcall(function()
			return require(Scripts:WaitForChild(name, 10))
		end)
		if not ok then
			warn(name .. " indisponible : " .. tostring(mod))
			return nil
		end
		return mod
	end
	-- R9 (refonte A) : plus de marqueurs de danger « ! » pres des obstacles (module supprime)
	-- fluidite (A) : faune d'ambiance (troupeaux de buffles voxel sombres, non domptables) SUPPRIMEE : seuls les animaux
	-- atterrissables du Spawner, la monture et son ombre restent au sol
	local RiderGearModule = optional("RiderGear")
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
	-- apres RideFX (Camera - 2) : l'anneau suit la pose lissee, le bras leve l'emporte sur la pose assise
	RunService:BindToRenderStep("WildRushDetails", Enum.RenderPriority.Camera.Value - 1, function(dt)
		if gear then
			local ok, err = pcall(gear.Step, gear, dt)
			if not ok then
				gear = nil
				warn("RiderGear : " .. tostring(err))
			end
		end
	end)
end

-- VISIBILITE : HUD de course force cache au bateau et sur l'ecran de fin (HudLayout.raceHud, pur), puis drapeaux Launch.
hubState.raceHud = {
	Distance = hud.Distance,
	Anger = anger.Bar,
	Pause = pauseButton,
	Photo = raceFX.photoButton,
	Lanes = bossHud.strip,
	BossInfo = bossHud.info,
	Target = targetLabel,
}
hubState.raceFlags = { Anger = "ANGER_BAR", Photo = "PHOTO", Target = "TARGET_BANNER", Pause = "PAUSE_BUTTON" }
function hubState.applyRaceHud(mode)
	for name, visible in pairs(HudLayout.raceHud(mode)) do
		local obj = hubState.raceHud[name]
		local flag = hubState.raceFlags[name]
		if obj and visible ~= nil then
			obj.Visible = visible and (flag == nil or Launch.on(flag))
		end
	end
	hud.Season.Visible = Launch.on("SEASON_COUNTER") and mode ~= "end"
end
function hubState.refreshSavePill()
	if hubState.ephemeral and not hubState.saveFailed then
		savePill.Text = "Mode test Studio : rien n’est sauvegardé"
		savePill.BackgroundColor3 = UiKit.UI.PanelDeep -- style unique des menus (retour v98 S14), discret
	else
		savePill.Text = HudLayout.SaveUnavailableText
		savePill.BackgroundColor3 = Color3.fromRGB(150, 45, 40)
	end
	-- retour v98 S2/S14 : jamais par-dessus un panneau ni l'ecran de fin (une seule barre de titre a l'ecran)
	savePill.Visible = (hubState.saveFailed or hubState.ephemeral == true)
		and not inRun
		and not hubState.anyPanel()
		and not (endScreenUI and endScreenUI:IsVisible())
end
hubState.applyRaceHud("hub")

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

-- Atterrissage en selle (canon, animal, retour en selle) : RideFX joue la compression et la poussiere quand la monture est
-- visible ; sans RideFX (repli), seule la poussiere est jouee. Aucune secousse de camera. ground = point au sol.
local function landing(kind, ground)
	if rideFX then
		pcall(rideFX.Landing, rideFX, kind)
	elseif typeof(ground) == "Vector3" then
		fx:LandDust(ground, kind == "cannon" and 1 or 0.8)
	end
end

-- Fin de vol (capture, retombee, revive, fin) : effets retires, champ de vision normal.
local function endFlight(pos)
	fx:End(pos)
	fovTarget = BASE_FOV
	targetLabel.Visible = false
end

local function onRunEnded(data)
	tameRing:Cancel()
	active = false
	rideActive = false
	bossHud:Clear()
	controls:Clear()
	endFlight()
	raceFX:StopDiscovery()
	raceFX:SetRunning(false)
	pauseUI:Reset()
	pauseButton.Visible = false
	helpLine.Visible = false
	tutorialUI:SetRunning(false)
	inRun = false
	hubState.applyRaceHud("end") -- retour v98 S3 : distance du HUD cachee (le panneau de fin l'affiche)
	hud.Distance.Text = HudLayout.distanceText(data.Distance)
	hubState.refreshSavePill()
	layoutHud()
	toast.Clear() -- l'ecran de fin dit tout : aucun doublon dans le message
	setCoins(data.Coins)
	if data.Tutorial and data.Reason == "TutorialDone" then
		-- arrivee (ou PASSER) de la course d'entrainement : « Bravo ! » puis retour au hub (ni ecran de fin ni bouton de course)
		playSound("Capture")
		tutorialUI:ShowBravo()
		hubState.sync()
		return
	end
	playSound("Crash")
	ProgressRequestRemote:FireServer()
	playButton.Text = "REJOUER"
	endScreenUI:Show(data)
	endScreenUI:Layout()
	hubState.sync()
end

UpdateRemote.OnClientEvent:Connect(function(action, data)
	if action == "Loaded" or action == "Progress" then
		-- signal « client pret » de l'ecran de chargement (ReplicatedFirst/Loading, LoadingPlan.READY_ATTR) : donnees du
		-- joueur recues ; pose une seule fois, protege (aucun RemoteEvent nouveau)
		pcall(function()
			if player:GetAttribute("WildRushReady") ~= true then
				player:SetAttribute("WildRushReady", true)
			end
		end)
	end
	if action == "Loaded" then
		zooEnabled = not data.ZooPaused
		setCoins(data.Coins)
		hubState.saveFailed = data.SaveFailed == true
		hubState.ephemeral = data.Ephemeral == true -- mode test Studio : profil temporaire, pastille discrete
		hubState.refreshSavePill()
		hubState.sync()
	elseif action == "Progress" then
		lastProgress = data
		-- especes deja capturees : plus de « NOUVEAU » au-dessus de leurs animaux sauvages (v98 S9, local, sans reseau)
		pcall(function()
			require(Scripts:WaitForChild("NewBadge")).setOwned(data.Discovered, data.Variants)
		end)
		hubState.mount.update()
		setCoins(data.Coins)
		hud.Season.Text = "SAISON : " .. HudText.coins(data.SeasonPoints or 0)
		hubState.badges = hubMenu:Update(data) -- pastilles rouges (missions a reclamer, caisses a ouvrir, recette du zoo)
		-- premiere variante capturee : carte au retour au bateau (hubState.guideSync, audit v97 : les captures arrivent EN
		-- course, la comparaison avec la vue precedente ne voyait donc jamais la nouvelle variante une fois au bateau)
		if data.BossUnlocked then
			bossButton.Text = "BOSS : " .. QuestModel.upper(tostring(data.BossName or "Lion ancestral"))
			bossButton.BackgroundColor3 = Color3.fromRGB(190, 60, 45)
		else
			bossButton.Text = string.format("BOSS : %d/%d OBJECTIFS", data.BossOwned or 0, data.BossNeeded or 1)
			bossButton.BackgroundColor3 = Color3.fromRGB(90, 90, 90)
		end
		hubState.renderPanels()
		if zooUI:IsOpen() then
			zooUI:Render()
		end
		if endScreenUI:IsVisible() then
			endScreenUI:Refresh() -- points de saison et objectifs avances : connus quand la vue Progress arrive apres la course
		end
		hubState.sync()
	elseif action == "GuideFlags" then
		if hubState.guide then
			hubState.guide:OnFlags(data)
		end
		hubState.sync()
	elseif action == "Tutorial" then
		if type(data) == "table" and data.Finished ~= true and not inRun then
			hubState.holdForTutorial() -- tutoriel en cours, hors course : la course d'entrainement va partir
		end
		tutorialUI:OnState(data)
	elseif action == "ZooView" then
		zooUI:OnView(data)
		calendarUI:OnView(data)
	elseif action == "ZooResult" then
		-- calendrier d'abord (U2) : une erreur de l'ecran du zoo ne doit jamais avaler le message de la reclamation
		local calendarMsg = calendarUI:OnResult(data)
		if calendarMsg then
			toast.Show(calendarMsg, 2.5)
		end
		pcall(zooUI.OnResult, zooUI, data)
	elseif action == "MissionsDone" then
		playSound("Mission")
		hubMenu:MarkMissions() -- pastille sur MISSIONS au lieu d'un bandeau en course
	elseif action == "Hub" then
		hubMode = data.Enabled == true
		if data.Tutorial == true then
			hubState.holdForTutorial() -- annonce du serveur : depart automatique de l'entrainement imminent
		end
		if hubMode then
			Env.set("hub")
			if RenderDiag then
				pcall(RenderDiag.stop)
			end
		end
		if hubMode and hubState.guide and hubState.guide.flags == nil then
			Remotes:WaitForChild("Guide"):FireServer("Flags") -- drapeaux d'interface (accueil des menus deja vu ?)
		end
		hubCenter = data.Center
		hubState.span = data.Span
		cam.snap = true
		hubState.frame = nil
		if hubState.zoo then
			pcall(hubState.zoo.setMode, hubMode and "hub" or "run", hubMode and data or nil)
		end
		hubState.returning = nil
		hubState.returnVeil.Visible = false
		controls:DisableDefaultControls() -- personnage ancre au bateau : le joystick Roblox ne servirait a rien
		if hubMode then
			inRun = false
			endScreenUI:Hide()
			hubState.applyRaceHud("hub") -- au bateau : ni distance, ni colere, ni lasso, ni photo
			hubState.refreshSavePill()
			layoutHud()
			tutorialUI:SetRunning(false)
			toast.Clear() -- au bateau, l'ecran reste degage : le message n'apparait que pour une nouvelle
			toast.ShowPending() -- sauf un message garde pendant l'entrainement (bonus de depart)
		end
		pauseUI:Reset()
		pauseButton.Visible = false
		hud.Distance.Visible = false
		raceFX:SetRunning(false)
		playButton.Text = "JOUER"
		hubState.sync()
	elseif action == "RunStarted" then
		if hubState.launch then
			pcall(hubState.launch.onRunStarted) -- fin de l'animation du canon (le serveur a lance la course)
		end
		gui.Enabled = true
		Env.set("run")
		if hubState.zoo then
			-- R8 v95 : voile pose jusqu'a ce que la NOUVELLE piste soit la (sol sous le cavalier + monture, 1,5 s au plus),
			-- puis fondu : en rejouant vite, la camera ne montre jamais la plaine vide (zone grise) de la piste en transit
			pcall(hubState.zoo.revealRun)
		end
		cam.snap = true
		riderVisibility.Next = 0 -- cavalier et monture rendus opaques des la premiere image
		if RenderDiag then
			local tutorialRun = data.Tutorial == true
			pcall(RenderDiag.start, {
				Player = player,
				GetRig = function()
					return cam.rig
				end,
				GetState = function()
					return { InRun = inRun, HubMode = hubMode, Tutorial = tutorialRun }
				end,
				Scenery = Env.ByName.SceneryClient,
				Lighting = Env.ByName.BiomeLighting,
			})
		end
		inRun = true
		hubState.tutorialHold = nil
		hubState.tutorialRun = data.Tutorial == true -- course d'entrainement (messages gardes pour le retour au zoo)
		hubMode = false
		active = true
		rideActive = true
		hubState.returning = nil
		hubState.returnVeil.Visible = false
		controls:Clear() -- gestes et touches remis a zero a chaque depart (doigt fantome, Alt-Tab)
		controls:DisableDefaultControls()
		layoutHud()
		hubState.applyRaceHud("run")
		hubState.refreshSavePill()
		pauseUI:Reset()
		pauseButton.Visible = Launch.on("PAUSE_BUTTON") -- pause solo validee par le serveur (PauseUI, PauseRules)
		hud.Distance.Visible = true
		hud.Distance.Text = HudLayout.distanceText(0)
		endScreenUI:Reset(lastProgress, tonumber(data.Best)) -- vue Progress avant la course : objectifs de depart
		reviveUI:Hide() -- une offre restee ouverte ne doit pas survivre au depart d'une nouvelle course
		HudText.reset(coinsHud.State) -- le total de depart est la base : aucun faux gain « (+N) »
		coinsHud.Hide()
		hubState.closePanels()
		if hubState.guide then
			-- audit v97 : une carte du guide (voile plein ecran Active, ZIndex 70) ne survit jamais au depart d'une course ;
			-- un accueil des menus interrompu (drapeau non pose) sera repropose au prochain retour au bateau
			pcall(hubState.guide.Close, hubState.guide)
		end
		toast.Clear()
		playSound("Start")
		raceFX:SetRunning(true)
		tutorialUI:SetRunning(true)
		setCoins(data.Coins)
		anger.Set(0)
		hubState.runs += 1
		-- aide des commandes : deux premieres courses de la session, hors tutoriel (la bulle s'en charge), 4 s
		if data.Tutorial ~= true and hubState.runs <= 2 then
			helpLine.Text = Controls.HELP[Controls.inputKind()] or Controls.HELP.Pc -- deux lignes (Guide.HELP)
			helpLine.Visible = true
			local runStamp = hubState.runs
			task.delay(4, function()
				if hubState.runs == runStamp then
					helpLine.Visible = false
				end
			end)
		end
		-- rappel unique de la regle (3 s) a la premiere vraie course de la session : un saut libre fait perdre (audit G7)
		local reminder = Controls.ruleReminder(hubState, data.Tutorial == true)
		if reminder then
			toast.Show(reminder, Controls.RULE_REMINDER_SECONDS)
		end
		hubState.sync()
	elseif action == "Hud" then
		hud.Distance.Text = HudLayout.distanceText(data.Distance)
		setCoins(data.Coins)
		anger.Set(data.Anger)
	elseif action == "Cannon" then
		-- arrivee du tir : le cavalier se pose en selle (LandingPose). Plus de secousse ni d'explosion doree ici : le tir
		-- lui-meme secoue deja la camera (LaunchSeq), l'atterrissage doit rester lisible et la camera stable.
		playSound("Cannon")
		local def = AnimalConfig.Animals[data and data.Animal or ""]
		local seat = (def and def.RideHeight or 5) + GameConfig.SeatHeight
		landing("cannon", data and typeof(data.Pos) == "Vector3" and data.Pos - Vector3.new(0, seat, 0) or nil)
	elseif action == "Tantrum" then
		-- colere pleine : la monture se secoue (RideFX/RideAnim via l'attribut Tantrum) ; la course CONTINUE. Effet propre
		-- a l'espece (v98 S13, AngerProfiles) : secousse de camera dosee et texte court (ruades, projection, emballement...)
		local prof = require(WildRush:WaitForChild("AngerProfiles")).get(tostring(data and data.Animal or ""))
		CameraStabilizer.shake(shakeState, prof.Shake or 0.3, 0.5) -- court et doux
		if prof.Label and not (inRun and hubState.tutorialRun) then
			toast.Show(prof.Label, 1.2)
		end
		anger.Tantrum(tonumber(data and data.Duration) or 1.2)
		if data and typeof(data.Pos) == "Vector3" then
			fx:Impact(data.Pos) -- petit eclat de cubes et de poussiere aux sabots
		end
	elseif action == "Leap" then
		playSound("Leap")
		controls:OnLeap()
		fx:Begin(data.Radius)
		fovTarget = CameraRig.leapFov(data.Speed or 38, BASE_FOV) -- v98 S5 : +1..3 degres (avant +3,2..8,8 sur 55)
		targetLabel.Text = "AUCUNE CIBLE"
		targetLabel.Visible = Launch.on("TARGET_BANNER")
	elseif action == "Target" then
		-- cible du plongeon choisie par le serveur : surlignee en jaune (Highlight unique de FlightFX)
		fx:SetTarget(data.Valid and typeof(data.Pos) == "Vector3" and data.Pos or nil)
		if data.Valid then
			playSound("Target")
		end
	elseif action == "Remount" then
		-- retombee sans animal (entrainement) : de retour en selle, la course continue
		endFlight()
		landing("remount")
		-- pendant l'entrainement, la bulle remplace le message : le rate s'affiche DANS la bulle (audit G5)
		if not tutorialUI:Flash("RATÉ : DE RETOUR EN SELLE", 1.6) then
			toast.Show("RATÉ : DE RETOUR EN SELLE")
		end
	elseif action == "Rope" then
		playSound("Lasso")
		fx:ThrowRope(data.TargetPos, data.RopeTime)
	elseif action == "Mounted" then
		-- atterrissage : l'animal est MONTE, la capture commence (cercle de chargement, TameTime s). Pose en selle lisible
		-- (compression, rebond, poussiere legere) a la place de l'ancienne explosion doree.
		endFlight()
		landing("mount", typeof(data.Pos) == "Vector3" and data.Pos - Vector3.new(0, 2, 0) or nil)
		setCoins(data.Coins)
		anger.Set(0)
		-- retours v103 : cercle dessine seulement pour une nouveaute (le serveur envoie New ; repli : collection connue)
		local okOwned, owned = pcall(function()
			return require(Scripts:WaitForChild("NewBadge")).owned()
		end)
		tameRing:Start(data, okOwned and owned or nil)
	elseif action == "TameCancel" then
		tameRing:Cancel()
	elseif action == "AngerWarn" then
		tameRing:Warn(data and data.Lead) -- colere dans 1,5 s : anneau rouge clignotant autour de la monture
	elseif action == "Captured" then
		-- cercle complete ; ajout au zoo fait par le serveur. Retours v98 S11 : une espece (variante) ne se capture qu'une
		-- fois : pour un animal DEJA possede, le cercle se termine sans annonce, sans son, sans toast ni recompense.
		tameRing:Complete()
		setCoins(data.Coins)
		pcall(function()
			require(Scripts:WaitForChild("NewBadge")).markOwned(data.Animal, data.VariantId) -- ni NOUVEAU ni variante
		end)
		if RaceFX.shouldAnnounce(data) then
			playSound("Capture")
			raceFX:Announce(data)
			-- un seul toast, une seule apparition du nom : nouvelle espece > nouvelle variante
			if data.NewSpecies == true then
				toast.Show("NOUVELLE ESPÈCE : " .. QuestModel.upper(tostring(data.DisplayName or data.Animal or "?")))
				raceFX:StartDiscovery(data)
			else
				toast.Show(
					"NOUVELLE VARIANTE : " .. QuestModel.upper(tostring(data.VariantName or data.DisplayName or ""))
				)
			end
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
		-- jamais de raison brute : conversion par la table unique ErrorText ; pendant « Continuer ? », dans le panneau
		local text = ErrorText.serverMessage(data, { InRun = inRun, Zones = Hub.Zones })
		if text then
			if reviveUI:IsVisible() then
				reviveUI:Feedback(text)
			else
				if toast.HiddenByTutorial or (inRun and hubState.tutorialRun) then
					toast.Pending = text -- cache par la bulle ou vide par la fin d'entrainement : reaffiche au retour au zoo
				end
				toast.Show(text)
			end
		end
	elseif action == "ReviveOffer" then
		controls:Reset()
		reviveUI:Show(data)
		if Launch.on("DIAGNOSTICS") then
			print(
				string.format(
					"[Revive] client offre affichee : %s s, pieces %s (%s), robux %s",
					tostring(data.Seconds),
					tostring(data.CoinCost),
					data.CoinAvailable and "achetable" or tostring(data.CoinReason),
					tostring(data.ProductId)
				)
			)
		end
	elseif action == "ReviveWait" then
		reviveUI:Extend(data) -- fenetre d'achat Robux ouverte (offre prolongee) ou fermee sans achat
	elseif action == "Revived" then
		reviveUI:Hide()
		reviveUI:Protect(data.Protect, player.Character) -- protection : compte a rebours 3 2 1 et halo clignotant
		playSound("Capture")
		endFlight()
		landing("remount")
		anger.Set(0)
		if data.Coins then
			setCoins(data.Coins)
		end
		local left = tonumber(data.Left) or tonumber(data.Remaining) or 0 -- revives encore possibles dans la course
		toast.Show(
			data.Free and "C’EST REPARTI !"
				or string.format("C’EST REPARTI ! (%d restante%s)", left, left > 1 and "s" or "")
		)
	elseif action == "Zone" then
		toast.Show("NOUVELLE ÎLE : " .. QuestModel.upper(tostring(data)))
	elseif action == "Boss" then
		local text, sound = bossHud:OnEvent(data)
		if sound then
			playSound(sound)
		end
		if text then
			toast.Show(text)
		end
		if data.Phase == "Capture" then
			tameRing:Start({ TameTime = data.Time, Boss = true }) -- boss a terre : rester sur sa monture pour le capturer
		elseif data.Phase == "CaptureReset" then
			tameRing:Start({ TameTime = data.Time, Boss = true })
		end
		if data.Phase == "Defeated" then
			tameRing:Complete()
			setCoins(data.Coins)
			toast.Show(string.format("BOSS CAPTURÉ ! +%s PIÈCES", HudText.coins(data.Reward or 0)), 2)
			local r = data.Rewards
			-- ouverture annoncee seulement pour l'ile de course reellement ouverte par ce boss (r.Unlocks du serveur)
			local unlockText = r
				and r.First
				and QuestModel.unlockText(r.Unlocks, GameConfig.ZoneNames, GameConfig.Islands)
			if unlockText then
				task.delay(2, function()
					toast.Show(unlockText, 2)
				end)
			end
		end
	elseif action == "Pause" then
		-- pause solo : etat decide par le serveur (gel, compte a rebours, reprise) ; le cercle de capture se fige
		if type(data) == "table" then
			if data.State == "paused" then
				controls:Clear()
				tameRing:Hold(data.TameRatio)
			elseif data.State == "running" then
				controls:Clear()
				if type(data.TameRatio) == "number" then
					tameRing:Sync(data.TameRatio)
				end
			end
		end
		pauseUI:OnServer(data)
	elseif action == "RunEnded" then
		reviveUI:Hide()
		onRunEnded(data)
	end
end)

if Launch.on("DIAGNOSTICS") then
	print("WILD RUSH CLIENT READY")
end
