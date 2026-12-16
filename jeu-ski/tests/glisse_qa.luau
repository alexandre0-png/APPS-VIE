-- Tests QA (2026-12-14) : cas limites de la logique pure de glisse (GlissePhysics, GlisseInput, GlisseCameraMath,
-- GlisseChrono, GlissePose, GlissePolicy). Complète glisse_physique / glisse_modules / glisse_securite.
-- Les défauts connus non encore corrigés sont signalés par `known(...)` : affichés « DEFAUT CONNU » sans faire
-- échouer la suite si GLISSE_QA_STRICT=0 ; par défaut ils sont des échecs (défauts corrigés le 2026-12-14).
local process = require("@lune/process")
local Terrain = require("./lib/Terrain")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local GlisseInput = require("../src/ReplicatedStorage/Modules/Glisse/GlisseInput")
local CameraMath = require("../src/ReplicatedStorage/Modules/Glisse/GlisseCameraMath")
local Chrono = require("../src/ReplicatedStorage/Modules/Glisse/GlisseChrono")
local Pose = require("../src/ReplicatedStorage/Modules/Glisse/GlissePose")
local Policy = require("../src/ServerScriptService/Glisse/GlissePolicy")
local V = Terrain.V

local STRICT = process.env.GLISSE_QA_STRICT ~= "0" -- strict par défaut depuis la correction des défauts D1/D2 (2026-12-14)
local passed, failed, knownCount = 0, 0, 0
local function check(name: string, cond: boolean, detail: any?)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name .. (if detail ~= nil then " -> " .. tostring(detail) else ""))
	end
end
-- Défaut connu : `cond` = comportement attendu.
local function known(name: string, cond: boolean, detail: any?)
	if cond then
		passed += 1
	elseif STRICT then
		check(name, false, detail)
	else
		knownCount += 1
		print("DEFAUT CONNU : " .. name .. (if detail ~= nil then " -> " .. tostring(detail) else ""))
	end
end

local function f(x: any): boolean
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end
local function fv(v: any): boolean
	return v ~= nil and f(v.X) and f(v.Y) and f(v.Z)
end
local function finiteState(s): boolean
	return fv(s.pos) and fv(s.vel) and f(s.yaw) and f(s.skid) and f(s.edge) and f(s.stability) and f(s.bank) and f(s.speed)
end

-- Générateur pseudo-aléatoire déterministe (pas de Random hors Roblox)
local function newRng(seed: number)
	local state = seed % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	local r = {}
	function r:NextNumber(a: number?, b: number?): number
		state = (state * 48271) % 2147483647
		local u = state / 2147483647
		if a == nil then
			return u
		end
		return (a :: number) + ((b :: number) - (a :: number)) * u
	end
	return r
end

local NO = { steer = 0, tuck = 0, brake = 0, jump = false }
local CAP = Config.world.maxSpeed

-- Pose le skieur au sol sous p0 avec une vitesse dans le sens du lacet.
local function startOn(sample, disc, speed, opts)
	opts = opts or {}
	local ctx = Physics.newContext(Config, V, disc, opts.assist)
	local p0 = opts.pos or V.new(0, 0, 0)
	local g = nil
	for y = 600, -600, -2 do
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

-- Simule ; onStep(t, s, events) peut retourner false pour arrêter.
local function run(ctx, s, sample, input, seconds, dt, onStep)
	local evs = {}
	local t = 0
	while t < seconds - 1e-12 do
		local h = math.min(dt or 1 / 60, seconds - t)
		local inp = if type(input) == "function" then input(t, s) else input
		local e = Physics.step(ctx, s, inp, sample, h)
		for _, ev in e do
			ev.t = t
			table.insert(evs, ev)
		end
		t += h
		if onStep and onStep(t, s, e) == false then
			break
		end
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

-- Plan incliné dont la normale a exactement la composante Y voulue (descend vers -Z).
local function planeWithNormalY(ny: number)
	local nz = math.sqrt(1 - ny * ny)
	local t = nz / ny -- dy/d(-z)
	return Terrain.fromHeight(Config, function(_, z)
		return t * z
	end), t
end

-- 1. Pente exactement à minGroundNormalY -------------------------------------------------------------------------
do
	local limit = Config.world.minGroundNormalY
	for _, case in { { "limite exacte", limit }, { "limite + 1e-4", limit + 1e-4 }, { "limite - 1e-4", limit - 1e-4 } } do
		local label, ny = case[1], case[2]
		local sample = planeWithNormalY(ny)
		local ctx, s = startOn(sample, "ski", 10)
		local okFinite, maxSpeed, maxBelow, nanRec = true, 0, 0, 0
		local _, tanA = planeWithNormalY(ny)
		run(ctx, s, sample, NO, 3, 1 / 60, function(_, st, e)
			okFinite = okFinite and finiteState(st)
			maxSpeed = math.max(maxSpeed, st.vel.Magnitude)
			-- profondeur sous le plan (mesurée verticalement)
			local yPlane = tanA * st.pos.Z
			maxBelow = math.max(maxBelow, yPlane - st.pos.Y)
			nanRec += count(e, "nan_recovered")
			return okFinite
		end)
		check("pente " .. label .. " : état fini", okFinite)
		check("pente " .. label .. " : aucune récupération NaN", nanRec == 0, nanRec)
		-- Sous la limite, la pente est un « mur » : après la chute (stabilité épuisée par les collisions répétées),
		-- crashStep n'applique ni collision avec ce mur ni plafond de vitesse (défaut D1).
		local chk = if ny < limit then known else check
		chk("pente " .. label .. " : plafond de vitesse respecté", maxSpeed <= CAP + 1e-3, maxSpeed)
		chk("pente " .. label .. " : ne s'enfonce pas sous le plan (< 1 stud)", maxBelow < 1, maxBelow)
	end
	-- Lecture directe de la frontière : ny == limite doit être un sol (comparaison stricte `<` dans readGround).
	local sample = planeWithNormalY(limit)
	local ctx, s = startOn(sample, "ski", 0)
	run(ctx, s, sample, NO, 0.2)
	check("pente limite exacte : classée sol (reste au sol 0,2 s)", s.grounded == true and not s.crashed, s.grounded)
	local sampleW = planeWithNormalY(limit - 0.01)
	local ctxW, sW = startOn(sampleW, "ski", 0)
	run(ctxW, sW, sampleW, NO, 0.2)
	check("pente juste sous la limite : classée mur (pas au sol)", sW.grounded == false or sW.crashed, sW.grounded)
