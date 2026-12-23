-- Liaison animation <-> physique (lot 3 du ressenti), logique PURE : cinématique inverse des jambes (AnimIK), inclinaison du
-- corps et angle des skis (GlisseAnimLink.drive), lèvre et flexions (findLip, lipCurve, compress), pieds sur la neige (legs),
-- chute orientée (fall). Rien ici ne vérifie l'allure des poses à l'écran (Studio requis).
local H = require("./lib/harness")
local Terrain = require("./lib/Terrain")
local Kit = require("../src/ReplicatedStorage/Shared/AnimKit")
local Rig = require("../src/ReplicatedStorage/Shared/AnimRig")
local IK = require("../src/ReplicatedStorage/Shared/AnimIK")
local Link = require("../src/ReplicatedStorage/Modules/Glisse/GlisseAnimLink")
local LC = require("../src/ReplicatedStorage/Config/GlisseLink")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local V = Terrain.V
Link.use(Rig, IK)

local ID = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
local DT = 1 / 60
local SKID_MAX, LEAN_MAX = Config.disciplines.ski.skidMaxAngle, Config.pose.leanMax

local function neutral(): any
	local p = Kit.newPose()
	Kit.resetPose(p)
	return p
end
local function hrpAt(x: number, y: number, z: number): any
	return { r = table.clone(ID), p = { x, y, z } }
end
-- pose fléchie (genoux pliés) : bassin descendu, pieds laissés où le clip les met
local function crouched(drop: number): any
	local p = neutral()
	p.p[2] = -drop
	return p
end
local function kneeAngle(pose: any, side: string): number
	local o = IK.HIP[side] * 4 -- genou = hanche + 1
	return 2 * math.acos(math.min(1, math.abs(pose.q[o + 4]))) * 180 / math.pi
end
local function state(over: any?): any
	local s = { bank = 0, skid = 0, plowing = false, tuck = 0, grounded = true, crashed = false, flip = 0, flipRate = 0, lastImpact = 0 }
	for k, v in over or {} do
		s[k] = v
	end
	return s
end

-- 1. Cinématique inverse ---------------------------------------------------------------------------------------------------
H.test("AnimIK : géométrie des jambes identique à AnimRig", function()
	for j = 10, 15 do
		for a = 1, 3 do
			H.eq(IK.C0[j][a], Rig.C0[j][a], "C0 " .. j)
			H.eq(IK.C1[j][a], Rig.C1[j][a], "C1 " .. j)
		end
	end
	H.ok(math.abs(IK.REACH - 1.748059) < 1e-5, "longueur hanche -> cheville " .. IK.REACH)
end)

H.test("AnimIK : le pied atteint exactement la cible (position et orientation) dans la portée", function()
	local seed = 7
	local function rnd(): number
		seed = (seed * 48271) % 2147483647
		return seed / 2147483647
	end
	for _ = 1, 200 do
		local pose = neutral()
		local frames = Rig.fk(pose)
		local side = if rnd() < 0.5 then "L" else "R"
		local x0 = if side == "L" then -0.5 else 0.5
		-- cible : pied avancé / reculé / relevé, incliné en tangage et en roulis
		local px, py, pz = x0 + (rnd() - 0.5) * 0.6, -2.85 + rnd() * 0.9, (rnd() - 0.5) * 1.2
		local pitch, roll = (rnd() - 0.5) * 0.8, (rnd() - 0.5) * 0.6
		local cp, sp, cr, sr = math.cos(pitch), math.sin(pitch), math.cos(roll), math.sin(roll)
		local fr = IK.mul({ 1, 0, 0, 0, cp, -sp, 0, sp, cp }, { cr, -sr, 0, sr, cr, 0, 0, 0, 1 })
		local short, over = IK.solveLeg(pose, frames, side, fr, px, py, pz, 1)
		local f = Rig.fk(pose)[if side == "L" then 12 else 15]
		if short == 0 and over == 0 then
			local d = math.sqrt((f.p[1] - px) ^ 2 + (f.p[2] - py) ^ 2 + (f.p[3] - pz) ^ 2)
			H.ok(d < 1e-6, "écart de position " .. d)
			for i = 1, 9 do
				H.ok(math.abs(f.r[i] - fr[i]) < 1e-6, "orientation du pied")
			end
		end
	end
end)

