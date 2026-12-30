--!strict
--!native
--!optimize 2
-- TerrainPlan : calcule, bloc par bloc, les voxels (matériau + occupation) d'une piste. Module PUR (testé sous Lune).
-- `palette` (TerrainWriter.MATERIALS) : nom de matériau → Enum.Material, écrit directement dans les voxels (aucune seconde passe).
-- Sans palette (tests), les noms restent des textes.
local TerrainPlan = {}

TerrainPlan.VOXEL = 4 -- résolution du terrain Roblox (studs)
TerrainPlan.CHUNK = 32 -- voxels par côté d'un bloc d'écriture (128 studs)
TerrainPlan.MARGIN = 40 -- studs de terrain au-delà de la crête
TerrainPlan.EMPTY = -1e4 -- hauteur sentinelle : colonne sans terrain
-- Le moteur dessine (et rend solide) la surface UNE DEMI-CELLULE au-dessus de l'occupation écrite : mesuré sur un vrai serveur Roblox
-- (tools/reel/voxels.luau : écart de +2,00 studs à plat, +1,75 à +2,0 en pente jusqu'à 40°). L'occupation est donc écrite 2 studs plus bas.
TerrainPlan.SURFACE_LIFT = 2
TerrainPlan.DEPTH_BELOW = 24 -- épaisseur de roche sous le point le plus bas d'une colonne

export type Chunk = {
	vx: number, -- coin minimal en voxels
	vy: number,
	vz: number,
	nx: number,
	ny: number,
	nz: number,
	materials: { { { any } } }, -- [i][j][k] : Enum.Material si une palette est fournie, sinon "Air" | nom de matériau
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

-- Bruit de valeur lissé sur une grille TOURNÉE (cos, sin) au pas de `size` cellules.
local function valueNoise(ix: number, iz: number, size: number, cos: number, sin: number, seed: number): number
	local fx, fz = (ix * cos + iz * sin) / size + seed, (iz * cos - ix * sin) / size - seed
	local x0, z0 = math.floor(fx), math.floor(fz)
	local u, v = fx - x0, fz - z0
	u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
	local a, b = cellNoise(x0, z0), cellNoise(x0 + 1, z0)
	local c, d = cellNoise(x0, z0 + 1), cellNoise(x0 + 1, z0 + 1)
	return (a + (b - a) * u) * (1 - v) + (c + (d - c) * u) * v
end

-- Même tirage, par affleurements : deux échelles (24 et 10 studs) sur des grilles tournées de 33° et 70°, plus un grain par cellule. Une
-- seule grille alignée sur les axes dessinait des plaques en T à bords droits. Résultat étalé sur [0,1) pour garder la proportion de
-- roche voulue par la pente (tests/terrain_materials).
local function patchNoise(ix: number, iz: number): number
	local n = valueNoise(ix, iz, 6, 0.839, 0.545, 17) * 0.58 + valueNoise(ix, iz, 2.6, 0.342, 0.940, 61) * 0.3 + cellNoise(ix, iz) * 0.12
	return math.clamp((n - 0.5) * 1.75 + 0.5, 0, 0.9999)
end
TerrainPlan.patchNoise = patchNoise

-- Matériau de surface d'une colonne selon sa pente (degrés) : neige jusqu'à ~38°, roche qui perce la neige entre 38° et 52°
-- (probabilité croissante, tirage déterministe par cellule), roche franche au-delà, ardoise sur les parois > 62°.
-- « GroomA »/« GroomB » = piste damée (deux passes de dameuse alternées) ; la roche ne perce jamais une piste damée.
-- Sans `ctx` : règles historiques (bandes Snow/Glacier). Avec `ctx` = { rules = Config/Terrain.Shade, altitude, free, gx, gz } :
-- matériaux de la direction photoréaliste (damé = Limestone / Glacier) et, en terrain libre seulement (`free` >= rules.freeMin),
-- exposition au vent (la roche perce plus tôt face au vent, plus tard sous le vent), éboulis en basse altitude, glace vive en haute.
-- Retourne un nom de matériau : "Snow" | "Limestone" | "Glacier" | "Ice" | "Rock" | "Slate" | "Ground".
function TerrainPlan.shade(base: string, slopeDeg: number, ix: number, iz: number, ctx: any?): string
	local rules = if ctx then ctx.rules else nil
	local rockStart = if rules then rules.rockStart else 38
	local rockFull = if rules then rules.rockFull else 52
	local slateFrom = if rules then rules.slateFrom else 62
	if base == "GroomA" or base == "GroomB" then
		if slopeDeg < (if rules then rules.groomMaxSlope else 38) then
			if rules then
				return if base == "GroomA" then rules.groomA else rules.groomB
			end
			return if base == "GroomA" then "Snow" else "Glacier"
		end
		return "Rock" -- piste anormalement raide : ne devrait pas arriver (validé par TrackKit.MAX_SLOPE), sécurité visuelle
	end
	if base == "Mogul" then
		return "Snow"
	end
	if base == "Rock" then
		return if slopeDeg > slateFrom then "Slate" else "Rock"
	end
	local free = rules ~= nil and ctx.free ~= nil and ctx.free >= rules.freeMin
	if free then
		-- exposition : normale horizontale de la face (opposée au gradient) projetée sur la direction d'où vient le vent
		local gx, gz = ctx.gx or 0, ctx.gz or 0
		local g = math.sqrt(gx * gx + gz * gz)
		if g > 1e-6 then
			local a = math.rad(rules.windDeg)
			local exposure = (-gx * math.sin(a) - gz * math.cos(a)) / g -- +1 face au vent, -1 sous le vent
			local shift = exposure * rules.windShift
			rockStart = math.max(rules.minBare, rockStart - shift)
			rockFull = math.max(rockStart + 6, rockFull - shift)
		end
	end
	if slopeDeg >= rockFull then
		return if slopeDeg > slateFrom then "Slate" else "Rock"
	elseif slopeDeg > rockStart then
		local p = (slopeDeg - rockStart) / (rockFull - rockStart)
		if (if rules then patchNoise(ix, iz) else cellNoise(ix, iz)) < p then
			if free then
				local pick = cellNoise(ix + 7919, iz + 104729) -- second tirage indépendant : nature du sol nu
				local alt = ctx.altitude or 0
				if alt < rules.groundBelow and pick < rules.groundChance then
					return "Ground"
				elseif alt > rules.iceAbove and pick < rules.iceChance then
					return "Ice"
				end
			end
			return "Rock"
		end
		return "Snow"
	end
	return "Snow"
end

-- Cœur : parcourt l'étendue [vx0,vx1]×[vz0,vz1] par blocs et appelle `onChunk(chunk)` (peut yield). `heightFn(x,z)` → (hauteur, matériau
-- [, libre 0..1]). `rules` (Config/Terrain.Shade, facultatif) active les matériaux de la direction photoréaliste (voir `shade`).
function TerrainPlan.runField(
	vx0: number,
	vx1: number,
	vz0: number,
	vz1: number,
	heightFn: (number, number) -> (number, string, number?),
	onChunk: (Chunk) -> (),
	filter: ((number, number, number, number) -> boolean)?,
	rules: any?,
	palette: { [string]: any }?
): number
	-- traduction d'un nom de matériau (métatable de la palette : nom inconnu → neige et avertissement, voir TerrainWriter)
	local function material(name: string): any
		return if palette then palette[name] else name
	end
	local AIR, ROCK = material("Air"), material("Rock")
	local V, C, LIFT = TerrainPlan.VOXEL, TerrainPlan.CHUNK, TerrainPlan.SURFACE_LIFT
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
			local frees: { { number } } = {}
			local hMin, hMax = math.huge, -math.huge
			for i = 0, nx + 1 do
				heights[i] = {}
				mats[i] = {}
				frees[i] = {}
				for k = 0, nz + 1 do
					local inside = i >= 1 and i <= nx and k >= 1 and k <= nz
					local h, m, f = heightFn((cx + i - 0.5) * V, (cz + k - 0.5) * V)
					heights[i][k], mats[i][k], frees[i][k] = h, m, f or 0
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
			local surface: { { any } } = {}
			for i = 1, nx do
				surface[i] = {}
				for k = 1, nz do
					local h = heights[i][k]
					local hx0, hx1, hz0, hz1 = heights[i - 1][k], heights[i + 1][k], heights[i][k - 1], heights[i][k + 1]
					local slope, gx, gz = 0, 0, 0
					if hx0 > TerrainPlan.EMPTY and hx1 > TerrainPlan.EMPTY and hz0 > TerrainPlan.EMPTY and hz1 > TerrainPlan.EMPTY then
						gx, gz = (hx1 - hx0) / (2 * V), (hz1 - hz0) / (2 * V)
						slope = math.deg(math.atan(math.sqrt(gx * gx + gz * gz)))
					end
					local ctx = if rules then { rules = rules, altitude = h, free = frees[i][k], gx = gx, gz = gz } else nil
					surface[i][k] = if h > TerrainPlan.EMPTY then material(TerrainPlan.shade(mats[i][k], slope, cx + i, cz + k, ctx)) else ROCK
				end
			end
			local materials, occupancy = table.create(nx), table.create(nx)
			for i = 1, nx do
				local matI, occI, heightsI, surfaceI = table.create(ny), table.create(ny), heights[i], surface[i]
				materials[i], occupancy[i] = matI, occI
				for j = 1, ny do
					local matJ, occJ = table.create(nz), table.create(nz)
					matI[j], occI[j] = matJ, occJ
					local yBottom = (vy0 + j - 1) * V
					for k = 1, nz do
						local h = heightsI[k] - LIFT
						local occ = math.clamp((h - yBottom) / V, 0, 1)
						occJ[k] = occ
						matJ[k] = if occ <= 0 then AIR elseif h - yBottom < V * 2 then surfaceI[k] else ROCK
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
