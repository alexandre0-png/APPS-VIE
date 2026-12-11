--!strict
-- PetAnimMotion : courbes PURES (aucune dependance Roblox) des etats hors combat de PetAnim : variantes d'Idle, Defend, deplacements (Run, Fly, Swim, Jump, Land)
-- et transition Faint -> Idle (Getup). Meme contrat que PetAnimCurves : (famille, etat, variante, role, t, x, z, phase, idx) -> px,py,pz,rx,ry,rz ; devant = -Z ; rx > 0 = tete vers le bas.
-- Etats ONE-SHOT (IdleBreath, IdleLook, IdleTic, Defend, Jump, Land) : duree D bornee [0,3 ; 2,4] ; pose nulle pour t <= 0 et t >= D.
-- Etats EN BOUCLE (Run, Fly, Swim) : periode T dans [0,3 ; 1,6] ; fondu d'entree (FADE_IN) depuis la pose nulle ; fondu de sortie (FADE_OUT) quand `stop` (date de l'arret) est donne :
--   pose nulle pour t <= 0 et pour t >= stop + FADE_OUT.
-- Getup (relevement apres Faint) : demarre sur la pose finale de Faint (continuite, t <= 0 compris) et revient progressivement a zero ; nul pour t >= D.
-- Dependance injectee : Motion.bind(PetAnimCurves) (donne la pose finale de Faint a Getup) ; sans bind, Getup renvoie des zeros.
local M = {}

M.FAMILIES = { "quad", "bird", "serpent", "squid", "bug", "shell", "swim", "frog", "biped", "arachn" }
M.STATES = { "IdleBreath", "IdleLook", "IdleTic", "Defend", "Run", "Fly", "Swim", "Jump", "Land", "Getup" }
M.LOOPS = { Run = true, Fly = true, Swim = true } :: { [string]: boolean }
M.MIN_DURATION = 0.3
M.MAX_DURATION = 2.4
M.MIN_PERIOD = 0.3
M.MAX_PERIOD = 1.6
M.FADE_IN = 0.2
M.FADE_OUT = 0.25

local pi, sin, max, min, abs = math.pi, math.sin, math.max, math.min, math.abs
local function clamp01(x: number): number
	return max(0, min(1, x))
end
local function smooth(x: number): number
	local u = clamp01(x)
	return u * u * (3 - 2 * u)
end
local function bell(k: number): number -- 0 -> 1 -> 0
	local s = sin(pi * clamp01(k))
	return s * s
