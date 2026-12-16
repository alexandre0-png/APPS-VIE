-- AmbientFauna (client) : faune d'AMBIANCE strictement decorative : petits troupeaux de buffles voxel (2 a 4) qui courent
-- dans la bande entre le terrain de jeu et les falaises (|x| 25 a 28 autour de la piste), et un oiseau perche sur certaines
-- termitieres voxel. Aucune collision, aucune requete, aucun attribut AnimalName (jamais ciblee par le lasso, jamais
-- comptee par le serveur). Le plan (positions, budgets) vient de FaunaPlan (pur, teste). Budgets : MaxBuffalo (9)
-- buffles de 9 pieces, MaxBirds (2) oiseaux de 4 pieces. Tout est cree/detruit hors des images critiques et nettoye
-- hors course. NON VERIFIE hors Studio : l'apparence et la hauteur du sol (on reprend celle du cavalier).
-- Oiseau : modele Blender APPROUVE (Assets.Ambient.Bird, copie « AmbientBird » dans ReplicatedStorage.WildRushDecor par
-- le serveur) passe au garde-fou Decor (hauteur BirdHeight, <= 8 pieces) ; absent ou hors gabarit => oiseau voxel.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local FaunaPlan = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("FaunaPlan"))
local AssetGauge = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("AssetGauge"))

local AmbientFauna = {}
AmbientFauna.__index = AmbientFauna

local function block(parent, name, size, color, cf)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CFrame = cf
	p.Parent = parent
	return p
end

