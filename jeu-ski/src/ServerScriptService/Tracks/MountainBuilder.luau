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
local TerrainPlan = require(script.Parent:WaitForChild("TerrainPlan")) :: any
local TerrainWriter = require(script.Parent:WaitForChild("TerrainWriter")) :: any

local MountainBuilder = {}

MountainBuilder.MaterialColors = {
	[Enum.Material.Snow] = Color3.fromRGB(238, 243, 249),
	[Enum.Material.Glacier] = Color3.fromRGB(226, 237, 247),
	[Enum.Material.Rock] = Color3.fromRGB(122, 119, 114),
	[Enum.Material.Slate] = Color3.fromRGB(88, 90, 96),
}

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
	-- Teintes du terrain (photoréalisme : neige blanc-bleuté froid, glace des bandes damées, roche grise, ardoise sombre).
	local terrain = game:GetService("Workspace").Terrain
	for material, color in pairs(MountainBuilder.MaterialColors) do
		terrain:SetMaterialColor(material, color)
	end
	local entries = MountainBuilder.entries(includeDev)
	local minX, maxX, minZ, maxZ = WorldField.bounds(entries)
	local vx0, vx1, vz0, vz1 = TerrainPlan.extentFromRect(minX, maxX, minZ, maxZ, 0)
	return TerrainPlan.runField(
		vx0,
		vx1,
		vz0,
		vz1,
		function(x, z)
			local h, m = WorldField.heightAt(entries, x, z)
			return h or TerrainPlan.EMPTY - 1, m or "Rock"
		end,
		TerrainWriter.writeChunk,
		function(x0, x1, z0, z1)
			return WorldField.intersects(entries, x0, x1, z0, z1)
		end
	)
end

return MountainBuilder
