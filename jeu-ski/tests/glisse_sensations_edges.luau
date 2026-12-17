-- Sensations de glisse, cas limites (QA) : relevé après chute (direction tenue, vitesse conservée), état de salto
-- remis à zéro après une chute en l'air, lecture serveur de l'orientation (±90°, 180°, switch, NaN, pente),
-- validation serveur sur un vrai tremplin avec la CFrame écrite comme le client (pente + roulis), salto + vrille +
-- switch combinés, bornes de flipCount / evaluate, commandes de salto (TrickSystem), chiffres de score (valeurs
-- extrêmes). Logique pure, sans API Roblox hors des types CFrame / Vector3 de @lune/roblox.
local roblox = require("@lune/roblox")
local Terrain = require("./lib/Terrain")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local Tricks = require("../src/ReplicatedStorage/Modules/Glisse/GlisseTricks")
local ScoreFx = require("../src/ReplicatedStorage/Modules/Glisse/GlisseScoreFx")
local Pose = require("../src/ReplicatedStorage/Modules/Glisse/GlissePose")
local Validator = require("../src/ServerScriptService/Glisse/FreestyleValidator")
local Policy = require("../src/ServerScriptService/Glisse/GlissePolicy")
local TrickSystem = require("../src/StarterPlayer/StarterPlayerScripts/Glisse/TrickSystem")
local V = Terrain.V
local CFrame, Vector3 = roblox.CFrame, roblox.Vector3
local PI = math.pi
local tc = Config.tricks

local passed, failed = 0, 0
local function check(name: string, cond: boolean, detail: any?)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name .. (if detail ~= nil then " -> " .. tostring(detail) else ""))
	end
end
local function finite(x: any): boolean
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end
local NEUTRAL = { steer = 0, tuck = 0, brake = 0, jump = false }
local function inp(t: any): any
	local r = table.clone(NEUTRAL)
	for k, v in t do
		r[k] = v
	end
	return r
end

-- Chute à grande vitesse sur une pente de `deg`° (vitesse après chute `speed`), puis entrée `input` tenue.
-- Retourne l'instant du relevé et la vitesse juste avant / juste après.
-- pressAfter : la direction n'est appuyée qu'après ce délai (NOUVEL appui) ; nil = tenue depuis la chute
local function crashThenHold(deg: number, speed: number, input: any, duration: number?, pressAfter: number?)
	local ctx = Physics.newContext(Config, V, "ski", "off")
	local slope = Terrain.slope(Config, deg)
	local s = Physics.newState(ctx, V.new(0, 0, 0), 0)
	local g = slope(V.new(0, 5, 0))
	s.pos, s.grounded, s.normal = g.position, true, g.normal
	s.crashed, s.crashTimer = true, 0
	local d = V.new(0, -math.sin(math.rad(deg)), -math.cos(math.rad(deg)))
	s.vel = d * speed
	s.jumpHeldPrev = input.jump == true -- touche tenue depuis avant la chute
	local t, upAt, before, after = 0, nil, nil, nil
	while t < (duration or 3) do
		local b = s.vel.Magnitude
		local i = if pressAfter and t < pressAfter then {} else input
		for _, e in Physics.step(ctx, s, i, slope, 1 / 60) do
			if e.type == "getup" and upAt == nil then
				upAt, before, after = t, b, s.vel.Magnitude
			end
		end
		t += 1 / 60
	end
	return upAt, before, after
end

