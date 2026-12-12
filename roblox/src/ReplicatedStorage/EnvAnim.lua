-- ModuleScript : ReplicatedStorage/Shared/EnvAnim (lot 25 : environnement vivant, P3-6 eau vivante et P3-8 animations d'environnement).
-- Logique PURE (aucun service Roblox, testée hors de Roblox par tests/envanim.luau) : qui anime-t-on, de combien, avec quels plafonds ; le script
-- client StarterPlayerScripts/EnvAnim.client.lua n'est qu'un « hôte » qui lit et écrit les objets réels (CFrame, Texture, émetteurs, anneaux).
--   * Décor qui bouge : herbe, fleurs, feuillage, drapeaux, auvents, paille : on modifie la CFrame d'objets EXISTANTS (aucune Part de carte ajoutée),
--     rotation autour d'un pivot (pied de la touffe, bas du feuillage, bord du drapeau) ; remise EXACTE de la CFrame d'origine hors rayon et à l'arrêt.
--   * Eau vivante : texture qui défile (sens du courant de la rivière = ordre des points de Config.Map2.rivers), reflet qui varie légèrement ;
--     éclaboussure + anneau à l'entrée / sortie de l'eau (joueurs et pets suiveurs), sillage en nageant vite. Détection par la vraie carte (MapGeo),
--     ponts et pontons ignorés.
--   * Particules : fumée des cheminées, brume de fontaine et de cascade, pollen (jour) / lucioles (nuit), poussière sous les pas : <= 5 émetteurs.
-- Plafonds (desktop / mobile ou qualité basse) : 20 / 10 Hz, rayon 90 / 55 studs, 60 / 22 objets animés, 5 / 3 émetteurs, 6 / 4 anneaux.
-- Style compatible Lua 5.x (tests sous lupa) : ni affectation composée, ni saut de boucle, ni arc tangente à deux arguments.
local EnvAnim = {}

local TAU = 2 * math.pi

local DEFAULTS = {
	enabled = true,
	hz = 20, hzLow = 10, radius = 90, radiusLow = 55, maxObjects = 60, maxObjectsLow = 22,
	maxEmitters = 5, maxEmittersLow = 3, maxRings = 6, maxRingsLow = 4, maxWater = 8, maxWaterLow = 4,
	reselect = 0.5, reselectLow = 1.0, scanPerTick = 400, maxEntities = 16,
}

local function num(v, d)
	if type(v) == "number" and v == v then
		return v
	end
	return d
end

-- Réglages normalisés (valeurs par défaut si Config.ENV_ANIM manque ou est incomplet).
function EnvAnim.cfg(Config)
	local src = (type(Config) == "table" and type(Config.ENV_ANIM) == "table") and Config.ENV_ANIM or {}
	local c = {}
	for k, v in pairs(DEFAULTS) do
		c[k] = num(src[k], v)
	end
	c.enabled = src.enabled ~= false and type(Config) == "table" and type(Config.ENV_ANIM) == "table"
	c.names = type(src.names) == "table" and src.names or {}
	c.drop = type(src.drop) == "table" and src.drop or {}
	c.kinds = type(src.kinds) == "table" and src.kinds or {}
	c.wind = type(src.wind) == "table" and src.wind or { x = 1, z = 0 }
	c.water = type(src.water) == "table" and src.water or {}
	c.sources = type(src.sources) == "table" and src.sources or {}
	c.dust = type(src.dust) == "table" and src.dust or {}
	c.ambient = type(src.ambient) == "table" and src.ambient or {}
	c.priority = type(src.priority) == "table" and src.priority or { "splash", "ambient", "dust", "source" }
	return c
end

-- Plafonds selon l'appareil : low = mobile ou qualité graphique basse.
function EnvAnim.caps(Config, low)
	local c = EnvAnim.cfg(Config)
	local function pick(a, b)
		return low and c[b] or c[a]
	end
	local hz = math.min(20, math.max(1, pick("hz", "hzLow")))
	return {
		low = low == true, hz = hz, dt = 1 / hz, radius = pick("radius", "radiusLow"), maxObjects = pick("maxObjects", "maxObjectsLow"),
		maxEmitters = math.min(5, pick("maxEmitters", "maxEmittersLow")), maxRings = math.min(6, pick("maxRings", "maxRingsLow")),
		maxWater = pick("maxWater", "maxWaterLow"), reselect = pick("reselect", "reselectLow"), scanPerTick = c.scanPerTick, maxEntities = c.maxEntities,
	}
end

-- Sorte d'objet animé d'après son nom (table Config.ENV_ANIM.names) et sa taille ; nil = pas animé.
function EnvAnim.classify(cfg, name, size)
	local kind = type(name) == "string" and cfg.names[name] or nil
	if not kind then
		return nil
	end
	local k = cfg.kinds[kind]
	if type(k) ~= "table" then
		return nil
	end
	if type(size) == "table" then
		local m = math.max(num(size.X, 0), num(size.Y, 0), num(size.Z, 0))
		if m <= 0 or m > num(k.maxSize, 20) then
			return nil
		end
	end
	return kind
end

-- Déphasage stable d'un objet (même position -> même phase : la tige et la tête d'une fleur bougent ensemble).
function EnvAnim.phase(x, z)
	local v = (num(x, 0) * 12.9898 + num(z, 0) * 78.233) % TAU
	if v < 0 then
		v = v + TAU
	end
	return v
