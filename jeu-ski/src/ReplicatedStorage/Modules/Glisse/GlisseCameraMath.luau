--!strict
-- GlisseCameraMath : calcul pur de la caméra de glisse. L'adaptateur Roblox (CameraSystem) fournit les lancers de
-- rayon et construit le CFrame ; tout le reste est ici, donc mesurable hors ligne (tools/banc_camera.luau).
--   update  : cap (ressort amorti, vitesse angulaire bornée), anticipation du virage (regard vers la sortie), recul et
--             FOV selon la vitesse, roulis, recul en l'air, amortissement vertical (bosses), secousses, orbite manuelle,
--             retour doux après une chute ou une réception.
--   place   : position de la caméra et point visé ; relève la caméra au-dessus du relief (jamais dans le terrain).
--   occlude : distance autorisée quand un obstacle s'interpose (rapprochement immédiat, retour lent).
--   blocksView : un obstacle fin (tronc, piquet) ne rapproche pas la caméra.
--   enterWeight : fondu d'entrée depuis la caméra précédente (plus de coupure à pied -> glisse).
-- Mode confort (mouvements réduits) : cfg.camera.reduced surcharge les paramètres (aucun FOV, roulis, secousse ni
-- anticipation ; cap plus lent).

local CameraMath = {}

local function clamp(x: number, a: number, b: number): number
	if x < a then
		return a
	elseif x > b then
		return b
	end
	return x
end

