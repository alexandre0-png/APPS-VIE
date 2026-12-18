--!strict
-- ForestClient : instancie LOCALEMENT la forêt planifiée par Shared/ForestPlan autour de la caméra (aucun arbre côté serveur, aucune
-- réplication). Le plan vient des règles de Config/Forest (altitude, pente, bosquets, clairières, lisières) et du monde (ForestWorld :
-- hauteur du terrain, dégagement des pistes, câbles, village, plateaux). Déterministe : tous les joueurs voient les mêmes arbres.
-- Modèles Blender (ReplicatedStorage.DecorModels, chargés par DecorLoader) avec LOD selon la distance ; repère procédural si le modèle manque.
-- Tout est Anchored, CanCollide = false, CanQuery = false, CanTouch = false. NON TESTÉ DANS STUDIO.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local ForestPlan = require(Shared:WaitForChild("ForestPlan")) :: any
local ForestWorld = require(Shared:WaitForChild("ForestWorld")) :: any
local Forest = require(Config:WaitForChild("Forest")) :: any
local WorldLife = require(Config:WaitForChild("WorldLife")) :: any
local F = WorldLife.Forest

if not F.enabled then
	return
end

local libs = {
	TrackKit = require(Shared:WaitForChild("TrackKit")) :: any,
	VillageKit = require(Shared:WaitForChild("VillageKit")) :: any,
	WorldField = require(Shared:WaitForChild("WorldField")) :: any,
	LiftLogic = require(Shared:WaitForChild("LiftLogic")) :: any,
	Tracks = require(Config:WaitForChild("Tracks")) :: any,
	Lifts = require(Config:WaitForChild("Lifts")) :: any,
	Village = require(Config:WaitForChild("Village")) :: any,
	World = require(Config:WaitForChild("World")) :: any,
}

local mobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local quality = if mobile then F.mobileQuality else 1
local radius = if mobile then F.radius.mobile else F.radius.pc
local maxItems = if mobile then F.maxItems.mobile else F.maxItems.pc
local activeItems = 0 -- éléments vivants (plafond maxItems)
local plannedItems = 0 -- éléments planifiés des blocs vivants (lu par World/WorldAuditClient avec Alive)

local root = Instance.new("Folder")
root.Name = "ForestLocal"
root.Parent = Workspace

-- Chiffres lus par World/WorldAuditClient : éléments vivants / planifiés, état du monde de la forêt.
local function publish()
	root:SetAttribute("Alive", activeItems)
	root:SetAttribute("Planned", plannedItems)
end

-- ===== Monde (construit en tâche de fond, sans bloquer le démarrage) =====
local env: any = nil
task.spawn(function()
	local allowDev = Workspace:GetAttribute("AllowDevContent")
	if allowDev == nil then
		for _ = 1, 60 do -- le serveur publie l'attribut à la fin de la construction du terrain
			task.wait(0.5)
			allowDev = Workspace:GetAttribute("AllowDevContent")
			if allowDev ~= nil then
				break
			end
		end
	end
	local ok, res = pcall(ForestWorld.env, libs, allowDev == true, function()
		task.wait()
	end)
	if ok then
		env = res
		root:SetAttribute("EnvReady", true)
	else
		root:SetAttribute("EnvReady", false)
		warn("[Forest] monde indisponible : " .. tostring(res))
	end
end)

-- ===== Modèles =====
local templates: { [string]: Instance? } = {}
local function template(name: string): Instance?
	local lib = ReplicatedStorage:FindFirstChild("DecorModels")
	local t = lib and lib:FindFirstChild(name)
	if t then
		local sizeOk = true
		if t:IsA("Model") then
			local s = t:GetExtentsSize()
			sizeOk = s.Y >= 1 and s.Y <= 120 and s.X <= 80 and s.Z <= 80 -- garde-fou contre un import aberrant
		end
		if not sizeOk then
			return nil
		end
	end
	templates[name] = t
	return t
end

local function classOf(model: string): string
	if string.find(model, "Birch") then
		return "birch"
	elseif string.find(model, "Larch") then
		return "larch"
	elseif string.find(model, "Pin_Nain") or string.find(model, "Shrub") or string.find(model, "Sapling") then
		return "low"
	elseif string.find(model, "Rocher") then
		return "rock"
	elseif string.find(model, "Log") or string.find(model, "Souche") or string.find(model, "Arbre_Mort") then
		return "wood"
	end
	return "conifer"