-- 1. Relevé après chute -----------------------------------------------------------------------------------------------
do
	-- joueur qui tient « avant » (recherche de vitesse) au moment de la chute, en pleine glissade sur 24°
	local upAt, before, after = crashThenHold(24, 44, inp({ tuck = 1 }))
	check(
		"relevé : « avant » tenu depuis la chute ne stoppe pas net une glissade rapide (vitesse perdue au relevé <= getUpMaxSpeed)",
		upAt ~= nil and before ~= nil and after ~= nil and (before - after) <= Config.crash.getUpMaxSpeed + 1e-6,
		string.format("relevé à %.2f s, %.1f -> %.1f studs/s", upAt or -1, before or -1, after or -1)
	)
	local upS, beforeS, afterS = crashThenHold(24, 44, inp({ steer = 1 }))
	check(
		"relevé : virage tenu depuis la chute ne stoppe pas net une glissade rapide",
		upS ~= nil and beforeS ~= nil and afterS ~= nil and (beforeS - afterS) <= Config.crash.getUpMaxSpeed + 1e-6,
		string.format("relevé à %.2f s, %.1f -> %.1f studs/s", upS or -1, beforeS or -1, afterS or -1)
	)
	-- « n'importe quelle direction » : arrière compris
	local upB = crashThenHold(0, 2, inp({ brake = 1 }), 1, 0.3)
	check("relevé : « arrière » (nouvel appui) relève aussi avant le relevé automatique", upB ~= nil and upB < Config.crash.autoGetUpTime - 0.1, upB)
	-- saut : appui franc après minTime -> relevé
	local ctx = Physics.newContext(Config, V, "ski", "off")
	local flat = Terrain.slope(Config, 0)
	local s = Physics.newState(ctx, V.new(0, 0, 0), 0)
	s.grounded, s.crashed, s.vel = true, true, V.new(0, 0, -2)
	local t, up = 0, nil
	while t < 1.2 do
		local pressed = t >= Config.crash.minTime + 0.05 and t < Config.crash.minTime + 0.15
		for _, e in Physics.step(ctx, s, inp({ jump = pressed }), flat, 1 / 60) do
			if e.type == "getup" and up == nil then
				up = t
			end
		end
		t += 1 / 60
	end
	check("relevé : saut après minTime", up ~= nil and up >= Config.crash.minTime and up < Config.crash.minTime + 0.2, up)
	-- jamais en l'air
	local s2 = Physics.newState(ctx, V.new(0, 40, 0), 0)
	s2.grounded, s2.crashed, s2.vel = false, true, V.new(0, 0, -10)
	local airUp = false
	for _ = 1, 20 do
		for _, e in Physics.step(ctx, s2, inp({ tuck = 1, steer = 1 }), flat, 1 / 60) do
			airUp = airUp or e.type == "getup"
		end
	end
	check("relevé : jamais en l'air, même direction tenue", not airUp)
	-- relevé sans ollie parasite au relâchement du saut
	local s3 = Physics.newState(ctx, V.new(0, 0, 0), 0)
	s3.grounded, s3.crashed, s3.vel = true, true, V.new(0, 0, -1)
	s3.crashTimer = Config.crash.minTime
	Physics.step(ctx, s3, inp({ jump = true }), flat, 1 / 60)
	local jumped = false
	for _ = 1, 10 do
		for _, e in Physics.step(ctx, s3, inp({}), flat, 1 / 60) do
			jumped = jumped or e.type == "jump"
		end
	end
	check("relevé au saut : pas d'ollie au relâchement", not s3.crashed and not jumped)
end

-- 2. Salto interrompu par une chute en l'air (collision) : état remis à zéro ----------------------------------------
do
	local ctx = Physics.newContext(Config, V, "ski", "off")
	local flat = Terrain.slope(Config, 0)
	local s = Physics.newState(ctx, V.new(0, 0, 0), 0)
	s.grounded, s.pos, s.vel = false, V.new(0, 0.5, 0), V.new(0, 50, -30)
	local t, hit = 0, false
	local getup = false
	while t < 6 do
		for _, e in Physics.step(ctx, s, inp({ flip = if t < 0.35 then 1 else 0 }), flat, 1 / 60) do
			getup = getup or e.type == "getup"
		end
		t += 1 / 60
		if t > 0.35 and not hit then
			hit = true
			s.vel = V.new(0, s.vel.Y, -40)
			Physics.collide(ctx, s, V.new(0, 0, 1), {}) -- mur en plein salto
		end
	end
	check("chute en plein salto puis relevé : bien relevé", getup and not s.crashed and s.grounded)
	check(
		"chute en plein salto puis relevé : salto remis à 0 (sinon le joueur glisse à l'envers jusqu'au prochain saut)",
		s.flip == 0 and s.flipRate == 0,
		string.format("flip %.0f°, flipRate %.2f", math.deg(s.flip), s.flipRate)
	)
	-- collision douce en l'air (pas de chute) : la rotation continue et la réception est jugée normalement
	local s2 = Physics.newState(ctx, V.new(0, 0, 0), 0)
	s2.grounded, s2.pos, s2.vel = false, V.new(0, 0.5, 0), V.new(0, 70, -30)
	local t2, bumped, land, crash = 0, false, nil, nil
	while t2 < 3 and not s2.grounded do
		for _, e in Physics.step(ctx, s2, inp({ flip = if t2 < 0.65 then 1 else 0 }), flat, 1 / 60) do
			if e.type == "land" then
				land = e
			elseif e.type == "crash" then
				crash = e
			end
		end
		t2 += 1 / 60
		if t2 > 0.3 and not bumped then
			bumped = true
			s2.vel = s2.vel + V.new(3, 0, 0)
			Physics.collide(ctx, s2, V.new(-1, 0, 0), {})
		end
	end
	check("collision douce pendant un salto : pas de chute, salto toujours suivi", crash == nil and land ~= nil and math.abs(land.airFlip) > PI, crash and crash.reason)
