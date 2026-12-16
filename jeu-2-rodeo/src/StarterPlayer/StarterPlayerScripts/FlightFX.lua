-- FlightFX : effets visuels LOCAUX du saut-lasso (cercle de ciblage jaune en pointilles, UN SEUL animal surligne en jaune,
-- boucle et corde animees, anneau de cubes dores au rattrapage, explosions de cubes, poussiere voxel derriere la monture,
-- ombre douce). Purement cosmetique : le serveur decide seul de la cible et de la capture.
-- Budgets : au plus MaxLive cubes d'explosion vivants (Burst, Impact, CrateHit), DUST_POOL cubes de poussiere reutilises,
-- un seul Highlight (la limite Roblox est de 31). NON VERIFIE hors Studio : tout le rendu.

local TweenService = game:GetService("TweenService")

local FlightFX = {}
FlightFX.__index = FlightFX

local DASHES = 28
local ROPE_SEGMENTS = 14
local LOOP_PARTS = 10
local YELLOW = Color3.fromRGB(255, 214, 40)
local GOLD = Color3.fromRGB(255, 200, 70)
local BEIGE = Color3.fromRGB(236, 220, 160)
local PALE = Color3.fromRGB(255, 245, 205)
local GRASS = Color3.fromRGB(140, 205, 60)
local FOOT_DASHES = 16
local FOOT_RADIUS = 4.2
local TRAIL = Color3.fromRGB(240, 232, 190) -- beige pale de la traînée de cubes
local DUST_POOL = 24 -- traînée : cubes réutilisés (jamais créés à la volée), toujours <= MaxLive
local DUST_LIFE = 1.2
FlightFX.MaxLive = 90
FlightFX.DustPool = DUST_POOL

