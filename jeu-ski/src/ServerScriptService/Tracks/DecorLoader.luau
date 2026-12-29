--!strict
-- DecorLoader : charge les modèles Blender téléversés (Config/DecorAssets) via InsertService:LoadAsset au démarrage, de façon
-- asynchrone (n'empêche ni l'apparition des joueurs ni la construction du monde), puis les range dans
-- ServerStorage.DecorModels (consommés par DecorSwap) et, pour les porteurs/gares, ReplicatedStorage.DecorModels (LiftVisuals).
-- Échec, timeout, taille hors catalogue ou modèle vide : le repère procédural est conservé, rien ne casse. Réessais bornés (DecorLoad).
-- LoadAsset vérifié sur un vrai serveur Roblox (90 modèles sur 90) ; il exige que le modèle appartienne au créateur de l'expérience.
local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local DecorLoad = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DecorLoad")) :: any
local DecorMaterials = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DecorMaterials")) :: any
local DecorFit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DecorFit")) :: any
local DecorSizes = require(Config:WaitForChild("DecorSizes")) :: any
local DecorModels = require(Config:WaitForChild("DecorModels")) :: any

local DecorLoader = {}

local groups: { [string]: string } = {}
for _, m in ipairs(DecorModels.Models) do
	groups[m.name] = m.group
end

local function folder(parent: Instance): Folder
	local f = parent:FindFirstChild("DecorModels")
	if f and f:IsA("Folder") then
		return f
	end
	local n = Instance.new("Folder")
	n.Name = "DecorModels"
	n.Parent = parent
	return n
end

-- Matériau PBR d'une pièce selon sa clé de nom (Shared/DecorMaterials) : Material + MaterialVariant, et pour les vitrages couleur,
-- réflectance et transparence. Toute erreur (matériau inconnu du moteur) laisse la pièce avec sa seule teinte.
-- Une pièce de branches (look.surface) reçoit en plus un clone de la SurfaceAppearance déclarée dans la place (ReplicatedStorage.TreeSurfaces) ;
-- absente : la pièce garde son vert et sa variante d'aiguilles.
local function dress(modelName: string, p: BasePart)
	local look = DecorMaterials.resolve(modelName, p.Name)
	if not look then
		return
	end
	pcall(function()
		p.Material = (Enum.Material :: any)[look.material]
		p.MaterialVariant = look.variant or ""
		if look.color then
			p.Color = Color3.fromRGB(look.color[1], look.color[2], look.color[3])
		end
		if look.reflectance then
			p.Reflectance = look.reflectance
		end
		if look.transparency then
			p.Transparency = look.transparency
		end
	end)
	if look.surface and p:IsA("MeshPart") then
		local surfaces = ReplicatedStorage:FindFirstChild("TreeSurfaces")
		local surface = surfaces and surfaces:FindFirstChild(look.surface)
		if surface and p:FindFirstChildOfClass("SurfaceAppearance") == nil then
			surface:Clone().Parent = p
		end
	end
end

-- Teinte des pièces `Nom__RRGGBB` (Roblox ignore les couleurs du FBX), puis matériau PBR par règle de nom.
local function tint(model: Instance, modelName: string)
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("LuaSourceContainer") or p:IsA("ProximityPrompt") or p:IsA("ClickDetector") or p:IsA("Sound") then
			p:Destroy() -- un modèle de décor n'exécute pas de code, n'est pas interactif et n'émet aucun son
		elseif p:IsA("BasePart") then
			local r, g, b = DecorLoad.parseColor(p.Name)
			if r and g and b then
				p.Color = Color3.fromRGB(r, g, b)
			end
			dress(modelName, p)
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
		end
	end
end

