--!strict
-- ForestClient : instancie LOCALEMENT la forêt planifiée par Shared/ForestPlan autour de la caméra (aucun arbre côté serveur, aucune
-- réplication). Le plan vient des règles de Config/Forest (altitude, pente, bosquets, clairières, lisières) et du monde (ForestWorld :
-- hauteur du terrain, dégagement des pistes, câbles, village, plateaux). Déterministe : tous les joueurs voient les mêmes arbres.
-- Modèles Blender (ReplicatedStorage.DecorModels, chargés par DecorLoader) avec LOD selon la distance ; repère procédural si le modèle manque.
-- Tout est Anchored, CanCollide = false, CanQuery = false, CanTouch = false. NON TESTÉ DANS STUDIO.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local ForestPlan = require(Shared:WaitForChild("ForestPlan")) :: any
local ForestWorld = require(Shared:WaitForChild("ForestWorld")) :: any
local Forest = require(Config:WaitForChild("Forest")) :: any
local WorldLife = require(Config:WaitForChild("WorldLife")) :: any
local PerfBudget = require(Config:WaitForChild("PerfBudget")) :: any
local Materials = require(Config:WaitForChild("Materials")) :: any
local DecorMaterials = require(Shared:WaitForChild("DecorMaterials")) :: any
local PerfKit = require(Shared:WaitForChild("PerfKit")) :: any
local Probe = require(Shared:WaitForChild("PerfProbe")) :: any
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

local player = Players.LocalPlayer
local mobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local caps: any = nil -- plafonds de la qualité courante (Config/PerfBudget.Forest), recalculés quand Ski_Quality change
local lodCfg: any = nil
local ledger = PerfKit.newLedger() -- éléments / triangles estimés / LOD0 vivants (plafonds caps.maxItems, maxTris, maxLod0)
local budget = PerfKit.newBudget(2, os.clock)
local function currentQuality(): number
	local a = player:GetAttribute("Ski_Quality")
	return PerfKit.clampQuality(if type(a) == "number" then a else (if mobile then 2 else 3))
end
local activeItems = 0 -- éléments vivants (publié pour WorldAuditClient)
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

-- Gabarits PRÉPARÉS : un clone par (variante, ombre) dont les propriétés sont déjà posées (Anchored, collisions coupées, ombres, fidélité).
-- Chaque arbre est un Clone() de ce gabarit : plus de GetDescendants() ni de boucle de propriétés par arbre.
-- Variation de teinte : TINTS gabarits par variante, dont le feuillage (pièces LeafyGrass) reçoit une nuance déterministe
-- (Config/Materials.ForestTint). Un arbre choisit son gabarit par un tirage sur sa position : aucun coût par clone, et une forêt
-- où deux arbres voisins n'ont pas la même couleur (une teinte unique sur toute une forêt fait « jouet »).
local TINTS = 4
local prepared: { [string]: Model } = {}
local function prepare(variant: string, shadow: boolean, near: boolean, tintIndex: number): Model?
	local key = variant .. (if shadow then "|S" else "|N") .. (if near then "|n" else "|f") .. tintIndex
	local ready = prepared[key]
	if ready then
		return ready
	end
	local t = templates[variant]
	if t == nil then
		t = template(variant)
	end
	if not (t and t:IsA("Model")) then
		return nil -- modèle pas (encore) chargé : repère procédural, la préparation sera retentée
	end
	local m = (t :: Model):Clone()
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = shadow
			if d.Material == Enum.Material.LeafyGrass then
				local c = d.Color
				local r, g, b = DecorMaterials.forestTint(c.R * 255, c.G * 255, c.B * 255, (tintIndex + 0.5) / TINTS, ((tintIndex * 7) % TINTS + 0.5) / TINTS, Materials.ForestTint)
				d.Color = Color3.fromRGB(r, g, b)
			end
			if d:IsA("MeshPart") then
				pcall(function()
					d.RenderFidelity = if near then Enum.RenderFidelity.Automatic else Enum.RenderFidelity.Performance
					if not near then
						d.DoubleSided = false -- inutile au loin : les feuillages sont des volumes
					end
				end)
			end
		end
	end
	prepared[key] = m
	return m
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

