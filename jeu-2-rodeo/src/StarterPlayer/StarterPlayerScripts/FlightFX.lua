-- FlightFX : effets visuels LOCAUX du saut-lasso (cercle de ciblage jaune, surlignage des animaux, boucle et corde animees,
-- eclats a l'atterrissage). Purement cosmetique : le serveur decide seul de la cible et de la capture.

local TweenService = game:GetService("TweenService")

local FlightFX = {}
FlightFX.__index = FlightFX

local DASHES = 28
local ROPE_SEGMENTS = 14
local LOOP_PARTS = 10
local YELLOW = Color3.fromRGB(255, 214, 40)
local GREEN = Color3.fromRGB(150, 255, 90)

local function neonPart(name, size, color)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = size
	return part
end

function FlightFX.new(player)
	local self = setmetatable({}, FlightFX)
	self.Player = player
	self.Folder = Instance.new("Folder")
	self.Folder.Name = "WildRushFX"
	self.Folder.Parent = workspace
	self.Active = false
	self.Radius = 22
	self.Dashes, self.RopeParts, self.LoopParts = {}, {}, {}
	for i = 1, DASHES do
		self.Dashes[i] = neonPart("Dash" .. i, Vector3.new(0.6, 0.25, 1), YELLOW)
	end
	for i = 1, ROPE_SEGMENTS do
		self.RopeParts[i] = neonPart("Rope" .. i, Vector3.new(0.22, 0.22, 1), Color3.fromRGB(215, 170, 90))
		self.RopeParts[i].Material = Enum.Material.Fabric
	end
	for i = 1, LOOP_PARTS do
		self.LoopParts[i] = neonPart("Loop" .. i, Vector3.new(0.3, 0.3, 0.9), YELLOW)
	end
	-- anneau au sol sous la cible du lasso (disque plat, axe Y)
	self.Ring = neonPart("TargetRing", Vector3.new(0.2, 7, 7), YELLOW)
	self.Ring.Shape = Enum.PartType.Cylinder
	self.Ring.Transparency = 0.45
	self.BestGround = nil
	self.Rope = nil -- { T0, Duration, Target }
	self.Highlights = {} -- [model] = Highlight
	self.Refresh = 0
	self.Valid = nil
	return self
end

local function setVisible(parts, folder, visible)
	for _, part in ipairs(parts) do
		part.Parent = visible and folder or nil
	end
end

-- Debut du saut : le cercle apparait (rayon fourni par le serveur).
function FlightFX:Begin(radius)
	self.Active = true
	self.Radius = radius or 22
	self.Rope = nil
	self.Valid = nil -- force la mise a jour du libelle de cible au premier scan du saut
	self.Refresh = 0
	setVisible(self.Dashes, self.Folder, true)
	setVisible(self.LoopParts, self.Folder, true)
	setVisible(self.RopeParts, self.Folder, false)
end

-- Corde lancee : elle se deploie vers la cible pendant `duration` secondes.
function FlightFX:ThrowRope(targetPos, duration)
	self.Rope = { T0 = os.clock(), Duration = math.max(duration or 0.18, 0.05), Target = targetPos }
	setVisible(self.RopeParts, self.Folder, true)
	setVisible(self.LoopParts, self.Folder, false)
end

local function clearHighlights(self)
	for model, highlight in pairs(self.Highlights) do
		highlight:Destroy()
		self.Highlights[model] = nil
	end
end

-- Fin du saut (capture, chute ou fin de course) ; burst = position d'un eclat de capture (optionnel).
function FlightFX:End(burstPos)
	self.Active = false
	self.Rope = nil
	self.Valid = nil
	self.Ring.Parent = nil
	setVisible(self.Dashes, self.Folder, false)
	setVisible(self.LoopParts, self.Folder, false)
	setVisible(self.RopeParts, self.Folder, false)
	clearHighlights(self)
	if burstPos then
		self:Burst(burstPos)
	end
end

function FlightFX:Burst(pos)
	for i = 1, 14 do
		local angle = (i / 14) * math.pi * 2
		local cube = neonPart("Burst", Vector3.new(0.7, 0.7, 0.7), i % 2 == 0 and YELLOW or Color3.new(1, 1, 1))
		cube.Material = Enum.Material.SmoothPlastic
		cube.Position = pos
		cube.Parent = self.Folder
		local target = pos + Vector3.new(math.cos(angle) * 7, 3 + (i % 3) * 2, math.sin(angle) * 7)
		local tween = TweenService:Create(cube, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = target,
			Transparency = 1,
		})
		tween:Play()
		task.delay(0.6, function()
			cube:Destroy()
		end)
	end
