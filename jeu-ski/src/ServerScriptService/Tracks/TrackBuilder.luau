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
local ParkBuilder = require(script.Parent:WaitForChild("ParkBuilder")) :: any
local RockBuilder = require(script.Parent:WaitForChild("RockBuilder")) :: any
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

	-- Habillage d'une porte (visuel seul, sans collision) : le plan logique est invisible, le skieur voit une vraie structure de station.
	-- Départ / arrivée : portique d'acier et banderole de toile au nom de la piste (damier à l'arrivée). Passage : deux panneaux de
	-- géant (piquets et toile) plantés de chaque côté de la porte.
	local FABRIC = { start = Color3.fromRGB(28, 104, 62), checkpoint = Color3.fromRGB(214, 92, 30), finish = Color3.fromRGB(158, 30, 34) }
	local steel = Color3.fromRGB(132, 138, 146)
	local function dressing(kind: string, s: number, halfWidth: number, cf: CFrame)
		local group = sectionModel(markers, "GateDecor_" .. kind .. "_" .. math.floor(s))
		local function piece(name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material, variant: string?): Part
			local part = makePart(name, size, at, color, material)
			part.MaterialVariant = variant or ""
			part.Parent = group
			return part
		end
		local function groundAt(lateral: number): number
			local w = TrackKit.worldPoint(prep, s, lateral)
			return TrackKit.heightAt(prep, w.x, w.z)
		end
		local axis = cf.Position.Y - 4 -- altitude de l'axe
		if kind == "checkpoint" then
			for _, side in ipairs({ -1, 1 }) do
				local x = side * (halfWidth - 2.5)
				local gy = groundAt(x) - axis - 4 -- sol, dans le repère de la porte
				for _, dx in ipairs({ -1.6, 1.6 }) do
					piece("GatePole", Vector3.new(0.22, 6.4, 0.22), cf * CFrame.new(x + dx, gy + 2.9, 0), Color3.fromRGB(236, 238, 240), Enum.Material.SmoothPlastic)
				end
				piece("GateFlag", Vector3.new(3.1, 2.6, 0.08), cf * CFrame.new(x, gy + 4.4, 0), FABRIC.checkpoint, Enum.Material.Fabric)
			end
			return
		end
		local top = 15 -- dessous de la banderole, au-dessus du plus haut skieur debout sur un saut d'arrivée
		local base = math.max(groundAt(-halfWidth), groundAt(halfWidth), axis) - axis - 4
		for _, side in ipairs({ -1, 1 }) do
			local gy = groundAt(side * halfWidth) - axis - 4
			local height = base + top + 4.2 - gy
			piece("GatePost", Vector3.new(1.1, height + 1, 1.1), cf * CFrame.new(side * halfWidth, gy + height / 2 - 0.5, 0), steel, Enum.Material.Metal, "Ski_Acier")
			piece("GateFoot", Vector3.new(3, 1.4, 3), cf * CFrame.new(side * halfWidth, gy + 0.4, 0), Color3.fromRGB(150, 146, 140), Enum.Material.Concrete, "Ski_Beton")
		end
		piece("GateBeam", Vector3.new(halfWidth * 2 + 1.1, 0.7, 0.7), cf * CFrame.new(0, base + top + 3.9, 0), steel, Enum.Material.Metal, "Ski_Acier")
		piece("GateBeam", Vector3.new(halfWidth * 2, 0.4, 0.4), cf * CFrame.new(0, base + top - 0.2, 0), steel, Enum.Material.Metal, "Ski_Acier")
		local bannerWidth = math.min(halfWidth * 2 - 4, 40)
		local banner = piece("GateBanner", Vector3.new(bannerWidth, 3.4, 0.15), cf * CFrame.new(0, base + top + 1.8, 0), FABRIC[kind], Enum.Material.Fabric)
		for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 24
			gui.MaxDistance = 260
			gui.LightInfluence = 1
			gui.Parent = banner
			if kind == "finish" then
				-- damier aux deux bouts de la banderole
				for i = 0, 7 do
					for row = 0, 1 do
						if (i + row) % 2 == 0 then
							for _, right in ipairs({ false, true }) do
								local cell = Instance.new("Frame")
								cell.BorderSizePixel = 0
								cell.BackgroundColor3 = Color3.fromRGB(244, 244, 240)
								cell.Size = UDim2.new(0, 40, 0.5, 0)
								cell.Position = UDim2.new(if right then 1 else 0, if right then -40 * (i + 1) / 2 - 20 else 40 * i / 2, row * 0.5, 0)
								cell.Parent = gui
							end
						end
					end
				end
			end
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Position = UDim2.fromScale(0.2, 0.12)
			label.Size = UDim2.fromScale(0.6, 0.76)
			label.Font = Enum.Font.GothamBold
			label.TextScaled = true
			label.TextColor3 = Color3.fromRGB(246, 246, 242)
			label.Text = string.upper(track.name)
			label.Parent = gui
		end
	end

	local function gate(name: string, s: number, halfWidth: number, color: Color3, attrs: { [string]: any })
		local p = TrackKit.pointAt(prep, s)
		local look = Vector3.new(p.tx, 0, p.tz)
		local cf = CFrame.lookAt(Vector3.new(p.x, p.y + 4, p.z), Vector3.new(p.x + look.X, p.y + 4, p.z + look.Z))
		local part = makePart(name, Vector3.new(halfWidth * 2, 8, 1), cf, color, Enum.Material.SmoothPlastic)
		part.Transparency = 1 -- plan logique : l'habillage est posé par `dressing`
		part.CanTouch = true -- détecté côté serveur (validation de position), jamais fiable seul
		part:SetAttribute("TrackId", track.id)
		for k, v in pairs(attrs) do
			part:SetAttribute(k, v)
		end
		CollectionService:AddTag(part, "TrackGate")
		part.Parent = markers
		dressing(attrs.Kind, s, halfWidth, cf)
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
	sp.Transparency = 1 -- plateforme logique : la neige du terrain suffit
	sp:SetAttribute("TrackId", track.id)
	CollectionService:AddTag(sp, "TrackSpawn")
	sp.Parent = markers

	-- Piquets : seule la porte d'entrée des itinéraires freeride reste côté serveur (hauts piquets orange).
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
		local part = makePart(name, Vector3.new(0.5, height, 0.5), CFrame.new(w.x, gy + height / 2 - 0.3, w.z), color, Enum.Material.SmoothPlastic)
		part.Parent = model
	end
	if track.unmarked then
		-- itinéraire freeride : pas de piquets de bord de piste, seulement la porte d'entrée (deux hauts piquets orange)
		poleAt(0, -b.pisteHalfWidth, Color3.fromRGB(255, 120, 0), 14, "EntryL")
		poleAt(0, b.pisteHalfWidth, Color3.fromRGB(255, 120, 0), 14, "EntryR")
	end
	-- Piquets de bord de piste et de limite jouable : posés côté CLIENT par rayon autour du joueur (World/PoleClient, Shared/PoleKit),
	-- aucune pièce serveur, plafond de pièces par joueur (docs/PERF.md).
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
	SignBuilder.buildNets(prep, root)
	RockBuilder.build(prep, root)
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