end

-- 2. Transition sol -> mur ------------------------------------------------------------------------------------
do
	local WALL_Z = -60
	-- Mur vertical : au-delà de WALL_Z, le rayon renvoie la face du mur (normale +Z).
	local function wallSample(pos)
		if pos.Z < WALL_Z then
			return { position = V.new(pos.X, pos.Y, WALL_Z), normal = V.new(0, 0, 1), snow = "damee" }
		end
		if pos.Y + 3 < 0 or pos.Y - 8 > 0 then
			return nil
		end
		return { position = V.new(pos.X, 0, pos.Z), normal = V.new(0, 1, 0), snow = "damee" }
	end
	for _, case in { { 50, true }, { 20, false } } do
		local speed, expectCrash = case[1], case[2]
		local ctx, s = startOn(wallSample, "ski", speed, { pos = V.new(0, 0, WALL_Z + 20) })
		local minZ, okFinite = math.huge, true
		local evs = run(ctx, s, wallSample, NO, 4, 1 / 60, function(_, st)
			minZ = math.min(minZ, st.pos.Z)
			okFinite = okFinite and finiteState(st)
			return okFinite
		end)
		local label = "mur vertical à " .. speed .. " studs/s"
		check(label .. " : état fini", okFinite)
		check(label .. " : ne traverse pas le mur (< 0,5 stud)", minZ >= WALL_Z - 0.5, minZ)
		if expectCrash then
			check(label .. " : chute", count(evs, "crash") >= 1, count(evs, "crash"))
		else
			check(label .. " : rebond sans chute", count(evs, "crash") == 0 and count(evs, "collide") >= 1, count(evs, "crash"))
		end
		check(label .. " : vitesse finale non dirigée dans le mur", s.vel.Z >= -1e-3, s.vel.Z)
	end
	-- Choc modéré (25 et 30 studs/s, sous crashCollideSpeed) contre un mur ou une rampe à 75° : attendu « rebond
	-- sans chute ». Obtenu : le test de décollage voit le mur devant (sol absent) -> décollage/réception en
	-- boucle, puis la collision renvoie la vitesse vers l'arrière alors que le skieur est « en l'air » -> réception
	-- à 180° -> chute « reception_travers » (défaut D2).
	local tan75w = math.tan(math.rad(75))
	local rampW = Terrain.fromHeight(Config, function(_, z)
		if z > WALL_Z then
			return 0
		end
		return (WALL_Z - z) * tan75w
	end)
	for _, terrain in { { "mur vertical", wallSample }, { "rampe 75°", rampW } } do
		for _, speed in { 25, 30 } do
			local ctx, s = startOn(terrain[2], "ski", speed, { pos = V.new(0, 0, WALL_Z + 20) })
			local evs = run(ctx, s, terrain[2], NO, 3)
			local flicker = count(evs, "takeoff")
			known(terrain[1] .. " à " .. speed .. " studs/s (< crashCollideSpeed) : rebond sans chute", count(evs, "crash") == 0, "crash=" .. count(evs, "crash"))
			known(terrain[1] .. " à " .. speed .. " studs/s : pas de décollages parasites devant le mur (<= 1)", flicker <= 1, "takeoff=" .. flicker)
		end
	end
	-- Rampe à 75° (heightfield, normale Y ~ 0,26 < limite) : traitée comme un mur, on ne la gravit pas.
	local tan75 = math.tan(math.rad(75))
	local ramp = Terrain.fromHeight(Config, function(_, z)
		if z > WALL_Z then
			return 0
		end
		return (WALL_Z - z) * tan75
	end)
	local ctx, s = startOn(ramp, "ski", 40)
	local maxY, okFinite = -math.huge, true
	local evs = run(ctx, s, ramp, { steer = 0, tuck = 1, brake = 0, jump = false }, 4, 1 / 60, function(_, st)
		maxY = math.max(maxY, st.pos.Y)
		okFinite = okFinite and finiteState(st)
		return okFinite
	end)
	check("rampe 75° : état fini", okFinite)
	check("rampe 75° : pas d'escalade (< 6 studs)", maxY < 6, maxY)
	check("rampe 75° : aucune récupération NaN", count(evs, "nan_recovered") == 0)
end

-- 3. dt minuscule ----------------------------------------------------------------------------------------------
do
	local sample = Terrain.slope(Config, 20)
	local ctx, s = startOn(sample, "ski", 20)
	local okFinite = true
	local evs = run(ctx, s, sample, NO, 0.01, 1e-5, function(_, st)
		okFinite = okFinite and finiteState(st)
		return okFinite
	end)
	check("dt 1e-5 : état fini sur 1000 pas", okFinite)
	check("dt 1e-5 : pas de récupération NaN", count(evs, "nan_recovered") == 0)
	check("dt 1e-5 : temps simulé cohérent", math.abs(s.time - 0.01) < 1e-6, s.time)

	-- Cohérence : 0,5 s en pas de 1e-5 vs 1/60
	local c1, s1 = startOn(sample, "ski", 20)
	run(c1, s1, sample, { steer = 0.5, tuck = 0, brake = 0, jump = false }, 0.5, 1e-5)
	local c2, s2 = startOn(sample, "ski", 20)
	run(c2, s2, sample, { steer = 0.5, tuck = 0, brake = 0, jump = false }, 0.5, 1 / 60)
	local dv = math.abs(s1.vel.Magnitude - s2.vel.Magnitude)
	local dp = (s1.pos - s2.pos).Magnitude
	check("dt 1e-5 vs 1/60 : vitesse proche (< 3 %)", dv / math.max(1, s2.vel.Magnitude) < 0.03, dv)
	check("dt 1e-5 vs 1/60 : position proche (< 0,5 stud)", dp < 0.5, dp)

	-- dt sous-normal : ignoré proprement ou avancé sans NaN
	local c3, s3 = startOn(sample, "ski", 20)
	Physics.step(c3, s3, NO, sample, 1e-300)
	check("dt 1e-300 : état fini", finiteState(s3))

	-- Charge d'ollie à dt 1e-5 : maintien 0,2 s puis relâchement -> saut
	local flat = Terrain.slope(Config, 0)
	local c4, s4 = startOn(flat, "ski", 10)
	local e4 = run(c4, s4, flat, function(t)
		return { steer = 0, tuck = 0, brake = 0, jump = t < 0.2 }
	end, 0.25, 1e-5)
	check("dt 1e-5 : ollie déclenché au relâchement", count(e4, "jump") == 1, count(e4, "jump"))
