-- PenSelect (client) : ENCLOS CLIQUABLES du bateau (D1 « cliquer sur les enclos pour voir ce que font les ameliorations »)
-- et etiquettes « NOUVEAU » des variantes pas encore vues dans les enclos (D2b). Voir IMPL-ENCLOS-CLIC.md.
--  * une piece de selection INVISIBLE par enclos (Folder « WRPenPick » sous la camera : locale, jamais repliquee, hors du
--    bateau donc hors des budgets de pieces du serveur) : Transparency 1, Anchored, CanCollide/CanTouch false, CanQuery
--    true ; le rayon du curseur ne voit QUE ces pieces (filtre Include) : aucune autre piece du jeu n'est touchee ;
--  * souris : survol = surbrillance legere, clic (appui + relache sans glisser) = ouverture ; tactile : toucher bref ;
--    manette : gachettes L1/R1, L2/R2 ou stick droit = enclos precedent / suivant, A = ouvrir (bouton « PenFocus » que
--    PadNav selectionne, contexte « pens »), B = rendre la main a JOUER ;
--  * rien quand l'interface est touchee (GetGuiObjectsAtPosition, PenPickRules.guiBlocks), quand un panneau est ouvert, en
--    course ou pendant une transition (deps.canPick) ; la camera du zoo n'a pas de rotation par glisser : un glisser n'est
--    jamais pris pour un clic (PenPickRules.isTap) ;
--  * UNE seule surbrillance (Highlight « WRPenHighlight »), jamais permanente : survol / selection manette, ou l'enclos
--    ouvert tant que son panneau l'est ; retiree a la fermeture, en course, hors du bateau ;
--  * reseau : AUCUN echange ; attributs Pen deja repliques, ecran ZooUI (vue deja recue), Ameliorer = chemin existant.
-- Dependances injectees (tests/enclosclic.luau : faux objets). NON VERIFIE dans Studio : rayon reel, rendu du Highlight.
local PenSelect = {}
PenSelect.__index = PenSelect

local function shared(name)
	if game then
		return require(game:GetService("ReplicatedStorage"):WaitForChild("WildRush"):WaitForChild(name))
	end
	return require("../../ReplicatedStorage/WildRush/" .. name)
end
local Rules = shared("PenPickRules")
local VariantSeen = shared("VariantSeen")

PenSelect.FOLDER = "WRPenPick"
PenSelect.HIGHLIGHT = "WRPenHighlight"
PenSelect.LABEL = "WRPenNew"
PenSelect.FOCUS = "PenFocus"
PenSelect.LABEL_MAX_DISTANCE = 400 -- studs : la camera du zoo est loin du pont (~100-250 studs)

