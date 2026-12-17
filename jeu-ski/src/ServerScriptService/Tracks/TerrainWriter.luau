--!strict
-- TerrainWriter : écrit un bloc de TerrainPlan dans le terrain Roblox (WriteVoxels). Partagé par TrackBuilder et VillageBuilder.
local Workspace = game:GetService("Workspace")

local TerrainPlan = require(script.Parent:WaitForChild("TerrainPlan")) :: any
local VOXEL = TerrainPlan.VOXEL

local MATERIALS: { [string]: Enum.Material } = {
	Air = Enum.Material.Air,
	Snow = Enum.Material.Snow,
	Rock = Enum.Material.Rock,
	Glacier = Enum.Material.Glacier,
	Slate = Enum.Material.Slate,
}

local TerrainWriter = {}

function TerrainWriter.writeChunk(chunk: any)
	local materials = chunk.materials
	for i = 1, chunk.nx do
		for j = 1, chunk.ny do
			for k = 1, chunk.nz do
				materials[i][j][k] = MATERIALS[materials[i][j][k]] :: any
			end
		end
	end
	local region =
		Region3.new(Vector3.new(chunk.vx * VOXEL, chunk.vy * VOXEL, chunk.vz * VOXEL), Vector3.new((chunk.vx + chunk.nx) * VOXEL, (chunk.vy + chunk.ny) * VOXEL, (chunk.vz + chunk.nz) * VOXEL))
	Workspace.Terrain:WriteVoxels(region, VOXEL, materials, chunk.occupancy)
	task.wait() -- ne pas bloquer le serveur
end

return TerrainWriter
