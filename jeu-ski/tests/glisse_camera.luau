-- Caméra de glisse (lot 2 du ressenti) : règles de GlisseCameraMath vérifiées sur des cas construits et sur des
-- descentes simulées (tools/lib/camera_bench). Cibles et mesures : docs/RESSENTI_GLISSE.md (« Lot 2 : caméra »).
-- Tout est SIMULÉ sous Lune : le rendu réel (arbres, bâtiments, mal des transports) reste à juger dans Studio.
local H = require("./lib/harness")
local FB = require("../tools/lib/feel_bench")
local CB = require("../tools/lib/camera_bench")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local CameraMath = require("../src/ReplicatedStorage/Modules/Glisse/GlisseCameraMath")
local Terrain = require("./lib/Terrain")
local V = Terrain.V

local cfg = FB.config("actuel")
local DT = 1 / 60

local function state(over: any?): any
	local s = { speed = 50, vel = V.new(0, 0, -50), pos = V.new(0, 0, 0), yaw = 0, yawRate = 0, grounded = true, crashed = false, airTime = 0, bank = 0, bumpOffset = 0 }
	for k, v in over or {} do
		s[k] = v
	end
	return s
end

local function run(cam: any, s: any, reduced: boolean, frames: number): any
	local o
	for _ = 1, frames do
		o = CameraMath.update(cam, Config, s, reduced, DT)
	end
	return o
end

local function byId(id: string): any
	for _, t in FB.openTracks() do
		if t.id == id then
			return t
		end
	end
	error("piste inconnue " .. id)
end

-- 1. Vitesse : recul et champ de vision ---------------------------------------------------------------------------------
H.test("vitesse : le recul et le FOV croissent avec la vitesse, bornés ; mode confort sans effet de FOV", function()
	local prevD, prevF = 0, 0
	for _, v in { 0, 30, 60, 90, 125 } do
		local o = run(CameraMath.new(), state({ speed = v, vel = V.new(0, 0, -v) }), false, 300)
		H.ok(o.distance >= prevD - 1e-6 and o.fov >= prevF - 1e-6, "recul / FOV non croissants à " .. v)
		prevD, prevF = o.distance, o.fov
	end
	H.ok(prevD <= Config.camera.maxDistance + 1e-6, "recul au-delà du plafond")
	H.ok(math.abs(prevF - (Config.camera.baseFov + Config.camera.fovKick)) < 0.1, "FOV à pleine vitesse")
	local red = run(CameraMath.new(), state({ speed = 125, vel = V.new(0, 0, -125) }), true, 300)
	H.ok(math.abs(red.fov - Config.camera.baseFov) < 0.01, "FOV modifié en mode confort")
end)

-- 2. Anticipation du virage ---------------------------------------------------------------------------------------------
H.test("virage : le regard précède le cap vers la sortie, borné ; aucun en mode confort ni à l'arrêt", function()
	-- virage établi à gauche (lacet positif) : le skieur et sa vitesse tournent ensemble
	local function turning(reduced: boolean, speed: number, rate: number): number
		local cam = CameraMath.new()
		local yaw, o = 0, nil
		for _ = 1, 240 do
			yaw += rate * DT
			local s = state({ yaw = yaw, yawRate = rate, speed = speed, vel = V.new(-math.sin(yaw) * speed, 0, -math.cos(yaw) * speed) })
			o = CameraMath.update(cam, Config, s, reduced, DT)
		end
		return ((o :: any).yaw - yaw + math.pi) % (2 * math.pi) - math.pi -- avance (+) ou retard (-) de la caméra sur le cap
	end
	local lead = turning(false, 50, 0.8)
	local leadRed = turning(true, 50, 0.8)
	H.ok(lead > leadRed + math.rad(4), ("anticipation absente : %.1f° contre %.1f° en confort"):format(math.deg(lead), math.deg(leadRed)))
	H.ok(leadRed < 0, "mode confort : la caméra devrait suivre (retard), pas précéder")
	-- bornée : un pivot maximal ne décale pas le regard de plus de lookAheadMax
	local cam = CameraMath.new()
	run(cam, state({ yawRate = 5 }), false, 300)
	H.ok(math.abs(cam.look) <= Config.camera.lookAheadMax + 1e-6, "anticipation au-delà de la borne")
	local slow = CameraMath.new()
	run(slow, state({ yawRate = 2, speed = 3, vel = V.new(0, 0, -3) }), false, 120)
	H.ok(math.abs(slow.look) < 1e-6, "anticipation à très basse vitesse (pivot sur place)")
end)