-- Nom d'un Enum (vrai Enum Roblox ou texte des faux objets).
local function is(value, name: string): boolean
	if value == nil then
		return false
	end
	local s = tostring(value)
	return s == name or s:sub(-(#name + 1)) == "." .. name
end

function PenSelect.new(deps)
	local self = setmetatable({}, PenSelect)
	self.deps = deps or {}
	self.parts = {} -- [piece de selection] = modele Pen
	self.pens = {} -- enclos par Slot croissant (cycle manette)
	self.signature = nil
	self.hover = nil
	self.pad = nil -- index dans self.pens (selection manette)
	self.padAt = 0
	self.opened = nil -- enclos ouvert depuis la scene (surbrillance tant que son panneau est ouvert)
	self.down = nil -- appui en cours { x, y, t, touch }
	self.mouse = nil -- derniere position de la souris
	self.mouseDirty = false
	self.hoverT = 0
	self.scanT = 0
	self.stick = { Armed = true }
	self.labels = {} -- [animal] = BillboardGui « NOUVEAU »
	return self
end

function PenSelect:_now(): number
	return self.deps.now and self.deps.now() or os.clock()
end

function PenSelect:_new(class: string)
	local make = self.deps.Instance or Instance
	return make.new(class)
end

function PenSelect:CanPick(): boolean
	return self.deps.canPick ~= nil and self.deps.canPick() == true
end

function PenSelect:InHub(): boolean
	if self.deps.inHub then
		return self.deps.inHub() == true
	end
	return self:CanPick()
end

local function attrs(pen)
	return {
		Kind = pen:GetAttribute("Kind"),
		Species = pen:GetAttribute("Species"),
		Level = pen:GetAttribute("Level"),
		Slot = pen:GetAttribute("Slot"),
	}
end

-- Boite d'un enclos (CFrame, Size) : GetBoundingBox du modele Pen (remplacable par les tests).
function PenSelect:_box(pen)
	if self.deps.boxOf then
		return self.deps.boxOf(pen)
	end
	local ok, cf, size = pcall(function()
		return pen:GetBoundingBox()
	end)
	if ok then
		return cf, size
	end
	return nil
end

function PenSelect:_folder()
	if self.folder and self.folder.Parent then
		return self.folder
	end
	local parent = self.deps.folderParent and self.deps.folderParent() or (workspace and workspace.CurrentCamera) or nil
	if not parent then
		return nil
	end
	local f = self:_new("Folder")
	f.Name = PenSelect.FOLDER
	f.Parent = parent
	self.folder = f
	return f
end

function PenSelect:_boat()
	if self.deps.boat then
		return self.deps.boat()
	end
	local world = workspace:FindFirstChild("WildRushWorld")
	local hubs = world and world:FindFirstChild("Hubs")
	local player = self.deps.player
	return hubs and player and hubs:FindFirstChild("Boat" .. tostring(player.UserId)) or nil
end

-- Numero unique d'une Instance (table a cles faibles : rien n'est retenu apres destruction).
function PenSelect:_uid(inst): string
	if inst == nil then
		return "nil"
	end
	self.uids = self.uids or setmetatable({}, { __mode = "k" })
	local id = self.uids[inst]
	if not id then
		self.nextUid = (self.nextUid or 0) + 1
		id = self.nextUid
		self.uids[inst] = id
	end
	return tostring(id)
end

-- Pieces de selection : une par modele Pen du bateau (recreees seulement si le bateau ou ses enclos changent).
function PenSelect:Rebuild()
	local boat = self:_boat()
	local pens = {}
	if boat then
		for _, child in ipairs(boat:GetChildren()) do
			if child.Name == "Pen" and child:IsA("Model") then
				table.insert(pens, child)
			end
		end
	end
	table.sort(pens, function(a, b)
		return (a:GetAttribute("Slot") or 0) < (b:GetAttribute("Slot") or 0)
	end)
	-- audit v106 : tostring(Instance) rend son NOM (« Pen » pour tous) ; un bateau reconstruit (deplacer / retirer un
	-- enclos, retour au bateau) avec les memes especes et niveaux gardait l'ancienne signature : pieces de selection a
	-- l'ancienne place et references vers des modeles detruits. Chaque Instance recoit un numero unique (table faible).
	local sig = { self:_uid(boat) }
	for _, p in ipairs(pens) do
		table.insert(
			sig,
			self:_uid(p)
				.. ":"
				.. tostring(p:GetAttribute("Slot"))
				.. ":"
				.. tostring(p:GetAttribute("Kind"))
				.. ":"
				.. tostring(p:GetAttribute("Level"))
		)
	end
	local signature = table.concat(sig, "|")
	if signature == self.signature and (self.folder == nil or self.folder.Parent ~= nil) then
		return false
	end
	self.signature = signature
	if self.opened and self.opened.Parent == nil then
		self.opened = nil -- enclos ouvert detruit par la reconstruction : plus de surbrillance sur un modele mort
	end
	for part in pairs(self.parts) do
		part:Destroy()
	end
	self.parts = {}
	self.pens = pens
	self.pad = nil
	self.hover = nil
	local folder = #pens > 0 and self:_folder() or nil
	for _, pen in ipairs(pens) do
		local cf, size = self:_box(pen)
		if cf and size and folder then
			local sx, sy, sz = Rules.pickSize(size.X, size.Y, size.Z)
			local part = self:_new("Part")
			part.Name = "PenPick"
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = true
			part.CastShadow = false
			part.Transparency = 1
			part.Size = Vector3.new(sx, sy, sz)
			part.CFrame = cf
			part:SetAttribute("PenSlot", pen:GetAttribute("Slot"))
			part.Parent = folder
			self.parts[part] = pen
		end
	end
	return true
end

-- Enclos sous le point d'ecran (x, y) : nil si l'interface est touchee, si la scene n'est pas selectionnable, ou si le
-- rayon ne touche aucune piece de selection.
function PenSelect:PickAt(x: number, y: number)
	if not self:CanPick() or self.folder == nil then
		return nil
	end
	local guiAt = self.deps.guiAt
	if guiAt and Rules.guiBlocks(guiAt(x, y)) then
		return nil
	end
	local camera = self.deps.camera and self.deps.camera() or (workspace and workspace.CurrentCamera)
	if not camera then
		return nil
	end
	local ray = camera:ScreenPointToRay(x, y)
	local params
	if self.deps.makeParams then
		params = self.deps.makeParams(self.folder)
	else
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { self.folder }
	end
	local cast = self.deps.raycast or function(o, d, p)
		return workspace:Raycast(o, d, p)
	end
	local hit = cast(ray.Origin, ray.Direction.Unit * Rules.RAY_LENGTH, params)
	return hit and hit.Instance and self.parts[hit.Instance] or nil
end

-- Ouvre l'ecran de l'enclos (ZooUI) ; les variantes nouvelles deviennent vues (etiquettes retirees tout de suite).
function PenSelect:Open(pen)
	if not pen then
		return nil
	end
	local info = Rules.info(attrs(pen))
	if info.Kind == "animal" then
		local owned = self.deps.getVariants and self.deps.getVariants() or {}
		info.Fresh = VariantSeen.consume(VariantSeen.shared, owned, info.Species)
	end
	self.opened = pen
	self.pad = nil
	self.hover = nil
	self.down = nil
	if self.deps.open then
		self.deps.open(info)
	end
	self:RefreshLabels()
	self:ApplyHighlight()
	return info
end

-- Manette : enclos precedent (-1) / suivant (+1).
function PenSelect:Cycle(dir: number)
	if not self:CanPick() then
		return nil
	end
	self:Rebuild()
	self.pad = Rules.cycle(#self.pens, self.pad, dir)
	self.padAt = self:_now()
	self:_placeFocus()
	self:ApplyHighlight()
	if self.deps.sync then
		self.deps.sync() -- PadNav : selection posee sur le bouton de l'enclos tout de suite
	end
	return self.pad
end

function PenSelect:PadPen()
	return self.pad and self.pens[self.pad] or nil
end

-- Bouton de l'enclos selectionne a la manette (contexte « pens » de PadNav), nil sans selection.
function PenSelect:PadTarget()
	if self.pad == nil or not self:CanPick() then
		return nil
	end
	local b = self.focus
	return (b and b.Visible) and b or nil
end

function PenSelect:ClearPad()
	self.pad = nil
	self:_placeFocus()
	self:ApplyHighlight()
end

function PenSelect:_placeFocus()
	local pen = self:PadPen()
	local gui = self.deps.gui
	if not gui then
		return
	end
	if not self.focus then
		local b = self:_new("TextButton")
		b.Name = PenSelect.FOCUS
		b.Text = "A : voir l’habitat"
		b.TextScaled = true
		b.AnchorPoint = Vector2.new(0.5, 1)
		b.Size = UDim2.fromOffset(200, 46)
		b.BackgroundColor3 = Color3.fromRGB(32, 44, 60)
		b.BackgroundTransparency = 0.15
		b.TextColor3 = Color3.new(1, 1, 1)
		b.ZIndex = 30
		b.Visible = false
		b.Parent = gui
		b.Activated:Connect(function()
			self:Open(self:PadPen())
		end)
		self.focus = b
	end
	if not pen then
		self.focus.Visible = false
		return
	end
	local x, y = 0, 0
	local camera = self.deps.camera and self.deps.camera() or (workspace and workspace.CurrentCamera)
	local cf = self:_box(pen)
	if camera and cf then
		local ok, p = pcall(function()
			return camera:WorldToViewportPoint(cf.Position)
		end)
		if ok and p then
			x, y = p.X, p.Y
		end
	end
	self.focus.Position = UDim2.fromOffset(x, y)
	self.focus.Visible = true
end

-- Surbrillance unique (PenPickRules.highlightTarget).
function PenSelect:Target()
	local panelOpen = self.deps.isPanelOpen ~= nil and self.deps.isPanelOpen() == true
	if not panelOpen then
		self.opened = nil -- panneau ferme (croix, Echap, B, Jouer) : plus de surbrillance de l'enclos ouvert
	end
	return Rules.highlightTarget({
		PanelOpen = panelOpen,
		Opened = self.opened,
		CanPick = self:CanPick(),
		Pad = self:PadPen(),
		Hover = self.hover,
	})
end

function PenSelect:ApplyHighlight()
	local target = self:Target()
	if not target and not self.highlight then
		return nil
	end
	if not self.highlight then
		local folder = self:_folder()
		if not folder then
			return nil
		end
		local h = self:_new("Highlight")
		h.Name = PenSelect.HIGHLIGHT
		h.FillColor = Color3.fromRGB(255, 244, 200)
		h.FillTransparency = 0.82 -- surbrillance legere
		h.OutlineColor = Color3.fromRGB(255, 236, 150)
		h.OutlineTransparency = 0.15
		h.Parent = folder
		self.highlight = h
	end
	self.highlight.Adornee = target
	self.highlight.Enabled = target ~= nil
	return target
end

-- Etiquettes « NOUVEAU » sur les animaux des enclos dont la variante n'a pas encore ete vue (VariantSeen).
function PenSelect:RefreshLabels()
	local boat = self:InHub() and self:_boat() or nil
	local owned = self.deps.getVariants and self.deps.getVariants() or {}
	local have = VariantSeen.setOf(owned)
	local keep = {}
	if boat then
		for _, d in ipairs(boat:GetChildren()) do
			local id = d:IsA("Model") and d:GetAttribute("HubPen") ~= nil and d:GetAttribute("VariantId") or nil
			if id and VariantSeen.isNew(VariantSeen.shared, have, id) then
				keep[d] = true
				if not (self.labels[d] and self.labels[d].Parent) then
					self.labels[d] = self:_makeLabel(d)
				end
			end
		end
	end
	for animal, bb in pairs(self.labels) do
		if not keep[animal] then
			if bb then
				bb:Destroy()
			end
			self.labels[animal] = nil
		end
	end
end

function PenSelect:_makeLabel(animal)
	local adornee = animal.PrimaryPart or animal:FindFirstChildWhichIsA("BasePart", true)
	local up = 4
	local ok, cf, size = pcall(function()
		return animal:GetBoundingBox()
	end)
	if ok and cf and size and adornee then
		up = cf.Position.Y + size.Y / 2 - adornee.Position.Y
	end
	local bb = self:_new("BillboardGui")
	bb.Name = PenSelect.LABEL
	bb.Adornee = adornee
	bb.Size = UDim2.fromOffset(110, 28)
	bb.StudsOffsetWorldSpace = Vector3.new(0, math.max(up, 1) + 2.2, 0) -- au-dessus du nom de la variante (HerdLabel)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = PenSelect.LABEL_MAX_DISTANCE
	local t = self:_new("TextLabel")
	t.Name = "Text"
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = "NOUVEAU"
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(230, 36, 36) -- meme rouge que NewBadgeRules.COLOR
	t.TextStrokeColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.1
	t.Parent = bb
	bb.Parent = animal
	return bb
end

-- Retire tout (course, transition) : pieces de selection, surbrillance, selection, etiquettes.
function PenSelect:Clear()
	for part in pairs(self.parts) do
		part:Destroy()
	end
	self.parts, self.pens, self.signature = {}, {}, nil
	self.pad, self.hover, self.opened, self.down = nil, nil, nil, nil
	if self.highlight then
		self.highlight.Adornee = nil
		self.highlight.Enabled = false
	end
	if self.focus then
		self.focus.Visible = false
	end
	for animal, bb in pairs(self.labels) do
		if bb then
			bb:Destroy()
		end
		self.labels[animal] = nil
	end
end

-- ENTREES ----------------------------------------------------------------------------------------------------------

local function isPointer(input): boolean
	return is(input.UserInputType, "MouseButton1") or is(input.UserInputType, "Touch")
end

function PenSelect:OnInputBegan(input, processed)
	if isPointer(input) then
		self.down = nil
		if processed or not self:CanPick() then
			return
		end
		local p = input.Position
		local guiAt = self.deps.guiAt
		if not p or (guiAt and Rules.guiBlocks(guiAt(p.X, p.Y))) then
			return -- l'interface a ete touchee : rien n'est transmis a la scene
		end
		self.down = { x = p.X, y = p.Y, t = self:_now(), touch = is(input.UserInputType, "Touch"), input = input }
		return
	end
	local key = input.KeyCode
	if is(key, "ButtonL1") or is(key, "ButtonL2") then
		self:Cycle(-1)
	elseif is(key, "ButtonR1") or is(key, "ButtonR2") then
		self:Cycle(1)
	end
end

function PenSelect:OnInputChanged(input)
	if is(input.UserInputType, "MouseMovement") then
		local p = input.Position
		if p then
			self.mouse = { x = p.X, y = p.Y }
			self.mouseDirty = true
		end
	elseif is(input.KeyCode, "Thumbstick2") and input.Position then
		local dir = Rules.stickStep(self.stick, input.Position.X)
		if dir ~= 0 then
			self:Cycle(dir)
		end
	end
	local d = self.down
	if d and d.touch and d.input == input and input.Position then
		local p = input.Position
		if not Rules.isTap(d.x, d.y, d.t, p.X, p.Y, d.t) then
			self.down = nil -- glisser : jamais un toucher d'enclos
		end
	end
end

function PenSelect:OnInputEnded(input, _processed)
	if not isPointer(input) then
		return nil
	end
	local d = self.down
	self.down = nil
	local p = input.Position
	if not d or not p or not Rules.isTap(d.x, d.y, d.t, p.X, p.Y, self:_now()) then
		return nil
	end
	local pen = self:PickAt(p.X, p.Y)
	if pen then
		return self:Open(pen)
	end
	return nil
end

-- Une image : hors bateau tout est retire ; relecture des enclos ; survol de la souris ; fin de la selection manette.
function PenSelect:Step(dt: number)
	if not self:InHub() then
		if self.signature ~= nil or next(self.labels) ~= nil or self.opened or self.pad then
			self:Clear()
		end
		return
	end
	self.scanT -= dt
	if self.scanT <= 0 then
		self.scanT = Rules.SCAN_EVERY
		self:Rebuild()
		self:RefreshLabels()
	end
	local can = self:CanPick()
	if not can then
		self.hover = nil
		self.down = nil
	end
	self.hoverT -= dt
	if can and self.mouseDirty and self.hoverT <= 0 and self.mouse then
		self.hoverT = Rules.HOVER_EVERY
		self.mouseDirty = false
		local mouseMode = self.deps.isMouse == nil or self.deps.isMouse() == true
		self.hover = mouseMode and self:PickAt(self.mouse.x, self.mouse.y) or nil
	end
	if self.pad and (not can or self:_now() - self.padAt > Rules.PAD_IDLE) then
		self.pad = nil
	end
	self:_placeFocus()
	self:ApplyHighlight()
end

-- Client : branche les evenements (UserInputService, Heartbeat). Retourne l'objet.
function PenSelect.start(deps)
	local self = PenSelect.new(deps)
	local uis = deps.UserInputService
	if uis then
		uis.InputBegan:Connect(function(input, processed)
			pcall(self.OnInputBegan, self, input, processed)
		end)
		uis.InputChanged:Connect(function(input)
			pcall(self.OnInputChanged, self, input)
		end)
		uis.InputEnded:Connect(function(input, processed)
			pcall(self.OnInputEnded, self, input, processed)
		end)
	end
	if deps.RunService then
		deps.RunService.Heartbeat:Connect(function(dt)
			local ok, err = pcall(self.Step, self, dt)
			if not ok and not self.warned then
				self.warned = true -- cosmetique : un seul avertissement, jamais bloquant
				warn("[WildRush] PenSelect : " .. tostring(err))
			end
		end)
	end
	return self
end

return PenSelect
