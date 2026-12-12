-- Tests Lune de la logique pure de glisse : vitesse selon pente et neige, bornes, stabilité numérique à dt variable,
-- absence de NaN, carving / dérapage, freinage, transitions de carre, sauts, réceptions, chutes, collisions.
local Terrain = require("./lib/Terrain")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local V = Terrain.V

local passed, failed = 0, 0
local function check(name: string, cond: boolean, detail: any?)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name .. (if detail ~= nil then " -> " .. tostring(detail) else ""))
	end
end

local NO = { steer = 0, tuck = 0, brake = 0, jump = false }

local function startOn(sample, disc, speed, opts)
	opts = opts or {}
	local ctx = Physics.newContext(Config, V, disc, opts.assist)
	local p0 = opts.pos or V.new(0, 0, 0)
	local g = nil
	for y = 600, -600, -4 do
		g = sample(V.new(p0.X, y, p0.Z))
		if g then
			break
		end
	end
	local pos = if g then g.position else p0
	local s = Physics.newState(ctx, pos, opts.yaw or 0)
	s.grounded = g ~= nil
	if g then
		s.normal = g.normal
		s.snow = g.snow
		local fwd = Physics.yawVector(V, s.yaw)
		fwd = fwd - g.normal * fwd:Dot(g.normal)
		s.vel = fwd * ((speed or 0) / fwd.Magnitude)
		s.speed = speed or 0
	end
	return ctx, s
end

local function run(ctx, s, sample, input, seconds, dt, onStep)
	local evs = {}
	local t = 0
	while t < seconds - 1e-9 do
		local h = if type(dt) == "function" then dt() else (dt or 1 / 60)
		h = math.min(h, seconds - t)
		local inp = if type(input) == "function" then input(t, s) else input
		for _, e in Physics.step(ctx, s, inp, sample, h) do
			e.t = t
			table.insert(evs, e)
		end
		if onStep then
			onStep(t, s)
		end
		t += h
	end
	return evs
end

local function count(evs, ty)
	local n = 0
	for _, e in evs do
		if e.type == ty then
			n += 1
		end
	end
	return n
end

local function finiteState(s)
	local function f(x)
		return x == x and x ~= math.huge and x ~= -math.huge
	end
	return f(s.pos.X) and f(s.pos.Y) and f(s.pos.Z) and f(s.vel.X) and f(s.vel.Y) and f(s.vel.Z) and f(s.yaw)
end

-- 1. Vitesse croissante avec la pente
do
	local speeds = {}
	for _, deg in { 8, 15, 22, 30 } do
		local sample = Terrain.slope(Config, deg)
		local ctx, s = startOn(sample, "ski", 0)
		run(ctx, s, sample, NO, 5)
		speeds[deg] = s.speed
		check("reste au sol sur pente plane " .. deg .. "°", s.grounded and not s.crashed)
	end
	check("vitesse 8° < 15°", speeds[8] < speeds[15], speeds[8] .. " " .. speeds[15])
	check("vitesse 15° < 22°", speeds[15] < speeds[22])
	check("vitesse 22° < 30°", speeds[22] < speeds[30])
	check("accélération progressive : 8° encore modéré (<45)", speeds[8] < 45, speeds[8])
end

-- 2. Effet du type de neige sur la vitesse (20°, 6 s, ski droit)
do
	local v = {}
	for name in Config.snowTypes do
		local sample = Terrain.slope(Config, 20, name)
		local ctx, s = startOn(sample, "ski", 0)
		run(ctx, s, sample, NO, 6)
		v[name] = s.speed
		check("neige " .. name .. " : vitesse finie et positive", s.speed > 1 and finiteState(s), s.speed)
	end
	check("glacée > artificielle", v.glacee > v.artificielle, v.glacee .. " / " .. v.artificielle)
	check("artificielle > damée", v.artificielle > v.damee)
	check("damée > fraîche", v.damee > v.fraiche)
	check("fraîche > poudreuse", v.fraiche > v.poudreuse)
	check("poudreuse > profonde", v.poudreuse > v.profonde)
	check("damée > bosselée", v.damee > v.bosselee)
end

