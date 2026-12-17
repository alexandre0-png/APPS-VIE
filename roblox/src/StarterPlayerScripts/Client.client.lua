-- LocalScript : StarterPlayer/StarterPlayerScripts/Client
-- Interface 100 % générée par code (aucune image à importer).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Heist = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Heist")) -- mission vol/gardiens : verrou de rareté des nids (affichage de l'invite)
local Layout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Layout"))
local Reveal = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Reveal"))
local Easing = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Easing"))
local RevealFx = require(script.Parent:WaitForChild("RevealFx"))
local SlotFx = require(script.Parent:WaitForChild("SlotFx"))
local VfxKitMod = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("VfxKit"))
local Vfx = VfxKitMod.new(Config, Easing)
local CoinIcon = require(script.Parent:WaitForChild("CoinIcon"))
local CurrencyBadge = require(script.Parent:WaitForChild("CurrencyBadge")) -- refonte v4 : écusson de monnaie dessiné (médaille hexagonale)
local Riddle = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Riddle")) -- énigme de la Mère Poule (règles pures, lot 6)
local Calendar = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Calendar")) -- calendrier de 30 jours (règles pures, lot 9b : textes des cartes)
local HenUi = require(script.Parent:WaitForChild("HenUi")) -- dialogue, ❗, plumes, berceuse, cible du faisceau
-- Lot 10 : compteur « 1 sur N », écran d'éclosion (HatchPlan + HatchFx), icônes Decal publiées par le serveur. Table unique (limite de 200 variables locales).
local L10 = {
	Odds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Odds")),
	HatchPlan = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HatchPlan")),
	HatchFx = require(script.Parent:WaitForChild("HatchFx")),
	HatchFloor = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HatchFloor")), -- éclosion 3D : plancher d'animation par joueur (state.hf)
	seenTier = {}, -- raretés déjà vues dans cette session (écran non passable seulement la toute première fois, r >= 8)
	UiStyle = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiStyle")), -- graphismes 6 : style commun des panneaux (rayons, ombres, polices, palette contrastée)
	IconKeys = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("IconKeys")), -- thème icônes : clé PNG d'une espèce, d'un œuf, d'un PNJ
	UiKit = require(script.Parent:WaitForChild("UiKit")), -- retours Studio 4 : icônes dessinées (repli de toute icône sans image publiée)
}
-- « 1 sur N » figé par le serveur, ou « — » (pet éclos avant le lot 10, jamais recalculé).
function L10.oddsText(o)
	if type(o) == "number" and o == o and o >= 1 then
		local t = L10.Odds.label(o)
		if type(t) == "string" and t ~= "" then
			return t
		end
	end
	return "—"
end
-- Icône d'interface (Config.ICONS) : URL d'image publiée par le serveur (attribut du dossier ReplicatedStorage.Icons), sinon nil (l'appelant garde son emoji).
function L10.iconUrl(key)
	if not L10.UiStyle.icon(Config, key) then
		return nil -- graphismes 6 : une seule famille d'icônes d'image (Config.ICONS, lot 27)
	end
	local folder = ReplicatedStorage:FindFirstChild("Icons")
	local url = folder and folder:GetAttribute(key)
	if type(url) == "string" and url ~= "" then
		return url
	end
	return nil
end
-- Retour Studio : image d'icône (Config.ICONS) posée dans une étiquette, centrée, carrée ; le texte de repli est vidé si l'image existe. Rien sinon.
-- Retours Studio 4 : sans image publiée, une icône DESSINÉE (UiKit) remplace l'emoji de repli (que le garde-glyphes retirait : case vide).
function L10.drawnFallback(label, key)
	if label:FindFirstChild("DrawnIcon") then
		return
	end
	local k, tint = L10.UiKit.UiIcons.forRow(key, label.Text)
	if not k then
		return
	end
	local sz = label.Size
	local w = sz.X.Offset > 0 and sz.X.Scale == 0 and sz.X.Offset or 1000
	local h = sz.Y.Offset > 0 and sz.Y.Scale == 0 and sz.Y.Offset or 1000
	local px = math.min(w, h)
	px = px >= 1000 and 26 or math.floor(px * 0.8)
	if L10.UiKit.icon(label, k, px, { tint = tint, position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5), name = "DrawnIcon" }) then
		label.Text = ""
	end
end
function L10.iconImage(label, key, later)
	local url = key and L10.iconUrl(key) or nil
	if not url then
		if not later then
			pcall(L10.drawnFallback, label, key)
		end
		if key and not later and L10.UiStyle.icon(Config, key) then -- icônes publiées par le serveur après le chargement : on attend l'attribut (rail persistant)
			task.spawn(function()
				local folder = ReplicatedStorage:WaitForChild("Icons", 60)
				if folder and label.Parent then
					local conn
					conn = folder:GetAttributeChangedSignal(key):Connect(function()
						conn:Disconnect()
						if label.Parent then
							L10.iconImage(label, key, true)
						end
					end)
					if L10.iconUrl(key) then
						conn:Disconnect()
						L10.iconImage(label, key, true)
					end
				end
			end)
		end
		return nil
	end
	label.Text = ""
	local old = label:FindFirstChild("DrawnIcon")
	if old then
		old:Destroy() -- l'image publiée remplace l'icône dessinée
	end
	local im = Instance.new("ImageLabel")
	im.Name = "IconImage"
	im.BackgroundTransparency = 1
	im.AnchorPoint = Vector2.new(0.5, 0.5)
	im.Position = UDim2.fromScale(0.5, 0.5)
	im.Size = UDim2.fromScale(1, 1)
	im.ScaleType = Enum.ScaleType.Fit
	im.Image = url
	im.Parent = label
	return im
end
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local RState, RNotify, RHatch, RAction = Remotes:WaitForChild("State"), Remotes:WaitForChild("Notify"), Remotes:WaitForChild("Hatch"), Remotes:WaitForChild("Action")
local RTop = Remotes:WaitForChild("Top")
local RHen = Remotes:WaitForChild("Hen")
local RRaven = Remotes:WaitForChild("Raven") -- Corbeau chipeur (lot 7) : alerte de la victime, liste des cibles
local RKiosk = Remotes:WaitForChild("Kiosk") -- lot 8B : kiosque central (serveur -> client : panneau à ouvrir, données des cartes)
-- Lot 15 : PNJ (bulle ❗, approche, dialogue, écran d'échange), série de 7 jours, sac d'œufs, quêtes bonus / semaine, événements. Table unique (limite de 200
-- variables locales). Le serveur décide de tout : ici, uniquement de l'affichage et des demandes (identifiant d'offre, booléens).
local L15 = { RNpc = Remotes:WaitForChild("Npc"), offer = nil, model = nil, token = 0, stage = nil, pinged = {} }
-- Lot 16 : boutique en 8 catégories (Shop / ShopInfo, mêmes fiches au kiosque, chez les vendeurs et dans les offres à l'écran), passe de combat (vue envoyée par le serveur).
-- Rangé dans L15 (aucune variable locale de plus : limite de 200). Le client n'achète jamais lui-même : RAction « shopBuy » -> le serveur vérifie puis lance l'invite.
L15.Shop = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Shop"))
L15.ShopInfo = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ShopInfo"))
L15.Onboarding = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Onboarding")) -- durée de lecture des messages (readSeconds), mini-tutoriel de combat
L15.season, L15.recap, L15.shopOffer = nil, nil, nil
-- Lot 18 : œufs GARANTIS (EggChoice, pur) : le joueur choisit sa créature, le serveur valide (eggSelect) puis ouvre l'invite Roblox.
L15.EggChoice = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("EggChoice"))
L15.BattleData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Battle"))
L15.ShopView = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ShopView")) -- lot 18 : affichage pur de la boutique (testé)
L15.PetRank = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PetRank")) -- lot 20 : classement des pets (logique pure, testée)
L15.PetCards = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PetCards")) -- retours Studio 4 : cartes compactes des pets (logique pure, testée)
-- Agenda (événements et récompenses à venir) : règles pures, heure du SERVEUR (workspace:GetServerTimeNow), tout rangé dans L15 (limite de 200 variables locales).
L15.Agenda = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Agenda"))
L15.Rewards = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Rewards"))
L15.SeasonData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SeasonData"))
-- Retour Studio (« calendrier pas visuel ») : modèle pur de l'écran (CalendarView) et son rendu (CalendarUi). Rangés dans L15 (limite de 200 variables locales).
L15.CalendarView = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CalendarView"))
L15.CalendarUi = require(script.Parent:WaitForChild("CalendarUi"))
L15.DailyDex = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DailyDex")) -- 2026-12-16 : défi des espèces du jour (modèle d'affichage pur, état décidé par le serveur)
L15.CalendarOpenFx = require(script.Parent:WaitForChild("CalendarOpenFx")) -- 2026-12-16 : ouverture d'œuf quand un jour du calendrier est récupéré (client seulement)
local fmt = Config.fmt

local COL = L10.UiStyle.palette(Color3) -- graphismes 6 : palette commune (ReplicatedStorage/UiStyle, contraste texte / fond >= 4,5:1 vérifié par test)
local FONT = Enum.Font.GothamBold

local state = nil
local henUi = nil -- interface de l'énigme (créée après le HUD)
local tryOfferLater, lastMilestone = nil, nil -- offre d'achat (définie avec le HUD) ; dernier palier d'éclosions vu
local topData = nil
local panel = nil -- { name, tab, confirm }
local costBtns = {}

---------------------------------------------------------------- Helpers UI
local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function corner(o, r)
	make("UICorner", { CornerRadius = UDim.new(0, r or L10.UiStyle.RADIUS.icon) }, o)
end
-- Polish UI : texte borné à sa boîte (TextScaled + UITextSizeConstraint, UiStyle.fit) : jamais de débordement ni de texte géant.
function L10.fit(o, maxSize, minSize)
	return L10.UiStyle.fit(Instance, o, maxSize, minSize)
end
-- Graphismes 6 : ombre légère (bandes noires très transparentes, hors de la surface du cadre : bas, et droite pour le panneau). Ne capte aucun clic.
function L10.shadow(o, kind)
	local sh = L10.UiStyle.SHADOW
	for _, st in ipairs(L10.UiStyle.shadowStrips(kind)) do
		local band = make("Frame", {
			Name = "Shadow", Position = UDim2.new(st.position[1], st.position[2], st.position[3], st.position[4]), Size = UDim2.new(st.size[1], st.size[2], st.size[3], st.size[4]),
			BackgroundColor3 = Color3.fromRGB(sh.color[1], sh.color[2], sh.color[3]), BackgroundTransparency = sh.transparency, BorderSizePixel = 0, Active = false, ZIndex = 0,
		}, o)
		make("UICorner", { CornerRadius = UDim.new(0, math.floor(sh.offset / 2)) }, band)
	end
end
-- Retour tactile : le bouton se rétrécit légèrement quand on appuie.
-- Sons : voir Config.SOUNDS (clé -> { id, speed, vol }). Un id vide ou introuvable reste silencieux.
-- Un seul objet Sound par type (réutilisé), volume = définition x réglage général (menu Plus), rien (hors clics) avant que la carte soit prête,
-- aucune erreur si un son ne se charge pas (tout sous pcall).
local soundPool = {}
local soundReady = false -- vrai à la première réception de l'état du joueur (carte et joueur prêts)
local volumeIdx = 1
local function masterVolume()
	return Config.VOLUME_STEPS[volumeIdx] or 1
end
local function getSound(key)
	local snd = soundPool[key]
	if snd and snd.Parent then
		return snd
	end
	local def = Config.SOUNDS[key]
	if not def or def.id == "" then
		return nil
	end
	local alias = Config.SOUND_ALIAS[key] and Config.SOUNDS[Config.SOUND_ALIAS[key]] -- lot 10 : ancienne clé jouée avec le son approuvé (nom et volume d'origine)
	local soundId = (alias and alias.id ~= "") and alias.id or def.id
	local ok, made = pcall(function()
		local s = Instance.new("Sound")
		s.Name = "Sfx_" .. key
		s.SoundId = soundId
		s.PlaybackSpeed = (soundId ~= def.id) and (alias.speed or 1) or (def.speed or 1)
		s.Looped = def.loop == true
		s.Parent = game:GetService("SoundService")
		return s
	end)
	if ok then
		soundPool[key] = made
		return made
	end
	return nil
end
local function playSound(key)
	if not soundReady and key ~= "click" and key ~= "menu" then
		return
	end
	local vol = Config.soundVolume(key, masterVolume())
	if vol <= 0 then
		return
	end
	pcall(function()
		local snd = getSound(key)
		if snd then
			snd.Volume = vol
			snd.TimePosition = 0
			snd:Play()
		end
	end)
end
-- Boucle (lame, boulet) : factor 0..1 = proximité ; en dessous de 1 % elle s'arrête.
local function setLoop(key, factor)
	pcall(function()
		local vol = Config.soundVolume(key, masterVolume()) * (factor or 1)
		local snd = vol > 0.005 and getSound(key) or soundPool[key]
		if not snd then
			return
		end
		if vol > 0.005 then
			snd.Volume = vol
			if not snd.IsPlaying then
				snd:Play()
			end
		elseif snd.IsPlaying then
			snd:Stop()
		end
	end)
end

local lastPress = 0 -- horodatage du dernier appui : sert à ne pas reconstruire un panneau sous le doigt du joueur
local function pressFx(btn)
	local sc = Instance.new("UIScale")
	sc.Parent = btn
	local function to(v)
		TweenService:Create(sc, TweenInfo.new(0.08), { Scale = v }):Play()
	end
	btn.MouseButton1Down:Connect(function()
		lastPress = os.clock()
		playSound("click")
		to(0.93)
	end)
	btn.MouseButton1Up:Connect(function()
		to(1)
	end)
	btn.MouseLeave:Connect(function()
		to(1)
	end)
end

local function text(parent, props)
	if props.BackgroundTransparency == nil then
		props.BackgroundTransparency = 1
	end
	props.Font = props.Font or FONT
	props.TextColor3 = props.TextColor3 or COL.text
	return make("TextLabel", props, parent)
end

-- Style « cartoon glossy » : contour foncé épais, dégradé, coins très arrondis, reflet. kind = fonction (Config.UI.kinds) : colore le bouton.
-- Sans kind, la couleur existante est gardée (boutons de coût, recolorés selon les pièces). Retourne le style ou nil.
local function glossy(obj, kind, radius, thickness)
	if not Config.UI.glossy then
		return nil
	end
	local st = kind and Config.btnStyle(kind) or nil
	if st then
		obj.BackgroundColor3 = st.base
		obj.BackgroundTransparency = 0
	end
	local cr = obj:FindFirstChildOfClass("UICorner") or make("UICorner", {}, obj)
	cr.CornerRadius = UDim.new(0, radius or 14)
	local stroke = obj:FindFirstChildOfClass("UIStroke") or make("UIStroke", {}, obj)
	stroke.Color = st and st.stroke or Color3.fromRGB(14, 24, 18)
	stroke.Thickness = thickness or 3
	make("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(176, 176, 176)), Rotation = 90 }, obj)
	local shine = make("Frame", { Name = "Shine", Size = UDim2.new(1, -12, 0.26, 0), Position = UDim2.fromOffset(6, 3), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.82, BorderSizePixel = 0, Active = false }, obj)
	make("UICorner", { CornerRadius = UDim.new(0, math.max(6, (radius or 14) - 4)) }, shine)
	return st
end

---------------------------------------------------------------- Refonte des menus v4 (retour Studio du 2026-12-16) : application du système visuel de UiStyle
-- Fond profond + accent par catégorie (UiStyle.panelAccent), dégradés (UIGradient « SkinGradient »), liserés doux (UIStroke « SkinStroke »), états survol /
-- appui / désactivé. Rangé dans L15 (limite de 200 variables locales). Purement visuel : aucun remote, aucun achat, aucun identifiant touché.
L15.accent = L10.UiStyle.ACCENT.shop -- accent de la fenêtre ouverte (recalculé à chaque rendu)
function L15.rgb(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end
-- Dégradé vertical d'une surface (kind : panel, header, card, tile, primary, ghost, rail). La couleur de fond passe au blanc : le dégradé donne la teinte.
function L15.grad(obj, kind, accent)
	local g = L10.UiStyle.gradient(kind, accent)
	local ug = obj:FindFirstChild("SkinGradient") or make("UIGradient", { Name = "SkinGradient" }, obj)
	ug.Color = ColorSequence.new(L15.rgb(g.top), L15.rgb(g.bottom))
	ug.Rotation = g.rotation
	obj.BackgroundColor3 = Color3.new(1, 1, 1)
	obj.BackgroundTransparency = 0
	return ug
end
-- Liseré doux (un seul par objet).
function L15.soft(obj, color, transparency, thickness)
	local st = obj:FindFirstChild("SkinStroke") or make("UIStroke", { Name = "SkinStroke", ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, obj)
	st.Color = color
	st.Transparency = transparency or 0.5
	st.Thickness = thickness or 1.5
	return st
end
-- Bouton : relief léger (dégradé multiplicatif blanc -> gris clair), liseré doux, états. La COULEUR de fond reste celle posée par l'appelant (prix payable
-- ou non : paintCost, bouton désactivé COL.dis) ; survol = plus lumineux + liseré net, appui = plus sombre (UiStyle.MOTION), jamais sur un bouton désactivé.
L15.SHADE = { idle = { 1, 0.86 }, hover = { 1, 1 }, press = { 0.82, 0.74 } }
function L15.skinButton(b, strokeColor)
	local old = b:FindFirstChild("Shine")
	if old then
		old:Destroy() -- ancien reflet « glossy » : remplacé par le dégradé
	end
	for _, c in ipairs(b:GetChildren()) do
		if c:IsA("UIGradient") and c.Name ~= "SkinGradient" then
			c:Destroy()
		elseif c:IsA("UIStroke") and c.Name ~= "SkinStroke" then
			c:Destroy()
		end
	end
	local ug = b:FindFirstChild("SkinGradient") or make("UIGradient", { Name = "SkinGradient", Rotation = 90 }, b)
	local st = L15.soft(b, strokeColor or Color3.new(1, 1, 1), 0.7, 1.5)
	local function set(name)
		local k = L15.SHADE[name] or L15.SHADE.idle
		local dis = b.BackgroundColor3 == COL.dis
		if dis then
			k = L15.SHADE.idle
		end
		ug.Color = ColorSequence.new(Color3.new(k[1], k[1], k[1]), Color3.new(k[2], k[2], k[2]))
		st.Transparency = (name == "hover" and not dis) and 0.15 or 0.7
	end
	set("idle")
	b.MouseEnter:Connect(function()
		if not UserInputService.TouchEnabled then
			set("hover")
		end
	end)
	b.MouseLeave:Connect(function()
		set("idle")
	end)
	b.MouseButton1Down:Connect(function()
		set("press")
	end)
	b.MouseButton1Up:Connect(function()
		set(UserInputService.TouchEnabled and "idle" or "hover")
	end)
	b.SelectionGained:Connect(function()
		set("hover")
	end)
	b.SelectionLost:Connect(function()
		set("idle")
	end)
	return b
end

-- Retour Studio : CoreUISafeInsets (et non DeviceSafeInsets) : tout le HUD et les fenêtres passent SOUS la barre Roblox (menu, chat, micro), jamais dessous.
local gui = make("ScreenGui", { Name = "ChipeUI", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, IgnoreGuiInset = false, ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets }, player:WaitForChild("PlayerGui"))
-- Retour Studio : glyphes sûrs seulement (emojis et symboles inconnus de la police : « ▯ ») dans toute l'interface et les étiquettes du monde.
L10.UiStyle.guardGlyphs(player:WaitForChild("PlayerGui"))
task.defer(function()
	L10.UiStyle.guardGlyphs(workspace)
end)

-- HUD fixe : conteneur mis à l'échelle (téléphone, tablette, PC) dont tous les éléments sont ancrés aux bords (voir Layout.lua, testé).
-- Les menus (panneau, éclosion) restent hors du conteneur : ils sont temporaires et s'adaptent à l'écran en fractions.
local hudRoot = make("Frame", { Name = "Hud", BackgroundTransparency = 1, Size = UDim2.fromOffset(900, 520) }, gui)
local hudScale = make("UIScale", { Scale = 1 }, hudRoot)
local hudParts = {} -- nom de Layout -> objet à placer

-- Refonte des menus v4 (retour Studio du 2026-12-16) : écusson de monnaie (CurrencyBadge : médaille hexagonale en relief sur plaque en dégradé, valeur en
-- gros, « +N/s » dessous) au lieu de la gélule noire à pièce ronde. Le compteur « VITESSE » du HUD est SUPPRIMÉ : la vitesse reste un système de jeu, sa
-- valeur se lit dans « Plus » (ligne « Vitesse ») et ses gains arrivent par les récompenses habituelles.
local function coinBadge()
	local f = make("Frame", { Name = "CoinBadge", Size = UDim2.fromOffset(196, 52), BackgroundTransparency = 1 }, hudRoot)
	local scale = make("UIScale", { Scale = 1 }, f)
	local b = CurrencyBadge.build(f, { UiStyle = L10.UiStyle, font = L10.UiStyle.font(Enum, "title"), bodyFont = FONT })
	if b then
		L10.fit(b.value, L10.UiStyle.COIN_BADGE.value, 14) -- grands nombres : la valeur rapetisse (>= 14 px) au lieu de déborder
		return b.value, b.rate, scale, f
	end
	-- repli (construction impossible) : deux textes simples, même place
	local big = text(f, { Position = UDim2.fromOffset(8, 4), Size = UDim2.new(1, -16, 0, 28), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 24, Text = "0" })
	local small = text(f, { Position = UDim2.fromOffset(8, 31), Size = UDim2.new(1, -16, 0, 16), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 13, TextColor3 = COL.green, Text = "" })
	return big, small, scale, f
end
local coinsBig, coinsSmall, coinsScale, coinsFrame = coinBadge()
hudParts.pillCoins = coinsFrame

local carryLbl = text(hudRoot, { Size = UDim2.fromOffset(170, 26), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 16, Text = "", BackgroundTransparency = 0.2, BackgroundColor3 = COL.pill })
corner(carryLbl, 13)
make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 8) }, carryLbl) -- polish : le texte ne touche plus le bord arrondi
carryLbl.Visible = false

local banner = text(hudRoot, { Size = UDim2.fromOffset(330, 40), TextWrapped = true, TextSize = 14, TextColor3 = COL.yellow, BackgroundTransparency = 0.12, BackgroundColor3 = COL.pill, Text = "", Visible = false })
corner(banner, 15)
make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3) }, banner)
L10.fit(banner, 14, 10) -- polish : un événement au long descriptif ne déborde plus de la bannière
make("UIStroke", { Color = COL.yellow, Thickness = 2 }, banner)

-- Barre de vie (visible seulement quand les pv sont entamés) : rouge dégradé, contour épais, texte « ❤ 86/100 ». Attributs Hp / MaxHp du joueur (serveur).
local hpFrame = make("Frame", { Size = UDim2.fromOffset(170, 22), BackgroundColor3 = Color3.fromRGB(40, 12, 14), Visible = false }, hudRoot)
corner(hpFrame, 11)
make("UIStroke", { Color = Color3.fromRGB(20, 8, 10), Thickness = 3 }, hpFrame)
local hpFill = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 82, 82) }, hpFrame)
corner(hpFill, 11)
make("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(170, 170, 170)), Rotation = 90 }, hpFill)
local hpText = text(hpFrame, { Size = UDim2.fromScale(1, 1), TextSize = 12, Text = "", TextStrokeTransparency = 0.3, ZIndex = 3 })
hudParts.hp = hpFrame
local function refreshHp()
	local hp, maxHp = player:GetAttribute("Hp"), player:GetAttribute("MaxHp")
	if type(hp) ~= "number" or type(maxHp) ~= "number" or maxHp <= 0 then
		hpFrame.Visible = false
		return
	end
	hpFrame.Visible = hp < maxHp
	hpText.Text = "PV " .. hp .. "/" .. maxHp
	TweenService:Create(hpFill, TweenInfo.new(0.25), { Size = UDim2.fromScale(math.clamp(hp / maxHp, 0, 1), 1) }):Play()
end
player:GetAttributeChangedSignal("Hp"):Connect(refreshHp)
player:GetAttributeChangedSignal("MaxHp"):Connect(refreshHp)
-- Retour Studio : prise par le chien de Gus = coup minimal visible (flash rouge court + « Aïe ! » + aboiement), sans dégâts ; le serveur renvoie ensuite à la base.
pcall(function()
	local bg = Instance.new("ScreenGui")
	bg.Name = "ChipeBite"
	bg.ResetOnSpawn = false
	bg.IgnoreGuiInset = true
	bg.DisplayOrder = 56
	bg.Parent = player:WaitForChild("PlayerGui")
	local flash = make("Frame", { Name = "BiteFlash", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 40, 40), BackgroundTransparency = 1, BorderSizePixel = 0, Active = false }, bg)
	local ouch = text(bg, { Name = "BiteText", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.38), Size = UDim2.fromOffset(220, 70), TextSize = 32, TextColor3 = Color3.fromRGB(255, 240, 240), TextStrokeTransparency = 0.2, BackgroundTransparency = 1, Text = "Aïe !", TextTransparency = 1 })
	player:GetAttributeChangedSignal("GuardBite"):Connect(function()
		flash.BackgroundTransparency = 0.45
		ouch.TextTransparency = 0
		ouch.Size = UDim2.fromOffset(180, 56)
		TweenService:Create(flash, TweenInfo.new(0.45, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(ouch, TweenInfo.new(0.9, Enum.EasingStyle.Quint), { TextTransparency = 1, Size = UDim2.fromOffset(240, 76) }):Play()
		playSound("bark")
	end)
end)

local toasts = make("Frame", { Size = UDim2.fromOffset(240, 76), BackgroundTransparency = 1, ClipsDescendants = false }, hudRoot)
make("UIListLayout", { Padding = UDim.new(0, 4), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, toasts)

local hint = text(hudRoot, { Size = UDim2.fromOffset(260, 44), TextSize = 14, TextColor3 = COL.yellow, BackgroundColor3 = COL.pill, BackgroundTransparency = 0.15, TextWrapped = true, Text = "", Visible = false }) -- refonte v3 : conseil sobre (fond sombre, plus de gros bouton jaune)
corner(hint, 12)
make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, hint)
L10.fit(hint, 14, 10)

local function toastShow(msg, iconKey)
	local accent = COL.panel
	if msg:find("^🌟") then
		accent = COL.yellow
	elseif msg:find("^😡") or msg:find("^🐕") or msg:find("^🥷") or msg:find("Pas assez") or msg:find("Sac plein") or msg:find("Base pleine") then
		accent = COL.red
	elseif msg:find("^🎯") or msg:find("^🎁") or msg:find("^🌅") or msg:find("^⭐") then
		accent = COL.green
	end
	local iconUrl = iconKey and L10.iconUrl(iconKey) or nil -- thème icônes : PNG de la créature citée (le message n'a pas d'emoji dans ce cas)
	local t = text(toasts, { Size = UDim2.new(1, 0, 0, 30), TextSize = 14, Text = msg, BackgroundColor3 = COL.pill, BackgroundTransparency = 0.08, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y })
	corner(t, 10)
	make("UIStroke", { Color = accent, Thickness = 1.5 }, t)
	make("UIPadding", { PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5), PaddingLeft = UDim.new(0, iconUrl and 40 or 8), PaddingRight = UDim.new(0, 8) }, t)
	if iconUrl then
		make("ImageLabel", { Name = "ToastIcon", BackgroundTransparency = 1, Size = UDim2.fromOffset(30, 30), Position = UDim2.fromOffset(4, 4), Image = iconUrl, ScaleType = Enum.ScaleType.Fit }, t)
	end
	local sc = make("UIScale", { Scale = 0.6 }, t)
	TweenService:Create(sc, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	Debris:AddItem(t, math.max(L10.UiStyle.TOAST.seconds, L15.Onboarding.readSeconds(msg))) -- lisible : 1,5 s + 0,06 s par caractère (9 s au plus)
end
-- Refonte v3 (UiStyle.TOAST, §1.4) : UNE notification visible à la fois, file de 3 au plus (UiStyle.toastPush / toastNext : messages identiques fusionnés
-- « (x3) », « +N » additionnés, priorité alerte > rare > info, une info qui attend plus de 5 s expire), 2,5 s chacune ; rien pendant une cinématique
-- (les retours d'achat restent visibles menu ouvert) : les messages attendent puis passent dans l'ordre.
local toastQ = { q = L10.UiStyle.toastQueue(), pumping = false, busyUntil = 0 }
local function toastPrio(msg)
	if msg:find("^😡") or msg:find("^🐕") or msg:find("^🥷") or msg:find("Pas assez") or msg:find("Sac plein") or msg:find("Base pleine") then
		return 3
	elseif msg:find("^🌟") then
		return 2
	end
	return 1
end
local function toastPump()
	-- UI adaptative : le bandeau de zone (Ambience) partage l'emplacement des notifications : elles attendent sa fin (ZoneBannerUntil, attribut local)
	local blocked = player:GetAttribute("CineActive") == true or os.clock() < (tonumber(player:GetAttribute("ZoneBannerUntil")) or 0)
	if not blocked and os.clock() >= toastQ.busyUntil then
		local e = L10.UiStyle.toastNext(toastQ.q, os.clock())
		if e then
			toastQ.busyUntil = os.clock() + math.max(L10.UiStyle.TOAST.seconds, L15.Onboarding.readSeconds(L10.UiStyle.toastText(e))) + 0.15
			player:SetAttribute("ToastBusyUntil", toastQ.busyUntil) -- lu par Ambience : pas de bandeau de zone par-dessus une notification
			toastShow(L10.UiStyle.toastText(e), e.extra)
		end
	end
	if #toastQ.q.list > 0 and not toastQ.pumping then
		toastQ.pumping = true
		task.delay(0.4, function()
			toastQ.pumping = false
			toastPump()
		end)
	end
end
local function toast(msg, iconKey, prio) -- retours Studio 4 : prio facultative (2 = réponse directe à un achat du joueur : passe avant les infos en file)
	if type(msg) ~= "string" or msg == "" then
		return
	end
	for _, c in ipairs(toasts:GetChildren()) do
		if c:IsA("TextLabel") and c.Text == msg then
			return -- déjà à l'écran
		end
	end
	L10.UiStyle.toastPush(toastQ.q, msg, os.clock(), math.max(toastPrio(msg), tonumber(prio) or 1), iconKey)
	toastPump()
end
-- Lot 17 (idée 2, évolution des pets, DÉSACTIVÉE : Config.EVOLUTION.enabled = false) : réception seule. Le serveur répond sur « Evo » à evoPreview / evolve ;
-- l'aperçu est gardé (L15.evoView) pour la future fiche « ✨ Évoluer » (non faite) ; aucun calcul ici, le serveur décide doublons, coût et interdits.
L15.REvo = Remotes:WaitForChild("Evo")
L15.REvo.OnClientEvent:Connect(function(m)
	if type(m) ~= "table" then
		return
	end
	if m.k == "preview" and type(m.view) == "table" then
		L15.evoView = m.view
	elseif m.k == "done" then
		L15.evoView = nil
	end
end)

---------------------------------------------------------------- Pop d'éclosion
local pop = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.3, 0), Size = UDim2.fromOffset(340, 240), BackgroundTransparency = 1, Visible = false, ZIndex = 10 }, gui)
local popScale = make("UIScale", { Scale = 1 }, pop)
local popRarity = text(pop, { Size = UDim2.new(1, 0, 0, 30), TextSize = 22, Text = "", TextStrokeTransparency = 0 })
L10.popRarityFit = make("UITextSizeConstraint", { MinTextSize = 12, MaxTextSize = 28 }, popRarity) -- polish : « ⬆ AMÉLIORÉ ! Légendaire → Mythique » tient dans la carte
popRarity.TextScaled = true
local popEmoji = text(pop, { Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 110), TextSize = 32, Text = "" }) -- refonte v3 : <= 32 px
local popName = text(pop, { Position = UDim2.fromOffset(0, 142), Size = UDim2.new(1, 0, 0, 36), TextSize = 28, Text = "", TextStrokeTransparency = 0 })
L10.fit(popName, 28, 14) -- polish : nom long (taille + mutation + espèce) sans débordement
local popInfo = text(pop, { Position = UDim2.fromOffset(0, 180), Size = UDim2.new(1, 0, 0, 28), TextSize = 20, Text = "", TextStrokeTransparency = 0 })
local popOdds = text(pop, { Position = UDim2.fromOffset(0, 208), Size = UDim2.new(1, 0, 0, 24), TextSize = 16, Text = "", TextColor3 = COL.muted, TextStrokeTransparency = 0.4 })
local popToken = 0
local flash = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 0 }, gui)

-- Effets 3D (VfxKit) : modèles d'effets publiés par le serveur dans ReplicatedStorage.VfxTemplates ; qualité Basse sur tactile (3 effets simultanés
-- au plus, 40 particules par émetteur, pas de faisceau) ; un modèle absent ou une erreur = l'effet est simplement sauté.
local function vfxEnv()
	return {
		clone = function(key)
			local folder = ReplicatedStorage:FindFirstChild("VfxTemplates")
			local t = folder and folder:FindFirstChild(key)
			return t and t:Clone() or nil
		end,
		tween = TweenService, debris = Debris, parent = workspace, delay = task.delay, color = Color3.fromRGB,
	}
end
local function playVfxAt(names, tier, cf)
	if not Config.animEnabled("vfx3d") or not cf then
		return
	end
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local q = VfxKitMod.quality(touch, Config.VFX.quality)
	for _, name in ipairs(names) do
		if not Vfx.admit(Vfx.active, q) then
			break
		end
		local plan = Vfx.plan(name, tier, q, 1)
		if plan then
			Vfx.play(vfxEnv(), plan, cf)
		end
	end
end
-- Retour Studio du 2026-12-13 : plus d'effets 3D au sol à l'éclosion (piliers, cercles runiques, ondes : « flaques » qui gênaient). Le pet est le héros.

-- Animations d'interface (Config.Animations.uiFx / pulse) : balayage de brillance sur le bandeau de rareté, flash de vignette coloré, pulsation légère de
-- ColorCorrection et Bloom. Tout sous pcall, nettoyé par Debris ; coupé sur demande.
local function shineSweep(label, tint)
	if not Config.animEnabled("uiFx") then
		return
	end
	pcall(function()
		label.ClipsDescendants = true
		local shine = make("Frame", { Name = "Shine", Size = UDim2.new(0.18, 0, 1.6, 0), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(Easing.shineX(0), 0.5), Rotation = 18, BackgroundColor3 = tint or Color3.new(1, 1, 1), BackgroundTransparency = 0.55, BorderSizePixel = 0, ZIndex = 5 }, label)
		TweenService:Create(shine, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromScale(Easing.shineX(1), 0.5), BackgroundTransparency = 1 }):Play()
		Debris:AddItem(shine, 1.1)
	end)
end
local function vignetteFlash(color, strength)
	if not Config.animEnabled("uiFx") then
		return
	end
	pcall(function()
		local g = make("ScreenGui", { Name = "UiFxVignette", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 40 }, player:WaitForChild("PlayerGui"))
		local function edge(anchor, pos, size, rot)
			local f = make("Frame", { AnchorPoint = anchor, Position = pos, Size = size, BackgroundColor3 = color, BackgroundTransparency = 1 - 0.55 * strength, BorderSizePixel = 0, Active = false }, g)
			make("UIGradient", { Rotation = rot, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }) }, f)
			TweenService:Create(f, TweenInfo.new(0.7, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
		end
		edge(Vector2.new(0, 0), UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.22), 90)
		edge(Vector2.new(0, 1), UDim2.fromScale(0, 1), UDim2.fromScale(1, 0.22), -90)
		edge(Vector2.new(0, 0), UDim2.fromScale(0, 0), UDim2.fromScale(0.16, 1), 0)
		edge(Vector2.new(1, 0), UDim2.fromScale(1, 0), UDim2.fromScale(0.16, 1), 180)
		Debris:AddItem(g, 1)
	end)
end
local function pulseLighting(strength)
	if not Config.animEnabled("pulse") then
		return
	end
	pcall(function()
		local Lighting = game:GetService("Lighting")
		local bloom, grade = Lighting:FindFirstChild("ChipeBloom"), Lighting:FindFirstChild("ChipeGrade")
		if bloom and bloom:IsA("BloomEffect") and not bloom:GetAttribute("Pulsing") then
			local base = bloom.Intensity
			bloom:SetAttribute("Pulsing", true)
			TweenService:Create(bloom, TweenInfo.new(0.18, Enum.EasingStyle.Quad), { Intensity = base + 0.5 * strength }):Play()
			task.delay(0.2, function()
				TweenService:Create(bloom, TweenInfo.new(0.9, Enum.EasingStyle.Sine), { Intensity = base }):Play()
				task.delay(1, function()
					bloom.Intensity = base
					bloom:SetAttribute("Pulsing", nil)
				end)
			end)
		end
		if grade and grade:IsA("ColorCorrectionEffect") and not grade:GetAttribute("Pulsing") then
			local base = grade.Brightness
			grade:SetAttribute("Pulsing", true)
			TweenService:Create(grade, TweenInfo.new(0.18, Enum.EasingStyle.Quad), { Brightness = base + 0.07 * strength }):Play()
			task.delay(0.2, function()
				TweenService:Create(grade, TweenInfo.new(0.9, Enum.EasingStyle.Sine), { Brightness = base }):Play()
				task.delay(1, function()
					grade.Brightness = base
					grade:SetAttribute("Pulsing", nil)
				end)
			end)
		end
	end)
