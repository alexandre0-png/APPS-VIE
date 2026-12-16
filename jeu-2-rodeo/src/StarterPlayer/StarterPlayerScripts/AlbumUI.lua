-- AlbumUI : l'ALBUM des animaux (refonte C2, regle R42). Un vrai album de photos : grille de vignettes des especes des
-- 5 iles, compteur « n/51 découvertes », filtres par ile, pages, fiche detaillee au clic.
--   * espece capturee : apercu 3D (ViewportFrame) du modele approuve (ReplicatedStorage.WildRushShopPreview, nom =
--     espece) ou de la forme de repli coloree (ShopPreview.Fallbacks.mount), badge variante / doree ;
--   * espece rencontree ou inconnue : silhouette sombre dessinee + « ? » (nom seulement si rencontree).
-- Budget : au plus AlbumModel.MAX_VIEWPORTS apercus 3D actifs (grille + fiche), tous detruits au changement de page, de
-- filtre et a la fermeture ; une seule boucle de rotation, branchee tant que l'album est ouvert.
-- Donnees : vue Progress (Discovered, Seen, Variants, Zoo) ; n'envoie rien au serveur.
--   * vignette d'espece Blender (UIImages.Species, lot art4) quand elle existe : image plate « PhotoImage » a la place
--     de l'apercu 3D (moins couteux, hors budget des ViewportFrame) ; sinon ViewportFrame comme avant.
-- NON VERIFIE hors Studio : le rendu reel des ViewportFrame ; structure, textes et budget testes sous Lune (mocks).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local AlbumModel = require(WildRush:WaitForChild("AlbumModel"))
local VariantSeen = require(WildRush:WaitForChild("VariantSeen")) -- variantes pas encore vues : « NOUVEAU » (D2c)
local ShopPreview = require(WildRush:WaitForChild("ShopPreview"))
local VariantPalette = require(WildRush:WaitForChild("VariantPalette"))
local Theme = require(WildRush:WaitForChild("Theme"))
local HudLayout = require(WildRush:WaitForChild("HudLayout")) -- zone sure commune (retour v98 S2)
local UiKit = require(script.Parent:WaitForChild("UiKit"))

local AlbumUI = {}
AlbumUI.__index = AlbumUI
-- Retour v95 R9 (« les variantes tournent sur elles-memes ») : les vignettes de la grille sont IMMOBILES (vue de 3/4) ;
-- seul l'apercu de la fiche detaillee tourne, lentement, autour du centre de sa boite (jamais autour d'un pivot excentre).
AlbumUI.SPIN_SPEED = 0.25

local Z = 30 -- au-dessus du bateau, sous le message (60)

local function setZ(root)
	root.ZIndex = Z
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("GuiObject") then
			local depth, node = 0, d
			while node and node ~= root do
				depth += 1
				node = node.Parent
			end
			d.ZIndex = Z + depth
		end
	end
end

-- Grand bouton fermer ✕ dessine (deux barres croisees), >= 48 px. Nom « Close » (manette : B).
local function closeButton(parent, onClick)
	local b = UiKit.bigButton(parent, "Close", "", "Red", true, 20)
	b.Size = UDim2.fromOffset(52, 52)
	if UiKit.closeImage(b) then
		b.Activated:Connect(onClick)
		return b
	end
	for i, rot in ipairs({ 45, -45 }) do
		UiKit.shape(b, "Bar" .. i, UiKit.WHITE, UDim2.fromScale(0.5, 0.46), UDim2.fromScale(0.62, 0.14), rot, 3)
	end
	b.Activated:Connect(onClick)
	return b
end

