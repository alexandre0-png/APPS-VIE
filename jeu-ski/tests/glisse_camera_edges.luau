-- Caméra de glisse (lot 2) : cas limites QA. Complète tests/glisse_camera.luau.
--   A. GlisseCameraMath (pur) : dt nul / négatif / énorme, état partiel, cap à ±π, marche arrière, chute, téléportation,
--      relief discontinu, occlusion, fondu, orbite, mode confort, croissance de l'état.
--   B. CameraSystem RÉEL (src/) chargé sur un Workspace factice (rayons, sphère, caméra) : liste d'obstacles fins,
--      filtre, fondu d'entrée, toit au-dessus de la caméra, téléportation.
-- Tout est SIMULÉ sous Lune : rien ici ne remplace un essai dans Studio.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local H = require("./lib/harness")
local FB = require("../tools/lib/feel_bench")
local CB = require("../tools/lib/camera_bench")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Terrain = require("./lib/Terrain")
local V = Terrain.V

local process = require("@lune/process")
local CameraMath = require("../src/ReplicatedStorage/Modules/Glisse/GlisseCameraMath")

local C = Config.camera
local DT = 1 / 60
local OUT = { "yaw", "pitch", "distance", "height", "fov", "roll", "shakeX", "shakeY", "focusLift" }

local function state(over: any?): any
	local s = { speed = 50, vel = V.new(0, 0, -50), pos = V.new(0, 0, 0), yaw = 0, yawRate = 0, grounded = true, crashed = false, airTime = 0, bank = 0, bumpOffset = 0 }
	for k, v in over or {} do
		s[k] = v
	end
	return s
end

local function isFinite(x: any): boolean
	return type(x) == "number" and x == x and math.abs(x) ~= math.huge
end

local function assertFinite(o: any, what: string)
	for _, k in OUT do
		H.ok(isFinite(o[k]), ("%s : %s non fini (%s)"):format(what, k, tostring(o[k])))
	end
end

