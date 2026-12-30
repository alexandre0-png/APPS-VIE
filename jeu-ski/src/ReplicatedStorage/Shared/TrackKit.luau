--!strict
--!native
--!optimize 2
-- TrackKit : géométrie et validation des pistes. Module PUR (aucune API Roblox) : utilisable en jeu et sous Lune.
-- Convention : unités = studs ; x/z = plan ; y = altitude. s = distance 3D le long de l'axe, s = 0 à la ligne de départ.
-- Latéral : positif à droite quand on regarde dans le sens de la descente (right = (-tz, tx), voir `project`).

export type Point = { x: number, y: number, z: number }
export type Sample = { x: number, y: number, z: number, s: number, tx: number, tz: number }
export type Projection = {
	s: number, -- abscisse curviligne du point de l'axe le plus proche
	y: number, -- altitude de l'axe en ce point
	dist: number, -- distance plane à l'axe (>= 0)
	lateral: number, -- distance signée (+ = droite)
	cx: number,
	cz: number,
	tx: number,
	tz: number,
}
export type Prepared = {
	track: any,
	samples: { Sample },
	step: number,
	sStart: number, -- décalage interne (s' du départ), les Sample.s sont déjà recentrés
	length: number, -- distance départ → arrivée mesurée
	drop: number, -- dénivelé départ → arrivée mesuré
	totalLength: number, -- axe complet (apron + run-out compris)
	blocks: { Block }?, -- paquets de segments avec leur cercle englobant (accélère `project`, même résultat)
}
type Block = { i0: number, i1: number, x: number, z: number, r: number }

local TrackKit = {}

local function clamp(v: number, lo: number, hi: number): number
	if v < lo then
		return lo
	elseif v > hi then
		return hi
	end
	return v
end

local function smooth(t: number): number
	t = clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

TrackKit.clamp = clamp
TrackKit.smooth = smooth

-- Bruit de valeur 2D déterministe dans [0,1] (même résultat partout : reproductibilité du terrain).
local function hash(ix: number, iz: number, seed: number): number
	local n = (ix * 374761393 + iz * 668265263 + seed * 1442695041) % 4294967296
	n = bit32.bxor(n, bit32.rshift(n, 13))
	n = (n * 1274126177) % 4294967296
	n = bit32.bxor(n, bit32.rshift(n, 16))
	return n / 4294967295
end

function TrackKit.noise(x: number, z: number, seed: number, cell: number): number
	local fx, fz = x / cell, z / cell
	local ix, iz = math.floor(fx), math.floor(fz)
	local ux, uz = smooth(fx - ix), smooth(fz - iz)
	local a = hash(ix, iz, seed)
	local b = hash(ix + 1, iz, seed)
	local c = hash(ix, iz + 1, seed)
	local d = hash(ix + 1, iz + 1, seed)
	local top = a + (b - a) * ux
	local bottom = c + (d - c) * ux
	return top + (bottom - top) * uz
end

-- Catmull-Rom uniforme passant par chaque point de contrôle.
local function catmull(p0: number, p1: number, p2: number, p3: number, t: number): number
	local t2, t3 = t * t, t * t * t
	return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
end

local BLOCK = 16 -- segments par paquet

-- Prépare l'axe : sous-échantillonnage Catmull-Rom puis rééchantillonnage à pas constant (distance 3D).
function TrackKit.prepare(track: any, step: number?): Prepared
	local stepV = math.max(step or 2, 0.5) -- un pas nul ou négatif bouclerait sans fin
	local pts: { Point } = track.trace
	local n = #pts
	assert(n >= 4, "trace : 4 points minimum")
	local dense: { Point } = {}
	local controlAt: { number } = {} -- indice dense de chaque point de contrôle
	for i = 1, n - 1 do
		local p0 = pts[math.max(i - 1, 1)]
		local p1, p2 = pts[i], pts[i + 1]
		local p3 = pts[math.min(i + 2, n)]
		local chord = math.sqrt((p2.x - p1.x) ^ 2 + (p2.z - p1.z) ^ 2 + (p2.y - p1.y) ^ 2)
		local m = math.max(8, math.ceil(chord / 1.5))
		controlAt[i] = #dense + 1
		for k = 0, m - 1 do
			local t = k / m
			table.insert(dense, {
				x = catmull(p0.x, p1.x, p2.x, p3.x, t),
				y = catmull(p0.y, p1.y, p2.y, p3.y, t),
				z = catmull(p0.z, p1.z, p2.z, p3.z, t),
			})
		end
	end
	controlAt[n] = #dense + 1
	table.insert(dense, { x = pts[n].x, y = pts[n].y, z = pts[n].z })

	local cum: { number } = { 0 }
	for i = 2, #dense do
		local a, b = dense[i - 1], dense[i]
		cum[i] = cum[i - 1] + math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2 + (b.z - a.z) ^ 2)
	end
	local total = cum[#dense]
	local sStart = cum[controlAt[track.start.pointIndex]]
	local sFinish = cum[controlAt[track.finish.pointIndex]]

	local samples: { Sample } = {}
	local j = 1
	local count = math.floor(total / stepV)
	for k = 0, count + 1 do
		local sp = math.min(k * stepV, total)
		while j < #dense - 1 and cum[j + 1] < sp do
			j += 1
		end
		local a, b = dense[j], dense[j + 1]
		local seg = cum[j + 1] - cum[j]
		local u = if seg > 0 then clamp((sp - cum[j]) / seg, 0, 1) else 0
		table.insert(samples, {
			x = a.x + (b.x - a.x) * u,
			y = a.y + (b.y - a.y) * u,
			z = a.z + (b.z - a.z) * u,
			s = sp - sStart,
			tx = 0,
			tz = 0,
		})
		if sp >= total then
			break
		end
	end
	for i, sm in ipairs(samples) do
		local a = samples[math.max(i - 1, 1)]
		local b = samples[math.min(i + 1, #samples)]
		local dx, dz = b.x - a.x, b.z - a.z
		local len = math.sqrt(dx * dx + dz * dz)
		if len > 0 then
			sm.tx, sm.tz = dx / len, dz / len
		elseif i > 1 then
			sm.tx, sm.tz = samples[i - 1].tx, samples[i - 1].tz
		end
	end
	local yStart = pts[track.start.pointIndex].y
	local yFinish = pts[track.finish.pointIndex].y
	local blocks: { Block } = {}
	for i0 = 1, #samples - 1, BLOCK do
		local i1 = math.min(i0 + BLOCK - 1, #samples - 1)
		local mid = samples[(i0 + i1 + 1) // 2]
		local r = 0
		for i = i0, i1 + 1 do
			r = math.max(r, math.sqrt((samples[i].x - mid.x) ^ 2 + (samples[i].z - mid.z) ^ 2))
		end
		table.insert(blocks, { i0 = i0, i1 = i1, x = mid.x, z = mid.z, r = r + 1e-6 })
	end
	return {
		blocks = blocks,
		track = track,
		samples = samples,
		step = stepV,
		sStart = sStart,
		length = sFinish - sStart,
		drop = yStart - yFinish,
		totalLength = total,
	}
end

-- Projette (x,z) sur l'axe : segment le plus proche (le premier en cas d'égalité). Les paquets de segments dont le cercle englobant est
-- plus loin que le meilleur trouvé sont sautés, en partant du paquet le plus proche : résultat identique au parcours complet.
function TrackKit.project(prep: Prepared, x: number, z: number): Projection
	local samples = prep.samples
	local best = math.huge
	local bi, bu = 1, 0
	local function scan(i0: number, i1: number)
		for i = i0, i1 do
			local a, b = samples[i], samples[i + 1]
			local abx, abz = b.x - a.x, b.z - a.z
			local len2 = abx * abx + abz * abz
			local u = 0
			if len2 > 0 then
				u = clamp(((x - a.x) * abx + (z - a.z) * abz) / len2, 0, 1)
			end
			local dx, dz = x - (a.x + abx * u), z - (a.z + abz * u)
			local d2 = dx * dx + dz * dz
			if d2 < best or (d2 == best and i < bi) then
				best, bi, bu = d2, i, u
			end
		end
	end
	local blocks = prep.blocks
	if blocks and blocks[#blocks].i1 == #samples - 1 then -- axe raccourci à la main (bancs d'essai) : parcours complet
		local first, near = 1, math.huge
		for n, k in ipairs(blocks) do
			local d2 = (x - k.x) ^ 2 + (z - k.z) ^ 2
			if d2 < near then
				first, near = n, d2
			end
		end
		scan(blocks[first].i0, blocks[first].i1)
		local reach = math.sqrt(best) + 1e-6
		for n, k in ipairs(blocks) do
			if n ~= first and (x - k.x) ^ 2 + (z - k.z) ^ 2 <= (reach + k.r) ^ 2 then
				scan(k.i0, k.i1)
				reach = math.sqrt(best) + 1e-6
			end
		end
	else
		scan(1, #samples - 1)
	end
	local a, b = samples[bi], samples[bi + 1]
	local cx, cz = a.x + (b.x - a.x) * bu, a.z + (b.z - a.z) * bu
	local tx, tz = a.tx + (b.tx - a.tx) * bu, a.tz + (b.tz - a.tz) * bu
	local tl = math.sqrt(tx * tx + tz * tz)
	if tl > 0 then
		tx, tz = tx / tl, tz / tl
	end
	local dist = math.sqrt(best)
	-- right = (-tz, tx)
	local lateral = (x - cx) * -tz + (z - cz) * tx
	return {
		s = a.s + (b.s - a.s) * bu,
		y = a.y + (b.y - a.y) * bu,
		dist = dist,
		lateral = lateral,
		cx = cx,
		cz = cz,
		tx = tx,
		tz = tz,
	}
end

-- Point de l'axe à l'abscisse s (interpolé, s hors bornes → extrémité).
function TrackKit.pointAt(prep: Prepared, s: number): { x: number, y: number, z: number, tx: number, tz: number }
	local samples = prep.samples
	local first, last = samples[1], samples[#samples]
	local sc = clamp(s, first.s, last.s)
	local lo, hi = 1, #samples
	while hi - lo > 1 do
		local mid = (lo + hi) // 2
		if samples[mid].s <= sc then
			lo = mid
		else
			hi = mid
		end
	end
	local a, b = samples[lo], samples[hi]
	local span = b.s - a.s
	local u = if span > 0 then (sc - a.s) / span else 0
	return {
		x = a.x + (b.x - a.x) * u,
		y = a.y + (b.y - a.y) * u,
		z = a.z + (b.z - a.z) * u,
		tx = a.tx + (b.tx - a.tx) * u,
		tz = a.tz + (b.tz - a.tz) * u,
	}
end

-- Position de la ligne (centre) pour un s et un décalage latéral.
function TrackKit.worldPoint(prep: Prepared, s: number, lateral: number): Point
	local p = TrackKit.pointAt(prep, s)
	return { x = p.x + -p.tz * lateral, y = p.y, z = p.z + p.tx * lateral }
end

-- true si (x,z) est dans la zone jouable (distance à l'axe <= demi-largeur jouable).
function TrackKit.isInside(prep: Prepared, x: number, z: number): boolean
	return TrackKit.project(prep, x, z).dist <= prep.track.bounds.playableHalfWidth
end

local function featureOffset(f: any, s: number, absLat: number): number
	local lateral = 1 - smooth((absLat - f.halfWidth) / f.taper)
	if lateral <= 0 then
		return 0
	end
	if f.kind == "bump" then
		local u = (s - f.s) / (f.length / 2)
		if u <= -1 or u >= 1 then
			return 0
		end
		return f.height * 0.5 * (1 + math.cos(math.pi * u)) * lateral
	elseif f.kind == "tabletop" then
		local u = s - f.s
		local total = f.rampLength + f.tableLength + f.landingLength
		if u <= 0 or u >= total then
			return 0
		end
		local prof
		if u < f.rampLength then
			local t = u / f.rampLength
			prof = t * t
		elseif u < f.rampLength + f.tableLength then
			prof = 1
		else
			prof = 1 - smooth((u - f.rampLength - f.tableLength) / f.landingLength)
		end
		return f.height * prof * lateral
	end
	return 0
end

-- Zone (neige profonde, etc.) contenant (s, lateral) ; nil sinon.
function TrackKit.zoneAt(track: any, s: number, lateral: number): any?
	for _, z in ipairs(track.zones) do
		if s >= z.s0 and s <= z.s1 and lateral >= z.lat0 and lateral <= z.lat1 then
			return z
		end
	end
	return nil
end

-- Champ de bosses : bosses en quinconce, comme celles que creusent les virages des skieurs. `zone.roughness` = hauteur du creux au sommet.
-- Entre deux colonnes de bosses, une ligne presque plate : la ligne du bon skieur. Longueur d'onde de 26 studs : au pas de ski (≤ 50 studs/s)
-- les skis restent au contact (gravité de glisse 120) ; plus vite, on décolle de bosse en bosse. Les bords s'effacent sur MOGUL.edge studs.
-- `engine` : part de cette amplitude qui subsiste dans le terrain du moteur (voxels de 4 studs), mesurée par tools/reel/bosses.luau.
local MOGUL = { along = 26, across = 16, edge = 6, engine = 0.55 }
TrackKit.MOGUL = MOGUL
function TrackKit.mogulOffset(zone: any, s: number, lateral: number): number
	local fade = smooth((s - zone.s0) / MOGUL.edge) * smooth((zone.s1 - s) / MOGUL.edge) * smooth((lateral - zone.lat0) / MOGUL.edge) * smooth((zone.lat1 - lateral) / MOGUL.edge)
	local u, v = (s - zone.s0) * 2 * math.pi / MOGUL.along, (lateral - (zone.lat0 + zone.lat1) / 2) * 2 * math.pi / MOGUL.across
	return zone.roughness / 2 * math.cos(u) * math.cos(v) * fade
end

-- Hauteur du terrain et matériau (nom d'Enum.Material) en (x,z). Fonction pure et déterministe.
function TrackKit.heightAt(prep: Prepared, x: number, z: number): (number, string)
	local h, mat = TrackKit.heightAndProjection(prep, x, z)
	return h, mat
end

-- Même hauteur, avec la projection déjà calculée (évite de la refaire : construction du terrain, forêt).
function TrackKit.heightAndProjection(prep: Prepared, x: number, z: number): (number, string, Projection)
	local track = prep.track
	local b = track.bounds
	local pr = TrackKit.project(prep, x, z)
	local d = pr.dist
	local h = pr.y
	local mat = "Snow"
	if d > b.pisteHalfWidth then
		h += b.sideBank * smooth((d - b.pisteHalfWidth) / (b.playableHalfWidth - b.pisteHalfWidth))
	end
	if d > b.playableHalfWidth then
		local over = d - b.playableHalfWidth
		h += b.ridgeHeight * smooth(over / b.ridgeRamp) + math.min(over, 120) * 0.25
		h += (TrackKit.noise(x, z, track.seed, 9) - 0.5) * 3 * smooth(over / b.ridgeRamp)
		-- matériau : neige ; la roche vient de la pente (TerrainPlan.shade)
	else
		for _, f in ipairs(track.features) do
			h += featureOffset(f, pr.s, math.abs(pr.lateral))
		end
		local zone = TrackKit.zoneAt(track, pr.s, pr.lateral)
		if zone and zone.kind == "moguls" then
			h += TrackKit.mogulOffset(zone, pr.s, pr.lateral) + (TrackKit.noise(x, z, track.seed + 7, 9) - 0.5) * 0.3
			mat = "Mogul" -- neige quelle que soit la pente : le flanc d'une bosse n'est pas un rocher (TerrainPlan.shade)
		elseif zone then
			h += (TrackKit.noise(x, z, track.seed + 7, 5) - 0.5) * zone.roughness
		elseif d <= b.pisteHalfWidth and track.groomed ~= false then
			-- piste damée : bandes de 12 studs alternées le long de l'axe (« corduroy » de la dameuse) ; `groomed = false` (noires, freeride) : neige non damée
			mat = if (math.floor((pr.lateral + 6) / 12) % 2) == 0 then "GroomA" else "GroomB"
		end
	end
	return h, mat, pr
end

local DIFFICULTIES = { green = true, blue = true, red = true, black = true, freeride = true, snowpark = true }
-- Pente maximale (dénivelé/distance sur 12 studs) tolérée sur la descente chronométrée, par difficulté.
TrackKit.MAX_SLOPE = { green = 0.16, blue = 0.24, red = 0.32, black = 0.5, freeride = 0.6, snowpark = 0.24 }

-- Licence de Config/Progression.Licenses requise pour une piste : nocturne → "night", sinon la couleur de difficulté.
function TrackKit.requiredLicense(track: any): string
	if track.night then
		return "night"
	end
	if track.difficulty == "snowpark" then
		return "park" -- Config/Progression.TrackLicense.snowpark
	end
	return track.difficulty
end

-- Snowpark : zone de freestyle (boîte AABB couvrant la piste de s = -30 à longueur + 10, de -4 sous la piste à +38 au-dessus pour les
-- sauts) et points d'apparition de concours (8, sur la ligne de départ, +3 studs). Les parts `FreestyleZone` sont des boîtes alignées.
function TrackKit.park(prep: Prepared): any
	local t = prep.track
	local b = t.bounds
	local minX, maxX, minZ, maxZ, minY, maxY = math.huge, -math.huge, math.huge, -math.huge, math.huge, -math.huge
	local s = -30.0
	while s <= prep.length + 10 do
		for _, lat in ipairs({ -b.pisteHalfWidth, 0, b.pisteHalfWidth }) do
			local w = TrackKit.worldPoint(prep, s, lat)
			minX, maxX, minZ, maxZ = math.min(minX, w.x), math.max(maxX, w.x), math.min(minZ, w.z), math.max(maxZ, w.z)
			minY, maxY = math.min(minY, w.y), math.max(maxY, w.y)
		end
		s += 6
	end
	local spawns = {}
	for _, lat in ipairs({ -21, -15, -9, -3, 3, 9, 15, 21 }) do
		local w = TrackKit.worldPoint(prep, -18, lat)
		table.insert(spawns, { X = w.x, Y = w.y + 3, Z = w.z })
	end
	return {
		id = t.park.zoneId,
		box = { cx = (minX + maxX) / 2, cy = (minY - 4 + maxY + 38) / 2, cz = (minZ + maxZ) / 2, sx = maxX - minX + 4, sy = maxY - minY + 42, sz = maxZ - minZ + 4 },
		spawns = spawns,
	}
end

-- Section `race` attendue par Compétitions (Config/Tracks.List[i].race), dérivée de la géométrie (une seule source de vérité).
-- Vecteurs {X,Y,Z} ; `gates` = portes de slalom {a={X,Z}, b={X,Z}, y} issues de track.gates ({id, s, halfWidth, offset?}) ; `offset` = décalage latéral du centre de la porte si présentes.
function TrackKit.race(prep: Prepared): any
	local t = prep.track
	local function pos(s: number, lateral: number): { X: number, Y: number, Z: number }
		local w = TrackKit.worldPoint(prep, s, lateral)
		return { X = w.x, Y = w.y, Z = w.z }
	end
	local race: any = {
		start = pos(0, 0),
		checkpoints = {},
		finish = { pos = pos(prep.length, 0), radius = t.finish.halfWidth },
		laps = 1,
		parTime = { fast = t.medals.gold, slow = t.medals.bronze },
	}
	for _, cp in ipairs(t.checkpoints) do
		table.insert(race.checkpoints, { pos = pos(cp.s, 0), radius = cp.halfWidth })
	end
	if t.gates and #t.gates > 0 then
		race.gates = {}
		for _, g in ipairs(t.gates) do
			local off = g.offset or 0
			local a, b = pos(g.s, off - g.halfWidth), pos(g.s, off + g.halfWidth)
			table.insert(race.gates, { a = { X = a.X, Z = a.Z }, b = { X = b.X, Z = b.Z }, y = a.Y })
		end
	end
	return race
end

-- Valide une définition de piste. Retourne la liste des erreurs (vide = OK).
function TrackKit.validate(track: any): { string }
	local errs: { string } = {}
	local function err(msg: string)
		table.insert(errs, track.id .. " : " .. msg)
	end
	local function isNum(v: any): boolean
		return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
	end
	if type(track.id) ~= "string" or track.id == "" then
		table.insert(errs, "id manquant")
		return errs
	end
	if type(track.nameKey) ~= "string" or type(track.name) ~= "string" then
		err("name/nameKey requis")
	end
	if not DIFFICULTIES[track.difficulty] then
		err("difficulté invalide : " .. tostring(track.difficulty))
	end
	for _, k in ipairs({ "length", "drop", "avgTimeSec", "seed" }) do
		if not isNum(track[k]) or track[k] <= 0 then
			err(k .. " doit être un nombre > 0")
		end
	end
	if #errs > 0 then
		return errs
	end
	for i, p in ipairs(track.trace) do
		if not (isNum(p.x) and isNum(p.y) and isNum(p.z)) then
			err("trace[" .. i .. "] invalide")
			return errs
		end
	end
	local n = #track.trace
	local st, fi = track.start, track.finish
	if not (st.pointIndex >= 2 and st.pointIndex < fi.pointIndex and fi.pointIndex <= n - 1) then
		err("start/finish.pointIndex : il faut 2 <= départ < arrivée <= n-1 (apron avant, run-out après)")
		return errs
	end
	local prep = TrackKit.prepare(track, 2)
	-- cohérence des valeurs déclarées vs mesurées (tolérance 2 %)
	if math.abs(prep.length - track.length) > track.length * 0.02 then
		err(("length déclarée %.0f ≠ mesurée %.0f"):format(track.length, prep.length))
	end
	if math.abs(prep.drop - track.drop) > track.drop * 0.02 then
		err(("drop déclaré %.0f ≠ mesuré %.0f"):format(track.drop, prep.drop))
	end
	-- pente : jamais montante entre départ et arrivée (le run-out peut remonter)
	for _, sm in ipairs(prep.samples) do
		if sm.s >= 0 and sm.s <= prep.length then
			local nxt = TrackKit.pointAt(prep, sm.s + 2)
			if nxt.y > sm.y + 0.05 then
				err(("axe montant à s=%.0f"):format(sm.s))
				break
			end
		end
	end
	-- pente maximale selon la difficulté
	local maxSlope = TrackKit.MAX_SLOPE[track.difficulty]
	local worst = 0
	for sx = 0, prep.length - 12, 6 do
		local a, c = TrackKit.pointAt(prep, sx), TrackKit.pointAt(prep, sx + 12)
		local run = math.sqrt((c.x - a.x) ^ 2 + (c.z - a.z) ^ 2)
		if run > 0 then
			worst = math.max(worst, (a.y - c.y) / run)
		end
	end
	if worst > maxSlope then
		err(("pente max %.2f > %.2f (%s)"):format(worst, maxSlope, track.difficulty))
	end
	-- limites
	local b = track.bounds
	if not (b.pisteHalfWidth >= 8 and b.playableHalfWidth > b.pisteHalfWidth and b.ridgeHeight >= 10 and b.ridgeRamp > 0) then
		err("bounds incohérentes (pisteHalfWidth>=8, playable>piste, ridgeHeight>=10)")
		return errs
	end
	-- départ / arrivée : position = point de contrôle exact, portes dans les limites
	if st.halfWidth > b.playableHalfWidth or fi.halfWidth > b.playableHalfWidth then
		err("porte départ/arrivée plus large que la zone jouable")
	end
	-- points de contrôle
	local prev = 0
	local minGap = track.minCheckpointGap or 60
	for i, cp in ipairs(track.checkpoints) do
		if type(cp.id) ~= "string" then
			err("checkpoints[" .. i .. "].id manquant")
		end
		if not (cp.s > prev) then
			err("checkpoints[" .. i .. "] non strictement croissant")
		end
		if i > 1 and cp.s - prev < minGap then
			err(("checkpoints[%d] trop proche du précédent (< %d)"):format(i, minGap))
		end
		if cp.s <= 0 or cp.s >= prep.length then
			err("checkpoints[" .. i .. "] hors de ]0, longueur[")
		end
		if cp.halfWidth > b.playableHalfWidth then
			err("checkpoints[" .. i .. "] plus large que la zone jouable")
		end
		-- le centre du point de contrôle doit être jouable
		local wp = TrackKit.worldPoint(prep, cp.s, 0)
		if not TrackKit.isInside(prep, wp.x, wp.z) then
			err("checkpoints[" .. i .. "] hors limites")
		end
		prev = cp.s
	end
	if prev > 0 and prep.length - prev < minGap then
		err("dernier point de contrôle trop proche de l'arrivée")
	end
	-- reproductibilité : ids uniques
	local seen: { [string]: boolean } = {}
	for _, list in ipairs({ track.checkpoints, track.features, track.zones, track.objectives }) do
		for _, e in ipairs(list) do
			if seen[e.id] then
				err("id dupliqué : " .. tostring(e.id))
			end
			seen[e.id] = true
		end
	end
	-- features : dans la piste, sans chevauchement en s
	local spans: { { number } } = {}
	for _, f in ipairs(track.features) do
		local lo, hi
		if f.kind == "bump" then
			lo, hi = f.s - f.length / 2, f.s + f.length / 2
		elseif f.kind == "tabletop" then
			lo, hi = f.s, f.s + f.rampLength + f.tableLength + f.landingLength
		else
			err("feature inconnue : " .. tostring(f.kind))
			continue
		end
		if lo < 20 or hi > prep.length - 20 then
			err(f.id .. " trop près du départ/arrivée")
		end
		if f.halfWidth + f.taper > b.pisteHalfWidth then
			err(f.id .. " empiète sur le bord de piste (pas de ligne de contournement)")
		end
		for _, o in ipairs(spans) do
			if lo < o[2] + 30 and hi > o[1] - 30 then
				err(f.id .. " chevauche une autre feature (< 30 studs)")
			end
		end
		table.insert(spans, { lo, hi })
	end
	-- zones
	for _, z in ipairs(track.zones) do
		if not (z.s0 >= 0 and z.s1 <= prep.length and z.s0 < z.s1) then
			err(z.id .. " : s0/s1 invalides")
		end
		if not (z.lat0 < z.lat1 and z.lat0 >= -b.pisteHalfWidth and z.lat1 <= b.pisteHalfWidth) then
			err(z.id .. " : lat0/lat1 hors piste")
		end
		-- une ligne libre doit rester : la zone ne couvre pas toute la largeur
		if z.lat0 <= -b.pisteHalfWidth + 2 and z.lat1 >= b.pisteHalfWidth - 2 then
			err(z.id .. " couvre toute la piste (pas de ligne de contournement)")
		end
		for _, o in ipairs(spans) do
			if z.s0 < o[2] and z.s1 > o[1] then
				err(z.id .. " chevauche une feature")
			end
		end
	end
	-- snowpark : difficulté « snowpark » ssi champ park (zone de freestyle) ; au moins 3 sauts/bosses pour un parc
	if (track.difficulty == "snowpark") ~= (track.park ~= nil) then
		err("difficulty = snowpark et champ park vont ensemble")
	end
	if track.park then
		if type(track.park.zoneId) ~= "string" or not string.match(track.park.zoneId, "^[%w_]+$") then
			err("park.zoneId requis (identifiant sans espace : nom de la part FreestyleZone)")
		end
		if #track.features < 3 then
			err("un snowpark a au moins 3 reliefs (sauts/bosses)")
		end
	end
	-- portes de slalom (optionnelles)
	local gprev = -1
	for i, g in ipairs(track.gates or {}) do
		if not (g.s > gprev and g.s > 0 and g.s < prep.length and g.halfWidth > 0 and math.abs(g.offset or 0) + g.halfWidth <= b.pisteHalfWidth) then
			err("gates[" .. i .. "] invalide (s croissant dans ]0,longueur[, |offset| + halfWidth <= pisteHalfWidth)")
		end
		if i > 1 and g.s - gprev < 15 then
			err("gates[" .. i .. "] trop proche de la précédente (< 15 studs)")
		end
		gprev = g.s
	end
	-- objectifs : médailles décroissantes, temps plausibles
	local o = track.medals
	if not (o.gold < o.silver and o.silver < o.bronze) then
		err("medals : gold < silver < bronze requis")
	end
	if not (o.gold > 0 and o.bronze <= track.avgTimeSec * 2) then
		err("medals incohérentes avec avgTimeSec")
	end
	if type(track.reward) ~= "table" or type(track.reward.key) ~= "string" or track.reward.key == "" then
		err("reward.key (clé de Config/Rewards) manquante")
	end
	return errs
end

return TrackKit
