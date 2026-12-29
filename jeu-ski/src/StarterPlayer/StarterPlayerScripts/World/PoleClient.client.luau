--!strict
-- PoleClient : piquets de limite jouable (Pole_Marker) instanciés LOCALEMENT autour de la caméra et détruits au loin, comme la forêt.
-- Plafond de pièces vivantes : WorldLife.Poles.maxParts (250 PC / 120 mobile). Modèle Blender si présent et conforme, sinon piquet
-- procédural orange (1 pièce). Cosmétique : sans collision, aucun serveur. NON TESTÉ DANS STUDIO.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local AmbientKit = require(Shared:WaitForChild("AmbientKit")) :: any
local PoleKit = require(Shared:WaitForChild("PoleKit")) :: any
local TrackKit = require(Shared:WaitForChild("TrackKit")) :: any
local TrackPrep = require(Shared:WaitForChild("TrackPrep")) :: any
local DecorFit = require(Shared:WaitForChild("DecorFit")) :: any
local Tracks = require(Config:WaitForChild("Tracks")) :: any
local WorldLife = require(Config:WaitForChild("WorldLife")) :: any
local World = require(Config:WaitForChild("World")) :: any
local DecorModels = require(Config:WaitForChild("DecorModels")) :: any
local PerfBudget = require(Config:WaitForChild("PerfBudget")) :: any
local PerfKit = require(Shared:WaitForChild("PerfKit")) :: any
local Probe = require(Shared:WaitForChild("PerfProbe")) :: any

local cfg = WorldLife.Poles
if not cfg.enabled then
	return
end

local player = Players.LocalPlayer
local MODEL = "Pole_Marker"
local expected: { number }? = nil
for _, m in ipairs(DecorModels.Models) do
	if m.name == MODEL then
		expected = m.size
	end
end

-- Modèle conforme (cherché à chaque sélection : DecorLoader le range de façon asynchrone) ; nombre de pièces mesuré.
local cachedTemplate: Model? = nil
local cachedParts = 1
local function template(): (Model?, number)
	if cachedTemplate then
		return cachedTemplate, cachedParts
	end
	local lib = ReplicatedStorage:FindFirstChild("DecorModels")
	local t = lib and lib:FindFirstChild(MODEL)
	if t and t:IsA("Model") and expected then
		local sz = t:GetExtentsSize()
		if DecorFit.fit({ sz.X, sz.Y, sz.Z }, expected) then
			local n = 0
			for _, d in ipairs(t:GetDescendants()) do
				if d:IsA("BasePart") then
					n += 1
				end
			end
			cachedTemplate, cachedParts = t, math.max(n, 1)
			return t, cachedParts
		end
	end
	return nil, 1
end

