-- Coût de rendu et de calcul CLIENT (lot du 2026-12-28) : tapis à bande fixe, LOD des cabines et des pylônes, cadence des porteurs, ombres,
-- traces locales, plan de forêt interruptible, préparations partagées, mesure après chargement, mesure guidée, modèles inutilisés.
-- Chaque test affiche le compte AVANT / APRÈS. Tout est CALCULÉ depuis les plans du jeu et les FBX (tests/data/model_parts.luau) : aucune
-- image par seconde n'est mesurée ici.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local Parts = require("./data/model_parts")
local DecorFit = require("../src/ReplicatedStorage/Shared/DecorFit")
local DecorLoad = require("../src/ReplicatedStorage/Shared/DecorLoad")
local DecorAssets = require("../src/ReplicatedStorage/Config/DecorAssets")
local DecorModels = require("../src/ReplicatedStorage/Config/DecorModels")
local ForestPlan = require("../src/ReplicatedStorage/Shared/ForestPlan")
local Forest = require("../src/ReplicatedStorage/Config/Forest")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local LiftLogic = require("../src/ReplicatedStorage/Shared/LiftLogic")
local Kit = require("../src/ReplicatedStorage/Shared/LiftVisualKit")
local MarkKit = require("../src/ReplicatedStorage/Shared/MarkKit")
local MarkPlan = require("../src/ReplicatedStorage/Shared/MarkPlan")
local PerfBudget = require("../src/ReplicatedStorage/Config/PerfBudget")
local PerfKit = require("../src/ReplicatedStorage/Shared/PerfKit")
local SignPlan = require("../src/ServerScriptService/Tracks/SignPlan")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local TrackPrep = require("../src/ReplicatedStorage/Shared/TrackPrep")
local Village = require("../src/ReplicatedStorage/Config/Village")
local VillageKit = require("../src/ReplicatedStorage/Shared/VillageKit")
local WorldLife = require("../src/ReplicatedStorage/Config/WorldLife")
local Registry = require("../tools/lib/track_registry")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local CLIENT = ROOT .. "/StarterPlayer/StarterPlayerScripts/"
local function read(path: string): string
	return fs.readFile(path)
end
local function count(name: string): (number, number)
	local tris = 0
	for _, p in ipairs(Parts[name]) do
		tris += p[5]
	end
	return #Parts[name], tris
end
local function tracks()
	local out = {}
	for _, t in ipairs(Registry.all()) do
		if not t.devOnly then
			table.insert(out, t)
		end
	end
	return out
end
local function openLifts()
	local out = {}
	for _, l in ipairs(Lifts.list(false)) do
		if l.enabled then
			table.insert(out, l)
		end
	end
	return out
end
local function dist(a, b): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
end
-- positions de caméra de référence (audit du 2026-12-28)
local SPOTS = {
	{ name = "village", x = 3200, y = 150, z = 3600 },
	{ name = "mi-pente", x = 2700, y = 300, z = 3345 },
	{ name = "gare des Mélèzes", x = 3320, y = 600, z = 1900 },
	{ name = "Prairie", x = 3000, y = 250, z = 2400 },
}

