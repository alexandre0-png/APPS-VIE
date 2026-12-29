--!strict
-- GlisseAnimLink : liaison PURE entre l'état physique de la glisse et la pose d'animation (lot 3 du ressenti).
--   drive(mem, lc, s, dt)            -> inclinaison visuelle du corps, carre et lacet de chaque ski, poids continus (dérapage,
--                                       chasse-neige, schuss) : lissés, bornés, à vitesse limitée (aucun saut au changement d'état)
--   findLip(lc, world, …, ground)    -> temps restant avant la lèvre d'un tremplin / d'une crête (même critère que la physique)
--   compress(mem, lc, s, tLip, dt)   -> descente du bassin (studs) : flexion avant la lèvre, extension à la lèvre, amorti de
--                                       réception proportionnel à la vitesse d'impact, compression des bosses
--   legs(mem, lc, pose, hrp, …)      -> pieds / skis posés sur le sol et alignés sur sa pente (cinématique inverse à deux os)
--   fall(mem, lc, vf, vr, speed, dt) -> orientation du corps en chute selon la direction et l'intensité de la vitesse
-- Cosmétique : lit l'état physique, n'écrit que dans la pose. Dépendances injectées par use(AnimRig, AnimIK) (aucune API Roblox).
-- Réglages : Config/GlisseLink. Tests : tests/glisse_anim_liaison.luau, tests/glisse_anim_sol.luau. NON vu dans Studio.
local Link = {}

local Rig: any, IK: any

function Link.use(rig: any, ik: any)
	Rig, IK = rig, ik
end

local function num(x: any): number
	if type(x) ~= "number" or x ~= x or x == math.huge or x == -math.huge then
		return 0
	end
	return x
end

local function clamp(x: number, a: number, b: number): number
	return if x < a then a elseif x > b then b else x
end

local function smoothstep(x: number): number
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Suit `target` : lissage exponentiel (rate) puis vitesse bornée (slew, unités/s).
local function follow(cur: number, target: number, rate: number, slew: number, dt: number): number
	local step = (target - cur) * (1 - math.exp(-rate * dt))
	local lim = slew * dt
	return cur + clamp(step, -lim, lim)
end
Link.follow = follow

function Link.new(): any
	return {
		bank = 0,
		edge = 0,
		edgeL = 0,
		edgeR = 0,
		yawL = 0,
		yawR = 0,
		skid = 0,
		plow = 0,
		tuck = 0,
		lean = 0,
		ikW = 0,
		first = true,
		keepLift = false, -- vrai pendant la poussée (pas de patineur) : la levée du pied du clip est conservée
		liftW = 0,
		pelvis = 0,
		comp = 0,
		compV = 0,
		land = 0,
		lip = 0,
		airV = nil :: any,
		wasGrounded = true,
		fallOn = false,
		fallYaw = 0,
		fallAmp = 0,
		fallPhase = 0,
		frames = nil :: any,
		short = 0,
		over = 0,
	}
end

-- 1. Inclinaison du corps et angle des skis --------------------------------------------------------------------------------
-- s : état physique (bank, skid, plowing, tuck, grounded, crashed, flip, flipRate). skidMax : disciplines.<d>.skidMaxAngle.
-- leanMax : pose.leanMax (normalise le paramètre `lean` des clips). Retourne mem (champs bank, lean, edgeL/R, yawL/R, skid, plow, tuck).
function Link.drive(mem: any, lc: any, s: any, skidMax: number, leanMax: number, dt: number): any
	dt = clamp(num(dt), 0, 0.1)
	local bc, sc = lc.body, lc.skis
	local grounded = s.grounded ~= false and not s.crashed
	local target = clamp(num(s.bank), -bc.bankMax, bc.bankMax)
	if s.crashed then
		target = 0
	end
	if not grounded and not s.crashed and (num(s.flip) ~= 0 or num(s.flipRate) ~= 0) then
		-- salto : aucune inclinaison ajoutée (le serveur lit le salto sur la CFrame), rattrapage rapide mais borné
		mem.bank = follow(mem.bank, target, 60, bc.airSlew, dt)
	elseif not grounded then
		mem.bank = follow(mem.bank, target, bc.bankRate * 2, bc.airSlew, dt)
	else
		mem.bank = follow(mem.bank, target, bc.bankRate, bc.bankSlew, dt)
	end
	mem.lean = clamp(mem.bank / math.max(leanMax, 0.01), -1, 1)
	-- poids continus
	local skidT = if grounded and skidMax > 0 then clamp(math.abs(num(s.skid)) / skidMax, 0, 1) else 0
	mem.skid = follow(mem.skid, skidT, sc.weightRate, sc.weightSlew, dt)
	mem.plow = follow(mem.plow, if grounded and s.plowing then 1 else 0, sc.weightRate, sc.weightSlew, dt)
	mem.tuck = follow(mem.tuck, clamp(num(s.tuck), 0, 1), sc.weightRate, sc.weightSlew, dt)
	-- carre des skis : suit le corps, s'aplatit en dérapage et en schuss ; chasse-neige : carres intérieures, pointes rapprochées
	local e = clamp(mem.bank * sc.edgeFollow, -sc.edgeMax, sc.edgeMax) * (1 - sc.skidFlatten * mem.skid) * (1 - sc.tuckFlatten * mem.tuck)
	local lim = sc.slew * dt
	mem.edge = e
	mem.edgeL += clamp(e + sc.plowEdge * mem.plow - mem.edgeL, -lim, lim)
	mem.edgeR += clamp(e - sc.plowEdge * mem.plow - mem.edgeR, -lim, lim)
	mem.yawL = -sc.plowYaw * mem.plow
	mem.yawR = sc.plowYaw * mem.plow
	return mem
end

-- 2. Lèvre ------------------------------------------------------------------------------------------------------------------
-- Cherche devant, le long de la vitesse horizontale, le premier point où un skieur qui suit le sol décollerait selon le critère
-- de GlissePhysics (trajectoire balistique à `liftLookahead` au-dessus du sol de plus de `liftClearance`).
-- ground(x, z, ref) -> hauteur ou nil (vide) ; ref = hauteur du dernier point lu : un lecteur à portée limitée (rayon du jeu,
-- probeUp au-dessus et probeDown en dessous) doit partir de ref, sinon le sol d'une pente régulière sort de sa fenêtre et
-- se lit comme un vide. Un point non lu n'est une falaise que si le point précédent a été lu. Retourne le temps restant (s) ou nil.
function Link.findLip(lc: any, world: any, px: number, py: number, pz: number, vx: number, vz: number, ground: (number, number, number) -> number?): number?
	local jc = lc.jump
	local speed = math.sqrt(vx * vx + vz * vz)
	if speed < jc.lipMinSpeed then
		return nil
	end
	local step, n = jc.lipStep, jc.lipSamples
	local tau, G, clear = world.liftLookahead, world.gravity, world.liftClearance
	local k = tau / step
	local extra = math.ceil(k) + 1
	-- h[i + 2] = sol au temps i × step, pour i = -1 (derrière) .. n + extra
	local h = table.create(n + extra + 2, 0)
	local here = ground(px, pz, py)
	if here == nil or here ~= here then
		return nil -- pas de sol lu sous le skieur : rien à prévoir
	end
	local behind = ground(px - vx * step, pz - vz * step, here)
	h[2] = here
	local prev, read = here, true
	for i = 1, n + extra do
		local y = ground(px + vx * step * i, pz + vz * step * i, prev)
		if y ~= nil and y == y then
			prev, read = y, true
		elseif read then
			-- vide juste après un point lu : le sol « tombe » franchement (falaise, bord de tremplin)
			prev, read = prev - 8, false
		end
		h[i + 2] = prev
	end
	-- point derrière non lu (pente raide prise vite : hors de la fenêtre du rayon) : la pente devant est prolongée vers l'arrière
	h[1] = if behind ~= nil and behind == behind then behind else here - (h[3] - here)
	for i = 0, n do
		-- le skieur arrive au point i avec la pente du sol qu'il vient de parcourir
		local vy = (h[i + 2] - h[i + 1]) / step
		local j = i + k
		local j0 = math.floor(j)
		local f = j - j0
		local hg = h[j0 + 2] + (h[j0 + 3] - h[j0 + 2]) * f
		local y = h[i + 2] + vy * tau - 0.5 * G * tau * tau
		if y - hg > clear then
			return i * step
		end
	end
	return nil
end

-- Confirmation d'une lèvre : une annonce n'est retenue que si la recherche précédente (il y a `since` secondes) annonçait
-- la même lèvre, à `lipAgree` secondes près. t : résultat de findLip. Retourne le temps retenu ou nil.
function Link.confirmLip(mem: any, lc: any, t: number?, since: number): number?
	local prev = mem.lipSeen
	mem.lipSeen = t
	if t == nil or t ~= t or prev == nil then
		return nil
	end
	if math.abs((prev - math.max(0, num(since))) - t) > lc.jump.lipAgree then
		return nil
	end
	return t
end

-- Suivi de la lèvre, image par image (client et banc) : recherche toutes les `lipEvery` secondes, confirmation par deux
-- recherches concordantes, décompte entre deux recherches. active : au sol, debout. Retourne le temps restant ou nil.
function Link.lipTrack(mem: any, lc: any, world: any, active: boolean, px: number, py: number, pz: number, vx: number, vz: number, ground: any, dt: number): number?
	if not active then
		mem.lipSeen, mem.lipT, mem.lipClock = nil, nil, 0
		return nil
	end
	dt = clamp(num(dt), 0, 0.1)
	local clock = (mem.lipClock or 0) - dt
	if clock <= 0 then
		local since = lc.jump.lipEvery - clock
		mem.lipClock = lc.jump.lipEvery
		mem.lipT = Link.confirmLip(mem, lc, Link.findLip(lc, world, px, py, pz, vx, vz, ground), since)
	else
		mem.lipClock = clock
		if mem.lipT then
			mem.lipT = math.max(0, mem.lipT - dt)
		end
	end
	return mem.lipT
end

-- Normale VISUELLE du corps : elle rejoint la normale de la racine (terrain au sol, verticale en l'air) à vitesse angulaire
-- bornée (`body.normalSlew`), pour que le décollage, la réception ou une cassure de pente ne basculent pas le corps en une
-- image. filtered = false (chute, salto en cours) : valeur donnée, sans filtre. Cette normale ne touche JAMAIS la CFrame de
-- la racine (lue par le serveur) : Link.body en tire une rotation du Motor6D Root.
function Link.rootNormal(mem: any, lc: any, nx: number, ny: number, nz: number, filtered: boolean, dt: number): (number, number, number)
	local n = mem.rootN
	if n == nil then
		n = { nx, ny, nz }
		mem.rootN = n
	end
	local ok = nx == nx and ny == ny and nz == nz
	if not ok then
		return n[1], n[2], n[3]
	end
	if filtered then
		local d = clamp(n[1] * nx + n[2] * ny + n[3] * nz, -1, 1)
		local ang = math.acos(d)
		local lim = lc.body.normalSlew * clamp(num(dt), 0, 0.1)
		if ang > lim and ang > 1e-6 and ang < math.pi - 1e-3 then
			local t = lim / ang
			local sa = math.sin(ang)
			local a, b = math.sin((1 - t) * ang) / sa, math.sin(t * ang) / sa
			local x, y, z = n[1] * a + nx * b, n[2] * a + ny * b, n[3] * a + nz * b
			local m = math.sqrt(x * x + y * y + z * z)
			if m > 1e-9 then
				n[1], n[2], n[3] = x / m, y / m, z / m
				return n[1], n[2], n[3]
			end
		end
	end
	n[1], n[2], n[3] = nx, ny, nz
	return nx, ny, nz
end

-- La normale visuelle du corps est-elle filtrée ? Jamais en chute ; en l'air seulement tant qu'aucun salto n'a commencé.
function Link.rootFiltered(s: any): boolean
	if s == nil or s.crashed then
		return false
	end
	return s.grounded ~= false or num(s.flip) == 0
end

-- Flexion voulue (−ext..1) en fonction du temps restant avant la lèvre : 0 au loin, 1 à `lipPeak`, extension à la lèvre.
function Link.lipCurve(lc: any, t: number?): number
	local jc = lc.jump
	if t == nil or t ~= t or t >= jc.lipWindow then
		return 0
	end
	local ext = jc.lipExtend / math.max(jc.lipDrop, 1e-3)
	if t >= jc.lipPeak then
		return smoothstep((jc.lipWindow - t) / math.max(jc.lipWindow - jc.lipPeak, 1e-3))
	end
	return -ext + (1 + ext) * smoothstep(math.max(t, 0) / math.max(jc.lipPeak, 1e-3))
end

-- 3. Flexion du bassin (studs, + = vers le bas) : lèvre + réception + compressions, à travers un ressort critique.
-- s : grounded, crashed, lastImpact, vel et normal (champs X, Y, Z ; facultatifs). tLip : temps avant la lèvre (findLip) ou nil.
-- Retourne la flexion courante.
function Link.compress(mem: any, lc: any, s: any, tLip: number?, dt: number): number
	dt = clamp(num(dt), 0, 0.1)
	local jc = lc.jump
	local grounded = s.grounded ~= false and not s.crashed
	local target = 0
	if grounded then
		-- vitesse d'impact normale au sol : réception (à la reprise de contact) et compressions (en continu)
		local impact = num(s.lastImpact)
		if not mem.wasGrounded and mem.airV ~= nil then
			-- reprise de contact : vitesse de la dernière image de vol projetée sur la normale du sol (la valeur `lastImpact`
			-- de la physique peut déjà avoir été remplacée par celle du sous-pas suivant)
			local n = s.normal
			local a = mem.airV
			local vn = if n then a[1] * num(n.X) + a[2] * num(n.Y) + a[3] * num(n.Z) else a[2]
			impact = math.max(impact, -vn)
		end
		mem.land = math.max(mem.land, clamp(impact * jc.landGain, 0, jc.landMax))
		mem.land = math.max(0, mem.land - jc.landRelease * dt)
		mem.lip = Link.lipCurve(lc, tLip)
		target = mem.land + jc.lipDrop * mem.lip
	else
		mem.land = 0
		mem.lip = 0
		local v = s.vel
		if v ~= nil and not s.crashed then
			local a = mem.airV
			if a == nil then
				a = { 0, 0, 0 }
				mem.airV = a
			end
			a[1], a[2], a[3] = num(v.X), num(v.Y), num(v.Z)
		end
	end
	mem.wasGrounded = grounded
	-- ressort critique (intégration semi-implicite, stable quel que soit dt <= 0,1)
	local w = jc.freq
	local a = w * w * (target - mem.comp) - 2 * w * mem.compV
	mem.compV = (mem.compV + a * dt) / (1 + 2 * w * dt + w * w * dt * dt)
	mem.comp = clamp(mem.comp + mem.compV * dt, -jc.lipExtend, jc.landMax + jc.lipDrop)
	return mem.comp
end

-- 4. Pieds sur la neige ---------------------------------------------------------------------------------------------------------
-- Sol plan (point + normale) sous forme de fonction ground(x, z) -> y, nx, ny, nz.
function Link.plane(px: number, py: number, pz: number, nx: number, ny: number, nz: number): (number, number) -> (number?, number?, number?, number?)
	return function(x: number, z: number)
		if math.abs(ny) < 1e-3 then
			return nil
		end
		return py - (nx * (x - px) + nz * (z - pz)) / ny, nx, ny, nz
	end
end

local TMPQ = table.create(12, 0)
-- q[o0 + 1 .. o0 + 12] <- mélange(q, to[1 .. 12], w) : trois quaternions d'une jambe.
local function mixLeg12(q: { number }, o0: number, to: { number }, w: number)
	for k = 0, 8, 4 do
		local o = o0 + k
		local ax, ay, az, aw = q[o + 1], q[o + 2], q[o + 3], q[o + 4]
		local bx, by, bz, bw = to[k + 1], to[k + 2], to[k + 3], to[k + 4]
		if ax * bx + ay * by + az * bz + aw * bw < 0 then
			bx, by, bz, bw = -bx, -by, -bz, -bw
		end
		ax, ay, az, aw = ax + (bx - ax) * w, ay + (by - ay) * w, az + (bz - az) * w, aw + (bw - aw) * w
		local m = math.sqrt(ax * ax + ay * ay + az * az + aw * aw)
		if m > 1e-9 then
			q[o + 1], q[o + 2], q[o + 3], q[o + 4] = ax / m, ay / m, az / m, aw / m
		end
	end
end

local FR = { L = table.create(9, 0), R = table.create(9, 0) }
local TP = { L = { 0, 0, 0 }, R = { 0, 0, 0 } }
local OKF = { L = false, R = false }
local SIDES = { "L", "R" }
local LEG0 = { L = 36, R = 48 } -- premier indice (base 0) des quaternions de la jambe dans pose.q

-- q[jambe] <- mélange(q, to, w) pour une seule jambe (to : 24 nombres, mêmes indices que `last`).
local function mixLeg(q: { number }, to: { number }, side: string, w: number)
	local o0 = LEG0[side]
	for o = o0, o0 + 8, 4 do
		local k = o - 36
		local ax, ay, az, aw = q[o + 1], q[o + 2], q[o + 3], q[o + 4]
		local bx, by, bz, bw = to[k + 1], to[k + 2], to[k + 3], to[k + 4]
		if ax * bx + ay * by + az * bz + aw * bw < 0 then
			bx, by, bz, bw = -bx, -by, -bz, -bw
		end
		ax, ay, az, aw = ax + (bx - ax) * w, ay + (by - ay) * w, az + (bz - az) * w, aw + (bw - aw) * w
		local m = math.sqrt(ax * ax + ay * ay + az * az + aw * aw)
		if m > 1e-9 then
			q[o + 1], q[o + 2], q[o + 3], q[o + 4] = ax / m, ay / m, az / m, aw / m
		end
	end
end

-- Direction (monde) ramenée dans le repère du corps `hr`, rapprochée de la précédente (prev[o + 1 .. o + 3], valide si
-- prev[o + 4] == 1) d'au plus `lim` radians, mémorisée, puis rendue en monde.
local function slewDir(prev: { number }, o: number, hr: { number }, x: number, y: number, z: number, lim: number): (number, number, number)
	local lx, ly, lz = x * hr[1] + y * hr[4] + z * hr[7], x * hr[2] + y * hr[5] + z * hr[8], x * hr[3] + y * hr[6] + z * hr[9]
	if prev[o + 4] == 1 then
		local px, py, pz = prev[o + 1], prev[o + 2], prev[o + 3]
		local ang = math.acos(clamp(px * lx + py * ly + pz * lz, -1, 1))
		if ang > lim and ang > 1e-6 and ang < math.pi - 1e-3 then
			local t = lim / ang
			local sa = math.sin(ang)
			local a, b = math.sin((1 - t) * ang) / sa, math.sin(t * ang) / sa
			local nx, ny, nz, m = IK.norm(px * a + lx * b, py * a + ly * b, pz * a + lz * b)
			if m > 1e-6 then
				lx, ly, lz = nx, ny, nz
				x, y, z = lx * hr[1] + ly * hr[2] + lz * hr[3], lx * hr[4] + ly * hr[5] + lz * hr[6], lx * hr[7] + ly * hr[8] + lz * hr[9]
			end
		end
	end
	prev[o + 1], prev[o + 2], prev[o + 3], prev[o + 4] = lx, ly, lz, 1
	return x, y, z
end

-- Repère voulu d'un pied : semelle (ou ski) posée sur le sol, alignée sur sa pente, carre et lacet du pilote ajoutés.
local function footTarget(
	lc: any,
	frames: any,
	hrp: any,
	side: string,
	ground: any,
	mode: any,
	edge: number,
	yaw: number,
	liftW: number,
	stepDown: number,
	prevF: { number }?,
	tiltLim: number
): boolean
	local f = frames[if side == "L" then 12 else 15]
	local r, p = f.r, f.p
	local hr, hp = hrp.r, hrp.p
	local ux0, uy0, uz0 = hr[2], hr[5], hr[8] -- haut du corps
	-- avant du pied (clip), lacet ajouté autour du haut du corps
	local fx, fy, fz = -r[3], -r[6], -r[9]
	if yaw ~= 0 then
		fx, fy, fz = IK.rotAxis(fx, fy, fz, ux0, uy0, uz0, math.cos(yaw), math.sin(yaw))
	end
	local h = Rig.FOOT_HALF
	-- semelle du clip et hauteur de levée voulue par le clip (pas de patineur, poussée)
	local sx, sy, sz = p[1] - r[2] * h, p[2] - r[5] * h, p[3] - r[8] * h
	local localY = (sx - hp[1]) * ux0 + (sy - hp[2]) * uy0 + (sz - hp[3]) * uz0
	local lift = math.max(0, localY - Rig.GROUND_Y - lc.ik.liftDead) * liftW
	local cx, cz = sx + fx * mode.fwd, sz + fz * mode.fwd
	local gy, nx, ny, nz = ground(cx, cz)
	if gy == nil then
		return false
	end
	if nx == nil then
		nx, ny, nz = ux0, uy0, uz0
	elseif not (nx * ux0 + ny * uy0 + nz * uz0 >= lc.ik.minNormalDot) then
		return false -- mur, flanc de rocher ou plan retourné (ou normale invalide) : pas un appui pour le pied
	end
	local bx, by, bz = cx, gy, cz -- point bas du ski (ou de la semelle) au centre
	-- axe du pied couché dans le plan du sol au centre : l'emprise horizontale du ski est juste dès la première lecture
	local d0 = fx * nx + fy * ny + fz * nz
	local Fx, Fy, Fz, m0 = IK.norm(fx - nx * d0, fy - ny * d0, fz - nz * d0)
	if m0 < 1e-6 then
		return false
	end
	local half = mode.half
	if half > 0 then
		local tx, tz = cx + Fx * half, cz + Fz * half
		local qx, qz = cx - Fx * half, cz - Fz * half
		local ty, qy = ground(tx, tz), ground(qx, qz)
		-- pointe ou talon au-dessus du vide : prolonge le plan du centre
		ty = ty or (gy + Fy * half)
		qy = qy or (gy - Fy * half)
		local m
		Fx, Fy, Fz, m = IK.norm(tx - qx, ty - qy, tz - qz)
		if m < 1e-6 then
			return false
		end
		local mid = (ty + qy) * 0.5
		by = math.max(mid, gy) -- sur une crête, le ski porte sur son milieu ; dans un creux, sur pointe et talon
	end
	-- tangage du ski à vitesse bornée (repère du corps) : sur des bosses prises vite, le ski ne bascule pas d'un coup
	if prevF then
		Fx, Fy, Fz = slewDir(prevF, 0, hrp.r, Fx, Fy, Fz, tiltLim)
	end
	-- haut = normale du sol rendue perpendiculaire à l'axe du ski, puis carre
	local d = nx * Fx + ny * Fy + nz * Fz
	local Ux, Uy, Uz, um = IK.norm(nx - Fx * d, ny - Fy * d, nz - Fz * d)
	if um < 1e-6 then
		return false
	end
	-- roulis du ski imposé par le terrain (flanc de bosse) à vitesse bornée lui aussi, avant la carre voulue par le pilote
	if prevF then
		local ax, ay, az = slewDir(prevF, 4, hrp.r, Ux, Uy, Uz, tiltLim)
		local d2 = ax * Fx + ay * Fy + az * Fz
		local bx2, by2, bz2, m2 = IK.norm(ax - Fx * d2, ay - Fy * d2, az - Fz * d2)
		if m2 > 1e-6 then
			Ux, Uy, Uz = bx2, by2, bz2
		end
	end
	local Rx, Ry, Rz = Fy * Uz - Fz * Uy, Fz * Ux - Fx * Uz, Fx * Uy - Fy * Ux
	if edge ~= 0 then
		local c, s = math.cos(edge), math.sin(edge)
		Ux, Uy, Uz, Rx, Ry, Rz = Ux * c + Rx * s, Uy * c + Ry * s, Uz * c + Rz * s, Rx * c - Ux * s, Ry * c - Uy * s, Rz * c - Uz * s
	end
	-- écart vertical borné entre le pied du clip et le sol suivi (marche, falaise)
	local maxStep = lc.ik.maxStep
	-- en l'air, le pied ne descend chercher la neige que de `airStep` sous sa position du clip (pas de jambe qui se tend d'un
	-- coup derrière un sol qui se dérobe)
	by = clamp(by, sy - stepDown, sy + maxStep)
	local up = h + mode.drop + lift
	IK.fromAxes(Rx, Ry, Rz, Ux, Uy, Uz, -Fx, -Fy, -Fz, FR[side])
	local t = TP[side]
	t[1], t[2], t[3] = bx + Ux * up - Fx * mode.fwd, by + Uy * up - Fy * mode.fwd, bz + Uz * up - Fz * mode.fwd
	return true
end

-- pose : pose AnimKit du clip (modifiée sur place : translation de Root, hanches, genoux, chevilles).
-- hrp : { r = 9 nombres par lignes, p = { x, y, z } } de la HumanoidRootPart (unités du rig) ; ground(x, z) -> y, nx, ny, nz | nil.
-- mode : lc.ik.ski ou lc.ik.board. mem.keepLift : garder la levée de pied du clip (poussée). contact : poids voulu 0..1 (1 = le skieur glisse au sol ; entre 0 et 1 = juste avant la
-- réception, les jambes vont chercher la neige ; 0 = en l'air, tombé, sur un rail). planted : au sol (le bassin peut descendre
-- pour qu'un pied atteigne la neige ; en l'air, jamais). comp : flexion du bassin (compress).
-- Quand le poids voulu retombe à 0, la dernière solution est figée et fondue vers le clip (les pieds ne suivent pas un sol qui
-- s'éloigne). Retourne le poids appliqué (0 = pose du clip intacte).
function Link.legs(mem: any, lc: any, pose: any, hrp: any, ground: any, mode: any, contact: number, planted: boolean, comp: number, dt: number): number
	dt = clamp(num(dt), 0, 0.1)
	local ic = lc.ik
	local goal = clamp(num(contact), 0, 1)
	local up, down = dt / math.max(ic.weightIn, 1e-3), dt / math.max(ic.weightOut, 1e-3)
	if mem.first then
		-- premier appel : pas de rampe (le personnage apparaît posé)
		mem.first = false
		mem.ikW = goal
	end
	mem.ikW += clamp(goal - mem.ikW, -down, up)
	-- levée du pied voulue par le clip (pas de patineur) : gardée seulement quand l'appelant le demande (mem.keepLift)
	local lr = dt / math.max(ic.liftFade, 1e-3)
	mem.liftW += clamp((if mem.keepLift then 1 else 0) - mem.liftW, -lr, lr)
	local w = smoothstep(mem.ikW)
	mem.short, mem.over = 0, 0
	local q = pose.q
	local last = mem.last
	if w <= 0 then
		mem.pelvis = 0
		mem.lastDrop = 0
		return 0
	end
	if goal <= 0 and last ~= nil then
		mem.frozen = true
		if mem.prevF then
			mem.prevF.L[4], mem.prevF.R[4], mem.prevF.L[8], mem.prevF.R[8] = 0, 0, 0, 0 -- prochaine pose des skis : sans limite
		end
		-- sortie : solution figée, fondue vers le clip
		local fw0 = mem.footW
		for _, side in SIDES do
			mixLeg(q, last, side, w * (if fw0 then smoothstep(fw0[side]) else 1))
		end
		pose.p[2] -= (mem.lastDrop or 0) * w
		return w
	end
	local frames = mem.frames
	if frames == nil then
		frames = Rig.newFrames()
		mem.frames = frames
	end
	Rig.fk(pose, frames, hrp)
	local clipQ = mem.clipQ
	if clipQ == nil then
		clipQ = table.create(24, 0)
		mem.clipQ = clipQ
	end
	for i = 37, 60 do
		clipQ[i - 36] = q[i]
	end
	local hr = hrp.r
	local ux, uy, uz = hr[2], hr[5], hr[8]
	if not planted then
		-- en l'air, la physique laisse la racine passer sous la neige pendant world.minAirTime après un décollage (et juste avant
		-- une réception) : le bassin est relevé d'autant, sinon les jambes s'écrasent puis se détendent en une image à la réception
		local hp = hrp.p
		local fx, fy, fz = hp[1] + ux * Rig.GROUND_Y, hp[2] + uy * Rig.GROUND_Y, hp[3] + uz * Rig.GROUND_Y
		local gy = ground(fx, fz)
		if gy ~= nil and gy == gy then
			comp -= clamp(gy - fy, 0, ic.sinkMax)
		end
	end
	-- cibles des deux pieds, puis déplacement du bassin nécessaire : vers le bas pour que le pied le plus éloigné atteigne
	-- la neige, vers le haut si le sol monte sous un pied plus que le genou ne peut plier
	local needDown, needUp = 0, 0
	-- descente permise du pied sous sa position du clip : petite en l'air (pas de jambe qui se tend derrière un sol qui se
	-- dérobe), rendue progressivement après la réception (les skis rejoignent la neige sans à-coup)
	if planted then
		mem.stepDown = math.min(ic.maxStep, (mem.stepDown or ic.maxStep) + ic.stepRelease * dt)
	else
		mem.stepDown = ic.airStep
	end
	local pf = mem.prevF
	if pf == nil then
		pf = { L = { 0, 0, -1, 0, 0, 1, 0, 0 }, R = { 0, 0, -1, 0, 0, 1, 0, 0 } }
		mem.prevF = pf
	end
	local tiltLim = lc.skis.tiltSlew * dt
	for _, side in SIDES do
		local ok = footTarget(lc, frames, hrp, side, ground, mode, if side == "L" then mem.edgeL else mem.edgeR, if side == "L" then mem.yawL else mem.yawR, mem.liftW, mem.stepDown, pf[side], tiltLim)
		OKF[side] = ok
		if ok then
			local t = TP[side]
			local hx, hy, hz = IK.hipPivot(frames, side)
			hx, hy, hz = hx - ux * comp, hy - uy * comp, hz - uz * comp
			local ax, ay, az = IK.anklePivot(FR[side], t[1], t[2], t[3], side)
			local dx, dy, dz, dist = IK.norm(ax - hx, ay - hy, az - hz)
			local along = math.max(0.5, -(dx * ux + dy * uy + dz * uz))
			needDown = math.max(needDown, (dist - IK.REACH * ic.maxReach) / along)
			needUp = math.max(needUp, (IK.REACH * ic.minReach - dist) / along)
		end
	end
	local rel = ic.pelvisRelease * dt
	if not planted then
		needDown = 0
	end
	if needUp > 0 and needDown <= 0 then
		mem.pelvis = math.min(-needUp, mem.pelvis + rel)
	elseif needDown > 0 then
		mem.pelvis = math.max(needDown, mem.pelvis - rel)
	else
		mem.pelvis = if mem.pelvis > 0 then math.max(0, mem.pelvis - rel) else math.min(0, mem.pelvis + rel)
	end
	mem.pelvis = clamp(mem.pelvis, -ic.pelvisMax, ic.pelvisMax)
	local drop = comp + mem.pelvis
	local sx, sy, sz = -ux * drop, -uy * drop, -uz * drop
	local fresh = last == nil
	if last == nil then
		last = table.create(24, 0)
		mem.last = last
		for i = 1, 24 do
			last[i] = clipQ[i]
		end
	end
	-- reprise après une sortie (petit saut : les pieds retrouvent la neige alors que la solution figée est encore affichée) :
	-- la solution figée est fondue vers la solution vivante, jamais remplacée en une image
	local held = mem.held
	if mem.frozen then
		mem.frozen = false
		if not fresh then
			if held == nil then
				held = table.create(24, 0)
				mem.held = held
			end
			for i = 1, 24 do
				held[i] = last[i]
			end
			mem.heldDrop = mem.lastDrop or 0
			mem.thaw = 0
		end
	end
	local thaw = 1
	if mem.thaw ~= nil and mem.thaw < 1 then
		mem.thaw = math.min(1, mem.thaw + up)
		thaw = smoothstep(mem.thaw)
		drop = mem.heldDrop + (drop - mem.heldDrop) * thaw
		sx, sy, sz = -ux * drop, -uy * drop, -uz * drop
	end
	mem.lastDrop = drop
	local fw = mem.footW
	if fw == nil then
		fw = { L = if OKF.L then 1 else 0, R = if OKF.R then 1 else 0 }
		mem.footW = fw
	end
	for _, side in SIDES do
		local o0 = LEG0[side]
		if OKF[side] then
			local t = TP[side]
			local short, over = IK.solveLeg(pose, frames, side, FR[side], t[1], t[2], t[3], 1, sx, sy, sz, ic.minReach, ic.maxReach)
			mem.short = math.max(mem.short, short)
			mem.over = math.max(mem.over, over)
			if thaw < 1 and held then
				-- q <- mélange(solution figée, solution vivante, thaw)
				for i = o0 + 1, o0 + 12 do
					TMPQ[i - o0], q[i] = q[i], held[i - 36]
				end
				mixLeg12(q, o0, TMPQ, thaw)
			end
			-- mémorise la solution pleine de cette jambe (celle qui est affichée)
			for i = o0 + 1, o0 + 12 do
				last[i - 36] = q[i]
			end
			fw[side] = if fresh then 1 else math.min(1, fw[side] + up)
		else
			-- pied sans appui lisible (rayon manqué, mur) : la dernière solution est gardée et fondue vers le clip, jamais lâchée
			-- en une image
			fw[side] = math.max(0, fw[side] - down)
		end
		-- poids propre au pied, puis poids global (mélange clip -> solution)
		for i = o0 + 1, o0 + 12 do
			q[i] = clipQ[i - 36]
		end
		mixLeg(q, last, side, w * smoothstep(fw[side]))
	end
	pose.p[2] -= drop * w
	pose.hasP = true
	return w
