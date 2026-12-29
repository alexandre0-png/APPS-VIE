--!strict
-- MountainBuilder : écrit LE terrain du massif en une passe à partir du champ composite (WorldField) : pistes, village, plateaux,
-- couloirs de remontée. Un seul écrivain de terrain : aucun générateur n'efface le travail d'un autre. NON TESTÉ DANS STUDIO.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local TrackKit = require(Shared:WaitForChild("TrackKit")) :: any
local VillageKit = require(Shared:WaitForChild("VillageKit")) :: any
local WorldField = require(Shared:WaitForChild("WorldField")) :: any
local LiftLogic = require(Shared:WaitForChild("LiftLogic")) :: any
local Tracks = require(Config:WaitForChild("Tracks")) :: any
local Lifts = require(Config:WaitForChild("Lifts")) :: any
local Village = require(Config:WaitForChild("Village")) :: any
local World = require(Config:WaitForChild("World")) :: any
local TerrainConfig = require(Config:WaitForChild("Terrain")) :: any
local TerrainPlan = require(script.Parent:WaitForChild("TerrainPlan")) :: any
local TerrainWriter = require(script.Parent:WaitForChild("TerrainWriter")) :: any

local MountainBuilder = {}

-- Teintes et variantes du terrain : Config/Terrain (source de vérité). Table par Enum.Material, construite une fois.
MountainBuilder.MaterialColors = {} :: { [Enum.Material]: Color3 }
for name, c in pairs(TerrainConfig.Colors) do
	local okM, material = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	if okM and material then
		MountainBuilder.MaterialColors[material] = Color3.fromRGB(c[1], c[2], c[3])
	end
end

-- Remplace l'aspect d'origine des matériaux du terrain par les MaterialVariant PBR du projet (MaterialService), s'ils existent.
-- Variante absente (place construite sans le projet Rojo, asset refusé) : le matériau d'origine reste, rien ne casse.
-- Retourne le nombre de variantes appliquées. NON TESTÉ DANS STUDIO.
function MountainBuilder.applyVariants(): number
	local MaterialService = game:GetService("MaterialService")
	local n = 0
	if TerrainConfig.UseVariants == false then
		return 0 -- coupe-circuit (textures refusées en jeu publié : aplat sans texture)
	end
	local wanted = table.clone(TerrainConfig.Variants)
	for name, variant in pairs(TerrainConfig.PartVariants or {}) do
		wanted[name] = variant
	end
	for name, variant in pairs(wanted) do
		local ok = pcall(function()
			local material = (Enum.Material :: any)[name]
			if MaterialService:GetMaterialVariant(material, variant) then
				MaterialService:SetBaseMaterialOverride(material, variant)
				n += 1
			end
		end)
		if not ok then
			warn(("[Terrain] variante %s (%s) non appliquée"):format(tostring(variant), tostring(name)))
		end
	end
	return n
end

-- Entrées du champ composite pour les contenus autorisés.
function MountainBuilder.entries(includeDev: boolean): { any }
	local entries = {}
	for _, def in ipairs(Tracks.list(includeDev)) do
		if def.loadAtStart then
			table.insert(entries, WorldField.trackEntry(TrackKit, TrackKit.prepare(def, 4)))
		end
	end
	table.insert(entries, WorldField.villageEntry(VillageKit, Village))
	for _, plain in ipairs(World.plains) do
		table.insert(entries, WorldField.plainEntry(plain))
	end
	for _, lift in ipairs(Lifts.list(includeDev)) do
		if lift.enabled then
			table.insert(entries, WorldField.corridorEntry(lift, World.corridor.halfWidth, LiftLogic.groundClearance(lift, World.corridor.clearance)))
		end
	end
	-- Sentiers en dernier : à la même couche que les couloirs de remontée, le dernier appliqué domine (le sentier reste praticable).
	for _, path in ipairs(World.paths) do
		table.insert(entries, WorldField.pathEntry(path))
	end
	return entries
end

-- Écrit tout le terrain ; retourne le nombre de blocs.
function MountainBuilder.buildTerrain(includeDev: boolean): number
	-- Teintes du terrain (photoréalisme : neige blanc froid, damé, glace, roche sombre, schiste, éboulis) puis variantes PBR.
	local terrain = game:GetService("Workspace").Terrain
	for material, color in pairs(MountainBuilder.MaterialColors) do
		terrain:SetMaterialColor(material, color)
	end
	game:GetService("Workspace"):SetAttribute("TerrainVariants", MountainBuilder.applyVariants())
	local entries = MountainBuilder.entries(includeDev)
	local minX, maxX, minZ, maxZ = WorldField.bounds(entries)
	local vx0, vx1, vz0, vz1 = TerrainPlan.extentFromRect(minX, maxX, minZ, maxZ, 0)
	return TerrainPlan.runField(
		vx0,
		vx1,
		vz0,
		vz1,
		function(x, z)
			local h, m, free = WorldField.heightAt(entries, x, z)
			return h or TerrainPlan.EMPTY - 1, m or "Rock", free
		end,
		TerrainWriter.writeChunk,
		function(x0, x1, z0, z1)
			return WorldField.intersects(entries, x0, x1, z0, z1)
		end,
		TerrainConfig.Shade,
		TerrainWriter.MATERIALS
	)
end

return MountainBuilder