-- Repère procédural léger quand le modèle n'est pas (encore) chargé. Renvoie le nombre de pièces créées.
local function proceduralTree(parent: Instance, item: any, base: CFrame): number
	local class = classOf(item.model)
	local s = item.scale
	if class == "rock" then
		newPart(parent, Vector3.new(7, 4, 6) * s, base * CFrame.new(0, 1.4 * s, 0), Color3.fromRGB(150, 152, 158), Enum.Material.Slate, nil)
		return 1
	elseif class == "wood" then
		newPart(parent, Vector3.new(9, 1.4, 1.4) * s, base * CFrame.new(0, 0.8, 0), Color3.fromRGB(92, 70, 52), Enum.Material.Wood, nil)
		return 1
	elseif class == "low" then
		newPart(parent, Vector3.new(5, 3.4, 5) * s, base * CFrame.new(0, 1.6 * s, 0), Color3.fromRGB(70, 96, 70), Enum.Material.Grass, Enum.PartType.Ball)
		return 1
	end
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
		return 1 -- feuillus nus d'hiver : tronc seul
	end
	local crown = if class == "larch" then Color3.fromRGB(112, 120, 64) else Color3.fromRGB(34, 78, 52)
	newPart(parent, Vector3.new(h * 0.5, h * 0.45, h * 0.5), base * CFrame.new(0, h * 0.5, 0) * CFrame.Angles(0, math.rad(45), 0), crown, Enum.Material.Grass, nil)
	newPart(parent, Vector3.new(h * 0.3, h * 0.35, h * 0.3), base * CFrame.new(0, h * 0.78, 0), crown, Enum.Material.Grass, nil)
	return 3
end

-- Instancie un élément ; renvoie (triangles estimés, vrai si LOD0).
-- `missing` : variantes dont le modèle n'était pas chargé (repère procédural posé à la place) ; le bloc sera refait à leur arrivée.
local function instantiate(parent: Instance, item: any, variant: string, dist: number, missing: { [string]: boolean }): (number, boolean)
	local base = CFrame.new(item.x, item.y - 0.4, item.z) * CFrame.Angles(0, item.yaw, 0) * CFrame.fromAxisAngle(Vector3.new(math.cos(item.tiltYaw), 0, math.sin(item.tiltYaw)), item.tilt)
	local shadow = caps.shadowDist > 0 and dist <= caps.shadowDist
	local near = dist <= caps.lod1
	local tintIndex = DecorMaterials.tintIndex(item.x, item.z, TINTS)
	local tpl = prepare(variant, shadow, near, tintIndex)
	if tpl then
		local m = tpl:Clone()
		m:ScaleTo(item.scale)
		m:PivotTo(base)
		m.Parent = parent
		return PerfKit.trisOf(PerfBudget, variant), PerfKit.isLod0(variant)
	end
	missing[variant] = true
	local n = proceduralTree(parent, item, base)
	return n * PerfBudget.DefaultTris.part, false
end

-- ===== Blocs =====
-- missing : variantes posées en repère procédural faute de modèle ; stale : leur modèle est arrivé depuis, bloc à refaire.
type Chunk = { key: string, cx: number, cz: number, band: number, folder: Folder?, count: number, planned: number, missing: { [string]: boolean }?, stale: boolean? }
local chunks: { [string]: Chunk } = {}
local planCache: { [string]: { any } } = {}

