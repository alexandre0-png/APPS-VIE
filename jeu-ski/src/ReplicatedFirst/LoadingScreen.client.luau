-- ReplicatedFirst/LoadingScreen : écran de chargement de Ski & Snow Battle (identité alpine, palette de l'ambiance courante, logo,
-- barre de progression réelle, conseils tournants en 6 langues, fondu de sortie, sortie forcée après Config.UI.Loading.MaxSeconds).
-- Le fond (dégradé + sommets stylisés) s'affiche immédiatement, sans dépendance ; le reste apparaît dès que Config et Shared sont répliqués.
-- La progression combine : assets critiques (ContentProvider:PreloadAsync des images du kit), monde prêt (game:IsLoaded + attribut Workspace TerrainReady) et profil
-- serveur reçu (attribut Ski_ProfileLoaded posé par UIController). Aucun yield infini : toutes les attentes ont un délai.
local ContentProvider = game:GetService("ContentProvider")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

ReplicatedFirst:RemoveDefaultLoadingScreen()

local player = Players.LocalPlayer or Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
local playerGui = player:WaitForChild("PlayerGui", 10)
if not playerGui then
	return
end

local startedAt = os.clock()
local SINK_ACTION = "SkiLoadingSink"

-- Couleurs de démarrage (avant que Config soit disponible) : marine -> glace.
local BOOT_TOP = Color3.fromRGB(14, 38, 84)
local BOOT_BOTTOM = Color3.fromRGB(70, 140, 215)

local gui = Instance.new("ScreenGui")
gui.Name = "SkiLoading"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 1000
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui

local root = Instance.new("CanvasGroup")
root.Name = "Root"
root.Size = UDim2.fromScale(1, 1)
root.BackgroundTransparency = 1
root.BorderSizePixel = 0
root.Active = true -- avale les clics/touches pendant le chargement
root.Selectable = false
root.Parent = gui

-- Le dégradé est porté par un Frame dédié : sur un CanvasGroup il teinterait aussi tous les enfants (textes blancs, sommets).
local skyFrame = Instance.new("Frame")
skyFrame.Name = "Sky"
skyFrame.Size = UDim2.fromScale(1, 1)
skyFrame.BackgroundColor3 = Color3.new(1, 1, 1)
skyFrame.BorderSizePixel = 0
skyFrame.Active = true
skyFrame.ZIndex = 0
skyFrame.Parent = root
local sky = Instance.new("UIGradient")
sky.Color = ColorSequence.new(BOOT_TOP, BOOT_BOTTOM)
sky.Rotation = 90
sky.Parent = skyFrame

-- Manette / clavier : les actions de jeu et de menu sont avalées tant que l'écran est affiché (déliées dans closeGui).
ContextActionService:BindActionAtPriority(SINK_ACTION, function()
	return Enum.ContextActionResult.Sink
end, false, Enum.ContextActionPriority.High.Value + 1000, Enum.UserInputType.Gamepad1, Enum.UserInputType.Keyboard)

local function viewport(): Vector2
	local size = root.AbsoluteSize
	if size.X > 0 and size.Y > 0 then
		return size
	end
	local camera = workspace.CurrentCamera
	return if camera then camera.ViewportSize else Vector2.new(1280, 720)
end

local function closeGui()
	ContextActionService:UnbindAction(SINK_ACTION)
	if gui.Parent then
		gui:Destroy()
	end
end

