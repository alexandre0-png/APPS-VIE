--!strict
-- TrackBuilder : génère terrain + repères d'une piste à partir de sa définition (Config/Tracks). Reproductible : mêmes données → même terrain.
-- Serveur uniquement. Non testé dans Studio (voir checklist docs/PLAN-STATION.md §Checklist Studio).
-- StreamingEnabled : le terrain est streamé nativement ; décor et repères sont regroupés par tronçon (Model, ModelStreamingMode.Atomic).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local TrackKit = require(Shared:WaitForChild("TrackKit")) :: any

local TerrainPlan = require(script.Parent:WaitForChild("TerrainPlan")) :: any
local VOXEL = TerrainPlan.VOXEL
local SECTION = 150 -- longueur (s) d'un tronçon de décor/repères

local MATERIALS: { [string]: Enum.Material } = {
	Air = Enum.Material.Air,
	Snow = Enum.Material.Snow,
	Rock = Enum.Material.Rock,
}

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

-- Écrit le terrain bloc par bloc (calcul pur dans TerrainPlan) puis WriteVoxels.
local function buildTerrain(prep: any): number
	local terrain = Workspace.Terrain
	return TerrainPlan.run(prep, TrackKit, function(chunk)
		local materials = chunk.materials
		for i = 1, chunk.nx do
			for j = 1, chunk.ny do
				for k = 1, chunk.nz do
					local name = materials[i][j][k]
					materials[i][j][k] = MATERIALS[name] :: any
				end
			end
		end
		local region = Region3.new(
			Vector3.new(chunk.vx * VOXEL, chunk.vy * VOXEL, chunk.vz * VOXEL),
			Vector3.new((chunk.vx + chunk.nx) * VOXEL, (chunk.vy + chunk.ny) * VOXEL, (chunk.vz + chunk.nz) * VOXEL)
		)
		terrain:WriteVoxels(region, VOXEL, materials, chunk.occupancy)
		task.wait() -- ne pas bloquer le serveur
	end)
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
		gate(
			"Checkpoint_" .. cp.id,
			cp.s,
			cp.halfWidth,
			Color3.fromRGB(255, 190, 40),
			{ Kind = "checkpoint", Index = i, CheckpointId = cp.id }
		)
	end
	gate(
		"Finish",
		prep.length,
		track.finish.halfWidth,
		Color3.fromRGB(230, 60, 60),
		{ Kind = "finish", Index = #track.checkpoints + 1 }
	)

	-- Point d'apparition : plateforme logique ; la couche Technique choisit si elle téléporte dessus.
	local spawn = TrackKit.worldPoint(prep, -20, 0)
	local sp = makePart(
		"SpawnPad",
		Vector3.new(16, 0.4, 16),
		CFrame.new(spawn.x, spawn.y + 0.2, spawn.z),
		Color3.fromRGB(240, 245, 250),
		Enum.Material.Snow
	)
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
	local function poleAt(s: number, lateral: number, color: Color3, height: number, name: string)
		local idx = math.floor((s - first) / SECTION)
		local model = sections[idx]
		if not model then
			model = sectionModel(root, ("Poles_%d"):format(idx))
			sections[idx] = model
		end
		local w = TrackKit.worldPoint(prep, s, lateral)
		local gy = TrackKit.heightAt(prep, w.x, w.z)
		local part = makePart(
			name,
			Vector3.new(0.5, height, 0.5),
			CFrame.new(w.x, gy + height / 2 - 0.3, w.z),
			color,
			Enum.Material.SmoothPlastic
		)
		part.Parent = model
	end
	local s = first + 6
	while s < total - 6 do
		poleAt(s, -b.pisteHalfWidth, poleColor, 5, "PisteEdgeL")
		poleAt(s, b.pisteHalfWidth, poleColor, 5, "PisteEdgeR")
		s += 20
	end
	s = first + 6
	while s < total - 6 do
		poleAt(s, -b.playableHalfWidth, Color3.fromRGB(255, 120, 0), 7, "LimitL")
		poleAt(s, b.playableHalfWidth, Color3.fromRGB(255, 120, 0), 7, "LimitR")
		s += 30
	end
end

-- Décor de remplacement (arbres) : positions déterministes (seed), à remplacer par les modèles Blender via l'attribut ModelName.
local function buildDecor(prep: any, root: Folder)
	local track = prep.track
	local b = track.bounds
	local d = track.decor
	local rng = Random.new(track.seed)
	local sections: { [number]: Model } = {}
	local first, last = prep.samples[1].s, prep.samples[#prep.samples].s
	local s = first
	while s < last do
		for side = -1, 1, 2 do
			local lateral = side
				* (b.playableHalfWidth + d.treeBandMin + rng:NextNumber(0, d.treeBandMax - d.treeBandMin))
			local ss = s + rng:NextNumber(-d.treeJitter, d.treeJitter)
			local w = TrackKit.worldPoint(prep, ss, lateral)
			local pr = TrackKit.project(prep, w.x, w.z)
			-- ne jamais planter dans la zone jouable (courbes serrées : un autre tronçon de l'axe peut être plus proche)
			if pr.dist > b.playableHalfWidth + b.ridgeRamp then
				local gy = TrackKit.heightAt(prep, w.x, w.z)
				local idx = math.floor((ss - first) / SECTION)
				local model = sections[idx]
				if not model then
					model = sectionModel(root, ("Trees_%d"):format(idx))
					sections[idx] = model
				end
				local height = rng:NextNumber(18, 34)
				local trunk = makePart(
					"Trunk",
					Vector3.new(1.6, height * 0.35, 1.6),
					CFrame.new(w.x, gy + height * 0.175, w.z),
					Color3.fromRGB(80, 55, 35),
					Enum.Material.Wood
				)
				trunk.CanCollide = true
				trunk.CanQuery = true
				local crownSize = height * 0.55 -- une sphère reste uniforme (taille identique sur les 3 axes)
				local crown = makePart(
					"Crown",
					Vector3.new(crownSize, crownSize, crownSize),
					CFrame.new(w.x, gy + height * 0.3 + crownSize / 2, w.z),
					Color3.fromRGB(34, 78, 52),
					Enum.Material.Grass
				)
				crown.Shape = Enum.PartType.Ball
				crown.Parent = model
				trunk.Parent = model
				model:SetAttribute("PlaceholderTree", true) -- remplaçable par un modèle Blender
			end
		end
		s += d.treeSpacing
	end
end

-- Construit une piste. Idempotent : reconstruit le dossier Workspace.Tracks.<id> et réécrit le terrain de la zone.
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
	local chunks = buildTerrain(prep)
	buildMarkers(prep, root)
	buildDecor(prep, root)
	root:SetAttribute("TerrainChunks", chunks)
	root:SetAttribute("Built", true)
	return root
end

return TrackBuilder
