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
-- ground(x, z) -> hauteur ou nil (vide). Retourne le temps restant (s) ou nil.
function Link.findLip(lc: any, world: any, px: number, py: number, pz: number, vx: number, vz: number, ground: (number, number) -> number?): number?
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
	local here = ground(px, pz) or py
	h[1] = ground(px - vx * step, pz - vz * step) or here
	h[2] = here
	local prev = here
	for i = 1, n + extra do
		local y = ground(px + vx * step * i, pz + vz * step * i)
		-- vide : le sol « tombe » franchement (falaise, bord de tremplin)
		prev = if y then y else prev - 8
		h[i + 2] = prev
	end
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

-- Articulations des jambes (10 à 15, indices 37 à 60 du tampon de quaternions) : q <- mélange(q, to, w), normalisé.
local function mixLegs(q: { number }, to: { number }, w: number)
	for o = 36, 56, 4 do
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

local FR = { L = table.create(9, 0), R = table.create(9, 0) }
local TP = { L = { 0, 0, 0 }, R = { 0, 0, 0 } }
local OKF = { L = false, R = false }

-- Repère voulu d'un pied : semelle (ou ski) posée sur le sol, alignée sur sa pente, carre et lacet du pilote ajoutés.
local function footTarget(lc: any, frames: any, hrp: any, side: string, ground: any, mode: any, edge: number, yaw: number, liftW: number): boolean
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
	-- haut = normale du sol rendue perpendiculaire à l'axe du ski, puis carre
	local d = nx * Fx + ny * Fy + nz * Fz
	local Ux, Uy, Uz, um = IK.norm(nx - Fx * d, ny - Fy * d, nz - Fz * d)
	if um < 1e-6 then
		return false
	end
	local Rx, Ry, Rz = Fy * Uz - Fz * Uy, Fz * Ux - Fx * Uz, Fx * Uy - Fy * Ux
	if edge ~= 0 then
		local c, s = math.cos(edge), math.sin(edge)
		Ux, Uy, Uz, Rx, Ry, Rz = Ux * c + Rx * s, Uy * c + Ry * s, Uz * c + Rz * s, Rx * c - Ux * s, Ry * c - Uy * s, Rz * c - Uz * s
	end
	-- écart vertical borné entre le pied du clip et le sol suivi (marche, falaise)
	local maxStep = lc.ik.maxStep
	by = clamp(by, sy - maxStep, sy + maxStep)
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
		-- sortie : solution figée, fondue vers le clip
		mixLegs(q, last, w)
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
	-- cibles des deux pieds, puis déplacement du bassin nécessaire : vers le bas pour que le pied le plus éloigné atteigne
	-- la neige, vers le haut si le sol monte sous un pied plus que le genou ne peut plier
	local needDown, needUp = 0, 0
	for _, side in { "L", "R" } do
		local ok = footTarget(lc, frames, hrp, side, ground, mode, if side == "L" then mem.edgeL else mem.edgeR, if side == "L" then mem.yawL else mem.yawR, mem.liftW)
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
	mem.lastDrop = drop
	local sx, sy, sz = -ux * drop, -uy * drop, -uz * drop
	if last == nil then
		last = table.create(24, 0)
		mem.last = last
	end
	for _, side in { "L", "R" } do
		if OKF[side] then
			local t = TP[side]
			local short, over = IK.solveLeg(pose, frames, side, FR[side], t[1], t[2], t[3], 1, sx, sy, sz, ic.minReach, ic.maxReach)
			mem.short = math.max(mem.short, short)
			mem.over = math.max(mem.over, over)
		end
	end
	-- mémorise la solution pleine, puis applique le poids (mélange clip -> solution)
	for i = 37, 60 do
		last[i - 36], q[i] = q[i], clipQ[i - 36]
	end
	mixLegs(q, last, w)
	pose.p[2] -= drop * w
	pose.hasP = true
	return w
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
	if speed > 2 then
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
