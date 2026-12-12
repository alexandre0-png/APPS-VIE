-- Tests Lune du coeur de course WILD RUSH : AnimalConfig, GameConfig, Rules, Segments.
-- Logique pure : aucun service Roblox. Lancer avec tools/run_tests.sh.
local process = require("@lune/process")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local cfg = require("../src/ReplicatedStorage/WildRush/GameConfig")
local Rules = require("../src/ReplicatedStorage/WildRush/Rules")
local Segments = require("../src/ReplicatedStorage/WildRush/Segments")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local function near(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 1e-6)
end

local animals = AnimalConfig.Animals

-- AnimalConfig : 9 especes, valeurs completes et coherentes
local count = 0
for name, a in pairs(animals) do
	count += 1
	check(name .. " champs numeriques", a.Speed > 0 and a.AngerTime > 0 and a.TameTime > 0 and a.Reward > 0)
	check(
		name .. " zone/rarete",
		-- lot 3 : zones de course actives (Islands) ou regions en sommeil (especes conservees)
		(table.find(cfg.Zones, a.Zone) ~= nil or table.find(cfg.DormantZones, a.Zone) ~= nil)
			and (
				a.Rarity == "Common"
				or a.Rarity == "Uncommon"
				or a.Rarity == "Rare"
				or a.Rarity == "Epic"
				or a.Rarity == "Legendary"
			)
	)
	check(name .. " couleur RGB", type(a.Color) == "table" and #a.Color == 3)
	check(name .. " pouvoir", type(a.Power) == "string" and #a.Power > 0)
	check(name .. " vitesse <= MaxSpeed apres croissance", Rules.speed(a.Speed, 1e6, cfg) <= cfg.MaxSpeed)
end
check("62 especes (31 + 31 originelles des iles 3 a 5)", count == 62)
for name, a in pairs(animals) do
	check(name .. " hauteur de selle", type(a.RideHeight) == "number" and a.RideHeight >= 2 and a.RideHeight < 12)
end
check("monture de depart existe", animals[AnimalConfig.StartingAnimal] ~= nil)
check(
	"destruction: elephant, rhino, gorille",
	animals.Elephant.Breaks and animals.Rhino.Breaks and animals.Gorilla.Breaks
)
check("girafe saute plus haut", Rules.jumpPeak(animals.Giraffe, cfg) > Rules.jumpPeak(animals.Zebra, cfg))
check(
	"rares : recompense > communs de leur zone",
	animals.Elephant.Reward > animals.Buffalo.Reward and animals.Tiger.Reward > animals.Crocodile.Reward
)

-- Vitesse
check("vitesse initiale = base", near(Rules.speed(40, 0, cfg), 40))
check("vitesse croit avec la distance", Rules.speed(40, 2000, cfg) > Rules.speed(40, 0, cfg))
check("vitesse plafonnee par croissance max", near(Rules.speed(40, 1e9, cfg), 40 * (1 + cfg.SpeedGrowthMax)))
check("vitesse plafonnee par MaxSpeed", Rules.speed(70, 1e9, cfg) == cfg.MaxSpeed)
check("distance negative ignoree", near(Rules.speed(40, -500, cfg), 40))
check("approach monte", near(Rules.approach(10, 20, 3), 13))
check("approach ne depasse pas", near(Rules.approach(10, 11, 3), 11))
check("approach descend", near(Rules.approach(10, 0, 4), 6))
check(
	"smoothstep bornes",
	near(Rules.smoothstep(-1), 0) and near(Rules.smoothstep(2), 1) and near(Rules.smoothstep(0.5), 0.5)
)

-- Colere
do
	local a = animals.Zebra
	local v, e = Rules.stepAnger(0, 1, a)
	check("colere +dt", near(v, 1) and not e)
	local v2, e2 = Rules.stepAnger(a.AngerTime - 0.01, 0.02, a)
	check("colere pleine : secousse declenchee et jauge remise a zero", e2 == true and v2 == 0)
	local vb = Rules.stepAnger(0, 4, animals.Buffalo)
	check("buffle (resistance) monte plus lentement", near(vb, 4 * animals.Buffalo.AngerRateMult))
	check("dt negatif ignore", near(Rules.stepAnger(2, -5, a), 2))
	check("ratio 0..1", near(Rules.angerRatio(0, a), 0) and near(Rules.angerRatio(a.AngerTime * 3, a), 1))
	-- Premiere secousse au bout de ~AngerTime secondes ; la jauge repart de zero
	local t, tantrum = 0, false
	local anger = 0
	while not tantrum do
		anger, tantrum = Rules.stepAnger(anger, 1 / 60, a)
		t += 1 / 60
	end
	check("premiere secousse ~ AngerTime", math.abs(t - a.AngerTime) < 0.05 and anger == 0)
	-- 60 s de course : la colere pleine se repete (secousse, remise a zero), la course ne se termine JAMAIS par la colere
	local tantrums, tLeft, maxAnger, endedByAnger, zeroOk = 0, nil, 0, false, true
	anger = 0
	for _ = 1, 60 * 60 do
		tLeft = Rules.stepTantrum(tLeft, 1 / 60)
		if not tLeft then
			local fired
			anger, fired = Rules.stepAnger(anger, 1 / 60, a)
			if fired then
				tantrums += 1
				tLeft = Rules.TANTRUM_TIME
				zeroOk = zeroOk and anger == 0
			end
		else
			zeroOk = zeroOk and anger == 0 -- pendant la secousse : jauge immobile a zero
		end
		maxAnger = math.max(maxAnger, anger)
		if Rules.endReason(false) ~= nil then
			endedByAnger = true
		end
	end
	local period = a.AngerTime + Rules.TANTRUM_TIME
	check(
		"60 s : secousses repetees (une par AngerTime + TANTRUM_TIME)",
		tantrums == math.floor(60 / period) or tantrums == math.floor(60 / period) + 1
	)
	check("60 s : la colere ne depasse jamais AngerTime", maxAnger < a.AngerTime)
	check("secousse : jauge a zero au declenchement et pendant la secousse", zeroOk)
	check("60 s : aucune fin de course par la colere", not endedByAnger)
	check(
		"secousse : duree TANTRUM_TIME ~ 1,2 s, decompte borne",
		Rules.TANTRUM_TIME >= 1
			and Rules.TANTRUM_TIME <= 1.5
			and Rules.stepTantrum(0.5, 1) == nil
			and near(Rules.stepTantrum(1.2, 0.2) :: number, 1.0)
			and Rules.stepTantrum(nil, 1) == nil
			and near(Rules.stepTantrum(1, -3) :: number, 1)
	)
end

-- Lateral
do
	local x, vel = 0, 0
	for _ = 1, 600 do
		x, vel = Rules.stepLateral(x, vel, 1, 1 / 60, cfg)
	end
	check("lateral borne a droite", x == cfg.FieldHalf and vel == 0)
	x, vel = 0, 0
	for _ = 1, 600 do
		x, vel = Rules.stepLateral(x, vel, -1, 1 / 60, cfg)
	end
	check("lateral borne a gauche", x == -cfg.FieldHalf)
	x, vel = Rules.stepLateral(0, 0, 1, 1 / 60, cfg)
	check("acceleration progressive", vel > 0 and vel < cfg.LateralSpeed)
	x, vel = 5, cfg.LateralSpeed
	for _ = 1, 60 do
		x, vel = Rules.stepLateral(x, vel, 0, 1 / 60, cfg)
	end
	check("freinage sans direction", near(vel, 0))
end

-- Saut
do
	check("saut: sol au depart", Rules.jumpHeight(0, 0.7, 7) == 0)
	check("saut: sommet", near(Rules.jumpHeight(0.35, 0.7, 7), 7))
	check("saut: fin", Rules.jumpHeight(0.7, 0.7, 7) == 0 and Rules.jumpHeight(2, 0.7, 7) == 0)
	check("saut: symetrique", near(Rules.jumpHeight(0.2, 0.7, 7), Rules.jumpHeight(0.5, 0.7, 7)))
	check(
		"saut: pic = JumpHeight x (1 + JumpBonus) (girafe x1,3)",
		near(Rules.jumpPeak(animals.Giraffe, cfg), cfg.JumpHeight * 1.3)
	)
	-- le saut franchit tous les obstacles franchissables, jamais les hauts
	for _, kinds in pairs(cfg.Obstacles) do
		for kname, k in pairs(kinds) do
			if k.Jumpable then
				check(kname .. " franchissable par tout animal", cfg.JumpHeight > k.H + 1)
			else
				check(kname .. " haut : non franchissable", Rules.jumpPeak(animals.Giraffe, cfg) < k.H)
			end
		end
	end
end

-- Lasso : portee, etat, cooldown
do
	local st = { Active = true, Taming = false, LastTame = -100 }
	local ok, why, dist = Rules.lassoCheck(st, 0, 0, 0, -10, 0, cfg)
	check("capture a portee acceptee", ok and why == nil and near(dist, 10))
	ok, why = Rules.lassoCheck(st, 0, 0, 0, -(cfg.LassoRange + 0.5), 0, cfg)
	check("capture hors portee refusee", not ok and why == "out_of_range")
	ok = Rules.lassoCheck(st, 0, 0, 0, -cfg.LassoRange, 0, cfg)
	check("capture pile a la portee acceptee", ok)
	ok, why = Rules.lassoCheck(st, 0, 0, 20, -20, 0, cfg)
	check("portee en 2D (lateral compte)", not ok and why == "out_of_range")
	ok, why = Rules.lassoCheck({ Active = false }, 0, 0, 0, -5, 0, cfg)
	check("capture refusee hors course", not ok and why == "not_active")
	ok, why = Rules.lassoCheck({ Active = true, Taming = true }, 0, 0, 0, -5, 0, cfg)
	check("capture refusee pendant un apprivoisement", not ok and why == "busy")
	ok, why = Rules.lassoCheck({ Active = true, LastTame = 10 }, 0, 0, 0, -5, 10.1, cfg)
	check("capture refusee en cooldown", not ok and why == "cooldown")
	ok = Rules.lassoCheck({ Active = true, LastTame = 10 }, 0, 0, 0, -5, 10 + cfg.LassoCooldown + 0.01, cfg)
	check("capture acceptee apres cooldown", ok)
	ok, why = Rules.lassoCheck({ Active = true }, 0, 0, 0 / 0, 0, 0, cfg)
	check("coordonnee NaN refusee", not ok and why == "invalid")
end

-- Apprivoisement : duree selon TameTime, progression, rupture
do
	check("duree = TameTime de l'espece", near(Rules.tameDuration(animals.Elephant, cfg), animals.Elephant.TameTime))
	check("rare plus long que commun", Rules.tameDuration(animals.Tiger, cfg) > Rules.tameDuration(animals.Zebra, cfg))
	check("duree minimale", Rules.tameDuration({ TameTime = 0.1 }, cfg) == cfg.MinTameTime)
	check("tame en cours", Rules.tameStep(1, 3, 10, cfg) == "progress")
	check("tame termine", Rules.tameStep(3, 3, 10, cfg) == "done")
	check("pas termine trop tot (anti-instantane)", Rules.tameStep(0, 3, 10, cfg) == "progress")
	check("lasso rompu si trop tendu", Rules.tameStep(1, 3, cfg.LassoLeash + 1, cfg) == "broken")
	check("rupture prioritaire sur la fin", Rules.tameStep(5, 3, cfg.LassoLeash + 1, cfg) == "broken")
	check("recompense premiere decouverte", Rules.captureReward(animals.Zebra, false, cfg) == animals.Zebra.Reward)
	check(
		"recompense reduite ensuite",
		Rules.captureReward(animals.Zebra, true, cfg) == math.floor(animals.Zebra.Reward * cfg.RepeatRewardFactor)
	)
	check("recompense entiere", Rules.captureReward(animals.Zebra, true, cfg) % 1 == 0)
end

-- Scenario complet de lasso : lancer, tenir la duree, rupture si le joueur s'ecarte
do
	local animal = animals.Tiger
	local duration = Rules.tameDuration(animal, cfg)
	local ax, offsetZ = 8, -10
	local x, z, elapsed, result = 0, 0, 0, "progress"
	local steps = 0
	while result == "progress" and steps < 10000 do
		steps += 1
		elapsed += 1 / 60
		z -= 70 / 60 -- le joueur avance ; l'animal suit (laisse) : decalage constant
		result = Rules.tameStep(elapsed, duration, Rules.planarDistance(x, z, ax, z + offsetZ), cfg)
	end
	check("lasso tenu : capture apres TameTime", result == "done" and math.abs(elapsed - duration) < 0.05)
	elapsed, x, result = 0, 0, "progress"
	steps = 0
	while result == "progress" and steps < 10000 do
		steps += 1
		elapsed += 1 / 60
		x = x - 30 / 60 -- le joueur s'ecarte sur le cote
		result = Rules.tameStep(elapsed, duration, Rules.planarDistance(x, z, ax, z + offsetZ), cfg)
	end
	check("lasso rompu si le joueur s'ecarte", result == "broken" and elapsed < duration)
	check(
		"la jauge de colere laisse le temps de capturer",
		animals.Tiger.AngerTime > Rules.tameDuration(animals.Tiger, cfg)
	)
	for name, a in pairs(animals) do
		check(name .. " : colere > duree d'apprivoisement", a.AngerTime > Rules.tameDuration(a, cfg) + 2)
	end
end

-- Obstacles
do
	local fence = { X = 0, Z = -100, W = 8, D = 2, H = 2.5, Breakable = false }
	local rock = { X = 0, Z = -100, W = 7, D = 5, H = 8, Breakable = true }
	check("choc de face", Rules.obstacleHit(0, -100, 0, fence, cfg))
	check("pas de choc loin en Z", not Rules.obstacleHit(0, -120, 0, fence, cfg))
	check("pas de choc lateral", not Rules.obstacleHit(10, -100, 0, fence, cfg))
	check("saut au-dessus de la barriere", not Rules.obstacleHit(0, -100, 3, fence, cfg))
	check("saut insuffisant", Rules.obstacleHit(0, -100, 2, fence, cfg))
	check("rocher trop haut meme en saut", Rules.obstacleHit(0, -100, 7, rock, cfg))
	check(
		"effleurement lateral (rayon joueur)",
		Rules.obstacleHit(5.5, -100, 0, fence, cfg) and not Rules.obstacleHit(6.1, -100, 0, fence, cfg)
	)
	check("elephant detruit rocher", Rules.resolveObstacle(rock, animals.Elephant) == "break")
	check("zebre s'ecrase sur rocher", Rules.resolveObstacle(rock, animals.Zebra) == "crash")
	check(
		"elephant ne detruit pas barriere non destructible",
		Rules.resolveObstacle(fence, animals.Elephant) == "crash"
	)
	check("caisse touchee a portee", Rules.crateTouched(0, -10, { X = 1, Z = -11 }, cfg))
	check("caisse ignoree loin", not Rules.crateTouched(0, -10, { X = 10, Z = -10 }, cfg))
	check("fin: choc", Rules.endReason(true) == "Obstacle")
	check("fin: aucune", Rules.endReason(false) == nil)
	check("fin: la colere pleine n'est pas une raison de fin (secousse)", (Rules.endReason :: any)(false, true) == nil)
end

-- PRNG
do
	local a, b = Segments.newRng(123), Segments.newRng(123)
	local same = true
	for _ = 1, 100 do
		if a:NextNumber() ~= b:NextNumber() then
			same = false
		end
	end
	check("rng deterministe", same)
	local c, d = Segments.newRng(1), Segments.newRng(2)
	check("rng depend de la graine", c:NextNumber() ~= d:NextNumber())
	local r = Segments.newRng(7)
	local okRange = true
	for _ = 1, 1000 do
		local v = r:NextInteger(-1, 1)
		if v < -1 or v > 1 or v ~= math.floor(v) then
			okRange = false
		end
		local f = r:NextNumber()
		if f < 0 or f >= 1 then
			okRange = false
		end
	end
	check("rng bornes", okRange)
end

-- Segments : generation
local function build(seed: number, n: number)
	local gen = Segments.newGenerator(seed, animals, cfg)
	local chain = {}
	for _ = 1, n do
		table.insert(chain, gen:Next())
	end
	return chain
end

do
	local c1, c2 = build(42, 70), build(42, 70) -- 70 segments : couvre les 6 zones de course (ZoneSegments = 10)
	local same = true
	for i = 1, 30 do
		if
			#c1[i].Obstacles ~= #c2[i].Obstacles
			or #c1[i].Crates ~= #c2[i].Crates
			or #c1[i].Animals ~= #c2[i].Animals
		then
			same = false
		end
	end
	check("meme graine => meme piste", same)
	check(
		"geometrie des segments",
		c1[1].StartZ == 0 and c1[1].EndZ == -cfg.SegmentLength and c1[5].StartZ == -4 * cfg.SegmentLength
	)
	check(
		"zones: savane, jungle, glacier, polaire, olympe, grande muraille puis retour a la savane",
		c1[1].Zone == "Savanna"
			and c1[cfg.ZoneSegments + 1].Zone == "Jungle"
			and c1[2 * cfg.ZoneSegments + 1].Zone == "Glacier"
			and c1[3 * cfg.ZoneSegments + 1].Zone == "Polar"
			and c1[4 * cfg.ZoneSegments + 1].Zone == "Olympus"
			and c1[5 * cfg.ZoneSegments + 1].Zone == "GreatWall"
			and c1[6 * cfg.ZoneSegments + 1].Zone == "Savanna"
	)
	check(
		"zoneAt coherent",
		Segments.zoneAt(-10, cfg) == "Savanna"
			and Segments.zoneAt(-(cfg.ZoneSegments * cfg.SegmentLength + 1), cfg) == "Jungle"
	)
	check(
		"indexAt",
		Segments.indexAt(0, cfg) == 0
			and Segments.indexAt(-149.9, cfg) == 0
			and Segments.indexAt(-150, cfg) == 1
			and Segments.indexAt(50, cfg) == 0
	)
	check(
		"laneX symetrique",
		near(Segments.laneX(1, cfg), -Segments.laneX(cfg.LaneCount, cfg)) and near(Segments.laneX(1, cfg), -20)
	)
	check(
		"difficulte croissante et plafonnee",
		Segments.difficulty(0, cfg) == 0
			and Segments.difficulty(10, cfg) < Segments.difficulty(20, cfg)
			and Segments.difficulty(1e6, cfg) == 1
	)

	-- zone : seuls des obstacles / animaux de la zone
	local zoneOk = true
	for _, seg in ipairs(c1) do
		for _, o in ipairs(seg.Obstacles) do
			if not cfg.Obstacles[seg.Zone][o.Kind] then
				zoneOk = false
			end
		end
		for _, an in ipairs(seg.Animals) do
			if animals[an.Name].Zone ~= seg.Zone then
				zoneOk = false
			end
		end
	end
	check("obstacles et animaux par zone", zoneOk)
	check("segment 0 : au moins un animal a apprivoiser (v87 : densite x2 a x4)", #c1[1].Animals >= 1)
	check("segment 0 : premiere rangee apres le depart", c1[1].Rows[1].Dist >= cfg.FirstRowStart)

	-- difficulte : plus d'obstacles et plus de rangees en moyenne tard qu'au debut
	local early, late, earlyRows, lateRows = 0, 0, 0, 0
	local long = build(9, 80)
	for i = 1, 10 do
		early += #long[i].Obstacles
		earlyRows += #long[i].Rows
	end
	for i = 61, 70 do
		late += #long[i].Obstacles
		lateRows += #long[i].Rows
	end
	check("plus d'obstacles avec la difficulte", late > early)
	check("plus de rangees avec la difficulte", lateRows >= earlyRows)
end

-- Aucune configuration impossible : de nombreuses graines, longues pistes
do
	local allOk, firstErr = true, ""
	for seed = 1, 150 do
		local chain = build(seed * 7919, 60)
		local ok, err = Segments.validateChain(chain, cfg)
		if not ok then
			allOk = false
			firstErr = string.format("graine %d : %s", seed, tostring(err))
			break
		end
	end
	check("aucune configuration impossible (150 graines x 60 segments) " .. firstErr, allOk)

	-- bornes dures de la config : maximum d'obstacles par rangee
	local maxBlockedSeen, rowsSeen = 0, 0
	for seed = 1, 40 do
		for _, seg in ipairs(build(seed, 60)) do
			local perRow = {}
			for _, o in ipairs(seg.Obstacles) do
				perRow[o.Z] = (perRow[o.Z] or 0) + 1
			end
			for _, n in pairs(perRow) do
				maxBlockedSeen = math.max(maxBlockedSeen, n)
			end
			rowsSeen += #seg.Rows
		end
	end
	check("au moins MinFreeLanes couloirs libres par rangee", maxBlockedSeen <= cfg.LaneCount - cfg.MinFreeLanes)
	check("des rangees sont bien generees", rowsSeen > 0)

	-- le validateur detecte bien une piste impossible
	local bad = build(5, 3)
	local seg = bad[2]
	local row = seg.Rows[1]
	for lane = 1, cfg.LaneCount do
		table.insert(
			seg.Obstacles,
			{ Kind = "Fence", X = Segments.laneX(lane, cfg), Z = row.Z, W = 8, D = 2, H = 2.5, Lane = lane, Row = 1 }
		)
	end
	check("validateur: rangee totalement bloquee detectee", not (Segments.validateChain(bad, cfg)))
	local bad2 = build(5, 3)
	local row2 = bad2[2].Rows[1]
	for lane = 1, cfg.LaneCount - 1 do
		table.insert(
			bad2[2].Obstacles,
			{ Kind = "Fence", X = Segments.laneX(lane, cfg), Z = row2.Z, W = 8, D = 2, H = 2.5, Lane = lane, Row = 1 }
		)
	end
	check("validateur: moins de MinFreeLanes detecte", not (Segments.validateChain(bad2, cfg)))
	local bad3 = build(5, 3)
	bad3[2].Rows[2] = { Z = bad3[2].Rows[1].Z - 5, Dist = 0, PathLane = 1 }
	check("validateur: rangees trop proches detectees", not (Segments.validateChain(bad3, cfg)))
end

-- Simulation : un bot sans saut, qui suit le couloir libre a vitesse maximale, ne touche aucun obstacle.
do
	local function simulate(seed: number, base: number, startDistance: number)
		local chain = build(seed, 40)
		local obstacles, rows = {}, {}
		for _, seg in ipairs(chain) do
			for _, o in ipairs(seg.Obstacles) do
				table.insert(obstacles, o)
			end
			for _, r in ipairs(seg.Rows) do
				table.insert(rows, r)
			end
		end
		local x, vel, z, dist = 0, 0, 0, startDistance
		local dt = 1 / 60
		local rowIdx = 1
		local endZ = chain[#chain].EndZ + cfg.SegmentLength
		while z > endZ do
			local speed = Rules.speed(base, dist, cfg)
			-- cible : couloir libre de la prochaine rangee (en tenant compte de son epaisseur)
			while rows[rowIdx] and z < rows[rowIdx].Z - 6 do
				rowIdx += 1
			end
			local row = rows[rowIdx]
			local target = row and Segments.laneX(row.PathLane, cfg) or x
			-- commande tout-ou-rien (comme un clavier) avec freinage anticipe pour ne pas depasser la cible
			local delta = target - x
			local braking = vel * vel / (2 * cfg.LateralAccel)
			local dir = 0
			if math.abs(delta) > 0.3 then
				if vel ~= 0 and (delta > 0) ~= (vel > 0) then
					dir = delta > 0 and 1 or -1
				elseif math.abs(delta) > braking + 0.3 then
					dir = delta > 0 and 1 or -1
				end
			end
			x, vel = Rules.stepLateral(x, vel, dir, dt, cfg)
			z -= speed * dt
			dist += speed * dt
			for _, o in ipairs(obstacles) do
				if math.abs(o.Z - z) < 12 and Rules.obstacleHit(x, z, 0, o, cfg) then
					return false, string.format("graine %d choc %s a z=%.0f", seed, o.Kind, z)
				end
			end
		end
		return true, nil
	end
	local allOk, msg = true, ""
	for seed = 1, 12 do
		-- pire cas : vitesse maximale des le debut de piste (tigre au plafond)
		local ok, err = simulate(seed * 31, animals.Tiger.Speed, 1e6)
		if not ok then
			allOk, msg = false, tostring(err)
			break
		end
		local ok2, err2 = simulate(seed * 17, animals.Elephant.Speed, 0)
		if not ok2 then
			allOk, msg = false, tostring(err2)
			break
		end
	end
	check("bot lateral franchit toute la piste sans choc " .. msg, allOk)
	check(
		"temps de manoeuvre suffisant au pire cas",
		cfg.MinRowSpacing / cfg.MaxSpeed * cfg.LateralSpeed
			>= (cfg.LaneWidth - (cfg.LaneWidth - 8) - 2 * cfg.PlayerRadius)
	)
end

-- Recyclage : anneau de segments sans recreation constante
do
	check("anneau = Ahead+Behind+1", Segments.ringSize(cfg) == cfg.SegmentsAhead + cfg.SegmentsBehind + 1)
	check("segment derriere : perime", Segments.isStale(0, 2, cfg) and not Segments.isStale(1, 2, cfg))
	check("rien a generer a l'arret", Segments.needed(0, cfg.SegmentsAhead + 1, cfg) == 0)
	check("a generer apres avance", Segments.needed(1, cfg.SegmentsAhead + 1, cfg) == 1)
	check("generation initiale", Segments.needed(0, 0, cfg) == cfg.SegmentsAhead + 1)

	-- simulation de piste infinie : le nombre de slots n'excede jamais l'anneau + 1, chaque slot est reutilise
	local gen = Segments.newGenerator(11, animals, cfg)
	local slots = {}
	local created, recycled = 0, 0
	local maxSlots = Segments.ringSize(cfg) + 1
	local z = 0
	local overflow = false
	for _ = 1, 20000 do
		z -= 3
		local cur = Segments.indexAt(z, cfg)
		for _ = 1, Segments.needed(cur, gen.Index, cfg) do
			local target
			for _, s in ipairs(slots) do
				if Segments.isStale(s.Index, cur, cfg) then
					target = s
					break
				end
			end
			if target then
				recycled += 1
			elseif #slots < maxSlots then
				target = {}
				table.insert(slots, target)
				created += 1
			else
				overflow = true
				break
			end
			target.Index = gen:Next().Index
		end
	end
	check("anneau jamais depasse (pas de creation continue)", not overflow and #slots <= maxSlots)
	check("slots recycles", recycled > 300 and created <= maxSlots)
	local present = {}
	for _, s in ipairs(slots) do
		present[s.Index] = true
	end
	local cur = Segments.indexAt(z, cfg)
	local covered = true
	for i = cur, cur + cfg.SegmentsAhead do
		if not present[i] then
			covered = false
		end
	end
	check("segments courants et a venir toujours presents", covered)
end

print(string.format("run : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
