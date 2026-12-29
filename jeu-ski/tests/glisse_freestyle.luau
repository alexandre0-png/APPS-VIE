-- Freestyle : figures et combos (GlisseTricks), score mesuré par le serveur (FreestyleValidator) avec la vraie
-- physique, et scénarios de triche (vol stationnaire, rotation impossible, téléportation, grab hors vol).
local Terrain = require("./lib/Terrain")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local Tricks = require("../src/ReplicatedStorage/Modules/Glisse/GlisseTricks")
local Validator = require("../src/ServerScriptService/Glisse/FreestyleValidator")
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
local tc = Config.tricks
local PI = math.pi

-- 1. Évaluation des figures --------------------------------------------------------------------------------------
check("rotation 360 reconnue", Tricks.spinDegrees(tc, math.rad(370)) == 360)
check("rotation 540 dans la tolérance", Tricks.spinDegrees(tc, math.rad(510)) == 540)
check("rotation entre deux demi-tours non comptée", Tricks.spinDegrees(tc, math.rad(270)) == 0)
check("rotation bornée à maxSpinDeg", Tricks.spinDegrees(tc, math.rad(5000)) == 0 or Tricks.spinDegrees(tc, math.rad(1440)) == tc.maxSpinDeg)
check("rotation NaN -> 0", Tricks.spinDegrees(tc, 0 / 0) == 0)
check("petit saut sans rien -> pas de figure", Tricks.evaluate(tc, { airTime = 0.4, airYaw = 0 }) == nil)
check("vol trop court -> pas de figure", Tricks.evaluate(tc, { airTime = 0.2, airYaw = PI * 2 }) == nil)
local t360 = Tricks.evaluate(tc, { airTime = 0.8, airYaw = PI * 2, quality = 1 })
check("360 propre noté", t360 ~= nil and t360.spin == 360 and t360.points > tc.spins[360])
local tGrab = Tricks.evaluate(tc, { airTime = 0.8, airYaw = 0, grab = "method", grabHold = 0.5 })
check("grab tenu compté", tGrab ~= nil and tGrab.grab == "method")
local tShort = Tricks.evaluate(tc, { airTime = 0.8, airYaw = 0, grab = "method", grabHold = 0.1 })
check("grab trop bref ignoré", tShort == nil or tShort.grab == nil)
check("grab inconnu ignoré", (Tricks.evaluate(tc, { airTime = 0.8, airYaw = PI, grab = "hack", grabHold = 1 }) :: any).grab == nil)
local sw = Tricks.evaluate(tc, { airTime = 0.8, airYaw = PI, switch = true })
local nosw = Tricks.evaluate(tc, { airTime = 0.8, airYaw = PI, switch = false })
check("bonus switch", sw.points > nosw.points)
local sk = Tricks.evaluate(tc, { airTime = 0.8, airYaw = PI * 2, quality = 0.1 })
check("réception limite : moitié des points", sk.sketchy and sk.points < t360.points * 0.6)
check("plafond par figure", Tricks.evaluate(tc, { airTime = 3.9, airYaw = PI * 6, grab = "method", grabHold = 3 }).points <= tc.maxTrickScore)

-- 2. Combos --------------------------------------------------------------------------------------------------------
do
	local s = Tricks.newSession(tc)
	local air = { airTime = 0.8, airYaw = PI * 2, quality = 1 }
	Tricks.onLand(s, 1, air)
	Tricks.onTakeoff(s, 2)
	Tricks.onLand(s, 3, air)
	check("combo de 2 : multiplicateur", Tricks.comboValue(s) == math.floor(2 * t360.points * (1 + tc.combo.multPerTrick) + 0.5), Tricks.comboValue(s))
	Tricks.onCrash(s)
	check("chute : combo perdu", Tricks.comboValue(s) == 0 and s.score == 0)
	Tricks.onLand(s, 10, air)
	check("encaissement après la fenêtre", Tricks.tick(s, 10 + tc.combo.window + 0.1) > 0 and s.score > 0)
	local s2 = Tricks.newSession(tc)
	for i = 1, 30 do
		Tricks.onLand(s2, i, air)
	end
	check("multiplicateur borné", Tricks.comboMult(tc, 30) <= tc.combo.maxMult)
	local sum = Tricks.finish(s2)
	check("plafond de session", sum.score <= tc.maxRunScore, sum.score)
	check("factor dans [0,1]", sum.factor >= 0 and sum.factor <= 1)
end

-- 3. Vraie physique : tremplin, rotation pendant le vol, client vs serveur ----------------------------------------
local segs = { { 160, 14, "damee" }, { 40, 4, "artificielle" }, { 220, 32, "damee" } }
local _, baseH, snowAt = Terrain.profile(Config, segs, 4)
local function kickH(_, z)
	local d = -z
	local y = baseH(d)
	local u = (d - 180) / 20
	if u > 0 and u < 1 then
		y += 10 * u * u -- tremplin parabolique : 10 studs sur 20, lèvre à 200 ; réception à 32°
	end
	return y
end
local kicker = Terrain.fromHeight(Config, kickH, function(p)
	return snowAt(-p.Z)
end)

