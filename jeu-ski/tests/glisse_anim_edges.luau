-- Cas limites du lot 3 du ressenti (revue QA) : cinématique inverse (AnimIK), liaison animation <-> physique (GlisseAnimLink),
-- fondus entre systèmes (AnimHandoff), retours sensoriels et budgets (GlisseFeedback, GlisseEffects).
-- Logique PURE sous Lune : rien ici ne dit ce que l'on voit dans Studio. Les 9 défauts confirmés par la revue (H.known) sont corrigés et repassés en H.test.
-- Mesures associées (banc des 18 pistes, hors de ce fichier) : voir le rapport QA du lot 3.
local H = require("./lib/harness")
local Kit = require("../src/ReplicatedStorage/Shared/AnimKit")
local Rig = require("../src/ReplicatedStorage/Shared/AnimRig")
local IK = require("../src/ReplicatedStorage/Shared/AnimIK")
local Handoff = require("../src/ReplicatedStorage/Shared/AnimHandoff")
local Link = require("../src/ReplicatedStorage/Modules/Glisse/GlisseAnimLink")
local F = require("../src/ReplicatedStorage/Modules/Glisse/GlisseFeedback")
local LC = require("../src/ReplicatedStorage/Config/GlisseLink")
local PB = require("../src/ReplicatedStorage/Config/PerfBudget")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
Link.use(Rig, IK)

local ID = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
local DT = 1 / 60
local NAN, INF = 0 / 0, math.huge
local SKID = Config.disciplines.ski.skidMaxAngle

local function neutral(): any
	local p = Kit.newPose()
	Kit.resetPose(p)
	return p
end
local function crouched(drop: number): any
	local p = neutral()
	p.p[2] = -drop
	return p
end
local function hrpAt(x: number, y: number, z: number): any
	return { r = table.clone(ID), p = { x, y, z } }
end
local function flat(_x: number, _z: number)
	return 0, 0, 1, 0
end
local function finite(x: any): boolean
	return type(x) == "number" and x == x and x ~= INF and x ~= -INF
end
local function poseFinite(pose: any): (boolean, string)
	for i = 1, 60 do
		if not finite(pose.q[i]) then
			return false, "q[" .. i .. "] = " .. tostring(pose.q[i])
		end
	end
	for i = 1, 3 do
		if not finite(pose.p[i]) then
			return false, "p[" .. i .. "] = " .. tostring(pose.p[i])
		end
	end
	for j = 0, 14 do
		local o = j * 4
		local m = pose.q[o + 1] ^ 2 + pose.q[o + 2] ^ 2 + pose.q[o + 3] ^ 2 + pose.q[o + 4] ^ 2
		if math.abs(m - 1) > 1e-6 then
			return false, "quaternion " .. (j + 1) .. " non unitaire (" .. m .. ")"
		end
	end
	return true, ""
end
local function expectFinite(pose: any, what: string)
	local ok, why = poseFinite(pose)
	H.ok(ok, what .. " : " .. why)
end
-- plus grand pas d'articulation des jambes (°) entre deux poses
local function legStep(a: any, b: any): number
	local worst = 0
	for j = 10, 15 do
		local o = (j - 1) * 4
		local d = math.abs(a.q[o + 1] * b.q[o + 1] + a.q[o + 2] * b.q[o + 2] + a.q[o + 3] * b.q[o + 3] + a.q[o + 4] * b.q[o + 4])
		worst = math.max(worst, math.deg(2 * math.acos(math.min(1, d))))
	end
	return worst
end
local function legLength(pose: any, side: string, hrp: any?): number
	local out = Rig.fk(pose, nil, hrp)
	local f = out[if side == "L" then 12 else 15]
	local hx, hy, hz = IK.hipPivot(out, side)
	local ax, ay, az = IK.anklePivot(f.r, f.p[1], f.p[2], f.p[3], side)
	return math.sqrt((ax - hx) ^ 2 + (ay - hy) ^ 2 + (az - hz) ^ 2)
end

-- 1. AnimIK : cas dégénérés ---------------------------------------------------------------------------------------------------
H.test("IK : cible posée sur la hanche -> rien n'est écrit, aucun NaN", function()
	local pose = crouched(0.2)
	local frames = Rig.fk(pose)
	local hx, hy, hz = IK.hipPivot(frames, "L")
	-- centre du pied tel que le pivot de cheville tombe exactement sur la hanche
	local before = table.clone(pose.q)
	local short, over = IK.solveLeg(pose, frames, "L", ID, hx, hy - IK.C1[12][2], hz, 1)
	H.ok(short == 0 and over == 0, "aucun manque signalé")
	for i = 1, 60 do
		H.eq(pose.q[i], before[i], "pose intacte")
	end
end)

H.test("IK : cibles très loin, énormes ou collées à la hanche -> pose finie, jambe dans ses longueurs", function()
	local cases = {
		{ -0.5, -1e3, 0 },
		{ 1e6, 1e6, -1e6 },
		{ -0.5, -1e150, 0 },
		{ -0.5, 5, 0 }, -- au-dessus de la tête
		{ 40, -0.2, 0 }, -- à l'horizontale
		{ -0.5, -0.2 - IK.C1[12][2] + 1e-5, 0 }, -- à 10 microns de la hanche
	}
	for i, c in cases do
		for _, side in { "L", "R" } do
			local pose = crouched(0.1)
			IK.solveLeg(pose, Rig.fk(pose), side, ID, c[1], c[2], c[3], 1)
			expectFinite(pose, "cas " .. i .. " " .. side)
			local d = legLength(pose, side)
			H.ok(d <= IK.REACH + 1e-6, "cas " .. i .. " : jambe étirée à " .. d)
		end
	end
end)

H.test("IK : butées dégénérées (min = max, min > max, hors de 0..1) et repère de pied nul -> pose finie", function()
	for _, mm in { { 0, 0 }, { 1, 0.2 }, { 5, 9 }, { -1, -1 }, { 0.3, 0.3 } } do
		for _, y in { -2.9, -1.2, -9 } do
			local pose = crouched(0.2)
			IK.solveLeg(pose, Rig.fk(pose), "R", ID, 0.5, y, 0.1, 1, 0, 0, 0, mm[1], mm[2])
			expectFinite(pose, "butées " .. mm[1] .. " / " .. mm[2] .. " à y = " .. y)
		end
	end
	local pose = crouched(0.2)
	IK.solveLeg(pose, Rig.fk(pose), "L", { 0, 0, 0, 0, 0, 0, 0, 0, 0 }, -0.5, -2.6, 0, 1)
	expectFinite(pose, "repère de pied nul")
end)