end

-- Montée de niveau de la maison (D.4) : échafaudage, poussière + onde, ancienne maison qui s'enfonce, nouvelle qui monte (BaseUpgradeFx, toutes les bases
-- visibles) ; bannière, fanfare et confettis arrivent avec la notification « levelup » du serveur ; la caméra large est gérée par Cinematics.
do
	local skipEvent = Instance.new("BindableEvent")
	skipEvent.Name = "SkipBaseUpgrade"
	skipEvent.Parent = ReplicatedStorage
	local okFx, fxErr = pcall(function()
		local UpgradeMod = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Upgrade"))
		local BaseUpgradeFx = require(script.Parent:WaitForChild("BaseUpgradeFx"))
		BaseUpgradeFx.start({ Config = Config, Upgrade = UpgradeMod.new(Config, Easing), vfx = playVfxAt, skipEvent = skipEvent })
	end)
	if not okFx then
		warn("[BaseUpgradeFx] " .. tostring(fxErr))
	end
end

-- quiet (éclosion 3D) : la scène 3D montre déjà le pet, sa carte et ses effets ; seuls les effets hors écran restent (offre « rare », jeton de la carte).
local function revealCard(info, viaFx, quiet)
	local def = Config.PETS[info.p]
	if Config.tierAtLeast(def.tier, "announce") and tryOfferLater then
		tryOfferLater("rare")
	end
	if quiet then
		popToken += 1
		pop.Visible = false
		return
	end
	local tier = Config.TIERS[def.tier]
	popToken += 1
	local token = popToken
	-- thème icônes : l'animal s'affiche en PNG ; sans PNG, rien (jamais d'emoji à l'apparition)
	local popUrl = L10.iconUrl(L10.IconKeys.species(Config.BESTIARY, info.p))
	popEmoji.Text = ""
	local popImg = popEmoji:FindFirstChild("PopIcon") or make("ImageLabel", { Name = "PopIcon", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromOffset(104, 104) }, popEmoji)
	popImg.Image = popUrl or ""
	popImg.Visible = popUrl ~= nil
	popEmoji.Rotation = -14
	TweenService:Create(popEmoji, TweenInfo.new(0.5, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), { Rotation = 0 }):Play()
	popRarity.Text = Config.tierAtLeast(def.tier, "announce") and ("★ " .. string.upper(tier.name) .. " ★") or string.upper(tier.name)
	popRarity.TextColor3 = tier.color
	L10.popRarityFit.MaxTextSize = Config.tierAtLeast(def.tier, "announce") and 28 or 20
	popName.Text = Config.petName(info.p, info.s, info.m)
	popName.TextColor3 = tier.color
	popInfo.Text = tier.name .. "  ·  +" .. fmt(info.inc) .. "/s"
	pop.Visible = true
	-- UI adaptative : la carte (340 x 240 px) tient dans l'écran (elle dépassait en haut sur téléphone en paysage) : échelle et centre de UiStyle.popFit
	pcall(function()
		local a = gui.AbsoluteSize
		local k, cy = L10.UiStyle.popFit(a.X, a.Y)
		L15.popK = k
		pop.Position = UDim2.new(0.5, 0, 0, cy)
	end)
	popScale.Scale = 0.2 * (L15.popK or 1)
	-- Révélation par rareté : style calculé (Reveal.style) d'après la rareté et la probabilité réelle « 1 sur N » envoyée par le serveur.
	local oneIn = type(info.oneIn) == "number" and info.oneIn > 0 and info.oneIn or nil
	-- lot 10 : compteur de référence figé par le serveur (Odds.label, identique pour tous) ; repli sur la probabilité réelle si le serveur ne l'a pas envoyé
	popOdds.Text = (type(info.o) == "number" and L10.oddsText(info.o)) or (oneIn and Config.fmtOdds(oneIn)) or ""
	local reduced = Config.REVEAL.forceReduced or (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
	local st = Reveal.style(Config, def.tier, oneIn, reduced)
	if info.upgraded == true and Config.TIERS[info.egg] then
		popRarity.Text = "⬆ AMÉLIORÉ ! " .. Config.TIERS[info.egg].name .. " → " .. tier.name
		L10.popRarityFit.MaxTextSize = 22
	end
	if st.secret then
		popRarity.Text = "✦ " .. st.label .. " ✦"
		popRarity.TextColor3 = st.color
		L10.popRarityFit.MaxTextSize = 26
	end
	-- révélation très courte (Commun, Peu commun : sous le plancher d'animation) : carte seule ≈ 2 s, sans rayons, flash, vignette ni secousse
	local short = not viaFx and not st.secret and L10.quick(def.tier)
	if Config.REVEAL.Enabled and not viaFx and not short then -- lot 10 : remplacé par HatchFx quand l'écran d'éclosion a tourné
		RevealFx.play(gui, st, UDim2.new(0.5, 0, 0.3, -35))
	end
	local big = Config.tierAtLeast(def.tier, "announce") or info.m > 1 or (Config.sizeRank(info.s) or 0) >= 4
	if st.flash > 0 and not short then
		flash.BackgroundColor3 = Config.MUTS[info.m].color or st.color
		flash.BackgroundTransparency = 1 - 0.7 * st.flash
		TweenService:Create(flash, TweenInfo.new(0.35 + 0.5 * st.flash), { BackgroundTransparency = 1 }):Play()
	end
	if not viaFx then -- lot 10 : HatchFx joue hatch_r1..r10 lui-même
		playSound(Config.hatchSoundKey(def.tier, st.secret))
	end
	if Config.tierAtLeast(def.tier, "shine") and not short then -- rareté croissante : brillance sur le bandeau dès Épique, vignette colorée et pulsation dès Légendaire
		shineSweep(popRarity, tier.color:Lerp(Color3.new(1, 1, 1), 0.6))
		if Config.tierAtLeast(def.tier, "announce") or st.secret then
			vignetteFlash(st.secret and st.color or tier.color, math.min(1, 0.4 + 0.15 * def.tier))
			pulseLighting(math.min(1.5, 0.5 + 0.2 * def.tier))
		end
	end
	if st.shake > 0.2 and not short then -- secousse de la caméra proportionnelle à la rareté
		task.spawn(function()
			local char = player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if not hum then
				return
			end
			local frames = math.floor(8 + 12 * st.shake)
			for k = 1, frames do
				local amp = 0.8 * st.shake * (1 - k / frames)
				hum.CameraOffset = Vector3.new((math.random() - 0.5) * amp, (math.random() - 0.5) * amp, 0)
				task.wait(0.03)
			end
			hum.CameraOffset = Vector3.zero
		end)
	end
	TweenService:Create(popScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = L15.popK or 1 }):Play()
	task.delay(st.secret and 3.4 or (short and 2 or 2.6), function()
		if token == popToken then
			pop.Visible = false
		end
	end)
end

-- Lot 10 : sons de l'écran d'éclosion. Avant la révélation : l'œuf tremble (egg_shake) ; à la révélation : hatch_r1..r10 de la rareté, fanfare et tirage secret
-- (N >= 1 000 000) = jackpot_rare (une seule fois par éclosion). « divine » (r10, au départ) n'ajoute rien : hatch_r10 sonne déjà à la révélation.
function L10.hatchSound(key, r, st)
	if not st.revealed then
		if key == "hatch" or key == "hatchSecret" then
			playSound("egg_shake")
		end
	elseif key == "fanfare" or key == "secret" then
		if not st.jackpot then
			st.jackpot = true
			playSound("jackpot_rare")
		end
	elseif key ~= "divine" and not st.tierSound then
		st.tierSound = true
		playSound(Config.hatchSoundR(r))
	end
end
-- Écran d'éclosion du lot 10 (HatchPlan + HatchFx) ; la carte du pet (revealCard) s'affiche à la révélation. Retourne faux si désactivé (ancienne révélation).
function L10.hatch(info, def)
	if not (Config.HATCH_FX.Enabled and Config.REVEAL.Enabled) then
		return false
	end
	if L10.quick(def.tier) then -- sous le plancher d'animation : révélation rapide (carte seule)
		return false
	end
	local r = def.tier
	local o = (type(info.o) == "number" and info.o == info.o and info.o >= 1) and info.o or nil
	local reduced = Config.REVEAL.forceReduced or (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled) -- mobile : particules / 2
	local carry = player:GetAttribute("Carry")
	local first = info.first == true and not L10.seenTier[r]
	L10.seenTier[r] = true
	local okPlan, plan = pcall(L10.HatchPlan.plan, r, o, { reduced = reduced, firstTime = first, still = type(carry) == "number" and carry > 0 })
	if not okPlan or type(plan) ~= "table" then
		return false
	end
	if type(plan.beats) == "table" then -- la machine à sous (SlotFx) a déjà tourné avant : pas de seconde machine dans l'écran d'éclosion
		local kept = {}
		for _, b in ipairs(plan.beats) do
			if not (type(b) == "table" and b.kind == "slot") then
				kept[#kept + 1] = b
			end
		end
		plan.beats = kept
	end
	local tier = Config.TIERS[r]
	local st = { revealed = false }
	if L10.hatch3d(info, def, r, o) then -- éclosion 3D (file, passage) ; refus ou erreur : écran 2D ci-dessous
		return true
	end
	if L10.active then -- jamais deux écrans empilés (éclosion instantanée de toute la base) : le précédent se termine (sa carte est révélée)
		pcall(L10.active.stop)
		L10.active = nil
	end
	L10.active = L10.HatchFx.play(gui, plan, {
		colors = { main = tier.color, second = tier.color2 },
		rarityName = tier.name,
		petText = nil, -- polish : jamais d'emoji de créature à la révélation (la carte revealCard montre l'icône PNG)
		fmtOdds = L10.Odds.label,
		sound = function(key)
			L10.hatchSound(key, r, st)
		end,
		onReveal = function()
			st.revealed = true
			revealCard(info, true)
		end,
	})
	return true
end
-- Plancher d'animation (décision utilisateur, Shared/HatchFloor) : vrai si cette rareté passe en révélation rapide (sous le plancher du joueur, 3D active).
function L10.quick(r)
	return Config.HATCH_3D ~= nil and Config.HATCH_3D.Enabled == true and not L10.h3dOff and not L10.HatchFloor.full(state and state.hf, r)
end
-- Éclosion 3D (Hatch3D + Hatch3DPlan + PetAnim) : contrôleur créé au premier usage (require sous pcall : une erreur ne casse jamais ce script).
-- Retourne vrai si l'éclosion a été confiée à la scène 3D. Ses sons reprennent ceux de l'écran 2D (egg_shake, hatch_rN, jackpot dès r8 ou tirage secret).
function L10.hatch3d(info, def, r, o)
	if not (Config.HATCH_3D and Config.HATCH_3D.Enabled) or L10.h3dOff then
		return false
	end
	if not L10.h3d then
		local ok, res = pcall(function()
			local Shared = ReplicatedStorage:WaitForChild("Shared")
			local AssetsMod = require(Shared:WaitForChild("Assets"))
			return require(script.Parent:WaitForChild("Hatch3D")).new({
				Plan = require(Shared:WaitForChild("Hatch3DPlan")),
				PetAnim = require(Shared:WaitForChild("PetAnim")),
				playerGui = player:WaitForChild("PlayerGui"),
				UiStyle = L10.UiStyle, -- UI adaptative 2 : légende et boutons à la taille de l'appareil (UiStyle.hatchFit)
				deviceClass = function(w, h)
					return L10.UiStyle.deviceClass(UserInputService.TouchEnabled, UserInputService.KeyboardEnabled, UserInputService.GamepadEnabled, w, h)
				end,
				RS = ReplicatedStorage,
				RunService = RunService,
				UserInputService = UserInputService,
				TweenService = TweenService,
				reduced = Config.REVEAL.forceReduced or (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled),
				orient = function(idx)
					return AssetsMod.petOrientation(Config.petOrient, idx)
				end,
				sound = function(event, item)
					if event == "shake" then
						playSound("egg_shake")
					elseif event == "reveal" then
						playSound(Config.hatchSoundR(item.r))
						if item.jackpot then
							playSound("jackpot_rare")
						end
					end
				end,
				fallback = function(item) -- 3D coupée en cours de file : l'ancienne révélation reprend chaque éclosion restante
					L10.h3dOff = true
					revealCard(item.info, false)
				end,
			})
		end)
		if not ok then
			warn("[Hatch3D] indisponible, écran 2D : " .. tostring(res))
			L10.h3dOff = true
			return false
		end
		L10.h3d = res
	end
	local tier = Config.TIERS[r]
	local announce = Config.tierAtLeast(r, "announce")
	local oneIn = type(info.oneIn) == "number" and info.oneIn > 0 and info.oneIn or nil
	local rarity = announce and ("★ " .. string.upper(tier.name) .. " ★") or string.upper(tier.name)
	if info.upgraded == true and Config.TIERS[info.egg] then
		rarity = "⬆ " .. Config.TIERS[info.egg].name .. " → " .. tier.name
	end
	local odds = (o and L10.oddsText(o)) or (oneIn and Config.fmtOdds(oneIn)) or ""
	local size = Config.SIZES[info.s]
	return L10.h3d.enqueue({
		info = info,
		r = r,
		petIdx = info.p,
		mut = info.m, -- lot 19 : aura Doré / Néon autour du pet révélé (Hatch3DPlan.fxKeys)
		name = Config.petName(info.p, info.s, info.m),
		rarityText = rarity,
		color = tier.color,
		color2 = tier.color2,
		sub = "+" .. fmt(info.inc or 0) .. "/s" .. (odds ~= "" and ("  ·  " .. odds) or ""),
		emoji = nil, -- polish : aucune créature en emoji (la scène 3D montre le modèle)
		sizeScale = size and size.scale or 1,
		jackpot = r >= 8 or (oneIn ~= nil and oneIn >= 1000000),
		onReveal = function()
			revealCard(info, true, true)
		end,
		onSeen = function() -- scène vue jusqu'à la carte sans « Passer » : le serveur vérifie puis monte le plancher si c'était sa rareté
			if type(info.hid) == "number" and L10.HatchFloor.eligible(state and state.hf, r) then
				RAction:FireServer("hatchSeen", info.hid)
			end
		end,
	}) == true
end
local function revealPop(info)
	local def = Config.PETS[info.p]
	if def and L10.hatch(info, def) then
		return
	end
	revealCard(info, false)
end

---------------------------------------------------------------- Promesse d'accueil : visible tout de suite, ne bloque rien
-- Une carte compacte (titre, promesse, bouton vert « Jouer ») en haut au centre pendant Config.PROMISE.seconds ; le joueur peut agir pendant ce temps
-- (l'œuf de départ éclot en quelques secondes). Une seule fois par session.
local function showPromise()
	-- Refonte du début de jeu : un profil neuf voit la visite des lieux tout de suite ; la carte de promesse passait SOUS les bandeaux noirs de la cinématique
	-- (deux messages à la fois). Elle n'est donc montrée qu'aux joueurs qui n'ont pas de visite automatique, et se range dès qu'une cinématique démarre.
	if state and Config.cineEnabled("tour") and type(state.story) == "table" and state.story.ch == 0 and state.hatched == 0 and not (type(state.cine) == "table" and state.cine.tour == true) then
		return
	end
	local card = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -140), Size = UDim2.fromOffset(340, 122), BackgroundColor3 = COL.bg, ZIndex = 30 }, gui) -- lot 26 : 122 px pour un bouton de 44 px
	corner(card, 20)
	make("UIStroke", { Color = Color3.fromRGB(14, 24, 18), Thickness = 4 }, card)
	make("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(70, 160, 110), Color3.fromRGB(20, 60, 40)), Rotation = 90 }, card)
	text(card, { Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 30), Text = "🥚 " .. Config.TITLE, TextSize = 24, TextColor3 = COL.yellow, TextStrokeTransparency = 0.3, ZIndex = 31 })
	text(card, { Position = UDim2.fromOffset(12, 36), Size = UDim2.new(1, -24, 0, 36), Text = Config.TAGLINE, TextSize = 14, TextWrapped = true, ZIndex = 31 })
	local play = make("TextButton", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -6), Size = UDim2.fromOffset(140, 44), Text = Config.PROMISE.button, Font = FONT, TextSize = 15, ZIndex = 32 }, card)
	local st = glossy(play, "play", 12, 2)
	if st then
		play.TextColor3 = st.text
	end
	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		TweenService:Create(card, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Position = UDim2.new(0.5, 0, 0, -140) }):Play()
		Debris:AddItem(card, 0.5)
	end
	play.Activated:Connect(close)
	local cineConn
	cineConn = player:GetAttributeChangedSignal("CineActive"):Connect(function()
		if player:GetAttribute("CineActive") == true then
			close()
		end
		if closed and cineConn then
			cineConn:Disconnect()
		end
	end)
	TweenService:Create(card, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.new(0.5, 0, 0, 10) }):Play()
	task.delay(Config.PROMISE.seconds, function()
		close()
		if cineConn then
			cineConn:Disconnect()
		end
	end)
end

---------------------------------------------------------------- Introduction (nouveaux joueurs uniquement)
local introChecked = false
local function showIntro()
	local f = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(8, 22, 15), BackgroundTransparency = 0.04, ZIndex = 50 }, gui)
	make("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(30, 80, 55), Color3.fromRGB(6, 16, 11)), Rotation = 90 }, f)
	local box = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(420, 340), BackgroundTransparency = 1, ZIndex = 51 }, f)
	text(box, { Size = UDim2.new(1, 0, 0, 70), Text = "🥚 " .. Config.TITLE, TextSize = 28, TextColor3 = COL.yellow, TextStrokeTransparency = 0.4, ZIndex = 52 })
	text(box, { Position = UDim2.fromOffset(0, 72), Size = UDim2.new(1, 0, 0, 44), Text = Config.TAGLINE, TextSize = 18, TextWrapped = true, ZIndex = 52 })
	text(box, { Position = UDim2.fromOffset(0, 122), Size = UDim2.new(1, 0, 0, 140), Text = Config.LORE, TextSize = 14, TextWrapped = true, TextColor3 = COL.muted, Font = Enum.Font.Gotham, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 52 })
	local go = make("TextButton", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.fromOffset(260, 54), BackgroundColor3 = COL.yellow, Text = "Commencer l'aventure", Font = FONT, TextSize = 20, TextColor3 = COL.dark, ZIndex = 52 }, box)
	corner(go, 14)
	pressFx(go)
	go.Activated:Connect(function()
		playSound("claim")
		f:Destroy()
	end)
end

---------------------------------------------------------------- Panneaux
-- Retour Studio : fenêtre <= 70 % x 80 % de la zone sûre (bureau), 92 % x 88 % (téléphone), centrée SOUS la barre Roblox (ScreenInsets), défilement interne.
L15.touchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
L15.modalFrac = L15.touchOnly and L10.UiStyle.MODAL.phone or L10.UiStyle.MODAL.desk
local panelFrame = make("Frame", { Name = "Panel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(L15.modalFrac[1], L15.modalFrac[2]), BackgroundColor3 = COL.bg, Visible = false, ZIndex = 20 }, gui)
-- polish : ZIndex 20 : le menu passe au-dessus des widgets du HUD posés dans le même ScreenGui (barre du boss 8, carte d'éclosion 10)
corner(panelFrame, L10.UiStyle.RADIUS.panel)
make("UISizeConstraint", { MaxSize = Vector2.new(560, 470) }, panelFrame)
make("UIStroke", { Color = COL.panel, Thickness = L10.UiStyle.STROKE.panel }, panelFrame)
L10.shadow(panelFrame, "panel") -- graphismes 6 : même cadre (coins, bordure, ombre) pour tous les panneaux : boutique, calendrier, bestiaire, bonus, kiosque, menu
local titleLbl = text(panelFrame, { Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -70, 0, 34), TextXAlignment = Enum.TextXAlignment.Left, TextSize = L10.UiStyle.TEXT.title, Font = L10.UiStyle.font(Enum, "title"), Text = "" })
local closeBtn = make("TextButton", { Name = "Close", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 4), Size = UDim2.fromOffset(44, 44), BackgroundColor3 = COL.panel, Text = "", Font = FONT, TextSize = 18, TextColor3 = COL.text }, panelFrame)
local closeStyle = glossy(closeBtn, "close", 12, 3)
-- Retour Studio : croix DESSINÉE (deux barres tournées), plus de glyphe « ✕ » (affiché « ▯ » par la police).
for _, rot in ipairs({ 45, -45 }) do
	make("Frame", { Name = "Cross", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(20, 4), Rotation = rot, BorderSizePixel = 0, BackgroundColor3 = closeStyle and closeStyle.text or COL.text, ZIndex = closeBtn.ZIndex + 1, Active = false }, closeBtn)
end
corner(closeBtn, 22) -- lot 26 (P4-6) : 44 px (était 34)
pressFx(closeBtn)
local tabsFrame = make("Frame", { Position = UDim2.fromOffset(12, 46), Size = UDim2.new(1, -24, 0, 34), BackgroundTransparency = 1 }, panelFrame)
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, L10.UiStyle.SPACING.sm) }, tabsFrame)
local scroll = make("ScrollingFrame", {
	Position = UDim2.fromOffset(10, 86), Size = UDim2.new(1, -20, 1, -96), BackgroundTransparency = 1, BorderSizePixel = 0,
	ScrollBarThickness = 5, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
	SelectionGroup = true, -- lot 18 : la manette reste dans la liste du panneau (boutons des lignes sélectionnables)
}, panelFrame)
make("UIListLayout", { Padding = UDim.new(0, L10.UiStyle.SPACING.sm), SortOrder = Enum.SortOrder.LayoutOrder }, scroll)
-- Refonte des menus v4 : cadre de fenêtre stylé. Fond en dégradé profond, liseré doux à la couleur d'accent de la catégorie, bandeau de titre teinté avec
-- un filet d'accent, onglets en « segment » sur un rail sombre, croix sombre ronde. Marqué « UiModalRoot » : les infobulles savent qu'une fenêtre est ouverte.
L15.grad(panelFrame, "panel")
L15.panelStroke = panelFrame:FindFirstChildOfClass("UIStroke")
L15.panelHeader = make("Frame", { Name = "Header", Size = UDim2.new(1, 0, 0, 50), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 0, Active = false }, panelFrame)
corner(L15.panelHeader, L10.UiStyle.RADIUS.panel)
L15.headerGrad = make("UIGradient", { Rotation = 90 }, L15.panelHeader)
L15.headerLine = make("Frame", { Name = "AccentLine", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.new(1, -32, 0, 2), BorderSizePixel = 0, BackgroundColor3 = COL.yellow, ZIndex = 0, Active = false }, L15.panelHeader)
L15.titleBar = make("Frame", { Name = "TitleAccent", Position = UDim2.fromOffset(6, 14), Size = UDim2.fromOffset(4, 22), BorderSizePixel = 0, BackgroundColor3 = COL.yellow, Active = false }, panelFrame)
corner(L15.titleBar, 2)
L15.tabsBack = make("Frame", { Name = "TabsBack", BackgroundColor3 = COL.pill, BackgroundTransparency = 0.15, BorderSizePixel = 0, ZIndex = 0, Active = false }, panelFrame)
corner(L15.tabsBack, 19)
L15.soft(L15.tabsBack, COL.line, 0.6, 1)
L15.skinButton(closeBtn, COL.line)
closeBtn.BackgroundColor3 = COL.cardHi
for _, c in ipairs(closeBtn:GetChildren()) do
	if c.Name == "Cross" then
		c.BackgroundColor3 = COL.text
	end
end
pcall(function()
	panelFrame:SetAttribute("UiModalRoot", "panel")
	CollectionService:AddTag(panelFrame, "UiModalRoot")
end)
-- Teinte de la fenêtre selon la catégorie et l'onglet ouverts (boutique or, Robux vert, Passe violet, Packs orange, Couveuse cyan...).
function L15.applyAccent()
	local a = L10.UiStyle.panelAccent(panel and panel.name, panel and panel.tab, panel and panel.cat)
	L15.accent = a
	local g = L10.UiStyle.gradient("header", a)
	L15.headerGrad.Color = ColorSequence.new(L15.rgb(g.top), L15.rgb(g.bottom))
	L15.headerLine.BackgroundColor3 = L15.rgb(a)
	L15.titleBar.BackgroundColor3 = L15.rgb(a)
	if L15.panelStroke then
		L15.panelStroke.Color = L15.rgb(L10.UiStyle.mix(L10.UiStyle.COLORS.line, a, 0.45))
		L15.panelStroke.Transparency = 0.2
	end
end

-- Refonte v5 : identité PROPRE à chaque menu (UiStyle.IDENTITY : forme du cadre, ornement, filet et texture du bandeau, alignement, casse et icône du titre,
-- coins des onglets, des cartes et des boutons). Appelée à chaque rendu après applyAccent ; purement visuel (aucun remote, achat ni prix touché).
L15.titles = { shop = "Boutique", dex = "Collection", quests = "Missions", bonus = "Bonus", top = "Classement", more = "Plus", raven = "Corbeau", kiosk = "Kiosque" }
L15.ident, L15.identKey = L10.UiStyle.IDENTITY.shop, "shop"
function L15.applyIdentity(hasHeader)
	local US = L10.UiStyle
	local id, key = US.identityOf(panel and panel.name, panel and panel.tab)
	L15.ident, L15.identKey = id, key
	local okId, errId = pcall(function()
		local cr = panelFrame:FindFirstChildOfClass("UICorner")
		if cr then
			cr.CornerRadius = UDim.new(0, id.radius.panel)
		end
		local hc = L15.panelHeader:FindFirstChildOfClass("UICorner")
		if hc then
			hc.CornerRadius = UDim.new(0, id.radius.panel)
		end
		if L15.panelStroke then
			L15.panelStroke.Thickness = id.stroke
		end
		local tc = L15.tabsBack:FindFirstChildOfClass("UICorner")
		if tc then
			tc.CornerRadius = UDim.new(0, id.tabs == "pill" and 19 or math.min(19, id.radius.tab + 4))
		end
		L15.headerLine.Visible = false -- le filet du bandeau est celui de l'identité (rulePlan)
		-- titre : casse, alignement, icône dessinée
		titleLbl.Text = US.identityTitle(id, L15.titles[panel.name] or "")
		local left = id.align == "left"
		titleLbl.TextXAlignment = left and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center
		titleLbl.Position = left and UDim2.fromOffset(48, 8) or UDim2.fromOffset(60, 8)
		titleLbl.Size = left and UDim2.new(1, -102, 0, 34) or UDim2.new(1, -120, 0, 34)
		L15.titleBar.Visible = left and hasHeader
		local ic = panelFrame:FindFirstChild("IdTitleIcon")
		if ic and ic:GetAttribute("IdKey") ~= key then
			ic:Destroy()
			ic = nil
		end
		if not ic and id.icon then
			ic = L15.UiKit.icon(panelFrame, id.icon, 26, { position = left and UDim2.fromOffset(14, 10) or UDim2.fromOffset(16, 10), name = "IdTitleIcon" })
			if ic then
				ic:SetAttribute("IdKey", key)
			end
		end
		if ic then
			ic.Visible = hasHeader
		end
		-- calque (ornement, filet, texture) : redessiné si l'identité, l'en-tête ou la taille changent
		local layer = panelFrame:FindFirstChild("IdentityLayer")
		if not layer or layer:GetAttribute("IdKey") ~= key or layer:GetAttribute("IdHead") ~= hasHeader then
			layer = L15.UiKit.identityDraw(panelFrame, key, { headH = 46, ruleY = 44, noHeader = not hasHeader })
			if layer then
				layer:SetAttribute("IdHead", hasHeader)
			end
		end
		if not L15.identBound then
			L15.identBound = true
			local lastW, lastH = 0, 0
			panelFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
				local sz = panelFrame.AbsoluteSize
				if panel and (math.abs(sz.X - lastW) >= 4 or math.abs(sz.Y - lastH) >= 4) then
					lastW, lastH = sz.X, sz.Y
					local l2 = L15.UiKit.identityDraw(panelFrame, L15.identKey, { headH = 46, ruleY = 44, noHeader = not L15.identHead })
					if l2 then
						l2:SetAttribute("IdHead", L15.identHead)
					end
				end
			end)
		end
		L15.identHead = hasHeader
	end)
	if not okId then
		warn("[Identité de menu] " .. tostring(errId))
	end
end

local function coins()
	return player:GetAttribute("Coins") or 0
end

L15.missingLbl = setmetatable({}, { __mode = "k" }) -- retours Studio 4 : bouton de coût -> étiquette « Il manque N » (cartes d'amélioration)
local function paintCost(btn, cost)
	local ok = coins() >= cost
	btn.BackgroundColor3 = ok and COL.yellow or COL.dis
	btn.TextColor3 = ok and COL.dark or COL.disText -- graphismes 6 : texte désactivé lisible (contraste >= 4,5:1)
	local miss = L15.missingLbl[btn]
	if miss and miss.Parent then
		miss.Visible = not ok
		miss.Text = ok and "" or ("Il manque " .. Config.fmt(cost - coins()))
	end
end

-- Retours Studio 4 : icônes DESSINÉES partout (UiKit / UiIcons). Avant, l'emoji de repli d'une ligne était retiré par le garde-glyphes et la case teintée
-- restait vide : les « cubes de couleur ». Désormais : image publiée (Config.ICONS) > icône dessinée (emoji, clé d'image, œuf de rareté) > patte teintée (créature).
L15.UiKit = L10.UiKit
L15.UiIcons = L15.UiKit.UiIcons
L15.COIN_GLYPH = "\240\159\170\153" -- U+1FA99
function L15.drawRowIcon(holder, o, size)
	local key, tint, tier = L15.UiIcons.forRow(o.iconKey, o.icon)
	if tier and Config.TIERS[tier] then
		return L15.UiKit.egg(holder, tier, size, Config, { position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5), model = false })
	end
	if not key and type(o.iconKey) == "string" and o.iconKey ~= "" then
		key = "paw" -- créature sans image publiée : patte dessinée à la couleur de sa rareté (jamais un emoji de créature)
	end
	if not key then
		return nil
	end
	if not tint and o.iconColor then
		local c = o.iconColor
		tint = { math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5) }
	end
	return L15.UiKit.icon(holder, key, size, { tint = tint, position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5) })
end
-- Libellé de bouton commençant par « 🪙 » : mini-médaille dessinée + montant (le glyphe ne s'affiche pas dans les polices Roblox).
function L15.coinLabel(b, label)
	if type(label) ~= "string" or string.sub(label, 1, 4) ~= L15.COIN_GLYPH then
		return label
	end
	local rest = string.gsub(string.sub(label, 5), "^%s+", "")
	make("UIPadding", { PaddingLeft = UDim.new(0, 24) }, b)
	L15.UiKit.medal(b, 20, { position = UDim2.new(0, -14, 0.5, 0), anchor = Vector2.new(0, 0.5), name = "CoinMedal" })
	return rest
end

local function addRow(o)
	local f = make("Frame", { Size = UDim2.new(1, -8, 0, o.tall and 80 or 64), BackgroundColor3 = COL.panel }, scroll) -- lot 20 : o.tall = ligne de 80 px (3 lignes de texte)
	corner(f, L10.UiStyle.RADIUS.card)
	L10.shadow(f, "card")
	L15.grad(f, "card") -- refonte v4 : carte en dégradé, liseré doux
	L15.soft(f, COL.line, 0.65, 1)
	-- thème icônes : PNG uploadée si le serveur l'a publiée (o.iconKey), sinon l'emoji de repli o.icon
	local iconUrl = o.iconKey and L10.iconUrl(o.iconKey) or nil
	-- une créature sans PNG n'affiche rien (pas d'emoji) ; les autres lignes gardent leur emoji de repli
	local tile = make("Frame", { Name = "IconTile", Position = UDim2.fromOffset(8, 9), Size = UDim2.fromOffset(46, 46), BorderSizePixel = 0, Active = false }, f)
	L15.grad(tile, "tile", L15.accent) -- refonte v4 : case d'icône teintée par la catégorie (derrière l'icône : le dégradé ne teinte pas son texte)
	corner(tile, L10.UiStyle.RADIUS.icon)
	local ic = text(f, { Position = UDim2.fromOffset(8, 9), Size = UDim2.fromOffset(46, 46), BackgroundTransparency = 1, BackgroundColor3 = Color3.new(0, 0, 0), Text = (iconUrl or o.iconKey) and "" or (o.icon or ""), TextSize = 28 })
	if iconUrl then
		make("ImageLabel", { Name = "RowIcon", BackgroundTransparency = 1, Size = UDim2.fromScale(0.9, 0.9), Position = UDim2.fromScale(0.05, 0.05), Image = iconUrl, ScaleType = Enum.ScaleType.Fit }, ic)
	elseif L15.drawRowIcon(ic, o, 34) then
		ic.Text = "" -- retours Studio 4 : icône dessinée à la place de l'emoji (plus de case vide)
	end
	corner(ic, L10.UiStyle.RADIUS.icon)
	-- lot 19 : badges PNG de taille et de mutation (IconKeys.badges) en bas de l'icône ; PNG non publiée : badge omis (le titre garde le nom complet)
	for bi, bk in ipairs(o.badges or {}) do
		local bu = L10.iconUrl(bk)
		if bu and bi <= 2 then
			make("ImageLabel", { Name = "RowBadge" .. bi, BackgroundTransparency = 1, Size = UDim2.fromOffset(18, 18), Position = UDim2.new(1, -18 - (bi - 1) * 19, 1, -18), Image = bu, ScaleType = Enum.ScaleType.Fit, ZIndex = ic.ZIndex + 1 }, ic)
		end
	end
	if o.iconColor then
		make("UIStroke", { Color = o.iconColor, Thickness = 2 }, ic)
	end
	local rightPad = (o.btn and 130 or 20) + (o.btn2 and 50 or 0) + (o.sideIcon and 34 or 0)
	if o.sideIcon then -- lot 20 : petite icône PNG à droite (type de combat) ; repli : emoji d'interface (jamais une créature)
		local su = L10.iconUrl(o.sideIcon)
		local sl = text(f, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(28, 28), BackgroundTransparency = 1, Text = su and "" or Config.iconFallback(o.sideIcon), TextSize = 20 })
		if su then
			make("ImageLabel", { Name = "SideIcon", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Image = su, ScaleType = Enum.ScaleType.Fit }, sl)
		end
	end
	text(f, { Position = UDim2.fromOffset(62, 5), Size = UDim2.new(1, -62 - rightPad, 0, 24), TextXAlignment = Enum.TextXAlignment.Left, TextSize = L10.UiStyle.TEXT.rowTitle, Text = o.title or "", TextColor3 = o.titleColor or COL.text, TextTruncate = Enum.TextTruncate.AtEnd })
	text(f, { Position = UDim2.fromOffset(62, 29), Size = UDim2.new(1, -62 - rightPad, 0, o.tall and 46 or 30), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextSize = L10.UiStyle.TEXT.desc, Text = o.desc or "", TextColor3 = COL.muted, TextWrapped = true, Font = L10.UiStyle.font(Enum, "desc") })
	if o.btn2 then
		local b2 = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -126, 0.5, 0), Size = UDim2.fromOffset(L15.ShopView.SMALL.w, L15.ShopView.SMALL.h), Selectable = true, Text = o.btn2, Font = FONT, TextSize = 18, BackgroundColor3 = o.btn2Color or COL.dis, TextColor3 = COL.dark }, f)
		local k2 = L15.UiIcons.fromGlyph(o.btn2)
		if k2 and L15.UiKit.icon(b2, k2, 24, { position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5), tint = { 30, 30, 40 } }) then
			b2.Text = "" -- retours Studio 4 : « 🐾 » -> patte dessinée
		end
		corner(b2, L10.UiStyle.RADIUS.button)
		pressFx(b2)
		L15.skinButton(b2)
		if o.onClick2 then
			b2.Activated:Connect(o.onClick2)
		end
	end
	if o.btn then
		local b = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(L15.ShopView.BUTTON.w, L15.ShopView.BUTTON.h), Selectable = true, Text = o.btn, Font = FONT, TextSize = L10.UiStyle.TEXT.button, AutoButtonColor = true, BackgroundColor3 = o.btnColor or COL.yellow, TextColor3 = o.btnText or COL.dark }, f)
		b.Text = L15.coinLabel(b, o.btn) -- retours Studio 4 : « 🪙 N » -> médaille dessinée + N
		corner(b, L10.UiStyle.RADIUS.button)
		glossy(b, nil, L10.UiStyle.RADIUS.button, L10.UiStyle.STROKE.button)
		pressFx(b)
		L15.skinButton(b) -- refonte v4 : relief doux + états survol / appui (remplace le reflet « glossy »)
		if o.cost then
			costBtns[b] = o.cost
			paintCost(b, o.cost)
		end
		if o.onClick then
			b.Activated:Connect(o.onClick)
		end
		L15.lastRowBtn = b -- lot 18 : dernier bouton créé (sélection manette du bouton « Confirmer »)
	end
	return f
