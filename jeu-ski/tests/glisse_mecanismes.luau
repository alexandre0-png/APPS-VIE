-- Mécanismes de glisse variés, logique pure : rails et boîtes (géométrie, entrée, physique, sorties, points, validation
-- serveur, banc de triche), arrêt neige avec gerbe, aspiration en course (bornée), accessibilité (assistance de
-- virage, vibration caméra), neiges différenciées (damée, poudreuse, glace).
local roblox = require("@lune/roblox")
local Terrain = require("./lib/Terrain")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local Grind = require("../src/ReplicatedStorage/Modules/Glisse/GlisseGrind")
local Draft = require("../src/ReplicatedStorage/Modules/Glisse/GlisseDraft")
local Tricks = require("../src/ReplicatedStorage/Modules/Glisse/GlisseTricks")
local GlisseInput = require("../src/ReplicatedStorage/Modules/Glisse/GlisseInput")
local CameraMath = require("../src/ReplicatedStorage/Modules/Glisse/GlisseCameraMath")
local Rules = require("../src/ReplicatedStorage/Modules/Glisse/GlisseClientRules")
local Validator = require("../src/ServerScriptService/Glisse/FreestyleValidator")
local V = Terrain.V
local CFrame, Vector3 = roblox.CFrame, roblox.Vector3

local passed, failed = 0, 0
local function check(name: string, cond: boolean, detail: any?)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name .. (if detail ~= nil then " -> " .. tostring(detail) else ""))
	end
end
local gc = Config.grind

-- Rail de 28 studs le long de -Z, dessus à y = 2, centré en (0, ?, -50)
local railCf = CFrame.new(0, 1.4, -50)
local rail = Grind.railFromPart(Config, Vector3, railCf, Vector3.new(0.6, 1.2, 28), "rail", "r1")
local box = Grind.railFromPart(Config, Vector3, railCf, Vector3.new(3, 1.6, 24), "box", "b1")

-- 1. Géométrie et entrée --------------------------------------------------------------------------------------------
do
	check("rail : longueur et dessus", rail ~= nil and math.abs(rail.length - 28) < 1e-6 and math.abs(rail.p0.Y - 2) < 1e-6)
	check("boîte : largeur utile = sa largeur", box ~= nil and math.abs(box.halfWidth - 1.5) < 1e-6 and box.kind == "box")
	check("pièce trop courte : pas un rail", Grind.railFromPart(Config, Vector3, railCf, Vector3.new(1, 1, 3), "rail", "x") == nil)
	check("pièce penchée sur le côté : pas un rail", Grind.railFromPart(Config, Vector3, railCf * CFrame.Angles(0, 0, 1.2), Vector3.new(1, 1, 20), "rail", "x") == nil)
	local mid = Vector3.new(0, 2.5, -50)
	check("entrée alignée (dans un sens)", Grind.canEnter(Config, rail, mid, Vector3.new(0, -3, -25)) ~= nil)
	check("entrée alignée (sens inverse)", Grind.canEnter(Config, rail, mid, Vector3.new(0, -3, 25)) ~= nil)
	check("en travers : pas d'entrée", Grind.canEnter(Config, rail, mid, Vector3.new(25, -3, 0)) == nil)
	check("trop lent : pas d'entrée", Grind.canEnter(Config, rail, mid, Vector3.new(0, -1, -5)) == nil)
	check("en montant franchement : pas d'entrée (on passe au-dessus)", Grind.canEnter(Config, rail, mid, Vector3.new(0, 20, -25)) == nil)
	check("trop à côté : pas d'entrée", Grind.canEnter(Config, rail, Vector3.new(3, 2.5, -50), Vector3.new(0, -3, -25)) == nil)
	check("trop haut : pas d'entrée", Grind.canEnter(Config, rail, Vector3.new(0, 6, -50), Vector3.new(0, -3, -25)) == nil)
	check("bout du rail : pas d'entrée", Grind.canEnter(Config, rail, Vector3.new(0, 2.5, -36.1), Vector3.new(0, -3, -25)) == nil)