H.test("IK : une entrée NaN (cible ou repère du pied) ne doit pas écrire de NaN dans la pose", function()
	-- AnimIK.luau:106-116 (nlerpInto) : `if m < 1e-9 then return end` laisse passer m = NaN, contrairement à AnimHandoff.mix
	-- et à GlisseAnimLink.mixLegs (`if m > 1e-9`). Une pose NaN écrite dans Motor6D.Transform fait disparaître le personnage.
	local pose = crouched(0.2)
	IK.solveLeg(pose, Rig.fk(pose), "L", ID, NAN, -2.6, 0, 1)
	expectFinite(pose, "cible NaN")
	local p2 = crouched(0.2)
	IK.solveLeg(p2, Rig.fk(p2), "L", { NAN, 0, 0, 0, 1, 0, 0, 0, 1 }, -0.5, -2.6, 0, 1)
	expectFinite(p2, "repère NaN")
end)

-- 2. legs : sol dégénéré, pas de temps, état partiel ----------------------------------------------------------------------------
H.test("legs : sol absent, normale nulle, plan vertical -> pose du clip intacte et finie", function()
	local grounds = {
		function()
			return nil
		end,
		function()
			return 0, 0, 0, 0
		end,
		Link.plane(0, 0, 0, 1, 0, 0), -- plan vertical : Link.plane rend nil
	}
	for i, g in grounds do
		local pose, clip = crouched(0.3), crouched(0.3)
		Link.legs(Link.new(), LC, pose, hrpAt(0, 3, 0), g, LC.ik.ski, 1, true, 0, DT)
		expectFinite(pose, "sol " .. i)
		H.ok(legStep(pose, clip) < 1e-6, "sol " .. i .. " : jambes du clip gardées")
	end
end)

H.test("legs : une normale de mur (n.Y < minGroundNormalY, refusée comme sol par la physique) ne doit pas coucher le pied", function()
	-- GlisseAnimLink.luau:261-296 (footTarget) : toute normale non nulle est acceptée ; un rayon de pied qui touche le flanc d'un
	-- module, d'un rocher ou une paroi (GlisseGround rend la normale de la face touchée) couche le pied de 90° sur le côté.
	-- La physique écarte ces faces (GlissePhysics : normale.Y < world.minGroundNormalY = mur).
	local hrp = hrpAt(0, 3, 0)
	for _, ny in { 0, 0.2, Config.world.minGroundNormalY - 0.05 } do
		local nx = math.sqrt(1 - ny * ny)
		local pose = crouched(0.3)
		Link.legs(Link.new(), LC, pose, hrp, function()
			return 0, nx, ny, 0
		end, LC.ik.board, 1, true, 0, DT)
		expectFinite(pose, "normale de mur")
		local fr = Rig.fk(pose, nil, hrp)
		H.ok(fr[12].r[5] >= Config.world.minGroundNormalY, string.format("normale.Y = %.2f : haut du pied Y = %.2f (pied couché)", ny, fr[12].r[5]))
	end
end)

H.test("legs : normale du sol vers le bas (rayon parti de dessous, plan retourné) -> le pied ne doit pas se retourner", function()
	-- GlisseAnimLink.luau:261-296 (footTarget) : aucune garde sur le signe de normale · haut du corps ; le pied suit la normale telle quelle.
	local pose = crouched(0.3)
	local hrp = hrpAt(0, 3, 0)
	Link.legs(Link.new(), LC, pose, hrp, function()
		return 0, 0, -1, 0
	end, LC.ik.ski, 1, true, 0, DT)
	expectFinite(pose, "normale inversée")
	local fr = Rig.fk(pose, nil, hrp)
	H.ok(fr[12].r[5] > 0 and fr[15].r[5] > 0, "semelle vers le haut : haut du pied Y = " .. fr[12].r[5])
end)

H.test("legs : hauteur de sol NaN ou infinie -> pose finie, bassin fini (mixLegs écarte les quaternions NaN)", function()
	for _, y in { NAN, INF, -INF } do
		local mem = Link.new()
		for _ = 1, 3 do
			local pose = crouched(0.3)
			Link.legs(mem, LC, pose, hrpAt(0, 3, 0), function()
				return y, 0, 1, 0
			end, LC.ik.ski, 1, true, 0, DT)
			expectFinite(pose, "sol à " .. tostring(y))
		end
		H.ok(finite(mem.pelvis) and finite(mem.lastDrop), "bassin " .. tostring(mem.pelvis))
	end
end)

H.test("legs : dt nul, négatif, NaN ou énorme ; contact et flexion invalides -> poids dans 0..1, pose finie", function()
	for _, dt in { 0, -1, NAN, 1e9, INF } do
		local mem = Link.new()
		local w
		for _ = 1, 4 do
			local pose = crouched(0.3)
			w = Link.legs(mem, LC, pose, hrpAt(0, 3, 0), flat, LC.ik.ski, 1, true, 0, dt)
			expectFinite(pose, "dt = " .. tostring(dt))
		end
		H.ok(w >= 0 and w <= 1, "poids " .. tostring(w))
		H.ok(finite(mem.pelvis) and math.abs(mem.pelvis) <= LC.ik.pelvisMax + 1e-9, "bassin borné")
	end
	-- dt = 0 : le poids ne bouge pas (pas de rampe sans temps écoulé)
	local mem = Link.new()
	Link.legs(mem, LC, crouched(0.3), hrpAt(0, 3, 0), flat, LC.ik.ski, 1, true, 0, DT)
	local w0 = mem.ikW
	Link.legs(mem, LC, crouched(0.3), hrpAt(0, 3, 0), flat, LC.ik.ski, 0, false, 0, 0)
	H.eq(mem.ikW, w0, "poids inchangé à dt = 0")
	for _, c in { NAN, INF, -INF, -3, 7 } do
		local pose = crouched(0.3)
		local w = Link.legs(Link.new(), LC, pose, hrpAt(0, 3, 0), flat, LC.ik.ski, c, true, 0, DT)
		H.ok(w >= 0 and w <= 1, "contact " .. tostring(c) .. " -> poids " .. tostring(w))
		expectFinite(pose, "contact " .. tostring(c))
	end
end)

H.test("legs : loin de l'origine (x, z = 40 000 studs) les skis restent posés au millième de stud", function()
	local hrp = hrpAt(40000, 2203, -38000)
	local ground = function(_x: number, _z: number)
		return 2200, 0, 1, 0
	end
	local pose = crouched(0.3)
	Link.legs(Link.new(), LC, pose, hrp, ground, LC.ik.ski, 1, true, 0, DT)
	local fr = Rig.fk(pose, nil, hrp)
	for _, side in { "L", "R" } do
		local a, b, c = Link.skiPoints(fr, side, LC.ik.ski)
		for _, pt in { a, b, c } do
			H.ok(math.abs(pt[2] - 2200) < 1e-3, "ski à " .. (pt[2] - 2200) .. " de la neige")
		end
	end
end)