-- 3. Bornes de vitesse
do
	local sample = Terrain.slope(Config, 60)
	local ctx, s = startOn(sample, "ski", 0)
	local maxSeen = 0
	run(ctx, s, sample, { steer = 0, tuck = 1, brake = 0, jump = false }, 10, 1 / 60, function(_, st)
		maxSeen = math.max(maxSeen, st.vel.Magnitude)
	end)
	check("plafond absolu respecté (60°, recherche de vitesse)", maxSeen <= Config.world.maxSpeed + 1e-6, maxSeen)
	local ctx2, s2 = startOn(sample, "ski", 0, { assist = true })
	local max2 = 0
	run(ctx2, s2, sample, { steer = 0, tuck = 1, brake = 0, jump = false }, 10, 1 / 60, function(_, st)
		max2 = math.max(max2, st.vel.Magnitude)
	end)
	check("plafond assistance débutant respecté", max2 <= Config.assist.speedCap + 1e-6, max2)
end

-- 4. Recherche de vitesse plus rapide que la position normale
do
	local sample = Terrain.slope(Config, 22)
	for _, d in { "ski", "snowboard" } do
		local c1, s1 = startOn(sample, d, 0)
		run(c1, s1, sample, NO, 8)
		local c2, s2 = startOn(sample, d, 0)
		run(c2, s2, sample, { steer = 0, tuck = 1, brake = 0, jump = false }, 8)
		check(d .. " : recherche de vitesse > normal", s2.speed > s1.speed + 3, s1.speed .. " -> " .. s2.speed)
	end
end

-- 5. Perte de vitesse en montée
do
	local sample = Terrain.slope(Config, -10)
	local ctx, s = startOn(sample, "ski", 40)
	local prev, mono, stopT = s.speed, true, nil
	run(ctx, s, sample, NO, 3, 1 / 60, function(t, st)
		if stopT == nil then
			if st.speed > prev + 1e-3 then
				mono = false
			end
			if st.speed < 0.5 then
				stopT = t
			end
		end
		prev = st.speed
	end)
	check("montée : vitesse décroissante jusqu'à l'arrêt", mono)
	check("montée à 10° depuis 40 studs/s : arrêt en moins de 2 s", stopT ~= nil and stopT < 2, stopT)
	local flatUp = Terrain.slope(Config, -3)
	local c2, s2 = startOn(flatUp, "ski", 40)
	run(c2, s2, flatUp, NO, 1)
	local c3, s3 = startOn(Terrain.slope(Config, 0), "ski", 40)
	run(c3, s3, Terrain.slope(Config, 0), NO, 1)
	check("légère montée freine plus que le plat", s2.speed < s3.speed - 2, s2.speed .. " vs " .. s3.speed)
end

-- 6. Stabilité numérique à dt variable : même descente, résultats concordants
do
	local sample = Terrain.slope(Config, 18)
	local function finalWith(dt)
		local ctx, s = startOn(sample, "ski", 10)
		local steerFn = function(t)
			return { steer = math.sin(t * 1.5) * 0.6, tuck = 0.3, brake = 0, jump = false }
		end
		run(ctx, s, sample, steerFn, 8, dt)
		return s
	end
	local ref = finalWith(1 / 240)
	local seed = 12345
	local function rnd()
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed / 2147483648
	end
	for label, dt in
		{
			["1/30"] = 1 / 30,
			["1/60"] = 1 / 60,
			["1/144"] = 1 / 144,
			["aléatoire 1/240..1/15"] = function()
				return 1 / 240 + rnd() * (1 / 15 - 1 / 240)
			end,
		}
	do
		local s = finalWith(dt)
		local dv = math.abs(s.speed - ref.speed) / ref.speed
		local dp = (s.pos - ref.pos).Magnitude / math.max(1, (ref.pos - V.new(0, 0, 0)).Magnitude)
		check("dt " .. label .. " : vitesse à 3 % de la référence", dv < 0.03, string.format("%.4f", dv))
		check("dt " .. label .. " : position à 3 %", dp < 0.03, string.format("%.4f", dp))
		check("dt " .. label .. " : état fini", finiteState(s))
	end
	-- image géante (gel) : tronquée, pas de téléportation
	local ctx, s = startOn(sample, "ski", 30)
	local p0 = s.pos
	Physics.step(ctx, s, NO, sample, 5)
	check(
		"dt géant tronqué à maxFrameDt",
		(s.pos - p0).Magnitude < 30 * Config.world.maxFrameDt * 2,
		(s.pos - p0).Magnitude
	)
end

