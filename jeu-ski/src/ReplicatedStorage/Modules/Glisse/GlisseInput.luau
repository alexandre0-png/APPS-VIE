--!strict
-- GlisseInput : transforme les entrées brutes (clavier, manette, joystick tactile) en commande de glisse lissée.
-- Pur : l'adaptateur Roblox (Controls) remplit `raw` à chaque image et lit le résultat.
--
-- raw = {
--   left, right, up, down, jump: boolean   -- clavier (ZQSD/WASD/flèches, espace) et boutons tactiles
--   stickX, stickY: number                  -- manette ou joystick tactile (-1..1, Y+ = vers l'avant)
--   brakeTrigger, tuckTrigger: number       -- gâchettes manette (0..1)
--   spin: number?                           -- réservé figures
--   source: "keyboard" | "gamepad" | "touch"
-- }

local GlisseInput = {}

local function clamp(x: number, a: number, b: number): number
	if x < a then
		return a
	elseif x > b then
		return b
	end
	return x
end

local function finiteOr0(x: any): number
	if type(x) ~= "number" or x ~= x or x == math.huge or x == -math.huge then
		return 0
	end
	return x
end

local function approach(cur: number, target: number, step: number): number
	if cur < target then
		return math.min(cur + step, target)
	end
	return math.max(cur - step, target)
end

-- Zone morte radiale puis courbe exponentielle (petits mouvements = petits virages).
function GlisseInput.shapeAxis(x: number, deadzone: number, expo: number): number
	x = clamp(finiteOr0(x), -1, 1)
	local a = math.abs(x)
	if a <= deadzone then
		return 0
	end
	local t = (a - deadzone) / (1 - deadzone)
	t = t ^ expo
	return if x < 0 then -t else t
end

-- Multiplicateur de rampe clavier au niveau d'assistance k (0..1) : valeur du niveau du menu (cfg.assist.byLevel),
-- interpolée linéairement entre les deux niveaux qui encadrent k (même règle que GlissePhysics.assistValue).
local function assistRamp(cfg: any, k: number): number
	local a = cfg.assist
	local by, lv = a.byLevel, a.levels
	if k <= 0 then
		return by.off.steerRampMult or 1
	end
	local mid = lv.light
	local lo, hi, t
	if k <= mid then
		lo, hi, t = by.off, by.light, if mid > 0 then k / mid else 1
	else
		lo, hi, t = by.light, by.strong, if lv.strong > mid then (k - mid) / (lv.strong - mid) else 1
	end
	local x, y = lo.steerRampMult or 1, hi.steerRampMult or 1
	if t >= 1 then
		return y
	end
	return x + (y - x) * t
end

function GlisseInput.new(cfg: any): any
	return {
		cfg = cfg,
		keySteer = 0,
		keyTuck = 0,
		keyBrake = 0,
		steer = 0,
		tuck = 0,
		brake = 0,
		assist = false,
	}
end

-- Retourne { steer, tuck, brake, jump, spin } prêt pour GlissePhysics.step.
function GlisseInput.update(state: any, raw: any, dt: number): any
	local ic = state.cfg.input
	dt = clamp(finiteOr0(dt), 0, 0.1)
	raw = raw or {}

	-- Clavier : rampes (tapoter = virage léger, maintenir = virage appuyé)
	local kTarget = (if raw.right then 1 else 0) - (if raw.left then 1 else 0)
	local ramp = ic.keyboardSteerRampUp
	-- assistance : booléen (pleine) ou niveau 0..1 (réglage off / light / strong)
	local ak = if state.assist == true then 1 elseif type(state.assist) == "number" and state.assist == state.assist then clamp(state.assist, 0, 1) else 0
	ramp *= assistRamp(state.cfg, ak)
	local movingOut = math.abs(kTarget) > math.abs(state.keySteer) and (kTarget == 0 or kTarget * state.keySteer >= 0)
	local rate = if movingOut then ramp else ic.keyboardSteerReturn
	state.keySteer = approach(state.keySteer, kTarget, rate * dt)
	state.keyTuck = approach(state.keyTuck, if raw.up then 1 else 0, ic.keyboardAxisRamp * dt)
	state.keyBrake = approach(state.keyBrake, if raw.down then 1 else 0, ic.keyboardAxisRamp * dt)

	-- Analogique (manette ou tactile)
	local dz = if raw.source == "touch" then ic.touchDeadzone else ic.analogDeadzone
	local sx = GlisseInput.shapeAxis(finiteOr0(raw.stickX), dz, ic.analogExpo)
	local sy = GlisseInput.shapeAxis(finiteOr0(raw.stickY), dz, 1)
	local aTuck = math.max(math.max(sy, 0), clamp(finiteOr0(raw.tuckTrigger), 0, 1))
	local aBrake = math.max(math.max(-sy, 0), clamp(finiteOr0(raw.brakeTrigger), 0, 1))

	-- Fusion : la source la plus forte l'emporte (pas d'addition qui dépasserait 1)
	local steerT = if math.abs(sx) > math.abs(state.keySteer) then sx else state.keySteer
	local tuckT = math.max(aTuck, state.keyTuck)
	local brakeT = math.max(aBrake, state.keyBrake)

	-- Lissage final commun (supprime les à-coups de capteur, dt indépendant)
	-- assistance de virage (accessibilité, réglage Ski_TurnAssist) : virages plus doux et amplitude bornée, quelle que
	-- soit la commande (moins de précision motrice nécessaire)
	local smoothing = ic.steerSmoothing
	if state.turnAssist == true then
		local ta = state.cfg.turnAssist
		steerT *= ta.maxSteer
		smoothing *= ta.smoothingMult
	end
	local k = 1 - math.exp(-smoothing * dt)
	state.steer = clamp(state.steer + (steerT - state.steer) * k, -1, 1)
	state.tuck = clamp(state.tuck + (tuckT - state.tuck) * k, 0, 1)
	state.brake = clamp(state.brake + (brakeT - state.brake) * k, 0, 1)

	return {
		steer = state.steer,
		tuck = state.tuck,
		brake = state.brake,
		jump = raw.jump == true,
		spin = clamp(finiteOr0(raw.spin), -1, 1),
	}
end

-- Joystick tactile : position du doigt -> axes (-1..1), Y+ vers l'avant (haut de l'écran).
function GlisseInput.touchAxes(cfg: any, originX: number, originY: number, x: number, y: number): (number, number)
	local r = cfg.input.touchJoystickRadius
	local dx = (finiteOr0(x) - finiteOr0(originX)) / r
	local dy = -(finiteOr0(y) - finiteOr0(originY)) / r
	local m = math.sqrt(dx * dx + dy * dy)
	if m > 1 then
		dx /= m
		dy /= m
	end
	return dx, dy
end

return GlisseInput