H.test("legs : un rayon manqué pendant UNE image à plein poids ne doit pas faire sauter la jambe (> 30° par image)", function()
	-- GlisseAnimLink.luau:367-370 puis 400-412 : un pied sans sol (OKF = false) retombe sur le clip en une image, à plein poids,
	-- puis revient en une image. Le poids `ikW` ne rampe que sur `contact`, pas sur la validité de chaque pied.
	local hole = false
	local ground = function(x: number, _z: number)
		if hole and x < 0 then
			return nil
		end
		return 0.45, 0, 1, 0 -- neige 0,45 stud au-dessus des pieds du clip : genoux nettement pliés par la cinématique inverse
	end
	local mem = Link.new()
	local hrp = hrpAt(0, 3, 0)
	local prev = neutral()
	Link.legs(mem, LC, prev, hrp, ground, LC.ik.board, 1, true, 0, DT)
	local worst = 0
	for i = 1, 6 do
		hole = i == 3
		local pose = neutral()
		Link.legs(mem, LC, pose, hrp, ground, LC.ik.board, 1, true, 0, DT)
		worst = math.max(worst, legStep(prev, pose))
		prev = pose
	end
	H.ok(worst <= 30, string.format("pas d'articulation de %.1f° en une image", worst))
end)

H.test("legs : enfoncement en l'air puis réception (fenêtre minAirTime de la physique) -> pas d'articulation <= 30° par image", function()
	-- Mécanisme mesuré au banc (noire_bosses, noire_couloir, freeride) : après un décollage la physique laisse le skieur passer
	-- jusqu'à ~0,65 stud SOUS la neige pendant minAirTime (GlissePhysics.luau:920, `justLeft`) ; contact vaut 1 (hauteur <= 0),
	-- les pieds restent sur la neige et la jambe s'écrase jusqu'à la butée minReach ; à la réception la racine remonte d'un coup
	-- et la jambe se détend en une image (cuisse jusqu'à 90° en repère monde, 97° en articulation).
	local mem = Link.new()
	local prev = crouched(0.3)
	Link.legs(mem, LC, prev, hrpAt(0, 3, 0), flat, LC.ik.ski, 1, true, 0, DT)
	local worst = 0
	local function frame(rootY: number, planted: boolean)
		local pose = crouched(0.3)
		Link.legs(mem, LC, pose, hrpAt(0, rootY, 0), flat, LC.ik.ski, 1, planted, 0, DT)
		worst = math.max(worst, legStep(prev, pose))
		prev = pose
	end
	for _, sink in { 0.09, 0.17, 0.39, 0.65 } do -- enfoncements relevés au banc (noire_bosses, expert, t = 15,87 à 15,92 s)
		frame(3 - sink, false)
	end
	frame(3, true) -- réception : la physique repose le skieur sur la neige
	H.ok(worst <= 30, string.format("pas d'articulation de %.1f° en une image", worst))
end)

-- 3. drive / compress : état partiel et valeurs invalides -------------------------------------------------------------------------
H.test("drive et compress : état vide, NaN, infini, énorme -> sorties finies et bornées", function()
	local states = {
		{},
		{ bank = NAN, skid = NAN, tuck = NAN, flip = NAN, flipRate = NAN, lastImpact = NAN },
		{ bank = INF, skid = -INF, tuck = INF, lastImpact = INF, grounded = true },
		{ bank = 1e30, skid = 1e30, tuck = -1e30, lastImpact = -1e30, plowing = true },
		{ bank = "x", skid = {}, tuck = true, lastImpact = "9", vel = {}, normal = {} },
		{ grounded = false, vel = { X = NAN, Y = INF, Z = 0 } },
		{ crashed = true, bank = 1 },
	}
	for i, s in states do
		for _, dt in { DT, 0, NAN, -1, 1e9 } do
			for _, skidMax in { SKID, 0, -1 } do
				local mem = Link.new()
				for _ = 1, 3 do
					Link.drive(mem, LC, s, skidMax, 0, dt)
					local c = Link.compress(mem, LC, s, NAN, dt)
					H.ok(finite(c) and c >= -LC.jump.lipExtend - 1e-9 and c <= LC.jump.landMax + LC.jump.lipDrop + 1e-9, "flexion " .. tostring(c) .. " (état " .. i .. ")")
				end
				for _, k in { "bank", "lean", "edgeL", "edgeR", "yawL", "yawR", "skid", "plow", "tuck", "comp", "compV", "land" } do
					H.ok(finite(mem[k]), k .. " = " .. tostring(mem[k]) .. " (état " .. i .. ", dt " .. tostring(dt) .. ")")
				end
				H.ok(math.abs(mem.bank) <= LC.body.bankMax + 1e-9 and math.abs(mem.lean) <= 1, "inclinaison bornée")
				H.ok(math.abs(mem.edgeL) <= LC.skis.edgeMax + LC.skis.plowEdge + 1e-9, "carre bornée")
			end
		end
	end
end)

H.test("compress : reprise de contact sans normale ni vitesse, lèvre négative ou infinie, dt = 0 immobile", function()
	local mem = Link.new()
	Link.compress(mem, LC, { grounded = false }, nil, DT) -- en l'air sans vitesse connue
	local c = Link.compress(mem, LC, { grounded = true }, nil, DT)
	H.ok(finite(c), "réception sans vitesse mémorisée")
	Link.compress(mem, LC, { grounded = false, vel = { X = 0, Y = -80, Z = 0 } }, nil, DT)
	Link.compress(mem, LC, { grounded = true }, nil, DT) -- pas de normale : vitesse verticale
	H.ok(mem.land > 0 and mem.land <= LC.jump.landMax, "amorti " .. mem.land)
	for _, tl in { -5, 0, INF, -INF, 1e30 } do
		local v = Link.lipCurve(LC, tl)
		H.ok(finite(v) and v <= 1 and v >= -LC.jump.lipExtend / LC.jump.lipDrop - 1e-9, "lipCurve(" .. tostring(tl) .. ") = " .. tostring(v))
	end
	local before, beforeV = mem.comp, mem.compV
	Link.compress(mem, LC, { grounded = true }, 0.2, 0)
	H.ok(mem.comp == before and mem.compV == beforeV, "rien ne bouge à dt = 0")
end)

-- 4. Lèvre ------------------------------------------------------------------------------------------------------------------------
H.test("findLip : sol vide, NaN, vitesse énorme ou NaN -> pas d'erreur, temps fini ou nil", function()
	local w = Config.world
	local readers = {
		function()
			return nil
		end,
		function()
			return NAN
		end,
		function(x: number, z: number)
			return x + z
		end,
	}
	for _, g in readers do
		for _, v in { 0, 30, 1e9, NAN, INF } do
			local t = Link.findLip(LC, w, 0, 0, 0, 0, -v, g)
			H.ok(t == nil or (finite(t) and t >= 0 and t <= LC.jump.lipSamples * LC.jump.lipStep + 1e-9), "temps " .. tostring(t))
		end
	end
end)

H.test("findLip : pente régulière lue avec la portée réelle des rayons (probeUp / probeDown) -> aucune fausse lèvre", function()
	-- GlisseClient.client.luau:1084-1088 : tous les points de sol sont lus avec refY = st.pos.Y, donc dans la fenêtre
	-- [pos.Y - probeDown, pos.Y + probeUp] de GlisseGround (8 studs sous les skis). À vitesse, le sol de la pente sort de la fenêtre
	-- dès quelques pas ; le rayon manque, findLip lit « vide = falaise » (GlisseAnimLink.luau:136) et annonce une lèvre.
	-- Le banc (tools/lib/anim_bench) lit le champ de hauteur sans portée : il ne voit pas ce cas.
	local w = Config.world
	local falses, total = 0, 0
	local detail = ""
	for _, deg in { 15, 25, 35 } do
		local t = math.tan(math.rad(deg))
		for _, v in { 40, 60, 80, 100 } do
			-- lecteur du jeu (GlisseGround.newProbe) : le rayon part de ref + probeUp, portée probeUp + probeDown ; findLip passe
			-- en ref la hauteur du dernier point lu (correctif E1 : avec une référence fixe, le sol sortait de la fenêtre)
			local reader = function(_x: number, z: number, ref: number): number?
				local y = t * z -- descente vers -Z
				if y > ref + w.probeUp or y < ref - w.probeDown then
					return nil
				end
				return y
			end
			total += 1
			local tl = Link.findLip(LC, w, 0, 0, 0, 0, -v, reader)
			if tl ~= nil then
				falses += 1
				detail ..= string.format(" %d°/%d studs/s -> %.2f s ;", deg, v, tl)
			end
		end
	end
	H.eq(falses, 0, string.format("fausses lèvres sur pente régulière (%d cas sur %d :%s)", falses, total, detail))
end)

-- 5. Chute ------------------------------------------------------------------------------------------------------------------------
H.test("fall : chute à l'arrêt, dt nul ou invalide, demi-tour de la vitesse -> continu, fini, lacet à vitesse bornée", function()
	local mem = Link.new()
	local p, y, r, a = Link.fall(mem, LC, true, 0, 0, 0, DT)
	H.ok(p == -math.pi / 2 and y == 0 and r == 0 and a == 0, "chute à vitesse nulle : allongé, sans roulé-boulé")
	for _, dt in { 0, NAN, -1 } do
		local p2, y2, r2 = Link.fall(mem, LC, true, 30, 5, 31, dt)
		H.ok(finite(p2) and finite(y2) and finite(r2) and y2 == 0, "dt = " .. tostring(dt) .. " : rien ne tourne")
	end
	for _, v in { NAN, INF, -40, 1e12 } do
		local p3, y3, r3, a3 = Link.fall(Link.new(), LC, true, v, v, v, DT)
		H.ok(finite(p3) and finite(y3) and finite(r3) and a3 >= 0 and a3 <= 1, "vitesse " .. tostring(v))
	end
	-- la vitesse passe de l'avant à l'arrière en traversant ±π : jamais de saut de lacet
	local m2 = Link.new()
	local prev = 0
	for i = 1, 400 do
		local ang = i * 0.05 -- direction de la vitesse qui tourne sans cesse
		local _, yaw = Link.fall(m2, LC, true, 30 * math.cos(ang), 30 * math.sin(ang), 30, DT)
		local step = math.abs(math.atan2(math.sin(yaw - prev), math.cos(yaw - prev)))
		H.ok(step <= LC.fall.yawRate * DT + 1e-9, "pas de lacet " .. step)
		prev = yaw
	end
	-- le seuil de 2 studs/s ne produit pas de saut : le lacet est gelé, pas remis à zéro
	local m3 = Link.new()
	local held = 0
	for _ = 1, 60 do
		_, held = Link.fall(m3, LC, true, 0, 30, 30, DT)
	end
	local _, low = Link.fall(m3, LC, true, 0, 1, 1, DT)
	H.eq(low, held, "lacet gelé sous le seuil de vitesse")
end)

H.test("fall : chute presque verticale (vitesse horizontale infime, bruitée) -> le lacet ne doit pas dériver", function()
	-- GlisseAnimLink.luau:449 : le seuil `speed > 2` porte sur la norme totale (verticale comprise) alors que la direction vient de
	-- (vf, vr) ; en chute libre après une chute, atan2 d'un bruit numérique choisit un cap au hasard et le corps pivote à 6 rad/s.
	local mem = Link.new()
	local yaw = 0
	for _ = 1, 60 do
		_, yaw = Link.fall(mem, LC, true, -1e-6, 1e-7, 30, DT) -- résidu numérique constant, 30 studs/s de chute verticale
	end
	H.ok(math.abs(yaw) < 0.1, string.format("lacet parti à %.2f rad en 1 s sans vitesse horizontale", yaw))
end)

-- 6. AnimHandoff ------------------------------------------------------------------------------------------------------------------
local function hpose(a: number, y: number): any
	local p = neutral()
	for j = 0, 14 do
		p.q[j * 4 + 1], p.q[j * 4 + 4] = math.sin(a / 2), math.cos(a / 2)
	end
	p.p[2] = y
	return p
end
local function hangle(p: any): number
	return 2 * math.atan2(p.q[1], p.q[4])
end

H.test("handoff : fondus interrompus en chaîne (4 systèmes, toutes les 3 images) -> jamais de saut, arrivée exacte", function()
	local h = Handoff.new(LC.handoff)
	local key = {}
	local frame, now = 0, 0
	local targets = { foot = 0, glisse = 1.2, scene = -0.8, emote = 0.5 }
	local order = { "glisse", "scene", "emote", "foot", "glisse", "emote", "scene", "glisse" }
	local prev = 0
	for _ = 1, 20 do
		frame += 1
		now += DT
		Handoff.write(h, key, "foot", frame, now, hpose(0, 0), DT)
	end
	local system = "foot"
	for _, nextSystem in order do
		system = nextSystem
		for _ = 1, 3 do
			frame += 1
			now += DT
			local p = hpose(targets[system], targets[system])
			H.ok(Handoff.write(h, key, system, frame, now, p, DT), "écriture acceptée")
			local a = hangle(p)
			-- plus grand pas possible : amplitude (2 rad au plus) × 1,5 × dt / durée minimale (0,18 s)
			H.ok(math.abs(a - prev) <= 2 * 1.5 * DT / 0.18 + 1e-9, string.format("saut de %.3f rad en passant à %s", a - prev, system))
			H.ok(math.abs(p.p[2] - prev) <= 2 * 1.5 * DT / 0.18 + 1e-9, "racine sans saut")
			expectFinite(p, "pose fondue")
			prev = a
		end
	end
	for _ = 1, 40 do
		frame += 1
		now += DT
		local p = hpose(targets[system], 0)
		Handoff.write(h, key, system, frame, now, p, DT)
		prev = hangle(p)
	end
	H.ok(math.abs(prev - targets[system]) < 1e-9, "arrivée sur la pose du dernier système")
end)

H.test("handoff : le fondu avance du temps écoulé ; horloge figée -> repli sur dt (nul, négatif, NaN, énorme) ; pose finie", function()
	for _, dt in { 0, -1, NAN, 1e9 } do
		local h = Handoff.new(LC.handoff)
		local key = {}
		Handoff.write(h, key, "foot", 1, 0, hpose(0, 0), DT)
		local a = 0
		for i = 1, 5 do
			local p = hpose(1, 0)
			Handoff.write(h, key, "glisse", 1 + i, 0, p, dt) -- horloge figée : seul dt peut faire avancer le fondu
			expectFinite(p, "dt = " .. tostring(dt))
			a = hangle(p)
			H.ok(a >= -1e-9 and a <= 1 + 1e-9, "entre les deux poses : " .. a)
		end
		if dt == 1e9 then
			H.ok(math.abs(a - 1) < 1e-9, "dt énorme : fondu terminé (pas de 0,1 s au plus par image)")
		else
			H.ok(a < 1e-9, "sans temps écoulé le fondu n'avance pas")
		end
	end
	-- image longue (0,1 s réel) annoncée avec un dt de 1/60 : le fondu suit l'horloge, pas le dt annoncé
	local h = Handoff.new(LC.handoff)
	local key = {}
	Handoff.write(h, key, "foot", 1, 0, hpose(0, 0), DT)
	local p
	for i = 1, 3 do
		p = hpose(1, 0)
		Handoff.write(h, key, "glisse", 1 + i, i * 0.1, p, DT)
	end
	H.ok(math.abs(hangle(p) - 1) < 1e-9, "0,3 s écoulées : fondu foot>glisse (0,25 s) terminé, obtenu " .. hangle(p))
	-- horloge invalide ou qui recule : pose finie
	for _, now in { NAN, -5, INF } do
		local q = hpose(1, 0)
		Handoff.write(h, key, "scene", 10, now, q, DT)
		expectFinite(q, "horloge " .. tostring(now))
	end
end)

H.test("handoff : aucune fuite, 2 000 personnages écrits puis lâchés sont rendus par le ramasse-miettes ; forget pendant un fondu", function()
	local h = Handoff.new(LC.handoff)
	do
		for i = 1, 2000 do
			local key = { i }
			Handoff.write(h, key, "glisse", 1, 0, hpose(0, 0), DT)
			Handoff.write(h, key, "emote", 2, DT, hpose(1, 0), DT)
		end
	end
	local ok = pcall(function()
		(collectgarbage :: any)("collect")
	end)
	if ok then
		local left = 0
		for _ in h.entries do
			left += 1
		end
		H.ok(left <= 1, left .. " entrées encore retenues après collecte")
	else
		-- collecte forcée indisponible dans ce moteur : seule la nature faible des clés est vérifiée
		H.eq(getmetatable(h.entries).__mode, "k", "clés faibles")
	end
	-- personnage détruit pendant un fondu puis recréé (nouvelle clé) : aucune trace de l'ancien
	local a, b = {}, {}
	Handoff.write(h, a, "foot", 1, 0, hpose(0, 0), DT)
	Handoff.write(h, a, "glisse", 2, DT, hpose(1, 0), DT)
	local _, left = Handoff.owner(h, a)
	H.ok(left > 0, "fondu en cours")
	Handoff.forget(h, a)
	local p = hpose(1, 0)
	Handoff.write(h, b, "glisse", 3, 2 * DT, p, DT)
	H.ok(math.abs(hangle(p) - 1) < 1e-12, "nouveau personnage : pose écrite telle quelle, sans fondu hérité")
	Handoff.forget(h, {}) -- clé inconnue : sans effet
end)

H.test("handoff : une pose NaN écrite par un système ne doit pas contaminer la racine du système suivant", function()
	-- AnimHandoff.luau:62-65 (mix) : les quaternions sont protégés (`if m > 1e-9`), pas la translation de la racine ;
	-- pendant tout le fondu (0,18 à 0,3 s) la translation écrite vaut NaN.
	local h = Handoff.new(LC.handoff)
	local key = {}
	local bad = hpose(0, 0)
	bad.p[2] = NAN
	bad.q[1] = NAN
	Handoff.write(h, key, "emote", 1, 0, bad, DT)
	local p = hpose(1, -0.5)
	Handoff.write(h, key, "glisse", 2, DT, p, DT)
	expectFinite(p, "pose du système suivant")
end)

H.test("handoff : repli sans signal d'image (compteur avancé à chaque écriture, AnimBinding.luau:165) -> deux systèmes actifs ne figent pas la pose", function()
	-- Sans PostSimulation, frameId avance à chaque write : deux systèmes se reprennent la main à chaque appel et le fondu repart
	-- chaque fois de la dernière pose écrite ; la pose converge quand même vers les poses voulues.
	local h = Handoff.new(LC.handoff)
	local key = {}
	local frame, now = 0, 0
	local shown = 0
	for _ = 1, 120 do -- 2 s
		now += DT
		for _, sys in { "foot", "glisse" } do
			frame += 1 -- repli : une « image » par écriture
			local p = hpose(if sys == "foot" then 1 else 1.2, 0)
			if Handoff.write(h, key, sys, frame, now, p, DT) then
				shown = hangle(p)
			end
		end
	end
	H.ok(shown > 0.9, string.format("après 2 s la pose affichée est à %.3f rad (poses voulues : 1,0 et 1,2)", shown))
end)

-- 7. Retours sensoriels et budgets --------------------------------------------------------------------------------------------------
H.test("budgets : plafonds tenus pour toutes les qualités, tactile ou non, avec des entrées absurdes", function()
	local absurd = { 0, -5, 1e9, NAN, INF, -INF, 37.5 }
	for q = 0, 5 do
		for _, touch in { false, true } do
			local b = F.budget(PB, q, touch)
			H.ok(type(b) == "table", "budget pour la qualité " .. q)
			for _, x in absurd do
				for _, y in absurd do
					local s, p = F.rates(b, x, y)
					H.ok(finite(s) and finite(p) and s >= 0 and p >= 0 and s + p <= b.maxRate + 1e-6, string.format("débit %s + %s pour %s", tostring(s), tostring(p), tostring(b.maxRate)))
				end
				local n = F.burst(b, x)
				H.ok(n >= 0 and n <= b.maxBurst and n == math.floor(n), "gerbe " .. tostring(n))
			end
			local cands = {}
			for i = 1, 30 do
				cands[i] = { id = i, dist = (i * 7919) % 101 }
			end
			local kept = 0
			for _ in F.others(b, cands) do
				kept += 1
			end
			H.ok(kept <= math.max(0, b.maxEmitters - 2), "voisins gardés : " .. kept)
			H.eq(next(F.others(b, {})), nil, "aucun voisin")
			local loops = {
				windLow = { volume = 0.4, pitch = 1 },
				windHigh = { volume = 0.9, pitch = 1 },
				glide = { volume = 0.7, pitch = 1 },
				carve = { volume = 0.6, pitch = 1 },
				skid = { volume = 0.5, pitch = 1 },
			}
			local names = { "windLow", "windHigh", "glide", "carve", "skid" }
			F.limitLoops(b, loops, names)
			local audible = 0
			for _, name in names do
				if loops[name].volume > 0 then
					audible += 1
				end
			end
			H.ok(audible <= b.maxLoops, audible .. " boucles pour un plafond de " .. b.maxLoops)
			H.eq(F.allowOneShot(b, b.maxSounds, "takeoff"), false, "son ordinaire refusé au plafond")
			H.eq(F.allowOneShot(b, 1e9, "crash"), true, "choc toujours joué")
		end
	end
end)

H.test("gerbe et sons : état absent, partiel ou absurde -> 0..1, aucune erreur", function()
	local fc = LC.feedback
	for _, st in { {}, { speed = NAN, edge = INF, skid = -INF }, { speed = 1e12, edge = -1e12, skid = 1e12, plowing = true }, { speed = "x", edge = {}, skid = true } } do
		for _, snow in { 1, 0, -4, NAN, INF, 1e9 } do
			for _, skidMax in { SKID, 0, -1, NAN } do
				local v = F.spray(fc, st, snow, skidMax)
				H.ok(finite(v) and v >= 0 and v <= 1, "gerbe " .. tostring(v))
			end
		end
		local loops = { skid = { volume = 0.5, pitch = 1 }, carve = { volume = 0.5, pitch = 1 } }
		st.skidding, st.carving = true, true
		F.audio(fc, st, loops, SKID)
		H.ok(finite(loops.skid.volume) and loops.skid.volume >= 0 and loops.skid.volume <= 1, "volume du dérapage")
		H.ok(finite(loops.carve.pitch) and loops.carve.pitch <= 1.15 + 1e-9, "hauteur de la carre")
	end
	H.eq(F.spray(fc, nil, 1, SKID), 0, "sans état")
end)

H.test("vibration : bornée pour toute entrée ; désactivée -> un ordre zéro est envoyé puis plus rien ; cadence tenue", function()
	local fc = LC.feedback
	for q = 1, 4 do
		local b = F.budget(PB, q, false)
		local mem = F.newHaptic()
		for _, e in { { type = "land", impact = 1e9 }, { type = "land", impact = NAN }, { type = "land", impact = -50 }, { type = "crash" }, { type = "land" }, "x", {} } do
			F.hapticEvent(mem, fc, e)
		end
		local orders, clock, lastOrder = 0, 0, -1
		local on = true
		for i = 1, 600 do
			if i == 120 then
				on = false -- secousses coupées en plein carving, juste après un choc
				F.hapticEvent(mem, fc, { type = "crash" })
			end
			local st = { speed = if i % 50 == 0 then 1e9 else 90, edge = if i % 7 == 0 then -INF else 0.9, skid = SKID * 3, grounded = true }
			local large, small = F.haptic(mem, fc, st, SKID, DT, on)
			H.ok(large >= 0 and large <= 1 and small >= 0 and small <= fc.haptic.smallMax + 1e-9, string.format("moteurs %s / %s", tostring(large), tostring(small)))
			if not on then
				H.ok(large == 0 and small == 0, "coupée : zéro")
			end
			clock += DT
			if F.hapticDue(mem, b, large, small, DT) then
				orders += 1
				H.ok(lastOrder < 0 or clock - lastOrder >= 1 / b.hapticHz - 1e-9, "cadence des ordres")
				lastOrder = clock
				if not on then
					H.ok(large == 0 and small == 0, "ordre zéro")
				end
			end
		end
		H.ok(orders >= 2 and orders <= 600 * DT * b.hapticHz + 1, "ordres envoyés : " .. orders)
		H.ok(mem.sentLarge == 0 and mem.sentSmall == 0, "dernier ordre envoyé = moteurs à zéro")
		H.ok(clock - lastOrder > 7, "plus aucun ordre une fois les moteurs arrêtés")
	end
	-- dt invalide : pas d'état NaN
	local mem = F.newHaptic()
	for _, dt in { NAN, -1, 0, 1e9 } do
		local l, s = F.haptic(mem, fc, { speed = 60, edge = 1, grounded = true }, SKID, dt, true)
		H.ok(finite(l) and finite(s), "dt = " .. tostring(dt))
	end
end)

-- GlisseEffects réel, émetteurs remplacés par des compteurs (aucune API Roblox dans update / burst quand les traces sont coupées).
local Effects = require("../src/StarterPlayer/StarterPlayerScripts/Glisse/GlisseEffects")
Effects.use(F) -- règles de budget injectées, comme GlisseClient
local function fakeEffects(q: number, snow: string): any
	local b = PB.Glisse[q]
	local emitted = { n = 0 }
	local function emitter(): any
		return {
			Rate = 0,
			Emit = function(_self: any, n: number)
				emitted.n += n
			end,
		}
	end
	local self = { cfg = Config, pe = emitter(), powder = emitter(), trail = { Enabled = false }, quality = 1, reduced = true, snow = snow }
	Effects.setBudget(self, b.maxRate, b.maxBurst)
	return self, emitted, b
end

H.test("GlisseEffects.update (code réel) : débit total des deux émetteurs sous maxRate à toutes les qualités, toutes les neiges", function()
	for q = 1, 4 do
		for snow in Config.snowTypes do
			local self, _, b = fakeEffects(q, snow)
			for _, amount in { 0, 0.5, 1, 4, 1e6 } do
				for _, speed in { 0, 40, 120, 1e6 } do
					Effects.update(self, amount, false, snow, speed, true)
					H.ok(self.pe.Rate >= 0 and self.powder.Rate >= 0, "débits positifs")
					H.ok(self.pe.Rate + self.powder.Rate <= b.maxRate + 1e-6, string.format("qualité %d, %s : %.0f particules/s pour %d", q, snow, self.pe.Rate + self.powder.Rate, b.maxRate))
				end
			end
			Effects.update(self, 1, true, snow, 80, true)
			H.eq(self.pe.Rate + self.powder.Rate, 0, "en l'air : rien")
		end
	end
end)

H.test("GlisseEffects.burst (code réel) : une gerbe de réception ne dépasse pas maxBurst, poudreuse comprise", function()
	-- GlisseEffects.luau:114-121 : le plafond borne `count`, puis la poudreuse ajoute count × 0,5 × landBurstPowderMult (2,5)
	-- sur le second émetteur : 2,25 × maxBurst particules en poudreuse, alors que PerfBudget documente maxBurst comme
	-- « particules d'une gerbe de réception ».
	local worst = ""
	for q = 1, 4 do
		for snow in Config.snowTypes do
			local self, emitted, b = fakeEffects(q, snow)
			Effects.burst(self, 1e6)
			if emitted.n > b.maxBurst and worst == "" then
				worst = string.format("qualité %d, neige %s : %d particules pour un plafond de %d", q, snow, emitted.n, b.maxBurst)
			end
		end
	end
	H.eq(worst, "", worst)
end)

-- 9. Contre-revue du tour 2 (QA) ---------------------------------------------------------------------------------------------------
local roblox = require("@lune/roblox")
local luau = require("@lune/luau")
local fs = require("@lune/fs")
local Terrain = require("./lib/Terrain")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local RootPose = require("../src/ReplicatedStorage/Modules/Glisse/GlisseRootPose")

-- lecteur à portée limitée, comme GlisseGround.newProbe (départ à ref + probeUp, portée probeUp + probeDown)
local function ranged(hf: (number, number) -> number): (number, number, number) -> number?
	local w = Config.world
	return function(x: number, z: number, ref: number): number?
		local y = hf(x, z)
		if y ~= y or y > ref + w.probeUp or y < ref - w.probeDown then
			return nil
		end
		return y
	end
end

H.test("findLip (portée réelle) : pentes régulières de 5 à 50°, 15 à 160 studs/s, prises droit ou de biais -> aucune lèvre", function()
	local falses, total, first = 0, 0, ""
	for deg = 5, 50 do
		local t = math.tan(math.rad(deg))
		local rd = ranged(function(_x: number, z: number)
			return t * z
		end)
		for v = 15, 160, 5 do
			for _, ang in { 0, 20, 45, 70 } do
				local a = math.rad(ang)
				total += 1
				local tl = Link.findLip(LC, Config.world, 3, t * -50, -50, v * math.sin(a), -v * math.cos(a), rd)
				if tl ~= nil then
					falses += 1
					if first == "" then
						first = string.format("%d°, %d studs/s, cap %d° -> %.2f s", deg, v, ang, tl)
					end
				end
			end
		end
	end
	H.eq(falses, 0, string.format("fausses lèvres (%d sur %d ; premier cas : %s)", falses, total, first))
end)

H.test("lipTrack (portée réelle, 30 et 60 images/s) : la lèvre d'un tremplin reste annoncée, avec de l'avance ; rien sur la pente d'approche", function()
	-- pente de 15°, rampe relevée sur 14 studs, cassure nette (même profil que tests/glisse_anim_liaison.luau)
	local function kicker(_x: number, z: number): number
		local d = -z
		local base = -d * math.tan(math.rad(15))
		if d >= 100 and d < 114 then
			return base + (d - 100) ^ 2 * 0.022
		elseif d >= 114 then
			return base - 2
		end
		return base
	end
	local rd = ranged(kicker)
	for _, dt in { 1 / 60, 1 / 30 } do
		for _, v in { 30, 50, 70, 90 } do
			local mem = Link.new()
			local z, firstAt, early = 0, nil, 0
			while z > -114 do
				local tl = Link.lipTrack(mem, LC, Config.world, true, 0, kicker(0, z), z, 0, -v, rd, dt)
				if tl ~= nil then
					if -z < 60 then
						early += 1
					end
					firstAt = firstAt or -z
				end
				z -= v * dt
			end
			H.eq(early, 0, string.format("annonce sur la pente d'approche (%d studs/s)", v))
			H.ok(firstAt ~= nil, string.format("lèvre jamais annoncée à %d studs/s, %d images/s", v, math.floor(1 / dt + 0.5)))
			local lead = (114 - firstAt) / v
			H.ok(lead >= 0.15, string.format("avance %.2f s à %d studs/s, %d images/s", lead, v, math.floor(1 / dt + 0.5)))
		end
	end
end)

H.test("réception sur une pente à 35° : la racine prend la normale exacte en une image, le corps (Motor6D Root) bascule à normalSlew au plus, les skis restent sur la neige", function()
	-- tour 3 : le lissage est purement visuel (Link.body -> articulation Root) ; la CFrame de la racine, lue par le serveur,
	-- n'est plus filtrée (GlisseRootPose). Mutations vues ici : filtre remis dans la racine, bascule visuelle retirée.
	local V = Terrain.V
	local T = { CFrame = roblox.CFrame, Vector3 = roblox.Vector3, up = roblox.Vector3.yAxis }
	local ctx = Physics.newContext(Config, V, "ski")
	local st = Physics.newState(ctx, V.new(0, 20, 0), 0)
	local link = Link.new()
	local hrp = { r = table.create(9, 0), p = { 0, 0, 0 } }
	local pose = Kit.newPose()
	local frames = Rig.newFrames()
	local a = math.rad(35)
	local slope = V.new(0, math.cos(a), -math.sin(a))
	local function image(): (any, any, number)
		Link.drive(link, LC, st, SKID, Config.pose.leanMax, DT)
		local cf = RootPose.compose(T, Physics, Link, LC, ctx, st, link, 3, 0, DT)
		local r = hrp.r
		hrp.p[1], hrp.p[2], hrp.p[3], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9] = cf:GetComponents()
		for j = 1, 15 do
			local o = (j - 1) * 4
			pose.has[j] = true
			pose.q[o + 1], pose.q[o + 2], pose.q[o + 3], pose.q[o + 4] = 0, 0, 0, 1
		end
		pose.p[1], pose.p[2], pose.p[3] = 0, 0, 0
		local n = if st.grounded then st.normal else V.new(0, 1, 0)
		local ground = Link.plane(st.pos.X, st.pos.Y, st.pos.Z, n.X, n.Y, n.Z)
		Link.body(link, LC, pose, hrp, st, 3, ground, LC.ik.ski, if st.grounded then 1 else 0, st.grounded, 0, DT)
		Rig.fk(pose, frames, hrp)
		local f = frames[1].r
		local pen = 0
		if st.grounded then
			for _, side in { "L", "R" } do
				for _, pt in { Link.skiPoints(frames, side, LC.ik.ski) } do
					pen = math.max(pen, math.abs((pt[1] - st.pos.X) * n.X + (pt[2] - st.pos.Y) * n.Y + (pt[3] - st.pos.Z) * n.Z))
				end
			end
		end
		return cf.UpVector, roblox.Vector3.new(f[2], f[5], f[8]), pen
	end
	st.grounded, st.vel, st.speed = false, V.new(0, -20, -50), 54
	local prevBody = roblox.Vector3.yAxis
	for _ = 1, 30 do
		local _, body = image()
		prevBody = body
	end
	H.ok(prevBody:Dot(roblox.Vector3.yAxis) > 0.9999, "en l'air : corps vertical")
	st.grounded, st.normal = true, slope
	local worst, moving, worstPen = 0, 0, 0
	for i = 1, 40 do
		local up, body, pen = image()
		H.ok(math.acos(math.clamp(up:Dot(slope), -1, 1)) < 1e-3, "image " .. i .. " : la racine porte exactement la normale du terrain")
		local step = math.acos(math.clamp(body:Dot(prevBody), -1, 1))
		worst = math.max(worst, step)
		if step > 1e-4 then
			moving += 1
		end
		if i > 12 then
			worstPen = math.max(worstPen, pen) -- une fois les poids des pieds établis
		end
		prevBody = body
	end
	H.ok(worst <= LC.body.normalSlew * DT + 1e-3, string.format("bascule du corps %.1f° en une image (borne %.1f°)", math.deg(worst), math.deg(LC.body.normalSlew * DT)))
	H.ok(moving >= 4, "la bascule du corps est étalée sur plusieurs images : " .. moving)
	H.ok(math.acos(math.clamp(prevBody:Dot(slope), -1, 1)) < 1e-3, "le corps finit exactement sur la normale du terrain")
	H.ok(worstPen <= 0.2, string.format("skis à %.2f stud du plan de la neige pendant la bascule", worstPen))
end)