----------------------------------------------------------------------------------------------------
-- Dépendances (répliquées après ReplicatedFirst) : délai borné, sortie forcée si elles n'arrivent pas.
local function waitModules()
	local deadline = startedAt + 10
	local function child(parent: Instance, name: string): Instance?
		return parent:WaitForChild(name, math.max(0.1, deadline - os.clock()))
	end
	local config = child(ReplicatedStorage, "Config")
	local shared = child(ReplicatedStorage, "Shared")
	local ui = shared and child(shared, "UI")
	if not (config and ui) then
		return nil
	end
	local uiConfig, assets, locale = child(config, "UI"), child(config, "UIAssets"), child(config, "Locale")
	local loadingModel, skinModel = child(ui, "LoadingModel"), child(ui, "SkinModel")
	-- Config/Locale fusionne LocaleUI et LocaleWorld par pcall(require) sans attendre : sans eux, le module serait mis en cache incomplet.
	local localeUI, localeWorld = child(config, "LocaleUI"), child(config, "LocaleWorld")
	if not (uiConfig and assets and locale and loadingModel and skinModel and localeUI and localeWorld) then
		return nil
	end
	-- Visuels de présentation (facultatif : module généré ArtAssets) : attente courte, repli si absent.
	local art = config:WaitForChild("ArtAssets", 1)
	local ok, deps = pcall(function()
		return {
			UI = require(uiConfig :: ModuleScript),
			UIAssets = require(assets :: ModuleScript),
			Locale = require(locale :: ModuleScript),
			LoadingModel = require(loadingModel :: ModuleScript),
			SkinModel = require(skinModel :: ModuleScript),
		}
	end)
	if ok and art then
		-- séparé : un échec d'ArtAssets ne doit jamais désactiver le chargement
		local okArt, artModule = pcall(require, art :: ModuleScript)
		deps.ArtAssets = if okArt then artModule else nil
	end
	return if ok then deps else nil
end

local deps = waitModules()
if not deps then
	-- Dépendances absentes : fond seul jusqu'à ce que le jeu soit chargé, au plus 15 s.
	while not game:IsLoaded() and os.clock() - startedAt < 15 do
		task.wait(0.1)
	end
	local tween = TweenService:Create(root, TweenInfo.new(0.5), { GroupTransparency = 1 })
	tween.Completed:Once(closeGui)
	tween:Play()
	task.delay(3, closeGui) -- filet de sécurité si le tween ne se termine pas
	return
end

local UI, UIAssets, Locale, LoadingModel, SkinModel = deps.UI, deps.UIAssets, deps.Locale, deps.LoadingModel, deps.SkinModel
local artBackdrop: string? = if deps.ArtAssets and deps.ArtAssets.Images then deps.ArtAssets.Images.loading_bg else nil
local cfg = UI.Loading
local typo = UI.Typography
local model = LoadingModel.new(cfg, startedAt)
local language = LoadingModel.languageFromLocale(player.LocaleId, Locale.Languages, Locale.Default)

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local palette = LoadingModel.palette(cfg, ReplicatedStorage:GetAttribute("Ski_Ambience"))
local navy = rgb(UIAssets.Palette.textOutline)
local white = rgb(UIAssets.Palette.text)
local gold = rgb(UIAssets.Palette.gold)
local fontTitle = Font.new("rbxasset://fonts/families/" .. UIAssets.Fonts.title .. ".json", Enum.FontWeight.Regular)
local fontBody = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)

if palette then
	sky.Color = ColorSequence.new(rgb(palette.top), rgb(palette.bottom))
end

local function image(name: string): string
	local def = UIAssets.Images[name]
	return if def then "rbxassetid://" .. tostring(def.id) else ""
end

local failed: { [string]: boolean } = {}

local function outline(label: TextLabel, thickness: number)
	local stroke = Instance.new("UIStroke")
	stroke.Color = navy
	stroke.Thickness = thickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = label
end