local function finite(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge
end

local function num(x: any, fallback: number): number
	if type(x) ~= "number" or not finite(x) then
		return fallback
	end
	return x
end

local function wrapAngle(a: number): number
	if not finite(a) then
		return 0
	end
	a = (a + math.pi) % (2 * math.pi)
	if a < 0 then
		a += 2 * math.pi
	end
	return a - math.pi
end

local function smooth(cur: number, target: number, rate: number, dt: number): number
	return cur + (target - cur) * (1 - math.exp(-rate * dt))
end

-- Paramètres effectifs selon l'option « mouvements réduits ». Tables mises en cache (aucune allocation par image).
local paramCache: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
function CameraMath.params(cfg: any, reduced: boolean): any
	local c = cfg.camera
	if not reduced then
		return c
	end
	local p = paramCache[c]
	if p == nil then
		p = table.clone(c)
		for k, v in c.reduced do
			p[k] = v
		end
		paramCache[c] = p
	end
	return p
end

function CameraMath.new(): any
	return {
		yaw = 0,
		yawVel = 0, -- vitesse angulaire du cap (rad/s), état du ressort
		look = 0, -- anticipation du virage (rad), lissée
		pitch = 0,
		distance = 0,
		fov = 0,
		roll = 0,
		height = 0,
		focusY = 0, -- hauteur suivie (amortissement vertical)
		vyS = 0, -- vitesse verticale lissée (tendance de la pente)
		trajYaw = false, -- dernier cap de trajectoire en l'air (false : aucun)
		backSide = 0, -- côté gardé en marche arrière (0 : aucun)
		airT = 0, -- part « en l'air » 0..1 (rampe)
		lift = 0, -- relèvement au-dessus du relief (studs)
		occl = math.huge, -- distance autorisée par les obstacles
		settle = 0, -- temps restant de « retour doux » après une chute ou une réception
		wasCrashed = false,
		wasGrounded = true,
		orbitYaw = 0,
		orbitPitch = 0,
		orbitIdle = 0,
		shake = 0,
		shakeT = 0,
		initialized = false,
	}
end

-- Orbite manuelle (souris clic droit, stick droit, glisser tactile à droite).
function CameraMath.orbit(cam: any, cfg: any, dYaw: number, dPitch: number)
	if not finite(dYaw) or not finite(dPitch) then
		return
	end
	local c = cfg.camera
	cam.orbitYaw = wrapAngle(cam.orbitYaw + dYaw)
	cam.orbitPitch = clamp(cam.orbitPitch + dPitch, c.orbitPitchMin - c.pitch, c.orbitPitchMax - c.pitch)
	cam.orbitIdle = 0
end

-- Secousse (réception, collision) : amplitude 0..1, ignorée en mode réduit par le facteur landShake = 0.
function CameraMath.kick(cam: any, amount: number)
	if finite(amount) then
		cam.shake = math.max(cam.shake, clamp(amount, 0, 1))
	end
end

-- Ressort critique (même forme que SmoothDamp) sur un angle : vitesse et accélération angulaires bornées, aucun à-coup
-- quand la cible saute. Retourne (angle, vitesse).
local function springAngle(cur: number, vel: number, target: number, smoothTime: number, maxSpeed: number, dt: number): (number, number)
	if dt <= 0 then
		return cur, vel
	end
	smoothTime = math.max(0.02, smoothTime)
	local omega = 2 / smoothTime
	local x = omega * dt
	local e = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
	local change = wrapAngle(cur - target)
	local maxChange = maxSpeed * smoothTime
	change = clamp(change, -maxChange, maxChange)
	local goal = cur - change
	local temp = (vel + omega * change) * dt
	vel = (vel - omega * temp) * e
	local out = goal + (change + temp) * e
	return wrapAngle(out), vel
end

-- s : état GlissePhysics (lecture seule).
-- Retourne { yaw, pitch, distance, height, fov, roll, shakeX, shakeY, focusLift } .
function CameraMath.update(cam: any, cfg: any, s: any, reduced: boolean, dt: number): any
	local p = CameraMath.params(cfg, reduced)
	local world = cfg.world
	dt = clamp(if finite(dt) then dt else 0, 0, 0.1)
	local speed = num(s.speed, 0)
	local speed01 = clamp(speed / world.maxSpeed, 0, 1)
	local sYaw = num(s.yaw, 0)
	local grounded = s.grounded ~= false
	local crashed = s.crashed == true

	-- Direction : orientation du skieur à basse vitesse, direction de la vitesse quand on va vite
	local targetYaw = sYaw
	local vx, vz = num(s.vel and s.vel.X, 0), num(s.vel and s.vel.Z, 0)
	local hs = math.sqrt(vx * vx + vz * vz)
	if hs > 2 then
		local velYaw = math.atan2(-vx, -vz)
		local t = clamp((hs - 2) / math.max(1, p.velocityBlendSpeed - 2), 0, 1) -- continu au seuil (pas de saut de cible)
		if not grounded then
			t = 1 -- en l'air : la caméra suit la trajectoire, pas la rotation de figure
		end
		local d = wrapAngle(velYaw - sYaw)
		-- marche arrière : près du demi-tour, le côté déjà choisi est gardé (sinon une vitesse latérale infime
		-- fait basculer la caméra d'un côté à l'autre)
		if grounded and math.abs(d) > 2.6 then
			if cam.backSide ~= 0 then
				d = cam.backSide * math.abs(d)
			else
				cam.backSide = if d >= 0 then 1 else -1
			end
		else
			cam.backSide = 0
		end
		targetYaw = sYaw + d * t
		if not grounded then
			cam.trajYaw = velYaw
		end
	elseif not grounded then
		-- figure sur place : dernier cap de trajectoire (ou cap au décollage), pas la rotation du corps
		if cam.trajYaw == false then
			cam.trajYaw = cam.yaw
		end
		targetYaw = cam.trajYaw
	end
	if grounded then
		cam.trajYaw = false
	end

	-- Anticipation du virage : le regard précède le cap (vers la sortie du virage), proportionnel au taux de lacet
	local lookTarget = 0
	if grounded and not crashed and speed >= (p.lookAheadMinSpeed or 0) then
		local maxLook = p.lookAheadMax or 0
		lookTarget = clamp(num(s.yawRate, 0) * (p.lookAheadTime or 0), -maxLook, maxLook)
	end
	cam.look = smooth(cam.look, lookTarget, p.lookAheadRate or 4, dt)
	targetYaw = wrapAngle(targetYaw + cam.look)

	-- Part « en l'air » 0..1 : monte en 0,4 s après le décollage, redescend en airReturnTime après la réception
	-- (rampe continue : le recul, la hauteur et le tangage reviennent sans à-coup au lieu de retomber d'un coup)
	local airGoal = if grounded then 0 else clamp(num(s.airTime, 0) / 0.4, 0, 1)
	if airGoal >= cam.airT then
		cam.airT = airGoal
	else
		cam.airT = math.max(airGoal, cam.airT - dt / math.max(0.05, p.airReturnTime or 0.5))
	end
	local airT = cam.airT
	local targetDist = math.min(p.baseDistance + speed * p.distancePerSpeed, p.maxDistance) + p.airExtraDistance * airT
	local targetFov = p.baseFov + p.fovKick * speed01
	local targetRoll = clamp(-num(s.bank, 0) * p.rollFactor, -p.maxRoll, p.maxRoll)
	if not grounded then
		targetRoll = 0
	end
	local posY = num(s.pos and s.pos.Y, 0 / 0) -- NaN si l'état n'a pas de position (proxy des autres joueurs)

	if not cam.initialized then
		cam.yaw = targetYaw
		cam.yawVel = 0
		cam.distance = targetDist
		cam.fov = targetFov
		cam.roll = 0
		cam.pitch = p.pitch
		cam.height = p.baseHeight
		cam.focusY = if finite(posY) then posY else 0
		cam.wasCrashed = crashed
		cam.wasGrounded = grounded
		cam.initialized = true
	end

	-- Retour doux : après une chute (relevé) ou une réception, le cap se recale plus lentement pendant settleTime
	if (cam.wasCrashed and not crashed) or (not cam.wasGrounded and grounded and not crashed) then
		cam.settle = p.settleTime or 0
	end
	cam.wasCrashed = crashed
	cam.wasGrounded = grounded
	cam.settle = math.max(0, cam.settle - dt)
	local settleK = if (p.settleTime or 0) > 0 then cam.settle / p.settleTime else 0

	if crashed then
		targetYaw = cam.yaw -- pas de tourbillon pendant la chute : le cap se fige en douceur (la vitesse angulaire s'éteint)
	end
	local smoothTime = (p.yawSmoothTime or 0.3) * (1 + (p.settleSlow or 0) * settleK)
	cam.yaw, cam.yawVel = springAngle(cam.yaw, cam.yawVel, targetYaw, smoothTime, p.yawMaxSpeed or 6, dt)

	cam.distance = smooth(cam.distance, targetDist, p.followRate, dt)
	cam.fov = smooth(cam.fov, targetFov, p.fovRate, dt)
	cam.roll = smooth(cam.roll, targetRoll, p.followRate, dt)
	cam.pitch = smooth(cam.pitch, p.pitch + 0.08 * airT, p.followRate, dt)
	cam.height = smooth(cam.height, p.baseHeight + 1.5 * airT, p.followRate, dt)

	-- Amortissement vertical : le point visé suit la hauteur du skieur avec un retard borné (bosses, compressions,
	-- ruptures de pente lissées ; le skieur bouge dans l'image, pas l'image entière)
	local focusLift = 0
	if finite(posY) then
		local maxLag = p.verticalMaxLag or 0
		if math.abs(cam.focusY - posY) > (p.verticalSnap or 30) then
			cam.focusY = posY -- téléportation, retour au départ : pas de traînée
		end
		-- tendance verticale (vitesse lissée) : la descente régulière est suivie sans retard, le filtre n'absorbe que
		-- les écarts à cette tendance (bosses, marches). Sans elle, le retard saturait en descente rapide et la
		-- borne transmettait chaque marche entière.
		cam.vyS = smooth(cam.vyS, clamp(num(s.vel and s.vel.Y, 0), -200, 200), p.verticalTrendRate or 3, dt)
		cam.focusY += cam.vyS * dt
		cam.focusY = smooth(cam.focusY, posY, if grounded then (p.verticalRate or 12) else (p.verticalAirRate or 12), dt)
		cam.focusY = clamp(cam.focusY, posY - maxLag, posY + maxLag)
		focusLift = cam.focusY - posY
	end

	-- Recentrage de l'orbite manuelle
	cam.orbitIdle += dt
	if cam.orbitIdle > p.orbitRecenterDelay then
		local k = 1 - math.exp(-p.orbitRecenterRate * dt)
		cam.orbitYaw -= cam.orbitYaw * k
		cam.orbitPitch -= cam.orbitPitch * k
	end

	-- Secousses : bosses (vitesse) + réception
	local bumpShake = math.abs(num(s.bumpOffset, 0)) * p.shakeAmount * 4
	cam.shake = math.max(0, cam.shake - dt * 2.5)
	cam.shakeT += dt
	-- vibration légère à grande vitesse (au-delà de speedShakeFrom × vitesse max), nulle en caméra confort
	local fast = clamp((speed01 - p.speedShakeFrom) / math.max(0.05, 1 - p.speedShakeFrom), 0, 1)
	local speedShake = if grounded and not crashed then fast * fast * p.speedShake else 0
	local amp = bumpShake + cam.shake * p.landShake + speedShake
	if cam.noShake then
		amp = 0 -- accessibilité : aucune vibration (le reste du suivi est inchangé)
	end

	local o = {}
	o.yaw = wrapAngle(cam.yaw + cam.orbitYaw)
	o.pitch = clamp(cam.pitch + cam.orbitPitch, p.orbitPitchMin, p.orbitPitchMax)
	o.distance = cam.distance
	o.height = cam.height
	o.fov = clamp(cam.fov, 30, 110)
	o.roll = cam.roll
	o.shakeX = math.sin(cam.shakeT * 37) * amp * 0.3
	o.shakeY = math.sin(cam.shakeT * 53 + 1.3) * amp * 0.3
	o.focusLift = focusLift
	return o
end

-- Décalage caméra dans le repère monde pour une distance donnée (même formule que
-- CFrame.Angles(0, yaw, 0) * CFrame.Angles(-pitch, 0, 0) appliqué à (0, 0.55 × hauteur, distance)).
local function offsetFor(o: any, distance: number): (number, number, number)
	local a = o.height * 0.55
	local cp, sp = math.cos(o.pitch), math.sin(o.pitch)
	local y = a * cp + distance * sp
	local z = -a * sp + distance * cp
	return z * math.sin(o.yaw), y, z * math.cos(o.yaw)
end

-- Position de la caméra et point visé. o : sortie de update ; (fx, fy, fz) : point suivi (milieu du corps) ;
-- distance : distance autorisée (occlude) ou nil ; groundAt(x, z) -> hauteur du relief ou nil (rayon vertical).
-- La caméra est RELEVÉE au-dessus du relief au lieu d'être rapprochée : dans une pente raide le sol derrière le skieur
-- monte ; un simple rayon skieur -> caméra la collerait au joueur. Le relèvement est lissé (monte vite, redescend
-- lentement) et un plancher dur (hardClearance) garantit que la caméra n'entre jamais dans le terrain.
-- Retourne px, py, pz (caméra), tx, ty, tz (point visé).
function CameraMath.place(
	cam: any,
	cfg: any,
	o: any,
	fx: number,
	fy: number,
	fz: number,
	distance: number?,
	groundAt: ((number, number) -> number?)?,
	reduced: boolean?,
	dt: number?
): (number, number, number, number, number, number)
	local p = CameraMath.params(cfg, reduced == true)
	local h = clamp(if dt and finite(dt) then dt else 0, 0, 0.1)
	local tx, ty, tz = fx, fy + o.height * 0.45 + (o.focusLift or 0), fz
	local d = math.min(o.distance, distance or math.huge)
	local ox, oy, oz = offsetFor(o, d)
	local px, py, pz = tx + ox, ty + oy, tz + oz
	if groundAt then
		local soft = p.groundClearance or 2.5
		local hard = p.hardClearance or 1.2
		local needSoft, needHard = 0, 0
		-- extrémité (caméra) puis deux points intermédiaires (crête entre le skieur et la caméra) : relever la caméra
		-- de L relève le point à la fraction f de f × L
		for i = 3, 1, -1 do
			local f = i / 3
			local g = groundAt(tx + ox * f, tz + oz * f)
			if g and finite(g) then
				local y = ty + oy * f
				local c = if i == 3 then 1 else 0.5 -- marge réduite le long du rayon de visée
				needSoft = math.max(needSoft, (g + soft * c - y) / f)
				needHard = math.max(needHard, (g + hard * c - y) / f)
			end
		end
		local maxLift = p.maxLift or 30
		needSoft = clamp(needSoft, 0, maxLift)
		needHard = clamp(needHard, 0, maxLift)
		local rate = if needSoft > cam.lift then (p.liftUpRate or 12) else (p.liftDownRate or 3)
		cam.lift = smooth(cam.lift, needSoft, rate, h)
		if cam.lift < needHard then
			cam.lift = needHard
		end
		py += cam.lift
	end
	return px, py, pz, tx, ty, tz
end

-- Distance autorisée entre le point visé et la caméra quand un obstacle s'interpose.
-- free : distance voulue ; hit : distance du premier obstacle sur le rayon (nil = rien).
-- Rapprochement immédiat (jamais dans l'obstacle), retour progressif (pas de pompage entre deux arbres).
function CameraMath.occlude(cam: any, cfg: any, free: number, hit: number?, dt: number): number
	local c = cfg.camera
	local target = free
	if hit and finite(hit) then
		target = clamp(hit - (c.occludeMargin or 0.8), c.minDistance or 2, free)
	end
	dt = clamp(if finite(dt) then dt else 0, 0, 0.1)
	if target <= cam.occl then
		cam.occl = target
	else
		cam.occl = math.min(target, cam.occl + (c.occludeReleaseSpeed or 10) * dt)
	end
	return cam.occl
end

-- Un obstacle rapproche-t-il la caméra ? Le terrain et les gros volumes oui ; un obstacle fin (tronc, piquet, câble),
-- non : la caméra passe derrière sans à-coup. sx, sz : étendue horizontale de la pièce touchée.
function CameraMath.blocksView(cfg: any, isTerrain: boolean, sx: number, sz: number): boolean
	if isTerrain then
		return true
	end
	local minSize = cfg.camera.occludeMinSize or 4
	return math.max(num(sx, 0), num(sz, 0)) >= minSize and math.min(num(sx, 0), num(sz, 0)) >= minSize * 0.5
end

-- Fondu d'entrée (à pied -> glisse, scène -> glisse) : poids 0..1 de la caméra de glisse après `elapsed` secondes,
-- en S (vitesse nulle aux deux bouts). 1 si la durée est nulle.
function CameraMath.enterWeight(cfg: any, elapsed: number): number
	local d = cfg.camera.enterBlendTime or 0
	if d <= 0 or not finite(elapsed) then
		return 1
	end
	local t = clamp(elapsed / d, 0, 1)
	return t * t * (3 - 2 * t)
end

return CameraMath