-- v95 (R10) : couleur de la poussiere de galop selon l'ile sous la monture (IslandFx), modules charges a la demande
-- (sous pcall : sans eux, beige d'origine).
local DustEnv = nil
local function dustColorAt(player, z)
	if DustEnv == nil then
		local ok, env = pcall(function()
			local wr = game:GetService("ReplicatedStorage"):FindFirstChild("WildRush")
			return {
				IslandFx = require(wr:FindFirstChild("IslandFx")),
				Scenery = require(wr:FindFirstChild("Scenery")),
				GameConfig = require(wr:FindFirstChild("GameConfig")),
				ZonesText = false,
				Zones = nil,
				Cache = {},
			}
		end)
		DustEnv = ok and env or false
	end
	if not DustEnv then
		return TRAIL
	end
	local text = player and player:GetAttribute("RunZones")
	if text ~= DustEnv.ZonesText then
		DustEnv.ZonesText = text
		DustEnv.Zones = DustEnv.Scenery.parseZones(text)
	end
	local zone = DustEnv.Scenery.zoneAtZ(z, DustEnv.Zones, DustEnv.GameConfig)
	local c = DustEnv.Cache[zone]
	if not c then
		local rgb = DustEnv.IslandFx.dustColor(zone)
		c = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
		DustEnv.Cache[zone] = c
	end
	return c
end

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
	-- poussiere, ombre : dossier separe (ils vivent toute la course, pas seulement pendant un saut)
	self.AmbientFolder = Instance.new("Folder")
	self.AmbientFolder.Name = "WildRushAmbient"
	self.AmbientFolder.Parent = workspace
	self.Live = 0 -- cubes d'explosion vivants (budget MaxLive)
	self.Dust, self.DustNext, self.DustClock = nil, 1, 0
	self.GroundY, self.GroundTick = 0.2, 0
	self.LastRoot = nil
	self.Active = false
	self.Radius = 9 -- zone d'accroche (GameConfig.Flight.CatchRadius), remplacee a chaque saut
	self.Dashes, self.RopeParts, self.LoopParts, self.FootDashes = {}, {}, {}, {}
	for i = 1, DASHES do
		self.Dashes[i] = neonPart("Dash" .. i, Vector3.new(0.6, 0.25, 1), YELLOW)
	end
	for i = 1, FOOT_DASHES do
		self.FootDashes[i] = neonPart("FootDash" .. i, Vector3.new(0.9, 0.2, 1), YELLOW)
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
	self.Highlight = nil -- UN seul Highlight, reutilise (la cible la plus proche)
	self.Refresh = 0
	self.Valid = nil
	return self
end

local function setVisible(parts, folder, visible)
	for _, part in ipairs(parts) do
		part.Parent = visible and folder or nil
	end
end

-- Debut du saut : le cercle (zone d'accroche, rayon fourni par le serveur) apparait.
function FlightFX:Begin(radius)
	self.Active = true
	self.Radius = radius or 9
	self.TargetPos, self.TargetModel = nil, nil
	self.Rope = nil
	self.Valid = nil -- force la mise a jour du libelle de cible au premier scan du saut
	self.Refresh = 0
	setVisible(self.Dashes, self.Folder, true)
	setVisible(self.FootDashes, self.Folder, true)
	setVisible(self.LoopParts, self.Folder, true)
	setVisible(self.RopeParts, self.Folder, false)
end

-- Cible du plongeon annoncee par le SERVEUR (position monde, ou nil) : seul cet animal est surligne.
function FlightFX:SetTarget(pos)
	self.TargetPos = pos
	self.TargetModel = nil
	self.Refresh = 0 -- nouveau balayage a la prochaine image
end

-- Corde lancee : elle se deploie vers la cible pendant `duration` secondes.
function FlightFX:ThrowRope(targetPos, duration)
	self.Rope = { T0 = os.clock(), Duration = math.max(duration or 0.18, 0.05), Target = targetPos }
	setVisible(self.RopeParts, self.Folder, true)
	setVisible(self.LoopParts, self.Folder, false)
end

local function clearHighlight(self)
	local highlight = self.Highlight
	if highlight then
		highlight.Adornee = nil
		highlight.Parent = nil
	end
end

-- Fin du saut (capture, chute ou fin de course) ; burst = position d'un eclat de capture (optionnel).
function FlightFX:End(burstPos)
	self.Active = false
	self.TargetPos, self.TargetModel = nil, nil
	self.Rope = nil
	self.Valid = nil
	self.Ring.Parent = nil
	setVisible(self.Dashes, self.Folder, false)
	setVisible(self.FootDashes, self.Folder, false)
	setVisible(self.LoopParts, self.Folder, false)
	setVisible(self.RopeParts, self.Folder, false)
	clearHighlight(self)
	if burstPos then
		self:Burst(burstPos)
	end
end

-- Cube d'effet (budget MaxLive) : nil si le budget est atteint (l'effet est alors simplement reduit).
local function spawnCube(self, name, size, color, pos)
	if self.Live >= FlightFX.MaxLive then
		return nil
	end
	self.Live += 1
	local cube = neonPart(name, Vector3.new(size, size, size), color)
	cube.Material = Enum.Material.SmoothPlastic
	cube.Position = pos
	cube.Parent = self.Folder
	return cube
end

local function releaseCube(self, cube, life)
	task.delay(life, function()
		cube:Destroy()
		self.Live = math.max(0, self.Live - 1)
	end)
end

-- Cube qui part vers `target` en s'effacant (explosion) puis disparait.
local function flyCube(self, cube, target, life)
	TweenService:Create(cube, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = target,
		Transparency = 1,
	}):Play()
	releaseCube(self, cube, life + 0.1)
end

-- Explosion de cubes dores/beiges + anneau dore qui s'etend + eclats verts d'herbe (rattrapage, canon).
function FlightFX:Burst(pos)
	-- anneau de cubes dores qui s'etend au sol
	local ringCount = 14
	for i = 1, ringCount do
		local angle = (i / ringCount) * math.pi * 2
		local cube = spawnCube(
			self,
			"Burst",
			1.0,
			i % 3 == 0 and PALE or GOLD,
			pos + Vector3.new(math.cos(angle) * 1.5, -0.8, math.sin(angle) * 1.5)
		)
		if cube then
			flyCube(self, cube, pos + Vector3.new(math.cos(angle) * 9, -0.8, math.sin(angle) * 9), 0.6)
		end
	end
	-- explosion de cubes qui retombent
	for i = 1, 10 do
		local angle = (i / 10) * math.pi * 2 + 0.3
		local cube = spawnCube(self, "Burst", 0.6 + (i % 3) * 0.25, i % 2 == 0 and GOLD or BEIGE, pos)
		if cube then
			flyCube(self, cube, pos + Vector3.new(math.cos(angle) * 5, 2.5 + (i % 3) * 1.8, math.sin(angle) * 5), 0.55)
		end
	end
	self:Impact(pos)
