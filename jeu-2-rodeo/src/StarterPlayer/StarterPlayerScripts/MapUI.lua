-- MapUI : ecran Carte de l'ile (style du jeu de reference) : mer bleue, ile grise, TRAJET jaune entre les etapes
-- (cases vertes cochees pour les niveaux faits, cadenas pour les verrouilles, etape courante mise en valeur, bateau sur
-- la route) et panneau du bas : « Prochain arret », recompense d'exploration, checklist des objectifs, Retour / Jouer.
-- Dessine uniquement ce que le serveur envoie (Progress.view.Map) ; n'envoie rien (Jouer et Retour sont des rappels).
-- Le modele 3D de l'ile (ReplicatedStorage.WildRush.IslandMap) est utilise s'il existe, sinon une ile dessinee.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local Theme = require(WildRush:WaitForChild("Theme"))
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local MapModel = require(script.Parent:WaitForChild("MapModel"))
local QuestModel = require(script.Parent:WaitForChild("QuestModel"))
local CrateUI = require(script.Parent:WaitForChild("CrateUI"))

local MapUI = {}
MapUI.__index = MapUI

-- centres (x, y) des noeuds du modele 3D, en studs (meme repere que l'ancienne vue de carte)
local MODEL_NODES = { { 0, -20 }, { 11, -9 }, { -8, 1 }, { 7, 11 }, { -1, 21 } }

local FONT = (function()
	local ok, font = pcall(function()
		return Enum.Font[Theme.Font]
	end)
	return ok and font or Enum.Font.GothamBold
end)()
local function rgb(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end
local function styleText(obj)
	obj.Font = FONT
	obj.TextStrokeColor3 = rgb(Theme.Palette.Outline)
	obj.TextStrokeTransparency = Theme.TextStrokeTransparency
end
local function round(instance, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end
local function limit(obj, minSize, maxSize)
	local c = Instance.new("UITextSizeConstraint")
	c.MinTextSize = minSize
	c.MaxTextSize = maxSize
	c.Parent = obj
end

local SEA = rgb(Theme.Palette.Sea)
local ISLAND = rgb(Theme.Palette.IslandGrey)
local PATH = rgb(Theme.Palette.PathYellow)
local GREEN = rgb(Theme.Palette.CheckGreen)
local LOCK = rgb(Theme.Palette.LockGrey)
local DARK = rgb(Theme.Palette.Outline)
local WHITE = rgb(Theme.Palette.White)
local BRICK = rgb(Theme.Palette.Brick)
local BUTTON_GREEN = rgb(Theme.Button.Green)
local YELLOW = rgb(Theme.Palette.GuideYellow)

local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.TextColor3 = props.color or WHITE
	l.TextScaled = true
	l.TextWrapped = true
	l.TextXAlignment = props.align or Enum.TextXAlignment.Left
	l.Text = props.text or ""
	l.Position = props.position
	l.Size = props.size
	styleText(l)
	limit(l, 12, props.max or 26)
	l.Parent = parent
	return l
end

local function button(parent, text, color, position, size)
	local b = Instance.new("TextButton")
	b.Text = text
	b.Position = position
	b.Size = size
	b.BackgroundColor3 = color
	b.TextColor3 = WHITE
	b.TextScaled = true
	styleText(b)
	limit(b, 14, 30)
	b.Parent = parent
	round(b, 12)
	return b
end

-- deps = { onClose = fn, onPlay = fn, formatObjective = fn(o) -> texte }
function MapUI.new(gui, deps)
	local self = setmetatable({ deps = deps, steps = {}, lines = {}, open = false, progress = nil }, MapUI)

	local screen = Instance.new("Frame")
	screen.Name = "MapScreen"
	screen.AnchorPoint = Vector2.new(0.5, 0.5)
	screen.Position = UDim2.new(0.5, 0, 0.5, 0)
	screen.Size = UDim2.new(0.92, 0, 0.92, 0)
	screen.BackgroundColor3 = DARK
	screen.Visible = false
	screen.Parent = gui
	round(screen, 16)
	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MaxSize = Vector2.new(860, 760)
	sizeLimit.MinSize = Vector2.new(320, 260)
	sizeLimit.Parent = screen
	self.screen = screen

	-- carte (haut) : fond de mer
	local sea = Instance.new("Frame")
	sea.Name = "Sea"
	sea.Position = UDim2.new(0.01, 0, 0.01, 0)
	sea.Size = UDim2.new(0.98, 0, 0.5, 0)
	sea.BackgroundColor3 = SEA
	sea.ClipsDescendants = true
	sea.Parent = screen
	round(sea, 14)
	self.sea = sea

	-- ile dessinee (repli sans modele 3D) : grande forme grise arrondie
	local blob = Instance.new("Frame")
	blob.Name = "IslandBlob"
	blob.AnchorPoint = Vector2.new(0.5, 0.5)
	blob.Position = UDim2.new(0.5, 0, 0.5, 0)
	blob.Size = UDim2.new(0.62, 0, 0.92, 0)
	blob.BackgroundColor3 = ISLAND
	blob.Parent = sea
	round(blob, 90)
	local blobEdge = Instance.new("UIStroke")
	blobEdge.Color = ISLAND:Lerp(DARK, 0.35)
	blobEdge.Thickness = 4
	blobEdge.Parent = blob
	self.blob = blob

	-- modele 3D de l'ile (optionnel)
	local view = Instance.new("ViewportFrame")
	view.Name = "MapView"
	view.Size = UDim2.new(1, 0, 1, 0)
	view.BackgroundTransparency = 1
	view.Ambient = Color3.fromRGB(190, 190, 190)
	view.LightColor = Color3.fromRGB(255, 255, 255)
	view.Visible = false
	view.Parent = sea
	local camera = Instance.new("Camera")
	camera.FieldOfView = 40
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 110, 0.5), Vector3.new(0, 0, 0))
	camera.Parent = view
	view.CurrentCamera = camera
	self.view, self.camera, self.model = view, camera, nil

	-- calque du trajet et des etapes (au-dessus de la vue 3D, qui ne rend pas les GuiObjects)
	local overlay = Instance.new("Frame")
	overlay.Name = "MapOverlay"
	overlay.Size = UDim2.new(1, 0, 1, 0)
	overlay.BackgroundTransparency = 1
	overlay.ZIndex = 5
	overlay.Parent = sea
	self.overlay = overlay

	self.title = label(sea, {
		text = "",
		position = UDim2.new(0.03, 0, 0.02, 0),
		size = UDim2.new(0.6, 0, 0.12, 0),
		max = 30,
	})
	self.title.ZIndex = 8
	-- progression de l'ile courante (explorations, especes rencontrees / capturees)
	self.islandStats = label(sea, {
		text = "",
		color = YELLOW,
		position = UDim2.new(0.03, 0, 0.13, 0),
		size = UDim2.new(0.6, 0, 0.07, 0),
		max = 20,
	})
	self.islandStats.ZIndex = 8

	-- panneau du bas
	local info = Instance.new("Frame")
	info.Name = "Info"
	info.Position = UDim2.new(0.01, 0, 0.52, 0)
	info.Size = UDim2.new(0.98, 0, 0.47, 0)
	info.BackgroundTransparency = 1
	info.Parent = screen
	self.nextStop = label(info, {
		text = "",
		position = UDim2.new(0.02, 0, 0, 0),
		size = UDim2.new(0.96, 0, 0.15, 0),
		max = 30,
	})
	self.reward = label(info, {
		text = "",
		color = YELLOW,
		position = UDim2.new(0.02, 0, 0.15, 0),
		size = UDim2.new(0.96, 0, 0.12, 0),
		max = 22,
	})
	local checks = Instance.new("ScrollingFrame")
	checks.Name = "Checklist"
	checks.Position = UDim2.new(0.02, 0, 0.29, 0)
	checks.Size = UDim2.new(0.96, 0, 0.47, 0)
	checks.BackgroundTransparency = 1
	checks.BorderSizePixel = 0
	checks.ScrollBarThickness = 6
	checks.CanvasSize = UDim2.new(0, 0, 0, 0)
	checks.AutomaticCanvasSize = Enum.AutomaticSize.Y
	checks.Parent = info
	local rows = Instance.new("UIListLayout")
	rows.Padding = UDim.new(0, 4)
	rows.SortOrder = Enum.SortOrder.LayoutOrder
	rows.Parent = checks
	self.checks = checks

	local back = button(info, "RETOUR", BRICK, UDim2.new(0.02, 0, 0.8, 0), UDim2.new(0.3, 0, 0.19, 0))
	back.Name = "Back"
	back.Activated:Connect(function()
		if self.deps.onClose then
			self.deps.onClose()
		end
	end)
	local play = button(info, "JOUER", BUTTON_GREEN, UDim2.new(0.36, 0, 0.8, 0), UDim2.new(0.62, 0, 0.19, 0))
	play.Name = "Play"
	play.Activated:Connect(function()
		if self.deps.onPlay then
			self.deps.onPlay()
		end
	end)

	sea:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		self:Layout()
	end)
	-- ecran « Recompenses » (lot 6) : caisses de niveau a ouvrir et liste persistante des niveaux valides
	self.rewards = CrateUI.new(screen)
	return self