end

local function newPart(parent: Instance, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

-- Repère procédural léger quand le modèle n'est pas (encore) chargé.
local function proceduralTree(parent: Instance, item: any, base: CFrame)
	local class = classOf(item.model)
	local s = item.scale
	if class == "rock" then
		newPart(parent, Vector3.new(7, 4, 6) * s, base * CFrame.new(0, 1.4 * s, 0), Color3.fromRGB(150, 152, 158), Enum.Material.Slate, nil)
	elseif class == "wood" then
		newPart(parent, Vector3.new(9, 1.4, 1.4) * s, base * CFrame.new(0, 0.8, 0), Color3.fromRGB(92, 70, 52), Enum.Material.Wood, nil)
	elseif class == "low" then
		newPart(parent, Vector3.new(5, 3.4, 5) * s, base * CFrame.new(0, 1.6 * s, 0), Color3.fromRGB(70, 96, 70), Enum.Material.Grass, Enum.PartType.Ball)
	else
		local h = (if class == "birch" then 22 elseif class == "larch" then 26 else 30) * s
		newPart(
			parent,
			Vector3.new(1.4, h * 0.35, 1.4),
			base * CFrame.new(0, h * 0.175, 0),
			if class == "birch" then Color3.fromRGB(205, 205, 200) else Color3.fromRGB(80, 56, 38),
			Enum.Material.Wood,
			nil
		)
		if class == "birch" then
			return -- feuillus nus d'hiver : tronc seul
		end
		local crown = if class == "larch" then Color3.fromRGB(112, 120, 64) else Color3.fromRGB(34, 78, 52)
		newPart(parent, Vector3.new(h * 0.5, h * 0.45, h * 0.5), base * CFrame.new(0, h * 0.5, 0) * CFrame.Angles(0, math.rad(45), 0), crown, Enum.Material.Grass, nil)
		newPart(parent, Vector3.new(h * 0.3, h * 0.35, h * 0.3), base * CFrame.new(0, h * 0.78, 0), crown, Enum.Material.Grass, nil)
	end
end

local function instantiate(parent: Instance, item: any, variant: string)
	local base = CFrame.new(item.x, item.y - 0.4, item.z) * CFrame.Angles(0, item.yaw, 0) * CFrame.fromAxisAngle(Vector3.new(math.cos(item.tiltYaw), 0, math.sin(item.tiltYaw)), item.tilt)
	local t = templates[variant]
	if t == nil then
		t = template(variant)
	end
	if t and t:IsA("Model") then
		local m = (t :: Model):Clone()
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			end
		end
		m:ScaleTo(item.scale)
		m:PivotTo(base)
		m.Parent = parent
	else
		proceduralTree(parent, item, base)
	end
end

-- ===== Blocs =====
type Chunk = { key: string, cx: number, cz: number, band: number, folder: Folder?, count: number, planned: number }
local chunks: { [string]: Chunk } = {}
local planCache: { [string]: { any } } = {}

local function bandOf(dist: number): number
	if dist > Forest.lod.cull then
		return 4
	elseif dist > Forest.lod.lod2 then
		return 3
	elseif dist > Forest.lod.lod1 then
		return 2
	end
	return 1
end

local function keepItem(it: any): boolean
	if quality >= 1 then
		return true
	end
	return ForestPlan.noise(it.x, it.z, 5, 777) < quality -- amincissement déterministe (même sous-ensemble pour tous les appareils mobiles)
end

-- Plan d'un bloc : étalé sur plusieurs images (sous-blocs).
local function planChunk(cx: number, cz: number): { any }
	local key = cx .. ":" .. cz
	local cached = planCache[key]
	if cached then
		return cached
	end
	local size, sub = F.chunk, F.subChunk
	local items = {}
	for ox = 0, size - 1, sub do
		for oz = 0, size - 1, sub do
			local x0, z0 = cx * size + ox, cz * size + oz
			local rect = { x0 = x0, z0 = z0, x1 = x0 + sub, z1 = z0 + sub }
			local sub_env = { heightAt = env.heightAt, clearance = env.clearance, rect = rect, qualityScale = 1 }
			for _, it in ipairs(ForestPlan.generate(Forest, sub_env)) do
				if keepItem(it) then
					table.insert(items, it)
				end
			end
			task.wait() -- une image par sous-bloc
		end
	end
	planCache[key] = items
	return items
end

local function destroyChunk(c: Chunk)
	if c.folder then
		c.folder:Destroy()
	end
	activeItems -= c.count
	plannedItems -= c.planned
	c.count = 0
	c.planned = 0
	chunks[c.key] = nil
	publish()
end

local building = false
local function buildChunk(c: Chunk, camPos: Vector3)
	building = true
	task.spawn(function()
		local ok, err = pcall(function()
			local items = planChunk(c.cx, c.cz)
			if chunks[c.key] ~= c then
				return -- retiré entre-temps
			end
			local folder = Instance.new("Folder")
			folder.Name = "Forest_" .. c.key
			local n = 0
			for _, it in ipairs(items) do
				if activeItems + n >= maxItems then
					break -- plafond d'éléments atteint : le reste du bloc est omis (les plus proches ont été construits d'abord)
				end
				local center = Vector3.new((c.cx + 0.5) * F.chunk, it.y, (c.cz + 0.5) * F.chunk)
				local dist = (center - Vector3.new(camPos.X, it.y, camPos.Z)).Magnitude
				local variant = ForestPlan.modelFor(Forest, it.model, dist)
				if variant then
					instantiate(folder, it, variant)
					n += 1
					if n % F.itemsPerFrame == 0 then
						task.wait()
						if chunks[c.key] ~= c then
							folder:Destroy()
							return
						end
					end
				end
			end
			if chunks[c.key] ~= c then
				folder:Destroy()
				return
			end
			folder.Parent = root -- parenté tardive : le bloc apparaît d'un coup
			c.folder = folder
			c.count = n
			c.planned = #items
			activeItems += n
			plannedItems += #items
			publish()
		end)
		if not ok then
			warn("[Forest] bloc " .. c.key .. " : " .. tostring(err))
			chunks[c.key] = nil
		end
		building = false
	end)