-- 3. Stabilité du cap : ressort borné -----------------------------------------------------------------------------------
H.test("cap : un saut de cible de 90° ne donne ni saut de cap ni dépassement, vitesse angulaire bornée", function()
	for _, reduced in { false, true } do
		local cam = CameraMath.new()
		run(cam, state(), reduced, 60)
		local s = state({ yaw = math.rad(90), vel = V.new(-50, 0, 0) })
		local prev, maxStep, maxYaw = cam.yaw, 0, 0
		for _ = 1, 240 do
			CameraMath.update(cam, Config, s, reduced, DT)
			maxStep = math.max(maxStep, math.abs(cam.yaw - prev))
			maxYaw = math.max(maxYaw, cam.yaw)
			prev = cam.yaw
		end
		local p = CameraMath.params(Config, reduced)
		H.ok(maxStep / DT <= p.yawMaxSpeed + 1e-6, ("vitesse angulaire %.2f > %.2f"):format(maxStep / DT, p.yawMaxSpeed))
		H.ok(maxYaw <= math.rad(90) + 1e-3, "dépassement du cap")
		H.ok(math.abs(cam.yaw - math.rad(90)) < math.rad(1), "cap non rejoint en 4 s")
	end
	H.ok(Config.camera.reduced.yawMaxSpeed < Config.camera.yawMaxSpeed and Config.camera.reduced.yawSmoothTime > Config.camera.yawSmoothTime, "mode confort pas plus posé")
end)

H.test("chute : le cap se fige en douceur (pas de tourbillon), puis retour ralenti après le relevé", function()
	local cam = CameraMath.new()
	run(cam, state(), false, 60)
	local yaw0 = cam.yaw
	-- chute : le corps tourne vite, la caméra ne suit pas
	for i = 1, 90 do
		CameraMath.update(cam, Config, state({ crashed = true, yaw = i * 0.3, speed = 20, vel = V.new(0, 0, -20) }), false, DT)
	end
	H.ok(math.abs(cam.yaw - yaw0) < math.rad(2), "la caméra tourne pendant la chute")
	-- relevé face à 120° : la demi-seconde qui suit, le cap bouge moins vite qu'un recalage normal
	local s = state({ yaw = math.rad(120), speed = 20, vel = V.new(-math.sin(math.rad(120)) * 20, 0, -math.cos(math.rad(120)) * 20) })
	local normal = CameraMath.new()
	run(normal, state(), false, 60)
	local a, b = 0, 0
	for _ = 1, 30 do
		CameraMath.update(cam, Config, s, false, DT)
		CameraMath.update(normal, Config, s, false, DT)
	end
	a, b = math.abs(cam.yaw - yaw0), math.abs(normal.yaw)
	H.ok(a < b * 0.8, ("retour après chute pas plus doux : %.1f° contre %.1f°"):format(math.deg(a), math.deg(b)))
	run(cam, s, false, 300)
	H.ok(math.abs(cam.yaw - math.rad(120)) < math.rad(1), "cap non rejoint après le relevé")
end)

-- 4. Saut et réception --------------------------------------------------------------------------------------------------
H.test("saut : recul en l'air, puis retour continu à la réception (pas de marche)", function()
	local cam = CameraMath.new()
	local ground = run(cam, state(), false, 200)
	local air = run(cam, state({ grounded = false, airTime = 1 }), false, 120)
	H.ok(air.distance > ground.distance + 1 and air.height > ground.height + 0.5, "pas de recul en l'air")
	-- réception : la cible ne retombe pas d'un coup, la part « en l'air » redescend en airReturnTime
	local prev = air
	local maxAccel, prevStep = 0, 0
	for _ = 1, 90 do
		local o = CameraMath.update(cam, Config, state(), false, DT)
		local step = o.height - prev.height
		maxAccel = math.max(maxAccel, math.abs(step - prevStep) / DT / DT)
		prevStep = step
		prev = o
	end
	H.ok(math.abs(prev.height - ground.height) < 0.05, "hauteur non revenue après la réception")
	H.ok(maxAccel < 40, ("à-coup de hauteur à la réception : %.0f studs/s²"):format(maxAccel))
end)