end

-- Caisse d'argent touchee (D11) : des pieces jaillissent de la caisse puis retombent, et un petit compteur « +N » flotte
-- et monte. Purement cosmetique : le serveur a deja credite les pieces, la course ne s'arrete pas. amount = 0 (entrainement
-- libre) : pieces seulement, sans compteur.
function FlightFX:CrateHit(pos, amount)
	local COINS = 9
	for i = 1, COINS do
		local angle = (i / COINS) * math.pi * 2
		local coin = neonPart("CrateCoin", Vector3.new(0.3, 1.4, 1.4), YELLOW)
		coin.Shape = Enum.PartType.Cylinder
		coin.Position = pos
		coin.Parent = self.Folder
		local reach = 2.5 + (i % 3)
		local peak = pos + Vector3.new(math.cos(angle) * reach * 0.6, 5 + (i % 4), math.sin(angle) * reach * 0.6)
		local ground = pos + Vector3.new(math.cos(angle) * reach, -0.6, math.sin(angle) * reach)
		TweenService:Create(coin, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = peak,
		}):Play()
		task.delay(0.25, function()
			TweenService:Create(coin, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Position = ground,
				Transparency = 1,
			}):Play()
		end)
		task.delay(0.8, function()
			coin:Destroy()
		end)
	end
	if type(amount) ~= "number" or amount <= 0 then
		return
	end
	local anchor = neonPart("CrateCounter", Vector3.new(0.5, 0.5, 0.5), YELLOW)
	anchor.Transparency = 1
	anchor.Position = pos + Vector3.new(0, 3, 0)
	anchor.Parent = self.Folder
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.new(0, 110, 0, 34)
	billboard.AlwaysOnTop = true
	billboard.Adornee = anchor
	billboard.Parent = anchor
	local text = Instance.new("TextLabel")
	text.Size = UDim2.new(1, 0, 1, 0)
	text.BackgroundTransparency = 1
	text.TextScaled = true
	text.Font = Enum.Font.GothamBold
	text.TextColor3 = YELLOW
	text.TextStrokeTransparency = 0
	text.Text = string.format("+%d", math.floor(amount))
	text.Parent = billboard
	TweenService:Create(anchor, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = anchor.Position + Vector3.new(0, 5, 0),
	}):Play()
	task.delay(1, function()
		anchor:Destroy()
	end)
end

-- Cache des modeles de la piste du joueur : rempli une fois par GetDescendants, puis tenu a jour par
-- DescendantAdded / DescendantRemoving (les segments recycles retirent et remettent leurs modeles).
-- Evite de parcourir toute la piste 12 fois par seconde ; les cibles trouvees restent les memes.
local function disconnectCache(self)
	local cache = self.TargetCache
	if cache then
		for _, conn in ipairs(cache.Conns) do
			conn:Disconnect()
		end
		self.TargetCache = nil
	end
end

local function trackModels(self, mine)
	local cache = self.TargetCache
	if cache and cache.Root == mine then
		return cache.Models
	end
	disconnectCache(self)
	if not mine then
		return nil
	end
	local models = {}
	for _, inst in ipairs(mine:GetDescendants()) do
		if inst.ClassName == "Model" then
			models[inst] = true
		end
	end
	local conns = {
		mine.DescendantAdded:Connect(function(inst)
			if inst.ClassName == "Model" then
				models[inst] = true
			end
		end),
		mine.DescendantRemoving:Connect(function(inst)
			models[inst] = nil
		end),
	}
	self.TargetCache = { Root = mine, Models = models, Conns = conns }
	return models
end

