--!nocheck
-- PASSE 2 MONDE : vérification PERMANENTE de la cohérence de la carte (retour du propriétaire après la refonte v3 : « chemins ou éléments de décor
-- mal placés », « friction et éléments qui se chevauchent », « grosse pierre », « eau qui s'arrête », « murs rouges », « sol sous le kiosque »).
-- Tout est mesuré sur les PLANS purs (Placement, Decor, Scenery avec un Roblox factice minimal) : aucun jugement visuel, rien n'est vu dans Studio.
-- Contrôles : décor à moins de 5 studs d'un chemin, décors dont les emprises se chevauchent, décor enfoncé ou flottant (Y ≠ MapGeo.groundY),
-- décor dans l'eau, chemins qui se croisent ou se recouvrent sans jonction, chemins qui ne mènent nulle part, eau flottante ou coupée net,
-- relief (aucune sphère grise, rien de plus de 40 studs près des zones), bord des domaines (pas de grand plan rouge, haies ≤ 6), halle (sol, cloisons).
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs } (tests/run.luau ou tests/run_carte.py). Style : pas de `+=` ni de `continue`.
return function(env)
	local check, suite, luau, fs = env.check, env.suite, env.luau, env.fs
	local function load(path, name, environment)
		return luau.load(fs.readFile(path), { debugName = name, environment = environment })()
	end
	local function color(r, g, b)
		local c = { R = r, G = g, B = b }
		function c:Lerp(o, t)
			return color(r + (o.R - r) * t, g + (o.G - g) * t, b + (o.B - b) * t)
		end
		return c
	end
	local color3 = { fromRGB = function(r, g, b) return color(r / 255, g / 255, b / 255) end, new = color }
	local Config = load("roblox/src/ReplicatedStorage/Config.lua", "Config", { Color3 = color3 })
	local MapGeo = load("roblox/src/ReplicatedStorage/MapGeo.lua", "MapGeo")
	local Placement = load("roblox/src/ReplicatedStorage/Placement.lua", "Placement")
	local DecorData = load("roblox/src/ReplicatedStorage/DecorData.lua", "DecorData")
	local Decor = load("roblox/src/ServerScriptService/Decor.lua", "Decor")
	local G = MapGeo.new(Config)
	local M2 = Config.Map2
	local CLEAR = MapGeo.PATH_CLEAR
	local function dist(ax, az, bx, bz)
		return math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
	end

	-- Roblox factice minimal (Scenery) : Parts = tables de propriétés ; CFrame garde la position et la direction horizontale visée (lookAt).
	local function vec(x, y, z)
		return setmetatable({ X = x, Y = y, Z = z }, {
			__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end,
			__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end,
			__mul = function(a, b)
				if type(b) == "number" then
					return vec(a.X * b, a.Y * b, a.Z * b)
				end
				return vec(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
			end,
		})
	end
	local function cf(x, y, z, look)
		local c = { Position = vec(x, y, z), X = x, Y = y, Z = z, look = look }
		return setmetatable(c, { __mul = function(a, b)
			if type(b) == "table" and b.Position then
				return cf(a.X + b.X, a.Y + b.Y, a.Z + b.Z, a.look)
			end
			return a
		end })
	end
	local enumMeta = { __index = function(t, k)
		local sub = setmetatable({}, { __index = function(_, k2) return k .. "." .. k2 end })
		rawset(t, k, sub)
		return sub
	end }
	local function newInstance(class)
		local o = { ClassName = class, attrs = {} }
		function o:SetAttribute(k, v) self.attrs[k] = v end
		function o:GetAttribute(k) return self.attrs[k] end
		return o
	end
	local sceneryEnv = {
		Color3 = color3,
		Vector3 = { new = function(x, y, z) return vec(x or 0, y or 0, z or 0) end },
		Vector2 = { new = function(x, y) return { X = x, Y = y } end },
		CFrame = {
			new = function(x, y, z)
				if type(x) == "table" and x.X then
					return cf(x.X, x.Y, x.Z)
				end
				return cf(x or 0, y or 0, z or 0)
			end,
			Angles = function() return cf(0, 0, 0) end,
			lookAt = function(p, q) return cf(p.X, p.Y, p.Z, q and { q.X - p.X, q.Z - p.Z } or nil) end,
		},
		Enum = setmetatable({}, enumMeta),
		Instance = { new = newInstance },
		UDim2 = { fromOffset = function() return {} end, fromScale = function() return {} end },
		ColorSequence = { new = function() return {} end }, NumberRange = { new = function() return {} end },
		NumberSequence = { new = function() return {} end }, NumberSequenceKeypoint = { new = function() return {} end },
		game = { GetService = function() return { AddTag = function() end } end },
	}
	local T = {}
	local function helpers(list)
		local function mk(props)
			local o = newInstance("Part")
			for k, v in pairs(props) do
				o[k] = v
			end
			list[#list + 1] = o
			return o
		end
		return { part = mk, ball = mk, tree = function() end, torch = function() end, sign = function() return nil end, planItems = T.planItems }
	end
	local Scenery = load("roblox/src/ServerScriptService/Scenery.lua", "Scenery", sceneryEnv)
	local BridgeKit = load("roblox/src/ReplicatedStorage/BridgeKit.lua", "BridgeKit")
	Scenery.BridgeKit = BridgeKit -- PASSE 4 DÉCOR : pas de `require` hors Roblox
	-- géométrie d'une Part factice : centre, bas, haut, rayon d'emprise (cylindre couché : l'axe est Size.X)
	local function geo(p)
		local pos = p.Position or (p.CFrame and p.CFrame.Position)
		local s = p.Size
		local isCyl = p.Shape == "PartType.Cylinder"
		local hgt = isCyl and s.X or s.Y
		local foot = isCyl and math.max(s.Y, s.Z) / 2 or math.sqrt(s.X * s.X + s.Z * s.Z) / 2
		if p.Shape == "PartType.Ball" then
			hgt, foot = s.X, s.X / 2
		end
		return { x = pos.X, y = pos.Y, z = pos.Z, bottom = pos.Y - hgt / 2, top = pos.Y + hgt / 2, r = foot, h = hgt }
	end

	---------------------------------------------------------------- inventaire du décor (tous les planificateurs + décor procédural des domaines)
	local P = Placement.new(Config, MapGeo)
	local plan = P.plan()
	T.planItems = plan.items
	local objects = {}
	local function add(src, x, z, r, y, opts)
		objects[#objects + 1] = { src = src, x = x, z = z, r = r, y = y, o = opts or {} }
	end
	for _, it in ipairs(plan.items) do
		add("plan:" .. it.kind, it.x, it.z, it.r, it.y, { domain = it.kind == "fence" or it.kind == "hut" })
	end
	for _, t in ipairs(plan.forest) do
		add("forêt", t.x, t.z, t.r, t.y or 0)
	end
	for _, it in ipairs(P.scenery(plan.items)) do
		add("village:" .. it.kind, it.x, it.z, it.r, it.y)
	end
	for _, it in ipairs(P.decor(plan.items)) do
		add("fin:" .. it.kind, it.x, it.z, it.r, it.y, { small = true })
	end
	-- Decor : mêmes exclusions que Builder.dressDecor (emprises des 8 vendeurs du marché)
	local SellersData = load("roblox/src/ReplicatedStorage/SellersData.lua", "SellersData")
	local KioskData = load("roblox/src/ReplicatedStorage/KioskData.lua", "KioskData")
	local okL, layout = pcall(SellersData.layout, M2, KioskData, { decor = DecorData })
	local dplan = Decor.plan(G, Config, DecorData, { placement = P, occupied = okL and SellersData.footprints(layout) or {} })
	for _, s in ipairs(dplan.slots) do
		if not s.anchor then
			local f = DecorData.families[s.fam]
			add("decor:" .. s.fam, s.x, s.z, s.r, (s.y or 0) + (f.y0 or 0), { sign = f.zone == "pathSign", water = f.zone == "lakeWater", shore = f.zone == "lakeShore", grove = f.pool == "groves" })
		end
	end
	-- sol vivant (lot graphismes) : touffes et grappes de fleurs, avec les mêmes bloqueurs que Builder.dressGraphics
	local Graphics = load("roblox/src/ReplicatedStorage/Graphics.lua", "Graphics")
	local blockers = {}
	for _, list in ipairs({ plan.items, P.scenery(plan.items), P.decor(plan.items) }) do
		for _, it in ipairs(list) do
			blockers[#blockers + 1] = it
		end
	end
	local gp = Graphics.groundPlan(Config, P, blockers)
	-- après la pose du décor, Builder.dressDecor retire les touffes et fleurs restées sous un objet solide (Graphics.underSolid, marge 1,5)
	local solid = {}
	for _, s in ipairs(dplan.slots) do
		solid[#solid + 1] = { fam = s.fam, x = s.x, z = s.z, r = s.r, anchor = s.anchor }
	end
	for _, tf in ipairs(gp.tufts) do
		if not Graphics.underSolid(solid, tf.x, tf.z, 1.5) then
			add("sol:touffe", tf.x, tf.z, tf.size / 2, tf.y, { small = true, ground = true })
		end
	end
	for _, cl in ipairs(gp.clusters) do
		if not Graphics.underSolid(solid, cl.x, cl.z, 1.5) then
			add("sol:fleurs", cl.x, cl.z, cl.size / 2 + 0.6, cl.y, { small = true, ground = true })
		end
	end
	-- décor procédural des domaines (Scenery.gus / mara / zed) : une emprise par objet « racine » (pas les toits, branches, chapeaux)
	local ROOT = { BarnWalls = true, HayBale = true, ScarecrowPole = true, DeadTrunk = true, MushroomStem = true, Tombstone = true, WitchPond = true, ObsidianSpire = true, LavaPool = true }
	local terrParts = {}
	for _, t in ipairs(G.terrs) do
		local theme = t.rival > 0 and Scenery[Config.Map.zoneKeys[t.rival]] or nil
		if theme then
			local list = {}
			local y0 = G.groundY(t.x, t.z)
			theme(helpers(list), t, {}, (function()
				local s = 100 + t.rival * 7 + #t.key
				return { NextNumber = function(_, a, b)
					s = (s * 16807) % 2147483647
					return a + (s / 2147483647) * (b - a)
				end }
			end)(), y0)
			for _, p in ipairs(list) do
				if ROOT[p.Name] then
					local g = geo(p)
					add("domaine:" .. t.key .. ":" .. p.Name, g.x, g.z, g.r, nil, { domain = true, water = p.Name == "WitchPond" or p.Name == "LavaPool", flat = p.Name == "WitchPond" or p.Name == "LavaPool" })
					terrParts[#terrParts + 1] = { p = p, g = g, y0 = y0, key = t.key }
				end
			end
		end
	end
	for _, sct in ipairs(Config.SECRETS) do
		add("secret:" .. sct.id, sct.x, sct.z, 6, nil, {})
	end
	local cab = M2.cabin
	add("cabane", cab.x, cab.z, math.sqrt(cab.w ^ 2 + cab.d ^ 2) / 2, 0, { sign = true }) -- destination du sentier du lac (sa porte est au bout) : pas de dégagement exigé
	-- PASSE 4 DÉCOR : identité des zones (Shared/ZoneDecor), avec les MÊMES évitements que Builder.dressZones : tout le décor ci-dessus (hors herbe
	-- du sol vivant, retirée sous les kits) et les emprises des vendeurs ; les kits entrent ensuite dans l'inventaire (mêmes contrôles que le reste).
	local ZoneDecor = load("roblox/src/ReplicatedStorage/ZoneDecor.lua", "ZoneDecor")
	local Traps = load("roblox/src/ReplicatedStorage/Traps.lua", "Traps")
	local zAvoid = {}
	for _, o in ipairs(objects) do
		if not o.o.ground then
			zAvoid[#zAvoid + 1] = { x = o.x, z = o.z, r = o.r }
		end
	end
	for _, f in ipairs(okL and SellersData.footprints(layout) or {}) do
		zAvoid[#zAvoid + 1] = f
	end
	local zplan = ZoneDecor.plan(Config, G, { avoid = zAvoid, traps = Traps, clear = CLEAR })
	T.zplan, T.ZoneDecor = zplan, ZoneDecor
	do
		local kept = {}
		for _, o in ipairs(objects) do
			if not (o.o.ground and Graphics.underSolid(zplan.kits, o.x, o.z, 1.5)) then
				kept[#kept + 1] = o
			end
		end
		objects = kept
	end
	for _, k in ipairs(zplan.kits) do
		if k.sign then
			for _, pt in ipairs(k.posts or {}) do
				add("zone:" .. k.zone .. ":" .. k.kind .. ":poteau", pt[1], pt[2], 0.6, nil, { sign = true })
			end
		elseif not k.background then
			add("zone:" .. k.zone .. ":" .. k.kind, k.x, k.z, k.r, nil, { flat = k.flat, domain = k.terr ~= nil })
		end
	end
	print(string.format("  [carte] identité des zones : %d kits, %d Parts (budget %d) ; refusés : %d", #zplan.kits, zplan.parts, zplan.budget, #zplan.rejected))
	do
		local keys = {}
		for k, n in pairs(zplan.byKind) do
			keys[#keys + 1] = k .. " " .. n
		end
		table.sort(keys)
		print("  [carte] kits par zone : " .. table.concat(keys, ", "))
	end
	print("  [carte] décor inventorié : " .. #objects .. " objets (plan, forêts, village, décor fin, Decor, domaines, secrets, cabane)")

	---------------------------------------------------------------- 1. Décor et chemins
	suite("Carte (passe 2) : décor et chemins (dégagement de " .. CLEAR .. " studs, chevauchements, hauteur, eau)")
	local function report(label, list)
		if #list > 0 then
			print("  [carte] " .. label .. " (" .. #list .. ") : " .. table.concat(list, " ; ", 1, math.min(#list, 40)))
		end
	end
	local nearPath, overlaps, badY, wet = {}, {}, {}, {}
	for _, o in ipairs(objects) do
		local d = G.pathEdgeDist(o.x, o.z) - o.r
		if d < CLEAR and not o.o.sign then
			nearPath[#nearPath + 1] = string.format("%s (%.0f, %.0f) à %.1f", o.src, o.x, o.z, d)
		end
		if type(o.y) == "number" then
			local want = o.o.water and Scenery.WATER_TOP or G.groundY(o.x, o.z)
			if math.abs(o.y - want) > 0.1 then
				badY[#badY + 1] = string.format("%s (%.0f, %.0f) y %.2f au lieu de %.2f", o.src, o.x, o.z, o.y, want)
			end
		end
		if not (o.o.water or o.o.shore) and G.waterEdgeDist(o.x, o.z, false) < o.r * 0.5 then
			wet[#wet + 1] = string.format("%s (%.0f, %.0f)", o.src, o.x, o.z)
		end
	end
	for i = 1, #objects do
		local a = objects[i]
		for j = i + 1, #objects do
			local b = objects[j]
			local underTrees = (a.o.ground and b.o.grove) or (b.o.ground and a.o.grove) -- herbe sous un bosquet : normal
			if not (a.o.flat or b.o.flat or underTrees) and dist(a.x, a.z, b.x, b.z) < a.r + b.r - 0.25 then
				overlaps[#overlaps + 1] = string.format("%s / %s à (%.0f, %.0f)", a.src, b.src, a.x, a.z)
			end
		end
	end
	-- décor procédural des domaines : posé sur le sol de son domaine (bas à y0, au plus 0,6 enfoncé pour les troncs inclinés)
	for _, tp in ipairs(terrParts) do
		local gap = tp.g.bottom - tp.y0
		if gap > 0.25 or gap < -0.7 then
			badY[#badY + 1] = string.format("domaine %s %s bas %.2f (sol %.2f)", tp.key, tp.p.Name, tp.g.bottom, tp.y0)
		end
	end
	-- secrets : posés sur le sol réel (plateau du château pour le cœur de lave)
	local sparts = {}
	Scenery.secrets(helpers(sparts), {}, Config, G)
	for _, p in ipairs(sparts) do
		if p.Name == "ShrineBase" then
			local g = geo(p)
			local gy = G.groundY(g.x, g.z)
			if math.abs(g.bottom - gy) > 0.05 then
				badY[#badY + 1] = string.format("secret (%.0f, %.0f) socle à %.2f (sol %.2f)", g.x, g.z, g.bottom, gy)
			end
		end
	end
	report("décor à moins de " .. CLEAR .. " studs d'un chemin", nearPath)
	report("décors qui se chevauchent", overlaps)
	report("décor enfoncé ou flottant", badY)
	report("décor dans l'eau", wet)
	check("Décor : aucun objet à moins de " .. CLEAR .. " studs du bord d'un chemin (" .. #nearPath .. ")", #nearPath == 0)
	check("Décor : aucune paire d'objets dont les emprises se chevauchent (" .. #overlaps .. ")", #overlaps == 0)
	check("Décor : chaque objet posé sur le sol réel (MapGeo.groundY ; nénuphars à la surface de l'eau) (" .. #badY .. ")", #badY == 0)
	check("Décor : aucun objet dans l'eau hors nénuphars, roseaux et mares des domaines (" .. #wet .. ")", #wet == 0)

	---------------------------------------------------------------- 2. Réseau de chemins : jonctions, croisements, culs-de-sac
	suite("Carte (passe 2) : réseau de chemins (aucun croisement sans jonction, aucun chemin vers nulle part)")
	local discs = { { M2.plaza.x, M2.plaza.z, M2.plaza.r } }
	if M2.market then
		discs[#discs + 1] = { M2.market.x, M2.market.z, M2.market.r }
	end
	local function inDisc(x, z, pad)
		for _, d in ipairs(discs) do
			if dist(x, z, d[1], d[2]) <= d[3] + (pad or 0) then
				return true
			end
		end
		return false
	end
	local segs = {}
	for _, p in ipairs(M2.paths) do
		local half = p.kind == "minor" and M2.minorHalf or M2.pathHalf
		for k = 1, #p.pts - 1 do
			segs[#segs + 1] = { p.pts[k][1], p.pts[k][2], p.pts[k + 1][1], p.pts[k + 1][2], half = half, name = p.name, y = p.y or 0 }
		end
	end
	local function endsOn(p, s, tol) -- une extrémité du chemin p est-elle posée sur le segment s ?
		for _, e in ipairs({ p.pts[1], p.pts[#p.pts] }) do
			if MapGeo.distToSegment(e[1], e[2], s[1], s[2], s[3], s[4]) <= s.half + tol then
				return true
			end
		end
		return false
	end
	local byName = {}
	for _, p in ipairs(M2.paths) do
		byName[p.name] = p
	end
	local crossings = {}
	for i = 1, #segs do
		for j = i + 1, #segs do
			local a, b = segs[i], segs[j]
			if a.name ~= b.name and a.y == b.y then
				local touch = MapGeo.segmentsCross(a[1], a[2], a[3], a[4], b[1], b[2], b[3], b[4])
				if not touch then -- recouvrement sans croisement exact : deux dalles parallèles trop proches
					local dmin = math.min(MapGeo.distToSegment(a[1], a[2], b[1], b[2], b[3], b[4]), MapGeo.distToSegment(a[3], a[4], b[1], b[2], b[3], b[4]),
						MapGeo.distToSegment(b[1], b[2], a[1], a[2], a[3], a[4]), MapGeo.distToSegment(b[3], b[4], a[1], a[2], a[3], a[4]))
					touch = dmin < a.half + b.half
				end
				if touch then
					local junction = endsOn(byName[a.name], b, 0.5) or endsOn(byName[b.name], a, 0.5)
					local mx, mz = (a[1] + a[3]) / 2, (a[2] + a[4]) / 2
					local hidden = false -- les deux tronçons se touchent sous le dallage de la place ou du marché
					for _, e in ipairs({ { a[1], a[2] }, { a[3], a[4] } }) do
						for _, f in ipairs({ { b[1], b[2] }, { b[3], b[4] } }) do
							if dist(e[1], e[2], f[1], f[2]) < 0.5 and inDisc(e[1], e[2], 0) then
								hidden = true
							end
						end
					end
					if not junction and not hidden then
						crossings[#crossings + 1] = a.name .. " x " .. b.name .. string.format(" (%.0f, %.0f)", mx, mz)
					end
				end
			end
		end
	end
	-- culs-de-sac : chaque extrémité mène quelque part (place, marché, base, entrée d'un domaine, pont, arène, cabane, autre chemin)
	local anchors = {}
	local function anchor(x, z, r, what)
		anchors[#anchors + 1] = { x, z, r, what }
	end
	for _, b in ipairs(G.bases) do
		anchor(b.x, b.z, 1, "base")
	end
	for _, t in ipairs(G.terrs) do
		anchor(t.entry.x, t.entry.z, 8, "domaine " .. t.key)
	end
	for _, b in ipairs(G.bridges) do
		local ns = b.axis == "NS"
		for _, s in ipairs({ -1, 1 }) do
			anchor(b.x + (ns and 0 or s * b.len / 2), b.z + (ns and s * b.len / 2 or 0), 5, "pont " .. b.name)
		end
	end
	anchor(M2.arena.entry.x, M2.arena.entry.z, 2, "arène")
	anchor(cab.x, cab.z + (cab.door == "north" and -1 or 1) * (cab.d / 2 + 2), 3, "cabane")
	local deadEnds = {}
	for _, p in ipairs(M2.paths) do
		for _, e in ipairs({ p.pts[1], p.pts[#p.pts] }) do
			local ok = inDisc(e[1], e[2], 1)
			for _, a in ipairs(anchors) do
				if dist(e[1], e[2], a[1], a[2]) <= a[3] then
					ok = true
				end
			end
			for _, s in ipairs(segs) do
				if s.name ~= p.name and s.y == (p.y or 0) and MapGeo.distToSegment(e[1], e[2], s[1], s[2], s[3], s[4]) <= s.half + 0.5 then
					ok = true
				end
			end
			if not ok then
				deadEnds[#deadEnds + 1] = string.format("%s (%.0f, %.0f)", p.name, e[1], e[2])
			end
		end
	end
	report("chemins qui se croisent ou se recouvrent sans jonction", crossings)
	report("chemins vers nulle part", deadEnds)
	check("Chemins : aucun croisement ni recouvrement sans jonction (" .. #crossings .. ")", #crossings == 0)
	check("Chemins : chaque extrémité mène à la place, au marché, une base, un domaine, un pont, l'arène, la cabane ou un autre chemin (" .. #deadEnds .. ")", #deadEnds == 0)

	---------------------------------------------------------------- 3. Eau : au ras du sol, continue, berges
	suite("Carte (passe 2) : eau au ras du sol, rivière d'un bord à l'autre, berges, ponts qui franchissent")
	local wparts = {}
	Scenery.rivers(helpers(wparts), {}, Config, G)
	Scenery.lakes(helpers(wparts), {}, Config, G)
	local waterN, floating, banks, beds = 0, 0, 0, 0
	local rx0, rx1 = math.huge, -math.huge
	for _, p in ipairs(wparts) do
		local g = geo(p)
		if p.Material == "Material.Glass" and p.Name ~= "Waterfall" then
			waterN = waterN + 1
			if g.top > Scenery.WATER_TOP + 0.01 or g.bottom > 0.05 then
				floating = floating + 1
			end
			if p.Name == "RiverNorth" then
				local half = p.Size.Z / 2 -- segment est-ouest : la longueur est Size.Z (lookAt)
				rx0, rx1 = math.min(rx0, g.x - half), math.max(rx1, g.x + half)
			end
		elseif p.Name == "RiverBank" or p.Name == "LakeShore" then
			banks = banks + 1
		elseif p.Name == "RiverBed" then
			beds = beds + 1
		end
	end
	check("Eau : " .. waterN .. " plaques, dessus au plus à " .. Scenery.WATER_TOP .. " au-dessus de l'herbe (aucune plaque flottante : " .. floating .. ")", waterN >= 4 and floating == 0)
	check(string.format("Rivière du Nord : continue d'un bord du sol à l'autre (x %.0f .. %.0f, sol ± %d)", rx0, rx1, M2.backdrop.w / 2), rx0 <= -M2.backdrop.w / 2 + 0.5 and rx1 >= M2.backdrop.w / 2 - 0.5)
	check("Eau : berges de gravier (" .. banks .. ") et lits (" .. beds .. ") sous chaque cours d'eau ; aucune douve rectangulaire", banks >= 2 * #M2.rivers + #M2.lakes and beds >= #M2.rivers and G.moat == nil)
	check("Eau : lit, berges, rive des lacs et eau sur 4 couches distinctes (>= 0,05 d'écart : aucun z-fighting à la jonction ruisseau / bassin / rivière)", Scenery.BANK_TOP - Scenery.BED_TOP >= 0.05 and Scenery.SHORE_TOP - Scenery.BANK_TOP >= 0.05 and Scenery.WATER_TOP - Scenery.SHORE_TOP >= 0.05)
	check("Eau : couleur bleu-vert douce, transparence 0,3 (verre)", (function()
		for _, p in ipairs(wparts) do
			if p.Material == "Material.Glass" and p.Name ~= "Waterfall" and p.Name ~= "WitchPond" then
				local c = p.Color
				if math.abs(p.Transparency - 0.3) > 0.01 or c.B * 255 > 200 or c.G < c.R then
					return false
				end
			end
		end
		return true
	end)())
	check("Ruisseau de la cascade : part du bassin (" .. tostring(M2.fallPool and M2.fallPool.r) .. ") et rejoint la rivière du Nord", (function()
		local fb
		for _, rv in ipairs(M2.rivers) do
			if rv.name == "FallBrook" then
				fb = rv
			end
		end
		if not (fb and M2.fallPool) then
			return false
		end
		local a, b = fb.pts[1], fb.pts[#fb.pts]
		return dist(a[1], a[2], M2.fallPool.x, M2.fallPool.z) < M2.fallPool.r and MapGeo.distToPoly(b[1], b[2], M2.rivers[1].pts) < M2.rivers[1].width / 2
	end)())
	check("Ponts : chaque pont enjambe toute la largeur de sa rivière et ses berges", (function()
		for _, b in ipairs(G.bridges) do
			local rv = M2.rivers[b.river]
			if b.len < rv.width + 2 * Scenery.BANK_W then
				return false
			end
		end
		return true
	end)())
	-- PASSE 4 DÉCOR (« pont de bois cassé ») : contrôle PERMANENT de chaque pont de bois et ponton, carte ET hub, sur les plans purs de BridgeKit
	-- (repère local du pont : s le long, n en travers ; size = { travers, hauteur, long }). Mesuré : planches dans l'emprise, même largeur, même
	-- hauteur, jointives sans se recouvrir ; poteaux réguliers et symétriques ; deux lisses parallèles par niveau ; rien hors de l'emprise ; rien
	-- en travers du tablier au-dessus des planches (entrées ouvertes) ; aucune paire de faces coplanaires de même sens qui se recouvrent.
	local function bridgeIssues(b, label, needClear)
		local bad = {}
		local function flag(msg)
			bad[#bad + 1] = label .. " : " .. msg
		end
		local E = 1e-6
		local planks, posts, rails = {}, { [-1] = {}, [1] = {} }, {}
		for _, sp in ipairs(b.specs) do
			local sx, sy, sz = sp.size[1], sp.size[2], sp.size[3]
			if math.abs(sp.s) + sz / 2 > b.len / 2 + E or math.abs(sp.n) + sx / 2 > b.w / 2 + E then
				flag(sp.name .. " hors de l'emprise")
			end
			if math.abs(sp.yaw - b.frame.yaw) > E then
				flag(sp.name .. " pas dans l'axe du pont")
			end
			if sp.role == "plank" then
				planks[#planks + 1] = sp
			elseif sp.role == "post" then
				local t = posts[sp.n > 0 and 1 or -1]
				t[#t + 1] = sp.s
			elseif sp.role == "rail" then
				rails[#rails + 1] = sp
			end
			if sp.role ~= "plank" and sp.role ~= "abutment" and sp.y - sy / 2 >= b.deckTop - E and sx > 0.8 then
				flag(sp.name .. " barre le tablier")
			end
		end
		table.sort(planks, function(a, c) return a.s < c.s end)
		if #planks < 2 then
			flag("moins de 2 planches")
		end
		for k, pl in ipairs(planks) do
			if math.abs(pl.size[1] - b.w) > E or math.abs(pl.y - planks[1].y) > E or math.abs(pl.size[3] - planks[1].size[3]) > E then
				flag("planche " .. k .. " décalée (largeur, hauteur ou longueur différente)")
			end
			if math.abs(pl.n) > E then
				flag("planche " .. k .. " décalée sur le côté")
			end
			local nx = planks[k + 1]
			if nx then
				local jeu = (nx.s - nx.size[3] / 2) - (pl.s + pl.size[3] / 2)
				if jeu < 0.02 or jeu > 0.3 then
					flag(string.format("planches %d/%d : jeu %.2f (recouvrement ou trou)", k, k + 1, jeu))
				end
			end
		end
		if #posts[-1] ~= #posts[1] or #posts[1] < 2 then
			flag("poteaux en nombre différent des deux côtés")
		else
			table.sort(posts[-1])
			table.sort(posts[1])
			local step = posts[1][2] - posts[1][1]
			for k = 1, #posts[1] do
				if math.abs(posts[1][k] - posts[-1][k]) > E or (k > 1 and math.abs(posts[1][k] - posts[1][k - 1] - step) > 1e-4) then
					flag("poteaux irréguliers ou non symétriques")
					break
				end
			end
		end
		local levels = {}
		for _, r in ipairs(rails) do
			local key = string.format("%.3f", r.y)
			levels[key] = levels[key] or {}
			table.insert(levels[key], r)
		end
		local nLevels = 0
		for _, lv in pairs(levels) do
			nLevels = nLevels + 1
			if #lv ~= 2 or math.abs(lv[1].n + lv[2].n) > E or math.abs(lv[1].s - lv[2].s) > E or math.abs(lv[1].size[3] - lv[2].size[3]) > E then
				flag("lisses d'un niveau non appariées (2 parallèles symétriques attendues)")
			end
		end
		if nLevels < 1 then
			flag("aucune lisse")
		end
		if needClear and b.clear < 8 then
			flag(string.format("passage libre %.1f < 8", b.clear))
		end
		-- z-fighting : deux faces de même sens dans le même plan, avec une aire commune
		local vis = {}
		for _, sp in ipairs(b.specs) do
			if (sp.transp or 0) < 1 then
				vis[#vis + 1] = { { sp.n - sp.size[1] / 2, sp.n + sp.size[1] / 2 }, { sp.y - sp.size[2] / 2, sp.y + sp.size[2] / 2 }, { sp.s - sp.size[3] / 2, sp.s + sp.size[3] / 2 }, sp.name }
			end
		end
		local zf = 0
		for i = 1, #vis do
			for j = i + 1, #vis do
				local A, B = vis[i], vis[j]
				for ax = 1, 3 do
					local o1, o2 = ax % 3 + 1, (ax + 1) % 3 + 1
					local ov1 = math.min(A[o1][2], B[o1][2]) - math.max(A[o1][1], B[o1][1])
					local ov2 = math.min(A[o2][2], B[o2][2]) - math.max(A[o2][1], B[o2][1])
					if ov1 > 0.01 and ov2 > 0.01 and (math.abs(A[ax][1] - B[ax][1]) < 0.005 or math.abs(A[ax][2] - B[ax][2]) < 0.005) then
						zf = zf + 1
					end
				end
			end
		end
		if zf > 0 then
			flag(zf .. " faces coplanaires qui se recouvrent")
		end
		return bad
	end
	local brBad, brN = {}, 0
	local function addIssues(list)
		for _, m in ipairs(list) do
			brBad[#brBad + 1] = m
		end
	end
	for _, b in ipairs(G.bridges) do
		if not b.stone then
			local bp = Scenery.woodBridgePlan(b, M2)
			if bp then
				brN = brN + 1
				addIssues(bridgeIssues(bp, "pont " .. tostring(b.name), true))
				-- culées sur les berges : leur bord intérieur reste hors de l'eau de la rivière enjambée
				local rv = M2.rivers[b.river]
				for _, sp in ipairs(bp.specs) do
					if sp.role == "abutment" and math.abs(sp.s) - sp.size[3] / 2 < rv.width / 2 then
						brBad[#brBad + 1] = "pont " .. tostring(b.name) .. " : culée dans l'eau"
					end
				end
			end
		end
	end
	for k, dk in ipairs(G.docks) do
		local bp = Scenery.dockPlan(dk)
		if bp then
			brN = brN + 1
			addIssues(bridgeIssues(bp, "ponton " .. k, false))
			local lk = M2.lakes[dk.lake]
			for _, sp in ipairs(bp.specs) do
				if sp.role == "abutment" and lk then
					-- extrémité intérieure de la culée (côté lac) : sur la rive de gravier ou hors du lac, jamais dans l'eau profonde
					local inner = sp.s + sp.size[3] / 2
					local px, pz = bp.center[1] + bp.frame.ux * inner, bp.center[2] + bp.frame.uz * inner
					if dist(px, pz, lk.x, lk.z) < lk.r - 1.5 then
						brBad[#brBad + 1] = "ponton " .. k .. " : culée dans le lac"
					end
				end
			end
		end
	end
	T.bridgeIssues = bridgeIssues
	check("Ponts : " .. brN .. " ponts de bois et pontons propres (planches jointives dans l'emprise, poteaux réguliers, lisses parallèles, entrées ouvertes, passage ≥ 8 sur les ponts, culées hors de l'eau, aucun z-fighting) (" .. #brBad .. (#brBad > 0 and " : " .. table.concat(brBad, " ; ", 1, math.min(4, #brBad)) or "") .. ")", brN >= 2 and #brBad == 0)
	check("Ponts : plus de modèle Blender posé sur le pont procédural (Config.Assets.bridgeModel = false, propsPlan.bridge = 0)", Config.Assets.bridgeModel == false and (Config.Assets.propsPlan or {}).bridge == 0)

	---------------------------------------------------------------- PASSE 4 DÉCOR : identité par zone (Shared/ZoneDecor), mesurée sur le plan pur
	suite("Carte (passe 4) : identité visuelle de chaque zone, palettes distinctes, budget séparé, posé au sol, rien sur une zone de jeu")
	local zp, ZD = T.zplan, T.ZoneDecor
	local function cnt(z, k)
		return ZD.count(zp, z, k)
	end
	check("Arène : motif de sable (" .. cnt("arena", "pattern") .. ") et braseros devant le mur (" .. cnt("arena", "brazier") .. " ≥ 3)", cnt("arena", "pattern") == 1 and cnt("arena", "brazier") >= 3)
	check("Marché : arche d'entrée à enseigne (" .. cnt("market", "arch") .. "), fontaine (" .. cnt("market", "fountain") .. "), jardinières (" .. cnt("market", "planter") .. " ≥ 3), caisses (" .. cnt("market", "crates") .. ")", cnt("market", "arch") == 1 and cnt("market", "fountain") == 1 and cnt("market", "planter") >= 3 and cnt("market", "crates") >= 1)
	check("Bases : un portail par base (" .. cnt("base", "gate") .. "/" .. #G.bases .. "), clôtures (" .. cnt("base", "fence") .. " ≥ 6), potagers (" .. cnt("base", "garden") .. " ≥ 3)", cnt("base", "gate") == #G.bases and cnt("base", "fence") >= 6 and cnt("base", "garden") >= 3)
	check("Forêt : ruines (" .. cnt("forest", "ruins") .. "), tour de guet (" .. cnt("forest", "watchtower") .. "), souches, troncs et champignons (" .. (cnt("forest", "stump") + cnt("forest", "log") + cnt("forest", "mushrooms")) .. " ≥ 5)", cnt("forest", "ruins") >= 1 and cnt("forest", "watchtower") == 1 and cnt("forest", "stump") + cnt("forest", "log") + cnt("forest", "mushrooms") >= 5)
	check("Feu (Zed) : braseros (" .. cnt("fire", "brazier") .. " ≥ 3), fissures de lave (" .. cnt("fire", "lava") .. " ≥ 4), cristaux braise (" .. cnt("fire", "crystals") .. " ≥ 2), basalte (" .. cnt("fire", "rock") .. " ≥ 2), volcan en fond (" .. cnt("fire", "volcano") .. ")", cnt("fire", "brazier") >= 3 and cnt("fire", "lava") >= 4 and cnt("fire", "crystals") >= 2 and cnt("fire", "rock") >= 2 and cnt("fire", "volcano") == 1)
	check("Nature (Mara) : grand arbre (" .. cnt("nature", "bigTree") .. "), champignons luminescents (" .. cnt("nature", "mushrooms") .. " ≥ 3), cristaux verts (" .. cnt("nature", "crystals") .. "), brume (" .. cnt("nature", "mist") .. ")", cnt("nature", "bigTree") == 1 and cnt("nature", "mushrooms") >= 3 and cnt("nature", "crystals") >= 1 and cnt("nature", "mist") >= 1)
	check("Glace (Gus) : chaque ferme a de la neige (≥ 3 plaques), un cristal et des sapins enneigés en lisière (≥ 2) ; au moins une mare gelée", (function()
		local per = {}
		for _, k in ipairs(zp.kits) do
			if k.zone == "ice" then
				local key = k.terr
				if k.kind == "fir" then
					local best, bd = nil, math.huge
					for _, t in ipairs(G.terrs) do
						if t.key:sub(1, 3) == "gus" and dist(k.x, k.z, t.x, t.z) < bd then
							best, bd = t.key, dist(k.x, k.z, t.x, t.z)
						end
					end
					key = best
				end
				per[key] = per[key] or {}
				per[key][k.kind] = (per[key][k.kind] or 0) + 1
			end
		end
		local gus = 0
		for _, t in ipairs(G.terrs) do
			if t.key:sub(1, 3) == "gus" then
				gus = gus + 1
				local c = per[t.key] or {}
				if (c.snow or 0) < 3 or (c.crystals or 0) < 1 or (c.fir or 0) < 2 then
					return false
				end
			end
		end
		return gus == 2 and cnt("ice", "pond") >= 1
	end)())
	local mf, mi, mn = ZD.meanColor(zp, "fire"), ZD.meanColor(zp, "ice"), ZD.meanColor(zp, "nature")
	local function cdist(a, b)
		return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2)
	end
	check(string.format("Palettes : Feu sombre et chaud (%.0f, %.0f, %.0f), Glace claire et froide (%.0f, %.0f, %.0f), Nature verte (%.0f, %.0f, %.0f), deux à deux distinctes (> 60)", mf[1], mf[2], mf[3], mi[1], mi[2], mi[3], mn[1], mn[2], mn[3]),
		mf[1] > mf[3] + 10 and mf[1] + mf[2] + mf[3] < 400 and mi[3] >= mi[1] and math.min(mi[1], mi[2], mi[3]) > 120 and mn[2] > mn[1] + 15 and mn[2] > mn[3] and cdist(mf, mi) > 60 and cdist(mf, mn) > 60 and cdist(mi, mn) > 60)
	local srcSc = fs.readFile("roblox/src/ServerScriptService/Scenery.lua")
	check("Feu : plateau du château en cendre et falaise de basalte (plus d'herbe verte), pavage de la cour assombri ; Glace : neige sur le toit de la grange, haies givrées",
		srcSc:find('Name = "CastlePlateau"', 1, true) ~= nil and srcSc:find("Color = rgb(108, 150, 84), Material = Enum.Material.Grass", 1, true) == nil and srcSc:find('Name = "BarnSnow"', 1, true) ~= nil and Scenery.HEDGE.gus.col[3] > Scenery.HEDGE.gus.col[1])
	-- règles de pose : au sol, aucune Part sous le sol ni flottante, aucun lampadaire ni drapeau, budget séparé, lumières comptées
	local floatBad, nameBad, lights = {}, {}, 0
	for _, k in ipairs(zp.kits) do
		local minB = math.huge
		for _, sp in ipairs(k.specs) do
			local hgt = sp.size[2]
			minB = math.min(minB, sp.ly - hgt / 2)
			if sp.name:find("Flag") or sp.name:find("Lamp") or sp.name:find("Banner") then
				nameBad[#nameBad + 1] = sp.name
			end
			if sp.light then
				lights = lights + 1
			end
		end
		if minB < -0.3 or minB > 0.3 then
			floatBad[#floatBad + 1] = string.format("%s:%s bas %.2f", k.zone, k.kind, minB)
		end
	end
	check("Identité des zones : chaque kit posé sur son sol (bas à ±0,3 : " .. #floatBad .. (#floatBad > 0 and " : " .. table.concat(floatBad, ", ", 1, math.min(3, #floatBad)) or "") .. ") ; aucun lampadaire ni drapeau (" .. #nameBad .. ")", #floatBad == 0 and #nameBad == 0)
	check("Identité des zones : " .. zp.parts .. " Parts (budget séparé Config.ZONE_DECOR " .. Config.ZONE_DECOR.budgetParts .. ") ; " .. lights .. " PointLight (≤ 12, le client n'en allume que " .. Config.GRAPHICS.perf.maxPointLights .. ")",
		zp.parts <= Config.ZONE_DECOR.budgetParts and lights <= 12)
	local A2 = Config.Assets
	local total = 1200 + 600 + Config.propsWorstCase() + 12 * Config.PLOT_COUNT * A2.propsMaxParts.nest + A2.decorBudgetParts + A2.decorFallbackParts + A2.groveBudgetParts + A2.hubShopBudgetParts + A2.modelsMaxParts["hub.kiosk"] + Config.ZONE_DECOR.budgetParts
	check("Budget total : formule de tests/run.luau + identité des zones = " .. total .. " ≤ " .. Config.Map.totalBudgetParts, total <= Config.Map.totalBudgetParts)
	check("Culling : le décor d'identité d'un domaine (ZoneDecor_<clé>) est masqué de loin avec le territoire ; l'arène Blender masque aussi le motif de sable",
		fs.readFile("roblox/src/StarterPlayerScripts/Culling.client.lua"):find('"ZoneDecor_" .. key', 1, true) ~= nil and table.concat(DecorData.families.arena_colosseum.hide, ","):find("ArenaPattern", 1, true) ~= nil)
	check("Identité des zones : arches et portails à cheval sur le chemin, poteaux hors du chemin ; volcan hors de la zone jouable, sous 40 studs", (function()
		for _, k in ipairs(zp.kits) do
			if k.sign then
				for _, pt in ipairs(k.posts or {}) do
					if G.pathEdgeDist(pt[1], pt[2]) < 0.8 then
						return false
					end
				end
				if G.pathEdgeDist(k.x, k.z) > 0 then
					return false
				end
			end
			if k.kind == "volcano" then
				local B = M2.bounds
				local top = 0
				for _, sp in ipairs(k.specs) do
					top = math.max(top, sp.ly + sp.size[2] / 2)
				end
				if not (k.z + k.r < B.z0 or k.z - k.r > B.z1 or k.x + k.r < B.x0 or k.x - k.r > B.x1) or top > 40 then
					return false
				end
			end
		end
		return true
	end)())
	-- les zones du jeu de base restent hors de l'eau (aucune fixture posée sur la rivière, le ruisseau ou le bassin)
	local fixtures = { { "place", M2.plaza }, { "marché", M2.market }, { "halle", M2.hall }, { "Grand Œuf", M2.bigEgg }, { "arène", M2.arena } }
	local wetFix = {}
	for _, f in ipairs(fixtures) do
		if G.waterEdgeDist(f[2].x, f[2].z, true) < f[2].r then
			wetFix[#wetFix + 1] = f[1]
		end
	end
	for _, t in ipairs(G.terrs) do
		if G.waterEdgeDist(t.x, t.z, true) < t.r then
			wetFix[#wetFix + 1] = t.key
		end
	end
	check("Eau : aucune zone (place, marché, halle, Grand Œuf, arène, domaines) n'empiète sur l'eau (" .. table.concat(wetFix, ", ") .. ")", #wetFix == 0)

	---------------------------------------------------------------- 4. Relief : pas de grosse pierre, lisière basse
	suite("Carte (passe 2) : relief sobre (aucune sphère grise géante, lisière de collines basses hors de la zone jouable)")
	local rparts = {}
	Scenery.relief(helpers(rparts), {}, Config, {})
	local grey, tall, inside = 0, 0, 0
	local B = M2.bounds
	for _, p in ipairs(rparts) do
		if p.Name == "Ridge" or p.Name == "Hill" or p.Name == "Backdrop" then
			local g = geo(p)
			local c = p.Color
			if p.Material ~= "Material.Grass" or c.G < c.R * 1.3 then
				grey = grey + 1
			end
			if g.top > 40 then
				tall = tall + 1
			end
			if p.Name == "Ridge" then
				-- rayon au sol de la calotte : sqrt(R^2 - cy^2)
				local R = p.Size.X / 2
				local foot = math.sqrt(math.max(0, R * R - g.y * g.y))
				if g.x + foot > B.x0 and g.x - foot < B.x1 and g.z + foot > B.z0 and g.z - foot < B.z1 then
					local nx, nz = math.max(B.x0, math.min(g.x, B.x1)), math.max(B.z0, math.min(g.z, B.z1))
					if dist(nx, nz, g.x, g.z) < foot then
						inside = inside + 1
					end
				end
			end
		end
	end
	check("Relief : aucune colline en roche grise (ardoise) ni plus haute que 40 studs (" .. grey .. " grises, " .. tall .. " trop hautes)", grey == 0 and tall == 0)
	check("Relief : la lisière (" .. #M2.hills .. " calottes) reste hors de la zone jouable (" .. inside .. " empiètent)", inside == 0)
	check("Relief : la crête de falaises Blender n'est plus posée (Config.Assets.reliefRow = false)", Config.Assets.reliefRow == false)

	---------------------------------------------------------------- 5. Bords des domaines, halle du marché
	suite("Carte (passe 2) : haies des domaines (≤ 6 studs, aucun grand plan rouge) et halle du marché (sol, cloisons, ouverte vers le marché)")
	local hedge, hedgeBad, onPath, doors = 0, 0, 0, 0
	for _, t in ipairs(G.terrs) do
		if t.rival > 0 then
			local list = {}
			Scenery.enclosure(helpers(list), t, {}, Config, G)
			for _, p in ipairs(list) do
				local g = geo(p)
				local c = p.Color
				if g.top > 6.01 or (c.R > 0.6 and c.G < 0.4) or p.Material == "Material.Neon" then
					hedgeBad = hedgeBad + 1
				end
				if p.Name == "Hedge" then
					hedge = hedge + 1
					if G.pathEdgeDist(g.x, g.z) < 1 then
						onPath = onPath + 1
					end
				elseif p.Name == "ZoneGateDoor" then
					doors = doors + 1
				end
			end
		end
	end
	-- haies : aucun objet de décor, torche ou panneau d'entrée (Builder : torches à ± 4 de l'entrée, panneau à x + 8) coupé par un segment
	local hedgeHits = {}
	local extras = {}
	for _, t in ipairs(G.terrs) do
		if t.rival > 0 then
			local ep = G.entryProps(t) -- RETOURS STUDIO 4 : positions réelles (hors chemins), plus ± 4 / + 8 en X
			for _, tp in ipairs(ep.torches) do
				extras[#extras + 1] = { src = "torche " .. t.key, x = tp[1], z = tp[2], r = 0.8 }
			end
			extras[#extras + 1] = { src = "panneau " .. t.key, x = ep.sign.x, z = ep.sign.z, r = 3.5 }
		end
	end
	for _, t in ipairs(G.terrs) do
		if t.rival > 0 then
			local list = {}
			Scenery.enclosure(helpers(list), t, {}, Config, G)
			for _, p in ipairs(list) do
				if p.Name == "Hedge" and p.CFrame and p.CFrame.look then
					local lk = p.CFrame.look
					local ll = math.sqrt(lk[1] ^ 2 + lk[2] ^ 2)
					local c = p.CFrame.Position
					local hx, hz = lk[1] / ll * p.Size.Z / 2, lk[2] / ll * p.Size.Z / 2
					for _, lst in ipairs({ objects, extras }) do
						for _, o in ipairs(lst) do
							if MapGeo.distToSegment(o.x, o.z, c.X - hx, c.Z - hz, c.X + hx, c.Z + hz) < o.r + 1 then
								hedgeHits[#hedgeHits + 1] = string.format("%s (%.0f, %.0f)", o.src, o.x, o.z)
							end
						end
					end
				end
			end
		end
	end
	report("objets coupés par une haie", hedgeHits)
	check("Haies : aucun objet, torche ni panneau d'entrée coupé par un segment de haie (" .. #hedgeHits .. ")", #hedgeHits == 0)
	local srcB = fs.readFile("roblox/src/ServerScriptService/Builder.lua")
	check("Domaines : " .. hedge .. " segments de haie, tous ≤ 6 studs, aucun rouge ni néon (" .. hedgeBad .. "), aucun sur un chemin (" .. onPath .. ")", hedge >= 20 and hedgeBad == 0 and onPath == 0)
	check("Domaines verrouillés : portail de bois à l'entrée (" .. doors .. ") ; barrière ZoneGate invisible et stable (plus de cylindre néon rouge)", doors >= 1 and srcB:find('Name = "ZoneGate"', 1, true) ~= nil and srcB:find("Color3.fromRGB(255, 70, 90), Material = Enum.Material.Neon", 1, true) == nil and srcB:find('gate:SetAttribute("Steady", true)', 1, true) ~= nil)
	check("Client : la barrière stable ne pulse plus (attribut Steady)", fs.readFile("roblox/src/StarterPlayerScripts/Animations.client.lua"):find('gate:GetAttribute("Steady") == true', 1, true) ~= nil)
	local hparts = {}
	Scenery.plaza(helpers(hparts), {}, Config)
	local floor, walls, frontWalls, pillarsWhite = nil, 0, 0, 0
	local hl = M2.hall
	local fx, fz = M2.market.x - hl.x, M2.market.z - hl.z
	local fl = math.sqrt(fx * fx + fz * fz)
	for _, p in ipairs(hparts) do
		local g = geo(p)
		if p.Name == "HallFloor" then
			floor = p
		elseif p.Name == "HallWall" then
			walls = walls + 1
			if ((g.x - hl.x) * fx + (g.z - hl.z) * fz) / fl > 0.3 * (hl.r - 1.5) then
				frontWalls = frontWalls + 1
			end
		elseif p.Name == "HallPillar" and p.Color.R > 0.8 and p.Color.G > 0.8 then
			pillarsWhite = pillarsWhite + 1
		end
	end
	local col = Config.PATH_STYLE.color
	local fg = floor and geo(floor)
	check("Halle : sol dallé (même pierre et couleur que les chemins), au ras du sol, qui couvre toute la halle", floor ~= nil and floor.Material == "Material." .. Config.PATH_STYLE.material and math.abs(floor.Color.R * 255 - col[1]) < 0.5 and fg.top <= 0.3 and fg.r >= hl.r)
	check("Halle : " .. walls .. " cloisons (dos et côtés), aucune face au marché (" .. frontWalls .. "), piliers de bois (blancs : " .. pillarsWhite .. ")", walls >= 4 and frontWalls == 0 and pillarsWhite == 0)
	-- vendeurs, kiosque et comptoir Sécurité hors des cloisons de la halle
	local blockedV = 0
	if okL and layout then
		for _, v in ipairs(layout.list) do
			if dist(v.x, v.z, hl.x, hl.z) < hl.r + v.r and dist(v.x, v.z, hl.x, hl.z) > hl.r - 4 - v.r then
				blockedV = blockedV + 1
			end
		end
	end
	local sec = M2.security
	check("Marché : vendeurs (" .. (okL and #layout.list or 0) .. ") et comptoir Sécurité accessibles (aucun sur la ligne des cloisons : " .. blockedV .. ")", okL and blockedV == 0 and dist(sec.x, sec.z, hl.x, hl.z) > hl.r + sec.r)
	---------------------------------------------------------------- 6. Hub (PASSE 3) : 300 x 300, collines basses, un seul matériau de chemin, ni chevauchement ni Part flottante
	suite("Hub (passe 3) : emprise 300 x 300, collines basses (palette de la carte), un seul matériau de chemin, aucune surface coplanaire, aucune Part flottante")
	do
		-- Roblox factice avec de VRAIES rotations (lookAt, Angles, produit) : les piliers, linteaux et pierres sont mesurés à leur place réelle
		local function v3(x, y, z)
			return setmetatable({ X = x, Y = y, Z = z }, {
				__add = function(a, b) return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end,
				__sub = function(a, b) return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end,
				__mul = function(a, b) return type(b) == "number" and v3(a.X * b, a.Y * b, a.Z * b) or v3(a.X * b.X, a.Y * b.Y, a.Z * b.Z) end,
			})
		end
		local CFM = {}
		local function mkcf(px, py, pz, R)
			local c = setmetatable({ X = px, Y = py, Z = pz, R = R, Position = v3(px, py, pz) }, CFM)
			return c
		end
		local I3 = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } }
		local function mm(A, B)
			local C = { {}, {}, {} }
			for i = 1, 3 do
				for j = 1, 3 do
					C[i][j] = A[i][1] * B[1][j] + A[i][2] * B[2][j] + A[i][3] * B[3][j]
				end
			end
			return C
		end
		CFM.__mul = function(a, b)
			if getmetatable(b) == CFM then
				local R = a.R
				return mkcf(a.X + R[1][1] * b.X + R[1][2] * b.Y + R[1][3] * b.Z, a.Y + R[2][1] * b.X + R[2][2] * b.Y + R[2][3] * b.Z, a.Z + R[3][1] * b.X + R[3][2] * b.Y + R[3][3] * b.Z, mm(a.R, b.R))
			end
			local R = a.R
			return v3(a.X + R[1][1] * b.X + R[1][2] * b.Y + R[1][3] * b.Z, a.Y + R[2][1] * b.X + R[2][2] * b.Y + R[2][3] * b.Z, a.Z + R[3][1] * b.X + R[3][2] * b.Y + R[3][3] * b.Z)
		end
		CFM.__add = function(a, v) return mkcf(a.X + v.X, a.Y + v.Y, a.Z + v.Z, a.R) end
		local CFrameH = {
			new = function(x, y, z)
				if type(x) == "table" then
					return mkcf(x.X, x.Y, x.Z, I3)
				end
				return mkcf(x or 0, y or 0, z or 0, I3)
			end,
			Angles = function(rx, ry, rz)
				local cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
				local Rx = { { 1, 0, 0 }, { 0, cx, -sx }, { 0, sx, cx } }
				local Ry = { { cy, 0, sy }, { 0, 1, 0 }, { -sy, 0, cy } }
				local Rz = { { cz, -sz, 0 }, { sz, cz, 0 }, { 0, 0, 1 } }
				return mkcf(0, 0, 0, mm(mm(Rx, Ry), Rz))
			end,
			lookAt = function(at, target)
				local lx, ly, lz = target.X - at.X, target.Y - at.Y, target.Z - at.Z
				local l = math.sqrt(lx * lx + ly * ly + lz * lz)
				lx, ly, lz = lx / l, ly / l, lz / l
				local rx, ry, rz = -lz, 0, lx -- look x up(0,1,0)
				local rl = math.sqrt(rx * rx + rz * rz)
				rx, rz = rx / rl, rz / rl
				local ux, uy, uz = ry * lz - rz * ly, rz * lx - rx * lz, rx * ly - ry * lx
				return mkcf(at.X, at.Y, at.Z, { { rx, ux, -lx }, { ry, uy, -ly }, { rz, uz, -lz } })
			end,
		}
		local hubParts = {}
		local function hInst(class)
			local o = { ClassName = class, attrs = {}, Transparency = 0 }
			function o:SetAttribute(k, v) self.attrs[k] = v end
			function o:GetAttribute(k) return self.attrs[k] end
			function o:FindFirstChildOfClass() return nil end
			function o:FindFirstChild() return nil end
			if class == "Part" or class == "SpawnLocation" then
				hubParts[#hubParts + 1] = o
			end
			return o
		end
		local lightingStub = hInst("Lighting")
		local hubEnv = {
			Color3 = color3, Vector3 = { new = function(x, y, z) return v3(x or 0, y or 0, z or 0) end }, Vector2 = { new = function(x, y) return { X = x, Y = y } end },
			CFrame = CFrameH, Enum = setmetatable({}, enumMeta), Instance = { new = hInst },
			UDim2 = { fromOffset = function() return {} end, fromScale = function() return {} end, new = function() return {} end },
			ColorSequence = { new = function() return {} end }, NumberRange = { new = function() return {} end }, NumberSequence = { new = function() return {} end },
			Random = { new = function(seed)
				local st = seed or 1
				local function nxt()
					st = (st * 16807) % 2147483647
					return st / 2147483647
				end
				return { NextNumber = function(_, a, b) return a + nxt() * (b - a) end, NextInteger = function(_, a, b) return math.floor(a + nxt() * (b - a + 1)) end }
			end },
			game = { GetService = function(_, name)
				if name == "Lighting" then
					return lightingStub
				end
				return { AddTag = function() end }
			end },
			workspace = {},
		}
		local HubWorld = load("roblox/src/Hub/ServerScriptService/HubWorld.lua", "HubWorld", hubEnv)
		HubWorld.BridgeKit = BridgeKit -- PASSE 4 DÉCOR : pont de la mare
		local okH, hw = pcall(HubWorld.build, Config)
		check("Hub : pont de bois de la mare propre (mêmes contrôles que les ponts de la carte) et culées sur l'herbe, hors de la mare", (function()
			local bp = HubWorld.bridgePlan(Config)
			if not bp or #T.bridgeIssues(bp, "hub", true) > 0 then
				return false
			end
			local P = Config.HubPond
			for _, sp in ipairs(bp.specs) do
				if sp.role == "abutment" and math.abs(sp.s) - sp.size[3] / 2 < P.d / 2 then
					return false
				end
			end
			return bp.len >= P.d + 7
		end)())
		check("Hub : HubWorld.build s'exécute avec le Roblox factice" .. (okH and "" or " : " .. tostring(hw)), okH)
		-- boîte englobante monde d'une Part (cylindre : boîte de la Part tournée ; boule : sphère)
		local function box(p)
			local c = p.CFrame or mkcf(p.Position.X, p.Position.Y, p.Position.Z, I3)
			local s = p.Size
			if p.Shape == "PartType.Ball" then
				local r = s.X / 2
				return { x0 = c.X - r, x1 = c.X + r, y0 = c.Y - r, y1 = c.Y + r, z0 = c.Z - r, z1 = c.Z + r, ball = true, cx = c.X, cy = c.Y, cz = c.Z, r = r }
			end
			local R = c.R
			local ex = math.abs(R[1][1]) * s.X / 2 + math.abs(R[1][2]) * s.Y / 2 + math.abs(R[1][3]) * s.Z / 2
			local ey = math.abs(R[2][1]) * s.X / 2 + math.abs(R[2][2]) * s.Y / 2 + math.abs(R[2][3]) * s.Z / 2
			local ez = math.abs(R[3][1]) * s.X / 2 + math.abs(R[3][2]) * s.Y / 2 + math.abs(R[3][3]) * s.Z / 2
			local upright = math.abs(R[2][1]) > 0.99 or math.abs(R[2][2]) > 0.99 -- faces haut / bas horizontales (bloc droit ou cylindre debout)
			return { x0 = c.X - ex, x1 = c.X + ex, y0 = c.Y - ey, y1 = c.Y + ey, z0 = c.Z - ez, z1 = c.Z + ez, flat = upright, cx = c.X, cz = c.Z, cyl = p.Shape == "PartType.Cylinder", d = math.max(s.Y, s.Z) }
		end
		local HALF = HubWorld.HALF
		local outside, floating, coplanar, hillsBad, pathMats, bigBalls = {}, {}, {}, {}, {}, 0
		local hills, visible = {}, {}
		for _, p in ipairs(hubParts) do
			p.box = box(p)
			if p.Transparency < 1 then
				visible[#visible + 1] = p
			end
		end
		for _, p in ipairs(hubParts) do
			local b = p.box
			if p.Name == "Hill" then
				hills[#hills + 1] = p
				local top = b.y1
				local col = p.Color
				local okCol = false
				for _, hc in ipairs(HubWorld.HILL_COLORS) do
					if math.abs(col.R * 255 - hc[1]) < 0.5 and math.abs(col.G * 255 - hc[2]) < 0.5 and math.abs(col.B * 255 - hc[3]) < 0.5 then
						okCol = true
					end
				end
				if top > 10 or not okCol or p.Material ~= "Material.Grass" then
					hillsBad[#hillsBad + 1] = string.format("colline (%.0f, %.0f) haut %.1f", b.cx, b.cz, top)
				end
			elseif b.ball and b.r > 4 and p.Name ~= "Leaves" then
				bigBalls = bigBalls + 1
			end
			if b.x0 < -HALF - 0.01 or b.x1 > HALF + 0.01 or b.z0 < -HALF - 0.01 or b.z1 > HALF + 0.01 then
				outside[#outside + 1] = string.format("%s (%.0f, %.0f)", tostring(p.Name), (b.x0 + b.x1) / 2, (b.z0 + b.z1) / 2)
			end
			if p.Name == "Plaza" or p.Name == "PlazaRing" or p.Name == "PathStone" then
				pathMats[tostring(p.Material)] = true
			end
		end
		local function touches(a, b, tol)
			return a.x0 <= b.x1 + tol and b.x0 <= a.x1 + tol and a.y0 <= b.y1 + tol and b.y0 <= a.y1 + tol and a.z0 <= b.z1 + tol and b.z0 <= a.z1 + tol
		end
		for _, p in ipairs(visible) do
			local b = p.box
			if b.y0 > 0.05 then
				local held = false
				for _, q in ipairs(hubParts) do
					if q ~= p and q.Name ~= "Fireflies" and touches(b, q.box, 0.05) then
						held = true
					end
				end
				if not held then
					floating[#floating + 1] = string.format("%s (%.0f, %.1f, %.0f)", tostring(p.Name), b.cx, b.y0, b.cz)
				end
			end
		end
		-- surfaces coplanaires : deux dessus (ou deux dessous visibles à travers une Part translucide) dans le même plan, emprises qui se recouvrent
		local function footOverlap(a, b)
			if a.cyl and b.cyl then
				return dist(a.cx, a.cz, b.cx, b.cz) < (a.d + b.d) / 2 - 0.01
			end
			return a.x0 < b.x1 - 0.01 and b.x0 < a.x1 - 0.01 and a.z0 < b.z1 - 0.01 and b.z0 < a.z1 - 0.01
		end
		for i = 1, #visible do
			local a = visible[i]
			for j = i + 1, #visible do
				local b = visible[j]
				local A, B2 = a.box, b.box
				if A.flat and B2.flat and footOverlap(A, B2) then
					local same = math.abs(A.y1 - B2.y1) < 0.01 or math.abs(A.y0 - B2.y0) < 0.01 and A.y0 > 0.01
					local seeThrough = (a.Transparency > 0 and math.abs(A.y0 - B2.y1) < 0.01) or (b.Transparency > 0 and math.abs(B2.y0 - A.y1) < 0.01)
					if same or seeThrough then
						coplanar[#coplanar + 1] = string.format("%s / %s (%.0f, %.0f)", tostring(a.Name), tostring(b.Name), A.cx, A.cz)
					end
				end
			end
		end
		local ground
		for _, p in ipairs(hubParts) do
			if p.Name == "Ground" then
				ground = p
			end
		end
		report("hub : Parts hors de l'emprise 300 x 300", outside)
		report("hub : Parts flottantes", floating)
		report("hub : surfaces coplanaires qui se recouvrent", coplanar)
		report("hub : collines hors palette ou trop hautes", hillsBad)
		local matN = 0
		for _ in pairs(pathMats) do
			matN = matN + 1
		end
		print("  [carte] hub : " .. #hubParts .. " Parts, " .. #hills .. " collines")
		check("Hub : sol de " .. (ground and ground.Size.X or 0) .. " x " .. (ground and ground.Size.Z or 0) .. " studs (≤ 300 x 300) ; aucune Part hors de l'emprise (" .. #outside .. ")", ground ~= nil and ground.Size.X <= 300 and ground.Size.Z <= 300 and #outside == 0)
		check("Hub : plus aucune grosse sphère verte (" .. bigBalls .. ") ; " .. #hills .. " collines basses (≥ 8, ≤ 10 studs, verts de la lisière de la carte, herbe) (" .. #hillsBad .. " hors règle)", bigBalls == 0 and #hills >= 8 and #hillsBad == 0)
		check("Hub : collines entières dans l'emprise (sphère comprise, rien ne dépasse sous le bord du sol)", (function()
			for _, hl in ipairs(hills) do
				local b = hl.box
				if math.abs(b.cx) + b.r > HALF or math.abs(b.cz) + b.r > HALF then
					return false
				end
			end
			return true
		end)())
		check("Hub : un seul matériau pour la place, son anneau et les pas japonais (" .. matN .. ")", matN == 1 and pathMats["Material." .. Config.PATH_STYLE.material] == true)
		check("Hub : aucune surface coplanaire qui se recouvre (z-fighting) (" .. #coplanar .. ")", #coplanar == 0)
		check("Hub : aucune Part visible flottante (bas au-dessus du sol sans appui) (" .. #floating .. ")", #floating == 0)
		-- décor catalogue (prévu pour l'ancien hub de 420) ramené dans l'emprise, hors des portails, de la place, des pas japonais et des collines
		local res = HubWorld.reserved(Config)
		local hillPlan = HubWorld.hillPlan(Config)
		local scnBad = {}
		for _, e in ipairs(Config.HubScenery) do
			local d = Config.Assets.sceneryDims[e[1]]
			local r = d and d.r or 5
			local x, z = HubWorld.fitSpot(e[2], e[3], r)
			if math.abs(x) + r > HALF - HubWorld.WALL_T or math.abs(z) + r > HALF - HubWorld.WALL_T then
				scnBad[#scnBad + 1] = e[1] .. " hors emprise"
			end
			for _, c in ipairs(HubWorld.portalCenters(#Config.Game.Sizes)) do
				if dist(x, z, c.x, c.z) < 12 + r then
					scnBad[#scnBad + 1] = e[1] .. " sur un portail"
				end
			end
			if dist(x, z, 0, 0) < HubWorld.PLAZA_R + r then
				scnBad[#scnBad + 1] = e[1] .. " sur la place"
			end
			for _, st in ipairs(HubWorld.pathStones(#Config.Game.Sizes)) do
				if dist(x, z, st.x, st.z) < r + HubWorld.STONE_D / 2 then
					scnBad[#scnBad + 1] = e[1] .. " sur un pas japonais"
				end
			end
			for _, hl in ipairs(hillPlan) do
				if dist(x, z, hl.x, hl.z) < r + hl.r then
					scnBad[#scnBad + 1] = e[1] .. " sur une colline"
				end
			end
		end
		report("hub : décor catalogue mal placé", scnBad)
		check("Hub : décor catalogue (" .. #Config.HubScenery .. " modèles) ramené dans l'emprise, hors des portails, de la place, des chemins et des collines (" .. #scnBad .. ")", #scnBad == 0 and #res > 20)
		local treesBad = 0
		for _, p in ipairs(hubParts) do
			if p.Name == "Trunk" then
				for _, st in ipairs(HubWorld.pathStones(#Config.Game.Sizes)) do
					if dist(p.box.cx, p.box.cz, st.x, st.z) < 4 then
						treesBad = treesBad + 1
					end
				end
			end
		end
		check("Hub : aucun arbre sur un pas japonais (" .. treesBad .. ") ; filet anti-chute du hub à l'échelle (Spawn.PRESETS.hub.half " .. "≤ 160)", treesBad == 0 and load("roblox/src/ReplicatedStorage/Spawn.lua", "Spawn").PRESETS.hub.half <= 160)
		check("Hub : fitSpot ramène un point hors emprise dans l'emprise et laisse un point intérieur intact ; entrée invalide -> centre", (function()
			local x, z = HubWorld.fitSpot(0, 165, 5)
			local a, b = HubWorld.fitSpot(10, 20, 5)
			local n1, n2 = HubWorld.fitSpot(nil, 3, 1)
			return math.abs(z) + 5 <= HALF - HubWorld.WALL_T and x == 0 and a == 10 and b == 20 and n1 == 0 and n2 == 0
		end)())
	end
	---------------------------------------------------------------- 7. Plateau du château (PASSE 3) : muret du contour, avancée sous le chemin qui débordait
	suite("Carte (passe 3) : contour du plateau de Zed (muret sobre, accès ouverts), avancée sous le sentier Court, barrière de Zed dans le plateau")
	local C, H = M2.castle, M2.castle.h
	local edges = Scenery.plateauEdges(Config, G)
	local PW = Scenery.PLATEAU_WALL
	local wallBad, wallHits = {}, {}
	local onPlateau = {}
	for _, o in ipairs(objects) do
		if G.onPlateau(o.x, o.z) then
			onPlateau[#onPlateau + 1] = o
		end
	end
	local sb
	for _, b in ipairs(G.bridges) do
		if b.stone then
			sb = b
		end
	end
	local L = G.landing
	for _, w in ipairs(edges.walls) do
		local mx, mz = (w[1] + w[3]) / 2, (w[2] + w[4]) / 2
		-- sur le bord (dans la bande de 1,2 stud intérieure), jamais devant le pont, le palier, la cascade ni sur un chemin du plateau
		local inBand = (math.abs(mz - C.z1) <= PW.t or math.abs(mz - C.z0) <= PW.t or math.abs(mx - C.x0) <= PW.t or math.abs(mx - C.x1) <= PW.t)
		if not inBand then
			wallBad[#wallBad + 1] = string.format("muret hors du bord (%.0f, %.0f)", mx, mz)
		end
		if MapGeo.distToSegment(sb.x, C.z1, w[1], w[2], w[3], w[4]) < sb.w / 2 + 0.5 then
			wallBad[#wallBad + 1] = "muret devant le pont de pierre"
		end
		if MapGeo.distToSegment(L.x1, (L.z0 + L.z1) / 2, w[1], w[2], w[3], w[4]) < (L.z1 - L.z0) / 2 + 0.5 then
			wallBad[#wallBad + 1] = "muret entre le palier et le plateau"
		end
		if MapGeo.distToSegment(M2.waterfall.x, C.z1, w[1], w[2], w[3], w[4]) < 3.5 then
			wallBad[#wallBad + 1] = "muret devant la cascade"
		end
		for _, pth in ipairs(M2.paths) do
			if (pth.y or 0) == H then
				local half = pth.kind == "minor" and M2.minorHalf or M2.pathHalf
				for q = 1, #pth.pts - 1 do
					local a, b = pth.pts[q], pth.pts[q + 1]
					-- dalle du chemin = rectangle (extrémités carrées) ; muret échantillonné tous les 0,5 stud
					local sl = dist(a[1], a[2], b[1], b[2])
					local ux, uz = (b[1] - a[1]) / sl, (b[2] - a[2]) / sl
					local wl = dist(w[1], w[2], w[3], w[4])
					local hit = false
					for k = 0, math.ceil(wl / 0.5) do
						local f = math.min(1, k * 0.5 / wl)
						local px, pz = w[1] + (w[3] - w[1]) * f - a[1], w[2] + (w[4] - w[2]) * f - a[2]
						local along, across = px * ux + pz * uz, math.abs(-px * uz + pz * ux)
						if along > -PW.t / 2 and along < sl + PW.t / 2 and across < half + PW.t / 2 then
							hit = true
						end
					end
					if hit then
						wallBad[#wallBad + 1] = "muret sur le chemin " .. pth.name
					end
				end
			end
		end
		for _, o in ipairs(onPlateau) do
			if MapGeo.distToSegment(o.x, o.z, w[1], w[2], w[3], w[4]) < o.r + PW.t / 2 then
				wallHits[#wallHits + 1] = string.format("%s (%.0f, %.0f)", o.src, o.x, o.z)
			end
		end
	end
	report("muret du plateau mal placé", wallBad)
	report("objets coupés par le muret du plateau", wallHits)
	local sides = {}
	for _, w in ipairs(edges.walls) do
		sides[w.side] = true
	end
	check("Plateau : muret sur les 4 côtés (" .. #edges.walls .. " tronçons), " .. PW.h .. " de haut (≤ 2 : s'enjambe d'un saut), pierre sobre", #edges.walls >= 4 and sides.N and sides.S and sides.E and sides.W and PW.h <= 2 and PW.color[1] < 200)
	check("Plateau : muret ouvert devant le pont, le palier, la cascade et les chemins du plateau (" .. #wallBad .. ")", #wallBad == 0)
	check("Plateau : aucun objet de décor coupé par le muret (" .. #wallHits .. ")", #wallHits == 0)
	-- le sentier Court débordait de 3 studs dans le vide : chaque point de sa bande hors du plateau est porté (avancée, tablier du pont, palier)
	local unsupported = 0
	for _, pth in ipairs(M2.paths) do
		if (pth.y or 0) == H then
			local half = pth.kind == "minor" and M2.minorHalf or M2.pathHalf
			for q = 1, #pth.pts - 1 do
				local a, b = pth.pts[q], pth.pts[q + 1]
				local len = dist(a[1], a[2], b[1], b[2])
				local ux, uz = (b[1] - a[1]) / len, (b[2] - a[2]) / len
				for k = 0, 20 do
					for _, off in ipairs({ -half + 0.2, 0, half - 0.2 }) do
						local x, z = a[1] + ux * len * k / 20 - uz * off, a[2] + uz * len * k / 20 + ux * off
						local held = G.onPlateau(x, z) or (math.abs(x - sb.x) <= sb.w / 2 and z <= sb.z + sb.len / 2 + 1 and z >= C.z1 - 0.01)
						for _, l in ipairs(edges.ledges) do
							if x >= l.x0 - 0.01 and x <= l.x1 + 0.01 and z >= l.z0 - 0.01 and z <= l.z1 + 0.01 then
								held = true
							end
						end
						if not held then
							unsupported = unsupported + 1
						end
					end
				end
			end
		end
	end
	check("Plateau : les chemins du plateau ne débordent plus dans le vide (" .. #edges.ledges .. " avancée(s) de falaise ; points sans appui : " .. unsupported .. ")", unsupported == 0 and #edges.ledges >= 1)
	check("Plateau : les avancées ne touchent ni le pont, ni le palier, ni l'eau", (function()
		for _, l in ipairs(edges.ledges) do
			if l.x0 < sb.x + sb.w / 2 or (l.x0 < L.x1 and l.z1 > L.z0 and l.z0 < L.z1) then
				return false
			end
			for _, cx in ipairs({ l.x0, l.x1 }) do
				for _, cz in ipairs({ l.z0, l.z1 }) do
					if G.waterEdgeDist(cx, cz, true) < 1 then
						return false
					end
				end
			end
		end
		return true
	end)())

	---------------------------------------------------------------- 8. Démarrage réel (PASSE 3) : budget de Parts, plateau, rien de visible hors du sol de la carte
	suite("Carte (passe 3) : budget de Parts de la carte (≤ 1100), aucune Part enfouie inutile, rien de visible hors carte sauf zones masquées de loin")
	local RT = env.newRuntime and env.newRuntime({ fs = fs, luau = luau, placeId = Config.Game.Places.game })
	if RT then
		local main = RT.buildTree("roblox/src", false)
		RT.task.spawn(function()
			RT.runScript(main)
		end)
		RT.step(2)
		local built
		for _, line in ipairs(RT.prints) do
			local n = line:match("%[Builder%] carte construite : (%d+) Parts")
			if n then
				built = tonumber(n)
			end
		end
		check("Budget : carte procédurale de " .. tostring(built) .. " Parts (cible ≤ 1100, budget " .. Config.Map.budgetParts .. ")", built ~= nil and built <= 1100)
		local function props(d)
			return rawget(d, "__props")
		end
		local function posOf(d)
			local pr = props(d)
			return pr.Position or (pr.CFrame and pr.CFrame.Position)
		end
		-- PASSE 4 DÉCOR : laisse le chargement des assets aller jusqu'à Builder.dressZones (journal « identité des zones »), au plus 40 pas
		local function zoneLogged()
			for _, line in ipairs(RT.prints) do
				if line:find("identité des zones", 1, true) then
					return line
				end
			end
			return nil
		end
		local steps = 0
		while not zoneLogged() and steps < 40 do
			RT.step(1)
			steps = steps + 1
		end
		T.zoneLine = zoneLogged()
		local world = RT.workspace:FindFirstChild("World")
		T.worldParts, T.zoneParts = 0, 0
		for _, d in ipairs(world and world:GetDescendants() or {}) do
			local cls = rawget(d, "ClassName") or (props(d) or {}).ClassName
			if cls == "Part" or cls == "WedgePart" or cls == "MeshPart" then
				T.worldParts = T.worldParts + 1
			end
		end
		print(string.format("  [carte] démarrage réel : Builder.build %s Parts ; World entier %d Parts", tostring(built), T.worldParts))
		-- PASSE 4 DÉCOR : au démarrage réel, Builder.dressZones pose exactement le plan pur (mêmes évitements), dans les dossiers attendus
		local zk, zp = (T.zoneLine or ""):match("(%d+) kits?, (%d+) Parts")
		local zFolders, zPartsReal = {}, 0
		for _, d in ipairs(world and world:GetChildren() or {}) do
			local nm = props(d).Name
			if nm == "ZoneDecor" or nm:sub(1, 10) == "ZoneDecor_" then
				zFolders[nm] = true
				for _, x in ipairs(d:GetDescendants()) do
					if (props(x) or {}).ClassName == "Part" then
						zPartsReal = zPartsReal + 1
					end
				end
			end
		end
		print(string.format("  [carte] démarrage réel : identité des zones %s kits, %s Parts (%d Parts dans les dossiers ZoneDecor)", tostring(zk), tostring(zp), zPartsReal))
		check("Identité des zones : posée au démarrage réel comme le plan pur (" .. tostring(zk) .. " kits / " .. #T.zplan.kits .. ", " .. zPartsReal .. " Parts / " .. T.zplan.parts .. ") dans ZoneDecor et ZoneDecor_<domaine> (Feu, Nature, Glace x2)",
			tonumber(zk) == #T.zplan.kits and zPartsReal == T.zplan.parts and zFolders.ZoneDecor and zFolders.ZoneDecor_zed and zFolders.ZoneDecor_mara and zFolders.ZoneDecor_gusNW and zFolders.ZoneDecor_gusSW)
		local slabs, zedGate, plateauWalls, runFolder = 0, nil, 0, world and world:FindFirstChild("CastleRun")
		local entryInWorld = 0
		for _, d in ipairs(world and world:GetChildren() or {}) do
			local nm = props(d).Name
			if nm == "CastleEntry" or nm == "CastleGatePillar" or nm == "CastleGateTop" or nm == "CastleBoard" then
				entryInWorld = entryInWorld + 1
			end
		end
		for _, d in ipairs(world and world:GetDescendants() or {}) do
			if d:IsA("BasePart") then
				local nm = props(d).Name
				if nm == "PedestalSlab" then
					slabs = slabs + 1
				elseif nm == "PlateauWall" then
					plateauWalls = plateauWalls + 1
				elseif nm == "ZoneGate" and props(d.Parent).Name == "Rival_Zed" then
					zedGate = d
				end
			end
		end
		check("Budget : aucune dalle de piédestal enfouie dans la plateforme des bases (" .. slabs .. ", avant : 100 Parts invisibles)", slabs == 0)
		check("Plateau : " .. plateauWalls .. " tronçons de muret posés au démarrage réel (comme le plan pur : " .. (#edges.walls + #edges.ledges) .. ")", plateauWalls == #edges.walls + #edges.ledges)
		local zt = G.terr("zed")
		local zs = zedGate and props(zedGate).Size
		local zr = zs and zs.Y / 2
		check("Barrière de Zed : disque (rayon " .. tostring(zr) .. ") entièrement dans le plateau, en deçà du muret (ne sort plus de la falaise)", zr ~= nil and zt.x - zr >= C.x0 + PW.t and zt.x + zr <= C.x1 - PW.t and zt.z - zr >= C.z0 + PW.t and zt.z + zr <= C.z1 - PW.t)
		-- « truc blanc au milieu de nulle part » : aucune Part visible dont le centre est hors du sol de la carte (520 x 760), sauf dans une zone hors carte
		-- masquée de loin (Culling.offMapZones) ; ces zones sont masquées depuis TOUT point de la zone jouable
		local CullingM = load("roblox/src/ReplicatedStorage/Culling.lua", "Culling")
		local CastleM = load("roblox/src/ReplicatedStorage/Castle.lua", "Castle")
		local HallM = load("roblox/src/ReplicatedStorage/CastleHall.lua", "CastleHall")
		local zonesOff = CullingM.offMapZones(CastleM, HallM)
		local stray, inRunOut = {}, 0
		local gw, gd = M2.backdrop.w / 2, M2.backdrop.d / 2
		for _, d in ipairs(RT.workspace:GetDescendants()) do
			if d:IsA("BasePart") and (props(d).Transparency or 0) < 1 then
				local p = posOf(d)
				if p and (math.abs(p.X) > gw + 1 or math.abs(p.Z) > gd + 1) then
					local covered = false
					local a = d.Parent
					while a and a ~= RT.workspace do
						for _, z in ipairs(zonesOff) do
							if props(a).Name == z.name then
								covered = true
								if CullingM.distanceToRect(p.X, p.Z, z) > 0 then
									inRunOut = inRunOut + 1 -- dans le dossier masqué mais hors de son emprise : ne serait jamais réaffiché
								end
							end
						end
						a = a.Parent
					end
					if not covered then
						stray[#stray + 1] = string.format("%s (%.0f, %.0f, %.0f)", props(d).Name, p.X, p.Y, p.Z)
					end
				end
			end
		end
		report("Parts visibles hors du sol de la carte (non masquées)", stray)
		local B2 = M2.bounds
		local nearest = math.huge
		for _, z in ipairs(zonesOff) do
			for _, c in ipairs({ { B2.x0, B2.z0 }, { B2.x1, B2.z0 }, { B2.x0, B2.z1 }, { B2.x1, B2.z1 }, { B2.x1, (B2.z0 + B2.z1) / 2 }, { (B2.x0 + B2.x1) / 2, B2.z1 } }) do
				nearest = math.min(nearest, CullingM.distanceToRect(c[1], c[2], z))
			end
		end
		check("Hors carte : aucune Part visible hors du sol de la carte sans masquage de loin (" .. #stray .. ") ; salles du Château dans le dossier CastleRun (" .. tostring(runFolder ~= nil) .. "), portique resté sur la carte (" .. entryInWorld .. "/5)", #stray == 0 and runFolder ~= nil and entryInWorld == 5 and inRunOut == 0)
		check(string.format("Hors carte : salles et salon du Château masqués depuis toute la zone jouable (au plus près : %.0f studs > cullAt %d)", nearest, Config.Culling.cullAt), nearest > Config.Culling.cullAt)
		check("Culling : distance à un rectangle (0 dedans, exacte dehors) ; zones rectangulaires et circulaires", CullingM.distanceToRect(5, 5, { x0 = 0, x1 = 10, z0 = 0, z1 = 10 }) == 0 and CullingM.distanceToRect(13, 14, { x0 = 0, x1 = 10, z0 = 0, z1 = 10 }) == 5 and CullingM.distanceToZone(20, 0, { x = 0, z = 0, radius = 5 }) == 15)
		local srcCull = fs.readFile("roblox/src/StarterPlayerScripts/Culling.client.lua")
		check("Culling (client) : zones hors carte branchées, distance au personnage OU à la caméra de cinématique (Scriptable seulement), contrôle ≤ 0,25 s", srcCull:find("Culling.offMapZones(", 1, true) ~= nil and srcCull:find("cam.CameraType ~= Enum.CameraType.Scriptable", 1, true) ~= nil and srcCull:find("math.min(d, Culling.distanceToZone(camPos.X, camPos.Z, zone))", 1, true) ~= nil and srcCull:find("math.min(Config.Culling.interval, 0.25)", 1, true) ~= nil)

		---------------------------------------------------------------- 9. RETOURS STUDIO 4 : couloirs de circulation libres (démarrage réel)
		-- « des panneaux et objets bloquent les chemins » (entrée de la base, sortie de l'arène, entrée des domaines) : aucune Part À COLLISION dont
		-- l'emprise touche un couloir de circulation entre 0,7 et 5,5 studs au-dessus du sol (hauteur d'un avatar : les dalles et les linteaux hauts
		-- ne gênent pas). Couloirs : chaque chemin (largeur pleine, 6 ou 10), le couloir d'entrée de l'arène (14), l'approche de chaque domaine (du
		-- chemin le plus proche à son entrée, largeur 6). Hors couloir : l'intérieur de la place (carrousel, contrôlé à part), du marché, de l'arène,
		-- des domaines et des plateformes de base (zones de jeu), et le tablier des ponts (garde-corps au bord du passage, contrôlés par la passe 4).
		suite("Retours Studio 4 : couloirs de circulation libres (chemins, entrée de l'arène, approches des domaines, entrées des bases)")
		local AGm = load("roblox/src/ReplicatedStorage/ArenaGate.lua", "ArenaGate")
		local corridors = {}
		for _, s in ipairs(G.pathSegs) do
			corridors[#corridors + 1] = { ax = s[1], az = s[2], bx = s[3], bz = s[4], half = s.half, name = "chemin " .. s.name, path = true }
		end
		do
			local cor = AGm.corridor(M2.arena)
			corridors[#corridors + 1] = { ax = cor.x + cor.ux * cor.r0, az = cor.z + cor.uz * cor.r0, bx = cor.x + cor.ux * cor.r1, bz = cor.z + cor.uz * cor.r1, half = cor.half, name = "entrée de l'arène", arena = true }
		end
		for _, t in ipairs(G.terrs) do
			-- approche : du point le plus proche du réseau de chemins jusqu'à l'entrée du domaine
			local best, bx, bz = math.huge, t.entry.x, t.entry.z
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
			if best > 0.5 and best < 30 then
				corridors[#corridors + 1] = { ax = bx, az = bz, bx = t.entry.x, bz = t.entry.z, half = 3, name = "approche de " .. t.key }
			end
		end
		T.corridors = corridors
		-- distance latérale à l'axe d'un couloir RECTANGULAIRE (pas de bout arrondi : une dalle de chemin s'arrête net) ; math.huge hors de sa longueur
		local function segD(px, pz, c)
			local dx, dz = c.bx - c.ax, c.bz - c.az
			local l2 = dx * dx + dz * dz
			if l2 < 1e-9 then
				return math.huge
			end
			local u = ((px - c.ax) * dx + (pz - c.az) * dz) / l2
			if u < 0 or u > 1 then
				return math.huge
			end
			return math.abs((px - c.ax) * dz - (pz - c.az) * dx) / math.sqrt(l2)
		end
		-- pièces qui SONT le passage (rampe et garde-corps du pont de pierre, avancée de falaise sous le sentier Court) ou sa destination (cabane du
		-- lac : le sentier finit à sa porte) ; barrière ZoneGate des domaines verrouillés : contrôlée à part (elle ne doit couper aucun chemin étranger)
		local PASSAGE = { CastleBridge = true, CastleBridgeRail = true, CastleLedge = true, CabinWalls = true, CabinRoof = true, CabinDoor = true }
		local function signLike(nm)
			return nm:find("Sign", 1, true) ~= nil or nm:find("Board", 1, true) ~= nil or nm:find("Plank", 1, true) ~= nil or nm:find("Torch", 1, true) ~= nil
		end
		local zonesIn = {
			{ x = M2.plaza.x, z = M2.plaza.z, r = M2.plaza.r },
			{ x = M2.market.x, z = M2.market.z, r = M2.market.r },
		}
		local function excluded(x, z, c)
			if c.arena then
				return false
			end
			for _, zz in ipairs(zonesIn) do
				if dist(x, z, zz.x, zz.z) < zz.r then
					return true
				end
			end
			if dist(x, z, M2.arena.x, M2.arena.z) < M2.arena.r - 0.5 then
				return true
			end
			for _, t in ipairs(G.terrs) do
				if dist(x, z, t.x, t.z) < t.r - 0.5 then
					return true
				end
			end
			for i = 1, #G.bases do
				if G.distToBase(i, x, z, M2.basePlatform / 2 + 2.4) <= 0 then
					return true
				end
			end
			for _, b in ipairs(G.bridges or {}) do
				local hw = (b.axis == "NS") and (b.w / 2) or (b.len / 2)
				local hl = (b.axis == "NS") and (b.len / 2) or (b.w / 2)
				if math.abs(x - b.x) <= hw + 0.5 and math.abs(z - b.z) <= hl + 0.5 then
					return true
				end
			end
			return false
		end
		-- emprise horizontale d'une Part factice : rectangle orienté { cx, cz, ax, az (axe X), hu, hv } et bas / haut
		local function footprint(d)
			local pr = props(d)
			local s = pr.Size
			if not s then
				return nil
			end
			local cfv, pv = pr.CFrame, pr.Position
			local p = pv
			if cfv and (pv == nil or (pv.X == 0 and pv.Y == 0 and pv.Z == 0) or rawget(cfv, "LookFlat")) then
				p = cfv.Position or cfv
			end
			if not p then
				return nil
			end
			local x, y, z = p.X, p.Y, p.Z
			local hu, hv, hh = s.X / 2, s.Z / 2, s.Y / 2
			local ax, az = 1, 0
			local shape = tostring(pr.Shape or "")
			if shape:find("Cylinder", 1, true) then
				hu, hv, hh = math.max(s.Y, s.Z) / 2, math.max(s.Y, s.Z) / 2, s.X / 2
			elseif shape:find("Ball", 1, true) then
				hu, hv, hh = s.X / 2, s.X / 2, s.X / 2
			end
			local lf = cfv and rawget(cfv, "LookFlat")
			if lf then
				local l = math.sqrt(lf[1] * lf[1] + lf[2] * lf[2])
				if l > 1e-6 then
					ax, az = -lf[2] / l, lf[1] / l -- RightVector de CFrame.lookAt
				end
			end
			-- Parts posées dans le repère d'une base (CFrame.lookAt vers la place) : le runtime factice n'applique pas la rotation ; on la refait
			local a = d.Parent
			while a and a ~= RT.workspace do
				local nm = props(a).Name or ""
				local bi = tonumber(nm:match("^Plot(%d+)$"))
				if bi and G.bases[bi] then
					local b = G.bases[bi]
					local lx, lz = x - b.x, z - b.z
					x, z = b.x + lx * -b.fz - lz * b.fx, b.z + lx * b.fx - lz * b.fz
					ax, az = -b.fz, b.fx
					break
				end
				a = a.Parent
			end
			return { cx = x, cz = z, ax = ax, az = az, hu = hu, hv = hv, bottom = y - hh, top = y + hh, round = shape:find("Cylinder", 1, true) ~= nil or shape:find("Ball", 1, true) ~= nil }
		end
		local blockers = {}
		local seen = {}
		for _, d in ipairs(RT.workspace:GetDescendants()) do
			local nm = d:IsA("BasePart") and (props(d).Name or "?") or ""
			if d:IsA("BasePart") and not PASSAGE[nm] and nm ~= "ZoneGate" and (props(d).CanCollide ~= false or signLike(nm)) and (props(d).Transparency or 0) < 1 then
				local f = footprint(d)
				if f then
					local gy = G.groundY(f.cx, f.cz)
					if f.bottom < gy + 5.5 and f.top > gy + 0.7 then
						-- points d'échantillonnage de l'emprise (centre, coins, milieux des côtés, grille de 1 stud sur les longues pièces)
						local pts = {}
						local nu, nv = math.max(2, math.ceil(f.hu * 2)), math.max(2, math.ceil(f.hv * 2))
						for iu = 0, nu do
							for iv = 0, nv do
								local u, v = -f.hu + 2 * f.hu * iu / nu, -f.hv + 2 * f.hv * iv / nv
								if not f.round or (u * u + v * v <= f.hu * f.hu + 1e-6) then
									pts[#pts + 1] = { f.cx + f.ax * u - f.az * v, f.cz + f.az * u + f.ax * v }
								end
							end
						end
						for _, c in ipairs(corridors) do
							local hit = false
							for _, q in ipairs(pts) do
								if segD(q[1], q[2], c) < c.half - 0.05 and not excluded(q[1], q[2], c) then
									hit = true
									break
								end
							end
							if hit then
								local key = (props(d).Name or "?") .. "|" .. c.name
								if not seen[key] then
									seen[key] = true
									blockers[#blockers + 1] = string.format("%s (%.0f, %.0f) dans %s", props(d).Name or "?", f.cx, f.cz, c.name)
								end
								break
							end
						end
					end
				end
			end
		end
		-- MapGeo.entryProps : torches et panneau trouvés (aucun repli) et dégagés pour chaque domaine
		local epBad = {}
		for _, t in ipairs(G.terrs) do
			if t.rival > 0 then
				local ep = G.entryProps(t)
				for _, tp in ipairs(ep.torches) do
					if G.pathEdgeDist(tp[1], tp[2]) < G.ENTRY_CLEAR + 0.7 then
						epBad[#epBad + 1] = t.key .. " torche"
					end
				end
				for _, k in ipairs({ -G.SIGN_HALF, 0, G.SIGN_HALF }) do
					local sx, sz = ep.sign.x - ep.sign.fz * k, ep.sign.z + ep.sign.fx * k
					if G.pathEdgeDist(sx, sz) < G.ENTRY_CLEAR then
						epBad[#epBad + 1] = t.key .. " panneau"
					end
				end
			end
		end
		check("Entrées des domaines : torches et panneau de difficulté à au moins " .. G.ENTRY_CLEAR .. " studs du bord de tout chemin, planche comprise (" .. #epBad .. (#epBad > 0 and " : " .. table.concat(epBad, ", ") or "") .. ")", #epBad == 0)
		-- portail de Mara : le vantail visible ne bloque jamais (sans collision, attribut Visual que le client respecte) ; la barrière invisible bloque
		local doorN, doorBad = 0, 0
		for _, d in ipairs(RT.workspace:GetDescendants()) do
			if d:IsA("BasePart") and props(d).Name == "ZoneGateDoor" then
				doorN = doorN + 1
				if props(d).CanCollide ~= false or d:GetAttribute("Visual") ~= true then
					doorBad = doorBad + 1
				end
			end
		end
		local srcAnim = fs.readFile("roblox/src/StarterPlayerScripts/Animations.client.lua")
		check("Portail de bois des domaines verrouillés : " .. doorN .. " vantail(s) sans collision (Visual) ; le client ne lui rend jamais sa collision (" .. doorBad .. " fautif)",
			doorN >= 1 and doorBad == 0 and srcAnim:find('gate.CanCollide = gate:GetAttribute("Visual") ~= true', 1, true) ~= nil)
		report("Parts à collision dans un couloir de circulation", blockers)
		check("Couloirs : aucune Part à collision (hauteur d'avatar) sur un chemin, dans l'entrée de l'arène ou l'approche d'un domaine (" .. #blockers .. (#blockers > 0 and " : " .. table.concat(blockers, " ; ", 1, math.min(4, #blockers)) or "") .. ")", #blockers == 0)

		-- RETOURS STUDIO 5 (« je veux que le carrousel soit plus grand ») : emprise ≥ celle d'origine (socle r 12,5, œufs x 1), ≤ la limite de la place
		-- (20 studs libres autour), œufs sur la plateforme, rien d'autre (Part à collision au-dessus du sol) sur l'emprise du carrousel
		local function wpos(d) -- Position et CFrame ne sont pas synchronisés dans le Roblox factice : la plus renseignée gagne
			local pr = props(d)
			local cfv, pv = pr.CFrame, pr.Position
			if cfv and (pv == nil or (pv.X == 0 and pv.Y == 0 and pv.Z == 0)) then
				return cfv.Position or cfv
			end
			return pv
		end
		local C = Config.CAROUSEL
		local car = world and world:FindFirstChild("EggCarousel")
		local cEggs, cBigEgg, cOut = 0, 0, 0
		for _, d in ipairs(car and car:GetChildren() or {}) do
			local nm = props(d).Name or ""
			if nm:sub(1, 11) == "CarouselEgg" then
				cEggs = cEggs + 1
				local sz, p = props(d).Size, wpos(d)
				if not sz or sz.Y > 3.2 * C.eggScale + 1e-6 then
					cBigEgg = cBigEgg + 1
				end
				if not p or dist(p.X, p.Z, C.x, C.z) + 1.2 * C.eggScale > C.platformR then
					cOut = cOut + 1
				end
			end
		end
		local cOverlap = {}
		local function inCar(d)
			local a = d.Parent
			while a and a ~= RT.workspace do -- s'arrêter au Workspace (comme footprint) : au-delà, le runtime factice n'a pas de fin de chaîne
				if a == car then
					return true
				end
				a = a.Parent
			end
			return false
		end
		for _, d in ipairs(RT.workspace:GetDescendants()) do
			if d:IsA("BasePart") and props(d).CanCollide ~= false and (props(d).Transparency or 0) < 1 and not inCar(d) then
				local f = footprint(d)
				if f and f.top > G.groundY(f.cx, f.cz) + 0.9 and f.bottom < 12 then
					local reach = math.sqrt(f.hu * f.hu + f.hv * f.hv)
					if reach < 30 and dist(f.cx, f.cz, C.x, C.z) - reach < C.platformR + 1 then
						cOverlap[#cOverlap + 1] = string.format("%s (%.0f, %.0f)", props(d).Name or "?", f.cx, f.cz)
					end
				end
			end
		end
		check(string.format("Carrousel : plateforme r %.1f ≥ origine (%.1f) et ≤ place r %d - 20, anneau %.1f, %d œufs ≤ %.2f de haut (%d trop grands), tous sur la plateforme (%d dehors), %d objet(s) sur l'emprise%s",
			C.platformR, C.originPlatformR, M2.plaza.r, C.ringR, cEggs, 3.2 * C.eggScale, cBigEgg, cOut, #cOverlap, #cOverlap > 0 and " : " .. table.concat(cOverlap, " ; ", 1, math.min(4, #cOverlap)) or ""),
			C.platformR >= C.originPlatformR - 1e-6 and C.eggScale >= 1 - 1e-6 and C.ringR >= 8 - 1e-6 and cEggs >= 5 and cBigEgg == 0 and cOut == 0
				and M2.plaza.r - C.platformR >= 20 and C.range >= C.ringR + 12 and #cOverlap == 0)
		-- RETOURS STUDIO 4 : nids des domaines posés au sol du nid (à Zed : sur le plateau, plus enfouis) et œuf posé dans la paille (plus à 3,2 du sol)
		local BuilderSrc = fs.readFile("roblox/src/ServerScriptService/Builder.lua")
		local nestN, nestBad, eggN, eggBad = 0, {}, 0, {}
		for _, d in ipairs(world and world:GetDescendants() or {}) do
			local pr = props(d)
			if pr and (pr.Name == "Nest" or pr.Name == "NestStraw") and pr.Shape ~= nil then
				local p = wpos(d)
				local want = G.groundY(p.X, p.Z) + (pr.Name == "Nest" and 0.35 or 0.72)
				if pr.Name == "Nest" then
					nestN = nestN + 1
				end
				if math.abs(p.Y - want) > 0.05 then
					nestBad[#nestBad + 1] = string.format("%s (%.0f, %.0f) y %.2f au lieu de %.2f", pr.Name, p.X, p.Z, p.Y, want)
				end
			end
			if pr and pr.Name == "Egg" then
				local prompt = nil
				for _, c in ipairs(d:GetChildren()) do
					if props(c).ClassName == "ProximityPrompt" or rawget(c, "ClassName") == "ProximityPrompt" then
						prompt = c
					end
				end
				if prompt and prompt:GetAttribute("Kind") == "Nest" then
					eggN = eggN + 1
					local p = wpos(d)
					local tier = d:GetAttribute("Tier")
					local bottom = p.Y - Config.eggHeight(tier) / 2 - G.groundY(p.X, p.Z)
					if bottom < 0.5 or bottom > 1.0 then
						eggBad[#eggBad + 1] = string.format("(%.0f, %.0f) bas de coque à %.2f du sol", p.X, p.Z, bottom)
					end
				end
			end
		end
		report("Nids mal posés", nestBad)
		report("Œufs de nid mal posés", eggBad)
		check("Nids des domaines : " .. nestN .. " tertres et leur paille au sol du nid, Zed compris (" .. #nestBad .. " fautif(s))", nestN >= 12 and #nestBad == 0)
		check("Œufs des nids : " .. eggN .. " œufs posés dans la paille (bas de coque entre 0,5 et 1 stud du sol ; " .. #eggBad .. " fautif(s))",
			eggN >= 12 and #eggBad == 0 and BuilderSrc:find("function Builder.nestEggY", 1, true) ~= nil)
	end
end