-- 5. Amortissement vertical ---------------------------------------------------------------------------------------------
H.test("bosses : une marche de 1,5 stud est lissée, le retard vertical reste borné, téléportation sans traînée", function()
	local cam = CameraMath.new()
	run(cam, state(), false, 60)
	local o = CameraMath.update(cam, Config, state({ pos = V.new(0, 1.5, 0) }), false, DT)
	H.ok(o.focusLift < -1.2, "la marche n'est pas amortie (le point visé a sauté avec le skieur)")
	o = run(cam, state({ pos = V.new(0, 1.5, 0) }), false, 120)
	H.ok(math.abs(o.focusLift) < 0.02, "le point visé ne rejoint pas le skieur")
	o = CameraMath.update(cam, Config, state({ pos = V.new(0, 12, 0) }), false, DT)
	H.ok(math.abs(o.focusLift) <= Config.camera.verticalMaxLag + 1e-6, "retard vertical au-delà de la borne")
	o = CameraMath.update(cam, Config, state({ pos = V.new(0, 500, 0) }), false, DT)
	H.ok(math.abs(o.focusLift) < 0.5, "traînée après une téléportation")
	-- état sans position (autre joueur approximé) : pas d'erreur, aucun décalage
	local bare = state()
	bare.pos = nil
	H.eq(CameraMath.update(CameraMath.new(), Config, bare, false, DT).focusLift, 0, "focusLift sans position")
end)

-- 6. Relief : jamais dans le terrain ------------------------------------------------------------------------------------
H.test("relief : dans une pente de 35° la caméra est relevée au-dessus du sol, sans être rapprochée", function()
	local slope = math.tan(math.rad(35))
	local function groundAt(_x: number, z: number): number
		return slope * z -- le sol monte derrière le skieur (qui descend vers -Z)
	end
	for _, reduced in { false, true } do
		local cam = CameraMath.new()
		local s = state({ speed = 80, vel = V.new(0, -80 * math.sin(math.rad(35)), -80 * math.cos(math.rad(35))) })
		local px, py, pz, tx, ty, tz
		for _ = 1, 240 do
			local o = CameraMath.update(cam, Config, s, reduced, DT)
			px, py, pz, tx, ty, tz = CameraMath.place(cam, Config, o, 0, 1.5, 0, nil, groundAt, reduced, DT)
		end
		local clearance = py - groundAt(px, pz)
		H.ok(clearance >= Config.camera.hardClearance - 1e-6, ("caméra à %.2f stud du sol"):format(clearance))
		H.ok(clearance >= Config.camera.groundClearance - 0.3, ("garde établie %.2f sous la garde visée"):format(clearance))
		local dist = math.sqrt((px - tx) ^ 2 + (py - ty) ^ 2 + (pz - tz) ^ 2)
		H.ok(dist >= cam.distance - 1e-6, "la caméra a été rapprochée au lieu d'être relevée")
	end
end)

H.test("relief : plancher dur garanti dès la première image, et à chaque image d'un demi-tour sur place", function()
	local slope = math.tan(math.rad(30))
	local function groundAt(x: number, _z: number): number
		return slope * x
	end
	local cam = CameraMath.new()
	local worst = math.huge
	for i = 1, 360 do
		local yaw = i * math.rad(2) -- 120°/s : la caméra balaie la pente
		local s = state({ yaw = yaw, speed = 4, vel = V.new(-math.sin(yaw) * 4, 0, -math.cos(yaw) * 4) })
		local o = CameraMath.update(cam, Config, s, false, DT)
		local px, py = CameraMath.place(cam, Config, o, 0, 1.5, 0, nil, groundAt, false, DT)
		worst = math.min(worst, py - groundAt(px, 0))
	end
	H.ok(worst >= Config.camera.hardClearance - 1e-6, ("garde mini %.2f stud"):format(worst))
	-- première image d'une caméra neuve, pente de 40° qui monte droit derrière le skieur : le lissage n'a pas eu le
	-- temps de relever la caméra, seul le plancher dur la sort du terrain
	local steep = math.tan(math.rad(40))
	local c1 = CameraMath.new()
	local o1 = CameraMath.update(c1, Config, state(), false, DT)
	local qx, qy, qz = CameraMath.place(c1, Config, o1, 0, 1.5, 0, nil, function(_x: number, z: number): number
		return steep * z
	end, false, DT)
	H.ok(qx == qx and qy - steep * qz >= Config.camera.hardClearance - 1e-6, ("première image : caméra à %.2f stud du sol"):format(qy - steep * qz))
	-- sans relief connu (rayon dans le vide) : aucune erreur, aucun relèvement
	local c2 = CameraMath.new()
	local o = CameraMath.update(c2, Config, state(), false, DT)
	local _, py = CameraMath.place(c2, Config, o, 0, 1.5, 0, nil, function()
		return nil
	end, false, DT)
	H.eq(c2.lift, 0, "relèvement sans relief")
	H.ok(py == py, "position non finie")
end)