H.test("handoff : une image longue (> activeFor = 0,1 s) ne doit pas laisser le système moins prioritaire prendre la main", function()
	-- AnimHandoff.luau:105 : `not (elapsed > activeFor)` ; après une image de plus de 0,1 s (à-coup de chargement, mobile), le
	-- système moins prioritaire qui écrit en premier devient propriétaire, le prioritaire reprend dans la même image et son
	-- fondu repart de zéro : la pose affichée s'écarte de celle du système prioritaire. En dessous de 10 images/s en continu,
	-- la priorité ne tient plus du tout.
	local function run(order: { string }, hitch: number?, dt: number): number
		local h = Handoff.new(LC.handoff)
		local key = {}
		local ang = { foot = 0, glisse = 0.6, emote = 1.8 }
		local top = if LC.handoff.priority[order[1]] > LC.handoff.priority[order[2]] then order[1] else order[2]
		local now, worst = 0, 0
		for f = 1, 200 do
			local d = if hitch and f == 100 then hitch else dt
			now += d
			local shown = 0
			for _, sys in order do
				local p = hpose(ang[sys], 0)
				if Handoff.write(h, key, sys, f, now, p, d) then
					shown = hangle(p)
				end
			end
			if f >= 60 then
				worst = math.max(worst, math.abs(shown - ang[top]))
			end
		end
		return worst
	end
	H.ok(run({ "glisse", "emote" }, nil, 1 / 60) < 1e-6, "sans à-coup : l'emote garde la main")
	local blip = run({ "glisse", "emote" }, 0.15, 1 / 60)
	local slow = run({ "foot", "glisse" }, nil, 1 / 9)
	H.ok(blip < 0.02 and slow < 0.02, string.format("écart à la pose prioritaire : %.3f rad après une image de 0,15 s (emote/glisse), %.3f rad à 9 images/s (glisse/à pied)", blip, slow))
end)