end

-- Corps complet d'une image : bascule visuelle puis jambes.
-- hrp : repère EXACT de la racine (celui que le serveur lit), jamais modifié. s : état physique (grounded, normal, crashed,
-- flip) ou nil (autre joueur : aucune bascule). offset : distance racine -> semelles le long du haut du corps (unités du rig).
-- La normale visuelle (Link.rootNormal) suit celle de la racine à vitesse bornée ; l'écart « exacte -> visuelle » est une
-- rotation autour du point de contact (racine - haut × offset) : les jambes sont résolues dans le repère basculé (cibles des
-- pieds en monde : les skis restent sur la neige), puis la rotation est écrite dans l'articulation Root de la pose
-- (rotation et translation), pour que FK(pose, hrp exact) soit le corps basculé.
local TILT_R = table.create(9, 0)
local TILT_L = table.create(9, 0)
local TILT_T = table.create(9, 0)
function Link.body(mem: any, lc: any, pose: any, hrp: any, s: any, offset: number, ground: any, mode: any, contact: number, planted: boolean, comp: number, dt: number): number
	local H = hrp.r
	local ang, ax, ay, az = 0, 0, 0, 0
	if s ~= nil and (s.grounded == false or s.normal ~= nil) then
		local n0x, n0y, n0z = 0, 1, 0
		if s.grounded ~= false then
			n0x, n0y, n0z = num(s.normal.X), num(s.normal.Y), num(s.normal.Z)
		end
		local m0 = math.sqrt(n0x * n0x + n0y * n0y + n0z * n0z)
		if m0 > 1e-6 then
			n0x, n0y, n0z = n0x / m0, n0y / m0, n0z / m0
			local fx, fy, fz = Link.rootNormal(mem, lc, n0x, n0y, n0z, Link.rootFiltered(s), dt)
			-- rotation la plus courte de la normale exacte vers la normale visuelle
			local cx, cy, cz = n0y * fz - n0z * fy, n0z * fx - n0x * fz, n0x * fy - n0y * fx
			local sn = math.sqrt(cx * cx + cy * cy + cz * cz)
			if sn > 1e-6 then
				ang = math.atan2(sn, n0x * fx + n0y * fy + n0z * fz)
				ax, ay, az = cx / sn, cy / sn, cz / sn
			end
		end
	end
	mem.tilt = ang
	if not (ang > 1e-5) then
		return Link.legs(mem, lc, pose, hrp, ground, mode, contact, planted, comp, dt)
	end
	-- Rw (monde), par lignes
	local c, sn = math.cos(ang), math.sin(ang)
	local k = 1 - c
	local R = TILT_R
	R[1], R[2], R[3] = c + ax * ax * k, ax * ay * k - az * sn, ax * az * k + ay * sn
	R[4], R[5], R[6] = ay * ax * k + az * sn, c + ay * ay * k, ay * az * k - ax * sn
	R[7], R[8], R[9] = az * ax * k - ay * sn, az * ay * k + ax * sn, c + az * az * k
	local eff = mem.eff
	if eff == nil then
		eff = { r = table.create(9, 0), p = { 0, 0, 0 } }
		mem.eff = eff
	end
	IK.mul(R, H, eff.r)
	-- pivot : point de contact ; d = racine - pivot = haut du corps × offset
	local dx, dy, dz = H[2] * offset, H[5] * offset, H[8] * offset
	local hp = hrp.p
	local ex = hp[1] - dx + R[1] * dx + R[2] * dy + R[3] * dz
	local ey = hp[2] - dy + R[4] * dx + R[5] * dy + R[6] * dz
	local ez = hp[3] - dz + R[7] * dx + R[8] * dy + R[9] * dz
	eff.p[1], eff.p[2], eff.p[3] = ex, ey, ez
	local res = Link.legs(mem, lc, pose, eff, ground, mode, contact, planted, comp, dt)
	-- la même bascule, écrite dans l'articulation Root : Rl = Hᵀ Rw H ; q1' = ql ⊗ q1 ; c0 + t' = Rl (c0 + t) + Hᵀ (eff.p - hrp.p)
	local T, L = TILT_T, TILT_L
	T[1], T[2], T[3], T[4], T[5], T[6], T[7], T[8], T[9] = H[1], H[4], H[7], H[2], H[5], H[8], H[3], H[6], H[9]
	IK.mul(T, eff.r, L)
	local lx, ly, lz, lw = IK.toQuat(L)
	local q, p = pose.q, pose.p
	local qx, qy, qz, qw = q[1], q[2], q[3], q[4]
	q[1] = lw * qx + lx * qw + ly * qz - lz * qy
	q[2] = lw * qy - lx * qz + ly * qw + lz * qx
	q[3] = lw * qz + lx * qy - ly * qx + lz * qw
	q[4] = lw * qw - lx * qx - ly * qy - lz * qz
	pose.has[1] = true
	pose.hasP = true
	local c0 = Rig.C0[1]
	local tx, ty, tz = c0[1] + p[1], c0[2] + p[2], c0[3] + p[3]
	local wx, wy, wz = ex - hp[1], ey - hp[2], ez - hp[3]
	p[1] = L[1] * tx + L[2] * ty + L[3] * tz - c0[1] + T[1] * wx + T[2] * wy + T[3] * wz
	p[2] = L[4] * tx + L[5] * ty + L[6] * tz - c0[2] + T[4] * wx + T[5] * wy + T[6] * wz
	p[3] = L[7] * tx + L[8] * ty + L[9] * tz - c0[3] + T[7] * wx + T[8] * wy + T[9] * wz
	return res
