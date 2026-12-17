--!strict
-- TrackBuilder : génère repères, panneaux et décor d'une piste (le terrain est écrit par MountainBuilder) à partir de sa définition (Config/Tracks). Reproductible : mêmes données → même terrain.
-- Serveur uniquement. Non testé dans Studio (voir checklist docs/PLAN-STATION.md §Checklist Studio).
-- StreamingEnabled : le terrain est streamé nativement ; décor et repères sont regroupés par tronçon (Model, ModelStreamingMode.Atomic).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local TrackKit = require(Shared:WaitForChild("TrackKit")) :: any

local SignBuilder = require(script.Parent:WaitForChild("SignBuilder")) :: any
local SignPlan = require(script.Parent:WaitForChild("SignPlan")) :: any
local ParkBuilder = require(script.Parent:WaitForChild("ParkBuilder")) :: any
local SECTION = 150 -- longueur (s) d'un tronçon de décor/repères

local TrackBuilder = {}

local function tracksFolder(): Folder
	local f = Workspace:FindFirstChild("Tracks")
	if not f then
		f = Instance.new("Folder")
		f.Name = "Tracks"
		f.Parent = Workspace
	end
	return f :: Folder
end

local function makePart(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	return p
end

local function sectionModel(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	m.Parent = parent
	return m
end

-- Repères : porte de départ/arrivée, points de contrôle, piquets de bord de piste et de limite jouable.
local function buildMarkers(prep: any, root: Folder)
	local track = prep.track
	local b = track.bounds
	local markers = sectionModel(root, "Markers")
	markers.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- logique : toujours présent

	local function gate(name: string, s: number, halfWidth: number, color: Color3, attrs: { [string]: any })
		local p = TrackKit.pointAt(prep, s)
		local look = Vector3.new(p.tx, 0, p.tz)
		local cf = CFrame.lookAt(Vector3.new(p.x, p.y + 4, p.z), Vector3.new(p.x + look.X, p.y + 4, p.z + look.Z))
		local part = makePart(name, Vector3.new(halfWidth * 2, 8, 1), cf, color, Enum.Material.Neon)
		part.Transparency = 0.8
		part.CanTouch = true -- détecté côté serveur (validation de position), jamais fiable seul
		part:SetAttribute("TrackId", track.id)
		for k, v in pairs(attrs) do
			part:SetAttribute(k, v)
		end
		CollectionService:AddTag(part, "TrackGate")
		part.Parent = markers
	end
	gate("Start", 0, track.start.halfWidth, Color3.fromRGB(60, 200, 90), { Kind = "start", Index = 0 })
	for i, cp in ipairs(track.checkpoints) do
		gate("Checkpoint_" .. cp.id, cp.s, cp.halfWidth, Color3.fromRGB(255, 190, 40), { Kind = "checkpoint", Index = i, CheckpointId = cp.id })
	end
	gate("Finish", prep.length, track.finish.halfWidth, Color3.fromRGB(230, 60, 60), { Kind = "finish", Index = #track.checkpoints + 1 })

	-- Point d'apparition : plateforme logique ; la couche Technique choisit si elle téléporte dessus.
	local spawn = TrackKit.worldPoint(prep, -20, 0)
	local sp = makePart("SpawnPad", Vector3.new(16, 0.4, 16), CFrame.new(spawn.x, spawn.y + 0.2, spawn.z), Color3.fromRGB(240, 245, 250), Enum.Material.Snow)
	sp.CanCollide = true
	sp:SetAttribute("TrackId", track.id)
	CollectionService:AddTag(sp, "TrackSpawn")
	sp.Parent = markers

	-- Piquets : bleus au bord de piste (couleur de difficulté), orange à la limite jouable. Regroupés par tronçon.
	local colorByDifficulty = {
		green = Color3.fromRGB(40, 160, 80),
		blue = Color3.fromRGB(40, 100, 220),
		red = Color3.fromRGB(210, 50, 50),
		black = Color3.fromRGB(25, 25, 25),
		freeride = Color3.fromRGB(240, 130, 30),
	}
	local poleColor = colorByDifficulty[track.difficulty] or Color3.fromRGB(255, 255, 255)
	local total = prep.samples[#prep.samples].s
	local first = prep.samples[1].s
	local sections: { [number]: Model } = {}
	local function poleAt(s: number, lateral: number, color: Color3, height: number, name: string, modelName: string?)
		local idx = math.floor((s - first) / SECTION)
		local model = sections[idx]
		if not model then
			model = sectionModel(root, ("Poles_%d"):format(idx))
			sections[idx] = model
		end
		local w = TrackKit.worldPoint(prep, s, lateral)
		local gy = TrackKit.heightAt(prep, w.x, w.z)
		local part = makePart(name, Vector3.new(0.5, height, 0.5), CFrame.new(w.x, gy + height / 2 - 0.3, w.z), color, Enum.Material.SmoothPlastic)
		if modelName then
			-- repère remplaçable par le modèle Blender (DecorSwap) ; supprimé après remplacement pour ne pas doubler les pièces
			part:SetAttribute("ModelName", modelName)
			part:SetAttribute("SwapDestroy", true)
			CollectionService:AddTag(part, "DecorPlaceholder")
		end
		part.Parent = model
	end
	local s = first + 6
	if track.unmarked then
		-- itinéraire freeride : pas de piquets de bord de piste, seulement la porte d'entrée (deux hauts piquets orange)
		poleAt(0, -b.pisteHalfWidth, Color3.fromRGB(255, 120, 0), 14, "EntryL")
		poleAt(0, b.pisteHalfWidth, Color3.fromRGB(255, 120, 0), 14, "EntryR")
	else
		while s < total - 6 do
			poleAt(s, -b.pisteHalfWidth, poleColor, 5, "PisteEdgeL")
			poleAt(s, b.pisteHalfWidth, poleColor, 5, "PisteEdgeR")
			s += 20
		end
	end
	-- Limite jouable : Pole_Marker (5 pièces) tous les 60 studs (budget de pièces, docs/PERF.md) ; repli procédural orange identique.
	s = first + 6
	while s < total - 6 do
		poleAt(s, -b.playableHalfWidth, Color3.fromRGB(255, 120, 0), 5, "LimitL", SignPlan.POLE_MODEL)
		poleAt(s, b.playableHalfWidth, Color3.fromRGB(255, 120, 0), 5, "LimitR", SignPlan.POLE_MODEL)
		s += SignPlan.LIMIT_POLE_SPACING
	end
end

-- Construit une piste. Idempotent : reconstruit le dossier Workspace.Tracks.<id>.
function TrackBuilder.build(trackId: string): Folder
	local Tracks = require(Config:WaitForChild("Tracks")) :: any
	local track = Tracks.get(trackId)
	assert(track, "piste inconnue : " .. trackId)
	local errs = TrackKit.validate(track)
	assert(#errs == 0, "définition de piste invalide :\n" .. table.concat(errs, "\n"))

	local old = tracksFolder():FindFirstChild(trackId)
	if old then
		old:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = trackId
	root:SetAttribute("Difficulty", track.difficulty)
	root:SetAttribute("Length", track.length)
	root.Parent = tracksFolder()

	local prep = TrackKit.prepare(track, 4)
	buildMarkers(prep, root)
	SignBuilder.buildTrack(prep, root)
	SignBuilder.buildMarks(prep, root)
	SignBuilder.buildNets(prep, root)
	if track.lit then
		SignBuilder.buildLamps(prep, root)
	end
	if track.park then
		ParkBuilder.build(prep, root)
	end
	root:SetAttribute("Built", true)
	return root
end

return TrackBuilder
