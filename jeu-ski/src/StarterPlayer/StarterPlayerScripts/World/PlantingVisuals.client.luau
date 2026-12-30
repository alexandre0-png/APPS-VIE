--!strict
-- PlantingVisuals : pose LOCALEMENT les sapins plantés du village sur les repères du serveur (VillageBuilder, pièce « Tree_N », attribut ModelName,
-- tag DecorPlaceholder), comme Lifts/PylonVisuals. Qualités de décor 3 et 4 : modèle complet, à toute distance, ombres comprises (aspect d'avant).
-- Qualités 1 et 2 : variantes _LOD1 / _LOD2 aux seuils de la forêt (Config/PerfBudget.Forest), sans ombre. Le nouveau modèle entre avant que
-- l'ancien sorte. Modèle absent ou non conforme : le tronc du repère reste visible ; il garde toujours sa collision. NON TESTÉ DANS STUDIO.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = ReplicatedStorage:WaitForChild("Config")
local DecorFit = require(Shared:WaitForChild("DecorFit")) :: any
local ForestPlan = require(Shared:WaitForChild("ForestPlan")) :: any
local PerfKit = require(Shared:WaitForChild("PerfKit")) :: any
local Probe = require(Shared:WaitForChild("PerfProbe")) :: any
local DecorModels = require(Config:WaitForChild("DecorModels")) :: any
local Forest = require(Config:WaitForChild("Forest")) :: any
local PerfBudget = require(Config:WaitForChild("PerfBudget")) :: any
local WorldLife = require(Config:WaitForChild("WorldLife")) :: any

local INTERVAL = 0.25 -- s entre deux passages
local SWAPS_PER_PASS = 3 -- modèles posés ou échangés par passage au plus
local BAND = 20 -- studs d'hystérésis, comme les arbres de ForestClient

local player = Players.LocalPlayer
local mobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local sizes: { [string]: { number } } = {}
for _, m in ipairs(DecorModels.Models) do
	if DecorFit.isPlanting(m.name) then
		sizes[m.name] = m.size
	end
end

local root = Instance.new("Folder")
root.Name = "PlantingsLocal"
root.Parent = Workspace

-- Gabarit prêt à cloner ; `species` : entrée du catalogue qui donne la taille attendue du modèle complet.
local prepared: { [string]: Model } = {}
local function template(variant: string, species: string, shadow: boolean): Model?
	local key = variant .. (if shadow then "|S" else "|N")
	if prepared[key] then
		return prepared[key]
	end
	local lib = ReplicatedStorage:FindFirstChild("DecorModels")
	local t = lib and lib:FindFirstChild(variant)
	if not (t and t:IsA("Model")) then
		return nil
	end
	local size = t:GetExtentsSize()
	if variant == species and not DecorFit.fit({ size.X, size.Y, size.Z }, sizes[species]) then
		return nil
	end
	local m = t:Clone()
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = shadow and DecorFit.castsShadow(d.Name, d.Size.X, d.Size.Y, d.Size.Z)
			if d:IsA("MeshPart") then
				d.DoubleSided = false
				pcall(function()
					if d:FindFirstChildOfClass("SurfaceAppearance") then
						d.RenderFidelity = Enum.RenderFidelity.Precise -- cartes de branches : simplifiées par le moteur, elles se trouent
					end
				end)
			end
		end
	end
	prepared[key] = m
	return m
end

type Planting = { base: CFrame, model: string, variant: string, shown: Model?, shownKey: string? }
local plantings: { [BasePart]: Planting } = {}

local function add(inst: Instance)
	local name = inst:GetAttribute("ModelName")
	if inst:IsA("BasePart") and type(name) == "string" and sizes[name] and not plantings[inst] and inst:IsDescendantOf(Workspace) then
		plantings[inst] = { base = inst.CFrame * CFrame.new(0, -inst.Size.Y / 2, 0), model = name, variant = name, shown = nil, shownKey = nil }
	end
end
local function remove(inst: Instance)
	local p = plantings[inst :: BasePart]
	if p then
		if p.shown then
			p.shown:Destroy()
		end
		plantings[inst :: BasePart] = nil
	end
end
CollectionService:GetInstanceAddedSignal("DecorPlaceholder"):Connect(add)
CollectionService:GetInstanceRemovedSignal("DecorPlaceholder"):Connect(remove) -- repère sorti par le streaming ou détruit
for _, inst in ipairs(CollectionService:GetTagged("DecorPlaceholder")) do
	add(inst)
end

type Swap = { part: BasePart, p: Planting, d: number, key: string, name: string, tpl: Model }
local function pass(camPos: Vector3)
	local quality = PerfKit.decorQuality(player:GetAttribute("Ski_Quality"), player:GetAttribute("Ski_DecorCap"), if mobile then 2 else 3)
	local lod: any = nil -- nil : détail complet
	if quality < PerfBudget.Plantings.fullFromQuality then
		lod = PerfKit.forestLodCfg(PerfKit.forestCaps(PerfBudget, quality, mobile, WorldLife.Forest, player:GetAttribute("Ski_DecorSoft") == true), Forest)
		lod.lod.cull = math.huge -- un sapin planté ne disparaît jamais : variante la plus légère au loin
	end
	local todo: { Swap } = {}
	for part, p in pairs(plantings) do
		local dx, dz = part.Position.X - camPos.X, part.Position.Z - camPos.Z
		local d = math.sqrt(dx * dx + dz * dz)
		p.variant = if lod then ForestPlan.refreshVariant(lod, p.model, d, p.variant, BAND) else p.model
		local shadow = lod == nil
		local name = p.variant
		local tpl = template(name, p.model, shadow)
		if not tpl and name ~= p.model then
			name = p.model -- variante pas encore arrivée : le modèle complet plutôt que rien
			tpl = template(name, p.model, shadow)
		end
		local key = name .. (if shadow then "|S" else "|N")
		if tpl and p.shownKey ~= key then
			table.insert(todo, { part = part, p = p, d = d, key = key, name = name, tpl = tpl })
		end
	end
	table.sort(todo, function(a, b)
		return a.d < b.d
	end)
	for i = 1, math.min(#todo, SWAPS_PER_PASS) do
		local w = todo[i]
		local m = w.tpl:Clone()
		m.Name = w.name
		m:PivotTo(w.p.base)
		m.Parent = root
		if w.p.shown then
			w.p.shown:Destroy()
		else
			w.part.Transparency = 1 -- tronc du repère masqué localement une fois le modèle en place
		end
		w.p.shown, w.p.shownKey = m, w.key
	end
end

local acc = INTERVAL
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	local cam = Workspace.CurrentCamera
	if acc < INTERVAL or not cam then
		return
	end
	acc = 0
	local t0 = Probe.start()
	pass(cam.CFrame.Position)
	Probe.stop("plantings", t0)
end)