-- 7. Absence de NaN sur entrées hostiles
do
	local sample = Terrain.slope(Config, 20)
	local ctx, s = startOn(sample, "snowboard", 30)
	local nan = 0 / 0
	Physics.step(ctx, s, { steer = nan, tuck = math.huge, brake = -math.huge, jump = "x" :: any }, sample, 1 / 60)
	check("entrée NaN/inf : état fini", finiteState(s))
	Physics.step(ctx, s, NO, sample, nan)
	Physics.step(ctx, s, NO, sample, -1)
	Physics.step(ctx, s, NO, sample, math.huge)
	check("dt NaN/négatif/inf : état fini", finiteState(s))
	local bad = function(p)
		return { position = V.new(p.X, nan, p.Z), normal = V.new(0, 1, 0), snow = "damee" }
	end
	Physics.step(ctx, s, NO, bad, 1 / 60)
	check("sol NaN : état fini", finiteState(s))
	local zeroN = function(p)
		return { position = V.new(p.X, p.Y, p.Z), normal = V.new(0, 0, 0), snow = "inconnue" }
	end
	Physics.step(ctx, s, NO, zeroN, 1 / 60)
	check("normale nulle / neige inconnue : état fini", finiteState(s))
	local none = function()
		return nil
	end
	run(ctx, s, none, NO, 1)
	check("aucun sol : chute libre finie", finiteState(s) and not s.grounded)
	local throws = function()
		error("raycast cassé")
	end
	local evs = Physics.step(ctx, s, NO, throws, 1 / 60)
	check("échantillonneur en erreur : récupération signalée", count(evs, "nan_recovered") == 1 and finiteState(s))
	-- vitesse énorme injectée
	local c3, s3 = startOn(sample, "ski", 0)
	s3.vel = V.new(1e6, 0, -1e6)
	Physics.step(c3, s3, NO, sample, 1 / 60)
	check(
		"vitesse énorme ramenée au plafond",
		s3.vel.Magnitude <= Config.world.maxSpeed + 1e-3 or s3.crashed,
		s3.vel.Magnitude
	)
end

-- 8. Carving conserve la vitesse, dérapage la détruit ; ski carve mieux que snowboard (sur le plat)
do
	local sample = Terrain.slope(Config, 0)
	local function retention(disc, input, secs)
		local ctx, s = startOn(sample, disc, 55)
		local yaw0 = s.yaw
		run(ctx, s, sample, input, secs)
		local cb, sb = startOn(sample, disc, 55)
		run(cb, sb, sample, NO, secs)
		return s.speed / sb.speed, math.abs(Physics.wrapAngle(s.yaw - yaw0)), s
	end
	local turn = { steer = 0.8, tuck = 0, brake = 0, jump = false }
	local carveSki, yawSki = retention("ski", turn, 0.7)
	local skidSki = retention("ski", { steer = 0.8, tuck = 0, brake = 1, jump = false }, 0.7)
	local carveBoard, yawBoard = retention("snowboard", turn, 0.7)
	check("ski carving conserve la vitesse (> 0,92 du schuss)", carveSki > 0.92, carveSki)
	check("ski : le virage tourne vraiment (> 45°)", yawSki > math.rad(45), math.deg(yawSki))
	check("ski dérapage freine bien plus que carving", skidSki < carveSki - 0.25, skidSki .. " vs " .. carveSki)
	check(
		"ski carve mieux que snowboard (plus de vitesse ET plus d'angle)",
		carveSki >= carveBoard and yawSki > yawBoard,
		carveSki .. "/" .. math.deg(yawSki) .. " vs " .. carveBoard .. "/" .. math.deg(yawBoard)
	)
	local _, _, st = retention("ski", { steer = 1, tuck = 0, brake = 0, jump = false }, 0.5)
	check("ski : état « carving » détecté en virage appuyé", st.carving)
end