H.test("AnimIK : une cible hors de portée ne tend jamais la jambe au-delà de sa longueur, une cible trop proche respecte la butée", function()
	for _, y in { -4.5, -6, -20 } do
		local pose = neutral()
		local frames = Rig.fk(pose)
		local short = IK.solveLeg(pose, frames, "L", ID, -0.5, y, 0, 1)
		H.ok(short > 0, "manque signalé")
		local out = Rig.fk(pose)
		local hx, hy, hz = IK.hipPivot(out, "L")
		local ax, ay, az = IK.anklePivot(out[12].r, out[12].p[1], out[12].p[2], out[12].p[3], "L")
		local d = math.sqrt((ax - hx) ^ 2 + (ay - hy) ^ 2 + (az - hz) ^ 2)
		H.ok(d <= IK.REACH * 0.995 + 1e-6, "jambe de " .. d .. " pour une portée de " .. IK.REACH)
	end
	local pose = neutral()
	local _, over = IK.solveLeg(pose, Rig.fk(pose), "R", ID, 0.5, -1.3, 0, 1, 0, 0, 0, 0.3, 0.995)
	H.ok(over > 0, "butée signalée")
	local out = Rig.fk(pose)
	local hx, hy, hz = IK.hipPivot(out, "R")
	local ax, ay, az = IK.anklePivot(out[15].r, out[15].p[1], out[15].p[2], out[15].p[3], "R")
	H.ok(math.sqrt((ax - hx) ^ 2 + (ay - hy) ^ 2 + (az - hz) ^ 2) >= IK.REACH * 0.3 - 1e-6, "butée du genou")
end)

H.test("AnimIK : le genou plie d'autant plus que le sol monte sous le pied, vers l'avant, sans toucher l'autre jambe", function()
	local prev = -1
	for _, rise in { 0, 0.1, 0.2, 0.35, 0.5 } do
		local pose = crouched(0.2)
		local frames = Rig.fk(pose)
		local before = table.clone(pose.q)
		IK.solveLeg(pose, frames, "L", ID, -0.5, -2.85 + rise, 0, 1)
		local a = kneeAngle(pose, "L")
		H.ok(a > prev, "flexion croissante : " .. a .. " après " .. prev)
		prev = a
		for i = 49, 60 do
			H.eq(pose.q[i], before[i], "jambe droite intacte")
		end
		-- le genou reste devant la ligne hanche-cheville (le personnage regarde -Z)
		local out = Rig.fk(pose)
		local kz = out[10].p[3] + out[10].r[8] * IK.C0[11][2]
		H.ok(kz <= 1e-6, "genou vers l'avant (z = " .. kz .. ")")
	end
end)

H.test("AnimIK : poids 0 = clip intact, poids 0,5 = à mi-chemin", function()
	local pose = crouched(0.2)
	local before = table.clone(pose.q)
	IK.solveLeg(pose, Rig.fk(pose), "L", ID, -0.5, -2.5, 0, 0)
	for i = 37, 48 do
		H.ok(math.abs(pose.q[i] - before[i]) < 1e-9, "clip intact")
	end
	local half, full = crouched(0.2), crouched(0.2)
	IK.solveLeg(half, Rig.fk(half), "L", ID, -0.5, -2.5, 0, 0.5)
	IK.solveLeg(full, Rig.fk(full), "L", ID, -0.5, -2.5, 0, 1)
	local a, b = kneeAngle(half, "L"), kneeAngle(full, "L")
	H.ok(a > 0.3 * b and a < 0.7 * b, "flexion à mi-poids " .. a .. " pour " .. b)
end)

-- 2. Pieds sur la neige -------------------------------------------------------------------------------------------------------
local function legsOn(ground: any, pose: any, hrp: any, mode: any, mem: any?): (any, any)
	local m = mem or Link.new()
	Link.legs(m, LC, pose, hrp, ground, mode, 1, true, 0, DT)
	return Rig.fk(pose, nil, hrp), m
end

