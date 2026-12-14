-- Tests Lune des modules purs autour de la glisse : commandes, caméra, chrono, pose, cohérence de la config.
local roblox = require("@lune/roblox")
local V = roblox.Vector3
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Input = require("../src/ReplicatedStorage/Modules/Glisse/GlisseInput")
local CameraMath = require("../src/ReplicatedStorage/Modules/Glisse/GlisseCameraMath")
local Chrono = require("../src/ReplicatedStorage/Modules/Glisse/GlisseChrono")
local Pose = require("../src/ReplicatedStorage/Modules/Glisse/GlissePose")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")

local passed, failed = 0, 0
local function check(name: string, cond: boolean, detail: any?)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name .. (if detail ~= nil then " -> " .. tostring(detail) else ""))
	end
end
local function finite(x)
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

-- Commandes ---------------------------------------------------------------------------------
do
	local st = Input.new(Config)
	local out
	for _ = 1, 6 do -- tapotement 0,1 s
		out = Input.update(st, { right = true, source = "keyboard" }, 1 / 60)
	end
	check("clavier : tapotement = virage léger (< 0,35)", out.steer > 0 and out.steer < 0.35, out.steer)
	for _ = 1, 60 do
		out = Input.update(st, { right = true, source = "keyboard" }, 1 / 60)
	end
	check("clavier : maintien = virage appuyé (> 0,9)", out.steer > 0.9, out.steer)
	for _ = 1, 30 do
		out = Input.update(st, { source = "keyboard" }, 1 / 60)
	end
	check("clavier : retour au centre rapide (< 0,05 en 0,5 s)", math.abs(out.steer) < 0.05, out.steer)
	local st2 = Input.new(Config)
	for _ = 1, 30 do
		out = Input.update(st2, { stickX = 0.08, stickY = -0.05, source = "gamepad" }, 1 / 60)
	end
	check("manette : zone morte", out.steer == 0 and out.brake == 0)
	for _ = 1, 60 do
		out = Input.update(st2, { stickX = -1, stickY = 1, source = "gamepad" }, 1 / 60)
	end
	check("manette : plein gauche + avant", out.steer < -0.95 and out.tuck > 0.95)
	check("courbe expo : demi-course < moitié", Input.shapeAxis(0.5, 0.1, 1.5) < 0.5)
	for _ = 1, 60 do
		out = Input.update(st2, { brakeTrigger = 1, source = "gamepad" }, 1 / 60)
	end
	check("gâchette frein", out.brake > 0.95)
	local st3 = Input.new(Config)
	out = Input.update(st3, { stickX = 0 / 0, stickY = math.huge, brakeTrigger = -math.huge, source = "touch" }, 0 / 0)
	check("entrées NaN : sortie finie et bornée", finite(out.steer) and finite(out.tuck) and finite(out.brake))
	out = Input.update(st3, nil, 1 / 60)
	check("entrée nil acceptée", finite(out.steer))
	local dx, dy = Input.touchAxes(Config, 100, 100, 100 + 500, 100)
	check("joystick tactile borné au rayon", math.abs(dx - 1) < 1e-6 and math.abs(dy) < 1e-6)
	dx, dy = Input.touchAxes(Config, 100, 100, 100, 100 - 35)
	check("joystick tactile : haut de l'écran = avant", dy > 0.4 and math.abs(dx) < 1e-6)
	local sa = Input.new(Config)
	sa.assist = true
	local sn = Input.new(Config)
	local oa, on
	for _ = 1, 10 do
		oa = Input.update(sa, { right = true }, 1 / 60)
		on = Input.update(sn, { right = true }, 1 / 60)
	end
	check("assistance : virages clavier plus progressifs", oa.steer < on.steer)
end

