--!strict
-- ForestPlan : placement déterministe de la forêt par RÈGLES (module pur, testé sous Lune).
--   · limite des arbres selon l'altitude (épicéas bas, mélèzes au milieu, pins nains près de la limite, rien au-dessus),
--   · densité selon la pente, bosquets et clairières (bruit de valeur basse fréquence), lisières adoucies,
--   · corridors dégagés le long des pistes (zone jouable + marge) avec arbres renforcés en bordure, couloirs de remontée dégagés,
--   · aucun arbre dans le village, les plateaux, l'arène, ni hors du massif, souches / rochers / bois mort au pied de certains arbres.
-- Chaque maille de candidats dépend uniquement de (maille, graine) : un bloc se calcule seul, sans dépendre des autres.
-- `quality` (0..1) amincit uniformément (même tirage, seuil plus bas) : les arbres restants sont un sous-ensemble stable.
local ForestPlan = {}

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Hachage entier déterministe → [0, 1).
local function hash(ix: number, iz: number, seed: number, salt: number): number
	local h = (ix * 73856093 + iz * 19349663 + seed * 83492791 + salt * 2654435) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 13))
	h = (h * 1103515) % 4294967296 -- produit < 2^53 : exact
	h = bit32.bxor(h, bit32.rshift(h, 16))
	h = (h * 1664525) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 15))
	return h / 4294967296
end
ForestPlan.hash = hash

-- Bruit de valeur lissé, période `scale` studs.
local function noise(x: number, z: number, scale: number, seed: number, salt: number): number
	local fx, fz = x / scale, z / scale
	local ix, iz = math.floor(fx), math.floor(fz)
	local tx, tz = smooth(fx - ix), smooth(fz - iz)
	local a, b = hash(ix, iz, seed, salt), hash(ix + 1, iz, seed, salt)
	local c, d = hash(ix, iz + 1, seed, salt), hash(ix + 1, iz + 1, seed, salt)
	return (a + (b - a) * tx) + ((c + (d - c) * tx) - (a + (b - a) * tx)) * tz
end
ForestPlan.noise = noise

local INDEX_CELL = 32

-- Contexte : index spatial des zones interdites + hauteur du champ.
--   world.heightAt(x, z) → hauteur ou nil (hors massif)
--   world.tracks : { { samples = { {x, z}... }, half = demi-largeur jouable } }
--   world.lifts : { { bottom = {x, z}, top = {x, z}, half = demi-largeur du couloir } }
--   world.rects : { { x0, x1, z0, z1 } } (village, plateaux, arène)
function ForestPlan.context(world: any, P: any): any
	local points: { [number]: { { x: number, z: number, r: number, kind: string } } } = {}
	local function put(x: number, z: number, r: number, kind: string)
		local cx, cz = math.floor(x / INDEX_CELL), math.floor(z / INDEX_CELL)
		local key = cx * 100003 + cz
		local list = points[key]
		if not list then
			list = {}
			points[key] = list
		end
		table.insert(list, { x = x, z = z, r = r, kind = kind })
	end
	for _, t in ipairs(world.tracks) do
		for i = 1, #t.samples, 2 do -- un échantillon sur deux (pas de 8 studs si échantillonné tous les 4)
			put(t.samples[i].x, t.samples[i].z, t.half, "track")
		end
	end
	for _, l in ipairs(world.lifts) do
		local dx, dz = l.top.x - l.bottom.x, l.top.z - l.bottom.z
		local len = math.sqrt(dx * dx + dz * dz)
		local n = math.max(1, math.ceil(len / 8))
		for i = 0, n do
			put(l.bottom.x + dx * i / n, l.bottom.z + dz * i / n, l.half, "lift")
		end
	end
	return { world = world, P = P, points = points, seed = P.seed }
end

-- Distance au bord de la zone interdite la plus proche : (distance au bord de piste, distance au bord de couloir) — grandes valeurs si rien.
local function nearest(ctx: any, x: number, z: number): (number, number)
	local dTrack, dLift = 1e9, 1e9
	local cx, cz = math.floor(x / INDEX_CELL), math.floor(z / INDEX_CELL)
	local reach = 2 -- 64 studs : couvre edgeBand + marges
	for ix = cx - reach, cx + reach do
		for iz = cz - reach, cz + reach do
			local list = ctx.points[ix * 100003 + iz]
			if list then
				for _, p in ipairs(list) do
					local d = math.sqrt((p.x - x) ^ 2 + (p.z - z) ^ 2) - p.r
					if p.kind == "track" then
						if d < dTrack then
							dTrack = d
						end
					elseif d < dLift then
						dLift = d
					end
				end
			end
		end
	end
	return dTrack, dLift
end

local function inRects(rects: { any }, x: number, z: number, m: number): boolean
	for _, r in ipairs(rects) do
		if x > r.x0 - m and x < r.x1 + m and z > r.z0 - m and z < r.z1 + m then
			return true
		end
	end
	return false
end