local function newLabel(name: string, font: Font, color: Color3, size: UDim2, position: UDim2, maxText: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.FontFace = font
	label.TextColor3 = color
	label.TextScaled = true
	label.TextWrapped = true
	label.Size = size
	label.Position = position
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Text = ""
	label.Parent = root
	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MinTextSize = math.min(UI.Layout.MinFont, maxText)
	constraint.MaxTextSize = maxText
	constraint.Parent = label
	return label
end

----------------------------------------------------------------------------------------------------
-- Sommets stylisés (carrés pivotés de 45°, posés sur le bord bas).
local peaks: { { frame: Frame, def: any } } = {}
for _, def in cfg.Peaks do
	local frame = Instance.new("Frame")
	frame.Name = if def.near then "NearPeak" else "FarPeak"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Rotation = 45
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = if palette then rgb(if def.near then palette.nearPeak else palette.farPeak) else white
	frame.ZIndex = if def.near then 2 else 1
	frame.Parent = root
	table.insert(peaks, { frame = frame, def = def })
end

-- Fond photoréaliste (rendu Blender) si disponible : remplace les sommets stylisés ; repli sur le dégradé + sommets si absent ou en échec.
local backdrop: ImageLabel? = nil
local backdropImage: string? = artBackdrop or (if UIAssets.Images.loading_bg then "rbxassetid://" .. tostring(UIAssets.Images.loading_bg.id) else nil)
if backdropImage then
	backdrop = Instance.new("ImageLabel")
	backdrop.Name = "Backdrop"
	backdrop.BackgroundTransparency = 1
	backdrop.Image = backdropImage
	backdrop.ScaleType = Enum.ScaleType.Crop
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.ZIndex = 3
	backdrop.Parent = root
	for _, peak in peaks do
		peak.frame.Visible = false
	end
end

----------------------------------------------------------------------------------------------------
-- Logo : jamais sous LogoMinWidth ; repli texte (nom propre) si l'image est absente, en modération ou en échec.
local logoHolder = Instance.new("Frame")
logoHolder.Name = "Logo"
logoHolder.BackgroundTransparency = 1
logoHolder.AnchorPoint = Vector2.new(0.5, 0.5)
logoHolder.ZIndex = 5
logoHolder.Parent = root
local logoImage = Instance.new("ImageLabel")
logoImage.Name = "LogoImage"
logoImage.BackgroundTransparency = 1
logoImage.Image = image("logo")
logoImage.ScaleType = Enum.ScaleType.Fit
logoImage.Size = UDim2.fromScale(1, 1)
logoImage.ZIndex = 5
logoImage.Parent = logoHolder
local logoText = Instance.new("TextLabel")
logoText.Name = "LogoText"
logoText.BackgroundTransparency = 1
logoText.Text = typo.BrandName
logoText.FontFace = fontTitle
logoText.TextColor3 = white
logoText.TextScaled = true
logoText.TextWrapped = true
logoText.Size = UDim2.fromScale(1, 1)
logoText.ZIndex = 5
logoText.Visible = false
logoText.Parent = logoHolder
outline(logoText, 4)
local logoConstraint = Instance.new("UITextSizeConstraint")
logoConstraint.MinTextSize = UI.Layout.MinFont
logoConstraint.MaxTextSize = 64
logoConstraint.Parent = logoText

local function showLogoText()
	logoImage.Visible = false
	logoText.Visible = true
end
if image("logo") == "" then
	showLogoText()
end

----------------------------------------------------------------------------------------------------
-- Barre de progression (images du kit, repli en cadres unis), statut et conseils.
local barHolder = Instance.new("Frame")
barHolder.Name = "Bar"
barHolder.BackgroundTransparency = 1
barHolder.AnchorPoint = Vector2.new(0.5, 0)
barHolder.ZIndex = 6
barHolder.Parent = root

local function slicedImage(name: string, parent: Instance, z: number): ImageLabel
	local img = Instance.new("ImageLabel")
	img.Name = name
	img.BackgroundTransparency = 1
	img.BorderSizePixel = 0
	img.Image = image(name)
	img.ZIndex = z
	local def = UIAssets.Images[name]
	local rect = def and SkinModel.sliceRect(def)
	if rect then
		img.ScaleType = Enum.ScaleType.Slice
		img.SliceCenter = Rect.new(rect[1], rect[2], rect[3], rect[4])
	end
	img.Size = UDim2.fromScale(1, 1)
	img.Parent = parent
	return img
end

local track = slicedImage("bar_track", barHolder, 6)
local fill = slicedImage("bar_fill", barHolder, 7)
fill.Size = UDim2.fromScale(0, 1)

local function useFallbackBar()
	track.Image = ""
	track.BackgroundTransparency = 0
	track.BackgroundColor3 = navy
	fill.Image = ""
	fill.BackgroundTransparency = 0
	fill.BackgroundColor3 = rgb(UIAssets.Palette.iceTop)
	for _, img in { track, fill } do
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = img
	end
end

-- Voile marine translucide derrière statut / conseils : garantit le contraste du texte blanc sur les palettes claires (day, fog, snowfall).
local scrim = Instance.new("Frame")
scrim.Name = "Scrim"
scrim.AnchorPoint = Vector2.new(0.5, 0)
scrim.BackgroundColor3 = navy
scrim.BackgroundTransparency = 0.35
scrim.BorderSizePixel = 0
scrim.ZIndex = 4
scrim.Parent = root
local scrimCorner = Instance.new("UICorner")
scrimCorner.CornerRadius = UDim.new(0, 14)
scrimCorner.Parent = scrim

local minFillPx = 0 -- largeur minimale d'un remplissage 9-slice (sinon les coins se chevauchent)
local statusLabel = newLabel("Status", fontBody, white, UDim2.new(0.6, 0, 0, 28), UDim2.new(0.5, 0, 0.7, 0), 24)
statusLabel.ZIndex = 6
outline(statusLabel, 2)
local tipTitle = newLabel("TipTitle", fontTitle, gold, UDim2.new(0.5, 0, 0, 24), UDim2.new(0.5, 0, 0.8, 0), 22)
tipTitle.ZIndex = 6
outline(tipTitle, 2)
local tipLabel = newLabel("Tip", fontBody, white, UDim2.new(0.7, 0, 0, 40), UDim2.new(0.5, 0, 0.8, 0), 22)
tipLabel.ZIndex = 6
outline(tipLabel, 2)

local function layout()
	local size = viewport()
	local w, h = size.X, size.Y
	local scale = math.clamp(math.min(w / UI.Layout.ReferenceSize.x, h / UI.Layout.ReferenceSize.y), UI.Layout.MinScale, UI.Layout.MaxScale)
	-- sommets
	for _, peak in peaks do
		local side = peak.def.size * h
		peak.frame.Size = UDim2.fromOffset(side, side)
		peak.frame.Position = UDim2.new(peak.def.x, 0, 1, math.floor(side * 0.12))
	end
	-- logo : largeur >= LogoMinWidth, sinon repli texte
	local width = math.min(w * 0.8, 560 * scale + 100)
	local usable = width >= typo.LogoMinWidth
	local logoW = if usable then math.max(typo.LogoMinWidth, math.min(width, 640)) else math.min(w * 0.9, typo.LogoMinWidth)
	logoHolder.Size = UDim2.fromOffset(logoW, math.floor(logoW / typo.LogoAspect))
	logoHolder.Position = UDim2.new(0.5, 0, 0.36, 0)
	if not usable then
		showLogoText()
	end
	-- barre
	local barH = math.max(16, math.floor(26 * scale))
	local barW = math.min(w * 0.7, math.floor(640 * scale + 60))
	barHolder.Size = UDim2.fromOffset(barW, barH)
	barHolder.Position = UDim2.new(0.5, 0, 0.74, 0)
	local trackDef = UIAssets.Images.bar_track
	if trackDef then
		local s = SkinModel.scaleForBody(trackDef, barH)
		local rect = SkinModel.sliceRect(trackDef)
		minFillPx = if rect and trackDef.size then (trackDef.size[1] - (rect[3] - rect[1])) * s else 0
		for _, img in { track, fill } do
			if img.ScaleType == Enum.ScaleType.Slice then
				img.SliceScale = s
			end
		end
	end
	statusLabel.Position = UDim2.new(0.5, 0, 0.74, -math.floor(barH * 1.7))
	statusLabel.Size = UDim2.fromOffset(barW, math.floor(28 * scale + 4))
	tipTitle.Position = UDim2.new(0.5, 0, 0.74, barH + math.floor(18 * scale))
	tipTitle.Size = UDim2.fromOffset(barW, math.floor(24 * scale + 4))
	tipLabel.Position = UDim2.new(0.5, 0, 0.74, barH + math.floor(18 * scale) + math.floor(28 * scale + 6))
	local tipW = math.floor(math.min(w * 0.92, math.max(barW, 520)))
	local tipH = math.floor(52 * scale + 8)
	tipLabel.Size = UDim2.fromOffset(tipW, tipH)
	local top = math.floor(barH * 1.7) + 8
	local bottom = barH + math.floor(18 * scale) + math.floor(28 * scale + 6) + tipH + 8
	scrim.Position = UDim2.new(0.5, 0, 0.74, -top)
	scrim.Size = UDim2.fromOffset(math.floor(math.min(w * 0.96, math.max(barW, tipW) + 32)), top + bottom)
end
layout()
root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)

