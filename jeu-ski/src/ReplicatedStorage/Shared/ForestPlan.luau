--!strict
-- ForestPlan : planification déterministe de la forêt (bosquets, clairières, limite des arbres, lisières de pistes, sous-bois).
-- Module PUR (aucune dépendance Roblox, testé sous Lune). Le monde fournit : heightAt(x, z), clearance(x, z) = distance au plus proche obstacle
-- (piste, câble, gare, bâtiment, eau ; <= 0 dedans, nil = libre), rect = {x0, z0, x1, z1}.
-- `tick` (facultatif) est appelé après chaque cellule (16 studs) : l'appelant y rend la main quand son temps est écoulé. Il ne change
-- rien au résultat (même forêt, mêmes positions).
local ForestPlan = {}

export type Env = {
	heightAt: (number, number) -> number,
	clearance: ((number, number) -> number?)?,
	rect: { x0: number, z0: number, x1: number, z1: number },
	qualityScale: number?,
	tick: (() -> ())?,
}
export type Item = { model: string, x: number, y: number, z: number, yaw: number, scale: number, tilt: number, tiltYaw: number, kind: string }

-- PRNG déterministe (xorshift32) indépendant de la plateforme.
local function rng(seed: number)
	local s = (seed % 4294967296) + 1
	return function(): number
		s = bit32.bxor(s, bit32.lshift(s, 13) % 4294967296)
		s = bit32.bxor(s, bit32.rshift(s, 17))
		s = bit32.bxor(s, bit32.lshift(s, 5) % 4294967296)
		return (s % 4294967296) / 4294967296
	end
end
local function hash2(ix: number, iz: number, seed: number): number
	local h = bit32.bxor(ix * 374761393 % 4294967296, iz * 668265263 % 4294967296, seed * 2246822519 % 4294967296)
	h = bit32.bxor(h, bit32.rshift(h, 13)) * 1274126177 % 4294967296
	return bit32.bxor(h, bit32.rshift(h, 16)) / 4294967296
end
local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
local function vnoise(x: number, z: number, scale: number, seed: number): number
	local fx, fz = x / scale, z / scale
	local ix, iz = math.floor(fx), math.floor(fz)
	local u, v = smooth(fx - ix), smooth(fz - iz)
	local a, b = hash2(ix, iz, seed), hash2(ix + 1, iz, seed)
	local c, d = hash2(ix, iz + 1, seed), hash2(ix + 1, iz + 1, seed)
	return (a * (1 - u) + b * u) * (1 - v) + (c * (1 - u) + d * u) * v
end
local function fbm(x: number, z: number, scale: number, seed: number): number
	return (vnoise(x, z, scale, seed) * 0.6 + vnoise(x, z, scale * 0.5, seed + 7) * 0.3 + vnoise(x, z, scale * 0.25, seed + 13) * 0.1)
end
ForestPlan.noise = fbm