local function tent(y: number, lo: number, peak: number, hi: number): number
	if y <= lo or y >= hi then
		return 0
	end
	if y < peak then
		return (y - lo) / (peak - lo)
	end
	return (hi - y) / (hi - peak)
end

-- Densité (0..1+) d'arbres en (x, z), hauteur y ; 0 = interdit. Retourne aussi la pente.
function ForestPlan.density(ctx: any, x: number, z: number, y: number, slope: number): number
	local P = ctx.P
	if slope > P.maxSlope then
		return 0
	end
	local line = 1 - smooth((y - P.treeLine.start) / (P.treeLine.finish - P.treeLine.start))
	if line <= 0 then
		return 0
	end
	if inRects(ctx.world.rects, x, z, P.rectMargin) then
		return 0
	end
	local dTrack, dLift = nearest(ctx, x, z)
	if dTrack < P.trackMargin or dLift < P.liftMargin then
		return 0
	end
	local d = P.baseDensity * line
	if slope > P.softSlope then
		d *= 1 - (slope - P.softSlope) / (P.maxSlope - P.softSlope)
	end
	local c = noise(x, z, P.clearing.scale, ctx.seed, 1)
	d *= smooth((c - (P.clearing.threshold - P.clearing.soft)) / (2 * P.clearing.soft)) -- clairières à lisière douce
	local g = noise(x, z, P.grove.scale, ctx.seed, 2)
	d *= 1 + P.grove.bonus * (g - 0.5) * 2
	if dTrack < P.trackMargin + P.edgeBand then
		d *= 1 + P.edgeBonus * (1 - (dTrack - P.trackMargin) / P.edgeBand) -- bordure de piste plus fournie
	end
	return math.max(d, 0)
end

local function pickSpecies(P: any, y: number, r: number): any?
	local total = 0
	local w = {}
	for i, sp in ipairs(P.species) do
		w[i] = tent(y, sp.min, sp.peak, sp.max)
		total += w[i]
	end
	if total <= 0 then
		return nil
	end
	local t = r * total
	for i, sp in ipairs(P.species) do
		t -= w[i]
		if t <= 0 then
			return sp
		end
	end
	return P.species[#P.species]
end

-- Arbres d'un bloc [x0, x1) × [z0, z1) : liste { x, y, z, species, model, scale, yaw, tilt, tiltYaw, companion? }.
function ForestPlan.chunk(ctx: any, x0: number, x1: number, z0: number, z1: number, quality: number?): { any }
	local P = ctx.P
	local q = math.clamp(quality or 1, 0, 1)
	local cell = P.cell
	local out = {}
	local ci0, ci1 = math.floor(x0 / cell), math.ceil(x1 / cell) - 1
	local cj0, cj1 = math.floor(z0 / cell), math.ceil(z1 / cell) - 1
	for ci = ci0, ci1 do
		for cj = cj0, cj1 do
			local x = (ci + 0.5) * cell + (hash(ci, cj, ctx.seed, 3) - 0.5) * 2 * P.jitter
			local z = (cj + 0.5) * cell + (hash(ci, cj, ctx.seed, 4) - 0.5) * 2 * P.jitter
			if x >= x0 and x < x1 and z >= z0 and z < z1 then
				local h = ctx.world.heightAt(x, z)
				if h then
					local hx = ctx.world.heightAt(x + 6, z)
					local hz = ctx.world.heightAt(x, z + 6)
					if hx and hz then
						local slope = math.sqrt((hx - h) ^ 2 + (hz - h) ^ 2) / 6
						local d = ForestPlan.density(ctx, x, z, h, slope)
						if d > 0 and hash(ci, cj, ctx.seed, 5) < math.min(d, 1) * q then
							local sp = pickSpecies(P, h, hash(ci, cj, ctx.seed, 6))
							if sp then
								local tree = {
									x = x,
									y = h,
									z = z,
									species = sp.id,
									model = sp.models[1 + math.floor(hash(ci, cj, ctx.seed, 7) * #sp.models) % #sp.models],
									scale = P.scale[1] + (P.scale[2] - P.scale[1]) * hash(ci, cj, ctx.seed, 8),
									yaw = hash(ci, cj, ctx.seed, 9) * 360,
									tilt = (hash(ci, cj, ctx.seed, 10) - 0.5) * 2 * P.tiltDeg,
									tiltYaw = hash(ci, cj, ctx.seed, 11) * 360,
									height = sp.height[1] + (sp.height[2] - sp.height[1]) * hash(ci, cj, ctx.seed, 12),
								}
								local c = hash(ci, cj, ctx.seed, 13)
								if c < P.companions.stump then
									tree.companion = "stump"
								elseif c < P.companions.stump + P.companions.rock then
									tree.companion = "rock"
								elseif c < P.companions.stump + P.companions.rock + P.companions.deadwood then
									tree.companion = "deadwood"
								end
								table.insert(out, tree)
							end
						end
					end
				end
			end
		end
	end
	return out
end

return ForestPlan