H.test("legs : sur un dévers, chaque ski est posé sur la neige et aligné sur sa normale", function()
	for _, deg in { -25, -10, 0, 12, 30 } do
		local t = math.tan(math.rad(deg))
		-- dévers : la neige monte vers +X ; la racine reste verticale (pire cas : aucun roulis de la racine)
		local n = 1 / math.sqrt(1 + t * t)
		local ground = function(x: number, _z: number)
			return t * x, -t * n, n, 0
		end
		local hrp = hrpAt(0, 3, 0)
		local frames = legsOn(ground, crouched(0.35), hrp, LC.ik.ski)
		for _, side in { "L", "R" } do
			local a, b, c = Link.skiPoints(frames, side, LC.ik.ski)
			for _, pt in { a, b, c } do
				H.ok(math.abs(pt[2] - t * pt[1]) < 1e-4, "ski sur la neige à " .. deg .. "° : " .. (pt[2] - t * pt[1]))
			end
			local f = frames[if side == "L" then 12 else 15]
			H.ok(math.abs(f.r[2] + t * n) < 1e-4 and math.abs(f.r[5] - n) < 1e-4, "haut du pied = normale")
		end
		if deg ~= 0 then
			-- le pied du côté où la neige monte a le genou plus plié
			local up, down = if deg > 0 then "R" else "L", if deg > 0 then "L" else "R"
			local pose = crouched(0.35)
			Link.legs(Link.new(), LC, pose, hrp, ground, LC.ik.ski, 1, true, 0, DT)
			H.ok(kneeAngle(pose, up) > kneeAngle(pose, down), "genou amont plus plié à " .. deg .. "°")
		end
	end
end)

H.test("legs : sur une pente, le ski suit la corde pointe-talon ; sur une crête il porte sur son milieu", function()
	local t = math.tan(math.rad(20))
	local slope = function(_x: number, z: number)
		local n = 1 / math.sqrt(1 + t * t)
		return t * z, 0, n, -t * n
	end
	local frames = legsOn(slope, crouched(0.3), hrpAt(0, 3, 0), LC.ik.ski)
	local a, _, c = Link.skiPoints(frames, "L", LC.ik.ski)
	H.ok(math.abs(a[2] - t * a[3]) < 1e-3 and math.abs(c[2] - t * c[3]) < 1e-3, "pointe et talon sur la pente")
	H.ok(a[2] < c[2], "la pointe (vers -Z) est plus basse que le talon")
	-- crête : sommet sous le milieu du ski
	local crest = function(_x: number, z: number)
		return -0.04 * (z + 0.4) ^ 2, 0, 1, 0
	end
	local fr = legsOn(crest, crouched(0.3), hrpAt(0, 3, 0), LC.ik.ski)
	local a2, b2, c2 = Link.skiPoints(fr, "L", LC.ik.ski)
	H.ok(math.abs(b2[2] - crest(0, b2[3])) < 1e-3, "milieu posé sur la crête")
	H.ok(a2[2] >= crest(0, a2[3]) - 1e-6 and c2[2] >= crest(0, c2[3]) - 1e-6, "pointe et talon au-dessus de la neige")
end)

H.test("legs : le bassin descend quand un pied n'atteint pas la neige, jamais en l'air ; écart borné par maxStep", function()
	local hole = function(x: number, _z: number)
		return if x < 0 then -0.5 else 0, 0, 1, 0
	end
	local pose = neutral() -- jambes tendues : le pied gauche ne peut pas descendre de 0,5 sans le bassin
	local mem = Link.new()
	Link.legs(mem, LC, pose, hrpAt(0, 3, 0), hole, LC.ik.ski, 1, true, 0, DT)
	H.ok(mem.pelvis > 0.3 and mem.pelvis <= LC.ik.pelvisMax, "bassin descendu de " .. mem.pelvis)
	H.ok(mem.short < 1e-3, "pied posé")
	local air = Link.new()
	local p2 = neutral()
	Link.legs(air, LC, p2, hrpAt(0, 3, 0), hole, LC.ik.ski, 1, false, 0, DT)
	H.eq(air.pelvis, 0, "pas de descente du bassin en l'air")
	H.eq(p2.p[2], 0, "racine intacte en l'air")
	local cliff = function(x: number, _z: number)
		return if x < 0 then -30 else 0, 0, 1, 0
	end
	local fr = legsOn(cliff, neutral(), hrpAt(0, 3, 0), LC.ik.board)
	H.ok(Rig.sole(fr, "L")[2] >= -LC.ik.maxStep - LC.ik.pelvisMax - 1e-6, "le pied ne plonge pas dans la falaise")
end)

