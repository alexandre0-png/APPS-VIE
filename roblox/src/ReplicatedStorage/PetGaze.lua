-- ModuleScript : ReplicatedStorage/Shared/PetGaze   (lot 26, G_SUIVI_DEMANDES P3-5 : « des pets qui regardent le joueur »)
-- Logique PURE (aucun service Roblox, testée hors de Roblox par tests/lot26.luau). Le script client StarterPlayerScripts/PetGaze.client.lua n'est qu'un hôte :
--   * une SEULE boucle à cfg.hz (<= 10 Hz) choisit les pets qui regardent (directeur ci-dessous) : pets de base (balise Bob) et suiveurs à l'arrêt, dans le
--     rayon autour du joueur local, les plus proches d'abord, au plus maxObjects (mobile : maxObjectsLow) ; elle pose sur chacun l'attribut LOCAL
--     « GazeAt » (Vector3, position du joueur) et le retire aux autres (attribut posé côté client : jamais répliqué, aucun coût réseau) ;
--   * les boucles EXISTANTES qui déplacent déjà le modèle (respiration Bob et suivi des suiveurs de Client.client.lua) y lisent la cible et appliquent un
--     lacet LISSÉ (PetGaze.yawOffset puis PetGaze.smooth) dans le même PivotTo : aucun second écrivain sur les mêmes Parts (PetAnimWorld anime les pièces
--     relativement à la racine, EnvAnim n'anime aucune pièce de pet). Sans cible, le lacet revient à 0 puis vaut EXACTEMENT 0 : CFrame d'origine restituée.
--   * yeux des pets procéduraux (PetFace, Animations.client.lua) : PetGaze.eyeLook mêle l'errance naturelle et la direction de la caméra.
-- Repère : un pet regarde vers -Z de son pivot (LookVector), comme les modèles Blender livrés face -Z et les yeux EyeL / EyeR des pets procéduraux.
-- Style compatible Lua 5.x (lanceur lupa) : ni affectation composée, ni saut de boucle, ni arc tangente à deux arguments (atan2 réécrit ci-dessous).
local PetGaze = {}

local DEFAULTS = {
	hz = 10, radius = 25, keep = 1.15, maxObjects = 12, maxObjectsLow = 6, maxAngle = math.rad(70), rate = 3, eyeWeight = 0.75, eyeRange = 30,
}
PetGaze.HZ_MAX = 10
PetGaze.EPS = 0.002 -- radians : en dessous, le lacet revient EXACTEMENT à 0 (remise propre)

local function num(v, d)
	if type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge then
		return v
	end
	return d
end

-- Réglages normalisés : désactivé si Config.PET_GAZE manque ou si enabled = false ; plafonds durs (10 Hz, 90 degrés, 24 pets).
function PetGaze.cfg(Config, low)
	local src = (type(Config) == "table" and type(Config.PET_GAZE) == "table") and Config.PET_GAZE or nil
	local s = src or {}
	local c = {}
	for k, v in pairs(DEFAULTS) do
		c[k] = num(s[k], v)
	end
	c.enabled = src ~= nil and s.enabled ~= false
	c.followers = s.followers ~= false
	c.eyes = c.enabled and s.eyes ~= false
	c.low = low == true
	c.hz = math.max(1, math.min(PetGaze.HZ_MAX, c.hz))
	c.dt = 1 / c.hz
	c.radius = math.max(0, math.min(60, c.radius))
	c.keep = math.max(1, math.min(1.5, c.keep))
	c.max = math.max(0, math.min(24, math.floor(low and c.maxObjectsLow or c.maxObjects)))
	c.maxAngle = math.max(0, math.min(math.pi / 2, c.maxAngle))
	c.rate = math.max(0.5, math.min(20, c.rate))
	c.eyeWeight = math.max(0, math.min(1, c.eyeWeight))
	return c
end

-- atan2(y, x) sans la fonction à deux arguments (Lua 5.x / Luau identiques).
function PetGaze.atan2(y, x)
	if x > 0 then
		return math.atan(y / x)
	elseif x < 0 then
		if y >= 0 then
			return math.atan(y / x) + math.pi
		end
		return math.atan(y / x) - math.pi
	elseif y > 0 then
		return math.pi / 2
	elseif y < 0 then
		return -math.pi / 2
	end
	return 0
end

-- Angle ramené dans ]-pi, pi].
function PetGaze.wrap(a)
	local w = (a + math.pi) % (2 * math.pi) - math.pi
	if w <= -math.pi then
		w = w + 2 * math.pi
	end
	return w
