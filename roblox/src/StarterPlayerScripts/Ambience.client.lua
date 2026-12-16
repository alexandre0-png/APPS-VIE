-- LocalScript : StarterPlayerScripts/Ambience
-- Ambiance propre à chaque zone : en entrant dans un domaine (ou en revenant à l'arène), l'éclairage, l'atmosphère et la teinte de l'image
-- glissent doucement vers les réglages de Config.LIGHTING (zone de lumière : Config.lightingZoneAt ; modification locale : n'affecte que ce joueur). Coupable avec
-- Config.Animations.zoneAmbience. Une erreur désactive l'ambiance pour la session sans gêner le jeu.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local player = Players.LocalPlayer

local current = nil
local TweenService2 = TweenService

-- Bannière de zone (refonte v3, UiStyle.BANNER) : petit bandeau en haut au centre, <= 6 % de la hauteur et <= 40 % de la largeur, titre seul (pas de
-- sous-titre), 2,0 s (fondu 0,25 + 1,5 + 0,25). UNE fois par zone et par session (UiStyle.bannerShould) ; jamais pendant une cinématique (CineActive :
-- elle présente déjà la zone), le tutoriel (carte d'étape visible), un autre bandeau, ni une fenêtre ouverte. Pas au tout premier placement.
local UiStyle = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiStyle"))
local bannerGui = Instance.new("ScreenGui")
bannerGui.Name = "ZoneBanner"
bannerGui.ResetOnSpawn = false
bannerGui.IgnoreGuiInset = false
bannerGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets -- UI adaptative : même repère que le HUD (emplacement des messages UiMsgSlot)
bannerGui.DisplayOrder = 5
local bannerFrame = Instance.new("Frame")
bannerFrame.AnchorPoint = Vector2.new(0.5, 0)
bannerFrame.Position = UDim2.new(0.5, 0, 0, UiStyle.BANNER.top)
bannerFrame.Size = UDim2.fromOffset(300, 48)
bannerFrame.BackgroundColor3 = Color3.fromRGB(20, 40, 30)
bannerFrame.BackgroundTransparency = 1
bannerFrame.Visible = false
bannerFrame.Active = false
bannerFrame.Parent = bannerGui
local bCorner = Instance.new("UICorner")
bCorner.CornerRadius = UDim.new(0, UiStyle.RADIUS.card)
bCorner.Parent = bannerFrame
local bStroke = Instance.new("UIStroke")
bStroke.Thickness = 2
bStroke.Transparency = 1
bStroke.Color = Color3.fromRGB(255, 210, 63)
bStroke.Parent = bannerFrame
local bTitle = Instance.new("TextLabel")
bTitle.BackgroundTransparency = 1
bTitle.Position = UDim2.fromOffset(8, 0)
bTitle.Size = UDim2.new(1, -16, 1, 0)
bTitle.Font = Enum.Font.GothamBlack
bTitle.TextScaled = true
bTitle.TextTransparency = 1
bTitle.TextStrokeTransparency = 1
bTitle.Parent = bannerFrame
local bTitleCap = Instance.new("UITextSizeConstraint") -- titre borné (<= 28 px, et <= 60 % de la hauteur du bandeau : UiStyle.bannerRect)
bTitleCap.MaxTextSize, bTitleCap.MinTextSize = UiStyle.TITLE_MAX, 10
bTitleCap.Parent = bTitle
bannerGui.Parent = player:WaitForChild("PlayerGui")
local bannerToken = 0
local bannerSeen = {} -- zones déjà présentées pendant cette session
local bannerUntil = 0

-- Contexte qui interdit le bandeau : cinématique, tutoriel (carte d'étape « 🎯 Étape » de Client), un autre bandeau, une fenêtre ouverte.
local function bannerCtx()
	local pg = player:FindFirstChild("PlayerGui")
	local ui = pg and pg:FindFirstChild("ChipeUI")
	local panel = ui and ui:FindFirstChild("Panel")
	local modal = player:GetAttribute(UiStyle.MODAL_ATTR)
	return {
		cine = player:GetAttribute("CineActive") == true,
		tutorial = player:GetAttribute("TutoActive") == true,
		banner = os.clock() < bannerUntil or os.clock() < (tonumber(player:GetAttribute("ToastBusyUntil")) or 0), -- UI adaptative : une notification occupe l'emplacement
		modal = (panel ~= nil and panel.Visible) or (type(modal) == "string" and UiStyle.RELEASING[modal] == true),
	}
end

local bannerRetry = { zone = nil }
local function showBanner(zone)
	local b = Config.zoneBanner(zone)
	local ctx = bannerCtx()
	-- UI adaptative : une notification est à l'écran (emplacement unique des messages) : le bandeau attend sa fin (une seule nouvelle tentative, <= 4 s)
	local toastWait = (tonumber(player:GetAttribute("ToastBusyUntil")) or 0) - os.clock()
	if b and not bannerSeen[zone] and toastWait > 0 and toastWait <= 4 and bannerRetry.zone ~= zone and not ctx.cine and not ctx.tutorial and not ctx.modal then
		bannerRetry.zone = zone
		task.delay(toastWait + 0.2, function()
			if current == zone then
				showBanner(zone)
			end
			bannerRetry.zone = nil
		end)
		return
	end
	if not b or not UiStyle.bannerShould(bannerSeen, zone, bannerCtx()) then
		return
	end
	bannerToken += 1
	local token = bannerToken
	local cam = workspace.CurrentCamera
	local vs = cam and cam.ViewportSize or Vector2.new(900, 520)
	local r = UiStyle.bannerRect(vs.X, vs.Y)
	local B = UiStyle.BANNER
	bannerFrame.Size = UDim2.fromOffset(r.w, r.h)
	-- UI adaptative : le bandeau s'affiche dans l'emplacement unique des messages passagers publié par Client (jamais sur le HUD ni sur une notification)
	local slot = player:GetAttribute("UiMsgSlot")
	if typeof(slot) == "Rect" and slot.Width >= 60 and slot.Height >= 20 then
		local w = math.min(r.w, slot.Width)
		bannerFrame.AnchorPoint = Vector2.new(0, 0)
		bannerFrame.Position = UDim2.fromOffset(math.floor(slot.Min.X + (slot.Width - w) / 2), math.floor(slot.Min.Y))
		bannerFrame.Size = UDim2.fromOffset(w, math.min(r.h, slot.Height))
	end
	player:SetAttribute("ZoneBannerUntil", os.clock() + UiStyle.bannerDuration()) -- les notifications attendent la fin du bandeau
	bTitleCap.MaxTextSize = r.text
	bTitle.Text = b.title
	bTitle.TextColor3 = b.color
	bStroke.Color = b.color
	bannerUntil = os.clock() + UiStyle.bannerDuration()
	bannerFrame.Visible = true
	local function fade(t, dur)
		local info = TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService2:Create(bannerFrame, info, { BackgroundTransparency = t == 0 and 0.15 or 1 }):Play()
		TweenService2:Create(bTitle, info, { TextTransparency = t, TextStrokeTransparency = t == 0 and 0.4 or 1 }):Play()
		TweenService2:Create(bStroke, info, { Transparency = t }):Play()
	end
	fade(0, B.fadeIn)
	task.delay(B.fadeIn + B.hold, function()
		if token == bannerToken then
			fade(1, B.fadeOut)
			task.delay(B.fadeOut, function()
				if token == bannerToken then
					bannerFrame.Visible = false
				end
			end)
		end
	end)
end
local failed = false
local L = Config.LIGHTING
local TWEEN = TweenInfo.new(L.transition, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
local currentLight = nil

local function c3(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- Lot graphismes : l'éclairage vient de Config.LIGHTING (une palette chaude pour toute la carte : hub, parcelles, arène, château) ; la zone de lumière est
-- Config.lightingZoneAt. Atmosphère, bloom léger et étalonnage glissent ensemble (même durée) : jamais de saut de teinte d'une zone à l'autre.
local function apply(zoneName)
	local z = L.zones[zoneName]
	if not z then
		return
	end
	TweenService:Create(Lighting, TWEEN, { ClockTime = z.clock, Ambient = c3(z.ambient), OutdoorAmbient = c3(z.outdoor) }):Play()
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmo then
		TweenService:Create(atmo, TWEEN, { Color = c3(z.atmo), Decay = c3(z.decay), Density = z.density, Haze = z.haze, Glare = z.glare }):Play()
	end
	local grade = Lighting:FindFirstChild("ChipeGrade")
	if grade and grade:IsA("ColorCorrectionEffect") then
		local goal = { TintColor = c3(z.tint), Saturation = z.grade.saturation, Contrast = z.grade.contrast }
		if not grade:GetAttribute("Pulsing") then -- la pulsation d'éclosion (Client) rend sa luminosité d'origine : on n'y touche pas pendant qu'elle joue
			goal.Brightness = z.grade.brightness
		end
		TweenService:Create(grade, TWEEN, goal):Play()
	end
	local bloom = Lighting:FindFirstChild("ChipeBloom")
	if bloom and bloom:IsA("BloomEffect") and not bloom:GetAttribute("Pulsing") then -- pas pendant une pulsation d'éclosion (Client)
		TweenService:Create(bloom, TWEEN, { Intensity = z.bloom.intensity, Size = z.bloom.size, Threshold = z.bloom.threshold }):Play()
	end
end

task.spawn(function()
	while not failed do
		local ok = pcall(function()
			if Config.animEnabled("zoneAmbience") then
				local char = player.Character
				local root = char and char:FindFirstChild("HumanoidRootPart")
				if root then
					local zoneLight = Config.lightingZoneAt(root.Position.X, root.Position.Z)
					if zoneLight ~= currentLight then
						currentLight = zoneLight
						apply(zoneLight)
					end
					local zone = Config.zoneAt(root.Position.X, root.Position.Z) -- bannière : domaine d'un rival ou retour à l'arène
					if zone ~= current then
						local first = current == nil
						current = zone
						if not first and Config.Animations.zoneBanner then
							showBanner(zone)
						end
					end
				end
			end
		end)
		if not ok then
			failed = true
			warn("[Ambience] désactivée pour cette session après une erreur")
		end
		task.wait(0.5)
	end
end)