end

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.4 or not env or building then
		return
	end
	acc = 0
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local camPos = cam.CFrame.Position
	local size = F.chunk
	local ccx, ccz = math.floor(camPos.X / size), math.floor(camPos.Z / size)
	local reach = math.ceil(radius / size)
	-- blocs voulus : dans le rayon, du plus proche au plus lointain
	local wanted: { { c: Chunk?, cx: number, cz: number, d: number, band: number } } = {}
	local wantedKeys: { [string]: boolean } = {}
	for cx = ccx - reach, ccx + reach do
		for cz = ccz - reach, ccz + reach do
			local center = Vector3.new((cx + 0.5) * size, camPos.Y, (cz + 0.5) * size)
			local d = (center - camPos).Magnitude
			if d <= radius and cx * size < env.bounds.maxX and (cx + 1) * size > env.bounds.minX and cz * size < env.bounds.maxZ and (cz + 1) * size > env.bounds.minZ then
				table.insert(wanted, { cx = cx, cz = cz, d = d, band = bandOf(d) })
				wantedKeys[cx .. ":" .. cz] = true
			end
		end
	end
	table.sort(wanted, function(a, b)
		return a.d < b.d
	end)
	-- suppression des blocs sortis du rayon (marge de 1 bloc) ; refonte de ceux dont le niveau de détail a changé
	for key, c in pairs(chunks) do
		local center = Vector3.new((c.cx + 0.5) * size, camPos.Y, (c.cz + 0.5) * size)
		local d = (center - camPos).Magnitude
		if d > radius + size or (wantedKeys[key] and c.folder ~= nil and bandOf(d) ~= c.band) then
			destroyChunk(c)
		end
	end
	for k in pairs(planCache) do -- le cache des plans suit les blocs proches
		local cx, cz = string.match(k, "(-?%d+):(-?%d+)")
		if cx and cz then
			local center = Vector3.new((tonumber(cx) + 0.5) * size, camPos.Y, (tonumber(cz) + 0.5) * size)
			if (center - camPos).Magnitude > radius * 2 then
				planCache[k] = nil
			end
		end
	end
	local alive = 0
	for _ in pairs(chunks) do
		alive += 1
	end
	-- un seul nouveau bloc par passage
	for _, w in ipairs(wanted) do
		local key = w.cx .. ":" .. w.cz
		if not chunks[key] and alive < F.maxChunks then
			local c: Chunk = { key = key, cx = w.cx, cz = w.cz, band = w.band, folder = nil, count = 0, planned = 0 }
			chunks[key] = c
			buildChunk(c, camPos)
			break
		end
	end
end)
