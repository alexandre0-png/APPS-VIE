--!strict
-- PoiBuilder : une scène par lieu à découvrir (Descent/ExplorationPois). Ces lieux donnaient un message et des pièces devant de la neige nue.
-- Scènes : Config/WorldLife.PoiScenes. `deck` plateforme d'observation, `camp` bivouac avec feu, `cabin` cabane, `summit` sommet balisé,
-- `rest` banc et panneau, `sign` panneau seul. Tout est orienté vers l'aval et calé sur la pente mesurée au point du lieu.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorldField = require(Shared:WaitForChild("WorldField")) :: any
local WorldLife = require(Config:WaitForChild("WorldLife")) :: any
local DecorSizes = require(Config:WaitForChild("DecorSizes")) :: any
local Exploration = require(ServerScriptService:WaitForChild("Descent"):WaitForChild("ExplorationPois")) :: any
local Locale = require(Config:WaitForChild("Locale")) :: any
local RockBuilder = require(script.Parent:WaitForChild("RockBuilder")) :: any
local SignBuilder = require(script.Parent:WaitForChild("SignBuilder")) :: any

local PoiBuilder = {}

local PLANK = Color3.fromRGB(128, 98, 70)
local BEAM = Color3.fromRGB(98, 72, 50)
local STONE = Color3.fromRGB(118, 114, 110)

type Site = { root: Instance, at: Vector3, down: Vector3, right: Vector3, height: (number, number) -> number }