end

local function windDir(cfg)
	local wx, wz = num(cfg.wind.x, 1), num(cfg.wind.z, 0)
	local m = math.sqrt(wx * wx + wz * wz)
	if m < 1e-6 then
		return 1, 0
	end
	return wx / m, wz / m
end
EnvAnim.windDir = windDir

-- Rafale lente qui parcourt la carte dans le sens du vent (multiplicateur autour de 1).
function EnvAnim.gust(cfg, t, x, z)
	local wx, wz = windDir(cfg)
	local g = num(cfg.wind.gust, 0.25)
	local along = num(x, 0) * wx + num(z, 0) * wz
	return 1 - g + g * (0.5 + 0.5 * math.sin(num(cfg.wind.gustSpeed, 0.35) * t * TAU - along * 0.02))
end

-- Mouvement d'un objet à l'instant t : rotation `angle` (radians) autour de l'axe unitaire `axis` passant par `pivot`.
-- info = { kind, x, y, z, h (hauteur), pivot = {x, y, z} facultatif, phase facultative }. Le pivot par défaut est le pied de l'objet
-- (y - h / 2 - drop). Drapeaux : axe vertical (ils battent) ; autres : axe horizontal perpendiculaire au vent (ils ploient), avec un léger roulis.
function EnvAnim.motion(cfg, info, t)
	local k = cfg.kinds[info.kind] or {}
	local amp, w = num(k.amp, 0.05), num(k.w, 2)
	local ph = info.phase or EnvAnim.phase(info.x, info.z)
	local s = math.sin(w * t + ph) * 0.65 + math.sin(2.3 * w * t + 1.7 * ph) * 0.35
	local angle = amp * s * EnvAnim.gust(cfg, t, info.x, info.z)
	local pv = info.pivot
	if not pv then
		pv = { x = info.x, y = num(info.y, 0) - num(info.h, 0) / 2 - num(info.drop, 0), z = info.z }
	end
	if info.kind == "flag" then
		return { axis = { x = 0, y = 1, z = 0 }, angle = angle, pivot = pv }
	end
	local wx, wz = windDir(cfg)
	-- axe = haut x vent (le sommet part dans le sens du vent) + roulis (composante le long du vent)
	local roll = 0.3 * math.sin(0.7 * w * t + 2.1 * ph)
	local ax, az = wz + wx * roll, -wx + wz * roll
	local m = math.sqrt(ax * ax + az * az)
	return { axis = { x = ax / m, y = 0, z = az / m }, angle = angle, pivot = pv }