-- GlisseEffects.Others réel : le module est chargé avec de fausses instances (Attachment, ParticleEmitter comptés).
local function loadEffects(): (any, any)
	local live = { emitters = 0 }
	local env: any = {}
	for k, v in roblox do
		if k ~= "Instance" then
			env[k] = v
		end
	end
	for _, k in { "math", "table", "string", "type", "typeof", "setmetatable", "pairs", "ipairs", "next", "tostring", "tonumber", "error", "pcall", "select" } do
		env[k] = (getfenv() :: any)[k]
	end
	env.Instance = {
		new = function(class: string): any
			local inst: any = { ClassName = class, Rate = 0 }
			if class == "ParticleEmitter" then
				live.emitters += 1
			end
			function inst.Destroy(self: any)
				if self.Parent ~= nil then
					self.Parent = nil
					for _, c in self._children or {} do
						if c.ClassName == "ParticleEmitter" then
							live.emitters -= 1
						end
					end
				end
			end
			return setmetatable(inst, {
				__newindex = function(t: any, k: any, v: any)
					rawset(t, k, v)
					if k == "Parent" and type(v) == "table" then
						v._children = v._children or {}
						table.insert(v._children, t)
					end
				end,
			})
		end,
	}
	local src = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Glisse/GlisseEffects.luau")
	local mod = luau.load(luau.compile(src), { debugName = "GlisseEffects", environment = env })()
	mod.use(F)
	return mod, live