local function pick(weights: { [string]: number }, r: number, extra: ((string) -> number)?): string?
	local names = {}
	for name in weights do
		table.insert(names, name)
	end
	table.sort(names)
	local total = 0
	for _, n in names do
		total += weights[n] * (if extra then extra(n) else 1)
	end
	if total <= 0 then
		return nil
	end
	local t = r * total
	for _, n in names do
		t -= weights[n] * (if extra then extra(n) else 1)
		if t <= 0 then
			return n
		end
	end
	return names[#names]
end

local function bandFor(cfg: any, y: number): any
	for _, b in cfg.bands do
		if y <= b.maxY then
			return b
		end
	end
	return cfg.bands[#cfg.bands]
end

function ForestPlan.slope(env: Env, x: number, z: number): number
	local d = 6
	local dx = (env.heightAt(x + d, z) - env.heightAt(x - d, z)) / (2 * d)
	local dz = (env.heightAt(x, z + d) - env.heightAt(x, z - d)) / (2 * d)
	return math.sqrt(dx * dx + dz * dz)
end

-- Densité ∈ [0, 1] au point (x, z) : altitude, pente, bosquets, clairières, lisière.
-- `draw` (facultatif) : tirage que la densité doit dépasser pour qu'un arbre pousse. Dès qu'un majorant de la densité ne le dépasse plus, 0 est
-- renvoyé sans calculer la suite (pente = 4 hauteurs de terrain, dégagement = 1) : même décision, moins de calcul.
function ForestPlan.density(cfg: any, env: Env, x: number, z: number, draw: number?): (number, number)
	local y = env.heightAt(x, z)
	local tl = cfg.treeLine
	local line = tl.y + (fbm(x, z, 300, cfg.seed + 3) - 0.5) * 2 * tl.noise
	local alt = 1 - smooth((y - (line - tl.fade)) / tl.fade)
	if alt <= 0 then
		return 0, y
	end
	local c = cfg.clump
	local clump = c.floor + (1 - c.floor) * smooth((fbm(x, z, c.scale, cfg.seed + 11) - c.threshold) / c.softness + 0.5)
	local cl = cfg.clearing
	local clearing = 1 - smooth((fbm(x, z, cl.scale, cfg.seed + 29) - cl.threshold) / cl.softness + 0.5)
	local boost = math.max(cfg.edge.boost, 1) * (1 + 1e-9) -- majorant de la surdensité de lisière (marge d'arrondi)
	if draw and alt * clump * clearing * boost <= draw then
		return 0, y
	end
	local s = ForestPlan.slope(env, x, z)
	local sl = 1 - smooth((s - cfg.slope.full) / (cfg.slope.none - cfg.slope.full))
	if sl <= 0 or (draw and alt * sl * clump * clearing * boost <= draw) then
		return 0, y
	end
	local dens = alt * sl * clump * clearing
	local e = cfg.edge
	local dist = if env.clearance then env.clearance(x, z) else nil
	if dist then
		if dist <= e.margin then
			return 0, y
		end
		local t = (dist - e.margin) / e.width
		if t < 1 then
			dens = math.min(1, dens * (1 + (e.boost - 1) * (1 - t)))
		end
	end
	return dens, y
end

function ForestPlan.generate(cfg: any, env: Env): { Item }
	local items: { Item } = {}
	local cell = cfg.cell
	local rect = env.rect
	local cap = math.floor(cfg.maxTrees * (env.qualityScale or 1))
	local tick = env.tick
	local grid: { [number]: { { number } } } = {}
	local gsize = cfg.spacing.max
	local function key(ix: number, iz: number): number
		return ix * 73856093 + iz * 19349663
	end
	local function farEnough(x: number, z: number, r: number): boolean
		local gx, gz = math.floor(x / gsize), math.floor(z / gsize)
		for ox = -1, 1 do
			for oz = -1, 1 do
				local list = grid[key(gx + ox, gz + oz)]
				if list then
					for _, p in list do
						local dx, dz = p[1] - x, p[2] - z
						local m = math.max(r, p[3])
						if dx * dx + dz * dz < m * m then
							return false
						end
					end
				end
			end
		end
		return true
	end
	local function register(x: number, z: number, r: number)
		local k = key(math.floor(x / gsize), math.floor(z / gsize))
		local list = grid[k]
		if not list then
			list = {}
			grid[k] = list
		end
		table.insert(list, { x, z, r })
	end
	local ix0, ix1 = math.floor(rect.x0 / cell), math.floor(rect.x1 / cell)
	local iz0, iz1 = math.floor(rect.z0 / cell), math.floor(rect.z1 / cell)
	for ix = ix0, ix1 do
		for iz = iz0, iz1 do
			if #items >= cap * 3 then
				break
			end
			if tick then
				tick()
			end
			local r = rng(math.floor(hash2(ix, iz, cfg.seed) * 4294967295))
			local x = (ix + r()) * cell
			local z = (iz + r()) * cell
			if x >= rect.x0 and x <= rect.x1 and z >= rect.z0 and z <= rect.z1 then
				local draw = r()
				local dens, y = ForestPlan.density(cfg, env, x, z, draw)
				if dens > 0 and draw < dens then
					local sp = cfg.spacing
					local gap = sp.min + (1 - dens) * (sp.max - sp.min)
					if farEnough(x, z, gap) then
						local band = bandFor(cfg, y)
						local moist = fbm(x, z, 700, cfg.seed + 41)
						local model = pick(band.trees, r(), function(n: string): number
							if string.find(n, "Spruce") or string.find(n, "Fir") then
								return 0.6 + moist
							elseif string.find(n, "Birch") or string.find(n, "Pine") or string.find(n, "Larch") then
								return 1.6 - moist
							end
							return 1
						end)
						if model then
							local high = math.clamp((y - (cfg.treeLine.y - cfg.treeLine.fade)) / cfg.treeLine.fade, 0, 1)
							local sc = cfg.scale
							local scale = (sc.min + (sc.max - sc.min) * r()) * (1 - high * (1 - sc.highMin))
							register(x, z, gap)
							table.insert(items, { model = model, x = x, y = y, z = z, yaw = r() * math.pi * 2, scale = scale, tilt = r() * cfg.tilt, tiltYaw = r() * math.pi * 2, kind = "tree" })
							-- sous-bois
							local u = cfg.undergrowth
							if r() < u.chance then
								local under = pick(band.under, r())
								if under then
									local a = r() * math.pi * 2
									local d = u.radius[1] + (u.radius[2] - u.radius[1]) * r()
									local ux, uz = x + math.cos(a) * d, z + math.sin(a) * d
									local cd = if env.clearance then env.clearance(ux, uz) else nil
									if (not cd or cd > cfg.edge.margin) and ux >= rect.x0 and ux <= rect.x1 and uz >= rect.z0 and uz <= rect.z1 then
										table.insert(
											items,
											{ model = under, x = ux, y = env.heightAt(ux, uz), z = uz, yaw = r() * math.pi * 2, scale = 0.8 + 0.5 * r(), tilt = 0, tiltYaw = 0, kind = "under" }
										)
									end
								end
							end
						end
					end
				end
			end
		end
	end
	if #items > cap then
		-- amincissement uniforme et déterministe (pas de coupe géographique) puis retour à l'ordre d'origine
		local order = {}
		for i = 1, #items do
			order[i] = { i, hash2(i, cap, cfg.seed + 97) }
		end
		table.sort(order, function(a, b)
			return a[2] < b[2]
		end)
		local keep = {}
		for i = 1, cap do
			keep[order[i][1]] = true
		end
		local out: { Item } = {}
		for i, it in items do
			if keep[i] then
				table.insert(out, it)
			end
		end
		return out
	end
	return items
end

-- Variante de modèle selon la distance à la caméra (nil = ne pas afficher).
function ForestPlan.modelFor(cfg: any, model: string, distance: number): string?
	if distance > cfg.lod.cull then
		return nil
	end
	local has = cfg.hasLod[model]
	if not has then
		return model
	end
	if distance > cfg.lod.lod2 and has == true then
		return model .. "_LOD2"
	end
	if distance > cfg.lod.lod1 then
		return model .. "_LOD1"
	end
	return model
end

-- Niveau de détail d'une variante : 0 = complet, 1 = _LOD1, 2 = _LOD2.
function ForestPlan.lodLevel(variant: string): number
	local suffix = string.sub(variant, -5)
	return if suffix == "_LOD2" then 2 elseif suffix == "_LOD1" then 1 else 0
end

-- Variante à afficher pour un arbre DÉJÀ posé (`current`) quand la caméra bouge : plus de détail tout de suite, moins de détail seulement une
-- fois nettement plus loin (`band` studs au-delà du seuil). Hors du rayon (nil) : la variante posée reste jusqu'au retrait du bloc.
function ForestPlan.refreshVariant(cfg: any, model: string, distance: number, current: string, band: number): string
	local want = ForestPlan.modelFor(cfg, model, distance)
	if want == nil or want == current then
		return current
	end
	if ForestPlan.lodLevel(want) < ForestPlan.lodLevel(current) then
		return want
	end
	local settled = ForestPlan.modelFor(cfg, model, math.max(distance - band, 0))
	return if settled and ForestPlan.lodLevel(settled) > ForestPlan.lodLevel(current) then settled else current
end

-- Regroupe en chunks carrés (streaming : n'instancier que les chunks proches).
function ForestPlan.chunk(items: { Item }, size: number): { [string]: { Item } }
	local out: { [string]: { Item } } = {}
	for _, it in items do
		local k = math.floor(it.x / size) .. ":" .. math.floor(it.z / size)
		local list = out[k]
		if not list then
			list = {}
			out[k] = list
		end
		table.insert(list, it)
	end
	return out
end

return ForestPlan