end

local function addNote(msg)
	local key, rest = L15.UiIcons.leading(msg)
	local l = text(scroll, { Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextSize = L10.UiStyle.TEXT.body, TextWrapped = true, Text = key and rest or msg, TextColor3 = COL.muted, Font = L10.UiStyle.font(Enum, "desc") })
	if key then -- retours Studio 4 : l'emoji de tête d'une note devient une petite icône dessinée
		make("UIPadding", { PaddingLeft = UDim.new(0, 26) }, l)
		L15.UiKit.icon(l, key, 20, { position = UDim2.fromOffset(-26, 0), name = "NoteIcon" }) -- UIPadding décale aussi les enfants
	end
	return l
end

local function avgInc(tier)
	local sum, n = 0, 0
	for _, p in ipairs(Config.PETS) do
		if p.tier == tier then
			sum += p.inc
			n += 1
		end
	end
	return n > 0 and sum / n or 0
end

-- Retours Studio 4 : onglets en texte seul (les emojis étaient retirés à l'affichage et laissaient un espace en tête).
local tabsDef = {
	shop = L15.ShopView.TABS, -- retour Studio : 4 onglets texte seul (Œufs · Améliorer · Robux · Passe), aucun emoji -- lot 16 : boutique R$ et vrai passe de combat
	dex = { { "eggs", "Œufs" }, { "pets", "Pets" }, { "boosts", "Boosts" }, { "titles", "Titres" }, { "col", "Index" }, { "ach", "Succès" } },
	quests = { { "story", "Histoire" }, { "puzzle", "Énigme" }, { "daily", "Quotidiennes" } },
	bonus = { { "daily", "Bonus" }, { "cal", "Calendrier" }, { "agenda", "Agenda" }, { "act", "Activités" } }, -- lot 23 : activités (coffres, boss, couveuse) ; -- lot 9b : calendrier des œufs sur 30 jours ; agenda : événements et récompenses à venir
}
local titles = L15.titles -- déclarée avant applyIdentity (L15.titles)
local ravenData = nil -- dernière liste de cibles reçue du serveur (lot 7)
local function agoText(at) -- « il y a 5 min » d'après l'heure du serveur
	local d = math.max(0, workspace:GetServerTimeNow() - (type(at) == "number" and at or 0))
	if d < 60 then
		return "à l'instant"
	elseif d < 3600 then
		return "il y a " .. math.floor(d / 60) .. " min"
	end
	return "il y a " .. math.floor(d / 3600) .. " h"
end

local render
local openPanel, hidePanel -- lot 16 : déclarées ici (les fiches de la boutique ouvrent le panneau ; lot 22 : hidePanel est appelée par des lignes du menu définies avant elle)
---------------------------------------------------------------- Lot 16 : boutique R$ (8 catégories), fiches, passe de combat, coffre de débordement, poses
-- Profil vu par Shop côté client (affichage seulement : le serveur refait toutes les vérifications avant l'invite d'achat).
function L15.shopProfile()
	local l = type(state.l16) == "table" and state.l16 or {}
	local se = type(l.season) == "table" and l.season or {}
	return { passes = type(l.owned) == "table" and l.owned or state.passes or {}, once = type(l.once) == "table" and l.once or {}, season = { cur = se.cur or 0, premium = se.premium, plus = se.plus }, open = type(l.open) == "table" and l.open or nil }
end
function L15.openCard(key)
	if not (panel and panel.name == "shop") then
		openPanel("shop")
	end
	if not panel then
		return
	end
	local info = L15.ShopInfo[key]
	panel.tab, panel.cat, panel.card = "robux", info and info.cat or "eggs", key
	RAction:FireServer("shopEv", { k = "card", key = key })
	render()
	scroll.CanvasPosition = Vector2.new(0, 0)
end
-- Retours Studio 4 : onglet « Améliorer » en cartes. Une carte par amélioration de Config.UPGRADES (modèle pur ShopView.upgradeCard) : icône dessinée sur une
-- case teintée, nom, niveau, effet, barre de progression (crans), bouton de coût avec la médaille ; « MAX » grisé ; pièces insuffisantes : bouton gris et
-- « Il manque N » (mis à jour quand les pièces changent). Le clic envoie toujours RAction « buyUp » : le serveur revérifie tout (niveau, coût, pièces).
function L15.renderUpgrades()
	local CARD = L15.ShopView.UPGRADE_CARD
	for i, u in ipairs(Config.UPGRADES) do
		local m = L15.ShopView.upgradeCard(u, state.up[u.key], coins(), fmt)
		local look = L15.UiIcons.UPGRADE[u.key] or { icon = "up", accent = L15.accent }
		local f = make("Frame", { Name = "Up_" .. u.key, LayoutOrder = i, Size = UDim2.new(1, -8, 0, CARD.h), BackgroundColor3 = COL.panel }, scroll)
		corner(f, L10.UiStyle.RADIUS.card)
		L10.shadow(f, "card")
		L15.grad(f, "card")
		L15.soft(f, m.state == "max" and L15.rgb(look.accent) or COL.line, m.state == "max" and 0.25 or 0.65, m.state == "max" and 2 or 1)
		local tile = make("Frame", { Name = "IconTile", Position = UDim2.fromOffset(8, (CARD.h - 60) / 2), Size = UDim2.fromOffset(60, 60), BorderSizePixel = 0, Active = false }, f)
		L15.grad(tile, "tile", look.accent)
		corner(tile, L10.UiStyle.RADIUS.icon)
		L15.UiKit.icon(tile, look.icon, 42, { position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5), tint = look.accent, name = "UpIcon" })
		local right = 148
		text(f, { Name = "UpName", Position = UDim2.fromOffset(78, 6), Size = UDim2.new(1, -78 - right - 70, 0, 24), TextXAlignment = Enum.TextXAlignment.Left, TextSize = L10.UiStyle.TEXT.rowTitle, Text = m.title, TextColor3 = COL.text, TextTruncate = Enum.TextTruncate.AtEnd })
		local lv = text(f, { Name = "UpLevel", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -right, 0, 8), Size = UDim2.fromOffset(66, 20), TextSize = 13, Text = m.levelText, TextColor3 = m.state == "max" and COL.dark or COL.text, BackgroundTransparency = 0, BackgroundColor3 = m.state == "max" and L15.rgb(look.accent) or COL.pill })
		corner(lv, 10)
		text(f, { Name = "UpDesc", Position = UDim2.fromOffset(78, 32), Size = UDim2.new(1, -78 - right, 0, 34), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, TextSize = L10.UiStyle.TEXT.desc, Text = m.desc, TextColor3 = COL.muted, Font = L10.UiStyle.font(Enum, "desc") })
		-- barre de progression : crans si le maximum est petit, sinon barre continue
		local bar = make("Frame", { Name = "UpBar", Position = UDim2.fromOffset(78, CARD.h - 16), Size = UDim2.new(1, -78 - right, 0, CARD.bar), BackgroundColor3 = COL.pill, BorderSizePixel = 0, Active = false }, f)
		corner(bar, 3)
		if m.pips > 0 then
			make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 3) }, bar)
			bar.BackgroundTransparency = 1
			for k = 1, m.pips do
				corner(make("Frame", { Size = UDim2.new(1 / m.pips, -3, 1, 0), BackgroundColor3 = k <= m.level and L15.rgb(look.accent) or COL.pill, BorderSizePixel = 0, Active = false }, bar), 3)
			end
		else
			corner(make("Frame", { Size = UDim2.fromScale(m.frac, 1), BackgroundColor3 = L15.rgb(look.accent), BorderSizePixel = 0, Active = false }, bar), 3)
		end
		local b = make("TextButton", { Name = "UpBuy", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, -6), Size = UDim2.fromOffset(L15.ShopView.BUTTON.w, L15.ShopView.BUTTON.h), Selectable = true, Text = m.btn, Font = FONT, TextSize = L10.UiStyle.TEXT.button, AutoButtonColor = m.state ~= "max", BackgroundColor3 = m.state == "max" and COL.dis or COL.yellow, TextColor3 = m.state == "max" and COL.disText or COL.dark }, f)
		corner(b, L10.UiStyle.RADIUS.button)
		pressFx(b)
		L15.skinButton(b)
		if m.state ~= "max" then
			make("UIPadding", { PaddingLeft = UDim.new(0, 24) }, b)
			L15.UiKit.medal(b, 20, { position = UDim2.new(0, -14, 0.5, 0), anchor = Vector2.new(0, 0.5), name = "CoinMedal" })
			local miss = text(f, { Name = "UpMissing", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0.5, 18), Size = UDim2.fromOffset(L15.ShopView.BUTTON.w, 18), TextSize = 12, Text = m.missing or "", Visible = m.state == "poor", TextColor3 = Color3.fromRGB(255, 160, 140), Font = L10.UiStyle.font(Enum, "desc") })
			L15.missingLbl[b] = miss
			costBtns[b] = m.cost
			paintCost(b, m.cost)
			b.Activated:Connect(function()
				L15.upPending = { key = u.key, level = m.level, at = os.clock() }
				RAction:FireServer("buyUp", u.key)
			end)
		end
		L15.lastRowBtn = b
	end