end

function MapUI:IsOpen()
	return self.open
end

function MapUI:Hide()
	self.open = false
	self.rewards:Close()
	self.screen.Visible = false
end

-- Position normalisee (0 a 1) d'un point 3D du modele dans la vue (projection a la main : la ViewportSize d'une
-- camera de ViewportFrame n'est pas fiable, on utilise la taille reelle de la vue).
function MapUI:Project(point)
	local size = self.sea.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then
		return nil
	end
	local tanHalf = math.tan(math.rad(self.camera.FieldOfView) / 2)
	local rel = self.camera.CFrame:PointToObjectSpace(point)
	local depth = -rel.Z
	if depth <= 0.01 then
		return nil
	end
	local x = rel.X / (depth * tanHalf * (size.X / size.Y))
	local y = rel.Y / (depth * tanHalf)
	return { x = 0.5 + x / 2, y = 0.5 - y / 2 }
end

local function newStep(parent, node, current)
	local size = current and 72 or 56
	local step = Instance.new("Frame")
	step.Name = "Step" .. node.Id
	step.AnchorPoint = Vector2.new(0.5, 0.5)
	step.Size = UDim2.fromOffset(size, size)
	step.ZIndex = 7
	step.BackgroundColor3 = node.State == "done" and GREEN or (current and PATH or LOCK)
	step.Parent = parent
	round(step, 12)
	local edge = Instance.new("UIStroke")
	edge.Color = current and WHITE or DARK
	edge.Thickness = current and 5 or 3
	edge.Parent = step
	if node.State == "locked" then
		-- cadenas dessine : corps + anse
		local body = Instance.new("Frame")
		body.AnchorPoint = Vector2.new(0.5, 0.5)
		body.Position = UDim2.new(0.5, 0, 0.58, 0)
		body.Size = UDim2.fromOffset(26, 20)
		body.BackgroundColor3 = rgb(Theme.Palette.PadClip)
		body.ZIndex = 8
		body.Parent = step
		round(body, 4)
		local shackle = Instance.new("Frame")
		shackle.AnchorPoint = Vector2.new(0.5, 1)
		shackle.Position = UDim2.new(0.5, 0, 0.5, 0)
		shackle.Size = UDim2.fromOffset(16, 16)
		shackle.BackgroundTransparency = 1
		shackle.ZIndex = 8
		shackle.Parent = step
		round(shackle, 8)
		local ring = Instance.new("UIStroke")
		ring.Color = rgb(Theme.Palette.PadClip)
		ring.Thickness = 4
		ring.Parent = shackle
	else
		local text = Instance.new("TextLabel")
		text.Size = UDim2.new(1, 0, 1, 0)
		text.BackgroundTransparency = 1
		text.TextColor3 = WHITE
		text.TextScaled = true
		text.Text = MapModel.stepGlyph(node.State, node.Id)
		text.ZIndex = 8
		styleText(text)
		text.Parent = step
	end
	return step