end

-- Petits eclats verts d'herbe (et un peu de terre) a l'impact : atterrissage, chute, capture.
function FlightFX:Impact(pos)
	for i = 1, 6 do
		local angle = (i / 6) * math.pi * 2 + 0.7
		local cube = spawnCube(self, "Burst", 0.4 + (i % 2) * 0.2, i % 3 == 0 and BEIGE or GRASS, pos)
		if cube then
			flyCube(
				self,
				cube,
				pos + Vector3.new(math.cos(angle) * 3.2, 1.6 + (i % 3) * 0.8, math.sin(angle) * 3.2),
				0.45
			)
		end
	end
end

-- Atterrissage en selle (LandingPose) : petite bouffee de poussiere beige au sol, qui s'etale et s'efface (0,45 s).
-- LEGER : au plus 8 cubes (budget MaxLive commun), aucun anneau dore, aucune secousse de camera. pos = point au SOL.
FlightFX.LandDustCubes = 8
function FlightFX:LandDust(pos, strength)
	if typeof(pos) ~= "Vector3" then
		return 0
	end
	local k = math.clamp(tonumber(strength) or 1, 0, 1)
	local n = math.floor(FlightFX.LandDustCubes * k + 0.5)
	local made = 0
	for i = 1, n do
		local angle = (i / n) * math.pi * 2 + 0.4
		local start = pos + Vector3.new(math.cos(angle) * 1.6, 0.35, math.sin(angle) * 1.6)
		local cube = spawnCube(self, "LandDust", 0.55 + (i % 3) * 0.2, i % 2 == 0 and TRAIL or BEIGE, start)
		if cube then
			made += 1
			cube.Transparency = 0.25
			flyCube(
				self,
				cube,
				pos
					+ Vector3.new(
						math.cos(angle) * (3.2 + 1.3 * k),
						0.6 + (i % 2) * 0.5,
						math.sin(angle) * (3.2 + 1.3 * k)
					),
				0.45
			)
		end
	end
	return made
end

-- Caisse d'argent touchee (D11) : la caisse eclate en cubes dores/beiges qui jaillissent puis retombent, et un petit
-- compteur « +N » flotte et monte. Purement cosmetique : le serveur a deja credite les pieces, la course ne s'arrete pas.
-- amount = 0 (entrainement libre) : cubes seulement, sans compteur.
function FlightFX:CrateHit(pos, amount)
	local CUBES = 12
	for i = 1, CUBES do
		local angle = (i / CUBES) * math.pi * 2
		local cube = spawnCube(self, "CrateCoin", 0.5 + (i % 3) * 0.25, i % 3 == 0 and BEIGE or GOLD, pos)
		if cube then
			local reach = 2.5 + (i % 3)
			local peak = pos + Vector3.new(math.cos(angle) * reach * 0.6, 4 + (i % 4), math.sin(angle) * reach * 0.6)
			local ground = pos + Vector3.new(math.cos(angle) * reach, -0.6, math.sin(angle) * reach)
			TweenService:Create(cube, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = peak,
			}):Play()
			task.delay(0.25, function()
				TweenService:Create(cube, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
					Position = ground,
					Transparency = 1,
				}):Play()
			end)
			releaseCube(self, cube, 0.8)
		end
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
	text.Font = (function()
		local ok, font = pcall(function()
			local Theme = require(game:GetService("ReplicatedStorage"):WaitForChild("WildRush"):WaitForChild("Theme"))
			return Enum.Font[Theme.fontName("Number")]
		end)
		return ok and font or Enum.Font.FredokaOne
	end)()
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

