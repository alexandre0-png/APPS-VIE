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
	print("  [carte] décor inventorié : " .. #objects .. " objets (plan, forêts, village, décor fin, Decor, domaines, secrets, cabane)")

	---------------------------------------------------------------- 1. Décor et chemins
	suite("Carte (passe 2) : décor et chemins (dégagement de " .. CLEAR .. " studs, chevauchements, hauteur, eau)")
	local function report(label, list)
		if #list > 0 then
			print("  [carte] " .. label .. " (" .. #list .. ") : " .. table.concat(list, " ; ", 1, math.min(#list, 8)))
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
			extras[#extras + 1] = { src = "torche " .. t.key, x = t.entry.x - 4, z = t.entry.z, r = 0.8 }
			extras[#extras + 1] = { src = "torche " .. t.key, x = t.entry.x + 4, z = t.entry.z, r = 0.8 }
			extras[#extras + 1] = { src = "panneau " .. t.key, x = t.entry.x + 8, z = t.entry.z, r = 3.5 }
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
end
