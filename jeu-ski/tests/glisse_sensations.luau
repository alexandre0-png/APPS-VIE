-- Sensations de glisse, logique pure : saltos (physique, réception, score), orientation lue par le serveur (lacet et
-- salto depuis la CFrame), validation serveur des saltos (vitesse, réception à l'envers), chiffres de score flottants
-- (paliers, rebond, montée, fondu), combo affiché, vibration de caméra selon la vitesse, relèvement rapide.
local roblox = require("@lune/roblox")
local Terrain = require("./lib/Terrain")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local Tricks = require("../src/ReplicatedStorage/Modules/Glisse/GlisseTricks")
local ScoreFx = require("../src/ReplicatedStorage/Modules/Glisse/GlisseScoreFx")
local CameraMath = require("../src/ReplicatedStorage/Modules/Glisse/GlisseCameraMath")
local Pose = require("../src/ReplicatedStorage/Modules/Glisse/GlissePose")
local Validator = require("../src/ServerScriptService/Glisse/FreestyleValidator")
local V = Terrain.V
local CFrame, Vector3 = roblox.CFrame, roblox.Vector3
local PI = math.pi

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

-- Vol libre au-dessus d'un sol plat : salto tenu `hold` secondes puis relâché ; retourne événements et état.
local function flipJump(disc: string, hold: number, dir: number, assist: any?)
	local ctx = Physics.newContext(Config, V, disc, assist or "off")
	local flat = Terrain.slope(Config, 0)
	local s = Physics.newState(ctx, V.new(0, 0, 0), 0)
	s.grounded = false
	s.pos = V.new(0, 0.5, 0)
	s.vel = V.new(0, 70, -30) -- ~1,17 s de vol
	local events = {}
	local t = 0
	while t < 3 do
		local inp = { steer = 0, tuck = 0, brake = 0, jump = false, flip = if t < hold then dir else 0 }
		for _, e in Physics.step(ctx, s, inp, flat, 1 / 60) do
			table.insert(events, e)
		end
		t += 1 / 60
		if s.grounded then
			break
		end
	end
	return events, s
end
local function find(events, kind)
	for _, e in events do
		if e.type == kind then
			return e
		end
	end
	return nil
end

-- 1. Physique des saltos -------------------------------------------------------------------------------------------
do
	local rate = Config.disciplines.ski.airFlipRate
	-- tenu juste ce qu'il faut pour ~un tour (montée en rotation + amortissement compris)
	local best = nil
	for _, hold in { 0.55, 0.6, 0.65, 0.7, 0.75, 0.8 } do
		local ev = flipJump("ski", hold, 1)
		local land = find(ev, "land")
		if land and not find(ev, "crash") then
			best = land
			break
		end
	end
	check("backflip complet : réception debout", best ~= nil)
	if best then
		check("backflip : rotation cumulée ≈ 360°", math.abs(best.airFlip - 2 * PI) < math.rad(40), math.deg(best.airFlip))
		check("backflip : compté par le score", Tricks.flipCount(tc, best.airFlip) == 1)
	end
	local ev2 = flipJump("ski", 0.3, 1)
	local crash = find(ev2, "crash")
	check("demi-salto : chute à la réception (à l'envers)", crash ~= nil and crash.reason == "reception_salto", crash and crash.reason)
	local ev3 = flipJump("snowboard", 0.65, -1)
	local l3 = find(ev3, "land")
	check("frontflip planche : rotation négative", l3 ~= nil and l3.airFlip < -PI, l3 and math.deg(l3.airFlip))
	-- assistance : un salto relâché un peu tôt est ramené debout
	local evA = flipJump("ski", 0.55, 1, "strong")
	check("assistance : salto presque complet ramené debout", find(evA, "crash") == nil and find(evA, "land") ~= nil)
	local evN = flipJump("ski", 0.55, 1, "off")
	local lN = find(evN, "land")
	check("sans assistance : même salto jugé sur l'angle réel", lN == nil or Tricks.flipCount(tc, lN.airFlip) ~= nil)
	-- au sol, aucune rotation ne s'accumule
	local ctx = Physics.newContext(Config, V, "ski", "off")
	local slope = Terrain.slope(Config, 15)
	local s = Physics.newState(ctx, V.new(0, 0, 0), 0)
	s.grounded = true
	for _ = 1, 60 do
		Physics.step(ctx, s, { steer = 0, tuck = 0, brake = 0, jump = false, flip = 1 }, slope, 1 / 60)
	end
	check("au sol : pas de salto", s.flip == 0 and s.airFlip == 0)
	check("vitesse de salto : un tour possible sur un tremplin standard (~1 s de vol), pas instantané", rate > 2 * PI / 1.0 and rate < 2 * PI / 0.5, rate)
end

-- 2. Score des saltos ----------------------------------------------------------------------------------------------
do
	check("flipCount : 1 backflip", Tricks.flipCount(tc, 2 * PI) == 1)
	check("flipCount : frontflip négatif", Tricks.flipCount(tc, -2 * PI) == -1)
	check("flipCount : double", Tricks.flipCount(tc, 4 * PI + 0.2) == 2)
	check("flipCount : 1,5 tour -> 0", Tricks.flipCount(tc, 3 * PI) == 0)
	check("flipCount : au-delà de maxFlips -> 0", Tricks.flipCount(tc, 6 * PI) == 0)
	check("flipCount : NaN -> 0", Tricks.flipCount(tc, 0 / 0) == 0)
	local t1 = Tricks.evaluate(tc, { airTime = 1.1, airYaw = 0, airFlip = 2 * PI, quality = 1 })
	check("backflip seul : figure", t1 ~= nil and t1.flips == 1 and t1.points >= tc.flips[1])
	local t2 = Tricks.evaluate(tc, { airTime = 1.1, airYaw = 2 * PI, airFlip = 2 * PI, quality = 1 })
	check("backflip 360 : rotation et salto cumulés", t2 ~= nil and t2.points >= tc.flips[1] + tc.spins[360])
	local t3 = Tricks.evaluate(tc, { airTime = 0.5, airYaw = 0, airFlip = 2 * PI, quality = 1 })
	check("salto sur petit saut : compte (rotation réelle, pas un grab déclaratif)", t3 ~= nil and t3.flips == 1)
	-- combo : multiplicateur
	local sess = Tricks.newSession(tc)
	Tricks.onLand(sess, 1, { airTime = 1, airYaw = 2 * PI, quality = 1 })
	Tricks.onLand(sess, 2.5, { airTime = 1, airYaw = 0, airFlip = 2 * PI, quality = 1 })
	check("combo : 2 figures, ×1,25", #sess.combo.tricks == 2 and Tricks.comboMult(tc, 2) == 1.25)
	local before = Tricks.comboValue(sess)
	Tricks.onCrash(sess)
	check("chute : combo perdu", before > 0 and Tricks.comboValue(sess) == 0 and sess.score == 0)
end

-- 3. Orientation lue par le serveur ----------------------------------------------------------------------------------
do
	local up = Vector3.yAxis
	local function rootCf(yaw: number, flip: number, bodyYaw: number): any
		return CFrame.new(10, 50, 20) * CFrame.Angles(0, yaw, 0) * CFrame.new(0, 3, 0) * CFrame.Angles(flip, 0, 0) * CFrame.Angles(0, bodyYaw, 0)
	end
	local okAll, worst = true, 0
	for _, bodyYaw in { 0, PI / 2 } do
		for _, yaw in { 0, 1, -2.5 } do
			for _, flip in { 0, 0.5, 1.4, 2.8, -1.2, -2.9 } do
				local y, f = Validator.orientation(rootCf(yaw, flip, bodyYaw), bodyYaw, CFrame, up)
				local ey = math.abs(Physics.wrapAngle(y - yaw))
				local ef = math.abs(Physics.wrapAngle(f - flip))
				worst = math.max(worst, ey, ef)
				okAll = okAll and ey < 1e-3 and ef < 1e-3
			end
		end
	end
	check("orientation : lacet et salto retrouvés (ski et planche, toutes positions)", okAll, worst)
	-- sans salto, identique à l'ancienne lecture (LookVector - bodyYaw)
	local cf = rootCf(0.7, 0, PI / 2)
	local y = Validator.orientation(cf, PI / 2, CFrame, up)
	local old = Physics.wrapAngle(Physics.yawOf(cf.LookVector) - PI / 2)
	check("orientation sans salto = ancienne lecture du lacet", math.abs(Physics.wrapAngle(y - old)) < 1e-3)
end

-- 4. Validation serveur des saltos ---------------------------------------------------------------------------------
do
	local G = Config.world.gravity
	-- phase ballistique de `T` s avec salto total `total` (rad), échantillonnée à 30 Hz ; fin au sol
	local function run(total: number, T: number, landFlip: number?)
		local r = Validator.newRun(Config, Tricks, "ski", 0, "flip")
		local vy = G * T / 2
		local out = {}
		local function push(s)
			for _, e in Validator.runPush(r, s) do
				table.insert(out, e)
			end
		end
		-- lèvre de tremplin à 35° : le corps posé dessus « lit » 35° de salto, retirés par le serveur (groundPitch)
		local lip = math.rad(35)
		push({ t = 0, x = 0, y = 0, z = 0, groundY = 0, yaw = 0, flip = lip, groundPitch = lip })
		push({ t = 0.02, x = 0, y = 0, z = -0.6, groundY = 0, yaw = 0, flip = lip, groundPitch = lip })
		local n = math.floor(T * 30)
		for i = 1, n do
			local t = i / 30
			push({ t = 0.02 + t, x = 0, y = vy * t - G * t * t / 2, z = -60 * t, groundY = 0, yaw = 0, flip = Physics.wrapAngle(total * t / T) })
		end
		-- réception sur une pente de 25° (descente) : le corps posé lit -25°, retirés aussi
		local land = -math.rad(25)
		push({ t = 0.02 + T + 0.03, x = 0, y = 0, z = -60 * (T + 0.03), groundY = 0, yaw = 0, flip = Physics.wrapAngle((landFlip or total) + land), groundPitch = land })
		return out
	end
	-- faux saut : même vol, mais décollage d'un sol PLAT (aucune lèvre) -> vitesse verticale impossible
	local function runFlat(T: number)
		local r = Validator.newRun(Config, Tricks, "ski", 0, "flat")
		local vy = G * T / 2
		local out = {}
		local function push(s)
			for _, e in Validator.runPush(r, s) do
				table.insert(out, e)
			end
		end
		push({ t = 0, x = 0, y = 0, z = 0, groundY = 0, yaw = 0, flip = 0, groundPitch = 0 })
		push({ t = 0.02, x = 0, y = 0, z = -0.6, groundY = 0, yaw = 0, flip = 0, groundPitch = 0 })
		for i = 1, math.floor(T * 30) do
			local t = i / 30
			push({ t = 0.02 + t, x = 0, y = vy * t - G * t * t / 2, z = -20 * t, groundY = 0, yaw = 0, flip = Physics.wrapAngle(2 * PI * t / T) })
		end
		push({ t = 0.02 + T + 0.03, x = 0, y = 0, z = -20 * (T + 0.03), groundY = 0, yaw = 0, flip = 0, groundPitch = 0 })
		return out
	end
	local function kinds(out)
		local k = {}
		for _, e in out do
			k[e.type] = (k[e.type] or 0) + 1
			if e.trick then
				k.trick = e.trick
			end
			if e.type == "rejected" then
				k.reason = e.reason
			end
		end
		return k
	end
	local ok = kinds(run(2 * PI, 1.2))
	check("serveur : backflip à vitesse réaliste -> figure", ok.trick ~= nil and ok.trick.flips == 1, ok.reason)
	local fast = kinds(run(4 * PI, 0.7))
	check("serveur : double salto en 0,7 s (trop rapide) -> rejet", fast.rejected ~= nil and fast.reason == "spin_rate", fast.reason)
	local upside = kinds(run(PI, 1.2))
	check("serveur : réception à l'envers -> chute constatée", upside.crash ~= nil and upside.trick == nil)
	local none = kinds(run(0, 1.2))
	check("serveur : sans salto, rien de changé (big air)", none.rejected == nil and none.crash == nil)
	local flat = kinds(runFlat(1.2))
	check("serveur : faux saut depuis le plat (72 studs/s vers le haut) -> rejet", flat.rejected ~= nil and flat.reason == "ballistic" and flat.trick == nil, flat.reason)
	check("serveur : salto atteignable borné par la physique", Validator.maxFlipFor(Config, "ski", 0.45) < 2 * PI and Validator.maxFlipFor(Config, "ski", 1.0) > 2 * PI)
	local svc = (require("@lune/fs").readFile("src/ServerScriptService/Glisse/FreestyleService.server.luau"))
	check("service : pente du sol toujours mesurée par le serveur (contrôle du décollage actif)", svc:find("groundPitch = if hit then Validator%.groundPitch") ~= nil)
	check("pente du sol : lèvre montante positive", Validator.groundPitch(0, math.cos(0.5), math.sin(0.5), 0) > 0.49)
end

-- 5. Chiffres de score flottants -------------------------------------------------------------------------------------
do
	local fx = Config.scoreFx
	check("palier : 100 -> 1", ScoreFx.tierOf(Config, 100) == 1)
	check("palier : 450 -> 2", ScoreFx.tierOf(Config, 450) == 2)
	check("palier : 1400 -> 3", ScoreFx.tierOf(Config, 1400) == 3)
	check("palier : 5000 -> dernier", ScoreFx.tierOf(Config, 5000) == #fx.tiers)
	check("palier : NaN -> 1", ScoreFx.tierOf(Config, 0 / 0) == 1)
	local p = ScoreFx.newPopup(Config, 1600, 10)
	local final = fx.tiers[p.tier].scale
	local maxScale, lastRise, mono = 0, -1, true
	for i = 0, 40 do
		local a = ScoreFx.popupAt(Config, p, 10 + i * fx.life / 40)
		maxScale = math.max(maxScale, a.scale)
		mono = mono and a.rise >= lastRise
		lastRise = a.rise
	end
	check("rebond : dépasse la taille finale puis s'y pose", maxScale > final * 1.05 and math.abs(ScoreFx.popupAt(Config, p, 10 + fx.pop + 0.01).scale - final) < 1e-6, maxScale)
	check("montée continue", mono)
	check("début opaque, fin fondue", ScoreFx.popupAt(Config, p, 10.1).alpha == 1 and ScoreFx.popupAt(Config, p, 10 + fx.life - 0.05).alpha < 0.2)
	check("terminé après sa durée", ScoreFx.popupAt(Config, p, 10 + fx.life).done)
	check("points arrondis, jamais négatifs", ScoreFx.newPopup(Config, -5, 0).points == 0 and ScoreFx.newPopup(Config, 349.6, 0).points == 350)
	local c = ScoreFx.comboText(3, 1.5, 1234.4)
	check("combo : ×1.5 · 1234", c ~= nil and c.mult == "1.5" and c.value == 1234 and c.count == 3, c and c.mult)
	check("combo : ×2", ScoreFx.comboText(5, 2, 10).mult == "2")
	check("combo : ×1.25", ScoreFx.comboText(2, 1.25, 10).mult == "1.25")
	check("combo vide : rien", ScoreFx.comboText(0, 1, 0) == nil)
	check("pool mobile borné", fx.maxPopups >= 2 and fx.maxPopups <= 6)
end

-- 6. Caméra : vibration selon la vitesse ---------------------------------------------------------------------------
do
	local function amp(speed: number, reduced: boolean): number
		local cam = CameraMath.new()
		local s = { speed = speed, vel = V.new(0, 0, -speed), yaw = 0, grounded = true, crashed = false, airTime = 0, bank = 0, bumpOffset = 0 }
		local m = 0
		for _ = 1, 120 do
			local o = CameraMath.update(cam, Config, s, reduced, 1 / 60)
			m = math.max(m, math.abs(o.shakeX), math.abs(o.shakeY))
		end
		return m
	end
	check("lent : aucune vibration", amp(20, false) == 0)
	check("pleine vitesse : vibration légère", amp(Config.world.maxSpeed, false) > 0 and amp(Config.world.maxSpeed, false) < 0.2)
	check("caméra confort : aucune vibration", amp(Config.world.maxSpeed, true) == 0)
	check("FOV élargi avec la vitesse", Config.camera.fovKick > 0 and Config.camera.reduced.fovKick == 0)
end

-- 7. Pose : salto groupé -------------------------------------------------------------------------------------------
do
	local p = Pose.new()
	local out
	for _ = 1, 60 do
		out = Pose.update(p, Config, { grounded = false, flipRate = 6, tuck = 0, stability = 1 }, "ski", 1 / 60)
	end
	check("salto : position groupée", out.crouch > 0.8, out.crouch)
end

-- 8. Zéro friction : relèvement rapide -------------------------------------------------------------------------------
do
	local ctx = Physics.newContext(Config, V, "ski", "off")
	local flat = Terrain.slope(Config, 0)
	local s = Physics.newState(ctx, V.new(0, 0, 0), 0)
	s.grounded = true
	s.crashed = true
	s.vel = V.new(0, 0, -3)
	local t, up = 0, nil
	while t < 3 do
		-- relâché à la chute, puis NOUVEL appui « avant » à 0,2 s
		local tk = if t < 0.2 then 0 else 1
		for _, e in Physics.step(ctx, s, { steer = 0, tuck = tk, brake = 0, jump = false }, flat, 1 / 60) do
			if e.type == "getup" and up == nil then
				up = t
			end
		end
		t += 1 / 60
	end
	check("relevé dès qu'on pousse en avant (sans chercher la touche saut)", up ~= nil and up <= Config.crash.minTime + 0.05, up)
	-- « avant » tenu depuis la chute : pas de relevé sec en pleine glissade (relevé automatique une fois ralenti)
	local s3 = Physics.newState(ctx, V.new(0, 0, 0), 0)
	s3.grounded, s3.crashed, s3.vel = true, true, V.new(0, 0, -40)
	local early = false
	for i = 1, 20 do
		for _, e in Physics.step(ctx, s3, { steer = 0, tuck = 1, brake = 0, jump = false }, flat, 1 / 60) do
			if e.type == "getup" and i < 20 then
				early = true
			end
		end
	end
	check("« avant » tenu depuis la chute : pas de relevé sec à grande vitesse", not early)
	local s2 = Physics.newState(ctx, V.new(0, 0, 0), 0)
	s2.grounded, s2.crashed, s2.vel = true, true, V.new(0, 0, -3)
	local t2, up2 = 0, nil
	while t2 < 4 do
		for _, e in Physics.step(ctx, s2, { steer = 0, tuck = 0, brake = 0, jump = false }, flat, 1 / 60) do
			if e.type == "getup" and up2 == nil then
				up2 = t2
			end
		end
		t2 += 1 / 60
	end
	check("sans rien toucher : relevé automatique en moins de 1,5 s", up2 ~= nil and up2 <= 1.5, up2)
end

print(string.format("glisse_sensations : %d réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests en échec")
end