end

-- Bout de la planche qui mène : 1 = la pointe (-X de la racine, regular), -1 = l'autre bout (goofy ou switch). s.switch est connu du
-- joueur local ; pour un autre joueur, le sens est lu sur la vitesse le long de la planche (hystérésis : gardé à basse vitesse ou en
-- dérapage). mem.lead : mémoire du personnage ; s.along : vitesse le long de +X de la racine.
function Link.leadSide(mem: any, stanceSide: number, s: any): number
	local side = if stanceSide < 0 then -1 else 1
	if s.switch ~= nil then
		mem.lead = if s.switch then -side else side
	elseif s.along ~= nil then
		local v = num(s.along)
		if math.abs(v) > 8 then
			mem.lead = if v < 0 then 1 else -1
		end
	end
	return mem.lead or side
end

-- Points bas du ski (pointe, milieu, talon) d'un pied, à partir de repères de FK : pour la vérification hors ligne.
function Link.skiPoints(frames: any, side: string, mode: any): ({ number }, { number }, { number })
	local f = frames[if side == "L" then 12 else 15]
	local r, p = f.r, f.p
	local h = Rig.FOOT_HALF + mode.drop
	local cx, cy, cz = p[1] - r[2] * h - r[3] * mode.fwd, p[2] - r[5] * h - r[6] * mode.fwd, p[3] - r[8] * h - r[9] * mode.fwd
	local a = mode.half
	return { cx - r[3] * a, cy - r[6] * a, cz - r[9] * a }, { cx, cy, cz }, { cx + r[3] * a, cy + r[6] * a, cz + r[9] * a }