-- Une descente avec un saut ; spinFn(t, s) -> axe de rotation ; renvoie (événements client, échantillons serveur)
local function ride(disc, spinFn, rate, jitter)
	local ctx = Physics.newContext(Config, V, disc)
	local g = kicker(V.new(0, baseH(100) + 1, -100))
	local s = Physics.newState(ctx, g.position, 0)
	s.grounded, s.normal = true, g.normal
	local f = Physics.yawVector(V, 0)
	f = f - g.normal * f:Dot(g.normal)
	s.vel = f * (90 / f.Magnitude)
	local clientSess = Tricks.newSession(tc)
	local clientTricks = {}
	local samples = {}
	local t, nextSample = 0, 0
	local seed = 7
	for _ = 1, 360 do
		local inp = { steer = 0, tuck = 0, brake = 0, jump = false, spin = spinFn(t, s) }
		for _, e in Physics.step(ctx, s, inp, kicker, 1 / 60) do
			if e.type == "takeoff" then
				Tricks.onTakeoff(clientSess, t)
			elseif e.type == "land" then
				local tr = Tricks.onLand(clientSess, t, { airTime = e.airTime, airYaw = e.airYaw, switch = e.switch, quality = e.alignQuality })
				if tr then
					table.insert(clientTricks, tr)
				end
			elseif e.type == "crash" then
				Tricks.onCrash(clientSess)
			end
		end
		t += 1 / 60
		if t >= nextSample then
			seed = (seed * 1103515245 + 12345) % 2147483648
			local j = if jitter then (seed / 2147483648 - 0.5) * jitter else 0
			nextSample = t + 1 / rate + j
			-- vue serveur : position de la racine, sol par raycast, lacet de déplacement
			table.insert(samples, { t = t, x = s.pos.X, y = s.pos.Y, z = s.pos.Z, groundY = kickH(s.pos.X, s.pos.Z), yaw = s.yaw + (if s.switch then PI else 0), crashed = s.crashed })
		end
	end
	return clientTricks, samples, Tricks.finish(clientSess)
end

local function serverScore(disc, samples)
	local run = Validator.newRun(Config, Tricks, disc, 0, "test")
	local landed, rejected = {}, {}
	for _, smp in samples do
		for _, e in Validator.runPush(run, smp) do
			if e.trick then
				table.insert(landed, e.trick)
			elseif e.type == "rejected" then
				table.insert(rejected, e.reason)
			end
		end
	end
	local summary, plan = Validator.finishRun(run, 30, 42)
	return landed, rejected, summary, plan
end

-- Saut chargé relâché APRÈS l'envol naturel (celui-ci est anticipé de liftLookahead avant la lèvre) : l'impulsion part encore pendant
-- lateJumpTime, une seule fois, et le serveur accepte la trajectoire.
local function lateJump(disc: string, delay: number?, again: boolean?)
	local ctx = Physics.newContext(Config, V, disc)
	local g = kicker(V.new(0, baseH(100) + 1, -100))
	local s = Physics.newState(ctx, g.position, 0)
	s.grounded, s.normal = true, g.normal
	local f = Physics.yawVector(V, 0)
	f = f - g.normal * f:Dot(g.normal)
	s.vel = f * (90 / f.Magnitude)
	local left, jumps, top, samples = nil, 0, 0, {}
	local t = 0
	for k = 1, 150 do
		local jump = delay ~= nil and -s.pos.Z > 130 and (left == nil or t - left < delay)
		if again and left and delay and t - left > delay + 0.03 and t - left < delay + 0.08 then
			jump = true -- second appui en plein vol
		end
		for _, e in Physics.step(ctx, s, { steer = 0, tuck = 0, brake = 0, jump = jump }, kicker, 1 / 60) do
			if e.type == "takeoff" and not left then
				left = t
			elseif e.type == "jump" then
				jumps += 1
			elseif e.type == "land" and left then
				return jumps, top, samples
			end
		end
		t += 1 / 60
		if left then
			top = math.max(top, s.pos.Y - kickH(0, s.pos.Z))
		end
		if k % 2 == 0 then
			table.insert(samples, { t = t, x = s.pos.X, y = s.pos.Y, z = s.pos.Z, groundY = kickH(s.pos.X, s.pos.Z), yaw = s.yaw, crashed = s.crashed })
		end
	end
	return jumps, top, samples