end

-- Bateau sur la route : coque brique + voile blanche.
local function newBoat(parent)
	local boat = Instance.new("Frame")
	boat.Name = "Boat"
	boat.AnchorPoint = Vector2.new(0.5, 1)
	boat.Size = UDim2.fromOffset(46, 36)
	boat.BackgroundTransparency = 1
	boat.ZIndex = 9
	boat.Parent = parent
	local hull = Instance.new("Frame")
	hull.AnchorPoint = Vector2.new(0.5, 1)
	hull.Position = UDim2.new(0.5, 0, 1, 0)
	hull.Size = UDim2.fromOffset(40, 14)
	hull.BackgroundColor3 = BRICK
	hull.ZIndex = 9
	hull.Parent = boat
	round(hull, 6)
	local sail = Instance.new("Frame")
	sail.AnchorPoint = Vector2.new(0.5, 1)
	sail.Position = UDim2.new(0.5, 0, 0, 22)
	sail.Size = UDim2.fromOffset(18, 22)
	sail.BackgroundColor3 = WHITE
	sail.ZIndex = 9
	sail.Parent = boat
	round(sail, 3)
	return boat
end

-- Pose le trajet et les etapes (positions en pixels de la mer).
function MapUI:Layout()
	local size = self.sea.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 or #self.steps == 0 then
		return
	end
	local pts = {}
	for i, step in ipairs(self.steps) do
		local p = step.point and self:Project(step.point) or step.norm
		pts[i] = { x = p.x * size.X, y = p.y * size.Y }
		step.frame.Position = UDim2.fromOffset(pts[i].x, pts[i].y)
	end
	for i, line in ipairs(self.lines) do
		local a, b = pts[i], pts[i + 1]
		if a and b then
			local seg = MapModel.segment(a.x, a.y, b.x, b.y)
			line.Position = UDim2.fromOffset(seg.cx, seg.cy)
			line.Size = UDim2.fromOffset(seg.length, 10)
			line.Rotation = seg.angle
		end
	end
	if self.boat and self.boatStep and pts[self.boatStep] then
		self.boat.Position = UDim2.fromOffset(pts[self.boatStep].x + 34, pts[self.boatStep].y + 14)
	end