end

-- 3. Physique : NaN et entrées extrêmes ----------------------------------------------------------------------------
do
	local ctx = Physics.newContext(Config, V, "snowboard", "off")
	local flat = Terrain.slope(Config, 0)
	local s = Physics.newState(ctx, V.new(0, 0, 0), 0)
	s.grounded, s.pos, s.vel = false, V.new(0, 20, 0), V.new(0, 10, -30)
	for _, bad in { 0 / 0, math.huge, -math.huge, 1e30, -1e30 } do
		Physics.step(ctx, s, inp({ flip = bad, spin = bad }), flat, 1 / 60)
	end
	check("entrée de salto NaN / infinie / énorme : état fini", finite(s.flip) and finite(s.flipRate) and finite(s.airFlip))
	check("vitesse de salto bornée par airFlipRate", math.abs(s.flipRate) <= Config.disciplines.snowboard.airFlipRate + 1e-6, s.flipRate)
	-- état corrompu (vitesse de salto NaN) : récupéré durablement, pas de gel en l'air
	local s2 = Physics.newState(ctx, V.new(0, 0, 0), 0)
	s2.grounded, s2.pos, s2.vel = false, V.new(0, 20, 0), V.new(0, 10, -30)
	s2.flipRate = 0 / 0
	local recovered = 0
	for _ = 1, 5 do
		for _, e in Physics.step(ctx, s2, inp({}), flat, 1 / 60) do
			if e.type == "nan_recovered" then
				recovered += 1
			end
		end
	end
	check("vitesse de salto NaN : récupérée en une fois (pas de gel répété)", recovered <= 1 and finite(s2.flip) and finite(s2.flipRate), recovered)
	-- pose : vitesse de salto NaN / infinie -> flexion finie
	local p = Pose.new()
	local out
	for _, fr in { 0 / 0, math.huge, -math.huge } do
		out = Pose.update(p, Config, { grounded = false, flipRate = fr, tuck = 0, stability = 1 }, "ski", 1 / 60)
	end
	check("pose : vitesse de salto NaN / infinie -> flexion finie", finite(out.crouch) and out.crouch >= 0 and out.crouch <= 1, out.crouch)
	-- réception à la limite de maxLandFlip (sans assistance ni grâce)
	local function landWithFlip(angle: number)
		local c = Physics.newContext(Config, V, "ski", "off")
		local st = Physics.newState(c, V.new(0, 0, 0), 0)
		st.grounded, st.pos, st.vel = false, V.new(0, 0.3, 0), V.new(0, -10, -30)
		st.airTime = 1
		st.flip = angle
		for _ = 1, 10 do
			for _, e in Physics.step(c, st, inp({}), flat, 1 / 60) do
				if e.type == "crash" then
					return e.reason
				elseif e.type == "land" then
					return "ok"
				end
			end
		end
		return "pas de réception"
	end
	local lim = Config.disciplines.ski.maxLandFlip
	check("réception juste sous maxLandFlip : debout", landWithFlip(lim - 0.02) == "ok")
	check("réception juste au-delà de maxLandFlip : chute « reception_salto »", landWithFlip(lim + 0.02) == "reception_salto")
	check("réception à 2π - ε (tour complet) : debout", landWithFlip(2 * PI - 0.02) == "ok")
	check("réception à -2π + ε (frontflip complet) : debout", landWithFlip(-2 * PI + 0.02) == "ok")
end

