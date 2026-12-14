--!strict
-- TerrainPlan : calcule, bloc par bloc, les voxels (matériau + occupation) d'une piste. Module PUR (testé sous Lune).
-- Le TrackBuilder convertit les noms de matériaux en Enum.Material et appelle Terrain:WriteVoxels.
local TerrainPlan = {}

TerrainPlan.VOXEL = 4 -- résolution du terrain Roblox (studs)
TerrainPlan.CHUNK = 32 -- voxels par côté d'un bloc d'écriture (128 studs)
TerrainPlan.MARGIN = 40 -- studs de terrain au-delà de la crête
TerrainPlan.EMPTY = -1e4 -- hauteur sentinelle : colonne sans terrain
TerrainPlan.DEPTH_BELOW = 24 -- épaisseur de roche sous le point le plus bas d'une colonne

export type Chunk = {
	vx: number, -- coin minimal en voxels
	vy: number,
	vz: number,
	nx: number,
	ny: number,
	nz: number,
	materials: { { { string } } }, -- [i][j][k] : "Air" | nom de matériau
	occupancy: { { { number } } }, -- [i][j][k] : 0..1
}

-- Étendue (en voxels) du terrain à écrire : [vx0, vx1] × [vz0, vz1].
function TerrainPlan.extent(prep: any): (number, number, number, number)
	local b = prep.track.bounds
	local pad = b.playableHalfWidth + b.ridgeRamp + TerrainPlan.MARGIN
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, sm in ipairs(prep.samples) do
		minX, maxX = math.min(minX, sm.x), math.max(maxX, sm.x)
		minZ, maxZ = math.min(minZ, sm.z), math.max(maxZ, sm.z)
	end
	local v = TerrainPlan.VOXEL
	return math.floor((minX - pad) / v), math.ceil((maxX + pad) / v), math.floor((minZ - pad) / v), math.ceil((maxZ + pad) / v)
end

-- Étendue en voxels d'un rectangle monde (studs) élargi de `pad`.
function TerrainPlan.extentFromRect(minX: number, maxX: number, minZ: number, maxZ: number, pad: number): (number, number, number, number)
	local v = TerrainPlan.VOXEL
	return math.floor((minX - pad) / v), math.ceil((maxX + pad) / v), math.floor((minZ - pad) / v), math.ceil((maxZ + pad) / v)
end

-- Cœur : parcourt l'étendue [vx0,vx1]×[vz0,vz1] par blocs et appelle `onChunk(chunk)` (peut yield). `heightFn(x,z)` → (hauteur, matériau).
function TerrainPlan.runField(
	vx0: number,
	vx1: number,
	vz0: number,
	vz1: number,
	heightFn: (number, number) -> (number, string),
	onChunk: (Chunk) -> (),
	filter: ((number, number, number, number) -> boolean)?
): number
	local V, C = TerrainPlan.VOXEL, TerrainPlan.CHUNK
	local count = 0
	for cx = vx0, vx1, C do
		for cz = vz0, vz1, C do
			local nx = math.min(C, vx1 - cx + 1)
			local nz = math.min(C, vz1 - cz + 1)
			if filter and not filter(cx * V, (cx + nx) * V, cz * V, (cz + nz) * V) then
				continue -- bloc hors de toute emprise (monde composite)
			end
			local heights: { { number } } = {}
			local mats: { { string } } = {}
			local hMin, hMax = math.huge, -math.huge
			for i = 1, nx do
				heights[i], mats[i] = {}, {}
				for k = 1, nz do
					local h, m = heightFn((cx + i - 0.5) * V, (cz + k - 0.5) * V)
					heights[i][k], mats[i][k] = h, m
					if h > TerrainPlan.EMPTY then
						hMin, hMax = math.min(hMin, h), math.max(hMax, h)
					end
				end
			end
			if hMin == math.huge then
				continue -- bloc entièrement vide
			end
			local vy0 = math.floor((hMin - TerrainPlan.DEPTH_BELOW) / V)
			local vy1 = math.ceil(hMax / V)
			local ny = vy1 - vy0 + 1
			local materials, occupancy = {}, {}
			for i = 1, nx do
				materials[i], occupancy[i] = {}, {}
				for j = 1, ny do
					materials[i][j], occupancy[i][j] = {}, {}
					local yBottom = (vy0 + j - 1) * V
					for k = 1, nz do
						local h = heights[i][k]
						local occ = math.clamp((h - yBottom) / V, 0, 1)
						occupancy[i][j][k] = occ
						materials[i][j][k] = if occ <= 0 then "Air" elseif h - yBottom < V * 2 then mats[i][k] else "Rock"
					end
				end
			end
			count += 1
			onChunk({
				vx = cx,
				vy = vy0,
				vz = cz,
				nx = nx,
				ny = ny,
				nz = nz,
				materials = materials,
				occupancy = occupancy,
			})
		end
	end
	return count
end

-- Terrain d'une piste (TrackKit.heightAt).
function TerrainPlan.run(prep: any, TrackKit: any, onChunk: (Chunk) -> ()): number
	local vx0, vx1, vz0, vz1 = TerrainPlan.extent(prep)
	return TerrainPlan.runField(vx0, vx1, vz0, vz1, function(x, z)
		return TrackKit.heightAt(prep, x, z)
	end, onChunk)
end

return TerrainPlan
