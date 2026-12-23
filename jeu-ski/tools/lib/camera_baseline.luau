-- Instantané FIGÉ de GlisseCameraMath d'avant le lot 2 (claude/ski-jeu3 474d9ff) : sert uniquement à la mesure avant / après
-- de tools/banc_camera.luau. Ne pas modifier, ne pas charger en jeu.
-- (origine) GlisseCameraMath : calcul pur de la caméra de glisse (poursuite, recul et FOV selon la vitesse, roulis en virage,
-- recul en l'air, secousses de réception, orbite manuelle avec recentrage, options de réduction des mouvements).
-- Retourne des nombres et des vecteurs ; l'adaptateur Roblox construit le CFrame.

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

-- Paramètres effectifs selon l'option « mouvements réduits ».
function CameraMath.params(cfg: any, reduced: boolean): any
	local c = cfg.camera
	if not reduced then
		return c
	end
	local p = table.clone(c)
	for k, v in c.reduced do
		p[k] = v
	end
	return p
end

function CameraMath.new(): any
	return {
		yaw = 0,
		pitch = 0,
		distance = 0,
		fov = 0,
		roll = 0,
		height = 0,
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

-- s : état GlissePhysics (lecture seule). Retourne { yaw, pitch, distance, height, fov, roll, shakeX, shakeY }.
function CameraMath.update(cam: any, cfg: any, s: any, reduced: boolean, dt: number): any
	local p = CameraMath.params(cfg, reduced)
	local world = cfg.world
	dt = clamp(if finite(dt) then dt else 0, 0, 0.1)
	local speed = if finite(s.speed) then s.speed else 0
	local speed01 = clamp(speed / world.maxSpeed, 0, 1)

	-- Direction : orientation du skieur à basse vitesse, direction de la vitesse quand on va vite
	local targetYaw = s.yaw
	local vx, vz = s.vel.X, s.vel.Z
	local hs = math.sqrt(vx * vx + vz * vz)
	if hs > 2 then
		local velYaw = math.atan2(-vx, -vz)
		local t = clamp(hs / p.velocityBlendSpeed, 0, 1)
		if not s.grounded then
			t = 1 -- en l'air : la caméra suit la trajectoire, pas la rotation de figure
		end
		targetYaw = s.yaw + wrapAngle(velYaw - s.yaw) * t
	end
	if s.crashed then
		targetYaw = cam.yaw -- pas de tourbillon pendant la chute
	end

	local airT = if s.grounded then 0 else clamp(s.airTime / 0.4, 0, 1)
	local targetDist = math.min(p.baseDistance + speed * p.distancePerSpeed, p.maxDistance) + p.airExtraDistance * airT
	local targetFov = p.baseFov + p.fovKick * speed01
	local targetRoll = clamp(-(s.bank or 0) * p.rollFactor, -p.maxRoll, p.maxRoll)
	if not s.grounded then
		targetRoll = 0
	end

	if not cam.initialized then
		cam.yaw = targetYaw
		cam.distance = targetDist
		cam.fov = targetFov
		cam.roll = 0
		cam.pitch = p.pitch
		cam.height = p.baseHeight
		cam.initialized = true
	end

	cam.yaw = wrapAngle(cam.yaw + wrapAngle(targetYaw - cam.yaw) * (1 - math.exp(-p.yawRate * dt)))
	cam.distance = smooth(cam.distance, targetDist, p.followRate, dt)
	cam.fov = smooth(cam.fov, targetFov, p.fovRate, dt)
	cam.roll = smooth(cam.roll, targetRoll, p.followRate, dt)
	cam.pitch = smooth(cam.pitch, p.pitch + 0.08 * airT, p.followRate, dt)
	cam.height = smooth(cam.height, p.baseHeight + 1.5 * airT, p.followRate, dt)

	-- Recentrage de l'orbite manuelle
	cam.orbitIdle += dt
	if cam.orbitIdle > p.orbitRecenterDelay then
		local k = 1 - math.exp(-p.orbitRecenterRate * dt)
		cam.orbitYaw -= cam.orbitYaw * k
		cam.orbitPitch -= cam.orbitPitch * k
	end

	-- Secousses : bosses (vitesse) + réception
	local bumpShake = math.abs(s.bumpOffset or 0) * p.shakeAmount * 4
	cam.shake = math.max(0, cam.shake - dt * 2.5)
	cam.shakeT += dt
	-- vibration légère à grande vitesse (au-delà de speedShakeFrom × vitesse max), nulle en caméra confort
	local fast = clamp((speed01 - p.speedShakeFrom) / math.max(0.05, 1 - p.speedShakeFrom), 0, 1)
	local speedShake = if s.grounded and not s.crashed then fast * fast * p.speedShake else 0
	local amp = bumpShake + cam.shake * p.landShake + speedShake
	if cam.noShake then
		amp = 0 -- accessibilité : aucune vibration (le reste du suivi est inchangé)
	end
	local shakeX = math.sin(cam.shakeT * 37) * amp * 0.3
	local shakeY = math.sin(cam.shakeT * 53 + 1.3) * amp * 0.3

	return {
		yaw = wrapAngle(cam.yaw + cam.orbitYaw),
		pitch = clamp(cam.pitch + cam.orbitPitch, p.orbitPitchMin, p.orbitPitchMax),
		distance = cam.distance,
		height = cam.height,
		fov = clamp(cam.fov, 30, 110),
		roll = cam.roll,
		shakeX = shakeX,
		shakeY = shakeY,
	}
end

-- Réglages caméra d'origine (GlisseConfig.camera avant le lot 2)
local CameraBaseline = { math = CameraMath }
CameraBaseline.config = {
	sensitivityMin = 0.25, -- réglage « Sensibilité caméra » (attribut Ski_CameraSensitivity, mêmes bornes que Config/UI)
	sensitivityMax = 2,
	baseDistance = 12,
	distancePerSpeed = 0.05,
	maxDistance = 19,
	airExtraDistance = 3,
	baseHeight = 4.2,
	pitch = math.rad(14),
	baseFov = 70,
	fovKick = 14, -- FOV ajouté à vitesse max
	rollFactor = 0.45, -- part du roulis du skieur reprise par la caméra
	maxRoll = math.rad(9),
	followRate = 7, -- poursuite de la position (1/s)
	yawRate = 4.5, -- poursuite de la direction
	fovRate = 3,
	shakeAmount = 0.12, -- vibrations (neige bosselée, réception)
	landShake = 0.5,
	speedShake = 0.18, -- vibration à pleine vitesse (studs)
	speedShakeFrom = 0.55, -- part de la vitesse max à partir de laquelle la vibration commence
	orbitRecenterDelay = 1.4, -- secondes sans orbite manuelle avant recentrage
	orbitRecenterRate = 2.5,
	orbitPitchMin = math.rad(-10),
	orbitPitchMax = math.rad(55),
	velocityBlendSpeed = 25, -- au-delà, la caméra suit la vitesse plutôt que l'orientation
	-- Options de confort (réduction des mouvements)
	reduced = {
		fovKick = 0,
		rollFactor = 0,
		shakeAmount = 0,
		landShake = 0,
		speedShake = 0,
		followRate = 5,
	},
}

return CameraBaseline
