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
	check("maintien borné par la durée observée", tr.phase.grabHold <= 0.2 + 1e-9, tr.phase.grabHold)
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
	local ia, ib = srv:find("FreestyleApi%.endSession%(player%)"), srv:find("if hasCloseWindow and rootNow then")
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

print(string.format("glisse_freestyle : %d réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests en échec")
end