end
for _, disc in { "ski", "snowboard" } do
	local _, plain = lateJump(disc, nil)
	local n, high, samples = lateJump(disc, 0.12)
	check(disc .. " : saut relâché sur la lèvre (0,12 s après l'envol anticipé) : il part", n == 1 and high > plain + 2, ("%d saut, %.1f contre %.1f studs"):format(n, high, plain))
	local n2, high2 = lateJump(disc, Config.world.lateJumpTime + 0.1)
	check(disc .. " : relâché trop tard : aucun saut en plein vol", n2 == 0 and math.abs(high2 - plain) < 0.01, ("%d saut, %.1f contre %.1f studs"):format(n2, high2, plain))
	check(disc .. " : second appui en vol : pas de double saut", (lateJump(disc, 0.12, true)) == 1)
	local _, rejected = serverScore(disc, samples)
	check(disc .. " : saut tardif accepté par le serveur", #rejected == 0, table.concat(rejected, ","))
end

for _, disc in { "ski", "snowboard" } do
	-- rideur : tourne jusqu'à 360° puis s'arrête (réception alignée)
	local function spinFn(_, s)
		if not s.grounded and not s.crashed and math.abs(s.airYaw) < math.rad(345) then
			return 1
		end
		return 0
	end
	local cl, samples, csum = ride(disc, spinFn, Config.freestyle.sampleRate, 0.006)
	local sv, rej, ssum = serverScore(disc, samples)
	check(disc .. " : le client voit une figure", #cl >= 1, #cl)
	check(disc .. " : le serveur valide la même figure", #sv == #cl and #rej == 0, #sv .. " / rejets " .. table.concat(rej, ","))
	if #cl >= 1 and #sv >= 1 then
		check(disc .. " : même rotation client / serveur", cl[1].spin == sv[1].spin, cl[1].spin .. " / " .. sv[1].spin)
		check(disc .. " : score serveur proche du client (±15 %)", math.abs(ssum.score - csum.score) <= 0.15 * math.max(csum.score, 1), csum.score .. " / " .. ssum.score)
	end
end

-- échantillonnage lent (10 Hz) : pas de figure, mais aucune sanction
do
	local _, samples = ride("ski", function()
		return 0
	end, 6, 0)
	local _, rej = serverScore("ski", samples)
	check("échantillonnage lent : aucun rejet", #rej == 0, table.concat(rej, ","))
end

-- 4. Triche --------------------------------------------------------------------------------------------------------
local function cheatRun(gen)
	local run = Validator.newRun(Config, Tricks, "snowboard", 0, "cheat")
	local rejected = {}
	for i = 0, 120 do
		local t = i / 30
		local smp = gen(t)
		for _, e in Validator.runPush(run, smp) do
			if e.type == "rejected" then
				table.insert(rejected, e.reason)
			end
		end
	end
	local summary = Validator.finishRun(run, 30, 1)
	return summary, rejected
end
local G = Config.world.gravity
-- vol stationnaire à 5 studs avec rotation lente (anti-gravité)
local hover, hr = cheatRun(function(t)
	local up = if t > 0.5 and t < 2.5 then 5 else 0
	return { t = t, x = 0, y = up, z = -t * 30, groundY = 0, yaw = if up > 0 then (t - 0.5) * 3 else 0 }
end)
check("triche : vol stationnaire rejeté (ballistic)", hover.score == 0 and table.find(hr, "ballistic") ~= nil, table.concat(hr, ","))
-- vraie parabole mais rotation à 30 rad/s
local spin, sr = cheatRun(function(t)
	local tt = t - 0.5
	local inAir = tt > 0 and tt < 1.0
	local y = if inAir then 20 * tt - 0.5 * G * tt * tt + 0.01 else 0
	return { t = t, x = 0, y = math.max(0, y), z = -t * 30, groundY = 0, yaw = if inAir then tt * 30 else 0 }
end)
check("triche : rotation impossible rejetée", spin.score == 0 and table.find(sr, "spin_rate") ~= nil, table.concat(sr, ","))
-- téléportation verticale (saut de 40 studs d'un échantillon à l'autre)
local tele, tr = cheatRun(function(t)
	local y = if t > 0.5 and t < 1.3 then 40 else 0
	return { t = t, x = 0, y = y, z = -t * 30, groundY = 0, yaw = if y > 0 then (t - 0.5) * 7 else 0 }
end)
check("triche : téléportation verticale rejetée", tele.score == 0 and #tr >= 1, table.concat(tr, ","))
-- vol trop long (parabole lente impossible > maxAirTime)
local long, lr = cheatRun(function(t)
	local y = if t > 0.2 and t < 3.9 then 50 else 0
	return { t = t, x = 0, y = y, z = 0, groundY = 0, yaw = 0 }
end)
check("triche : vol trop long rejeté", long.score == 0 and #lr >= 1, table.concat(lr, ","))
-- saut honnête synthétique : parabole cohérente, 360 en 0,8 s -> accepté
local honest, hr2 = cheatRun(function(t)
	local tt = t - 0.5
	local inAir = tt > 0 and tt < 0.8
	local y = if inAir then 0.5 * G * 0.8 * tt - 0.5 * G * tt * tt else 0
	return { t = t, x = 0, y = math.max(0, y), z = -t * 30, groundY = 0, yaw = if inAir then tt / 0.8 * 2 * PI else 2 * PI }
end)
check("saut synthétique honnête accepté", honest.tricksLanded == 1 and #hr2 == 0, table.concat(hr2, ","))
check(
	"parabole : accélération retrouvée",
	(function()
		local ts, ys = {}, {}
		for i = 0, 10 do
			local t = i * 0.05
			table.insert(ts, t)
			table.insert(ys, 3 + 20 * t - 0.5 * G * t * t)
		end
		local a, r = Validator.fitParabola(ts, ys)
		return a ~= nil and math.abs(a + G) < 1e-3 and r < 1e-6
	end)()
)

-- 5. Grab annoncé par le client ------------------------------------------------------------------------------------
do
	local tr = Validator.newTracker(Config, "snowboard")
	local ok0, w0 = Validator.claimGrab(tr, "method", 0.5, 0)
	check("grab au sol refusé", not ok0 and w0 == "not_airborne")
	Validator.push(tr, { t = 0, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 })
	Validator.push(tr, { t = 0.1, x = 0, y = 3, z = -3, groundY = 0, yaw = 0 })
	local okU = Validator.claimGrab(tr, "hack", 0.5, 0.15)
	check("grab inconnu refusé", not okU)
	local ok1 = Validator.claimGrab(tr, "method", 9, 0.2)
	check("grab en l'air accepté", ok1)
	check("maintien borné par la durée observée", tr.phase.grabHold <= 0.2 + Config.freestyle.grabObserveSlack + 1e-9, tr.phase.grabHold)
	local ok2, w2 = Validator.claimGrab(tr, "indy", 0.3, 0.25)
	check("second grab du même saut refusé", not ok2 and w2 == "already_grabbed")
	check("maintien NaN refusé", not (Validator.claimGrab(Validator.newTracker(Config, "ski"), "mute", 0 / 0, 0)))
end

-- 6. Plan de récompense ----------------------------------------------------------------------------------------------
do
	local run = Validator.newRun(Config, Tricks, "ski", 0, "r1")
	local _, plan = Validator.finishRun(run, 5, 7)
	check("session vide ou trop courte : pas de récompense", plan == nil)
	local run2 = Validator.newRun(Config, Tricks, "ski", 0, "r2")
	for i = 1, 6 do
		Tricks.onLand(run2.session, i * 1.5, { airTime = 0.9, airYaw = PI * 2, quality = 1 })
	end
	local sum, plan2 = Validator.finishRun(run2, 60, 77)
	check("plan de récompense freestyle", plan2 ~= nil and plan2.rewardKey == "freestyle" and plan2.result == "finish")
	check("qualité = factor borné", plan2 ~= nil and plan2.quality == sum.factor and plan2.quality <= 1)
	check("txId déterministe et borné", plan2 ~= nil and plan2.txId == "freestyle:r2:77" and #plan2.txId <= 64)
end

-- 7. Robustesse ------------------------------------------------------------------------------------------------------
do
	local tr = Validator.newTracker(Config, "ski")
	local ev = Validator.push(tr, { t = 0 / 0, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 })
	check("échantillon NaN ignoré", #ev == 0)
	Validator.push(tr, { t = 1, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 })
	check("temps non croissant ignoré", #Validator.push(tr, { t = 0.5, x = 0, y = 9, z = 0, groundY = 0, yaw = 0 }) == 0)
	check("sol inconnu (nil) : traité comme en l'air sans erreur", pcall(Validator.push, tr, { t = 2, x = 0, y = 0, z = 0, yaw = 0 }))
end

-- 8. Contrat : remote, Progression, caméra -------------------------------------------------------------------------
do
	local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")
	local d = Defs.Definitions[Defs.Names.GlisseTrickGrab]
	check("remote GlisseTrickGrab déclarée c2s", d ~= nil and d.direction == "c2s")
	local enum = {}
	for _, v in d.args[1].enum do
		enum[v] = true
	end
	local same = true
	for name in tc.grabs do
		same = same and enum[name] == true
	end
	for name in enum do
		same = same and tc.grabs[name] ~= nil
	end
	check("liste des grabs : remote = config", same)
	check("maintien de grab borné comme la config", d.args[2].max == Config.freestyle.grabRemoteMaxHold)
	check("remote FreestyleResult s2c", Defs.Definitions[Defs.Names.FreestyleResult].direction == "s2c")
	local Adapter = require("../src/ServerScriptService/Progression/Adapter")
	local Rewards = require("../src/ReplicatedStorage/Config/Rewards")
	local ProgCfg = require("../src/ReplicatedStorage/Config/Progression")
	local req, why = Adapter.toRequest(
		{ Rewards = Rewards, Progression = ProgCfg },
		{ rewardKey = "freestyle", quality = 0.7, result = "finish", txId = "freestyle:x:1" },
		{ content = "snowpark:essai", durationSec = 60, discipline = "snowboard", score = 4200 }
	)
	check("Progression accepte le plan freestyle", req ~= nil and req.activity == "freestyle" and req.factor == 0.7, why)
	local CameraMath = require("../src/ReplicatedStorage/Modules/Glisse/GlisseCameraMath")
	local ctx = Physics.newContext(Config, V, "snowboard")
	local st = Physics.newState(ctx, V.new(0, 0, 0), 0)
	st.grounded, st.airTime, st.speed, st.vel = false, 0.5, 10, V.new(0, 0, -10)
	local cam = CameraMath.new()
	local out
	for i = 1, 60 do
		st.yaw = i * 0.3 -- rotation de figure
		out = CameraMath.update(cam, Config, st, false, 1 / 60)
	end
	check("caméra en l'air : suit la trajectoire, pas la rotation", math.abs(Physics.wrapAngle(out.yaw)) < 0.05, out.yaw)
end

-- 9. API serveur pour Compétitions (vérification statique du branchement)
do
	local fs = require("@lune/fs")
	local svc = fs.readFile("src/ServerScriptService/Glisse/FreestyleService.server.luau")
	check("API : sessionFinished émis", svc:find("Api%.sessionFinished:fire%(player, summary, plan%)") ~= nil)
	check("API : trickLanded émis", svc:find("Api%.trickLanded:fire%(player, e%.trick%)") ~= nil)
	local ci, pi = svc:find("local contest = Api%.contestHandler%(player%)"), svc:find("elseif plan and Progression")
	check("API : concours prioritaire sur le versement libre (pas de double récompense)", ci ~= nil and pi ~= nil and ci < pi)
	check("API : handler retiré au départ", svc:find("Api%.clear%(player%)") ~= nil)
end

-- 10. Revue sécurité freestyle (2026-12-16)
do
	local fs = require("@lune/fs")
	-- chute constatée par le serveur : réception de travers = combo perdu, même si le client ne déclare rien
	local run = Validator.newRun(Config, Tricks, "ski", 0, "crash")
	Tricks.onLand(run.session, 0.2, { airTime = 0.9, airYaw = PI * 2, quality = 1 })
	local evs = {}
	for i = 0, 40 do
		local t = 0.5 + i / 30
		local tt = t - 0.6
		local inAir = tt > 0 and tt < 0.8
		local y = if inAir then 0.5 * G * 0.8 * tt - 0.5 * G * tt * tt else 0
		-- trajectoire vers -Z, skis tournés de 90° (sans rotation progressive) à la réception
		local yaw = math.clamp((tt - 0.3) / 0.4, 0, 1) * PI / 2 -- skis tournés progressivement à 90° avant la réception
		for _, e in Validator.runPush(run, { t = t, x = 0, y = math.max(0, y), z = -t * 30, groundY = 0, yaw = yaw }) do
			table.insert(evs, e.type)
		end
	end
	check("chute serveur : réception de travers -> crash", table.find(evs, "crash") ~= nil, table.concat(evs, ","))
	check("chute serveur : combo précédent perdu", Tricks.comboValue(run.session) == 0)
	-- déplacement latéral téléporté en l'air avec une hauteur parabolique : rejeté
	local lat, lr = cheatRun(function(t)
		local tt = t - 0.5
		local inAir = tt > 0 and tt < 0.8
		local y = if inAir then 0.5 * G * 0.8 * tt - 0.5 * G * tt * tt else 0
		local x = if inAir and tt > 0.4 then 25 else 0
		return { t = t, x = x, y = math.max(0, y), z = -t * 30, groundY = 0, yaw = if inAir then tt / 0.8 * 2 * PI else 2 * PI }
	end)
	check("triche : téléportation latérale en l'air rejetée", lat.score == 0 and table.find(lr, "ballistic") ~= nil, table.concat(lr, ","))
	check("droite : résidu nul sur un mouvement uniforme", Validator.lineResidual({ 0, 0.1, 0.2, 0.3 }, { 1, 2, 3, 4 }) < 1e-9)
	local svc = fs.readFile("src/ServerScriptService/Glisse/FreestyleService.server.luau")
	check("délai serveur entre sessions récompensées", svc:find('Policy%.rewardAllowed%(paid, "freestyle"') ~= nil)
	check("missions trick_landed plafonnées par session", svc:find("maxMissionTricksPerSession") ~= nil)
	check("mort : combo perdu avant la fin de session", svc:find("Tricks%.onCrash%(r%.run%.session%)") ~= nil)
	check("versement hors de la boucle d'échantillonnage", svc:find("task%.spawn%(function%(%)%s+local rewarded") ~= nil)
	check("contenu d'anti-répétition commun", svc:find("content = fc%.contentKey") ~= nil)
	check("zones en cache", svc:find("GetInstanceAddedSignal") ~= nil)
end

-- 11. Revue sécurité Technique (2026-12-16)
do
	local fs = require("@lune/fs")
	-- un grab seul ne qualifie jamais une figure (petit saut + grab déclaré = rien)
	check("grab seul sur petit saut : pas de figure", Tricks.evaluate(tc, { airTime = 0.5, airYaw = 0, grab = "method", grabHold = 0.4 }) == nil)
	check("grab + rotation : figure", Tricks.evaluate(tc, { airTime = 0.5, airYaw = PI, grab = "method", grabHold = 0.4 }) ~= nil)
	-- plafond de grabs comptés par session
	local sess = Tricks.newSession(tc)
	local withGrab = 0
	for i = 1, tc.maxGrabsPerSession + 5 do
		local tr = Tricks.onLand(sess, i * 1.0, { airTime = 0.9, airYaw = PI * 2, grab = "method", grabHold = 0.5, quality = 1 })
		if tr and tr.grab then
			withGrab += 1
		end
	end
	check("grabs comptés plafonnés par session", withGrab == tc.maxGrabsPerSession, withGrab)
	-- résumé avec instant de début
	local run = Validator.newRun(Config, Tricks, "ski", 12.5, "s")
	local sum = Validator.finishRun(run, 40, 1)
	check("résumé : startedAt", sum.startedAt == 12.5)
	local srv = fs.readFile("src/ServerScriptService/Glisse/GlisseServer.server.luau")
	local ia, ib = srv:find("FreestyleApi%.endSession%(player, true%)"), srv:find("if hasCloseWindow and rootNow then")
	check("session freestyle terminée avant toute téléportation", ia ~= nil and ib ~= nil and ia < ib)
	check("retour au départ : piste accessible seulement (canEnterTrack)", srv:find("Progression%.canEnterTrack") ~= nil and srv:find("canEnter%(player, pad:GetAttribute") ~= nil)
end

-- QA G4 : droite parfaite à horloge serveur élevée -> résidu nul (temps centré)
do
	for _, base in { 0, 2e6, 7e6 } do
		local ts, vs = {}, {}
		for i = 0, 20 do
			ts[#ts + 1] = base + i / 30
			vs[#vs + 1] = 40 * (i / 30) + 3
		end
		local r = Validator.lineResidual(ts, vs)
		check(string.format("lineResidual droite parfaite à t0 = %g : résidu < 0,01", base), r < 0.01, r)
	end
end

-- Registre tour 2 (F6) : téléportation serveur (place() d'un concours) -> ni figure gratuite ni rejet
do
	local G = Config.world.gravity
	-- saut honnête : vol balistique de `dur` s, rotation `spin` rad, à partir de t0 (au sol avant et après)
	local function jump(run, t0, dur, spin, yaw0)
		local evs = {}
		local n = math.floor(dur * 30)
		local vy = G * dur / 2
		-- appui sur la lèvre d'un tremplin (pente mesurée par le serveur) juste avant le décollage
		for _, e in Validator.runPush(run, { t = t0 - 0.01, x = 0, y = 0, z = 0.4, groundY = 0, yaw = yaw0, groundPitch = math.rad(35) }) do
			table.insert(evs, e)
		end
		for i = 1, n do
			local t = i / 30
			for _, e in Validator.runPush(run, { t = t0 + t, x = 0, y = vy * t - G * t * t / 2, z = -40 * t, groundY = 0, yaw = yaw0 + spin * t / dur }) do
				table.insert(evs, e)
			end
		end
		for _, e in Validator.runPush(run, { t = t0 + dur + 0.02, x = 0, y = 0, z = -40 * (dur + 0.02), groundY = 0, yaw = yaw0 + spin }) do
			table.insert(evs, e)
		end
		return evs
	end
	local function count(evs, kind)
		local c = 0
		for _, e in evs do
			if (kind == "trick" and e.trick) or e.type == kind then
				c += 1
			end
		end
		return c
	end
	-- (a) session commencée EN L'AIR (placement 3 studs au-dessus du sol) avec un cap rétabli de 180° pendant la chute
	local run = Validator.newRun(Config, Tricks, "snowboard", 0, "settle-a")
	local evs = {}
	for i = 0, 8 do
		local t = i / 30
		local y = math.max(0, 3 - G * t * t / 2)
		for _, e in Validator.runPush(run, { t = t, x = 0, y = y, z = 0, groundY = 0, yaw = math.min(math.pi, i * 0.6) }) do
			table.insert(evs, e)
		end
	end
	check("placement en l'air + cap rétabli : aucune figure", count(evs, "trick") == 0)
	check("placement en l'air : aucun rejet (pas de faux signalement)", count(evs, "rejected") == 0)
	check("vrai saut après appui au sol : figure comptée", count(jump(run, 1, 0.8, math.pi, math.pi), "trick") == 1)
	-- (b) téléportation serveur EN PLEIN VOL : la phase en cours est abandonnée, sans figure ni rejet
	local run2 = Validator.newRun(Config, Tricks, "snowboard", 0, "settle-b")
	Validator.runPush(run2, { t = 0, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 })
	local evs2 = {}
	for i = 1, 10 do
		local t = i / 30
		for _, e in Validator.runPush(run2, { t = t, x = 0, y = 20 * t - G * t * t / 2, z = -40 * t, groundY = 0, yaw = i * 0.3 }) do
			table.insert(evs2, e)
		end
	end
	Validator.settle(run2.tracker, 0.34 + Config.freestyle.settleSeconds)
	for i = 0, 5 do -- nouvelle position (saut de 500 studs), chute de 3 studs puis sol
		local t = 0.4 + i / 30
		for _, e in Validator.runPush(run2, { t = t, x = 500, y = math.max(0, 3 - G * (i / 30) ^ 2 / 2), z = 500, groundY = 0, yaw = math.pi }) do
			table.insert(evs2, e)
		end
	end
	check("téléportation en plein vol : aucune figure", count(evs2, "trick") == 0)
	check("téléportation en plein vol : aucun rejet", count(evs2, "rejected") == 0)
	check("stabilisation : pas de phase en l'air avant settleSeconds", run2.tracker.settling == true)
	Validator.runPush(run2, { t = 0.4 + Config.freestyle.settleSeconds + 0.1, x = 500, y = 0, z = 500, groundY = 0, yaw = math.pi })
	check("stabilisation levée au premier appui après le délai", run2.tracker.settling == false)
	check("saut suivant compté normalement", count(jump(run2, 2, 0.8, math.pi, math.pi), "trick") == 1)
	local srv = (require("@lune/fs").readFile("src/ServerScriptService/Glisse/FreestyleService.server.luau"))
	check("service : Repositioned -> Validator.settle", srv:find("Repositioned:connect") ~= nil and srv:find("Validator%.settle%(r%.run%.tracker") ~= nil)
end

-- QA stabilisation (cas limites) -----------------------------------------------------------------------------------
do
	local G = Config.world.gravity
	local S = Config.freestyle.settleSeconds
	local function collect(run, samples)
		local evs = {}
		for _, s in samples do
			for _, e in Validator.runPush(run, s) do
				table.insert(evs, e)
			end
		end
		return evs
	end
	local function count(evs, kind)
		local c = 0
		for _, e in evs do
			if (kind == "trick" and e.trick) or e.type == kind then
				c += 1
			end
		end
		return c
	end
	-- vol balistique honnête démarrant à t0 (dernier sol = t0), rotation `spin`, réception au sol
	local function flight(t0, dur, spin, yaw0, x0)
		local out = {}
		local vy = G * dur / 2
		for i = 1, math.floor(dur * 30) do
			local t = i / 30
			table.insert(out, { t = t0 + t, x = x0 or 0, y = vy * t - G * t * t / 2, z = -40 * t, groundY = 0, yaw = yaw0 + spin * t / dur })
		end
		table.insert(out, { t = t0 + dur + 0.02, x = x0 or 0, y = 0, z = -40 * (dur + 0.02), groundY = 0, yaw = yaw0 + spin })
		return out
	end

	-- 1. session qui démarre au sol puis saut immédiat (échantillon suivant déjà en l'air)
	local r1 = Validator.newRun(Config, Tricks, "snowboard", 0, "qa-s1")
	local e1 = collect(r1, { { t = 0, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 } })
	check("QA1 premier échantillon au sol : stabilisation levée", r1.tracker.settling == false and #e1 == 0)
	local f1 = collect(r1, flight(0, 0.8, PI, 0))
	check("QA1 saut immédiat après le 1er appui : figure comptée", count(f1, "trick") == 1 and count(f1, "rejected") == 0)

	-- 1b. session qui démarre EN L'AIR sans sol (groundY absent = raycast raté) : jamais de phase, jamais de rejet
	local r1b = Validator.newRun(Config, Tricks, "ski", 0, "qa-s1b")
	local s1b = {}
	for i = 0, 60 do
		table.insert(s1b, { t = i / 30, x = 0, y = 50, z = 0, groundY = nil, yaw = i })
	end
	local e1b = collect(r1b, s1b)
	check("QA1b vol stationnaire sans sol pendant la stabilisation : ni figure ni rejet", #e1b == 0 and r1b.tracker.settling == true)

	-- 2. Repositioned répété : chaque appel repousse la fin de stabilisation
	local r2 = Validator.newRun(Config, Tricks, "snowboard", 0, "qa-s2")
	collect(r2, { { t = 0, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 } })
	Validator.settle(r2.tracker, 1 + S)
	collect(r2, { { t = 1 + S - 0.05, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 } })
	Validator.settle(r2.tracker, 1.4 + S) -- 2e téléportation juste avant la fin
	collect(r2, { { t = 1 + S + 0.01, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 } })
	check("QA2 Repositioned répété : le 2e délai s'applique", r2.tracker.settling == true)
	for _ = 1, 5 do
		Validator.settle(r2.tracker, 1.4 + S) -- rafale d'appels identiques : idempotent
	end
	check("QA2 rafale de settle : état cohérent", r2.tracker.settling and r2.tracker.phase == nil and not r2.tracker.inAir and r2.tracker.last == nil)
	collect(r2, { { t = 1.4 + S, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 } })
	check("QA2 appui à settleUntil exact (>=) : stabilisation levée", r2.tracker.settling == false)
	local f2 = collect(r2, flight(1.4 + S, 0.8, PI, 0))
	check("QA2 saut suivant compté", count(f2, "trick") == 1)
	-- untilT non fini : repli -inf (premier appui suffit), pas d'erreur
	Validator.settle(r2.tracker, 0 / 0)
	check("QA2 settle(NaN) -> settleUntil = -inf", r2.tracker.settleUntil == -math.huge and r2.tracker.settling)
	Validator.settle(r2.tracker, math.huge)
	check("QA2 settle(+inf) -> repli -inf (pas de blocage définitif)", r2.tracker.settleUntil == -math.huge)

	-- 3. settle pendant un crash / crash pendant la stabilisation
	local r3 = Validator.newRun(Config, Tricks, "snowboard", 0, "qa-s3")
	collect(r3, { { t = 0, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 } })
	collect(r3, flight(0, 0.8, PI, 0)) -- figure en combo (pas encore encaissée)
	local comboBefore = Tricks.comboValue(r3.session)
	collect(r3, { { t = 0.9, x = 0, y = 0, z = -40, groundY = 0, yaw = PI, crashed = true } })
	Validator.settle(r3.tracker, 0.95 + S)
	local e3 = collect(r3, {
		{ t = 1.0, x = 9, y = 3, z = 9, groundY = 0, yaw = 0, crashed = true },
		{ t = 1.0 + S, x = 9, y = 0, z = 9, groundY = 0, yaw = 0, crashed = true }, -- toujours à terre après le délai
	})
	check("QA3 crash pendant la stabilisation : événement crash, pas de rejet", count(e3, "crash") == 2 and count(e3, "rejected") == 0, comboBefore)
	check("QA3 un échantillon « crashed » ne lève pas la stabilisation", r3.tracker.settling == true)
	collect(r3, { { t = 1.1 + S, x = 9, y = 0, z = 9, groundY = 0, yaw = 0 } })
	check("QA3 relevé au sol après le délai : stabilisation levée", r3.tracker.settling == false)
	check("QA3 saut suivant compté", count(collect(r3, flight(1.1 + S, 0.8, PI, 0, 9)), "trick") == 1)

	-- 4. horloge non croissante pendant la stabilisation
	local r4 = Validator.newRun(Config, Tricks, "snowboard", 0, "qa-s4")
	collect(r4, { { t = 5, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 } })
	Validator.settle(r4.tracker, 2) -- horloge de settle EN ARRIÈRE de la dernière mesure (last remis à nil)
	collect(r4, { { t = 1, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 } })
	check("QA4 échantillon antérieur au settleUntil : stabilisation maintenue", r4.tracker.settling == true)
	collect(r4, { { t = 0.5, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 }, { t = 1, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 } })
	check("QA4 horloge qui recule / répétée : ignorée", r4.tracker.last.t == 1 and r4.tracker.settling == true)
	collect(r4, { { t = 2, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 } })
	check("QA4 appui à t = settleUntil après échantillons ignorés : levée", r4.tracker.settling == false)
	local e4 = collect(r4, { { t = 0 / 0, x = 0, y = 9, z = 0, groundY = 0, yaw = 0 }, { t = 1.5, x = 0, y = 9, z = 0, groundY = 0, yaw = 0 } })
	check("QA4 NaN puis retour arrière après levée : aucun décollage", #e4 == 0 and not r4.tracker.inAir)

	-- 5. grab annoncé pendant la stabilisation : refusé (aucune phase)
	local r5 = Validator.newRun(Config, Tricks, "snowboard", 0, "qa-s5")
	collect(r5, { { t = 0, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 } })
	collect(r5, { { t = 1 / 30, x = 0, y = 3, z = 0, groundY = 0, yaw = 0 }, { t = 2 / 30, x = 0, y = 4, z = 0, groundY = 0, yaw = 0 } })
	local okBefore = Validator.claimGrab(r5.tracker, "method", 0.5, 2 / 30)
	Validator.settle(r5.tracker, 0.1 + S)
	local ok5, why5 = Validator.claimGrab(r5.tracker, "method", 0.5, 0.1)
	check("QA5 grab accepté en vol puis settle : phase (et grab) abandonnés", okBefore == true and r5.tracker.phase == nil)
	check("QA5 grab pendant la stabilisation : refusé not_airborne", ok5 == false and why5 == "not_airborne", why5)
	collect(r5, { { t = 0.2, x = 0, y = 3, z = 0, groundY = 0, yaw = 0 } })
	check("QA5 toujours en l'air pendant la stabilisation : grab refusé", (Validator.claimGrab(r5.tracker, "method", 0.5, 0.2)) == false)

	-- 6. tricheur : effacer un rejet en cours par un Repositioned
	local r6 = Validator.newRun(Config, Tricks, "snowboard", 0, "qa-s6")
	collect(r6, { { t = 0, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 } })
	local cheat = {}
	for i = 1, 10 do -- rotation impossible (3 rad par échantillon) : phase marquée bad = spin_rate
		table.insert(cheat, { t = i / 30, x = 0, y = 40 * (i / 30) - G * (i / 30) ^ 2 / 2, z = 0, groundY = 0, yaw = (i * 3) % (2 * PI) })
	end
	collect(r6, cheat)
	check("QA6 rotation impossible détectée en cours de phase", r6.tracker.phase ~= nil and r6.tracker.phase.bad == "spin_rate")
	local bad6 = Validator.settle(r6.tracker, 0.34 + S)
	check("QA6 settle rend la raison du rejet en cours (à compter par le service)", bad6 == "spin_rate", bad6)
	local e6 = collect(r6, { { t = 0.4, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 }, { t = 0.4 + S, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 } })
	-- runPush ne compte pas l'abandon (le service compte la valeur rendue par settle, sans AntiExploit.flag)
	check("QA6 aucun événement rejected émis par l'abandon", count(e6, "rejected") == 0 and next(r6.rejected) == nil)
	check("QA6 aucune figure ni score obtenus par l'abandon", #r6.landed == 0 and r6.session.score == 0 and Tricks.comboValue(r6.session) == 0)
	-- après levée, la même triche est de nouveau rejetée
	local cheat2 = {}
	for i = 1, 10 do
		local t = 0.4 + S + i / 30
		table.insert(cheat2, { t = t, x = 0, y = 40 * (i / 30) - G * (i / 30) ^ 2 / 2, z = 0, groundY = 0, yaw = (i * 3) % (2 * PI) })
	end
	table.insert(cheat2, { t = 0.4 + S + 0.7, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 })
	local e6b = collect(r6, cheat2)
	check("QA6 triche suivante rejetée normalement", count(e6b, "rejected") == 1 and r6.rejected.spin_rate == 1)
end

-- Revue sécurité : correction AntiExploit en plein vol -> le rejet déjà constaté est rendu ; abandon en l'air = combo perdu
do
	local run = Validator.newRun(Config, Tricks, "ski", 0, "settle-bad")
	Validator.runPush(run, { t = 0, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 })
	Validator.runPush(run, { t = 0.1, x = 0, y = 3, z = -4, groundY = 0, yaw = 0 })
	Validator.runPush(run, { t = 0.2, x = 0, y = 5, z = -8, groundY = 0, yaw = 3 }) -- rotation impossible
	check("phase marquée spin_rate", run.tracker.phase ~= nil and run.tracker.phase.bad == "spin_rate")
	check("settle rend la raison du rejet abandonné", Validator.settle(run.tracker, 1) == "spin_rate")
	check("settle au sol : aucune raison", Validator.settle(run.tracker, 1) == nil)
	local srv = (require("@lune/fs").readFile("src/ServerScriptService/Glisse/FreestyleService.server.luau"))
	check("service : rejet abandonné compté dans run.rejected", srv:find("local bad = Validator%.settle") ~= nil and srv:find("r%.run%.rejected%[bad%]") ~= nil)
	check("service : correction non serveur tracée (rejected.reposition)", srv:find('reason ~= "server"') ~= nil and srv:find("rejected%.reposition") ~= nil)
	check("service : abandon en l'air -> combo perdu", srv:find("interrupted and r%.run%.tracker%.inAir") ~= nil)
	check("service : changement de discipline = interrompu", srv:find("finishRun%(player, now, false, true%)") ~= nil)
	-- combo perdu par onCrash (même chemin que finishRun interrompu en l'air)
	local sess = Tricks.newSession(Config.tricks)
	Tricks.onLand(sess, 1, { airTime = 0.8, airYaw = math.pi, quality = 1 })
	Tricks.onCrash(sess)
	check("combo non encaissé après abandon en l'air", sess.score == 0, sess.score)
end

-- QA : téléportation AVANT la création de session (flush puis place()) -> la nouvelle session hérite du délai
do
	local srv = (require("@lune/fs").readFile("src/ServerScriptService/Glisse/FreestyleService.server.luau"))
	check("service : Repositioned mémorisé sans session", srv:find("lastRepositioned%[player%] = os%.clock%(%)") ~= nil)
	check("service : nouvelle session stabilisée si téléportation récente", srv:find("Validator%.settle%(r%.run%.tracker, rep %+ fc%.settleSeconds%)") ~= nil)
	check("service : purge au départ", srv:find("lastRepositioned%[player%] = nil") ~= nil)
	-- échantillon au sol périmé (ancienne position) puis spawn en l'air avec cap rétabli : ni figure ni rejet
	local run = Validator.newRun(Config, Tricks, "snowboard", 10, "stale")
	Validator.settle(run.tracker, 10 + Config.freestyle.settleSeconds)
	local G = Config.world.gravity
	local evs = Validator.runPush(run, { t = 10.0, x = -200, y = 0, z = 0, groundY = 0, yaw = 0 })
	for i = 1, 8 do
		local t = i / 30
		for _, e in Validator.runPush(run, { t = 10 + t, x = 0, y = math.max(0, 3 - G * t * t / 2), z = 0, groundY = 0, yaw = math.pi }) do
			table.insert(evs, e)
		end
	end
	local bad = 0
	for _, e in evs do
		if e.type == "rejected" or e.trick then
			bad += 1
		end
	end
	check("sol périmé + spawn en l'air : ni rejet ni figure", bad == 0, bad)
end

print(string.format("glisse_freestyle : %d réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests en échec")
end