-- 4. Lecture serveur de l'orientation : positions limites ----------------------------------------------------------
do
	local up = Vector3.yAxis
	local stance = Config.disciplines.snowboard.stance * (Config.disciplines.snowboard.stanceSide or 1)
	local function rootCf(yaw: number, flip: number, bodyYaw: number): any
		return CFrame.new(5, 30, -8) * CFrame.Angles(0, yaw, 0) * CFrame.new(0, 3, 0) * CFrame.Angles(flip, 0, 0) * CFrame.Angles(0, bodyYaw, 0)
	end
	local worst, ok = 0, true
	for _, bodyYaw in { 0, -stance } do
		for _, yaw in { 0, 0.3, PI / 2, -PI / 2, PI - 1e-4, -2.2 } do
			for _, flip in { PI / 2, -PI / 2, PI / 2 + 1e-6, PI / 2 - 1e-6, PI, -PI + 1e-6, 1e-9 } do
				local y, f = Validator.orientation(rootCf(yaw, flip, bodyYaw), bodyYaw, CFrame, up)
				local ey = math.abs(Physics.wrapAngle(y - yaw))
				local ef = math.abs(Physics.wrapAngle(f - flip))
				worst = math.max(worst, ey, ef)
				ok = ok and finite(y) and finite(f) and ey < 1e-3 and ef < 1e-3
			end
		end
	end
	check("orientation : salto à ±90° et 180° (axe avant vertical / à l'envers) -> lacet et salto exacts", ok, worst)
	local y, f = Validator.orientation(rootCf(0.4, 1, 0), 0 / 0, CFrame, up)
	check("orientation : bodyYaw NaN -> valeurs finies", finite(y) and finite(f))
	-- planche en switch : le corps est écrit avec bodyYaw opposé ; le serveur lit lacet + π et salto de signe opposé,
	-- le nombre de tours (valeur absolue) reste le même
	local bodyReg = Policy.bodyYaw(Config, "snowboard")
	local ys, fs = Validator.orientation(rootCf(0.4, 2.0, -bodyReg), bodyReg, CFrame, up)
	check("switch planche : lacet lu = lacet + π", math.abs(Physics.wrapAngle(ys - (0.4 + PI))) < 1e-3, ys)
	check("switch planche : |salto| lu identique", math.abs(math.abs(fs) - 2.0) < 1e-3, fs)
	-- corps posé sur une pente (repère client : haut = normale) : groundPitch (raycast serveur) = angle lu
	if Validator.groundPitch then
		local worstP = 0
		for _, slopeDeg in { -35, -20, 0, 15, 40 } do
			for _, yaw in { 0, 0.7, -2.0 } do
				for _, bodyYaw in { 0, bodyReg } do
					local a = math.rad(slopeDeg)
					-- normale d'une pente qui monte de `a` dans la direction de déplacement (lacet yaw)
					local fwd = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
					local n = Vector3.new(0, math.cos(a), 0) - fwd * math.sin(a)
					local right = fwd:Cross(n).Unit
					local base = CFrame.fromMatrix(Vector3.new(0, 0, 0), right, n)
					local cf = base * CFrame.new(0, 3, 0) * CFrame.Angles(0, 0, 0) * CFrame.Angles(0, bodyYaw, 0)
					local yy, ff = Validator.orientation(cf, bodyYaw, CFrame, up)
					local gp = Validator.groundPitch(n.X, n.Y, n.Z, yy)
					worstP = math.max(worstP, math.abs(Physics.wrapAngle(ff - gp)), math.abs(Physics.wrapAngle(yy - yaw)))
				end
			end
		end
		check("pente : angle lu sur un corps posé = groundPitch (le serveur peut retirer la pente)", worstP < 1e-3, worstP)
	else
		check("pente : Validator.groundPitch présent (pente retirée de la lecture du salto)", false)
	end
end

-- 5. Validation serveur sur un vrai tremplin, CFrame écrite comme le client (pente, roulis, salto, bodyYaw switch) ---
local segs = { { 160, 14, "damee" }, { 40, 4, "artificielle" }, { 220, 32, "damee" } }
local _, baseH, snowAt = Terrain.profile(Config, segs, 4)
local function kicker(kickH: number)
	return function(_, z)
		local d = -z
		local y = baseH(d)
		local u = (d - 180) / 20
		if u > 0 and u < 1 then
			y += kickH * u * u
		end
		return y
	end
end
local function bodyYawOf(disc: string, s: any): number
	if disc ~= "snowboard" then
		return 0
	end
	local d = Config.disciplines.snowboard
	local side = d.stanceSide or 1
	if s.switch then
		side = -side
	end
	return -d.stance * side