end

function MapUI:Rebuild(map)
	self.overlay:ClearAllChildren()
	self.steps, self.lines, self.boat, self.boatStep = {}, {}, nil, nil
	local template = ReplicatedStorage.WildRush:FindFirstChild("IslandMap")
	self.view.Visible = template ~= nil
	self.blob.Visible = template == nil
	if template and not self.model then
		self.model = template:Clone()
		self.model.Parent = self.view
	end
	local flat = MapModel.stepPositions(#map)
	for i, node in ipairs(map) do
		local norm = flat[i]
		local model = template and MODEL_NODES[i]
		local point = model and Vector3.new(model[1], 2, -model[2]) or nil
		table.insert(self.steps, { norm = norm, point = point, node = node })
	end
	-- segments d'abord (sous les etapes) : plein jusqu'a l'etape courante, attenue au-dela
	for i = 1, #map - 1 do
		local line = Instance.new("Frame")
		line.Name = "Path" .. i
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.BackgroundColor3 = PATH
		line.BackgroundTransparency = map[i + 1].State == "locked" and 0.55 or 0
		line.BorderSizePixel = 0
		line.ZIndex = 6
		line.Parent = self.overlay
		round(line, 5)
		table.insert(self.lines, line)
	end
	for i, step in ipairs(self.steps) do
		step.frame = newStep(self.overlay, step.node, step.node.State == "current")
		if step.node.State == "current" then
			self.boatStep = i
		end
	end
	if self.boatStep then
		self.boat = newBoat(self.overlay)
	end
	self:Layout()
end

-- Affiche (ou masque) l'ecran. Renvoie true si l'ecran de carte est affiche (sinon l'appelant garde la liste de repli :
-- aucune etape connue).
function MapUI:Render(show, progress)
	self.progress = progress
	local map = progress and progress.Map
	if not show or type(map) ~= "table" or #map == 0 then
		self:Hide()
		return false
	end
	self.open = true
	self.screen.Visible = true
	self.title.Text =
		MapModel.upper(GameConfig.ZoneNames[progress.Island or ""] or GameConfig.ZoneNames.Savanna or "Savane")
	self.islandStats.Text = QuestModel.islandSummary(progress.IslandStats)
	self.rewards:Update(progress)
	self:Rebuild(map)
	local current = MapModel.currentStep(map)
	self.nextStop.Text = MapModel.nextStopTitle(map)
	self.reward.Text = current and MapModel.rewardLine(current.Reward) or ""
	for _, child in ipairs(self.checks:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local items = MapModel.checklist(current and current.Objectives or {}, self.deps.formatObjective)
	for i, item in ipairs(items) do
		local row = Instance.new("Frame")
		row.LayoutOrder = i
		row.Size = UDim2.new(1, -10, 0, 34)
		row.BackgroundTransparency = 1
		row.Parent = self.checks
		local box = Instance.new("Frame")
		box.Size = UDim2.fromOffset(26, 26)
		box.Position = UDim2.new(0, 2, 0.5, -13)
		box.BackgroundColor3 = item.done and GREEN or DARK
		box.Parent = row
		round(box, 6)
		local edge = Instance.new("UIStroke")
		edge.Color = item.done and GREEN or WHITE
		edge.Thickness = 2
		edge.Parent = box
		if item.done then
			local tick = Instance.new("TextLabel")
			tick.Size = UDim2.new(1, 0, 1, 0)
			tick.BackgroundTransparency = 1
			tick.Text = "✔"
			tick.TextColor3 = WHITE
			tick.TextScaled = true
			styleText(tick)
			tick.Parent = box
		end
		label(row, {
			text = item.text,
			color = item.done and GREEN or WHITE,
			position = UDim2.new(0, 38, 0, 0),
			size = UDim2.new(1, -40, 1, 0),
			max = 22,
		})
	end
	return true
end

return MapUI
