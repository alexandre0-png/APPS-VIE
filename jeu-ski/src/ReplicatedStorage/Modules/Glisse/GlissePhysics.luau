--!strict
-- GlissePhysics : moteur de glisse pur (aucune API Roblox, aucun require).
-- Le type vecteur est injecté (Vector3 de Roblox en jeu, Vector3 de @lune/roblox ou une cale en test),
-- la lecture du sol est un rappel `sample(pos) -> GroundSample?` (raycast en jeu, fonction analytique au banc).
--
-- Modèle (par sous-pas h <= world.maxSubstep) :
--   au sol : la vitesse est décomposée dans le repère de l'équipement (avant / latéral sur le plan du sol).
--     - gravité tangentielle, poussée (bâtons / pied), frottement de neige, enfoncement, traînée, chasse-neige ;
--     - adhérence latérale exponentielle (carre) ou de Coulomb (dérapage), avec un rendement qui reconvertit
--       l'énergie latérale perdue en vitesse longitudinale : carving = vitesse conservée, dérapage = vitesse perdue ;
--     - le lacet suit le stick, borné par le pivot max et par l'accélération latérale max (rayon mini ∝ v²) ;
--     - décollage quand la trajectoire balistique passe au-dessus du sol devant (crête, tremplin) ou par ollie.
--   en l'air : gravité, traînée, contrôle limité (lacet et petite dérive latérale), réalignement passif.
--   réception : impact normal et désalignement comparés aux tolérances (discipline × neige × assistance) -> chute ou non.
-- Toutes les constantes viennent de GlisseConfig.

export type Vec = any -- Vector3 (Roblox) ou équivalent : X, Y, Z, Magnitude, Dot, Cross, + - * scalaire

export type GroundSample = {
	position: Vec, -- point de contact
	normal: Vec, -- normale (sera normalisée)
	snow: string?, -- type de neige (clé de GlisseConfig.snowTypes)
}

export type Input = {
	steer: number, -- -1 (gauche) .. 1 (droite)
	tuck: number, -- 0..1 : recherche de vitesse / poussée
	brake: number, -- 0..1
	jump: boolean, -- maintenu = charge, relâché = ollie ; en chute : se relever
	spin: number?, -- -1..1 : rotation de figure en l'air (TrickSystem, lot suivant)
	flip: number?, -- -1..1 : salto en l'air (+1 = backflip, -1 = frontflip), TrickSystem
	draft: number?, -- 0..1 : aspiration derrière un autre coureur (GlisseDraft), réduit la traînée seulement
}

export type Event = { [string]: any }

local Physics = {}

local PI = math.pi

local function clamp(x: number, a: number, b: number): number
	if x < a then
		return a
	elseif x > b then
		return b
	end
	return x
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function finite(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge
end

local function finiteV(v: Vec): boolean
	return v ~= nil and finite(v.X) and finite(v.Y) and finite(v.Z)
end

local function sign(x: number): number
	if x < 0 then
		return -1
	end
	return 1
end

local function approach(cur: number, target: number, step: number): number
	if cur < target then
		return math.min(cur + step, target)
	end
	return math.max(cur - step, target)
end

local function wrapAngle(a: number): number
	if not finite(a) then
		return 0
	end
	a = (a + PI) % (2 * PI)
	if a < 0 then
		a += 2 * PI
	end
	return a - PI
end

local function approachAngle(cur: number, target: number, step: number): number
	local d = wrapAngle(target - cur)
	if math.abs(d) <= step then
		return wrapAngle(target)
	end
	return wrapAngle(cur + sign(d) * step)
end

local function safeUnit(v: Vec, fallback: Vec?): Vec?
	local m = v.Magnitude
	if m > 1e-6 and finite(m) then
		return v * (1 / m)
	end
	return fallback
end

local function project(v: Vec, n: Vec): Vec
	return v - n * v:Dot(n)
end

Physics.clamp = clamp
Physics.lerp = lerp
Physics.wrapAngle = wrapAngle
Physics.finite = finite

-- Direction horizontale d'un lacet (0 = -Z, positif = vers la gauche vu du dessus, comme CFrame.Angles(0, yaw, 0)).
function Physics.yawVector(V: any, yaw: number): Vec
	return V.new(-math.sin(yaw), 0, -math.cos(yaw))
end

function Physics.yawOf(v: Vec): number
	return math.atan2(-v.X, -v.Z)
end

-- Niveau d'assistance 0..1 : booléen (true = 1, compatibilité), nombre borné, ou réglage « off » | « light » | « strong »
-- (cfg.assist.levels). Chaque aide est interpolée entre « sans » (0) et « pleine » (1).
function Physics.assistLevel(cfg: any, assist: any): number
	if assist == true then
		return 1
	elseif type(assist) == "number" and assist == assist then
		return clamp(assist, 0, 1)
	elseif type(assist) == "string" then
		local lv = cfg.assist.levels and cfg.assist.levels[assist]
		return if type(lv) == "number" then clamp(lv, 0, 1) else 0
	end
	return 0
end

-- Valeur d'une aide au niveau k (0..1). cfg.assist.byLevel donne UN JEU DE PARAMÈTRES PAR NIVEAU du menu (off, light,
-- strong) ; un niveau intermédiaire (nombre) est interpolé linéairement entre les deux niveaux qui l'encadrent.
-- `neutral` = valeur sans effet, utilisée si la clé est absente d'un niveau.
local function assistValue(cfg: any, k: number, key: string, neutral: number): number
	local a = cfg.assist
	local by, lv = a.byLevel, a.levels
	if k <= 0 then
		return by.off[key] or neutral
	end
	local mid = lv.light
	local lo, hi, t
	if k <= mid then
		lo, hi, t = by.off, by.light, if mid > 0 then k / mid else 1
	else
		lo, hi, t = by.light, by.strong, if lv.strong > mid then (k - mid) / (lv.strong - mid) else 1
	end
	local x, y = lo[key] or neutral, hi[key] or neutral
	if t >= 1 then
		return y
	end
	return x + (y - x) * t
end