-- Caméra -----------------------------------------------------------------------------------
do
	local ctx = Physics.newContext(Config, V, "ski")
	local s = Physics.newState(ctx, V.new(0, 0, 0), 0)
	s.grounded = true
	local cam = CameraMath.new()
	s.speed, s.vel = 5, V.new(0, 0, -5)
	local slow = CameraMath.update(cam, Config, s, false, 1 / 60)
	for _ = 1, 300 do
		s.speed, s.vel = 110, V.new(0, 0, -110)
		CameraMath.update(cam, Config, s, false, 1 / 60)
	end
	local fast = CameraMath.update(cam, Config, s, false, 1 / 60)
	check("caméra : FOV plus large à haute vitesse", fast.fov > slow.fov + 8, slow.fov .. " -> " .. fast.fov)
	check("caméra : recul avec la vitesse", fast.distance > slow.distance + 3)
	check("caméra : distance plafonnée", fast.distance <= Config.camera.maxDistance + 1e-6)
	s.bank = 0.6
	for _ = 1, 120 do
		CameraMath.update(cam, Config, s, false, 1 / 60)
	end
	local rolled = CameraMath.update(cam, Config, s, false, 1 / 60)
	check("caméra : roulis en virage, borné", math.abs(rolled.roll) > 0.05 and math.abs(rolled.roll) <= Config.camera.maxRoll + 1e-6)
	local camR = CameraMath.new()
	local red
	for _ = 1, 300 do
		red = CameraMath.update(camR, Config, s, true, 1 / 60)
	end
	check("mouvements réduits : pas de roulis", math.abs(red.roll) < 1e-6)
	check("mouvements réduits : pas d'effet de FOV", math.abs(red.fov - Config.camera.baseFov) < 0.01, red.fov)
	CameraMath.kick(camR, 1)
	red = CameraMath.update(camR, Config, s, true, 1 / 60)
	check("mouvements réduits : pas de secousse", red.shakeX == 0 and red.shakeY == 0)
	s.grounded, s.airTime = false, 1
	local air
	for _ = 1, 120 do
		air = CameraMath.update(cam, Config, s, false, 1 / 60)
	end
	check("caméra : recul en l'air", air.distance > fast.distance)
	CameraMath.orbit(cam, Config, 1, 5)
	local orb = CameraMath.update(cam, Config, s, false, 1 / 60)
	check("orbite : tangage borné", orb.pitch <= Config.camera.orbitPitchMax + 1e-6)
	for _ = 1, 600 do
		orb = CameraMath.update(cam, Config, s, false, 1 / 60)
	end
	check("orbite : recentrage automatique", math.abs(cam.orbitYaw) < 0.02, cam.orbitYaw)
	s.speed, s.vel, s.yaw, s.bank = 0 / 0, V.new(0, 0, 0), 0 / 0, 0 / 0
	local bad = CameraMath.update(CameraMath.new(), Config, s, false, 0 / 0)
	check("caméra : entrées NaN -> sortie finie", finite(bad.yaw) and finite(bad.fov) and finite(bad.distance) and finite(bad.roll))
end

-- Chrono -----------------------------------------------------------------------------------
do
	local gate = {
		center = V.new(0, 0, -100),
		normal = V.new(0, 0, -1),
		right = V.new(1, 0, 0),
		halfWidth = 20,
		halfHeight = 10,
	}
	check("porte : franchie dans le bon sens", Chrono.crossed(gate, V.new(0, 1, -99), V.new(0, 1, -101)))
	check("porte : sens inverse ignoré", not Chrono.crossed(gate, V.new(0, 1, -101), V.new(0, 1, -99)))
	check("porte : hors largeur ignorée", not Chrono.crossed(gate, V.new(25, 1, -99), V.new(25, 1, -101)))
	check("porte : au-dessus ignorée", not Chrono.crossed(gate, V.new(0, 30, -99), V.new(0, 30, -101)))
	check("porte : NaN ignoré", not Chrono.crossed(gate, V.new(0 / 0, 1, -99), V.new(0, 1, -101)))
	local c = Chrono.new(Config)
	check("arrivée sans départ ignorée", Chrono.finish(c, 10) == nil)
	Chrono.start(c, 100)
	check("arrivée trop rapide ignorée", Chrono.finish(c, 101) == nil and c.state == "running")
	Chrono.split(c, 110)
	check("temps intermédiaire", c.splits[1] == 10)
	check("chrono en cours", Chrono.update(c, 120) == 20)
	check("arrivée", Chrono.finish(c, 130.5) == 30.5 and c.best == 30.5)
	Chrono.start(c, 200)
	Chrono.finish(c, 240)
	check("meilleur temps conservé", c.best == 30.5 and c.last == 40)
	Chrono.start(c, 300)
	Chrono.finish(c, 320)
	check("meilleur temps amélioré", c.best == 20)
	check("format", Chrono.format(83.456) == "1:23.46", Chrono.format(83.456))
	check("format zéro", Chrono.format(0) == "0:00.00")
	check("format invalide", Chrono.format(nil) == "--:--.--" and Chrono.format(0 / 0) == "--:--.--")
end

