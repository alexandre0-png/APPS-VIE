-- HubMenu : boutons du bateau (refonte C2). Colonne laterale de 6 tuiles (Zoo, Missions, Album, Carte, Boutique,
-- Calendrier de retour) avec
-- icone DESSINEE (UiKit.icon, formes simples en Frame, aucun emoji), libelle dessous et pastille rouge quand il y a
-- quelque chose a recuperer (MenuModel.hubBadges), plus le petit bouton « + » a cote des pieces (ouvre la boutique).
-- Positions : HudLayout.hub (pur, sans chevauchement). Noms d'instances conserves (ZooButton, MissionsButton,
-- CollectionButton, MapButton, ShopButton, CalendarButton) : le client et les tests les retrouvent par leur nom.
-- Images Blender (UIImages) : icones des tuiles (UiKit.icon), piece du compteur et logo WILD RUSH au-dessus de la pile
-- JOUER (HudLayout.hub().Logo, seulement s'il reste assez de vue 3D) ; sans image approuvee, dessins d'origine / rien.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local HudLayout = require(WildRush:WaitForChild("HudLayout"))
local MenuModel = require(WildRush:WaitForChild("MenuModel"))
local Launch = require(WildRush:WaitForChild("Launch"))
local Theme = require(WildRush:WaitForChild("Theme"))
local UiKit = require(script.Parent:WaitForChild("UiKit"))

local HubMenu = {}
HubMenu.__index = HubMenu

-- Couleur de fond de chaque tuile (bord sombre commun) : lisible sur la scene du zoo, comme la reference.
local TILE = {
	Zoo = { 108, 186, 92 },
	Missions = { 70, 138, 214 },
	Collection = { 150, 104, 210 },
	Map = { 226, 160, 60 },
	Shop = { 214, 110, 84 },
	Calendar = { 46, 170, 168 },
}

local function applyRect(obj, r)
	obj.Position = UDim2.fromOffset(r.x, r.y)
	obj.Size = UDim2.fromOffset(r.w, r.h)
end

function HubMenu.new(gui)
	local self = setmetatable({ buttons = {}, badges = {}, extra = {} }, HubMenu)
	for _, def in ipairs(HudLayout.HubButtons) do
		local name = def.Id == "Map" and "MapButton" or (def.Id .. "Button")
		local b = Instance.new("TextButton")
		b.Name = name
		b.Text = def.Label
		b.TextSize = HudLayout.LabelText
		b.TextScaled = false
		b.TextWrapped = false
		b.TextYAlignment = Enum.TextYAlignment.Bottom
		b.TextColor3 = UiKit.WHITE
		b.BackgroundColor3 = UiKit.rgb(TILE[def.Id] or Theme.UI.Panel)
		b.BorderSizePixel = 0
		b.AutoButtonColor = true
		b.Visible = false
		UiKit.styleText(b)
		b.Parent = gui
		UiKit.round(b, Theme.Radius.Card)
		UiKit.stroke(b, 3, UiKit.UI.PanelEdge)
		local art = Instance.new("Frame")
		art.Name = "Art"
		art.BackgroundTransparency = 1
		art.Active = false
		art.Position = UDim2.fromOffset(4, 2)
		art.Size = UDim2.new(1, -8, 1, -(HudLayout.LabelText + 6))
		art.Parent = b
		UiKit.icon(art, def.Id).SizeConstraint = Enum.SizeConstraint.RelativeYY
		self.buttons[def.Id] = b
		self.badges[def.Id] = UiKit.badge(b, 18)
	end
	-- « + » discret a cote des pieces : ouvre la boutique (aucun achat direct)
	local plus = UiKit.bigButton(gui, "CoinsPlus", "+", "Gold", true, 26)
	plus.Visible = false
	self.plus = plus
	-- logo du jeu (ecran principal = le bateau) : image seule, jamais cliquable ; absent sans image approuvee
	local logo = UiKit.image(gui, "Logo", "logo_wild_rush")
	if logo then
		logo.AnchorPoint = Vector2.new(0, 0)
		logo.Visible = false
	end
	self.logo = logo
	return self
end

function HubMenu:Layout(H)
	for id, b in pairs(self.buttons) do
		local r = H.Buttons[id]
		if r then
			applyRect(b, r)
			local art = b:FindFirstChild("Art")
			if art then
				art.Size = UDim2.new(1, -8, 0, math.max(r.h - HudLayout.LabelText - 8, 20))
			end
		end
	end
	if H.CoinsPlus then
		applyRect(self.plus, H.CoinsPlus)
	end
	self.logoRoom = H.Logo ~= nil
	if self.logo and H.Logo then
		applyRect(self.logo, H.Logo)
	end
	if self.logo then
		self.logo.Visible = self.shown == true and self.logoRoom
	end
end

-- Visibilite des tuiles (et du « + ») ; zooEnabled = false cache le bouton Zoo (zoo en pause cote serveur).
function HubMenu:SetVisible(on, zooEnabled)
	for id, b in pairs(self.buttons) do
		b.Visible = on and (id ~= "Zoo" or zooEnabled ~= false)
	end
	self.plus.Visible = on
	self.shown = on
	if self.logo then
		self.logo.Visible = on and self.logoRoom == true
	end
end

-- Pastilles rouges d'apres la vue Progress (MenuModel.hubBadges). missionsDone : annonce serveur depuis la vue.
function HubMenu:Update(progress)
	local flags = MenuModel.hubBadges(progress, self.extra, Launch.on("MISSIONS_WEEKLY"))
	for id, dot in pairs(self.badges) do
		dot.Visible = flags[id] == true
	end
	self.extra.missionsDone = false
	return flags
end

-- Compteur de pieces : pastille sombre arrondie + piece dessinee au bateau ; texte seul (sans cadre) en course.
function HubMenu:StyleCoins(label, inHub)
	local icon = label:FindFirstChild("CoinIcon")
	if not icon then
		local isImage
		icon, isImage = UiKit.imageOr(
			label,
			"CoinIcon",
			"piece",
			UiKit.UI.Coin,
			UDim2.new(0, -20, 0.5, 0),
			UDim2.fromOffset(26, 26),
			0,
			13
		) -- (dans la marge gauche de 42 px)
		if not isImage then
			UiKit.stroke(icon, 2, UiKit.UI.PanelEdge)
		end
		local pad = Instance.new("UIPadding")
		pad.Name = "CoinPad"
		pad.Parent = label
	end
	icon.Visible = inHub
	label.BackgroundColor3 = UiKit.UI.PanelEdge
	label.BackgroundTransparency = inHub and 0.25 or 1
	if not label:FindFirstChildOfClass("UICorner") then
		UiKit.round(label, 12)
	end
	local pad = label:FindFirstChild("CoinPad")
	if pad then
		pad.PaddingLeft = UDim.new(0, inHub and 42 or 0)
	end
end

-- Annonce « mission terminee » en course : pastille sur Missions jusqu'a la prochaine vue.
function HubMenu:MarkMissions()
	self.extra.missionsDone = true
	self.badges.Missions.Visible = true
end

return HubMenu