----------------------------------------------------------------------------------------------------
H.test("tapis : bande fixe bout à bout, sur la pente, sans trou entre les quais", function()
	local belt, beltTris = count("Carpet_Belt")
	local before, after, slats, seen = 0, 0, 0, 0
	for _, lift in ipairs(openLifts()) do
		if lift.type ~= "carpet" then
			continue
		end
		seen += 1
		local P = LiftLogic.prepare(lift)
		local segs = Kit.beltSegments(P.length, function(a)
			return LiftLogic.upPoint(P, a)
		end)
		before += math.min(P.carriers, WorldLife.LiftVisuals.maxCarriers)
		after += #segs
		slats += Kit.slatCount(P.length, P.spacing)
		local half = Kit.BELT_LENGTH / 2
		for i, s in ipairs(segs) do
			H.ok(math.abs(s.dx ^ 2 + s.dy ^ 2 + s.dz ^ 2 - 1) < 1e-9, "direction unitaire")
			H.ok(s.dy > 0, "suit la montée")
			if i > 1 then
				local p = segs[i - 1]
				-- fin du précédent = début du suivant
				local gap = dist({ x = p.x + p.dx * half, y = p.y + p.dy * half, z = p.z + p.dz * half }, { x = s.x - s.dx * half, y = s.y - s.dy * half, z = s.z - s.dz * half })
				H.ok(gap < 1e-6, lift.id .. " : raccord " .. i .. " écart " .. gap)
			end
		end
		-- les deux bouts sont sous les quais (demi-longueur 7), jamais loin au-delà
		local function over(s, sign, station)
			local e = { x = s.x + sign * s.dx * half, y = s.y + sign * s.dy * half, z = s.z + sign * s.dz * half }
			return dist(e, station)
		end
		H.ok(over(segs[1], -1, lift.bottom) <= Kit.PAD_HALF + 15 and over(segs[#segs], 1, lift.top) <= Kit.PAD_HALF + 15, "bouts près des gares")
		H.ok(#segs * Kit.BELT_LENGTH >= P.length - Kit.PAD_HALF * 2 - 1e-6, "aucun trou entre les quais")
		-- le dessus de la bande est sur le chemin des pieds, à moins de 1 cm partout
		for a = 0, P.length, 3 do
			local pt = LiftLogic.upPoint(P, a)
			local best = math.huge
			for _, s in ipairs(segs) do
				local u = math.clamp((pt.x - s.x) * s.dx + (pt.y - s.y) * s.dy + (pt.z - s.z) * s.dz, -half, half)
				best = math.min(best, dist(pt, { x = s.x + s.dx * u, y = s.y + s.dy * u, z = s.z + s.dz * u }))
			end
			H.ok(best < 0.01 or a < Kit.PAD_HALF or a > P.length - Kit.PAD_HALF, "bande hors du chemin des pieds à " .. a)
		end
	end
	H.ok(seen >= 2)
	print(
		("  [compte] tapis : %d MeshParts et %d triangles déplacés à chaque image -> %d MeshParts fixes, %d triangles, %d lattes mobiles"):format(
			before * belt,
			before * beltTris,
			after * belt,
			after * beltTris,
			slats
		)
	)
	H.ok(before * belt == 648 and after * belt <= 130 and slats <= 60, "au moins cinq fois moins de MeshParts")
end)

H.test("tapis : un passager est toujours debout sur une latte, de l'embarquement à l'arrivée", function()
	for _, lift in ipairs(openLifts()) do
		if lift.type ~= "carpet" then
			continue
		end
		local P = LiftLogic.prepare(lift)
		local t0 = 1000
		local state = LiftLogic.new(P, t0)
		local rider = LiftLogic.board(state, 1234.5, 7)
		H.ok(rider ~= nil)
		for i = 0, 40 do
			local t = rider.boardT + 0.001 + (P.rideTime - 0.002) * i / 40
			local r = LiftLogic.riderPosition(P, rider, t)
			local best = math.huge
			for j = 0, Kit.slatCount(P.length, P.spacing) - 1 do
				local s = LiftLogic.upPoint(P, Kit.slatArc(j, P.speed, t - t0, P.spacing, P.length))
				best = math.min(best, math.sqrt((s.x - r.x) ^ 2 + (s.z - r.z) ^ 2))
			end
			H.ok(best < 0.05, lift.id .. " : latte à " .. best .. " studs du passager")
		end
	end
	H.ok(Kit.slatArc(99, 7, 0, 10, 255) == 255, "jamais au-delà du quai haut")
end)

----------------------------------------------------------------------------------------------------
H.test("porteurs : LOD, coupure et cadence ; pièces déplacées par image avant / après", function()
	local caps = PerfBudget.Lifts[3]
	for q = 1, 4 do
		local c = PerfBudget.Lifts[q]
		H.ok(c.full < c.half and c.half < c.cut and c.cabinLod1 <= c.cut, "distances croissantes q" .. q)
		H.ok(PerfBudget.LiftLodBand > 0 and PerfBudget.LiftLodBand < c.cabinLod1, "hystérésis q" .. q)
	end
	H.eq(Kit.stride(caps, 0), 1)
	H.eq(Kit.stride(caps, caps.full), 1, "porteur proche : chaque image")
	H.eq(Kit.stride(caps, caps.half), 2)
	H.eq(Kit.stride(caps, caps.half + 1), 3)
	-- chaque porteur est servi une fois et une seule par période, et la charge est étalée
	for stride = 1, 3 do
		for index = 1, 7 do
			local n = 0
			for frame = 1, stride do
				n += if Kit.due(frame, index, stride) then 1 else 0
			end
			H.eq(n, 1, "pas " .. stride)
		end
	end
	local cabin, cabinTris = count("Gondola_Cabin")
	local light, lightTris = count("Gondola_Cabin_LOD1")
	for _, s in ipairs(SPOTS) do
		local before, beforeTris, after, afterTris, beltMeshes = 0, 0, 0, 0, 0
		for _, lift in ipairs(openLifts()) do
			local mid = { x = (lift.bottom.x + lift.top.x) / 2, y = (lift.bottom.y + lift.top.y) / 2, z = (lift.bottom.z + lift.top.z) / 2 }
			if dist(s, mid) >= WorldLife.LiftVisuals.activeDistance + (lift.top.y - lift.bottom.y) then
				continue
			end
			local P = LiftLogic.prepare(lift)
			local n = math.min(P.carriers, WorldLife.LiftVisuals.maxCarriers)
			local parts, tris = count(DecorFit.carrierModel(lift.type, lift.seats))
			before += n * parts
			beforeTris += n * tris
			if lift.type == "carpet" then
				local segs = #Kit.beltSegments(P.length, function(a)
					return LiftLogic.upPoint(P, a)
				end)
				beltMeshes += segs * parts
				afterTris += segs * tris + Kit.slatCount(P.length, P.spacing) * 12
				after += Kit.slatCount(P.length, P.spacing) / Kit.stride(caps, math.max(dist(s, mid) - P.length / 2, 0))
				continue
			end
			for k = 0, n - 1 do
				local p = LiftLogic.carrierPosition(P, k, 0, 0)
				local d = dist(s, p)
				if d <= caps.cut then
					local far = lift.type == "gondola" and d > caps.cabinLod1
					after += (if far then light else parts) / Kit.stride(caps, d)
					afterTris += if far then lightTris else tris
				end
			end
		end
		print(
			("  [compte] remontées depuis %s : %d pièces déplacées par image, %d triangles -> %d par image en moyenne, %d triangles (dont %d MeshParts de tapis fixes)"):format(
				s.name,
				before,
				beforeTris,
				math.floor(after + 0.5),
				afterTris,
				beltMeshes
			)
		)
		H.ok(before == 0 or after < before / 2, s.name .. " : moins de la moitié des déplacements")
	end
	H.ok(light < cabin and lightTris < cabinTris / 3, "cabine allégée")
end)

H.test("hystérésis : aucune bascule répétée autour d'un seuil", function()
	local on, flips = false, 0
	for i = 1, 400 do
		local d = 200 + math.sin(i) * 10 -- la caméra tremble autour du seuil
		local new = PerfKit.beyond(on, d, 200, 25)
		flips += if new ~= on then 1 else 0
		on = new
	end
	H.ok(flips <= 1, "bascules : " .. flips)
	H.ok(PerfKit.beyond(true, 174, 200, 25) == false and PerfKit.beyond(false, 201, 200, 25) == true)
end)

----------------------------------------------------------------------------------------------------
H.test("pylônes : LOD1 au loin côté client, repère seul côté serveur, modèles envoyés au client", function()
	local n, near = 0, 0
	local full = { A = select(2, count("Pylon_Lift_A")), B = select(2, count("Pylon_Lift_B")) }
	local cam = SPOTS[1]
	for _, lift in ipairs(openLifts()) do
		if LiftLogic.cableRise(lift) > 0 then
			local P = LiftLogic.prepare(lift)
			local k = math.max(2, math.ceil(P.length / 90))
			for i = 1, k - 1 do
				n += 1
				near += if dist(cam, LiftLogic.upPoint(P, P.length * i / k)) <= PerfBudget.Lifts[3].pylonLod1 then 1 else 0
			end
		end
	end
	local p0 = count("Pylon_Lift_A")
	local p1, t1 = count("Pylon_Lift_A_LOD1")
	print(
		("  [compte] %d pylônes : %d MeshParts et %d à %d triangles -> au village %d complets, %d MeshParts et environ %d triangles ; %d MeshParts serveur en moins"):format(
			n,
			n * p0,
			n * full.A,
			n * full.B,
			near,
			near * p0 + (n - near) * p1,
			near * full.B + (n - near) * t1,
			n * p0
		)
	)
	H.ok(n >= 40 and near < n / 4)
	for _, m in ipairs({ "Pylon_Lift_A", "Pylon_Lift_B", "Pylon_Lift_A_LOD1", "Pylon_Lift_B_LOD1", "Gondola_Cabin_LOD1" }) do
		H.ok(DecorAssets[m] ~= nil, m .. " téléversé")
		H.ok(DecorLoad.needsClient(if string.find(m, "LOD") then nil else "lift", m), m .. " envoyé au client")
	end
	H.ok(DecorFit.clientSwapped("Pylon_Lift_A") and not DecorFit.clientSwapped("Gondola_StationTop"))
	local swap = read(ROOT .. "/ServerScriptService/Tracks/DecorSwap.luau")
	H.ok(swap:find("not DecorFit.clientSwapped(name)", 1, true) ~= nil, "le serveur ne pose plus les pylônes")
	local c = read(CLIENT .. "Lifts/PylonVisuals.client.luau")
	local place, drop, hide = c:find("m.Parent = root", 1, true), c:find("w.p.shown:Destroy()", 1, true), c:find("w.part.Transparency = 1", 1, true)
	H.ok(place and drop and hide and place < drop and place < hide, "le nouveau modèle entre avant que l'ancien ou le repère disparaisse")
	H.ok(c:find("GetInstanceRemovedSignal", 1, true) ~= nil and c:find("FireServer", 1, true) == nil, "streaming suivi, purement local")
end)

----------------------------------------------------------------------------------------------------
H.test("ombres : murs, toits et mâts la gardent ; pièces fines, vitrages et accessoires la perdent", function()
	H.ok(DecorFit.castsShadow("Murs__D2B48C__rondins", 33, 10, 25), "mur")
	H.ok(DecorFit.castsShadow("Toit__5A4638__bardeaux", 39, 11, 31), "toit")
	H.ok(DecorFit.castsShadow("Mat__2A2D33__metal", 0.66, 14, 0.7), "mât fin")
	H.ok(DecorFit.castsShadow("Caisse__B3261E", 7.7, 2.3, 7.7), "caisse de cabine")
	H.ok(not DecorFit.castsShadow("Fenetres__FFC96B", 34, 13, 25), "vitrage")
	H.ok(not DecorFit.castsShadow("Corde__FFFFFF", 7.8, 0.4, 0.1), "deuxième dimension < 1 stud")
	H.ok(not DecorFit.castsShadow("Poignee__D9B56A__metal", 0.3, 0.3, 0.3), "petite pièce")
	local function old(p): boolean
		return math.max(p[2], p[3], p[4]) >= 3
	end
	local function castTris(models: { string }): (number, number, number, number)
		local a, at, b, bt = 0, 0, 0, 0
		for _, m in ipairs(models) do
			for _, p in ipairs(Parts[m] or {}) do
				if old(p) then
					a += 1
					at += p[5]
				end
				if DecorFit.castsShadow(p[1], p[2], p[3], p[4]) then
					b += 1
					bt += p[5]
				end
			end
		end
		return a, at, b, bt
	end
	local village = {}
	for _, b in ipairs(VillageKit.layout(Village)) do
		if b.model then
			table.insert(village, b.model)
			-- chaque bâtiment garde au moins ses murs et son toit
			local walls, roof = false, false
			for _, p in ipairs(Parts[b.model]) do
				if DecorFit.castsShadow(p[1], p[2], p[3], p[4]) then
					walls = walls or string.sub(p[1], 1, 4) == "Murs"
					roof = roof or string.sub(p[1], 1, 4) == "Toit"
				end
			end
			H.ok(walls and roof, b.model .. " : murs et toit ombrés")
		end
	end
	for _, pr in ipairs(VillageKit.props(Village, WorldLife)) do
		local d = WorldLife.Props[pr.kind]
		if d and d.model then
			table.insert(village, d.model)
		end
	end
	local a, at, b, bt = castTris(village)
	print(("  [compte] ombres du village : %d pièces, %d triangles -> %d pièces, %d triangles"):format(a, at, b, bt))
	H.ok(b < a and bt < at * 0.8)
	local pa, pat, pb, pbt = castTris({ "Pylon_Lift_A" })
	print(("  [compte] ombre d'un pylône : %d pièces, %d triangles -> %d pièces, %d triangles"):format(pa, pat, pb, pbt))
	H.ok(pbt < pat / 2)
end)

----------------------------------------------------------------------------------------------------
H.test("traces de ski : aucune pièce serveur, opaques, seulement autour de la caméra", function()
	local segs = {}
	for _, t in ipairs(tracks()) do
		MarkKit.append(segs, TrackPrep.get(TrackKit, t), TrackKit, MarkPlan)
	end
	H.ok(#segs > 900, "plan : " .. #segs)
	local grid = MarkKit.index(segs)
	local worst, sum = 0, 0
	for i = 1, #segs, 17 do -- la caméra passe sur les traces elles-mêmes
		local s = segs[i]
		local near = MarkKit.missing(grid, s.x, s.y + 8, s.z, PerfBudget.Marks[3].radius, {})
		-- même ensemble qu'un parcours complet
		if i % 5 == 1 then
			local n = 0
			for _, o in ipairs(segs) do
				n += if MarkKit.distance(o, s.x, s.y + 8, s.z) <= PerfBudget.Marks[3].radius then 1 else 0
			end
			H.eq(#near, n, "index complet")
		end
		for k = 2, #near do
			H.ok(MarkKit.distance(near[k - 1], s.x, s.y + 8, s.z) <= MarkKit.distance(near[k], s.x, s.y + 8, s.z) + 1e-9, "plus proches d'abord")
		end
		worst = math.max(worst, #near)
		sum += #near
	end
	print(("  [compte] traces : %d pièces serveur semi-transparentes -> 0 serveur, %d opaques au pire autour de la caméra"):format(#segs, worst))
	H.ok(worst < #segs / 2)
	local first = MarkKit.missing(grid, segs[1].x, segs[1].y, segs[1].z, 250, {})
	local alive = {}
	for _, s in ipairs(first) do
		alive[s.id] = true
	end
	H.eq(#MarkKit.missing(grid, segs[1].x, segs[1].y, segs[1].z, 250, alive), 0, "jamais deux fois la même trace")
	for q = 1, 4 do
		H.ok(PerfBudget.Marks[q].radius >= 120 and PerfBudget.Marks[q].radius <= 260, "rayon q" .. q)
	end
	local c = read(CLIENT .. "World/MarkClient.client.luau")
	H.ok(c:find("Transparency", 1, true) == nil and c:find("CastShadow = false", 1, true) ~= nil and c:find(":Destroy()", 1, true) ~= nil)
	H.ok(read(ROOT .. "/ServerScriptService/Tracks/SignBuilder.luau"):find("SkiMark", 1, true) == nil, "plus rien côté serveur")
end)

----------------------------------------------------------------------------------------------------
H.test("préparations de pistes : une seule par piste, partagée", function()
	local calls = 0
	local fake = {
		prepare = function(def, step)
			calls += 1
			return { def = def, step = step }
		end,
		autre = 5,
	}
	local a, b = {}, {}
	local p = TrackPrep.get(fake, a)
	for _ = 1, 50 do
		H.ok(TrackPrep.get(fake, a) == p)
	end
	TrackPrep.get(fake, b)
	H.eq(calls, 2)
	local kit = TrackPrep.wrap(fake)
	H.ok(kit.prepare(a, 4) == p and kit.autre == 5, "bibliothèque enveloppée : même cache")
	H.ok(kit.prepare(a, 2) ~= p, "autre pas : pas de cache")
	local scenery = read(CLIENT .. "Battle/RaceScenery.client.luau")
	local loop = scenery:match("while true do.-task%.wait%(2%)") or ""
	H.ok(#loop > 100 and not loop:find("prepare", 1, true) and not loop:find("Tracks.list", 1, true), "boucle de 2 s sans préparation")
	for _, f in ipairs({ "World/PoleClient", "World/AvalancheClient", "Ambient/NpcSkiers", "Ambient/AmbientClient" }) do
		local src = read(CLIENT .. f .. ".client.luau")
		H.ok(src:find("TrackPrep.get(TrackKit", 1, true) ~= nil and src:find("TrackKit.prepare", 1, true) == nil, f .. " : cache commun")
	end
	print(("  [compte] RaceScenery : %d préparations toutes les 2 s -> 0 ; ambiance : jusqu'à 6 préparations par piste -> 1"):format(#tracks()))
end)

----------------------------------------------------------------------------------------------------
-- monde synthétique : relief doux, un obstacle circulaire
local function world(rect, tick)
	return {
		heightAt = function(x, z)
			return 300 + 90 * math.sin(x / 210) + 70 * math.cos(z / 170) + 25 * math.sin((x + z) / 60)
		end,
		clearance = function(x, z)
			return math.sqrt((x - 400) ^ 2 + (z - 300) ^ 2) - 90
		end,
		rect = rect,
		qualityScale = 1,
		tick = tick,
	}
end

H.test("plan de forêt : rend la main dans le calcul, exactement la même forêt", function()
	local total, planted = 0, 0
	for bx = 0, 5 do
		for bz = 0, 5 do
			local rect = { x0 = bx * 128, z0 = bz * 128, x1 = bx * 128 + 128, z1 = bz * 128 + 128 }
			local ticks = 0
			local plain = ForestPlan.generate(Forest, world(rect))
			local sliced = ForestPlan.generate(
				Forest,
				world(rect, function()
					ticks += 1
				end)
			)
			H.ok(ticks >= 64, "au moins un point de reprise par cellule : " .. ticks)
			total += ticks
			H.eq(#plain, #sliced)
			for i, it in ipairs(plain) do
				for k, v in pairs(it) do
					H.ok(sliced[i][k] == v, "élément " .. i .. "." .. k)
				end
			end
			planted += #plain
		end
	end
	H.ok(planted > 100, "forêt non vide : " .. planted)
	-- le raccourci (majorant) décide exactement comme la densité complète
	local env = world({ x0 = 0, z0 = 0, x1 = 900, z1 = 900 })
	local shortcuts = 0
	for i = 0, 3000 do
		local x, z = (i * 37.7) % 900, (i * 91.3) % 900
		local draw = (i * 0.618) % 1
		local full = ForestPlan.density(Forest, env, x, z)
		local quick = ForestPlan.density(Forest, env, x, z, draw)
		H.eq(full > 0 and draw < full, quick > 0 and draw < quick, "même décision")
		if draw < full then
			H.eq(quick, full, "densité identique quand l'arbre pousse")
		end
		shortcuts += if quick == 0 and full > 0 then 1 else 0
	end
	H.ok(shortcuts > 500, "calculs évités : " .. shortcuts)
end)

H.test("arbres posés : LOD et ombre suivent le joueur, sans clignoter", function()
	local caps = PerfBudget.Forest[3]
	local cfg = PerfKit.forestLodCfg(PerfKit.forestCaps(PerfBudget, 3, false, WorldLife.Forest), Forest)
	local m = "Tree_Spruce_D"
	H.eq(ForestPlan.refreshVariant(cfg, m, 60, m .. "_LOD2", 20), m, "le joueur approche : détail complet")
	H.eq(ForestPlan.refreshVariant(cfg, m, caps.lod1 + 5, m, 20), m, "juste au-delà du seuil : rien ne change")
	H.eq(ForestPlan.refreshVariant(cfg, m, caps.lod1 + 25, m, 20), m .. "_LOD1")
	H.eq(ForestPlan.refreshVariant(cfg, m, 500, m, 20), m .. "_LOD2")
	H.eq(ForestPlan.refreshVariant(cfg, m, 5000, m .. "_LOD2", 20), m .. "_LOD2", "hors rayon : la pose reste jusqu'au retrait du bloc")
	H.eq(ForestPlan.refreshVariant(cfg, "Shrub_Snow_A", 60, "Shrub_Snow_A", 20), "Shrub_Snow_A", "sans variante : inchangé")
	local current, swaps = m, 0
	for i = 1, 300 do
		local new = ForestPlan.refreshVariant(cfg, m, caps.lod1 + math.sin(i) * 8, current, 20)
		swaps += if new ~= current then 1 else 0
		current = new
	end
	H.ok(swaps <= 1, "échanges autour du seuil : " .. swaps)
	-- registre : un échange ne crée ni ne perd d'élément
	local l = PerfKit.newLedger()
	l.add("a", 10, 1000, 2)
	l.adjust("a", 500, 1)
	l.adjust("absent", 500, 1)
	H.ok(l.items == 10 and l.tris == 1500 and l.lod0 == 3)
	l.remove("a")
	H.ok(l.items == 0 and l.tris == 0 and l.lod0 == 0)
end)

H.test("forêt : plan complet en cache, densité filtrée ensuite, blocs remplacés un par un, ancien détruit après le nouveau", function()
	local c = read(CLIENT .. "Forest/ForestClient.client.luau")
	local plan = c:match("local function planChunk.-\nend\n") or ""
	H.ok(plan:find("tick = tick", 1, true) ~= nil and plan:find("keepItem", 1, true) == nil, "plan complet, interruptible")
	local quality = c:match("local function applyQuality.-\nend\n") or ""
	H.ok(#quality > 50 and not quality:find("destroyChunk", 1, true) and not quality:find("planCache", 1, true), "changement de qualité : ni destruction ni nouveau plan")
	local build = c:match("local function buildChunk.-\nend\n") or ""
	local enter, leave = build:find("f.Parent = root", 1, true), build:find("old:Destroy()", 1, true)
	H.ok(enter and leave and enter < leave, "le nouveau bloc entre avant la destruction de l'ancien")
	for name, t in pairs(PerfBudget.ForestTime) do
		for _, fps in ipairs({ 10, 14, 30, 60, 144 }) do
			local ms = PerfKit.frameShare(t, 1 / fps) * 1000
			H.ok(ms >= t.min and ms <= t.max and ms <= 20, name .. " à " .. fps .. " i/s : " .. ms .. " ms (avant : 11 à 56 ms)")
		end
	end
end)

----------------------------------------------------------------------------------------------------
H.test("adaptation : aucune mesure avant la fin du chargement, attente bornée", function()
	local cfg = PerfBudget.Auto.gate
	local ready = { terrain = true, loading = false, modelsDone = true, sinceModel = 2 }
	for _, k in ipairs({ "terrain", "modelsDone" }) do
		local w = table.clone(ready)
		w[k] = false
		H.ok(not PerfKit.gateStep(PerfKit.newGate(cfg), 1, w), k)
	end
	local w = table.clone(ready)
	w.loading = true
	H.ok(not PerfKit.gateStep(PerfKit.newGate(cfg), 1, w), "écran de chargement affiché")
	w = table.clone(ready)
	w.sinceModel = 1.9
	H.ok(not PerfKit.gateStep(PerfKit.newGate(cfg), 1, w), "un modèle vient d'arriver")
	local g = PerfKit.newGate(cfg)
	H.ok(PerfKit.gateStep(g, 1, ready), "tout est prêt")
	H.ok(PerfKit.gateStep(g, 1, w), "reste ouvert")
	g = PerfKit.newGate(cfg)
	local t = 0
	while not PerfKit.gateStep(g, 0.5, { terrain = false, loading = true, modelsDone = false, sinceModel = 0 }) do
		t += 0.5
		H.ok(t <= cfg.maxWaitSec, "attente non bornée")
	end
	H.ok(cfg.maxWaitSec > 185 and cfg.maxWaitSec <= 240)
	local src = read(CLIENT .. "Perf/AutoQuality.client.luau")
	H.ok(src:find("WindowFocusReleased", 1, true) ~= nil and not src:find("not UserInputService.WindowFocused", 1, true), "WindowFocused est un événement, pas un état")
end)

H.test("adaptation : décor d'abord, ombres et post-effets en dernier ; remontée inverse ; choix du joueur prioritaire", function()
	local function run(state, seconds, fps)
		local log = {}
		for _ = 1, seconds * fps do
			local ev, cap, decor = PerfKit.autoFrame(state, 1 / fps, false)
			if ev then
				table.insert(log, ev .. cap .. decor)
			end
		end
		return table.concat(log, " ")
	end
	local state = PerfKit.newAuto(PerfBudget.Auto, 4)
	-- premier cran : forêt allégée au même niveau (44 : ni la qualité ni le décor ne baissent encore)
	H.eq(run(state, 120, 15), "down44 down43 down42 down41 down31 down21 down11")
	-- 34 fps suffisent maintenant à remonter (seuil 33, avant 40) : qualité générale d'abord, puis décor
	H.eq(run(state, 520, 34), "up21 up31 up41 up42 up43 up44 up44")
	H.ok(not state.soft, "forêt complète revenue en dernier")
	-- le joueur choisit la qualité 4 sur une machine lente : 60 s sans aucune baisse, puis l'adaptation reprend
	state = PerfKit.newAuto(PerfBudget.Auto, 2)
	run(state, 60, 15)
	H.ok(state.cap == 1 and state.decor == 1)
	PerfKit.autoSetBase(state, 4)
	H.ok(state.cap == 4 and state.decor == 4, "limites levées")
	H.eq(run(state, 58, 15), "", "aucune baisse juste après un choix manuel")
	H.eq(run(state, 5, 15), "down44")
	H.ok(state.soft)
	PerfKit.autoSetBase(state, 1)
	H.ok(state.cap == 1 and state.decor == 1 and not state.soft, "baisser est immédiat")
	H.eq(PerfKit.decorQuality(3, 2, 3), 2)
	H.eq(PerfKit.decorQuality(2, 4, 3), 2, "jamais au-dessus de la qualité effective")
	H.eq(PerfKit.decorQuality(nil, nil, 3), 3)
	-- bon PC : 15 fps pendant 40 s de chargement, 60 ensuite. Avant : qualité 1 à 25 s ; maintenant la mesure commence après.
	local bad = 0
	local good = PerfKit.newAuto(PerfBudget.Auto, 3)
	local gate = PerfKit.newGate(PerfBudget.Auto.gate)
	local t = 0
	while t < 300 do
		local dt = if t < 40 then 1 / 15 else 1 / 60
		t += dt
		if PerfKit.gateStep(gate, dt, { terrain = t > 20, loading = t < 38, modelsDone = t > 38, sinceModel = math.max(t - 38, 0) }) then
			bad += if PerfKit.autoFrame(good, dt, false) then 1 else 0
		end
	end
	H.eq(bad, 0, "le chargement ne baisse plus la qualité")
end)

H.test("réglage : plus d'appel réservé aux plugins", function()
	local s = read(CLIENT .. "UIController/SettingsApply.luau")
	H.ok(s:find("QualityLevel", 1, true) == nil and s:find("settings()", 1, true) == nil)
	H.ok(s:find("Lighting.GlobalShadows = profile.shadows", 1, true) ~= nil, "les ombres suivent toujours la qualité")
end)

----------------------------------------------------------------------------------------------------
H.test("triangles : table égale aux FBX, estimation de la scène par modèle", function()
	for name in pairs(Parts) do
		local _, tris = count(name)
		H.eq(PerfBudget.Tris[name], tris, name)
	end
	local function node(class, name, children, transparency)
		local up = { MeshPart = "BasePart", Part = "BasePart" }
		return {
			Name = name,
			Transparency = transparency or 0,
			LocalTransparencyModifier = 0,
			GetAttribute = function()
				return nil
			end,
			IsA = function(_, c)
				return c == class or c == up[class]
			end,
			GetChildren = function()
				return children or {}
			end,
		}
	end
	local scene = node("Folder", "Scene", {
		node("Model", "Chalet_A", { node("MeshPart", "Murs"), node("MeshPart", "Toit") }),
		node("Model", "Pylon_Lift_A_LOD1", { node("MeshPart", "Mat") }),
		node("Part", "Pylon", nil, 1), -- repère masqué
		node("Part", "Cable"),
		node("MeshPart", "Inconnu"),
	})
	local visits = 0
	local total = PerfKit.treeTris(PerfBudget, scene, function()
		visits += 1
	end)
	H.eq(total, 4215 + 516 + 0 + 12 + PerfBudget.DefaultTris.mesh, "un modèle compte une fois")
	H.eq(visits, 6, "les pièces d'un modèle connu ne sont pas parcourues")
end)

H.test("mesure guidée : lignes et résumé trié, jamais active sans l'attribut", function()
	local a = { name = "foret", before = 20, during = 30 }
	local b = { name = "ombres", before = 20, during = 40 }
	local c = { name = "posteffets", before = 20, during = 19 }
	H.eq(PerfKit.formatTrial(a), "[PerfSys] essai=foret fpsAvant=20.0 fpsPendant=30.0 gain=+10.0 ms=+16.67")
	local sum = PerfKit.formatTrialSummary({ a, c, b })
	local i, j, k = sum:find("ombres", 1, true), sum:find("foret", 1, true), sum:find("posteffets", 1, true)
	H.ok(i and j and k and i < j and j < k, sum)
	H.ok(PerfKit.formatTrialSummary({}):find("aucun", 1, true) ~= nil)
	local src = read(CLIENT .. "Perf/PerfSys.client.luau")
	for _, name in ipairs({ "ombres", "porteurs", "foret", "batiments", "posteffets" }) do
		H.ok(src:find('name = "' .. name .. '"', 1, true) ~= nil, name)
	end
	local T = PerfBudget.Diag.trial
	H.ok(T.afterSec == 60 and T.offSec == 8 and T.settleSec < T.offSec)
	H.ok(src:find("trialAt = if on then os.clock() + TRIAL.afterSec else nil", 1, true) ~= nil, "seulement quand PerfDebug est vrai")
	H.ok(src:find('SetAttribute("PerfTrial", nil)', 1, true) ~= nil, "état rendu")
	H.ok(read(CLIENT .. "Lifts/LiftVisuals.client.luau"):find('GetAttribute("PerfTrial") == "porteurs"', 1, true) ~= nil)
	H.ok(read(CLIENT .. "Perf/AutoQuality.client.luau"):find('GetAttribute("PerfTrial") ~= nil', 1, true) ~= nil, "l'adaptation ignore ces images")
end)

----------------------------------------------------------------------------------------------------
H.test("modèles : seuls ceux qui ne sont posés nulle part ne sont plus chargés", function()
	local used: { [string]: boolean } = {}
	local function use(name: string?)
		if name then
			used[name] = true
			for _, suffix in ipairs({ "_LOD1", "_LOD2" }) do
				if DecorAssets[name .. suffix] then
					used[name .. suffix] = true
				end
			end
		end
	end
	for _, band in ipairs(Forest.bands) do
		for name in pairs(band.trees) do
			use(name)
		end
		for name in pairs(band.under) do
			use(name)
		end
	end
	for _, l in ipairs(Lifts.list(true)) do
		use(DecorFit.carrierModel(l.type, l.seats))
		use(DecorFit.stationModel(l.type, "bottom"))
		use(DecorFit.stationModel(l.type, "top"))
	end
	for _, variants in pairs(DecorFit.WALLS) do
		for _, name in ipairs(variants) do
			use(name)
		end
	end
	use(DecorFit.pylonModel(10))
	use(DecorFit.pylonModel(60))
	for _, b in ipairs(VillageKit.layout(Village)) do
		use(b.model)
	end
	for _, d in pairs(WorldLife.Props) do
		use(d.model)
	end
	for _, d in ipairs(WorldLife.Landmarks) do
		use(d.model)
	end
	for _, d in ipairs({ "green", "blue", "red", "black", "freeride" }) do
		use(SignPlan.trailModel(d))
	end
	-- noms écrits en toutes lettres dans le code (hors catalogues et tables de données)
	local function scan(dir: string)
		for _, name in ipairs(fs.readDir(dir)) do
			local path = dir .. "/" .. name
			if fs.isDir(path) then
				scan(path)
			elseif name:match("%.luau$") and not (name:match("^Decor") or name:match("^PerfBudget") or name == "Forest.luau") then
				local src = fs.readFile(path)
				for model in pairs(DecorAssets) do
					if src:find('"' .. model .. '"', 1, true) then
						use(model)
					end
				end
			end
		end
	end
	scan(ROOT)
	local skipped = 0
	for name in pairs(DecorLoad.UNUSED) do
		skipped += 1
		H.ok(DecorAssets[name] ~= nil, name .. " : nom inconnu")
		H.ok(not used[name], name .. " est utilisé : le retirer de DecorLoad.UNUSED")
	end
	for name in pairs(DecorAssets) do
		H.ok(used[name] or DecorLoad.UNUSED[name], name .. " n'est posé nulle part : l'ajouter à DecorLoad.UNUSED")
	end
	local loadable = DecorLoad.loadable(DecorAssets)
	local all, kept = #DecorLoad.plan(DecorAssets), #DecorLoad.plan(loadable)
	H.eq(all - kept, skipped)
	print(("  [compte] modèles chargés : %d -> %d"):format(all, kept))
	H.ok(#DecorModels.Models > 0)
end)

H.test("terrain : compilation native, matériaux écrits directement", function()
	for _, f in ipairs({ "/ServerScriptService/Tracks/TerrainPlan.luau", "/ServerScriptService/Tracks/TerrainWriter.luau", "/ReplicatedStorage/Shared/WorldField.luau" }) do
		H.ok(read(ROOT .. f):find("^%-%-!strict\n%-%-!native\n%-%-!optimize 2\n") ~= nil, f)
	end
	local TerrainPlan = require("../src/ServerScriptService/Tracks/TerrainPlan")
	local palette = setmetatable({}, {
		__index = function(_, name)
			return "E_" .. name
		end,
	})
	local function heights(x, z)
		return 40 + x * 0.2, if z > 60 then "GroomA" else "Rock", 0
	end
	local function run(p)
		local out = {}
		TerrainPlan.runField(0, 40, 0, 40, heights, function(c)
			table.insert(out, c)
		end, nil, nil, p)
		return out
	end
	local names, direct = run(nil), run(palette)
	H.eq(#names, #direct)
	local n = 0
	for ci, c in ipairs(names) do
		for i = 1, c.nx do
			for j = 1, c.ny do
				for k = 1, c.nz do
					n += 1
					H.ok(direct[ci].materials[i][j][k] == "E_" .. c.materials[i][j][k] and direct[ci].occupancy[i][j][k] == c.occupancy[i][j][k], "voxel identique")
				end
			end
		end
	end
	H.ok(n > 5000)
	H.ok(read(ROOT .. "/ServerScriptService/Tracks/MountainBuilder.luau"):find("TerrainWriter.MATERIALS", 1, true) ~= nil, "palette passée au générateur")
end)

H.test("mesure guidée : la météo ne rallume pas les post-effets pendant leur essai", function()
	local src = read(CLIENT .. "Ambience/AmbienceController.client.luau")
	H.ok(src:find('GetAttribute("PerfTrial") ~= "posteffets"', 1, true) ~= nil)
end)

H.finish("perf_rendu")
