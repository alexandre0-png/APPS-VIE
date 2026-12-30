--!strict
-- ForestClient : instancie LOCALEMENT la forêt planifiée par Shared/ForestPlan autour de la caméra (aucun arbre côté serveur, aucune
-- réplication). Le plan vient des règles de Config/Forest (altitude, pente, bosquets, clairières, lisières) et du monde (ForestWorld :
-- hauteur du terrain, dégagement des pistes, câbles, village, plateaux). Déterministe : tous les joueurs voient les mêmes arbres.
-- Modèles Blender (ReplicatedStorage.DecorModels, chargés par DecorLoader) avec LOD selon la distance ; repère procédural si le modèle manque.
-- Tout est Anchored, CanCollide = false, CanQuery = false, CanTouch = false. NON TESTÉ DANS STUDIO.
-- Coût par image borné : le plan d'un bloc rend la main à l'intérieur même du calcul (ForestPlan `tick`), la création aussi. Le plan complet reste
-- en cache : la densité (qualité) n'est qu'un filtre. Un changement de qualité refait les blocs un par un, l'ancien n'étant détruit qu'une fois le
-- nouveau prêt. Les arbres déjà posés changent de variante et d'ombre un par un quand le joueur avance, sans refaire leur bloc.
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

local TrackPrep = require(Shared:WaitForChild("TrackPrep")) :: any
local libs = {
	TrackKit = TrackPrep.wrap(require(Shared:WaitForChild("TrackKit")) :: any), -- préparations de pistes partagées avec les autres systèmes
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
local budget = PerfKit.newBudget(2, os.clock) -- calcul du plan et création des blocs
local refreshBudget = PerfKit.newBudget(1, os.clock) -- changements de variante des arbres déjà posés
local planGen = 0 -- change avec la densité : un bloc d'une génération plus ancienne est à refaire
local capsGen = 0 -- change avec la qualité : les seuils de LOD et d'ombre de tous les arbres sont à revoir
local filled = false -- vrai une fois tous les blocs voulus posés une première fois
local function currentQuality(): number
	return PerfKit.decorQuality(player:GetAttribute("Ski_Quality"), player:GetAttribute("Ski_DecorCap"), if mobile then 2 else 3)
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
				local surface = d:FindFirstChildOfClass("SurfaceAppearance") -- branches en alpha mapping : la teinte passe par la carte
				if surface then
					surface.Color = Color3.fromRGB(DecorMaterials.surfaceTint((tintIndex + 0.5) / TINTS, ((tintIndex * 7) % TINTS + 0.5) / TINTS, Materials.ForestTint))
				end
			end
			if d:IsA("MeshPart") then
				pcall(function()
					if d:FindFirstChildOfClass("SurfaceAppearance") then
						d.RenderFidelity = Enum.RenderFidelity.Precise -- cartes de branches : simplifiées par le moteur, elles se trouent ; nos LOD suffisent
					else
						d.RenderFidelity = if near then Enum.RenderFidelity.Automatic else Enum.RenderFidelity.Performance
					end
					if not near then
						d.DoubleSided = false -- inutile au loin : volumes, ou cartes de branches déjà dessinées des deux côtés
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

-- Instancie un élément ; renvoie (instance, triangles estimés, vrai si repère procédural faute de modèle chargé).
local function instantiate(parent: Instance, item: any, variant: string, shadow: boolean, near: boolean): (Instance, number, boolean)
	local base = CFrame.new(item.x, item.y - 0.4, item.z) * CFrame.Angles(0, item.yaw, 0) * CFrame.fromAxisAngle(Vector3.new(math.cos(item.tiltYaw), 0, math.sin(item.tiltYaw)), item.tilt)
	local tintIndex = DecorMaterials.tintIndex(item.x, item.z, TINTS)
	local tpl = prepare(variant, shadow, near, tintIndex)
	if tpl then
		local m = tpl:Clone()
		m:ScaleTo(item.scale)
		m:PivotTo(base)
		m.Parent = parent
		return m, PerfKit.trisOf(PerfBudget, variant), false
	end
	local holder = Instance.new("Model")
	holder.Name = "Repere"
	local n = proceduralTree(holder, item, base)
	holder.Parent = parent
	return holder, n * PerfBudget.DefaultTris.part, true
end

-- ===== Blocs =====
-- Un arbre posé : ce qu'il montre (variante, ombre, fidélité) et ce qu'il compte. proc : repère procédural, remplacé à l'arrivée du modèle.
type Rec = { it: any, inst: Instance, variant: string, shadow: boolean, near: boolean, tris: number, lod0: boolean, proc: boolean }
type Chunk = {
	key: string,
	cx: number,
	cz: number,
	band: number, -- bande de détail au dernier contrôle (PerfKit.band)
	folder: Folder?,
	recs: { Rec },
	count: number,
	planned: number,
	gen: number, -- planGen du contenu affiché
	capsGen: number, -- capsGen du dernier contrôle des variantes
	procs: number, -- repères procéduraux encore posés
	procAt: number, -- lastModelAt au dernier contrôle des repères
	truncated: boolean, -- un plafond a coupé le bloc : à compléter quand il y a de nouveau de la place
}
local chunks: { [string]: Chunk } = {}
type Plan = { items: { any }, step: number, done: boolean } -- step : prochain sous-bloc à calculer
local planCache: { [string]: Plan } = {} -- plans COMPLETS (densité 1), éventuellement commencés d'avance
local frameDt = 1 / 60 -- durée lissée d'une image
local lastModelAt = 0 -- dernière arrivée d'un modèle dans ReplicatedStorage.DecorModels

local function keepItem(it: any): boolean
	return PerfKit.keepItem(caps, it.model, ForestPlan.noise(it.x, it.z, 5, 777)) -- amincissement déterministe (même sous-ensemble pour tous les appareils de même qualité)
end

-- Plan complet d'un bloc : le calcul rend la main dès que le temps de l'image est écoulé, à l'intérieur même d'un sous-bloc.
-- `steps` (facultatif) : nombre de sous-blocs au plus (préparation d'avance), le reste est repris au prochain appel.
local function planChunk(cx: number, cz: number, steps: number?): { any }
	local key = cx .. ":" .. cz
	local plan = planCache[key]
	if not plan then
		plan = { items = {}, step = 0, done = false }
		planCache[key] = plan
	end
	if plan.done then
		return plan.items
	end
	local size, sub = F.chunk, F.subChunk
	local side = size // sub
	local t0 = Probe.start()
	PerfKit.budgetBegin(budget)
	local function tick()
		if PerfKit.budgetExhausted(budget) then
			Probe.stop("forest", t0)
			task.wait()
			PerfKit.budgetBegin(budget)
			t0 = Probe.start()
		end
	end
	for _ = 1, math.min(steps or math.huge, side * side - plan.step) do
		local x0, z0 = cx * size + (plan.step // side) * sub, cz * size + (plan.step % side) * sub
		local rect = { x0 = x0, z0 = z0, x1 = x0 + sub, z1 = z0 + sub }
		local sub_env = { heightAt = env.heightAt, clearance = env.clearance, rect = rect, qualityScale = 1, tick = tick }
		for _, it in ipairs(ForestPlan.generate(Forest, sub_env)) do
			table.insert(plan.items, it)
		end
		plan.step += 1
	end
	plan.done = plan.step >= side * side
	Probe.stop("forest", t0)
	return plan.items
end

local function destroyChunk(c: Chunk)
	if c.folder then
		c.folder:Destroy() -- libère toutes les instances du bloc (modèles et pièces)
	end
	ledger.remove(c.key)
	c.folder = nil
	c.recs = {}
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

-- Compte dans le plafond de LOD0 : seulement les arbres qui ont une variante allégée (buissons et souches n'en ont pas et ne prennent plus la
-- place des arbres proches).
local function countsLod0(model: string, variant: string): boolean
	return variant == model and Forest.hasLod[model] ~= nil
end

-- Éléments et triangles déjà posés à la densité courante, hors bloc `except` : les blocs d'une ancienne densité, en cours de remplacement, ne
-- prennent pas la place des nouveaux.
local function used(except: string?): (number, number, number)
	local items, tris, lod0 = 0, 0, 0
	for key, c in pairs(chunks) do
		local e = ledger.entries[key]
		if e and key ~= except and c.gen == planGen then
			items += e.items
			tris += e.tris
			lod0 += e.lod0
		end
	end
	return items, tris, lod0
end

-- Distance horizontale de la caméra au bord le plus proche d'un bloc (0 si dedans) : le niveau de détail suit les arbres proches du bloc.
local function edgeDist(cx: number, cz: number, camPos: Vector3): number
	local size = F.chunk
	local x0, z0 = cx * size, cz * size
	local dx = math.max(x0 - camPos.X, 0, camPos.X - (x0 + size))
	local dz = math.max(z0 - camPos.Z, 0, camPos.Z - (z0 + size))
	return math.sqrt(dx * dx + dz * dz)
end

local function flatDist(it: any, camPos: Vector3): number
	local dx, dz = it.x - camPos.X, it.z - camPos.Z
	return math.sqrt(dx * dx + dz * dz)
end

-- Construit un bloc, neuf ou en remplacement de lui-même (changement de densité, bloc tronqué à compléter) : l'ancien contenu reste affiché
-- jusqu'à ce que le nouveau soit complet.
local building = false
local function buildChunk(c: Chunk, camPos: Vector3)
	building = true
	-- premier remplissage ou bloc sous les pieds du joueur : budget plus large (rien d'autre à montrer), sinon la part normale
	local hurry = not filled or (c.folder == nil and edgeDist(c.cx, c.cz, camPos) <= caps.lod1)
	budget.limit = PerfKit.frameShare(PerfKit.forestTime(PerfBudget, currentQuality(), if hurry then "fill" else "build"), frameDt)
	task.spawn(function()
		local folder: Folder? = nil
		local ok, err = pcall(function()
			local items = planChunk(c.cx, c.cz)
			if chunks[c.key] ~= c then
				return -- retiré entre-temps
			end
			local gen, genCaps, models = planGen, capsGen, lastModelAt
			-- du plus proche au plus lointain : si un plafond (éléments, triangles) est atteint, ce sont les plus lointains qui manquent
			local ordered = table.create(#items)
			for _, it in ipairs(items) do
				if keepItem(it) then
					table.insert(ordered, { it = it, d = flatDist(it, camPos) })
				end
			end
			table.sort(ordered, function(a, b)
				return a.d < b.d
			end)
			local f = Instance.new("Folder")
			f.Name = "Forest_" .. c.key
			folder = f
			local recs: { Rec } = {}
			local n, tris, lod0, procs = 0, 0, 0, 0
			local usedItems, usedTris, usedLod0 = used(c.key)
			local truncated = false
			local skipped = 0 -- éléments volontairement non instanciés (variantOf = nil, ou plafonds de la qualité courante atteints)
			PerfKit.budgetBegin(budget)
			for index, o in ipairs(ordered) do
				if PerfKit.atCap(caps, usedItems + n, usedTris + tris) then
					skipped += #ordered - index + 1 -- plafond d'éléments ou de triangles atteint : le reste du bloc est omis volontairement
					truncated = true
					break
				end
				local variant = variantOf(o.it, o.d, usedLod0 + lod0)
				if variant then
					local t0 = Probe.start()
					local shadow, near = o.d <= caps.shadowDist, o.d <= caps.lod1
					local inst, itemTris, proc = instantiate(f, o.it, variant, shadow, near)
					Probe.stop("forest", t0)
					Probe.created("forest", 1)
					local isLod0 = not proc and countsLod0(o.it.model, variant)
					n += 1
					tris += itemTris
					lod0 += if isLod0 then 1 else 0
					procs += if proc then 1 else 0
					recs[n] = { it = o.it, inst = inst, variant = variant, shadow = shadow, near = near, tris = itemTris, lod0 = isLod0, proc = proc }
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
			-- échange dans la même image : le nouveau bloc apparaît d'un coup, l'ancien disparaît
			local old = c.folder
			f.Parent = root
			if old then
				old:Destroy()
			end
			ledger.add(c.key, n, tris, lod0)
			-- Planned = ce qui devait réellement être instancié (hors éléments écartés par variantOf ou par les plafonds de
			-- triangles / d'éléments de la qualité courante) : sinon le rapport [Monde] annonce « INCOMPLET : forêt locale » pour
			-- une forêt complète (vu à l'émulateur : 666 vivants / 675 planifiés en qualité 3, plafond de 420 000 triangles).
			local planned = #ordered - skipped
			activeItems += n - c.count
			plannedItems += planned - c.planned
			c.folder, c.recs, c.count, c.planned = f, recs, n, planned
			c.gen, c.capsGen, c.procs, c.procAt, c.truncated = gen, genCaps, procs, models, truncated
			c.band = 1 -- les distances ont pu changer pendant la construction : à contrôler au prochain passage
			publish()
			folder = nil
		end)
		if not ok then
			warn("[Forest] bloc " .. c.key .. " : " .. tostring(err))
			if folder then
				(folder :: Folder):Destroy() -- pas de fuite d'un bloc à moitié construit
			end
			if c.folder then
				c.gen, c.truncated = planGen, false -- l'ancien contenu reste ; pas de nouvel essai en boucle
			elseif chunks[c.key] == c then
				chunks[c.key] = nil
			end
		end
		building = false
	end)
end

-- Qualité : recalcule les plafonds. Densité changée : les blocs deviennent « d'une ancienne génération » et sont refaits un par un, plus proches
-- d'abord ; les autres seuils (LOD, ombres) sont appliqués arbre par arbre. Les plans, complets, restent valables.
local function applyQuality()
	local newCaps = PerfKit.forestCaps(PerfBudget, currentQuality(), mobile, F, player:GetAttribute("Ski_DecorSoft") == true)
	if caps ~= nil and (caps.density ~= newCaps.density or caps.under ~= newCaps.under) then
		planGen += 1
	end
	capsGen += 1
	caps = newCaps
	lodCfg = PerfKit.forestLodCfg(caps, Forest)
end
applyQuality()
player:GetAttributeChangedSignal("Ski_Quality"):Connect(applyQuality)
player:GetAttributeChangedSignal("Ski_DecorCap"):Connect(applyQuality)
player:GetAttributeChangedSignal("Ski_DecorSoft"):Connect(applyQuality)

-- Modèles arrivés APRÈS la construction d'un bloc (DecorLoader les charge pendant que le joueur est déjà là) : chaque arrivée relance le
-- contrôle des repères procéduraux, remplacés un par un par leur modèle.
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

-- ===== Variantes des arbres déjà posés =====
local BAND = 20 -- studs d'hystérésis (LOD, ombre) : un arbre ne perd du détail qu'une fois nettement plus loin
type Change = { c: Chunk, recs: { Rec }, rec: Rec, variant: string, shadow: boolean, near: boolean, d: number, finer: boolean }
local changes: { Change } = {}
local nextChange = 1

-- Relève les arbres dont la variante, l'ombre ou le repère ne correspond plus à la distance (blocs proches seulement).
local function collectChanges(camPos: Vector3)
	changes, nextChange = {}, 1
	for _, c in pairs(chunks) do
		if not c.folder then
			continue
		end
		local band = PerfKit.band(caps, math.max(edgeDist(c.cx, c.cz, camPos) - BAND, 0))
		local checkProcs = c.procs > 0 and c.procAt ~= lastModelAt
		if math.min(band, c.band) >= 3 and not checkProcs and c.capsGen == capsGen then
			continue -- bloc lointain, déjà au plus bas
		end
		c.band, c.capsGen = band, capsGen
		c.procAt = if checkProcs then lastModelAt else c.procAt
		for _, rec in ipairs(c.recs) do
			local d = flatDist(rec.it, camPos)
			local variant = ForestPlan.refreshVariant(lodCfg, rec.it.model, d, rec.variant, BAND)
			local shadow = caps.shadowDist > 0 and not PerfKit.beyond(not rec.shadow, d, caps.shadowDist + BAND, BAND)
			local near = not PerfKit.beyond(not rec.near, d, caps.lod1 + BAND, BAND)
			local arrived = rec.proc and checkProcs and (templates[variant] or template(variant)) ~= nil
			if arrived or (not rec.proc and (variant ~= rec.variant or shadow ~= rec.shadow or near ~= rec.near)) then
				local finer = ForestPlan.lodLevel(variant) < ForestPlan.lodLevel(rec.variant)
				table.insert(changes, { c = c, recs = c.recs, rec = rec, variant = variant, shadow = shadow, near = near, d = d, finer = finer })
			end
		end
	end
	-- d'abord ce qui libère du détail au loin (LOD0 plafonnés), puis les plus proches
	table.sort(changes, function(a, b)
		if a.finer ~= b.finer then
			return b.finer
		end
		return a.d < b.d
	end)
end

local function applyChanges()
	if nextChange > #changes then
		return
	end
	local t0 = Probe.start()
	nextChange = PerfKit.drain(changes, nextChange, refreshBudget, function(ch: Change)
		local c, rec = ch.c, ch.rec
		if not c.folder or c.recs ~= ch.recs then
			return -- bloc retiré ou refait entre-temps
		end
		local variant = ch.variant
		if not rec.lod0 and variant == rec.it.model and Forest.hasLod[rec.it.model] and ledger.lod0 >= caps.maxLod0 then
			variant = rec.it.model .. "_LOD1" -- plafond de LOD0 atteint
			if not rec.proc and variant == rec.variant and ch.shadow == rec.shadow and ch.near == rec.near then
				return
			end
		end
		local old = rec.inst
		local inst, tris, proc = instantiate(c.folder, rec.it, variant, ch.shadow, ch.near)
		old:Destroy() -- après la pose du nouveau, dans la même image : ni trou ni double
		local isLod0 = not proc and countsLod0(rec.it.model, variant)
		ledger.adjust(c.key, tris - rec.tris, (if isLod0 then 1 else 0) - (if rec.lod0 then 1 else 0))
		if rec.proc and not proc then
			c.procs -= 1
		end
		rec.inst, rec.variant, rec.shadow, rec.near = inst, variant, ch.shadow, ch.near
		rec.tris, rec.lod0, rec.proc = tris, isLod0, proc
		Probe.created("forest", 1)
	end)
	Probe.stop("forest", t0)
end

local OVER = 1.1 -- un plafond dépassé de plus de 10 % retire le bloc le plus lointain (marge : pas de retrait / pose en boucle)
local ROOM = 0.8 -- un bloc tronqué est complété quand les plafonds sont remplis à moins de 80 %
local REMOVALS = 2 -- blocs détruits par passage au plus
local AHEAD = 1.35 -- part du rayon jusqu'où le plan des blocs est préparé d'avance (sous le seuil d'oubli du cache, 1,5)
local INTERVAL = 0.4 -- s entre deux passages (aucun délai entre deux blocs pendant le premier remplissage)
local acc = 0

-- Rien à construire : prépare d'avance, petit à petit, le plan des blocs juste au-delà du rayon (il est prêt quand le joueur avance).
local function planAhead(camPos: Vector3)
	local size, reach = F.chunk, math.ceil(caps.radius * AHEAD / F.chunk)
	local ccx, ccz = math.floor(camPos.X / size), math.floor(camPos.Z / size)
	local best, bx, bz = caps.radius * AHEAD, nil :: number?, nil :: number?
	for cx = ccx - reach, ccx + reach do
		for cz = ccz - reach, ccz + reach do
			local plan = planCache[cx .. ":" .. cz]
			if not (plan and plan.done) and cx * size < env.bounds.maxX and (cx + 1) * size > env.bounds.minX and cz * size < env.bounds.maxZ and (cz + 1) * size > env.bounds.minZ then
				local d = math.sqrt(((cx + 0.5) * size - camPos.X) ^ 2 + ((cz + 0.5) * size - camPos.Z) ^ 2)
				if d < best then
					best, bx, bz = d, cx, cz
				end
			end
		end
	end
	if bx and bz then
		building = true
		budget.limit = PerfKit.frameShare(PerfBudget.ForestTime.idle, frameDt)
		task.spawn(function()
			local ok, err = pcall(planChunk, bx, bz, 1)
			if not ok then
				warn("[Forest] plan d'avance : " .. tostring(err))
			end
			building = false
		end)
	end
end

RunService.Heartbeat:Connect(function(dt)
	acc += dt
	frameDt += (math.min(dt, 0.1) - frameDt) * 0.1
	if not env then
		return
	end
	refreshBudget.limit = PerfKit.frameShare(PerfBudget.ForestTime.refresh, frameDt)
	applyChanges()
	if acc < INTERVAL and (filled or building) then
		return
	end
	acc = 0
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local t0 = Probe.start()
	local camPos = cam.CFrame.Position
	if nextChange > #changes then
		collectChanges(camPos)
	end
	if building then
		Probe.stop("forest", t0)
		return
	end
	local size = F.chunk
	local radius = caps.radius
	local ccx, ccz = math.floor(camPos.X / size), math.floor(camPos.Z / size)
	local reach = math.ceil(radius / size)
	-- blocs voulus : dans le rayon, du plus proche au plus lointain
	local wanted: { { cx: number, cz: number, d: number } } = {}
	for cx = ccx - reach, ccx + reach do
		for cz = ccz - reach, ccz + reach do
			local center = Vector3.new((cx + 0.5) * size, camPos.Y, (cz + 0.5) * size)
			local d = (center - camPos).Magnitude
			if d <= radius and cx * size < env.bounds.maxX and (cx + 1) * size > env.bounds.minX and cz * size < env.bounds.maxZ and (cz + 1) * size > env.bounds.minZ then
				table.insert(wanted, { cx = cx, cz = cz, d = d })
			end
		end
	end
	table.sort(wanted, function(a, b)
		return a.d < b.d
	end)
	-- suppression des blocs sortis du rayon (marge de 1 bloc) ; relevé du plus proche à refaire, du plus proche tronqué, du plus lointain
	local dirty, dirtyD = nil :: Chunk?, math.huge
	local short, shortD = nil :: Chunk?, math.huge
	local farthest, farthestD = nil :: Chunk?, -1
	local alive, removed = 0, 0
	for _, c in pairs(chunks) do
		local center = Vector3.new((c.cx + 0.5) * size, camPos.Y, (c.cz + 0.5) * size)
		local d = (center - camPos).Magnitude
		if d > radius + size and removed < REMOVALS then
			destroyChunk(c)
			removed += 1
			continue
		end
		alive += 1
		if d > farthestD then
			farthest, farthestD = c, d
		end
		if c.gen ~= planGen then
			if d < dirtyD then
				dirty, dirtyD = c, d
			end
		elseif c.truncated and d < shortD then
			short, shortD = c, d
		end
	end
	-- plafonds abaissés (qualité réduite) : on retire le bloc le plus lointain, un par passage, une fois les blocs à refaire terminés
	if farthest and not dirty and (ledger.items > caps.maxItems * OVER or ledger.tris > caps.maxTris * OVER) then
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
	-- un seul bloc lancé par passage : le plus proche entre un bloc manquant et un bloc à refaire
	local items, tris = used(nil)
	local full = PerfKit.atCap(caps, items, tris)
	local launched = false
	if not full then
		for _, w in ipairs(wanted) do
			local key = w.cx .. ":" .. w.cz
			if w.d > dirtyD then
				break
			end
			if not chunks[key] and alive < F.maxChunks then
				local c: Chunk = {
					key = key,
					cx = w.cx,
					cz = w.cz,
					band = 1,
					folder = nil,
					recs = {},
					count = 0,
					planned = 0,
					gen = planGen,
					capsGen = capsGen,
					procs = 0,
					procAt = 0,
					truncated = false,
				}
				chunks[key] = c
				buildChunk(c, camPos)
				launched = true
				break
			end
		end
	end
	if not launched then
		if dirty then
			buildChunk(dirty, camPos)
		else
			filled = true
			if short and items < caps.maxItems * ROOM and tris < caps.maxTris * ROOM then
				buildChunk(short, camPos)
			else
				planAhead(camPos)
			end
		end
	end
	Probe.stop("forest", t0)
	Probe.gauge("forest", "tris", ledger.tris) -- estimation (assets/MESURES.txt) ; pièces et lumières sont comptées par Perf/PerfSys
end)