end
-- opts : spinTarget (rad), flipTarget (rad), flipDir (+1 / -1), rate (Hz), phase (s)
local function ride(disc: string, kickH: number, speed: number, opts: any)
	local hf = kicker(kickH)
	local sample = Terrain.fromHeight(Config, hf, function(p)
		return snowAt(-p.Z)
	end)
	local ctx = Physics.newContext(Config, V, disc, "off")
	local g = sample(V.new(0, baseH(100) + 1, -100))
	local s = Physics.newState(ctx, g.position, 0)
	s.grounded, s.normal = true, g.normal
	local f = Physics.yawVector(V, 0)
	f = f - g.normal * f:Dot(g.normal)
	s.vel = f * (speed / f.Magnitude)
	local run = Validator.newRun(Config, Tricks, disc, 0, "qa")
	local res = { client = nil :: any, server = nil :: any, rejected = {}, serverCrash = 0, clientCrash = nil :: any }
	local t, nextS = 0, opts.phase or 0
	local bodyReg = Policy.bodyYaw(Config, disc)
	for _ = 1, 420 do
		local air = not s.grounded and not s.crashed
		local spin = if air and (opts.spinTarget or 0) > 0 and math.abs(s.airYaw) < opts.spinTarget - math.rad(15) then 1 else 0
		local flip = if air and (opts.flipTarget or 0) > 0 and math.abs(s.airFlip) < opts.flipTarget - math.rad(50) then (opts.flipDir or 1) else 0
		for _, e in Physics.step(ctx, s, inp({ spin = spin, flip = flip }), sample, 1 / 60) do
			if e.type == "land" and not e.misalignIgnored then
				res.client = Tricks.evaluate(tc, { airTime = e.airTime, airYaw = e.airYaw, airFlip = e.airFlip, switch = e.switch, quality = e.alignQuality })
			elseif e.type == "crash" then
				res.clientCrash = e.reason
			end
		end
		t += 1 / 60
		if t >= nextS then
			nextS = t + 1 / opts.rate
			-- composition exacte de GlisseClient (rendu) : base(pos, droite, haut) * hauteur * salto * corps
			local _, upv, rightv = Physics.frame(ctx, s)
			local base = CFrame.fromMatrix(Vector3.new(s.pos.X, s.pos.Y, s.pos.Z), Vector3.new(rightv.X, rightv.Y, rightv.Z), Vector3.new(upv.X, upv.Y, upv.Z))
			local cf = base * CFrame.new(0, 3, 0) * CFrame.Angles(s.flip or 0, 0, 0) * CFrame.Angles(0, bodyYawOf(disc, s), 0)
			local yaw, flipM = Validator.orientation(cf, bodyReg, CFrame, Vector3.yAxis)
			local gy = hf(s.pos.X, s.pos.Z)
			local gs = sample(V.new(s.pos.X, gy + 3, s.pos.Z))
			local gp = if gs and Validator.groundPitch then Validator.groundPitch(gs.normal.X, gs.normal.Y, gs.normal.Z, yaw) else nil
			for _, e in Validator.runPush(run, { t = t, x = s.pos.X, y = s.pos.Y, z = s.pos.Z, groundY = gy, yaw = yaw, flip = flipM, groundPitch = gp, crashed = s.crashed }) do
				if e.type == "rejected" then
					table.insert(res.rejected, e.reason)
				elseif e.type == "crash" and e.serverDetected then
					res.serverCrash += 1
				end
				if e.trick then
					res.server = e.trick
				end
			end
		end
	end
	return res
end