local function wrap(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end

local function run(cam: any, s: any, reduced: boolean, frames: number): any
	local o
	for _ = 1, frames do
		o = CameraMath.update(cam, Config, s, reduced, DT)
	end
	return o
end

-- A. Calcul pur =========================================================================================================

H.test("dt : nul, négatif, NaN, infini -> sorties finies ; dt nul ne déplace rien", function()
	for _, dt in { 0, -1, 0 / 0, math.huge, -math.huge, 1e-12, 1e9 } do
		local cam = CameraMath.new()
		assertFinite(CameraMath.update(cam, Config, state({ yawRate = 2, bank = 0.4 }), false, dt), "première image dt=" .. tostring(dt))
		for _ = 1, 30 do
			assertFinite(CameraMath.update(cam, Config, state({ yaw = 2, yawRate = 2, bank = 0.4 }), false, dt), "dt=" .. tostring(dt))
		end
	end
	local cam = CameraMath.new()
	run(cam, state(), false, 60)
	local before = table.clone(cam)
	local s = state({ yaw = 1.5, speed = 100, vel = V.new(-100, 0, 0), bank = 0.5, yawRate = 2, grounded = false, airTime = 1 })
	for _ = 1, 20 do
		CameraMath.update(cam, Config, s, false, 0)
	end
	for _, k in { "yaw", "yawVel", "look", "distance", "fov", "roll", "height", "pitch", "focusY", "shakeT", "orbitIdle" } do
		H.ok(math.abs(cam[k] - before[k]) < 1e-12, k .. " a bougé avec dt = 0")
	end
end)

H.test("dt énorme (gel de 5 s) : borné à 0,1 s, aucun dépassement du cap ni de la distance", function()
	for _, reduced in { false, true } do
		local cam = CameraMath.new()
		run(cam, state(), reduced, 30)
		local s = state({ yaw = math.rad(120), speed = 120, vel = V.new(-math.sin(math.rad(120)) * 120, 0, -math.cos(math.rad(120)) * 120) })
		local prev = cam.yaw
		for _ = 1, 100 do
			local o = CameraMath.update(cam, Config, s, reduced, 5)
			assertFinite(o, "gel")
			H.ok(cam.yaw <= math.rad(120) + 1e-3 and cam.yaw >= prev - 1e-9, "cap dépassé ou reparti en arrière après un gel")
			H.ok(o.distance <= C.maxDistance + 1e-6, "distance au-delà du plafond")
			prev = cam.yaw
		end
		H.ok(math.abs(cam.yaw - math.rad(120)) < math.rad(1), "cap non rejoint")
	end
end)

H.test("état partiel : table vide, champs absents ou de mauvais type -> sorties finies, placement fini", function()
	local partials: { any } = {
		{},
		{ speed = 40 },
		{ yaw = 1 },
		{ vel = V.new(0, 0, -30) },
		{ speed = "vite", yaw = "nord", vel = {}, pos = {}, grounded = "oui", crashed = 1, airTime = {}, bank = true, bumpOffset = "x", yawRate = {} },
		{ speed = -50, vel = V.new(0 / 0, 0, math.huge), pos = V.new(0, math.huge, 0), yaw = -math.huge },
		{ speed = 1e300, vel = V.new(1e300, 0, 1e300), pos = V.new(0, 1e300, 0), yaw = 1e300, yawRate = 1e300, bank = 1e300, bumpOffset = 1e300, airTime = 1e300, grounded = false },
	}
	for i, s in partials do
		for _, reduced in { false, true } do
			local cam = CameraMath.new()
			for _ = 1, 20 do
				local o = CameraMath.update(cam, Config, s, reduced, DT)
				assertFinite(o, "état partiel n°" .. i)
				local px, py, pz, tx, ty, tz = CameraMath.place(cam, Config, o, 0, 1.5, 0, nil, function()
					return 0
				end, reduced, DT)
				H.ok(isFinite(px) and isFinite(py) and isFinite(pz) and isFinite(tx) and isFinite(ty) and isFinite(tz), "placement non fini, état n°" .. i)
			end
		end
	end
	-- état sain, puis partiel, puis sain : la caméra repart sans valeur parasite
	local cam = CameraMath.new()
	run(cam, state(), false, 30)
	run(cam, {}, false, 30)
	assertFinite(run(cam, state(), false, 30), "retour à un état sain")
end)

H.test("vitesse nulle : aucune division par zéro, cap = orientation du skieur, pas d'anticipation ni de vibration", function()
	local cam = CameraMath.new()
	local o = run(cam, state({ speed = 0, vel = V.new(0, 0, 0), yaw = 1, yawRate = 2.6 }), false, 400)
	assertFinite(o, "arrêt")
	H.ok(math.abs(wrap(o.yaw - 1)) < math.rad(1), "cap différent de l'orientation à l'arrêt")
	H.ok(math.abs(cam.look) < 1e-9 and o.shakeX == 0 and o.shakeY == 0, "anticipation ou vibration à l'arrêt")
	H.ok(math.abs(o.distance - C.baseDistance) < 1e-3 and math.abs(o.fov - C.baseFov) < 1e-3, "recul / FOV à l'arrêt")
end)

H.test("cap : rotation continue à travers ±π sans tour complet ni saut (sens direct et inverse, 2 modes)", function()
	for _, reduced in { false, true } do
		local p = CameraMath.params(Config, reduced)
		for _, rate in { 1.2, -1.2 } do
			local cam = CameraMath.new()
			local yaw = 0
			local prev: number? = nil
			local maxStep, maxLag = 0, 0
			for i = 1, 1800 do -- 30 s : plus de 5 tours
				yaw = wrap(yaw + rate * DT)
				local s = state({ yaw = yaw, yawRate = rate, vel = V.new(-math.sin(yaw) * 50, 0, -math.cos(yaw) * 50) })
				local o = CameraMath.update(cam, Config, s, reduced, DT)
				H.ok(o.yaw >= -math.pi - 1e-9 and o.yaw <= math.pi + 1e-9, "cap hors de [-π, π]")
				if prev then
					maxStep = math.max(maxStep, math.abs(wrap(o.yaw - prev)))
				end
				prev = o.yaw
				if i > 120 then
					maxLag = math.max(maxLag, math.abs(wrap(o.yaw - yaw)))
				end
			end
			H.ok(maxStep / DT <= p.yawMaxSpeed + 1e-6, ("pas de cap %.2f rad/s au passage de ±π"):format(maxStep / DT))
			H.ok(maxLag < math.rad(45), ("écart au cap %.0f° (tour complet au passage de ±π ?)"):format(math.deg(maxLag)))
		end
	end
	-- saut de cible exactement de π puis de -π : pas de NaN, vitesse bornée
	local cam = CameraMath.new()
	run(cam, state({ yaw = math.pi, vel = V.new(0, 0, 50) }), false, 240)
	local prev = cam.yaw
	for i = 1, 240 do
		local o = CameraMath.update(cam, Config, state({ yaw = if i % 2 == 0 then math.pi else -math.pi, vel = V.new(0, 0, 50) }), false, DT)
		assertFinite(o, "cible à ±π")
		H.ok(math.abs(wrap(cam.yaw - prev)) < 1e-6, "le cap bouge alors que π et -π sont le même angle")
		prev = cam.yaw
	end
end)

-- Marche arrière (vitesse opposée à l'orientation : recul sur une contre-pente, glissade après un arrêt en travers) :
-- la cible vaut sYaw + wrap(velYaw - sYaw) × t ; quand l'écart vaut ±π, son signe dépend d'un bruit infime et la cible
-- saute de 2π × t (jusqu'à 180° à mi-mélange). Le ressort borne la vitesse, mais la caméra peut osciller.
local function backward(speed: number, noise: number, period: number, frames: number): (number, number)
	local cam = CameraMath.new()
	run(cam, state({ speed = 0, vel = V.new(0, 0, 0) }), false, 30)
	local prev, travel, reversals, lastSign = cam.yaw, 0, 0, 0
	for i = 1, frames do
		local vx = if (i // period) % 2 == 0 then noise else -noise
		local o = CameraMath.update(cam, Config, state({ speed = speed, vel = V.new(vx, 0, speed) }), false, DT)
		local d = wrap(o.yaw - prev)
		travel += math.abs(d)
		local sg = if d > 1e-5 then 1 elseif d < -1e-5 then -1 else 0
		if sg ~= 0 and lastSign ~= 0 and sg ~= lastSign then
			reversals += 1
		end
		if sg ~= 0 then
			lastSign = sg
		end
		prev = o.yaw
	end
	return travel, reversals
end

H.test("marche arrière entre 2 et 25 studs/s : la cible de cap saute d'un côté à l'autre", function()
	-- 13,5 studs/s en arrière, vitesse latérale de ±0,01 stud/s qui change de signe toutes les 0,5 s (le joueur
	-- corrige à peine) : en 6 s la caméra devrait faire au plus un demi-tour, d'un seul côté
	local travel, reversals = backward(13.5, 0.01, 30, 360)
	H.ok(reversals <= 2 and travel <= math.pi + 0.1, ("%d inversions du sens de rotation en 6 s, %.0f° parcourus"):format(reversals, math.deg(travel)))
end)

H.test("marche arrière : même instable, la vitesse angulaire reste bornée et finie", function()
	local cam = CameraMath.new()
	run(cam, state({ speed = 0, vel = V.new(0, 0, 0) }), false, 30)
	local prev = cam.yaw
	for i = 1, 600 do
		local vx = if i % 2 == 0 then 0.01 else -0.01
		local o = CameraMath.update(cam, Config, state({ speed = 13.5, vel = V.new(vx, 0, 13.5) }), false, DT)
		assertFinite(o, "marche arrière")
		H.ok(math.abs(wrap(o.yaw - prev)) / DT <= C.yawMaxSpeed + 1e-6, "vitesse angulaire non bornée")
		prev = o.yaw
	end
end)

H.test("chute : état `crashed` avec vitesse et cap aberrants -> cap figé ; relevé = retour borné", function()
	local cam = CameraMath.new()
	run(cam, state(), false, 60)
	local yaw0 = cam.yaw
	for i = 1, 120 do
		local o = CameraMath.update(cam, Config, state({ crashed = true, grounded = i % 2 == 0, yaw = i * 1.7, speed = 0 / 0, vel = V.new(i, 0, -i), yawRate = 50 }), false, DT)
		assertFinite(o, "chute")
	end
	H.ok(math.abs(wrap(cam.yaw - yaw0)) < math.rad(2), "le cap a tourné pendant la chute")
	H.ok(math.abs(cam.look) < math.rad(1), "anticipation pendant la chute")
	local prev = cam.yaw
	for _ = 1, 240 do
		CameraMath.update(cam, Config, state({ yaw = math.rad(-170), vel = V.new(-math.sin(math.rad(-170)) * 50, 0, -math.cos(math.rad(-170)) * 50) }), false, DT)
		H.ok(math.abs(wrap(cam.yaw - prev)) / DT <= C.yawMaxSpeed + 1e-6, "relevé : vitesse angulaire non bornée")
		prev = cam.yaw
	end
	H.ok(math.abs(wrap(cam.yaw - math.rad(-170))) < math.rad(1), "cap non rejoint après le relevé")
end)

H.test("décollage / réception répétés (bosses) : distance, hauteur et tangage sans marche d'une image à l'autre", function()
	local cam = CameraMath.new()
	local prev = run(cam, state(), false, 120)
	local air = 0
	for i = 1, 900 do
		local grounded = (i // 9) % 2 == 0 -- 0,15 s au sol, 0,15 s en l'air
		air = if grounded then 0 else air + DT
		local o = CameraMath.update(cam, Config, state({ grounded = grounded, airTime = air }), false, DT)
		H.ok(math.abs(o.distance - prev.distance) < 0.12, ("marche de distance %.3f"):format(o.distance - prev.distance))
		H.ok(math.abs(o.height - prev.height) < 0.06, ("marche de hauteur %.3f"):format(o.height - prev.height))
		H.ok(math.abs(o.pitch - prev.pitch) < math.rad(0.3), "marche de tangage")
		prev = o
	end
end)

H.test("figure sur place : en l'air sous 2 studs/s horizontaux la caméra suit la rotation de figure", function()
	-- saut vertical (vitesse horizontale < 2) avec une vrille à 6 rad/s : la caméra ne devrait pas tourner avec le corps
	local cam = CameraMath.new()
	run(cam, state({ speed = 1, vel = V.new(0, 0, -1) }), false, 60)
	local yaw, air, travel, prev = 0, 0, 0, cam.yaw
	for _ = 1, 60 do
		yaw = wrap(yaw + 6 * DT)
		air += DT
		local o = CameraMath.update(cam, Config, state({ grounded = false, airTime = air, yaw = yaw, yawRate = 6, speed = 8, vel = V.new(0, 8, -1) }), false, DT)
		travel += math.abs(wrap(o.yaw - prev))
		prev = o.yaw
	end
	H.ok(travel < math.rad(20), ("la caméra a tourné de %.0f° pendant une vrille sur place"):format(math.deg(travel)))
end)

-- Descente régulière : le retard d'un filtre du premier ordre vaut vitesse verticale / verticalRate. Au-delà de
-- verticalRate × verticalMaxLag (18 studs/s en normal, 12 en confort) le retard est saturé en permanence : la borne
-- dure transmet alors toute marche vers le bas sans aucun lissage, là où l'amortissement est le plus utile.
H.test("amortissement vertical saturé en descente rapide : une marche de 1 stud vers le bas passe sans lissage", function()
	local cam = CameraMath.new()
	local y, o = 0, nil
	local function step(drop: number): any
		y -= 25 * DT + drop -- 70 studs/s dans 21° de pente : 25 studs/s de descente
		return CameraMath.update(cam, Config, state({ speed = 70, vel = V.new(0, -25, -65), pos = V.new(0, y, 0) }), false, DT)
	end
	for _ = 1, 180 do
		o = step(0)
	end
	local before = y + (o :: any).focusLift
	o = step(1)
	local moved = before - (y + o.focusLift) - 25 * DT -- déplacement du point visé au-delà de la descente régulière
	H.ok(moved < 0.5, ("le point visé descend de %.2f stud en une image pour une marche de 1 stud"):format(moved))
end)

H.test("téléportation : saut vertical au-delà de verticalSnap sans traînée ; en dessous, retard borné ; position perdue puis retrouvée", function()
	local cam = CameraMath.new()
	run(cam, state(), false, 60)
	for _, y in { 500, -800, 31, -31 } do
		local o = CameraMath.update(cam, Config, state({ pos = V.new(1e4, y, -1e4) }), false, DT)
		H.ok(math.abs(o.focusLift) <= C.verticalMaxLag + 1e-9, ("retard vertical %.2f après un saut à %d"):format(o.focusLift, y))
		run(cam, state({ pos = V.new(1e4, y, -1e4) }), false, 60)
	end
	local lost = state()
	lost.pos = nil
	run(cam, lost, false, 30)
	local o = CameraMath.update(cam, Config, state({ pos = V.new(0, 2000, 0) }), false, DT)
	H.ok(math.abs(o.focusLift) <= C.verticalMaxLag + 1e-9, "retard vertical après une position retrouvée")
end)

H.test("relief : sol absent, NaN, infini, plus haut que maxLift -> placement fini et relèvement borné", function()
	local grounds: { (number, number) -> number? } = {
		function()
			return nil
		end,
		function()
			return 0 / 0
		end,
		function()
			return math.huge
		end,
		function()
			return -math.huge
		end,
		function()
			return 1e6
		end,
		function()
			return -1e6
		end,
	}
	for i, g in grounds do
		local cam = CameraMath.new()
		for _ = 1, 60 do
			local o = CameraMath.update(cam, Config, state(), false, DT)
			local px, py, pz = CameraMath.place(cam, Config, o, 0, 1.5, 0, nil, g, false, DT)
			H.ok(isFinite(px) and isFinite(py) and isFinite(pz), "placement non fini, sol n°" .. i)
			H.ok(cam.lift >= 0 and cam.lift <= C.maxLift + 1e-9, ("relèvement %.1f hors bornes, sol n°%d"):format(cam.lift, i))
		end
	end
	-- sans fonction de relief : aucun relèvement, aucune erreur ; distance imposée plus courte respectée
	local cam = CameraMath.new()
	local o = CameraMath.update(cam, Config, state(), false, DT)
	local px, py, pz, tx, ty, tz = CameraMath.place(cam, Config, o, 0, 1.5, 0, 5, nil, false, DT)
	local d = math.sqrt((px - tx) ^ 2 + (py - ty) ^ 2 + (pz - tz) ^ 2)
	H.ok(d < o.distance and d > 4, ("distance imposée ignorée : %.2f"):format(d))
end)

H.test("relief : le relèvement monte vite, redescend lentement, sans saut quand le sol s'efface une image", function()
	local slope = math.tan(math.rad(35))
	local function ground(_x: number, z: number): number
		return slope * z
	end
	local cam = CameraMath.new()
	local py
	for _ = 1, 240 do
		local o = CameraMath.update(cam, Config, state(), false, DT)
		_, py = CameraMath.place(cam, Config, o, 0, 1.5, 0, nil, ground, false, DT)
	end
	H.ok(cam.lift > 3, "pas de relèvement dans une pente de 35°")
	-- une image sans sol (rayon dans le vide, pièce fine interceptée) : la caméra ne doit pas tomber d'un coup
	local o = CameraMath.update(cam, Config, state(), false, DT)
	local _, py2 = CameraMath.place(cam, Config, o, 0, 1.5, 0, nil, function()
		return nil
	end, false, DT)
	H.ok(py - py2 < 0.6, ("chute de %.2f studs en une image sans sol"):format(py - py2))
	-- le sol s'aplatit : redescente progressive (pas plus de liftDownRate × relèvement par seconde)
	local before = cam.lift
	o = CameraMath.update(cam, Config, state(), false, DT)
	CameraMath.place(cam, Config, o, 0, 1.5, 0, nil, function()
		return -50
	end, false, DT)
	H.ok(before - cam.lift <= before * C.liftDownRate * DT + 1e-9, "redescente plus rapide que liftDownRate")
end)

-- Le plancher dur est instantané : continu sur un terrain, mais une « marche » de relief (toit, pont, passerelle
-- interrogeable vu par le rayon vertical) déplace la caméra de toute la hauteur de la marche en une image.
H.known("ski-ressenti", "relief discontinu (toit d'un bâtiment sous le rayon vertical) : saut vertical de la caméra en une image (GlisseCameraMath.luau:320, CameraSystem.luau:117)", function()
	local cam = CameraMath.new()
	local roof = false
	local function ground(_x: number, z: number): number
		return if roof and z > 8 then 14 else 0 -- chalet de 14 studs derrière le skieur
	end
	local py
	for _ = 1, 120 do
		local o = CameraMath.update(cam, Config, state(), false, DT)
		_, py = CameraMath.place(cam, Config, o, 0, 1.5, 0, nil, ground, false, DT)
	end
	roof = true
	local o = CameraMath.update(cam, Config, state(), false, DT)
	local _, py2 = CameraMath.place(cam, Config, o, 0, 1.5, 0, nil, ground, false, DT)
	H.ok(py2 - py < 2, ("saut vertical de %.1f studs en une image"):format(py2 - py))
end)

H.test("occlusion : jamais au-delà de la distance libre, retour complet, pas de pompage entre deux obstacles", function()
	local cam = CameraMath.new()
	-- distance libre plus courte que minDistance : on ne dépasse jamais `free`
	for _, free in { 0.5, 2, 3, 3.5 } do
		local d = CameraMath.occlude(CameraMath.new(), Config, free, 0.2, DT)
		H.ok(d <= math.max(free, C.minDistance) + 1e-9 and isFinite(d), ("distance %.2f pour une distance libre de %.2f"):format(d, free))
	end
	-- obstacle intermittent (arbres en file) : la distance ne remonte que de occludeReleaseSpeed × dt par image
	local prev = CameraMath.occlude(cam, Config, 16, 8, DT)
	local maxUp = 0
	for i = 1, 600 do
		local hit = if i % 6 < 3 then 8 + (i % 5) else nil
		local d = CameraMath.occlude(cam, Config, 16, hit, DT)
		maxUp = math.max(maxUp, d - prev)
		H.ok(d >= C.minDistance - 1e-9 and d <= 16 + 1e-9, "distance hors bornes")
		prev = d
	end
	H.ok(maxUp <= C.occludeReleaseSpeed * DT + 1e-9, ("pompage : remontée de %.3f stud en une image"):format(maxUp))
	-- l'obstacle disparaît : retour complet à la distance libre (pas de caméra collée)
	local t = 0
	while CameraMath.occlude(cam, Config, 16, nil, DT) < 16 and t < 10 do
		t += DT
	end
	H.ok(t < 2, ("caméra collée %.1f s après la fin de l'obstacle"):format(t))
	-- la distance libre grandit (vitesse, relèvement) pendant le retour : la distance suit sans la dépasser
	CameraMath.occlude(cam, Config, 16, 6, DT)
	for i = 1, 300 do
		local free = 16 + i * 0.05
		H.ok(CameraMath.occlude(cam, Config, free, nil, DT) <= free + 1e-9, "distance au-delà de la distance libre")
	end
	H.eq(CameraMath.occlude(cam, Config, 31, nil, DT), 31, "retour incomplet quand la distance libre grandit")
	-- dt nul ou négatif : aucune remontée ; obstacle négatif ou infini : fini
	local c2 = CameraMath.new()
	local low = CameraMath.occlude(c2, Config, 16, 5, DT)
	H.eq(CameraMath.occlude(c2, Config, 16, nil, 0), low, "remontée avec dt nul")
	H.eq(CameraMath.occlude(c2, Config, 16, nil, -1), low, "remontée avec dt négatif")
	H.ok(isFinite(CameraMath.occlude(c2, Config, 16, -5, DT)) and isFinite(CameraMath.occlude(c2, Config, 16, math.huge, DT)), "distance non finie")
end)

H.known("ski-ressenti", "occlusion : un gros obstacle à moins de minDistance + marge laisse la caméra DERRIÈRE lui (GlisseCameraMath.luau:335)", function()
	-- mur à 2 studs du point visé : la caméra est placée à minDistance = 3 studs, donc de l'autre côté du mur
	local d = CameraMath.occlude(CameraMath.new(), Config, 16, 2, DT)
	H.ok(d < 2, ("mur à 2 studs, caméra à %.1f studs (derrière le mur)"):format(d))
end)

H.test("fondu d'entrée : temps négatif, nul, énorme ; durée nulle ou absente = coupure", function()
	H.eq(CameraMath.enterWeight(Config, -5), 0, "temps négatif")
	H.eq(CameraMath.enterWeight(Config, 1e9), 1, "temps énorme")
	H.eq(CameraMath.enterWeight(Config, math.huge), 1, "temps infini")
	H.eq(CameraMath.enterWeight({ camera = { enterBlendTime = 0 } }, 0), 1, "durée nulle")
	H.eq(CameraMath.enterWeight({ camera = {} }, 0), 1, "durée absente")
	H.eq(CameraMath.enterWeight({ camera = { enterBlendTime = -1 } }, 0), 1, "durée négative")
	local w = CameraMath.enterWeight(Config, C.enterBlendTime / 2)
	H.ok(math.abs(w - 0.5) < 1e-9, "fondu non symétrique")
end)

H.test("orbite et secousse : entrées non finies ignorées, bornes tenues, recentrage complet", function()
	local cam = CameraMath.new()
	CameraMath.orbit(cam, Config, 0 / 0, 1)
	CameraMath.orbit(cam, Config, 1, math.huge)
	H.ok(cam.orbitYaw == 0 and cam.orbitPitch == 0, "orbite non finie acceptée")
	CameraMath.orbit(cam, Config, 1e6, 1e6)
	local o = CameraMath.update(cam, Config, state(), false, DT)
	assertFinite(o, "orbite énorme")
	H.ok(o.pitch <= C.orbitPitchMax + 1e-9, "tangage au-delà de la borne haute")
	CameraMath.orbit(cam, Config, -1e6, -1e6)
	o = CameraMath.update(cam, Config, state(), false, DT)
	H.ok(o.pitch >= C.orbitPitchMin - 1e-9, "tangage sous la borne basse")
	o = run(cam, state(), false, 600)
	H.ok(math.abs(cam.orbitYaw) < 1e-3 and math.abs(cam.orbitPitch) < 1e-3, "orbite non recentrée après 10 s")
	for _, a in { -3, 0 / 0, math.huge, 50 } do
		CameraMath.kick(cam, a)
		H.ok(cam.shake >= 0 and cam.shake <= 1, "secousse hors de 0..1 après kick(" .. tostring(a) .. ")")
	end
	-- secousse maximale : décroît jusqu'à zéro (pas de vibration résiduelle à l'arrêt)
	CameraMath.kick(cam, 1)
	o = run(cam, state({ speed = 0, vel = V.new(0, 0, 0) }), false, 120)
	H.ok(cam.shake == 0 and o.shakeX == 0 and o.shakeY == 0, "secousse résiduelle")
end)

H.test("roulis : la caméra penche du côté du virage (même signe que GlissePhysics), symétrique, nul en l'air", function()
	-- GlissePhysics : bank = atan2(speed × -yawRate, G) ; virage à gauche (lacet positif) -> bank négatif -> roulis positif
	local function rollFor(yawRate: number, grounded: boolean): number
		local bank = math.atan2(50 * -yawRate, 196.2)
		return run(CameraMath.new(), state({ yawRate = yawRate, bank = bank, grounded = grounded, airTime = if grounded then 0 else 1 }), false, 240).roll
	end
	local left, right = rollFor(1.5, true), rollFor(-1.5, true)
	H.ok(left > math.rad(2) and left <= C.maxRoll + 1e-9, ("virage à gauche : roulis %.1f°"):format(math.deg(left)))
	H.ok(math.abs(left + right) < 1e-9, "roulis non symétrique gauche / droite")
	H.ok(math.abs(rollFor(1.5, false)) < 1e-6, "roulis en l'air")
end)

H.test("mode confort : bascule en cours de descente sans saut ; paramètres mis en cache, config intacte", function()
	local snapshot = table.clone(C)
	local p1 = CameraMath.params(Config, true)
	H.ok(p1 == CameraMath.params(Config, true), "table de paramètres réallouée à chaque appel")
	H.ok(CameraMath.params(Config, false) == C, "mode normal : paramètres différents de la config")
	for k, v in snapshot do
		H.ok(C[k] == v, "config caméra modifiée par params : " .. k)
	end
	for k, v in C.reduced do
		H.eq(p1[k], v, "surcharge confort " .. k)
		H.ok(C[k] ~= nil, "surcharge confort d'une clé inconnue de la config : " .. k)
	end
	local cam = CameraMath.new()
	local s = state({ speed = 110, vel = V.new(0, 0, -110), bank = 0.5, yawRate = 1.5, bumpOffset = 0.3 })
	local prev = run(cam, s, false, 240)
	for i = 1, 240 do
		local o = CameraMath.update(cam, Config, s, (i // 20) % 2 == 0, DT)
		H.ok(math.abs(o.fov - prev.fov) < 0.8, ("saut de FOV %.2f à la bascule"):format(o.fov - prev.fov))
		H.ok(math.abs(o.roll - prev.roll) < math.rad(1.2), "saut de roulis à la bascule")
		H.ok(math.abs(wrap(o.yaw - prev.yaw)) / DT <= C.yawMaxSpeed + 1e-6, "saut de cap à la bascule")
		H.ok(math.abs(o.distance - prev.distance) < 0.1, "saut de distance à la bascule")
		prev = o
	end
end)

-- Mode confort « réellement plus calme » : au-delà des dérivées angulaires (glisse_camera), on compare le mouvement
-- vertical de la caméra par rapport au skieur (relèvement), l'excursion du roulis, du FOV et de la vibration.
local function byId(id: string): any
	for _, t in FB.openTracks() do
		if t.id == id then
			return t
		end
	end
	error("piste inconnue " .. id)
end

local cfgBench = FB.config("actuel")
local function vertical(_frames: { any }, series: { any }): (number, number)
	-- accélération verticale de la caméra (position monde) : max et RMS (studs/s²)
	local maxA, sum, n = 0, 0, 0
	for i = 3, #series do
		local a = series[i].py - 2 * series[i - 1].py + series[i - 2].py
		a = math.abs(a) / (FB.DT * FB.DT)
		maxA = math.max(maxA, a)
		sum += a * a
		n += 1
	end
	return maxA, math.sqrt(sum / math.max(n, 1))
end

local comfortRows = {}
for _, id in { "bleue_meleze", "rouge_chamois", "noire_bosses", "freeride_combe" } do
	for _, pilot in { "expert", "debutant" } do
		local frames = CB.record(cfgBench, byId(id), "ski", pilot, 1)
		local normal = CB.replay(cfgBench, frames, "actuel", false)
		local comfort = CB.replay(cfgBench, frames, "actuel", true)
		local nMax, nRms = vertical(frames, normal)
		local cMax, cRms = vertical(frames, comfort)
		local mn, mc = CB.metrics(normal), CB.metrics(comfort)
		table.insert(comfortRows, { what = id .. " " .. pilot, nMax = nMax, nRms = nRms, cMax = cMax, cRms = cRms, mn = mn, mc = mc })
	end
end

H.test("mode confort : rotation de la visée pas plus vive qu'en mode normal sur 8 descentes (pics compris)", function()
	for _, r in comfortRows do
		H.ok(r.mc.omegaMax <= r.mn.omegaMax + 1e-6, ("%s : vitesse angulaire max %.2f contre %.2f"):format(r.what, r.mc.omegaMax, r.mn.omegaMax))
		H.ok(r.mc.maxFov <= Config.camera.baseFov + 1e-6 and r.mc.maxShake == 0 and r.mc.maxRollDeg < 1e-6, r.what .. " : FOV, vibration ou roulis en mode confort")
		H.ok(r.mc.jerkRms <= r.mn.jerkRms + 1e-6, ("%s : à-coup %.0f contre %.0f"):format(r.what, r.mc.jerkRms, r.mn.jerkRms))
	end
end)

-- Cause mesurée : reduced.verticalRate = 6 fait saturer le retard vertical (verticalMaxLag) bien plus souvent ; une fois
-- saturé, le point visé suit le skieur de façon rigide (borne dure de GlisseCameraMath.luau:228), bosses comprises.
H.test("mode confort : mouvement vertical de la caméra plus brusque qu'en mode normal", function()
	local worst, at = 0, ""
	for _, r in comfortRows do
		local ratio = r.cRms / math.max(r.nRms, 1e-9)
		if ratio > worst then
			worst, at = ratio, r.what
		end
	end
	if process.env.CAMERA_VERBOSE == "1" then
		for _, r in comfortRows do
			print(("  info confort %-26s vertical max %.0f/%.0f rms %.1f/%.1f studs/s² ; alphaMax %.1f/%.1f"):format(r.what, r.cMax, r.nMax, r.cRms, r.nRms, r.mc.alphaMax, r.mn.alphaMax))
		end
	end
	H.ok(worst <= 1.1, ("%s : accélération verticale RMS × %.2f en mode confort"):format(at, worst))
end)

H.test("croissance : 20 000 images -> même nombre de champs dans l'état, phase de vibration finie", function()
	local cam = CameraMath.new()
	CameraMath.update(cam, Config, state(), false, DT)
	local function count(t: any): number
		local n = 0
		for _ in t do
			n += 1
		end
		return n
	end
	local n0 = count(cam)
	local o
	for i = 1, 20000 do
		o = CameraMath.update(cam, Config, state({ yaw = wrap(i * 0.01), grounded = i % 97 > 20, crashed = i % 1000 > 980 }), i % 2 == 0, DT)
		CameraMath.place(cam, Config, o, 0, 1.5, 0, nil, function()
			return 0
		end, i % 2 == 0, DT)
		CameraMath.occlude(cam, Config, 16, if i % 7 == 0 then 6 else nil, DT)
	end
	H.eq(count(cam), n0, "champs de l'état caméra")
	assertFinite(o, "après 20 000 images")
	for k, v in cam do
		if type(v) == "number" and k ~= "occl" then
			H.ok(isFinite(v), "état " .. k .. " non fini")
		end
	end
end)

-- B. CameraSystem réel sur un Workspace factice ========================================================================
local Vector3, CFrame, Enum = roblox.Vector3, roblox.CFrame, roblox.Enum

local function part(name: string, size: any, terrain: boolean?): any
	return {
		Name = name,
		Size = size,
		IsA = function(_self: any, class: string): boolean
			return class == "Terrain" and terrain == true
		end,
	}
end

local function newWorld(): any
	local w: any = { filterWrites = 0, rays = 0, spheres = 0 }
	w.camera = { CFrame = CFrame.new(0, 5, 20), FieldOfView = 70, CameraType = Enum.CameraType.Custom }
	w.terrain = part("Terrain", Vector3.new(0, 0, 0), true)
	w.groundY = function(_x: number, _z: number): number?
		return 0
	end
	w.rayHit = nil -- (origin, dir, excluded) -> hit? : remplace le sol
	w.sphereHit = nil -- (origin, dir, excluded) -> hit?
	local Workspace = { CurrentCamera = w.camera }
	local function excluded(params: any): { [any]: boolean }
		local set = {}
		for _, inst in params.FilterDescendantsInstances or {} do
			set[inst] = true
		end
		return set
	end
	function Workspace:Raycast(origin: any, dir: any, params: any): any
		w.rays += 1
		local ex = excluded(params)
		if w.rayHit then
			local h = w.rayHit(origin, dir, ex)
			if h then
				return h
			end
		end
		local g = w.groundY(origin.X, origin.Z)
		if g and g <= origin.Y and g >= origin.Y + dir.Y then
			return { Instance = w.terrain, Position = Vector3.new(origin.X, g, origin.Z), Normal = Vector3.new(0, 1, 0), Distance = origin.Y - g }
		end
		return nil
	end
	function Workspace:Spherecast(origin: any, _radius: number, dir: any, params: any): any
		w.spheres += 1
		if w.sphereHit then
			return w.sphereHit(origin, dir, excluded(params))
		end
		return nil
	end
	w.Workspace = Workspace
	local RaycastParams = {}
	function RaycastParams.new(): any
		local store = {}
		return setmetatable({}, {
			__index = store,
			__newindex = function(_t: any, k: string, v: any)
				if k == "FilterDescendantsInstances" then
					w.filterWrites += 1
					w.filterSize = #v
				end
				store[k] = v
			end,
		})
	end
	local env = {
		game = {
			GetService = function(_self: any, _name: string): any
				return Workspace
			end,
		},
		Vector3 = Vector3,
		CFrame = CFrame,
		Enum = Enum,
		RaycastParams = RaycastParams,
		setmetatable = setmetatable,
		table = table,
		math = math,
	}
	local src = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Glisse/CameraSystem.luau")
	local CameraSystem = luau.load(luau.compile(src), { debugName = "CameraSystem", environment = env })()
	w.sys = CameraSystem.new(Config, CameraMath)
	return w
end

local function v3(x: number, y: number, z: number): any
	return Vector3.new(x, y, z)
end

local function rstate(over: any?): any
	local s = { speed = 50, vel = v3(0, 0, -50), pos = v3(0, 0, 0), yaw = 0, yawRate = 0, grounded = true, crashed = false, airTime = 0, bank = 0, bumpOffset = 0 }
	for k, v in over or {} do
		s[k] = v
	end
	return s
end

local function cfFinite(cf: any): boolean
	local p, l = cf.Position, cf.LookVector
	return isFinite(p.X) and isFinite(p.Y) and isFinite(p.Z) and isFinite(l.X) and isFinite(l.Y) and isFinite(l.Z)
end

H.test("CameraSystem : inactif ou sans caméra = aucun effet ; activé = Scriptable, CFrame finie derrière le skieur", function()
	local w = newWorld()
	local cf0 = w.camera.CFrame
	w.sys:update(v3(0, 1.5, 0), rstate(), DT)
	H.ok(w.camera.CFrame == cf0 and w.camera.CameraType == Enum.CameraType.Custom, "caméra modifiée alors que le système est inactif")
	w.sys:enable()
	H.ok(w.camera.CameraType == Enum.CameraType.Scriptable, "caméra non Scriptable")
	for _ = 1, 120 do
		w.sys:update(v3(0, 1.5, 0), rstate(), DT)
		H.ok(cfFinite(w.camera.CFrame), "CFrame non finie")
	end
	local p = w.camera.CFrame.Position
	H.ok(p.Z > 8 and p.Y > 2 and math.abs(p.X) < 0.5, ("caméra mal placée : %.1f %.1f %.1f"):format(p.X, p.Y, p.Z))
	H.ok(w.camera.CFrame.LookVector.Z < -0.8, "la caméra ne regarde pas vers l'avant")
	-- le module caméra par défaut reprend la main (respawn) : remis en Scriptable à l'image suivante
	w.camera.CameraType = Enum.CameraType.Custom
	w.sys:update(v3(0, 1.5, 0), rstate(), DT)
	H.ok(w.camera.CameraType == Enum.CameraType.Scriptable, "CameraType non rétabli")
	w.sys:disable()
	H.ok(w.camera.CameraType == Enum.CameraType.Custom and w.camera.FieldOfView == C.baseFov, "sortie : type ou FOV non rendus")
	local cf1 = w.camera.CFrame
	w.sys:update(v3(50, 1.5, 0), rstate(), DT)
	H.ok(w.camera.CFrame == cf1, "caméra écrite après disable")
	-- caméra absente (CurrentCamera nil au chargement) : aucune erreur
	w.Workspace.CurrentCamera = nil
	w.sys:enable()
	w.sys:update(v3(0, 1.5, 0), rstate(), DT)
	w.sys:disable()
end)

H.test("CameraSystem : état partiel, dt nul et dt énorme -> CFrame et FOV finis", function()
	local w = newWorld()
	w.sys:enable()
	for i, s in { {}, { speed = 0 / 0, yaw = 0 / 0 }, rstate({ pos = v3(0, 0 / 0, 0) }), rstate() } do
		for _, dt in { 0, DT, 5 } do
			w.sys:update(v3(0, 1.5, 0), s, dt)
			H.ok(cfFinite(w.camera.CFrame) and isFinite(w.camera.FieldOfView), ("CFrame non finie (état n°%d, dt %s)"):format(i, tostring(dt)))
		end
	end
end)

H.test("CameraSystem : fondu d'entrée continu depuis la vue précédente, terminé en enterBlendTime", function()
	local w = newWorld()
	w.camera.CFrame = CFrame.lookAt(v3(6, 6, 9), v3(0, 3, 0))
	w.camera.FieldOfView = 55
	w.sys:enable()
	local prev = w.camera.CFrame.Position
	local maxStep, t = 0, 0
	local endAt: number? = nil
	for _ = 1, 90 do
		w.sys:update(v3(0, 1.5, 0), rstate({ speed = 0, vel = v3(0, 0, 0) }), DT)
		t += DT
		local p = w.camera.CFrame.Position
		maxStep = math.max(maxStep, (p - prev).Magnitude)
		prev = p
		if not endAt and w.sys.fromCFrame == nil then
			endAt = t
		end
	end
	H.ok(maxStep < 1.2, ("pas de %.2f studs en une image pendant le fondu (coupure)"):format(maxStep))
	H.ok(endAt ~= nil and math.abs((endAt :: number) - C.enterBlendTime) < 2 * DT + 1e-9, "fondu non terminé en enterBlendTime")
	H.ok(math.abs(w.camera.FieldOfView - C.baseFov) < 0.5, "FOV non rejoint après le fondu")
	-- dt nul pendant le fondu (pause) : aucune avance, aucune erreur
	w.sys:enable()
	local before = w.camera.CFrame.Position
	for _ = 1, 10 do
		w.sys:update(v3(0, 1.5, 0), rstate(), 0)
	end
	H.ok((w.camera.CFrame.Position - before).Magnitude < 1e-3, "le fondu avance avec dt nul")
end)

-- Téléportation (retour au départ, PositionCorrected, déplacement serveur) : GlisseClient.placeAt appelle
-- camera:enable(), qui relance le fondu depuis l'ANCIENNE vue : la caméra traverse la carte en 0,45 s.
H.test("téléportation : le fondu d'entrée fait traverser la carte à la caméra", function()
	local w = newWorld()
	w.sys:enable()
	for _ = 1, 60 do
		w.sys:update(v3(0, 1.5, 0), rstate(), DT)
	end
	-- retour au départ à 900 studs : même séquence que placeAt (enable puis update à la nouvelle position)
	w.sys:enable()
	local prev = w.camera.CFrame.Position
	local maxSpeed, frames = 0, 0
	for _ = 1, 40 do
		w.sys:update(v3(600, 301.5, -600), rstate({ pos = v3(600, 300, -600) }), DT)
		local p = w.camera.CFrame.Position
		local sp = (p - prev).Magnitude / DT
		if sp > 400 then
			frames += 1
		end
		maxSpeed = math.max(maxSpeed, sp)
		prev = p
	end
	H.ok(frames <= 1, ("%d images de travelling à plus de 400 studs/s (max %.0f studs/s) après une téléportation"):format(frames, maxSpeed))
end)

H.test("CameraSystem : pente raide = caméra relevée au-dessus du terrain, jamais dedans", function()
	local w = newWorld()
	local slope = math.tan(math.rad(38))
	w.groundY = function(_x: number, z: number): number?
		return slope * z
	end
	w.sys:enable()
	w.sys.fromCFrame = nil -- sans fondu : on mesure le placement
	for i = 1, 240 do
		w.sys:update(v3(0, 1.5, 0), rstate(), DT)
		local p = w.camera.CFrame.Position
		H.ok(p.Y - slope * p.Z >= C.hardClearance - 1e-3, ("image %d : caméra à %.2f stud du terrain"):format(i, p.Y - slope * p.Z))
	end
	H.ok(w.rays == 240 * 3, ("%d rayons verticaux pour 240 images (3 attendus par image)"):format(w.rays))
end)

H.test("CameraSystem : gros obstacle = rapprochement immédiat puis retour complet (pas de caméra collée)", function()
	local w = newWorld()
	local wall = part("Mur", v3(20, 20, 6))
	local present = true
	w.sphereHit = function(_o: any, _d: any, ex: any): any
		if present and not ex[wall] then
			return { Instance = wall, Distance = 7, Position = v3(0, 4, 7), Normal = v3(0, 0, -1) }
		end
		return nil
	end
	w.sys:enable()
	w.sys.fromCFrame = nil
	local target = v3(0, 1.5 + C.baseHeight * 0.45, 0)
	for _ = 1, 30 do
		w.sys:update(v3(0, 1.5, 0), rstate({ speed = 0, vel = v3(0, 0, 0) }), DT)
		local d = (w.camera.CFrame.Position - target).Magnitude
		H.ok(d <= 7 - C.occludeMargin + 0.05, ("caméra à %.2f studs : derrière le mur situé à 7"):format(d))
	end
	H.eq(#w.sys.thin, 0, "un mur ne doit pas entrer dans la liste des obstacles fins")
	present = false
	local t, d = 0, 0
	repeat
		w.sys:update(v3(0, 1.5, 0), rstate({ speed = 0, vel = v3(0, 0, 0) }), DT)
		t += DT
		d = (w.camera.CFrame.Position - target).Magnitude
	until d > C.baseDistance - 0.3 or t > 5
	H.ok(t < 2, ("caméra encore collée %.1f s après la disparition du mur (%.1f studs)"):format(t, d))
end)

H.test("CameraSystem : forêt d'obstacles fins -> liste et filtre bornés, références lâchées", function()
	local w = newWorld()
	local ignore = { part("Perso", v3(2, 5, 1)) }
	w.sys:setIgnore(ignore)
	w.sys:enable()
	local made = 0
	-- chaque lancer de sphère rencontre un NOUVEAU tronc (forêt infinie)
	w.sphereHit = function(): any
		made += 1
		return { Instance = part("Tronc" .. made, v3(1.4, 10, 1.4)), Distance = 5, Position = v3(0, 4, 5), Normal = v3(0, 0, -1) }
	end
	local maxThin, maxFilter = 0, 0
	local target = v3(0, 1.5 + C.baseHeight * 0.45, 0)
	w.sys.fromCFrame = nil
	for _ = 1, 1200 do
		w.sys:update(v3(0, 1.5, 0), rstate({ speed = 0, vel = v3(0, 0, 0) }), DT)
		maxThin = math.max(maxThin, #w.sys.thin)
		maxFilter = math.max(maxFilter, w.filterSize or 0)
		H.ok((w.camera.CFrame.Position - target).Magnitude > C.baseDistance - 0.5, "un tronc a rapproché la caméra")
	end
	H.ok(maxThin <= 48, ("liste d'obstacles fins : %d entrées"):format(maxThin))
	H.ok(maxFilter <= #ignore + 48, ("filtre : %d instances"):format(maxFilter))
	H.ok(w.spheres <= 1200 * 5, "plus de 5 lancers de sphère par image")
	-- la liste d'exclusion du client (rafraîchie toutes les 2 s) vide la liste : rien n'est retenu au-delà
	w.sys:setIgnore({ ignore[1], part("Autre", Vector3.new(1, 1, 1)) })
	w.sys:setIgnore(ignore)
	H.eq(#w.sys.thin, 0, "liste non vidée par un changement de setIgnore")
	H.eq(w.filterSize, #ignore, "filtre non remis à la liste d'exclusion")
	H.eq(#ignore, 1, "la liste d'exclusion de l'appelant a été modifiée")
end)

-- Coût : chaque obstacle fin nouveau réécrit FilterDescendantsInstances (copie de la liste d'exclusion + liste fine).
-- En forêt dense, et après chaque setIgnore (toutes les 2 s, qui vide la liste), la réécriture se répète.
H.test("obstacles fins : jusqu'à 3 réécritures du filtre de rayon par image en forêt dense", function()
	local w = newWorld()
	w.sys:setIgnore({})
	w.sys:enable()
	local made = 0
	w.sphereHit = function(): any
		made += 1
		return { Instance = part("Tronc" .. made, v3(1.4, 10, 1.4)), Distance = 5, Position = v3(0, 4, 5), Normal = v3(0, 0, -1) }
	end
	local before = w.filterWrites
	for _ = 1, 600 do
		w.sys:update(v3(0, 1.5, 0), rstate(), DT)
	end
	local perFrame = (w.filterWrites - before) / 600
	H.ok(perFrame <= 1, ("%.1f réécritures du filtre par image"):format(perFrame))
end)

H.test("obstacles : 3 pièces fines devant un mur -> le mur n'est pas vu pendant une image", function()
	local w = newWorld()
	local thin = { part("Piquet1", v3(0.5, 6, 0.5)), part("Piquet2", v3(0.5, 6, 0.5)), part("Piquet3", v3(0.5, 6, 0.5)) }
	local wall = part("Mur", v3(20, 20, 6))
	local from = v3(0, 1.5 + C.baseHeight * 0.45, 0)
	-- géométrie réelle : piquets à 3, 4 et 5 studs du skieur, mur à 7 ; le lancer peut repartir de plus loin
	w.sphereHit = function(o: any, _d: any, ex: any): any
		local off = (o - from).Magnitude
		for i, p in thin do
			if not ex[p] and 2 + i > off then
				return { Instance = p, Distance = 2 + i - off, Position = v3(0, 4, 2 + i), Normal = v3(0, 0, -1) }
			end
		end
		return { Instance = wall, Distance = 7 - off, Position = v3(0, 4, 7), Normal = v3(0, 0, -1) }
	end
	w.sys:enable()
	w.sys.fromCFrame = nil
	w.sys:update(v3(0, 1.5, 0), rstate({ speed = 0, vel = v3(0, 0, 0) }), DT)
	local d = (w.camera.CFrame.Position - v3(0, 1.5 + C.baseHeight * 0.45, 0)).Magnitude
	H.ok(d <= 7, ("première image : caméra à %.1f studs, derrière le mur situé à 7"):format(d))
end)

-- Une pièce fine rencontrée par le rayon vertical est écartée, mais le sol dessous n'est pas relancé dans la même image
-- (CameraSystem.luau:117) : le relèvement décroît une image. Mesuré : l'écart reste petit.
H.test("relief : une pièce fine sous le rayon vertical ne fait pas plonger la caméra (moins de 0,6 stud, une image)", function()
	local w = newWorld()
	local slope = math.tan(math.rad(38))
	w.groundY = function(_x: number, z: number): number?
		return slope * z
	end
	w.sys:enable()
	w.sys.fromCFrame = nil
	for _ = 1, 240 do
		w.sys:update(v3(0, 1.5, 0), rstate(), DT)
	end
	local cable = part("Cable", v3(0.3, 0.3, 40))
	w.rayHit = function(origin: any, _dir: any, ex: any): any
		if not ex[cable] then
			return { Instance = cable, Position = v3(origin.X, origin.Y - 2, origin.Z), Normal = v3(0, 1, 0), Distance = 2 }
		end
		return nil
	end
	local y0 = w.camera.CFrame.Position.Y
	w.sys:update(v3(0, 1.5, 0), rstate(), DT)
	local p = w.camera.CFrame.Position
	H.ok(p.Y - slope * p.Z >= C.hardClearance - 1e-3, ("caméra à %.2f stud du terrain l'image où le câble est rencontré"):format(p.Y - slope * p.Z))
	H.ok(y0 - p.Y < 0.6, ("plongeon de %.2f studs l'image où le câble est rencontré"):format(y0 - p.Y))
	H.eq(#w.sys.thin, 0, "le rayon vertical ne mémorise rien (seul le terrain compte comme relief)")
	w.sys:update(v3(0, 1.5, 0), rstate(), DT)
	H.ok(math.abs(w.camera.CFrame.Position.Y - y0) < 0.6, "relèvement non rétabli à l'image suivante")
end)

H.test("relief : le toit d'un bâtiment est pris pour du sol -> la caméra saute dessus en une image", function()
	local w = newWorld()
	local roof = part("Roof", v3(27, 3, 23))
	local built = false
	w.rayHit = function(origin: any, _dir: any, ex: any): any
		-- chalet derrière le skieur (z de 9 à 32), toit à 14 studs
		if built and not ex[roof] and origin.Z > 9 and origin.Z < 32 and origin.Y > 14 then
			return { Instance = roof, Position = v3(origin.X, 14, origin.Z), Normal = v3(0, 1, 0), Distance = origin.Y - 14 }
		end
		return nil
	end
	w.sys:enable()
	w.sys.fromCFrame = nil
	for _ = 1, 120 do
		w.sys:update(v3(0, 1.5, 0), rstate(), DT)
	end
	local y0 = w.camera.CFrame.Position.Y
	built = true -- le skieur passe devant le chalet : le point caméra entre au-dessus de l'emprise du toit
	w.sys:update(v3(0, 1.5, 0), rstate(), DT)
	local jump = w.camera.CFrame.Position.Y - y0
	H.ok(jump < 2, ("saut vertical de %.1f studs en une image"):format(jump))
end)

H.finish("glisse_camera_edges")
