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

-- Bruit de cellule déterministe [0,1) (ruptures de pente irrégulières, identiques à chaque génération).
local function cellNoise(ix: number, iz: number): number
	local n = (ix * 374761393 + iz * 668265263) % 4294967296
	n = bit32.bxor(n, bit32.rshift(n, 13))
	n = (n * 1274126177) % 4294967296
	n = bit32.bxor(n, bit32.rshift(n, 16))
	return n / 4294967295
end

-- Matériau de surface d'une colonne selon sa pente (degrés) : neige jusqu'à ~38°, roche qui perce la neige entre 38° et 52°
-- (probabilité croissante, tirage déterministe par cellule), roche franche au-delà, ardoise sur les parois > 62°.
-- « GroomA »/« GroomB » = piste damée (bandes alternées Snow/Glacier) ; la roche ne perce jamais une piste damée.
-- Retourne un nom de matériau : "Snow" | "Glacier" | "Rock" | "Slate".
function TerrainPlan.shade(base: string, slopeDeg: number, ix: number, iz: number): string
	if base == "GroomA" or base == "GroomB" then
		if slopeDeg < 38 then
			return if base == "GroomA" then "Snow" else "Glacier"
		end
		return "Rock" -- piste anormalement raide : ne devrait pas arriver (validé par TrackKit.MAX_SLOPE), sécurité visuelle
	end
	if base == "Rock" then
		return if slopeDeg > 62 then "Slate" else "Rock"
	end
	if slopeDeg >= 52 then
		return if slopeDeg > 62 then "Slate" else "Rock"
	elseif slopeDeg > 38 then
		local p = (slopeDeg - 38) / 14
		return if cellNoise(ix, iz) < p then "Rock" else "Snow"
	end
	return "Snow"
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
			-- hauteurs du bloc + une colonne de bordure (pentes aux limites du bloc, sans discontinuité entre blocs)
			local heights: { { number } } = {}
			local mats: { { string } } = {}
			local hMin, hMax = math.huge, -math.huge
			for i = 0, nx + 1 do
				heights[i] = {}
				mats[i] = {}
				for k = 0, nz + 1 do
					local inside = i >= 1 and i <= nx and k >= 1 and k <= nz
					local h, m = heightFn((cx + i - 0.5) * V, (cz + k - 0.5) * V)
					heights[i][k], mats[i][k] = h, m
					if inside and h > TerrainPlan.EMPTY then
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
			-- matériau de surface par colonne (pente par différences centrées sur le pas du voxel)
			local surface: { { string } } = {}
			for i = 1, nx do
				surface[i] = {}
				for k = 1, nz do
					local h = heights[i][k]
					local hx0, hx1, hz0, hz1 = heights[i - 1][k], heights[i + 1][k], heights[i][k - 1], heights[i][k + 1]
					local slope = 0
					if hx0 > TerrainPlan.EMPTY and hx1 > TerrainPlan.EMPTY and hz0 > TerrainPlan.EMPTY and hz1 > TerrainPlan.EMPTY then
						local gx, gz = (hx1 - hx0) / (2 * V), (hz1 - hz0) / (2 * V)
						slope = math.deg(math.atan(math.sqrt(gx * gx + gz * gz)))
					end
					surface[i][k] = if h > TerrainPlan.EMPTY then TerrainPlan.shade(mats[i][k], slope, cx + i, cz + k) else mats[i][k]
				end
			end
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
						materials[i][j][k] = if occ <= 0 then "Air" elseif h - yBottom < V * 2 then surface[i][k] else "Rock"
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
