-- ModuleScript : ReplicatedStorage/Shared/ZoneDecor
-- PASSE 4 DÉCOR (roblox/audit/DIRECTIVES_DECOR_V4.md) : identité visuelle de chaque zone, en Parts procédurales (aucun asset externe).
-- Module PUR et déterministe : il décrit des « kits » (petits ensembles de Parts) posés dans chaque zone ; Builder.dressZones les construit
-- (budget SÉPARÉ Config.ZONE_DECOR.budgetParts) et tests/carte.luau vérifie les mêmes plans (chemins, eau, chevauchements, sol, budget).
--   arène   : motif de sable (anneaux et emblème), braseros devant le mur
--   marché  : arche d'entrée à enseigne et fanions, fontaine, jardinières, caisses
--   bases   : portail sur le chemin, clôtures basses de part et d'autre, deux potagers (couleur d'accent propre à chaque base)
--   forêt   : ruines, tour de guet, souches, troncs couchés, champignons
--   Feu (Zed, cour du château) : braseros, fissures de lave, cristaux braise, roches de basalte ; volcan en fond (hors zone jouable)
--   Glace (Gus, deux fermes) : plaques de neige, mare gelée, cristaux de glace, sapins enneigés en lisière (transition)
--   Nature (Mara) : grand arbre à racines et lianes, champignons luminescents, cristaux verts, brume verte légère
-- Règles (toutes vérifiées ici, une à une, avant d'accepter un kit) : rien à moins de PATH_CLEAR du bord d'un chemin (sauf arches et portails,
-- dont les poteaux restent hors du chemin), rien dans l'eau, rien sur une zone de jeu (place, marché et ses comptoirs, Grand Œuf, piste,
-- arène, emprise des bases, nids, postes de garde, pièges, entrées de domaine, donjon), aucun chevauchement avec le décor existant (opts.avoid)
-- ni entre kits, posé à plat sur le sol réel (même hauteur aux quatre coins de l'emprise : rien au bord d'une falaise), budget de Parts tenu.
-- Spec d'une Part (même format que Shared/BridgeKit, construite par Scenery.specPart) : { name, shape = "Block" | "Ball" | "Cylinder",
--   size = { x, y, z } (cylindre debout : { diamètre, hauteur }), pos = { x, y, z }, yaw, rx, rz, color = { r, g, b }, mat, collide, transp,
--   canQuery, canTouch, shadow, light = { range, brightness, color }, fx = "mist" | "ember", label = texte }.
local ZoneDecor = {}

-- RETOURS STUDIO 4 : clôtures basses des bases à 23,5 studs de l'axe (avant 17,5) : une fois le portail remis dans le bon sens, la clôture droite
-- traversait la couveuse (Activities : 14 studs à droite de la route, 44 devant la base, rayon 3).
ZoneDecor.BASE_FENCE_SIDE = 23.5
ZoneDecor.ZONES = { "arena", "market", "base", "forest", "fire", "ice", "nature", "background" }

-- Palettes (lisibles sur téléphone : contrastes nets, aucune couleur criarde, pas de rouge vif en grand aplat).
ZoneDecor.PALETTE = {
	fire = { basalt = { 58, 50, 52 }, ash = { 92, 80, 78 }, lava = { 255, 104, 32 }, ember = { 255, 168, 64 }, crystal = { 236, 92, 44 }, iron = { 70, 66, 70 } },
	ice = { snow = { 228, 236, 244 }, ice = { 168, 214, 236 }, fir = { 44, 96, 76 }, trunk = { 96, 70, 52 }, crystal = { 150, 210, 240 } },
	nature = { bark = { 92, 70, 48 }, leaf = { 58, 124, 64 }, moss = { 86, 140, 70 }, vine = { 72, 136, 62 }, glow = { 90, 240, 190 }, crystal = { 120, 230, 140 }, mist = { 150, 230, 170 } },
	arena = { dark = { 196, 166, 116 }, light = { 228, 206, 158 }, emblem = { 214, 170, 96 }, stone = { 150, 140, 128 }, ember = { 255, 168, 64 } },
	market = { stone = { 206, 186, 152 }, water = { 120, 190, 220 }, wood = { 150, 104, 62 }, dark = { 116, 80, 48 }, soil = { 104, 74, 52 }, sign = { 70, 50, 36 },
		pennants = { { 255, 206, 84 }, { 92, 150, 220 }, { 120, 196, 110 }, { 240, 150, 190 }, { 255, 160, 90 } }, flowers = { { 255, 150, 190 }, { 255, 214, 90 }, { 180, 140, 240 } } },
	base = { wood = { 176, 132, 86 }, dark = { 120, 86, 56 }, soil = { 104, 74, 52 }, leaf = { 80, 150, 70 }, accents = { { 70, 130, 200 }, { 232, 172, 60 }, { 120, 184, 90 }, { 190, 116, 176 }, { 84, 178, 190 } } },
	forest = { stone = { 150, 148, 138 }, moss = { 108, 132, 90 }, stump = { 120, 86, 56 }, bark = { 96, 70, 46 }, cap = { 200, 120, 70 }, roof = { 110, 78, 52 } },
}

local sqrt, cos, sin, pi, floor = math.sqrt, math.cos, math.sin, math.pi, math.floor
local atan2 = math.atan2 or math.atan

local function dist(ax, az, bx, bz)
	return sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
end