do
	-- big air et salto simple, échantillonnage serveur dégradé (15 Hz : serveur chargé, réplication lente)
	local runs, bad, examples = 0, 0, {}
	for _, disc in { "ski", "snowboard" } do
		for _, kick in { 10, 14 } do
			for _, ft in { 0, 2 * PI } do
				for k = 0, 9 do
					local r = ride(disc, kick, if ft > 0 then 100 else 90, { flipTarget = ft, rate = 15, phase = k / 150 })
					if r.clientCrash == nil then
						runs += 1
						if r.serverCrash > 0 or #r.rejected > 0 then
							bad += 1
							if #examples < 3 then
								table.insert(examples, string.format("%s tremplin %d salto %s phase %d", disc, kick, tostring(ft > 0), k))
							end
						end
					end
				end
			end
		end
	end
	check(
		"tremplin réel, CFrame client (pente de lèvre et de réception), 15 Hz : aucune chute serveur ni rejet sur un saut propre",
		runs > 0 and bad == 0,
		string.format("%d / %d faux (%s)", bad, runs, table.concat(examples, " ; "))
	)
	-- salto + vrille (+ switch en planche) combinés
	local combos = {
		{ "ski", 2 * PI, 2 * PI, 1, "ski backflip 360" },
		{ "ski", PI, 2 * PI, -1, "ski frontflip 180 (réception de travers attendue côté client)" },
		{ "snowboard", PI, 2 * PI, 1, "planche backflip 180 -> réception switch" },
		{ "snowboard", 2 * PI, 2 * PI, -1, "planche frontflip 360" },
	}
	for _, c in combos do
		local disc, spinT, flipT, dir, label = c[1], c[2], c[3], c[4], c[5]
		local agree, n, detail = 0, 0, ""
		for _, rate in { 20, 30 } do
			for k = 0, 4 do
				local r = ride(disc, 16, 105, { spinTarget = spinT, flipTarget = flipT, flipDir = dir, rate = rate, phase = k / (5 * rate) })
				if r.clientCrash == nil and r.client then
					n += 1
					local sv = r.server
					local same = sv ~= nil and #r.rejected == 0 and r.serverCrash == 0 and math.abs(sv.flips) == math.abs(r.client.flips) and sv.spin == r.client.spin and sv.switch == r.client.switch
					if same then
						agree += 1
					elseif detail == "" then
						detail = string.format(
							"client flips %d spin %d switch %s / serveur %s rejets %d chutes %d",
							r.client.flips,
							r.client.spin,
							tostring(r.client.switch),
							if sv then string.format("flips %d spin %d switch %s", sv.flips, sv.spin, tostring(sv.switch)) else "rien",
							#r.rejected,
							r.serverCrash
						)
					end
				elseif r.clientCrash ~= nil then
					-- chute côté client : le serveur ne doit pas valider de figure
					if r.server ~= nil and r.serverCrash == 0 then
						detail = "client tombé (" .. tostring(r.clientCrash) .. "), serveur a validé une figure"
						n += 1
					end
				end
			end
		end
		if n > 0 then
			check("combiné « " .. label .. " » : serveur d'accord avec le client (tours, vrille, switch)", agree == n, detail)
		end
	end
	-- le signe du salto lu par le serveur s'inverse en switch : le serveur ne doit jamais s'en servir pour le score
	local r = ride("snowboard", 16, 105, { spinTarget = PI, flipTarget = 2 * PI, flipDir = 1, rate = 30 })
	if r.server and r.client and r.client.switch then
		check("switch : points serveur identiques quel que soit le signe lu", r.server.points > 0 and math.abs(r.server.flips) == math.abs(r.client.flips))
	end
end

-- 6. Bornes de flipCount / evaluate --------------------------------------------------------------------------------
do
	local tol = tc.flipTolerance
	check("flipCount : 2π + (tol - ε) -> 1", Tricks.flipCount(tc, 2 * PI + tol - 1e-3) == 1)
	check("flipCount : 2π - (tol - ε) -> 1", Tricks.flipCount(tc, 2 * PI - tol + 1e-3) == 1)
	check("flipCount : 2π + tol + ε -> 0", Tricks.flipCount(tc, 2 * PI + tol + 1e-3) == 0)
	check("flipCount : 2π - tol - ε -> 0", Tricks.flipCount(tc, 2 * PI - tol - 1e-3) == 0)
	check("flipCount : -4π -> -2 (double frontflip)", Tricks.flipCount(tc, -4 * PI) == -2)
	check("flipCount : 0 et petit négatif -> 0", Tricks.flipCount(tc, 0) == 0 and Tricks.flipCount(tc, -0.3) == 0)
	check(
		"flipCount : ±inf, 1e300, chaîne, nil -> 0",
		Tricks.flipCount(tc, math.huge) == 0
			and Tricks.flipCount(tc, -math.huge) == 0
			and Tricks.flipCount(tc, 1e300) == 0
			and Tricks.flipCount(tc, "6.28" :: any) == 0
			and Tricks.flipCount(tc, nil) == 0
	)
	local big = Tricks.evaluate(tc, { airTime = 3.9, airYaw = 6 * PI, airFlip = -4 * PI, grab = "indy", grabHold = 2, switch = true, quality = 1 })
	check("evaluate : 1080 + double frontflip + grab + switch borné à maxTrickScore", big ~= nil and big.points <= tc.maxTrickScore and big.flips == -2, big and big.points)
	local nanF = Tricks.evaluate(tc, { airTime = 1.1, airYaw = 2 * PI, airFlip = 0 / 0, quality = 1 })
	check("evaluate : airFlip NaN -> pas de salto, vrille gardée", nanF ~= nil and nanF.flips == 0 and nanF.spin == 360)
	local noFlip = Tricks.evaluate(tc, { airTime = 1.1, airYaw = 2 * PI, quality = 1 })
	check("evaluate : airFlip absent (ancien appelant) -> flips = 0", noFlip ~= nil and noFlip.flips == 0)
	local sketchy = Tricks.evaluate(tc, { airTime = 1.1, airYaw = 0, airFlip = 2 * PI, quality = 0.1 })
	local clean = Tricks.evaluate(tc, { airTime = 1.1, airYaw = 0, airFlip = 2 * PI, quality = 1 })
	check("evaluate : salto mal reçu -> moins de points", sketchy ~= nil and clean ~= nil and sketchy.points < clean.points)
