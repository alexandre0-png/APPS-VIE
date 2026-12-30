--!strict
-- LandmarkBuilder : repères du monde hors village (Config/WorldLife.Landmarks, .Garden) : refuge d'altitude du sommet, bonshommes de neige
-- du « jardin des neiges ». Repères procéduraux remplaçables par modèle (ModelName + tag DecorPlaceholder, DecorSwap). NON TESTÉ DANS STUDIO.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local TrackKit = require(Shared:WaitForChild("TrackKit")) :: any
local Tracks = require(Config:WaitForChild("Tracks")) :: any
local WorldLife = require(Config:WaitForChild("WorldLife")) :: any

local World = require(Config:WaitForChild("World")) :: any
local WorldField = require(Shared:WaitForChild("WorldField")) :: any
local RockBuilder = require(script.Parent:WaitForChild("RockBuilder")) :: any

local LandmarkBuilder = {}

local function part(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, parent: Instance, collide: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = collide
	p.CanQuery = collide
	p.CanTouch = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Parent = parent
	return p
end

local function refuge(def: any, parent: Instance)
	local size = Vector3.new(def.size[1], def.size[2], def.size[3])
	local cf = CFrame.new(def.x, def.y + size.Y / 2, def.z) * CFrame.Angles(0, math.rad(def.yaw), 0)
	local model = Instance.new("Model")
	model.Name = def.id
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local body = part("Body", size, cf, Color3.fromRGB(140, 104, 72), Enum.Material.Wood, model, true)
	part("Roof", Vector3.new(size.X + 3, 3, size.Z + 3), cf * CFrame.new(0, size.Y / 2 + 1.5, 0), Color3.fromRGB(235, 240, 245), Enum.Material.Snow, model, true)
	part("Terrace", Vector3.new(size.X, 0.6, 10), cf * CFrame.new(0, -size.Y / 2 + 0.3, size.Z / 2 + 5), Color3.fromRGB(110, 84, 60), Enum.Material.WoodPlanks, model, true)
	local door = part("Door", Vector3.new(6, 9, 0.5), cf * CFrame.new(0, -size.Y / 2 + 4.5, size.Z / 2 + 0.2), Color3.fromRGB(78, 52, 34), Enum.Material.Wood, model, false)
	door:SetAttribute("PlaceholderBuilding", true) -- pièce de façade : détruite quand le modèle est posé (DecorSwap)
	for i = 1, def.windows do
		local x = size.X * (i / (def.windows + 1) - 0.5)
		if math.abs(x) > 5 then
			local w = part("Window", Vector3.new(4, 5, 0.4), cf * CFrame.new(x, 2, size.Z / 2 + 0.2), Color3.fromRGB(70, 90, 112), Enum.Material.Glass, model, false)
			w:SetAttribute("PlaceholderBuilding", true)
			CollectionService:AddTag(w, "NightWindow")
		end
	end
	if def.lamp then
		local lamp = part("Lamp", Vector3.new(1.4, 12, 1.4), cf * CFrame.new(size.X / 2 + 4, -size.Y / 2 + 6, size.Z / 2 + 4), Color3.fromRGB(50, 50, 55), Enum.Material.Metal, model, false)
		local light = Instance.new("PointLight")
		light.Range = 40
		light.Brightness = 1.6
		light.Color = Color3.fromRGB(255, 214, 150)
		light.Enabled = false
		light.Parent = lamp
		CollectionService:AddTag(lamp, "NightLamp")
	end
	model.PrimaryPart = body
	model:SetAttribute("ModelName", def.model)
	model:SetAttribute("DisplayName", def.name)
	CollectionService:AddTag(model, "DecorPlaceholder")
	model.Parent = parent
end

-- Lac gelé : une plaque de glace sous le niveau de la neige ; la cuvette (WorldField.lakeAt) la découvre, la rive naît de leur intersection.
-- Rochers et bancs de rive : Config/WorldLife.Lake.
local function lake(plain: any, field: any, parent: Instance)
	local l = plain.lake
	local group = Instance.new("Folder")
	group.Name = plain.id
	local ice = part(
		"Glace",
		Vector3.new(math.min(l.rx * 2.4, plain.halfX * 2 - 6), 1, math.min(l.rz * 2.5, plain.halfZ * 2 - 6)),
		CFrame.new(plain.cx, plain.y - l.ice - 0.5, plain.cz),
		Color3.fromRGB(176, 208, 228),
		Enum.Material.Ice,
		group,
		true
	)
	ice.Reflectance = 0.22 -- reflet du ciel, comme la patinoire
	ice.CastShadow = false
	local function heightAt(x: number, z: number): number
		return WorldField.heightAt(field, x, z) or plain.y
	end
	for i, r in ipairs(WorldLife.Lake.rocks) do
		RockBuilder.place(group, "Rock_" .. i, r.model, plain.cx + r.dx, plain.cz + r.dz, r.yaw, heightAt)
	end
	local bench = WorldLife.Props.bench
	for i, b in ipairs(WorldLife.Lake.benches) do
		local sz = Vector3.new(bench.size[1], bench.size[2], bench.size[3])
		local x, z = plain.cx + b.dx, plain.cz + b.dz
		local seat = part("Bench_" .. i, sz, CFrame.new(x, heightAt(x, z) - 0.15 + sz.Y / 2, z) * CFrame.Angles(0, math.rad(b.yaw), 0), Color3.fromRGB(110, 84, 60), Enum.Material.Wood, group, false)
		seat:SetAttribute("ModelName", bench.model)
		CollectionService:AddTag(seat, "DecorPlaceholder")
	end
	group.Parent = parent
end

function LandmarkBuilder.build(): Folder
	local old = Workspace:FindFirstChild("Landmarks")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "Landmarks"
	for _, def in ipairs(WorldLife.Landmarks) do
		refuge(def, root)
	end
	local field = (require(script.Parent:WaitForChild("MountainBuilder")) :: any).entries(false)
	for _, plain in ipairs(World.plains) do
		if plain.lake then
			lake(plain, field, root)
		end
	end
	(require(script.Parent:WaitForChild("PoiBuilder")) :: any).build(root, field)
	-- Jardin des neiges : bonshommes de neige au bord de la piste d'initiation
	local g = WorldLife.Garden
	local track = Tracks.get(g.track)
	if track then
		local prep = TrackKit.prepare(track, 4)
		local snow = WorldLife.Props.snowman
		for i, sm in ipairs(g.snowmen) do
			local w = TrackKit.worldPoint(prep, sm.s, sm.lateral)
			local gy = TrackKit.heightAt(prep, w.x, w.z)
			local p = TrackKit.pointAt(prep, sm.s)
			local sz = Vector3.new(snow.size[1], snow.size[2], snow.size[3])
			-- le bonhomme regarde la piste
			local toward = Vector3.new(w.x - p.x, 0, w.z - p.z)
			local c = part(
				"Snowman_" .. i,
				sz,
				CFrame.lookAt(Vector3.new(w.x, gy + sz.Y / 2, w.z), Vector3.new(w.x, gy + sz.Y / 2, w.z) - toward),
				Color3.fromRGB(245, 247, 250),
				Enum.Material.Snow,
				root,
				false
			)
			c.CanQuery = false
			c:SetAttribute("ModelName", snow.model)
			CollectionService:AddTag(c, "DecorPlaceholder")
		end
	end
	root:SetAttribute("Built", true)
	root.Parent = Workspace
	return root
end

return LandmarkBuilder