local function keepItem(it: any): boolean
	if caps.density >= 1 then
		return true
	end
	return ForestPlan.noise(it.x, it.z, 5, 777) < caps.density -- amincissement déterministe (même sous-ensemble pour tous les appareils de même qualité)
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
			local t0 = Probe.start()
			local x0, z0 = cx * size + ox, cz * size + oz
			local rect = { x0 = x0, z0 = z0, x1 = x0 + sub, z1 = z0 + sub }
			local sub_env = { heightAt = env.heightAt, clearance = env.clearance, rect = rect, qualityScale = 1 }
			for _, it in ipairs(ForestPlan.generate(Forest, sub_env)) do
				if keepItem(it) then
					table.insert(items, it)
				end
			end
			Probe.stop("forest", t0)
			task.wait() -- une image par sous-bloc
		end
	end
	planCache[key] = items
	return items
end

local function destroyChunk(c: Chunk)
	if c.folder then
		c.folder:Destroy() -- libère toutes les instances du bloc (modèles et pièces)
	end
	ledger.remove(c.key)
	c.folder = nil
	activeItems -= c.count
	plannedItems -= c.planned
	c.count = 0
	c.planned = 0
	chunks[c.key] = nil
	publish()
end

-- Variante d'un élément : LOD par distance (caps), et LOD0 plafonné (au-delà, la variante LOD1 si elle existe).
local function variantOf(it: any, dist: number, lod0Used: number): string?
	local variant = ForestPlan.modelFor(lodCfg, it.model, dist)
	if variant == it.model and lod0Used >= caps.maxLod0 and Forest.hasLod[it.model] then
		variant = it.model .. "_LOD1"
	end
	return variant
end