function AlbumUI.new(gui, deps)
	local self = setmetatable({
		gui = gui,
		deps = deps or {},
		open = false,
		island = AlbumModel.ALL,
		page = 1,
		viewports = {}, -- ViewportFrame actifs (budget)
		spinners = {},
		conn = nil,
		selected = nil,
		signature = nil,
	}, AlbumUI)
	local root = Instance.new("Frame")
	root.Name = "AlbumRoot"
	root.BackgroundColor3 = UiKit.UI.Veil
	root.BackgroundTransparency = 0.45
	root.Size = UDim2.fromScale(1, 1)
	root.Visible = false
	root.Active = true
	root.Parent = gui
	self.root = root
	local panel = UiKit.panel(root, "AlbumPanel")
	self.panel = panel
	local title, titleText = UiKit.titleBar(panel, "AlbumTitle", "Album", 26)
	title.Position = UDim2.fromOffset(12, 10)
	self.titleBar, self.titleText = title, titleText
	self.counter = UiKit.text(panel, "Counter", "", 18, UiKit.UI.Coin, Enum.TextXAlignment.Left)
	self.close = closeButton(panel, function()
		if self.deps.onClose then
			self.deps.onClose()
		else
			self:Close()
		end
	end)
	-- filtres par ile (defilement horizontal)
	local tabs = Instance.new("ScrollingFrame")
	tabs.Name = "Filters"
	tabs.BackgroundTransparency = 1
	tabs.BorderSizePixel = 0
	tabs.ScrollBarThickness = 4
	tabs.ScrollingDirection = Enum.ScrollingDirection.X
	tabs.AutomaticCanvasSize = Enum.AutomaticSize.X
	tabs.CanvasSize = UDim2.new(0, 0, 0, 0)
	tabs.Parent = panel
	local tl = Instance.new("UIListLayout")
	tl.FillDirection = Enum.FillDirection.Horizontal
	tl.Padding = UDim.new(0, 8)
	tl.SortOrder = Enum.SortOrder.LayoutOrder
	tl.Parent = tabs
	self.tabs = tabs
	-- grille et pages
	local grid = Instance.new("Frame")
	grid.Name = "Grid"
	grid.BackgroundTransparency = 1
	grid.Parent = panel
	self.grid = grid
	self.empty = UiKit.text(panel, "Empty", AlbumModel.EMPTY_TEXT, 22, UiKit.UI.TitleText, Enum.TextXAlignment.Center)
	self.empty.Visible = false
	local pager = Instance.new("Frame")
	pager.Name = "Pager"
	pager.BackgroundTransparency = 1
	pager.Parent = panel
	self.pager = pager
	self.prev = UiKit.bigButton(pager, "PrevPage", "", "Blue", true, 20)
	UiKit.chevron(self.prev, -1)
	self.next = UiKit.bigButton(pager, "NextPage", "", "Blue", true, 20)
	UiKit.chevron(self.next, 1)
	self.pageText = UiKit.text(pager, "PageText", "", 18, UiKit.UI.Text, Enum.TextXAlignment.Center)
	self.prev.Activated:Connect(function()
		self:SetPage(self.page - 1)
	end)
	self.next.Activated:Connect(function()
		self:SetPage(self.page + 1)
	end)
	-- fiche detaillee (au-dessus de la grille)
	local detail = UiKit.panel(panel, "Detail", UiKit.UI.PanelDeep)
	detail.Visible = false
	self.detail = detail
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if self.open then
			self:Render(self.progress, true)
		end
	end)
	return self
end

function AlbumUI:IsOpen()
	return self.open
end

-- ===== apercus 3D (budget) =====

function AlbumUI:_clearViewports()
	for _, vf in ipairs(self.viewports) do
		vf:Destroy()
	end
	self.viewports = {}
	self.spinners = {}
end

function AlbumUI:ViewportCount()
	local n = 0
	for _, vf in ipairs(self.viewports) do
		if vf.Parent ~= nil then
			n += 1
		end
	end
	return n
end

