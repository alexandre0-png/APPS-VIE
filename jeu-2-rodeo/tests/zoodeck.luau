--!nocheck
-- REFONTE C1 (retour v91 « le bateau est moche ; pas de canon pour le depart ; pas d'enclos visibles »). Tests PURS (Lune) :
--  1. grille des parcelles (ZooDeck) : 3 x 8, distinctes, sur le pont, coherente avec Hub.penOffset ;
--  2. enclos : niveaux 1-9 qui s'enrichissent, parcelles libres / ???, budgets de pieces ;
--  3. promenade bornee : le CENTRE et le CORPS de l'animal ne traversent jamais une cloture ni l'abri ;
--  4. bateau, canon, ciel : budgets, canon sur la proue pointe vers la piste (-Z), nuages hors de la vue camera ;
--  5. camera du zoo (HubCamera.frameZoo + ZooDeck.frame) sur les vraies boites du plan : vue degagee, enclos a l'ecran ;
--  6. sequence de depart (LaunchSeq) : etats, une seule demande au serveur, annulation, poses.
-- RENDU JAMAIS VU : ces tests verifient des tables et des boites calculees (mocks), pas l'image reelle dans Studio.
local process = require("@lune/process")
local ZooDeck = require("../src/ReplicatedStorage/WildRush/ZooDeck")
local Hub = require("../src/ReplicatedStorage/WildRush/Hub")
local HubScene = require("../src/ReplicatedStorage/WildRush/HubScene")
local HubCamera = require("../src/ReplicatedStorage/WildRush/HubCamera")
local CameraRig = require("../src/ReplicatedStorage/WildRush/CameraRig")
local LaunchSeq = require("../src/ReplicatedStorage/WildRush/LaunchSeq")
local fs = require("@lune/fs")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- boite AABB d'une spec (rotation Y de 45 degres et cylindres orientes : enveloppe prudente)
local function boxOf(sp, ox, oy, oz)
	local sx, sy, sz = sp.S[1], sp.S[2], sp.S[3]
	if sp.Dir then
		local r = math.max(sy, sz) / 2
		local d = sp.Dir
		local hx = math.abs(d[1]) * sx / 2 + r
		local hy = math.abs(d[2]) * sx / 2 + r
		local hz = math.abs(d[3]) * sx / 2 + r
		sx, sy, sz = 2 * hx, 2 * hy, 2 * hz
	elseif sp.Ry then
		local m = math.max(sx, sz) * 1.42
		sx, sz = m, m
	end
	local x, y, z = (ox or 0) + sp.P[1], (oy or 0) + sp.P[2], (oz or 0) + sp.P[3]
	return { x - sx / 2, y - sy / 2, z - sz / 2, x + sx / 2, y + sy / 2, z + sz / 2 }
end

-- 1. GRILLE ----------------------------------------------------------------------------------------------------------------
do
	check("24 parcelles = Hub.MaxPens", ZooDeck.MaxPens == 24 and Hub.MaxPens == 24)
	check(
		"rangees : 2 au minimum, 8 au maximum",
		ZooDeck.rows(0) == 2 and ZooDeck.rows(1) == 2 and ZooDeck.rows(7) == 3 and ZooDeck.rows(99) == 8
	)
	check(
		"parcelles = rangees completes",
		ZooDeck.slots(1) == 6 and ZooDeck.slots(21) == 21 and ZooDeck.slots(22) == 24
	)
	check("rangees : NaN tolere", ZooDeck.rows(0 / 0) == 2)
	local seen, distinct, onDeck, noOverlap = {}, true, true, true
	local d = ZooDeck.deck(8)
	local centers = {}
	for i = 1, ZooDeck.MaxPens do
		local x, z = ZooDeck.penCenter(i)
		local key = x .. "," .. z
		distinct = distinct and not seen[key]
		seen[key] = true
		local H = ZooDeck.PenHalf
		onDeck = onDeck and x - H > -d.HalfX + 1 and x + H < d.HalfX - 1 and z - H > d.ZFront and z + H < d.ZBack - 12
		for _, c in ipairs(centers) do
			if math.abs(c[1] - x) < ZooDeck.PenSize + 1 and math.abs(c[2] - z) < ZooDeck.PenSize + 1 then
				noOverlap = false
			end
		end
		table.insert(centers, { x, z })
	end
	check("parcelles distinctes", distinct)
	check("parcelles sur le pont (rambardes et maison de poupe exclues)", onDeck)
	check("parcelles sans chevauchement (allee >= 1 stud)", noOverlap)
	local d2 = ZooDeck.deck(2)
	check("pont : s'allonge avec les rangees", d.Length > d2.Length and d.ZFront == d2.ZFront)
	check("pont : borne a 8 rangees", ZooDeck.deck(50).Length == d.Length)
	local f = ZooDeck.frame(1)
	-- T8 (enclos grands) : grille a l'echelle DeckScale (avant : cz == 8,5 et (8 x 17 - 2) x DepthFill, echelle 1)
	local K = ZooDeck.DeckScale
	check(
		"cadrage : 6 parcelles d'un nouveau joueur, centre entre les 2 rangees",
		f.rows == 2 and math.abs(f.cz - ZooDeck.RowPitch / 2) < 1e-9 and math.abs(f.cz - 8.5 * K) < 1e-9
	)
	check(
		"cadrage : span = profondeur des parcelles x DepthFill",
		math.abs(ZooDeck.frame(24).span - (8 * 17 - 2) * K * ZooDeck.DepthFill) < 1e-9
	)
end

-- 2. ENCLOS ----------------------------------------------------------------------------------------------------------------
local function names(list)
	local out = {}
	for _, sp in ipairs(list) do
		out[sp.N] = (out[sp.N] or 0) + 1
	end
	return out
end
do
	local maxParts = 0
	local prev = 0
	local monotone = true
	for lv = 1, 9 do
		local list, meta = ZooDeck.penPlan({ Zone = "Savanna", Species = "Buffalo", Captured = true, Level = lv })
		maxParts = math.max(maxParts, #list)
		monotone = monotone and #list >= prev
		prev = #list
		check(
			"niveau " .. lv .. " : enclos d'animal, etiquette Niv. " .. lv,
			meta.Kind == "animal" and meta.Label == "Niv. " .. lv -- volet ecritures : « Niv. » partout
		)
	end
	check(
		"budget : enclos le plus riche <= " .. ZooDeck.PenBudget .. " pieces (" .. maxParts .. ")",
		maxParts <= ZooDeck.PenBudget
	)
	check("niveaux : le decor ne fait que s'enrichir", monotone)
	local n1 = names((ZooDeck.penPlan({ Zone = "Jungle", Species = "Tiger", Captured = true, Level = 1 })))
	local n4 = names((ZooDeck.penPlan({ Zone = "Jungle", Species = "Tiger", Captured = true, Level = 4 })))
	local n7 = names((ZooDeck.penPlan({ Zone = "Jungle", Species = "Tiger", Captured = true, Level = 7 })))
	local n9 = names((ZooDeck.penPlan({ Zone = "Jungle", Species = "Tiger", Captured = true, Level = 9 })))
	check(
		"Lv1 : sol, cloture (4 lisses + 4 poteaux), 1 arbre, panneau, pas d'abri",
		n1.Ground == 1 and n1.Rail == 4 and n1.Post == 4 and n1.Trunk == 1 and n1.Sign == 1 and not n1.ShelterWall
	)
	check(
		"Lv4 : abri a toit sombre, cloture a deux lisses, mare, 2 arbres",
		n4.ShelterWall == 1 and (n4.ShelterRoof or 0) >= 2 and n4.Rail == 8 and n4.Water == 1 and n4.Trunk == 2
	)
	check(
		"Lv7 : decors (foin, rocher, buisson) et chapeaux dores",
		n7.Hay == 1 and n7.Rock == 1 and n7.Bush == 1 and n7.Cap == 4
	)
	check("Lv9 : fanion", n9.Flag == 1 and not n7.Flag)
	local lock, lockMeta = ZooDeck.penPlan({ Zone = "Jungle", Species = "Tiger", Captured = false, Level = 0 })
	local free, freeMeta = ZooDeck.penPlan(nil)
	check(
		"espece non capturee : parcelle « ??? » sans decor",
		lockMeta.Kind == "locked" and lockMeta.Label == "???" and not names(lock).Trunk
	)
	check(
		"parcelle libre : panneau LIBRE discret",
		freeMeta.Kind == "free" and freeMeta.Label == "LIBRE" and #free <= 12
	)
	check("zone vide (Empty) : parcelle libre", ZooDeck.kindOf({ Zone = "Arctic", Empty = true }) == "free")
	check(
		"niveau hors bornes ramene a 1..9",
		ZooDeck.levelOf({ Species = "X", Captured = true, Level = 42 }) == 9
			and ZooDeck.levelOf({ Species = "X", Captured = true, Level = 0 / 0 }) == 1
	)
	-- tout le decor de l'enclos reste a l'interieur de la parcelle, sauf le panneau (devant la cloture avant, dans l'allee)
	local inside = true
	for lv = 1, 9 do
		for _, sp in ipairs((ZooDeck.penPlan({ Zone = "Polar", Species = "Seal", Captured = true, Level = lv }))) do
			if sp.N ~= "SignPost" and sp.N ~= "Sign" then
				local b = boxOf(sp)
				local lim = ZooDeck.PenHalf + 0.75
				inside = inside and b[1] >= -lim and b[4] <= lim and b[3] >= -lim and b[6] <= lim
			end
		end
	end
	check("decor de l'enclos dans la parcelle", inside)
	local sign = nil
	for _, sp in ipairs((ZooDeck.penPlan(nil))) do
		if sp.N == "Sign" then
			sign = sp
		end
	end
	check(
		"panneau dans l'allee devant l'enclos (cote camera, +Z), pas sur la parcelle voisine",
		sign and sign.P[3] > ZooDeck.PenHalf and sign.P[3] < ZooDeck.RowPitch - ZooDeck.PenHalf - 0.1 + ZooDeck.PenHalf
	)
	-- chaque zone a son sol
	local grounds = {}
	for zone in pairs(ZooDeck.ZoneStyle) do
		local list = ZooDeck.penPlan({ Zone = zone, Species = "A", Captured = true, Level = 1 })
		grounds[table.concat(list[1].C, ",")] = true
	end
	local count = 0
	for _ in pairs(grounds) do
		count += 1
	end
	check("sol different par zone (" .. count .. " couleurs)", count >= 6)
end

-- 3. PROMENADE BORNEE ------------------------------------------------------------------------------------------------------
do
	local allIn, bodyIn, outOfShelter, moved = true, true, true, false
	for _, lv in ipairs({ 1, 3, 4, 6, 9 }) do
		for _, half in ipairs({ 0, 1.5, 3, 4.5 }) do
			local rect = ZooDeck.wanderRect(lv, half)
			for seed = 1, 6 do
				local x0, z0 = HubScene.wanderIn(0, seed, rect)
				for t = 0, 200, 0.37 do
					local dx, dz, heading = HubScene.wanderIn(t, seed, rect)
					allIn = allIn
						and math.abs(dx - rect.cx) <= rect.hx + 1e-9
						and math.abs(dz - rect.cz) <= rect.hz + 1e-9
						and heading == heading
					-- corps de l'animal (cercle de rayon half, l'animal tourne) a au moins FenceMargin des clotures
					local lim = ZooDeck.PenHalf - ZooDeck.FenceMargin + 1e-9
					bodyIn = bodyIn and math.abs(dx) + half <= lim and math.abs(dz) + half <= lim
					if lv >= 4 then
						-- mur avant de l'abri a -5,2 k + 1,8 (k = cote / 15 ; avant T8 : -3,4 et limite -3,2) : meme marge 0,2
						local k = ZooDeck.PenSize / ZooDeck.BasePenSize
						outOfShelter = outOfShelter and dz - half >= -5.2 * k + 2.0 - 1e-9
					end
					moved = moved or math.abs(dx - x0) > 0.5 or math.abs(dz - z0) > 0.5
				end
			end
		end
	end
	check("promenade : centre toujours dans le rectangle", allIn)
	check("promenade : le corps ne traverse jamais une cloture (marge 0,5)", bodyIn)
	check("promenade : jamais dans l'abri (niveau 4+)", outOfShelter)
	check("promenade : les animaux bougent", moved)
	local huge = ZooDeck.wanderRect(9, 50)
	check(
		"animal trop grand : rectangle nul (immobile au centre), pas de valeur negative",
		huge.hx == 0 and huge.hz == 0
	)
	local dx, dz = HubScene.wanderIn(0 / 0, nil, nil)
	check("wanderIn : entrees invalides sans NaN", dx == dx and dz == dz)
end

-- 4. BATEAU, CANON, CIEL ---------------------------------------------------------------------------------------------------
do
	for rows = 2, 8 do
		local boat, d = ZooDeck.boatPlan(rows, 7)
		check(
			string.format("bateau %d rangees : %d pieces <= %d", rows, #boat, ZooDeck.BoatBudget),
			#boat <= ZooDeck.BoatBudget
		)
		local sky = ZooDeck.skyPlan(rows, 400)
		check(
			string.format("ciel %d rangees : %d pieces <= %d", rows, #sky, ZooDeck.SkyBudget),
			#sky <= ZooDeck.SkyBudget
		)
		local n = names(boat)
		check(
			"bateau : pont clair, coque, proue, rambardes, maison a toit sombre, dirigeables",
			n.Deck == 1
				and n.HullBand == 1
				and (n.ProwDeck or 0) == 2
				and n.RailWall == 2
				and (n.HouseRoof or 0) >= 3
				and (n.BlimpBody or 0) >= 2
		)
		check("bateau : dirigeables des deux cotes", n.BlimpBody % 2 == 0 and (n.Blade or 0) == 2 * n.BlimpBody)
		local collide = 0
		for _, sp in ipairs(boat) do
			if sp.Collide then
				collide += 1
			end
		end
		check("bateau : seuls le pont et la proue sont solides", collide == 3)
		local _ = d
	end
	local flags1 = names((ZooDeck.boatPlan(2, 1))).Flag
	local flags3 = names((ZooDeck.boatPlan(2, 3))).Flag
	check(
		"fanions : un par zone ouverte (borne a 5)",
		flags1 == 1 and flags3 == 3 and names((ZooDeck.boatPlan(2, 99))).Flag == 5
	)
	local cannon, info = ZooDeck.cannonPlan(3)
	local d = ZooDeck.deck(3)
	check("canon : <= " .. ZooDeck.CannonBudget .. " pieces", #cannon <= ZooDeck.CannonBudget)
	check(
		"canon : pose sur la pointe de la proue (devant les enclos, sur le pont de proue)",
		info.Pivot[3] < d.ZFront and info.Pivot[3] > d.ProwTip
	)
	check("canon : tube vers la piste (-Z) et vers le haut", info.Dir[3] < -0.8 and info.Dir[2] > 0.3)
	local len = math.sqrt(info.Dir[1] ^ 2 + info.Dir[2] ^ 2 + info.Dir[3] ^ 2)
	check("canon : axe unitaire", math.abs(len - 1) < 1e-9)
	local cn = names(cannon)
	check(
		"canon : tube, bouche, culasse, meche, roues (pieces animees nommees)",
		cn.Barrel == 1 and cn.Muzzle == 1 and cn.Breech == 1 and cn.Fuse == 1 and cn.Wheel == 2
	)
	-- nuages : jamais au-dessus du pont pres de l'axe de la camera (camera du zoo au-dessus du cote +Z)
	local skyOk = true
	for _, sp in ipairs(ZooDeck.skyPlan(8, 123)) do
		if sp.P[2] > 0 and math.abs(sp.P[1]) < 60 then
			skyOk = false
		end
	end
	check("ciel : aucun nuage au-dessus du pont dans l'axe de la camera", skyOk)
	local a, b = ZooDeck.skyPlan(4, 9), ZooDeck.skyPlan(4, 9)
	check("ciel : deterministe par graine", a[1].P[1] == b[1].P[1] and a[#a].P[3] == b[#b].P[3])
	check(
		"budget total au maximum (24 parcelles) : " .. ZooDeck.partBudget(24) .. " pieces <= 1200",
		ZooDeck.partBudget(24) <= 1200
	)
end

-- 5. CAMERA DU ZOO SUR LES VRAIES BOITES DU PLAN -------------------------------------------------------------------------
local ORIGIN = { x = 400, y = HubScene.HubHeight, z = HubScene.HubOffsetZ }
local deckY = ORIGIN.y + 4
local function sceneBoxes(n, level)
	local rows = ZooDeck.rows(n)
	local boxes = {}
	for _, sp in ipairs((ZooDeck.boatPlan(rows, 3))) do
		table.insert(boxes, boxOf(sp, ORIGIN.x, deckY, ORIGIN.z))
	end
	for _, sp in ipairs((ZooDeck.cannonPlan(rows))) do
		table.insert(boxes, boxOf(sp, ORIGIN.x, deckY, ORIGIN.z))
	end
	for _, sp in ipairs(ZooDeck.skyPlan(rows, 407)) do
		table.insert(boxes, boxOf(sp, ORIGIN.x, deckY, ORIGIN.z))
	end
	local pens = {}
	for i = 1, ZooDeck.slots(n) do
		local x, z = ZooDeck.penCenter(i)
		local entry = i <= n and { Zone = "Savanna", Species = "Buffalo", Captured = true, Level = level } or nil
		for _, sp in ipairs((ZooDeck.penPlan(entry))) do
			table.insert(boxes, boxOf(sp, ORIGIN.x + x, deckY, ORIGIN.z + z))
		end
		table.insert(pens, { x = ORIGIN.x + x, y = deckY + 1, z = ORIGIN.z + z })
	end
	return boxes, pens
end
for _, case in ipairs({
	{ 1, 9, 390, 844, 6 },
	{ 6, 4, 1280, 720, 6 },
	{ 12, 7, 1920, 1080, 12 },
	{ 12, 7, 390, 844, 12 },
	{ 21, 9, 1366, 768, 21 },
	{ 24, 9, 390, 844, 24 },
	{ 24, 9, 1920, 1080, 20 },
}) do
	local n, level, w, h, minSeen = case[1], case[2], case[3], case[4], case[5]
	local boxes, pens = sceneBoxes(n, level)
	local f = ZooDeck.frame(n)
	local center = { x = ORIGIN.x + f.cx, y = deckY + f.cy, z = ORIGIN.z + f.cz }
	local pose = HubCamera.frameZoo(center, f.span, boxes, w, h)
	local rel = { pose.Position.x - pose.Look.x, pose.Position.y - pose.Look.y, pose.Position.z - pose.Look.z }
	local elev = math.deg(math.atan2(rel[2], math.sqrt(rel[1] ^ 2 + rel[3] ^ 2)))
	local tag = string.format("zoo %d enclos Lv%d %dx%d", n, level, w, h)
	-- angle du bateau (IMPL-ANGLE-BATEAU) : avant ~45 degres [40, 62] ; maintenant trois-quarts a elevation moderee
	-- (HubCamera.Profile : paysage 30-35, portrait 40-45 ; +8 au plus si une piece bouche la vue) : [28, 53]
	check(tag .. string.format(" : camera de trois-quarts (%.0f dans [28, 53])", elev), elev >= 27.9 and elev <= 53.1)
	check(tag .. " : vue degagee ou au plus 2 pieces rendues translucides", pose.Clear == true or #pose.Blockers <= 2)
	if not (pose.Clear == true or #pose.Blockers <= 2) then
		for _, i in ipairs(pose.Blockers) do
			local b = boxes[i]
			print(
				"  bloque :",
				i,
				b[1] - ORIGIN.x,
				b[2] - deckY,
				b[3] - ORIGIN.z,
				b[4] - ORIGIN.x,
				b[5] - deckY,
				b[6] - ORIGIN.z
			)
		end
	end
	check(
		-- T8 : borne haute = HubCamera.ZooMaxDistance (320, pont x1,4 ; avant 220)
		tag .. string.format(" : recul %.0f dans [60, %d]", pose.Distance, HubCamera.ZooMaxDistance),
		pose.Distance >= 60 and pose.Distance <= HubCamera.ZooMaxDistance
	)
	local seen = 0
	for _, p in ipairs(pens) do
		local sx, sy = CameraRig.project(pose, w / h, p)
		if sx and sx > 0.02 and sx < 0.98 and sy > 0.02 and sy < 0.98 then
			seen += 1
		end
	end
	check(tag .. string.format(" : %d parcelles a l'ecran (>= %d)", seen, minSeen), seen >= minSeen)
end

-- 6. SEQUENCE DE DEPART ---------------------------------------------------------------------------------------------------
do
	check("sequence : ~2,5 s", math.abs(LaunchSeq.Total - 2.5) < 1e-9)
	check(
		"sequence : approche, chargement, meche, tir, vol dans l'ordre",
		LaunchSeq.phaseAt(0.1) == "approach"
			and LaunchSeq.phaseAt(0.8) == "load"
			and LaunchSeq.phaseAt(1.3) == "fuse"
			and LaunchSeq.phaseAt(1.6) == "fire"
			and LaunchSeq.phaseAt(2.0) == "flight"
			and LaunchSeq.phaseAt(99) == "flight"
	)
	check(
		"sequence : demande au serveur apres le tir, avant la fin",
		LaunchSeq.RequestAt > LaunchSeq.FireAt and LaunchSeq.RequestAt < LaunchSeq.Total
	)
	-- deroule nominal : une seule demande, un seul tir, quelle que soit la cadence d'images
	for _, dt in ipairs({ 1 / 60, 1 / 20, 0.5, 3 }) do
		local st = LaunchSeq.new()
		check("depart : demarre", LaunchSeq.start(st) and LaunchSeq.active(st))
		check("double clic : refuse pendant la sequence", LaunchSeq.start(st) == false)
		local count = { fire = 0, request = 0, cover = 0, abort = 0 }
		local order = {}
		local guard = 0
		while LaunchSeq.active(st) and st.T < LaunchSeq.Total + 0.5 and guard < 10000 do
			guard += 1
			for _, ev in ipairs(LaunchSeq.step(st, dt)) do
				count[ev] += 1
				table.insert(order, ev)
			end
		end
		local tag = string.format("pas %.3f : ", dt)
		check(tag .. "un seul tir, une seule demande", count.fire == 1 and count.request == 1 and count.abort == 0)
		check(tag .. "tir avant la demande", order[1] == "fire")
		check(tag .. "en attente du serveur apres la sequence", st.Status == "waiting")
		check(
			tag .. "RunStarted termine la sequence",
			LaunchSeq.serverStarted(st) and st.Status == "done" and not LaunchSeq.active(st)
		)
		check(tag .. "RunStarted hors sequence : ignore", LaunchSeq.serverStarted(st) == false)
	end
	-- serveur muet : annulation (retour au zoo) apres WaitTimeout
	local st = LaunchSeq.new()
	LaunchSeq.start(st)
	local aborted = false
	for _ = 1, 2000 do
		for _, ev in ipairs(LaunchSeq.step(st, 0.05)) do
			aborted = aborted or ev == "abort"
		end
		if not LaunchSeq.active(st) then
			break
		end
	end
	check("serveur muet : annulation apres " .. LaunchSeq.WaitTimeout .. " s", aborted and st.Status == "aborted")
	check("apres annulation : on peut relancer", LaunchSeq.start(st))
	check("cancel : arrete la sequence", LaunchSeq.cancel(st) and not LaunchSeq.active(st))
	check("step hors sequence : aucun evenement", #LaunchSeq.step(st, 1) == 0)
	check("step : dt invalide tolere", #LaunchSeq.step(LaunchSeq.new(), 0 / 0) == 0)

	-- poses : canon de la proue d'un bateau a 3 rangees
	local _, info = ZooDeck.cannonPlan(3)
	local function w(t3)
		return { x = ORIGIN.x + t3[1], y = deckY + t3[2], z = ORIGIN.z + t3[3] }
	end
	local c =
		{ Pivot = w(info.Pivot), Dir = { x = info.Dir[1], y = info.Dir[2], z = info.Dir[3] }, Muzzle = w(info.Muzzle) }
	local from = {
		Position = { x = ORIGIN.x, y = deckY + 120, z = ORIGIN.z + 150 },
		Look = { x = ORIGIN.x, y = deckY, z = ORIGIN.z + 20 },
	}
	local p0 = LaunchSeq.cameraPose(0, c, from)
	check(
		"camera : part de la vue du zoo",
		math.abs(p0.Position.y - from.Position.y) < 1e-6 and math.abs(p0.Position.z - from.Position.z) < 1e-6
	)
	local pb = LaunchSeq.cameraPose(LaunchSeq.Starts.load + 0.1, c, from)
	check(
		"camera : derriere le canon (+Z) et au-dessus",
		pb.Position.z > c.Pivot.z + 10 and pb.Position.y > c.Pivot.y + 5
	)
	check("camera : regarde dans l'axe du tir (vers -Z)", pb.Look.z < c.Pivot.z - 10)
	-- rien du bateau entre la camera derriere le canon et la bouche du canon (hors canon lui-meme)
	local boxes = {}
	for _, sp in ipairs((ZooDeck.boatPlan(3, 3))) do
		table.insert(boxes, boxOf(sp, ORIGIN.x, deckY, ORIGIN.z))
	end
	for i = 1, 9 do
		local x, z = ZooDeck.penCenter(i)
		for _, sp in ipairs((ZooDeck.penPlan({ Zone = "Savanna", Species = "Buffalo", Captured = true, Level = 9 }))) do
			table.insert(boxes, boxOf(sp, ORIGIN.x + x, deckY, ORIGIN.z + z))
		end
	end
	check(
		"camera du depart : le canon est visible (aucune piece entre camera et bouche)",
		#HubCamera.blockers(c.Muzzle, pb.Position, boxes, 0.2) == 0
	)
	check("cavalier : a cote du canon pendant l'approche", LaunchSeq.riderPos(0.2, c) ~= nil)
	local mid = LaunchSeq.riderPos(LaunchSeq.Starts.load + 0.25, c)
	check("cavalier : saute (arc au-dessus du pont) pendant le chargement", mid ~= nil and mid.y > c.Pivot.y)
	check(
		"cavalier : cache dans le tube (meche, tir)",
		LaunchSeq.riderPos(LaunchSeq.Starts.fuse + 0.1, c) == nil
			and LaunchSeq.riderPos(LaunchSeq.FireAt + 0.1, c) == nil
	)
	local f1 = LaunchSeq.riderPos(LaunchSeq.Starts.flight + 0.1, c)
	local f2 = LaunchSeq.riderPos(LaunchSeq.Starts.flight + 0.4, c)
	check("vol : le cavalier file vers la plaine (-Z) et monte", f1 and f2 and f2.z < f1.z - 10 and f2.y > c.Muzzle.y)
	check(
		"recul : nul avant le tir, pic au tir, revenu apres",
		LaunchSeq.recoil(1.0) == 0
			and LaunchSeq.recoil(LaunchSeq.FireAt + 0.05) > 1
			and LaunchSeq.recoil(LaunchSeq.Total) == 0
	)
	check(
		"etincelles : seulement pendant la meche",
		LaunchSeq.sparks(LaunchSeq.Starts.fuse + 0.1) and not LaunchSeq.sparks(0.1) and not LaunchSeq.sparks(2.2)
	)
	local s0, s1 = LaunchSeq.shake(1.0), LaunchSeq.shake(LaunchSeq.FireAt + 0.05)
	check("secousse : seulement au tir", s0.x == 0 and s0.y == 0 and (math.abs(s1.x) + math.abs(s1.y)) > 0)
	local bad = LaunchSeq.cameraPose(0 / 0, c, nil)
	check("pose : entrees invalides sans NaN", bad.Position.x == bad.Position.x and bad.Look.z == bad.Look.z)
end

-- 7. [HubDiag] COMPLETE + BRANCHEMENTS ------------------------------------------------------------------------------------
do
	local src = fs.readFile("src/StarterPlayer/StarterPlayerScripts/RenderDiag.lua")
	check(
		"RenderDiag : parcelles, libres, longueur du pont, budget, canon de depart",
		src:find('GetAttribute("PenSlots")', 1, true) ~= nil
			and src:find('GetAttribute("PartBudget")', 1, true) ~= nil
			and src:find('FindFirstChild("LaunchCannon")', 1, true) ~= nil
	)
	local boat = fs.readFile("src/ServerScriptService/Services/BoatFactory.lua")
	for _, attr in ipairs({ "PenSlots", "FreePens", "DeckLength", "PartCount", "PartBudget", "PenSize" }) do
		check("BoatFactory : attribut " .. attr, boat:find('SetAttribute("' .. attr .. '"', 1, true) ~= nil)
	end
	local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
	check(
		"client : JOUER passe par le canon au zoo (launchRun)",
		client:find("hubState.launchRun(nil)", 1, true) ~= nil
	)
	check(
		"client : le depart reste demande par le remote Run",
		client:find("RunRemote:FireServer(mode)", 1, true) ~= nil
	)
	check("client : RunStarted termine l'animation", client:find("hubState.launch.onRunStarted", 1, true) ~= nil)
	local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	check("serveur : cadrage du zoo par ZooDeck.frame", server:find("ZooDeck.frame(n)", 1, true) ~= nil)
	-- retours 2 zoo : le serveur donne toutes les variantes possedees (profil serveur, aucun remote en plus)
	check(
		"serveur : variantes de chaque enclos via Variants.herdOrder",
		server:find("entry.VariantIds = Variants.herdOrder(owned, entry.Species)", 1, true) ~= nil
	)
	local zoo = fs.readFile("src/StarterPlayer/StarterPlayerScripts/HubZoo.lua")
	-- retour v95 R9 : promenade dans le rectangle (wanderIn) via le pas a cap lisse wanderStep
	local hubScene = fs.readFile("src/ReplicatedStorage/WildRush/HubScene.lua")
	check(
		"HubZoo : promenade dans le rectangle (wanderStep -> wanderIn)",
		zoo:find("HubScene.wanderStep(", 1, true) ~= nil
			and hubScene:find("HubScene.wanderIn(t, seed, r)", 1, true) ~= nil
	)
end

print(string.format("zoodeck : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
