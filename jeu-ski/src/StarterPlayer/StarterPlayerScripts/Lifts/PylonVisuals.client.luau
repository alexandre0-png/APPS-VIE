--!strict
-- PylonVisuals : pose LOCALEMENT le modèle Blender des pylônes de remontée sur les repères du serveur (LiftService, pièce « Pylon », attribut
-- ModelName, tag DecorPlaceholder). Près de la caméra : modèle complet (17 pièces, 5 000 à 6 000 triangles) ; au-delà d'environ 200 studs
-- (Config/PerfBudget.Lifts, hystérésis) : variante _LOD1 (8 pièces, 516 triangles). L'échange se fait dans la même image : le nouveau modèle
-- entre puis l'ancien sort. Modèle absent ou non conforme : le repère procédural reste visible. Aucune collision. NON TESTÉ DANS STUDIO.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = ReplicatedStorage:WaitForChild("Config")
local DecorFit = require(Shared:WaitForChild("DecorFit")) :: any
local PerfKit = require(Shared:WaitForChild("PerfKit")) :: any
local Probe = require(Shared:WaitForChild("PerfProbe")) :: any
local DecorModels = require(Config:WaitForChild("DecorModels")) :: any
local PerfBudget = require(Config:WaitForChild("PerfBudget")) :: any

local INTERVAL = 0.25 -- s entre deux passages
local SWAPS_PER_PASS = 4 -- modèles posés ou échangés par passage au plus (aucune saccade)

local player = Players.LocalPlayer
local sizes: { [string]: { number } } = {}
for _, m in ipairs(DecorModels.Models) do
	if DecorFit.clientSwapped(m.name) then
		sizes[m.name] = m.size
	end
end

local root = Instance.new("Folder")
root.Name = "PylonsLocal"
root.Parent = Workspace

-- Gabarit prêt à cloner (ombres et double face réglées une fois) ; `sizeOf` : entrée du catalogue qui donne la taille attendue.
local prepared: { [string]: Model } = {}
local function template(name: string, sizeOf: string): Model?
	if prepared[name] then
		return prepared[name]
	end
	local lib = ReplicatedStorage:FindFirstChild("DecorModels")
	local t = lib and lib:FindFirstChild(name)
	if not (t and t:IsA("Model")) then
		return nil
	end
	local size = t:GetExtentsSize()
	if not DecorFit.fit({ size.X, size.Y, size.Z }, sizes[sizeOf]) then
		return nil
	end
	local m = t:Clone()
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = DecorFit.castsShadow(d.Name, d.Size.X, d.Size.Y, d.Size.Z)
			if d:IsA("MeshPart") and d.DoubleSided then
				d.DoubleSided = false
			end
		end
	end
	prepared[name] = m
	return m
end

type Pylon = { base: CFrame, modelName: string, far: boolean, shown: Model?, shownName: string? }
local pylons: { [BasePart]: Pylon } = {}

local function add(inst: Instance)
	local name = inst:GetAttribute("ModelName")
	if inst:IsA("BasePart") and type(name) == "string" and sizes[name] and not pylons[inst] and inst:IsDescendantOf(Workspace) then
		local place = DecorFit.placement(name)
		pylons[inst] = {
			base = inst.CFrame * CFrame.new(place.shift, -inst.Size.Y / 2, 0) * CFrame.Angles(0, math.rad(place.yaw), 0),
			modelName = name,
			far = true,
			shown = nil,
			shownName = nil,
		}
	end
end
local function remove(inst: Instance)
	local p = pylons[inst :: BasePart]
	if p then
		if p.shown then
			p.shown:Destroy()
		end
		pylons[inst :: BasePart] = nil
	end
end
CollectionService:GetInstanceAddedSignal("DecorPlaceholder"):Connect(add)
CollectionService:GetInstanceRemovedSignal("DecorPlaceholder"):Connect(remove) -- repère sorti par le streaming ou détruit
for _, inst in ipairs(CollectionService:GetTagged("DecorPlaceholder")) do
	add(inst)
end

local acc = INTERVAL
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < INTERVAL then
		return
	end
	acc = 0
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local t0 = Probe.start()
	local camPos = cam.CFrame.Position
	local caps = PerfBudget.Lifts[PerfKit.decorQuality(player:GetAttribute("Ski_Quality"), player:GetAttribute("Ski_DecorCap"), 3)]
	-- échanges à faire, du plus proche au plus lointain
	local todo: { { part: BasePart, p: Pylon, d: number, name: string, tpl: Model } } = {}
	for part, p in pairs(pylons) do
		local d = (part.Position - camPos).Magnitude
		p.far = PerfKit.beyond(p.far, d, caps.pylonLod1, PerfBudget.LiftLodBand)
		local full, light = p.modelName, p.modelName .. "_LOD1"
		local first, second = if p.far then light else full, if p.far then full else light
		local name = first
		local tpl = template(first, p.modelName)
		if not tpl then
			name, tpl = second, template(second, p.modelName) -- l'autre variante plutôt que rien
		end
		if tpl and p.shownName ~= name then
			table.insert(todo, { part = part, p = p, d = d, name = name, tpl = tpl })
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
			w.part.Transparency = 1 -- repère masqué localement une fois le modèle en place
		end
		w.p.shown, w.p.shownName = m, w.name
	end
	Probe.stop("pylons", t0)
end)
