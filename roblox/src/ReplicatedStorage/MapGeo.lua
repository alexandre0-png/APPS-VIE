-- ModuleScript : ReplicatedStorage/Shared/MapGeo
-- REFONTE (lot 2) : géométrie PURE de la carte 700 x 500 (Config.Map2 et Config.TERR), testée hors de Roblox. Source unique pour Builder, Scenery,
-- Placement et les tests : bases orientées vers la place (spawn devant), territoires, chemins, eau (lacs, rivières en polylignes,
-- fontaine, douve), murs invisibles de la rivière du Nord coupés aux ponts, hauteur du sol (plateau du château, collines), accessibilité d'un point.
-- Nord = -Z, Est = +X. Aucun service Roblox ; pas de math.atan2. Utilisation : require(MapGeo).new(Config).
local MapGeo = {}

local function dist(ax, az, bx, bz)
	return math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
end
MapGeo.dist = dist

local function distToSegment(px, pz, ax, az, bx, bz)
	local dx, dz = bx - ax, bz - az
	local len2 = dx * dx + dz * dz
	local t = len2 > 0 and math.max(0, math.min(1, ((px - ax) * dx + (pz - az) * dz) / len2)) or 0
	return dist(px, pz, ax + dx * t, az + dz * t)
end
MapGeo.distToSegment = distToSegment

-- Distance d'un point à une polyligne { {x, z}, ... }.
function MapGeo.distToPoly(px, pz, pts)
	local best = math.huge
	for k = 1, #pts - 1 do
		best = math.min(best, distToSegment(px, pz, pts[k][1], pts[k][2], pts[k + 1][1], pts[k + 1][2]))
	end
	return best
end

function MapGeo.polyLength(pts)
	local total = 0
	for k = 1, #pts - 1 do
		total = total + dist(pts[k][1], pts[k][2], pts[k + 1][1], pts[k + 1][2])
	end
	return total
end

local function cross(ax, az, bx, bz)
	return ax * bz - az * bx
end

-- Les segments [A, B] et [C, D] se coupent-ils (contact compris) ? Deux segments parallèles ne se coupent pas (un mur ne se longe pas « à travers »).
function MapGeo.segmentsCross(ax, az, bx, bz, cx, cz, dx, dz)
	local rx, rz = bx - ax, bz - az
	local sx, sz = dx - cx, dz - cz
	local den = cross(rx, rz, sx, sz)
	if math.abs(den) < 1e-12 then
		return false
	end
	local t = cross(cx - ax, cz - az, sx, sz) / den
	local u = cross(cx - ax, cz - az, rx, rz) / den
	return t >= -1e-9 and t <= 1 + 1e-9 and u >= -1e-9 and u <= 1 + 1e-9
end

-- VAGUE 1 : hauteur mondiale relevée au-dessus du sol local. Retourne (y corrigé, décalage) : y si y >= sol + clear, sinon sol + clear.
-- Sert au contrôle serveur des étiquettes, drapeaux et panneaux (voyages rapides, arène) : jamais sous le sol. Entrées invalides : (y, 0).
function MapGeo.raiseAbove(y, ground, clear)
	if type(y) ~= "number" or type(ground) ~= "number" or y ~= y or ground ~= ground then
		return y, 0
	end
	local need = ground + (type(clear) == "number" and clear or 1)
	if y < need then
		return need, need - y
	end
	return y, 0
end

-- Colline en calotte sphérique (rayon au sol r, hauteur h) : rayon de la sphère et hauteur de son centre (sous le sol).
function MapGeo.hillSphere(hill)
	local R = (hill.r * hill.r + hill.h * hill.h) / (2 * hill.h)
	return R, hill.h - R
end

local cache = setmetatable({}, { __mode = "k" })

MapGeo.PATH_CLEAR = 5 -- REFONTE V3 (cahier des références §5) : dégagement minimal entre le bord d'un chemin et un décor

