-- HubPanel : panneau-liste simple du bateau (client). Deux usages seulement (l'album est AlbumUI depuis la refonte C2) :
--   "skins"      : equipement des skins possedes (ouvert depuis la boutique, bouton ÉQUIPER MES SKINS) ;
--   "map"        : repli de la carte quand l'ecran de carte n'a pas d'etape connue.
-- Le zoo passe par ZooUI (un seul « MON ZOO ») et les achats par ShopUI : plus de catalogue ici.
-- Donnees fournies par le serveur (vue Progress) ; le client n'envoie que des identifiants (EquipSkin, Album).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local Theme = require(WildRush:WaitForChild("Theme"))
local ZStack = require(WildRush:WaitForChild("ZStack")) -- titre et croix au-dessus du panneau (ZIndex Global)
local HudLayout = require(WildRush:WaitForChild("HudLayout")) -- zone sure commune des panneaux (retour v98 S2)
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local AnimalConfig = require(WildRush:WaitForChild("AnimalConfig"))
local Variants = require(WildRush:WaitForChild("Variants"))
local Skins = require(WildRush:WaitForChild("Skins"))
local UiKit = require(script.Parent:WaitForChild("UiKit"))
local MenuSkin = require(WildRush:WaitForChild("MenuSkin")) -- identite des menus
local QuestModel = require(script.Parent:WaitForChild("QuestModel"))
local MenuKit = require(WildRush:WaitForChild("MenuKit")) -- interieur des panneaux (portraits, icones, etat vide)

local HubPanel = {}
HubPanel.__index = HubPanel

local ROW = UiKit.UI.PanelDeep -- style unique des menus (Theme.UI)
local STATE_COLOR = {
	done = Color3.fromRGB(60, 140, 80),
	current = Color3.fromRGB(225, 185, 45),
	locked = Color3.fromRGB(85, 85, 85),
}
local STATE_TEXT = { done = "FINI", current = "EN COURS", locked = "VERROUILLÉ" }

-- deps = { onClose(), equipSkin(species, skinId|nil) }
function HubPanel.new(gui, deps)
	local self = setmetatable({ deps = deps, gui = gui, mode = nil }, HubPanel)
	self.skinIsland, self.skinSpecies = 1, 1
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.BackgroundColor3 = UiKit.UI.Panel
	panel.BackgroundTransparency = 0
	panel.Visible = false
	panel.Active = true -- un toucher sur le panneau ne traverse jamais vers JOUER
	panel.ZIndex = 8
	panel.Parent = gui
	UiKit.round(panel, Theme.Radius.Panel)
	UiKit.stroke(panel, Theme.Stroke.Panel, UiKit.UI.PanelEdge)
	MenuSkin.panel(panel) -- identite : planches, cadre a equerres de laiton
	self.panel = panel
	ZStack.watch(panel) -- retour v95 R11 : sans cela la croix (ZIndex 1) restait derriere le panneau (ZIndex 8)
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, -76, 0, 44)
	title.Position = UDim2.new(0, 14, 0, 8)
	title.BackgroundTransparency = 1
	title.TextColor3 = UiKit.WHITE
	title.TextScaled = true
	UiKit.styleText(title)
	UiKit.limitText(title, 16, 30)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = panel
	MenuSkin.titleRibbon(title) -- identite : ruban rouge
	self.title = title
	local close =
		UiKit.button(panel, "Close", "X", UDim2.new(1, -56, 0, 8), UDim2.new(0, 48, 0, 48), UiKit.rgb(Theme.Button.Red))
	UiKit.closeImage(close) -- croix Blender (UIImages) si approuvee, sinon « X »
	close.Activated:Connect(function()
		deps.onClose()
	end)
	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.Position = UDim2.new(0.02, 0, 0, 64)
	list.Size = UDim2.new(0.96, 0, 1, -72)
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
	self.list = list
	self:Layout()
	return self
end

function HubPanel:IsOpen()
	return self.mode ~= nil
end

-- Zone sure commune (HudLayout.panel, retour v98 S2) : sous la barre Roblox ; portrait presque plein ecran, paysage centre.
function HubPanel:Layout()
	local size = self.gui.AbsoluteSize
	local P = HudLayout.panel(size.X, size.Y, UiKit.insets(), { frac = 0.62, maxW = 760, maxH = 680 })
	UiKit.place(self.panel, P)
end

function HubPanel:Clear()
	for _, child in ipairs(self.list:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

-- Ligne (menus interieur) : carte sombre a relief, icone ou portrait a gauche (decorate(row) facultatif), texte, bouton.
function HubPanel:Row(order, text, buttonText, onClick, enabled, decorate)
	local row = MenuKit.card(self.list, "Row" .. order, nil, ROW, { lip = 4 })
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -12, 0, 60)
	local left = 0
	if decorate then
		decorate(row)
		left = 56
	end
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(buttonText and 0.62 or 0.96, -left, 1, -4)
	label.Position = UDim2.new(0.02, left, 0, 0)
	label.BackgroundTransparency = 1
	label.TextColor3 = UiKit.WHITE
	label.TextScaled = true
	label.TextWrapped = true
	UiKit.styleText(label)
	UiKit.limitText(label, UiKit.MIN_TEXT, 22)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = text
	label.Parent = row
	if buttonText then
		local button = UiKit.button(
			row,
			"Action",
			buttonText,
			UDim2.new(0.65, 0, 0, 6),
			UDim2.new(0.34, -6, 0, 46),
			enabled and UiKit.rgb(Theme.Buttons.Blue.Face) or UiKit.rgb(Theme.Buttons.Off.Face)
		)
		button.AutoButtonColor = enabled
		button.Active = enabled == true -- Active suit l'etat (IMPL-BOUTONS)
		if enabled then
			button.Activated:Connect(onClick)
		end
	end
	return row
