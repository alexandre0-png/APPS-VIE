-- DangerFX (client) : marqueurs de danger « ! » rouges poses pres du cavalier, avec une fleche rouge qui pointe vers la
-- direction d'ou arrive l'obstacle. Cosmetique et LOCAL : on lit les pieces deja presentes dans la piste du joueur
-- (obstacles de Track, plus les modeles marques Threat/WRHostile) ; aucune donnee serveur de plus. La logique
-- (imminence, cote, un marqueur par cote, expiration) est dans DangerMarker (pur, teste sous Lune).
-- Budgets : balayage DangerMarker.ScanHz fois par seconde, au plus MaxCandidates menaces evaluees, au plus
-- MaxMarkers (4) elements d'interface crees UNE fois puis reutilises. NON VERIFIE hors Studio : tout le rendu.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DangerMarker = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("DangerMarker"))

local DangerFX = {}
DangerFX.__index = DangerFX

local RED = Color3.fromRGB(235, 32, 32)
local OFFSET = 74 -- px entre le cavalier et le marqueur

local function makeMarker(parent)
	local root = Instance.new("Frame")
	root.Name = "DangerMarker"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Size = UDim2.fromOffset(64, 64)
	root.BackgroundTransparency = 1
	root.Visible = false
	root.ZIndex = 8
	root.Parent = parent
	local scale = Instance.new("UIScale")
	scale.Parent = root
	local mark = Instance.new("TextLabel")
	mark.Name = "Mark"
	mark.AnchorPoint = Vector2.new(0.5, 0.5)
	mark.Position = UDim2.fromScale(0.5, 0.5)
	mark.Size = UDim2.fromScale(0.6, 1)
	mark.BackgroundTransparency = 1
	mark.Text = "!"
	mark.TextScaled = true
	mark.Font = Enum.Font.FredokaOne
	mark.TextColor3 = RED
	mark.ZIndex = 9
	mark.Parent = root
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 255, 255)
	stroke.Thickness = 2.5
	stroke.Parent = mark
	-- fleche : deux barres en chevron (aucune police ni image), tournee vers la menace ; le conteneur tourne seul
	local arrow = Instance.new("Frame")
	arrow.Name = "Arrow"
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.Position = UDim2.fromScale(0.5, 0.5)
	arrow.Size = UDim2.fromOffset(64, 64)
	arrow.BackgroundTransparency = 1
	arrow.ZIndex = 8
	arrow.Parent = root
	for i, deg in ipairs({ 40, -40 }) do
		local bar = Instance.new("Frame")
		bar.Name = "Bar" .. i
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.new(1, -10, 0.5, deg > 0 and -5 or 5)
		bar.Size = UDim2.fromOffset(16, 6)
		bar.Rotation = deg
		bar.BackgroundColor3 = RED
		bar.BorderSizePixel = 0
		bar.ZIndex = 8
		bar.Parent = arrow
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 3)
		corner.Parent = bar
	end
	return { Root = root, Scale = scale, Arrow = arrow }
end

-- gui : ScreenGui (IgnoreGuiInset = true) ; getCamera = () -> Camera ; getRoot = () -> HumanoidRootPart ou nil ;
-- isBlocked = () -> true quand il ne faut rien afficher (bateau, saut-lasso, fin de course).
function DangerFX.new(player, gui, deps)
	local self = setmetatable({}, DangerFX)
	self.Player = player
	self.Gui = gui
	self.Deps = deps
	self.State = DangerMarker.newState()
	self.Markers = {} -- cote -> marqueur (cree a la demande, reutilise)
	self.Active = {}
	self.NextScan = 0
	self.Cache = nil
	self.Prev = {} -- instance -> { x, z, t } (menaces mobiles seulement)
	self.RiderPrev = nil
	self.RiderV = { 0, 0 }
	return self
end

local function trackFolder(self)
	local world = workspace:FindFirstChild("WildRushWorld")
	local tracks = world and world:FindFirstChild("Tracks")
	return tracks and tracks:FindFirstChild(tostring(self.Player.UserId))
end

local function isThreat(inst)
	if inst.ClassName == "Part" and inst.Name == "Obstacle" then
		return true
	end
	if inst.ClassName == "Model" and (inst:GetAttribute("Threat") or inst:GetAttribute("WRHostile")) then
		return true
	end
	return false
end

-- Cache des menaces de la piste : rempli une fois, puis tenu a jour par DescendantAdded / Removing (comme FlightFX).
local function threatSet(self, folder)
	local cache = self.Cache
	if cache and cache.Root == folder then
		return cache.Set
	end
	if cache then
		for _, c in ipairs(cache.Conns) do
			c:Disconnect()
		end
		self.Cache = nil
	end
	if not folder then
		return nil
	end
	local set = {}
	for _, inst in ipairs(folder:GetDescendants()) do
		if isThreat(inst) then
			set[inst] = true
		end
	end
	local conns = {
		folder.DescendantAdded:Connect(function(inst)
			if isThreat(inst) then
				set[inst] = true
			end
		end),
		folder.DescendantRemoving:Connect(function(inst)
			set[inst] = nil
			self.Prev[inst] = nil
		end),
	}
	self.Cache = { Root = folder, Set = set, Conns = conns }
	return set
end

local function hide(self)
	for _, m in pairs(self.Markers) do
		m.Root.Visible = false
	end
	self.State = DangerMarker.newState()
	self.Active = {}
	self.RiderPrev = nil
	self.BaseY = nil
end