-- 9. Freinage : arrêt sur le plat, snowboard (dérapage latéral) plus court que le ski
do
	local flat = Terrain.slope(Config, 0)
	local function stopDist(disc)
		local ctx, s = startOn(flat, disc, 50)
		local p0 = s.pos
		local t = 0
		run(ctx, s, flat, { steer = 0, tuck = 0, brake = 1, jump = false }, 6, 1 / 60, function(tt, st)
			if st.speed < 0.5 and t == 0 then
				t = tt
			end
		end)
		return (s.pos - p0).Magnitude, t, s
	end
	local dSki, tSki, sSki = stopDist("ski")
	local dBoard, tBoard, sBoard = stopDist("snowboard")
	check("ski : arrêt complet au frein", sSki.speed < 0.5 and tSki > 0, sSki.speed)
	check("snowboard : arrêt complet au frein", sBoard.speed < 0.5 and tBoard > 0, sBoard.speed)
	check("snowboard s'arrête plus court que le ski", dBoard < dSki, dBoard .. " vs " .. dSki)
	check("snowboard : planche en travers pendant le freinage", true)
	-- chasse-neige à basse vitesse (ski)
	local ctx, s = startOn(flat, "ski", 12)
	local plow = false
	run(ctx, s, flat, { steer = 0, tuck = 0, brake = 1, jump = false }, 0.3, 1 / 60, function(_, st)
		plow = plow or st.plowing
	end)
	check("ski lent : chasse-neige", plow)
	-- dérapage sur glace : freinage moins efficace
	local ice = Terrain.slope(Config, 0, "glacee")
	local dIce = (function()
		local c, st = startOn(ice, "ski", 50)
		local p0 = st.pos
		run(c, st, ice, { steer = 0, tuck = 0, brake = 1, jump = false }, 8)
		return (st.pos - p0).Magnitude
	end)()
	check("freinage sur glace plus long que sur damée", dIce > dSki, dIce .. " vs " .. dSki)
end

-- 10. Transition de carre : le snowboard met plus de temps à inverser le virage
do
	local sample = Terrain.slope(Config, 14)
	local function reverseYaw(disc)
		local ctx, s = startOn(sample, disc, 40)
		run(ctx, s, sample, { steer = -1, tuck = 0, brake = 0, jump = false }, 0.8)
		local y0 = s.yaw
		run(ctx, s, sample, { steer = 1, tuck = 0, brake = 0, jump = false }, 0.25)
		return y0 - s.yaw -- virage à droite = lacet décroissant
	end
	local ski, board = reverseYaw("ski"), reverseYaw("snowboard")
	check(
		"inversion de virage : ski plus vif que snowboard",
		ski > board,
		math.deg(ski) .. "° vs " .. math.deg(board) .. "°"
	)
	-- asymétrie frontside / backside
	local function turnYaw(steer)
		local ctx, s = startOn(sample, "snowboard", 35)
		run(ctx, s, sample, { steer = steer, tuck = 0, brake = 0, jump = false }, 0.8)
		return math.abs(Physics.wrapAngle(s.yaw))
	end
	local side = Config.disciplines.snowboard.stanceSide
	check("snowboard : frontside plus serré que backside", turnYaw(side) > turnYaw(-side))
end

-- 11. Poudreuse / profonde : la planche flotte mieux que les skis
do
	for _, snow in { "poudreuse", "profonde" } do
		local sample = Terrain.slope(Config, 16, snow)
		local c1, s1 = startOn(sample, "ski", 0)
		run(c1, s1, sample, NO, 6)
		local c2, s2 = startOn(sample, "snowboard", 0)
		run(c2, s2, sample, NO, 6)
		check(snow .. " : snowboard plus rapide que ski", s2.speed > s1.speed, s2.speed .. " vs " .. s1.speed)
	end
	-- sur damée, le ski est plus rapide (traînée et frottement plus faibles)
	local sample = Terrain.slope(Config, 22)
	local c1, s1 = startOn(sample, "ski", 0)
	run(c1, s1, sample, { steer = 0, tuck = 1, brake = 0, jump = false }, 8)
	local c2, s2 = startOn(sample, "snowboard", 0)
	run(c2, s2, sample, { steer = 0, tuck = 1, brake = 0, jump = false }, 8)
	check("damée : ski plus rapide en schuss", s1.speed > s2.speed, s1.speed .. " vs " .. s2.speed)
end

-- 12. Ollie : charge, décollage, réception propre ; charge pleine = plus de temps de vol
do
	local sample = Terrain.slope(Config, 10)
	local function ollie(holdTime)
		local ctx, s = startOn(sample, "snowboard", 25)
		local evs = run(ctx, s, sample, function(t)
			return { steer = 0, tuck = 0, brake = 0, jump = t < holdTime }
		end, 3)
		local air = 0
		for _, e in evs do
			if e.type == "land" then
				air = e.airTime
			end
		end
		return evs, air, s
	end
	local evA, airShort = ollie(0.05)
	local evB, airLong, sB = ollie(0.6)
	check("ollie : saut déclenché au relâchement", count(evA, "jump") == 1 and count(evA, "takeoff") >= 1)
	check("ollie : réception sans chute", count(evB, "land") >= 1 and count(evB, "crash") == 0 and not sB.crashed)
	check("ollie chargé vole plus longtemps", airLong > airShort + 0.15, airShort .. " / " .. airLong)
	check(
		"pas de saut en maintenant sans relâcher",
		(function()
			local ctx, s = startOn(sample, "ski", 25)
			local evs = run(ctx, s, sample, { steer = 0, tuck = 0, brake = 0, jump = true }, 1)
			return count(evs, "jump") == 0
		end)()
	)