end
-- Retours Studio 4 : retour visible d'un achat d'amélioration. Le serveur ne renvoie qu'un son (« buy ») ; à la mise à jour d'état suivante, une montée de niveau
-- d'une amélioration que le joueur vient de demander affiche « Nom : niveau N » (un seul toast, file commune). Pas de message si rien n'a changé (le refus du
-- serveur affiche déjà son propre message).
function L15.upgradeFeedback(prevUp, newUp)
	local p = L15.upPending
	if not p or type(newUp) ~= "table" or os.clock() - p.at > 10 then
		return nil
	end
	local now = tonumber(newUp[p.key]) or 0
	local before = tonumber(p.level) or (type(prevUp) == "table" and tonumber(prevUp[p.key])) or 0 -- niveau VU AU CLIC (copie figée : l'état précédent peut être une table partagée)
	if now > before then
		L15.upPending = nil
		for _, u in ipairs(Config.UPGRADES) do
			if u.key == p.key then
				return u.name .. " : niveau " .. now .. (now >= u.max and " (max)" or "")
			end
		end
	end
	return nil
end
-- Retours Studio 4 (« interface des pets ») : cartes compactes 2 colonnes. Liseré à la couleur de la rareté (plus épais si le pet te suit), icône (image
-- publiée ou patte dessinée), nom, rareté, revenu, mini-barre de production relative au meilleur pet, bouton patte (suivre) et bouton Vendre (44 px).
-- Tri : Revenu / Rareté / Emplacement (PetCards.SORTS). Les actions restent RAction « equip » / « sell » (validées par le serveur). Retourne le nombre de pets.
function L15.renderPetCards()
	local PC = L15.PetCards
	panel.petSort = PC.validSort(panel.petSort)
	local cards = PC.build({ Config = Config, fmt = fmt, iconKey = function(sp)
		return L10.IconKeys.species(Config.BESTIARY, sp)
	end, odds = L10.oddsText }, state.slots, state.cap, state.equip, state.mult, panel.petSort)
	if #cards == 0 then
		return 0
	end
	local chips = make("Frame", { Name = "PetSort", Size = UDim2.new(1, -8, 0, 44), BackgroundTransparency = 1 }, scroll)
	make("UIGridLayout", { CellSize = UDim2.new(1 / #PC.SORTS, -6, 0, 44), CellPadding = UDim2.fromOffset(6, 0), SortOrder = Enum.SortOrder.LayoutOrder }, chips)
	for i, so in ipairs(PC.SORTS) do
		local on = panel.petSort == so.key
		local b = make("TextButton", { Name = "Sort_" .. so.key, LayoutOrder = i, Selectable = true, BackgroundColor3 = on and L15.rgb(L15.accent) or COL.card, Text = so.label, Font = FONT, TextSize = 16, TextColor3 = on and COL.dark or COL.text, AutoButtonColor = not on }, chips)
		corner(b, 22)
		pressFx(b)
		L15.skinButton(b, on and L15.rgb(L10.UiStyle.shade(L15.accent, 0.4)) or COL.line)
		b.Activated:Connect(function()
			panel.petSort = so.key
			render()
		end)
	end
	local CD = PC.CARD
	local grid = make("Frame", { Name = "PetGrid", Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, scroll)
	make("UIGridLayout", { CellSize = UDim2.new(1 / CD.cols, -CD.gap, 0, CD.h), CellPadding = UDim2.fromOffset(CD.gap, CD.gap), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
	for idx, c in ipairs(cards) do
		if idx > PC.MAX_CARDS then
			addNote("… et " .. (#cards - PC.MAX_CARDS) .. " autre(s) pet(s) : trie par revenu pour voir les meilleurs.")
			break
		end
		local f = make("Frame", { Name = "Pet_" .. c.slot, LayoutOrder = idx, BackgroundColor3 = COL.panel }, grid)
		corner(f, L10.UiStyle.RADIUS.card)
		L15.grad(f, "card")
		L15.soft(f, c.color, c.equipped and 0 or 0.35, c.equipped and 3 or 1.5)
		local tile = make("Frame", { Name = "IconTile", Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(CD.tile, CD.tile), BorderSizePixel = 0, Active = false }, f)
		L15.grad(tile, "tile", { math.floor(c.color.R * 255), math.floor(c.color.G * 255), math.floor(c.color.B * 255) })
		corner(tile, L10.UiStyle.RADIUS.icon)
		local url = c.iconKey and L10.iconUrl(c.iconKey) or nil
		if url then
			make("ImageLabel", { Name = "PetIcon", BackgroundTransparency = 1, Size = UDim2.fromScale(0.9, 0.9), Position = UDim2.fromScale(0.05, 0.05), Image = url, ScaleType = Enum.ScaleType.Fit }, tile)
		else
			L15.UiKit.icon(tile, "paw", 34, { position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5), tint = { 255, 255, 255 } })
		end
		text(f, { Name = "PetName", Position = UDim2.fromOffset(CD.tile + 16, 6), Size = UDim2.new(1, -(CD.tile + 22), 0, 20), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 15, Text = c.name, TextColor3 = COL.text, TextTruncate = Enum.TextTruncate.AtEnd })
		text(f, { Name = "PetTier", Position = UDim2.fromOffset(CD.tile + 16, 26), Size = UDim2.new(1, -(CD.tile + 22), 0, 16), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 12, Text = c.tierName .. ((c.odds and c.odds ~= "—") and (" · " .. c.odds) or "") .. (c.equipped and " · te suit" or ""), TextColor3 = c.color, Font = L10.UiStyle.font(Enum, "desc") })
		text(f, { Name = "PetInc", Position = UDim2.fromOffset(CD.tile + 16, 42), Size = UDim2.new(1, -(CD.tile + 22), 0, 18), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 14, Text = c.incText, TextColor3 = COL.green })
		local bar = make("Frame", { Name = "PetBar", Position = UDim2.fromOffset(8, CD.tile + 18), Size = UDim2.new(1, -16, 0, 6), BackgroundColor3 = COL.pill, BorderSizePixel = 0, Active = false }, f)
		corner(bar, 3)
		corner(make("Frame", { Size = UDim2.fromScale(c.frac, 1), BackgroundColor3 = c.color, BorderSizePixel = 0, Active = false }, bar), 3)
		local eqb = make("TextButton", { Name = "PetFollow", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 8, 1, -8), Size = UDim2.fromOffset(CD.button, CD.button), Selectable = true, Text = "", BackgroundColor3 = c.equipped and COL.green or COL.dis }, f)
		corner(eqb, L10.UiStyle.RADIUS.button)
		pressFx(eqb)
		L15.skinButton(eqb)
		L15.UiKit.icon(eqb, "paw", 26, { position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5), tint = { 30, 30, 40 } })
		eqb.Activated:Connect(function()
			RAction:FireServer("equip", c.slot)
		end)
		local sb = make("TextButton", { Name = "PetSell", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -8, 1, -8), Size = UDim2.new(1, -(CD.button + 22), 0, CD.button), Selectable = true, Text = c.sellText, Font = FONT, TextSize = 15, BackgroundColor3 = COL.red, TextColor3 = COL.text }, f)
		L10.fit(sb, 15, 11)
		corner(sb, L10.UiStyle.RADIUS.button)
		pressFx(sb)
		L15.skinButton(sb)
		sb.Activated:Connect(function()
			RAction:FireServer("sell", c.slot)
		end)
	end
	return #cards
end
-- Lot 20 : écran « Classement de mes pets » (Collection) : rareté, puissance, PV / ATQ / VIT, type (icône PNG), compétence, tri par pastilles (boutons
-- sélectionnables à la manette, 44 px de haut), icône PNG de l'espèce sans emoji de créature. Affichage seulement : aucun appel au serveur.
function L15.renderPetRank()
	local PR = L15.PetRank
	panel.rankSort = panel.rankSort or PR.DEFAULT
	addRow({ icon = "◀", title = "Retour à mes pets", desc = "", btn = "Retour", btnColor = COL.panel, btnText = COL.text, onClick = function()
		panel.tab = "pets"
		render()
	end })
	local chips = make("Frame", { Size = UDim2.new(1, -8, 0, 2 * 44 + 6), BackgroundTransparency = 1 }, scroll)
	make("UIGridLayout", { CellSize = UDim2.new(1 / 3, -6, 0, 44), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder }, chips)
	for i, so in ipairs(PR.SORTS) do
		local on = panel.rankSort == so.key
		local b = make("TextButton", { LayoutOrder = i, Selectable = true, BackgroundColor3 = on and COL.yellow or COL.panel, Text = so.label, Font = FONT, TextSize = 16, TextColor3 = on and COL.dark or COL.text }, chips)
		if on then -- retours Studio 4 : sens du tri en chevron dessiné (« ▼ ▲ » ne s'affichaient pas)
			make("UIPadding", { PaddingRight = UDim.new(0, 18) }, b)
			L15.UiKit.icon(b, "chevron", 16, { position = UDim2.new(1, 14, 0.5, 0), anchor = Vector2.new(1, 0.5), rotation = so.desc and 0 or 180, tint = { 30, 30, 40 }, name = "SortDir" })
		end
		corner(b, 12)
		pressFx(b)
		b.Activated:Connect(function()
			panel.rankSort = so.key
			render()
		end)
	end
	local rows = PR.sort(PR.rows({ Config = Config, Battle = L15.BattleData, IconKeys = L10.IconKeys }, state.slots, state.cap), panel.rankSort)
	if #rows == 0 then
		addNote("Aucun pet pour l'instant. Fais éclore des œufs !")
		return
	end
	addNote("Trié par " .. PR.sortDef(panel.rankSort).label .. " · " .. #rows .. " pet(s). Puissance = PV + 3 x ATQ + 2 x VIT (taille, mutation et niveau compris).")
	for i, r in ipairs(rows) do
		if i > PR.MAX_ROWS then
			addNote("… et " .. (#rows - PR.MAX_ROWS) .. " autre(s) pet(s).")
			break
		end
		local l1, l2 = PR.lines(r, fmt)
		addRow({ tall = true, iconKey = r.iconKey or "", badges = r.badges, iconColor = r.tierColor, title = "#" .. r.rank .. "  " .. r.name, titleColor = r.tierColor, desc = l1 .. "\n" .. l2, sideIcon = r.typeIcon })
	end
end
-- Refonte v3 : tuiles de « Plus » (UiStyle.MORE_HUB) : icône + 1 mot, 64 px de haut, pastille rouge si une récompense attend dans Bonus.
function L15.renderHub()
	local grid = make("Frame", { Size = UDim2.new(1, -8, 0, 64), BackgroundTransparency = 1 }, scroll)
	make("UIGridLayout", { CellSize = UDim2.new(1 / #L10.UiStyle.MORE_HUB, -6, 0, 64), CellPadding = UDim2.fromOffset(6, 0), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
	for i, h in ipairs(L10.UiStyle.MORE_HUB) do
		local b = make("TextButton", { Name = "Hub_" .. h.key, LayoutOrder = i, Selectable = true, BackgroundColor3 = COL.panel, Text = "", AutoButtonColor = true }, grid)
		corner(b, L10.UiStyle.RADIUS.card)
		pressFx(b)
		L10.iconImage(text(b, { Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 4), Text = h.icon, TextSize = 24 }), h.iconKey)
		text(b, { Size = UDim2.new(1, -8, 0, 20), Position = UDim2.fromOffset(4, 38), Text = h.word, TextSize = L10.UiStyle.TEXT.button })
		-- pastille « récompense à prendre » : Bonus (série, quêtes bonus / semaine), Calendrier (jour à réclamer) ; chaque tuile la sienne
		local ready = state and ((h.key == "bonus" and (state.dailyReady or (L15.claimable ~= nil and L15.claimable(state)))) or (h.key == "cal" and type(state.cal) == "table" and state.cal.canToday == true))
		if ready then
			corner(make("Frame", { Name = "Dot", Size = UDim2.fromOffset(14, 14), Position = UDim2.new(1, -18, 0, 4), BackgroundColor3 = COL.red, ZIndex = 5 }, b), 7)
		end
		b.Activated:Connect(function()
			if h.panel then -- tuile raccourci (Calendrier) : le panneau Bonus s'ouvre directement sur son onglet
				openPanel(h.panel)
				if panel and panel.name == h.panel then
					panel.tab = h.tab
					if h.tab == "cal" then
						playSound("calendar_open")
					end
					render()
				end
			else
				openPanel(h.key)
			end
		end)
	end
end
-- Retour Studio : grille de cartes 2 colonnes (icône, nom <= 20 caractères, prix en gros, bouton 44 px). Rendu dans `parent` (le défilement du panneau).
-- cards = modèles ShopView.gridCard (ou PROTECT_CARD) ; onPick(card) appelé au bouton. Retourne le cadre de la grille.
function L15.cardGrid(cards, onPick)
	local CD = L15.ShopView.CARD
	local grid = make("Frame", { Name = "ShopGrid", Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, scroll)
	make("UIGridLayout", { CellSize = UDim2.new(1 / CD.cols, -CD.gap, 0, CD.h), CellPadding = UDim2.fromOffset(CD.gap, CD.gap), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
	for i, c in ipairs(cards) do
		local f = make("Frame", { Name = "Card_" .. tostring(c.key), LayoutOrder = i, BackgroundColor3 = COL.panel }, grid)
		corner(f, L10.UiStyle.RADIUS.card)
		make("UIStroke", { Color = c.owned and COL.dis or COL.bg, Thickness = 2 }, f)
		-- refonte v4 : carte en dégradé, liseré doux teinté par la catégorie, case d'icône avec halo d'accent, filet d'accent en haut
		local acc = L15.rgb(L15.accent)
		L15.grad(f, "card")
		f:FindFirstChildOfClass("UIStroke").Color = c.owned and COL.dis or L15.rgb(L10.UiStyle.mix(L10.UiStyle.COLORS.line, L15.accent, 0.35))
		f:FindFirstChildOfClass("UIStroke").Thickness = 1.5
		local topLine = make("Frame", { Name = "AccentTop", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.new(0.5, 0, 0, 3), BackgroundColor3 = c.owned and COL.dis or acc, BorderSizePixel = 0, Active = false }, f)
		corner(topLine, 2)
		local tile = make("Frame", { Name = "IconTile", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8), Size = UDim2.fromOffset(CD.icon, CD.icon), BackgroundColor3 = COL.bg, BackgroundTransparency = 0.3 }, f)
		corner(tile, L10.UiStyle.RADIUS.icon)
		L15.grad(tile, "tile", L15.accent)
		local url = c.iconKey and L10.iconUrl(c.iconKey) or nil
		if url then
			make("ImageLabel", { Name = "CardIcon", BackgroundTransparency = 1, Size = UDim2.fromScale(0.88, 0.88), Position = UDim2.fromScale(0.06, 0.06), Image = url, ScaleType = Enum.ScaleType.Fit }, tile)
		else -- image non publiée : icône DESSINÉE propre à l'offre (retours Studio 4 : avant, la même pièce sur toutes les cartes)
			local eggTier = L15.EggChoice.tierOf(c.key)
			local _, _, keyTier = L15.UiIcons.forRow(c.iconKey, nil)
			eggTier = eggTier or keyTier
			local drawn
			if eggTier and Config.TIERS[eggTier] then
				drawn = L15.UiKit.egg(tile, eggTier, CD.icon - 6, Config, { position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5) })
			else
				local k = L15.UiIcons.forRow(c.iconKey, nil) or L15.UiIcons.SHOP_CAT[tostring(c.cat or panel.cat)] or "coins"
				drawn = L15.UiKit.icon(tile, k, CD.icon - 14, { position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5) })
			end
			if not drawn then
				local ci = CoinIcon.build(tile, 1, CD.icon - 12)
				if ci then
					ci.Position = UDim2.fromOffset(6, 6)
				end
			end
		end
		text(f, { Name = "CardName", Position = UDim2.fromOffset(6, CD.icon + 12), Size = UDim2.new(1, -12, 0, 20), Text = c.title, TextSize = CD.nameText, TextColor3 = COL.text, TextTruncate = Enum.TextTruncate.AtEnd })
		text(f, { Name = "CardPrice", Position = UDim2.fromOffset(6, CD.icon + 33), Size = UDim2.new(1, -12, 0, 26), Text = c.price, TextSize = c.owned and CD.nameText or CD.priceText, TextColor3 = c.owned and COL.muted or L15.rgb(L10.UiStyle.shade(L15.accent, 0.25)), Font = L10.UiStyle.font(Enum, "title"), TextTruncate = Enum.TextTruncate.AtEnd })
		local b = make("TextButton", { Name = "CardBuy", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.new(1, -16, 0, CD.button), Selectable = true, Text = c.btn, Font = FONT, TextSize = L10.UiStyle.TEXT.heading, AutoButtonColor = false, BackgroundColor3 = c.owned and COL.dis or acc, TextColor3 = c.owned and COL.disText or COL.dark }, f)
		corner(b, L10.UiStyle.RADIUS.button)
		pressFx(b)
		L15.skinButton(b, L15.rgb(L10.UiStyle.shade(L15.accent, 0.45)))
		b.Activated:Connect(function()
			onPick(c)
		end)
	end
	return grid
end
-- Retour Studio : filtres discrets (puces) de l'onglet Robux : une rangée défilante, libellés courts, zone d'appui 44 px. Plus de doublon « Passe de combat ».
function L15.filterChips()
	local F = L15.ShopView.FILTER
	local row = make("ScrollingFrame", { Name = "ShopFilters", Size = UDim2.new(1, -8, 0, F.h + 6), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0, ScrollingDirection = Enum.ScrollingDirection.X, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.X }, scroll)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, L10.UiStyle.SPACING.sm), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center }, row)
	for i, flt in ipairs(L15.ShopView.filters(Config.SHOP_CATEGORIES)) do
		local on = panel.cat == flt.key
		local fa = L10.UiStyle.panelAccent("shop", "robux", flt.key) -- refonte v4 : puce active à la couleur de sa catégorie (Packs orange, autres vert)
		local b = make("TextButton", { Name = "Filter_" .. flt.key, LayoutOrder = i, Selectable = true, Size = UDim2.fromOffset(0, F.h), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = on and L15.rgb(fa) or COL.card, BackgroundTransparency = on and 0 or 0.2, Text = flt.label, Font = FONT, TextSize = F.text, TextColor3 = on and COL.dark or COL.muted, AutoButtonColor = false }, row)
		make("UIPadding", { PaddingLeft = UDim.new(0, F.padX), PaddingRight = UDim.new(0, F.padX) }, b)
		corner(b, F.h // 2)
		pressFx(b)
		L15.skinButton(b, on and L15.rgb(L10.UiStyle.shade(fa, 0.4)) or COL.line)
		b.Activated:Connect(function()
			panel.cat, panel.card = flt.key, nil
			render()
		end)
	end
	return row
end
-- Cartes d'une catégorie (offres visibles de Shop.visibleOffers), modèles ShopView.gridCard.
function L15.catCards(catKey)
	local groups = L15.Shop.visibleOffers(L15.shopProfile(), Config, state.restricted ~= false, L15.ShopInfo)
	local cards = {}
	for _, g in ipairs(groups) do
		if g.key == catKey then
			for _, o in ipairs(g.offers) do
				cards[#cards + 1] = L15.ShopView.gridCard(o, L15.ShopInfo[o.key], L15.Shop.OWNED_LABEL)
			end
		end
	end
	return cards
end
function L15.renderRobux()
	local Shop = L15.Shop
	local restricted = state.restricted ~= false
	if panel.card then
		local c = Shop.card(Config, L15.ShopInfo, L15.shopProfile(), panel.card, restricted)
		if not c or c.state == "hidden" then
			panel.card = nil
		elseif L15.EggChoice.tierOf(c.key) then
			return L15.renderEggChoice(c) -- lot 18 : œuf garanti : écran de choix de la créature
		else
			local key = c.key
			local fromPass = panel.cat == L15.ShopView.PASS_CAT
			addRow({ icon = "‹", title = "Retour : " .. (fromPass and "Passe" or (Shop.categoryTitle(panel.cat) or "Boutique")), desc = "", btn = "Retour", btnColor = COL.panel, btnText = COL.text, onClick = function()
				panel.card = nil
				if fromPass then
					panel.tab = "pass" -- les achats du passe se consultent depuis l'onglet Passe (plus de doublon dans les filtres)
				end
				render()
			end })
			addRow({ iconKey = L15.ShopInfo[key] and L15.ShopInfo[key].icon or nil, icon = "", title = c.title, desc = c.def, btn = L15.ShopView.buyLabel(c), btnColor = c.owned and COL.dis or COL.green, onClick = (not c.owned) and function()
				RAction:FireServer("shopBuy", key) -- le serveur vérifie (place, possession, PolicyService) AVANT l'invite Roblox, qui affiche et confirme le prix
			end or nil })
			for _, note in ipairs(L15.ShopView.cardNotes(c)) do -- lot 18 : fiche détaillée, contenu exact (« Tu reçois »), aucune probabilité
				addNote(note)
			end
			return
		end
	end
	panel.cat = L15.ShopView.filterOf(Config.SHOP_CATEGORIES, panel.cat)
	L15.filterChips()
	local cards = L15.catCards(panel.cat)
	if panel.cat == "base" then -- les protections de la base gardent leur comptoir dédié (pièces ou Robux) : une carte y renvoie
		table.insert(cards, 1, L15.ShopView.PROTECT_CARD)
	end
	if #cards == 0 then
		addRow({ icon = "", title = L15.ShopView.SOON_TITLE, desc = L15.ShopView.SOON_DESC, btn = "Bientôt", btnColor = COL.dis, btnText = COL.disText })
		return
	end
	L15.cardGrid(cards, function(card)
		if card.key == L15.ShopView.PROTECT_CARD.key then
			local ev = ReplicatedStorage:FindFirstChild("OpenProtections")
			if ev and ev:IsA("BindableEvent") then
				hidePanel()
				ev:Fire()
			end
			return
		end
		L15.openCard(card.key)
	end)
	addNote(L15.ShopView.LIST_FOOTER)
end
L15.EGG_PLACE_NOTE = "Rangé dans ta base, sinon ton sac d'œufs, sinon le coffre de débordement : jamais perdu."
-- Lot 18 : écran de choix d'un œuf GARANTI. Deux modes : « B » trois créatures du jour (par défaut), « A » liste complète de la rareté.
-- Un toucher sélectionne une fiche (visible), « Confirmer » envoie { mode, key, speciesIdx } ; le serveur revalide puis ouvre l'invite Roblox (prix affiché).
function L15.renderEggChoice(c)
	local key = c.key
	local l = type(state.l16) == "table" and state.l16 or {}
	if panel.eggKey ~= key then
		panel.eggKey, panel.eggPick = key, nil
	end
	-- lot 18 : tout le contenu de l'écran vient de ShopView.eggChoice (pur, testé) ; ce code ne fait que le dessiner
	local m = L15.ShopView.eggChoice(Config, L15.EggChoice, c, { mode = panel.eggMode, day = type(l.eggDay) == "number" and l.eggDay or (os.time() // 86400), open = l.open, pick = panel.eggPick, battle = L15.BattleData })
	panel.eggMode, panel.eggPick = m.mode, m.pick
	addRow({ icon = "‹", title = "Retour : " .. (L15.Shop.categoryTitle(panel.cat) or "Boutique"), desc = "", btn = "Retour", btnColor = COL.panel, btnText = COL.text, onClick = function()
		panel.card, panel.eggPick = nil, nil
		render()
	end })
	addNote(m.header)
	for _, x in ipairs(m.modes) do
		addRow({ icon = x.key == "B" and "3" or "...", title = x.title, desc = x.desc, btn = x.btn, btnColor = x.on and COL.yellow or COL.panel, btnText = x.on and COL.dark or COL.text, onClick = function()
			panel.eggMode, panel.eggPick = x.key, nil
			render()
		end })
	end
	for _, x in ipairs(m.cards) do
		addRow({ icon = x.emoji, iconKey = L10.IconKeys.species(Config.BESTIARY, x.sp), iconColor = Config.TIERS[x.tier] and Config.TIERS[x.tier].color or nil, title = x.title, desc = x.desc, btn = x.btn, btnColor = x.picked and COL.green or COL.panel, btnText = x.picked and COL.dark or COL.text, titleColor = x.picked and COL.yellow or nil, onClick = function()
			panel.eggPick = x.sp
			render()
		end })
	end
	if m.confirm then
		local cf = m.confirm
		addNote(cf.receive)
		addRow({ icon = "✓", title = "Confirmer l'achat", desc = cf.desc, btn = cf.label, btnColor = COL.green, onClick = function()
			RAction:FireServer("eggSelect", { mode = cf.mode, key = cf.key, speciesIdx = cf.speciesIdx }) -- le serveur valide le choix AVANT l'invite Roblox
		end })
		if UserInputService.GamepadEnabled and L15.lastRowBtn then
			GuiService.SelectedObject = L15.lastRowBtn -- manette : le bouton « Confirmer » est sélectionné dès qu'une créature est choisie
		end
	else
		addNote(m.hint)
	end
	for _, note in ipairs(m.notes) do
		addNote(note)
	end
	addNote(L15.EGG_PLACE_NOTE)
end
local function grantText(list)
	local out = {}
	for _, g in ipairs(type(list) == "table" and list or {}) do
		if g.kind == "coins" then
			out[#out + 1] = "🪙 " .. g.minutes .. " min de revenus"
		elseif g.kind == "egg" then
			out[#out + 1] = "🥚 " .. ((g.n or 1) > 1 and (g.n .. " x ") or "") .. tostring(type(g.label) == "string" and g.label or g.name) -- lot 18 : créature précise (piste premium)
		elseif g.kind == "species" then
			out[#out + 1] = "✨ " .. tostring(g.name)
		else
			out[#out + 1] = "🎀 " .. tostring(g.label or g.id)
		end
	end
	return table.concat(out, " + ")
end
-- Refonte v4 : carte d'en-tête du passe (titre + jours restants, ligne de palier, barre de progression, XP du jour en légende). Hauteur fixe 76 px.
function L15.seasonCard(h, day)
	local T = L10.UiStyle.TYPE
	local acc = L15.rgb(L10.UiStyle.ACCENT.pass)
	local f = make("Frame", { Name = "SeasonHead", Size = UDim2.new(1, -8, 0, 76), BorderSizePixel = 0 }, scroll)
	corner(f, L10.UiStyle.RADIUS.card)
	L15.grad(f, "header", L10.UiStyle.ACCENT.pass)
	L15.soft(f, acc, 0.35, 1.5)
	text(f, { Name = "Title", Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -90, 0, 22), TextXAlignment = Enum.TextXAlignment.Left, TextSize = T.body + 2, Font = L10.UiStyle.font(Enum, "title"), Text = h.title, TextTruncate = Enum.TextTruncate.AtEnd })
	text(f, { Name = "Days", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 6), Size = UDim2.fromOffset(74, 22), TextXAlignment = Enum.TextXAlignment.Right, TextSize = T.body, TextColor3 = acc, Text = h.right })
	text(f, { Name = "Sub", Position = UDim2.fromOffset(12, 28), Size = UDim2.new(1, -24, 0, 18), TextXAlignment = Enum.TextXAlignment.Left, TextSize = T.caption + 1, TextColor3 = COL.muted, Text = h.sub, TextTruncate = Enum.TextTruncate.AtEnd })
	local bar = make("Frame", { Name = "Bar", Position = UDim2.fromOffset(12, 50), Size = UDim2.new(1, -24, 0, 8), BackgroundColor3 = COL.pill, BorderSizePixel = 0 }, f)
	corner(bar, 4)
	local fill = make("Frame", { Name = "Fill", Size = UDim2.fromScale(math.clamp(h.frac or 0, 0, 1), 1), BackgroundColor3 = acc, BorderSizePixel = 0 }, bar)
	corner(fill, 4)
	make("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200)), Rotation = 90 }, fill)
	if type(day) == "string" and day ~= "" then
		text(f, { Name = "Day", Position = UDim2.fromOffset(12, 59), Size = UDim2.new(1, -24, 0, 15), TextXAlignment = Enum.TextXAlignment.Left, TextSize = T.caption, TextColor3 = COL.muted, Text = day })
	end
	return f
end
function L15.renderSeason()
	local v = L15.season
	if not v then
		addNote("Chargement du passe de combat…")
		return
	end
	local rc = L15.recap
	if rc then
		addRow({ icon = "📜", title = "Saison " .. rc.n .. " terminée : palier " .. rc.tier, desc = rc.expired and "Les récompenses non réclamées sont perdues." or ((rc.unclaimedFree + rc.unclaimedPremium) .. " récompense(s) à réclamer encore " .. rc.graceDaysLeft .. " jour(s)."), btn = rc.expired and "OK" or "Réclamer", btnColor = COL.green, onClick = function()
			if not rc.expired then
				RAction:FireServer("seasonClaim", { all = true, prev = true })
			end
			RAction:FireServer("seasonAck")
		end })
	end
	-- Retour Studio du 2026-12-16 : en-tête court (ShopView.seasonHead) : 2 lignes au plus + barre de progression, au lieu d'une ligne qui chevauchait les cartes
	L15.seasonCard(L15.ShopView.seasonHead(v, Config.SEASON.tiers), L15.ShopView.seasonDay(v))
	if v.season ~= 0 then
		local any = false
		for _, r in ipairs(v.rows) do
			if r.reached and ((r.free and not r.freeClaimed) or (v.premium and r.premium and not r.premiumClaimed)) then
				any = true
			end
		end
		if any then
			addRow({ icon = "🎁", title = "Tout réclamer", desc = "Toutes les récompenses des paliers atteints.", btn = "Réclamer", btnColor = COL.green, onClick = function()
				RAction:FireServer("seasonClaim", { all = true })
			end })
		end
	end
	-- Retour Studio : les achats du passe (premium, complément, +10 paliers) sont ICI, en cartes (plus de filtre « Passe de combat » en doublon dans Robux)
	local passCards = L15.catCards(L15.ShopView.PASS_CAT)
	if #passCards > 0 then
		L15.cardGrid(passCards, function(card)
			L15.openCard(card.key)
		end)
	end
	for _, r in ipairs(v.rows) do
		local t = r.tier
		local canFree = v.season > 0 and r.reached and r.free and not r.freeClaimed
		local canPrem = v.season > 0 and r.reached and r.premium and v.premium and not r.premiumClaimed
		local desc = (r.free and ("Gratuit : " .. grantText(r.free) .. (r.freeClaimed and " ✅" or "")) or "Gratuit : —") .. "\nPremium : " .. (r.premium and grantText(r.premium) or "—") .. (r.premiumClaimed and " ✅" or "")
		addRow({ icon = r.reached and "⭐" or "🔒", title = "Palier " .. t, desc = desc, btn = canFree and "Gratuit" or (canPrem and "Premium" or (r.reached and "✅" or "…")), btnColor = (canFree or canPrem) and COL.green or COL.dis, onClick = (canFree or canPrem) and function()
			RAction:FireServer("seasonClaim", { tier = t, track = canFree and "free" or "premium" })
		end or nil })
	end
end
function L15.renderBonus16()
	local l = type(state.l16) == "table" and state.l16 or {}
	addRow({ icon = "💎", title = "Boutique", desc = "Œufs, chance, pièces, base, combat, passe de combat, packs, cosmétiques : fiches et probabilités.", btn = "Ouvrir", btnColor = COL.green, onClick = function()
		openPanel("shop")
		if panel then
			panel.tab, panel.cat, panel.card = "robux", "eggs", nil
			RAction:FireServer("shopEv", { k = "view" })
			render()
		end
	end })
	if (l.overflow or 0) > 0 then
		addRow({ icon = "📦", title = "Coffre de débordement : " .. l.overflow .. " œuf(s)", desc = "Œufs payés arrivés quand ta base et ton sac étaient pleins : jamais perdus.", btn = "Sortir", btnColor = COL.green, onClick = function()
			RAction:FireServer("overflowTake")
		end })
	end
	local owned = {}
	for n = 1, #Config.LOT16.emotes do
		if type(l.once) == "table" and l.once["EmoteVictory" .. n] then
			owned[#owned + 1] = n
		end
	end
	if #owned > 0 then
		local cur = l.emote or 0
		local nextN = 0
		for _, n in ipairs(owned) do
			if nextN == 0 and n > cur then
				nextN = n
			end
		end
		addRow({ icon = cur > 0 and Config.LOT16.emotes[cur] or "🎭", title = "Pose de victoire : " .. (cur > 0 and ("n° " .. cur) or "aucune"), desc = "Jouée après une victoire. Purement visuelle.", btn = "Changer", btnColor = COL.yellow, onClick = function()
			RAction:FireServer("emoteSet", nextN)
		end })
	end
	if (l.doubleLeft or 0) > 0 then
		addNote("💰 Double pièces active : " .. Config.fmtTime(l.doubleLeft) .. " (revenus x2).") -- lot 18 : Potion de pièces / Double pièces
	end
	if (l.arenaLeft or 0) > 0 then
		addNote("🎫 Tickets d'arène : +" .. l.arenaLeft .. " combats de tour aujourd'hui.")
	end
end
-- Pose de victoire : petit effet visuel au-dessus du personnage (aucun effet sur le jeu).
player:GetAttributeChangedSignal("VictoryAt"):Connect(function()
	local n = player:GetAttribute("VictoryPose")
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if type(n) ~= "number" or not head then
		return
	end
	local bb = make("BillboardGui", { Size = UDim2.fromOffset(90, 90), StudsOffset = Vector3.new(0, 3, 0), AlwaysOnTop = true }, head)
	local lbl = text(bb, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = Config.LOT16.emotes[n] or "🎉", TextScaled = true })
	TweenService:Create(bb, TweenInfo.new(1.6, Enum.EasingStyle.Back), { StudsOffset = Vector3.new(0, 5, 0) }):Play()
	TweenService:Create(lbl, TweenInfo.new(1.6), { TextTransparency = 1 }):Play()
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.Jump = true
	end
	Debris:AddItem(bb, 1.8)
end)

local function setTab(t)
	if t == "cal" and panel.tab ~= "cal" then
		playSound("calendar_open") -- lot 10 : son approuvé à l'ouverture du calendrier
	end
	if panel.name == "shop" and t == "pass" then
		RAction:FireServer("seasonView") -- lot 16 : vue du passe de combat (serveur)
	elseif panel.name == "shop" and t == "robux" then
		panel.card = nil
		RAction:FireServer("shopEv", { k = "view" }) -- lot 16 : mesure de l'entonnoir d'achat
	end
	panel.tab = t
	panel.confirm = false
	render()
	scroll.CanvasPosition = Vector2.new(0, 0)
end

function render()
	if not panel or not state then
		return
	end
	local keep = scroll.CanvasPosition
	for _, c in ipairs(scroll:GetChildren()) do
		if not c:IsA("UIListLayout") then
			c:Destroy()
		end
	end
	for _, c in ipairs(tabsFrame:GetChildren()) do
		if not c:IsA("UIListLayout") then
			c:Destroy()
		end
	end
	costBtns = {}
	titleLbl.Text = titles[panel.name]

	local tabs = tabsDef[panel.name]
	tabsFrame.Visible = tabs ~= nil
	-- UI adaptative 2 : sur téléphone (fenêtre basse), les onglets prennent la place du titre (UiStyle.panelHeader) : la liste gagne 36 px
	local hd = L10.UiStyle.panelHeader(L15.panelCls, tabs ~= nil)
	titleLbl.Visible = hd.title
	tabsFrame.Position = UDim2.fromOffset(hd.tabs.x, hd.tabs.y)
	tabsFrame.Size = UDim2.new(1, hd.tabs.wOff, 0, hd.tabs.h)
	scroll.Position = UDim2.fromOffset(10, hd.scrollY)
	scroll.Size = UDim2.new(1, -20, 1, -(hd.scrollY + 10))
	-- refonte v4 : teinte de la catégorie, bandeau de titre (jusqu'aux onglets), rail sombre derrière les onglets
	L15.applyAccent()
	L15.applyIdentity(hd.title)
	L15.panelHeader.Visible = hd.title
	L15.panelHeader.Size = UDim2.new(1, 0, 0, 46)
	L15.titleBar.Visible = hd.title and L15.ident.align == "left" -- refonte v5 : ne pas écraser le choix de applyIdentity
	L15.tabsBack.Visible = tabs ~= nil
	L15.tabsBack.Position = UDim2.fromOffset(hd.tabs.x - 3, hd.tabs.y - 2)
	L15.tabsBack.Size = UDim2.new(1, hd.tabs.wOff + 6, 0, hd.tabs.h + 4)
	pcall(function() -- onglet / filtre / fiche changés : l'infobulle éventuelle disparaît (Tooltips.client.lua) ; attribut LOCAL, jamais lu par le serveur
		player:SetAttribute("UiPanelTab", tostring(panel.name) .. ":" .. tostring(panel.tab) .. ":" .. tostring(panel.cat) .. ":" .. tostring(panel.card))
	end)
	if tabs then
		for _, t in ipairs(tabs) do
			local on = panel.tab == t[1]
			local b = make("TextButton", { Size = UDim2.new(1 / #tabs, -6, 1, 0), BackgroundColor3 = on and L15.rgb(L15.accent) or COL.card, BackgroundTransparency = on and 0 or 0.55, Text = t[2], Font = FONT, TextSize = L10.UiStyle.TEXT.tab, TextColor3 = on and COL.dark or COL.muted, AutoButtonColor = false }, tabsFrame)
			L10.fit(b, L10.UiStyle.TEXT.tab, 12) -- UI adaptative 2 : jamais sous 12 px (avant 9) ; 6 onglets tiennent sur téléphone en paysage (test ui_adaptatif)
			make("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }, b)
			corner(b, L15.ident.tabs == "pill" and 17 or L15.ident.radius.tab) -- refonte v5 : forme d'onglet propre au menu
			if L15.ident.tabs == "underline" and not on then
				b.BackgroundTransparency = 0.85
			end
			pressFx(b)
			L15.skinButton(b, on and L15.rgb(L10.UiStyle.shade(L15.accent, 0.4)) or COL.line)
			if (t[1] == "puzzle" and type(state.hen) == "table" and state.hen.alert == true) or (panel.name == "bonus" and ((t[1] == "cal" and type(state.cal) == "table" and state.cal.canToday == true) or (t[1] == "daily" and state.dailyReady))) then -- pastille « 1 » : l'énigme du jour, le calendrier ou le bonus attend
				local badge = make("TextLabel", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -2, 0, -3), Size = UDim2.fromOffset(18, 18), BackgroundColor3 = COL.red, Text = "1", TextSize = 12, Font = FONT, TextColor3 = COL.text, ZIndex = 5 }, b)
				corner(badge, 9)
			end
			b.Activated:Connect(function()
				setTab(t[1])
			end)
		end
	end

	if panel.name == "shop" and panel.tab ~= "robux" then
		-- Fortune : icône de richesse dessinée par le code (1 pièce, petite pile, grosse pile, coffre)
		local wt = Config.wealthTier(coins())
		local wf = make("Frame", { Size = UDim2.new(1, -8, 0, 64), BackgroundColor3 = COL.bg }, scroll)
		corner(wf, 14)
		make("UIStroke", { Color = COL.panel, Thickness = 2 }, wf)
		local icon = CoinIcon.build(wf, wt, 52)
		if icon then
			icon.Position = UDim2.fromOffset(8, 6)
		end
		text(wf, { Position = UDim2.fromOffset(70, 6), Size = UDim2.new(1, -80, 0, 26), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 18, TextColor3 = COL.yellow, Text = fmt(coins()) .. " pièces" })
		text(wf, { Position = UDim2.fromOffset(70, 34), Size = UDim2.new(1, -80, 0, 22), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 13, TextColor3 = COL.muted, Text = Config.WEALTH[wt].name })
	end
	if panel.name == "shop" and panel.tab == "eggs" then
		addNote("L'œuf va dans ta base et fixe la rareté du pet (" .. Config.UPGRADE.base .. " % de chances d'un cran de plus).") -- retour Studio : 2 lignes au plus
		-- Carrousel d'œufs : l'œuf choisi est mis en avant, les voisins sont plus petits et sombres
		panel.eggSel = panel.eggSel or Config.carouselDefault(coins())
		local sel = panel.eggSel
		local holder = make("Frame", { Size = UDim2.new(1, -8, 0, 330), BackgroundColor3 = COL.bg }, scroll)
		corner(holder, 18)
		make("UIStroke", { Color = COL.panel, Thickness = 2 }, holder)
		local function eggCard(tierIdx, big, xScale)
			local t = Config.TIERS[tierIdx]
			local look = Config.eggLook(tierIdx)
			local color = look and look.color or t.color
			local w, h = big and 150 or 96, big and 200 or 128
			local f = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(xScale, 0, 0, big and 10 or 38), Size = UDim2.fromOffset(w, h), BackgroundColor3 = big and Color3.fromRGB(24, 62, 44) or Color3.fromRGB(14, 38, 28), ZIndex = big and 3 or 2 }, holder)
			corner(f, 20)
			make("UIStroke", { Color = big and color or COL.panel, Thickness = big and 4 or 2, Transparency = big and 0 or 0.3 }, f)
			make("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), big and Color3.fromRGB(150, 150, 150) or Color3.fromRGB(110, 110, 110)), Rotation = 90 }, f)
			-- retours Studio 4 : l'œuf de la boutique = l'œuf du carrousel du monde (modèle 3D copié dans un ViewportFrame) sur son motif 2D fidèle
			-- (couleur, matière, détails et emblème de Config.EggFx.looks) ; plus de simple ovale de couleur.
			local egg = L15.UiKit.egg(f, tierIdx, big and 100 or 62, Config, { position = UDim2.new(0.5, 0, 0, big and 6 or 6), anchor = Vector2.new(0.5, 0), z = f.ZIndex + 1 })
			if not egg then
				egg = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, big and 14 or 10), Size = UDim2.fromOffset(w * 0.46, h * 0.46), BackgroundColor3 = color, ZIndex = f.ZIndex + 1 }, f)
				make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, egg)
			end
			text(f, { Position = UDim2.new(0, 0, 0.58, 0), Size = UDim2.new(1, 0, 0, big and 26 or 20), Text = t.name, TextSize = big and 18 or 13, TextColor3 = t.color, TextStrokeTransparency = 0.3, ZIndex = f.ZIndex + 1 })
			text(f, { Position = UDim2.new(0, 0, 0.58, big and 28 or 20), Size = UDim2.new(1, 0, 0, big and 22 or 16), Text = fmt(Config.EGG_PRICE[tierIdx]) .. " pièces", TextSize = big and 14 or 11, TextColor3 = COL.text, ZIndex = f.ZIndex + 1 })
			if big then
				text(f, { Position = UDim2.new(0, 0, 1, -30), Size = UDim2.new(1, 0, 0, 22), Text = look and look.name or "", TextSize = 12, TextColor3 = COL.muted, ZIndex = f.ZIndex + 1 })
			end
			if not big then
				f.Active = true
			end
			return f
		end
		local prev, nxt = Config.shopStep(sel, -1), Config.shopStep(sel, 1) -- lot 9 : seulement les raretés publiées <= SHOP_MAX_TIER
		local leftCard, rightCard = eggCard(prev, false, 0.2), eggCard(nxt, false, 0.8)
		eggCard(sel, true, 0.5)
		for _, pair in ipairs({ { leftCard, -1 }, { rightCard, 1 } }) do
			local hit = make("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 8 }, pair[1])
			hit.Activated:Connect(function()
				panel.eggSel = Config.shopStep(sel, pair[2])
				render()
			end)
		end
		for _, side in ipairs({ { "‹", -1, 0 }, { "›", 1, 1 } }) do
			local ab = make("TextButton", { AnchorPoint = Vector2.new(side[3], 0), Position = UDim2.new(side[3], side[3] == 0 and 6 or -6, 0, 86), Size = UDim2.fromOffset(40, 56), Text = side[1], Font = FONT, TextSize = 22, TextColor3 = COL.dark, ZIndex = 9 }, holder)
			local st = glossy(ab, "options", 14, 3)
			if st then
				ab.TextColor3 = st.text
			end
			pressFx(ab)
			ab.Activated:Connect(function()
				panel.eggSel = Config.shopStep(sel, side[2])
				render()
			end)
		end
		local info = text(holder, { Position = UDim2.fromOffset(12, 218), Size = UDim2.new(1, -24, 0, 40), TextSize = 14, TextWrapped = true, TextColor3 = COL.muted, Font = Enum.Font.Gotham, Text = "Éclot en " .. Config.fmtTime(Config.HATCH[sel] * 0.9 ^ state.up.inc) .. " · ~" .. fmt(avgInc(sel) * state.mult) .. "/s en moyenne\n" .. (Config.eggUpShare(sel, Config.effectiveUp(sel, Config.UPGRADE.base, Config.dexTopTier(state.dex))) > 0 and ("Un pet " .. Config.TIERS[Config.nextLiveTier(sel)].name .. " est possible (pet de rareté supérieure)") or (Config.eggUpShare(sel, Config.UPGRADE.base) > 0 and ("Un pet " .. Config.TIERS[Config.nextLiveTier(sel)].name .. " sera possible une fois cette rareté découverte") or "Rareté fixe")) })
		info.TextYAlignment = Enum.TextYAlignment.Top
		local buy = make("TextButton", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.fromOffset(220, 52), Text = "Acheter · " .. fmt(Config.EGG_PRICE[sel]) .. " pièces", Font = FONT, TextSize = 18, TextColor3 = COL.dark, ZIndex = 9 }, holder)
		local buyStyle = glossy(buy, "play", 18, 3)
		if buyStyle then
			buy.TextColor3 = buyStyle.text
		end
		pressFx(buy)
		costBtns[buy] = Config.EGG_PRICE[sel]
		buy.Activated:Connect(function()
			RAction:FireServer("buyEgg", sel)
		end)
	elseif panel.name == "shop" and panel.tab == "robux" and L15.renderRobux then
		L15.renderRobux() -- lot 16 : boutique R$ en 8 catégories, fiche au clic
	elseif panel.name == "shop" and panel.tab == "pass" and L15.renderSeason then
		L15.renderSeason() -- lot 16 : passe de combat (vue du serveur)
	elseif panel.name == "shop" then
		L15.renderUpgrades() -- retours Studio 4 : cartes d'amélioration (icône dessinée, niveau, barre, coût en médaille, « Il manque N »)
	elseif panel.name == "dex" and panel.tab == "col" then
		local got = 0
		for k in pairs(state.dex) do
			got += 1
		end
		addNote("📖 INDEX " .. got .. "/" .. #Config.PETS .. " · Grand Index " .. Config.indexCount(state.dex) .. "/" .. Config.indexTotal() .. " (espèces obtenables en pièces : succès « Grand Index ») · les espèces non obtenues restent grisées (❓).")
		addRow({ icon = "🏆", title = "Classement de mes pets", desc = "Tes pets classés par puissance, rareté, PV, ATQ, VIT ou type.", btn = "Voir", btnColor = COL.green, onClick = function()
			panel.tab = "rank" -- lot 20
			render()
			scroll.CanvasPosition = Vector2.new(0, 0)
		end })
		addNote("📚 Bonus de collection : +" .. math.floor((state.collection - 1) * 100 + 0.5) .. "% de revenus définitifs (" .. got .. "/" .. #Config.PETS .. " espèces ; +" .. math.floor(Config.COLLECTION_BONUS * 100 + 0.5) .. "% tous les " .. Config.COLLECTION_STEP .. " espèces jusqu'à " .. Config.COLLECTION_BASE_COUNT .. ", puis +" .. math.floor(Config.COLLECTION_BONUS * 100 + 0.5) .. "% tous les " .. Config.COLLECTION_STEP2 .. " espèces, maximum +" .. math.floor(Config.COLLECTION_MAX * 100 + 0.5) .. "%). Tailles et mutations rares multiplient aussi les revenus.")
		for i, p in ipairs(Config.PETS) do
			local d = state.dex[tostring(i)]
			local tier = Config.TIERS[p.tier]
			addRow({
				icon = d and "" or "❓", iconKey = d and (L10.IconKeys.species(Config.BESTIARY, i) or "") or nil, iconColor = d and tier.color or nil, -- polish : espèce sans PNG = case vide, jamais d'emoji de créature
				title = d and p.name or ((state.passes and state.passes.Collector) and ("🔍 " .. string.sub(p.name, 1, 1) .. "… (" .. #p.name .. " lettres)") or "???"), titleColor = d and tier.color or COL.muted, -- lot 16 : indice de silhouette (passe Collectionneur)
				desc = tier.name .. (d and (" · obtenu x" .. d.n .. " · record x" .. fmt(d.b)) or ""),
			})
		end
	elseif panel.name == "dex" and panel.tab == "ach" then
		addNote("🏅 Chaque succès a 4 paliers. Réclame ta récompense à chaque palier atteint.")
		for _, a in ipairs(Config.ACHIEVEMENTS) do
			local tier = state.ach[a.id] or 0
			local maxed = tier >= #a.goals
			local goal = a.goals[math.min(tier + 1, #a.goals)]
			local value = state.stats[a.stat] or 0
			local ready = (not maxed) and value >= goal
			addRow({
				icon = a.emoji, title = a.name .. "  (palier " .. tier .. "/" .. #a.goals .. ")",
				desc = maxed and "Tous les paliers sont réclamés !" or (fmt(math.floor(value)) .. "/" .. fmt(goal) .. " " .. a.unit .. " · récompense 🪙 " .. fmt(Config.achReward(tier + 1, player:GetAttribute("Income") or 0))),
				btn = maxed and "MAX" or (ready and "Réclamer" or "…"), btnColor = ready and COL.green or COL.dis,
				onClick = ready and function()
					RAction:FireServer("claimAch", a.id)
				end or nil,
			})
		end
	elseif panel.name == "dex" and panel.tab == "boosts" then
		local list = {}
		list[#list + 1] = { "✖️", "Multiplicateur de revenus", "x" .. string.format("%.2f", state.mult) .. " (renaissances, collection, améliorations, passes)" }
		list[#list + 1] = { "📚", "Bonus de collection", "+" .. math.floor((state.collection - 1) * 100 + 0.5) .. " % de revenus" }
		if state.luckLeft and state.luckLeft > 0 then
			list[#list + 1] = { "🧪", "Potion de chance", Config.fmtTime(state.luckLeft) .. " restantes" }
		end
		if state.srv and state.srv.luck and state.srv.luck > 0 then
			list[#list + 1] = { "🌧️", "Pluie de pièces du serveur", "revenus x" .. Config.TRANSPARENT.serverCoinMul .. " pour tous · " .. Config.fmtTime(state.srv.luck) .. " restantes" .. (state.srv.luckBy and (" · offerte par " .. state.srv.luckBy) or "") } -- lot 18
		end
		local anyPass = false
		for name, def in pairs(Config.PASSES) do
			if state.passes[name] then
				anyPass = true
				list[#list + 1] = { def.emoji, def.name, "Actif, pour toujours" }
			end
		end
		for _, b in ipairs(list) do
			addRow({ icon = b[1], title = b[2], desc = b[3] })
		end
		if not anyPass then
			addNote("Aucun pass actif. Les passes (revenus x2, chance, vitesse, VIP...) sont dans la Boutique (💎).")
		end
	elseif panel.name == "dex" and panel.tab == "titles" then
		local list = Config.allTitles(state.stats)
		local got = 0
		for _, t in ipairs(list) do
			if t.unlocked then
				got += 1
			end
		end
		addNote("🏷 " .. got .. "/" .. #list .. " titres. Ils se débloquent avec les paliers de succès.")
		for _, t in ipairs(list) do
			addRow({ icon = t.unlocked and "🏷" or "🔒", title = t.unlocked and t.name or "???", titleColor = t.unlocked and COL.yellow or COL.muted, desc = t.desc })
		end
		if type(state.cal) == "table" then -- lot 9b : titres et cosmétiques du calendrier de 30 jours
			for id, t in pairs(Config.CALENDAR.titles) do
				local on = state.cal.titles and state.cal.titles[id] == true
				addRow({ icon = on and "📅" or "🔒", title = on and t.name or "???", titleColor = on and COL.yellow or COL.muted, desc = t.desc })
			end
			for id, c in pairs(Config.CALENDAR.cosmetics) do
				local on = state.cal.cosm and state.cal.cosm[id] == true
				addRow({ icon = on and c.emoji or "🔒", title = on and c.name or "???", titleColor = on and COL.yellow or COL.muted, desc = "Cosmétique du calendrier" })
			end
		end
	elseif panel.name == "dex" and panel.tab == "eggs" then
		local n = 0
		addNote("💡 « Vendre » un œuf : tu récupères des pièces et tu libères un emplacement.") -- vague 1 : vente expliquée

		do
			local lv, nxt, _, left, need = Config.baseLevel(state.baseScore, state.dex, state.baseLevelFloor)
			addNote("🏠 Base niveau " .. lv .. " · " .. Config.BASE_LEVELS[lv].name .. (nxt and (" · encore " .. fmt(left) .. " pt pour " .. nxt.name) or " · niveau maximum") .. (need and (" · il te faut un pet " .. Config.TIERS[need].name .. " découvert") or "") .. ". Chaque pet éclos fait grandir ta base, d'autant plus qu'il est rare.")
		end
		for i = 1, state.cap do
			local sl = state.slots[i]
			if sl and sl.k == "e" then
				n += 1
				addRow({
					icon = "🥚", iconColor = Config.TIERS[sl.t].color, title = "Œuf " .. Config.TIERS[sl.t].name, titleColor = Config.TIERS[sl.t].color,
					desc = "En train d'éclore · revente à " .. math.floor(Config.EGG_SELL_RATIO * 100) .. " % du prix",
					btn = "Vendre " .. fmt(Config.eggSellValue(sl.t)), btnColor = COL.red, btnText = COL.text,
					onClick = function()
						RAction:FireServer("sellEgg", i)
					end,
				})
			end
		end
		if n == 0 then
			addNote("Aucun œuf dans ta base. Achète-en dans la boutique ou chipe-en chez un rival !")
		end
	elseif panel.name == "dex" and panel.tab == "rank" then
		L15.renderPetRank() -- lot 20 : classement des pets
	elseif panel.name == "dex" then
		local n = 0
		addRow({ icon = "🏆", title = "Classement de mes pets", desc = "Rareté, puissance, PV / ATQ / VIT, type et compétence, avec tri.", btn = "Voir", btnColor = COL.green, onClick = function()
			panel.tab = "rank" -- lot 20
			render()
			scroll.CanvasPosition = Vector2.new(0, 0)
		end })
		addNote("💡 « Vendre » un pet : tu récupères des pièces et tu libères un emplacement. La patte : il te suit (3 au maximum).") -- vague 1 : vente expliquée
		local dupes, dupeTotal = Config.dupesToSell(state.slots, state.cap)
		if #dupes > 0 then
			addRow({
				icon = "⭐", title = "Échanger les doublons (" .. #dupes .. ")", desc = "Garde le meilleur pet de chaque espèce, échange les autres contre des pièces.",
				btn = "Échanger " .. fmt(dupeTotal), btnColor = COL.green,
				onClick = function()
					RAction:FireServer("sellDupes")
				end,
			})
		end
		n = L15.renderPetCards() -- retours Studio 4 : grille de cartes compactes (PetCards, pur) à la place de la longue liste de lignes
		if n == 0 then
			addNote("Aucun pet pour l'instant. Fais éclore des œufs !")
		end
	elseif panel.name == "quests" and panel.tab == "story" then
		local ch = state.story.ch
		local total = #Config.STORY
		local rank = Config.rankFor(ch)
		local nextRank
		for _, r in ipairs(Config.RANKS) do
			if r.chapter > ch and not nextRank then
				nextRank = r
			end
		end
		addRow({
			icon = rank.emoji, iconColor = COL.yellow, title = "Rang : " .. rank.name,
			desc = "Chapitres réussis : " .. ch .. "/" .. total .. (nextRank and (" · prochain rang (" .. nextRank.name .. ") au chapitre " .. nextRank.chapter) or " · rang suprême !"),
		})
		local c = Config.STORY[ch + 1]
		if c then
			addNote("📜 Chapitre " .. (ch + 1) .. " : " .. c.title .. "\n" .. c.text)
			local ready = state.story.prog >= c.goal
			addRow({
				icon = "🎯", title = Config.storyGoalText(c),
				desc = fmt(math.floor(state.story.prog)) .. "/" .. fmt(c.goal) .. " · récompense 🪙 " .. fmt(Config.storyReward(c, player:GetAttribute("Income") or 0)),
				btn = ready and "Réclamer" or "…", btnColor = ready and COL.green or COL.dis,
				onClick = ready and function()
					RAction:FireServer("claimStory")
				end or nil,
			})
		else
			addNote("👑 Histoire terminée : tu es Roi des Couvées ! Les missions quotidiennes et les événements continuent.")
		end
		for _, z in ipairs(Config.ZONES) do
			if z.chapter > ch then
				addRow({ icon = "🔒", title = z.name, desc = "S'ouvre au chapitre " .. z.chapter .. " de l'histoire (ses œufs sont plus rares)." })
			end
		end
		if ch > 0 then
			local done = {}
			for i = 1, ch do
				done[#done + 1] = "✅ " .. i .. ". " .. Config.STORY[i].title
			end
			addNote(table.concat(done, "\n"))
		end
	elseif panel.name == "quests" and panel.tab == "puzzle" then
		local hen = type(state.hen) == "table" and state.hen or nil
		if not hen or hen.avail ~= true then
			addNote("🐔 " .. Config.HEN_LINES.locked)
		else
			local step = type(hen.step) == "number" and hen.step or 0
			local k = type(hen.count) == "number" and hen.count or 0
			if step == 4 then
				local h, m = Riddle.untilNext(os.time())
				addRow({ icon = "✅", title = "Berceuse chantée aujourd'hui !", desc = Riddle.format(Config.HEN_LINES.done, { h = h, mm = string.format("%02d", m) }) })
			else
				addNote("🐔 La Mère Poule t'attend près du Grand Œuf (à l'est de la place). Une berceuse par jour, la même pour tous.")
				local mark = { step > 1 and "✅" or (step == 1 and "🪶" or "⬜"), step > 2 and "✅" or (step == 2 and "🔮" or "⬜"), step >= 3 and "🎵" or "⬜" }
				addRow({ icon = mark[1], title = "① Les 4 plumes dorées · " .. k .. "/4", desc = step == 0 and "Parle à la Mère Poule pour commencer." or "Suis la flèche jaune : elle te mène vers la plume la plus proche." })
				addRow({ icon = mark[2], title = "② Les 4 runes autour du Grand Œuf", desc = "Chaque plume parle de la rune de sa direction. Règle-la, puis touche le Grand Œuf." })
				addRow({ icon = mark[3], title = "③ La berceuse", desc = step == 3 and ("Répète la suite de pierres (" .. (type(hen.lullabyPos) == "number" and hen.lullabyPos or 0) .. "/" .. Config.HEN.lullabyLength .. ").") or "Les pierres s'allument : touche-les dans le même ordre." })
				local found = {}
				for dir = 1, 4 do
					if type(hen.clues) == "table" and hen.clues[dir] then
						found[#found + 1] = Riddle.format(Config.HEN_LINES.feather, { dir = Riddle.DIR_OF[dir], clue = hen.clues[dir] })
					end
				end
				if #found > 0 then
					addNote(table.concat(found, "\n"))
				end
				local cur = {}
				for i, dir in ipairs(Config.RUNE_DIRECTIONS) do
					local unlocked = type(hen.feathers) == "number" and Riddle.hasFeather(hen.feathers, i)
					cur[#cur + 1] = dir .. " " .. (unlocked and Config.RUNES[state.runes[i]] or "🔒")
				end
				addRow({ icon = "🔮", title = "Tes runes : " .. table.concat(cur, " · "), desc = "🔒 = la rune attend sa plume. Le Grand Œuf dit combien de runes sont justes (pas lesquelles)." })
			end
			local fr = type(hen.fragments) == "number" and hen.fragments or 0
			addNote("🥚 Fragments du Grand Œuf : " .. fr % Config.HEN.fragmentsForEgg .. "/" .. Config.HEN.fragmentsForEgg .. " (" .. fr .. " au total). À 7 : un œuf Légendaire et le titre « Ami de la Mère Poule ». Récompense du jour : un œuf " .. Config.TIERS[Config.PUZZLE_EGG_TIER].name .. ", des pièces et 1 fragment. 💡 Un coup de bec (2 indices par jour) se demande à la Mère Poule.")
		end
	elseif panel.name == "quests" then
		-- Refonte v3 : 3 missions du jour au plus (Agenda.missions) : icône, titre court (<= 24 caractères), jauge, récompense en icône + nombre, bouton.
		for _, m in ipairs(L15.Agenda.missions(state.quests, function(q)
			return Config.questText(q.t, q.goal)
		end, fmt)) do
			local q = state.quests[m.index]
			local f = make("Frame", { Name = "Mission", Size = UDim2.new(1, -8, 0, 64), BackgroundColor3 = COL.panel }, scroll)
			corner(f, L10.UiStyle.RADIUS.card)
			L10.shadow(f, "card")
			L15.grad(f, "card") -- retours Studio 4 : même carte v4 que le reste des menus
			L15.soft(f, m.done and COL.green or COL.line, m.done and 0.35 or 0.65, 1)
			local mt = make("Frame", { Name = "IconTile", Position = UDim2.fromOffset(8, 9), Size = UDim2.fromOffset(46, 46), BorderSizePixel = 0, Active = false }, f)
			L15.grad(mt, "tile", m.claimed and { 96, 226, 140 } or L15.accent)
			corner(mt, L10.UiStyle.RADIUS.icon)
			L15.UiKit.icon(mt, m.claimed and "check" or "target", 32, { position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5) })
			text(f, { Position = UDim2.fromOffset(62, 6), Size = UDim2.new(1, -190, 0, 22), TextXAlignment = Enum.TextXAlignment.Left, TextSize = L10.UiStyle.TEXT.rowTitle, Text = m.title, TextTruncate = Enum.TextTruncate.AtEnd })
			local barBg = make("Frame", { Position = UDim2.fromOffset(62, 32), Size = UDim2.new(1, -190, 0, 10), BackgroundColor3 = COL.bg }, f)
			corner(barBg, 5)
			corner(make("Frame", { Name = "Fill", Size = UDim2.fromScale(math.max(0.02, m.frac), 1), BackgroundColor3 = m.done and COL.green or COL.yellow }, barBg), 5)
			-- récompense en icônes dessinées : progression, médaille + pièces, œuf, trèfle (avant : « 🪙 🥚 🍀 » retirés à l'affichage)
			local rw = make("Frame", { Name = "Reward", Position = UDim2.fromOffset(62, 44), Size = UDim2.new(1, -190, 0, 16), BackgroundTransparency = 1, Active = false }, f)
			make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, rw)
			local function chipText(order, str)
				local tl = text(rw, { LayoutOrder = order, Size = UDim2.fromOffset(0, 16), AutomaticSize = Enum.AutomaticSize.X, TextSize = L10.UiStyle.TEXT.desc, TextColor3 = COL.muted, Text = str })
				return tl
			end
			chipText(1, fmt(math.floor(m.prog)) .. "/" .. fmt(m.goal) .. "  ")
			local mi = L15.UiKit.medal(rw, 16, { name = "RewCoin" })
			if mi then
				mi.LayoutOrder = 2
			end
			chipText(3, fmt(q.rew or 0))
			if (q.re or 0) > 0 then
				local ei = L15.UiKit.icon(rw, "egg", 16, { name = "RewEgg" })
				if ei then
					ei.LayoutOrder = 4
				end
			end
			if (q.rb or 0) > 0 then
				local ci = L15.UiKit.icon(rw, "clover", 16, { name = "RewLuck" })
				if ci then
					ci.LayoutOrder = 5
				end
			end
			local ready = m.done and not m.claimed
			local b = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(L15.ShopView.BUTTON.w, L15.ShopView.BUTTON.h), Selectable = true, Text = m.claimed and "Fait" or (ready and "Réclamer" or "…"), Font = FONT, TextSize = L10.UiStyle.TEXT.button, BackgroundColor3 = ready and COL.green or COL.dis, TextColor3 = ready and COL.dark or COL.disText, AutoButtonColor = ready }, f)
			corner(b, L10.UiStyle.RADIUS.button)
			if ready then
				pressFx(b)
				b.Activated:Connect(function()
					RAction:FireServer("claimQuest", m.index)
				end)
			end
		end
		-- 2026-12-16 : défi des espèces du jour (Grand Index) sous les 3 missions : même carte que dans le calendrier ; récompense versée d'office par le serveur
		local dv = L15.DailyDex.view(Config, state.dd, math.floor(workspace:GetServerTimeNow() / 86400), state.dex, function(i)
			return L10.IconKeys.species(Config.BESTIARY, i)
		end)
		if dv then
			L15.CalendarUi.dailyCard({
				parent = scroll, make = make, corner = corner, text = text, COL = COL, FONT = FONT, iconUrl = L10.iconUrl,
				tierColor = function(t)
					return (Config.TIERS[t] or Config.TIERS[1]).color
				end,
			}, dv)
		end
	elseif panel.name == "top" then
		if not topData then
			addNote("Chargement du classement…")
		elseif #topData == 0 then
			addNote("Le classement est vide pour l'instant (ou indisponible dans Studio). Renaître et faire éclore des œufs te fait monter.")
		else
			addNote("Classé par renaissances puis par œufs éclos.")
			for i, e in ipairs(topData) do
				addRow({ icon = i == 1 and "🥇" or i == 2 and "🥈" or i == 3 and "🥉" or tostring(i), title = e.name, desc = "🌅 " .. e.rb .. " renaissance(s) · 🥚 " .. fmt(e.hatched) .. " éclos" })
			end
		end
	elseif panel.name == "kiosk" then
		-- Lot 8B : carte de texte du kiosque central (probabilités et prix, classement de la saison) : lignes déjà mises en forme (voir RKiosk)
		local info = type(panel.info) == "table" and panel.info or {}
		titleLbl.Text = type(info.title) == "string" and info.title or titles.kiosk
		for _, row in ipairs(type(info.rows) == "table" and info.rows or {}) do
			if type(row) == "table" then
				addRow({ icon = row.icon, title = row.title, desc = row.desc, titleColor = row.color })
			elseif type(row) == "string" then
				addNote(row)
			end
		end
	elseif panel.name == "bonus" and panel.tab == "act" then -- >>> ACTIVITES (lot 23) : contenu construit par ActivitiesUi (instantané du serveur)
		if L15.actUi then
			L15.actUi.render({ addRow = addRow, addNote = addNote })
		else
			addNote("🗺️ Activités : chargement…")
		end -- <<< ACTIVITES
	elseif panel.name == "bonus" and panel.tab == "agenda" then
		-- Agenda : événements en cours et à venir (heure du serveur, UTC), récompenses du calendrier et passe de combat. Calcul local pur (Agenda.lua) : le serveur
		-- ne reçoit rien et aucune décision n'en dépend ; le rendu est rafraîchi toutes les 20 s tant que l'onglet est ouvert.
		local list = L15.Agenda.build(Config, L15.Rewards, L15.SeasonData, workspace:GetServerTimeNow(), { cal = state.cal, Calendar = Calendar })
		addNote("📆 Heure du serveur (UTC) : les événements et les récompenses ci-dessous sont les mêmes pour tous les joueurs.")
		for _, g in ipairs(L15.Agenda.groups(list)) do
			local head = text(scroll, { Size = UDim2.new(1, -8, 0, 22), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 15, TextColor3 = COL.yellow, Text = g.title })
			head.Name = "AgendaGroup"
			for _, e in ipairs(g.items) do
				addRow({
					icon = e.icon, title = e.title .. " · " .. L15.Agenda.status(e), titleColor = e.active and COL.green or nil, desc = e.desc,
					iconColor = e.active and COL.green or nil,
					btn = e.kind == "reward" and e.active and state.cal and state.cal.canToday and "Réclamer" or nil, btnColor = COL.green,
					onClick = function()
						if state.cal and type(state.cal.states) == "string" then
							local todayIdx = string.find(state.cal.states, "t", 1, true)
							if todayIdx then
								RAction:FireServer("calClaim", { day = todayIdx, how = "today" }) -- même action validée par le serveur que dans l'onglet Calendrier
							end
						end
					end,
				})
			end
		end
	elseif panel.name == "bonus" and panel.tab == "cal" then
		-- Retour Studio (« pas du tout visuel ») : écran VISUEL construit par CalendarUi à partir du modèle pur CalendarView (œufs dessinés ou PNG, pets possibles,
		-- silhouettes des espèces non découvertes, état de chaque case, grand prix à 3 / 7 jours, espèces d'événement). Toute réclamation : action serveur calClaim.
		local cal, CC = state.cal, Config.CALENDAR
		if type(cal) ~= "table" then
			addNote("Chargement du calendrier…")
		else
			if not cal.eligible then
				addNote(cal.reason == "age" and ("Calendrier : compte Roblox de " .. CC.minAccountAgeDays .. " jour minimum.") or ("Calendrier : encore " .. (cal.playLeft or CC.minPlayMinutes) .. " min de jeu pour le débloquer."))
			end
			local now = workspace:GetServerTimeNow()
			local modelKey = function(i)
				return L10.IconKeys.species(Config.BESTIARY, i)
			end
			local model = L15.CalendarView.model(Config, cal, { Agenda = L15.Agenda, Rewards = L15.Rewards, Calendar = Calendar, now = now, week = panel.week, sel = panel.sel, dex = state.dex, income = player:GetAttribute("Income") or 0, fmt = fmt, modelKey = modelKey })
			local events = L15.CalendarView.events(Config, { Rewards = L15.Rewards, SeasonData = L15.SeasonData, Agenda = L15.Agenda, now = now, dex = state.dex, modelKey = modelKey })
			local daily = L15.DailyDex.view(Config, state.dd, math.floor(now / 86400), state.dex, modelKey) -- 2026-12-16 : défi des espèces du jour (nil sinon)
			local drawn = model and L15.CalendarUi.render({
				parent = scroll, make = make, corner = corner, text = text, pressFx = pressFx, COL = COL, FONT = FONT, iconUrl = L10.iconUrl,
				tierColor = function(t)
					return (Config.TIERS[t] or Config.TIERS[1]).color
				end,
				pulse = function(s) -- contour de la case du jour qui « respire » ; tween annulé quand le rendu suivant détruit la case (aucune fuite)
					local tw = TweenService:Create(s, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.6 })
					tw:Play()
					s.Destroying:Connect(function()
						tw:Cancel()
					end)
				end,
				onClaim = function(day)
					RAction:FireServer("calClaim", { day = day, how = "today" }) -- le serveur valide (jour UTC, éligibilité, plafonds, place pour l'œuf)
				end,
				onSelect = function(day)
					panel.sel = day
					render()
				end,
				onWeek = function(w)
					panel.week, panel.sel = w, nil
					render()
				end,
			}, model, events, daily) or nil
			L15.calCountdown = drawn and drawn.countdown or nil
			-- rattrapage d'un jour manqué (jour choisi) : grâce, 3 missions, jeton payant (jamais pour un tirage)
			local sel = model and model.detail and model.detail.d or cal.idx or 1
			local sst = type(cal.states) == "string" and string.sub(cal.states, sel, sel) or "f"
			local random = CC.rewards[sel] and CC.rewards[sel].draw == true
			if sst == "m" then
				local grace, qc, catch = cal.grace or 0, cal.qc or 0, cal.catch or 0
				addRow({ icon = "", iconKey = "ui_bouclier", title = "Jour de grâce (" .. grace .. " disponible)", desc = "Gratuit : 1 jour manqué pardonné toutes les " .. CC.graceEvery .. " jours.", btn = grace > 0 and "Rattraper" or "Aucun", btnColor = grace > 0 and COL.green or COL.dis,
					onClick = grace > 0 and function()
						RAction:FireServer("calClaim", { day = sel, how = "grace" })
					end or nil })
				addRow({ icon = "", iconKey = "r_parchemin_xp", title = "3 missions (" .. math.min(qc, CC.catchupQuests) .. "/" .. CC.catchupQuests .. ")", desc = "Réclame " .. CC.catchupQuests .. " missions du jour : elles paient ce rattrapage.", btn = qc >= CC.catchupQuests and "Rattraper" or "…", btnColor = qc >= CC.catchupQuests and COL.green or COL.dis,
					onClick = qc >= CC.catchupQuests and function()
						RAction:FireServer("calClaim", { day = sel, how = "quest" })
					end or nil })
				local def = Config.PRODUCTS.CalendarCatchup
				if random then -- lot 18 : aucun hasard payant, pour tous les comptes
					addNote("Ce jour contient un tirage gratuit : il se rattrape avec le jour de grâce ou 3 missions, jamais avec un achat.")
				elseif catch > 0 then
					addRow({ icon = "", iconKey = "r_calendrier", title = "Rattrapage (" .. catch .. ")", desc = "Utilise un rattrapage déjà acheté.", btn = "Utiliser", btnColor = COL.green, onClick = function()
						RAction:FireServer("calClaim", { day = sel, how = "paid" })
					end })
				elseif def and Config.purchasable(def) then
					addRow({ icon = "", iconKey = "r_calendrier", title = def.name .. " : " .. def.robux .. " R$", desc = def.desc, btn = "Acheter", btnColor = COL.green, onClick = function()
						RAction:FireServer("shopBuy", "CalendarCatchup") -- lot 16 : le serveur vérifie avant l'invite
					end })
				else
					addRow({ icon = "", iconKey = "r_calendrier", title = "Rattrapage payant", desc = "Bientôt disponible.", btn = "Bientôt", btnColor = COL.dis })
				end
			end
			-- retours 6 : le sac du calendrier (parchemins, plumes, jetons) est retiré avec ces monnaies sans usage (soldes convertis en pièces au chargement)
		end
	elseif panel.name == "bonus" then
		if L15.renderBonus then
			L15.renderBonus()
		end -- lot 15 : série de 7 jours (remplace l'ancien bonus quotidien), sac d'œufs, quête bonus, quêtes de la semaine, événements
		if state.tokens and state.tokens > 0 or Config.offerVisible(Config.PRODUCTS.RemoteSteal, false) then
			addRow({ icon = "🐦", title = "Corbeau chipeur : " .. (state.tokens or 0) .. "/" .. Config.REMOTE_STEAL.tokenMax .. " jeton(s)", desc = "Envoie un corbeau chercher un œuf en incubation chez un joueur du serveur.", btn = "Ouvrir", btnColor = COL.green, onClick = function()
				panel = { name = "raven", tab = "", confirm = false }
				RAction:FireServer("ravenList")
				render()
			end })
		end
		if L15.renderBonus16 then
			L15.renderBonus16() -- lot 16 : boutique R$, coffre de débordement, pose de victoire, bonus actifs
		end
	elseif panel.name == "raven" then
		local RVc = Config.REMOTE_STEAL
		addNote("🐦 Jetons : " .. (state.tokens or 0) .. "/" .. RVc.tokenMax .. " · Vols restants aujourd'hui : " .. (state.ravenLeft or 0) .. "/" .. RVc.dailyMax .. ". Le corbeau vole " .. RVc.flightSeconds .. " s ; la victime peut le chasser (jeton rendu). Son nom t'est toujours montré, et le tien à elle.")
		if not ravenData then
			addNote("Chargement…")
		elseif ravenData.blocked then
			addNote(ravenData.blocked)
		elseif #ravenData.targets == 0 then
			addNote("Aucun joueur éligible pour l'instant (protection débutant, bouclier, œuf trop rare, trop proche de l'éclosion…).")
		else
			for _, tg in ipairs(ravenData.targets) do
				addRow({ icon = "👤", title = tg.name, desc = #tg.eggs .. " œuf(s) éligible(s)", btn = panel.sel == tg.u and "Ouvert" or "Choisir", btnColor = COL.green, onClick = function()
					panel.sel = tg.u
					render()
				end })
				if panel.sel == tg.u then
					for _, e in ipairs(tg.eggs) do
						local t = Config.TIERS[e.t]
						addRow({ icon = "🥚", iconColor = t.color, title = "Œuf " .. t.name, desc = "Éclôt dans " .. Config.fmtTime(e.left) .. " · emplacement " .. e.i, btn = "Envoyer 🐦", btnColor = COL.yellow, onClick = function()
							RAction:FireServer("ravenGo", { u = tg.u, i = e.i })
							hidePanel()
						end })
					end
				end
			end
		end
	elseif panel.name == "more" then
		L15.renderHub() -- refonte v3 : Bonus (calendrier, agenda, activités) et Top, rangés ici pour garder 6 boutons sur le rail
		-- Retour Studio du 2026-12-16 : la vitesse n'a plus de compteur dans le HUD ; sa valeur et la façon de l'augmenter sont ici (affichage seul).
		addRow({ icon = "", iconKey = "ui_etoile", title = "Vitesse de course : " .. fmt(math.floor(player:GetAttribute("Speed") or 0)), desc = "Cours sur le terrain d'entraînement pour courir plus vite." })
		if player:GetAttribute("Newbie") == true then -- retour Studio : fin anticipée de la protection débutant (était une bulle verte permanente du HUD)
			addRow({ icon = "", iconKey = "ui_bouclier", title = "Protection débutant", desc = "Tes œufs ne peuvent pas être volés. Prêt pour le PvP ?", btn = "Terminer", btnColor = COL.yellow, onClick = function()
				RAction:FireServer("newbieOff")
				hidePanel()
			end })
		end
		do -- contact:debut (bouton « Bugs et idées » : texte affiché seulement, aucune donnée du joueur, aucun envoi, aucun lien, aucun remote)
			local open = panel.contact == true
			addRow({ icon = "🐞", title = Config.CONTACT.title, desc = "Un bug, une idée ? Voici comment nous écrire.", btn = open and "Masquer" or "Afficher", btnColor = COL.green, onClick = function()
				panel.contact = not open
				render()
			end })
			if open then
				local box = make("Frame", { Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = COL.bg }, scroll)
				corner(box, 14)
				make("UIStroke", { Color = COL.green, Thickness = 2 }, box)
				make("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, box)
				make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, box)
				for i, line in ipairs(Config.contactLines()) do
					text(box, { LayoutOrder = i, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
						TextSize = i == 1 and 20 or 16, TextColor3 = i == 1 and COL.yellow or (i == 2 and COL.text or COL.muted), Font = i == 1 and FONT or Enum.Font.Gotham, Text = line })
				end
			end
		end -- contact:fin
		do -- lot 15 : réglage anti-harcèlement « Ne plus être interpellé » (sauvegardé dans le profil : npc.off)
			local off = type(state.l15) == "table" and state.l15.npcOff == true
			addRow({ icon = "🤫", title = "Ne plus être interpellé par les PNJ", desc = off and "Activé : Pip, Nora, Lina, Bruno et Maître Kaï ne viennent plus te voir." or "Désactivé : des PNJ viennent parfois te proposer un échange ou un combat (jamais pendant un vol).", btn = off and "Activé" or "Désactivé", btnColor = off and COL.green or COL.dis, onClick = function()
				RAction:FireServer("npcOff", not off)
			end })
		end
		do -- lot 13 : duel local (défi du joueur le plus proche, réglage « refuser automatiquement »)
			local duelOff = state.settings and state.settings.duelOff == true
			local near, nd = nil, (Config.DUEL and Config.DUEL.range or 30)
			local myRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			for _, other in ipairs(Players:GetPlayers()) do
				local r = other ~= player and other.Character and other.Character:FindFirstChild("HumanoidRootPart")
				if r and myRoot and (r.Position - myRoot.Position).Magnitude <= nd then
					near, nd = other, (r.Position - myRoot.Position).Magnitude
				end
			end
			addRow({ icon = "⚔️", title = "Défier en duel", desc = near and ("Joueur le plus proche : " .. near.DisplayName .. " (amical, aucun trophée).") or "Approche-toi d'un joueur (moins de " .. (Config.DUEL and Config.DUEL.range or 30) .. " studs) ; touche aussi « Défier » au-dessus de lui.", btn = near and "Défier" or "Personne", btnColor = near and COL.yellow or COL.dis, onClick = function()
				if near then
					RAction:FireServer("duelChallenge", near.UserId)
				end
			end })
			addRow({ icon = "🛑", title = "Refuser automatiquement les duels", desc = duelOff and "Activé : personne ne peut te défier." or "Désactivé : les joueurs proches peuvent te proposer un duel (tu choisis d'accepter).", btn = duelOff and "Activé" or "Désactivé", btnColor = duelOff and COL.green or COL.dis, onClick = function()
				RAction:FireServer("duelOff", not duelOff)
			end })
		end
		-- >>> TRADE (lot 21) : échanges entre joueurs (fenêtre dans TradeUi ; le serveur revalide tout)
		addRow({ icon = "🤝", title = "Échanger avec un joueur", desc = "Pets et œufs, face à face, confirmation des deux côtés. Aucun hasard : tu vois ce que tu reçois.", btn = "Ouvrir", btnColor = COL.green, onClick = function()
			if L15.TradeUi then
				L15.TradeUi.openPicker()
			end
		end })
		-- <<< TRADE
		do -- lot 7 : réglage du corbeau et journal « Qui m'a volé ? »
			local blockOn = state.settings and state.settings.blockFriendRavens == true
			addRow({ icon = "🐦", title = "Refuser les corbeaux de mes amis", desc = blockOn and "Activé : tes amis ne peuvent pas t'envoyer de corbeau." or "Désactivé : touche pour refuser les corbeaux de tes amis.", btn = blockOn and "Activé" or "Désactivé", btnColor = blockOn and COL.green or COL.dis, onClick = function()
				RAction:FireServer("setBlockRavens", not blockOn)
			end })
			addRow({ icon = "🐦", title = "Corbeau chipeur", desc = (state.tokens or 0) .. " jeton(s) · menu des cibles", btn = "Ouvrir", btnColor = COL.green, onClick = function()
				panel = { name = "raven", tab = "", confirm = false }
				RAction:FireServer("ravenList")
				render()
			end })
			local log = state.stealLog or {}
			addNote("🕵️ Qui m'a volé ? (10 derniers vols)" .. (#log == 0 and " : personne pour l'instant." or ""))
			for _, e in ipairs(log) do
				local t = Config.TIERS[e.t]
				addRow({ icon = e.k == "r" and "🐦" or "🥷", title = e.n, desc = "Œuf " .. (t and t.name or "?") .. " · " .. (e.k == "r" and "corbeau" or "vol à pied") .. " · " .. agoText(e.at) })
			end
		end
		local cost = Config.rebirthCost(state.rb)
		addRow({
			icon = "🌅", title = "Renaissance" .. (state.rb > 0 and (" (x" .. state.rb .. ")") or ""),
			desc = "Remet pièces, pets, œufs posés et améliorations à zéro. Garde collection, achats, sac d'œufs, saison et calendrier. Revenus +50% définitif.",
			btn = panel.confirm and "Confirmer ?" or ("🪙 " .. fmt(cost)),
			btnColor = panel.confirm and COL.red or nil, btnText = panel.confirm and COL.text or nil, cost = (not panel.confirm) and cost or nil,
			onClick = function()
				if coins() < cost then
					return toast("Il te faut 🪙 " .. fmt(cost) .. " pour renaître.")
				end
				if panel.confirm then
					RAction:FireServer("rebirth")
					panel.confirm = false
					render()
				else
					panel.confirm = true
					render()
				end
			end,
		})
		do -- progression de la base : niveau, apparence, points et prochain palier
			local lv, nxt, progress, left, need = Config.baseLevel(state.baseScore, state.dex, state.baseLevelFloor)
			local cur = Config.BASE_LEVELS[lv]
			local w = Config.BASE_WEIGHTS
			local gain = Config.levelSlots(lv) .. " emplacement(s) de maison · revenus +" .. math.floor((cur.income or 0) * 100 + 0.5) .. " %"
			local weights = "Commun " .. w[1] .. ", Rare " .. w[2] .. ", Épique " .. w[3] .. ", Légendaire " .. w[4] .. ", Mythique " .. w[5] .. ", Secret " .. w[6]
			addRow({
				icon = cur.emoji, title = "Ma base : niveau " .. lv .. "/" .. #Config.BASE_LEVELS .. " · " .. cur.name,
				desc = gain .. "\n" .. (nxt and (math.floor(progress * 100) .. " % vers " .. nxt.emoji .. " " .. nxt.name .. " (encore " .. fmt(left) .. " pt)" .. (need and (" · découvre un pet " .. Config.TIERS[need].name) or "") .. " · " .. weights) or "Niveau maximum : ton château est en or !"),
			})
		end
		-- lot 22 : boutique des protections (ProtectionsUi.client.lua, ouverte par l'événement local OpenProtections ; le serveur valide chaque achat)
		addRow({ icon = "🛡️", title = "Protections de la base", desc = "Clôture, porte renforcée, alarme, caméra, portique laser, clôture électrique, poste de garde : en pièces ou en Robux. Elles retardent les voleurs sans rendre le vol impossible.", btn = "Ouvrir", btnColor = COL.green, onClick = function()
			local ev = ReplicatedStorage:FindFirstChild("OpenProtections")
			if ev then
				hidePanel()
				ev:Fire()
			else
				toast("🛡️ La boutique des protections se charge : réessaie dans un instant.")
			end
		end })
		addRow({
			icon = volumeIdx == #Config.VOLUME_STEPS and "🔇" or "🔊", title = "Son : " .. Config.volumeLabel(volumeIdx), desc = "Volume général des effets sonores. Touche pour changer.",
			btn = "Changer", btnColor = COL.green,
			onClick = function()
				volumeIdx = volumeIdx % #Config.VOLUME_STEPS + 1
				render()
			end,
		})
		-- Retour Studio (refonte v3) : les voyages rapides de la carte sont retirés ; ce bouton est le SEUL raccourci restant (le serveur valide tout :
		-- délai, combat, château, œuf porté ; destination = le spawn de ta base).
		addRow({ icon = "🏡", title = "Retour à ma base", desc = "Te ramène devant ta base (pas avec un œuf porté, ni en combat).", btn = "Y aller", btnColor = COL.green, onClick = function()
			hidePanel()
			RAction:FireServer("toBase")
		end })
		if Config.Game.roleFor(game.PlaceId) == "game" then
			addRow({ icon = "🏠", title = "Retour au hub", desc = "Quitte la partie (ta progression est sauvegardée) pour choisir une autre partie.", btn = "Partir", btnColor = COL.green, onClick = function()
				RAction:FireServer("toHub")
			end })
		end
		local function replay(kind)
			return function()
				local ev = ReplicatedStorage:FindFirstChild("ReplayCinematic")
				if ev then
					hidePanel()
					ev:Fire(kind)
				else
					toast("🎬 La cinématique n'est pas disponible pour l'instant.")
				end
			end
		end
		if Config.Cinematics.replay and Config.cineEnabled("intro") then
			addRow({ icon = "🎬", title = "Revoir l'intro", desc = "La ferme, Mère Poule et le but du jeu (tu peux la passer).", btn = "Lancer", btnColor = COL.green, onClick = replay("intro") })
		end
		if Config.Cinematics.replay and Config.cineEnabled("tour") then -- lot 24 : visite guidée des lieux (jamais en combat, au château ou en danger)
			addRow({ icon = "🗺️", title = "Revoir la visite des lieux", desc = "Base, boutique, domaines gardés, arène (14 s, un appui la passe).", btn = "Lancer", btnColor = COL.green, onClick = replay("tour") })
		end
		if Config.ONBOARDING.enabled and Config.Cinematics.replay then -- tutoriel unifié : la séquence guidée (5 étapes) est rejouable depuis ce bouton, ou arrêtée d'un appui
			local running = state and type(state.onb) == "table"
			addRow({
				icon = "🎓", title = running and "Tutoriel en cours" or "Rejouer le tutoriel",
				desc = running and "« Passer › » saute une étape ; « Arrêter » coupe tout le tutoriel (tu pourras le rejouer ici)." or "Chiper, rapporter, éclosion, pièces, arène : la séquence guidée repart de l'étape 1.",
				btn = running and "Arrêter" or "Rejouer", btnColor = running and COL.panel or COL.green,
				onClick = function()
					if running then
						RAction:FireServer("onbSkip") -- le serveur termine le tutoriel ; la carte d'objectif disparaît au prochain état reçu
					else
						RAction:FireServer("onbReplay")
					end
					hidePanel()
				end,
			})
		end
		addNote(string.format("Œufs volés : %d · Œufs éclos : %d · Vitesse : %s", state.stolen, state.hatched, fmt(player:GetAttribute("Speed") or 0)))
		addNote(Config.oddsText())
		addNote("📖 " .. Config.LORE)
		addNote("Comment jouer : maintiens le bouton de vol devant un œuf pour le prendre (évite le gardien 🐕), rapporte-le dans ta base, touche-le pour accélérer l'éclosion. Cours sur le terrain d'entraînement pour gagner en vitesse. Les autres joueurs peuvent voler tes œufs non protégés 🛡 !")
	end
	local okRs, errRs = pcall(L15.UiKit.restyle, scroll, L15.identKey) -- refonte v5 : coins des cartes et des boutons, liseré de carte de l'identité
	if not okRs then
		warn("[Identité de menu] restyle : " .. tostring(errRs))
	end
	task.defer(function()
		scroll.CanvasPosition = keep
	end)
end

-- Transitions : le menu s'ouvre en rebondissant légèrement et se referme en rétrécissant (Config.Animations.menuTransitions).
local panelScale = make("UIScale", { Scale = 1 }, panelFrame)
local hideToken = 0
-- Refonte v4 (UiStyle.MOTION) : ouverture 0,16 s de 0,95 à 1 (sans rebond), fermeture 0,12 s ; chaque animation ANNULE la précédente (ouvrir pendant
-- une fermeture, ou l'inverse, ne laisse jamais la fenêtre à une échelle intermédiaire).
L15.panelTween = nil
function L15.panelAnim(goal, seconds, dir)
	if L15.panelTween then
		pcall(function()
			L15.panelTween:Cancel()
		end)
	end
	L15.panelTween = TweenService:Create(panelScale, TweenInfo.new(seconds, Enum.EasingStyle.Quart, dir), { Scale = goal })
	L15.panelTween:Play()
end
local function showPanel()
	hideToken += 1 -- annule une fermeture en cours
	panelFrame.Visible = true
	panelScale.Scale = 1
	if Config.animEnabled("menuTransitions") then
		pcall(function()
			panelScale.Scale = L10.UiStyle.MOTION.from
			L15.panelAnim(1, L10.UiStyle.MOTION.open, Enum.EasingDirection.Out)
		end)
	end
end
function hidePanel()
	panel = nil
	L10.UiStyle.releaseModal(player, "panel") -- refonte v3 : fenêtre fermée -> les étiquettes 3D réapparaissent
	if Config.animEnabled("menuTransitions") then
		local ok = pcall(function()
			hideToken += 1
			local token = hideToken
			L15.panelAnim(L10.UiStyle.MOTION.from, L10.UiStyle.MOTION.close, Enum.EasingDirection.In)
			task.delay(L10.UiStyle.MOTION.close, function()
				if token == hideToken and not panel then
					panelFrame.Visible = false
					panelScale.Scale = 1
				end
			end)
		end)
		if ok then
			return
		end
	end
	panelFrame.Visible = false
end

function openPanel(name)
	if panel and panel.name == name then
		hidePanel()
		return
	end
	playSound("menu")
	panel = { name = name, tab = tabsDef[name] and tabsDef[name][1][1] or "", confirm = false }
	L10.UiStyle.claimModal(player, "panel") -- polish : une seule fenêtre à la fois (protections, échanges, évolution, arène se ferment)
	showPanel()
	if name == "top" then
		RAction:FireServer("top")
	elseif name == "raven" then
		RAction:FireServer("ravenList")
	end
	render()
end
closeBtn.Activated:Connect(hidePanel)
L10.UiStyle.watchModal(player, "panel", function()
	if panel then
		hidePanel()
	end
end)

-- Manette et clavier : X = boutique, Y = missions, B (ou Échap) = fermer ; clavier B / M / Q / O. Un appui sur la touche du menu ouvert le ferme.
-- (Config.HUD.shortcuts). À la manette, le premier bouton du menu est sélectionné pour naviguer avec le stick.
if Config.HUD.shortcuts then
	local function bind(name, handler, ...)
		ContextActionService:BindAction(name, function(_, state)
			if state == Enum.UserInputState.Begin then
				handler()
			end
			return Enum.ContextActionResult.Pass
		end, false, ...)
	end
	bind("ChipeShop", function()
		openPanel("shop")
	end, Enum.KeyCode.ButtonX, Enum.KeyCode.B)
	bind("ChipeQuests", function()
		openPanel("quests")
	end, Enum.KeyCode.ButtonY, Enum.KeyCode.Q)
	bind("ChipeMore", function()
		openPanel("more")
	end, Enum.KeyCode.ButtonSelect, Enum.KeyCode.O)
	bind("ChipeClose", function()
		if panelFrame.Visible then
			hidePanel()
		end
	end, Enum.KeyCode.ButtonB)
	local function selectFirst()
		if UserInputService.GamepadEnabled and panelFrame.Visible then
			pcall(function()
				GuiService.SelectedObject = closeBtn
			end)
		end
	end
	panelFrame:GetPropertyChangedSignal("Visible"):Connect(selectFirst)
end

---------------------------------------------------------------- Rail du menu principal (refonte v3, UiStyle.RAIL : 6 boutons au plus, icône + 1 mot)
-- Boutique · R$ (boutique Robux, seul bouton doré : visible mais sobre) · Pets · Missions · Combat (le bouton ⚔️ de l'arène, créé par BattleUi, est rangé dans
-- sa case : même action, même nom « ArenaButton ») · Plus (Bonus et calendrier, Top, réglages). Les autres boutons restent sombres, sans couleur criarde.
local navDefs = {}
for _, r in ipairs(L10.UiStyle.RAIL) do
	navDefs[#navDefs + 1] = { r.key, r.icon, r.word, r.iconKey }
end
local navBar = make("Frame", { Size = UDim2.fromOffset(Layout.NAV_BUTTON, #navDefs * (Layout.NAV_BUTTON + Layout.NAV_GAP) - Layout.NAV_GAP), BackgroundTransparency = 1 }, hudRoot)
-- UI adaptative : grille (colonne au bureau, barre horizontale entre joystick et saut sur téléphone en paysage, 1-2 colonnes sur tablette) réglée par applyLayout
-- d'après Layout.rects (nav.dir / cols / rows / gap) ; les boutons pas encore dévoilés (Visible = false) ne prennent aucune case.
L15.navGrid = make("UIGridLayout", { CellSize = UDim2.fromOffset(Layout.NAV_BUTTON, Layout.NAV_BUTTON), CellPadding = UDim2.fromOffset(Layout.NAV_GAP, Layout.NAV_GAP), FillDirection = Enum.FillDirection.Vertical, FillDirectionMaxCells = #navDefs, SortOrder = Enum.SortOrder.LayoutOrder }, navBar)
local navDots = {}
for i, n in ipairs(navDefs) do
	local gold = n[1] == "robux"
	local b = make(n[1] == "combat" and "Frame" or "TextButton", { Name = "Nav_" .. n[1], LayoutOrder = i, Size = UDim2.fromOffset(52, 52), BackgroundColor3 = gold and COL.yellow or COL.pill, BackgroundTransparency = gold and 0 or 0.1 }, navBar)
	if b:IsA("TextButton") then
		b.Text, b.AutoButtonColor = "", true
		pressFx(b)
	end
	corner(b, L10.UiStyle.RADIUS.card)
	local navStroke = make("UIStroke", { Color = gold and COL.dark or COL.panel, Thickness = 2 }, b)
	-- refonte v4 : bouton du rail en verre sombre (dégradé), liseré doux et filet bas à la couleur de sa catégorie ; survol = liseré net. Robux reste doré.
	local acc = L10.UiStyle.accentOf(n[1])
	if gold then
		L15.grad(b, "primary", L10.UiStyle.COLORS.yellow)
	else
		L15.grad(b, "rail")
		navStroke.Color, navStroke.Thickness, navStroke.Transparency = L15.rgb(L10.UiStyle.mix(L10.UiStyle.COLORS.line, acc, 0.5)), 1.5, 0.45
		local bar = make("Frame", { Name = "NavAccent", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -3), Size = UDim2.fromOffset(18, 3), BackgroundColor3 = L15.rgb(acc), BorderSizePixel = 0, Active = false, ZIndex = 2 }, b)
		corner(bar, 2)
	end
	if b:IsA("TextButton") then
		b.MouseEnter:Connect(function()
			if not UserInputService.TouchEnabled then
				navStroke.Transparency = 0.05
			end
		end)
		b.MouseLeave:Connect(function()
			navStroke.Transparency = gold and 0 or 0.45
		end)
	end
	local navText = gold and COL.dark or COL.text
	if n[1] ~= "combat" then
		local ni = text(b, { Name = "NavIcon", Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 2), Text = n[2], TextSize = 22, TextColor3 = navText, Font = L10.UiStyle.font(Enum, "title") })
		L10.fit(ni, 22, 12)
		L10.iconImage(ni, n[4]) -- retour Studio : icône en image (Config.ICONS), plus d'emoji
		L10.fit(text(b, { Name = "NavWord", Size = UDim2.new(1, -4, 0, 14), Position = UDim2.fromOffset(2, 33), Text = n[3], TextSize = 11, TextColor3 = navText }), 11, 8)
		ni.ChildAdded:Connect(function() -- UI adaptative 2 : l'icône publiée arrive après coup -> icône seule si le mode le demande
			if L15.applyRailLabels then
				L15.applyRailLabels()
			end
		end)
	end
	local dot = make("Frame", { Size = UDim2.fromOffset(13, 13), Position = UDim2.new(1, -14, 0, 1), BackgroundColor3 = COL.red, Visible = false, ZIndex = 5 }, b)
	corner(dot, 7)
	navDots[n[1]] = dot
	if b:IsA("TextButton") then
		b.Activated:Connect(function()
			if L15.rail and L15.rail.longPressed == n[1] then -- UI adaptative 2 : un toucher long montre le nom du bouton, il n'ouvre rien
				L15.rail.longPressed = nil
				return
			end
			if n[1] == "robux" then
				L15.openRobux()
			else
				openPanel(n[1])
			end
		end)
	end
end
navDots.bonus = navDots.more -- Bonus est rangé dans « Plus » : sa pastille s'affiche sur « Plus »
navDots.top = navDots.more
-- UI adaptative 2 : libellés du rail lisibles (>= 12 px réels). UiStyle.railLabelMode : sur téléphone, tablette et petit bureau, le mot passerait sous 12 px
-- (avant : 11 px de conception x 0,85 = 9 px, réduit jusqu'à 7 px) -> ICÔNE SEULE, plus grande ; le mot s'affiche dans une étiquette (UiStyle.railTip, 14 px
-- réels) au toucher long (0,4 s, sans ouvrir le menu), au survol de la souris, à la sélection à la manette et à l'arrivée d'un bouton (dévoilement, un à la
-- fois). Bureau assez grand et console (échelle >= 1,2) : mot sous l'icône comme avant, >= 12 px. Sans icône publiée, le bouton garde son mot.
L15.rail = { mode = "word", need = 11, dir = "v", tipToken = {}, longPressed = nil, pressing = nil, tipHeld = nil }
function L15.railHasIcon(b)
	local ni = b:FindFirstChild("NavIcon", true)
	return ni ~= nil and (ni:FindFirstChild("IconImage") ~= nil or ni.Text ~= "")
end
function L15.applyRailLabels()
	local R = L15.rail
	for _, n in ipairs(navDefs) do
		local b = navBar:FindFirstChild("Nav_" .. n[1])
		local ni, nw = b and b:FindFirstChild("NavIcon", true), b and b:FindFirstChild("NavWord", true)
		if ni and nw then
			local iconOnly = R.mode == "icon" and L15.railHasIcon(b)
			nw.Visible = not iconOnly
			if iconOnly then
				ni.Position, ni.Size = UDim2.fromOffset(7, 7), UDim2.new(1, -14, 1, -14)
			else
				ni.Position, ni.Size = UDim2.fromOffset(0, 2), UDim2.new(1, 0, 0, 30)
				L10.fit(nw, 11, R.mode == "word" and R.need or 8)
			end
		end
	end
end
function L15.hideRailTip(key, after)
	local R = L15.rail
	local b = navBar:FindFirstChild("Nav_" .. key)
	local lbl = b and b:FindFirstChild("RailTip")
	if not lbl then
		return
	end
	local tok = (R.tipToken[key] or 0) + 1
	R.tipToken[key] = tok
	task.delay(math.max(0, after or 0), function()
		if R.tipToken[key] == tok and lbl.Parent then
			lbl.Visible = false
		end
	end)
end
function L15.showRailTip(key, seconds)
	local R = L15.rail
	local b = navBar:FindFirstChild("Nav_" .. key)
	if not (b and b.Visible) then
		return
	end
	local idx, count, word = 0, 0, nil
	for _, n in ipairs(navDefs) do
		local o = navBar:FindFirstChild("Nav_" .. n[1])
		if o and o.Visible then
			count += 1
			if n[1] == key then
				idx, word = count, n[3]
			end
		end
	end
	local tip = L10.UiStyle.railTip(word, R.dir, hudScale.Scale, idx, count)
	local lbl = b:FindFirstChild("RailTip")
	if not lbl then
		lbl = text(b, { Name = "RailTip", BackgroundColor3 = COL.dark, BackgroundTransparency = 0.08, TextColor3 = COL.text, ZIndex = 8, Active = false })
		corner(lbl, 8)
	end
	lbl.AnchorPoint = Vector2.new(tip.anchor[1], tip.anchor[2])
	lbl.Position = UDim2.new(tip.pos[1], tip.pos[2], tip.pos[3], tip.pos[4])
	lbl.Size = UDim2.fromOffset(tip.w, tip.h)
	lbl.TextSize = tip.text
	lbl.Text = word or ""
	lbl.Visible = true
	R.tipToken[key] = (R.tipToken[key] or 0) + 1
	if seconds then
		L15.hideRailTip(key, seconds)
	end
end
function L15.hookRailTip(btn, key)
	local R = L15.rail
	local press = 0
	local function isPress(input)
		local t = input.UserInputType
		return t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1
	end
	btn.InputBegan:Connect(function(input)
		if not isPress(input) then
			return
		end
		press += 1
		local my = press
		R.longPressed, R.pressing = nil, key
		task.delay(L10.UiStyle.RAIL_TIP.hold, function()
			if press == my and R.pressing == key then
				R.longPressed, R.tipHeld = key, key
				L15.showRailTip(key)
			end
		end)
	end)
	btn.InputEnded:Connect(function(input)
		if not isPress(input) then
			return
		end
		press += 1 -- un relâchement avant 0,4 s annule l'étiquette
		if R.pressing == key then
			R.pressing = nil
		end
		if R.tipHeld == key then
			R.tipHeld = nil
			L15.hideRailTip(key, 1.2)
		end
	end)
	btn.MouseEnter:Connect(function()
		if R.mode == "icon" and not UserInputService.TouchEnabled then
			L15.showRailTip(key)
		end
	end)
	btn.MouseLeave:Connect(function()
		if not UserInputService.TouchEnabled then
			L15.hideRailTip(key, 0)
		end
	end)
	btn.SelectionGained:Connect(function()
		L15.showRailTip(key)
	end)
	btn.SelectionLost:Connect(function()
		L15.hideRailTip(key, 0)
	end)
end
for _, n in ipairs(navDefs) do
	local b = navBar:FindFirstChild("Nav_" .. n[1])
	if b and b:IsA("TextButton") then
		L15.hookRailTip(b, n[1])
	end
end
-- UI adaptative : sobriété au départ (UiStyle.revealStage, testé) : au premier lancement, pièces + objectif + « Plus » seulement ; Boutique, Pets,
-- Missions arrivent après la première éclosion ; Combat et Robux à l'étape « combat » du tutoriel (ou tutoriel fini / passé, profil existant,
-- 10 min de session). Chaque arrivée : un petit rebond du bouton et UNE notification (file unique). Les pastilles : 2 au plus, jamais sur un bouton caché.
L15.joinT = os.clock()
L15.reveal = { stage = nil }
function L15.applyReveal()
	local st = state
	local stage = L10.UiStyle.revealStage({ known = st ~= nil, onb = (st and type(st.onb) == "table") and st.onb.index or nil, hatched = st and st.hatched or 0, played = os.clock() - L15.joinT })
	local R = L15.reveal
	if R.stage and stage < R.stage then
		stage = R.stage -- jamais de retour en arrière dans la session (tutoriel rejoué : les boutons déjà là restent)
	end
	if R.stage ~= stage then
		local prev = R.known and R.stage or nil -- avant le premier état serveur : pas de rebond ni de « Nouveau » (joueur existant qui arrive)
		R.stage = stage
		for _, n in ipairs(navDefs) do
			local b = navBar:FindFirstChild("Nav_" .. n[1])
			if b then
				local show = L10.UiStyle.revealVisible(n[1], stage)
				local sc = b:FindFirstChildOfClass("UIScale")
				if show and not b.Visible and prev ~= nil and sc then
					sc.Scale = 0.5
					TweenService:Create(sc, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
				end
				b.Visible = show
			end
		end
		local words = L10.UiStyle.revealNew(prev, stage) -- vide quand prev = nil
		if #words > 0 then
			toast("Nouveau dans le menu : " .. table.concat(words, ", "))
		end
		if L15.applyLayout then
			L15.applyLayout() -- le rail se resserre ou s'agrandit (boutons dévoilés seulement)
		end
		if prev ~= nil and L15.rail.mode == "icon" then -- UI adaptative 2 : icône seule -> le nom de chaque nouveau bouton s'affiche un instant, un à la fois
			local from, to = prev, stage
			task.spawn(function()
				local T = L10.UiStyle.RAIL_TIP
				for _, n in ipairs(navDefs) do
					if L10.UiStyle.revealVisible(n[1], to) and not L10.UiStyle.revealVisible(n[1], from) then
						L15.showRailTip(n[1], T.reveal)
						task.wait(T.reveal + 0.1)
					end
				end
			end)
		end
	end
	R.known = R.known or st ~= nil
	local want, vis = {}, {}
	for _, n in ipairs(navDefs) do
		local d, b = navDots[n[1]], navBar:FindFirstChild("Nav_" .. n[1])
		want[n[1]] = d ~= nil and d.Visible
		vis[n[1]] = b ~= nil and b.Visible
	end
	local shown = L10.UiStyle.dotsShown(want, vis)
	for k, on in pairs(shown) do
		if navDots[k] and navDots[k].Visible ~= on then
			navDots[k].Visible = on
		end
	end
end
L15.applyReveal()
-- Boutique Robux en 1 clic : panneau Boutique ouvert directement sur l'onglet « R$ Robux » (un 2e appui le referme).
function L15.openRobux()
	if panel and panel.name == "shop" and panel.tab == "robux" then
		hidePanel()
		return
	end
	if not (panel and panel.name == "shop") then
		openPanel("shop")
	end
	if panel then
		panel.tab, panel.card = "robux", nil
		RAction:FireServer("shopEv", { k = "view" })
		render()
	end
end
-- Case « Combat » : le bouton de l'arène (BattleUi, ScreenGui BattleGui) y est rangé dès sa création, en gardant son nom, son action et sa pastille de tutoriel.
function L15.dockArena()
	local slot = navBar:FindFirstChild("Nav_combat")
	local pg = player:FindFirstChild("PlayerGui")
	local btn = pg and pg:FindFirstChild("ArenaButton", true)
	if not (slot and btn) or btn.Parent == slot then
		return btn ~= nil
	end
	btn.AnchorPoint, btn.Position, btn.Size = Vector2.new(0, 0), UDim2.fromScale(0, 0), UDim2.fromScale(1, 1)
	btn.BackgroundTransparency, btn.Text = 1, ""
	for _, c in ipairs(btn:GetChildren()) do
		if c:IsA("UIStroke") and c.Name ~= "TutoPulse" then
			c.Enabled = false -- le contour est celui de la case du rail
		end
	end
	btn.Parent = slot
	local ni = text(btn, { Name = "NavIcon", Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 2), Text = "", TextSize = 22 })
	L10.fit(ni, 22, 12)
	L10.iconImage(ni, "ui_epee") -- retour Studio : épée en image (l'emoji ⚔️ s'affichait « ▯ »)
	L10.fit(text(btn, { Name = "NavWord", Size = UDim2.new(1, -4, 0, 14), Position = UDim2.fromOffset(2, 33), Text = "Combat", TextSize = 11 }), 11, 8)
	ni.ChildAdded:Connect(L15.applyRailLabels)
	L15.hookRailTip(btn, "combat") -- UI adaptative 2 : étiquette « Combat » (toucher long, survol, manette)
	L15.applyRailLabels()
	return true
end

-- Carte « objectif en cours » : chapitre de l'histoire, avancement, un appui ouvre Missions > Histoire.
local objCard = make("TextButton", { Size = UDim2.fromOffset(196, 78), BackgroundColor3 = COL.pill, BackgroundTransparency = 0.25, Text = "", AutoButtonColor = false, Visible = false }, hudRoot)
corner(objCard, 14)
local objStroke = make("UIStroke", { Color = COL.panel, Thickness = 2 }, objCard)
local objTitle = text(objCard, { Position = UDim2.fromOffset(8, 3), Size = UDim2.new(1, -16, 0, 17), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 14, TextColor3 = COL.yellow, Text = "", TextTruncate = Enum.TextTruncate.AtEnd })
-- Refonte du début de jeu : le texte ne déborde plus de la carte (il chevauchait la barre de progression) : réduit seul jusqu'à 11 px pour tenir en 2 à 3 lignes.
local objText = text(objCard, { Position = UDim2.fromOffset(8, 22), Size = UDim2.new(1, -16, 0, 36), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextSize = 14, TextColor3 = COL.text, TextWrapped = true, TextScaled = true, Text = "" })
make("UITextSizeConstraint", { MinTextSize = 11, MaxTextSize = 14 }, objText)
local objBarBg = make("Frame", { Position = UDim2.fromOffset(8, 63), Size = UDim2.new(1, -16, 0, 8), BackgroundColor3 = COL.bg }, objCard)
corner(objBarBg, 4)
local objBar = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = COL.green }, objBarBg)
corner(objBar, 4)
objCard.Activated:Connect(function()
	openPanel("quests")
end)
-- Refonte du début de jeu : « Passer › » est À DROITE de la carte (il ne recouvre plus son texte) : zone d'appui 58 x 44, pastille visible « Pill » 54 x 26.
-- UN appui saute l'étape en cours seulement (onbNext, le serveur accepte une demande par seconde) ; « Arrêter » tout le tutoriel est dans le menu Plus.
local skipBtn = make("TextButton", { Name = "SkipHit", AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(1, 4, 0, 0), Size = UDim2.fromOffset(58, 44), BackgroundTransparency = 1, Text = "", Visible = false, ZIndex = 3 }, objCard) -- hauteur 52 sur tactile (44 px réels après l'échelle), réglée par applyLayout
L15.skipBtn = skipBtn
local skipPill = make("TextLabel", { Name = "Pill", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(54, 26), BackgroundColor3 = COL.panel, Text = "Passer ›", Font = FONT, TextSize = 12, TextColor3 = COL.text, Active = false, ZIndex = 4 }, skipBtn)
corner(skipPill, 9)
local refreshObjective
-- lot 24 : pendant une cinématique (visite des lieux), la carte d'objectif est masquée ; elle revient à la fin : la visite s'enchaîne sur le tutoriel
objCard:GetPropertyChangedSignal("Visible"):Connect(function()
	if objCard.Visible and player:GetAttribute("CineActive") == true then
		objCard.Visible = false
	end
end)
player:GetAttributeChangedSignal("CineActive"):Connect(function()
	if player:GetAttribute("CineActive") == true then
		objCard.Visible = false
	elseif refreshObjective then
		pcall(refreshObjective)
	end
end)
local skipArm = { at = -10, index = nil } -- dernier appui (anti double appui : un appui = une étape)
skipBtn.Activated:Connect(function()
	if os.clock() - skipArm.at < 1.2 or not (state and type(state.onb) == "table") then
		return
	end
	if skipArm.index == state.onb.index then
		return -- la demande pour cette étape est déjà partie (attente de l'état serveur)
	end
	skipArm.at, skipArm.index = os.clock(), state.onb.index
	skipPill.Text = "…"
	RAction:FireServer("onbNext") -- le serveur saute l'étape ; la carte change au prochain état reçu
	task.delay(1.5, function()
		skipPill.Text = "Passer ›"
		skipArm.index = nil
	end)
end)
-- Étape courante du tutoriel (nil : terminé, passé ou joueur déjà expérimenté).
local function onboardStep()
	if state and type(state.onb) == "table" and type(state.onb.index) == "number" and type(state.onb.text) == "string" then -- séquence serveur (texte et cible décidés par le serveur)
		local o = state.onb
		local txt = o.text
		if type(o.goal) == "number" and o.goal > 0 and type(o.prog) == "number" then
			txt = txt .. " (" .. math.floor(o.prog) .. "/" .. o.goal .. ")" -- étape « premières pièces » : avancement visible
		end
		return { index = o.index, total = type(o.total) == "number" and o.total or o.index, text = txt, target = o.target, id = o.id }
	end
	-- vague 1 (A3-B1) : UNE seule source de guidage : la séquence serveur (state.onb). L'ancien onboarding en 4 étapes (ONBOARD2 de Config, supprimé le 2026-12-17) n'est plus
	-- appelé : il revenait (« Étape 2/4 : prends l'œuf de bienvenue ») quand le tutoriel était fini ou passé. « Passer » est enregistré côté serveur (onbSkip).
	return nil
end

local objLast = { index = nil } -- dernière étape affichée : une étape franchie fait « rebondir » la carte (retour visuel, un seul message à la fois)
function refreshObjective()
	local ob = onboardStep()
	if objLast.tuto ~= (ob ~= nil) then -- refonte v3 : attribut LOCAL lu par le bandeau de zone (jamais pendant le tutoriel) ; écrit au changement seulement
		objLast.tuto = ob ~= nil
		player:SetAttribute("TutoActive", objLast.tuto)
	end
	if ob then
		objCard.Visible = not panelFrame.Visible
		objTitle.Text = "🎯 Étape " .. ob.index .. "/" .. ob.total
		objText.Text = ob.text
		objStroke.Color = COL.yellow
		skipBtn.Visible = true
		if objLast.index and ob.index > objLast.index then
			objStroke.Color = COL.green
			local sc = objCard:FindFirstChild("StepPop") or make("UIScale", { Name = "StepPop", Scale = 1 }, objCard)
			sc.Scale = 1.12
			TweenService:Create(sc, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
			playSound("claim")
		end
		objLast.index = ob.index
		TweenService:Create(objBar, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(math.clamp((ob.index - 1) / math.max(1, ob.total), 0, 1), 1) }):Play()
		return
	end
	objLast.index = nil
	skipBtn.Visible = false
	local hq = state and henUi and henUi.objective(state) -- énigme de la Mère Poule : « 🐔 La Mère Poule t'appelle » puis « 📜 Berceuse du jour »
	if hq then
		objCard.Visible = not panelFrame.Visible
		objTitle.Text = hq.title
		objText.Text = hq.text
		objStroke.Color = COL.yellow
		TweenService:Create(objBar, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(math.clamp(hq.frac, 0, 1), 1) }):Play()
		return
	end
	local o = state and Config.HUD.objective and Config.objective(state.story)
	objCard.Visible = o ~= nil and o ~= false and not (panelFrame.Visible)
	if not o then
		return
	end
	objTitle.Text = (o.done and "✅ " or "📜 ") .. o.index .. "/" .. o.total .. " · " .. o.title
	objText.Text = o.done and "Terminé ! Touche pour réclamer ta récompense." or (o.text .. " (" .. fmt(o.prog) .. "/" .. fmt(o.goal) .. ")")
	objStroke.Color = o.done and COL.green or COL.panel
	TweenService:Create(objBar, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(o.goal > 0 and o.prog / o.goal or 1, 1) }):Play()
end

-- Offre d'achat « au bon moment » (Config.boostOffer) : carte non bloquante, un appui ouvre les bonus, ✕ la ferme, elle disparaît seule.
local offerCard = text(hudRoot, { Size = UDim2.fromOffset(260, 44), TextSize = 14, TextColor3 = COL.dark, BackgroundColor3 = COL.green, BackgroundTransparency = 0, TextWrapped = true, Text = "", Visible = false })
offerCard.Active = true
corner(offerCard, 12)
L15.offerPad = make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 44) }, offerCard) -- polish : le texte ne passe plus sous le ✕
L10.fit(offerCard, 14, 10)
-- lot 26 (P4-6) : ✕ = zone d'appui 44 x 44 (toute la hauteur de la carte, à droite), pastille visible de 26 px conservée (enfant « Face »)
local offerClose = make("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(44, 44), BackgroundTransparency = 1, Text = "", ZIndex = 3 }, offerCard)
corner(make("TextLabel", { Name = "Face", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(26, 26), BackgroundColor3 = COL.panel, Text = "X", Font = FONT, TextSize = 14, TextColor3 = COL.text, Active = false, ZIndex = 4 }, offerClose), 13) -- retour Studio : « X » texte (« ✕ » s'affichait « ▯ »)
local offerToken, offerShown, offerLast, joinedAt = 0, 0, nil, os.clock()
L15.OFFER_MIN_PLAY, L15.OFFER_MAX = 600, 1 -- refonte v3 : 10 min de jeu avant toute offre spontanée, 1 par session
local function hideOffer()
	offerToken += 1
	offerCard.Visible = false
end
local offerBtn = make("TextButton", { BackgroundTransparency = 1, Size = UDim2.new(1, -44, 1, 0), Text = "", ZIndex = 2 }, offerCard)
L15.offerClose, L15.offerBtn = offerClose, offerBtn -- UI adaptative : ✕ et zone d'appui redimensionnés par applyLayout (44 px réels sur tactile)
local offerMode = "bonus" -- "bonus" (achat de boost) ou "revive" (relance au château)
offerBtn.Activated:Connect(function()
	hideOffer()
	if offerMode == "revive" then
		RAction:FireServer("shopBuy", "Revive") -- lot 16 : le serveur vérifie (défaite récente au Château) avant l'invite
	elseif L15.shopOffer then
		local key = L15.shopOffer.key
		L15.shopOffer = nil
		L15.openCard(key) -- lot 16 : l'offre ouvre la MÊME fiche que le kiosque
	end
end)
-- Relance au château : après une défaite, carte non bloquante « Relancer maintenant » (20 s), seulement si le produit est disponible (ID renseigné).
task.spawn(function()
	while true do
		pcall(function()
			local until_ = player:GetAttribute("ReviveUntil")
			local active = type(until_) == "number" and until_ > os.time() and Config.purchasable(Config.PRODUCTS.Revive)
			if active and not (offerCard.Visible and offerMode == "revive") then
				offerMode = "revive"
				offerToken += 1
				offerCard.Text = "   " .. Config.PRODUCTS.Revive.emoji .. " Relancer maintenant ›"
				offerCard.Visible = true
			elseif not active and offerCard.Visible and offerMode == "revive" then
				hideOffer()
			end
		end)
		task.wait(0.5)
	end
end)
offerClose.Activated:Connect(function()
	if offerMode ~= "revive" and L15.shopOffer then
		L15.shopOffer = nil
		RAction:FireServer("offerClose") -- lot 16 : une offre fermée ne revient pas dans la session
	end
	hideOffer()
end)
-- Écran plein en cours (cinématique, éclosion 3D) : aucun autre message important ne s'ouvre par-dessus.
function L15.overlayBusy()
	if L15.awayCard and L15.awayCard.Visible then
		return true -- UI adaptative : sur tactile, la carte « gains d'absence » occupe la même place que l'offre : l'offre attend
	end
	if player:GetAttribute("CineActive") == true then
		return true
	end
	local pg = player:FindFirstChild("PlayerGui")
	local h3 = pg and pg:FindFirstChild("Hatch3D")
	return h3 ~= nil and h3:IsA("ScreenGui") and h3.Enabled == true
end
-- Lot 16 : carte d'offre envoyée par le serveur (Offers.lua). Petite, sur un bord, ✕ toujours visible, aucun minuteur affiché ; rangée d'elle-même après 45 s
-- ou dès qu'un menu s'ouvre. Un appui ouvre la fiche du kiosque (description, probabilités, ce que l'achat ne fait pas, prix).
function L15.showOffer(o)
	if type(o) ~= "table" or type(o.key) ~= "string" or (offerCard.Visible and offerMode == "revive") then
		return
	end
	-- refonte v3 (§2 Boutique Robux) : aucune offre spontanée avant 10 min de jeu, une seule par session (filtre d'affichage ; le serveur garde ses règles)
	if os.clock() - joinedAt < L15.OFFER_MIN_PLAY or offerShown >= L15.OFFER_MAX then
		return
	end
	offerShown += 1
	offerMode = "bonus"
	L15.shopOffer = o
	offerToken += 1
	local token = offerToken
	local def = Config.PRODUCTS[o.key] or Config.PASSES[o.key]
	offerCard.Text = "   " .. ((def and def.emoji) or "🛒") .. " " .. tostring(o.title or "") .. " ›"
	offerCard.Visible = false
	task.spawn(function()
		-- Refonte du début de jeu : un seul message important à la fois : l'offre attend la fin d'une cinématique ou d'un écran d'éclosion (60 s au plus)
		local w0 = os.clock()
		while token == offerToken and os.clock() - w0 < 60 and L15.overlayBusy() do
			task.wait(0.5)
		end
		if token ~= offerToken then
			return
		end
		offerCard.Visible = not panelFrame.Visible
		local t0 = os.clock()
		while token == offerToken and os.clock() - t0 < 45 do
			if panelFrame.Visible then
				offerCard.Visible = false
			end
			task.wait(0.5)
		end
		if token == offerToken then
			offerCard.Visible = false
			L15.shopOffer = nil
		end
	end)
end
local function tryOffer(ev)
	if true then
		return -- lot 16 : les offres à l'écran sont décidées par le SERVEUR (Offers.lua, carte « panel = offer ») ; l'ancienne offre locale est retirée
	end
	local o = Config.boostOffer(ev, state.passes, os.clock(), offerLast, offerShown, joinedAt)
	if o and not Config.offerVisible(Config.PASSES[o.pass], state.restricted) then
		o = nil -- offre à hasard masquée pour ce joueur (PolicyService)
	end
	if not o then
		return
	end
	offerMode = "bonus"
	offerShown += 1
	offerLast = os.clock()
	offerToken += 1
	local token = offerToken
	local def = Config.PASSES[o.pass]
	offerCard.Text = "   " .. def.emoji .. " " .. o.text .. " ›"
	offerCard.Visible = true
	task.delay(12, function()
		if token == offerToken then
			offerCard.Visible = false
		end
	end)
end

tryOfferLater = tryOffer

hudParts.objective, hudParts.carry, hudParts.banner, hudParts.toasts, hudParts.hint, hudParts.nav, hudParts.offer = objCard, carryLbl, banner, toasts, hint, navBar, offerCard

-- Place tout le HUD selon la taille réelle de l'écran (recalculé quand la fenêtre change : rotation, redimensionnement de Studio).
-- Retour Studio : la taille de référence est la ZONE de l'interface (gui.AbsoluteSize, déjà sous la barre Roblox grâce à CoreUISafeInsets) ; si elle
-- n'a pas été réduite, Layout.topPad décale le haut du HUD de la hauteur de la barre (58 px) : compteurs jamais sous les boutons Roblox.
-- UI adaptative 2 : position réelle des commandes tactiles de Roblox (TouchGui du PlayerModule : ThumbstickFrame / DynamicThumbstickFrame, JumpButton), lue
-- sans attente, en px relatifs au cadre TouchControlFrame ; nil si elles n'existent pas (pas encore créées, clavier). Une mise en page est refaite (0,3 s) quand
-- elles apparaissent ou changent (personnage qui réapparaît, rotation).
function L15.touchSoon()
	if L15.touchPending then
		return
	end
	L15.touchPending = true
	task.delay(0.3, function()
		L15.touchPending = false
		if L15.applyLayout then
			L15.applyLayout()
		end
	end)
end
function L15.hookTouchGui(fr)
	if L15.touchHooked == fr then
		return
	end
	L15.touchHooked = fr
	local function watchJump(c)
		if c.Name == "JumpButton" and c:IsA("GuiObject") then
			c:GetPropertyChangedSignal("Visible"):Connect(L15.touchSoon)
		end
	end
	for _, c in ipairs(fr:GetChildren()) do
		watchJump(c)
	end
	fr.ChildAdded:Connect(function(c)
		watchJump(c)
		L15.touchSoon()
	end)
	fr.ChildRemoved:Connect(L15.touchSoon)
	fr:GetPropertyChangedSignal("AbsoluteSize"):Connect(L15.touchSoon)
end
function L15.touchMeasure()
	local ok, m = pcall(function()
		local pg = player:FindFirstChildOfClass("PlayerGui")
		local tg = pg and pg:FindFirstChild("TouchGui")
		local fr = tg and tg:FindFirstChild("TouchControlFrame")
		if not (fr and fr:IsA("GuiObject")) then
			return nil
		end
		L15.hookTouchGui(fr)
		local fp, fs = fr.AbsolutePosition, fr.AbsoluteSize
		local function rel(o)
			if o and o:IsA("GuiObject") and o.Visible then
				local p, sz = o.AbsolutePosition, o.AbsoluteSize
				return { x = p.X - fp.X, y = p.Y - fp.Y, w = sz.X, h = sz.Y }
			end
			return nil
		end
		local dyn = fr:FindFirstChild("DynamicThumbstickFrame")
		return { fw = fs.X, fh = fs.Y, stick = rel(fr:FindFirstChild("ThumbstickFrame")), dynamic = dyn ~= nil and dyn:IsA("GuiObject") and dyn.Visible, jump = rel(fr:FindFirstChild("JumpButton")) }
	end)
	return ok and m or nil
end
pcall(function()
	player:WaitForChild("PlayerGui").ChildAdded:Connect(function(c)
		if c.Name == "TouchGui" then
			L15.touchSoon()
		end
	end)
end)
local function applyLayout()
	local cam = workspace.CurrentCamera
	local vs = cam and cam.ViewportSize or Vector2.new(900, 520)
	if vs.X < 50 or vs.Y < 50 then
		return
	end
	local okA, aw, ah = pcall(function()
		local a = gui.AbsoluteSize
		return a.X, a.Y
	end)
	local w, h, cut = vs.X, vs.Y, 0
	if okA and type(aw) == "number" and type(ah) == "number" and aw >= 50 and ah >= 50 then
		w, h, cut = aw, ah, vs.Y - ah
	end
	-- UI adaptative : classe d'appareil (téléphone, tablette, bureau, console) et facteur d'échelle CENTRAL (UiStyle.deviceProfile) ; recalculé à chaque
	-- changement de taille (rotation, fenêtre). Le rail ne compte que les boutons déjà dévoilés (sobriété au départ, L15.applyReveal).
	local cls = L10.UiStyle.deviceClass(UserInputService.TouchEnabled, UserInputService.KeyboardEnabled, UserInputService.GamepadEnabled, vs.X, vs.Y)
	-- UI adaptative 2 : coins du joystick et du saut d'après la position RÉELLE des commandes tactiles (TouchGui), repli sur l'estimation (UiStyle.touchReserve)
	L15.device = L10.UiStyle.deviceProfile(cls, w, h, (cls == "phone" or cls == "tablet") and L15.touchMeasure() or nil)
	L15.panelCls = cls
	local pf = L10.UiStyle.screenFrac("panel", w, h, cls) -- UI adaptative 2 : menu <= 70 % x 80 % sur téléphone en paysage (le monde reste visible)
	panelFrame.Size = UDim2.fromScale(pf[1], pf[2])
	local navShown = 0
	for _, c in ipairs(navBar:GetChildren()) do
		if c:IsA("GuiObject") and c.Visible then
			navShown += 1
		end
	end
	local rects, scale, dw, dh, ex = Layout.rects(w, h, math.max(1, navShown), Layout.topPad(cut), L15.device)
	hudScale.Scale = scale
	hudRoot.Size = UDim2.fromOffset(dw, dh)
	if L15.toolsFrame then -- retour Studio : sous la colonne de gauche (plus d'ancrage au milieu de l'écran qui chevauchait l'objectif)
		local tr = ex.tools -- Layout.tools(rects) au bureau ; sur tactile, place calculée par Layout.touchRects
		L15.toolsFrame.Position = UDim2.fromOffset(tr.x, tr.y)
		L15.toolsFrame.Size = UDim2.fromOffset(tr.w, tr.h)
	end
	for name, obj in pairs(hudParts) do
		local r = rects[name]
		if r then
			obj.Position = UDim2.fromOffset(r.x, r.y)
			if name ~= "nav" then
				obj.Size = UDim2.fromOffset(r.w, r.h) -- UI adaptative : tailles du profil (pastilles plus étroites sur téléphone)
			end
		end
	end
	L15.coinsRect = rects.pillCoins
	local nv = rects.nav
	navBar.Size = UDim2.fromOffset(nv.w, nv.h)
	L15.navGrid.CellPadding = UDim2.fromOffset(nv.gap or Layout.NAV_GAP, nv.gap or Layout.NAV_GAP)
	L15.navGrid.FillDirection = nv.dir == "h" and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical
	L15.navGrid.FillDirectionMaxCells = math.max(1, (nv.dir == "h" and nv.cols or nv.rows) or navShown)
	L15.rail.mode, L15.rail.need = L10.UiStyle.railLabelMode(cls, scale)
	L15.rail.dir = nv.dir or "v"
	L15.applyRailLabels()
	-- cibles tactiles : 52 px de conception (44 px réels à l'échelle plancher) pour Passer, la porte et le ✕ de l'offre
	local T = ex.target or 44
	L15.skipBtn.Size = UDim2.fromOffset(58, T)
	L15.offerClose.Size = UDim2.fromOffset(T, T)
	L15.offerBtn.Size = UDim2.new(1, -T, 1, 0)
	L15.offerPad.PaddingRight = UDim.new(0, T)
	if L15.doorBtn then
		L15.doorBtn.Size = UDim2.fromOffset(160, T)
		L15.freshLabel.Position = UDim2.fromOffset(0, T + 6)
	end
	if L15.awayCard then -- carte « gains d'absence » : place libre calculée (en haut au centre, ou à la place du conseil sur tactile)
		L15.awayCard.AnchorPoint = Vector2.zero
		L15.awayCard.Position = UDim2.fromOffset(ex.away.x, ex.away.y)
		L15.awayCard.Size = UDim2.fromOffset(ex.away.w, ex.away.h)
	end
	-- emplacement UNIQUE des messages passagers (notifications et bandeau de zone d'Ambience), en px réels dans le repère de l'interface (attribut LOCAL)
	local m = ex.msg
	player:SetAttribute("UiMsgSlot", Rect.new(m.x * scale, m.y * scale, (m.x + m.w) * scale, (m.y + m.h) * scale))
end
L15.applyLayout = applyLayout
applyLayout()
local function watchViewport()
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(applyLayout)
	end
end
watchViewport()
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyLayout)
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	watchViewport()
	applyLayout()
end)

---------------------------------------------------------------- Réseau
-- Symboles des runes : l'état est propre à chaque joueur, on affiche donc le sien sur les pierres (modification locale uniquement).
local function updateRuneLabels()
	if not state then
		return
	end
	for _, stone in ipairs(CollectionService:GetTagged("RuneStone")) do
		local lbl = stone:FindFirstChild("Label")
		local txt = lbl and lbl:FindFirstChild("Text")
		local idx = stone:GetAttribute("Idx")
		if txt and idx then
			txt.Text = Config.RUNES[state.runes[idx]] or "?"
		end
	end
end

-- Reconstruire le panneau détruit ses boutons : si le joueur vient d'appuyer, on attend que le clic soit terminé.
local renderToken = 0
local function renderSoon()
	local waitTime = 0.6 - (os.clock() - lastPress)
	if waitTime <= 0 then
		render()
		return
	end
	renderToken += 1
	local token = renderToken
	task.delay(waitTime, function()
		if token == renderToken then
			render()
		end
	end)
end

-- Carte « Gains pendant ton absence » (revenu hors ligne mis de côté, à récupérer d'un clic) et indicateur de revenus en pause (joueur inactif).
local awayCard = make("TextButton", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 60), Size = UDim2.fromOffset(300, 44), BackgroundColor3 = COL.green, TextColor3 = COL.dark, Font = FONT, TextSize = 14, TextWrapped = true, Text = "", Visible = false, ZIndex = 20 }, hudRoot)
corner(awayCard, 12)
awayCard.Activated:Connect(function()
	RAction:FireServer("claimAway")
	awayCard.Visible = false
end)
L15.awayCard = awayCard
-- UI adaptative : l'état « inactif » ne prend plus une ligne au centre de l'écran (elle chevauchait l'objectif sur téléphone) : il s'affiche dans la
-- pastille des pièces (« En pause : bouge ! » à la place du revenu, en orange), là où le joueur regarde ses gains.
local idleLabel = text(hudRoot, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 108), Size = UDim2.fromOffset(300, 22), TextSize = 14, TextColor3 = Color3.fromRGB(255, 220, 140), Text = "💤 Inactif : revenus en pause (bouge pour reprendre)", Visible = false })
player:GetAttributeChangedSignal("Idle"):Connect(function()
	idleLabel.Visible = false
	if L15.refreshStats then
		L15.refreshStats()
	end
end)
-- Boutons de base (lot 4) : « Fermer la porte » (durée selon le niveau, recharge 60 s) et « Je suis prêt pour le PvP » (fin de la protection débutant, 🐣) ;
-- compte à rebours de fraîcheur de l'œuf porté (Légendaire+ chez Zed). Le client n'envoie que des intentions : le serveur décide.
local toolsFrame = make("Frame", { Name = "BaseTools", Position = UDim2.fromOffset(10, 270), Size = UDim2.fromOffset(Layout.TOOLS.w, Layout.TOOLS.h), BackgroundTransparency = 1, ZIndex = 20 }, hudRoot) -- porte 0..44, fraîcheur 50..74 ; placé par applyLayout (Layout.tools)
L15.toolsFrame = toolsFrame
applyLayout()
local doorBtn = make("TextButton", { Size = UDim2.fromOffset(160, 44), -- lot 26 (P4-6) : 44 px (était 36)
 BackgroundColor3 = COL.green, TextColor3 = COL.dark, Font = FONT, TextSize = 14, TextWrapped = true, Text = "🔒 Fermer la porte", ZIndex = 20 }, toolsFrame)
corner(doorBtn, 10)
doorBtn.Activated:Connect(function()
	RAction:FireServer("lockDoor")
end)
-- Retour Studio : la bulle verte « Je suis prêt pour le PvP » (proposition de combat permanente) n'est plus sur le HUD : elle est rangée dans « Plus »
-- (ligne « Protection débutant », visible seulement tant que la protection dure). Même remote newbieOff, le serveur décide.
local freshLabel = text(toolsFrame, { Position = UDim2.fromOffset(0, 50), Size = UDim2.fromOffset(160, 24), TextSize = 14, TextColor3 = Color3.fromRGB(160, 220, 255), Text = "", Visible = false })
L15.doorBtn, L15.freshLabel = doorBtn, freshLabel
applyLayout() -- UI adaptative : porte de 52 px de conception sur tactile (44 px réels)
task.spawn(function()
	while true do
		local nowRaw = workspace:GetServerTimeNow()
		local now = type(nowRaw) == "number" and nowRaw or os.time() -- jamais de comparaison table / nombre (Luau refuse)
		local untilT, readyT = player:GetAttribute("DoorUntil") or 0, player:GetAttribute("DoorReady") or 0
		-- vague 1 (A2-E1/E3) : état lisible (texte ET couleur : ouverte / fermée / recharge) ; bouton masqué sous protection débutant (porte inutile),
		-- le bouton PvP prend alors sa place (aucune superposition)
		local newbie = player:GetAttribute("Newbie") == true
		if now < untilT then
			doorBtn.Text = "🔒 Porte FERMÉE : " .. math.ceil(untilT - now) .. " s (aucun vol)"
			doorBtn.BackgroundColor3 = COL.yellow
			doorBtn.TextColor3 = COL.dark
		elseif now < readyT then
			doorBtn.Text = "🔓 Porte ouverte · recharge " .. math.ceil(readyT - now) .. " s"
			doorBtn.BackgroundColor3 = COL.panel
			doorBtn.TextColor3 = COL.text
		else
			doorBtn.Text = "🔓 Fermer la porte"
			doorBtn.BackgroundColor3 = COL.green
			doorBtn.TextColor3 = COL.dark
		end
		doorBtn.Visible = not newbie -- sous protection débutant, la porte est inutile (fin de la protection : menu Plus)

		local fresh = player:GetAttribute("FreshLeft") or 0
		freshLabel.Visible = fresh > 0
		freshLabel.Text = "🧊 Apporte l'œuf : " .. fresh .. " s"
		task.wait(0.25)
	end
end)
RState.OnClientEvent:Connect(function(snap)
	local prevCal = state and state.cal or nil
	local prevUp = state and state.up or nil
	state = snap
	local upMsg = L15.upgradeFeedback(prevUp, snap.up) -- retours Studio 4 : achat d'amélioration confirmé par le serveur -> toast visible
	if upMsg then
		toast(upMsg, nil, 2)
	end
	local claimedDay = L15.CalendarOpenFx.dayClaimed(prevCal, snap.cal) -- 2026-12-16 : jour du calendrier confirmé par le serveur -> ouverture d'œuf
	if claimedDay then
		L15.CalendarOpenFx.play({
			parent = gui, make = make, corner = corner, text = text, tween = TweenService, COL = COL,
			tierColor = function(t)
				return (Config.TIERS[t] or Config.TIERS[1]).color
			end,
		}, L15.CalendarOpenFx.caption(Config, claimedDay))
	end
	if henUi then
		pcall(henUi.onState, snap)
	end
	if type(snap.away) == "number" and snap.away >= 1 then
		awayCard.Text = "💤 Gains pendant ton absence : " .. fmt(snap.away) .. " 🪙\nTouche pour récupérer"
		awayCard.Visible = true
	else
		awayCard.Visible = false
	end
	soundReady = true
	updateRuneLabels()
	if not introChecked then
		introChecked = true
		if snap.story.ch == 0 and snap.hatched == 0 and not Config.cineEnabled("intro") then
			showIntro() -- version texte, seulement si la cinématique d'intro est coupée
		end
	end
	if panel then
		renderSoon()
	end
end)
-- Corbeau chipeur : carte d'alerte de la victime (compte à rebours de 8 s : « Touche l'œuf pour le chasser ») et liste des cibles du voleur.
local ravenCard = text(hudRoot, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 64), Size = UDim2.fromOffset(330, 56), TextWrapped = true, TextSize = 14, TextColor3 = COL.text, BackgroundTransparency = 0.05, BackgroundColor3 = Color3.fromRGB(60, 20, 30), Text = "", Visible = false, ZIndex = 20 })
corner(ravenCard, 15)
make("UIStroke", { Color = COL.red, Thickness = 2 }, ravenCard)
local ravenToken = 0
RRaven.OnClientEvent:Connect(function(kind, data)
	if type(data) ~= "table" then
		return
	end
	if kind == "alert" and type(data.who) == "string" and type(data.tier) == "number" and type(data.secs) == "number" then
		ravenToken += 1
		local token = ravenToken
		local tier = Config.TIERS[data.tier]
		local ends = os.clock() + data.secs
		ravenCard.Visible = true
		task.spawn(function()
			while token == ravenToken and os.clock() < ends do
				ravenCard.Text = "🐦 Le corbeau de " .. string.sub(data.who, 1, 24) .. " vise ton œuf " .. (tier and tier.name or "") .. " !\nTouche l'œuf pour le chasser (" .. math.ceil(ends - os.clock()) .. " s)."
				task.wait(0.2)
			end
			if token == ravenToken then
				ravenCard.Visible = false
			end
		end)
	elseif kind == "end" then
		ravenToken += 1
		ravenCard.Visible = false
	elseif kind == "list" and type(data.targets) == "table" then
		ravenData = data
		if panel and panel.name == "raven" then
			renderSoon()
		end
	end
end)
---------------------------------------------------------------- Lot 15 : PNJ qui interpellent le joueur, série de 7 jours, sac d'œufs, quêtes, événements
-- Le PNJ n'existe QUE chez le joueur interpellé (modèle cloné localement depuis ReplicatedStorage.NpcTemplates, repli procédural) : il apparaît à 25 studs,
-- marche vers le joueur, bulle « ❗ », carte de dialogue. Jamais affiché pendant une cinématique ni en portant un œuf (le serveur ne crée pas d'offre pendant un vol,
-- une poursuite, un duel, au château). Son seul : npc_ping. Réponses : RAction « npcAnswer » { id, action, confirm2 } ; tout est revalidé par le serveur.
do
	local function tierName15(t)
		return Config.TIERS[t] and Config.TIERS[t].name or "?"
	end
	L15.card = make("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -110), Size = UDim2.new(0.94, 0, 0, 156), BackgroundColor3 = COL.bg, BackgroundTransparency = 0.04, Visible = false, ZIndex = 22 }, gui)
	make("UISizeConstraint", { MaxSize = Vector2.new(380, 156) }, L15.card) -- polish : tient sur un écran étroit (était 380 px fixes)
	corner(L15.card, 16)
	make("UIStroke", { Color = COL.yellow, Thickness = 2 }, L15.card)
	L15.title = text(L15.card, { Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 24), TextXAlignment = Enum.TextXAlignment.Left, TextSize = 16, TextColor3 = COL.yellow, Text = "", ZIndex = 23 })
	L15.body = text(L15.card, { Position = UDim2.fromOffset(12, 32), Size = UDim2.new(1, -24, 0, 72), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, TextSize = 14, Font = Enum.Font.Gotham, Text = "", ZIndex = 23 })
	L15.b1 = make("TextButton", { Position = UDim2.new(0, 12, 1, -50), Size = UDim2.new(0.5, -18, 0, 44), Font = FONT, TextSize = 14, Text = "", BackgroundColor3 = COL.green, TextColor3 = COL.dark, ZIndex = 23 }, L15.card)
	L15.b2 = make("TextButton", { Position = UDim2.new(0.5, 6, 1, -50), Size = UDim2.new(0.5, -18, 0, 44), Font = FONT, TextSize = 14, Text = "", BackgroundColor3 = COL.dis, TextColor3 = COL.text, ZIndex = 23 }, L15.card)
	L10.fit(L15.title, 16, 11)
	L10.fit(L15.body, 14, 10) -- polish : « Tu donnes / Tu reçois » d'un échange long ne déborde plus sur les boutons
	for _, b in ipairs({ L15.b1, L15.b2 }) do
		corner(b, 10)
		pressFx(b)
		L10.fit(b, 14, 10)
	end
	-- Modèle du PNJ : Blender (publié par le serveur) ou repli procédural (corps, tête, couleur du personnage).
	local NPC_TINT = { pip = Color3.fromRGB(196, 140, 80), nora = Color3.fromRGB(120, 110, 200), lina = Color3.fromRGB(70, 170, 90), bruno = Color3.fromRGB(150, 90, 60), kai = Color3.fromRGB(235, 235, 240) }
	function L15.buildModel(key)
		local folder = ReplicatedStorage:FindFirstChild("NpcTemplates")
		local tpl = folder and folder:FindFirstChild(key)
		local model
		if tpl then
			local ok, c = pcall(function()
				return tpl:Clone()
			end)
			model = ok and c or nil
		end
		if model then
			local sized = false
			pcall(function()
				local size = model:GetExtentsSize()
				local V = Config.NPC_VIEW
				local th = model:GetAttribute("TargetHeight") -- PNJ v2 (marchand, fermier, enfant) : hauteur propre, jamais la largeur de la charrette de Pip
				local f = (type(th) == "number" and th > 0) and (th / math.max(size.Y, 0.1)) or (key == "pip" and (V.pipWidth / math.max(size.X, size.Z, 0.1)) or (V.height / math.max(size.Y, 0.1)))
				-- audit modèles : de 1/200 à 200 (FBX en centimètres = x 100 : avant, f < 0,05 laissait le PNJ 100 fois trop grand) ; hors bornes ou
				-- arête finale > 30 studs : modèle refusé, PNJ procédural
				if f > 0.005 and f < 200 and math.max(size.X, size.Y, size.Z) * f <= 30 then
					model:ScaleTo(model:GetScale() * f)
					sized = true
				end
				if model:GetAttribute("ModelV2") == true then -- pivot au sol du FBX v2 : recentré sur la boîte (la pose ci-dessous suppose un pivot au centre)
					local box = model:GetBoundingBox()
					model.PrimaryPart = nil
					model.WorldPivot = CFrame.new(box.Position)
				end
			end)
			if not sized then
				pcall(function()
					model:Destroy()
				end)
				model = nil
			end
		end
		if not model then
			model = Instance.new("Model")
			local body = make("Part", { Name = "Body", Size = Vector3.new(2.2, 3.2, 1.4), Color = NPC_TINT[key] or COL.panel, Material = Enum.Material.SmoothPlastic, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false }, model)
			make("Part", { Name = "Head", Shape = Enum.PartType.Ball, Size = Vector3.new(1.8, 1.8, 1.8), Color = Color3.fromRGB(255, 220, 185), Material = Enum.Material.SmoothPlastic, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CFrame = body.CFrame * CFrame.new(0, 2.5, 0) }, model)
			model.PrimaryPart = body
		end
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, false, false
			end
		end
		model.Name = "Npc_" .. key
		return model
	end
	local function groundAt(x, z)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { player.Character, L15.model }
		local hit = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), params)
		return hit and hit.Position.Y or 0
	end
	function L15.removeModel(walkAway)
		local m = L15.model
		L15.model = nil
		if not m then
			return
		end
		if walkAway then
			pcall(function()
				local cf = m:GetPivot()
				local v = Instance.new("NumberValue")
				v.Changed:Connect(function(a)
					pcall(function()
						m:PivotTo(cf * CFrame.new(0, 0, a * 14))
					end)
				end)
				TweenService:Create(v, TweenInfo.new(2, Enum.EasingStyle.Linear), { Value = 1 }):Play()
				Debris:AddItem(v, 3)
			end)
			Debris:AddItem(m, 2.2)
		else
			m:Destroy()
		end
	end
	-- Pose le PNJ au point d'apparition décidé par le serveur, le fait marcher jusqu'à quelques studs du joueur, bulle « ❗ » au-dessus.
	function L15.spawnModel(o)
		L15.removeModel(false)
		local ok, m = pcall(L15.buildModel, tostring(o.model))
		if not ok or not m then
			return
		end
		local size = Vector3.new(2, 6, 2)
		pcall(function()
			size = m:GetExtentsSize()
		end)
		local y = groundAt(o.x, o.z) + size.Y / 2
		m:PivotTo(CFrame.new(o.x, y, o.z))
		local anchor = m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)
		if anchor then
			local bb = make("BillboardGui", { Name = "NpcBubble", Size = UDim2.fromOffset(140, 64), StudsOffsetWorldSpace = Vector3.new(0, size.Y / 2 + 1.5, 0), AlwaysOnTop = true, MaxDistance = 90 }, anchor)
			text(bb, { Size = UDim2.new(1, 0, 0, 40), TextSize = 32, Text = "❗", TextStrokeTransparency = 0.2, TextColor3 = COL.yellow })
			text(bb, { Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 0, 20), TextSize = 13, Text = tostring(o.name or ""), TextStrokeTransparency = 0.3 })
		end
		m.Parent = workspace
		L15.model = m
		-- marche d'approche (s'arrête à NPC_VIEW.stopAt studs du joueur, tourné vers lui)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			local from = Vector3.new(o.x, y, o.z)
			local to3 = Vector3.new(root.Position.X, y, root.Position.Z)
			local dir = to3 - from
			if dir.Magnitude > Config.NPC_VIEW.stopAt + 0.5 then
				local goal = from + dir.Unit * (dir.Magnitude - Config.NPC_VIEW.stopAt)
				local v = Instance.new("NumberValue")
				v.Changed:Connect(function(a)
					if L15.model == m then
						pcall(function()
							local p = from:Lerp(goal, a)
							m:PivotTo(CFrame.lookAt(p, Vector3.new(to3.X, p.Y, to3.Z)))
						end)
					end
				end)
				TweenService:Create(v, TweenInfo.new(Config.NPC_VIEW.walkSeconds, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Value = 1 }):Play()
				Debris:AddItem(v, Config.NPC_VIEW.walkSeconds + 1)
			end
		end
	end
	local function viewLine(list)
		local bits = {}
		for _, e in ipairs(list or {}) do
			if e.kind == "coins" then
				bits[#bits + 1] = "🪙 " .. fmt(tonumber(e.amount) or 0)
			elseif e.kind == "egg" then
				bits[#bits + 1] = "🥚 Œuf " .. tostring(e.name)
			elseif e.kind == "pet" then
				bits[#bits + 1] = tostring(e.name) .. " (" .. tierName15(e.tier) .. ((type(e.odds) == "string" and e.odds ~= "") and (", " .. e.odds) or "") .. ")"
			end
		end
		return #bits > 0 and table.concat(bits, " + ") or "rien"
	end
	local function setButtons(t1, t2)
		L15.b1.Text, L15.b2.Text = t1 or "", t2 or ""
		L15.b1.Visible, L15.b2.Visible = t1 ~= nil, t2 ~= nil
	end
	function L15.show(stage)
		local o = L15.offer
		if not o then
			L15.card.Visible = false
			return
		end
		L15.stage = stage
		-- thème icônes : PNG du PNJ (pip, bruno, lina, garde) à gauche du titre ; l'emoji reste le repli
		local npcKey = L10.IconKeys.NPC[o.npc or ""]
		local npcUrl = npcKey and L10.iconUrl(npcKey) or nil
		L15.title.Text = (npcUrl and "" or (tostring(o.emoji or "") .. " ")) .. tostring(o.name or "")
		local titlePad = L15.title:FindFirstChildOfClass("UIPadding") or make("UIPadding", {}, L15.title)
		titlePad.PaddingLeft = UDim.new(0, npcUrl and 36 or 0)
		local npcIcon = L15.title:FindFirstChild("NpcIcon") or make("ImageLabel", { Name = "NpcIcon", BackgroundTransparency = 1, Size = UDim2.fromOffset(30, 30), Position = UDim2.new(0, 0, 0.5, -15) }, L15.title)
		npcIcon.Image = npcUrl or ""
		npcIcon.Visible = npcUrl ~= nil
		local btn = type(o.buttons) == "table" and o.buttons or { "Voir l'offre", "Pas maintenant" }
		if stage == "approach" then
			L15.body.Text = tostring(o.approach or "")
			setButtons(tostring(btn[1]), tostring(btn[2]))
		elseif stage == "offer" then
			if o.kind == "trade" then
				L15.body.Text = tostring(o.text or "") .. "\nTu donnes : " .. viewLine(o.view and o.view.give) .. "\nTu reçois : " .. viewLine(o.view and o.view.get)
				setButtons("Accepter", "Pas maintenant")
			else
				L15.body.Text = tostring(o.text or "") .. "\nRien n'est perdu en cas de défaite."
				setButtons("Combattre !", "Pas maintenant")
			end
		elseif stage == "confirm2" then
			L15.body.Text = "⚠️ Tu donnes un pet Épique ou plus rare. Confirmer l'échange ?\nTu donnes : " .. viewLine(o.view and o.view.give)
			setButtons("Oui, échanger", "Annuler")
		end
		L15.card.Visible = true
	end
	local function busyNow()
		local cam = workspace.CurrentCamera
		return (cam and cam.CameraType == Enum.CameraType.Scriptable) or (state ~= nil and (state.carry or 0) > 0) or panelFrame.Visible or (L15.battleUi ~= nil and L15.battleUi.panel ~= nil and L15.battleUi.panel.Visible == true) -- retour Studio : la carte attend la fermeture du sélecteur d'équipe ; polish : la carte du PNJ attend la fermeture du menu (plus de superposition)
	end
	L15.b1.Activated:Connect(function()
		local o = L15.offer
		if not o then
			return
		end
		if L15.stage == "approach" then
			L15.show("offer")
		elseif L15.stage == "offer" then
			RAction:FireServer("npcAnswer", { id = o.id, action = "accept", confirm2 = false })
		elseif L15.stage == "confirm2" then
			RAction:FireServer("npcAnswer", { id = o.id, action = "accept", confirm2 = true })
		end
	end)
	L15.b2.Activated:Connect(function()
		local o = L15.offer
		if not o then
			return
		end
		if L15.stage == "confirm2" then
			L15.show("offer")
			return
		end
		RAction:FireServer("npcAnswer", { id = o.id, action = "decline" })
	end)
	local function closeOffer(walkAway)
		L15.token = L15.token + 1
		L15.offer = nil
		L15.card.Visible = false
		L15.removeModel(walkAway)
	end
	L15.RNpc.OnClientEvent:Connect(function(m)
		if type(m) ~= "table" then
			return
		end
		if m.k == "offer" and type(m.id) == "string" and type(m.x) == "number" and type(m.z) == "number" then
			closeOffer(false)
			L15.offer = m
			L15.token = L15.token + 1
			local token = L15.token
			local ends = os.clock() + (tonumber(m.seconds) or 60)
			task.spawn(function()
				local shown = false
				while token == L15.token and os.clock() < ends do
					if busyNow() then
						L15.card.Visible = false
					elseif not shown then
						shown = true
						pcall(L15.spawnModel, m)
						playSound("npc_ping")
						L15.show("approach")
					elseif not L15.card.Visible and L15.offer == m then
						L15.card.Visible = true
					end
					task.wait(0.3)
				end
				if token == L15.token then
					closeOffer(true) -- 60 s sans réponse : le PNJ repart (le serveur retire l'offre de son côté)
				end
			end)
		elseif m.k == "needTeam" and type(m.id) == "string" then -- retour Studio : combat de PNJ sans équipe -> le sélecteur d'équipe s'ouvre (la carte se cache)
			if L15.battleUi and L15.battleUi.openTeam and L15.battleUi.openTeam({ id = m.id, foe = m.foe }) then
				L15.card.Visible = false
			end
		elseif m.k == "confirm2" and L15.offer and L15.offer.id == m.id then
			L15.show("confirm2")
		elseif m.k == "fight" or m.k == "clear" then
			closeOffer(m.k == "fight")
		elseif m.k == "said" and type(m.text) == "string" then
			local o = L15.offer
			local title = (o and (tostring(o.emoji or "") .. " " .. tostring(o.name or ""))) or "💬"
			toast(title .. " : " .. string.sub(m.text, 1, 220))
			if o and not m.ok then
				return -- refus (pièces, place, offre changée) : la carte reste, le joueur peut répondre autrement
			end
			closeOffer(true)
		end
	end)

	-- Panneau « Bonus » : série de 7 jours (réclamation par bouton, grâce, sauvetage), sac d'œufs, quête bonus, quêtes de la semaine, événements, rotation.
	local function dayText(dd)
		if type(dd) ~= "table" then
			return ""
		end
		local bits = {}
		for _, t in ipairs(dd.eggs or {}) do
			bits[#bits + 1] = "🥚 " .. tierName15(t)
		end
		if (dd.coins or 0) > 0 then
			bits[#bits + 1] = "🪙 " .. fmt(dd.coins)
		end
		if dd.luck then
			bits[#bits + 1] = "🧪 chance " .. dd.luck .. " min"
		end
		if dd.boost then
			bits[#bits + 1] = "📜 XP x2 " .. dd.boost .. " min"
		end
		if (dd.fragments or 0) > 0 then
			bits[#bits + 1] = "🧩 fragment"
		end
		return table.concat(bits, " · ") .. (dd.mythic and " (4ᵉ semaine : Mythique !)" or "")
	end
	function L15.claimable(st)
		local v = type(st) == "table" and st.l15
		if type(v) ~= "table" then
			return false
		end
		local b, w = v.bonus, v.weekly
		return (b.unlocked and not b.claimed and b.prog >= b.goal) or (w.done >= 5 and not w.c5) or (w.done >= 7 and not w.c7)
	end
	function L15.renderBonus()
		local v = state and state.l15
		if type(v) ~= "table" then
			addNote("🔥 Série de 7 jours : chargement…")
			return
		end
		local st = v.streak
		local claim = function()
			RAction:FireServer("daily")
		end
		local desc, btn, col, onClick = dayText(v.days[st.day]), "Réclamer", COL.green, claim
		if st.state == "done" then
			desc, btn, col, onClick = "Reviens demain pour le jour " .. st.day .. " : " .. dayText(v.days[st.day]), "Pris", COL.dis, nil
		elseif st.state == "grace" then
			desc = "Un jour manqué : ton jour de grâce gratuit de la semaine est utilisé, ta série continue ! " .. desc
		elseif st.state == "reset" then
			desc = "3 jours manqués ou plus : la série repart du jour 1. " .. dayText(v.days[1])
		elseif st.state == "rescue" then
			desc, btn, col, onClick = "Ta série de " .. tostring(st.lost or st.streak) .. " jours va se perdre ! Sauve-la ci-dessous.", "À sauver", COL.red, nil
		end
		addRow({ icon = "🔥", title = "Série de 7 jours · jour " .. st.day .. "/7" .. ((st.streak or 0) > 0 and (" · " .. st.streak .. " jour(s) de suite") or ""), desc = desc, btn = btn, btnColor = col, btnText = st.state == "rescue" and COL.text or nil, onClick = onClick })
		if st.state == "rescue" then
			addRow({ icon = "🎯", title = "Sauver gratuitement", desc = "Termine les 3 missions du jour (" .. tostring(v.questsDone) .. "/3).", btn = st.canQuest and "Sauver" or "En cours", btnColor = st.canQuest and COL.green or COL.dis, onClick = st.canQuest and function()
				RAction:FireServer("daily", { how = "quest" })
			end or nil })
			local def = Config.PRODUCTS.StreakRestore
			if st.canProduct and def and Config.purchasable(def) then
				addRow({ icon = def.emoji, title = def.name .. " : " .. def.robux .. " R$", desc = def.desc, btn = "Acheter", btnColor = COL.green, onClick = function()
					RAction:FireServer("shopBuy", "StreakRestore") -- lot 16 : le serveur vérifie avant l'invite
				end })
			end
			addRow({ icon = "1️⃣", title = "Repartir du jour 1", desc = "Abandonner la série et réclamer le jour 1 : " .. dayText(v.days[1]), btn = "Repartir", btnColor = COL.yellow, onClick = function()
				RAction:FireServer("daily", { how = "reset" })
			end })
		end
		local lines = {}
		for i, dd in ipairs(v.days) do
			lines[#lines + 1] = (i == st.day and "▶ " or "") .. "J" .. i .. " " .. dayText(dd)
		end
		addNote("🔥 " .. table.concat(lines, "\n") .. "\n1 jour de grâce gratuit par semaine" .. (st.graceFree and " (disponible)" or " (déjà utilisé)") .. ". Base pleine : les œufs vont dans ton sac.")
		addRow({ icon = "🎒", title = "Sac d'œufs : " .. v.bag .. "/" .. v.bagMax, desc = "Les œufs reçus quand ta base est pleine t'attendent ici : jamais perdus.", btn = v.bag > 0 and "Poser" or "Vide", btnColor = v.bag > 0 and COL.green or COL.dis, onClick = v.bag > 0 and function()
			RAction:FireServer("bagPlace")
		end or nil })
		local b = v.bonus
		local bReady = b.unlocked and not b.claimed and b.prog >= b.goal
		addRow({ icon = "⭐", title = "Quête bonus : " .. tostring(b.text), desc = (b.unlocked and (b.prog .. "/" .. b.goal) or ("Termine d'abord les 3 missions du jour (" .. tostring(v.questsDone) .. "/3)")) .. " · Œuf " .. tierName15(b.egg), btn = b.claimed and "Pris" or (bReady and "Réclamer" or "En cours"), btnColor = bReady and COL.green or COL.dis, onClick = bReady and function()
			RAction:FireServer("bonusClaim")
		end or nil })
		local w = v.weekly
		addNote("📆 Quêtes de la semaine : " .. w.done .. "/7 terminées (lundi UTC = nouvelle semaine).")
		for _, th in ipairs(w.themes) do
			addRow({ icon = th.prog >= th.goal and "✅" or "📆", title = tostring(th.text), desc = th.prog .. "/" .. th.goal })
		end
		for _, rw in ipairs(Config.QUESTS.weekly.rewards) do
			local got = (rw.need == 5 and w.c5) or (rw.need == 7 and w.c7)
			local ready = not got and w.done >= rw.need
			addRow({ icon = "🎁", title = rw.need .. "/7 : Œuf " .. rw.egg .. ((rw.seasonXp or 0) > 0 and (" + " .. rw.seasonXp .. " XP de saison") or ""), desc = got and "Réclamée cette semaine." or (w.done .. "/" .. rw.need), btn = got and "Pris" or (ready and "Réclamer" or "En cours"), btnColor = ready and COL.green or COL.dis, onClick = ready and function()
				RAction:FireServer("weeklyClaim", rw.need)
			end or nil })
		end
		local ev = v.ev
		if ev.weekend then
			addNote("🍀 Week-end chanceux : +" .. Config.TIMED_EVENTS.weekend.upgradePoints .. " points d'amélioration pour tous.")
		end
		addNote("💰 Heure dorée tous les jours de " .. Config.TIMED_EVENTS.goldenHour.fromHour .. " h à " .. Config.TIMED_EVENTS.goldenHour.toHour .. " h (UTC) : revenus x2" .. (ev.golden and " · EN COURS !" or "."))
		if ev.limited then
			local can = ev.exclusiveLive and ev.plumes >= ev.cost and ev.got < ev.max
			addRow({ icon = "🪶", title = tostring(ev.limited) .. " : " .. ev.plumes .. " plumes", desc = "Œuf Exclusif = " .. ev.cost .. " plumes (" .. ev.got .. "/" .. ev.max .. " cet événement). Plumes : missions du jour, victoires PvE, connexion.", btn = ev.exclusiveLive and (can and "Échanger" or "Plumes") or "Bientôt", btnColor = can and COL.green or COL.dis, onClick = can and function()
				RAction:FireServer("plumeBuy")
			end or nil })
		end
		if type(v.rot) == "table" then
			addNote("🗓 Cette semaine : espèce vedette « " .. tostring(v.rot.featured) .. " » (chance x2 dans son œuf) · type en forme : " .. tostring(v.rot.type) .. " (+20 % d'attaque en PvE).")
		end
	end
end
RNotify.OnClientEvent:Connect(function(msg, sfx, iconKey)
	if type(msg) == "string" and msg ~= "" then
		toast(msg, type(iconKey) == "string" and iconKey or nil)
	end
	if sfx == "fanfare" or sfx == "levelup" then -- victoire du château ou montée de niveau de la maison : pluie d'étincelles autour du joueur
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			pcall(playVfxAt, { "etincelles", "onde_de_choc" }, 5, root.CFrame * CFrame.new(0, -2.6, 0))
		end
	end
	if sfx then
		playSound(sfx)
	end
end)
-- Écran de tirage « machine à sous » (rareté / taille / mutation) avant la révélation. Un tirage banal ou un appareil tactile utilise les durées courtes ;
-- un deuxième tirage reçu pendant l'animation termine aussitôt le précédent (jamais deux écrans empilés). Désactivable : Config.REVEAL.slot.enabled.
local slotActive = nil
local function hatchPop(info)
	local def = Config.PETS[info.p]
	if def and L10.quick(def.tier) then -- éclosion 3D : sous le plancher d'animation, révélation rapide (ni machine à sous ni scène)
		return revealCard(info, false)
	end
	if not (Config.REVEAL.Enabled and Config.REVEAL.slot.enabled and def and Config.SIZES[info.s] and Config.MUTS[info.m]) then
		return revealPop(info)
	end
	if Config.HATCH_3D and Config.HATCH_3D.Enabled == true and not L10.h3dOff then -- retour Studio : la scène 3D montre le pet tout de suite (plus de machine à sous avant)
		return revealPop(info)
	end
	if slotActive then
		pcall(slotActive) -- termine l'écran précédent (révèle son pet), puis enchaîne
		slotActive = nil
	end
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local oneIn = type(info.oneIn) == "number" and info.oneIn > 0 and info.oneIn or nil
	local st = Reveal.style(Config, def.tier, oneIn, false)
	local fast = touch or Config.REVEAL.forceReduced or (not Config.tierAtLeast(def.tier, "shine") and info.s == 2 and info.m == 1)
	local plan = Reveal.slotPlan(Config, def.tier, info.s, info.m, fast)
	plan.phoenix = def.tier >= Config.REVEAL.slot.phoenixFromTier
	local done = false
	local function go()
		if done then
			return
		end
		done = true
		slotActive = nil
		revealPop(info)
	end
	slotActive = go
	local box = SlotFx.play(gui, plan, Config.REVEAL.slot.cell, { secret = st.secret, reduced = touch, onDone = go, slotPos = Reveal.slotPos, onStop = function(k)
		playSound(k == 3 and "coin" or "click")
	end })
	if not box then
		go()
	end
end
-- Cinématique de départ en cours (attribut local CineActive) : l'écran d'éclosion attend la fin de la visite (au plus 90 s), il ne se joue plus pendant.
RHatch.OnClientEvent:Connect(function(...)
	local args = table.pack(...)
	if player:GetAttribute("CineActive") ~= true then
		hatchPop(table.unpack(args, 1, args.n))
		return
	end
	task.spawn(function()
		local t0 = os.clock()
		while player:GetAttribute("CineActive") == true and os.clock() - t0 < 90 do
			task.wait(0.25)
		end
		hatchPop(table.unpack(args, 1, args.n))
	end)
end)
RTop.OnClientEvent:Connect(function(list)
	topData = list
	if panel and panel.name == "top" then
		renderSoon()
	end
end)
-- Lot 8B : kiosque central. Le serveur a déjà validé la distance et l'action ; ici : ouvrir le panneau existant (boutique, calendrier) ou une carte de texte.
RKiosk.OnClientEvent:Connect(function(p)
	if type(p) ~= "table" or not state then
		return
	end
	if p.panel == "shop" then
		if not (panel and panel.name == "shop") then
			openPanel("shop")
		end
		if panel and type(p.tab) == "string" then -- lot 16 : vendeur PNJ -> onglet de SA catégorie (« pass » = passe de combat)
			if p.tab == "pass" then
				panel.tab = "pass"
				RAction:FireServer("seasonView")
			else
				panel.tab, panel.cat, panel.card = "robux", p.tab, nil
				RAction:FireServer("shopEv", { k = "view" })
			end
			render()
		end
	elseif p.panel == "eggChoice" and type(p.key) == "string" then
		L15.openCard(p.key) -- lot 18 : achat d'un œuf garanti sans créature choisie : ouvre l'écran de choix
	elseif p.panel == "season" then
		L15.season, L15.recap = type(p.view) == "table" and p.view or nil, type(p.recap) == "table" and p.recap or nil
		if panel and panel.name == "shop" and panel.tab == "pass" then
			renderSoon()
		end
	elseif p.panel == "offer" then
		L15.showOffer(p.offer)
	elseif p.panel == "calendar" then
		if not (panel and panel.name == "bonus") then
			openPanel("bonus")
		end
		if panel and panel.tab ~= "cal" then
			setTab("cal") -- la réclamation passe par l'action existante calClaim (RAction), validée par le serveur
		end
	elseif p.panel == "odds" or p.panel == "ranking" then
		local info = { rows = {} }
		if p.panel == "odds" then
			info.title = "🎲 Probabilités et prix"
			table.insert(info.rows, "Chances de base de chaque rareté (table standard), puis prix des œufs. Les mêmes pour tous les joueurs. Les œufs vendus en R$ sont garantis : la créature est choisie avant l'achat.")
			for _, line in ipairs(type(p.lines) == "table" and p.lines or {}) do
				if type(line) == "string" then
					table.insert(info.rows, "• " .. line)
				end
			end
		else
			info.title = "🏆 Classement de la saison"
			local left = type(p.secondsLeft) == "number" and p.secondsLeft or 0
			table.insert(info.rows, "Saison " .. tostring(p.season or "?") .. " de l'Arène · fin dans " .. Config.fmtTime(left))
			local entries = type(p.entries) == "table" and p.entries or {}
			if #entries == 0 then
				table.insert(info.rows, "Aucun classement pour l'instant : sois le premier à combattre dans l'Arène !")
			end
			for i, e in ipairs(entries) do
				if type(e) == "table" then
					table.insert(info.rows, { icon = i == 1 and "🥇" or i == 2 and "🥈" or i == 3 and "🥉" or tostring(i), title = tostring(e.name or "?"), desc = "🏆 " .. fmt(tonumber(e.trophies) or 0) .. " trophées" })
				end
			end
			local mine = p.mine
			if type(mine) == "table" then
				table.insert(info.rows, { icon = "⭐", title = "Toi", desc = "🏆 " .. fmt(tonumber(mine.trophies) or 0) .. " trophées · " .. fmt(tonumber(mine.wins) or 0) .. " V / " .. fmt(tonumber(mine.losses) or 0) .. " D", color = COL.yellow })
			end
		end
		playSound("menu")
		panel = { name = "kiosk", tab = "", confirm = false, info = info }
		showPanel()
		render()
	end
end)

local shownCoins = coins()
local function refreshStats()
	if not Config.animEnabled("uiFx") then
		shownCoins = coins()
	end
	coinsBig.Text = fmt(shownCoins)
	coinsSmall.Text = "+" .. fmt(player:GetAttribute("Income") or 0) .. "/s"
	if player:GetAttribute("Idle") == true then
		coinsSmall.Text = "En pause : bouge !" -- UI adaptative : remplace la ligne « Inactif » du centre de l'écran
	end
	coinsSmall.TextColor3 = player:GetAttribute("Idle") == true and Color3.fromRGB(255, 190, 110) or COL.green -- menus v4 : gain par seconde en vert sous la valeur (écusson)
	for b, cost in pairs(costBtns) do
		if b.Parent then
			paintCost(b, cost)
		else
			costBtns[b] = nil
		end
	end
end
local lastCoins = nil
player:GetAttributeChangedSignal("Coins"):Connect(function()
	local c = coins()
	local delta = lastCoins and (c - lastCoins) or 0
	lastCoins = c
	if delta > math.max((player:GetAttribute("Income") or 0) * 2.5, 8) then
		coinsScale.Scale = 1.18
		TweenService:Create(coinsScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		-- UI adaptative : « +N » accroché au coin droit de l'écusson des pièces
		local cr = L15.coinsRect or { x = 8, y = 8, w = 196 }
		local fx, fy = cr.x + cr.w - 84, cr.y + 2
		local f = text(hudRoot, { Position = UDim2.fromOffset(fx, fy), Size = UDim2.fromOffset(80, 24), TextXAlignment = Enum.TextXAlignment.Right, TextSize = 18, TextColor3 = COL.green, Text = "+" .. fmt(delta), TextStrokeTransparency = 0.3, ZIndex = 6 })
		TweenService:Create(f, TweenInfo.new(1.1), { Position = UDim2.fromOffset(fx, fy - 10), TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		Debris:AddItem(f, 1.2)
	end
end)
for _, a in ipairs({ "Coins", "Income" }) do
	player:GetAttributeChangedSignal(a):Connect(refreshStats)
end
refreshStats()
L15.refreshStats = refreshStats -- UI adaptative : rappelé quand l'état « inactif » change
-- Compteur de pièces qui défile vers sa valeur (Easing.rollTo, approche exponentielle) au lieu de sauter.
task.spawn(function()
	while true do
		if Config.animEnabled("uiFx") then
			local target = coins()
			if shownCoins ~= target then
				shownCoins = Easing.rollTo(shownCoins, target, 1 / 30)
				coinsBig.Text = fmt(shownCoins)
			end
		end
		task.wait(1 / 30)
	end
end)

task.spawn(function() -- promesse d'accueil dès que l'état est reçu (une fois)
	repeat
		task.wait(0.2)
	until state
	pcall(showPromise)
end)

task.spawn(function()
	repeat
		RAction:FireServer("sync")
		task.wait(1.5)
	until state
end)

---------------------------------------------------------------- Bannière d'événement, compteur de sac, conseils
task.spawn(function()
	while true do
		local key = workspace:GetAttribute("EventKey")
		local ends = workspace:GetAttribute("EventEnds")
		banner.Visible = false
		if key and ends then
			for _, e in ipairs(Config.EVENTS) do
				if e.key == key then
					banner.Text = e.emoji .. " " .. e.name .. " · " .. e.desc .. " · " .. Config.fmtTime(math.max(0, ends - os.time())) -- polish : « 4m05 » (format du jeu) au lieu de « 245s »
					banner.Visible = true
				end
			end
		end
		if state then
			local claimable = state.story.prog >= (Config.STORY[state.story.ch + 1] and Config.STORY[state.story.ch + 1].goal or math.huge)
			for _, q in ipairs(state.quests) do
				if q.prog >= q.goal and not q.claimed then
					claimable = true
				end
			end
			navDots.quests.Visible = claimable or (type(state.hen) == "table" and state.hen.alert == true)
			navDots.bonus.Visible = state.dailyReady or (type(state.cal) == "table" and state.cal.canToday == true) or (L15.claimable ~= nil and L15.claimable(state)) -- lot 15 : quête bonus ou de la semaine à réclamer
			local achReady = false
			for _, a in ipairs(Config.ACHIEVEMENTS) do
				local tier = state.ach[a.id] or 0
				if tier < #a.goals and (state.stats[a.stat] or 0) >= a.goals[tier + 1] then
					achReady = true
				end
			end
			navDots.dex.Visible = achReady
			L15.applyReveal() -- UI adaptative : dévoilement progressif du rail et 2 pastilles au plus
			updateRuneLabels()
			carryLbl.Visible = state.carry > 0
			carryLbl.Text = "🥚 " .. state.carry .. "/" .. state.carryCap
			-- Tutoriel unifié : UNE seule source de guidage (la carte d'objectif alimentée par state.onb). Les anciens conseils isolés (Config.nextHint) et la chaîne
			-- Config.TUTORIAL ne s'affichent plus : leurs consignes (chiper, éclosion, Collection, maison, économie) sont des étapes de Onboarding.STEPS.
			local msg = nil
			hint.Visible = msg ~= nil and not panelFrame.Visible and not offerCard.Visible
			local ms = math.floor(state.hatched / 25)
			if ms > (lastMilestone or ms) then
				tryOffer("milestone")
			end
			lastMilestone = ms
			if L15.calCountdown and L15.calCountdown.Parent and panel and panel.name == "bonus" and panel.tab == "cal" then -- calendrier : compte à rebours vivant (heure du serveur)
				L15.calCountdown.Text = "Nouveau jour dans " .. L15.Agenda.countdown(L15.CalendarView.secondsToNextDay(workspace:GetServerTimeNow()))
			end
			L15.agendaT = (L15.agendaT or 0) + 0.5
			if L15.agendaT >= 20 then -- agenda ouvert : les comptes à rebours sont recalculés toutes les 20 s
				L15.agendaT = 0
				if panel and panel.name == "bonus" and panel.tab == "agenda" then
					renderSoon()
				end
			end
			refreshObjective()
			hint.Text = msg or ""
		end
		task.wait(0.5)
	end
end)

---------------------------------------------------------------- Prompts de vol : durée selon ton niveau, cachés pour ton propre œuf
-- (propriétés modifiées côté client uniquement : elles ne se répliquent pas au serveur)
task.spawn(function()
	while true do
		local lvl = state and state.up.fing or 0
		local best = state and Heist.bestTier(Config, state.dex) or 0 -- mission vol/gardiens : verrou de rareté des nids (affichage seulement, le serveur décide)
		-- audit perf (#15) : une propriété n'est écrite que si sa valeur change (chaque écriture d'une propriété d'invite redessine l'invite)
		for _, pr in ipairs(CollectionService:GetTagged("StealPrompt")) do
			local hold = Config.stealTime(lvl, pr:GetAttribute("Terr")) -- temps de base du territoire (le serveur mesure lui-même)
			if pr.HoldDuration ~= hold then
				pr.HoldDuration = hold
			end
			local rival = pr:GetAttribute("Rival")
			local open = rival == nil or (state ~= nil and Config.zoneUnlocked(state.story.ch, rival))
			local enabled = pr:GetAttribute("Owner") ~= player.UserId and open
			if pr.Enabled ~= enabled then
				pr.Enabled = enabled
			end
			local tier, terr = pr:GetAttribute("Tier"), pr:GetAttribute("Terr")
			if type(tier) == "number" and type(terr) == "string" and Config.TIERS[tier] then
				local cap = Heist.capFor(Config, best, terr)
				local txt = (tier > cap and ("🔒 Œuf " .. Config.TIERS[tier].name .. " (maximum : " .. Config.TIERS[cap].name .. ")")) or ("Œuf " .. Config.TIERS[tier].name)
				if pr.ObjectText ~= txt then
					pr.ObjectText = txt
				end
			end
		end
		-- (les barrières de zone sont gérées par Animations.client.lua)
		task.wait(0.5)
	end
end)

---------------------------------------------------------------- Lot 26 (P3-5) : regard des pets vers le joueur proche
-- PetGaze.client.lua (une boucle à 10 Hz au plus) pose l'attribut local « GazeAt » sur les pets choisis ; ici, dans le PivotTo existant (respiration,
-- suivi), on ajoute un lacet LISSÉ vers cette cible. Sans attribut, le lacet revient à 0 puis vaut exactement 0 : la CFrame d'origine est intacte.
local Gaze = { M = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PetGaze")), yaw = setmetatable({}, { __mode = "k" }) }
Gaze.cfg = Gaze.M.cfg(Config, false)
function Gaze.step(m, baseCF, dt)
	local at = m:GetAttribute("GazeAt")
	local cur = Gaze.yaw[m] or 0
	if at == nil and cur == 0 then
		return 0
	end
	local ax, az = nil, nil
	if typeof(at) == "Vector3" then
		ax, az = at.X, at.Z
	end
	local lv, p = baseCF.LookVector, baseCF.Position
	local nxt = Gaze.M.track(cur, ax, az, lv.X, lv.Z, p.X, p.Z, dt, Gaze.cfg)
	Gaze.yaw[m] = nxt ~= 0 and nxt or nil
	return nxt
end

---------------------------------------------------------------- Pets qui "respirent" (animation locale)
-- Audit perf (#9) : niveau de détail par distance à la caméra (Culling.lodDue, Config.AnimLod) : sous `near` studs, chaque image ; jusqu'à `far`, une image
-- sur `every` (décalée par pet) ; au-delà, le pet reste figé dans sa dernière pose (zone de toute façon masquée par Culling au-delà de 170 studs de son bord).
local bobBase = setmetatable({}, { __mode = "k" })
do
	local CullingLod = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Culling"))
	local bobLast = setmetatable({}, { __mode = "k" }) -- modèle -> os.clock() de sa dernière pose (dt cumulé pour le lissage du regard)
	local bobFrame = 0
	RunService.RenderStepped:Connect(function(frameDt)
		local t = os.clock()
		bobFrame = (bobFrame + 1) % 1000000
		local cam = workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position or nil
		local lod = Config.AnimLod
		for i, m in ipairs(CollectionService:GetTagged("Bob")) do
			local base = bobBase[m]
			if not base and m.PrimaryPart then
				base = m:GetPivot()
				bobBase[m] = base
			end
			local due = base ~= nil and (camPos == nil or CullingLod.lodDue((base.Position - camPos).Magnitude, bobFrame, i, lod))
			if due then
				local dt = math.min(0.5, t - (bobLast[m] or (t - frameDt)))
				bobLast[m] = t
				local gz = Gaze.step(m, base, dt) -- lot 26 : 0 sans regard (base inchangée)
				if gz ~= 0 then
					base = base * CFrame.Angles(0, gz, 0)
				end
				if Config.animEnabled("petStates") then
					-- états des pets : respiration (idle) ; capacité (saut en vrille) pour les raretés élevées, périodique
					local seed = base.X + base.Z
					local ability = nil
					if (m:GetAttribute("Tier") or 1) >= Config.PET_STATES.abilityMinTier then
						ability = Easing.abilityProgress(t, seed, Config.PET_STATES.abilityInterval)
					end
					local pose = ability and Easing.petPose("ability", t, seed, ability) or Easing.petPose("idle", t, seed)
					m:PivotTo(base * CFrame.new(0, pose.y, 0) * CFrame.Angles(pose.pitch, pose.yaw, 0))
				else
					m:PivotTo(base * CFrame.new(0, math.sin(t * 3 + base.X + base.Z) * 0.25, 0))
				end
			end
		end
	end)
end

---------------------------------------------------------------- Flèche de guidage (faisceau jaune vers le prochain objectif)
-- Refonte du début de jeu : les points d'attache sont RECRÉÉS s'ils ont été détruits avec l'ancien personnage (mort, réapparition) ou avec la cible (nid
-- repris) : avant, `Parent = root` sur une attache détruite levait une erreur et arrêtait la boucle de guidage pour toute la session.
local guide = { beam = nil, a0 = nil, a1 = nil, target = nil }
local function guideAttach(old, parent)
	if old and old.Parent == parent then
		return old
	end
	local ok = old ~= nil and pcall(function()
		old.Parent = parent
	end)
	if ok then
		return old
	end
	local a = Instance.new("Attachment")
	a.Name = "GuideAttach"
	a.Parent = parent
	return a
end
local function setGuide(target)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (target and root and target.Parent) then
		if guide.beam then
			guide.beam.Enabled = false
		end
		guide.target = nil
		return
	end
	if not (guide.beam and guide.beam.Parent) then
		guide.beam = Instance.new("Beam")
		guide.beam.Name = "GuideBeam"
		guide.beam.Width0 = 0.6
		guide.beam.Width1 = 0.6
		guide.beam.Color = ColorSequence.new(COL.yellow)
		guide.beam.Transparency = NumberSequence.new(0.25)
		guide.beam.LightEmission = 1
		guide.beam.FaceCamera = true
		guide.beam.Parent = workspace
	end
	guide.a0 = guideAttach(guide.a0, root)
	guide.a1 = guideAttach(guide.a1, target)
	guide.target = target
	guide.beam.Attachment0 = guide.a0
	guide.beam.Attachment1 = guide.a1
	guide.beam.Enabled = true
end

-- Étape « arène » : pas de lieu à rejoindre (le bouton ⚔️ ouvre l'arène partout) : le bouton ⚔️ pulse au lieu d'un rayon.
local arenaHint = { stroke = nil, on = false }
local function setArenaHint(on)
	if arenaHint.on == on and not (on and not (arenaHint.stroke and arenaHint.stroke.Parent)) then
		return -- (allumé mais bouton recréé, par exemple après une réapparition : on rattache la pulsation au nouveau bouton)
	end
	arenaHint.on = on
	local btn = player:FindFirstChild("PlayerGui") and player.PlayerGui:FindFirstChild("ArenaButton", true)
	if not btn then
		arenaHint.on = false -- bouton pas encore créé : nouvel essai au prochain passage
		return
	end
	if not (arenaHint.stroke and arenaHint.stroke.Parent == btn) then
		arenaHint.stroke = make("UIStroke", { Name = "TutoPulse", Color = COL.yellow, Thickness = 3, Enabled = false }, btn)
	end
	arenaHint.stroke.Enabled = on
	if on then
		arenaHint.tok = (arenaHint.tok or 0) + 1
		local tok = arenaHint.tok
		task.spawn(function()
			while arenaHint.on and arenaHint.tok == tok and arenaHint.stroke and arenaHint.stroke.Parent do
				arenaHint.stroke.Transparency = 0.5 + 0.5 * math.sin(os.clock() * 6)
				task.wait(0.05)
			end
		end)
	end
end

task.spawn(function()
	while true do
		local target = nil
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if state and root then
			local ob = onboardStep()
			local henT = nil -- énigme : la Mère Poule, puis la plume la plus proche, puis le Grand Œuf (le terrain d'entraînement garde la priorité à l'étape 0)
			if not ob and state.carry == 0 and henUi and type(state.hen) == "table" and (state.hen.step ~= 0 or (player:GetAttribute("Speed") or 0) >= 8) then
				henT = henUi.guideTarget(root)
			end
			if ob and ob.target == "home" then
				local sp = player.RespawnLocation
				if sp and sp:IsA("BasePart") and (sp.Position - root.Position).Magnitude > 34 then
					target = sp -- flèche vers la base ; déjà dans la base : plus de rayon (il pointait ses pieds)
				end
			elseif ob and ob.target == "nest" then
				if state.carry > 0 then
					target = player.RespawnLocation -- œuf déjà en main : la flèche pointe la base (l'étape se valide au vol, le rayon ne contredit jamais le joueur)
				else
					-- premier vol (ex-enclos sauvage, retiré le 2026-12-17) : le nid LIBRE le plus proche d'un domaine OUVERT dès le départ (Config.ZONES[rival].chapter == 0 : Gus)
					local bd = math.huge
					for _, pr in ipairs(CollectionService:GetTagged("StealPrompt")) do
						local pp = pr.Parent
						local zone = Config.ZONES[pr:GetAttribute("Rival") or 0]
						if pr:GetAttribute("Kind") == "Nest" and pr:GetAttribute("Owner") == nil and pr.Enabled ~= false and pp and pp:IsA("BasePart") and zone and zone.chapter == 0 then
							local dd = (pp.Position - root.Position).Magnitude
							if dd < bd then
								target, bd = pp, dd
							end
						end
					end
				end
			elseif ob then
				target = nil
			elseif state.carry > 0 then
				local spawnPad = player.RespawnLocation
				target = spawnPad
			elseif henT then
				target = henT
			elseif state.hatched > 0 and state.stolen == 0 then
				local best, bd = nil, math.huge
				for _, pr in ipairs(CollectionService:GetTagged("StealPrompt")) do
					if pr:GetAttribute("Owner") == nil and pr.Parent and pr.Parent:IsA("BasePart") then
						local dd = (pr.Parent.Position - root.Position).Magnitude
						if dd < bd then
							best, bd = pr.Parent, dd
						end
					end
				end
				target = best
			elseif (player:GetAttribute("Speed") or 0) < 8 and state.stolen > 0 then
				local w = workspace:FindFirstChild("World")
				target = w and w:FindFirstChild("TrainingTrack") -- terrain d'entraînement
			end
		end
		local okGuide, errGuide = pcall(setGuide, target)
		if not okGuide then
			warn("[Client] guidage : " .. tostring(errGuide))
		end
		pcall(setArenaHint, state ~= nil and type(state.onb) == "table" and state.onb.target == "arena" and player:GetAttribute("CineActive") ~= true)
		pcall(refreshObjective) -- l'étape change avec la position et le compte à rebours de l'œuf
		task.wait(0.5)
	end
end)

---------------------------------------------------------------- Pets suiveurs (mouvement fluide calculé localement)
RunService.RenderStepped:Connect(function(dt)
	for _, m in ipairs(CollectionService:GetTagged("Follower")) do
		local owner = Players:GetPlayerByUserId(m:GetAttribute("OwnerId") or 0)
		local char = owner and owner.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and m.PrimaryPart then
			local n = m:GetAttribute("Idx") or 1
			local target = CFrame.new(root.Position) * root.CFrame.Rotation * CFrame.new((n - 2) * 3, -2.2 + math.sin(os.clock() * 4 + n) * 0.15, 4)
			local gz = Gaze.step(m, target, dt) -- lot 26 : à l'arrêt, regard vers le joueur proche (0 en marche ou loin)
			if gz ~= 0 then
				target = target * CFrame.Angles(0, gz, 0)
			end
			if Config.animEnabled("petStates") then
				-- état « move » : bonds penchés vers l'avant quand le propriétaire se déplace, sinon respiration
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				local moving = hum ~= nil and hum.MoveDirection.Magnitude > 0.1
				local pose = Easing.petPose(moving and "move" or "idle", os.clock(), n * 1.7)
				target = target * CFrame.new(0, pose.y, 0) * CFrame.Angles(pose.pitch, pose.yaw, 0)
			end
			local cur = m:GetPivot()
			if (cur.Position - target.Position).Magnitude > 40 then
				m:PivotTo(target) -- après une téléportation (retour à la base) : le pet suit aussitôt au lieu de traverser la carte
			else
				local nxt = cur:Lerp(target, 1 - math.exp(-8 * dt))
				-- orientation vers la direction de marche du pet (sinon celle du propriétaire)
				local fx, fz = Easing.travelDir(nxt.Position.X - cur.Position.X, nxt.Position.Z - cur.Position.Z, dt, 1.5)
				if fx then
					local face = CFrame.lookAt(nxt.Position, nxt.Position + Vector3.new(fx, 0, fz))
					nxt = CFrame.new(nxt.Position) * nxt.Rotation:Lerp(face.Rotation, 0.35) -- tourne progressivement vers la marche
				end
				m:PivotTo(nxt)
			end
		end
	end
end)

---------------------------------------------------------------- Effets du monde
-- Apparition des pets, onde de choc, récolte, œufs, visages, barrières de zone, confettis : voir Animations.client.lua (activables dans Config.Animations).

---------------------------------------------------------------- Sons de pièges du château (boucles)
-- Lame et boulet : volume selon la distance. Aucune ambiance en boucle (décision utilisateur). Rien avant que la carte soit prête ; une erreur coupe seulement les boucles.
do
	local Castle = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Castle"))
	task.spawn(function()
		local failed = false
		while not failed do
			local ok = pcall(function()
				if not soundReady then
					return
				end
				local char = player.Character
				local root = char and char:FindFirstChild("HumanoidRootPart")
				if not root then
					return
				end
				local p = root.Position
				local inCastle = Castle.roomAt(p.X, p.Z) ~= nil
				local nearBlade, nearBall = 0, 0
				if inCastle then
					for _, b in ipairs(CollectionService:GetTagged("CastleBlade")) do
						nearBlade = math.max(nearBlade, Config.loopFade((b.Position - p).Magnitude, 32))
					end
					for _, b in ipairs(CollectionService:GetTagged("CastleBall")) do
						if b.Position.Y > 0 then
							nearBall = math.max(nearBall, Config.loopFade((b.Position - p).Magnitude, 40))
						end
					end
				end
				setLoop("blade", nearBlade)
				setLoop("ball", nearBall)
			end)
			if not ok then
				failed = true
				warn("[Sons] boucles désactivées pour cette session après une erreur")
			end
			task.wait(0.5)
		end
	end)
end

-- Énigme de la Mère Poule (lot 6) : dialogue, ❗, plumes, berceuse. Sous pcall : une erreur ici ne doit jamais bloquer le reste du client.
pcall(function()
	henUi = HenUi.start({ Config = Config, Riddle = Riddle, UiStyle = L10.UiStyle, player = player, gui = gui, make = make, corner = corner, COL = COL, FONT = FONT, RAction = RAction, RHen = RHen, playSound = playSound })
	if state then
		henUi.onState(state)
	end
end)

-- Refonte v3 (audit/REFONTE_V3_REFERENCES.md §1.1, §1.5) : ÉTIQUETTES 3D et TEXTES bornés.
-- 1. Toute étiquette (BillboardGui) du monde est normalisée une fois (LabelFocus) : taille en studs (fixe dans le monde, plus jamais énorme de loin),
--    hauteur <= 2,5 studs, distance <= 60 studs, plus d'AlwaysOnTop (sauf balises LabelFocus.KEEP), textes en TextScaled bornés par la taille d'origine.
-- 2. Toutes les 0,25 s (LabelFocus.layout) : la plus proche en détail (icône, lignes Detail), les autres en nom seul si elles ne chevauchent pas à l'écran
--    une étiquette plus proche, sinon masquées ; 6 au plus ; toutes masquées tant qu'une fenêtre (menu, protections) est ouverte.
--    Enabled n'est rallumé que sur ce que CE code a éteint (même règle que Culling.client).
-- 3. Filet de sécurité de l'interface : tout texte TextScaled sans UITextSizeConstraint en reçoit une (<= 32 px), tout TextSize > 32 est ramené à 32.
task.spawn(function()
	local LF = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LabelFocus"))
	local US = L10.UiStyle
	local G = { all = {}, held = {}, fill = {} } -- all[g] = vrai (normalisée) ; held[g] = éteinte par ce code ; fill[obj] = taille d'origine (vendeurs)
	local function isText(o)
		return o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox")
	end
	local function boundText(o, max)
		local c = o:FindFirstChildOfClass("UITextSizeConstraint")
		if not c then
			c = Instance.new("UITextSizeConstraint")
			c.MinTextSize = LF.TEXT_MIN
			c.MaxTextSize = max
			c.Parent = o
		elseif c.MaxTextSize > max then
			c.MaxTextSize = max
		end
		if c.MinTextSize > c.MaxTextSize then
			c.MinTextSize = math.max(1, c.MaxTextSize)
		end
	end
	-- Enfants exprimés en fractions de leur parent (pw x ph pixels d'origine) ; textes en TextScaled bornés par leur taille d'origine.
	local function toScaleTree(obj, pw, ph)
		for _, ch in ipairs(obj:GetChildren()) do
			if ch:IsA("GuiObject") then
				local s, p = ch.Size, ch.Position
				local cw, chh = s.X.Scale * pw + s.X.Offset, s.Y.Scale * ph + s.Y.Offset
				local sxs, sxo = LF.toScale(s.X.Scale, s.X.Offset, pw)
				local sys, syo = LF.toScale(s.Y.Scale, s.Y.Offset, ph)
				local pxs, pxo = LF.toScale(p.X.Scale, p.X.Offset, pw)
				local pys, pyo = LF.toScale(p.Y.Scale, p.Y.Offset, ph)
				ch.Size = UDim2.new(sxs, sxo, sys, syo)
				ch.Position = UDim2.new(pxs, pxo, pys, pyo)
				if isText(ch) then
					local max = LF.textMax(ch.TextSize)
					ch.TextScaled = true
					boundText(ch, max)
				end
				toScaleTree(ch, math.max(1, cw), math.max(1, chh))
			end
		end
	end
	local function inCharacter(g)
		local m = g:FindFirstAncestorWhichIsA("Model")
		return m ~= nil and Players:GetPlayerFromCharacter(m) ~= nil
	end
	local function register(g)
		if G.all[g] or not g:IsA("BillboardGui") or LF.KEEP[g.Name] or g:GetAttribute("UiKeep") == true or inCharacter(g) then
			return
		end
		G.all[g] = true
		pcall(function()
			g.AlwaysOnTop = false
			g.MaxDistance = LF.maxDistance(g.MaxDistance)
			local sz = g.Size
			if sz.X.Scale == 0 and sz.Y.Scale == 0 then
				local w, h = LF.studs(sz.X.Offset, sz.Y.Offset)
				if w then
					toScaleTree(g, sz.X.Offset, sz.Y.Offset)
					g.Size = UDim2.new(w, 0, h, 0)
				end
			else
				local w, h = LF.capStuds(sz.X.Scale, sz.Y.Scale)
				g.Size = UDim2.new(w, sz.X.Offset, h, sz.Y.Offset)
				for _, d in ipairs(g:GetDescendants()) do
					if isText(d) and d.TextScaled then
						boundText(d, US.TEXT_MAX)
					end
				end
			end
		end)
	end
	-- Texte d'un SurfaceGui à taille fixe : TextScaled borné à 40 % de la hauteur du canevas (« Base libre » ne remplit plus toute la planche).
	local function boundSurface(o)
		local sg = o:FindFirstAncestorWhichIsA("SurfaceGui")
		if sg and o.TextScaled and sg.SizingMode == Enum.SurfaceGuiSizingMode.FixedSize then
			boundText(o, math.max(12, math.floor(sg.CanvasSize.Y * 0.4)))
		end
	end
	local function onWorld(d)
		if d:IsA("BillboardGui") then
			task.defer(register, d) -- après la construction de son contenu
		elseif isText(d) then
			task.defer(function()
				if d.Parent then
					pcall(boundSurface, d)
				end
			end)
		end
	end
	workspace.DescendantAdded:Connect(onWorld)
	for i, d in ipairs(workspace:GetDescendants()) do
		onWorld(d)
		if i % 4000 == 0 then
			task.wait()
		end
	end
	-- Filet de l'interface (PlayerGui) : aucun texte au-dessus de 32 px.
	local pg = player:WaitForChild("PlayerGui")
	local function capUi(o)
		if isText(o) then
			task.defer(function()
				if not o.Parent or o:FindFirstAncestorWhichIsA("BillboardGui") then
					return
				end
				pcall(function()
					if o.TextScaled then
						boundText(o, US.TEXT_MAX)
					elseif o.TextSize > US.TEXT_MAX then
						o.TextSize = US.TEXT_MAX
					end
				end)
			end)
		end
	end
	pg.DescendantAdded:Connect(capUi)
	for _, d in ipairs(pg:GetDescendants()) do
		capUi(d)
	end
	local function basePos(g)
		local a = g.Adornee or g.Parent
		if a == nil then
			return nil
		elseif a:IsA("BasePart") then
			return a.Position
		elseif a:IsA("Attachment") then
			return a.WorldPosition
		elseif a:IsA("Model") then
			return a:GetPivot().Position
		end
		return nil
	end
	local function setFill(o, compact)
		if compact then
			if G.fill[o] == nil then
				G.fill[o] = { o.Size, o.Position }
			end
			o.Size, o.Position = UDim2.fromScale(1, 1), UDim2.fromScale(0, 0)
		elseif G.fill[o] then
			o.Size, o.Position = G.fill[o][1], G.fill[o][2]
			G.fill[o] = nil
		end
	end
	while true do
		task.wait(LF.PERIOD)
		pcall(function()
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local cam = workspace.CurrentCamera
			if not (root and cam) then
				return
			end
			local k = cam.ViewportSize.Y / (2 * math.tan(math.rad(cam.FieldOfView) / 2))
			local items = {}
			for g in pairs(G.all) do
				if g.Parent == nil then
					G.all[g], G.held[g] = nil, nil
				elseif g.Enabled or G.held[g] then
					local bp = basePos(g)
					local d = bp and (bp - root.Position).Magnitude or nil
					local rect = nil
					if d and d <= LF.FAR then
						local v, on = cam:WorldToViewportPoint(bp + g.StudsOffsetWorldSpace + g.StudsOffset)
						if on and v.Z > 0.1 then
							local pps = k / v.Z
							local w = g.Size.X.Scale * pps + g.Size.X.Offset
							local h = g.Size.Y.Scale * pps + g.Size.Y.Offset
							rect = { x = v.X - w / 2, y = v.Y - h / 2, w = w, h = h }
						end
					end
					items[#items + 1] = { id = g, dist = d, rect = rect }
				end
			end
			local modal = player:GetAttribute(US.MODAL_ATTR)
			local modes = LF.layout(items, type(modal) == "string" and US.RELEASING[modal] == true)
			for _, it in ipairs(items) do
				local g, mode = it.id, modes[it.id]
				if mode == "hidden" then
					if g.Enabled then
						g.Enabled = false
						G.held[g] = true
					end
				else
					if G.held[g] then
						G.held[g] = nil
						g.Enabled = true
					end
					local icon = g:FindFirstChild("Icon")
					if icon then
						icon.Visible = mode == "full"
					end
					local txt = g:FindFirstChild("Text")
					if txt then
						txt.TextTransparency = mode == "reduced" and 0.35 or 0
					end
					local fullW, fullH, compactH = g:GetAttribute("FullW"), g:GetAttribute("FullH"), g:GetAttribute("CompactH")
					if type(fullW) == "number" and type(fullH) == "number" and type(compactH) == "number" then -- vendeurs : carte complète pour le plus proche, titre seul pour les autres
						local h = mode == "full" and fullH or compactH
						if g:GetAttribute("FocusH") ~= h then
							g:SetAttribute("FocusH", h)
							g.Size = g:GetAttribute("FocusStuds") == true and UDim2.new(fullW, 0, h, 0) or UDim2.fromOffset(fullW, h)
							for _, d in ipairs(g:GetDescendants()) do
								if d:IsA("GuiObject") then
									if d:GetAttribute("Detail") == true then
										d.Visible = mode == "full"
									elseif d:GetAttribute("CompactFill") == true then
										setFill(d, mode ~= "full")
									end
								end
							end
						end
					end
				end
			end
		end)
	end
end)

-- Arène des pets (PvE) : bouton ⚔️ (écran d'équipe, tour des Dresseurs, combat tour par tour résolu par le serveur).
pcall(function()
	local BattleMod = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Battle"))
	local BattleUi = require(script.Parent:WaitForChild("BattleUi"))
	local bg = Instance.new("ScreenGui")
	bg.Name = "BattleGui"
	bg.ResetOnSpawn = false
	bg.DisplayOrder = 20
	bg.Parent = player:WaitForChild("PlayerGui")
	L15.battleUi = BattleUi.start(Config, BattleMod, player, bg, function()
		return state
	end, function(action, arg)
		RAction:FireServer(action, arg)
	end, Remotes:WaitForChild("Battle"), { -- lot 10 : intro de combat, effets par type, sons, icônes
		Odds = L10.Odds,
		IntroPlan = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("IntroPlan")),
		BattleIntro = require(script.Parent:WaitForChild("BattleIntro")),
		TypeFx = require(script.Parent:WaitForChild("TypeFx")),
		UiStyle = L10.UiStyle, -- UI adaptative 2 : fenêtre d'équipe à la taille de l'appareil (UiStyle.teamFit)
		deviceClass = function(w, h)
			return L10.UiStyle.deviceClass(UserInputService.TouchEnabled, UserInputService.KeyboardEnabled, UserInputService.GamepadEnabled, w, h)
		end,
		TypeFxData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TypeFx")),
		BattleLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BattleLayout")), -- refonte du combat : scène face à face (disposition pure + instances)
		BattleScene = require(script.Parent:WaitForChild("BattleScene")),
		sound = playSound,
		reduced = Config.REVEAL.forceReduced or (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled),
		iconUrl = L10.iconUrl,
		Onboarding = L15.Onboarding, -- retour Studio : mini-tutoriel du premier combat (3 étapes)
	})
	L15.dockArena() -- refonte v3 : le bouton ⚔️ rejoint la case « Combat » du rail
end)

-- Lot 17 (idée 2) : écran « ✨ Évoluer » (désactivé tant que Config.EVOLUTION.enabled = false : affiche « bientôt », aucun envoi). Logique pure : Shared/EvolveLayout.
pcall(function()
	local Shared = ReplicatedStorage:WaitForChild("Shared")
	require(script.Parent:WaitForChild("EvolveUi")).start({ Config = Config, Evolution = require(Shared:WaitForChild("Evolution")), Layout = require(Shared:WaitForChild("EvolveLayout")), player = player, gui = gui, FONT = FONT, RAction = RAction, REvo = L15.REvo, playSound = playSound, UiStyle = L10.UiStyle, getState = function() return state end, reduced = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled })
end)

-- >>> LOT 26 (P4-6) : colonne de droite (✨ évolution, ⚔️ arène) à 44 px, replacée à gauche du menu quand elle le chevaucherait (Layout.side)
pcall(function()
	local pg = player:WaitForChild("PlayerGui")
	local function placeSide()
		local cam = workspace.CurrentCamera
		local vs = cam and cam.ViewportSize
		if not vs or vs.X < 50 or vs.Y < 50 then
			return
		end
		local side = Layout.side(vs.X, vs.Y, #navDefs)
		L15.dockArena() -- refonte v3 : ⚔️ rangé dans la case « Combat » du rail (plus de colonne à droite)
		for _, o in ipairs(pg:GetDescendants()) do
			local dy = side.y[o.Name]
			if dy and o:IsA("GuiObject") and not o:IsDescendantOf(navBar) then
				o.Position = UDim2.new(1, -side.right, side.scaleY, dy)
				if o.Name == "EvolveButton" and not (Config.EVOLUTION and Config.EVOLUTION.enabled) then
					o.Visible = false -- évolution désactivée : pas de bouton « bientôt » de plus à l'écran (6 boutons au plus)
				end
			end
		end
	end
	placeSide()
	task.delay(2, placeSide) -- l'arène est montée dans son propre ScreenGui, parfois juste après
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(placeSide)
	end
end)
-- <<< LOT 26

-- >>> TRADE (lot 21) : interface des échanges entre joueurs (StarterPlayerScripts/TradeUi, textes et états : Shared/Trade)
pcall(function()
	L15.TradeUi = require(script.Parent:WaitForChild("TradeUi")).start({ Config = Config, Trade = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Trade")), IconKeys = L10.IconKeys, iconUrl = L10.iconUrl, player = player, gui = gui, FONT = FONT, RAction = RAction, RTrade = Remotes:WaitForChild("Trade"), playSound = playSound })
end)
-- <<< TRADE
-- >>> ACTIVITES (lot 23) : onglet Bonus > Activités, barre du boss, étiquettes locales des coffres (StarterPlayerScripts/ActivitiesUi). Rangé dans L15 (limite de 200).
task.spawn(function()
	pcall(function()
		local Shared = ReplicatedStorage:WaitForChild("Shared")
		L15.actUi = require(script.Parent:WaitForChild("ActivitiesUi")).start({ Config = Config, R = require(Shared:WaitForChild("ActivitiesRules")), player = player, gui = gui, make = make, corner = corner,
			COL = COL, FONT = FONT, RAction = RAction, RAct = Remotes:WaitForChild("Act"), playSound = playSound,
			isOpen = function()
				return panel ~= nil and panel.name == "bonus" and panel.tab == "act"
			end,
			rerender = function()
				renderSoon()
			end,
			openTab = function()
				if not (panel and panel.name == "bonus") then
					openPanel("bonus")
				end
				if panel then
					panel.tab = "act"
					render()
				end
			end,
			events = function()
				local rows = {}
				for _, e in ipairs(L15.Agenda.build(Config, L15.Rewards, L15.SeasonData, workspace:GetServerTimeNow(), { cal = state and state.cal, Calendar = Calendar })) do
					if e.kind ~= "reward" then
						rows[#rows + 1] = { icon = e.icon, title = e.title .. " · " .. L15.Agenda.status(e), desc = e.desc, active = e.active }
					end
				end
				return rows
			end,
		})
	end)
end)
-- <<< ACTIVITES

-- LOT 13 : invite « Défier » (touche G) au-dessus des autres joueurs, créée LOCALEMENT (visible de ce client seul) ; elle n'envoie qu'un userId : le serveur
-- revalide distance, états, cooldown et réglage. Touche distincte de E : ne masque jamais les invites des œufs et des nids.
pcall(function()
	local range = (Config.DUEL and Config.DUEL.range or 30) - 2
	local function attach(other, char)
		if other == player or not char then
			return
		end
		local root = char:WaitForChild("HumanoidRootPart", 10)
		if not root or root:FindFirstChild("DuelPrompt") then
			return
		end
		local pr = Instance.new("ProximityPrompt")
		pr.Name = "DuelPrompt"
		pr.ActionText = "Défier"
		pr.ObjectText = "⚔️ " .. other.DisplayName
		pr.KeyboardKeyCode = Enum.KeyCode.G
		pr.GamepadKeyCode = Enum.KeyCode.ButtonY
		pr.HoldDuration = 0.4
		pr.MaxActivationDistance = range
		pr.RequiresLineOfSight = false
		pr.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
		pr.Triggered:Connect(function()
			RAction:FireServer("duelChallenge", other.UserId)
		end)
		pr.Parent = root
	end
	local charConns = {} -- audit perf (#16) : joueur -> connexion CharacterAdded, déconnectée à son départ (pas de fuite sur un long serveur)
	local function track(other)
		if other == player or charConns[other] then
			return
		end
		charConns[other] = other.CharacterAdded:Connect(function(char)
			task.spawn(attach, other, char)
		end)
		if other.Character then
			task.spawn(attach, other, other.Character)
		end
	end
	for _, other in ipairs(Players:GetPlayers()) do
		track(other)
	end
	Players.PlayerAdded:Connect(track)
	Players.PlayerRemoving:Connect(function(other)
		local c = charConns[other]
		charConns[other] = nil
		if c then
			c:Disconnect()
		end
	end)
end)

-- Boussole : flèche vers la prochaine zone (la plus avancée débloquée), avec distance et temps de marche ; masquée une fois sur place.
do
	-- polish : largeur ajustée au texte (« Domaine de Mara · 164 m (11 s) » débordait des 190 px), fond sombre pour rester lisible sur le ciel et l'herbe
	local arrow = text(hudRoot, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 132), Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, TextSize = 14, TextColor3 = COL.yellow, TextStrokeTransparency = 0.6, BackgroundColor3 = COL.pill, BackgroundTransparency = 0.35, Text = "", Visible = false })
	corner(arrow, 12)
	make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, arrow)
	make("UISizeConstraint", { MaxSize = Vector2.new(320, 24) }, arrow)
	local pointer = text(arrow, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(0, -12, 0.5, 0), Size = UDim2.fromOffset(26, 26), TextSize = 22, TextColor3 = COL.yellow, Text = "⬆", ZIndex = 3 }) -- -12 : hors de la marge intérieure de 10 px
	task.spawn(function()
		while true do
			task.wait(0.25)
			pcall(function()
				local cam = workspace.CurrentCamera
				local char = player.Character
				local root = char and char:FindFirstChild("HumanoidRootPart")
				if not (cam and root and state and state.story) then
					arrow.Visible = false
					return
				end
				local i = Config.frontierZone(state.story.ch)
				local tx, tz = Config.compassPoint(i)
				local look = cam.CFrame.LookVector
				local a, dist = Config.compass(root.Position.X, root.Position.Z, look.X, look.Z, tx, tz)
				arrow.Visible = dist > 45 and not objCard.Visible and not panelFrame.Visible -- refonte v3 : un seul bloc d'objectif à l'écran
				if arrow.Visible then
					pointer.Rotation = a
					arrow.Text = Config.ZONES[i].name .. " · " .. math.floor(dist) .. " m (" .. math.ceil(dist / 16) .. " s)"
				end
			end)
		end
	end)
end

pcall(function()
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AssetReportUi")).start(Config, player, ReplicatedStorage, UserInputService)
end)

---------------------------------------------------------------- Compteur de debug (FPS, ping, Parts) : F3 l'affiche ou le masque ; coupé par défaut
do
	local dbg = Instance.new("ScreenGui")
	dbg.Name = "DebugStats"
	dbg.ResetOnSpawn = false
	dbg.DisplayOrder = 80
	dbg.Enabled = Config.HUD.debugStats == true
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundColor3 = Color3.new(0, 0, 0)
	lbl.BackgroundTransparency = 0.45
	lbl.AnchorPoint = Vector2.new(0.5, 0)
	lbl.Position = UDim2.new(0.5, 0, 0, 4)
	lbl.Size = UDim2.fromOffset(300, 22)
	lbl.Font = Enum.Font.Code
	lbl.TextSize = 14
	lbl.TextColor3 = Color3.fromRGB(180, 255, 190)
	lbl.Text = ""
	lbl.Active = false
	lbl.Parent = dbg
	pcall(function()
		dbg.Parent = player:WaitForChild("PlayerGui")
		UserInputService.InputBegan:Connect(function(input, processed)
			if not processed and input.KeyCode == Enum.KeyCode.F3 then
				dbg.Enabled = not dbg.Enabled
			end
		end)
	end)
	task.spawn(function()
		local frames, t0 = 0, os.clock()
		local conn = RunService.RenderStepped:Connect(function()
			frames += 1
		end)
		while conn.Connected do
			task.wait(0.5)
			if dbg.Enabled then
				local now = os.clock()
				local fps = frames / math.max(0.001, now - t0)
				frames, t0 = 0, now
				local ping = "?"
				pcall(function()
					ping = string.format("%d", game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue())
				end)
				lbl.Text = string.format("FPS %d · ping %s ms", math.floor(fps + 0.5), ping)
			else
				frames, t0 = 0, os.clock()
			end
		end
	end)
end