end
local function fakePlayer(dist: number, disc: string?, speed: number): any
	local root: any = { Position = roblox.Vector3.new(dist, 0, 0), AssemblyLinearVelocity = roblox.Vector3.new(0, 0, -speed) }
	local char: any = { root = root }
	function char.FindFirstChild(_self: any, name: string)
		return if name == "HumanoidRootPart" then root else nil
	end
	function char.GetAttribute(_self: any, name: string)
		return if name == "GlisseDiscipline" then disc else nil
	end
	return { Character = char }
end

H.test("GlisseEffects.Others (code réel) : gerbes des voisins <= maxEmitters - 2, les plus proches, piétons exclus, à toutes les qualités", function()
	local Fx, live = loadEffects()
	for q = 1, 4 do
		local b = PB.Glisse[q]
		local room = b.maxEmitters - 2
		local others = Fx.Others.new(Config)
		others:setQuality(1, false)
		others:setBudget(room)
		local me = fakePlayer(0, "ski", 40)
		-- 6 piétons tout près (dont « none » et attribut absent), puis 12 skieurs de plus en plus loin, un hors de portée
		local players = { me }
		for i = 1, 6 do
			table.insert(players, fakePlayer(2 + i, if i % 2 == 0 then "none" else nil, 5))
		end
		local riders = {}
		for i = 1, 12 do
			local p = fakePlayer(20 + i * 10, if i % 2 == 0 then "ski" else "snowboard", 50)
			table.insert(riders, p)
			table.insert(players, p)
		end
		table.insert(players, fakePlayer(Config.othersEffects.maxDistance + 50, "ski", 50))
		local before = live.emitters
		for _ = 1, 5 do
			others:update(players, me, roblox.Vector3.zero, Config.othersEffects.updateInterval)
		end
		local n = 0
		for _ in others.byChar do
			n += 1
		end
		H.eq(n, room, string.format("qualité %d : skieurs voisins avec gerbe", q))
		H.eq(live.emitters - before, room, string.format("qualité %d : émetteurs vivants", q))
		for i = 1, 12 do
			H.eq(others.byChar[riders[i].Character] ~= nil, i <= room, string.format("qualité %d : skieur n° %d (du plus proche au plus loin)", q, i))
		end
		for i = 2, 7 do
			H.eq(others.byChar[players[i].Character], nil, "un piéton n'a jamais de gerbe")
		end
		-- les plus proches déchaussent : les suivants prennent leur place, le total ne dépasse jamais le plafond
		for i = 1, 3 do
			riders[i].Character.GetAttribute = function()
				return "none"
			end
		end
		others:update(players, me, roblox.Vector3.zero, Config.othersEffects.updateInterval)
		H.eq(live.emitters - before, room, "plafond tenu après un changement de voisins")
		H.eq(others.byChar[riders[1].Character], nil, "le voisin déchaussé perd sa gerbe")
		others:destroy()
		H.eq(live.emitters - before, 0, "destroy : aucun émetteur laissé")
	end
end)

H.finish("glisse_anim_edges")