function DangerFX:Scan(root, now)
	local pos = root.Position
	-- vitesse du cavalier d'apres deux balayages (lissee)
	local prev = self.RiderPrev
	if prev and now - prev.t > 0.01 and now - prev.t < 0.6 then
		local dt = now - prev.t
		local vx, vz = (pos.X - prev.x) / dt, (pos.Z - prev.z) / dt
		self.RiderV[1] += (vx - self.RiderV[1]) * 0.6
		self.RiderV[2] += (vz - self.RiderV[2]) * 0.6
	elseif not prev then
		self.RiderV = { 0, 0 }
	end
	self.RiderPrev = { x = pos.X, z = pos.Z, t = now }
	local set = threatSet(self, trackFolder(self))
	local threats = {}
	if set then
		local count = 0
		for inst in pairs(set) do
			local p, r, h
			if inst.ClassName == "Part" then
				if inst.Parent then
					p = inst.Position
					r = math.max(inst.Size.X, inst.Size.Z) * 0.45
					h = inst.Position.Y + inst.Size.Y / 2
				end
			else
				p = inst:GetPivot().Position
				r = 2.5
			end
			if p and math.abs(p.X - pos.X) < DangerMarker.Range and math.abs(p.Z - pos.Z) < DangerMarker.Range then
				local vx, vz = 0, 0
				if inst.ClassName == "Model" then
					local pv = self.Prev[inst]
					if pv and now - pv.t > 0.01 and now - pv.t < 0.6 then
						vx, vz = (p.X - pv.x) / (now - pv.t), (p.Z - pv.z) / (now - pv.t)
					end
					self.Prev[inst] = { x = p.X, z = p.Z, t = now }
				end
				count += 1
				threats[count] = { id = inst, x = p.X, z = p.Z, vx = vx, vz = vz, r = r, h = h }
				if count >= 160 then
					break -- garde-fou : la piste vivante ne depasse jamais quelques dizaines d'obstacles
				end
			end
		end
	end
	-- hauteur au-dessus du plan de course : enveloppe basse lente de Y (un saut dure ~0,7 s ; la selle ne bouge pas)
	local base = self.BaseY
	if not base or pos.Y < base then
		base = pos.Y
	else
		base += (pos.Y - base) * 0.02
	end
	self.BaseY = base
	local found = DangerMarker.evaluate({
		x = pos.X,
		z = pos.Z,
		vx = self.RiderV[1],
		vz = self.RiderV[2],
		height = math.max(pos.Y - base, 0),
	}, threats)
	self.Found = found
end

function DangerFX:Update(dt, now)
	local deps = self.Deps
	local root = deps.getRoot()
	if not root or deps.isBlocked() then
		if next(self.Active) or self.RiderPrev then
			hide(self)
		end
		return
	end
	if now >= self.NextScan then
		self.NextScan = now + 1 / DangerMarker.ScanHz
		local ok = pcall(self.Scan, self, root, now)
		if not ok then
			self.Found = nil
		end
	end
	self.Active = DangerMarker.step(self.State, now, self.Found)
	self.Found = nil -- un resultat ne sert qu'une fois : sans nouvelle detection, le marqueur expire (Linger)
	local camera = deps.getCamera()
	if not camera then
		return
	end
	local guiPos = self.Gui.AbsolutePosition
	local head = root.Position + Vector3.new(0, 3, 0)
	local sp = camera:WorldToViewportPoint(head)
	local cx, cy = sp.X - guiPos.X, sp.Y - guiPos.Y
	for _, side in ipairs(DangerMarker.Sides) do
		local info = self.Active[side]
		local m = self.Markers[side]
		if info then
			if not m then
				m = makeMarker(self.Gui)
				self.Markers[side] = m
			end
			-- direction ecran vers la menace (projection de l'obstacle ; repli : direction monde)
			local dx, dy
			local inst = info.Id
			local tp
			if typeof(inst) == "Instance" then
				if inst.ClassName == "Part" then
					tp = inst.Position
				elseif inst.ClassName == "Model" then
					tp = inst:GetPivot().Position
				end
			end
			if tp then
				local tsp = camera:WorldToViewportPoint(tp)
				dx, dy = tsp.X - sp.X, tsp.Y - sp.Y
				if tsp.Z < 0 then
					dx, dy = -dx, -dy
				end
			end
			if not dx or (dx * dx + dy * dy) < 4 then
				dx, dy = DangerMarker.fallbackScreenDir(info.Dx, info.Dz)
			end
			local n = math.sqrt(dx * dx + dy * dy)
			if n < 1e-6 then
				dx, dy, n = 0, -1, 1
			end
			dx, dy = dx / n, dy / n
			local size = self.Gui.AbsoluteSize
			local px = math.clamp(cx + dx * OFFSET, 40, size.X - 40)
			local py = math.clamp(cy + dy * OFFSET, 40, size.Y - 40)
			m.Root.Position = UDim2.fromOffset(px, py)
			m.Arrow.Rotation = DangerMarker.screenAngle(dx, dy)
			m.Scale.Scale = DangerMarker.pulse(now, info.Urgency)
			m.Root.Visible = true
		elseif m and m.Root.Visible then
			m.Root.Visible = false
		end
	end
end

function DangerFX:Destroy()
	hide(self)
	local cache = self.Cache
	if cache then
		for _, c in ipairs(cache.Conns) do
			c:Disconnect()
		end
	end
	for _, m in pairs(self.Markers) do
		m.Root:Destroy()
	end
	self.Markers = {}
end

return DangerFX
