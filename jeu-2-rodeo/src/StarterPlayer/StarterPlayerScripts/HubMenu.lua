-- HubMenu : boutons du bateau (refonte C2). Colonne laterale de 6 tuiles (Zoo, Missions, Album, Carte, Boutique,
-- Calendrier de retour) avec
-- icone DESSINEE (UiKit.icon, formes simples en Frame, aucun emoji), libelle dessous et pastille rouge quand il y a
-- quelque chose a recuperer (MenuModel.hubBadges), plus le petit bouton « + » a cote des pieces (ouvre la boutique).
-- Positions : HudLayout.hub (pur, sans chevauchement). Noms d'instances conserves (ZooButton, MissionsButton,
-- CollectionButton, MapButton, ShopButton, CalendarButton) : le client et les tests les retrouvent par leur nom.
-- Images Blender (UIImages) : icones des tuiles (UiKit.icon), piece du compteur et logo WILD RUSH au-dessus de la pile
-- JOUER (HudLayout.hub().Logo, seulement s'il reste assez de vue 3D) ; sans image approuvee, dessins d'origine / rien.
-- Retention (Jeu-2-Rodeo-IMPL-RETENTION.md) : bouton « coffre gratuit » de la barre du haut (FreeChestButton : image
-- coffre_ferme / coffre_ouvert, minuteur, pastille rouge quand il est pret ; n'envoie qu'une intention) et bandeau d'une
-- ligne « Animal de la semaine » colle au tracker (WeeklyBanner) ; tous deux masques hors du bateau (course, panneaux).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local HudLayout = require(WildRush:WaitForChild("HudLayout"))
local MenuModel = require(WildRush:WaitForChild("MenuModel"))
local Launch = require(WildRush:WaitForChild("Launch"))
local Theme = require(WildRush:WaitForChild("Theme"))
local Retention = require(WildRush:WaitForChild("Retention"))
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
		local icon = UiKit.icon(art, def.Id)
		icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
		-- U3 (retours v103) : la tuile peut etre plus large que l'icone (libelle entier dedans) : icone centree
		icon.AnchorPoint = Vector2.new(0.5, 0)
		icon.Position = UDim2.fromScale(0.5, 0)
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
	-- coffre gratuit : TextButton (selectionnable a la manette par la navigation native, PadNav), >= 44 px (HudLayout)
	local chest = Instance.new("TextButton")
	chest.Name = "FreeChestButton"
	chest.Text = ""
	chest.AutoButtonColor = true
	chest.BackgroundColor3 = UiKit.UI.PanelEdge
	chest.BackgroundTransparency = 0.25
	chest.BorderSizePixel = 0
	chest.Visible = false
	chest.Parent = gui
	UiKit.round(chest, 12)
	UiKit.stroke(chest, 2, UiKit.rgb(Theme.UI.Coin))
	local art = Instance.new("Frame")
	art.Name = "ChestArt"
	art.BackgroundTransparency = 1
	art.Active = false
	art.Parent = chest
	local closed = UiKit.image(art, "ChestClosed", "coffre_ferme")
	local opened = UiKit.image(art, "ChestOpen", "coffre_ouvert")
	if not closed then
		-- sans image approuvee : petit coffre dessine (corps + couvercle), aucune nouvelle texture
		closed = UiKit.shape(
			art,
			"ChestClosed",
			UiKit.rgb({ 170, 110, 50 }),
			UDim2.fromScale(0.5, 0.6),
			UDim2.fromScale(0.8, 0.5),
			0,
			4
		)
		UiKit.shape(closed, "Lid", UiKit.rgb(Theme.UI.Coin), UDim2.fromScale(0.5, 0.05), UDim2.new(1, 0, 0, 4), 0)
	end
	local timer = Instance.new("TextLabel")
	timer.Name = "ChestTimer"
	timer.BackgroundTransparency = 1
	timer.Active = false
	timer.TextScaled = false
	timer.TextWrapped = false
	timer.TextColor3 = UiKit.WHITE
	timer.Text = ""
	UiKit.styleText(timer)
	timer.Parent = chest
	self.chest = chest
	self.chestParts = { art = art, closed = closed, opened = opened, timer = timer }
	self.badges.Chest = UiKit.badge(chest, 16)
	-- bandeau « Animal de la semaine » : une ligne, aucun clic capte
	local week = Instance.new("TextLabel")
	week.Name = "WeeklyBanner"
	week.Active = false
	week.BackgroundColor3 = UiKit.UI.PanelEdge
	week.BackgroundTransparency = 0.3
	week.BorderSizePixel = 0
	week.TextColor3 = UiKit.rgb(Theme.UI.Coin)
	week.TextScaled = false
	week.TextWrapped = false
	week.TextTruncate = Enum.TextTruncate.AtEnd
	week.Text = ""
	week.Visible = false
	UiKit.styleText(week)
	week.Parent = gui
	UiKit.round(week, 8)
	self.week = week
	return self
end

-- Contenu du coffre selon sa place : etroit = icone en haut + minuteur dessous ; large = icone a gauche + minuteur.
function HubMenu:_layoutChest(H)
	local r = H.Chest
	if not r then
		return
	end
	applyRect(self.chest, r)
	local p = self.chestParts
	p.timer.TextSize = H.ChestTextSize or 16
	if H.ChestWide then
		local side = r.h - 6
		p.art.Position = UDim2.fromOffset(4, 3)
		p.art.Size = UDim2.fromOffset(side, side)
		p.timer.Position = UDim2.fromOffset(side + 8, 0)
		p.timer.Size = UDim2.new(1, -(side + 12), 1, 0)
		p.timer.TextXAlignment = Enum.TextXAlignment.Left
	else
		local th = (H.ChestTextSize or 14) + 2
		p.art.Position = UDim2.fromOffset(2, 1)
		p.art.Size = UDim2.new(1, -4, 0, math.max(r.h - th - 2, 16))
		p.timer.Position = UDim2.new(0, 0, 1, -th)
		p.timer.Size = UDim2.new(1, 0, 0, th)
		p.timer.TextXAlignment = Enum.TextXAlignment.Center
	end
end

-- Minuteur du coffre (compte a rebours local depuis la derniere vue du serveur) et texte du bandeau de la semaine.
function HubMenu:_refreshRetention()
	local c = self.chestInfo
	local ready = false
	if c then
		local left = c.clockBack and math.huge or math.max(0, c.readyAt - os.clock())
		ready = c.ready or left <= 0
		self.chestParts.timer.Text = c.clockBack and "Plus tard" or Retention.chestText(ready and 0 or left)
	else
		self.chestParts.timer.Text = ""
	end
	local p = self.chestParts
	if p.opened then
		p.opened.Visible = not ready
		p.closed.Visible = ready
	end
	self.badges.Chest.Visible = ready
	local H, info = self.layout, self.weekInfo
	if H and H.Weekly and info then
		local size = H.WeeklyTextSize or 14
		self.week.TextSize = size
		self.week.Text = Retention.bannerText(info.Name, math.floor((H.Weekly.w - 12) / (size * 0.55)), info.Claimed)
	end
end

function HubMenu:Layout(H)
	for id, b in pairs(self.buttons) do
		local r = H.Buttons[id]
		if r then
			applyRect(b, r)
			-- U3 : libelle entier dans la tuile (une ligne, ou deux lignes coupees sur telephone), jamais sur la voisine
			b.Text = (H.Labels and H.Labels[id]) or b.Text
			local art = b:FindFirstChild("Art")
			if art then
				art.Size = UDim2.new(1, -8, 0, math.max(r.h - (H.LabelH or HudLayout.LabelText) - 8, 20))
			end
		end
	end
	if H.CoinsPlus then
		applyRect(self.plus, H.CoinsPlus)
	end
	self.layout = H
	self:_layoutChest(H)
	if H.Weekly then
		applyRect(self.week, H.Weekly)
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
	-- coffre et bandeau : seulement au bateau (masques en course, sous un panneau, sur l'ecran de fin)
	local H = self.layout
	self.chest.Visible = on and H ~= nil and H.Chest ~= nil
	self.week.Visible = on and H ~= nil and H.Weekly ~= nil and self.weekInfo ~= nil
	if on then
		self:_refreshRetention()
	end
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
	local p = type(progress) == "table" and progress or {}
	local fc = type(p.FreeChest) == "table" and p.FreeChest or nil
	self.chestInfo = fc
			and {
				ready = fc.Ready == true,
				clockBack = fc.ClockBack == true,
				readyAt = os.clock() + math.max(0, tonumber(fc.ReadyIn) or 0),
			}
		or nil
	local wa = type(p.WeekAnimal) == "table" and p.WeekAnimal or nil
	self.weekInfo = wa and { Name = tostring(wa.Name or wa.Species or "?"), Claimed = wa.Claimed == true } or nil
	self:_refreshRetention()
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