end
local function plateau(k: number): number -- monte en [0,.25], tient, redescend en [.75,1] ; 0 hors ]0,1[
	if k <= 0 or k >= 1 then
		return 0
	end
	return smooth(k / 0.25) * (1 - smooth((k - 0.75) / 0.25))
end
local function osc(k: number, n: number): number
	return sin(2 * pi * n * k) * bell(k)
end
local function side(x: number): number
	if x >= 0 then
		return 1
	end
	return -1
end

type P = { [string]: number }
local Curves: any = nil
-- Injecte PetAnimCurves (pur) : requis pour Getup.
function M.bind(curves: any)
	Curves = curves
end

-- ---------------------------------------------------------------- parametres
-- Deplacements en boucle : T* = periode (s) ; leg = amplitude pattes ; flap = battement d'ailes ; und = ondulation queue/segments ; rise = hauteur de vol ; bob = rebond ; lean = inclinaison avant.
local MOVE: { [string]: P } = {
	quad = { TRun = 0.5, TFly = 0.7, TSwim = 0.9, leg = 0.7, flap = 0.5, und = 0.25, rise = 0.25, bob = 0.05, lean = 0.08 },
	bird = { TRun = 0.4, TFly = 0.45, TSwim = 0.9, leg = 0.5, flap = 1.0, und = 0.2, rise = 0.35, bob = 0.06, lean = 0.1 },
	serpent = { TRun = 0.6, TFly = 0.8, TSwim = 0.8, leg = 0.3, flap = 0.6, und = 0.55, rise = 0.3, bob = 0.03, lean = 0.05 },
	squid = { TRun = 0.7, TFly = 0.9, TSwim = 0.8, leg = 0.3, flap = 0.3, und = 0.45, rise = 0.2, bob = 0.04, lean = 0.08 },
	bug = { TRun = 0.35, TFly = 0.3, TSwim = 0.7, leg = 0.6, flap = 1.0, und = 0.2, rise = 0.3, bob = 0.04, lean = 0.1 },
	shell = { TRun = 1.0, TFly = 1.2, TSwim = 1.1, leg = 0.3, flap = 0.3, und = 0.15, rise = 0.15, bob = 0.02, lean = 0.03 },
	swim = { TRun = 0.6, TFly = 0.9, TSwim = 0.7, leg = 0.4, flap = 0.5, und = 0.5, rise = 0.2, bob = 0.03, lean = 0.06 },
	frog = { TRun = 0.6, TFly = 1.0, TSwim = 0.8, leg = 0.8, flap = 0.3, und = 0.2, rise = 0.15, bob = 0.07, lean = 0.1 },
	biped = { TRun = 0.55, TFly = 0.9, TSwim = 1.0, leg = 0.8, flap = 0.4, und = 0.2, rise = 0.2, bob = 0.05, lean = 0.1 },
	arachn = { TRun = 0.35, TFly = 0.8, TSwim = 0.7, leg = 0.7, flap = 0.3, und = 0.3, rise = 0.15, bob = 0.03, lean = 0.05 },
}
-- Jump : D, H = hauteur, R = avance, c = accroupissement, flap = battement d'ailes en l'air.
local JUMP: { [string]: P } = {
	quad = { D = 0.7, H = 0.3, R = 0.3, c = 0.08, flap = 0.3 },
	bird = { D = 0.7, H = 0.35, R = 0.15, c = 0.04, flap = 0.9 },
	serpent = { D = 0.8, H = 0.15, R = 0.4, c = 0.05, flap = 0.3 },
	squid = { D = 0.8, H = 0.2, R = 0.2, c = 0.06, flap = 0.2 },
	bug = { D = 0.6, H = 0.25, R = 0.2, c = 0.03, flap = 1.0 },
	shell = { D = 0.8, H = 0.08, R = 0.1, c = 0.04, flap = 0.1 },
	swim = { D = 0.8, H = 0.25, R = 0.2, c = 0.05, flap = 0.5 },
	frog = { D = 0.8, H = 0.5, R = 0.4, c = 0.1, flap = 0.1 },
	biped = { D = 0.75, H = 0.3, R = 0.25, c = 0.08, flap = 0.3 },
	arachn = { D = 0.6, H = 0.2, R = 0.3, c = 0.05, flap = 0.1 },
}
-- Land : D, dip = ecrasement, flap = froissement d'ailes. Variante "flutter" : ailes plus larges et rebond (oiseaux, insectes).
local LAND: { [string]: P } = {
	quad = { D = 0.4, dip = 0.06, flap = 0.1 },
	bird = { D = 0.5, dip = 0.04, flap = 0.8 },
	serpent = { D = 0.5, dip = 0.04, flap = 0.2 },
	squid = { D = 0.5, dip = 0.06, flap = 0.1 },
	bug = { D = 0.4, dip = 0.03, flap = 0.8 },
	shell = { D = 0.5, dip = 0.03, flap = 0.1 },
	swim = { D = 0.5, dip = 0.05, flap = 0.2 },
	frog = { D = 0.5, dip = 0.09, flap = 0.1 },
	biped = { D = 0.5, dip = 0.08, flap = 0.1 },
	arachn = { D = 0.4, dip = 0.04, flap = 0.1 },
}
-- Getup : duree du relevement progressif.
local GETUP_D: { [string]: number } = { quad = 1.0, bird = 0.9, serpent = 1.1, squid = 1.0, bug = 0.9, shell = 1.2, swim = 1.1, frog = 1.0, biped = 1.2, arachn = 1.0 }
local BREATH_AMP: { [string]: number } = { quad = 0.02, bird = 0.025, serpent = 0.015, squid = 0.02, bug = 0.012, shell = 0.01, swim = 0.02, frog = 0.03, biped = 0.02, arachn = 0.012 }
-- Defend : guard (accroupi), dodge (esquive laterale), shield (garde avec ailes / bras / tentacules / carapace). depth, slide, fold = amplitudes.
local DEF_SLIDE: { [string]: number } = { quad = 0.3, bird = 0.35, serpent = 0.3, squid = 0.25, bug = 0.4, shell = 0.1, swim = 0.25, frog = 0.35, biped = 0.25, arachn = 0.4 }
local DEF_DEPTH: { [string]: number } = { quad = 0.07, bird = 0.05, serpent = 0.05, squid = 0.06, bug = 0.04, shell = 0.12, swim = 0.05, frog = 0.09, biped = 0.08, arachn = 0.05 }

-- VARIANTS[famille][etat][variante] = parametres ; DEFAULT[famille][etat] = variante par defaut ; PROFILE[famille] = choix naturels de la famille.
local VARIANTS: { [string]: { [string]: { [string]: P } } } = {}
local DEFAULT: { [string]: { [string]: string } } = {}
local PROFILE: { [string]: { move: string, defend: string, tic: string } } = {}
local DEF_DEFAULT = { quad = "guard", bird = "shield", serpent = "dodge", squid = "shield", bug = "dodge", shell = "shield", swim = "dodge", frog = "dodge", biped = "guard", arachn = "dodge" }
local TIC_SET = {
	quad = { "shake", "flick" },
	bird = { "shake", "hop" },
	serpent = { "flick", "peek" },
	squid = { "flick", "stretch" },
	bug = { "shake", "tap" },
	shell = { "peek", "flick" },
	swim = { "flick", "hop" },
	frog = { "hop", "peek" },
	biped = { "stretch", "shake" },
	arachn = { "tap", "flick" },
}
local TIC_D = { shake = 0.8, flick = 0.6, hop = 0.6, stretch = 1.0, tap = 0.8, peek = 1.0 }
local MOVE_NATURAL = { quad = "Run", bird = "Fly", serpent = "Swim", squid = "Swim", bug = "Fly", shell = "Run", swim = "Swim", frog = "Run", biped = "Run", arachn = "Run" }
for _, fam in M.FAMILIES do
	local tics: { [string]: P } = {}
	for _, kind in TIC_SET[fam] do
		tics[kind] = { D = TIC_D[kind], amp = 1 }
	end
	VARIANTS[fam] = {
		IdleBreath = { breathe = { D = 2.4, amp = BREATH_AMP[fam], n = 2 }, slow = { D = 2.4, amp = BREATH_AMP[fam] * 1.5, n = 1 } },
		IdleLook = { glance = { D = 1.6, turn = 0.45, n = 1 }, scan = { D = 1.6, turn = 0.4, n = 2 } },
		IdleTic = tics,
		Defend = {
			guard = { D = 0.5, depth = DEF_DEPTH[fam] },
			dodge = { D = 0.4, slide = DEF_SLIDE[fam] },
			shield = { D = 0.7, fold = 1.0, depth = DEF_DEPTH[fam] * 0.5 },
		},
		Run = { run = { T = MOVE[fam].TRun } },
		Fly = { fly = { T = MOVE[fam].TFly } },
		Swim = { swim = { T = MOVE[fam].TSwim } },
		Jump = { jump = JUMP[fam] },
		Land = {
			soft = { D = LAND[fam].D, dip = LAND[fam].dip, flap = LAND[fam].flap * 0.5, bounce = 0.3 },
			flutter = { D = LAND[fam].D + 0.1, dip = LAND[fam].dip, flap = LAND[fam].flap, bounce = 0.6 },
		},
		Getup = { getup = { D = GETUP_D[fam] } },
	}
	local landDefault = "soft"
	if LAND[fam].flap >= 0.8 then
		landDefault = "flutter"
	end
	DEFAULT[fam] = {
		IdleBreath = "breathe",
		IdleLook = "glance",
		IdleTic = TIC_SET[fam][1],
		Defend = DEF_DEFAULT[fam],
		Run = "run",
		Fly = "fly",
		Swim = "swim",
		Jump = "jump",
		Land = landDefault,
		Getup = "getup",
	}
	PROFILE[fam] = { move = MOVE_NATURAL[fam], defend = DEF_DEFAULT[fam], tic = TIC_SET[fam][1] }
end
M.VARIANTS = VARIANTS
M.DEFAULT = DEFAULT
M.PROFILE = PROFILE

-- Famille + nom d'espece -> choix naturels { move = "Run" | "Fly" | "Swim", defend, tic } ; les especes volantes de familles non volantes (dragons, wyrm, serpent-foudre) passent a Fly.
function M.profile(family: string, name: string?): { move: string, defend: string, tic: string }?
	local base = PROFILE[family]
	if not base then
		return nil
	end
	local move = base.move
	if name then
		local n = string.lower(name)
		if family == "serpent" and (string.find(n, "dragon", 1, true) or string.find(n, "wyrm", 1, true)) then
			move = "Fly"
		end
	end
	return { move = move, defend = base.defend, tic = base.tic }
end

-- Clips du panel de 50 (PLAN_MISES_A_JOUR.md section 5) couverts par ce module : clip -> "etat/variante" (famille entre parentheses si specifique).
M.PLAN_CLIP = {
	idle_breathe = "IdleBreath/breathe",
	idle_look = "IdleLook/glance",
	idle_blink_hop = "IdleTic/hop (bird, swim, frog)",
	guard_brace = "Defend/guard",
	dodge_sidestep = "Defend/dodge",
	o_wing_shield = "Defend/shield (bird)",
	o_swoop_dodge = "Defend/dodge (bird)",
	o_hover = "Fly (bird)",
	o_land_flutter = "Land/flutter (bird)",
	q_shake_off = "IdleTic/shake (quad)",
	q_tail_wag = "IdleTic/flick (quad)",
	r_slither = "Swim (serpent)",
	a_swim_wave = "Swim (swim, squid)",
	i_skitter = "Run (arachn, bug)",
	m_float_drift = "Fly",
	faint_recovery = "Getup",
} :: { [string]: string }

-- ---------------------------------------------------------------- API de resolution
function M.resolve(family: string, state: string, variant: string?): (string?, P?)
	local fam = VARIANTS[family]
	if not fam or not fam[state] then
		return nil, nil
	end
	local v = variant
	if not v or not fam[state][v] then
		v = DEFAULT[family][state]
	end
	return v, fam[state][v :: string]
end
function M.has(state: string): boolean
	for _, s in M.STATES do
		if s == state then
			return true
		end
	end
	return false
end
function M.isLoop(state: string): boolean
	return M.LOOPS[state] == true
end
-- Duree (s) d'un one-shot ; nil pour une boucle ou un couple inconnu.
function M.duration(family: string, state: string, variant: string?): number?
	if M.LOOPS[state] then
		return nil
	end
	local _, p = M.resolve(family, state, variant)
	if not p then
		return nil
	end
	return p.D
end
-- Periode (s) d'une boucle ; nil pour un one-shot ou un couple inconnu.
function M.period(family: string, state: string, variant: string?): number?
	if not M.LOOPS[state] then
		return nil
	end
	local _, p = M.resolve(family, state, variant)
	if not p then
		return nil
	end
	return p.T
end

-- ---------------------------------------------------------------- boucles
-- Enveloppe d'une boucle : 0 en t <= 0, monte en FADE_IN, redescend en FADE_OUT apres `stop`, 0 a partir de stop + FADE_OUT.
local function loopEnv(t: number, stop: number?): number
	if t <= 0 then
		return 0
	end
	local e = smooth(t / M.FADE_IN)
	if stop then
		if t >= stop + M.FADE_OUT then
			return 0
		end
		e *= 1 - smooth((t - stop) / M.FADE_OUT)
	end
	return e
end

local function runPart(m: P, role: string, w: number, x: number, z: number, ph: number, idx: number): (number, number, number, number, number, number)
	local alt = if x >= 0 then 0 else pi
	local front = if z < 0 then 1 else 0.6
	if role == "body" then
		return 0, m.bob * abs(sin(w)), 0, 0, 0, 0.04 * sin(w)
	elseif role == "head" or role == "neck" then
		return 0, 0, 0, 0.06 * sin(2 * w) + 0.05, 0, 0
	elseif role == "leg" or role == "arm" then
		return 0, 0, 0, m.leg * sin(w + alt) * front, 0, 0
	elseif role == "tail" or role == "seg" then
		local n = if role == "tail" then 3 else min(idx, 8)
		return 0, 0, 0, 0, m.und * sin(w - 0.6 * n), 0
	elseif role == "wing" then
		return 0, 0, 0, 0, 0, side(x) * 0.2 * sin(2 * w)
	elseif role == "ear" then
		return 0, 0, 0, 0.2 * max(0, sin(2 * w + ph)), 0, 0
	elseif role == "tentacle" then
		return 0, 0, 0, 0.35 * sin(w + ph), 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end
local function flyPart(m: P, role: string, w: number, x: number, z: number, ph: number, idx: number): (number, number, number, number, number, number)
	local alt = if x >= 0 then 0 else pi
	if role == "body" then
		return 0, m.bob * sin(w - 1), 0, 0, 0, 0
	elseif role == "head" or role == "neck" then
		return 0, 0, 0, -0.1 + 0.05 * sin(w), 0, 0
	elseif role == "wing" then
		return 0, 0, 0, 0, 0, side(x) * m.flap * sin(w)
	elseif role == "leg" or role == "arm" then
		local front = if z < 0 then 1 else 0.6
		return 0, 0, 0, (-0.45 + 0.1 * sin(w + alt)) * front, 0, 0
	elseif role == "tail" or role == "seg" then
		local n = if role == "tail" then 3 else min(idx, 8)
		return 0, 0, 0, -0.15, m.und * sin(w - 0.5 * n), 0
	elseif role == "ear" then
		return 0, 0, 0, 0.3 * max(0, sin(w + ph)), 0, 0
	elseif role == "tentacle" then
		return 0, 0, 0, -0.2 + 0.4 * sin(w + ph), 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end
local function swimPart(m: P, role: string, w: number, x: number, z: number, ph: number, idx: number): (number, number, number, number, number, number)
	local alt = if x >= 0 then 0 else pi
	if role == "body" then
		return 0, 0, 0, 0, 0.06 * sin(w), 0
	elseif role == "head" or role == "neck" then
		return 0, 0, 0, 0, -0.08 * sin(w - 0.5), 0
	elseif role == "tail" or role == "seg" then
		local n = if role == "tail" then 4 else min(idx, 8)
		return 0, 0, 0, 0, m.und * (0.5 + 0.1 * n) * sin(w - 0.7 * n), 0
	elseif role == "leg" or role == "arm" then
		local front = if z < 0 then 1 else 0.6
		return 0, 0, 0, 0.5 * sin(w + alt) * front, 0, 0
	elseif role == "wing" then
		return 0, 0, 0, 0, 0, side(x) * 0.35 * sin(w)
	elseif role == "tentacle" then
		return 0, 0, 0, 0.5 * sin(w - ph), 0, 0.2 * sin(w + ph)
	end
	return 0, 0, 0, 0, 0, 0
end
local function scale6(e: number, a: number, b: number, c: number, d: number, f: number, g: number): (number, number, number, number, number, number)
	return a * e, b * e, c * e, d * e, f * e, g * e
end

-- ---------------------------------------------------------------- one-shots
local function breathPart(role: string, k: number, p: P, x: number): (number, number, number, number, number, number)
	local s = osc(k, p.n)
	local a = p.amp
	if role == "body" then
		return 0, a * s, 0, 0, 0, 0
	elseif role == "head" or role == "neck" then
		return 0, 0, 0, -2.5 * a * s, 0, 0
	elseif role == "wing" then
		return 0, 0, 0, 0, 0, side(x) * 4 * a * s
	elseif role == "tail" or role == "seg" then
		return 0, 0, 0, 0, 6 * a * s, 0
	elseif role == "ear" then
		return 0, 0, 0, 4 * a * s, 0, 0
	elseif role == "tentacle" then
		return 0, 0, 0, 5 * a * s, 0, 0
	elseif role == "leg" or role == "arm" then
		return 0, 0, 0, 1.5 * a * s, 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end
local function lookPart(role: string, k: number, p: P): (number, number, number, number, number, number)
	local s = osc(k, p.n)
	local b = bell(k)
	if role == "head" or role == "neck" then
		return 0, 0, 0, 0.05 * b, p.turn * s, 0
	elseif role == "body" then
		return 0, 0, 0, 0, 0.25 * p.turn * s, 0
	elseif role == "ear" then
		return 0, 0, 0, 0.2 * b, 0, 0
	elseif role == "tail" or role == "seg" then
		return 0, 0, 0, 0, -0.3 * p.turn * s, 0
	elseif role == "tentacle" then
		return 0, 0, 0, 0, 0.2 * s, 0
	end
	return 0, 0, 0, 0, 0, 0
end
local function ticPart(kind: string, role: string, k: number, x: number, z: number, ph: number): (number, number, number, number, number, number)
	local b, pl = bell(k), plateau(k)
	if kind == "shake" then
		if role == "body" then
			return 0, 0, 0, 0, 0, 0.03 * sin(k * 50) * b
		elseif role == "tail" or role == "seg" then
			return 0, 0, 0, 0, 0.4 * sin(k * 40) * b, 0
		elseif role == "wing" then
			return 0, 0, 0, 0, 0, side(x) * 0.4 * b * (0.6 + 0.4 * sin(k * 45))
		elseif role == "ear" then
			return 0, 0, 0, 0.3 * b, 0, 0
		elseif role == "head" or role == "neck" then
			return 0, 0, 0, 0, 0.12 * sin(k * 45) * b, 0
		end
	elseif kind == "flick" then
		if role == "tail" or role == "seg" then
			return 0, 0, 0, 0, 0.8 * osc(k, 3), 0
		elseif role == "ear" then
			return 0, 0, 0, 0.5 * max(0, sin(2 * pi * 3 * k + ph)) * b, 0, 0
		elseif role == "tentacle" then
			return 0, 0, 0, 0.5 * sin(2 * pi * 2 * k + ph) * b, 0, 0
		elseif role == "wing" then
			return 0, 0, 0, 0, 0, side(x) * 0.2 * osc(k, 3)
		elseif role == "head" or role == "neck" then
			return 0, 0, 0, 0, 0.1 * osc(k, 3), 0
		end
	elseif kind == "hop" then
		if role == "body" then
			return 0, 0.08 * b, 0, 0, 0, 0
		elseif role == "leg" or role == "arm" then
			return 0, 0, 0, -0.3 * b, 0, 0
		elseif role == "ear" then
			return 0, 0, 0, 0.3 * b, 0, 0
		elseif role == "wing" then
			return 0, 0, 0, 0, 0, side(x) * 0.3 * b
		elseif role == "tail" or role == "seg" then
			return 0, 0, 0, -0.2 * b, 0, 0
		end
	elseif kind == "stretch" then
		if role == "arm" then
			return 0, 0, 0, -1.0 * pl, 0, 0
		elseif role == "head" or role == "neck" then
			return 0, 0, 0, -0.35 * pl, 0, 0
		elseif role == "body" then
			return 0, 0, 0, -0.06 * pl, 0, 0
		elseif role == "tentacle" then
			return 0, 0, 0, -0.6 * pl, 0, 0
		elseif role == "wing" then
			return 0, 0, 0, 0, 0, side(x) * 0.5 * pl
		elseif role == "leg" then
			return 0, 0, 0, 0.1 * pl, 0, 0
		end
	elseif kind == "tap" then
		if role == "leg" or role == "arm" then
			local alt = if x >= 0 then 0 else pi
			local front = if z < 0 then 1 else 0.4
			return 0, 0, 0, 0.5 * max(0, sin(2 * pi * 3 * k + alt)) * b * front, 0, 0
		elseif role == "body" then
			return 0, 0, 0, 0, 0, 0.03 * osc(k, 3)
		end
	elseif kind == "peek" then
		if role == "head" or role == "neck" then
			return 0, 0, -0.12 * pl, 0, 0.2 * osc(k, 2), 0
		elseif role == "body" then
			return 0, 0, -0.02 * pl, 0, 0, 0
		end
	end
	return 0, 0, 0, 0, 0, 0
end
local function defendPart(kind: string, role: string, k: number, p: P, x: number, z: number): (number, number, number, number, number, number)
	local pl, b = plateau(k), bell(k)
	if kind == "guard" then
		if role == "body" then
			return 0, -p.depth * pl, 0, 0, 0, 0.012 * sin(k * 60) * pl
		elseif role == "head" or role == "neck" then
			return 0, 0, 0, 0.15 * pl, 0, 0
		elseif role == "leg" or role == "arm" then
			local front = if z < 0 then 1 else 0.6
			return 0, 0, 0, 0.3 * pl * front, 0, 0
		elseif role == "ear" then
			return 0, 0, 0, 0.3 * pl, 0, 0
		elseif role == "tail" or role == "seg" then
			return 0, 0, 0, 0.3 * pl, 0, 0
		elseif role == "wing" then
			return 0, 0, 0, 0, 0, side(x) * 0.2 * pl
		elseif role == "tentacle" then
			return 0, 0, 0, 0.3 * pl, 0, 0
		end
	elseif kind == "dodge" then
		if role == "leg" or role == "arm" then
			return 0, 0, 0, 0.4 * osc(k, 2), 0, 0
		elseif role == "head" or role == "neck" then
			return 0, 0, 0, 0, 0, 0.1 * b
		elseif role == "tail" or role == "seg" then
			return 0, 0, 0, 0, 0.3 * b, 0
		elseif role == "wing" then
			return 0, 0, 0, 0, 0, side(x) * 0.3 * b
		end
	else -- shield
		local f = p.fold * pl
		if role == "wing" then
			return 0, 0, 0, 0, -side(x) * 0.9 * f, side(x) * 0.5 * f
		elseif role == "arm" then
			return 0, 0, 0, -1.2 * f, 0, 0
		elseif role == "tentacle" then
			return 0, 0, 0, -0.8 * f, 0, -side(x) * 0.4 * f
		elseif role == "head" or role == "neck" then
			return 0, 0, 0, 0.3 * f, 0, 0
		elseif role == "leg" then
			return 0, 0, 0, 0.5 * f, 0, 0
		elseif role == "seg" or role == "tail" then
			return 0, 0, 0, 0, 0.5 * f, 0
		elseif role == "body" then
			return 0, -p.depth * pl, 0, 0.05 * f, 0, 0
		elseif role == "ear" then
			return 0, 0, 0, 0.3 * f, 0, 0
		end
	end
	return 0, 0, 0, 0, 0, 0
end
local function jumpPart(role: string, k: number, p: P, x: number, z: number, ph: number): (number, number, number, number, number, number)
	local u = clamp01((k - 0.2) / 0.6)
	local air = sin(pi * u) -- 0 -> 1 -> 0 pendant la phase aerienne, 0 ailleurs
	local cr = bell(k / 0.2) * (if k < 0.2 then 1 else 0)
	if role == "body" then
		return 0, -0.3 * p.c * cr, 0, 0, 0, 0
	elseif role == "head" or role == "neck" then
		return 0, 0, 0, 0.2 * cr - 0.2 * sin(2 * pi * u), 0, 0
	elseif role == "leg" or role == "arm" then
		local front = if z < 0 then 1 else 0.6
		return 0, 0, 0, (0.3 * cr - 0.6 * air) * front, 0, 0
	elseif role == "wing" then
		return 0, 0, 0, 0, 0, side(x) * (p.flap * sin(2 * pi * 2 * u) + 0.2 * air) * air
	elseif role == "tail" or role == "seg" then
		return 0, 0, 0, 0.2 * cr - 0.3 * air, 0.3 * sin(2 * pi * u + ph) * air, 0
	elseif role == "ear" then
		return 0, 0, 0, 0.4 * air, 0, 0
	elseif role == "tentacle" then
		return 0, 0, 0, -0.4 * air, 0, 0.2 * sin(2 * pi * u + ph) * air
	end
	return 0, 0, 0, 0, 0, 0
end
local function landPart(role: string, k: number, p: P, x: number, z: number): (number, number, number, number, number, number)
	local d = sin(2 * pi * k) * (1 - k) -- creux puis rebond, amorti, nul en 0 et 1
	if role == "body" then
		return 0, -p.dip * 0.4 * d, 0, 0, 0, 0
	elseif role == "head" or role == "neck" then
		return 0, 0, 0, 0.15 * d, 0, 0
	elseif role == "leg" or role == "arm" then
		local front = if z < 0 then 1 else 0.6
		return 0, 0, 0, 0.25 * d * front, 0, 0
	elseif role == "wing" then
		return 0, 0, 0, 0, 0, side(x) * p.flap * sin(2 * pi * 2 * k) * (1 - k)
	elseif role == "tail" or role == "seg" then
		return 0, 0, 0, 0.2 * d, 0, 0
	elseif role == "ear" then
		return 0, 0, 0, 0.3 * d, 0, 0
	elseif role == "tentacle" then
		return 0, 0, 0, 0.3 * d, 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end

-- ---------------------------------------------------------------- API
-- Pose locale d'une piece. `stop` : date (s) d'arret demande pour les boucles Run/Fly/Swim (fondu de sortie) ; ignore pour les one-shots.
function M.part(
	family: string,
	state: string,
	variant: string?,
	role: string,
	t: number,
	x: number?,
	z: number?,
	ph: number?,
	idx: number?,
	stop: number?
): (number, number, number, number, number, number)
	local v, p = M.resolve(family, state, variant)
	if not p or not v then
		return 0, 0, 0, 0, 0, 0
	end
	local px, pz, pph, pidx = x or 0, z or 0, ph or 0, idx or 0
	if M.LOOPS[state] then
		local e = loopEnv(t, stop)
		if e <= 0 then
			return 0, 0, 0, 0, 0, 0
		end
		local w = 2 * pi * t / p.T
		local m = MOVE[family]
		if state == "Run" then
			local a, b, c, d, f, g = runPart(m, role, w, px, pz, pph, pidx)
			return scale6(e, a, b, c, d, f, g)
		elseif state == "Fly" then
			local a, b, c, d, f, g = flyPart(m, role, w, px, pz, pph, pidx)
			return scale6(e, a, b, c, d, f, g)
		end
		local a, b, c, d, f, g = swimPart(m, role, w, px, pz, pph, pidx)
		return scale6(e, a, b, c, d, f, g)
	end
	if state == "Getup" then
		if not Curves or t >= p.D then
			return 0, 0, 0, 0, 0, 0
		end
		local k = clamp01(t / p.D)
		local w = 1 - smooth((k - 0.12) / 0.88) -- tient la pose K.O. un instant, puis se releve progressivement
		local fx, fy, fz, frx, fry, frz = Curves.part(family, "Faint", nil, role, 1e9, px, pz, pph, pidx)
		local b = bell(k)
		local wob = 0
		local lift = 0
		if role == "head" or role == "neck" then
			lift = -0.2 * b
		elseif role == "leg" or role == "arm" then
			wob = 0.25 * sin(2 * pi * 2 * k + pph) * b
		end
		return fx * w, fy * w, fz * w, frx * w + lift + wob, fry * w, frz * w
	end
	if t <= 0 or t >= p.D then
		return 0, 0, 0, 0, 0, 0
	end
	local k = t / p.D
	if state == "IdleBreath" then
		return breathPart(role, k, p, px)
	elseif state == "IdleLook" then
		return lookPart(role, k, p)
	elseif state == "IdleTic" then
		return ticPart(v, role, k, px, pz, pph)
	elseif state == "Defend" then
		return defendPart(v, role, k, p, px, pz)
	elseif state == "Jump" then
		return jumpPart(role, k, p, px, pz, pph)
	end
	return landPart(role, k, p, px, pz)
end

-- Mouvement du modele entier (autour du PrimaryPart).
function M.root(family: string, state: string, variant: string?, t: number, stop: number?): (number, number, number, number, number, number)
	local v, p = M.resolve(family, state, variant)
	if not p or not v then
		return 0, 0, 0, 0, 0, 0
	end
	if M.LOOPS[state] then
		local e = loopEnv(t, stop)
		if e <= 0 then
			return 0, 0, 0, 0, 0, 0
		end
		local w = 2 * pi * t / p.T
		local m = MOVE[family]
		if state == "Run" then
			return scale6(e, 0, 0, 0, m.lean, 0, 0.03 * sin(w))
		elseif state == "Fly" then
			return scale6(e, 0, m.rise + 0.03 * sin(w), 0, 0.6 * m.lean, 0, 0.03 * sin(w))
		end
		return scale6(e, 0, 0.1 + 0.03 * sin(2 * w), 0, 0.08 * sin(w), 0, 0.05 * sin(w))
	end
	if state == "Getup" then
		if not Curves or t >= p.D then
			return 0, 0, 0, 0, 0, 0
		end
		local k = clamp01(t / p.D)
		local w = 1 - smooth((k - 0.12) / 0.88)
		local fx, fy, fz, frx, fry, frz = Curves.root(family, "Faint", nil, 1e9)
		local wob = 0.05 * sin(2 * pi * 3 * k) * bell(k)
		return fx * w, fy * w, fz * w, frx * w, fry * w, frz * w + wob
	end
	if t <= 0 or t >= p.D then
		return 0, 0, 0, 0, 0, 0
	end
	local k = t / p.D
	if state == "IdleBreath" then
		return 0, 0.5 * p.amp * osc(k, p.n), 0, 0, 0, 0
	elseif state == "IdleLook" then
		return 0, 0, 0, 0, 0.2 * p.turn * osc(k, p.n), 0
	elseif state == "IdleTic" then
		if v == "shake" then
			return 0, 0, 0, 0, 0.15 * sin(k * 50) * bell(k), 0
		elseif v == "hop" then
			return 0, 0.08 * bell(k), 0, 0, 0, 0
		elseif v == "stretch" then
			return 0, 0, 0, -0.08 * plateau(k), 0, 0
		elseif v == "peek" then
			return 0, 0, -0.02 * plateau(k), 0, 0, 0
		end
		return 0, 0, 0, 0, 0, 0.02 * osc(k, 3)
	elseif state == "Defend" then
		local pl, b = plateau(k), bell(k)
		if v == "guard" then
			return 0, -p.depth * pl, 0, 0.04 * pl, 0, 0.012 * sin(k * 60) * pl
		elseif v == "dodge" then
			return p.slide * b, 0, 0, 0, 0, -0.21 * b -- 0,21 rad = 12 degres
		end
		return 0, -p.depth * pl, 0, 0.05 * pl, 0, 0
	elseif state == "Jump" then
		local u = clamp01((k - 0.2) / 0.6)
		local air = sin(pi * u)
		local cr = bell(k / 0.2) * (if k < 0.2 then 1 else 0)
		local cl = bell((k - 0.8) / 0.2) * (if k > 0.8 then 1 else 0)
		return 0, p.H * air - p.c * cr - 0.6 * p.c * cl, -p.R * air, -0.3 * sin(2 * pi * u), 0, 0
	end
	local d = sin(2 * pi * k) * (1 - k)
	return 0, -p.dip * d, 0, 0.05 * d, 0, 0
end

return M