-- 7. Obstacles ----------------------------------------------------------------------------------------------------------
H.test("obstacles : rapprochement immédiat, jamais dans l'obstacle, retour lent ; obstacle fin ignoré", function()
	local cam = CameraMath.new()
	H.eq(CameraMath.occlude(cam, Config, 16, nil, DT), 16, "distance libre")
	local d = CameraMath.occlude(cam, Config, 16, 7, DT)
	H.ok(math.abs(d - (7 - Config.camera.occludeMargin)) < 1e-6, "rapprochement non immédiat")
	local d2 = CameraMath.occlude(cam, Config, 16, nil, DT)
	H.ok(d2 > d and d2 - d <= Config.camera.occludeReleaseSpeed * DT + 1e-6, "retour trop rapide")
	local t = 0
	while CameraMath.occlude(cam, Config, 16, nil, DT) < 16 and t < 5 do
		t += DT
	end
	H.ok(t > 0.5 and t < 2, ("retour en %.2f s"):format(t))
	H.ok(CameraMath.occlude(cam, Config, 16, 0.1, DT) >= Config.camera.minDistance, "sous la distance minimale")
	H.ok(CameraMath.occlude(CameraMath.new(), Config, 16, 0 / 0, 0 / 0) == 16, "entrées non finies")
	H.ok(CameraMath.blocksView(Config, true, 0, 0), "le terrain doit bloquer")
	H.ok(not CameraMath.blocksView(Config, false, 1.5, 1.5), "un tronc ne doit pas rapprocher la caméra")
	H.ok(not CameraMath.blocksView(Config, false, 30, 0.5), "une barrière fine ne doit pas rapprocher la caméra")
	H.ok(CameraMath.blocksView(Config, false, 12, 10), "un bâtiment doit bloquer")
end)

H.test("entrée en glisse : fondu en S depuis la caméra précédente, terminé en enterBlendTime", function()
	local d = Config.camera.enterBlendTime
	H.ok(d > 0.2 and d < 1, "durée du fondu d'entrée")
	H.eq(CameraMath.enterWeight(Config, 0), 0, "poids initial")
	H.eq(CameraMath.enterWeight(Config, d), 1, "poids final")
	H.eq(CameraMath.enterWeight(Config, 0 / 0), 1, "temps non fini")
	local prev = 0
	for i = 1, 20 do
		local w = CameraMath.enterWeight(Config, d * i / 20)
		H.ok(w >= prev and w <= 1, "poids non monotone")
		prev = w
	end
	H.ok(CameraMath.enterWeight(Config, d * 0.05) < 0.01, "départ sans douceur")
end)

-- 8. Mode confort -------------------------------------------------------------------------------------------------------
H.test("mode confort : ni roulis, ni FOV, ni secousse, ni anticipation ; réglage « sans vibration » respecté", function()
	local cam = CameraMath.new()
	CameraMath.kick(cam, 1)
	local s = state({ speed = 125, vel = V.new(0, 0, -125), bank = 0.6, yawRate = 2, bumpOffset = 0.5 })
	for _ = 1, 120 do
		local o = CameraMath.update(cam, Config, s, true, DT)
		H.ok(o.shakeX == 0 and o.shakeY == 0 and math.abs(o.roll) < 1e-9, "mouvement parasite en mode confort")
	end
	H.ok(math.abs(cam.look) < 1e-9, "anticipation en mode confort")
	local c2 = CameraMath.new()
	c2.noShake = true
	CameraMath.kick(c2, 1)
	local o = CameraMath.update(c2, Config, s, false, DT)
	H.ok(o.shakeX == 0 and o.shakeY == 0, "vibration malgré le réglage")
	-- secousse bornée hors confort (budget : au plus 0,3 stud)
	local c3 = CameraMath.new()
	CameraMath.kick(c3, 1)
	local m = 0
	for _ = 1, 120 do
		local q = CameraMath.update(c3, Config, s, false, DT)
		m = math.max(m, math.abs(q.shakeX), math.abs(q.shakeY))
	end
	H.ok(m > 0 and m < 0.3, ("secousse %.3f"):format(m))
end)