end

-- 7. Validateur : échantillons simultanés, anciens appelants -----------------------------------------------------
do
	local G = Config.world.gravity
	local function phase(withFlip: boolean, dup: boolean)
		local r = Validator.newRun(Config, Tricks, "ski", 0, "qa")
		local out = {}
		local function push(s)
			for _, e in Validator.runPush(r, s) do
				table.insert(out, e)
			end
			if dup then
				for _, e in Validator.runPush(r, table.clone(s)) do -- même horodatage : ignoré
					table.insert(out, e)
				end
			end
		end
		-- décollage d'une lèvre de 35° à 60 studs/s (vitesse verticale atteignable), réception à plat
		local T, vy, lip = 1.1, G * 1.1 / 2, math.rad(35)
		push({ t = 0, x = 0, y = 0, z = 0, groundY = 0, yaw = 0, flip = if withFlip then lip else nil, groundPitch = lip })
		push({ t = 0.02, x = 0, y = 0, z = -0.6, groundY = 0, yaw = 0, flip = if withFlip then lip else nil, groundPitch = lip })
		for i = 1, math.floor(T * 30) do
			local tt = i / 30
			push({ t = 0.02 + tt, x = 0, y = vy * tt - G * tt * tt / 2, z = -60 * tt, groundY = 0, yaw = Physics.wrapAngle(2 * PI * tt / T), flip = if withFlip then 0 else nil })
		end
		push({ t = 0.02 + T + 0.03, x = 0, y = 0, z = -60 * (T + 0.03), groundY = 0, yaw = 0, flip = if withFlip then 0 else nil, groundPitch = 0 })
		local trick, rej, crash = nil, 0, 0
		for _, e in out do
			trick = trick or e.trick
			rej += if e.type == "rejected" then 1 else 0
			crash += if e.type == "crash" then 1 else 0
		end
		return trick, rej, crash, out
	end
	local _, _, _, dbg = phase(true, false)
	local kinds = {}
	for _, e in dbg do
		table.insert(kinds, e.type .. (if e.reason then ":" .. e.reason else ""))
	end
	local a = phase(true, false)
	local b, rejB, crashB = phase(true, true)
	check("échantillons en double (même instant) : ignorés, même figure", a ~= nil and b ~= nil and a.points == b.points and rejB == 0 and crashB == 0, table.concat(kinds, ","))
	local c, rejC = phase(false, false)
	check("échantillon sans champ flip (ancien appelant) : figure normale, pas de salto", c ~= nil and c.flips == 0 and c.spin == 360 and rejC == 0)
end

