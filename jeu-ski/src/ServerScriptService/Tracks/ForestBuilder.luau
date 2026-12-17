--!strict
-- ForestBuilder : instancie la forêt planifiée par ForestPlan (règles : altitude, pente, clairières, corridors dégagés).
-- Un Model Atomic par bloc (streaming), arbres de remplacement légers (tronc + 1-2 étages de houppier) ; bloc par bloc avec cession
-- du thread (task.wait) pour ne jamais bloquer le serveur. Les modèles Blender (Tree_*) se brancheront par `Model` (nom du catalogue)
-- côté client ; ici aucun ModelName n'est posé sur les parties (DecorSwap ne les parcourt donc pas : 3 500 arbres × modèle = trop de pièces).
-- NON TESTÉ DANS STUDIO.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local TrackKit = require(Shared:WaitForChild("TrackKit")) :: any
local WorldField = require(Shared:WaitForChild("WorldField")) :: any
local Village = require(Config:WaitForChild("Village")) :: any
local World = require(Config:WaitForChild("World")) :: any
local Lifts = require(Config:WaitForChild("Lifts")) :: any
local Tracks = require(Config:WaitForChild("Tracks")) :: any
local WorldLife = require(Config:WaitForChild("WorldLife")) :: any
local Plan = require(script.Parent:WaitForChild("ForestPlan")) :: any
local MountainBuilder = require(script.Parent:WaitForChild("MountainBuilder")) :: any

local ForestBuilder = {}

local function rgb(c: { number }, k: number): Color3
	return Color3.fromRGB(math.clamp(c[1] * k, 0, 255), math.clamp(c[2] * k, 0, 255), math.clamp(c[3] * k, 0, 255))
end

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?, collide: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = collide
	p.CanQuery = collide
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

local function buildTree(parent: Instance, t: any, sp: any)
	local h = t.height * t.scale
	local base = CFrame.new(t.x, t.y - 0.6, t.z) * CFrame.Angles(0, math.rad(t.yaw), 0) * CFrame.Angles(math.rad(t.tilt), math.rad(t.tiltYaw), 0)
	local shade = 0.9 + 0.2 * Plan.hash(math.floor(t.x), math.floor(t.z), 1, 21)
	local trunkColor, crownColor = rgb(sp.trunk, shade), rgb(sp.crown, shade)
	if sp.id == "dwarf_pine" then
		part(parent, "Crown", Vector3.new(h * 1.4, h * 0.7, h * 1.4), base * CFrame.new(0, h * 0.35, 0), crownColor, Enum.Material.Grass, Enum.PartType.Ball, false)
		return
	end
	local trunkH = h * (if sp.id == "larch" then 0.4 else 0.3)
	part(parent, "Trunk", Vector3.new(h * 0.07 + 0.6, trunkH, h * 0.07 + 0.6), base * CFrame.new(0, trunkH / 2, 0), trunkColor, Enum.Material.Wood, nil, true)
	if sp.id == "larch" then
		part(parent, "Crown", Vector3.new(h * 0.5, h * 0.62, h * 0.5), base * CFrame.new(0, trunkH + h * 0.3, 0), crownColor, Enum.Material.Grass, Enum.PartType.Ball, false)
	else
		-- épicéa : deux étages empilés, plus étroit au sommet
		part(parent, "TierLow", Vector3.new(h * 0.5, h * 0.42, h * 0.5), base * CFrame.new(0, trunkH + h * 0.18, 0) * CFrame.Angles(0, math.rad(45), 0), crownColor, Enum.Material.Grass, nil, false)
		part(parent, "TierTop", Vector3.new(h * 0.3, h * 0.4, h * 0.3), base * CFrame.new(0, trunkH + h * 0.5, 0) * CFrame.Angles(0, math.rad(20), 0), crownColor, Enum.Material.Grass, nil, false)
	end
end