-- Pose -------------------------------------------------------------------------------------
do
	local ctx = Physics.newContext(Config, V, "snowboard")
	local s = Physics.newState(ctx, V.new(0, 0, 0), 0)
	s.grounded = true
	for _, disc in { "ski", "snowboard" } do
		local p = Pose.new()
		local out
		for _ = 1, 30 do
			s.tuck = 1
			out = Pose.update(p, Config, s, disc, 1 / 60)
		end
		local ok = true
		for _, a in out.joints do
			ok = ok and finite(a[1]) and finite(a[2]) and finite(a[3])
		end
		check(disc .. " : pose finie", ok and finite(out.rootDrop))
		check(disc .. " : recherche de vitesse = accroupi", out.crouch > 0.6, out.crouch)
		s.crashed = true
		out = Pose.update(p, Config, s, disc, 1 / 60)
		check(disc .. " : pose de chute", out.joints.LeftKnee ~= nil and out.crouch == 1)
		s.crashed = false
	end
	s.tuck, s.bank, s.stability = 0 / 0, 0 / 0, 0 / 0
	local out = Pose.update(Pose.new(), Config, s, "ski", 0 / 0)
	check("pose : entrées NaN -> finie", finite(out.crouch) and finite(out.rootDrop))
end

-- Cohérence de la configuration --------------------------------------------------------------
do
	local keys = {}
	for k in Config.disciplines.ski do
		keys[k] = true
	end
	local same = true
	for k in Config.disciplines.snowboard do
		if not keys[k] and k ~= "stanceSide" then
			same = false
			print("clé snowboard absente du ski : " .. k)
		end
	end
	for k in keys do
		if Config.disciplines.snowboard[k] == nil then
			same = false
			print("clé ski absente du snowboard : " .. k)
		end
	end
	check("disciplines : mêmes paramètres", same)
	local snowKeys = {
		"friction",
		"grip",
		"carveEff",
		"turn",
		"sink",
		"planeSpeed",
		"jump",
		"landSoftness",
		"stabilityLoss",
		"bump",
		"brakeGrip",
		"spray",
	}
	local allSnow = true
	for name, st in Config.snowTypes do
		for _, k in snowKeys do
			if type(st[k]) ~= "number" then
				allSnow = false
				print("neige " .. name .. " : " .. k .. " manquant")
			end
		end
		if st.planeSpeed <= 0 then
			allSnow = false
		end
	end
	check("neiges : 7 types complets", allSnow)
	local n = 0
	for _ in Config.snowTypes do
		n += 1
	end
	check("neiges : 7 types demandés", n == 7)
	local matOk = true
	for _, snow in Config.materialSnow do
		matOk = matOk and Config.snowTypes[snow] ~= nil
	end
	for _, seg in Config.devTrack.segments do
		matOk = matOk and Config.snowTypes[seg[3]] ~= nil
	end
	check("matériaux et banc : neiges existantes", matOk)
	check("neige par défaut existante", Config.snowTypes[Config.defaultSnow] ~= nil)
end

-- Cohérence avec le socle Technique (anti-triche, remotes) ------------------------------------------------------
do
	local Limits = require("../src/ReplicatedStorage/Config/Limits")
	local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")
	local mv = Limits.Movement
	local Plausibility = require("../src/ServerScriptService/AntiExploit/Plausibility")
	local glideLimit = Plausibility.horizontalLimit(mv, true, Config.world.maxSpeed)
	check("anti-triche : vitesse horizontale tolérée en glisse >= vitesse max de glisse", glideLimit >= Config.world.maxSpeed, glideLimit .. " < " .. Config.world.maxSpeed)
	check("anti-triche : repli = vitesse max de glisse", mv.GlideFallbackSpeed >= Config.world.maxSpeed)
	check("anti-triche : attribut de glisse = celui posé par GlisseServer", mv.GlideAttribute == "GlisseDiscipline")
	local maxJump = 0
	for _, d in Config.disciplines do
		maxJump = math.max(maxJump, d.jumpMax)
	end
	check("anti-triche : vitesse de montée tolérée >= ollie max", mv.MaxUpwardSpeed * mv.Tolerance >= maxJump)
	check("anti-triche : fenêtre de retour au départ > intervalle d'échantillonnage", Config.net.restartAllowSeconds > mv.SampleInterval * (mv.StrikesBeforeCorrection + 1))
	local N = Defs.Names
	for _, key in { "GlisseSetDiscipline", "GlisseSetState", "GlisseRestart", "GlisseRestartOk" } do
		check("remote déclarée : " .. key, N[key] ~= nil and Defs.Definitions[N[key]] ~= nil)
	end
	local enum = Defs.Definitions[N.GlisseSetDiscipline].args[1].enum
	local set = {}
	for _, v in enum do
		set[v] = true
	end
	local all = set.none == true
	for name in Config.disciplines do
		all = all and set[name] == true
	end
	check("remote discipline : liste autorisée = disciplines + none", all and #enum == 3)
	local st = Defs.Definitions[N.GlisseSetState]
	check("remote état : débit serveur >= débit client", st.rate.max / st.rate.per >= 1 / Config.net.stateMinInterval)
end

print(string.format("glisse_modules : %d réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests en échec")
end
