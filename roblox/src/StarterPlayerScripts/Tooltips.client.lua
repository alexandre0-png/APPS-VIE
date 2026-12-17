-- LocalScript : StarterPlayer/StarterPlayerScripts/Tooltips   (lot 24, G_SUIVI_DEMANDES P4-5)
-- INFOBULLES courtes et non intrusives : survol de la souris (après TooltipsData.HOVER_DELAY), APPUI LONG au toucher (TooltipsData.LONG_PRESS, l'action
-- du bouton n'est alors pas déclenchée au relâchement) et sélection à la MANETTE. Explications : vendre, agrandir, protéger, ouvrir, combattre, et les
-- boutons fixes du HUD (Nav_*). Règles et textes : module pur TooltipsData (testé hors de Roblox) ; icônes PNG publiées par le serveur (dossier Icons),
-- jamais d'emoji de créature. L'infobulle ne capte aucune entrée (Active = false) et se masque pendant une cinématique (attribut local CineActive).
-- Purement visuel : aucune action serveur, aucun état sauvegardé.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local CollectionService = game:GetService("CollectionService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local TooltipsData = require(Shared:WaitForChild("TooltipsData"))
local IconKeys = require(Shared:WaitForChild("IconKeys"))
local UiStyle = require(Shared:WaitForChild("UiStyle"))
local playerGui = player:WaitForChild("PlayerGui")

local tipGui = Instance.new("ScreenGui")
tipGui.Name = "ChipeTips"
tipGui.ResetOnSpawn = false
tipGui.IgnoreGuiInset = false
tipGui.DisplayOrder = 70
tipGui.Parent = playerGui

local W, H = 260, 74
local frame = Instance.new("Frame")
frame.Name = "Tip"
frame.Size = UDim2.fromOffset(W, H)
frame.BackgroundColor3 = Color3.fromRGB(UiStyle.COLORS.card[1], UiStyle.COLORS.card[2], UiStyle.COLORS.card[3]) -- refonte v4 : même famille que les menus
frame.BackgroundTransparency = 0.08
frame.BorderSizePixel = 0
frame.Active = false
frame.Visible = false
frame.ZIndex = 50
frame.Parent = tipGui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 10)
corner.Parent = frame
local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(UiStyle.COLORS.line[1], UiStyle.COLORS.line[2], UiStyle.COLORS.line[3])
stroke.Thickness = 1.5
stroke.Parent = frame

local icon = Instance.new("ImageLabel")
icon.BackgroundTransparency = 1
icon.Position = UDim2.fromOffset(10, 10)
icon.Size = UDim2.fromOffset(30, 30)
icon.ScaleType = Enum.ScaleType.Fit
icon.Active = false
icon.ZIndex = 51
icon.Parent = frame

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 15
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = Color3.fromRGB(255, 214, 120)
title.Active = false
title.ZIndex = 51
title.Parent = frame

local body = Instance.new("TextLabel")
body.BackgroundTransparency = 1
body.Font = Enum.Font.Gotham
body.TextSize = 14
body.TextWrapped = true
body.TextXAlignment = Enum.TextXAlignment.Left
body.TextYAlignment = Enum.TextYAlignment.Top
body.TextColor3 = Color3.fromRGB(244, 240, 230)
body.Active = false
body.ZIndex = 51
body.Parent = frame
-- polish : titre et texte bornés à l'infobulle (un texte de 3 lignes débordait du cadre de 74 px)
for _, pair in ipairs({ { title, 15, 11 }, { body, 14, 10 } }) do
	pair[1].TextScaled = true
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize, cap.MinTextSize = pair[2], pair[3]
	cap.Parent = pair[1]
end

local current = nil -- bouton dont l'infobulle est affichée
local token = 0 -- invalide les affichages différés devenus obsolètes
local attached = setmetatable({}, { __mode = "k" })
-- Retour Studio du 2026-12-16 (infobulle « Protection en pièces » restée par-dessus la boutique et le monde) : la puce « Pièces » était reconstruite
-- (détruite) sous la souris, MouseLeave n'arrivait jamais et l'infobulle de survol n'avait pas de fin. Désormais une SURVEILLANCE tourne tant qu'une
-- infobulle est visible (TooltipsData.shouldHide) : bouton détruit, caché ou hors de l'interface, souris partie, fenêtre ouverte / fermée / onglet changé,
-- durée maximale -> elle disparaît. Une seule infobulle à la fois (un seul cadre), jamais d'un bouton du HUD par-dessus une fenêtre ouverte.
local shownAt, shownMode, modalSeq, shownSeq = 0, "hover", 0, 0

local function iconUrl(key)
	local ok, url = pcall(IconKeys.urlOf, ReplicatedStorage:FindFirstChild("Icons"), Config.ICONS, key)
	return ok and url or nil
end

local function hide(btn)
	if btn ~= nil and current ~= btn then
		return
	end
	token += 1
	current = nil
	frame.Visible = false
end

-- Fenêtre modale ouverte ? (attribut local UiModal + cadre marqué « UiModalRoot » de ce nom, visible). Une fenêtre sans cadre marqué compte comme fermée.
local function modalRoot()
	local name = player:GetAttribute(UiStyle.MODAL_ATTR)
	if type(name) ~= "string" or name == "" then
		return nil
	end
	for _, r in ipairs(CollectionService:GetTagged("UiModalRoot")) do
		if r:GetAttribute("UiModalRoot") == name and r:IsA("GuiObject") and r.Visible then
			local sg = r:FindFirstAncestorOfClass("ScreenGui")
			if sg == nil or sg.Enabled then
				return r
			end
		end
	end
	return nil
end
-- Bouton et tous ses parents visibles, dans l'interface du joueur.
local function onScreen(btn)
	if not (btn.Parent and btn:IsDescendantOf(playerGui)) then
		return false
	end
	local o = btn
	while o and o ~= playerGui do
		if o:IsA("GuiObject") and not o.Visible then
			return false
		elseif o:IsA("ScreenGui") and not o.Enabled then
			return false
		end
		o = o.Parent
	end
	return true
end
local function mouseOver(btn)
	local ok, over = pcall(function()
		local m = UserInputService:GetMouseLocation()
		local inset = GuiService:GetGuiInset()
		local sg = btn:FindFirstAncestorOfClass("ScreenGui")
		local y = (sg and sg.IgnoreGuiInset) and m.Y or (m.Y - inset.Y)
		local p, sz = btn.AbsolutePosition, btn.AbsoluteSize
		return m.X >= p.X and m.X <= p.X + sz.X and y >= p.Y and y <= p.Y + sz.Y
	end)
	return ok and over == true
end
local function watch(btn)
	task.spawn(function()
		while current == btn and frame.Visible do
			local st = { attached = btn.Parent ~= nil, visible = onScreen(btn), hovering = shownMode ~= "hover" or mouseOver(btn), modalChanged = modalSeq ~= shownSeq, elapsed = os.clock() - shownAt }
			if TooltipsData.shouldHide(st, shownMode) then
				hide(btn)
				break
			end
			task.wait(0.15)
		end
	end)
end

local function show(btn, info, autoHide, mode)
	if player:GetAttribute("CineActive") == true or not btn.Parent then
		return
	end
	local root = modalRoot()
	if not TooltipsData.canShow({ cine = false, modalOpen = root ~= nil, inModal = root ~= nil and btn:IsDescendantOf(root), onScreen = onScreen(btn) }, mode) then
		return
	end
	local url = info.icon and iconUrl(info.icon) or nil
	icon.Image = url or ""
	icon.Visible = url ~= nil
	local left = url and 48 or 12
	title.Position = UDim2.fromOffset(left, 6)
	title.Size = UDim2.new(1, -left - 10, 0, 18)
	body.Position = UDim2.fromOffset(left, 25)
	body.Size = UDim2.new(1, -left - 10, 1, -29)
	title.Text = info.title
	body.Text = info.text
	local inset = GuiService:GetGuiInset()
	local sg = btn:FindFirstAncestorOfClass("ScreenGui")
	local dy = (sg and sg.IgnoreGuiInset) and -inset.Y or 0
	local screen = tipGui.AbsoluteSize
	local x, y = TooltipsData.place({ x = btn.AbsolutePosition.X, y = btn.AbsolutePosition.Y + dy, w = btn.AbsoluteSize.X, h = btn.AbsoluteSize.Y }, { w = W, h = H }, { w = screen.X, h = screen.Y })
	frame.Position = UDim2.fromOffset(x, y)
	frame.BackgroundTransparency = 1
	frame.Visible = true
	current = btn
	shownAt, shownMode, shownSeq = os.clock(), mode or "hover", modalSeq
	TweenService:Create(frame, TweenInfo.new(0.15, Enum.EasingStyle.Quad), { BackgroundTransparency = 0.08 }):Play()
	token += 1
	watch(btn)
	if autoHide then
		local mine = token
		task.delay(TooltipsData.SHOW_MAX, function()
			if token == mine then
				hide(btn)
			end
		end)
	end
end

local function infoOf(btn)
	local ok, info = pcall(TooltipsData.resolve, btn.Name, btn.Text)
	return ok and info or nil
end

local function attach(btn)
	if attached[btn] then
		return
	end
	if btn:IsDescendantOf(tipGui) then
		return
	end
	local cine = playerGui:FindFirstChild("ChipeCine")
	if cine and btn:IsDescendantOf(cine) then
		return
	end
	attached[btn] = true
	local hovering, pressAt, blocked = false, nil, false
	btn.MouseEnter:Connect(function()
		hovering = true
		local mine = token
		task.delay(TooltipsData.HOVER_DELAY, function()
			local info = hovering and token == mine and infoOf(btn)
			if info then
				show(btn, info, false, "hover")
			end
		end)
	end)
	btn.MouseLeave:Connect(function()
		hovering = false
		hide(btn)
	end)
	btn.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local at = os.clock()
		pressAt = at
		task.delay(TooltipsData.LONG_PRESS, function()
			local info = pressAt == at and infoOf(btn)
			if info and btn.Interactable then
				blocked = true
				task.delay(TooltipsData.SHOW_MAX + 1, function() -- filet : si le relâchement n'arrive jamais, le bouton redevient utilisable
					if blocked then
						blocked = false
						btn.Interactable = true
					end
				end)
				btn.Interactable = false -- appui long = « explique-moi » : le relâchement ne déclenche pas l'action
				show(btn, info, true, "press")
			end
		end)
	end)
	btn.InputEnded:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		pressAt = nil
		if blocked then
			blocked = false
			task.delay(0.15, function()
				btn.Interactable = true -- seul l'état posé par l'appui long est rendu (un bouton désactivé par le jeu le reste)
			end)
		end
	end)
	btn.SelectionGained:Connect(function()
		local info = infoOf(btn)
		if info then
			show(btn, info, true, "select")
		end
	end)
	btn.SelectionLost:Connect(function()
		hide(btn)
	end)
end

local function consider(obj)
	if obj.ClassName == "TextButton" or obj.ClassName == "ImageButton" then
		task.defer(function() -- le texte d'une ligne de menu est parfois posé juste après la création
			if obj.Parent and (TooltipsData.BY_NAME[obj.Name] or infoOf(obj)) then
				pcall(attach, obj)
			end
		end)
	end
end

for _, d in ipairs(playerGui:GetDescendants()) do
	consider(d)
end
playerGui.DescendantAdded:Connect(consider)
-- Fenêtre ouverte, fermée ou remplacée : l'infobulle affichée disparaît (la surveillance la voit au plus tard 0,15 s après).
player:GetAttributeChangedSignal(UiStyle.MODAL_ATTR):Connect(function()
	modalSeq += 1
	hide(nil)
end)
player:GetAttributeChangedSignal("UiPanelTab"):Connect(function() -- onglet ou filtre changé dans le menu (attribut local posé par Client)
	modalSeq += 1
	hide(nil)
end)
player:GetAttributeChangedSignal("CineActive"):Connect(function()
	if player:GetAttribute("CineActive") == true then
		hide(nil)
	end
end)