H.test("legs : poids continu ; à la sortie la solution est figée (le pied ne suit pas un sol qui s'éloigne)", function()
	local level = 0
	local ground = function(_x: number, _z: number)
		return level, 0, 1, 0
	end
	local mem = Link.new()
	local hrp = hrpAt(0, 3, 0)
	local pose = crouched(0.3)
	H.eq(Link.legs(mem, LC, pose, hrp, ground, LC.ik.ski, 1, true, 0, DT), 1, "premier appel : plein poids, pas de rampe")
	-- jumeau : même sortie, mais le sol ne bouge pas ; les deux poses doivent être identiques (le sol n'est plus lu)
	local twin, twinPose = Link.new(), crouched(0.3)
	Link.legs(twin, LC, twinPose, hrp, function(_x: number, _z: number)
		return 0, 0, 1, 0
	end, LC.ik.ski, 1, true, 0, DT)
	local prevW = 1
	for i = 1, 20 do
		level = -i * 0.5 -- le sol s'éloigne (décollage)
		pose, twinPose = crouched(0.3), crouched(0.3)
		local w = Link.legs(mem, LC, pose, hrp, ground, LC.ik.ski, 0, false, 0, DT)
		Link.legs(twin, LC, twinPose, hrp, function(_x: number, _z: number)
			return 0, 0, 1, 0
		end, LC.ik.ski, 0, false, 0, DT)
		H.ok(w <= prevW and prevW - w <= 0.35, "poids décroissant sans saut : " .. prevW .. " -> " .. w)
		for k = 1, 60 do
			H.ok(math.abs(pose.q[k] - twinPose.q[k]) < 1e-12, "le pied ne suit pas le sol qui s'éloigne")
		end
		prevW = w
	end
	H.eq(prevW, 0, "poids nul après la sortie")
	local clip = crouched(0.3)
	for i = 1, 60 do
		H.ok(math.abs(pose.q[i] - clip.q[i]) < 1e-9, "pose du clip rendue intacte")
	end
end)

-- 3. Inclinaison et angle des skis -----------------------------------------------------------------------------------------
H.test("drive : inclinaison bornée, à vitesse bornée, même quand l'état saute (dérapage, réception, chute)", function()
	local mem = Link.new()
	local seed = 11
	local function rnd(): number
		seed = (seed * 48271) % 2147483647
		return seed / 2147483647
	end
	local s = state()
	for i = 1, 6000 do
		if i % 23 == 0 then
			-- sauts d'état : inclinaison physique quelconque (y compris hors bornes), dérapage, chasse-neige, vol, chute
			s.bank = (rnd() - 0.5) * 3
			s.skid = (rnd() - 0.5) * 2 * SKID_MAX
			s.plowing = rnd() < 0.3
			s.tuck = if rnd() < 0.3 then 1 else 0
			s.grounded = rnd() < 0.8
			s.crashed = rnd() < 0.1
			s.flipRate = if rnd() < 0.2 then 5 else 0
		end
		local b, eL, eR, sk, pl = mem.bank, mem.edgeL, mem.edgeR, mem.skid, mem.plow
		Link.drive(mem, LC, s, SKID_MAX, LEAN_MAX, DT)
		local slew = if s.grounded and not s.crashed then LC.body.bankSlew else LC.body.airSlew
		H.ok(math.abs(mem.bank - b) <= slew * DT + 1e-9, "saut d'inclinaison " .. math.abs(mem.bank - b))
		H.ok(math.abs(mem.bank) <= LC.body.bankMax + 1e-9, "inclinaison hors borne")
		H.ok(math.abs(mem.edgeL - eL) <= LC.skis.slew * DT + 1e-9 and math.abs(mem.edgeR - eR) <= LC.skis.slew * DT + 1e-9, "saut de carre")
		H.ok(math.abs(mem.edgeL) <= LC.skis.edgeMax + LC.skis.plowEdge + 1e-9, "carre hors borne")
		H.ok(math.abs(mem.skid - sk) <= LC.skis.weightSlew * DT + 1e-9 and math.abs(mem.plow - pl) <= LC.skis.weightSlew * DT + 1e-9, "saut de poids")
		H.ok(mem.lean >= -1 and mem.lean <= 1 and mem.skid >= 0 and mem.skid <= 1 and mem.plow >= 0 and mem.plow <= 1, "paramètres hors bornes")
	end
end)

H.test("drive : la carre suit l'inclinaison, s'aplatit en dérapage et en schuss ; chasse-neige = carres intérieures et pointes rapprochées", function()
	local function settle(over: any): any
		local mem = Link.new()
		for _ = 1, 240 do
			Link.drive(mem, LC, state(over), SKID_MAX, LEAN_MAX, DT)
		end
		return mem
	end
	local carve = settle({ bank = 0.5 })
	H.ok(math.abs(carve.bank - 0.5) < 1e-3, "inclinaison atteinte")
	H.ok(math.abs(carve.edgeL - 0.5 * LC.skis.edgeFollow) < 1e-3 and carve.edgeL == carve.edgeR, "carre = part de l'inclinaison")
	H.ok(settle({ bank = -0.5 }).edgeL < 0, "carre du côté du virage")
	H.ok(math.abs(settle({ bank = 1.2 }).edgeL) <= LC.skis.edgeMax + 1e-9, "carre bornée")
	local skid = settle({ bank = 0.5, skid = SKID_MAX })
	H.ok(skid.edgeL < carve.edgeL * 0.6 and skid.edgeL > 0, "dérapage : skis plus à plat")
	local half = settle({ bank = 0.5, skid = SKID_MAX * 0.5 })
	H.ok(half.edgeL < carve.edgeL and half.edgeL > skid.edgeL, "proportionnel à l'angle de dérapage")
	H.ok(settle({ bank = 0.5, tuck = 1 }).edgeL < carve.edgeL, "schuss : skis plus à plat")
	local plow = settle({ plowing = true })
	H.ok(plow.edgeL > 0 and plow.edgeR < 0 and math.abs(plow.edgeL + plow.edgeR) < 1e-6, "chasse-neige : carres intérieures opposées")
	H.ok(plow.yawL < 0 and plow.yawR > 0, "chasse-neige : pointes rapprochées")
	H.eq(settle({}).edgeL, 0, "à plat sans virage")
	H.ok(settle({ bank = 0.6, crashed = true }).bank < 1e-3, "chute : plus d'inclinaison")
end)

H.test("drive : pendant un salto l'inclinaison visuelle rejoint zéro (lecture du salto par le serveur)", function()
	local mem = Link.new()
	for _ = 1, 120 do
		Link.drive(mem, LC, state({ bank = 0.6 }), SKID_MAX, LEAN_MAX, DT)
	end
	local n = 0
	while math.abs(mem.bank) > 1e-3 and n < 60 do
		Link.drive(mem, LC, state({ bank = 0, grounded = false, flipRate = 6, flip = 0.2 }), SKID_MAX, LEAN_MAX, DT)
		n += 1
	end
	H.ok(n <= 12, "inclinaison annulée en " .. n .. " images")
end)

-- 4. Lèvre, réception -----------------------------------------------------------------------------------------------------------
H.test("lipCurve : rien au loin, flexion maximale à lipPeak, extension à la lèvre, continue", function()
	local jc = LC.jump
	H.eq(Link.lipCurve(LC, nil), 0, "pas de lèvre")
	H.eq(Link.lipCurve(LC, jc.lipWindow + 0.1), 0, "trop loin")
	H.ok(math.abs(Link.lipCurve(LC, jc.lipPeak) - 1) < 1e-9, "flexion maximale")
	H.ok(math.abs(Link.lipCurve(LC, 0) + jc.lipExtend / jc.lipDrop) < 1e-9, "extension à la lèvre")
	local prev = 0
	for i = 0, 1000 do
		local t = jc.lipWindow * (1 - i / 1000)
		local v = Link.lipCurve(LC, t)
		H.ok(math.abs(v - prev) < 0.03, "continuité à t = " .. t)
		if t > jc.lipPeak then
			H.ok(v >= prev - 1e-9, "flexion croissante à l'approche")
		elseif t < jc.lipPeak - 1e-3 then
			H.ok(v <= prev + 1e-9, "puis extension")
		end
		prev = v
	end
end)

-- Tremplin analytique : pente de 15°, rampe relevée sur 14 studs, cassure nette, réception en contrebas.
local function kicker(d: number): number
	local base = -d * math.tan(math.rad(15))
	if d >= 100 and d < 114 then
		return base + (d - 100) ^ 2 * 0.022
	elseif d >= 114 then
		return base - 2
	end
	return base
end
local kickerSample = Terrain.fromHeight(Config, function(_x: number, z: number)
	return kicker(-z)
end)
local function kickerGround(_x: number, z: number): number?
	return kicker(-z)
end

H.test("findLip : annonce la lèvre d'un tremplin au bon moment (physique réelle), rien sur une pente régulière ni à basse vitesse", function()
	local ctx = Physics.newContext(Config, V, "ski", "off")
	local g = kickerSample(V.new(0, kicker(0) + 1, 0))
	local s = Physics.newState(ctx, g.position, 0)
	s.grounded, s.normal = true, g.normal
	local inp = { steer = 0, brake = 0, tuck = 1, jump = false, flip = 0, spin = 0 }
	local t, first, firstPred, lastPred, takeoff = 0, nil, nil, nil, nil
	local onSlope = 0
	while t < 12 and not takeoff do
		local d = -s.pos.Z
		local tl = Link.findLip(LC, Config.world, s.pos.X, s.pos.Y, s.pos.Z, s.vel.X, s.vel.Z, kickerGround)
		if tl then
			if d < 60 then
				onSlope += 1
			end
			if not first then
				first, firstPred = t, tl
			end
			lastPred = tl
		end
		for _, e in Physics.step(ctx, s, inp, kickerSample, DT) do
			if e.type == "takeoff" then
				takeoff = t
			end
		end
		t += DT
	end
	H.ok(takeoff ~= nil, "le skieur décolle du tremplin")
	H.eq(onSlope, 0, "aucune annonce sur la pente régulière")
	H.ok(first ~= nil, "lèvre annoncée")
	local lead = takeoff - first
	H.ok(lead >= 0.25, "annonce " .. lead .. " s avant le décollage")
	H.ok(math.abs(firstPred - lead) <= 0.12, "temps annoncé " .. firstPred .. " pour " .. lead .. " réel")
	H.ok(lastPred <= 0.1, "dernière annonce proche de zéro : " .. lastPred)
	H.eq(Link.findLip(LC, Config.world, 0, kicker(105), -105, 0, -(LC.jump.lipMinSpeed - 1), kickerGround), nil, "trop lent")
	-- vide juste devant un sol lu = lèvre ; aucun sol lu sous le skieur = rien à prévoir
	H.ok(Link.findLip(LC, Config.world, 0, kicker(105), -105, 0, -40, function(_x: number, z: number)
		return if z > -106 then kicker(-z) else nil
	end) ~= nil, "vide devant = lèvre")
	H.eq(
		Link.findLip(LC, Config.world, 0, kicker(105), -105, 0, -40, function()
			return nil
		end),
		nil,
		"aucun sol lu : pas d'annonce"
	)
end)

H.test("compress : flexion avant la lèvre, extension à la lèvre, sans à-coup", function()
	local mem = Link.new()
	local peak, prev = 0, 0
	local t = 0.8
	while t > 0 do
		local c = Link.compress(mem, LC, state(), t, DT)
		H.ok(math.abs(c - prev) <= 4 * DT, "vitesse de flexion " .. math.abs(c - prev) / DT)
		peak, prev = math.max(peak, c), c
		t -= DT
	end
	H.ok(peak > 0.5 * LC.jump.lipDrop and peak <= LC.jump.lipDrop, "flexion avant la lèvre : " .. peak)
	H.ok(prev < peak * 0.6, "extension engagée à la lèvre : " .. prev .. " après " .. peak)
	-- loin de toute lèvre : aucune flexion
	local idle = Link.new()
	for _ = 1, 120 do
		H.eq(Link.compress(idle, LC, state(), nil, DT), 0, "pas de flexion sans lèvre ni impact")
	end
end)

H.test("compress : l'amorti de réception est proportionnel à la vitesse d'impact, borné, puis se détend", function()
	local function land(impact: number): (number, number)
		local mem = Link.new()
		for _ = 1, 30 do
			Link.compress(mem, LC, state({ grounded = false, vel = { X = 0, Y = -impact, Z = -40 } }), nil, DT)
		end
		local peak, prev, maxStep = 0, 0, 0
		for i = 1, 240 do
			-- la physique ne garde l'impact que le temps d'un sous-pas : ici il n'est même jamais vu (pire cas)
			local c = Link.compress(mem, LC, state({ lastImpact = 0, normal = { X = 0, Y = 1, Z = 0 } }), nil, DT)
			maxStep = math.max(maxStep, math.abs(c - prev) / DT)
			peak, prev = math.max(peak, c), c
			if i == 1 then
				H.ok(c < 0.12, "pas de saut de flexion à la reprise de contact : " .. c)
			end
		end
		H.ok(maxStep <= 6, "vitesse de flexion " .. maxStep)
		return peak, prev
	end
	local p10, p20, p30, p90 = land(10), land(20), land(30), land(90)
	H.ok(p10 > 0.05 and p20 > p10 * 1.6 and p30 > p20 * 1.3, "croissant avec l'impact : " .. p10 .. ", " .. p20 .. ", " .. p30)
	H.ok(p90 <= LC.jump.landMax + 1e-6, "borné : " .. p90)
	local _, rest = land(20)
	H.ok(rest < 0.02, "détente complète : " .. rest)
	H.eq(land(0), 0, "pas d'impact, pas de flexion")
end)

-- 5. Chute ----------------------------------------------------------------------------------------------------------------------
H.test("fall : le corps s'aligne sur la direction de la vitesse, le roulé-boulé suit son intensité et s'éteint à l'arrêt", function()
	for _, case in { { 30, 0, 0 }, { 0, 30, -math.pi / 2 }, { 0, -30, math.pi / 2 }, { -20, 20, -3 * math.pi / 4 } } do
		local mem = Link.new()
		local yaw, prevYaw = 0, 0
		for _ = 1, 120 do
			local _, y = Link.fall(mem, LC, true, case[1], case[2], 30, DT)
			H.ok(math.abs(y - prevYaw) <= LC.fall.yawRate * DT + 1e-9, "lacet à vitesse bornée")
			prevYaw, yaw = y, y
		end
		H.ok(math.abs(math.atan2(math.sin(yaw - case[3]), math.cos(yaw - case[3]))) < 1e-3, "lacet " .. yaw .. " pour " .. case[3])
	end
	local function amplitude(speed: number): number
		local mem = Link.new()
		local a = 0
		for _ = 1, 600 do
			local pitch = Link.fall(mem, LC, true, speed, 0, speed, DT)
			a = math.max(a, math.abs(pitch + math.pi / 2))
		end
		return a
	end
	local slow, mid, fast = amplitude(8), amplitude(25), amplitude(80)
	H.ok(slow < mid and mid < fast, "amplitude croissante avec la vitesse : " .. slow .. ", " .. mid .. ", " .. fast)
	H.ok(fast <= LC.fall.rockPitch + 1e-9, "amplitude bornée")
	-- arrêt : plus de mouvement
	local mem = Link.new()
	for _ = 1, 120 do
		Link.fall(mem, LC, true, 40, 0, 40, DT)
	end
	local p1, y1, r1
	for _ = 1, 240 do
		p1, y1, r1 = Link.fall(mem, LC, true, 0, 0, 0, DT)
	end
	local p2, y2, r2 = Link.fall(mem, LC, true, 0, 0, 0, DT)
	H.ok(math.abs(p2 - p1) < 1e-4 and y2 == y1 and math.abs(r2 - r1) < 1e-4, "immobile à l'arrêt")
	H.ok(math.abs(p2 + math.pi / 2) < 0.02, "allongé")
	local p, y, r, a = Link.fall(mem, LC, false, 40, 0, 40, DT)
	H.ok(p == 0 and y == 0 and r == 0 and a == 0, "remis à zéro au relevé")
end)

-- 6. Câblage (lecture des sources : le client Roblox ne tourne pas sous Lune avec un R15) ----------------------------------------
local fs = require("@lune/fs")
local function src(path: string): string
	return fs.readFile("src/" .. path)
end
local function before(text: string, a: string, b: string): boolean
	local i, j = string.find(text, a, 1, true), string.find(text, b, 1, true)
	return i ~= nil and j ~= nil and i < j
end

H.test("câblage : GlisseClient incline la racine avec l'inclinaison lissée, oriente la chute et transmet sol et lèvre", function()
	local c = src("StarterPlayer/StarterPlayerScripts/Glisse/GlisseClient.client.luau")
	H.ok(before(c, "animator:drive(s.character, st, settings.discipline, dt)", "s.root.CFrame = cf"), "drive avant l'écriture de la CFrame")
	H.ok(string.find(c, "math.cos(link.bank)", 1, true) ~= nil, "roulis de la racine = inclinaison de la liaison")
	H.ok(string.find(c, "AnimLink.fall(link, LinkConfig, st.crashed", 1, true) ~= nil, "chute orientée")
	H.ok(string.find(c, "AnimLink.lipTrack(link, LinkConfig, Config.world", 1, true) ~= nil, "recherche de la lèvre")
	H.ok(string.find(c, "animator:apply(s.character, st, settings.discipline, dt, tricks.grab, animEnv)", 1, true) ~= nil, "environnement transmis à l'animateur")
	H.ok(string.find(c, "Feedback.budget(PerfBudget", 1, true) ~= nil, "budget par qualité")
	H.ok(not string.find(c, "st.bank =", 1, true) and not string.find(c, "st.vel =", 1, true), "aucune écriture dans l'état physique")
end)

H.test("câblage : GlisseAnimator applique la liaison entre le contrôleur de clips et l'écriture des Motor6D", function()
	local a = src("StarterPlayer/StarterPlayerScripts/Glisse/GlisseAnimator.luau")
	H.ok(string.find(a, "Link.use(Rig, IK)", 1, true) ~= nil, "dépendances injectées")
	H.ok(before(a, "ctl:update(dt, rig.out)", "self:_applyLink(character, rig, s, discipline, dt, state, env)"), "liaison après les clips")
	H.ok(before(a, "self:_applyLink(character, rig, s, discipline, dt, state, env)", "bind:write(rig.out)"), "liaison avant l'écriture")
	H.ok(before(a, "Link.compress(link, LinkConfig, s", "Link.legs(link, LinkConfig, rig.out, hrp, g.fn, mode, contact, planted, comp, dt)"), "flexion puis jambes")
	H.ok(string.find(a, 'AnimBinding.new(character, "glisse")', 1, true) ~= nil, "système déclaré pour les fondus")
end)

H.test("câblage : chaque système d'animation se déclare et toute écriture passe par AnimHandoff", function()
	local b = src("StarterPlayer/StarterPlayerScripts/Anim/AnimBinding.luau")
	H.ok(before(b, "Handoff.write(handoff, self.character, self.system", "motor.Transform ="), "arbitrage avant l'écriture des Motor6D")
	H.ok(string.find(b, "RunService.PostSimulation:Connect", 1, true) ~= nil, "compteur d'images")
	H.ok(string.find(src("StarterPlayer/StarterPlayerScripts/Anim/AnimActor.luau"), 'AnimBinding.new(character, "foot")', 1, true) ~= nil, "à pied")
	H.ok(string.find(src("StarterPlayer/StarterPlayerScripts/Anim/AnimActor.luau"), 'a.bind.system = "scene"', 1, true) ~= nil, "scène")
	H.ok(string.find(src("StarterPlayer/StarterPlayerScripts/Emotes/EmoteController.luau"), 'AnimBinding.new(character, "emote")', 1, true) ~= nil, "emote")
	for _, name in { "foot", "glisse", "scene", "emote" } do
		local known = false
		for pair in LC.handoff.pairs do
			known = known or string.find(pair, name, 1, true) ~= nil
		end
		H.ok(known, "durée de fondu réglée pour " .. name)
	end
end)

H.finish("glisse_anim_liaison")