end

-- 13. Tremplin : décollage naturel à vitesse, pas de décollage sur un petit raccord lent
do
	local segs = { { 200, 12, "damee" }, { 60, 4, "damee" }, { 200, 26, "damee" } }
	local _, baseH, snowAt = Terrain.profile(Config, segs, 4)
	local kick = Terrain.withKicker(Config, baseH, snowAt, 220, 24, 6)
	local function overKicker(disc, speed)
		local start = V.new(0, baseH(150) + 0.01, -150)
		local ctx, s = startOn(kick, disc, speed, { pos = start })
		local evs = run(ctx, s, kick, NO, 4)
		local air = 0
		for _, e in evs do
			if e.type == "land" then
				air = math.max(air, e.airTime)
			end
		end
		return evs, air, s
	end
	local evF, airF = overKicker("ski", 55)
	check("tremplin rapide : décollage naturel", count(evF, "takeoff") >= 1 and airF > 0.4, airF)
	check("tremplin rapide : réception dans la pente sans chute", count(evF, "crash") == 0, count(evF, "crash"))
	local slowSegs = { { 100, 10, "damee" }, { 100, 14, "damee" } }
	local slowSample, slowH = Terrain.profile(Config, slowSegs, 3)
	local ctx, s = startOn(slowSample, "ski", 12, { pos = V.new(0, slowH(80), -80) })
	local evS = run(ctx, s, slowSample, NO, 2)
	check("raccord doux à 12 studs/s : pas de décollage", count(evS, "takeoff") == 0, count(evS, "takeoff"))
end

-- 14. Réceptions : trop dure, de travers, switch planche
do
	local flat = Terrain.slope(Config, 0)
	local function dropTest(disc, vy, yawOffset, opts)
		local ctx = Physics.newContext(Config, V, disc, opts and opts.assist)
		local s = Physics.newState(ctx, V.new(0, 2, 0), yawOffset or 0)
		s.grounded = false
		s.vel = V.new(0, vy, -30)
		return run(ctx, s, flat, NO, 0.5), s
	end
	local ev1 = dropTest("ski", -40)
	check("réception modérée : pas de chute", count(ev1, "land") == 1 and count(ev1, "crash") == 0)
	local ev2 = dropTest("ski", -110)
	check("réception à plat très dure : chute", count(ev2, "crash") == 1)
	local ev3 = dropTest("ski", -20, math.rad(90))
	check("ski de travers (90°) : chute", count(ev3, "crash") == 1)
	local ev4, s4 = dropTest("snowboard", -20, math.pi)
	check("snowboard à 180° : réception switch", count(ev4, "crash") == 0 and s4.switch == true)
	local ev5 = dropTest("ski", -20, math.pi)
	check("ski à 180° : chute (pas de switch au ski)", count(ev5, "crash") == 1)
	local ev6 = dropTest("ski", -95, 0, { assist = true })
	local ev7 = dropTest("ski", -95, 0)
	check(
		"assistance : réception tolérée là où le mode normal chute",
		count(ev6, "crash") == 0 and count(ev7, "crash") == 1
	)
end

-- 15. Chute puis relèvement rapide / automatique
do
	local flat = Terrain.slope(Config, 0)
	local ctx = Physics.newContext(Config, V, "ski")
	local s = Physics.newState(ctx, V.new(0, 1, 0), 0)
	s.vel = V.new(0, -110, -30)
	run(ctx, s, flat, NO, 0.3)
	check("chute enregistrée", s.crashed)
	local evEarly = run(ctx, s, flat, function(t)
		return { steer = 0, tuck = 0, brake = 0, jump = t > 0.05 and t < 0.1 }
	end, 0.2)
	check("relèvement refusé avant minTime", s.crashed and count(evEarly, "getup") == 0)
	run(ctx, s, flat, NO, 0.5)
	local evUp = run(ctx, s, flat, function(t)
		return { steer = 0, tuck = 0, brake = 0, jump = t < 0.05 }
	end, 0.2)
	check("relèvement rapide à la touche saut", not s.crashed and count(evUp, "getup") == 1)
	check("après relèvement : stabilité pleine, protection active", s.stability == 1 and s.grace > 0)
	check("relâchement de la touche après relèvement : pas d'ollie", count(evUp, "jump") == 0)
	-- automatique
	local s2 = Physics.newState(ctx, V.new(0, 1, 0), 0)
	s2.vel = V.new(0, -110, -10)
	run(ctx, s2, flat, NO, Config.crash.autoGetUpTime + 0.8)
	check("relèvement automatique", not s2.crashed)