-- Cherche les animaux sauvages vivants de la piste du joueur dans le cercle ; surligne, le plus proche en vert.
function FlightFX:RefreshTargets(center)
	local tracks = workspace:FindFirstChild("WildRushWorld")
	tracks = tracks and tracks:FindFirstChild("Tracks")
	local mine = tracks and tracks:FindFirstChild(tostring(self.Player.UserId))
	local inside, best, bestDist = {}, nil, math.huge
	local models = trackModels(self, mine)
	if models then
		for model in pairs(models) do
			-- l'attribut est relu a chaque scan : il peut etre pose apres l'ajout du modele
			if model:GetAttribute("AnimalName") and model.Name ~= "Runaway" then
				local p = model:GetPivot().Position
				local d = math.sqrt((p.X - center.X) ^ 2 + (p.Z - center.Z) ^ 2)
				if d <= self.Radius and d > 4 then
					inside[model] = true
					if d < bestDist then
						best, bestDist = model, d
					end
				end
			end
		end
	end
	for model, highlight in pairs(self.Highlights) do
		if not inside[model] then
			highlight:Destroy()
			self.Highlights[model] = nil
		end
	end
	for model in pairs(inside) do
		local highlight = self.Highlights[model]
		if not highlight then
			highlight = Instance.new("Highlight")
			highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			highlight.Adornee = model
			highlight.Parent = model
			self.Highlights[model] = highlight
		end
		local primary = model == best
		highlight.FillColor = primary and GREEN or YELLOW
		highlight.FillTransparency = primary and 0.25 or 0.65
		highlight.OutlineColor = Color3.new(1, 1, 1)
	end
	self.BestGround = nil
	if best then
		-- sol sous la cible : rayon vers le bas, sans les animaux ni les effets
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { best, self.Folder }
		local pivot = best:GetPivot().Position
		local hit = workspace:Raycast(pivot + Vector3.new(0, 6, 0), Vector3.new(0, -40, 0), params)
		self.BestGround = hit and (hit.Position + Vector3.new(0, 0.2, 0)) or (pivot - Vector3.new(0, 2, 0))
	end
	local valid = best ~= nil
	local changed = valid ~= self.Valid
	self.Valid = valid
	return valid, changed
end

-- A appeler a chaque image (RenderStepped). Retourne (cibleValide, aChange).
function FlightFX:Update(root)
	if not self.Active or not root then
		return self.Valid, false
	end
	local now = os.clock()
	local pos = root.Position
	local center = Vector3.new(pos.X, 0.2, pos.Z)

	-- cercle jaune en pointilles qui tourne ; plus vif quand une cible est verrouillee
	local radius = self.Radius
	local spin = now * 0.9
	for i, dash in ipairs(self.Dashes) do
		local a = spin + (i / DASHES) * math.pi * 2
		local p = center + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)
		dash.Size = Vector3.new(0.6, 0.25, (math.pi * 2 * radius / DASHES) * 0.55)
		dash.CFrame = CFrame.lookAt(p, p + Vector3.new(-math.sin(a), 0, math.cos(a)))
		dash.Color = self.Valid and GREEN or YELLOW
	end

	local hand = pos + Vector3.new(0, 1.2, 0)
	if self.Rope then
		-- corde : se deploie, ondule, se tend ; segments relies de la main a la cible
		local rope = self.Rope
		local ext = math.clamp((now - rope.T0) / rope.Duration, 0, 1)
		local previous = hand
		for i, part in ipairs(self.RopeParts) do
			local s = i / ROPE_SEGMENTS
			local along = hand:Lerp(rope.Target, s * ext)
			local sag = (1 - ext * 0.75) * 2.5 * math.sin(math.pi * s)
			local wobble = math.sin(now * 28 + s * 11) * 0.7 * (1 - ext * 0.8) * math.sin(math.pi * s)
			local p = along + Vector3.new(wobble, sag, 0)
			local length = math.max((p - previous).Magnitude, 0.05)
			part.Size = Vector3.new(0.22, 0.22, length)
			part.CFrame = CFrame.lookAt(previous:Lerp(p, 0.5), p)
			previous = p
		end
	else
		-- boucle de corde qui tourne au-dessus du cavalier
		for i, part in ipairs(self.LoopParts) do
			local a = now * 7 + (i / LOOP_PARTS) * math.pi * 2
			local p = pos + Vector3.new(math.cos(a) * 2.4, 3.4 + math.sin(now * 3) * 0.2, math.sin(a) * 2.4)
			part.CFrame = CFrame.lookAt(p, p + Vector3.new(-math.sin(a), 0, math.cos(a)))
		end
	end

	-- anneau au sol sous la cible, seulement pendant la visee (pas pendant la corde)
	local ring = self.Ring
	if self.Active and self.Valid and self.BestGround and not self.Rope then
		ring.CFrame = CFrame.new(self.BestGround) * CFrame.Angles(0, 0, math.pi / 2)
		ring.Color = GREEN
		if ring.Parent ~= self.Folder then
			ring.Parent = self.Folder
		end
	elseif ring.Parent then
		ring.Parent = nil
	end

	self.Refresh -= 1
	if self.Refresh <= 0 then
		self.Refresh = 5
		return self:RefreshTargets(center)
	end
	return self.Valid, false
end

function FlightFX:Destroy()
	disconnectCache(self)
	self.Folder:Destroy()
end

return FlightFX