function MapGeo.new(Config, fresh)
	if cache[Config] and not fresh then
		return cache[Config]
	end
	local M = Config.Map2
	local G = { M = M, pathClear = MapGeo.PATH_CLEAR }
	cache[Config] = G
	local B = M.bounds

	function G.inBounds(x, z, margin)
		margin = margin or 0
		return x >= B.x0 + margin and x <= B.x1 - margin and z >= B.z0 + margin and z <= B.z1 - margin
	end

	---------------------------------------------------------------- Bases : façade (-Z local) tournée vers la place, spawn devant
	G.bases = {}
	for i, b in ipairs(M.bases) do
		local d = dist(b.x, b.z, M.plaza.x, M.plaza.z)
		local fx, fz = (M.plaza.x - b.x) / d, (M.plaza.z - b.z) / d
		G.bases[i] = { i = i, x = b.x, z = b.z, fx = fx, fz = fz, half = M.baseSizeMax / 2, spawn = { x = b.x + fx * M.spawnForward, z = b.z + fz * M.spawnForward } }
	end
	-- Coordonnées locales d'un point dans la base i : (avant = vers la place, côté = à droite).
	function G.baseLocal(i, x, z)
		local b = G.bases[i]
		local rx, rz = x - b.x, z - b.z
		return rx * b.fx + rz * b.fz, rx * -b.fz + rz * b.fx
	end
	-- Distance d'un point au carré de la base i (demi-côté `half`, par défaut l'emprise maximale) ; 0 dedans.
	function G.distToBase(i, x, z, half)
		local a, s = G.baseLocal(i, x, z)
		half = half or G.bases[i].half
		local ex, ez = math.max(0, math.abs(a) - half), math.max(0, math.abs(s) - half)
		return math.sqrt(ex * ex + ez * ez)
	end

	---------------------------------------------------------------- Territoires (Config.TERR, ordre TERR_ORDER)
	G.terrs = {}
	for _, key in ipairs(Config.TERR_ORDER) do
		local t = Config.TERR[key]
		local ex, ez = Config.territoryEntry(key)
		G.terrs[#G.terrs + 1] = { key = key, x = t.x, z = t.z, r = t.r, rival = t.rival, guards = t.guards, nests = t.nests, posts = t.posts or {}, entry = { x = ex, z = ez }, data = t }
	end
	function G.terr(key)
		for _, t in ipairs(G.terrs) do
			if t.key == key then
				return t
			end
		end
		return nil
	end
	-- Territoire qui contient (x, z) (marge facultative), ou nil.
	function G.terrAt(x, z, margin)
		for _, t in ipairs(G.terrs) do
			if dist(x, z, t.x, t.z) < t.r + (margin or 0) then
				return t
			end
		end
		return nil
	end

	---------------------------------------------------------------- Chemins
	G.paths = M.paths
	-- Segments de tous les chemins : { ax, az, bx, bz, half, name, y }.
	G.pathSegs = {}
	for _, p in ipairs(M.paths) do
		local half = p.kind == "minor" and M.minorHalf or M.pathHalf
		for k = 1, #p.pts - 1 do
			G.pathSegs[#G.pathSegs + 1] = { p.pts[k][1], p.pts[k][2], p.pts[k + 1][1], p.pts[k + 1][2], half = half, name = p.name, y = p.y or 0 }
		end
	end
	function G.path(name)
		for _, p in ipairs(M.paths) do
			if p.name == name then
				return p
			end
		end
		return nil
	end
	-- Distance au bord du chemin le plus proche (négative sur le chemin).
	function G.pathEdgeDist(x, z)
		local best = math.huge
		for _, s in ipairs(G.pathSegs) do
			best = math.min(best, distToSegment(x, z, s[1], s[2], s[3], s[4]) - s.half)
		end
		return best
	end

	---------------------------------------------------------------- Eau
	-- Distance au bord de l'eau la plus proche (négative dans l'eau) et son nom. withShore : la rive de sable des lacs compte comme de l'eau.
	function G.waterEdgeDist(x, z, withShore)
		local best, name = math.huge, nil
		local function try(d, n)
			if d < best then
				best, name = d, n
			end
		end
		for _, lk in ipairs(M.lakes) do
			try(dist(x, z, lk.x, lk.z) - lk.r - (withShore and lk.shore or 0), lk.name)
		end
		for _, rv in ipairs(M.rivers) do
			try(MapGeo.distToPoly(x, z, rv.pts) - rv.width / 2, rv.name)
		end
		if M.fountain then
			try(dist(x, z, M.fountain.x, M.fountain.z) - M.fountain.r, "Fountain")
		end
		if M.fallPool then -- PASSE 2 MONDE : bassin rond au pied de la cascade (remplace la douve rectangulaire)
			try(dist(x, z, M.fallPool.x, M.fallPool.z) - M.fallPool.r - (withShore and 1.5 or 0), "FallPool")
		end
		return best, name
	end

	---------------------------------------------------------------- Ponts et murs de la rivière du Nord
	-- Pont : rivière franchie (la plus proche), point de franchissement sur la rivière, demi-passage dans le mur.
	G.bridges = {}
	for _, b in ipairs(M.bridges) do
		local bestR, bestD = nil, math.huge
		for ri, rv in ipairs(M.rivers) do
			local d = MapGeo.distToPoly(b.x, b.z, rv.pts)
			if d < bestD then
				bestR, bestD = ri, d
			end
		end
		local pts = M.rivers[bestR].pts
		local cxp, czp, cd = b.x, b.z, math.huge -- point de la rivière le plus proche du centre du pont
		for k = 1, #pts - 1 do
			local ax, az, bx, bz = pts[k][1], pts[k][2], pts[k + 1][1], pts[k + 1][2]
			local dx, dz = bx - ax, bz - az
			local t = math.max(0, math.min(1, ((b.x - ax) * dx + (b.z - az) * dz) / (dx * dx + dz * dz)))
			local qx, qz = ax + dx * t, az + dz * t
			local d = dist(b.x, b.z, qx, qz)
			if d < cd then
				cxp, czp, cd = qx, qz, d
			end
		end
		G.bridges[#G.bridges + 1] = { name = b.name, x = b.x, z = b.z, axis = b.axis, w = b.w, len = b.len, stone = b.stone, river = bestR, cross = { x = cxp, z = czp }, gapHalf = math.max(b.w / 2, M.bridgeHalfGap) }
	end
	-- Murs invisibles de la rivière du Nord (rivière 1) : sa ligne médiane découpée, sans les passages des ponts. { {ax, az, bx, bz}, ... }
	-- VAGUE 1 (monde) : Map2.riverWall ~= true (défaut) : PLUS de mur invisible sur la ligne médiane (on tombait du pont du château dans une poche
	-- fermée au pied de la falaise) ; la rivière se traverse à gué comme les ruisseaux et les lacs. true : ancien comportement (tests de poche).
	function G.riverWalls(ri)
		ri = ri or 1
		if M.riverWall ~= true then
			return {}
		end
		local pts = M.rivers[ri].pts
		local gaps = {}
		for _, b in ipairs(G.bridges) do
			if b.river == ri then
				gaps[#gaps + 1] = b
			end
		end
		local out = {}
		for k = 1, #pts - 1 do
			local ax, az, bx, bz = pts[k][1], pts[k][2], pts[k + 1][1], pts[k + 1][2]
			local dx, dz = bx - ax, bz - az
			local len = math.sqrt(dx * dx + dz * dz)
			local cuts = {} -- intervalles [t0, t1] retirés (points à moins de gapHalf du point de franchissement)
			for _, b in ipairs(gaps) do
				-- |A + t D - C|^2 = g^2  ->  t^2 L^2 + 2 t (A-C).D + |A-C|^2 - g^2 = 0
				local ox, oz = ax - b.cross.x, az - b.cross.z
				local qa, qb, qc = len * len, 2 * (ox * dx + oz * dz), ox * ox + oz * oz - b.gapHalf * b.gapHalf
				local disc = qb * qb - 4 * qa * qc
				if disc > 0 then
					local s = math.sqrt(disc)
					local t0, t1 = (-qb - s) / (2 * qa), (-qb + s) / (2 * qa)
					if t1 > 0 and t0 < 1 then
						cuts[#cuts + 1] = { math.max(0, t0), math.min(1, t1) }
					end
				end
			end
			table.sort(cuts, function(p, q)
				return p[1] < q[1]
			end)
			local from = 0
			local function add(t0, t1)
				if (t1 - t0) * len > 0.5 then
					out[#out + 1] = { ax + dx * t0, az + dz * t0, ax + dx * t1, az + dz * t1 }
				end
			end
			for _, c in ipairs(cuts) do
				add(from, c[1])
				from = math.max(from, c[2])
			end
			add(from, 1)
		end
		return out
	end

	---------------------------------------------------------------- Relief : plateau du château, collines
	local C = M.castle
	-- Palier du pont du château : relie le pont (dont la moitié ouest dépasse du plateau) au plateau.
	G.landing = { x0 = C.x0 - 7, x1 = C.x0, z0 = C.z1 - 8, z1 = C.z1 }
	function G.onPlateau(x, z)
		return (x >= C.x0 and x <= C.x1 and z >= C.z0 and z <= C.z1) or (x >= G.landing.x0 and x <= G.landing.x1 and z >= G.landing.z0 and z <= G.landing.z1)
	end
	function G.hillHeight(x, z)
		local best = 0
		for _, h in ipairs(M.hills) do
			local d = dist(x, z, h.x, h.z)
			if d < h.r then
				local R, cy = MapGeo.hillSphere(h)
				best = math.max(best, math.sqrt(R * R - d * d) + cy)
			end
		end
		return best
	end
	-- Hauteur du sol : plateau du château, sinon colline, sinon 0.
	function G.groundY(x, z)
		if G.onPlateau(x, z) then
			return C.h
		end
		return G.hillHeight(x, z)
	end

	---------------------------------------------------------------- Accessibilité (plumes, arrivées) : approximation documentée
	-- Un point est atteignable s'il est dans les bornes, hors de l'eau (sauf sur un ponton), hors des bâtiments pleins (donjon, cabane) et pas dans
	-- une POCHE (zone sans sortie, voir G.enclosed : il n'en existe plus depuis la suppression du mur médian de la rivière du Nord).
	G.docks = {}
	for _, dk in ipairs(M.docks) do
		local lk = M.lakes[dk.lake]
		local d = dist(dk.x, dk.z, lk.x, lk.z)
		local ux, uz = (lk.x - dk.x) / d, (lk.z - dk.z) / d -- vers le centre du lac
		G.docks[#G.docks + 1] = { ax = dk.x - ux * 4, az = dk.z - uz * 4, bx = dk.x + ux * dk.len, bz = dk.z + uz * dk.len, w = dk.w, lake = dk.lake }
	end
	function G.onDock(x, z)
		for _, dk in ipairs(G.docks) do
			if distToSegment(x, z, dk.ax, dk.az, dk.bx, dk.bz) <= dk.w / 2 then
				return true
			end
		end
		return false
	end
	G.keep = { x = C.keep.x, z = C.keep.z, half = 12 }
	function G.reachable(x, z)
		if not G.inBounds(x, z, 2) then
			return false, "bord"
		end
		if not G.onDock(x, z) and G.waterEdgeDist(x, z, false) < 1 then
			return false, "eau"
		end
		if math.abs(x - G.keep.x) < G.keep.half and math.abs(z - G.keep.z) < G.keep.half then
			return false, "donjon"
		end
		local cab = M.cabin
		if math.abs(x - cab.x) < cab.w / 2 and math.abs(z - cab.z) < cab.d / 2 then
			return false, "cabane"
		end
		if G.enclosed(x, z) then
			return false, "poche"
		end
		return true, nil
	end

	---------------------------------------------------------------- Poches : sol praticable SANS SORTIE (aucune ne doit exister)
	-- VAGUE 1 (monde). Grille de pas G.cell (4 studs). Case « pleine » : donjon, cabane, mur de l'arène (ouvert vers l'entrée) ; case « plateau » :
	-- château et palier ; sinon « sol ». Deux cases voisines communiquent sauf : mur de la rivière du Nord entre elles (si Map2.riverWall), falaise
	-- (plateau <-> sol), pont de pierre du château (on n'y entre et n'en sort que par ses deux bouts : tablier, rails et pile ferment les côtés,
	-- hypothèse prudente). Remplissage depuis la place : toute case praticable non atteinte est une POCHE (on y tombe sans pouvoir revenir).
	G.cell = 4
	local flood = nil
	local function stoneBridge()
		for _, b in ipairs(G.bridges) do
			if b.stone then
				return b
			end
		end
		return nil
	end
	local AR = M.arena
	local arenaDirs = {}
	do
		local ex, ez = AR.entry.x - AR.x, AR.entry.z - AR.z
		local el = math.sqrt(ex * ex + ez * ez)
		for k = 0, 15 do
			local am = (k + 0.5) / 16 * math.pi * 2
			local mx, mz = math.cos(am), math.sin(am)
			arenaDirs[k + 1] = { mx, mz, (mx * ex + mz * ez) / el >= math.cos(math.pi / 16 * 1.2) } -- 3e champ : segment absent (entrée), comme Scenery.arena
		end
	end
	local function solidAt(x, z)
		if math.abs(x - G.keep.x) < G.keep.half and math.abs(z - G.keep.z) < G.keep.half then
			return true
		end
		local cab = M.cabin
		if math.abs(x - cab.x) < cab.w / 2 and math.abs(z - cab.z) < cab.d / 2 then
			return true
		end
		local d = dist(x, z, AR.x, AR.z)
		if d > 0 and math.abs(d - (AR.r - 2)) <= 1.5 then
			local best, open = -2, false
			for _, a in ipairs(arenaDirs) do
				local dot = ((x - AR.x) * a[1] + (z - AR.z) * a[2]) / d
				if dot > best then
					best, open = dot, a[3]
				end
			end
			return not open
		end
		return false
	end
	-- Version compacte (moins de 4 millions d'instructions Lua : jamais de longue boucle sans rendre la main) : classement des cases en une passe
	-- avec rejets rapides par rectangle, liens calculés à la volée.
	function G.computeFlood()
		local cell = G.cell
		local nx = math.floor((B.x1 - B.x0) / cell)
		local nz = math.floor((B.z1 - B.z0) / cell)
		local kind, inBr, seen = {}, {}, {}
		local sb = stoneBridge()
		local alongNS = sb ~= nil and sb.axis == "NS"
		local bx0, bx1, bz0, bz1 = 1, -1, 1, -1
		if sb then
			local hx, hz = sb.w / 2, sb.len / 2 + 2
			if not alongNS then
				hx, hz = sb.len / 2 + 2, sb.w / 2
			end
			bx0, bx1, bz0, bz1 = sb.x - hx, sb.x + hx, sb.z - hz, sb.z + hz
		end
		local L = G.landing
		local kx, kz, kh = G.keep.x, G.keep.z, G.keep.half
		local cab = M.cabin
		local ringOut = AR.r - 0.5
		local xmin, xmax, zmin, zmax = B.x0 + 1, B.x1 - 1, B.z0 + 1, B.z1 - 1
		for j = 0, nz - 1 do
			local z = B.z0 + (j + 0.5) * cell
			local base = j * nx
			for i = 0, nx - 1 do
				local x = B.x0 + (i + 0.5) * cell
				local id = base + i
				local k = 1
				if x < xmin or x > xmax or z < zmin or z > zmax then
					k = 0
				elseif math.abs(x - kx) < kh and math.abs(z - kz) < kh then
					k = 0
				elseif math.abs(x - cab.x) < cab.w / 2 and math.abs(z - cab.z) < cab.d / 2 then
					k = 0
				elseif math.abs(x - AR.x) < ringOut and math.abs(z - AR.z) < ringOut and solidAt(x, z) then
					k = 0
				elseif (x >= C.x0 and x <= C.x1 and z >= C.z0 and z <= C.z1) or (x >= L.x0 and x <= L.x1 and z >= L.z0 and z <= L.z1) then
					k = 2
				end
				kind[id] = k
				if x >= bx0 and x <= bx1 and z >= bz0 and z <= bz1 then
					inBr[id] = true
				end
			end
		end
		local walls = G.riverWalls(1)
		local nw = #walls
		local si = math.floor((M.plaza.x - B.x0) / cell)
		local sj = math.floor((M.plaza.z - B.z0) / cell)
		local start = si + sj * nx
		local queue, head, tail = { start }, 1, 1
		seen[start] = true
		while head <= tail do
			local a = queue[head]
			head = head + 1
			local i = a % nx
			local j = (a - i) / nx
			local ka, ba = kind[a], inBr[a]
			for d = 1, 4 do
				local i2, j2 = i, j
				if d == 1 then
					i2 = i + 1
				elseif d == 2 then
					i2 = i - 1
				elseif d == 3 then
					j2 = j + 1
				else
					j2 = j - 1
				end
				if i2 >= 0 and i2 < nx and j2 >= 0 and j2 < nz then
					local b = i2 + j2 * nx
					local kb = kind[b]
					if not seen[b] and kb ~= 0 then
						local ok = true
						local bb = inBr[b]
						if ba or bb then
							if not (ba and bb) then -- pont de pierre : entrée et sortie seulement par ses bouts (le long de son axe)
								if (alongNS and i ~= i2) or ((not alongNS) and j ~= j2) then
									ok = false
								end
							end
						elseif ka ~= kb then
							ok = false -- falaise du plateau
						end
						if ok and nw > 0 then
							local ax, az = B.x0 + (i + 0.5) * cell, B.z0 + (j + 0.5) * cell
							local cx, cz = B.x0 + (i2 + 0.5) * cell, B.z0 + (j2 + 0.5) * cell
							for _, w in ipairs(walls) do
								if MapGeo.segmentsCross(ax, az, cx, cz, w[1], w[2], w[3], w[4]) then
									ok = false
									break
								end
							end
						end
						if ok then
							seen[b] = true
							tail = tail + 1
							queue[tail] = b
						end
					end
				end
			end
		end
		local pockets = {}
		for id = 0, nx * nz - 1 do
			if kind[id] ~= 0 and not seen[id] then
				local i = id % nx
				pockets[#pockets + 1] = { x = B.x0 + (i + 0.5) * cell, z = B.z0 + ((id - i) / nx + 0.5) * cell, plateau = kind[id] == 2 }
			end
		end
		flood = { nx = nx, nz = nz, kind = kind, seen = seen, pockets = pockets, walkable = tail }
		return flood
	end
	-- Cases praticables sans sortie { {x, z, plateau}, ... } (liste vide attendue) et nombre de cases atteintes depuis la place.
	function G.pockets()
		local f = flood or G.computeFlood()
		return f.pockets, f.walkable
	end
	-- (x, z) est-il dans une poche ? Faux hors bornes, dans une case pleine (pas praticable) ou pour une entrée invalide.
	function G.enclosed(x, z)
		if type(x) ~= "number" or type(z) ~= "number" or x ~= x or z ~= z then
			return false
		end
		local f = flood or G.computeFlood()
		local i = math.floor((x - B.x0) / G.cell)
		local j = math.floor((z - B.z0) / G.cell)
		if i < 0 or i >= f.nx or j < 0 or j >= f.nz then
			return false
		end
		local id = i + j * f.nx
		return f.kind[id] ~= 0 and not f.seen[id]
	end

	---------------------------------------------------------------- Emprises occupées (pose du décor) : raison du blocage ou nil
	-- opts.allowDomain : l'empreinte peut être dans un territoire (cabanes, barrières) ; opts.allowPlateau : sur le plateau du château.
	local function feathers()
		local out = {}
		for _, list in pairs(Config.FEATHER_SPOTS or {}) do
			for _, f in ipairs(list) do
				out[#out + 1] = f
			end
		end
		return out
	end
	G.featherList = feathers()
	function G.blocked(x, z, r, opts)
		local margin = 1.5
		if not G.inBounds(x, z, 4 + r) then
			return "bord"
		end
		if G.waterEdgeDist(x, z, true) < r + margin then
			return "eau"
		end
		if dist(x, z, M.plaza.x, M.plaza.z) < M.plaza.r + r + margin then
			return "place"
		end
		if M.market and dist(x, z, M.market.x, M.market.z) < M.market.r + r + margin then -- REFONTE V3 : place du marché (vendeurs, kiosque, sécurité)
			return "place"
		end
		if M.hall and dist(x, z, M.hall.x, M.hall.z) < M.hall.r + r + margin then
			return "place"
		end
		if dist(x, z, M.bigEgg.x, M.bigEgg.z) < M.bigEgg.r + r + margin then
			return "repère"
		end
		local tr = M.track
		if math.abs(x - tr.x) < tr.w / 2 + r + margin and math.abs(z - tr.z) < tr.d / 2 + r + margin then
			return "repère"
		end
		local A = M.arena
		if dist(x, z, A.x, A.z) < A.r + r + margin then
			return "arène"
		end
		if G.onPlateau(x, z) or (x > C.x0 - 8 - r and x < C.x1 + r and z > C.z0 - r and z < C.z1 + r) then
			if not (opts and opts.allowPlateau) then
				return "château"
			end
		end
		for _, t in ipairs(G.terrs) do
			if dist(x, z, t.x, t.z) < t.r + r + margin and not (opts and opts.allowDomain) then
				return "domaine"
			end
		end
		if G.pathEdgeDist(x, z) < r + MapGeo.PATH_CLEAR then -- REFONTE V3 : aucun décor à moins de 5 studs du bord d'un chemin
			return "chemin"
		end
		for _, b in ipairs(G.bridges) do
			if dist(x, z, b.x, b.z) < b.len / 2 + r then
				return "chemin"
			end
		end
		for i = 1, #G.bases do
			if G.distToBase(i, x, z) < r + 4 then
				return "base"
			end
		end
		for _, sct in ipairs(Config.SECRETS) do
			if dist(x, z, sct.x, sct.z) < 14 + r then
				return "secret"
			end
		end
		for _, f in ipairs(G.featherList) do
			if dist(x, z, f.x, f.z) < 4 + r then
				return "plume"
			end
		end
		local cab = M.cabin
		if math.abs(x - cab.x) < cab.w / 2 + r + 2 and math.abs(z - cab.z) < cab.d / 2 + r + 2 then
			return "repère"
		end
		return nil
	end

	---------------------------------------------------------------- Réseau de marche (REFONTE V3) : longueur à pied depuis le centre de la place
	-- Graphe des sommets de chemins : arêtes le long des polylignes ; jonction (bout d'un chemin posé sur un autre, à sa demi-largeur + 1) ; places
	-- (place centrale et marché : on les traverse en ligne droite) ; ponts (leurs deux bouts reliés, chaque bout raccordé aux sommets à moins de 5).
	-- G.route(x, z) -> longueur (studs) par le réseau jusqu'au point du réseau le plus proche de (x, z) + ce dernier écart, et l'écart hors réseau
	-- (math.huge si ce point n'est relié à la place par aucun chemin).
	local net = nil
	local function buildNet()
		local nodes, adj = {}, {}
		local function node(x, z)
			nodes[#nodes + 1] = { x = x, z = z }
			adj[#nodes] = {}
			return #nodes
		end
		local function link(a, b, w)
			w = w or dist(nodes[a].x, nodes[a].z, nodes[b].x, nodes[b].z)
			adj[a][#adj[a] + 1] = { b, w }
			adj[b][#adj[b] + 1] = { a, w }
		end
		local segs = {}
		for _, p in ipairs(M.paths) do
			local half = p.kind == "minor" and M.minorHalf or M.pathHalf
			local prev = nil
			for k, q in ipairs(p.pts) do
				local id = node(q[1], q[2])
				if prev then
					link(prev, id)
					segs[#segs + 1] = { a = prev, b = id, half = half }
				end
				prev = id
				if k == 1 or k == #p.pts then
					nodes[id].tip = true
				end
			end
		end
		local src = node(M.plaza.x, M.plaza.z)
		for id, nd in ipairs(nodes) do -- jonctions : un bout de chemin posé sur un autre segment
			if nd.tip then
				for _, s in ipairs(segs) do
					if s.a ~= id and s.b ~= id then
						local A, B = nodes[s.a], nodes[s.b]
						if distToSegment(nd.x, nd.z, A.x, A.z, B.x, B.z) <= s.half + 1 then
							link(id, s.a)
							link(id, s.b)
						end
					end
				end
			end
		end
		local hubs = { M.plaza, M.market }
		for _, hb in ipairs(hubs) do
			if hb then
				local inside = {}
				for id, nd in ipairs(nodes) do
					if dist(nd.x, nd.z, hb.x, hb.z) <= hb.r + 1 then
						inside[#inside + 1] = id
					end
				end
				for i = 1, #inside do
					for j = i + 1, #inside do
						link(inside[i], inside[j])
					end
				end
			end
		end
		for _, b in ipairs(M.bridges) do
			local ux, uz = 0, 1
			if b.axis == "EW" then
				ux, uz = 1, 0
			end
			local e1 = node(b.x - ux * b.len / 2, b.z - uz * b.len / 2)
			local e2 = node(b.x + ux * b.len / 2, b.z + uz * b.len / 2)
			link(e1, e2)
			for id, nd in ipairs(nodes) do
				for _, e in ipairs({ e1, e2 }) do
					if id ~= e and id ~= e1 and id ~= e2 and dist(nd.x, nd.z, nodes[e].x, nodes[e].z) <= 5 then
						link(id, e)
					end
				end
			end
		end
		-- Dijkstra (graphe de quelques dizaines de sommets : recherche linéaire du minimum)
		local D, done = {}, {}
		for id = 1, #nodes do
			D[id] = math.huge
		end
		D[src] = 0
		for _ = 1, #nodes do
			local u, best = nil, math.huge
			for id = 1, #nodes do
				if not done[id] and D[id] < best then
					u, best = id, D[id]
				end
			end
			if not u then
				break
			end
			done[u] = true
			for _, e in ipairs(adj[u]) do
				if D[u] + e[2] < D[e[1]] then
					D[e[1]] = D[u] + e[2]
				end
			end
		end
		return { nodes = nodes, segs = segs, D = D }
	end
	function G.route(x, z)
		net = net or buildNet()
		local bestTot, bestOff = math.huge, math.huge
		for _, s in ipairs(net.segs) do
			local A, B = net.nodes[s.a], net.nodes[s.b]
			local dx, dz = B.x - A.x, B.z - A.z
			local len2 = dx * dx + dz * dz
			local t = len2 > 0 and math.max(0, math.min(1, ((x - A.x) * dx + (z - A.z) * dz) / len2)) or 0
			local qx, qz = A.x + dx * t, A.z + dz * t
			local along = math.min(net.D[s.a] + dist(A.x, A.z, qx, qz), net.D[s.b] + dist(B.x, B.z, qx, qz))
			local off = dist(qx, qz, x, z)
			if off < bestOff - 0.5 or (off < bestOff + 0.5 and along + off < bestTot) then -- point du réseau le plus proche, puis le plus court
				bestTot, bestOff = along + off, off
			end
		end
		return bestTot, bestOff
	end

	---------------------------------------------------------------- RETOURS STUDIO 4 : torches et panneau d'entrée des domaines hors des couloirs
	-- Avant : torches à entrée ± 4 studs EN X et panneau à + 8 en X, quelle que soit l'orientation du chemin : sur le sentier de Gus (ouest),
	-- torche et panneau plantés dans le chemin (« des panneaux bloquent les chemins »). Ici : approche = du point le plus proche du réseau de
	-- chemins jusqu'à l'entrée ; torches de part et d'autre de l'entrée (tangente au bord du domaine, juste à l'intérieur) et panneau à l'extérieur,
	-- tous à au moins ENTRY_CLEAR studs du bord d'un chemin et de l'approche (bout de l'objet compris), au même niveau de sol que l'entrée.
	-- Retourne { approach = { ax, az, bx, bz } | nil, torches = { {x, z}, {x, z} }, sign = { x, z, fx, fz } (planche face à (fx, fz)), clear }.
	G.ENTRY_CLEAR = 3
	G.SIGN_HALF = 3.5 -- demi-largeur de la planche du panneau de difficulté (7 studs)
	function G.entryApproach(t)
		local best, bx, bz = math.huge, nil, nil
		for _, s in ipairs(G.pathSegs) do
			local dx, dz = s[3] - s[1], s[4] - s[2]
			local l2 = dx * dx + dz * dz
			local u = l2 > 0 and math.max(0, math.min(1, ((t.entry.x - s[1]) * dx + (t.entry.z - s[2]) * dz) / l2)) or 0
			local px, pz = s[1] + dx * u, s[2] + dz * u
			local d = dist(px, pz, t.entry.x, t.entry.z)
			if d < best then
				best, bx, bz = d, px, pz
			end
		end
		if bx and best > 0.5 and best < 30 then
			return { bx, bz, t.entry.x, t.entry.z }
		end
		return nil
	end
	function G.entryProps(t)
		local ex, ez = t.entry.x, t.entry.z
		local ox, oz = ex - t.x, ez - t.z
		local ol = math.sqrt(ox * ox + oz * oz)
		if ol < 1e-6 then
			ox, oz, ol = 0, 1, 1
		end
		ox, oz = ox / ol, oz / ol
		local tx, tz = -oz, ox
		local ap = G.entryApproach(t)
		local gy0 = G.groundY(ex, ez)
		local function clearAt(x, z, r)
			if G.pathEdgeDist(x, z) < G.ENTRY_CLEAR + r then
				return false
			end
			if ap and distToSegment(x, z, ap[1], ap[2], ap[3], ap[4]) < 3 + G.ENTRY_CLEAR + r then
				return false
			end
			if G.waterEdgeDist(x, z, true) < r + 0.5 then
				return false
			end
			return math.abs(G.groundY(x, z) - gy0) < 0.05
		end
		local out = { approach = ap, clear = G.ENTRY_CLEAR }
		-- torches : à l'intérieur du bord (retrait 1,5 puis 3 puis 4,5), une de chaque côté de l'entrée, écart tangentiel le plus petit dégagé
		-- (de 6,5 à 10 : au-delà on sortirait de l'ouverture de la haie) ; chaque côté choisi séparément (chemin d'un seul côté : Mara)
		out.torches = {}
		for _, side in ipairs({ 1, -1 }) do
			local found = nil
			for _, inset in ipairs({ 1.5, 3, 4.5 }) do
				for k = 6.5, 10, 0.5 do
					local x, z = ex - ox * inset + tx * side * k, ez - oz * inset + tz * side * k
					if not found and clearAt(x, z, 0.7) then
						found = { x, z }
					end
				end
			end
			out.torches[#out.torches + 1] = found or { ex - ox * 4.5 + tx * side * 10, ez - oz * 4.5 + tz * side * 10 }
		end
		-- panneau : à l'extérieur (4 studs) ou, faute de place au même niveau (plateau de Zed), à l'intérieur ; planche tangente au bord
		for _, radial in ipairs({ 4, -4 }) do
			for k = 9, 26 do
				for _, side in ipairs({ 1, -1 }) do
					if not out.sign then
						local sx, sz = ex + ox * radial + tx * side * k, ez + oz * radial + tz * side * k
						local h = G.SIGN_HALF
						if clearAt(sx, sz, 0.6) and clearAt(sx + tx * h, sz + tz * h, 0.3) and clearAt(sx - tx * h, sz - tz * h, 0.3) then
							out.sign = { x = sx, z = sz, fx = ox, fz = oz }
						end
					end
				end
			end
		end
		out.sign = out.sign or { x = ex + ox * 4 + tx * 26, z = ez + oz * 4 + tz * 26, fx = ox, fz = oz }
		return out
	end

	return G
end

return MapGeo
