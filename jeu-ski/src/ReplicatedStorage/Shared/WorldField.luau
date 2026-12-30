--!strict
--!native
--!optimize 2
-- WorldField : champ de hauteur COMPOSITE du massif (pistes + village). Module PUR (testé sous Lune).
-- Chaque entrée (piste, village, plateau, couloir de remontée) fournit sa hauteur et son emprise.
-- 1) Fond : toutes les entrées voisines sont mélangées par des poids continus (crêtes entre pistes parallèles, aucune marche).
-- 2) Couches : couloirs, puis plateaux/village, puis pistes recouvrent le fond avec un masque lissé (1 dans leur zone jouable,
--    0 au-delà de `RAMP`). Une piste reste donc exacte sur toute sa zone jouable et se raccorde en douceur au reste.
-- Évite que deux générateurs de terrain s'effacent mutuellement.
local WorldField = {}

-- Largeur (studs) de la transition du masque au-delà de la zone jouable : courte pour les pistes (bord net, = ridgeRamp),
-- longue pour les couloirs et plateaux (talus doux).
local STATION_CLEAR, STATION_FADE = 28, 24 -- studs : rayon sans talus autour d'une gare, puis raccord
local RAMP = { track = 24, plain = 24, village = 24, corridor = 24 }
local COVERAGE = 0.02 -- poids total minimal pour qu'un point porte du terrain
local LAYERS = { "plain", "village", "corridor", "track" } -- ordre d'application (le dernier domine)
-- Priorité entre pistes voisines : écart de proximité relative (distance à l'axe / demi-largeur jouable) sur lequel la piste la
-- plus proche prend le dessus sur l'autre (0,25 = 8 à 14 studs selon la largeur de piste : transition douce entre deux pistes qui se chevauchent).
local TRACK_PRIORITY_BAND = 0.25
local TRACK_EDGE_BAND = 0.35 -- la priorité s'éteint entre 65 % et 100 % de la demi-largeur jouable (hors damé : raccord continu avec les talus)
local OPEN_EDGE = 1.5 -- un sentier `open` a repris la main aux deux tiers de la bordure (8 studs sur 12) : 12° au plus en la passant
local BLEND_RANGE = 160 -- studs au-delà de la zone jouable où une entrée contribue encore au fond (poids 1/(1+(d/40)^4))

-- Relief fin HORS des zones jouables (congères, combes, bosses, crêtes) : bruit de valeur multi-échelle, déterministe, ajouté à la
-- hauteur composite avec un masque nul dans toute zone jouable (pistes, village, plateaux, couloirs, sentiers) et sur `start` studs
-- autour, plein à `start + ramp`. Le terrain écrit par le serveur, la forêt et les rochers du client lisent tous `heightAt` : même relief.
-- Le terrain Roblox a des voxels de 4 studs : aucune échelle sous ~10 studs n'est utile.
WorldField.Relief = {
	enabled = true,
	start = 12, -- studs au-delà de la zone jouable sans aucun relief (bords de piste, pieds de pylônes et de bâtiments intacts)
	ramp = 36, -- studs de montée progressive du relief
	windDeg = 290, -- direction d'où vient le vent dominant (0 = +Z, 90 = +X) : les congères s'allongent en travers du vent
	drift = { amp = 2.4, along = 46, across = 15 }, -- congères : vagues allongées (studs)
	bump = { amp = 1.1, cell = 13 }, -- bosses de neige soufflée
	combe = { amp = 6, cell = 130, far = 70 }, -- combes et épaules : seulement au-delà de `far` studs des zones jouables
	ridge = { amp = 3.5, cell = 64, far = 50 }, -- arêtes vives (bruit plié) : crêtes secondaires, corniches suggérées
}

local function hash2(ix: number, iz: number, seed: number): number
	local n = (ix * 374761393 + iz * 668265263 + seed * 1442695041) % 4294967296
	n = bit32.bxor(n, bit32.rshift(n, 13))
	n = (n * 1274126177) % 4294967296
	n = bit32.bxor(n, bit32.rshift(n, 16))
	return n / 4294967295
end

-- Bruit de valeur 2D lissé dans [0,1] (même schéma que TrackKit.noise, recopié pour garder ce module sans dépendance).
local function vnoise(x: number, z: number, seed: number): number
	local ix, iz = math.floor(x), math.floor(z)
	local fx, fz = x - ix, z - iz
	local ux, uz = fx * fx * (3 - 2 * fx), fz * fz * (3 - 2 * fz)
	local a, b = hash2(ix, iz, seed), hash2(ix + 1, iz, seed)
	local c, d = hash2(ix, iz + 1, seed), hash2(ix + 1, iz + 1, seed)
	local top = a + (b - a) * ux
	return top + ((c + (d - c) * ux) - top) * uz
end

-- Décalage de hauteur (studs) du relief fin en (x, z) à `over` studs de la zone jouable la plus proche. 0 dans et près des zones jouables.
function WorldField.reliefAt(x: number, z: number, over: number): number
	local R = WorldField.Relief
	if not R.enabled or over <= R.start then
		return 0
	end
	local t = math.clamp((over - R.start) / R.ramp, 0, 1)
	local mask = t * t * (3 - 2 * t)
	-- repère du vent : u le long du vent, v en travers
	local a = math.rad(R.windDeg)
	local wx, wz = math.sin(a), math.cos(a)
	local u, v = x * wx + z * wz, -x * wz + z * wx
	local h = (vnoise(u / R.drift.across, v / R.drift.along, 11) - 0.5) * 2 * R.drift.amp
	h += (vnoise(x / R.bump.cell, z / R.bump.cell, 23) - 0.5) * 2 * R.bump.amp
	local farC = math.clamp((over - R.combe.far) / 80, 0, 1)
	if farC > 0 then
		h += (vnoise(x / R.combe.cell, z / R.combe.cell, 37) - 0.5) * 2 * R.combe.amp * farC
	end
	local farR = math.clamp((over - R.ridge.far) / 60, 0, 1)
	if farR > 0 then
		local n = vnoise(x / R.ridge.cell, z / R.ridge.cell, 53)
		h += (1 - math.abs(2 * n - 1)) ^ 2 * R.ridge.amp * farR -- pli : arête vive là où le bruit croise 0,5
	end
	return h * mask
end

export type Entry = {
	pads: { { x: number, y: number, z: number } }?, -- gares basse et haute d'une remontée : le talus d'une piste s'y efface
	ground: boolean?, -- couloir d'une remontée posée au sol
	open: boolean?, -- sentier ouvert : ouvre aussi la bordure (hors damé) des pistes qu'il touche ; la surface damée reste exacte
	kind: string, -- "track" | "village"
	id: string,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
	-- retourne (hauteur, matériau, distance extérieure à la zone jouable >= 0 [, pistes : distance à l'axe / demi-largeur jouable,
	-- pistes : position dans la bordure, 0 = bord du damé, 1 = bord de la zone jouable et au-delà])
	eval: (x: number, z: number) -> (number, string, number, number?, number?),
}

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

function WorldField.trackEntry(TrackKit: any, prep: any): Entry
	local b = prep.track.bounds
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, sm in ipairs(prep.samples) do
		minX, maxX = math.min(minX, sm.x), math.max(maxX, sm.x)
		minZ, maxZ = math.min(minZ, sm.z), math.max(maxZ, sm.z)
	end
	local reach = b.playableHalfWidth + BLEND_RANGE
	return {
		kind = "track",
		id = prep.track.id,
		minX = minX - reach,
		maxX = maxX + reach,
		minZ = minZ - reach,
		maxZ = maxZ + reach,
		eval = function(x, z)
			local h, m, pr = TrackKit.heightAndProjection(prep, x, z)
			local edge = math.clamp((pr.dist - b.pisteHalfWidth) / (b.playableHalfWidth - b.pisteHalfWidth), 0, 1)
			return h, m, math.max(0, pr.dist - b.playableHalfWidth), pr.dist / b.playableHalfWidth, edge
		end,
	}
end

function WorldField.villageEntry(VillageKit: any, v: any): Entry
	local reach = BLEND_RANGE
	return {
		kind = "village",
		id = v.id,
		minX = v.center.x - v.halfSize.x - reach,
		maxX = v.center.x + v.halfSize.x + reach,
		minZ = v.center.z - v.halfSize.z - reach,
		maxZ = v.center.z + v.halfSize.z + reach,
		eval = function(x, z)
			local h, m = VillageKit.heightAt(v, x, z)
			return h, m, VillageKit.outside(v, x, z)
		end,
	}
end

-- Plateau plat (rectangle, altitude fixe) : aire de départ, plaine de base. Au-delà : cuvette douce comme le village.
function WorldField.plainEntry(plain: any): Entry
	local reach = BLEND_RANGE
	return {
		kind = "plain",
		id = plain.id,
		minX = plain.cx - plain.halfX - reach,
		maxX = plain.cx + plain.halfX + reach,
		minZ = plain.cz - plain.halfZ - reach,
		maxZ = plain.cz + plain.halfZ + reach,
		eval = function(x, z)
			local dx = math.max(math.abs(x - plain.cx) - plain.halfX, 0)
			local dz = math.max(math.abs(z - plain.cz) - plain.halfZ, 0)
			local over = math.sqrt(dx * dx + dz * dz)
			local h = plain.y + 22 * smooth(over / 40) + math.min(over, 120) * 0.2
			if plain.lake and over == 0 then
				h -= plain.lake.depth * WorldField.lakeAt(plain, x, z)
			end
			return h, "Snow", over
		end,
	}
end

-- Cuvette d'un lac : 0 sur la rive, 1 au large. La rive ondule (bruit large) : la plaque de glace, plate et rectangulaire, s'arrête là où la
-- neige repasse au-dessus d'elle.
function WorldField.lakeAt(plain: any, x: number, z: number): number
	local l = plain.lake
	local ex, ez = (x - plain.cx) / l.rx, (z - plain.cz) / l.rz
	local r = math.sqrt(ex * ex + ez * ez) + (vnoise(x / 34, z / 34, 4021) - 0.5) * 0.34
	return smooth((1.08 - r) / 0.24)
end

-- Couloir d'une remontée : sol à `clearance` sous la ligne (droite bas → haut), demi-largeur jouable `halfWidth`.
function WorldField.corridorEntry(lift: any, halfWidth: number, clearance: number): Entry
	local a, b = lift.bottom, lift.top
	local reach = halfWidth + BLEND_RANGE
	local dx, dz = b.x - a.x, b.z - a.z
	local len2 = dx * dx + dz * dz
	return {
		kind = "corridor",
		id = lift.id,
		pads = { a, b },
		ground = clearance < 1, -- tapis, téléski : le passager est posé sur la neige, le talus d'une piste ne doit pas l'enterrer
		minX = math.min(a.x, b.x) - reach,
		maxX = math.max(a.x, b.x) + reach,
		minZ = math.min(a.z, b.z) - reach,
		maxZ = math.max(a.z, b.z) + reach,
		eval = function(x, z)
			local u = if len2 > 0 then math.clamp(((x - a.x) * dx + (z - a.z) * dz) / len2, 0, 1) else 0
			local cx, cz = a.x + dx * u, a.z + dz * u
			local d = math.sqrt((x - cx) ^ 2 + (z - cz) ^ 2)
			local over = math.max(0, d - halfWidth)
			local ends = math.min(u * math.sqrt(len2), (1 - u) * math.sqrt(len2))
			local y = a.y + (b.y - a.y) * u - clearance * smooth(ends / 60) -- sol à la hauteur des gares aux extrémités
			-- épaulement nul à la gare, plein à 60 studs : sinon un bourrelet de 3,7 studs (24 à 28°) entourait chaque gare posée sur un plateau
			local shoulder = (22 * smooth(over / 40) + math.min(over, 120) * 0.2) * smooth(ends / 60)
			return y + shoulder, "Snow", over, d / halfWidth
		end,
	}
end

-- Sentier piéton : polyligne {x,y,z}, sol à la hauteur de la ligne (interpolée), demi-largeur jouable `halfWidth`.
-- `open` : traverse ou rejoint une piste ; la bordure (3 studs, 20°) et le talus s'effacent sur sa largeur, le damé jamais. Sans épaulement.
function WorldField.pathEntry(path: any): Entry
	local pts = path.points
	local reach = path.halfWidth + BLEND_RANGE
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, p in ipairs(pts) do
		minX, maxX = math.min(minX, p.x), math.max(maxX, p.x)
		minZ, maxZ = math.min(minZ, p.z), math.max(maxZ, p.z)
	end
	return {
		kind = "corridor",
		id = path.id,
		-- vrai : l'emporte sur le talus (jamais la zone jouable) d'une piste traversée, sur deux fois sa demi-largeur : il s'arrête au bord
		-- de cette zone jouable et doit pourtant ouvrir tout le talus.
		ground = path.ground == true or path.open == true,
		open = path.open == true,
		minX = minX - reach,
		maxX = maxX + reach,
		minZ = minZ - reach,
		maxZ = maxZ + reach,
		eval = function(x, z)
			local best, by = math.huge, pts[1].y
			for i = 1, #pts - 1 do
				local a, b = pts[i], pts[i + 1]
				local dx, dz = b.x - a.x, b.z - a.z
				local len2 = dx * dx + dz * dz
				local u = if len2 > 0 then math.clamp(((x - a.x) * dx + (z - a.z) * dz) / len2, 0, 1) else 0
				local d = math.sqrt((x - (a.x + dx * u)) ^ 2 + (z - (a.z + dz * u)) ^ 2)
				if d < best then
					best, by = d, a.y + (b.y - a.y) * u
				end
			end
			local over = math.max(0, best - path.halfWidth)
			local shoulder = if path.open then 0 else 22 * smooth(over / 40) + math.min(over, 120) * 0.2
			return by + shoulder, "Snow", over, best / (path.halfWidth * 2)
		end,
	}
end

-- Hauteur composite en (x, z) : (hauteur, matériau, libre) ; nil hors du massif (aucun terrain).
-- `libre` (0..1) : 0 dans et près d'une zone jouable, 1 en terrain libre (même masque que le relief fin) ; sert aux règles de
-- matériaux (TerrainPlan.shade : roche au vent, glace, éboulis seulement en terrain libre, jamais là où l'on skie).
function WorldField.heightAt(entries: { Entry }, x: number, z: number): (number?, string?, number?)
	local sumW, sumWH = 0, 0
	local bestW, bestMat = -1, "Snow"
	local hit: { { e: Entry, h: number, m: string, over: number, rel: number, edge: number } } = {}
	local minOver = math.huge
	for _, e in ipairs(entries) do
		if x >= e.minX and x <= e.maxX and z >= e.minZ and z <= e.maxZ then
			local h, m, over, rel, edge = e.eval(x, z)
			minOver = math.min(minOver, over)
			table.insert(hit, { e = e, h = h, m = m, over = over, rel = rel or 0, edge = edge or 0 })
			local w = (1 / (1 + (over / 40) ^ 4)) * (1 - smooth(over / BLEND_RANGE)) -- nul à BLEND_RANGE : aucune marge de coupe
			sumW += w
			sumWH += w * h
			if w > bestW then
				bestW, bestMat = w, m
			end
		end
	end
	if #hit == 0 then
		return nil, nil
	end
	if sumW < COVERAGE then
		return nil, nil -- hors du massif : pas de terrain (bord naturel de la zone écrite)
	end
	local H = sumWH / sumW
	local mat = bestMat
	-- Remontée posée au sol (tapis, téléski) : son couloir l'emporte sur le TALUS d'une piste ou d'un sentier voisin, jamais sur
	-- leur zone jouable. Sans cela, l'épaulement du sentier de la Veillée enterrait le tapis Flocon de 2,7 studs.
	-- Un sentier `open` l'emporte dès le bord du damé (`edge`) : à pied, la bordure de 3 studs et le talus d'une piste étaient des murs.
	local function groundHold(e: Entry, over: number, edge: number): number
		local hold = 0
		if over > 0 or edge > 0 then
			for _, c in ipairs(hit) do
				-- gares : aucun talus sous l'abri (33 × 52 studs), quel que soit le type de remontée. Sans cela, 5 à 6 studs de neige
				-- remplissaient un côté de la gare haute de la télécabine et la cabine y passait sous le sol.
				for _, pad in ipairs(if c.e ~= e then c.e.pads or {} else {}) do
					local d = math.sqrt((x - pad.x) ^ 2 + (z - pad.z) ^ 2)
					hold = math.max(hold, (1 - smooth((d - STATION_CLEAR) / STATION_FADE)) * smooth(over / 6))
				end
				if c.e.ground and c.e ~= e then
					local from = if c.e.open and edge > 0 then smooth(edge * OPEN_EDGE) else smooth(over / 6)
					hold = math.max(hold, smooth((1 - c.rel) / TRACK_EDGE_BAND) * from)
				end
			end
		end
		return hold
	end
	for _, kind in ipairs(LAYERS) do
		if kind == "track" then
			continue -- les pistes sont appliquées ensemble, après les autres couches (voir plus bas)
		end
		for _, r in ipairs(hit) do
			if r.e.kind == kind then
				local mask = (1 - smooth(r.over / RAMP[kind])) * (1 - groundHold(r.e, r.over, r.edge))
				if mask > 0 then
					H += (r.h - H) * mask
					if mask >= 0.5 then
						mat = r.m
					end
				end
			end
		end
	end
	-- Pistes : appliquées dans l'ordre des entrées, comme avant, mais le masque d'une piste s'efface là où le point appartient
	-- à une AUTRE piste dont l'axe est relativement plus proche (distance à l'axe / demi-largeur jouable). Sans cela, la dernière
	-- piste de la liste (Config/Tracks trie par identifiant) recouvrait les précédentes : le talus de « Sous-Bois » barrait
	-- « Retour au Village ». Facteurs continus (aucune marche) ; sans piste voisine, le terrain est exactement celui d'avant.
	local tracks: { { e: Entry, h: number, m: string, over: number, rel: number, edge: number } } = {}
	local masks: { number } = {}
	for _, r in ipairs(hit) do
		if r.e.kind == "track" then
			local mask = 1 - smooth(r.over / RAMP.track)
			if mask > 0 then
				table.insert(tracks, r)
				table.insert(masks, mask)
			end
		end
	end
	-- Plateau du village : le TALUS d'une piste n'y entre pas (il enneigeait jusqu'à 11 studs de haut onze bâtiments) ; la zone jouable, si.
	local plateau = 0
	for _, r in ipairs(hit) do
		if r.e.kind == "village" then
			plateau = math.max(plateau, 1 - smooth(r.over / RAMP.village))
		end
	end
	for i, r in ipairs(tracks) do
		local suppress = plateau * smooth(r.over / 6)
		for j, other in ipairs(tracks) do
			if j ~= i then
				-- `inside` : 1 dans la zone jouable de l'autre piste, 0 à son bord et au-delà (entre deux talus : rien ne change)
				local inside = smooth((1 - other.rel) / TRACK_EDGE_BAND)
				suppress = math.max(suppress, inside * smooth((r.rel - other.rel) / TRACK_PRIORITY_BAND))
			end
		end
		local mask = masks[i] * (1 - math.max(suppress, groundHold(r.e, r.over, r.edge)))
		if mask > 0 then
			H += (r.h - H) * mask
			if mask >= 0.5 then
				mat = r.m
			end
		end
	end
	local R = WorldField.Relief
	local free = math.clamp((minOver - R.start) / R.ramp, 0, 1)
	return H + WorldField.reliefAt(x, z, minOver), mat, free * free * (3 - 2 * free)
end

-- Rectangle englobant de toutes les entrées.
function WorldField.bounds(entries: { Entry }): (number, number, number, number)
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, e in ipairs(entries) do
		minX, maxX = math.min(minX, e.minX), math.max(maxX, e.maxX)
		minZ, maxZ = math.min(minZ, e.minZ), math.max(maxZ, e.maxZ)
	end
	return minX, maxX, minZ, maxZ
end

-- Vrai si le rectangle monde rencontre l'emprise d'au moins une entrée.
function WorldField.intersects(entries: { Entry }, x0: number, x1: number, z0: number, z1: number): boolean
	for _, e in ipairs(entries) do
		if x1 >= e.minX and x0 <= e.maxX and z1 >= e.minZ and z0 <= e.maxZ then
			return true
		end
	end
	return false
end

return WorldField