tipTitle.Text = Locale.get("ui.loading.tip.title", language)

----------------------------------------------------------------------------------------------------
-- Chargement réel : préchargement des images du kit en arrière-plan (sans bloquer), progression pondérée.
local ids: { string } = {}
for name in UIAssets.Images do
	table.insert(ids, image(name))
end
if backdropImage then
	table.insert(ids, backdropImage)
end
LoadingModel.setAssets(model, 0, #ids)
task.spawn(function()
	local done = 0
	local ok = pcall(function()
		ContentProvider:PreloadAsync(ids, function(contentId: string, status: Enum.AssetFetchStatus)
			done += 1
			if status == Enum.AssetFetchStatus.Failure or status == Enum.AssetFetchStatus.TimedOut then
				failed[contentId] = true
			end
			LoadingModel.setAssets(model, done, #ids)
		end)
	end)
	LoadingModel.finishAssets(model)
	if not ok then
		return
	end
	if failed[image("logo")] then
		showLogoText()
	end
	if backdrop and backdropImage and failed[backdropImage] then
		backdrop.Visible = false
		for _, peak in peaks do
			peak.frame.Visible = true
		end
	end
	if failed[image("bar_track")] or failed[image("bar_fill")] then
		useFallbackBar()
	end
end)

local statusKeys = {
	assets = "ui.loading.assets.label",
	world = "ui.loading.world.label",
	profile = "ui.loading.profile.label",
	ready = "ui.loading.ready.label",
}
local lastPhase = ""
local tipOffset = math.random(0, math.max(0, #cfg.TipKeys - 1))
local lastTip = -1
local finishing = false
local connection: RBXScriptConnection? = nil

local function setTip(index: number, animate: boolean)
	local key = cfg.TipKeys[index]
	if not key then
		return
	end
	local function write()
		tipLabel.Text = Locale.get(key, language)
	end
	if not animate then
		write()
		return
	end
	local stroke = tipLabel:FindFirstChildOfClass("UIStroke")
	local function fade(to: number): Tween
		local info = TweenInfo.new(cfg.TipFadeSeconds)
		if stroke then
			TweenService:Create(stroke, info, { Transparency = to }):Play()
		end
		return TweenService:Create(tipLabel, info, { TextTransparency = to })
	end
	local out = fade(1)
	out.Completed:Once(function()
		write()
		fade(0):Play()
	end)
	out:Play()
end

local function finish()
	if finishing then
		return
	end
	finishing = true
	if connection then
		connection:Disconnect()
		connection = nil
	end
	local tween = TweenService:Create(root, TweenInfo.new(cfg.FadeSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { GroupTransparency = 1 })
	tween.Completed:Once(closeGui)
	tween:Play()
	-- filet de sécurité : l'écran disparaît même si le tween ne se termine pas
	task.delay(cfg.FadeSeconds + 2, closeGui)
end

connection = RunService.RenderStepped:Connect(function(dt: number)
	local now = os.clock()
	-- monde prêt : jeu répliqué ET terrain construit par le serveur (les modèles 3D arrivent ensuite en tâche de fond : non attendus)
	if game:IsLoaded() and workspace:GetAttribute(cfg.WorldAttribute) == true then
		LoadingModel.setWorld(model, true)
	end
	if player:GetAttribute(cfg.ProfileAttribute) == true then
		LoadingModel.setProfile(model, true)
	end
	local shown = LoadingModel.step(model, dt)
	fill.Size = UDim2.fromScale(shown, 1)
	fill.Visible = shown > 0.004 and (minFillPx <= 0 or shown * barHolder.AbsoluteSize.X >= minFillPx)
	local phase = LoadingModel.phase(model, now)
	if phase ~= lastPhase then
		lastPhase = phase
		statusLabel.Text = Locale.get(statusKeys[phase], language)
	end
	local tip = LoadingModel.tipIndex(startedAt, now, cfg.TipSeconds, #cfg.TipKeys, tipOffset)
	if tip ~= lastTip then
		setTip(tip, lastTip ~= -1)
		lastTip = tip
	end
	if LoadingModel.exitReason(model, now) then
		finish()
	end
end)

-- Filet de sécurité absolu, indépendant de la boucle de rendu (fenêtre en arrière-plan, RenderStepped suspendu).
task.delay(math.max(cfg.MaxSeconds, cfg.WorldMaxSeconds) + 1, function()
	finish()
end)