end

-- 2. Physique : entrée en l'air, glisse jusqu'au bout, saut, perte d'équilibre ----------------------------------------
local function ride(input: any, steps: number?)
	local ctx = Physics.newContext(Config, V, "snowboard", "off")
	Physics.setRails(ctx, { rail }, Grind)
	local flat = Terrain.slope(Config, 0)
	local s = Physics.newState(ctx, V.new(0, 3, -37.5), 0)
	s.grounded = false
	s.vel = V.new(0, -2, -22)
	local ev = {}
	for _ = 1, steps or 240 do
		for _, e in Physics.step(ctx, s, input(s), flat, 1 / 60) do
			table.insert(ev, e)
		end
	end
	return ev, s
end
local function first(ev, kind)
	for _, e in ev do
		if e.type == kind then
			return e
		end
	end
	return nil
end
do
	local ev = ride(function()
		return { steer = 0, tuck = 0, brake = 0, jump = false }
	end)
	local st, en = first(ev, "grind_start"), first(ev, "grind_end")
	check("physique : entrée sur le rail", st ~= nil and st.kind == "rail")
	check("physique : sortie en bout de rail", en ~= nil and en.reason == "end", en and en.reason)
	check("physique : durée ≈ longueur / vitesse", en ~= nil and en.duration > 0.8 and en.duration < 2.2, en and en.duration)
	check("physique : décollage à la sortie (figures possibles ensuite)", first(ev, "takeoff") ~= nil)
	local evJ = ride(function(s)
		return { steer = 0, tuck = 0, brake = 0, jump = s.grind ~= nil and s.grind.time > 0.4 }
	end)
	local enJ = first(evJ, "grind_end")
	check("physique : saut de sortie", enJ ~= nil and enJ.reason == "jump")
	local evB = ride(function(s)
		return { steer = if s.grind then 1 else 0, tuck = 0, brake = 0, jump = false }
	end)
	local enB = first(evB, "grind_end")
	check("physique : virage tenu -> perte d'équilibre (sortie, pas de chute)", enB ~= nil and enB.reason == "balance" and first(evB, "crash") == nil, enB and enB.reason)
	-- équilibre tenu activement : on va au bout
	local evC = ride(function(s)
		local g = s.grind
		return { steer = if g then -g.balance * 2 - g.drift else 0, tuck = 0, brake = 0, jump = false }
	end)
	check("physique : équilibre corrigé -> bout du rail", (first(evC, "grind_end") or {}).reason == "end")
	-- sans rails injectés : rien ne change
	local ctx = Physics.newContext(Config, V, "ski", "off")
	local s = Physics.newState(ctx, V.new(0, 3, -37.5), 0)
	s.vel = V.new(0, -2, -22)
	local any = false
	for _ = 1, 60 do
		for _, e in Physics.step(ctx, s, {}, Terrain.slope(Config, 0), 1 / 60) do
			any = any or e.type == "grind_start"
		end
	end
	check("sans rails : jamais de grind", not any)
end