-- Kit : origine (x, z), rotation yaw (axe local Z -> (sin yaw, cos yaw), axe local X -> (cos yaw, -sin yaw)), emprise r.
-- build(add) décrit les Parts en coordonnées locales ; y est la hauteur au-dessus du sol du kit.
local function newKit(zone, kind, x, z, yaw, r, flags)
	local k = { zone = zone, kind = kind, x = x, z = z, yaw = yaw or 0, r = r, specs = {}, flat = flags and flags.flat or false, sign = flags and flags.sign or false,
		posts = flags and flags.posts or nil, terr = flags and flags.terr or nil, inside = flags and flags.inside or nil, background = flags and flags.background or false, wet = flags and flags.wet or false }
	return k
end

local function adder(k, gy)
	local c, s = cos(k.yaw), sin(k.yaw)
	return function(name, shape, sx, sy, sz, lx, y, lz, color, mat, extra)
		local sp = { name = name, shape = shape, size = { sx, sy, sz }, pos = { k.x + lx * c + lz * s, gy + y, k.z - lx * s + lz * c }, yaw = k.yaw, color = color, mat = mat or "SmoothPlastic", collide = true, transp = 0, ly = y }
		for key, v in pairs(extra or {}) do
			sp[key] = v
		end
		if sp.dyaw then
			sp.yaw = k.yaw + sp.dyaw
			sp.dyaw = nil
		end
		k.specs[#k.specs + 1] = sp
		return sp
	end
end

---------------------------------------------------------------- recettes de kits (coordonnées locales)
local R = {}

function R.brazier(add, P)
	add("ZoneBrazierBase", "Cylinder", 1.8, 1.4, 0, 0, 0.7, 0, P.basalt or P.stone, "Slate")
	add("ZoneBrazierBowl", "Cylinder", 2.6, 0.5, 0, 0, 1.65, 0, P.iron or { 70, 66, 70 }, "Metal")
	add("ZoneBrazierFire", "Ball", 1.5, 1.1, 1.5, 0, 2.2, 0, P.ember, "Neon", { collide = false, canQuery = false, shadow = false, light = { range = 14, brightness = 1.4, color = P.ember }, fx = "ember" })
end

function R.lavaCrack(add, P, len)
	add("ZoneLavaCrack", "Block", 0.7, 0.12, len, 0, 0.06, 0, P.lava, "Neon", { collide = false, canQuery = false, shadow = false })
	add("ZoneLavaCrack", "Block", 0.5, 0.1, len * 0.45, 0.5, 0.05, len * 0.3, P.lava, "Neon", { collide = false, canQuery = false, shadow = false, dyaw = 0.6 })
end

function R.crystals(add, col, mat, transp, prefix)
	add(prefix, "Block", 0.9, 3.2, 0.9, 0, 1.4, 0, col, mat, { transp = transp, collide = false, rx = 0.12, rz = -0.1 })
	add(prefix, "Block", 0.7, 2.2, 0.7, 0.8, 0.9, 0.3, col, mat, { transp = transp, collide = false, rx = -0.2, rz = 0.35 })
	add(prefix, "Block", 0.6, 1.6, 0.6, -0.6, 0.6, -0.5, col, mat, { transp = transp, collide = false, rx = 0.3, rz = -0.4 })
end

function R.rock(add, col, sx, sy, sz, name)
	add(name or "ZoneRock", "Block", sx, sy, sz, 0, sy / 2 - 0.2, 0, col, "Slate", { rx = 0.1, rz = 0.08 })
end

-- sapin enneigé : tronc, trois étages carrés tournés de 45° (pas de grosse sphère), neige sur chaque étage
function R.snowFir(add, P, h)
	add("ZoneFirTrunk", "Cylinder", 0.9, 2.2 * h, 0, 0, 1.1 * h, 0, P.trunk, "Wood")
	local tiers = { { 5.2, 1.8, 2.6 }, { 3.8, 1.6, 4.2 }, { 2.4, 1.4, 5.6 } }
	for i, t in ipairs(tiers) do
		local w, th, y = t[1] * h, t[2] * h, t[3] * h
		add("ZoneFirTier", "Block", w, th, w, 0, y, 0, P.fir, "Grass", { dyaw = pi / 4 + i * 0.2 })
		add("ZoneFirSnow", "Block", w * 0.78, 0.35, w * 0.78, 0, y + th / 2 + 0.17, 0, P.snow, "Snow", { collide = false, dyaw = pi / 4 + i * 0.2 })
	end
end

function R.mushrooms(add, P, prefix)
	add(prefix .. "Stem", "Cylinder", 0.5, 1.4, 0, 0, 0.7, 0, { 226, 222, 210 }, "SmoothPlastic", { collide = false })
	add(prefix .. "Cap", "Ball", 1.8, 0.8, 1.8, 0, 1.5, 0, P.glow or P.cap, P.glow and "Neon" or "SmoothPlastic", { collide = false, shadow = false })
	add(prefix .. "Stem", "Cylinder", 0.4, 0.9, 0, 0.9, 0.45, 0.6, { 226, 222, 210 }, "SmoothPlastic", { collide = false })
	add(prefix .. "Cap", "Ball", 1.2, 0.6, 1.2, 0.9, 1, 0.6, P.glow or P.cap, P.glow and "Neon" or "SmoothPlastic", { collide = false, shadow = false })
end

---------------------------------------------------------------- plan
-- opts = { avoid = { {x, z, r}... } (décor déjà posé), yield = fonction appelée tous les 25 essais (task.wait côté serveur), traps = Shared/Traps (facultatif), clear = dégagement des chemins (MapGeo.PATH_CLEAR),
--          budget = Parts au plus (Config.ZONE_DECOR.budgetParts) }
function ZoneDecor.plan(Config, G, opts)
	opts = opts or {}
	local M2 = Config.Map2
	local CLEAR = opts.clear or 5
	local budget = opts.budget or (Config.ZONE_DECOR and Config.ZONE_DECOR.budgetParts) or 380
	local avoid = opts.avoid or {}
	local PAL = ZoneDecor.PALETTE
	local zt = G.terr("zed")

	-- zones de jeu interdites (centre, rayon) ; les kits « inside » d'une zone y sont admis (marché, arène) sauf sur leurs sous-zones
	local reserved = {
		{ x = M2.plaza.x, z = M2.plaza.z, r = M2.plaza.r + 1, id = "plaza" },
		{ x = M2.market.x, z = M2.market.z, r = M2.market.r, id = "market" },
		{ x = M2.kiosk.x, z = M2.kiosk.z, r = M2.kiosk.r + 1, id = "kiosk" },
		{ x = M2.security.x, z = M2.security.z, r = M2.security.r + 1, id = "security" },
		{ x = M2.hall.x, z = M2.hall.z, r = M2.hall.r + 1, id = "hall" },
		{ x = M2.bigEgg.x, z = M2.bigEgg.z, r = M2.bigEgg.r + 1, id = "bigEgg" },
		{ x = M2.hen.x, z = M2.hen.z, r = 5, id = "hen" },
		{ x = M2.arena.x, z = M2.arena.z, r = M2.arena.r + 1, id = "arena" },
		{ x = M2.cabin.x, z = M2.cabin.z, r = sqrt(M2.cabin.w ^ 2 + M2.cabin.d ^ 2) / 2 + 1, id = "cabin" },
	}
	if M2.wild then
		reserved[#reserved + 1] = { x = M2.wild.x, z = M2.wild.z, r = (M2.wild.r or 12) + 1, id = "wild" }
	end
	for _, s in ipairs(Config.SECRETS or {}) do
		reserved[#reserved + 1] = { x = s.x, z = s.z, r = 6, id = "secret" }
	end
	for _, t in ipairs(G.terrs) do
		for _, n in ipairs(t.nests or {}) do
			reserved[#reserved + 1] = { x = n[1], z = n[2], r = 5, id = "nest" }
		end
		for _, p in ipairs(t.posts or {}) do
			reserved[#reserved + 1] = { x = p[1], z = p[2], r = 4, id = "post" }
		end
		-- entrée : passage, torches et panneau (RETOURS STUDIO 4 : positions de MapGeo.entryProps, hors des chemins)
		reserved[#reserved + 1] = { x = t.entry.x, z = t.entry.z, r = 6, id = "entry" }
		if G.entryProps then
			local ep = G.entryProps(t)
			for _, tp in ipairs(ep.torches) do
				reserved[#reserved + 1] = { x = tp[1], z = tp[2], r = 1.5, id = "entryTorch" }
			end
			reserved[#reserved + 1] = { x = ep.sign.x, z = ep.sign.z, r = 4, id = "entrySign" }
		end
		if opts.traps and opts.traps.layout then
			local okL, L = pcall(opts.traps.layout, Config, t.key)
			if okL and L then
				local bw = (Config.TRAPS and Config.TRAPS.bellHalfWidth) or 3
				for _, b in ipairs(L.bells) do
					reserved[#reserved + 1] = { x = b.x, z = b.z, r = bw + 1.5, id = "trap" }
				end
				for _, list in ipairs({ L.mud, L.plates }) do
					for _, m in ipairs(list) do
						reserved[#reserved + 1] = { x = m.x, z = m.z, r = (m.r or 3) + 1, id = "trap" }
					end
				end
				for _, l in ipairs(L.lights) do
					reserved[#reserved + 1] = { x = l.x, z = l.z, r = 3, id = "trap" }
				end
				if L.gate then
					reserved[#reserved + 1] = { x = L.gate.x, z = L.gate.z, r = 7, id = "trap" }
				end
			end
		end
	end
	local T = M2.track
	local K = G.keep

	local function inRect(x, z, r)
		if T and math.abs(x - T.x) < T.w / 2 + r + 2 and math.abs(z - T.z) < T.d / 2 + r + 2 then
			return true
		end
		if K and math.abs(x - K.x) < K.half + r + 3 and math.abs(z - K.z) < K.half + r + 3 then
			return true
		end
		for i = 1, #G.bases do
			if G.distToBase(i, x, z) < r + 1 then
				return true
			end
		end
		return false
	end

	local function floorY(x, z)
		local gy = G.groundY(x, z)
		if zt and dist(x, z, zt.x, zt.z) < zt.r and G.onPlateau and G.onPlateau(x, z) then
			gy = gy + 0.18 -- dessus du pavage de la cour de Zed (Scenery.castlePlateau : CourtFloor)
		end
		return gy
	end

	local accepted, parts, rejected = {}, 0, {}
	local byZone, byKind = {}, {}
	local function why(k, msg)
		rejected[#rejected + 1] = k.zone .. ":" .. k.kind .. " " .. msg
		return false
	end
	local tries = 0
	local function free(k)
		tries = tries + 1
		if opts.yield and tries % 25 == 0 then
			opts.yield() -- démarrage réel : rend la main à l'ordonnanceur (aucun long calcul d'un bloc)
		end
		local B = M2.bounds
		if not k.background then
			if k.x - k.r < B.x0 or k.x + k.r > B.x1 or k.z - k.r < B.z0 or k.z + k.r > B.z1 then
				return why(k, "hors des bornes")
			end
			local gy = floorY(k.x, k.z)
			for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
				if math.abs(floorY(k.x + d[1] * (k.r + 1.5), k.z + d[2] * (k.r + 1.5)) - gy) > 0.05 then
					return why(k, "sol inégal (bord de falaise)")
				end
			end
			if k.sign then
				for _, p in ipairs(k.posts or {}) do
					if G.pathEdgeDist(p[1], p[2]) < 0.8 then
						return why(k, "poteau sur le chemin")
					end
				end
			elseif k.inside ~= "arena" then
				local need = k.flat and 1 or CLEAR
				if G.pathEdgeDist(k.x, k.z) - k.r < need then
					return why(k, "trop près d'un chemin")
				end
			end
			-- haies des domaines (rayon r + 1) et mur de la cour de Zed (r + 2) : aucun kit à cheval
			for _, t in ipairs(G.terrs) do
				if t.rival > 0 then
					local ring = t.r + (t.key == "zed" and 2 or 1)
					if math.abs(dist(k.x, k.z, t.x, t.z) - ring) < k.r + 1.5 then
						return why(k, "coupé par la haie ou le mur de " .. t.key)
					end
				end
			end
			if not k.wet and G.waterEdgeDist(k.x, k.z, true) < k.r + 0.5 then
				return why(k, "dans l'eau")
			end
			for _, z in ipairs(reserved) do
				local allowed = (z.id == "market" and k.inside == "market") or (z.id == "arena" and k.inside == "arena")
				if not allowed and dist(k.x, k.z, z.x, z.z) < z.r + k.r then
					return why(k, "sur une zone de jeu (" .. z.id .. ")")
				end
			end
			if k.inside ~= "arena" and inRect(k.x, k.z, k.r) then
				return why(k, "sur la piste, le donjon ou une base")
			end
		end
		if not k.flat then
			for _, a in ipairs(avoid) do
				if dist(k.x, k.z, a.x, a.z) < a.r + k.r then
					return why(k, "sur un décor existant")
				end
			end
		end
		for _, o in ipairs(accepted) do
			if o.flat == k.flat and dist(k.x, k.z, o.x, o.z) < o.r + k.r then
				return why(k, "chevauche un autre kit")
			end
		end
		return true
	end

	-- tente un kit ; build(add, kit) remplit les specs. Retourne le kit accepté ou nil.
	local function try(k, build)
		if not free(k) then
			return nil
		end
		build(adder(k, k.background and G.groundY(k.x, k.z) or floorY(k.x, k.z)), k)
		if parts + #k.specs > budget then
			why(k, "budget")
			return nil
		end
		parts = parts + #k.specs
		accepted[#accepted + 1] = k
		byZone[k.zone] = (byZone[k.zone] or 0) + 1
		byKind[k.zone .. ":" .. k.kind] = (byKind[k.zone .. ":" .. k.kind] or 0) + 1
		return k
	end
	-- essaie une liste de positions candidates jusqu'à `want` kits acceptés
	local function fill(cands, want, mk)
		local n = 0
		for _, c in ipairs(cands) do
			if n >= want then
				break
			end
			if mk(c[1], c[2], c[3] or 0) then
				n = n + 1
			end
		end
		return n
	end
	local function ring(cx, cz, radii, step, a0)
		local out = {}
		for _, rr in ipairs(radii) do
			local count = math.max(6, floor(2 * pi * rr / step + 0.5))
			for i = 0, count - 1 do
				local a = (a0 or 0) + i / count * 2 * pi
				out[#out + 1] = { cx + cos(a) * rr, cz + sin(a) * rr, a }
			end
		end
		return out
	end
	local function grid(x0, x1, z0, z1, step)
		local out = {}
		local z = z0
		while z <= z1 do
			local x = x0
			while x <= x1 do
				out[#out + 1] = { x, z }
				x = x + step
			end
			z = z + step
		end
		return out
	end

	---------------------------------------------------------------- ARÈNE
	local A = M2.arena
	try(newKit("arena", "pattern", A.x, A.z, 0, A.sand - 6, { flat = true, inside = "arena" }), function(add)
		local Pa = PAL.arena
		-- disques empilés au-dessus du sable (dessus du sable : 0,27) : anneau sombre, disque clair, emblème ; 0,02 d'écart entre dessus
		add("ArenaPattern", "Cylinder", (A.sand - 6) * 2, 0.04, 0, 0, 0.28, 0, Pa.dark, "Sand", { collide = false, canQuery = false, canTouch = false, shadow = false })
		add("ArenaPattern", "Cylinder", (A.sand - 9) * 2, 0.04, 0, 0, 0.30, 0, Pa.light, "Sand", { collide = false, canQuery = false, canTouch = false, shadow = false })
		add("ArenaPattern", "Cylinder", 9, 0.04, 0, 0, 0.32, 0, Pa.emblem, "Sand", { collide = false, canQuery = false, canTouch = false, shadow = false })
	end)
	local ae = atan2(A.entry.z - A.z, A.entry.x - A.x)
	local brz = {}
	for _, da in ipairs({ -0.3, 0.3, -0.42, 0.42, pi - 0.5, pi + 0.5, pi / 2, -pi / 2, pi / 2 + 0.4, -pi / 2 - 0.4 }) do
		brz[#brz + 1] = { A.x + cos(ae + da) * (A.r + 3), A.z + sin(ae + da) * (A.r + 3) }
	end
	fill(brz, 4, function(x, z)
		return try(newKit("arena", "brazier", x, z, 0, 1.5), function(add)
			R.brazier(add, { stone = PAL.arena.stone, ember = PAL.arena.ember })
		end)
	end)

	---------------------------------------------------------------- MARCHÉ
	local Mk = M2.market
	local mpath
	for _, p in ipairs(M2.paths or {}) do
		if p.name == "Market" then
			mpath = p
		end
	end
	if mpath then
		local e = mpath.pts[#mpath.pts]
		local s0 = mpath.pts[1]
		if dist(s0[1], s0[2], Mk.x, Mk.z) < dist(e[1], e[2], Mk.x, Mk.z) then
			e = s0
		end
		local dx, dz = e[1] - Mk.x, e[2] - Mk.z
		local d = sqrt(dx * dx + dz * dz)
		local ux, uz = dx / d, dz / d
		local half = (M2.pathHalf or 5) + 1.2
		local ax, az = e[1] - ux * 1.5, e[2] - uz * 1.5
		local yaw = atan2(ux, uz)
		local px, pz = cos(yaw), -sin(yaw)
		try(newKit("market", "arch", ax, az, yaw, 1, { sign = true, inside = "market", posts = { { ax + px * half, az + pz * half }, { ax - px * half, az - pz * half } } }), function(add)
			local Pm = PAL.market
			add("MarketArchPost", "Block", 0.9, 6.4, 0.9, half, 3.2, 0, Pm.wood, "Wood")
			add("MarketArchPost", "Block", 0.9, 6.4, 0.9, -half, 3.2, 0, Pm.wood, "Wood")
			add("MarketArchBeam", "Block", 2 * half + 1.6, 0.8, 1.1, 0, 6.8, 0, Pm.dark, "Wood")
			add("MarketArchSign", "Block", 7, 1.8, 0.3, 0, 8.1, 0, Pm.sign, "WoodPlanks", { collide = false, label = "🧺 Marché" })
			for i = 1, 6 do
				local lx = -half + 0.9 + (i - 0.5) * (2 * half - 1.8) / 6
				add("MarketPennant", "Block", 0.9, 1.1, 0.1, lx, 5.8, 0.6, Pm.pennants[(i - 1) % #Pm.pennants + 1], "Fabric", { collide = false, canQuery = false })
			end
		end)
	end
	-- fontaine : bassin de pierre claire, eau, colonne, vasque
	fill(ring(Mk.x, Mk.z, { 22, 25, 34, 38 }, 5, 0.3), 1, function(x, z)
		local inside = dist(x, z, Mk.x, Mk.z) < Mk.r and "market" or nil
		return try(newKit("market", "fountain", x, z, 0, 3.8, { inside = inside }), function(add)
			local Pm = PAL.market
			add("MarketFountainBasin", "Cylinder", 7.2, 1.1, 0, 0, 0.55, 0, Pm.stone, "Cobblestone")
			add("MarketFountainWater", "Cylinder", 6.2, 0.1, 0, 0, 1.0, 0, Pm.water, "Glass", { transp = 0.3, collide = false, canQuery = false })
			add("MarketFountainColumn", "Cylinder", 1.1, 2.6, 0, 0, 2.3, 0, Pm.stone, "Cobblestone")
			add("MarketFountainBowl", "Cylinder", 2.8, 0.5, 0, 0, 3.8, 0, Pm.stone, "Cobblestone")
			add("MarketFountainJet", "Ball", 1.2, 1.2, 1.2, 0, 4.4, 0, Pm.water, "Glass", { transp = 0.25, collide = false, canQuery = false, fx = "spray" })
		end)
	end)
	fill(ring(Mk.x, Mk.z, { 27, 32 }, 4, 0.1), 4, function(x, z, a)
		local inside = dist(x, z, Mk.x, Mk.z) < Mk.r and "market" or nil
		return try(newKit("market", "planter", x, z, a + pi / 2, 1.9, { inside = inside }), function(add)
			local Pm = PAL.market
			add("MarketPlanter", "Block", 3.2, 1, 1.4, 0, 0.5, 0, Pm.wood, "WoodPlanks")
			add("MarketPlanterSoil", "Block", 2.8, 0.1, 1.0, 0, 1.03, 0, Pm.soil, "Ground", { collide = false })
			for i = 1, 3 do
				add("MarketFlower", "Ball", 0.8, 0.8, 0.8, -1 + (i - 1), 1.35, 0, Pm.flowers[i], "SmoothPlastic", { collide = false, canQuery = false })
			end
		end)
	end)
	fill(ring(Mk.x, Mk.z, { 29, 35 }, 6, 1.2), 2, function(x, z, a)
		local inside = dist(x, z, Mk.x, Mk.z) < Mk.r and "market" or nil
		return try(newKit("market", "crates", x, z, a, 1.9, { inside = inside }), function(add)
			local Pm = PAL.market
			add("MarketCrate", "Block", 1.8, 1.8, 1.8, -0.5, 0.9, 0, Pm.wood, "WoodPlanks")
			add("MarketCrate", "Block", 1.3, 1.3, 1.3, 0.9, 0.65, 0.4, Pm.dark, "WoodPlanks", { dyaw = 0.4 })
			add("MarketBarrel", "Cylinder", 1.3, 1.7, 0, 0.3, 0.85, -1.1, Pm.dark, "Wood")
		end)
	end)

	---------------------------------------------------------------- BASES : portail, clôtures, potagers
	for i, b in ipairs(G.bases) do
		local fx, fz = b.fx, b.fz
		local function at(a, s)
			return b.x + fx * a - fz * s, b.z + fz * a + fx * s
		end
		-- RETOURS STUDIO 4 (« un truc gêne le chemin à l'entrée de la base ») : avec atan2(-fz, fx), l'axe local X était l'AVANT (fx, fz) : le
		-- portail était tourné de 90°, ses deux poteaux plantés au milieu de la route (et les clôtures en travers). Avec atan2(fx, fz) (même
		-- convention que l'arche du marché) : axe local X = côté (fz, -fx), axe local Z = avant (fx, fz) ; poteaux de part et d'autre de la route.
		local yaw = atan2(fx, fz)
		local accent = PAL.base.accents[(i - 1) % #PAL.base.accents + 1]
		local Pb = PAL.base
		local ga = b.half + 6.4 -- portail et clôtures sur une même ligne, juste hors de l'emprise maximale de la base (agrandissements)
		local gx, gz = at(ga, 0)
		local half = (M2.pathHalf or 5) + 1.2
		local p1x, p1z = at(ga, half)
		local p2x, p2z = at(ga, -half)
		try(newKit("base", "gate", gx, gz, yaw, 1, { sign = true, posts = { { p1x, p1z }, { p2x, p2z } } }), function(add)
			add("BaseGatePost", "Block", 0.9, 5.6, 0.9, half, 2.8, 0, Pb.wood, "Wood")
			add("BaseGatePost", "Block", 0.9, 5.6, 0.9, -half, 2.8, 0, Pb.wood, "Wood")
			add("BaseGateBeam", "Block", 2 * half + 1.6, 0.7, 1, 0, 5.9, 0, accent, "WoodPlanks")
			add("BaseGateCap", "Block", 2 * half + 2.2, 0.3, 1.4, 0, 6.4, 0, Pb.dark, "Wood")
		end)
		for _, side in ipairs({ -1, 1 }) do
			local fa = ga
			local cx, cz = at(fa, side * ZoneDecor.BASE_FENCE_SIDE)
			try(newKit("base", "fence", cx, cz, yaw, 5.2), function(add)
				for _, ls in ipairs({ -4.75, 0, 4.75 }) do
					add("BaseFencePost", "Block", 0.5, 2.4, 0.5, ls, 1.2, 0, Pb.dark, "Wood")
				end
				add("BaseFenceRail", "Block", 9.5, 0.3, 0.25, 0, 1.0, 0, Pb.wood, "Wood")
				add("BaseFenceRail", "Block", 9.5, 0.3, 0.25, 0, 1.9, 0, accent, "Wood")
			end)
			local hx, hz = at(b.half + 15, side * 17.5)
			try(newKit("base", "garden", hx, hz, yaw, 2.9), function(add)
				add("BaseGardenBed", "Block", 5, 0.5, 2.6, 0, 0.25, 0, Pb.soil, "Ground")
				add("BaseGardenPlant", "Ball", 1.3, 1.1, 1.3, -1.4, 0.95, 0, Pb.leaf, "Grass", { collide = false })
				add("BaseGardenPlant", "Ball", 1.1, 0.9, 1.1, 0, 0.9, 0.3, accent, "SmoothPlastic", { collide = false })
				add("BaseGardenPlant", "Ball", 1.3, 1.1, 1.3, 1.4, 0.95, -0.2, Pb.leaf, "Grass", { collide = false })
			end)
		end
	end

	---------------------------------------------------------------- FORÊT
	local Pf = PAL.forest
	local forestCands = {}
	for _, list in ipairs({ grid(-165, -138, -205, -48, 9), grid(-150, 15, -312, -300, 9), grid(140, 166, -200, -40, 9), grid(-160, 160, 150, 168, 10), grid(-150, -100, -190, -140, 8) }) do
		for _, c in ipairs(list) do
			forestCands[#forestCands + 1] = c
		end
	end
	fill(forestCands, 2, function(x, z)
		return try(newKit("forest", "ruins", x, z, (x + z) % 3, 4.2), function(add)
			add("ForestRuinBase", "Block", 7, 0.6, 5, 0, 0.3, 0, Pf.stone, "Cobblestone")
			add("ForestRuinPillar", "Block", 1.2, 4.5, 1.2, -2.6, 2.85, -1.6, Pf.stone, "Cobblestone")
			add("ForestRuinPillar", "Block", 1.2, 2.6, 1.2, 2.6, 1.9, -1.6, Pf.moss, "Cobblestone")
			add("ForestRuinPillar", "Block", 1.2, 3.4, 1.2, -2.6, 2.3, 1.6, Pf.moss, "Cobblestone")
			add("ForestRuinBlock", "Block", 3.2, 1, 1.2, 1.6, 1.1, 1.5, Pf.stone, "Cobblestone", { dyaw = 0.5 })
		end)
	end)
	local towerCands = {}
	for k = #forestCands, 1, -1 do
		towerCands[#towerCands + 1] = forestCands[k]
	end
	fill(towerCands, 1, function(x, z)
		return try(newKit("forest", "watchtower", x, z, 0.3, 3.4), function(add)
			for _, c in ipairs({ { -1.8, -1.8 }, { 1.8, -1.8 }, { -1.8, 1.8 }, { 1.8, 1.8 } }) do
				add("ForestTowerLeg", "Block", 0.6, 9, 0.6, c[1], 4.5, c[2], Pf.bark, "Wood")
			end
			add("ForestTowerFloor", "Block", 4.8, 0.4, 4.8, 0, 8.4, 0, Pf.stump, "WoodPlanks")
			add("ForestTowerRail", "Block", 4.8, 1, 0.25, 0, 9.1, 2.3, Pf.bark, "Wood", { collide = false })
			add("ForestTowerRail", "Block", 4.8, 1, 0.25, 0, 9.1, -2.3, Pf.bark, "Wood", { collide = false })
			add("ForestTowerRoof", "Block", 5.6, 0.5, 5.6, 0, 11.8, 0, Pf.roof, "WoodPlanks", { collide = false })
		end)
	end)
	local fk = 0
	fill(forestCands, 9, function(x, z)
		fk = fk + 1
		local kind = ({ "stump", "log", "mushrooms" })[fk % 3 + 1]
		local ox, oz = x + 4, z + 3
		if kind == "stump" then
			return try(newKit("forest", "stump", ox, oz, 0, 1.2), function(add)
				add("ForestStump", "Cylinder", 1.8, 1.1, 0, 0, 0.55, 0, Pf.stump, "Wood")
				add("ForestStumpTop", "Cylinder", 1.4, 0.06, 0, 0, 1.13, 0, { 196, 160, 112 }, "Wood", { collide = false })
			end)
		elseif kind == "log" then
			return try(newKit("forest", "log", ox, oz, fk * 0.7, 2.6), function(add)
				add("ForestLog", "Block", 1.2, 1.2, 4.8, 0, 0.55, 0, Pf.bark, "Wood")
				add("ForestLogMoss", "Block", 0.9, 0.2, 2.4, 0, 1.2, 0.6, Pf.moss, "Grass", { collide = false })
			end)
		end
		return try(newKit("forest", "mushrooms", ox, oz, 0, 1.5), function(add)
			R.mushrooms(add, { cap = Pf.cap }, "ForestMushroom")
		end)
	end)

	---------------------------------------------------------------- FEU (Zed) : cour du château + abords du pont de pierre ; volcan en fond
	local Pfire = PAL.fire
	if zt then
		fill(ring(zt.x, zt.z, { 32, 28 }, 6, pi / 4), 4, function(x, z)
			return try(newKit("fire", "brazier", x, z, 0, 1.5, { terr = "zed" }), function(add)
				R.brazier(add, Pfire)
			end)
		end)
		fill(ring(zt.x, zt.z, { 22, 15, 30 }, 7, 0.2), 6, function(x, z, a)
			return try(newKit("fire", "lava", x, z, a + 0.4, 3.2, { flat = true, terr = "zed" }), function(add)
				R.lavaCrack(add, Pfire, 5.6)
			end)
		end)
		fill(ring(zt.x, zt.z, { 26, 19 }, 6, 1), 3, function(x, z)
			return try(newKit("fire", "crystals", x, z, x % 6, 1.6, { terr = "zed" }), function(add)
				R.crystals(add, Pfire.crystal, "Neon", 0, "ZoneEmberCrystal")
			end)
		end)
		fill(ring(zt.x, zt.z, { 34, 24 }, 5, 0.6), 3, function(x, z)
			return try(newKit("fire", "rock", x, z, z % 5, 2.2, { terr = "zed" }), function(add)
				R.rock(add, Pfire.basalt, 3.4, 2.4, 2.6, "ZoneBasalt")
			end)
		end)
	end
	-- transition : roches de basalte sur la rive sud, au pied du pont de pierre
	for _, b in ipairs(G.bridges) do
		if b.stone then
			fill(ring(b.x, b.z + b.len / 2 + 6, { 9, 12 }, 4, 0), 2, function(x, z)
				return try(newKit("fire", "rock", x, z, x % 4, 1.8), function(add)
					R.rock(add, Pfire.ash, 2.6, 1.8, 2.2, "ZoneBasalt")
				end)
			end)
		end
	end
	local C = M2.castle
	local vx, vz = (C.x0 + C.x1) / 2, C.z0 - 44
	try(newKit("fire", "volcano", vx, vz, 0.3, 30, { background = true }), function(add)
		add("ZoneVolcano", "Cylinder", 60, 10, 0, 0, 5, 0, Pfire.basalt, "Slate", { canQuery = false })
		add("ZoneVolcano", "Cylinder", 44, 10, 0, 0, 15, 0, Pfire.ash, "Slate", { canQuery = false })
		add("ZoneVolcano", "Cylinder", 30, 9, 0, 0, 24.5, 0, Pfire.basalt, "Slate", { canQuery = false })
		add("ZoneVolcano", "Cylinder", 20, 6, 0, 0, 32, 0, Pfire.ash, "Slate", { canQuery = false })
		add("ZoneVolcanoLava", "Cylinder", 12, 0.4, 0, 0, 35.1, 0, Pfire.lava, "Neon", { collide = false, canQuery = false, fx = "smoke" })
		add("ZoneVolcanoFlow", "Block", 2.4, 0.5, 18, 0, 22, 14, Pfire.lava, "Neon", { collide = false, canQuery = false, rx = 0.75 })
	end)

	---------------------------------------------------------------- GLACE (Gus) : neige, mare gelée, cristaux, sapins enneigés en lisière
	local Pice = PAL.ice
	for _, t in ipairs(G.terrs) do
		if t.key:sub(1, 3) == "gus" then
			fill(ring(t.x, t.z, { 12, 20 }, 7, 2.2), 1, function(x, z)
				return try(newKit("ice", "pond", x, z, 0, 3.6, { flat = true, terr = t.key }), function(add)
					add("ZoneFrozenPond", "Cylinder", 7.2, 0.12, 0, 0, 0.09, 0, Pice.ice, "Ice", { canQuery = false })
				end)
			end)
			local hy = 0
			fill(ring(t.x, t.z, { 8, 16, 22 }, 8, 0.5), 5, function(x, z)
				hy = hy + 1
				local rr = 4.5 + (hy % 3)
				return try(newKit("ice", "snow", x, z, 0, rr, { flat = true, terr = t.key }), function(add)
					add("ZoneSnow", "Cylinder", rr * 2, 0.08, 0, 0, 0.04 + hy * 0.004, 0, Pice.snow, "Snow", { collide = false, canQuery = false, canTouch = false, shadow = false })
				end)
			end)
			fill(ring(t.x, t.z, { 18, 24, 10 }, 6, 1.4), 2, function(x, z)
				return try(newKit("ice", "crystals", x, z, x % 6, 1.6, { terr = t.key }), function(add)
					R.crystals(add, Pice.crystal, "Glass", 0.15, "ZoneIceCrystal")
				end)
			end)
			fill(ring(t.x, t.z, { t.r + 6, t.r + 10 }, 8, 0.9), 4, function(x, z)
				return try(newKit("ice", "fir", x, z, x % 3, 3), function(add)
					R.snowFir(add, Pice, 1)
				end)
			end)
		end
	end

	---------------------------------------------------------------- NATURE (Mara) : grand arbre, champignons luminescents, cristaux, brume
	local Pn = PAL.nature
	local mt = G.terr("mara")
	if mt then
		fill(ring(mt.x, mt.z, { 26, 32, 20, 36 }, 6, 2.6), 1, function(x, z)
			return try(newKit("nature", "bigTree", x, z, 0.4, 5.5, { terr = "mara" }), function(add)
				add("ZoneBigTrunk", "Cylinder", 3.6, 13, 0, 0, 6.5, 0, Pn.bark, "Wood")
				for k = 0, 3 do
					local a = k * pi / 2 + 0.4
					add("ZoneRoot", "Block", 1, 0.9, 3.6, cos(a) * 2.6, 0.35, sin(a) * 2.6, Pn.bark, "Wood", { dyaw = -a + pi / 2, rx = 0.25 })
				end
				add("ZoneCanopy", "Ball", 11, 6, 11, 0, 14, 0, Pn.leaf, "Grass", { collide = false })
				add("ZoneCanopy", "Ball", 7, 4.4, 7, 2.6, 16.4, 1.4, Pn.moss, "Grass", { collide = false })
				for k = 0, 2 do
					local a = k * 2.1 + 0.3
					add("ZoneVine", "Block", 0.3, 5.5, 0.3, cos(a) * 4.2, 9.5, sin(a) * 4.2, Pn.vine, "Grass", { collide = false, canQuery = false })
				end
			end)
		end)
		fill(ring(mt.x, mt.z, { 30, 22, 36, 14 }, 5, 0.8), 4, function(x, z)
			return try(newKit("nature", "mushrooms", x, z, 0, 1.5, { terr = "mara" }), function(add)
				R.mushrooms(add, { glow = Pn.glow }, "ZoneGlowShroom")
			end)
		end)
		fill(ring(mt.x, mt.z, { 34, 18 }, 6, 2), 2, function(x, z)
			return try(newKit("nature", "crystals", x, z, z % 6, 1.6, { terr = "mara" }), function(add)
				R.crystals(add, Pn.crystal, "Neon", 0, "ZoneLeafCrystal")
			end)
		end)
		fill(ring(mt.x, mt.z, { 16, 28 }, 9, 0.2), 2, function(x, z)
			return try(newKit("nature", "mist", x, z, 0, 1, { flat = true, terr = "mara" }), function(add)
				add("ZoneMist", "Block", 1, 0.2, 1, 0, 0.1, 0, Pn.mist, "SmoothPlastic", { transp = 1, collide = false, canQuery = false, canTouch = false, shadow = false, fx = "mist" })
			end)
		end)
	end

	local specs = {}
	for _, k in ipairs(accepted) do
		for _, sp in ipairs(k.specs) do
			specs[#specs + 1] = sp
		end
	end
	return { kits = accepted, specs = specs, parts = parts, budget = budget, byZone = byZone, byKind = byKind, rejected = rejected }
end

-- Nombre de kits d'un type dans un plan (tests et journal).
function ZoneDecor.count(plan, zone, kind)
	return plan.byKind[zone .. ":" .. kind] or 0
end

-- Couleur moyenne (0..255) des Parts visibles d'une zone, pondérée par le volume : identité de palette mesurable (tests).
function ZoneDecor.meanColor(plan, zone)
	local r, g, b, w = 0, 0, 0, 0
	for _, k in ipairs(plan.kits) do
		if k.zone == zone and not k.background then
			for _, sp in ipairs(k.specs) do
				if (sp.transp or 0) < 1 then
					local v = sp.size[1] * sp.size[1] * math.max(sp.size[2], 0.5)
					if sp.shape ~= "Cylinder" then
						v = sp.size[1] * sp.size[3] * math.max(sp.size[2], 0.5)
					end
					r, g, b, w = r + sp.color[1] * v, g + sp.color[2] * v, b + sp.color[3] * v, w + v
				end
			end
		end
	end
	if w == 0 then
		return { 0, 0, 0 }
	end
	return { r / w, g / w, b / w }
end

return ZoneDecor