-- Positions monde de tous les piquets (calculées une fois).
local trackInfo = {}
local trackDefs: { [string]: any } = {}
local preps: { [string]: any } = {}
for _, def in ipairs(Tracks.list(false)) do
	if def.loadAtStart then
		local prep = TrackPrep.get(TrackKit, def)
		trackDefs[def.id] = def
		preps[def.id] = prep
		table.insert(trackInfo, {
			id = def.id,
			first = prep.samples[1].s,
			total = prep.samples[#prep.samples].s,
			playableHalfWidth = def.bounds.playableHalfWidth,
			pisteHalfWidth = def.bounds.pisteHalfWidth,
			difficulty = def.difficulty,
			unmarked = def.unmarked == true,
		})
	end
end
local items = {}
for _, it in ipairs(PoleKit.plan(trackInfo, { spacing = cfg.spacing, edgeSpacing = cfg.edgeSpacing })) do
	local w = TrackKit.worldPoint(preps[it.trackId], it.s, it.lateral)
	if it.kind ~= "limit" or PoleKit.clearOfPaths(World.paths, w.x, w.z) then -- les piquets de bord, sur le damé, ne bougent pas
		table.insert(items, it)
	end
end
local itemById: { [string]: any } = {}
for _, it in ipairs(items) do
	itemById[it.id] = it
end
local DIFFICULTY_COLOR: { [string]: Color3 } = {
	green = Color3.fromRGB(40, 160, 80),
	blue = Color3.fromRGB(40, 100, 220),
	red = Color3.fromRGB(210, 50, 50),
	black = Color3.fromRGB(25, 25, 25),
}
local positions: { [string]: Vector3 } = {}
for _, it in ipairs(items) do
	local w = TrackKit.worldPoint(preps[it.trackId], it.s, it.lateral)
	positions[it.id] = Vector3.new(w.x, TrackKit.heightAt(preps[it.trackId], w.x, w.z) - 0.3, w.z)
end

local folder = Instance.new("Folder")
folder.Name = "PolesLocal"
folder:SetAttribute("Planned", #items) -- lu par World/WorldAuditClient
folder.Parent = Workspace
local alive: { [string]: Instance } = {}
local current: { [string]: boolean } = {}

local function build(id: string): Instance
	local pos = positions[id]
	local item = itemById[id]
	local tpl = if item.kind == "limit" then template() else nil
	if tpl then
		local m = tpl:Clone()
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.CastShadow = false
			end
		end
		m:PivotTo(CFrame.new(pos))
		m.Parent = folder
		return m
	end
	local h = cfg.fallbackHeight
	local p = Instance.new("Part")
	p.Name = if item.kind == "edge" then "EdgePole" else "LimitPole"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = Vector3.new(0.5, h, 0.5)
	p.CFrame = CFrame.new(pos + Vector3.new(0, h / 2, 0))
	p.Color = if item.kind == "edge" then (DIFFICULTY_COLOR[item.difficulty] or Color3.fromRGB(255, 255, 255)) else Color3.fromRGB(255, 120, 0)
	p.Material = Enum.Material.SmoothPlastic
	p.Parent = folder
	return p
end

local acc = 1
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.5 then
		return
	end
	acc = 0
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local t0 = Probe.start()
	local fx = AmbientKit.effectScale(player:GetAttribute("Ski_Quality"), player:GetAttribute("Ski_ReduceEffects"), player:GetAttribute("Ski_ParticleScale"))
	local mobile = fx <= 0.5
	local q = PerfKit.clampQuality(if type(player:GetAttribute("Ski_Quality")) == "number" then player:GetAttribute("Ski_Quality") else 3)
	local pc = PerfBudget.Poles[q]
	local _, partsPer = template()
	local camPos = cam.CFrame.Position
	local nextCurrent: { [string]: boolean } = {}
	-- deux plafonds séparés : limites (modèle, 5 pièces ou repli 1) et bords de piste (1 pièce, couleur de difficulté)
	for _, spec in ipairs({
		{
			kind = "limit",
			parts = math.min(pc.limitParts, if mobile then cfg.maxParts.mobile else cfg.maxParts.pc),
			per = partsPer,
			radius = math.min(pc.limitRadius, if mobile then cfg.radius.mobile else cfg.radius.pc),
		},
		{
			kind = "edge",
			parts = math.min(pc.edgeParts, if mobile then cfg.edgeMaxParts.mobile else cfg.edgeMaxParts.pc),
			per = 1,
			radius = math.min(pc.edgeRadius, if mobile then cfg.edgeRadius.mobile else cfg.edgeRadius.pc),
		},
	}) do
		local cands = {}
		for _, it in ipairs(items) do
			if it.kind == spec.kind then
				table.insert(cands, { id = it.id, dist = (positions[it.id] - camPos).Magnitude })
			end
		end
		local chosen = PoleKit.select(cands, PoleKit.maxPoles(spec.parts, spec.per), spec.radius, current)
		for id in pairs(chosen) do
			nextCurrent[id] = true
		end
	end
	current = nextCurrent
	for id, inst in pairs(alive) do
		if not current[id] then
			inst:Destroy()
			alive[id] = nil
		end
	end
	-- création étalée : les plus proches d'abord, au plus `createPerPass` par passage (les autres suivent au passage suivant)
	local missing = {}
	local wanted = 0
	for id in pairs(current) do
		wanted += 1
		if not alive[id] then
			table.insert(missing, { id = id, d = (positions[id] - camPos).Magnitude })
		end
	end
	-- piquets posés avant l'arrivée du modèle : refaits avec lui, au même rythme que les créations
	if template() then
		for id, inst in pairs(alive) do
			if inst:IsA("BasePart") and itemById[id].kind == "limit" then
				table.insert(missing, { id = id, d = (positions[id] - camPos).Magnitude })
			end
		end
	end
	table.sort(missing, function(a, b)
		return a.d < b.d
	end)
	local made, parts = 0, 0
	for i = 1, math.min(#missing, pc.createPerPass) do
		local old = alive[missing[i].id]
		alive[missing[i].id] = build(missing[i].id)
		if old then
			old:Destroy()
		end
		made += 1
	end
	local n = 0
	for _ in pairs(alive) do
		n += 1
	end
	Probe.created("poles", made)
	Probe.stop("poles", t0)
	parts = n * partsPer
	Probe.gauge("poles", "parts", parts)
	folder:SetAttribute("Wanted", wanted) -- lu par World/WorldAuditClient
	folder:SetAttribute("Alive", n)
end)