local function buildCompanion(parent: Instance, t: any)
	local ox = (Plan.hash(math.floor(t.x), math.floor(t.z), 1, 31) - 0.5) * 7
	local oz = (Plan.hash(math.floor(t.x), math.floor(t.z), 1, 32) - 0.5) * 7
	local cf = CFrame.new(t.x + ox, t.y, t.z + oz) * CFrame.Angles(0, math.rad(t.yaw * 2 % 360), 0)
	if t.companion == "stump" then
		part(parent, "Stump", Vector3.new(2.4, 1.8, 2.4), cf * CFrame.new(0, 0.7, 0), Color3.fromRGB(88, 62, 42), Enum.Material.Wood, Enum.PartType.Cylinder, false)
	elseif t.companion == "rock" then
		local s = 2 + 3 * Plan.hash(math.floor(t.x), math.floor(t.z), 1, 33)
		part(parent, "Rock", Vector3.new(s * 1.3, s, s), cf * CFrame.new(0, s * 0.3, 0) * CFrame.Angles(math.rad(8), 0, math.rad(6)), Color3.fromRGB(104, 106, 112), Enum.Material.Slate, nil, true)
	else
		part(parent, "Deadwood", Vector3.new(7, 0.8, 0.8), cf * CFrame.new(0, 0.5, 0), Color3.fromRGB(96, 80, 66), Enum.Material.Wood, nil, false)
	end
end

-- Contexte du massif réel (pistes chargées, remontées ouvertes, village, plateaux).
function ForestBuilder.context(includeDev: boolean): (any, number, number, number, number)
	local entries = MountainBuilder.entries(includeDev)
	local tracks = {}
	for _, def in ipairs(Tracks.list(includeDev)) do
		if def.loadAtStart then
			local prep = TrackKit.prepare(def, 4)
			table.insert(tracks, { samples = prep.samples, half = def.bounds.playableHalfWidth })
		end
	end
	local lifts = {}
	for _, l in ipairs(Lifts.list(includeDev)) do
		if l.enabled then
			table.insert(lifts, { bottom = l.bottom, top = l.top, half = World.corridor.halfWidth })
		end
	end
	local v = Village
	local rects = { { x0 = v.center.x - v.halfSize.x, x1 = v.center.x + v.halfSize.x, z0 = v.center.z - v.halfSize.z, z1 = v.center.z + v.halfSize.z } }
	for _, p in ipairs(World.plains) do
		table.insert(rects, { x0 = p.cx - p.halfX, x1 = p.cx + p.halfX, z0 = p.cz - p.halfZ, z1 = p.cz + p.halfZ })
	end
	local world = {
		heightAt = function(x: number, z: number): number?
			return (WorldField.heightAt(entries, x, z))
		end,
		tracks = tracks,
		lifts = lifts,
		rects = rects,
	}
	local minX, maxX, minZ, maxZ = WorldField.bounds(entries)
	return Plan.context(world, WorldLife.Forest), minX, maxX, minZ, maxZ
end

-- Construit toute la forêt, bloc par bloc ; retourne le nombre d'arbres. `quality` (0..1) amincit uniformément.
function ForestBuilder.build(includeDev: boolean, quality: number?): number
	local P = WorldLife.Forest
	local old = Workspace:FindFirstChild("Forest")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "Forest"
	root.Parent = Workspace
	local ctx, minX, maxX, minZ, maxZ = ForestBuilder.context(includeDev)
	local speciesById = {}
	for _, sp in ipairs(P.species) do
		speciesById[sp.id] = sp
	end
	local total = 0
	local x = minX
	while x < maxX do
		local z = minZ
		while z < maxZ do
			if total < P.maxTrees then
				local trees = Plan.chunk(ctx, x, x + P.chunk, z, z + P.chunk, quality)
				if #trees > 0 then
					local model = Instance.new("Model")
					model.Name = ("Forest_%d_%d"):format(math.floor(x / P.chunk), math.floor(z / P.chunk))
					model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
					for _, t in ipairs(trees) do
						if total < P.maxTrees then
							local sp = speciesById[t.species]
							if sp then
								buildTree(model, t, sp)
								if t.companion then
									buildCompanion(model, t)
								end
								total += 1
							end
						end
					end
					model.Parent = root
					task.wait() -- ne jamais monopoliser le serveur
				end
			end
			z += P.chunk
		end
		x += P.chunk
	end
	root:SetAttribute("Trees", total)
	root:SetAttribute("Built", true)
	return total
end

return ForestBuilder