-- Jeu de paramètres d'assistance effectif du contexte (recalculé si le niveau change).
local function assistOf(ctx: any): any
	local k = ctx.assistK or 0
	local ap = ctx.assistParams
	if ap == nil or ap.k ~= k then
		local cfg = ctx.cfg
		ap = {
			k = k,
			stabilityRecoverMult = assistValue(cfg, k, "stabilityRecoverMult", 1),
			crashThresholdMult = assistValue(cfg, k, "crashThresholdMult", 1),
			landYawMult = assistValue(cfg, k, "landYawMult", 1),
			airAutoAlign = assistValue(cfg, k, "airAutoAlign", 0),
			carveHelp = assistValue(cfg, k, "carveHelp", 0),
			airFlipAlign = assistValue(cfg, k, "airFlipAlign", 0),
			turnRateMult = assistValue(cfg, k, "turnRateMult", 1),
		}
		ctx.assistParams = ap
	end
	return ap
end
Physics.assistValue = assistValue
Physics.assistParams = assistOf

-- Change l'assistance d'un contexte existant (réglage modifié en pleine descente : effet à l'image suivante).
function Physics.setAssist(ctx: any, assist: any)
	local k = Physics.assistLevel(ctx.cfg, assist)
	ctx.assistK = k
	ctx.assist = k > 0
	ctx.assistParams = nil
end

-- Contexte : configuration, type vecteur, discipline, assistance (voir assistLevel).
function Physics.newContext(cfg: any, V: any, discipline: string, assist: any): any
	assert(cfg.disciplines[discipline], "discipline inconnue : " .. tostring(discipline))
	local k = Physics.assistLevel(cfg, assist)
	return {
		cfg = cfg,
		V = V,
		discipline = discipline,
		assist = k > 0,
		assistK = k,
		up = V.new(0, 1, 0),
		zero = V.new(0, 0, 0),
	}
end

function Physics.newState(ctx: any, pos: Vec, yaw: number?): any
	return {
		pos = pos,
		vel = ctx.zero,
		yaw = yaw or 0,
		skid = 0, -- angle de dérapage de l'équipement par rapport à la trajectoire voulue
		skidSide = 1,
		edge = 0, -- prise de carre -1..1
		grounded = false,
		normal = ctx.up,
		snow = ctx.cfg.defaultSnow,
		stability = 1,
		crashed = false,
		crashTimer = 0,
		grace = 0,
		airTime = 0,
		airYaw = 0, -- rotation cumulée en l'air (figures)
		flip = 0, -- angle de salto courant (rad, + = vers l'arrière), 0 au sol
		flipRate = 0, -- vitesse de salto courante (rad/s)
		airFlip = 0, -- salto cumulé en l'air (figures)
		jumpCharge = 0,
		jumpHeldPrev = false,
		yawRate = 0,
		bank = 0, -- inclinaison physique (rad, positif = vers la droite)
		lastImpact = 0,
		switch = false,
		distance = 0,
		bumpPhase = 0,
		bumpOffset = 0,
		speed = 0,
		carving = false,
		skidding = false,
		plowing = false,
		tuck = 0,
		time = 0,
	}
end

local function snapshot(s: any): any
	local c = table.clone(s)
	if s.grind then
		c.grind = table.clone(s.grind) -- l'état de grind est modifié sur place : copie à part
	end
	return c
end

local function restore(s: any, c: any)
	for k in s do
		if c[k] == nil then
			s[k] = nil -- clés créées pendant le pas en échec (grind…)
		end
	end
	for k, v in c do
		s[k] = v
	end
end

local function stateValid(s: any): boolean
	return finiteV(s.pos)
		and finiteV(s.vel)
		and finite(s.yaw)
		and finite(s.skid)
		and finite(s.edge)
		and finite(s.stability)
		and finite(s.bank)
		and finite(s.flip or 0)
		and finite(s.flipRate or 0)
		and finite(s.airFlip or 0)
end

local function sanitizeInput(input: Input?): Input
	local i: any = input or {}
	local function axis(x: any, lo: number): number
		if type(x) ~= "number" or not finite(x) then
			return 0
		end
		return clamp(x, lo, 1)
	end
	return {
		steer = axis(i.steer, -1),
		tuck = axis(i.tuck, 0),
		brake = axis(i.brake, 0),
		jump = i.jump == true,
		spin = axis(i.spin, -1),
		flip = axis(i.flip, -1),
		draft = axis(i.draft, 0),
	}
end
Physics.sanitizeInput = sanitizeInput

local function discOf(ctx: any): any
	return ctx.cfg.disciplines[ctx.discipline]
end

local function snowOf(ctx: any, name: string?): any
	local st = ctx.cfg.snowTypes
	return (name and st[name]) or st[ctx.cfg.defaultSnow]
end

local function toleranceMult(ctx: any, s: any): number
	local m = 1
	m *= assistOf(ctx).crashThresholdMult
	if s.grace > 0 then
		m *= ctx.cfg.crash.graceMult
	end
	return m
end

local function speedCap(ctx: any): number
	local cap = ctx.cfg.world.maxSpeed
	local k = ctx.assistK or 0
	if k > 0 then
		-- plafond débutant ENTIER dès qu'une aide est active (équité en course : aucune aide sans contrepartie) :
		-- celui du niveau du menu atteint ou dépassé (jamais interpolé vers « sans plafond »)
		local a = ctx.cfg.assist
		local level = if k <= a.levels.light then a.byLevel.light else a.byLevel.strong
		cap = math.min(cap, level.speedCap or a.speedCap)
	end
	return cap
end

local function crash(ctx: any, s: any, reason: string, events: { Event })
	if s.crashed then
		return
	end
	local speed = s.vel.Magnitude
	s.crashed = true
	s.crashTimer = 0
	s.vel = s.vel * ctx.cfg.crash.keepSpeed
	s.edge = 0
	s.skid = 0
	s.jumpCharge = 0
	s.carving = false
	s.skidding = false
	s.plowing = false
	-- chute pendant un grind : le grind s'arrête (pas de points après une chute)
	s.grind, s.grinding = nil, false
	-- salto interrompu : le corps n'est plus affiché retourné (ni lu comme tel par le serveur au saut suivant)
	s.flip, s.flipRate, s.airFlip = 0, 0, 0
	-- une direction déjà tenue au moment de la chute ne relève pas : il faut un NOUVEL appui (pas d'arrêt net
	-- involontaire en pleine glissade parce qu'on tenait « avant »)
	s.getUpHeld = true
	table.insert(events, { type = "crash", reason = reason, speed = speed })
end

-- Collision contre un obstacle (mur, arbre, rocher). À appeler par l'adaptateur quand un lancer de forme touche
-- une surface non praticable. Retourne true si la collision provoque une chute.
function Physics.collide(ctx: any, s: any, hitNormal: Vec, events: { Event }?): boolean
	local ev = events or {}
	local n = safeUnit(hitNormal)
	if not n then
		return false
	end
	local vn = s.vel:Dot(n)
	if vn >= 0 then
		return false
	end
	local disc = discOf(ctx)
	local impact = -vn
	if s.crashed then
		s.vel = s.vel - n * vn
		return false
	end
	if impact > disc.crashCollideSpeed * toleranceMult(ctx, s) then
		s.vel = s.vel - n * vn
		crash(ctx, s, "obstacle", ev)
		return true
	end
	s.vel = s.vel - n * (vn * (1 + disc.restitution))
	s.stability = clamp(s.stability - impact * ctx.cfg.stability.collideLoss, 0, 1)
	table.insert(ev, { type = "collide", impact = impact })
	if s.stability <= 0 then
		crash(ctx, s, "equilibre", ev)
		return true
	end
	return false
end

-- Perte de stabilité d'un impact : nulle sous l'absorption, `impactLoss` juste sous la tolérance de chute.
local function impactStabilityLoss(ctx: any, disc: any, impact: number, tol: number): number
	local span = math.max(1, tol - disc.absorbImpact)
	return clamp((impact - disc.absorbImpact) / span, 0, 1) * ctx.cfg.stability.impactLoss
end

-- natural : envol sans saut (crête, lèvre de tremplin) ; un saut déjà chargé peut encore partir (voir airStep).
local function takeoff(s: any, events: { Event }, natural: boolean?)
	s.grounded = false
	s.lateJump = natural == true
	s.airTime = 0
	s.airYaw = 0
	s.airFlip = 0
	s.flip = 0
	s.flipRate = 0
	s.edge = 0
	table.insert(events, { type = "takeoff", speed = s.vel.Magnitude })
end

-- Sol valide (assez plat pour glisser) et hauteur au-dessus du plan.
local function readGround(ctx: any, sample: (Vec) -> GroundSample?, pos: Vec): (GroundSample?, Vec?, number)
	local g = sample(pos)
	if not g or not finiteV(g.position) or not finiteV(g.normal) then
		return nil, nil, math.huge
	end
	local n = safeUnit(g.normal)
	if not n then
		return nil, nil, math.huge
	end
	local height = (pos - g.position):Dot(n)
	if n.Y < ctx.cfg.world.minGroundNormalY then
		return nil, n, height -- mur : pas un sol
	end
	return g, n, height
end

local function land(ctx: any, s: any, g: GroundSample, n: Vec, height: number, events: { Event })
	local disc = discOf(ctx)
	local snow = snowOf(ctx, g.snow)
	local V = ctx.V
	local vn = s.vel:Dot(n)
	local impact = math.max(0, -vn)
	local vt = s.vel - n * vn
	local fwd = safeUnit(project(Physics.yawVector(V, s.yaw), n), nil)
	local mis = 0
	local vtDir = safeUnit(vt, nil)
	if fwd and vtDir and vt.Magnitude > ctx.cfg.world.landMisalignMinSpeed then
		mis = math.acos(clamp(fwd:Dot(vtDir), -1, 1))
	end
	local switched = false
	if disc.allowSwitchLanding and mis > PI / 2 then
		mis = PI - mis
		switched = true
	end
	local tol = toleranceMult(ctx, s)
	local yawTol = disc.maxLandYaw * tol
	if (ctx.assistK or 0) > 0 then
		local ap = assistOf(ctx)
		yawTol *= ap.landYawMult / ap.crashThresholdMult
	end
	local impactTol = disc.maxLandImpact * snow.landSoftness * tol
	s.pos = s.pos - n * height
	s.normal = n
	s.snow = g.snow or s.snow
	s.grounded = true
	s.lastImpact = impact
	local airTime, airYaw, airFlip = s.airTime, s.airYaw, s.airFlip
	-- salto : réception debout seulement (angle résiduel au plus maxLandFlip, assistance comprise)
	local flipMis = math.abs(wrapAngle(s.flip))
	local flipTol = (disc.maxLandFlip or math.rad(40)) * tol
	s.flip = 0
	s.flipRate = 0
	if mis > yawTol or impact > impactTol or flipMis > flipTol then
		s.vel = vt
		crash(ctx, s, if flipMis > flipTol then "reception_salto" elseif mis > yawTol then "reception_travers" else "reception_dure", events)
		return
	end
	local ratio = clamp(impact / impactTol, 0, 1)
	s.vel = vt * (1 - disc.landSpeedLoss * ratio * ratio)
	local loss = impactStabilityLoss(ctx, disc, impact, impactTol)
	loss += ctx.cfg.stability.sideLandLoss * (mis / yawTol) ^ 2
	s.stability = clamp(s.stability - loss, 0, 1)
	if switched then
		s.yaw = wrapAngle(s.yaw + PI)
		s.switch = not s.switch
	end
	table.insert(events, {
		type = "land",
		airTime = airTime,
		airYaw = airYaw,
		airFlip = airFlip,
		flipMisalign = flipMis,
		impact = impact,
		misalign = mis,
		switch = switched,
		misalignIgnored = vt.Magnitude <= ctx.cfg.world.landMisalignMinSpeed, -- TrickSystem : ne pas noter la figure
		quality = 1 - math.max(mis / yawTol, ratio),
		-- alignement seul (même définition que la validation serveur des figures, qui ne voit pas l'impact)
		alignQuality = math.max(0, 1 - mis / disc.maxLandYaw),
	})
	if s.stability <= 0 then
		crash(ctx, s, "equilibre", events)
	end
end

local function getUp(ctx: any, s: any, n: Vec?, events: { Event })
	local V = ctx.V
	s.crashed = false
	s.crashTimer = 0
	s.stability = 1
	s.grace = ctx.cfg.crash.graceTime
	s.getUpHeld = nil
	-- vitesse conservée en partie (relevé en mouvement, pas d'arrêt sec), dans l'axe de la ligne de pente
	local keep = s.vel.Magnitude * ctx.cfg.crash.getUpKeepSpeed
	s.vel = ctx.zero
	s.edge = 0
	s.skid = 0
	s.jumpCharge = 0
	s.jumpHeldPrev = true -- le relâchement de la touche ne déclenche pas d'ollie
	if n then
		-- face à la ligne de pente (direction de la gravité tangentielle)
		local gT = project(V.new(0, -1, 0), n)
		local d = safeUnit(V.new(gT.X, 0, gT.Z), nil)
		if d then
			s.yaw = Physics.yawOf(d)
			if keep > 0.5 then
				s.vel = project(Physics.yawVector(V, s.yaw), n) * keep
			end
		end
	end
	table.insert(events, { type = "getup" })
end

local function crashStep(ctx: any, s: any, inp: Input, sample: (Vec) -> GroundSample?, h: number, events: { Event })
	local cfg = ctx.cfg
	local w = cfg.world
	local V = ctx.V
	local G = w.gravity
	s.crashTimer += h
	local g, n, height = readGround(ctx, sample, s.pos)
	local onGround = g ~= nil and n ~= nil and height <= w.snapDistance
	if onGround and n then
		s.pos = s.pos - n * height
		local vn = s.vel:Dot(n)
		if vn < 0 then
			s.vel = s.vel - n * vn
		end
		-- glissade freinée (roulé-boulé), la gravité tangentielle continue de tirer à moitié
		local gT = project(V.new(0, -G, 0), n) * 0.5
		s.vel = s.vel + gT * h
		local sp = s.vel.Magnitude
		local nsp = math.max(0, sp - cfg.crash.slideDecel * h)
		if sp > 1e-6 then
			s.vel = s.vel * (nsp / sp)
		end
		s.normal = n
		s.grounded = true
	else
		s.vel = s.vel + V.new(0, -G, 0) * h
		s.grounded = false
	end
	s.pos = s.pos + s.vel * h
	-- se relever : saut, ou un NOUVEL appui dans n'importe quelle direction (avant, arrière, côtés)
	local dirNow = math.abs(inp.steer) > 0.5 or inp.tuck > 0.5 or inp.brake > 0.5
	if s.getUpHeld == nil then
		s.getUpHeld = dirNow -- état de chute posé sans crash() : une direction déjà tenue compte comme tenue
	end
	if not dirNow then
		s.getUpHeld = false
	end
	local pressed = (inp.jump and not s.jumpHeldPrev) or (dirNow and not s.getUpHeld)
	s.jumpHeldPrev = inp.jump
	local slow = s.vel.Magnitude <= cfg.crash.getUpMaxSpeed
	if onGround and ((pressed and s.crashTimer >= cfg.crash.minTime) or (slow and s.crashTimer >= cfg.crash.autoGetUpTime)) then
		getUp(ctx, s, n, events)
	end
end

local function airStep(ctx: any, s: any, inp: Input, h: number, events: { Event })
	local cfg = ctx.cfg
	local w = cfg.world
	local disc = discOf(ctx)
	local V = ctx.V
	s.vel = s.vel + V.new(0, -w.gravity, 0) * h
	local sp = s.vel.Magnitude
	s.vel = s.vel * math.max(0, 1 - w.airDrag * sp * h)
	-- lacet aérien limité + rotation de figure (accroche TrickSystem)
	local yawRate = -inp.steer * disc.airYawRate - (inp.spin or 0) * disc.airSpinRate
	local hv = V.new(s.vel.X, 0, s.vel.Z)
	local hd = safeUnit(hv, nil)
	local noInput = math.abs(inp.steer) < 0.1 and math.abs(inp.spin or 0) < 0.1
	if hd and noInput and hv.Magnitude > 4 then
		local align = disc.airAlignRate + assistOf(ctx).airAutoAlign
		local target = Physics.yawOf(hd)
		if disc.allowSwitchLanding and math.abs(wrapAngle(target - s.yaw)) > PI / 2 then
			target = wrapAngle(target + PI) -- planche : on se réaligne sur l'axe le plus proche (switch)
		end
		local before = s.yaw
		s.yaw = approachAngle(s.yaw, target, align * h)
		s.airYaw += wrapAngle(s.yaw - before)
	else
		s.yaw = wrapAngle(s.yaw + yawRate * h)
		s.airYaw += yawRate * h
	end
	s.yawRate = yawRate
	-- salto : rotation tant que la commande est tenue ; relâchée, la rotation s'amortit (et l'assistance ramène
	-- vers la position debout la plus proche)
	local flipIn = inp.flip or 0
	if math.abs(flipIn) > 0.1 then
		s.flipRate = approach(s.flipRate, flipIn * disc.airFlipRate, disc.airFlipAccel * h)
	else
		s.flipRate = approach(s.flipRate, 0, disc.airFlipAccel * 0.6 * h)
		local flipAlign = assistOf(ctx).airFlipAlign
		if flipAlign > 0 then
			local nearest = math.floor(s.flip / (2 * PI) + 0.5) * 2 * PI
			local before = s.flip
			s.flip = approach(s.flip, nearest, flipAlign * h)
			s.airFlip += s.flip - before
		end
	end
	s.flip += s.flipRate * h
	s.airFlip += s.flipRate * h
	if math.abs(s.flipRate) > 0.5 then
		s.bank = 0 -- pas de roulis pendant un salto (lecture nette du salto par le serveur)
	end
	if hd then
		local r = hd:Cross(ctx.up)
		s.vel = s.vel + r * (inp.steer * disc.airControlAccel * h)
	end
	s.edge = approach(s.edge, 0, disc.edgeRate * h)
	s.skid = approach(s.skid, 0, disc.skidReturnRate * h)
	s.bank = approach(s.bank, 0, 3 * h)
	-- Saut relâché juste APRÈS un envol naturel : l'envol est anticipé (liftLookahead, 0,12 s avant la lèvre), le joueur qui relâche
	-- pile sur la lèvre était déjà « en l'air » et perdait son saut. Une seule fois par envol, jamais après un saut ou un rail.
	if not inp.jump and s.lateJump and s.jumpCharge > 0 and s.airTime <= ctx.cfg.world.lateJumpTime then
		local imp = lerp(disc.jumpMin, disc.jumpMax, s.jumpCharge) * (s.jumpSnow or 1)
		s.vel = s.vel + (s.normal or ctx.up) * imp
		s.lateJump = false
		table.insert(events, { type = "jump", impulse = imp })
	end
	s.pos = s.pos + s.vel * h
	s.airTime += h
	if not inp.jump then
		s.jumpHeldPrev = false
		s.jumpCharge = 0
	end
end

local function groundStep(ctx: any, s: any, inp: Input, g: GroundSample, n: Vec, height: number, sample: (Vec) -> GroundSample?, h: number, events: { Event })
	local cfg = ctx.cfg
	local w = cfg.world
	local disc = discOf(ctx)
	local snow = snowOf(ctx, g.snow)
	local V = ctx.V
	local G = w.gravity

	-- Plaquage sur le sol et compression (bosses, ruptures de pente)
	s.pos = s.pos - n * height
	local vn = s.vel:Dot(n)
	local impact = 0
	if vn < 0 then
		impact = -vn
	end
	s.vel = s.vel - n * vn
	s.normal = n
	s.snow = g.snow or s.snow
	s.lastImpact = impact
	if impact > disc.absorbImpact then
		local tol = disc.maxLandImpact * snow.landSoftness * toleranceMult(ctx, s)
		if impact > tol then
			crash(ctx, s, "compression", events)
			return
		end
		s.stability -= impactStabilityLoss(ctx, disc, impact, tol)
	end

	local speed = s.vel.Magnitude
	local steer = inp.steer

	-- Frein : dérapage (hockey / dérapage latéral planche) ou chasse-neige (ski lent)
	local braking = inp.brake > 0.05
	local wantSkid = braking and speed > disc.skidMinSpeed and speed > 1
	if wantSkid and math.abs(s.skid) < 0.05 then
		if math.abs(steer) > 0.15 then
			s.skidSide = sign(steer)
		elseif disc.stanceSide then
			s.skidSide = -disc.stanceSide -- planche : dérapage côté talons par défaut
		end
	end
	local skidTarget = if wantSkid then s.skidSide * disc.skidMaxAngle * inp.brake else 0
	local skidRate = if wantSkid then disc.skidRate else disc.skidReturnRate
	s.skid = approach(s.skid, skidTarget, skidRate * h)
	local skidFactor = if disc.skidMaxAngle > 0 then clamp(math.abs(s.skid) / disc.skidMaxAngle, 0, 1) else 0
	local plowing = braking and not wantSkid and disc.plowDecel > 0
	s.plowing = plowing
	s.skidding = skidFactor > 0.25

	-- Carre : suit le stick (ou le côté du dérapage)
	local edgeTarget = steer
	if skidFactor > 0.05 then
		edgeTarget = s.skidSide * math.max(math.abs(steer), inp.brake)
	end
	local switching = sign(edgeTarget) ~= sign(s.edge) and math.abs(edgeTarget) > 0.2 and math.abs(s.edge) > 0.02
	s.edge = approach(s.edge, edgeTarget, disc.edgeRate * h)
	local edgeAbs = math.abs(s.edge)
	local carving = edgeAbs >= disc.carveThreshold and speed >= disc.carveMinSpeed and skidFactor < 0.1
	s.carving = carving

	-- Lacet : pivot borné par l'accélération latérale (rayon mini ∝ v²)
	local turnMult = 1
	if disc.stanceSide and math.abs(steer) > 0.01 then
		turnMult = if steer * disc.stanceSide > 0 then disc.toeTurnMult else disc.heelTurnMult
	end
	local latA = disc.maxLatAccel * snow.turn * lerp(1, disc.tuckTurnMult, inp.tuck)
	if carving then
		latA *= disc.carveLatAccelBonus
	end
	local ap = assistOf(ctx)
	-- assistance : pivot moins vif (une sur-correction fait moins tourner), jamais plus vif
	local yawMax = math.min(disc.maxYawRate * snow.turn, latA / math.max(speed, w.turnSpeedFloor)) * ap.turnRateMult
	if plowing then
		yawMax *= disc.plowTurnMult
	end
	local edgeTurn = lerp(disc.flatTurn, 1, edgeAbs)
	local yawRate = -steer * yawMax * turnMult * edgeTurn
	-- en dérapage-frein, le virage tenu ne relance pas la courbe (sinon frein + virage = carving sans fin dans la pente)
	yawRate *= 1 - (disc.skidSteerCut or 0) * skidFactor * inp.brake
	s.yaw = wrapAngle(s.yaw + yawRate * h)
	s.yawRate = yawRate
	if skidFactor > 0.05 and speed > 1 then
		local hv = V.new(s.vel.X, 0, s.vel.Z)
		local hd = safeUnit(hv, nil)
		if hd then
			s.yaw = approachAngle(s.yaw, Physics.yawOf(hd), disc.skidAlignRate * skidFactor * h)
		end
	end

	-- Repère de l'équipement sur le plan du sol
	local travel = safeUnit(project(Physics.yawVector(V, s.yaw), n), nil)
	if not travel then
		travel = safeUnit(project(V.new(0, 0, -1), n), V.new(0, 0, -1))
	end
	local eqFwd = safeUnit(project(Physics.yawVector(V, s.yaw + s.skid), n), travel) :: Vec
	local right = eqFwd:Cross(n)

	local gT = project(V.new(0, -G, 0), n)
	local vL = s.vel:Dot(eqFwd) + gT:Dot(eqFwd) * h
	local vT = s.vel:Dot(right) + gT:Dot(right) * h

	-- Poussée (bâtons / pied libre), seulement à basse vitesse et pas en dérapage
	if inp.tuck > 0 and skidFactor < 0.3 and math.abs(vL) < disc.pushMaxSpeed then
		vL += disc.pushAccel * inp.tuck * (1 - math.abs(vL) / disc.pushMaxSpeed) * h
	end

	-- Adhérence latérale et rendement (carving vs dérapage)
	local grip = lerp(disc.gripFlat, disc.gripEdge, edgeAbs) * snow.grip
	if switching then
		grip *= 1 - disc.edgeSwitchPenalty
	end
	grip *= 1 - cfg.stability.gripPenalty * (1 - clamp(s.stability, 0, 1))
	-- équité : l'aide réduit le pivot (turnRateMult), donc à virage égal l'assisté engage plus de carre ; le rendement
	-- est calculé sur la carre ramenée au même virage, pour qu'une aide ne conserve jamais plus de vitesse en courbe
	local eff = lerp(disc.flatEff, disc.carveEff * snow.carveEff, edgeAbs * math.min(1, ap.turnRateMult))
	eff += ap.carveHelp
	eff = clamp(lerp(eff, disc.skidEff, skidFactor), 0, 0.995)
	local vT0 = vT
	local vTgrip = vT * math.exp(-grip * h)
	local coulomb = disc.skidDecel * snow.brakeGrip * (0.4 + 0.6 * inp.brake) * h
	local vTskid = sign(vT) * math.max(0, math.abs(vT) - coulomb)
	-- skidFullAt : part de dérapage à partir de laquelle les carres ont entièrement décroché (glissement pur). Sans ce
	-- seuil, le frein partiel gardait une part d'accroche exponentielle et freinait plus que le frein à fond.
	vT = lerp(vTgrip, vTskid, math.min(1, skidFactor / (disc.skidFullAt or 1)))
	if math.abs(vT) > math.abs(vT0) then
		vT = vT0
	end
	local lost2 = vT0 * vT0 - vT * vT
	if lost2 > 0 and eff > 0 then
		vL = sign(vL) * math.sqrt(vL * vL + eff * lost2)
	end

	-- Résistances longitudinales (réduisent |vL| sans jamais l'inverser)
	local N = G * n.Y
	local decel = snow.friction * disc.frictionMult * N
	if snow.sink > 0 then
		decel += snow.sink * disc.sinkMult * (0.3 + 0.7 * clamp(1 - speed / snow.planeSpeed, 0, 1))
	end
	if plowing then
		decel += disc.plowDecel * inp.brake * snow.brakeGrip
	end
	-- dérapage : les carres en travers freinent aussi la composante de vitesse restée dans l'axe de l'équipement
	-- (sans cela, frein à fond = traversée qui accélère dans les pentes raides, moins efficace que le frein partiel)
	if skidFactor > 0 and disc.skidLongDecel then
		decel += disc.skidLongDecel * skidFactor * inp.brake * snow.brakeGrip
	end
	local refB = cfg.bumps.refSpeed
	if snow.bump > 0 then
		decel += cfg.bumps.speedDrag * snow.bump * (speed / refB)
	end
	-- aspiration : traînée réduite (bornée), jamais de poussée ; le plafond de vitesse reste le même
	local draftK = 1 - (inp.draft or 0) * cfg.draft.maxDragReduction
	local drag = disc.dragK * lerp(1, disc.tuckDrag, inp.tuck) * speed * speed * draftK
	decel += drag
	local mag = math.max(0, math.abs(vL) - decel * h)
	vL = sign(vL) * mag

	-- Marche / pas de canard : évite tout blocage sur le plat ou en légère montée (vitesse plafonnée)
	if inp.tuck > 0 and skidFactor < 0.3 and n.Y >= math.cos(math.rad(disc.walkMaxSlope)) then
		local walkTarget = disc.walkSpeed * inp.tuck
		if vL < walkTarget then
			vL = math.min(walkTarget, vL + disc.walkAccel * h + decel * h)
		end
	end

	s.vel = eqFwd * vL + right * vT
	speed = s.vel.Magnitude

	-- Arrêt tenu : frein franc à basse vitesse = carres en travers. Décélération de Coulomb sur TOUTE la vitesse
	-- (longitudinale et latérale) : le skieur s'immobilise et tient dans la pente au lieu de glisser de côté sans fin
	-- (l'adhérence latérale exponentielle seule ne donne aucune tenue statique). Tient tant que la pente tire moins
	-- que brakeHoldDecel × brakeGrip de la neige ; clés absentes = pas d'arrêt tenu (comportement d'origine).
	local holdSpeed = disc.brakeHoldSpeed
	if holdSpeed and inp.brake > 0.5 and speed < holdSpeed then
		local dec = (disc.brakeHoldDecel or 0) * snow.brakeGrip * clamp((inp.brake - 0.5) * 4, 0, 1) * h
		if speed <= dec then
			s.vel = ctx.zero
			speed = 0
		elseif dec > 0 then
			s.vel = s.vel * (1 - dec / speed)
			speed -= dec
		end
	end

	-- Arrêt net à très basse vitesse sur faible pente (pas de micro-dérive)
	if speed < w.restSpeed and inp.tuck <= 0 and gT.Magnitude < snow.friction * N * 1.5 then
		s.vel = ctx.zero
		speed = 0
	end

	-- Stabilité : glace en carre à haute vitesse, bosses, récupération
	local refS = cfg.stability.refSpeed
	local sr = (speed / refS) ^ 2
	local stressEdge = math.max(edgeAbs, skidFactor)
	local lossRate = snow.stabilityLoss * sr * (if snow.bump > 0 then 1 else 0.4 + 0.6 * stressEdge)
	local recover = disc.stabilityRecover * ap.stabilityRecoverMult
	s.stability = clamp(s.stability + (recover - lossRate) * h, -1, 1)

	-- Bosses procédurales (visuel / caméra)
	if snow.bump > 0 then
		s.bumpPhase = (s.bumpPhase + speed * h / cfg.bumps.wavelength * 2 * PI) % (2 * PI)
		s.bumpOffset = math.sin(s.bumpPhase) * cfg.bumps.visualAmplitude * snow.bump * math.min(1, speed / refB)
	else
		s.bumpOffset = approach(s.bumpOffset, 0, 2 * h)
	end

	-- Inclinaison physique : vers l'intérieur du virage, ou côté dérapage
	local bank = math.atan2(speed * -yawRate, G)
	if skidFactor > 0.05 then
		bank = s.skidSide * skidFactor * 0.6
	end
	s.bank = bank

	-- Saut (ollie) : charge au maintien, impulsion au relâchement
	local jumped = false
	if inp.jump then
		if not s.jumpHeldPrev or s.jumpCharge > 0 then
			s.jumpCharge = math.min(1, s.jumpCharge + h / disc.jumpChargeTime)
			s.jumpSnow = snow.jump
		end
		s.jumpHeldPrev = true
	elseif s.jumpHeldPrev then
		s.jumpHeldPrev = false
		if s.jumpCharge > 0 then
			local imp = lerp(disc.jumpMin, disc.jumpMax, s.jumpCharge) * snow.jump
			s.vel = s.vel + n * imp
			s.jumpCharge = 0
			jumped = true
			table.insert(events, { type = "jump", impulse = imp })
		end
	end

	s.pos = s.pos + s.vel * h
	s.distance += speed * h

	if s.stability <= 0 then
		crash(ctx, s, "equilibre", events)
		return
	end
	if jumped then
		takeoff(s, events)
		return
	end

	-- Décollage naturel : la trajectoire balistique passe au-dessus du sol devant (crête, tremplin)
	if speed > 8 then
		local tau = w.liftLookahead
		local ahead = s.pos + s.vel * tau + V.new(0, -0.5 * G * tau * tau, 0)
		local ga, na, ha = readGround(ctx, sample, ahead)
		if ga == nil and na == nil then
			-- rien sous le point d'anticipation : vide, ou point déjà DANS une pente montante (le rayon part de
			-- l'intérieur). On relance de plus haut : un sol au-dessus du point = relief montant, pas de décollage.
			local raise = w.probeDown + w.probeUp
			local gUp = sample(ahead + ctx.up * raise)
			-- seul un relief montant atteignable compte (pas un pont, une banderole ou un câble au-dessus)
			local maxRise = speed * tau * w.liftRiseSlope + w.liftClearance
			if gUp and finiteV(gUp.position) then
				local rise = gUp.position.Y - ahead.Y
				if rise > 0 and rise <= maxRise then
					ga, na, ha = gUp, nil, -1
				end
			end
		end
		-- (ga nil et na non nil = mur devant : ce n'est pas du vide, pas de décollage ; la collision s'en charge)
		if (ga == nil and na == nil) or (ga ~= nil and ha > w.liftClearance) then
			-- confirmer à mi-horizon pour ne pas décoller sur un trou de rayon isolé
			local mid = s.pos + s.vel * (tau * 0.5) + V.new(0, -0.125 * G * tau * tau, 0)
			local gm, nm, hm = readGround(ctx, sample, mid)
			if (gm == nil and nm == nil) or (gm ~= nil and hm > w.liftClearance * 0.5) then
				takeoff(s, events, true)
			end
		end
	end
end

local function substep(ctx: any, s: any, inp: Input, sample: (Vec) -> GroundSample?, h: number, events: { Event })
	local w = ctx.cfg.world
	s.time += h
	s.grace = math.max(0, s.grace - h)
	local g, n, height = readGround(ctx, sample, s.pos)
	if g == nil and n ~= nil and height < 0 then
		-- dans un mur (pente impraticable) : collision et sortie de la paroi (aussi pendant une chute)
		Physics.collide(ctx, s, n, events)
		s.pos = s.pos - n * height
		-- relire le sol à la position corrigée (sinon le skieur passerait « en l'air » contre la paroi)
		g, n, height = readGround(ctx, sample, s.pos)
		if g == nil and s.grounded then
			-- pied de paroi : le sol est sous les skis, juste avant le mur
			g, n, height = readGround(ctx, sample, s.pos + (n or ctx.up) * 0.05)
		end
	end
	if s.crashed then
		crashStep(ctx, s, inp, sample, h, events)
	elseif s.grounded then
		if g and n and height <= w.snapDistance and s.vel:Dot(n) < w.liftOffSpeed then
			groundStep(ctx, s, inp, g, n, height, sample, h, events)
		else
			takeoff(s, events, true)
			airStep(ctx, s, inp, h, events)
		end
	else
		local justLeft = s.airTime < w.minAirTime and height > -w.minAirPenetration
		if g and n and height <= 0.05 and (s.vel:Dot(n) <= 0 or height < 0) and not justLeft then
			land(ctx, s, g, n, height, events)
			if not s.crashed then
				-- le reste du sous-pas se fait au sol
				local g2, n2, h2 = readGround(ctx, sample, s.pos)
				if g2 and n2 then
					groundStep(ctx, s, inp, g2, n2, h2, sample, h, events)
				end
			end
		else
			airStep(ctx, s, inp, h, events)
		end
	end
	-- plafond de vitesse
	local cap = speedCap(ctx)
	local sp = s.vel.Magnitude
	if sp > cap then
		-- marge de 4e-7 : l'arrondi simple précision du vecteur ne doit jamais laisser la vitesse AU-DESSUS du plafond
		s.vel = s.vel * (cap / sp * (1 - 4e-7))
	end
	s.speed = math.min(sp, cap)
	s.tuck = inp.tuck
	-- arrêt neige : freinage en dérapage / chasse-neige depuis une bonne vitesse jusqu'à l'arrêt -> gerbe (événement)
	local sc = ctx.cfg.snowStop
	if s.grounded and not s.crashed and (s.skidding or s.plowing) then
		s.stopPeak = math.max(s.stopPeak or 0, s.speed)
		s.stopTime = (s.stopTime or 0) + h
		if s.speed <= sc.endSpeed and s.stopPeak >= sc.minPeak and s.stopTime <= sc.maxTime then
			table.insert(events, { type = "snow_stop", peak = s.stopPeak })
			s.stopPeak, s.stopTime = 0, 0
		end
	elseif s.speed > sc.endSpeed then
		s.stopPeak, s.stopTime = 0, 0
	end
end

-- Rails et boîtes à proximité (GlisseGrind) : liste de rails et module, injectés par l'appelant (client, tests).
function Physics.setRails(ctx: any, rails: { any }?, GrindMod: any)
	ctx.rails = rails
	ctx.Grind = GrindMod
end

-- Pas de grind : le skieur suit la ligne du rail ; sortie en bout, au saut ou par perte d'équilibre.
local function grindSubstep(ctx: any, s: any, inp: Input, h: number, events: { Event })
	local G = ctx.Grind
	local g = s.grind
	local ev = G.step(ctx.cfg, g, inp, h, math.sin(s.time * 7.3 + g.rail.length), speedCap(ctx))
	s.time += h
	local pos, vel = G.pose(g)
	s.pos = pos
	s.vel = vel
	s.speed = vel.Magnitude
	s.yaw = Physics.yawOf(g.rail.dir * g.dir)
	s.normal = g.rail.up
	s.bank = g.balance * 0.5
	if ev then
		local gc = ctx.cfg.grind
		s.grind = nil
		s.grinding = false
		if ev.reason == "jump" then
			s.vel = s.vel + g.rail.up * gc.exitJump
			s.jumpHeldPrev = true
			s.jumpCharge = 0
		elseif ev.reason == "balance" then
			-- déséquilibre : on bascule du côté penché (pas de chute, simple sortie)
			local side = g.rail.dir:Cross(g.rail.up) * (if g.balance > 0 then 1 else -1)
			s.vel = s.vel + side * gc.exitSidePush
		end
		s.pos = s.pos + g.rail.up * 0.2
		-- pas de reprise immédiate du même rail (sinon la perte d'équilibre ou le bout ramènent dessus aussitôt)
		s.grindBlock = { id = g.rail.id, untilT = s.time + ctx.cfg.grind.reentryBlock }
		takeoff(s, events, ev.reason == "end") -- bout du rail : une charge encore tenue peut partir (lateJumpTime)
		table.insert(events, { type = "grind_end", duration = g.time, kind = g.rail.kind, reason = ev.reason, railId = g.rail.id })
	end
end

-- Entrée sur un rail proche (en l'air ou au sol, jamais en chute).
local function tryGrind(ctx: any, s: any, events: { Event })
	local G = ctx.Grind
	if s.crashed or s.grind or not ctx.rails or not G then
		return
	end
	-- rail le plus proche (latéralement) parmi ceux qui acceptent l'entrée
	local best, bestDir, bestLat = nil, nil, math.huge
	local block = s.grindBlock
	for _, rail in ctx.rails do
		if not (block and block.id == rail.id and s.time < block.untilT) then
			local dir = G.canEnter(ctx.cfg, rail, s.pos, s.vel)
			if dir then
				local _, lat = G.project(rail, s.pos)
				if lat < bestLat then
					best, bestDir, bestLat = rail, dir, lat
				end
			end
		end
	end
	if not best then
		return
	end
	local rail = best
	if not s.grounded then
		-- réception sur le rail jugée comme une réception : salto non fini ou corps en travers = chute
		local disc = discOf(ctx)
		local tol = toleranceMult(ctx, s)
		local fwd = Physics.yawVector(ctx.V, s.yaw)
		local axis = rail.dir * bestDir
		local mis = math.acos(clamp(fwd:Dot(axis) / math.max(1e-6, fwd.Magnitude * axis.Magnitude), -1, 1))
		if disc.allowSwitchLanding and mis > PI / 2 then
			mis = PI - mis
		end
		local flipTol = (disc.maxLandFlip or math.rad(40)) * tol
		local flipMis = math.abs(wrapAngle(s.flip or 0))
		if flipMis > flipTol or mis > disc.maxLandYaw * tol then
			crash(ctx, s, if flipMis > flipTol then "reception_salto" else "reception_travers", events)
			return
		end
		-- la figure faite avant le rail est notée comme une réception (même règle que le serveur)
		table.insert(events, {
			type = "land",
			airTime = s.airTime,
			airYaw = s.airYaw,
			airFlip = s.airFlip,
			impact = 0,
			misalign = mis,
			switch = false,
			misalignIgnored = false,
			quality = 1 - mis / (disc.maxLandYaw * tol),
			alignQuality = math.max(0, 1 - mis / disc.maxLandYaw),
			onRail = true,
		})
	end
	s.grind = G.newState(ctx.cfg, rail, bestDir, s.pos, s.vel)
	s.grind.jumpHeld = s.jumpHeldPrev or false
	s.grind.charged = s.grind.jumpHeld and s.jumpCharge > 0
	s.grinding = true
	s.grounded = true
	s.airTime = 0
	s.flip, s.flipRate, s.airFlip = 0, 0, 0
	table.insert(events, { type = "grind_start", kind = rail.kind, railId = rail.id })
end

-- Avance la simulation de dt secondes. Retourne la liste d'événements (takeoff, land, jump, crash, getup, collide,
-- nan_recovered). dt variable accepté : tronqué à world.maxFrameDt puis découpé en sous-pas égaux.
function Physics.step(ctx: any, s: any, input: Input?, sample: (Vec) -> GroundSample?, dt: number): { Event }
	local events: { Event } = {}
	if type(dt) ~= "number" or not finite(dt) or dt <= 0 then
		return events
	end
	local w = ctx.cfg.world
	dt = math.min(dt, w.maxFrameDt)
	local count = math.max(1, math.ceil(dt / w.maxSubstep - 1e-9))
	local h = dt / count
	local inp = sanitizeInput(input)
	local backup = snapshot(s)
	local ok = pcall(function()
		for _ = 1, count do
			if s.grind then
				grindSubstep(ctx, s, inp, h, events)
			else
				substep(ctx, s, inp, sample, h, events)
				tryGrind(ctx, s, events)
			end
		end
	end)
	if not ok or not stateValid(s) then
		restore(s, backup)
		-- la sauvegarde elle-même peut porter un salto corrompu : remis à zéro (pas de gel répété)
		if not (finite(s.flip or 0) and finite(s.flipRate or 0) and finite(s.airFlip or 0)) then
			s.flip, s.flipRate, s.airFlip = 0, 0, 0
		end
		s.vel = ctx.zero
		s.bank = 0
		table.insert(events, { type = "nan_recovered" })
	end
	return events
end

-- Repère visuel de l'équipement : avant (avec dérapage), haut (normale inclinée de l'angle de virage), droite.
function Physics.frame(ctx: any, s: any): (Vec, Vec, Vec)
	local V = ctx.V
	local n = if s.grounded then s.normal else ctx.up
	local fwd = safeUnit(project(Physics.yawVector(V, s.yaw + s.skid), n), Physics.yawVector(V, s.yaw)) :: Vec
	local right = fwd:Cross(n)
	local b = clamp(s.bank, -1.2, 1.2)
	local up = n * math.cos(b) + right * math.sin(b)
	right = fwd:Cross(up)
	return fwd, up, right
end

return Physics