end

---------------------------------------------------------------- Eau (MapGeo)
-- Le point (x, z) est-il sur un pont (emprise rectangulaire, marge 0,5) ?
function EnvAnim.onBridge(G, x, z)
	if type(G) ~= "table" or type(G.bridges) ~= "table" then
		return false
	end
	for _, b in ipairs(G.bridges) do
		local hw, hl = num(b.w, 0) / 2 + 0.5, num(b.len, 0) / 2 + 0.5
		local dx, dz = math.abs(x - num(b.x, 0)), math.abs(z - num(b.z, 0))
		if b.axis == "EW" then
			dx, dz = dz, dx
		end
		if dx <= hw and dz <= hl then
			return true
		end
	end
	return false
end

-- Hauteur de surface de l'eau nommée (fontaine plus haute).
function EnvAnim.surfaceY(cfg, name)
	if name == "Fountain" then
		return num(cfg.water.fountainY, 1.3)
	end
	return num(cfg.water.surfaceY, 0.95)
end

-- Dans l'eau ? (inWater, nom, surface). Hors de l'eau sur un pont, un ponton, ou les pieds au-dessus de la surface + footClear.
-- G = MapGeo.new(Config) ou nil (carte sans eau : jamais dans l'eau, sans erreur).
function EnvAnim.waterAt(cfg, G, x, z, footY)
	if type(G) ~= "table" or type(G.waterEdgeDist) ~= "function" or type(x) ~= "number" or type(z) ~= "number" or x ~= x or z ~= z then
		return false, nil, nil
	end
	local okD, d, name = pcall(G.waterEdgeDist, x, z, false)
	if not okD or type(d) ~= "number" or d >= 0 then
		return false, nil, nil
	end
	if (type(G.onDock) == "function" and G.onDock(x, z)) or EnvAnim.onBridge(G, x, z) then
		return false, nil, nil
	end
	local surf = EnvAnim.surfaceY(cfg, name)
	if type(footY) == "number" and footY > surf + num(cfg.water.footClear, 1.4) then
		return false, nil, nil
	end
	return true, name, surf
end

-- Sens du courant (unitaire, x z) d'une eau nommée près de (x, z) : rivière = segment le plus proche dans l'ordre de ses points ; lac, douve : dérive
-- lente dans le sens du vent (vitesse lakeScroll / scroll) ; fontaine, cascade : aucun défilement (0, 0). Retourne aussi la vitesse (studs/s).
function EnvAnim.flowAt(cfg, Config, name, x, z)
	local W = cfg.water
	local M = type(Config) == "table" and Config.Map2 or nil
	if type(M) == "table" and type(M.rivers) == "table" then
		for _, rv in ipairs(M.rivers) do
			if rv.name == name and type(rv.pts) == "table" and #rv.pts >= 2 then
				local best, bx, bz = math.huge, 0, 0
				for k = 1, #rv.pts - 1 do
					local a, b = rv.pts[k], rv.pts[k + 1]
					local dx, dz = b[1] - a[1], b[2] - a[2]
					local len2 = dx * dx + dz * dz
					if len2 > 0 then
						local tt = math.max(0, math.min(1, ((x - a[1]) * dx + (z - a[2]) * dz) / len2))
						local qx, qz = a[1] + dx * tt, a[2] + dz * tt
						local d = (x - qx) ^ 2 + (z - qz) ^ 2
						if d < best then
							local l = math.sqrt(len2)
							best, bx, bz = d, dx / l, dz / l
						end
					end
				end
				local sign = num(W.flowSign, 1)
				return bx * sign, bz * sign, num(W.scroll, 1.2)
			end
		end
	end
	if name == "Fountain" or name == "Waterfall" then
		return 0, 0, 0
	end
	local wx, wz = windDir(cfg)
	return wx, wz, num(W.lakeScroll, 0.35)
end

-- Variation de reflet (ajoutée au reflet d'origine) : faible, lente.
function EnvAnim.reflect(cfg, t, ph)
	return num(cfg.water.reflAmp, 0.04) * math.sin(num(cfg.water.reflW, 0.6) * t + (ph or 0))
end

-- Mode d'ambiance selon l'heure (Lighting.ClockTime) : "pollen" le jour, "fireflies" la nuit, nil entre les deux.
function EnvAnim.ambientMode(cfg, clock)
	clock = num(clock, 14) % 24
	local A = cfg.ambient
	local function inRange(r)
		if type(r) ~= "table" then
			return false
		end
		local a, b = num(r.from, 0), num(r.to, 0)
		if a <= b then
			return clock >= a and clock < b
		end
		return clock >= a or clock < b
	end
	if inRange(A.fireflies or { from = 19, to = 5.5 }) then
		return "fireflies"
	end
	if inRange(A.pollen or { from = 7, to = 18 }) then
		return "pollen"
	end
	return nil
end

-- Poussière sous les pas : sol poussiéreux (FloorMaterial, nom d'Enum.Material sans préfixe), vitesse suffisante, pas dans l'eau.
function EnvAnim.dusty(cfg, floor, speed, inWater)
	if inWater or num(speed, 0) < num(cfg.dust.minSpeed, 8) or type(floor) ~= "string" then
		return false
	end
	local f = floor:match("([%w]+)$") or floor
	for _, m in ipairs(cfg.dust.floors or {}) do
		if m == f then
			return true
		end
	end
	return false
end

---------------------------------------------------------------- Sélection
local function d2(a, cam)
	local dx, dy, dz = a.x - cam.x, (a.y or cam.y) - cam.y, a.z - cam.z
	return dx * dx + dy * dy + dz * dz
end

-- Les `max` éléments les plus proches à moins de `radius` (rayon élargi de `keepPad` pour ceux déjà actifs : pas de clignotement au bord).
-- items = { [obj] = info } ; active = { [obj] = ... } ; retour : liste triée d'objets.
function EnvAnim.select(items, cam, radius, max, active, keepPad)
	local list = {}
	if not cam or max <= 0 then
		return list
	end
	local r2, k2 = radius * radius, (radius + (keepPad or 0)) ^ 2
	for obj, info in pairs(items) do
		local dd = d2(info, cam) - (info.r or 0) ^ 2
		local lim = (active and active[obj]) and k2 or r2
		if dd <= lim then
			list[#list + 1] = { obj = obj, d = dd }
		end
	end
	table.sort(list, function(a, b)
		return a.d < b.d
	end)
	local out = {}
	for i = 1, math.min(max, #list) do
		out[i] = list[i].obj
	end
	return out
end

---------------------------------------------------------------- Directeur (une boucle, un pas par tick)
-- host : fonctions fournies par le client (ou par un test) :
--   camera() -> {x, y, z} | nil ; clock() -> heure du jour ; localState() -> {x, y, z, speed, floor, footY} | nil
--   entities() -> { {key, x, z, footY, speed, dx, dz} } (joueurs et pets suiveurs proches)
--   read(obj) -> rest ; write(obj, rest, motion) ; restore(obj, rest) ; moved(obj, lastWritten) -> bool (déplacé par quelqu'un d'autre) ; alive(obj)
--   waterRead(w) -> rest ; waterWrite(w, rest, info, t, refl) ; waterRestore(w, rest)
--   emitterMake() ; emitterSet(e, kind) ; emitterPlace(e, x, y, z, on) ; emitterBurst(e, x, y, z, n) ; emitterDestroy(e)
--   ringMake() ; ringSet(r, x, y, z, size, alpha) ; ringHide(r) ; ringDestroy(r)
function EnvAnim.newDirector(Config, host, low, G)
	local cfg = EnvAnim.cfg(Config)
	local caps = EnvAnim.caps(Config, low)
	local D = { cfg = cfg, caps = caps, G = G, stopped = false, paused = false }
	local items, waters, sources = {}, {}, {} -- obj -> info
	local active = {} -- obj -> { rest, written }
	local wActive = {} -- eau -> rest
	local emitters = {} -- { e, role, kind }
	local rings = {} -- { r, born, life, x, y, z, s0, s1, live }
	local swim = {} -- clé d'entité -> { wet, wake, seen }
	local lastSel = -math.huge
	local splashUntil = -math.huge
	local pendingBursts = {}
	D.items, D.active, D.waters, D.wActive, D.sources, D.emitters, D.rings, D.swim = items, active, waters, wActive, sources, emitters, rings, swim

	function D.addCandidate(obj, info)
		if obj ~= nil and type(info) == "table" and info.kind then
			items[obj] = info
		end
	end
	function D.removeCandidate(obj)
		local a = active[obj]
		if a then
			pcall(host.restore, obj, a.rest)
			active[obj] = nil
		end
		items[obj] = nil
	end
	function D.addWater(w, info)
		if w ~= nil and type(info) == "table" then
			info.phase = info.phase or EnvAnim.phase(info.x, info.z)
			waters[w] = info
		end
	end
	function D.addSource(s, info)
		if s ~= nil and type(info) == "table" and (info.kind == "smoke" or info.kind == "mist") then
			sources[s] = info
		end
	end

	local function count(t)
		local n = 0
		for _ in pairs(t) do
			n = n + 1
		end
		return n
	end

	local function release(obj)
		local a = active[obj]
		if a then
			if host.alive == nil or host.alive(obj) then
				host.restore(obj, a.rest)
			end
			active[obj] = nil
		end
	end

	local function releaseWater(w)
		local r = wActive[w]
		if r ~= nil then
			if host.alive == nil or host.alive(w) then
				host.waterRestore(w, r)
			end
			wActive[w] = nil
		end
	end

	local function reselect(cam)
		local keep = {}
		for _, obj in ipairs(EnvAnim.select(items, cam, caps.radius, caps.maxObjects, active, 6)) do
			keep[obj] = true
		end
		for obj in pairs(active) do
			if not keep[obj] then
				release(obj)
			end
		end
		for obj in pairs(keep) do
			if not active[obj] and (host.alive == nil or host.alive(obj)) then
				active[obj] = { rest = host.read(obj) }
			end
		end
		local wKeep = {}
		for _, w in ipairs(EnvAnim.select(waters, cam, caps.radius, caps.maxWater, wActive, 6)) do
			wKeep[w] = true
		end
		for w in pairs(wActive) do
			if not wKeep[w] then
				releaseWater(w)
			end
		end
		for w in pairs(wKeep) do
			if wActive[w] == nil and (host.alive == nil or host.alive(w)) then
				wActive[w] = host.waterRead(w)
			end
		end
	end

	---------------------------------------------------------------- anneaux (plafond strict)
	local function ringAt(t, x, y, z, s0, s1, life)
		local slot = nil
		for _, r in ipairs(rings) do
			if not r.live then
				slot = r
				break
			end
		end
		if not slot then
			if #rings < caps.maxRings then
				slot = { r = host.ringMake() }
				rings[#rings + 1] = slot
			else
				for _, r in ipairs(rings) do -- le plus ancien est recyclé
					if not slot or r.born < slot.born then
						slot = r
					end
				end
			end
		end
		if not slot or slot.r == nil then
			return
		end
		slot.live, slot.born, slot.life, slot.x, slot.y, slot.z, slot.s0, slot.s1 = true, t, life, x, y, z, s0, s1
	end
	D.ringAt = ringAt

	local function stepRings(t)
		for _, r in ipairs(rings) do
			if r.live then
				local p = (t - r.born) / math.max(0.05, r.life)
				if p >= 1 or p < 0 then
					r.live = false
					host.ringHide(r.r)
				else
					local e = 1 - (1 - p) * (1 - p)
					host.ringSet(r.r, r.x, r.y, r.z, r.s0 + (r.s1 - r.s0) * e, 0.35 + 0.65 * p)
				end
			end
		end
	end

	---------------------------------------------------------------- baignade : entrée / sortie, sillage
	local function stepSwim(t, cam)
		local W = cfg.water
		local list = host.entities and host.entities() or {}
		local n = 0
		for _, e in ipairs(list) do
			if n >= caps.maxEntities then
				break
			end
			if type(e) == "table" and e.key ~= nil and type(e.x) == "number" and type(e.z) == "number" and (not cam or (e.x - cam.x) ^ 2 + (e.z - cam.z) ^ 2 <= caps.radius * caps.radius) then
				n = n + 1
				local wet, _, surf = EnvAnim.waterAt(cfg, G, e.x, e.z, e.footY)
				local st = swim[e.key]
				if st == nil then
					swim[e.key] = { wet = wet, wake = t, seen = t } -- première observation : aucun effet (pas d'éclaboussure à l'arrivée)
				else
					st.seen = t
					local sy = surf or EnvAnim.surfaceY(cfg, nil)
					if wet ~= st.wet then
						st.wet = wet
						pendingBursts[#pendingBursts + 1] = { x = e.x, y = sy, z = e.z, n = num(W.splashCount, 14) }
						splashUntil = t + 2
						local sr = W.splashRing or { 3, 10 }
						ringAt(t, e.x, sy, e.z, sr[1], sr[2], num(W.ringLife, 1.2) * 1.2)
						st.wake = t
					elseif wet and num(e.speed, 0) >= num(W.wakeSpeed, 9) and t - st.wake >= num(W.wakeInterval, 0.35) then
						st.wake = t
						local back = 1.2
						local rs = W.ringSize or { 2, 7 }
						ringAt(t, e.x - num(e.dx, 0) * back, sy, e.z - num(e.dz, 0) * back, rs[1], rs[2], num(W.ringLife, 1.2))
					end
				end
			end
		end
		for key, st in pairs(swim) do
			if t - st.seen > 2 then
				swim[key] = nil
			end
		end
	end

	---------------------------------------------------------------- émetteurs (plafond strict, priorités)
	local function stepEmitters(t, cam)
		local want = {} -- { role, kind, x, y, z }
		local me = host.localState and host.localState() or nil
		local meWet = false
		if me then
			meWet = (EnvAnim.waterAt(cfg, G, me.x, me.z, me.footY))
		end
		local srcList = cam and EnvAnim.select(sources, cam, caps.radius, caps.maxEmitters, nil, 0) or {}
		for _, role in ipairs(cfg.priority) do
			if role == "splash" and (t < splashUntil or #pendingBursts > 0) then
				want[#want + 1] = { role = "splash", kind = "splash" }
			elseif role == "ambient" and me and not meWet then
				local mode = EnvAnim.ambientMode(cfg, host.clock and host.clock() or 14)
				if mode then
					want[#want + 1] = { role = "ambient", kind = mode, x = me.x, y = (me.footY or me.y) + 3, z = me.z }
				end
			elseif role == "dust" and me and EnvAnim.dusty(cfg, me.floor, me.speed, meWet) then
				want[#want + 1] = { role = "dust", kind = "dust", x = me.x, y = (me.footY or me.y) + 0.2, z = me.z }
			elseif role == "source" then
				for i, s in ipairs(srcList) do
					local info = sources[s]
					want[#want + 1] = { role = "source" .. i, kind = info.kind, x = info.x, y = info.y, z = info.z }
				end
			end
		end
		local used = {}
		local final = {}
		for i = 1, math.min(#want, caps.maxEmitters) do
			final[i] = want[i]
		end
		-- même rôle et même sorte qu'avant : on garde l'émetteur (aucune reconfiguration)
		for _, w in ipairs(final) do
			for _, em in ipairs(emitters) do
				if not used[em] and em.role == w.role and em.kind == w.kind then
					used[em], w.em = true, em
					break
				end
			end
		end
		for _, w in ipairs(final) do
			if not w.em then
				for _, em in ipairs(emitters) do
					if not used[em] then
						used[em], w.em = true, em
						break
					end
				end
				if not w.em and #emitters < caps.maxEmitters then
					local em = { e = host.emitterMake() }
					emitters[#emitters + 1] = em
					used[em], w.em = true, em
				end
				if w.em then
					w.em.role, w.em.kind = w.role, w.kind
					host.emitterSet(w.em.e, w.kind)
				end
			end
		end
		for _, em in ipairs(emitters) do
			if not used[em] and em.role ~= nil then
				host.emitterPlace(em.e, 0, -500, 0, false)
				em.role, em.kind = nil, nil
			end
		end
		for _, w in ipairs(final) do
			if w.em then
				if w.kind == "splash" then
					for _, b in ipairs(pendingBursts) do
						host.emitterBurst(w.em.e, b.x, b.y, b.z, b.n)
					end
				else
					host.emitterPlace(w.em.e, w.x, w.y, w.z, true)
				end
			end
		end
		pendingBursts = {}
	end

	---------------------------------------------------------------- pas principal
	function D.step(t)
		if D.stopped or D.paused then
			return
		end
		local cam = host.camera()
		if cam and t - lastSel >= caps.reselect then
			lastSel = t
			reselect(cam)
		end
		for obj, a in pairs(active) do
			local info = items[obj]
			if not info or (host.alive ~= nil and not host.alive(obj)) then
				active[obj] = nil
			elseif a.written ~= nil and host.moved ~= nil and host.moved(obj, a.written) then
				active[obj] = nil -- déplacé par le serveur ou un autre script : on le laisse tel quel (sa nouvelle place devient la référence)
				items[obj] = nil
			else
				a.written = host.write(obj, a.rest, EnvAnim.motion(cfg, info, t))
			end
		end
		for w, rest in pairs(wActive) do
			local info = waters[w]
			if not info or (host.alive ~= nil and not host.alive(w)) then
				wActive[w] = nil
			else
				host.waterWrite(w, rest, info, t, EnvAnim.reflect(cfg, t, info.phase))
			end
		end
		stepSwim(t, cam)
		stepRings(t)
		stepEmitters(t, cam)
	end

	-- Pause (attribut EnvAnimOff) : tout est remis en place, émetteurs coupés, anneaux cachés ; reprise possible.
	function D.pause()
		if D.paused then
			return
		end
		D.paused = true
		for obj in pairs(active) do
			release(obj)
		end
		for w in pairs(wActive) do
			releaseWater(w)
		end
		for _, em in ipairs(emitters) do
			host.emitterPlace(em.e, 0, -500, 0, false)
			em.role, em.kind = nil, nil
		end
		for _, r in ipairs(rings) do
			if r.live then
				r.live = false
				host.ringHide(r.r)
			end
		end
		lastSel = -math.huge
	end
	function D.resume()
		D.paused = false
	end

	-- Arrêt définitif : remise en place exacte de tout ce qui a été touché, émetteurs et anneaux détruits.
	function D.stop()
		D.pause()
		D.stopped = true
		for _, em in ipairs(emitters) do
			pcall(host.emitterDestroy, em.e)
		end
		for _, r in ipairs(rings) do
			pcall(host.ringDestroy, r.r)
		end
		for i = #emitters, 1, -1 do
			emitters[i] = nil
		end
		for i = #rings, 1, -1 do
			rings[i] = nil
		end
	end

	function D.stats()
		local live = 0
		for _, r in ipairs(rings) do
			if r.live then
				live = live + 1
			end
		end
		local on = 0
		for _, em in ipairs(emitters) do
			if em.role ~= nil then
				on = on + 1
			end
		end
		return { animated = count(active), water = count(wActive), emitters = #emitters, emittersOn = on, rings = #rings, ringsLive = live, candidates = count(items), sources = count(sources) }
	end

	return D
end

return EnvAnim