end

-- Lacet (radians, autour de l'axe vertical) à AJOUTER à l'orientation de base pour regarder le point (gx, gz).
-- (lx, lz) = LookVector horizontal de la base (pad ou propriétaire), (px, pz) = position du pet. Borné à +-maxAngle : au-delà, le pet tourne au plus
-- de maxAngle (il ne se retourne jamais complètement) ; cible confondue avec le pet ou entrées invalides : 0.
-- Convention Roblox : CFrame.Angles(0, a, 0).LookVector = (-sin a, 0, -cos a), donc le lacet d'une direction (dx, dz) vaut atan2(-dx, -dz).
function PetGaze.yawOffset(lx, lz, px, pz, gx, gz, maxAngle)
	lx, lz, px, pz, gx, gz = num(lx, nil), num(lz, nil), num(px, nil), num(pz, nil), num(gx, nil), num(gz, nil)
	if not (lx and lz and px and pz and gx and gz) then
		return 0
	end
	local dx, dz = gx - px, gz - pz
	if dx * dx + dz * dz < 0.01 or lx * lx + lz * lz < 1e-6 then
		return 0
	end
	local base = PetGaze.atan2(-lx, -lz)
	local want = PetGaze.atan2(-dx, -dz)
	local off = PetGaze.wrap(want - base)
	local m = num(maxAngle, DEFAULTS.maxAngle)
	return math.max(-m, math.min(m, off))
end

-- Lissage exponentiel du lacet courant vers la cible (dt en secondes). Cible 0 et écart < EPS : renvoie EXACTEMENT 0 (CFrame d'origine restituée).
function PetGaze.smooth(cur, target, dt, rate)
	cur, target = num(cur, 0), num(target, 0)
	local k = 1 - math.exp(-math.max(0, num(rate, DEFAULTS.rate)) * math.max(0, math.min(0.5, num(dt, 0))))
	local nxt = cur + (target - cur) * k
	if math.abs(nxt - target) < PetGaze.EPS then
		return target
	end
	return nxt
end

-- Une image d'une boucle de rendu : lacet courant -> lacet suivant. (ax, az) = cible GazeAt (nil : aucune cible, retour vers 0), (lx, lz) = LookVector
-- horizontal de la base, (px, pz) = position du pet, c = PetGaze.cfg(...). Renvoie EXACTEMENT 0 une fois revenu (la base est alors réutilisée telle quelle).
function PetGaze.track(cur, ax, az, lx, lz, px, pz, dt, c)
	cur = num(cur, 0)
	local target = 0
	if c and c.enabled and num(ax, nil) and num(az, nil) then
		target = PetGaze.yawOffset(lx, lz, px, pz, ax, az, c.maxAngle)
	end
	if cur == 0 and target == 0 then
		return 0
	end
	return PetGaze.smooth(cur, target, dt, c and c.rate or DEFAULTS.rate)
end

-- Yeux (pets procéduraux) : (ux, uy, uz) = direction de la caméra dans le repère du corps (le visage regarde -Z), (wx, wy) = errance naturelle (-1..1).
-- Caméra devant le visage : décalage mêlé (part eyeWeight vers la caméra) ; caméra derrière ou trop loin (far = true) : errance seule.
function PetGaze.eyeLook(ux, uy, uz, wx, wy, weight, far)
	wx, wy = num(wx, 0), num(wy, 0)
	ux, uy, uz = num(ux, 0), num(uy, 0), num(uz, 0)
	local len = math.sqrt(ux * ux + uy * uy + uz * uz)
	if far or len < 1e-6 or uz / len > -0.2 then
		return wx, wy
	end
	local w = math.max(0, math.min(1, num(weight, DEFAULTS.eyeWeight)))
	local gx = math.max(-1, math.min(1, 1.6 * ux / len))
	local gy = math.max(-1, math.min(1, 1.6 * uy / len))
	return wx * (1 - w) + gx * w, wy * (1 - w) + gy * w
end

-- Choix des pets qui regardent : cands = { { key, x, z, moving?, follower? } }, viewer = { x, z } ou nil, active = ensemble courant (key -> true).
-- Renvoie la liste des clés retenues (les plus proches d'abord, au plus c.max). Un pet déjà actif reste retenu jusqu'à radius * keep (hystérésis).
-- Suiveur en marche (moving) ou suiveurs désactivés : jamais retenu.
function PetGaze.pick(c, cands, viewer, active)
	local out = {}
	if not c.enabled or c.max <= 0 or type(viewer) ~= "table" or type(cands) ~= "table" then
		return out
	end
	local vx, vz = num(viewer.x, nil), num(viewer.z, nil)
	if not (vx and vz) then
		return out
	end
	local near = {}
	for _, e in ipairs(cands) do
		local x, z = num(e.x, nil), num(e.z, nil)
		local skip = x == nil or z == nil or (e.follower and (e.moving or not c.followers))
		if not skip then
			local d = math.sqrt((x - vx) ^ 2 + (z - vz) ^ 2)
			local lim = (active and active[e.key]) and c.radius * c.keep or c.radius
			if d <= lim then
				near[#near + 1] = { key = e.key, d = d }
			end
		end
	end
	table.sort(near, function(a, b)
		return a.d < b.d
	end)
	for i = 1, math.min(#near, c.max) do
		out[i] = near[i].key
	end
	return out
end

-- Directeur (une seule boucle) : host = { candidates() -> cands, viewer() -> { x, y, z } | nil, set(key, viewer | nil) }.
-- tick() : à appeler à cfg.hz ; pose la cible sur les nouveaux retenus (et la met à jour si le joueur a bougé de plus de 0,5 stud), la retire aux autres.
-- stop() : retire toutes les cibles (les boucles de rendu ramènent alors chaque pet EXACTEMENT à son orientation d'origine).
function PetGaze.newDirector(Config, host, low)
	local c = PetGaze.cfg(Config, low)
	local D = { cfg = c, active = {}, last = {}, peak = 0, ticks = 0 }
	function D.tick()
		D.ticks = D.ticks + 1
		local viewer = c.enabled and host.viewer() or nil
		local keys = viewer and PetGaze.pick(c, host.candidates(), viewer, D.active) or {}
		local keep = {}
		for _, k in ipairs(keys) do
			keep[k] = true
			local l = D.last[k]
			if not l or (l.x - viewer.x) ^ 2 + (l.z - viewer.z) ^ 2 > 0.25 or math.abs((l.y or 0) - (viewer.y or 0)) > 0.5 then
				host.set(k, viewer)
				D.last[k] = { x = viewer.x, y = viewer.y, z = viewer.z }
			end
		end
		for k in pairs(D.active) do
			if not keep[k] then
				host.set(k, nil)
				D.last[k] = nil
			end
		end
		D.active = keep
		D.peak = math.max(D.peak, #keys)
		return #keys
	end
	function D.stop()
		for k in pairs(D.active) do
			host.set(k, nil)
		end
		D.active, D.last = {}, {}
	end
	function D.count()
		local n = 0
		for _ in pairs(D.active) do
			n = n + 1
		end
		return n
	end
	return D
end

return PetGaze