local function fallbackModel(colors)
	local model = Instance.new("Model")
	local palette = {
		Main = Color3.fromRGB(colors.Main[1], colors.Main[2], colors.Main[3]),
		Dark = Color3.fromRGB(colors.Dark[1], colors.Dark[2], colors.Dark[3]),
		Light = Color3.fromRGB(colors.Light[1], colors.Light[2], colors.Light[3]),
	}
	for _, def in ipairs(ShopPreview.Fallbacks.mount) do
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.Material = Enum.Material.SmoothPlastic
		p.Size = Vector3.new(def.Size[1], def.Size[2], def.Size[3])
		p.CFrame = CFrame.new(def.Pos[1], def.Pos[2], def.Pos[3])
		p.Color = palette[def.Color] or palette.Main
		p.Parent = model
	end
	return model
end

-- Apercu 3D d'une fiche capturee dans `parent`. Refuse au-dela du budget. Ne leve jamais d'erreur.
-- Vignette d'espece approuvee (UIImages.Species[id]) ; nil si absente (l'appelant pose alors l'apercu 3D).
local function speciesImage(parent, entry)
	local id = UiKit.UIImages.Species[entry.Id]
	if type(id) ~= "string" then
		return nil
	end
	local img = Instance.new("ImageLabel")
	img.Name = "PhotoImage"
	img.BackgroundTransparency = 1
	img.BorderSizePixel = 0
	img.Active = false
	img.Image = id
	img.ScaleType = Enum.ScaleType.Fit
	img.Size = UDim2.fromScale(1, 1)
	img.Parent = parent
	return img
end