-- 9. Descentes simulées : stabilité mesurée -----------------------------------------------------------------------------
H.test("descentes : caméra plus stable que l'origine et jamais dans le relief (une piste par couleur, 2 pilotes)", function()
	for _, id in { "verte_ecureuils", "bleue_meleze", "rouge_chamois", "noire_bosses", "freeride_combe" } do
		local t = byId(id)
		for _, pilot in { "expert", "debutant" } do
			local frames = CB.record(cfg, t, "ski", pilot, 1)
			local old = CB.metrics(CB.replay(cfg, frames, "origine", false))
			local new = CB.metrics(CB.replay(cfg, frames, "actuel", false))
			local comfort = CB.metrics(CB.replay(cfg, frames, "actuel", true))
			local what = id .. " " .. pilot
			H.ok(new.minClearance >= Config.camera.hardClearance - 1e-6, ("%s : caméra à %.2f stud du relief"):format(what, new.minClearance))
			H.ok(comfort.minClearance >= Config.camera.hardClearance - 1e-6, what .. " : confort sous le plancher")
			H.ok(new.squeezedShare == 0, what .. " : caméra écrasée contre le skieur")
			H.ok(new.alphaMax <= 45, ("%s : accélération angulaire %.1f rad/s²"):format(what, new.alphaMax))
			H.ok(new.jerkRms <= old.jerkRms * 0.75, ("%s : à-coup %.0f contre %.0f à l'origine"):format(what, new.jerkRms, old.jerkRms))
			H.ok(new.omegaMax <= Config.camera.yawMaxSpeed + 0.6, ("%s : vitesse angulaire %.2f"):format(what, new.omegaMax))
			H.ok(comfort.alphaP99 <= new.alphaP99 + 1e-6 and comfort.omegaP99 <= new.omegaP99 + 1e-6, what .. " : mode confort pas plus calme")
			H.ok(comfort.maxRollDeg < 1e-6 and comfort.maxShake == 0, what .. " : roulis ou secousse en mode confort")
		end
	end
end)

H.test("descentes : la caméra montre mieux la sortie de virage que l'origine (moyenne des pistes rouges)", function()
	local a, b, n = 0, 0, 0
	for _, t in FB.openTracks() do
		if t.difficulty == "red" then
			local frames = CB.record(cfg, t, "ski", "expert", 1)
			a += CB.metrics(CB.replay(cfg, frames, "origine", false)).exitAngleDeg
			b += CB.metrics(CB.replay(cfg, frames, "actuel", false)).exitAngleDeg
			n += 1
		end
	end
	H.ok(n > 0 and b < a, ("angle de sortie %.2f° contre %.2f° à l'origine"):format(b / n, a / n))
end)

H.test("robustesse : entrées non finies, dt extrême, longue durée -> sorties finies, déterministe", function()
	local cam = CameraMath.new()
	local bad = { speed = 0 / 0, vel = V.new(0, 0, 0), pos = V.new(0, 0 / 0, 0), yaw = 0 / 0, yawRate = math.huge, grounded = true, bank = 0 / 0, bumpOffset = 0 / 0, airTime = 0 / 0 }
	for i = 1, 2000 do
		local o = CameraMath.update(cam, Config, if i % 3 == 0 then bad else state({ yaw = i * 0.01 }), i % 2 == 0, if i % 50 == 0 then 5 else DT)
		for _, k in { "yaw", "pitch", "distance", "height", "fov", "roll", "shakeX", "shakeY", "focusLift" } do
			H.ok(o[k] == o[k] and math.abs(o[k]) ~= math.huge, k .. " non fini à l'image " .. i)
		end
		local px, py, pz = CameraMath.place(cam, Config, o, 0, 0, 0, nil, function()
			return 0 / 0
		end, false, 0 / 0)
		H.ok(px == px and py == py and pz == pz, "position non finie")
	end
	local t = byId("verte_petitpas")
	local m1 = CB.run(cfg, t, "ski", "tactile", "actuel", false, 2)
	local m2 = CB.run(cfg, t, "ski", "tactile", "actuel", false, 2)
	H.ok(m1.alphaMax == m2.alphaMax and m1.jerkRms == m2.jerkRms and m1.minClearance == m2.minClearance, "banc caméra non déterministe")
end)

H.finish("glisse_camera")