end

-- 4. Simulation longue (10 min) ------------------------------------------------------------------------------
do
	-- Terrain bosselé à pente moyenne 12°, neiges alternées
	local tan12 = math.tan(math.rad(12))
	local snows = { "damee", "glacee", "poudreuse", "bosselee", "fraiche" }
	local sample = Terrain.fromHeight(Config, function(x, z)
		return tan12 * z + 1.5 * math.sin(x * 0.05) * math.cos(z * 0.07) + 0.6 * math.sin(z * 0.31)
	end, function(pos)
		local i = (math.floor(-pos.Z / 300) % #snows) + 1
		return snows[i]
	end)
	for _, disc in { "ski", "snowboard" } do
		local ctx, s = startOn(sample, disc, 5)
		local rng = newRng(1234)
		local cur = { steer = 0, tuck = 0, brake = 0, jump = false, spin = 0 }
		local bad, badDetail = 0, nil
		local frames, nanRec, crashes = 0, 0, 0
		local dtRng = newRng(99)
		local t = 0
		while t < 600 do
			-- commandes changées toutes les ~0,5 s, gaz frein / saut / virages aléatoires
			if frames % 30 == 0 then
				cur = {
					steer = rng:NextNumber(-1, 1),
					tuck = if rng:NextNumber() < 0.5 then 1 else 0,
					brake = if rng:NextNumber() < 0.15 then rng:NextNumber() else 0,
					jump = rng:NextNumber() < 0.1,
					spin = if rng:NextNumber() < 0.05 then rng:NextNumber(-1, 1) else 0,
				}
			end
			local dt = 1 / 60 + dtRng:NextNumber(-0.006, 0.01) -- 60 FPS irrégulier
			local e = Physics.step(ctx, s, cur, sample, dt)
			for _, ev in e do
				if ev.type == "nan_recovered" then
					nanRec += 1
				elseif ev.type == "crash" then
					crashes += 1
				end
			end
			t += dt
			frames += 1
			if not finiteState(s) or math.abs(s.yaw) > math.pi + 1e-9 or s.vel.Magnitude > CAP + 1e-3 or s.stability < -1 - 1e-9 or s.stability > 1 + 1e-9 then
				bad += 1
				badDetail = badDetail or string.format("t=%.1f yaw=%s v=%s stab=%s", t, tostring(s.yaw), tostring(s.vel.Magnitude), tostring(s.stability))
			end
		end
		check(disc .. " 10 min : état toujours fini et borné", bad == 0, badDetail)
		check(disc .. " 10 min : aucune récupération NaN", nanRec == 0, nanRec)
		check(disc .. " 10 min : horloge interne sans dérive (< 1 ms)", math.abs(s.time - t) < 1e-3, s.time - t)
		check(disc .. " 10 min : distance parcourue finie et positive", f(s.distance) and s.distance > 0, s.distance)
		print(string.format("  [info] %s 10 min : %d images, %d chutes, %.0f studs, Z=%.0f", disc, frames, crashes, s.distance, s.pos.Z))
	end

	-- Au repos sur le plat sans commande : aucune micro-dérive en 10 min
	local flat = Terrain.slope(Config, 0)
	local ctx, s = startOn(flat, "ski", 0)
	local p0 = s.pos
	run(ctx, s, flat, NO, 600, 1 / 60)
	check("repos 10 min sur le plat : aucune dérive (< 1e-3 stud)", (s.pos - p0).Magnitude < 1e-3, (s.pos - p0).Magnitude)
	check("repos 10 min : vitesse nulle", s.vel.Magnitude == 0, s.vel.Magnitude)
end

-- 5. Alternance rapide saut / réception ------------------------------------------------------------------------
do
	local flat = Terrain.slope(Config, 0)
	for _, period in { 1, 2, 3 } do
		local ctx, s = startOn(flat, "snowboard", 20)
		local frame = 0
		local jumpWhileAir = 0
		local okFinite = true
		local maxSpeed = 0
		local evs = run(
			ctx,
			s,
			flat,
			function()
				frame += 1
				return { steer = 0, tuck = 0, brake = 0, jump = (math.floor(frame / period) % 2) == 0 }
			end,
			20,
			1 / 60,
			function(_, st, e)
				okFinite = okFinite and finiteState(st)
				maxSpeed = math.max(maxSpeed, math.sqrt(st.vel.X * st.vel.X + st.vel.Z * st.vel.Z))
				for i, ev in e do
					-- un saut doit partir du sol : un « takeoff » suit le « jump » dans la même image
					if ev.type == "jump" and not (e[i + 1] and e[i + 1].type == "takeoff") then
						jumpWhileAir += 1
					end
				end
				return okFinite
			end
		)
		local label = "saut alterné (période " .. period .. " image(s))"
		check(label .. " : état fini", okFinite)
		check(label .. " : des sauts ont lieu", count(evs, "jump") > 3, count(evs, "jump"))
		check(label .. " : chaque saut part du sol", jumpWhileAir == 0, jumpWhileAir)
		check(label .. " : aucune chute sur le plat", count(evs, "crash") == 0, count(evs, "crash"))
		check(label .. " : sauts <= réceptions + 1", count(evs, "jump") <= count(evs, "land") + 1)
		check(label .. " : pas de gain de vitesse horizontale sur le plat (<= v0 + 1)", maxSpeed <= 21 + 1e-6, maxSpeed)
	end
end

-- 6. Chute pendant un saut --------------------------------------------------------------------------------------
do
	local flat = Terrain.slope(Config, 0)
	local ctx, s = startOn(flat, "ski", 45)
	-- ollie chargé
	run(ctx, s, flat, function(t)
		return { steer = 0, tuck = 0, brake = 0, jump = t < 0.3 }
	end, 0.35)
	check("chute en l'air : en vol après l'ollie", s.grounded == false, s.grounded)
	local evs = {}
	local crashedNow = Physics.collide(ctx, s, V.new(0, 0, 1), evs) -- arbre/mur heurté en vol à ~45 studs/s
	check("chute en l'air : collision rapide -> chute", crashedNow and s.crashed, crashedNow)
	check("chute en l'air : événement crash émis une fois", count(evs, "crash") == 1)
	-- double collision pendant la chute : pas de second événement crash
	local evs2 = {}
	Physics.collide(ctx, s, V.new(0, 0, 1), evs2)
	check("chute en l'air : pas de crash en double", count(evs2, "crash") == 0)
	-- spam de la touche saut pendant la chute : pas de relèvement en l'air
	local frame = 0
	local getupAir = 0
	local upAt = nil
	local landDuringCrash, jumpsAfterUp = 0, 0
	local all = run(
		ctx,
		s,
		flat,
		function()
			frame += 1
			return { steer = 0, tuck = 0, brake = 0, jump = upAt == nil and frame % 2 == 0 } -- relâché après relèvement
		end,
		6,
		1 / 60,
		function(t, st, e)
			if count(e, "getup") > 0 then
				if st.pos.Y > 0.5 then
					getupAir += 1
				end
				upAt = t
			end
			if upAt == nil then
				landDuringCrash += count(e, "land")
			else
				jumpsAfterUp += count(e, "jump")
			end
		end
	)
	check("chute en l'air : aucun relèvement en vol", getupAir == 0, getupAir)
	check("chute en l'air : relèvement une fois au sol", count(all, "getup") == 1, count(all, "getup"))
	check("chute en l'air : pas d'événement land pendant la chute", landDuringCrash == 0, landDuringCrash)
	check("chute en l'air : état fini", finiteState(s))
	-- Chute libre en état de chute (falaise) : plafond de vitesse et s.speed (lus par la caméra et le roulé-boulé)
	local cF = Physics.newContext(Config, V, "ski", false)
	local sF = Physics.newState(cF, V.new(0, 500, 0), 0)
	sF.crashed = true
	for _ = 1, 180 do
		Physics.step(cF, sF, NO, function()
			return nil
		end, 1 / 60)
	end
	known("chute libre en état de chute 3 s : plafond de vitesse appliqué", sF.vel.Magnitude <= CAP + 1e-3, sF.vel.Magnitude)
	known("chute libre en état de chute : s.speed à jour", math.abs(sF.speed - math.min(sF.vel.Magnitude, CAP)) < 1e-3, "speed=" .. sF.speed .. " |v|=" .. sF.vel.Magnitude)
	check("chute en l'air : pas d'ollie fantôme au relâchement après le relèvement", jumpsAfterUp == 0, jumpsAfterUp)
end

-- 7. Changement de discipline en pleine glisse (newContext) -----------------------------------------------------
do
	local sample = Terrain.slope(Config, 20)
	-- ski en dérapage fort -> snowboard (état brut, sans la remise à zéro du client)
	local ctx, s = startOn(sample, "ski", 45)
	run(ctx, s, sample, { steer = 0.8, tuck = 0, brake = 1, jump = false }, 0.6)
	local skidBefore = s.skid
	local ctx2 = Physics.newContext(Config, V, "snowboard", false)
	local evs = run(ctx2, s, sample, NO, 0.5)
	check("ski -> snowboard en dérapage : état fini", finiteState(s))
	check("ski -> snowboard : aucune chute provoquée par le changement", count(evs, "crash") == 0, skidBefore)
	-- snowboard en switch, en dérapage maximal, en vol -> ski (le client l'interdit en vol, le moteur doit tenir)
	local c3, s3 = startOn(sample, "snowboard", 40)
	run(c3, s3, sample, { steer = -0.8, tuck = 0, brake = 1, jump = false }, 0.8)
	s3.switch = true
	s3.grounded = false
	s3.pos = s3.pos + V.new(0, 3, 0)
	local c4 = Physics.newContext(Config, V, "ski", false)
	local ok4 = true
	local e4 = run(c4, s3, sample, NO, 3, 1 / 60, function(_, st)
		ok4 = ok4 and finiteState(st)
		return ok4
	end)
	check("snowboard (switch, en vol, dérapage 86°) -> ski : état fini", ok4)
	check("snowboard -> ski : pas de récupération NaN", count(e4, "nan_recovered") == 0)
	-- assistance activée en pleine vitesse (Physics.setAssist, comme le fait le client) : vitesse ramenée au plafond
	local c5, s5 = startOn(Terrain.slope(Config, 30), "ski", 100)
	Physics.setAssist(c5, "strong")
	Physics.step(c5, s5, NO, Terrain.slope(Config, 30), 1 / 60)
	check("assistance activée à 100 studs/s : plafond débutant appliqué", s5.vel.Magnitude <= Config.assist.speedCap + 1e-3, s5.vel.Magnitude)
	-- discipline inconnue refusée
	local okNone = pcall(Physics.newContext, Config, V, "none", false)
	check("newContext(« none ») refusé", not okNone)
end

-- 8. GlissePolicy : checkArrival / requestRestart, entrées extrêmes ----------------------------------------------
do
	local net = Config.net
	local RIDING = { alive = true, discipline = "ski", hasStart = true, sameCharacter = true }
	-- Compatibilité : depuis la reprise, la fenêtre est armée en deux temps (requestRestart puis armRestart).
	local function req(st, now)
		local ok, why, token = Policy.requestRestart(st, now, RIDING, net)
		if ok and Policy.armRestart then
			ok, why = Policy.armRestart(st, token, now, RIDING, net)
		end
		return ok, why
	end
	local st = Policy.newRestartState()
	assert(req(st, 100))
	check("checkArrival distance NaN avant échéance : waiting", Policy.checkArrival(st, 100.5, 0 / 0, net) == "waiting")
	check("checkArrival distance NaN : jamais « arrived »", st.pending ~= nil)
	check("checkArrival distance NaN à l'échéance : missed", Policy.checkArrival(st, 100 + net.restartAllowSeconds, 0 / 0, net) == "missed")
	check("checkArrival après missed : rien en cours", Policy.checkArrival(st, 200, 0, net) == nil)
	-- distance infinie
	local st2 = Policy.newRestartState()
	assert(req(st2, 0))
	check("checkArrival distance inf : waiting", Policy.checkArrival(st2, 0.1, math.huge, net) == "waiting")
	check("checkArrival distance pile au rayon : arrived", Policy.checkArrival(st2, 0.2, net.restartArriveRadius, net) == "arrived")
	-- horloge NaN pendant une fenêtre ouverte : ne doit pas rester « waiting » indéfiniment
	local st3 = Policy.newRestartState()
	assert(req(st3, 0))
	local v3 = Policy.checkArrival(st3, 0 / 0, 1000, net)
	known("checkArrival(now = NaN) : verdict terminal (missed), pas « waiting » sans fin", v3 == "missed", v3)
	-- horloge infinie : requestRestart doit refuser comme pour NaN
	local st4 = Policy.newRestartState()
	local ok4, why4 = Policy.requestRestart(st4, math.huge, RIDING, net)
	known("requestRestart(now = inf) : refusé « invalid » (sinon délai infini, verrou permanent)", not ok4, why4)
	-- info incomplète : pas d'erreur Lua
	local okNil = pcall(Policy.requestRestart, Policy.newRestartState(), 0, {}, net)
	check("requestRestart(info vide) : pas d'erreur", okNil)
	check("collidable(groupes inconnus) = true", Policy.collidable("X", "Y") == true)
	check("groupFor(nil) = Default", Policy.groupFor(nil) == Policy.DEFAULT_GROUP)
end

-- 9. GlisseInput : alternance rapide, dt extrêmes ------------------------------------------------------------------
do
	local st = GlisseInput.new(Config)
	local maxAbs, ok = 0, true
	for i = 1, 6000 do
		local out = GlisseInput.update(st, { left = i % 2 == 0, right = i % 2 == 1, up = i % 3 == 0, down = i % 5 == 0, source = "keyboard" }, 1 / 60)
		maxAbs = math.max(maxAbs, math.abs(out.steer))
		ok = ok and f(out.steer) and f(out.tuck) and f(out.brake) and out.tuck >= 0 and out.brake >= 0
	end
	check("entrée : gauche/droite alternés chaque image -> borné et fini", ok and maxAbs <= 1, maxAbs)
	check("entrée : alternance gauche/droite -> virage quasi nul (< 0,2)", maxAbs < 0.2, maxAbs)
	local st2 = GlisseInput.new(Config)
	local o1 = GlisseInput.update(st2, { right = true }, 1e-5)
	check("entrée : dt 1e-5 -> variation minuscule", math.abs(o1.steer) < 1e-3, o1.steer)
	local o2 = GlisseInput.update(st2, { right = true }, -1)
	local o3 = GlisseInput.update(st2, { right = true }, 0 / 0)
	local o4 = GlisseInput.update(st2, { right = true }, math.huge)
	check("entrée : dt négatif / NaN / inf -> fini et borné", f(o2.steer) and f(o3.steer) and f(o4.steer) and math.abs(o4.steer) <= 1)
	local o5 = GlisseInput.update(GlisseInput.new(Config), { stickX = "a", stickY = {}, brakeTrigger = true, spin = 1e308 }, 1 / 60)
	check("entrée : types invalides -> sortie finie", f(o5.steer) and f(o5.tuck) and f(o5.brake) and o5.spin == 1)
	check("shapeAxis zone morte = 1 : pas de division par zéro", GlisseInput.shapeAxis(1, 1, 1.5) == 0)
	local dx, dy = GlisseInput.touchAxes(Config, 0, 0, 1e6, -1e6)
	check("tactile : doigt très loin (1e6 px) -> rayon 1", f(dx) and f(dy) and math.abs(math.sqrt(dx * dx + dy * dy) - 1) < 1e-6)
end

-- 10. GlisseCameraMath : longue durée et entrées extrêmes ----------------------------------------------------------
do
	local cam = CameraMath.new()
	local rng = newRng(7)
	local ok = true
	for i = 1, 36000 do
		local s = {
			yaw = rng:NextNumber(-10, 10),
			speed = rng:NextNumber(0, 200),
			vel = V.new(rng:NextNumber(-150, 150), rng:NextNumber(-50, 50), rng:NextNumber(-150, 150)),
			grounded = i % 7 ~= 0,
			airTime = rng:NextNumber(0, 3),
			bank = rng:NextNumber(-2, 2),
			crashed = i % 97 == 0,
			bumpOffset = rng:NextNumber(-0.5, 0.5),
		}
		if i % 500 == 0 then
			CameraMath.orbit(cam, Config, rng:NextNumber(-50, 50), rng:NextNumber(-5, 5))
			CameraMath.kick(cam, 0 / 0)
		end
		local o = CameraMath.update(cam, Config, s, i % 2 == 0, 1 / 60)
		ok = ok and f(o.yaw) and f(o.pitch) and f(o.distance) and f(o.fov) and f(o.roll) and f(o.shakeX) and f(o.shakeY)
		ok = ok and math.abs(o.yaw) <= math.pi + 1e-9 and o.fov >= 30 and o.fov <= 110
	end
	check("caméra 10 min (36000 images) aléatoires : sortie finie et bornée", ok)
	local o = CameraMath.update(CameraMath.new(), Config, { yaw = 0 / 0, speed = math.huge, vel = V.new(0, 0, 0), grounded = true, airTime = 0 }, false, -1)
	check("caméra : lacet NaN, vitesse inf, dt négatif -> fini", f(o.yaw) and f(o.fov) and f(o.distance))
	local c2 = CameraMath.new()
	CameraMath.orbit(c2, Config, 1e308, 1e308)
	check("caméra : orbite énorme -> bornée", f(c2.orbitYaw) and f(c2.orbitPitch))
end

-- 11. GlisseChrono : bornes ----------------------------------------------------------------------------------------
do
	local gate = { center = V.new(0, 0, 0), normal = V.new(0, 0, -1), right = V.new(1, 0, 0), halfWidth = 10, halfHeight = 10 }
	check("porte : arrivée pile sur le plan (db = 0) comptée", Chrono.crossed(gate, V.new(0, 1, 1), V.new(0, 1, 0)))
	check("porte : immobile (a = b) non comptée", not Chrono.crossed(gate, V.new(0, 1, 1), V.new(0, 1, 1)))
	local zeroGate = { center = V.new(0, 0, 0), normal = V.new(0, 0, 0), right = V.new(1, 0, 0), halfWidth = 10, halfHeight = 10 }
	check("porte de normale nulle : jamais franchie, sans erreur", not Chrono.crossed(zeroGate, V.new(0, 0, 1), V.new(0, 0, -1)))
	check(
		"porte : coordonnées lointaines (1e6)",
		Chrono.crossed({ center = V.new(1e6, 0, 1e6), normal = V.new(0, 0, -1), right = V.new(1, 0, 0), halfWidth = 10, halfHeight = 10 }, V.new(1e6, 1, 1e6 + 1), V.new(1e6, 1, 1e6 - 1))
	)
	check("format 59,995 s", Chrono.format(59.995) == "1:00.00" or Chrono.format(59.995) == "0:59.99" or Chrono.format(59.995) == "1:00.00", Chrono.format(59.995))
	check("format 3599,999 s", Chrono.format(3599.999) == "60:00.00", Chrono.format(3599.999))
	local okHuge, sHuge = pcall(Chrono.format, 1e300)
	known("format(1e300) : pas d'erreur Lua", okHuge, sHuge)
	-- horloge revenue en arrière : arrivée ignorée
	local c = Chrono.new(Config)
	Chrono.start(c, 100)
	check("arrivée avec horloge antérieure au départ : ignorée", Chrono.finish(c, 50) == nil and c.state == "running")
	-- horloge NaN : ne doit pas empoisonner le meilleur temps
	local c2 = Chrono.new(Config)
	Chrono.start(c2, 0)
	local tNaN = Chrono.finish(c2, 0 / 0)
	known("finish(now = NaN) : ignoré (sinon best = NaN pour toujours)", tNaN == nil and (c2.best == nil or c2.best == c2.best), c2.best)
	-- double arrivée
	local c3 = Chrono.new(Config)
	Chrono.start(c3, 0)
	Chrono.finish(c3, 10)
	check("double arrivée : seconde ignorée", Chrono.finish(c3, 11) == nil and c3.last == 10)
	Chrono.split(c3, 12)
	check("temps intermédiaire après arrivée : ignoré", #c3.splits == 0)
end

-- 12. GlissePose : état partiel, longue durée ---------------------------------------------------------------------
do
	local p = Pose.new()
	local okEmpty, out = pcall(Pose.update, p, Config, {}, "ski", 1 / 60)
	check("pose : état vide -> pas d'erreur", okEmpty, out)
	local okNone, outNone = pcall(Pose.update, Pose.new(), Config, { grounded = true }, "none", 1 / 60)
	check("pose : discipline « none » -> pas d'erreur", okNone and outNone.joints.LeftHip ~= nil)
	local rng = newRng(3)
	local ok = true
	local p2 = Pose.new()
	for i = 1, 36000 do
		local s = {
			tuck = rng:NextNumber(-1, 2),
			jumpCharge = rng:NextNumber(0, 1),
			grounded = i % 5 ~= 0,
			crashed = i % 211 == 0,
			lastImpact = rng:NextNumber(0, 200),
			bumpOffset = rng:NextNumber(-1, 1),
			bank = rng:NextNumber(-3, 3),
			stability = rng:NextNumber(-1, 1),
			skidding = i % 3 == 0,
		}
		local r = Pose.update(p2, Config, s, if i % 2 == 0 then "ski" else "snowboard", 1 / 60)
		ok = ok and f(r.rootDrop) and f(r.crouch) and r.crouch >= 0 and r.crouch <= 1
		for _, j in r.joints do
			ok = ok and f(j[1]) and f(j[2]) and f(j[3])
		end
	end
	check("pose 10 min aléatoire : articulations finies, flexion bornée", ok)
	check("pose : horloge d'oscillation finie après 10 min", f(p2.wobbleT))
end

-- 13. Tour 2 (2026-12-14) : régressions possibles des corrections D1/D2 -----------------------------------------
-- Échantillonneur à couches : simule un raycast vertical (départ pos.Y + probeUp, portée probeUp + probeDown) qui
-- renvoie la face supérieure la plus haute touchée ; un rayon qui part DANS un solide ne le voit pas (comme Roblox).
local function layered(cfg, layers)
	local up, down = cfg.world.probeUp, cfg.world.probeDown
	return function(pos)
		local oy = pos.Y + up
		local best, bestL = nil, nil
		for _, L in layers do
			local top = L.top(pos.X, pos.Z)
			if top ~= nil then
				local bottom = if L.bottom then L.bottom(pos.X, pos.Z) else -math.huge
				local inside = oy < top and oy > bottom
				if not inside and oy >= top and top >= pos.Y - down and (best == nil or top > best) then
					best, bestL = top, L
				end
			end
		end
		if best == nil then
			return nil
		end
		-- normale par différences finies sur la même couche (plate si la couche s'interrompt)
		local e = 0.25
		local x1, x2 = bestL.top(pos.X + e, pos.Z), bestL.top(pos.X - e, pos.Z)
		local z1, z2 = bestL.top(pos.X, pos.Z + e), bestL.top(pos.X, pos.Z - e)
		local n = V.new(0, 1, 0)
		if x1 and x2 and z1 and z2 and math.abs(z1 - z2) < 4 * e and math.abs(x1 - x2) < 4 * e then
			n = V.new(-(x1 - x2) / (2 * e), 1, -(z1 - z2) / (2 * e))
			n = n * (1 / n.Magnitude)
		end
		return { position = V.new(pos.X, best, pos.Z), normal = n, snow = "damee" }
	end
end
local function firstEvent(evs, ty)
	for _, e in evs do
		if e.type == ty then
			return e
		end
	end
	return nil
end
do
	-- 13a. Falaise (chute de 30 studs à z = -50) avec ou sans toit/pont au-dessus de la lèvre (dessous à +6, dessus à +7).
	local EDGE = -50
	local ground = {
		top = function(_, z)
			return if z > EDGE then 0 else -30
		end,
	}
	local roof = {
		top = function(_, z)
			return if z < EDGE + 15 and z > EDGE - 25 then 7 else nil
		end,
		bottom = function()
			return 6
		end,
	}
	local results = {}
	for _, withRoof in { false, true } do
		local sample = layered(Config, if withRoof then { ground, roof } else { ground })
		local ctx, s = startOn(sample, "ski", 40)
		local takeZ, maxAir, vyAtTake = nil, 0, nil
		local evs = run(ctx, s, sample, NO, 3, 1 / 60, function(_, st, e)
			if takeZ == nil and firstEvent(e, "takeoff") then
				takeZ, vyAtTake = st.pos.Z, st.vel.Y
			end
			if not st.grounded then
				maxAir = math.max(maxAir, st.airTime)
			end
		end)
		results[withRoof] = { z = takeZ, vy = vyAtTake, crash = count(evs, "crash"), land = count(evs, "land"), take = count(evs, "takeoff") }
	end
	local a, b = results[false], results[true]
	check("falaise sans toit : décollage", a.z ~= nil, a.z)
	check("falaise sous un pont (dessus 7 studs au-dessus) : décollage quand même", b.z ~= nil, b.z)
	if a.z and b.z then
		check("falaise sous un pont : décollage au plus 3 studs plus loin que sans pont", b.z >= a.z - 3, string.format("sans=%.2f avec=%.2f", a.z, b.z))
		check("falaise sous un pont : décollage pas après la lèvre + 1 stud", b.z >= EDGE - 1 - 40 / 60, b.z)
		check("falaise sous un pont : vitesse verticale au décollage comparable (|dVy| < 3)", math.abs((a.vy or 0) - (b.vy or 0)) < 3, string.format("%.2f / %.2f", a.vy or 0, b.vy or 0))
	end
	-- chute de 30 studs : réception dure attendue dans les deux cas ; le pont ne doit rien changer à l'issue
	check("falaise sous un pont : même issue à la réception que sans pont", a.crash == b.crash, "sans=" .. a.crash .. " avec=" .. b.crash)
	-- lèvre nette : un seul décollage (sinon effets/sons de réception répétés à chaque image)
	-- défaut préexistant (déjà présent avant le tour 1) : décollage anticipé puis réception à l'image suivante, en boucle
	known("falaise sans pont : pas de décollage/réception en boucle à la lèvre (takeoff <= 2)", a.take <= 2, "takeoff=" .. a.take .. " land=" .. a.land)
	known("falaise sous un pont : pas de décollage/réception en boucle à la lèvre (takeoff <= 2)", b.take <= 2, "takeoff=" .. b.take .. " land=" .. b.land)
end
do
	-- 13b. Tremplin (lèvre à +4 sur 12 studs) suivi d'un vide (-30), avec/sans structure au-dessus de la lèvre.
	local K0, KL, KH = -40, 12, 4
	local function kick(z)
		local d = -z
		if d < -K0 then
			return 0
		end
		local u = (d + K0) / KL
		if u <= 1 then
			return KH * (1 - math.cos(u * math.pi / 2)) ^ 1.5
		end
		return -30
	end
	local ground = {
		top = function(_, z)
			return kick(z)
		end,
	}
	local banner = {
		top = function(_, z)
			return if z < K0 - KL + 6 and z > K0 - KL - 20 then KH + 9 else nil
		end,
		bottom = function()
			return KH + 8
		end,
	}
	local vy = {}
	local air = {}
	local takes = {}
	for _, withRoof in { false, true } do
		local sample = layered(Config, if withRoof then { ground, banner } else { ground })
		local ctx, s = startOn(sample, "ski", 60)
		local got, airT = nil, 0
		local evsK = run(ctx, s, sample, NO, 2, 1 / 60, function(_, st, e)
			if got == nil and firstEvent(e, "takeoff") then
				got = st.vel.Y
			end
			if not st.grounded and not st.crashed then
				airT = math.max(airT, st.airTime)
			end
		end)
		vy[withRoof], air[withRoof], takes[withRoof] = got, airT, count(evsK, "takeoff")
	end
	check("tremplin + vide : décollage sans structure", vy[false] ~= nil)
	check("tremplin + vide sous une banderole (+8 au-dessus de la lèvre) : décollage", vy[true] ~= nil)
	known("tremplin + vide : un seul décollage à la lèvre (sans structure)", (takes[false] or 0) <= 1, takes[false])
	print(string.format("  [info] tremplin + vide : décollages %d / %d, temps de vol max %.2f / %.2f s (sans / avec banderole)", takes[false] or 0, takes[true] or 0, air[false], air[true]))
	if vy[false] and vy[true] then
		-- régression du tour 1 : la relance « de plus haut » voit la banderole -> décollage anticipé supprimé,
		-- le skieur suit la lèvre jusqu'au bout et perd de la vitesse
		known(
			"tremplin sous une banderole : impulsion verticale comparable (écart < 15 %)",
			math.abs(vy[true] - vy[false]) <= 0.15 * math.max(1, math.abs(vy[false])),
			string.format("sans=%.2f avec=%.2f", vy[false], vy[true])
		)
	end
end
do
	-- 13c. Seuil landMisalignMinSpeed : réception de travers lente tolérée, rapide sanctionnée.
	local flat = Terrain.slope(Config, 0)
	local thr = Config.world.landMisalignMinSpeed
	check("landMisalignMinSpeed défini et fini (> 3)", f(thr) and thr > 3, thr)
	local function drop(disc, speedT, yawOff)
		local ctx = Physics.newContext(Config, V, disc, false)
		local s = Physics.newState(ctx, V.new(0, 1, 0), yawOff)
		s.grounded = false
		s.vel = V.new(0, -10, -speedT) -- vitesse tangentielle vers -Z, lacet décalé de yawOff
		local evs = run(ctx, s, flat, NO, 0.3)
		return evs, s
	end
	local evs1 = drop("ski", thr - 1, math.rad(90))
	local l1 = firstEvent(evs1, "land")
	check("ski, réception à 90° à " .. (thr - 1) .. " studs/s : pas de chute (toléré)", count(evs1, "crash") == 0, count(evs1, "crash"))
	check("ski, réception lente à 90° : désalignement ignoré (misalign = 0)", l1 ~= nil and l1.misalign == 0, l1 and l1.misalign)
	local evs2 = drop("ski", thr + 1, math.rad(90))
	check("ski, réception à 90° à " .. (thr + 1) .. " studs/s : chute « reception_travers »", (firstEvent(evs2, "crash") or {}).reason == "reception_travers")
	-- réception lente à l'envers (180°) sur le plat : la suite reste finie ; comportement consigné
	local ctx = Physics.newContext(Config, V, "ski", false)
	local s = Physics.newState(ctx, V.new(0, 1, 0), math.pi)
	s.vel = V.new(0, -5, -(thr - 1))
	local okF = true
	local evs3 = run(ctx, s, flat, NO, 3, 1 / 60, function(_, st)
		okF = okF and finiteState(st)
		return okF
	end)
	check("ski, réception lente à l'envers sur le plat (3 s) : état fini", okF)
	local fwd = Physics.yawVector(V, s.yaw)
	print(
		string.format(
			"  [info] ski réception lente à l'envers : %d chute(s), vitesse finale %.1f, cos(lacet, vitesse) = %.2f",
			count(evs3, "crash"),
			s.vel.Magnitude,
			if s.vel.Magnitude > 0.1 then fwd:Dot(s.vel.Unit) else 0
		)
	)
	-- snowboard : réception lente à 180° -> pas de bascule en switch (s.switch inchangé)
	local evs4, s4 = drop("snowboard", thr - 1, math.pi)
	print(string.format("  [info] snowboard réception lente à 180° : %d chute(s), switch = %s", count(evs4, "crash"), tostring(s4.switch)))
end
do
	-- 13d. Impacts obliques contre un mur vertical (composante normale < crashCollideSpeed) : glissade le long du mur.
	local WALL_Z = -60
	local function wallSample(pos)
		if pos.Z < WALL_Z then
			return { position = V.new(pos.X, pos.Y, WALL_Z), normal = V.new(0, 0, 1), snow = "damee" }
		end
		if pos.Y + 3 < 0 or pos.Y - 8 > 0 then
			return nil
		end
		return { position = V.new(pos.X, 0, pos.Z), normal = V.new(0, 1, 0), snow = "damee" }
	end
	local crashCS = Config.disciplines.ski.crashCollideSpeed
	for _, deg in { 20, 45, 70 } do
		local a = math.rad(deg) -- angle entre trajectoire et normale du mur
		local speed = math.min(80, (crashCS - 4) / math.cos(a))
		local ctx, s = startOn(wallSample, "ski", speed, { pos = V.new(0, 0, WALL_Z + 15), yaw = a })
		local minZ, okF = math.huge, true
		local evs = run(ctx, s, wallSample, NO, 2, 1 / 60, function(_, st)
			minZ = math.min(minZ, st.pos.Z)
			okF = okF and finiteState(st)
			return okF
		end)
		local label = string.format("mur oblique %d° à %.0f studs/s (normal %.0f)", deg, speed, speed * math.cos(a))
		check(label .. " : pas de chute", count(evs, "crash") == 0, "crash=" .. count(evs, "crash") .. " " .. tostring((firstEvent(evs, "crash") or {}).reason))
		check(label .. " : pas de décollages parasites (<= 1)", count(evs, "takeoff") <= 1, count(evs, "takeoff"))
		check(label .. " : ne traverse pas (< 0,5 stud)", minZ >= WALL_Z - 0.5, minZ)
		check(label .. " : état fini", okF)
	end
	-- 13e. Coin rentrant (mur z < -60 et mur x < -10), arrivée à 45° à 30 studs/s, puis 60 studs/s (chute).
	local function cornerSample(pos)
		local inZ, inX = pos.Z < WALL_Z, pos.X < -10
		if inZ and (not inX or (WALL_Z - pos.Z) < (-10 - pos.X)) then
			return { position = V.new(pos.X, pos.Y, WALL_Z), normal = V.new(0, 0, 1), snow = "damee" }
		end
		if inX then
			return { position = V.new(-10, pos.Y, pos.Z), normal = V.new(1, 0, 0), snow = "damee" }
		end
		return wallSample(pos)
	end
	for _, speed in { 30, 60 } do
		local ctx, s = startOn(cornerSample, "snowboard", speed, { pos = V.new(10, 0, WALL_Z + 20), yaw = math.rad(45) })
		local minZ, minX, okF = math.huge, math.huge, true
		local evs = run(ctx, s, cornerSample, NO, 4, 1 / 60, function(_, st)
			minZ, minX = math.min(minZ, st.pos.Z), math.min(minX, st.pos.X)
			okF = okF and finiteState(st)
			return okF
		end)
		local label = "coin rentrant à " .. speed .. " studs/s"
		check(label .. " : état fini, aucune récupération NaN", okF and count(evs, "nan_recovered") == 0)
		check(label .. " : ne traverse aucun des deux murs (< 0,5 stud)", minZ >= WALL_Z - 0.5 and minX >= -10.5, string.format("minZ=%.2f minX=%.2f", minZ, minX))
		check(label .. " : vitesse bornée par le plafond", s.vel.Magnitude <= CAP + 1e-3, s.vel.Magnitude)
	end
	-- 13f. Saut (ollie) dans le mur à 30 studs/s : pas de traversée en vol.
	local ctx, s = startOn(wallSample, "ski", 30, { pos = V.new(0, 0, WALL_Z + 12) })
	local minZ = math.huge
	local evs = run(
		ctx,
		s,
		wallSample,
		function(t)
			return { steer = 0, tuck = 0, brake = 0, jump = t < 0.15 }
		end,
		3,
		1 / 60,
		function(_, st)
			minZ = math.min(minZ, st.pos.Z)
		end
	)
	check("ollie dans le mur à 30 studs/s : ne traverse pas (< 0,5 stud)", minZ >= WALL_Z - 0.5, minZ)
	check("ollie dans le mur à 30 studs/s : état fini", finiteState(s))
	print(string.format("  [info] ollie dans le mur : %d chute(s), %d collision(s)", count(evs, "crash"), count(evs, "collide")))
end

print(string.format("glisse_qa : %d réussis, %d échecs, %d défauts connus", passed, failed, knownCount))
if failed > 0 then
	error("tests en échec")
end