-- L'import Open Cloud livre les modèles en centimètres (×100, plafonné à 2048 studs par pièce) : retour à la taille Blender exacte.
-- Le résultat est un Model NEUF dont l'échelle vaut 1 : les ScaleTo faits plus tard (forêt) partent de la taille réelle.
-- Relevé et vérifié sur un vrai serveur Roblox (tools/roblox_reel.py, docs/EXECUTION-REELLE.md). nil : modèle déformé ou inconnu.
local function toStuds(model: Model, name: string): Model?
	local real = DecorSizes[name]
	local s = model:GetExtentsSize()
	local k = real and DecorFit.scaleFor({ s.X, s.Y, s.Z }, real)
	if not k then
		warn(("[DecorLoader] %s : taille %.1f×%.1f×%.1f sans rapport avec le modèle d'origine, repli procédural"):format(name, s.X, s.Y, s.Z))
		return nil
	end
	model:ScaleTo(model:GetScale() * k)
	local out = Instance.new("Model")
	local pivot = model:GetPivot()
	for _, c in ipairs(model:GetChildren()) do
		c.Parent = out
	end
	out.WorldPivot = pivot
	model:Destroy()
	return out
end

-- Une tentative avec délai maximal ; retourne le Model chargé ou nil.
local function loadOnce(id: number): Model?
	local done, result = false, nil
	task.spawn(function()
		local ok, res = pcall(function()
			return InsertService:LoadAsset(id)
		end)
		result = if ok then res else nil
		done = true
	end)
	local waited = 0
	while not done and waited < DecorLoad.TIMEOUT do
		task.wait(0.25)
		waited += 0.25
	end
	if not done or not result then
		return nil
	end
	local container = result :: Instance
	local found: Model? = nil
	for _, c in ipairs(container:GetChildren()) do
		if c:IsA("Model") then
			found = c
			break
		end
	end
	if found then
		found.Parent = nil
	end
	container:Destroy()
	return found
end

local function loadWithRetry(name: string, id: number): Model?
	for attempt = 1, DecorLoad.MAX_ATTEMPTS do
		local d = DecorLoad.delayBefore(attempt)
		if d and d > 0 then
			task.wait(d)
		end
		local m = loadOnce(id)
		if m then
			return m
		end
	end
	warn(("[DecorLoader] %s (%d) : échec après %d tentatives, repli procédural"):format(name, id, DecorLoad.MAX_ATTEMPTS))
	return nil
end

-- Lance le chargement en arrière-plan. `onBatch(n)` est appelé après chaque modèle rangé (DecorSwap peut alors remplacer les repères).
function DecorLoader.start(assets: { [string]: number }, onBatch: ((number) -> ())?)
	local list = DecorLoad.plan(DecorLoad.loadable(assets)) -- les modèles posés nulle part ne sont pas chargés
	local serverLib = folder(ServerStorage)
	local clientLib = folder(ReplicatedStorage)
	local nextIndex, active, loaded = 1, 0, 0
	clientLib:SetAttribute("Loaded", false)
	local function worker()
		while true do
			local i = nextIndex
			if i > #list then
				break
			end
			nextIndex += 1
			local entry = list[i]
			active += 1
			local ok = pcall(function()
				local model = loadWithRetry(entry.name, entry.id)
				if not model then
					return
				end
				local count = 0
				for _, d in ipairs(model:GetDescendants()) do
					if d:IsA("BasePart") then
						count += 1
					end
				end
				if not DecorLoad.acceptableParts(count) then
					warn(("[DecorLoader] %s : %d pièces (max %d), repli procédural"):format(entry.name, count, DecorLoad.MAX_PARTS))
					model:Destroy()
					return
				end
				local sized = toStuds(model, entry.name)
				if not sized then
					model:Destroy()
					return
				end
				model = sized
				model.Name = entry.name
				tint(model, entry.name)
				if serverLib:FindFirstChild(entry.name) == nil then
					model.Parent = serverLib
				end
				if DecorLoad.needsClient(groups[entry.name], entry.name) and clientLib:FindFirstChild(entry.name) == nil then
					model:Clone().Parent = clientLib
				end
				loaded += 1
				if onBatch then
					onBatch(loaded)
				end
			end)
			if not ok then
				warn("[DecorLoader] erreur inattendue sur " .. entry.name)
			end
			active -= 1
		end
		if active == 0 then
			clientLib:SetAttribute("Loaded", true) -- lu par Perf/AutoQuality : plus aucun modèle à attendre (réussi ou abandonné)
		end
	end
	for _ = 1, math.min(DecorLoad.PARALLEL, #list) do
		task.spawn(worker)
	end
	if #list == 0 then
		clientLib:SetAttribute("Loaded", true)
	end
	return #list
end

return DecorLoader