end

-- 5. Chute --------------------------------------------------------------------------------------------------------------------
-- vf / vr : vitesse projetée sur l'avant et la droite du repère de glisse ; speed : norme. Retourne (tangage, lacet, roulis) à
-- composer comme CFrame.Angles(0, lacet, 0) * CFrame.Angles(tangage, 0, roulis), et l'intensité 0..1.
-- Le corps s'allonge tête vers l'aval de la glissade (lacet = direction de la vitesse) ; le roulé-boulé a une amplitude
-- proportionnelle à la vitesse et s'éteint à l'arrêt.
function Link.fall(mem: any, lc: any, crashed: boolean, vf: number, vr: number, speed: number, dt: number): (number, number, number, number)
	dt = clamp(num(dt), 0, 0.1)
	local fc = lc.fall
	if not crashed then
		mem.fallOn = false
		mem.fallYaw, mem.fallAmp, mem.fallPhase = 0, 0, 0
		return 0, 0, 0, 0
	end
	speed = math.max(0, num(speed))
	local amp = clamp(speed / fc.refSpeed, 0, 1)
	if not mem.fallOn then
		mem.fallOn = true
		mem.fallYaw, mem.fallPhase = 0, 0
		mem.fallAmp = amp
	end
	-- direction de la glissade (repère du corps) : seulement tant que la vitesse est lisible
	local hv = math.sqrt(num(vf) ^ 2 + num(vr) ^ 2)
	if hv > fc.yawMinSpeed and hv < math.huge then
		local dir = math.atan2(-num(vr), num(vf)) -- + = vers la gauche (rotation autour de +Y)
		local diff = math.atan2(math.sin(dir - mem.fallYaw), math.cos(dir - mem.fallYaw))
		mem.fallYaw += clamp(diff, -fc.yawRate * dt, fc.yawRate * dt)
	end
	mem.fallAmp = follow(mem.fallAmp, amp, 6, 3, dt)
	mem.fallPhase += speed * dt * fc.tumbleRate
	local a = mem.fallAmp
	return -math.pi / 2 + math.sin(mem.fallPhase) * fc.rockPitch * a, mem.fallYaw, math.sin(mem.fallPhase * 0.7) * fc.rockRoll * a, a
end

return Link
