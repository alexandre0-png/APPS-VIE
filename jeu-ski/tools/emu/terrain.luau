--!nocheck
-- Émulateur Roblox : Terrain (voxels en colonnes, limites de WriteVoxels) et requêtes spatiales (Raycast contre terrain + boîtes).
local roblox = require("@lune/roblox")

return function(E)
	local Vector3, CFrame = roblox.Vector3, roblox.CFrame
	local IMPL, isInst = E.IMPL, E.isInst
	local Enum = E.Enum
	local function impl(cls)
		IMPL[cls] = IMPL[cls] or {}
		return IMPL[cls]
	end
	local function isA(inst, cls)
		return rawget(inst, "_ci").isA[cls] == true
	end

	local MAX_VOXELS = 4194304 -- plafond d'une région de WriteVoxels / ReadVoxels
	local TERRAIN_MATERIALS = {
		Air = true,
		Water = true,
		Grass = true,
		Slate = true,
		Concrete = true,
		Brick = true,
		Sand = true,
		WoodPlanks = true,
		Rock = true,
		Glacier = true,
		Snow = true,
		Sandstone = true,
		Mud = true,
		Basalt = true,
		Ground = true,
		CrackedLava = true,
		Asphalt = true,
		Cobblestone = true,
		Ice = true,
		LeafyGrass = true,
		Salt = true,
		Limestone = true,
		Pavement = true,
	}

	local matCache = {} -- EnumItem -> nom (validé une fois)

	local function colKey(ix: number, iz: number): number
		return (ix + 32768) * 65536 + (iz + 32768)
	end

	function E.newTerrainStore()
		return { top = {}, mat = {}, columns = 0, writes = 0, voxels = 0, minY = math.huge, maxY = -math.huge }
	end

	local function regionBounds(region)
		local c, s = region.CFrame.Position, region.Size
		return c - s / 2, c + s / 2
	end

	local T = impl("Terrain")
	function T.WriteVoxels(self, region, resolution, materials, occupancy)
		local w = rawget(self, "_peer").world
		if E.typeof(region) ~= "Region3" then
			error("invalid argument #1 to 'WriteVoxels' (Region3 expected, got " .. E.typeof(region) .. ")", 2)
		end
		if resolution ~= 4 then
			error("Resolution has to equal 4", 2)
		end
		local lo, hi = regionBounds(region)
		for _, v in { lo.X, lo.Y, lo.Z, hi.X, hi.Y, hi.Z } do
			if math.abs(v / 4 - math.round(v / 4)) > 1e-6 then
				error("Region has to be aligned to the grid (use Region3:ExpandToGrid)", 2)
			end
		end
		local nx, ny, nz = math.round((hi.X - lo.X) / 4), math.round((hi.Y - lo.Y) / 4), math.round((hi.Z - lo.Z) / 4)
		if nx * ny * nz > MAX_VOXELS then
			error("Region is too large", 2)
		end
		if nx <= 0 or ny <= 0 or nz <= 0 then
			error("Region cannot be empty", 2)
		end
		if type(materials) ~= "table" or type(occupancy) ~= "table" then
			error("Unable to cast value to Array (materials / occupancy)", 2)
		end
		if #materials ~= nx or #occupancy ~= nx then
			error(("Bad argument materials/occupancy : taille X %d/%d, région %d"):format(#materials, #occupancy, nx), 2)
		end
		local store = w.terrain
		local ix0, iy0, iz0 = math.round(lo.X / 4), math.round(lo.Y / 4), math.round(lo.Z / 4)
		for i = 1, nx do
			local mi, oi = materials[i], occupancy[i]
			if type(mi) ~= "table" or type(oi) ~= "table" or #mi ~= ny or #oi ~= ny then
				error(("Bad argument materials/occupancy : taille Y %s, région %d"):format(tostring(type(mi) == "table" and #mi), ny), 2)
			end
			for k = 1, nz do
				local topJ, topOcc, topMat = nil, 0, nil
				for j = ny, 1, -1 do
					local mrow, orow = mi[j], oi[j]
					if j == ny and (type(mrow) ~= "table" or #mrow ~= nz or #orow ~= nz) then
						error(("Bad argument materials/occupancy : taille Z %s, région %d"):format(tostring(type(mrow) == "table" and #mrow), nz), 2)
					end
					local m = mrow[k]
					local name = matCache[m]
					if name == nil then
						if E.enumTypeName(m) ~= "Material" then
							error(("Unable to cast value to Enum.Material (materials[%d][%d][%d] = %s)"):format(i, j, k, tostring(m)), 2)
						end
						name = m.Name
						if not TERRAIN_MATERIALS[name] then
							error(("Material %s is not a valid terrain material"):format(name), 2)
						end
						matCache[m] = name
					end
					local occ = orow[k]
					if type(occ) ~= "number" then
						error(("Unable to cast value to float (occupancy[%d][%d][%d])"):format(i, j, k), 2)
					end
					if name ~= "Air" and occ > 0 then
						topJ, topOcc, topMat = j, math.min(occ, 1), name
						break
					end
				end
				local key = colKey(ix0 + i - 1, iz0 + k - 1)
				if topJ then
					local y = (iy0 + topJ - 1 + topOcc) * 4
					if store.top[key] == nil then
						store.columns += 1
					end
					store.top[key] = y
					store.mat[key] = topMat
					store.minY, store.maxY = math.min(store.minY, y), math.max(store.maxY, y)
				end
			end
		end
		store.writes += 1
		store.voxels += nx * ny * nz
	end
	function T.ReadVoxels(self, region, resolution)
		local w = rawget(self, "_peer").world
		if resolution ~= 4 then
			error("Resolution has to equal 4", 2)
		end
		local lo, hi = regionBounds(region)
		local nx, ny, nz = math.round((hi.X - lo.X) / 4), math.round((hi.Y - lo.Y) / 4), math.round((hi.Z - lo.Z) / 4)
		if nx * ny * nz > MAX_VOXELS then
			error("Region is too large", 2)
		end
		local store = w.terrain
		local ix0, iy0, iz0 = math.round(lo.X / 4), math.round(lo.Y / 4), math.round(lo.Z / 4)
		local mats, occs = {}, {}
		for i = 1, nx do
			mats[i], occs[i] = {}, {}
			for j = 1, ny do
				mats[i][j], occs[i][j] = {}, {}
				local yb = (iy0 + j - 1) * 4
				for k = 1, nz do
					local key = colKey(ix0 + i - 1, iz0 + k - 1)
					local top = E.terrainVisible(self, ix0 + i - 1, iz0 + k - 1) and store.top[key]
					local occ = if top then math.clamp((top - yb) / 4, 0, 1) else 0
					occs[i][j][k] = occ
					mats[i][j][k] = if occ > 0 then Enum.Material[store.mat[key]] else Enum.Material.Air
				end
			end
		end
		mats.Size = Vector3.new(nx, ny, nz)
		occs.Size = Vector3.new(nx, ny, nz)
		return mats, occs
	end
	function T.SetMaterialColor(_, material, color)
		if E.enumTypeName(material) ~= "Material" then
			error("invalid argument #1 to 'SetMaterialColor' (Material expected)", 2)
		end
		if E.typeof(color) ~= "Color3" then
			error("invalid argument #2 to 'SetMaterialColor' (Color3 expected, got " .. E.typeof(color) .. ")", 2)
		end
		if not TERRAIN_MATERIALS[material.Name] or material.Name == "Air" then
			error(("SetMaterialColor : %s n'est pas un matériau de terrain coloriable"):format(material.Name), 2)
		end
	end
	function T.GetMaterialColor()
		return roblox.Color3.new(1, 1, 1)
	end
	function T.FillBlock(self, cf, size, material)
		local w = rawget(self, "_peer").world
		if E.typeof(cf) ~= "CFrame" or E.typeof(size) ~= "Vector3" or E.enumTypeName(material) ~= "Material" then
			error("FillBlock : (CFrame, Vector3, Material) attendus", 2)
		end
		local store = w.terrain
		local c = cf.Position
		for ix = math.floor((c.X - size.X / 2) / 4), math.floor((c.X + size.X / 2) / 4) do
			for iz = math.floor((c.Z - size.Z / 2) / 4), math.floor((c.Z + size.Z / 2) / 4) do
				local key = colKey(ix, iz)
				if material.Name == "Air" then
					if store.top[key] and store.top[key] <= c.Y + size.Y / 2 then
						store.top[key] = math.min(store.top[key], c.Y - size.Y / 2)
					end
				else
					if store.top[key] == nil then
						store.columns += 1
					end
					store.top[key] = math.max(store.top[key] or -math.huge, c.Y + size.Y / 2)
					store.mat[key] = material.Name
				end
			end
		end
	end
	-- calotte par colonne (approximation : la surface réelle du moteur est lissée entre voxels)
	function T.FillBall(self, center, radius, material)
		if E.typeof(center) ~= "Vector3" or type(radius) ~= "number" or E.enumTypeName(material) ~= "Material" then
			error("FillBall : (Vector3, number, Material) attendus", 2)
		end
		local store = rawget(self, "_peer").world.terrain
		for ix = math.floor((center.X - radius) / 4), math.floor((center.X + radius) / 4) do
			for iz = math.floor((center.Z - radius) / 4), math.floor((center.Z + radius) / 4) do
				local dx, dz = ix * 4 + 2 - center.X, iz * 4 + 2 - center.Z
				local h2 = radius * radius - dx * dx - dz * dz
				local key = colKey(ix, iz)
				if h2 > 0 and store.top[key] and center.Y + math.sqrt(h2) > store.top[key] then
					store.top[key] = center.Y + math.sqrt(h2)
					store.mat[key] = material.Name
				end
			end
		end
	end
	function T.Clear(self)
		rawget(self, "_peer").world.terrain = E.newTerrainStore()
	end
	function T.WorldToCell(_, p)
		return Vector3.new(math.floor(p.X / 4), math.floor(p.Y / 4), math.floor(p.Z / 4))
	end

	-- Le terrain est répliqué par le moteur (pas par instances) : côté client, seules les colonnes dans le rayon de streaming existent.
	function E.terrainVisible(terrainInst, ix: number, iz: number): boolean
		local peer = rawget(terrainInst, "_peer")
		if peer.kind == "server" or not peer.streaming then
			return true
		end
		local f = peer.focusPos
		if not f then
			return false
		end
		local dx, dz = ix * 4 + 2 - f.X, iz * 4 + 2 - f.Z
		local r = peer.streamRadius or 1024
		return dx * dx + dz * dz <= r * r
	end

	-- Player:RequestStreamAroundAsync charge chez le client les régions (pièces ET terrain) autour du point demandé
	-- (documentation Roblox, Player:RequestStreamAroundAsync) : le terrain y existe donc avant l'arrivée du personnage, pendant
	-- la durée de la demande (client.extraFocus, posé par l'émulation de la méthode), dans le même rayon que les pièces (256).
	local function nearRequestedArea(peer, x: number, z: number): boolean
		local extra = peer.client and peer.client.extraFocus
		if not extra or extra.untilT <= peer.world.now then
			return false
		end
		local dx, dz = x - extra.pos.X, z - extra.pos.Z
		return dx * dx + dz * dz <= 256 * 256
	end

	-- Hauteur de la surface du terrain en (x, z). Le terrain Roblox est une grille de voxels de 4 studs dont l'occupation (0..1)
	-- décrit une surface LISSE, pas des marches (documentation Roblox, « Terrain » : cellules de 4×4×4 studs, occupation
	-- partielle, surface lissée entre cellules voisines). Le jeu écrit une colonne par cellule avec occupation = hauteur
	-- fractionnaire au CENTRE de la colonne : la surface est donc rendue ici par interpolation bilinéaire entre les quatre
	-- centres de colonne voisins (au lieu de la hauteur de la colonne la plus proche, qui dressait des murs verticaux de
	-- plusieurs studs sur les talus à 60° : le rayon de sol du skieur, tiré 3 studs au-dessus des pieds, partait sous la
	-- surface et le skieur traversait le talus). Au bord du
	-- terrain (colonne voisine absente), la hauteur de la colonne la plus proche est conservée. Matériau : colonne la plus proche.
	-- Mesuré sur un vrai serveur (tools/reel/voxels.luau) : la surface est une demi-cellule AU-DESSUS de l'occupation écrite.
	local SURFACE_LIFT = 2
	local function terrainHeight(peer, x: number, z: number): (number?, string?)
		local store = peer.world.terrain
		local tops = store.top
		local ix, iz = math.floor(x / 4), math.floor(z / 4)
		local key = colKey(ix, iz)
		local top = tops[key]
		if top == nil then
			return nil
		end
		local fx, fz = x / 4 - 0.5, z / 4 - 0.5
		local jx, jz = math.floor(fx), math.floor(fz)
		local h00, h10 = tops[colKey(jx, jz)], tops[colKey(jx + 1, jz)]
		local h01, h11 = tops[colKey(jx, jz + 1)], tops[colKey(jx + 1, jz + 1)]
		if h00 and h10 and h01 and h11 then
			local u, v = fx - jx, fz - jz
			local a = h00 + (h10 - h00) * u
			top = a + (h01 + (h11 - h01) * u - a) * v
		end
		if peer.kind == "client" and peer.streaming then
			local f = peer.focusPos
			if not f then
				return nil
			end
			local dx, dz = x - f.X, z - f.Z
			local r = peer.streamRadius or 1024
			if dx * dx + dz * dz > r * r and not nearRequestedArea(peer, x, z) then
				return nil
			end
		end
		return top + SURFACE_LIFT, store.mat[key]
	end
	E.terrainHeight = terrainHeight

	-- Index spatial des pièces du Workspace (grille XZ de 64 studs).
	local CELL = 64
	local function cellKey(cx: number, cz: number): number
		return (cx + 4096) * 8192 + (cz + 4096)
	end
	function E.indexPart(peer, part)
		local grid = peer.partGrid
		local old = rawget(part, "_cells")
		if old then
			for _, key in old do
				local list = grid[key]
				if list then
					list[part] = nil
				end
			end
			rawset(part, "_cells", nil)
		end
		if peer.bigParts[part] then
			peer.bigParts[part] = nil
		end
		if not rawget(part, "_inWs") then
			return
		end
		local cf, size = E.partCF(part), E.partSize(part)
		local p = cf.Position
		local r = math.max(size.X, size.Y, size.Z) * 0.87
		if r > 300 then
			peer.bigParts[part] = true
			return
		end
		local cells = {}
		for cx = math.floor((p.X - r) / CELL), math.floor((p.X + r) / CELL) do
			for cz = math.floor((p.Z - r) / CELL), math.floor((p.Z + r) / CELL) do
				local key = cellKey(cx, cz)
				local list = grid[key]
				if not list then
					list = {}
					grid[key] = list
				end
				list[part] = true
				table.insert(cells, key)
			end
		end
		rawset(part, "_cells", cells)
	end

	local function filterSet(params)
		if not params then
			return nil, true
		end
		local list = params.FilterDescendantsInstances
		if type(list) ~= "table" then
			error("RaycastParams.FilterDescendantsInstances : tableau d'instances attendu", 3)
		end
		local set = {}
		for _, i in list do
			if not isInst(i) then
				error("Unable to cast value to Objects (FilterDescendantsInstances)", 3)
			end
			set[i] = true
		end
		local exclude = params.FilterType == Enum.RaycastFilterType.Exclude or tostring(params.FilterType) == "Enum.RaycastFilterType.Blacklist"
		return set, exclude
	end
	local function passes(inst, set, exclude: boolean): boolean
		if not set or next(set) == nil then
			return exclude
		end
		local cur = inst
		while cur do
			if set[cur] then
				return not exclude
			end
			cur = rawget(cur, "_par")
		end
		return exclude
	end

	local function rayBox(part, origin, dir, maxT: number): (number?, any)
		local cf, size = E.partCF(part), E.partSize(part)
		local o = cf:PointToObjectSpace(origin)
		local d = cf:VectorToObjectSpace(dir)
		local tmin, tmax = 0, maxT
		local axisN, sign = 0, 1
		local oo, dd, hh = { o.X, o.Y, o.Z }, { d.X, d.Y, d.Z }, { size.X / 2, size.Y / 2, size.Z / 2 }
		for a = 1, 3 do
			if math.abs(dd[a]) < 1e-9 then
				if oo[a] < -hh[a] or oo[a] > hh[a] then
					return nil
				end
			else
				local t1, t2 = (-hh[a] - oo[a]) / dd[a], (hh[a] - oo[a]) / dd[a]
				local s = -1
				if t1 > t2 then
					t1, t2 = t2, t1
					s = 1
				end
				if t1 > tmin then
					tmin, axisN, sign = t1, a, s
				end
				tmax = math.min(tmax, t2)
				if tmin > tmax then
					return nil
				end
			end
		end
		if axisN == 0 then
			return nil -- origine à l'intérieur : Roblox ne touche pas la pièce de l'intérieur
		end
		local n = if axisN == 1 then Vector3.new(sign, 0, 0) elseif axisN == 2 then Vector3.new(0, sign, 0) else Vector3.new(0, 0, sign)
		return tmin, cf:VectorToWorldSpace(n)
	end

	local function castResult(inst, pos, normal, material, distance)
		return table.freeze({ _emuType = "RaycastResult", Instance = inst, Position = pos, Normal = normal, Material = material, Distance = distance })
	end

	function E.raycast(peer, origin, direction, params)
		if E.typeof(origin) ~= "Vector3" then
			error("invalid argument #1 to 'Raycast' (Vector3 expected, got " .. E.typeof(origin) .. ")", 3)
		end
		if E.typeof(direction) ~= "Vector3" then
			error("invalid argument #2 to 'Raycast' (Vector3 expected, got " .. E.typeof(direction) .. ")", 3)
		end
		if params ~= nil and E.typeof(params) ~= "RaycastParams" then
			error("invalid argument #3 to 'Raycast' (RaycastParams expected, got " .. E.typeof(params) .. ")", 3)
		end
		local len = direction.Magnitude
		if len ~= len or origin.X ~= origin.X then
			peer.world:note("Raycast avec NaN")
			return nil
		end
		if len < 1e-6 then
			return nil
		end
		if len > 15000 then
			peer.world:note("Raycast de plus de 15 000 studs (refusé par le moteur)")
			return nil
		end
		peer.raycasts = (peer.raycasts or 0) + 1
		local dir = direction / len
		local set, exclude = filterSet(params)
		local best, bestInst, bestN, bestMat = len, nil, nil, nil
		-- pièces
		local seen = {}
		local grid = peer.partGrid
		local function consider(part)
			if seen[part] then
				return
			end
			seen[part] = true
			local pp = rawget(part, "_p")
			if pp.CanQuery == false then
				return
			end
			if params and params.RespectCanCollide and pp.CanCollide == false then
				return
			end
			if not passes(part, set, exclude) then
				return
			end
			local t, n = rayBox(part, origin, dir, best)
			if t and t < best then
				best, bestInst, bestN, bestMat = t, part, n, pp.Material or Enum.Material.Plastic
			end
		end
		local steps = math.max(1, math.ceil(len / (CELL / 2)))
		local lastKey = nil
		for s = 0, steps do
			local p = origin + dir * math.min(len, s * CELL / 2)
			local cx, cz = math.floor(p.X / CELL), math.floor(p.Z / CELL)
			local key = cellKey(cx, cz)
			if key ~= lastKey then
				lastKey = key
				for ax = -1, 1 do
					for az = -1, 1 do
						local list = grid[cellKey(cx + ax, cz + az)]
						if list then
							for part in list do
								consider(part)
							end
						end
					end
				end
			end
		end
		for part in peer.bigParts do
			consider(part)
		end
		-- terrain : marche le long du rayon puis dichotomie
		local terrainInst = peer.terrainInst
		if terrainInst and passes(terrainInst, set, exclude) then
			local step = 2
			local prevT = 0
			local t = 0
			while true do
				local p = origin + dir * t
				local h = terrainHeight(peer, p.X, p.Z)
				if h and p.Y <= h then
					if t == 0 then
						break -- origine sous la surface : pas de contact (comme une origine dans une pièce)
					end
					local lo, hi = prevT, t
					for _ = 1, 12 do
						local mid = (lo + hi) / 2
						local q = origin + dir * mid
						local hm = terrainHeight(peer, q.X, q.Z)
						if hm and q.Y <= hm then
							hi = mid
						else
							lo = mid
						end
					end
					if hi < best then
						local q = origin + dir * hi
						local hx0, hx1 = terrainHeight(peer, q.X - 4, q.Z) or q.Y, terrainHeight(peer, q.X + 4, q.Z) or q.Y
						local hz0, hz1 = terrainHeight(peer, q.X, q.Z - 4) or q.Y, terrainHeight(peer, q.X, q.Z + 4) or q.Y
						local n = Vector3.new(-(hx1 - hx0) / 8, 1, -(hz1 - hz0) / 8).Unit
						local _, mat = terrainHeight(peer, q.X, q.Z)
						best, bestInst, bestN, bestMat = hi, terrainInst, n, Enum.Material[mat or "Snow"]
					end
					break
				end
				if t >= best then
					break
				end
				prevT = t
				t = math.min(best, t + step) -- le bout du rayon est testé aussi : un segment de moins de 2 studs traversait le sol
			end
		end
		if not bestInst then
			return nil
		end
		return castResult(bestInst, origin + dir * best, bestN, bestMat, best)
	end

	local WR = impl("WorldRoot")
	function WR.Raycast(self, origin, direction, params)
		return E.raycast(rawget(self, "_peer"), origin, direction, params)
	end
	function WR.Spherecast(self, origin, radius, direction, params)
		if type(radius) ~= "number" then
			error("invalid argument #2 to 'Spherecast' (number expected)", 2)
		end
		if radius > 256 then
			error("Spherecast : rayon maximal 256", 2)
		end
		return E.raycast(rawget(self, "_peer"), origin, direction, params)
	end
	function WR.Blockcast(self, cf, size, direction, params)
		return E.raycast(rawget(self, "_peer"), cf.Position, direction, params)
	end
	function WR.BulkMoveTo(self, parts, cframes, mode)
		if type(parts) ~= "table" or type(cframes) ~= "table" then
			error("BulkMoveTo : deux tableaux attendus", 2)
		end
		if #parts ~= #cframes then
			error("BulkMoveTo : les deux tableaux doivent avoir la même taille", 2)
		end
		for i, p in parts do
			if not isInst(p) or not isA(p, "BasePart") then
				error("Unable to cast value to Objects (BulkMoveTo : BasePart attendu)", 2)
			end
			p.CFrame = cframes[i]
		end
	end
	local function partsInBox(self, center, half, params)
		local peer = rawget(self, "_peer")
		local set, exclude = nil, true
		if params then
			set, exclude = filterSet(params)
		end
		local out = {}
		local r = math.max(half.X, half.Z)
		local seen = {}
		local function consider(part)
			if seen[part] then
				return
			end
			seen[part] = true
			if not passes(part, set, exclude) then
				return
			end
			local p, s = E.partCF(part).Position, E.partSize(part)
			if math.abs(p.X - center.X) <= half.X + s.X / 2 and math.abs(p.Y - center.Y) <= half.Y + s.Y / 2 and math.abs(p.Z - center.Z) <= half.Z + s.Z / 2 then
				table.insert(out, part)
			end
		end
		for cx = math.floor((center.X - r) / CELL), math.floor((center.X + r) / CELL) do
			for cz = math.floor((center.Z - r) / CELL), math.floor((center.Z + r) / CELL) do
				local list = peer.partGrid[cellKey(cx, cz)]
				if list then
					for part in list do
						consider(part)
					end
				end
			end
		end
		for part in peer.bigParts do
			consider(part)
		end
		return out
	end
	function WR.GetPartBoundsInBox(self, cf, size, params)
		return partsInBox(self, cf.Position, size / 2, params)
	end
	function WR.GetPartBoundsInRadius(self, pos, radius, params)
		return partsInBox(self, pos, Vector3.new(radius, radius, radius), params)
	end
	function WR.GetPartsInPart(self, part, params)
		return partsInBox(self, E.partCF(part).Position, E.partSize(part) / 2, params)
	end
	local WS = impl("Workspace")
	function WS.GetServerTimeNow(self)
		local w = rawget(self, "_peer").world
		return w.epoch + w.now
	end
	function WS.GetRealPhysicsFPS()
		return 60
	end
	E.GET.DistributedGameTime = function(self)
		return rawget(self, "_peer").world.now, true
	end
	E.GET.Terrain = function(self)
		return rawget(self, "_peer").terrainInst, true
	end
	E.GET.CurrentCamera = function(self)
		return rawget(self, "_peer").camera, true
	end

	return E
end