-- Variante montree par une fiche : la plus rare possedee (derniere de la liste ordonnee), sinon nil (base).
local function bestVariant(entry)
	return entry.Variants and entry.Variants[#entry.Variants] or nil
end

-- variant : variante a montrer (nil = la meilleure possedee) ; spin : l'apercu tourne lentement (fiche seulement).
function AlbumUI:_viewport(parent, entry, variant, spin)
	if #self.viewports >= AlbumModel.MAX_VIEWPORTS then
		return nil
	end
	local best = variant or bestVariant(entry)
	local colors = best and best.Colors or { Main = entry.Color, Dark = entry.Color, Light = entry.Color }
	local vf = Instance.new("ViewportFrame")
	vf.Name = "Photo3D"
	vf.Size = UDim2.fromScale(1, 1)
	vf.BackgroundTransparency = 1
	vf.Ambient = Color3.fromRGB(150, 150, 160)
	vf.LightColor = Color3.fromRGB(255, 244, 225)
	vf.LightDirection = Vector3.new(-1, -1.5, -0.6)
	vf.Parent = parent
	table.insert(self.viewports, vf)
	pcall(function()
		local folder = ReplicatedStorage:FindFirstChild(ShopPreview.FOLDER)
		local template = folder and folder:FindFirstChild(entry.Id)
		local model
		if template then
			model = template:Clone()
			-- couleurs EXACTES de la variante (meme recoloration qu'en course : VariantPalette.recolor)
			if best and best.Key ~= "Base" then
				VariantPalette.recolor(model, entry.Id, best, Color3.fromRGB)
			end
		else
			model = fallbackModel(colors)
		end
		model.Parent = vf
		local cf, size = model:GetBoundingBox()
		local camera = Instance.new("Camera")
		camera.FieldOfView = 40
		camera.Parent = vf
		vf.CurrentCamera = camera
		local radius = math.max(size.X, size.Y, size.Z) * 1.1 / math.tan(math.rad(20)) * 0.7
		local sp =
			{ Camera = camera, Center = cf.Position, Radius = radius, Height = size.Y * 0.35, Angle = math.rad(35) }
		camera.CFrame = CFrame.lookAt(
			sp.Center + Vector3.new(math.sin(sp.Angle) * radius, sp.Height, math.cos(sp.Angle) * radius),
			sp.Center
		)
		if spin then
			table.insert(self.spinners, sp)
		end
	end)
	return vf
end

function AlbumUI:_spin(on)
	if self.conn then
		self.conn:Disconnect()
		self.conn = nil
	end
	if on then
		self.conn = RunService.Heartbeat:Connect(function(dt)
			for _, sp in ipairs(self.spinners) do
				sp.Angle += dt * AlbumUI.SPIN_SPEED
				sp.Camera.CFrame = CFrame.lookAt(
					sp.Center + Vector3.new(math.sin(sp.Angle) * sp.Radius, sp.Height, math.cos(sp.Angle) * sp.Radius),
					sp.Center
				)
			end
		end)
	end
end

-- ===== mise en page =====

function AlbumUI:Layout()
	local size = self.gui.AbsoluteSize
	local w, h = size.X, size.Y
	local portrait = w < h
	-- zone sure commune (HudLayout.panel, retour v98 S2) : sous la barre Roblox (inset reel, plus de 64 px en dur)
	local P = HudLayout.panel(w, h, UiKit.insets(), { frac = portrait and 1 or 0.72, maxW = 980, maxH = 900 })
	local pw, ph, px, py = P.w, P.h, P.x, P.y
	self.panel.Position = UDim2.fromOffset(px, py)
	self.panel.Size = UDim2.fromOffset(pw, ph)
	local m = 12
	self.close.Position = UDim2.new(1, -(52 + m), 0, m - 2)
	self.titleBar.Size = UDim2.fromOffset(math.min(pw - 52 - 3 * m, 360), 48)
	self.titleText.TextSize = Theme.textSize("Title", h)
	self.counter.Position = UDim2.fromOffset(m + 4, 62)
	self.counter.Size = UDim2.new(1, -2 * m, 0, 24)
	self.tabs.Position = UDim2.fromOffset(m, 90)
	self.tabs.Size = UDim2.new(1, -2 * m, 0, 52)
	local gridTop, pagerH = 150, 56
	self.grid.Position = UDim2.fromOffset(m, gridTop)
	self.grid.Size = UDim2.new(1, -2 * m, 1, -(gridTop + pagerH + m))
	self.empty.Position = UDim2.fromOffset(m, gridTop)
	self.empty.Size = UDim2.new(1, -2 * m, 0, 40)
	self.pager.Position = UDim2.new(0, m, 1, -(pagerH + m - 4))
	self.pager.Size = UDim2.new(1, -2 * m, 0, pagerH - 4)
	self.prev.Size = UDim2.fromOffset(64, pagerH - 8)
	self.next.Size = UDim2.fromOffset(64, pagerH - 8)
	self.next.Position = UDim2.new(1, -64, 0, 0)
	self.pageText.Position = UDim2.fromOffset(72, 0)
	self.pageText.Size = UDim2.new(1, -144, 1, -6)
	self.detail.Position = UDim2.fromOffset(m, 62)
	self.detail.Size = UDim2.new(1, -2 * m, 1, -(62 + m))
	return AlbumModel.grid(pw - 2 * m, ph - gridTop - pagerH - m)
end

-- ===== rendu =====

-- Silhouette sombre dessinee (corps, tete, pattes) + gros « ? » : espece pas encore capturee.
local function silhouette(parent)
	local dark = Color3.fromRGB(28, 34, 44)
	UiKit.shape(parent, "Body", dark, UDim2.fromScale(0.5, 0.52), UDim2.fromScale(0.56, 0.3), 0, 10)
	UiKit.shape(parent, "Head", dark, UDim2.fromScale(0.78, 0.38), UDim2.fromScale(0.22, 0.22), 0, 8)
	for i, x in ipairs({ 0.3, 0.42, 0.58, 0.7 }) do
		UiKit.shape(parent, "Leg" .. i, dark, UDim2.fromScale(x, 0.74), UDim2.fromScale(0.07, 0.2), 0, 3)
	end
	local q = UiKit.text(parent, "Unknown", "?", 34, UiKit.UI.TitleText, Enum.TextXAlignment.Center)
	q.Size = UDim2.fromScale(1, 1)
end

function AlbumUI:_cell(entry, x, y, g)
	local captured = entry.Captured
	local card = UiKit.card(self.grid, "Cell_" .. entry.Id, captured and UiKit.UI.Card or UiKit.UI.CardDull)
	card.Position = UDim2.fromOffset(x, y)
	card.Size = UDim2.fromOffset(g.Cell, g.CellH)
	local photo = Instance.new("Frame")
	photo.Name = "Photo"
	photo.BackgroundColor3 = captured and Color3.fromRGB(196, 232, 250) or Color3.fromRGB(80, 96, 112)
	photo.BorderSizePixel = 0
	photo.Position = UDim2.fromOffset(6, 6)
	photo.Size = UDim2.new(1, -12, 0, g.Cell - 12)
	photo.Parent = card
	UiKit.round(photo, 10)
	if captured then
		local best = bestVariant(entry)
		local plain = best == nil or best.Key == "Base"
		if not (plain and speciesImage(photo, entry)) then
			self:_viewport(photo, entry) -- immobile (retour v95 R9)
		end
	else
		silhouette(photo)
		if entry.Locked then
			-- U4 (retours v103) : espece d'une ile pas encore ouverte : silhouette « ? » et l'ile a debloquer, jamais sa peau
			local lock = UiKit.text(photo, "Locked", "Île fermée", 16, UiKit.WHITE, Enum.TextXAlignment.Center)
			lock.TextWrapped = false
			lock.TextTruncate = Enum.TextTruncate.AtEnd
			lock.Position = UDim2.new(0, 2, 1, -22)
			lock.Size = UDim2.new(1, -4, 0, 20)
		end
	end
	local name = UiKit.text(card, "Name", entry.Name, 16, UiKit.UI.CardText, Enum.TextXAlignment.Center)
	name.TextStrokeTransparency = 1
	name.TextWrapped = false
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.Position = UDim2.new(0, 4, 1, -24)
	name.Size = UDim2.new(1, -8, 0, 22)
	-- badge SIMPLE de rarete (Rare / Épique / Légendaire) ; compteur unique de variantes sous le nom
	local badge = AlbumModel.badgeFor(entry.TopRarity)
	if badge then
		local pill = UiKit.text(card, "Badge", badge.Text, 16, UiKit.WHITE, Enum.TextXAlignment.Center)
		pill.BackgroundTransparency = 0
		pill.BackgroundColor3 = UiKit.rgb(badge.Color)
		pill.TextWrapped = false
		pill.Position = UDim2.fromOffset(4, 4)
		pill.Size = UDim2.fromOffset(math.min(g.Cell - 8, 96), 22)
		UiKit.round(pill, 10)
	end
	if captured and entry.HasNew then
		-- D2c : variante capturee pas encore vue (enclos, habitat ou fiche jamais ouverts depuis)
		local tag = UiKit.text(card, "NewTag", "NOUVEAU", 16, UiKit.WHITE, Enum.TextXAlignment.Center)
		tag.BackgroundTransparency = 0
		tag.BackgroundColor3 = Color3.fromRGB(230, 36, 36)
		tag.TextWrapped = false
		tag.AnchorPoint = Vector2.new(1, 0)
		tag.Position = UDim2.new(1, -4, 0, 4)
		tag.Size = UDim2.fromOffset(math.min(g.Cell - 8, 92), 22)
		UiKit.round(tag, 10)
	end
	if captured and entry.VariantsTotal > 1 then
		local vc = UiKit.text(
			photo,
			"VariantCount",
			string.format("%d/%d", entry.VariantsOwned, entry.VariantsTotal),
			16,
			UiKit.WHITE,
			Enum.TextXAlignment.Right
		)
		vc.Position = UDim2.new(0, 4, 1, -22)
		vc.Size = UDim2.new(1, -8, 0, 20)
	end
	local hit = Instance.new("TextButton")
	hit.Name = "Open_" .. entry.Id
	hit.Text = ""
	hit.BackgroundTransparency = 1
	hit.Size = UDim2.fromScale(1, 1)
	hit.Parent = card
	hit.Activated:Connect(function()
		self:ShowDetail(entry)
	end)
	return card
end

function AlbumUI:_renderTabs(entries)
	for _, c in ipairs(self.tabs:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	for i, f in ipairs(AlbumModel.filters(entries)) do
		local on = f.Id == self.island
		local b = UiKit.bigButton(
			self.tabs,
			"Filter_" .. f.Id,
			string.format("%s %d/%d", f.Name, f.Have, f.Total),
			on and "Gold" or "Blue",
			true,
			18
		)
		b.TextWrapped = false
		b.LayoutOrder = i
		b.Size = UDim2.fromOffset(math.max(120, 12 * #f.Name + 64), 44)
		b.Activated:Connect(function()
			self.island = f.Id
			self.page = 1
			self:Render(self.progress, true)
		end)
	end
end

-- Signature de la vue (evite de recreer les apercus 3D a chaque vue Progress identique).
local function signature(entries, island, page, w, h)
	local parts = { island, tostring(page), tostring(w), tostring(h) }
	for _, e in ipairs(entries) do
		table.insert(
			parts,
			e.State .. (e.Badge or "") .. e.VariantsOwned .. ":" .. e.HabitatLevel .. (e.HasNew and "N" or "")
		)
	end
	return table.concat(parts, "|")
end

function AlbumUI:Render(progress, force)
	self.progress = progress
	if not self.open then
		return
	end
	local entries = AlbumModel.entries(progress)
	local ownedList = type(progress) == "table" and progress.Variants or {}
	for _, e in ipairs(entries) do
		e.HasNew = e.Captured and VariantSeen.hasNew(VariantSeen.shared, ownedList, e.Id) or false
	end
	local size = self.gui.AbsoluteSize
	local sig = signature(entries, self.island, self.page, size.X, size.Y)
	if not force and sig == self.signature then
		return
	end
	self.signature = sig
	self.entries = entries
	local g = self:Layout()
	self:_clearViewports()
	for _, c in ipairs(self.grid:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local have, total, text = AlbumModel.counter(entries)
	self.counter.Text = text
	self.empty.Visible = have == 0
	self:_renderTabs(entries)
	local list = AlbumModel.filter(entries, self.island)
	local pageList, page, pages = AlbumModel.page(list, self.page, g.PerPage)
	self.page = page
	local top = have == 0 and 44 or 0
	for i, e in ipairs(pageList) do
		local col = (i - 1) % g.Columns
		local row = math.floor((i - 1) / g.Columns)
		self:_cell(e, col * (g.Cell + g.Gap), top + row * (g.CellH + g.Gap), g)
	end
	self.pageText.Text = string.format("Page %d/%d", page, pages)
	self.prev.Visible = page > 1
	self.next.Visible = page < pages
	if self.selected then
		self:ShowDetail(self.selected)
	end
	setZ(self.root)
	return have, total
end

function AlbumUI:SetPage(p)
	self.page = p
	self:Render(self.progress, true)
end

-- Fiche detaillee : grande vignette, nom, rarete, capture, habitat, variantes, bouton Retour.
function AlbumUI:ShowDetail(entry, variant)
	local d = AlbumModel.detail(entry)
	if not d then
		return
	end
	if not self.selected or self.selected.Id ~= entry.Id then
		self.selectedVariant = nil
	end
	self.selected = entry
	if variant then
		self.selectedVariant = variant
	end
	if self.detailVf then
		local s = self.spinners
		for i = #s, 1, -1 do
			if s[i].Camera and s[i].Camera.Parent == self.detailVf then
				table.remove(s, i)
			end
		end
		pcall(self.detailVf.Destroy, self.detailVf)
	end
	local detail = self.detail
	if self.detailVf then
		local i = table.find(self.viewports, self.detailVf)
		if i then
			table.remove(self.viewports, i)
		end
		self.detailVf = nil
	end
	for _, c in ipairs(detail:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	-- budget : la grille garde au plus MAX_VIEWPORTS - 1 apercus (AlbumModel.grid), la fiche prend le dernier
	detail.Visible = true
	self.grid.Visible = false
	self.pager.Visible = false
	-- ecran bas (telephone en paysage) : photo plus basse, legende masquee, pour garder Retour visible
	local dh = detail.AbsoluteSize.Y
	local frac = dh < 420 and 0.42 or 0.6
	local big = Instance.new("Frame")
	big.Name = "BigPhoto"
	big.BackgroundColor3 = entry.Captured and Color3.fromRGB(196, 232, 250) or Color3.fromRGB(80, 96, 112)
	big.BorderSizePixel = 0
	big.Position = UDim2.fromOffset(12, 12)
	big.Size = UDim2.new(0.42, -12, frac, -12)
	big.SizeConstraint = Enum.SizeConstraint.RelativeXY
	big.Parent = detail
	UiKit.round(big, 14)
	UiKit.stroke(big, 2, UiKit.UI.PanelEdge)
	if entry.Captured then
		local shown = self.selectedVariant or bestVariant(entry)
		if not ((shown == nil or shown.Key == "Base") and speciesImage(big, entry)) then
			self.detailVf = self:_viewport(big, entry, shown, true) -- rotation lente et propre (fiche seulement)
		end
	else
		silhouette(big)
	end
	local title = UiKit.text(detail, "DetailTitle", d.Title, 26, UiKit.UI.TitleText)
	title.Position = UDim2.new(0.42, 12, 0, 12)
	title.Size = UDim2.new(0.58, -24, 0, 40)
	for i, line in ipairs(d.Lines) do
		local l = UiKit.text(detail, "Line" .. i, line, 18, UiKit.UI.Text)
		l.Position = UDim2.new(0.42, 12, 0, 56 + (i - 1) * 30)
		l.Size = UDim2.new(0.58, -24, 0, 28)
	end
	-- TOUTES les variantes de l'espece (retour v95 R9) : pastilles de couleur pour les variantes possedees (clic =
	-- apercu), silhouette « ? » pour les autres ; un seul compteur et une legende courte (variantes groupees par espece).
	-- D2c : la fiche montre une fois les variantes nouvelles, puis elles sont vues (enclos et habitat compris)
	if self.freshFor ~= entry.Id then
		self.freshFor = entry.Id
		local ownedList = type(self.progress) == "table" and self.progress.Variants or {}
		self.fresh = VariantSeen.setOf(VariantSeen.consume(VariantSeen.shared, ownedList, entry.Id))
	end
	local rows = AlbumModel.variantRows(entry, self.fresh)
	if #rows > 1 then
		local head = UiKit.text(detail, "VariantCounter", AlbumModel.variantCounter(entry), 18, UiKit.UI.Coin)
		head.Position = UDim2.new(0, 12, frac, 6)
		head.Size = UDim2.new(1, -24, 0, 24)
		local strip = Instance.new("ScrollingFrame")
		strip.Name = "VariantStrip"
		strip.BackgroundTransparency = 1
		strip.BorderSizePixel = 0
		strip.ScrollBarThickness = 4
		strip.ScrollingDirection = Enum.ScrollingDirection.X
		strip.AutomaticCanvasSize = Enum.AutomaticSize.X
		strip.CanvasSize = UDim2.new(0, 0, 0, 0)
		strip.Position = UDim2.new(0, 12, frac, 32)
		strip.Size = UDim2.new(1, -24, 0, 76)
		strip.Parent = detail
		local list = Instance.new("UIListLayout")
		list.FillDirection = Enum.FillDirection.Horizontal
		list.Padding = UDim.new(0, 8)
		list.SortOrder = Enum.SortOrder.LayoutOrder
		list.Parent = strip
		for i, row in ipairs(rows) do
			local chip = Instance.new("TextButton")
			chip.Name = "Variant_" .. row.Key
			chip.LayoutOrder = i
			chip.Text = ""
			chip.AutoButtonColor = row.Owned
			chip.Size = UDim2.fromOffset(64, 68)
			chip.BackgroundColor3 = row.Owned and UiKit.rgb(row.Colors.Main) or Color3.fromRGB(28, 34, 44)
			chip.Parent = strip
			UiKit.round(chip, 10)
			local shown = self.selectedVariant or bestVariant(entry)
			UiKit.stroke(chip, (shown and shown.Id == row.Id) and 4 or 2, UiKit.UI.PanelEdge)
			if row.Owned then
				UiKit.shape(
					chip,
					"Accent",
					UiKit.rgb(row.Colors.Dark),
					UDim2.fromScale(0.5, 0.36),
					UDim2.fromScale(0.42, 0.3),
					0,
					8
				)
				chip.Activated:Connect(function()
					self:ShowDetail(entry, row.Variant)
				end)
			else
				local q = UiKit.text(chip, "Unknown", "?", 24, UiKit.UI.TitleText, Enum.TextXAlignment.Center)
				q.Size = UDim2.new(1, 0, 0.7, 0)
			end
			if row.Badge then
				local dot = UiKit.shape(
					chip,
					"Rarity",
					UiKit.rgb(row.Badge.Color),
					UDim2.new(1, -9, 0, 9),
					UDim2.fromOffset(12, 12),
					0,
					6
				)
				dot.Name = "Rarity"
			end
			if row.New then
				local tag = UiKit.text(chip, "NewTag", "NOUVEAU", 16, UiKit.WHITE, Enum.TextXAlignment.Center)
				tag.BackgroundTransparency = 0
				tag.BackgroundColor3 = Color3.fromRGB(230, 36, 36)
				tag.TextWrapped = false
				tag.TextScaled = true
				tag.Position = UDim2.fromOffset(2, 2)
				tag.Size = UDim2.new(1, -4, 0, 18)
				UiKit.round(tag, 6)
			end
			local n =
				UiKit.text(chip, "Name", row.Owned and row.Name or "?", 16, UiKit.WHITE, Enum.TextXAlignment.Center)
			n.TextWrapped = false
			n.TextTruncate = Enum.TextTruncate.AtEnd
			n.Position = UDim2.new(0, 2, 1, -20)
			n.Size = UDim2.new(1, -4, 0, 18)
		end
		local legend = UiKit.text(detail, "Legend", AlbumModel.LEGEND, 16, UiKit.UI.TextMuted)
		legend.TextWrapped = true
		legend.Position = UDim2.new(0, 12, frac, 112)
		legend.Size = UDim2.new(1, -24, 0, 40)
		legend.Visible = dh >= 420
	end
	local back = UiKit.bigButton(detail, "Back", "Retour", "Back", true, 24)
	back.Position = UDim2.new(0, 12, 1, -68)
	back.Size = UDim2.new(1, -24, 0, 56)
	back.Activated:Connect(function()
		self:HideDetail()
	end)
	setZ(self.root)
end

function AlbumUI:HideDetail()
	self.freshFor, self.fresh = nil, nil
	self.selected = nil
	self.selectedVariant = nil
	self.detail.Visible = false
	self.grid.Visible = true
	self.pager.Visible = true
	self:Render(self.progress, true) -- la grille retrouve ses apercus (budget de page)
end

function AlbumUI:Open(progress)
	self.open = true
	self.selected = nil
	self.detail.Visible = false
	self.grid.Visible = true
	self.pager.Visible = true
	self.root.Visible = true
	self.signature = nil
	self:Render(progress, true)
	self:_spin(true)
	UiKit.popIn(self.panel)
end

function AlbumUI:Close()
	self.freshFor, self.fresh = nil, nil
	self.open = false
	self.selected = nil
	self.root.Visible = false
	self:_spin(false)
	self:_clearViewports()
	for _, c in ipairs(self.grid:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	self.signature = nil
end

return AlbumUI