local building = false
local function buildChunk(c: Chunk, camPos: Vector3)
	building = true
	task.spawn(function()
		local folder: Folder? = nil
		local ok, err = pcall(function()
			local items = planChunk(c.cx, c.cz)
			if chunks[c.key] ~= c then
				return -- retiré entre-temps
			end
			-- du plus proche au plus lointain : si un plafond (éléments, triangles) est atteint, ce sont les plus lointains qui manquent
			local ordered = table.create(#items)
			for _, it in ipairs(items) do
				local dx, dz = it.x - camPos.X, it.z - camPos.Z
				table.insert(ordered, { it = it, d = math.sqrt(dx * dx + dz * dz) })
			end
			table.sort(ordered, function(a, b)
				return a.d < b.d
			end)
			local f = Instance.new("Folder")
			f.Name = "Forest_" .. c.key
			folder = f
			local n, tris, lod0 = 0, 0, 0
			local missing: { [string]: boolean } = {}
			local skipped = 0 -- éléments volontairement non instanciés (variantOf = nil, ou plafonds de la qualité courante atteints)
			PerfKit.budgetBegin(budget)
			for index, o in ipairs(ordered) do
				if PerfKit.atCap(caps, ledger.items + n, ledger.tris + tris) then
					skipped += #ordered - index + 1 -- plafond d'éléments ou de triangles atteint : le reste du bloc est omis volontairement
					break
				end
				local variant = variantOf(o.it, o.d, ledger.lod0 + lod0)
				if variant then
					local t0 = Probe.start()
					local itemTris, isLod0 = instantiate(f, o.it, variant, o.d, missing)
					Probe.stop("forest", t0)
					Probe.created("forest", 1)
					n += 1
					tris += itemTris
					if isLod0 then
						lod0 += 1
					end
					-- création étalée : on rend la main dès que le budget de temps de l'image est épuisé (ou après itemsPerFrame éléments)
					if n % F.itemsPerFrame == 0 or PerfKit.budgetExhausted(budget) then
						task.wait()
						PerfKit.budgetBegin(budget)
						if chunks[c.key] ~= c then
							f:Destroy()
							folder = nil
							return
						end
					end
				else
					skipped += 1
				end
			end
			if chunks[c.key] ~= c then
				f:Destroy()
				folder = nil
				return
			end
			f.Parent = root -- parenté tardive : le bloc apparaît d'un coup
			c.folder = f
			c.missing = if next(missing) ~= nil then missing else nil
			c.stale = nil
			ledger.add(c.key, n, tris, lod0)
			c.count = n
			-- Planned = ce qui devait réellement être instancié (hors éléments écartés par variantOf ou par les plafonds de
			-- triangles / d'éléments de la qualité courante) : sinon le rapport [Monde] annonce « INCOMPLET : forêt locale » pour
			-- une forêt complète (vu à l'émulateur : 666 vivants / 675 planifiés en qualité 3, plafond de 420 000 triangles).
			c.planned = #items - skipped
			activeItems += n
			plannedItems += c.planned
			publish()
			folder = nil
		end)
		if not ok then
			warn("[Forest] bloc " .. c.key .. " : " .. tostring(err))
			if folder then
				(folder :: Folder):Destroy() -- pas de fuite d'un bloc à moitié construit
			end
			chunks[c.key] = nil
		end
		building = false
	end)
end

-- Distance horizontale de la caméra au bord le plus proche d'un bloc (0 si dedans) : le niveau de détail suit les arbres proches du bloc.
local function edgeDist(cx: number, cz: number, camPos: Vector3): number
	local size = F.chunk
	local x0, z0 = cx * size, cz * size
	local dx = math.max(x0 - camPos.X, 0, camPos.X - (x0 + size))
	local dz = math.max(z0 - camPos.Z, 0, camPos.Z - (z0 + size))
	return math.sqrt(dx * dx + dz * dz)
end

local BAND_HYSTERESIS = 60 -- studs : un bloc ne passe à un niveau plus grossier qu'une fois nettement plus loin (pas de reconstruction en boucle)
local function needsRebuild(c: Chunk, camPos: Vector3): boolean
	local d = edgeDist(c.cx, c.cz, camPos)
	local want = PerfKit.band(caps, d)
	if want < c.band then
		return true -- plus proche : détail supérieur tout de suite
	end
	return want > c.band and PerfKit.band(caps, math.max(d - BAND_HYSTERESIS, 0)) > c.band
end

-- Qualité : recalcule les plafonds ; un changement de densité invalide les plans et les blocs (reconstruits peu à peu, plus proches d'abord).
local function applyQuality()
	local q = currentQuality()
	local newCaps = PerfKit.forestCaps(PerfBudget, q, mobile, F)
	local densityChanged = caps ~= nil and caps.density ~= newCaps.density
	caps = newCaps
	lodCfg = PerfKit.forestLodCfg(caps, Forest)
	budget.limit = caps.budgetMs / 1000
	if densityChanged then
		for _, c in pairs(chunks) do
			destroyChunk(c)
		end
		table.clear(planCache)
	end
end
applyQuality()
player:GetAttributeChangedSignal("Ski_Quality"):Connect(applyQuality)

-- Modèles arrivés APRÈS la construction d'un bloc (DecorLoader charge 61 modèles pendant que le joueur est déjà là) : sans
-- reprise, les repères procéduraux restaient autour du point d'apparition jusqu'à ce que le joueur s'éloigne de plus d'un rayon.
-- Une fois les arrivées calmées (2 s sans nouveau modèle), les blocs concernés sont refaits un par un, du plus proche au plus lointain.
local MODELS_SETTLE = 2
local lastModelAt = 0
local settledAt = 0
local staleCount = 0
local function watchLibrary(lib: Instance)
	lastModelAt = os.clock()
	lib.ChildAdded:Connect(function()
		lastModelAt = os.clock()
	end)
end
do
	local lib = ReplicatedStorage:FindFirstChild("DecorModels")
	if lib then
		watchLibrary(lib)
	else
		local conn: RBXScriptConnection? = nil
		conn = ReplicatedStorage.ChildAdded:Connect(function(child)
			if child.Name == "DecorModels" then
				if conn then
					conn:Disconnect()
				end
				watchLibrary(child)
			end
		end)
	end
end
local function markStaleChunks()
	staleCount = 0
	for _, c in pairs(chunks) do
		if c.folder and c.missing then
			for variant in pairs(c.missing) do
				if template(variant) ~= nil then
					c.stale = true
					break
				end
			end
		end
		if c.stale then
			staleCount += 1
		end
	end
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
	local t0 = Probe.start()
	local camPos = cam.CFrame.Position
	local size = F.chunk
	local radius = caps.radius
	local ccx, ccz = math.floor(camPos.X / size), math.floor(camPos.Z / size)
	local reach = math.ceil(radius / size)
	-- blocs voulus : dans le rayon, du plus proche au plus lointain
	local wanted: { { cx: number, cz: number, d: number, band: number } } = {}
	local wantedKeys: { [string]: boolean } = {}
	for cx = ccx - reach, ccx + reach do
		for cz = ccz - reach, ccz + reach do
			local center = Vector3.new((cx + 0.5) * size, camPos.Y, (cz + 0.5) * size)
			local d = (center - camPos).Magnitude
			if d <= radius and cx * size < env.bounds.maxX and (cx + 1) * size > env.bounds.minX and cz * size < env.bounds.maxZ and (cz + 1) * size > env.bounds.minZ then
				table.insert(wanted, { cx = cx, cz = cz, d = d, band = PerfKit.band(caps, edgeDist(cx, cz, camPos)) })
				wantedKeys[cx .. ":" .. cz] = true
			end
		end
	end
	table.sort(wanted, function(a, b)
		return a.d < b.d
	end)
	if lastModelAt ~= settledAt and os.clock() - lastModelAt >= MODELS_SETTLE then
		settledAt = lastModelAt
		markStaleChunks()
	end
	-- suppression des blocs sortis du rayon (marge de 1 bloc) ; refonte de ceux dont le niveau de détail a changé
	local nearestStale, nearestStaleD = nil :: Chunk?, math.huge
	local alive, farthest, farthestD = 0, nil :: Chunk?, -1
	for key, c in pairs(chunks) do
		local center = Vector3.new((c.cx + 0.5) * size, camPos.Y, (c.cz + 0.5) * size)
		local d = (center - camPos).Magnitude
		if d > radius + size or (wantedKeys[key] and c.folder ~= nil and needsRebuild(c, camPos)) then
			destroyChunk(c)
		else
			alive += 1
			if c.folder and d > farthestD then
				farthest, farthestD = c, d
			end
			if c.stale and c.folder and d < nearestStaleD then
				nearestStale, nearestStaleD = c, d
			end
		end
	end
	-- un bloc à repères procéduraux dont les modèles sont arrivés : refait (un par passage, le plus proche d'abord)
	if staleCount > 0 then
		if nearestStale then
			destroyChunk(nearestStale)
			alive -= 1
			staleCount -= 1
		else
			staleCount = 0
		end
	end
	-- plafonds abaissés (qualité réduite) : on retire le bloc le plus lointain, un par passage
	if farthest and (ledger.items > caps.maxItems or ledger.tris > caps.maxTris) then
		destroyChunk(farthest)
		alive -= 1
	end
	for k in pairs(planCache) do -- le cache des plans suit les blocs proches
		local cx, cz = string.match(k, "(-?%d+):(-?%d+)")
		if cx and cz then
			local center = Vector3.new((tonumber(cx) + 0.5) * size, camPos.Y, (tonumber(cz) + 0.5) * size)
			if (center - camPos).Magnitude > radius * 1.5 then
				planCache[k] = nil
			end
		end
	end
	-- un seul nouveau bloc par passage
	if not PerfKit.atCap(caps, ledger.items, ledger.tris) then
		for _, w in ipairs(wanted) do
			local key = w.cx .. ":" .. w.cz
			if not chunks[key] and alive < F.maxChunks then
				local c: Chunk = { key = key, cx = w.cx, cz = w.cz, band = w.band, folder = nil, count = 0, planned = 0 }
				chunks[key] = c
				buildChunk(c, camPos)
				break
			end
		end
	end
	Probe.stop("forest", t0)
	Probe.gauge("forest", "tris", ledger.tris) -- estimation (assets/MESURES.txt) ; pièces et lumières sont comptées par Perf/PerfSys
end)