-- Surligne l'animal sauvage vise par le SERVEUR (SetTarget) : le modele de la piste le plus proche de la position annoncee,
-- suivi ensuite tant qu'il reste sur la piste (les animaux errent). Sans cible serveur : rien n'est surligne.
function FlightFX:RefreshTargets(_center)
	local tracks = workspace:FindFirstChild("WildRushWorld")
	tracks = tracks and tracks:FindFirstChild("Tracks")
	local mine = tracks and tracks:FindFirstChild(tostring(self.Player.UserId))
	local best, bestDist = nil, math.huge
	local models = trackModels(self, mine)
	local aim = self.TargetPos
	if self.TargetModel and models and models[self.TargetModel] and self.TargetModel.Parent then
		best = self.TargetModel
	elseif aim and models then
		for model in pairs(models) do
			-- l'attribut est relu a chaque scan : il peut etre pose apres l'ajout du modele
			if model:GetAttribute("AnimalName") and model.Name ~= "Runaway" then
				local p = model:GetPivot().Position
				local d = math.sqrt((p.X - aim.X) ^ 2 + (p.Z - aim.Z) ^ 2)
				if d <= 8 and d < bestDist then
					best, bestDist = model, d
				end
			end
		end
	end
	self.TargetModel = best
	-- UN seul surlignage jaune, sur la cible la plus proche (limite Roblox : 31 Highlight ; ici 1)
	if best then
		local highlight = self.Highlight
		if not highlight then
			highlight = Instance.new("Highlight")
			highlight.Name = "Highlight"
			highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			highlight.FillColor = YELLOW
			highlight.FillTransparency = 0.15
			highlight.OutlineColor = PALE
			highlight.OutlineTransparency = 0
			self.Highlight = highlight
		end
		if highlight.Adornee ~= best then
			highlight.Adornee = best
			highlight.Parent = best
		end
	else
		clearHighlight(self)
	end
	self.BestGround = nil
	if best then
		-- sol sous la cible : rayon vers le bas, sans les animaux ni les effets
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { best, self.Folder, self.AmbientFolder }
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

	-- cercle de portee : pointilles jaunes qui tournent (plus vifs quand une cible est verrouillee) ;
	-- cercle de pied : pointilles jaunes epais autour du cavalier, comme la reference (a pied / en l'air)
	local groundY = self.GroundY or 0.2
	center = Vector3.new(pos.X, groundY + 0.15, pos.Z)
	local radius = self.Radius
	local spin = now * 0.9
	local dashAlpha = self.Valid and 0.05 or 0.5
	for i, dash in ipairs(self.Dashes) do
		local a = spin + (i / DASHES) * math.pi * 2
		local p = center + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)
		dash.Size = Vector3.new(0.7, 0.2, (math.pi * 2 * radius / DASHES) * 0.5)
		dash.CFrame = CFrame.lookAt(p, p + Vector3.new(-math.sin(a), 0, math.cos(a)))
		dash.Color = YELLOW
		dash.Transparency = dashAlpha
	end
	for i, dash in ipairs(self.FootDashes) do
		local a = -now * 1.4 + (i / FOOT_DASHES) * math.pi * 2
		local p = center + Vector3.new(math.cos(a) * FOOT_RADIUS, 0, math.sin(a) * FOOT_RADIUS)
		dash.Size = Vector3.new(0.9, 0.2, (math.pi * 2 * FOOT_RADIUS / FOOT_DASHES) * 0.55)
		dash.CFrame = CFrame.lookAt(p, p + Vector3.new(-math.sin(a), 0, math.cos(a)))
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
		ring.Color = YELLOW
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