-- 3. Points et combo -------------------------------------------------------------------------------------------------
do
	for _, d in { 0.1, 0.3, 1, 2.5, 6, 20 } do
		for _, k in { "rail", "box" } do
			check(string.format("points client = serveur (%s %.1f s)", k, d), Grind.points(Config, d, k) == Validator.grindPoints(Config, d, k))
		end
	end
	check("sous la durée minimale : 0", Grind.points(Config, 0.2, "rail") == 0)
	check("durée bornée", Grind.points(Config, 60, "rail") == Grind.points(Config, gc.maxDuration, "rail"))
	local sess = Tricks.newSession(Config.tricks)
	Tricks.onLand(sess, 1, { airTime = 1, airYaw = 2 * math.pi, quality = 1 })
	local tr = Tricks.onGrind(sess, 2, 1.5, "rail", Grind.points(Config, 1.5, "rail"))
	check("grind ajouté au combo", tr ~= nil and tr.grind == 1.5 and #sess.combo.tricks == 2)
	check("grind sans points : rien", Tricks.onGrind(sess, 2, 0.1, "rail", 0) == nil)
end

-- 4. Validation serveur ---------------------------------------------------------------------------------------------
do
	-- échantillons serveur : sol, puis sur le rail (s.rail = { id, kind, along }), puis sol
	local function serve(samples)
		local run = Validator.newRun(Config, Tricks, "snowboard", 0, "g")
		local out = {}
		for _, s in samples do
			for _, e in Validator.runPush(run, s) do
				table.insert(out, e)
			end
		end
		-- la suite du flux (au sol) clôt le grind en attente de reprise
		local last = samples[#samples]
		for _, e in Validator.runPush(run, { t = last.t + 1, x = last.x, y = 0, z = last.z - 20, groundY = 0, yaw = 0 }) do
			table.insert(out, e)
		end
		return out
	end
	local function railRun(duration: number, speed: number, hz: number, alongFn: ((number) -> number)?)
		local list = {}
		table.insert(list, { t = 0, x = 0, y = 0, z = 2, groundY = 0, yaw = 0 })
		-- approche aérienne (ollie) au-dessus du rail : l'entrée se fait depuis les airs
		table.insert(list, { t = 0.05, x = 0, y = 2.8, z = 0.5, groundY = 0, yaw = 0 })
		local n = math.floor(duration * hz)
		for i = 0, n do
			local t = 0.1 + i / hz
			local along = if alongFn then alongFn(i / hz) else speed * i / hz
			table.insert(list, { t = t, x = 0, y = 2, z = -along, groundY = 2, yaw = 0, rail = { id = "r1", kind = "rail", along = along } })
		end
		table.insert(list, { t = 0.1 + n / hz + 0.05, x = 0, y = 0, z = -speed * duration - 2, groundY = 0, yaw = 0 })
		return serve(list)
	end
	local function find(out, kind, reason)
		for _, e in out do
			if e.type == kind and (reason == nil or e.reason == reason) then
				return e
			end
		end
		return nil
	end
	local ok = railRun(1.2, 20, 30)
	check("serveur : grind honnête -> figure", find(ok, "grind") ~= nil and find(ok, "grind").trick ~= nil)
	check("serveur : grind honnête à 10 Hz aussi", find(railRun(1.2, 20, 10), "grind") ~= nil)
	check("serveur : trop court -> rien", find(railRun(0.15, 20, 30), "grind") == nil)
	-- triches
	local stall = railRun(4, 0, 30)
	check("triche : immobile sur le rail -> refusé (grind_stall)", find(stall, "rejected", "grind_stall") ~= nil and find(stall, "grind") == nil)
	local creep = railRun(4, 2, 30)
	check("triche : rampe lente sur le rail -> refusé", find(creep, "rejected", "grind_stall") ~= nil)
	local tp = railRun(1.2, 20, 30, function(t)
		return if t > 0.6 then 200 else t * 20
	end)
	check("triche : téléportation le long du rail -> refusé (grind_speed)", find(tp, "rejected", "grind_speed") ~= nil and find(tp, "grind") == nil)
	-- banc : 300 essais de triche au hasard (vitesse 0..5 studs/s ou sauts > vitesse max) : tous refusés
	local seed = 7
	local function rnd()
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed / 2147483648
	end
	local accepted = 0
	for _ = 1, 300 do
		local mode = rnd()
		local out
		if mode < 0.5 then
			out = railRun(1 + rnd() * 4, rnd() * 5, 10 + rnd() * 20)
		else
			local jumpAt = 0.2 + rnd() * 0.5
			out = railRun(1.2, 20, 10 + rnd() * 20, function(t)
				return if t > jumpAt then 300 + t * 20 else t * 20
			end)
		end
		if find(out, "grind") then
			accepted += 1
		end
	end
	check("banc de triche grind : 0 / 300 accepté", accepted == 0, accepted)
	-- nouveaux refus (revue sécurité E1/E2/M1)
	local function seq(samples)
		return serve(samples)
	end
	local function onRail(t, along, extra)
		local r = { id = "r1", kind = "rail", along = along, slope = 0 }
		if extra then
			for k, v in extra do
				r[k] = v
			end
		end
		return { t = t, x = 0, y = 2, z = -along, groundY = 2, yaw = 0, rail = r }
	end
	-- demi-tour sur le rail
	local rev = { { t = -0.3, x = 0, y = 0, z = 6, groundY = 0, yaw = 0 }, { t = 0, x = 0, y = 2.8, z = 0, groundY = 0, yaw = 0 } }
	for i = 0, 30 do
		table.insert(rev, onRail(0.1 + i / 30, 20 * i / 30))
	end
	for i = 1, 30 do
		table.insert(rev, onRail(1.1 + i / 30, 20 - 20 * i / 30))
	end
	table.insert(rev, { t = 2.2, x = 0, y = 0, z = 3, groundY = 0, yaw = 0 })
	check("triche : demi-tour sur le rail -> refusé (grind_reverse)", find(seq(rev), "rejected", "grind_reverse") ~= nil)
	-- entrée depuis la neige (pieds au niveau du sol juste avant)
	local snow = { { t = 0, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 } }
	for i = 0, 30 do
		table.insert(snow, onRail(0.1 + i / 30, 20 * i / 30))
	end
	table.insert(snow, { t = 1.2, x = 0, y = 0, z = -25, groundY = 0, yaw = 0 })
	check("triche : entrée depuis la neige -> refusé (grind_entry)", find(seq(snow), "rejected", "grind_entry") ~= nil and find(seq(snow), "grind") == nil)
	-- boîte basse prise depuis la neige : le client l'accepte (GlisseGrind.canEnter), le serveur aussi
	local low = { { t = 0, x = 0, y = 0.95, z = 0, groundY = 0.95, yaw = 0 } }
	for i = 0, 30 do
		table.insert(low, onRail(0.1 + i / 30, 20 * i / 30))
	end
	for i = 0, 20 do
		table.insert(low, { t = 1.2 + i / 30, x = 0, y = 0.95, z = -25 - i, groundY = 0.95, yaw = 0 })
	end
	check("rail pris depuis la neige à hauteur du dessus -> compté", find(seq(low), "grind") ~= nil and find(seq(low), "rejected") == nil)
	-- même rail repris dans le délai
	local again = { { t = -0.3, x = 0, y = 0, z = 6, groundY = 0, yaw = 0 } }
	for rep = 0, 1 do
		local t0 = rep * 2
		table.insert(again, { t = t0, x = 0, y = 2.8, z = 0, groundY = 0, yaw = 0 })
		for i = 0, 30 do
			table.insert(again, onRail(t0 + 0.1 + i / 30, 20 * i / 30))
		end
		table.insert(again, { t = t0 + 1.2, x = 0, y = 0, z = -25, groundY = 0, yaw = 0 })
	end
	local outAgain = seq(again)
	local grinds = 0
	for _, e in outAgain do
		if e.type == "grind" then
			grinds += 1
		end
	end
	check("même rail repris dans le délai -> 1 seul grind compté, sans signalement", grinds == 1 and find(outAgain, "rejected") == nil, grinds)
	-- montée qui accélère
	local climb = { { t = -0.3, x = 0, y = 0, z = 6, groundY = 0, yaw = 0 }, { t = 0, x = 0, y = 2.8, z = 0, groundY = 0, yaw = 0 } }
	for i = 0, 30 do
		local tt = i / 30
		table.insert(climb, onRail(0.1 + tt, 10 * tt + 15 * tt * tt, { slope = 0.3 }))
	end
	table.insert(climb, { t = 1.2, x = 0, y = 0, z = -25, groundY = 0, yaw = 0 })
	check("triche : accélération en montée -> refusé (grind_climb)", find(seq(climb), "rejected", "grind_climb") ~= nil)
	-- bande de mesure serveur : la neige à côté d'un rail (1,3 stud sous le dessus) n'est pas « sur le rail »
	check("mesure serveur : neige à côté du rail hors bande", -1.3 < -gc.serverBelow and gc.serverAbove <= Config.freestyle.airHeight)

	-- points serveur = points client
	local e = find(ok, "grind")
	check("serveur : points = Grind.points(durée mesurée)", e ~= nil and e.trick.points == Grind.points(Config, e.duration, "rail"))
end

-- 5. Arrêt neige ------------------------------------------------------------------------------------------------------
do
	local function brakeFrom(speed: number, disc: string)
		local ctx = Physics.newContext(Config, V, disc, "off")
		local flat = Terrain.slope(Config, 0)
		local s = Physics.newState(ctx, V.new(0, 0, 0), 0)
		s.grounded = true
		s.vel = V.new(0, 0, -speed)
		local stop = nil
		for _ = 1, 300 do
			for _, e in Physics.step(ctx, s, { steer = 0, tuck = 0, brake = 1, jump = false }, flat, 1 / 60) do
				if e.type == "snow_stop" then
					stop = e
				end
			end
		end
		return stop
	end
	local a = brakeFrom(45, "snowboard")
	check("arrêt neige (planche, 45 studs/s) : événement gerbe", a ~= nil and a.peak >= 40, a and a.peak)
	check("arrêt neige (ski, chasse-neige, 40 studs/s)", brakeFrom(40, "ski") ~= nil)
	check("freinage depuis 10 studs/s : pas de gerbe", brakeFrom(10, "snowboard") == nil)
end

-- 6. Aspiration (course) ----------------------------------------------------------------------------------------------
do
	local lead = { pos = Vector3.new(0, 0, -100), vel = Vector3.new(0, 0, -60) }
	local function me(x, z, vz)
		return { pos = Vector3.new(x, 0, z), vel = Vector3.new(0, 0, vz or -60) }
	end
	check("derrière, dans l'axe, 6 studs : aspiration", Draft.target(Config, me(0, -94), { lead }) > 0.5)
	check("trop loin (30 studs) : rien", Draft.target(Config, me(0, -70), { lead }) == 0)
	check("trop près (1 stud) : rien", Draft.target(Config, me(0, -99), { lead }) == 0)
	check("à côté (hors cône) : rien", Draft.target(Config, me(6, -94), { lead }) == 0)
	check("devant : rien", Draft.target(Config, me(0, -106), { lead }) == 0)
	check("lent : rien", Draft.target(Config, me(0, -94, -10), { lead }) == 0)
	check("en sens inverse : rien", Draft.target(Config, me(0, -94, 60), { lead }) == 0)
	local lv = Draft.smooth(Config, 0, 1, 1 / 60)
	check("montée progressive (pas instantanée)", lv > 0 and lv < 0.1, lv)
	for _ = 1, 60 do
		lv = Draft.smooth(Config, lv, 1, 1 / 60)
	end
	check("montée complète en moins d'une seconde", lv == 1, lv)
	for _ = 1, 30 do
		lv = Draft.smooth(Config, lv, 0, 1 / 60)
	end
	check("retombée rapide", lv == 0)
	-- physique : vitesse d'équilibre plus haute en aspiration, jamais au-delà du plafond
	local function terminal(draft: number)
		local ctx = Physics.newContext(Config, V, "ski", "off")
		local slope = Terrain.slope(Config, 14)
		local s = Physics.newState(ctx, V.new(0, 0, 0), 0)
		s.grounded = true
		for _ = 1, 60 * 40 do
			Physics.step(ctx, s, { steer = 0, tuck = 1, brake = 0, jump = false, draft = draft }, slope, 1 / 60)
		end
		return s.speed
	end
	local v0, v1 = terminal(0), terminal(1)
	check("aspiration : vitesse un peu plus haute", v1 > v0 + 1, string.format("%.1f -> %.1f", v0, v1))
	check("aspiration : bornée (≤ +20 %) et sous le plafond", v1 <= v0 * 1.2 and v1 <= Config.world.maxSpeed, v1)
end

-- 7. Accessibilité ----------------------------------------------------------------------------------------------------
do
	local v = Rules.settingsFrom(Config, { Ski_TurnAssist = true, Ski_CameraShake = false })
	check("réglages : assistance de virage", v.turnAssist == true)
	check("réglages : vibration coupée", v.cameraShake == false)
	check("réglages par défaut : vibration active, pas d'assistance", Rules.settingsFrom(Config, {}).cameraShake == true and Rules.settingsFrom(Config, {}).turnAssist == false)
	local function steerAfter(ta: boolean)
		local s = GlisseInput.new(Config)
		s.turnAssist = ta
		local out
		for _ = 1, 120 do
			out = GlisseInput.update(s, { right = true }, 1 / 60)
		end
		return out.steer
	end
	check("assistance de virage : amplitude bornée", steerAfter(true) <= Config.turnAssist.maxSteer + 1e-6 and steerAfter(false) > 0.95)
	local cam = CameraMath.new()
	cam.noShake = true
	local st = { speed = Config.world.maxSpeed, vel = V.new(0, 0, -Config.world.maxSpeed), yaw = 0, grounded = true, crashed = false, airTime = 0, bank = 0, bumpOffset = 1 }
	local m = 0
	for _ = 1, 60 do
		local o = CameraMath.update(cam, Config, st, false, 1 / 60)
		m = math.max(m, math.abs(o.shakeX), math.abs(o.shakeY))
	end
	check("caméra sans vibration (bosses et vitesse)", m == 0)
end

-- 8. Neiges différenciées -----------------------------------------------------------------------------------------------
do
	local sn = Config.snowTypes
	check("glace : moins d'accroche que la damée", sn.glacee.grip < sn.damee.grip)
	check("poudreuse : plus de frottement / enfoncement que la damée", sn.poudreuse.friction > sn.damee.friction or sn.poudreuse.sink > sn.damee.sink)
	local function terminal(snow: string)
		local ctx = Physics.newContext(Config, V, "ski", "off")
		local slope = Terrain.slope(Config, 14, snow)
		local s = Physics.newState(ctx, V.new(0, 0, 0), 0)
		s.grounded = true
		for _ = 1, 60 * 30 do
			Physics.step(ctx, s, { steer = 0, tuck = 1, brake = 0, jump = false }, slope, 1 / 60)
		end
		return s.speed
	end
	local d, p = terminal("damee"), terminal("poudreuse")
	check("poudreuse plus lente que la damée", p < d, string.format("%.1f / %.1f", p, d))
end

do -- contrat Interface : chaque attribut lu par settingsFrom est surveillé par le client (sinon le réglage est sans effet)
	local fsx = require("@lune/fs")
	local rules = fsx.readFile("src/ReplicatedStorage/Modules/Glisse/GlisseClientRules.luau")
	local client = fsx.readFile("src/StarterPlayer/StarterPlayerScripts/Glisse/GlisseClient.client.luau")
	local list = string.match(client, "local SETTING_ATTRS = (%b{})") or ""
	local n = 0
	for name in string.gmatch(rules, "attrs%.(Ski_[%w_]+)") do
		n += 1
		check("client surveille " .. name, string.find(list, '"' .. name .. '"', 1, true) ~= nil)
	end
	check("attributs de réglage trouvés", n >= 8, n)
end

print(string.format("glisse_mecanismes : %d réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests en échec")
end
