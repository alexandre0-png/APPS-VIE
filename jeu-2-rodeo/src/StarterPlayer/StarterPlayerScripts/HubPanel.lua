-- HubPanel : panneau-liste simple du bateau (client). Trois usages seulement :
--   "collection" : ALBUM des variantes possedees (+ photos si le drapeau Launch PHOTO est allume) ;
--   "skins"      : equipement des skins possedes (ouvert depuis la boutique, bouton ÉQUIPER MES SKINS) ;
--   "map"        : repli de la carte quand l'ecran de carte n'a pas d'etape connue.
-- Le zoo passe par ZooUI (un seul « MON ZOO ») et les achats par ShopUI : plus de catalogue ici.
-- Donnees fournies par le serveur (vue Progress) ; le client n'envoie que des identifiants (EquipSkin, Album).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local Theme = require(WildRush:WaitForChild("Theme"))
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local AnimalConfig = require(WildRush:WaitForChild("AnimalConfig"))
local Variants = require(WildRush:WaitForChild("Variants"))
local Skins = require(WildRush:WaitForChild("Skins"))
local Launch = require(WildRush:WaitForChild("Launch"))
local UiKit = require(script.Parent:WaitForChild("UiKit"))
local QuestModel = require(script.Parent:WaitForChild("QuestModel"))

local HubPanel = {}
HubPanel.__index = HubPanel

local ROW = Color3.fromRGB(58, 44, 32) -- palette brune des autres panneaux
local STATE_COLOR = {
	done = Color3.fromRGB(60, 140, 80),
	current = Color3.fromRGB(225, 185, 45),
	locked = Color3.fromRGB(85, 85, 85),
}
local STATE_TEXT = { done = "FINI", current = "EN COURS", locked = "VERROUILLÉ" }

-- deps = { onClose(), equipSkin(species, skinId|nil), album(action, index) }
function HubPanel.new(gui, deps)
	local self = setmetatable({ deps = deps, gui = gui, mode = nil }, HubPanel)
	self.skinIsland, self.skinSpecies = 1, 1
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.BackgroundColor3 = UiKit.DARK
	panel.BackgroundTransparency = 0.05
	panel.Visible = false
	panel.Active = true -- un toucher sur le panneau ne traverse jamais vers JOUER
	panel.ZIndex = 8
	panel.Parent = gui
	UiKit.round(panel, 16)
	self.panel = panel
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
	self.title = title
	local close =
		UiKit.button(panel, "Close", "X", UDim2.new(1, -56, 0, 8), UDim2.new(0, 48, 0, 48), UiKit.rgb(Theme.Button.Red))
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

-- Portrait : presque plein ecran ; paysage : centre.
function HubPanel:Layout()
	local size = self.gui.AbsoluteSize
	if size.X < size.Y then
		self.panel.Position = UDim2.new(0.03, 0, 0.08, 0)
		self.panel.Size = UDim2.new(0.94, 0, 0.84, 0)
	else
		self.panel.Position = UDim2.new(0.2, 0, 0.1, 0)
		self.panel.Size = UDim2.new(0.6, 0, 0.8, 0)
	end
end

function HubPanel:Clear()
	for _, child in ipairs(self.list:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

function HubPanel:Row(order, text, buttonText, onClick, enabled)
	local row = Instance.new("Frame")
	row.Name = "Row" .. order
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -12, 0, 56)
	row.BackgroundColor3 = ROW
	row.Parent = self.list
	UiKit.round(row, 10)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(buttonText and 0.62 or 0.96, 0, 1, 0)
	label.Position = UDim2.new(0.02, 0, 0, 0)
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
			UDim2.new(0.34, 0, 0, 44),
			enabled and Color3.fromRGB(45, 125, 190) or Color3.fromRGB(80, 80, 80)
		)
		button.AutoButtonColor = enabled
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
	if mode == "collection" then
		self:RenderCollection(progress)
	elseif mode == "skins" then
		self:RenderSkins(progress)
	elseif mode == "map" then
		self:RenderMap(progress)
	end
end

function HubPanel:RenderCollection(progress)
	local owned = {}
	for _, id in ipairs(progress.Variants or {}) do
		owned[id] = true
	end
	local have, total = 0, 0
	for _, species in ipairs(Variants.Species) do
		local ownedCount, count = Variants.ownedCount(progress.Variants, species)
		have += ownedCount
		total += count
	end
	self.title.Text = string.format("ALBUM %d/%d", have, total)
	local row = 1
	if Launch.on("PHOTO") then
		-- photos sauvegardees (serveur), les plus recentes d'abord
		local album = progress.Album or {}
		self:Row(row, string.format("PHOTOS : %d/50", #album))
		for i = #album, math.max(1, #album - 4), -1 do
			row += 1
			local e = album[i]
			self:Row(
				row,
				string.format("PHOTO : %s (%d m)", string.upper(e.Species), e.Distance or 0),
				"SUPPRIMER",
				function()
					self.deps.album("Delete", i)
				end,
				true
			)
		end
	end
	for _, species in ipairs(Variants.Species) do
		local ownedCount, count = Variants.ownedCount(progress.Variants, species)
		local info = AnimalConfig.Animals[species]
		row += 1
		self:Row(row, string.format("%s : %d/%d", QuestModel.upper(info.DisplayName), ownedCount, count))
		for _, variant in ipairs(Variants.List[species]) do
			row += 1
			local rarityName = GameConfig.Variants.RarityNames[variant.Rarity]
			if owned[variant.Id] then
				self:Row(row, string.format("%s (%s)", variant.Name, rarityName))
			else
				self:Row(row, string.format("??? (%s)", rarityName))
			end
		end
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
	self:Row(1, "ÎLE : " .. QuestModel.upper(GameConfig.ZoneNames[island] or island), "SUIVANTE", function()
		self.skinIsland = self.skinIsland % #islands + 1
		self.skinSpecies = 1
		self:Render(progress)
	end, true)
	local speciesInfo = AnimalConfig.Animals[species]
	self:Row(2, "ANIMAL : " .. (speciesInfo and speciesInfo.DisplayName or species), "CHANGER", function()
		self.skinSpecies = self.skinSpecies % #speciesList + 1
		self:Render(progress)
	end, true)
	local ownedSkins = progress.Skins or {}
	local equipped = progress.EquippedSkins or {}
	local row = 2
	for _, skin in ipairs(Skins.List) do
		if Skins.canEquip(ownedSkins, species, skin.Id) then
			row += 1
			local isOn = equipped[species] == skin.Id
			self:Row(row, skin.Name .. (isOn and " (ÉQUIPÉ)" or ""), isOn and "RETIRER" or "ÉQUIPER", function()
				self.deps.equipSkin(species, (not isOn) and skin.Id or nil)
			end, true)
		end
	end
	if row == 2 then
		self:Row(3, "Aucun skin pour cet animal : la boutique en propose.")
	end
end

function HubPanel:RenderMap(progress)
	self.title.Text = "CARTE : " .. QuestModel.islandName(progress.Island, GameConfig.ZoneNames)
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