local function part(site: Site, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, solid: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = solid
	p.CanQuery = solid
	p.CanTouch = false
	p.CastShadow = math.max(size.X, size.Y, size.Z) > 3
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Parent = site.root
	return p
end

-- Repère remplacé par un modèle du catalogue, posé au sol en `pos` (hauteur ajoutée), tourné vers `face`.
local function prop(site: Site, model: string, pos: Vector3, face: Vector3, solid: boolean): Part
	local s = DecorSizes[model]
	local size = Vector3.new(s[1], s[2], s[3])
	local base = CFrame.lookAt(pos, pos - face) -- la façade des modèles est leur +Z
	local p = part(site, model, size, base * CFrame.new(0, size.Y / 2, 0), BEAM, Enum.Material.Wood, solid)
	p:SetAttribute("ModelName", model)
	CollectionService:AddTag(p, "DecorPlaceholder")
	return p
end

local function ground(site: Site, right: number, down: number): Vector3
	local p = site.at + site.right * right + site.down * down
	return Vector3.new(p.X, site.height(p.X, p.Z), p.Z)
end

local function sign(site: Site, id: string, right: number, down: number, dy: number?)
	local pos = ground(site, right, down) + Vector3.new(0, dy or 0, 0)
	local key = "poi." .. id .. ".name"
	local text = Locale.Strings[key]
	local m = SignBuilder.make(site.root, "Sign_" .. id, pos, pos - site.down * 20, if text then text.fr else id, nil, PLANK, nil, key)
	-- écriteau de bois, comme ceux des sentiers (les panneaux de piste, eux, sont laqués)
	for _, p in ipairs(m:GetChildren()) do
		if p:IsA("BasePart") then
			p.MaterialVariant = ""
			p.Material = if p.Name == "Board" then Enum.Material.WoodPlanks else Enum.Material.Wood
			p.Color = if p.Name == "Board" then Color3.fromRGB(112, 80, 54) else BEAM
		end
	end
	CollectionService:AddTag(m, "LocalizedSign")
end

local scenes: { [string]: (Site, string) -> () } = {}

function scenes.deck(site: Site, id: string)
	local W, D, RAIL = 15, 11, 3.3
	local r, d = site.right, site.down
	-- plancher de niveau : le bord amont affleure la neige, le bord aval repose sur des poteaux
	local top = math.max(ground(site, -W / 2, -1).Y, ground(site, W / 2, -1).Y, ground(site, 0, -1).Y) + 0.3
	local mid = site.at + d * (D / 2 - 1)
	local cf = CFrame.fromMatrix(Vector3.new(mid.X, top, mid.Z), r, Vector3.yAxis)
	-- repère du plancher : +X vers la droite, -Z ou +Z vers l'aval selon le sens de `right`
	local s = if (cf:VectorToWorldSpace(Vector3.zAxis)):Dot(d) > 0 then 1 else -1
	part(site, "Plancher", Vector3.new(W, 0.5, D), cf * CFrame.new(0, -0.25, 0), PLANK, Enum.Material.WoodPlanks, true)
	for _, x in ipairs({ -W / 2 + 0.4, W / 2 - 0.4 }) do
		for _, z in ipairs({ -D / 2 + 0.4, D / 2 - 0.4 }) do
			local q = cf:PointToWorldSpace(Vector3.new(x, 0, z))
			local low = site.height(q.X, q.Z) - 1
			local high = top + RAIL
			part(site, "Poteau", Vector3.new(0.7, high - low, 0.7), CFrame.fromMatrix(Vector3.new(q.X, (high + low) / 2, q.Z), r, Vector3.yAxis), BEAM, Enum.Material.Wood, true)
		end
	end
	local front = s * (D / 2 - 0.4)
	for _, y in ipairs({ RAIL - 0.2, RAIL * 0.52 }) do
		part(site, "Lisse", Vector3.new(W, 0.4, 0.45), cf * CFrame.new(0, y, front), BEAM, Enum.Material.Wood, true)
		for _, x in ipairs({ -W / 2 + 0.4, W / 2 - 0.4 }) do
			part(site, "Lisse", Vector3.new(0.45, 0.4, D - 0.8), cf * CFrame.new(x, y, 0), BEAM, Enum.Material.Wood, true)
		end
	end
	part(site, "Montant", Vector3.new(0.5, RAIL, 0.5), cf * CFrame.new(0, RAIL / 2, front), BEAM, Enum.Material.Wood, true)
	-- neige restée sur la lisse et dans l'angle du plancher
	part(site, "Neige", Vector3.new(W - 1, 0.18, 0.55), cf * CFrame.new(0, RAIL + 0.08, front), Color3.fromRGB(240, 244, 250), Enum.Material.Snow, false)
	-- table d'orientation : socle de pierre, plateau d'ardoise incliné vers le visiteur
	part(site, "Socle", Vector3.new(1.5, 2.5, 1.5), cf * CFrame.new(3.4, 1.25, front - s * 1.7), STONE, Enum.Material.Cobblestone, true)
	part(site, "Table", Vector3.new(3.4, 0.22, 2.1), cf * CFrame.new(3.4, 2.7, front - s * 1.8) * CFrame.Angles(math.rad(-22) * -s, 0, 0), Color3.fromRGB(74, 80, 88), Enum.Material.Slate, false)
	local seat = mid - d * (D / 2 - 2.6) - r * 3
	prop(site, "Banc", Vector3.new(seat.X, top, seat.Z), d, false)
	sign(site, id, W / 2 + 4, -2)
end

function scenes.camp(site: Site, id: string)
	-- foyer : cercle de pierres, bûches croisées, flamme et lueur animées par le client (tag VipFire)
	local c = ground(site, 0, 5)
	for i = 0, 8 do
		local a = i * math.pi * 2 / 9
		local p = ground(site, math.cos(a) * 2.5, 5 + math.sin(a) * 2.5)
		part(site, "Pierre", Vector3.new(1.3, 1.1, 1), CFrame.new(p + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0.3 * math.sin(i * 5), a + i, 0.25 * math.cos(i * 3)), STONE, Enum.Material.Rock, false)
	end
	for i = 0, 2 do
		local log =
			part(site, "Buche", Vector3.new(3.4, 0.6, 0.6), CFrame.new(c + Vector3.new(0, 0.55, 0)) * CFrame.Angles(0, i * math.pi / 3, 0.18), Color3.fromRGB(58, 42, 32), Enum.Material.Wood, false)
		log.Shape = Enum.PartType.Cylinder
	end
	local ember = part(site, "Foyer", Vector3.new(2, 0.5, 2), CFrame.new(c + Vector3.new(0, 0.5, 0)), Color3.fromRGB(226, 96, 36), Enum.Material.Neon, false)
	CollectionService:AddTag(ember, "VipFire")
	for _, q in ipairs({ { -6, 3 }, { 6, 4 }, { -4, 10 } }) do
		prop(site, "Souche", ground(site, q[1], q[2]) - Vector3.new(0, 0.3, 0), site.down, true)
	end
	prop(site, "Buches", ground(site, 7, 10) - Vector3.new(0, 0.5, 0), -site.down, true)
	sign(site, id, -9, -1)
end

function scenes.cabin(site: Site, id: string)
	-- cabane tournée vers l'amont, sur un soubassement de pierre qui rattrape la pente
	local s = DecorSizes.Mazot_B
	local depth = s[3] / 2
	local center = ground(site, 0, 7 + depth)
	local top = ground(site, 0, 6).Y - 0.4
	local low = ground(site, 0, 7 + depth * 2).Y - 1.5
	local cf = CFrame.lookAt(Vector3.new(center.X, (top + low) / 2, center.Z), Vector3.new(center.X, (top + low) / 2, center.Z) + site.down)
	part(site, "Soubassement", Vector3.new(s[1] - 1, top - low, s[3] - 1), cf, STONE, Enum.Material.Cobblestone, true)
	prop(site, "Mazot_B", Vector3.new(center.X, top, center.Z), -site.down, true)
	prop(site, "Buches", ground(site, 12, 6) - Vector3.new(0, 0.4, 0), -site.down, true)
	sign(site, id, -11, 1)
end

function scenes.summit(site: Site, id: string)
	local p = ground(site, 0, 9)
	RockBuilder.place(site.root, "Rock_sommet", "Rocher_A", p.X, p.Z, 35, site.height)
	local q = ground(site, 9, 7)
	RockBuilder.place(site.root, "Rock_sommet2", "Rocher_C", q.X, q.Z, 120, site.height)
	part(site, "Mat", Vector3.new(0.35, 14, 0.35), CFrame.new(p + Vector3.new(0, 7, 0)), Color3.fromRGB(150, 154, 160), Enum.Material.Metal, false)
	local cloth = part(site, "Drapeau", Vector3.new(0.12, 3, 4.8), CFrame.new(p + Vector3.new(0, 12.2, 2.5)), Color3.fromRGB(196, 44, 40), Enum.Material.Fabric, false)
	CollectionService:AddTag(cloth, "Flag")
	local b = ground(site, -9, 3)
	prop(site, "Banc", b - Vector3.new(0, 0.15, 0), site.down, false)
	sign(site, id, 6, -2)
end

function scenes.rest(site: Site, id: string)
	prop(site, "Banc", ground(site, 0, 7) - Vector3.new(0, 0.15, 0), -site.down, false)
	sign(site, id, 6, 7)
end

function scenes.sign(site: Site, id: string)
	sign(site, id, 7, 2)
end

-- `field` : champ composite (MountainBuilder.entries). Retourne le nombre de scènes posées.
function PoiBuilder.build(parent: Instance, field: any): number
	local group = Instance.new("Folder")
	group.Name = "Pois"
	local function height(x: number, z: number): number
		return WorldField.heightAt(field, x, z) or 0
	end
	local count = 0
	for _, poi in ipairs(Exploration.List) do
		local def = WorldLife.PoiScenes[poi.id]
		if def then
			local x, z = poi.pos.X, poi.pos.Z
			local E = 7
			local g = Vector3.new(height(x - E, z) - height(x + E, z), 0, height(x, z - E) - height(x, z + E)) / (2 * E)
			-- sur le plat, la direction vient de la configuration (degrés, 0 = +Z)
			local down = if def.yaw or g.Magnitude < 0.05 then Vector3.new(math.sin(math.rad(def.yaw or 0)), 0, math.cos(math.rad(def.yaw or 0))) else g.Unit
			local model = Instance.new("Folder")
			model.Name = poi.id
			scenes[def.scene]({ root = model, at = Vector3.new(x, height(x, z), z), down = down, right = down:Cross(Vector3.yAxis).Unit, height = height }, poi.id)
			model.Parent = group
			count += 1
		end
	end
	group.Parent = parent
	return count
end

return PoiBuilder