-- Buffle voxel de 9 pieces, tete vers -Z, pieds a y = 0 (modele centre sur l'origine).
local function buildBuffalo()
	local m = Instance.new("Model")
	m.Name = "DecorBuffalo"
	local grey, dark, horn = Color3.fromRGB(86, 90, 98), Color3.fromRGB(62, 64, 72), Color3.fromRGB(226, 220, 200)
	local root = block(m, "Body", Vector3.new(2.6, 2.1, 4.2), grey, CFrame.new(0, 2.2, 0))
	block(m, "Hump", Vector3.new(2, 0.8, 1.8), dark, CFrame.new(0, 3.5, -0.7))
	block(m, "Head", Vector3.new(1.5, 1.4, 1.5), dark, CFrame.new(0, 2.0, -2.7))
	block(m, "HornL", Vector3.new(1.3, 0.25, 0.3), horn, CFrame.new(-1.2, 2.75, -2.6))
	block(m, "HornR", Vector3.new(1.3, 0.25, 0.3), horn, CFrame.new(1.2, 2.75, -2.6))
	for i, off in ipairs({ { -0.8, -1.5 }, { 0.8, -1.5 }, { -0.8, 1.5 }, { 0.8, 1.5 } }) do
		block(m, "Leg" .. i, Vector3.new(0.6, 1.2, 0.6), dark, CFrame.new(off[1], 0.6, off[2]))
	end
	m.PrimaryPart = root
	return m
end

AmbientFauna.BirdHeight = 1.1 -- studs (l'oiseau voxel fait ~1 stud)
AmbientFauna.BirdMaxLen = 1.8

-- Oiseau approuve (copie du gabarit serveur), pivot centre-bas ; nil si absent ou refuse (un seul warn par gabarit).
local birdRejected = false
local function approvedBird()
	local folder = not birdRejected and ReplicatedStorage:FindFirstChild("WildRushDecor")
	local template = folder and folder:FindFirstChild("AmbientBird")
	if not template then
		return nil
	end
	local ok, copy = pcall(function()
		return template:Clone()
	end)
	if not ok or not copy then
		return nil
	end
	local fits = AssetGauge.guard(copy, "Decor", {
		Id = "AmbientBird",
		Target = AmbientFauna.BirdHeight,
		MaxLen = AmbientFauna.BirdMaxLen,
	}, { CFrame = CFrame, Enum = Enum, warn = warn, print = print })
	if not fits then
		birdRejected = true -- jamais reessaye : oiseau voxel pour toute la session
		copy:Destroy()
		return nil
	end
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	copy.Name = "DecorBird"
	return copy
end

-- Retour : modele, hauteur du pivot au-dessus du point d'appui (0 : pivot centre-bas ; 0,3 : centre du corps voxel).
local function buildBird()
	local art = approvedBird()
	if art then
		return art, 0
	end
	local m = Instance.new("Model")
	m.Name = "DecorBird"
	local body = block(m, "Body", Vector3.new(0.7, 0.6, 1.0), Color3.fromRGB(40, 38, 44), CFrame.new(0, 0.3, 0))
	block(m, "Head", Vector3.new(0.45, 0.45, 0.45), Color3.fromRGB(52, 48, 56), CFrame.new(0, 0.8, -0.45))
	block(m, "Beak", Vector3.new(0.15, 0.15, 0.35), Color3.fromRGB(240, 150, 40), CFrame.new(0, 0.78, -0.82))
	block(m, "Tail", Vector3.new(0.3, 0.1, 0.6), Color3.fromRGB(30, 28, 34), CFrame.new(0, 0.35, 0.7))
	m.PrimaryPart = body
	return m, 0.3
end

-- Obstacles de la piste du joueur (termitieres ou se percher) : ensemble rempli une fois, puis tenu a jour par
-- DescendantAdded / Removing. Remplace le cache de l'ancien DangerFX (supprime, regle R9).
local function obstacleSet(self)
	local world = workspace:FindFirstChild("WildRushWorld")
	local tracks = world and world:FindFirstChild("Tracks")
	local folder = tracks and tracks:FindFirstChild(tostring(self.Player.UserId))
	local cache = self.ObstacleCache
	if cache and cache.Root == folder then
		return cache.Set
	end
	if cache then
		for _, c in ipairs(cache.Conns) do
			c:Disconnect()
		end
		self.ObstacleCache = nil
	end
	if not folder then
		return nil
	end
	local function isObstacle(inst)
		return inst.ClassName == "Part" and inst.Name == "Obstacle"
	end
	local set = {}
	for _, inst in ipairs(folder:GetDescendants()) do
		if isObstacle(inst) then
			set[inst] = true
		end
	end
	local conns = {
		folder.DescendantAdded:Connect(function(inst)
			if isObstacle(inst) then
				set[inst] = true
			end
		end),
		folder.DescendantRemoving:Connect(function(inst)
			set[inst] = nil
		end),
	}
	self.ObstacleCache = { Root = folder, Set = set, Conns = conns }
	return set
end

-- deps : { getRoot, isActive, getGroundY, getObstacles = () -> set d'Instances ou nil (facultatif : sinon obstacleSet) }
function AmbientFauna.new(player, deps)
	local self = setmetatable({}, AmbientFauna)
	self.Player = player
	self.Deps = deps
	self.Folder = Instance.new("Folder")
	self.Folder.Name = "WildRushFauna"
	self.Folder.Parent = workspace
	self.Herds = {}
	self.Birds = {} -- obstacle -> modele
	self.BirdCount = 0
	self.Seed = 0
	self.Clock = 0
	self.NextHerd = 0
	self.NextBirds = 0
	return self
end

function AmbientFauna:Clear()
	for _, herd in ipairs(self.Herds) do
		for _, member in ipairs(herd.Members) do
			member.Model:Destroy()
		end
	end
	self.Herds = {}
	for _, bird in pairs(self.Birds) do
		bird:Destroy()
	end
	self.Birds = {}
	self.BirdCount = 0
end

function AmbientFauna:Alive()
	local n = 0
	for _, herd in ipairs(self.Herds) do
		n += #herd.Members
	end
	return n
end

function AmbientFauna:Update(dt)
	local root = self.Deps.getRoot()
	if not self.Deps.isActive() or not root then
		if #self.Herds > 0 or self.BirdCount > 0 then
			self:Clear()
		end
		return
	end
	dt = math.clamp(dt, 0, 0.1)
	self.Clock += dt
	local rz = root.Position.Z
	local origin = self.Player:GetAttribute("TrackOriginX") or 0
	local groundY = self.Deps.getGroundY() or 0.2

	-- apparition d'un troupeau
	if self.Clock >= self.NextHerd and #self.Herds < FaunaPlan.MaxHerds then
		self.NextHerd = self.Clock + FaunaPlan.Interval
		self.Seed += 1
		local plan = FaunaPlan.herd(self.Seed + math.floor(rz), rz, self:Alive())
		if plan then
			local herd = { X = origin + plan.X, Z = plan.Z, Speed = plan.Speed, Members = {} }
			for i, mem in ipairs(plan.Members) do
				local model = buildBuffalo()
				model.Parent = self.Folder
				herd.Members[i] = { Model = model, Dx = mem.dx, Dz = mem.dz, Phase = i * 1.7 }
			end
			table.insert(self.Herds, herd)
		end
	end
	-- deplacement, rebond de course, retrait
	for h = #self.Herds, 1, -1 do
		local herd = self.Herds[h]
		herd.Z -= herd.Speed * dt
		if FaunaPlan.expired(herd.Z, rz) then
			for _, member in ipairs(herd.Members) do
				member.Model:Destroy()
			end
			table.remove(self.Herds, h)
		else
			for _, member in ipairs(herd.Members) do
				local bob = math.abs(math.sin(self.Clock * 9 + member.Phase)) * 0.35
				member.Model:PivotTo(
					CFrame.new(herd.X + member.Dx, groundY + bob + 2.2, herd.Z + member.Dz) -- pivot = centre du corps (y local 2,2)
						* CFrame.Angles(math.sin(self.Clock * 9 + member.Phase) * 0.04, 0, 0)
				)
			end
		end
	end

	-- oiseaux perches sur termitieres voxel (balayage 2 fois par seconde)
	if self.Clock >= self.NextBirds then
		self.NextBirds = self.Clock + 0.5
		for obstacle, bird in pairs(self.Birds) do
			if not obstacle.Parent or obstacle.Position.Z > rz + FaunaPlan.DespawnBehind then
				bird:Destroy()
				self.Birds[obstacle] = nil
				self.BirdCount -= 1
			end
		end
		local set = if self.Deps.getObstacles then self.Deps.getObstacles() else obstacleSet(self)
		if set and self.BirdCount < FaunaPlan.MaxBirds then
			for obstacle in pairs(set) do
				local tier = obstacle.Parent and obstacle:FindFirstChild("Tier2")
				if
					tier
					and tier.Transparency < 1
					and obstacle:GetAttribute("Perch") ~= false -- retours3 : Tier2 = ombre de pied au sol (pas un sommet)
					and not self.Birds[obstacle]
					and FaunaPlan.birdWindow(obstacle.Position.Z, rz)
					and FaunaPlan.birdWanted(obstacle.Position.X, obstacle.Position.Z, self.BirdCount)
				then
					local bird, lift = buildBird()
					local top = tier.Position + Vector3.new(0, tier.Size.Y / 2 + lift, 0) -- pivot du modele au-dessus du sommet
					bird.Parent = self.Folder
					bird:PivotTo(CFrame.new(top) * CFrame.Angles(0, math.rad(20 + (self.Seed * 47) % 120), 0))
					self.Birds[obstacle] = bird
					self.BirdCount += 1
					if self.BirdCount >= FaunaPlan.MaxBirds then
						break
					end
				end
			end
		end
	end
end

function AmbientFauna:Destroy()
	self:Clear()
	if self.ObstacleCache then
		for _, c in ipairs(self.ObstacleCache.Conns) do
			c:Disconnect()
		end
		self.ObstacleCache = nil
	end
	self.Folder:Destroy()
end

return AmbientFauna