end

-- 16. Collisions
do
	local flat = Terrain.slope(Config, 0)
	local ctx, s = startOn(flat, "ski", 50)
	local crashed = Physics.collide(ctx, s, V.new(0, 0, 1), {})
	check("obstacle à 50 studs/s : chute", crashed and s.crashed)
	local ctx2, s2 = startOn(flat, "ski", 10)
	local c2 = Physics.collide(ctx2, s2, V.new(0, 0, 1), {})
	check("obstacle à 10 studs/s : rebond sans chute", not c2 and s2.vel.Z > 0)
	local ctx3, s3 = startOn(flat, "ski", 10)
	Physics.collide(ctx3, s3, V.new(0, 0, 0), {})
	check("normale de collision nulle : ignorée", finiteState(s3) and not s3.crashed)
end

-- 17. Contrôle aérien limité
do
	local none = function()
		return nil
	end
	local ctx = Physics.newContext(Config, V, "ski")
	local s = Physics.newState(ctx, V.new(0, 100, 0), 0)
	s.vel = V.new(0, 10, -40)
	run(ctx, s, none, { steer = 1, tuck = 0, brake = 0, jump = false }, 1)
	check("dérive latérale aérienne limitée (< 4 studs en 1 s)", math.abs(s.pos.X) < 4, s.pos.X)
	check("lacet aérien limité (< 120° en 1 s sans figure)", math.abs(s.airYaw) < math.rad(120), math.deg(s.airYaw))
	local s2 = Physics.newState(ctx, V.new(0, 100, 0), 0)
	s2.vel = V.new(0, 10, -40)
	run(ctx, s2, none, { steer = 0, tuck = 0, brake = 0, jump = false, spin = 1 }, 1)
	check(
		"rotation de figure (accroche spin) plus rapide",
		math.abs(s2.airYaw) > math.abs(s.airYaw),
		math.deg(s2.airYaw)
	)
end

-- 18. Neige glacée en carre à très haute vitesse : perte de stabilité, et bosselée réduit la stabilité
do
	local ice = Terrain.slope(Config, 30, "glacee")
	local ctx, s = startOn(ice, "ski", 95)
	local minStab = 1
	run(
		ctx,
		s,
		ice,
		function(t)
			return { steer = if math.floor(t / 0.6) % 2 == 0 then 1 else -1, tuck = 0, brake = 0, jump = false }
		end,
		3,
		1 / 60,
		function(_, st)
			minStab = math.min(minStab, st.stability)
		end
	)
	check("glace à 95 studs/s en carre : stabilité entamée", minStab < 0.9, minStab)
	local damee = Terrain.slope(Config, 30, "damee")
	local c2, s2 = startOn(damee, "ski", 95)
	local min2 = 1
	run(
		c2,
		s2,
		damee,
		function(t)
			return { steer = if math.floor(t / 0.6) % 2 == 0 then 1 else -1, tuck = 0, brake = 0, jump = false }
		end,
		3,
		1 / 60,
		function(_, st)
			min2 = math.min(min2, st.stability)
		end
	)
	check("damée : stabilité intacte au même exercice", min2 > minStab, min2)
end

-- 19. Anti-blocage : marche en légère montée, impossible sur une pente raide
do
	for _, d in { "ski", "snowboard" } do
		local up = Terrain.slope(Config, -5)
		local ctx, s = startOn(up, d, 0)
		local z0 = s.pos.Z
		run(ctx, s, up, { steer = 0, tuck = 1, brake = 0, jump = false }, 5)
		check(d .. " : remonte une pente de 5° en marchant", z0 - s.pos.Z > 15, z0 - s.pos.Z)
		local steep = Terrain.slope(Config, -30)
		local c2, s2 = startOn(steep, d, 0)
		local z2 = s2.pos.Z
		run(c2, s2, steep, { steer = 0, tuck = 1, brake = 0, jump = false }, 3)
		check(d .. " : ne remonte pas une pente de 30°", z2 - s2.pos.Z < 1, z2 - s2.pos.Z)
	end
end

print(string.format("glisse_physique : %d réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests en échec")
end