-- Poussiere voxel derriere la monture + ombre douce sous le cavalier. A appeler a chaque image ; riding = faux masque tout.
-- Les cubes de poussiere sont reutilises (DUST_POOL) : aucune creation d'instance a chaque image.
function FlightFX:Ambient(root, dt, riding)
	local ambient = self.AmbientFolder
	if not riding or not root then
		self.LastRoot = nil
		if self.Shadow and self.Shadow.Parent then
			self.Shadow.Parent = nil
		end
		if self.Dust then
			for _, d in ipairs(self.Dust) do
				d.Age = nil
				d.Part.Parent = nil
			end
		end
		return
	end
	dt = math.clamp(dt or 1 / 60, 0.0001, 0.1)
	local pos = root.Position
	-- sol sous le cavalier : un rayon toutes les 4 images (ignore le cavalier, sa monture et les effets)
	self.GroundTick -= 1
	if self.GroundTick <= 0 then
		self.GroundTick = 4
		pcall(function()
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			local skip = { root.Parent, self.Folder, ambient }
			params.FilterDescendantsInstances = skip
			-- les animaux (monture, decor vivant) ne comptent pas comme sol : on les ecarte et on retire (3 essais)
			for _ = 1, 3 do
				local hit = workspace:Raycast(pos + Vector3.new(0, 2, 0), Vector3.new(0, -120, 0), params)
				if not hit then
					return
				end
				local model = hit.Instance and hit.Instance:FindFirstAncestorWhichIsA("Model")
				if model and (model:GetAttribute("AnimalName") or model:GetAttribute("WRMount")) then
					table.insert(skip, model)
					params.FilterDescendantsInstances = skip
				else
					self.GroundY = hit.Position.Y
					return
				end
			end
		end)
	end
	local groundY = self.GroundY or 0.2
	local height = math.max(pos.Y - groundY, 0)

	-- ombre douce : disque sombre plat, plus petit et plus pale quand le cavalier est en l'air
	local shadow = self.Shadow
	if not shadow then
		shadow = Instance.new("Part")
		shadow.Name = "RiderShadow"
		shadow.Anchored = true
		shadow.CanCollide = false
		shadow.CanQuery = false
		shadow.CanTouch = false
		shadow.CastShadow = false
		shadow.Shape = Enum.PartType.Cylinder
		shadow.Material = Enum.Material.SmoothPlastic
		shadow.Color = Color3.fromRGB(40, 36, 20)
		self.Shadow = shadow
	end
	local size = math.clamp(7.5 - height * 0.12, 3, 7.5)
	shadow.Size = Vector3.new(0.1, size, size * 0.8)
	shadow.Transparency = math.clamp(0.55 + height * 0.012, 0.55, 0.85)
	shadow.CFrame = CFrame.new(pos.X, groundY + 0.08, pos.Z) * CFrame.Angles(0, 0, math.pi / 2)
	if shadow.Parent ~= ambient then
		shadow.Parent = ambient
	end

	-- vitesse au sol d'apres la position (la pose est deja lissee par RideFX avant la camera)
	local speed = 0
	local dirX, dirZ = 0, 1
	if self.LastRoot then
		local dx, dz = pos.X - self.LastRoot.X, pos.Z - self.LastRoot.Z
		local dist = math.sqrt(dx * dx + dz * dz)
		if dist < 40 then
			speed = dist / dt
			if dist > 1e-4 then
				dirX, dirZ = dx / dist, dz / dist
			end
		end
	end
	self.LastRoot = pos

	-- reserve de cubes de poussiere beiges, creee a la premiere utilisation
	if not self.Dust then
		self.Dust = {}
		for i = 1, DUST_POOL do
			local part = neonPart("Dust" .. i, Vector3.new(1, 1, 1), TRAIL)
			part.Material = Enum.Material.SmoothPlastic
			self.Dust[i] = { Part = part, Age = nil, Size = 1, Rise = 1 }
		end
	end
	self.DustClock += dt
	if speed > 8 and height < 1.5 and self.DustClock >= 0.05 then
		self.DustClock = 0
		local d = self.Dust[self.DustNext]
		self.DustNext = self.DustNext % DUST_POOL + 1
		local jitter = ((self.DustNext * 37) % 11) / 11 - 0.5 -- decalage deterministe : pas d'aleatoire par image
		d.Age = 0
		d.Size = 0.7 + ((self.DustNext * 17) % 7) / 7 * 1.1
		d.Rise = 0.3 + ((self.DustNext * 13) % 5) / 5 * 0.7 -- la traînée reste au sol et se dissipe
		d.Base = Vector3.new(pos.X - dirX * 2.6 + jitter * 2.2, groundY + 0.4, pos.Z - dirZ * 2.6 + -jitter * 2.2)
		d.Part.Size = Vector3.new(d.Size, d.Size, d.Size)
		local okColor, dustColor = pcall(dustColorAt, self.Player, pos.Z)
		d.Part.Color = okColor and dustColor or TRAIL
		d.Part.Parent = ambient
	end
	for _, d in ipairs(self.Dust) do
		if d.Age then
			d.Age += dt
			local t = d.Age / DUST_LIFE
			if t >= 1 then
				d.Age = nil
				d.Part.Parent = nil
			else
				local grow = d.Size * (1 - t * 0.35)
				d.Part.Size = Vector3.new(grow, grow, grow)
				d.Part.Position = d.Base + Vector3.new(0, d.Rise * t, 0)
				d.Part.Transparency = 0.25 + 0.75 * t * t
			end
		end
	end
end

function FlightFX:Destroy()
	disconnectCache(self)
	self.Folder:Destroy()
	self.AmbientFolder:Destroy()
	if self.Highlight then
		self.Highlight:Destroy()
	end
end

return FlightFX
