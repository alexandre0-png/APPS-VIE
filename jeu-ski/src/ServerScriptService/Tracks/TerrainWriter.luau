--!strict
--!native
--!optimize 2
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
	Limestone = Enum.Material.Limestone, -- neige damée (Config/Terrain.Shade.groomA), variante Ski_Damee
	Ice = Enum.Material.Ice,
	Ground = Enum.Material.Ground,
}

-- Nom inconnu (faute dans Config/Terrain.Shade) : neige plutôt qu'un trou dans le terrain, un seul avertissement par nom.
setmetatable(MATERIALS :: any, {
	__index = function(self, name)
		warn("[TerrainWriter] matériau inconnu : " .. tostring(name) .. " (remplacé par Snow)")
		rawset(self, name, Enum.Material.Snow)
		return Enum.Material.Snow
	end,
})

local SLICE = 0.04 -- s de calcul et d'écriture entre deux pauses (aucun joueur ne joue encore : l'écran de chargement attend le terrain)
local sliceStart = 0

local TerrainWriter = {}
TerrainWriter.MATERIALS = MATERIALS -- palette passée à TerrainPlan.runField : les blocs arrivent ici déjà en Enum.Material

function TerrainWriter.writeChunk(chunk: any)
	local region =
		Region3.new(Vector3.new(chunk.vx * VOXEL, chunk.vy * VOXEL, chunk.vz * VOXEL), Vector3.new((chunk.vx + chunk.nx) * VOXEL, (chunk.vy + chunk.ny) * VOXEL, (chunk.vz + chunk.nz) * VOXEL))
	Workspace.Terrain:WriteVoxels(region, VOXEL, chunk.materials, chunk.occupancy)
	if os.clock() - sliceStart > SLICE then
		task.wait() -- ne pas bloquer le serveur
		sliceStart = os.clock()
	end
end

return TerrainWriter