end

function HubPanel:Open(mode, progress)
	self.mode = mode
	self:Layout()
	self:Render(progress)
	MenuKit.popIn(self.panel) -- ouverture courte, echelle finale forcee
end

function HubPanel:Close()
	self.mode = nil
	self.panel.Visible = false
end

function HubPanel:Render(progress, mapShown)
	self:Clear()
	local mode = self.mode
	self.panel.Visible = mode ~= nil and not (mode == "map" and mapShown)
	if not self.panel.Visible then
		return
	end
	if not progress then
		self.title.Text = "CHARGEMENT…"
		return
	end
	if mode == "skins" then
		self:RenderSkins(progress)
	elseif mode == "map" then
		self:RenderMap(progress)
	end
end

-- Equipement : ile au choix, puis espece de l'ile, puis un bouton par skin possede et compatible.
function HubPanel:RenderSkins(progress)
	self.title.Text = "MES SKINS"
	local islands = table.clone(GameConfig.Zones)
	for _, zone in ipairs(GameConfig.DormantZones or {}) do
		table.insert(islands, zone)
	end
	self.skinIsland = math.clamp(self.skinIsland, 1, #islands)
	local island = islands[self.skinIsland]
	local speciesList = QuestModel.speciesOfIsland(Variants.Species, AnimalConfig.Animals, island)
	if #speciesList == 0 then
		speciesList = Variants.Species
	end
	self.skinSpecies = math.clamp(self.skinSpecies, 1, #speciesList)
	local species = speciesList[self.skinSpecies]
	self:Row(
		1,
		"ÎLE : " .. QuestModel.upper(GameConfig.ZoneNames[island] or island),
		"SUIVANTE",
		function()
			self.skinIsland = self.skinIsland % #islands + 1
			self.skinSpecies = 1
			self:Render(progress)
		end,
		true,
		function(row)
			MenuKit.icon(row, "IslandIcon", "carte", Theme.Palette.Olive, { x = 8, y = 8, w = 44, h = 44 }, "I")
		end
	)
	local speciesInfo = AnimalConfig.Animals[species]
	self:Row(
		2,
		"ANIMAL : " .. (speciesInfo and speciesInfo.DisplayName or species),
		"CHANGER",
		function()
			self.skinSpecies = self.skinSpecies % #speciesList + 1
			self:Render(progress)
		end,
		true,
		function(row)
			MenuKit.portrait(row, "Portrait", species, { x = 6, y = 6, w = 48, h = 48 }, {
				color = speciesInfo and speciesInfo.Color or nil,
				initial = speciesInfo and speciesInfo.DisplayName and string.sub(speciesInfo.DisplayName, 1, 1) or nil,
			})
		end
	)
	local ownedSkins = progress.Skins or {}
	local equipped = progress.EquippedSkins or {}
	local row = 2
	for _, skin in ipairs(Skins.List) do
		if Skins.canEquip(ownedSkins, species, skin.Id) then
			row += 1
			local isOn = equipped[species] == skin.Id
			self:Row(
				row,
				skin.Name .. (isOn and " (ÉQUIPÉ)" or ""),
				isOn and "RETIRER" or "ÉQUIPER",
				function()
					self.deps.equipSkin(species, (not isOn) and skin.Id or nil)
				end,
				true,
				function(r)
					MenuKit.icon(
						r,
						"SkinIcon",
						"pot_peinture",
						Theme.Palette.Pink,
						{ x = 8, y = 8, w = 44, h = 44 },
						"S"
					)
				end
			)
		end
	end
	if row == 2 then
		-- etat vide illustre : « Rien pour le moment » + « La boutique propose des skins. »
		local box = MenuKit.card(self.list, "Row3", nil, ROW, { lip = 0 })
		box.LayoutOrder = 3
		box.Size = UDim2.new(1, -12, 0, 170)
		local w = math.max(200, self.panel.AbsoluteSize.X * 0.96 - 32)
		MenuKit.empty(
			box,
			"EmptyState",
			"skins",
			{ x = 10, y = 8, w = w, h = 154 },
			"Aucun skin pour cet animal : la boutique en propose."
		)
	end
end

function HubPanel:RenderMap(progress)
	self.title.Text = "CARTE : " .. QuestModel.islandName(progress.Island, GameConfig.ZoneNames)
	for i, node in ipairs(progress.Map or {}) do
		local parts = {}
		for _, o in ipairs(node.Objectives or {}) do
			table.insert(parts, QuestModel.formatObjective(o))
		end
		local row = self:Row(i, string.format("%d. %s (%s)", node.Id, node.Name, STATE_TEXT[node.State] or ""))
		row.Name = "Node" .. tostring(node.Id)
		row.BackgroundColor3 = (STATE_COLOR[node.State] or STATE_COLOR.locked):Lerp(ROW, 0.6)
		if #parts > 0 then
			row.Size = UDim2.new(1, -12, 0, 56 + 22 * #parts)
			local label = row:FindFirstChildOfClass("TextLabel")
			if label then
				label.Text ..= "\n" .. table.concat(parts, "\n")
			end
		end
	end
end

return HubPanel