-- 8. Commandes de salto (TrickSystem) et noms de figures -----------------------------------------------------------
do
	local Runtime = { spin = 0, grab = nil }
	function Runtime.setSpin(v)
		Runtime.spin = v
	end
	function Runtime.setGrab(g)
		Runtime.grab = g
	end
	local ts = TrickSystem.new(Config, Tricks, Runtime)
	local air = { grounded = false, crashed = false }
	local function flipFor(raw: any, state: any): number
		local i = inp({ steer = raw.steerIn or 0 })
		ts:update(raw, i, state, 1 / 60)
		return i.flip
	end
	check("Figure + arrière en l'air -> backflip (+1)", flipFor({ trick = true, down = true }, air) == 1)
	check("Figure + avant en l'air -> frontflip (-1)", flipFor({ trick = true, up = true }, air) == -1)
	check("Figure + stick arrière (-0,6) -> backflip", flipFor({ trick = true, stickY = -0.6 }, air) == 1)
	check("Figure + stick avant (0,6) -> frontflip", flipFor({ trick = true, stickY = 0.6 }, air) == -1)
	check("Figure + avant ET arrière -> backflip (priorité définie, pas d'oscillation)", flipFor({ trick = true, up = true, down = true }, air) == 1)
	check("arrière sans Figure -> pas de salto", flipFor({ down = true }, air) == 0)
	check("Figure + arrière au sol -> pas de salto", flipFor({ trick = true, down = true }, { grounded = true, crashed = false }) == 0)
	check("Figure + arrière en chute -> pas de salto", flipFor({ trick = true, down = true }, { grounded = false, crashed = true }) == 0)
	check("stick NaN -> pas de salto", flipFor({ trick = true, stickY = 0 / 0 }, air) == 0)
	-- noms
	local d = TrickSystem.describe
	check(
		"nom : Switch Double Frontflip 720 Indy",
		d({ switch = true, flips = -2, spin = 720, grab = "indy" }) == "Switch Double Frontflip 720 Indy",
		d({ switch = true, flips = -2, spin = 720, grab = "indy" })
	)
	check("nom : Backflip seul", d({ flips = 1, spin = 0 }) == "Backflip")
	check("nom : flips absent -> Big air", d({ spin = 0 }) == "Big air")
	-- retours : figure, combo perdu à la chute
	local got, lost = nil, nil
	ts.onTrick = function(trick, info)
		got = { trick = trick, info = info }
	end
	ts.onComboLost = function(v)
		lost = v
	end
	ts:onEvents({ { type = "takeoff" } }, air)
	ts:onEvents({ { type = "land", airTime = 1.1, airYaw = 0, airFlip = -2 * PI, switch = false, alignQuality = 1 } }, air)
	check("onTrick : frontflip annoncé avec son nom et ses points", got ~= nil and got.info.name == "Frontflip" and got.trick.points >= tc.flips[1], got and got.info.name)
	ts:onEvents({ { type = "crash" } }, air)
	check("onComboLost : valeur perdue transmise à la chute", lost ~= nil and lost > 0, lost)
	local again = nil
	ts.onComboLost = function(v)
		again = v
	end
	ts:onEvents({ { type = "crash" } }, air)
	check("deuxième chute sans combo : pas de message « combo perdu »", again == nil, again)
end

-- 9. Chiffres de score : valeurs extrêmes ------------------------------------------------------------------------
do
	local fx = Config.scoreFx
	local p = ScoreFx.newPopup(Config, 1e12, 0)
	check("popup énorme : dernier palier, entier", p.tier == #fx.tiers and p.points == math.floor(p.points))
	check("popup ±inf / NaN -> 0 point", ScoreFx.newPopup(Config, math.huge, 0).points == 0 and ScoreFx.newPopup(Config, 0 / 0, 0).points == 0)
	local a = ScoreFx.popupAt(Config, { points = 10, tier = 1, born = 0 / 0 }, 5)
	check("popup né à NaN : terminé tout de suite (pas de chiffre figé)", a.done == true and finite(a.scale) and finite(a.alpha))
	local b = ScoreFx.popupAt(Config, { points = 10, tier = 99, born = 0 }, 0.1)
	check("popup palier inconnu : taille du palier 1", finite(b.scale) and b.scale > 0)
	local c = ScoreFx.popupAt(Config, ScoreFx.newPopup(Config, 100, 10), 9)
	check("horloge qui recule : état initial borné (alpha 1, montée 0)", c.alpha == 1 and c.rise == 0 and not c.done)
	check("combo : multiplicateur NaN -> « 1 »", (ScoreFx.comboText(2, 0 / 0, 100) or {}).mult == "1")
	check("combo : valeur négative ou NaN -> rien", ScoreFx.comboText(2, 1.25, -5) == nil and ScoreFx.comboText(2, 1.25, 0 / 0) == nil)
	check("combo : ×10 -> « 10 » (zéros significatifs conservés)", (ScoreFx.comboText(9, 10, 100) or {}).mult == "10")
	check("combo : count 2,7 -> 2", (ScoreFx.comboText(2.7, 1.25, 100) or {}).count == 2)
end

print(string.format("glisse_sensations_edges : %d réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests en échec")
end
