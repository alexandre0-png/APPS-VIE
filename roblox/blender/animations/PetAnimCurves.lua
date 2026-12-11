--!strict
-- PetAnimCurves : courbes PURES des animations de combat de PetAnim (aucune dependance Roblox : ni game, ni Instance, ni CFrame).
-- Testable hors Studio (Lune / lupa). Toutes les fonctions renvoient des nombres : px, py, pz (translation, ~ taille du pet = 1),
-- rx, ry, rz (rotation Euler en radians, ordre CFrame.Angles). Devant = -Z.
-- Etats : Attack1 (melee), Attack2 (special), Hurt (degat subi) = one-shot, retour a zero garanti pour t >= duree ; Faint = tombe et TIENT la pose (hold).
-- Familles : quad, bird, serpent, squid, bug, shell, swim, frog, biped, arachn. Roles de pieces : body head neck tail seg wing ear leg arm tentacle.
-- Contrat : pour tout (famille, etat, variante, role) et tout t : t <= 0 ou t >= duree => (0,0,0,0,0,0), sauf Faint apres sa duree (pose finale tenue)
-- et Attack2.shell "spin" dont la rotation Y vaut 2*pi (= identite) a k -> 1 avant d'etre remise a 0.
local C = {}

C.FAMILIES = { "quad", "bird", "serpent", "squid", "bug", "shell", "swim", "frog", "biped", "arachn" }
C.STATES = { "Attack1", "Attack2", "Hurt", "Faint" }
C.MIN_DURATION = 0.4
C.MAX_DURATION = 1.2

-- ---------------------------------------------------------------- outils de courbe
local pi, sin, max, min = math.pi, math.sin, math.max, math.min
local function clamp01(x: number): number
	return max(0, min(1, x))
end
local function smooth(x: number): number -- 0 -> 1, pente nulle aux bouts
	local u = clamp01(x)
	return u * u * (3 - 2 * u)
end
local function easeOut(x: number): number
	local u = clamp01(x)
	return 1 - (1 - u) * (1 - u)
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
-- strike : 0 -> recul de preparation (-1) en [0,wind] -> coup (+1) en [wind,hit] -> retour 0 en [hit,1]
local function strike(k: number, wind: number, hit: number): number
	if k <= 0 or k >= 1 then
		return 0
	end
	if k < wind then
		return -smooth(k / wind)
	end
	if k < hit then
		return -1 + 2 * easeOut((k - wind) / (hit - wind))
	end
	return 1 - smooth((k - hit) / (1 - hit))
end
local function osc(k: number, n: number, ph: number?): number -- n oscillations enveloppees par bell
	return sin(2 * pi * n * k + (ph or 0)) * bell(k)
end
local function impulse(k: number): number -- montee tres rapide puis retour lent, nul en 0 et 1
	if k <= 0 or k >= 1 then
		return 0
	end
	return sin(pi * clamp01(k) ^ 0.35)
end
C._curves = { clamp01 = clamp01, smooth = smooth, easeOut = easeOut, bell = bell, plateau = plateau, strike = strike, osc = osc, impulse = impulse }

-- ---------------------------------------------------------------- parametres par variante (D = duree en s, 0.4..1.2)
-- Correspondance avec les clips de PLAN_MISES_A_JOUR.md section 5 : voir PetAnimMap.PLAN_CLIP.
type P = { [string]: number }
local VARIANTS: { [string]: { [string]: { [string]: P } } } = {
	quad = {
		Attack1 = {
			pounce = { D = 0.7, reach = 0.35, hop = 0.14, hp = 0.3, leg = 0.6, roll = 0, wind = 0.3, hit = 0.5 },
			bite = { D = 0.5, reach = 0.2, hop = 0.02, hp = 0.7, leg = 0.2, roll = 0, wind = 0.25, hit = 0.45 },
			claw = { D = 0.6, reach = 0.12, hop = 0.03, hp = 0.15, leg = 1.1, roll = 0.12, wind = 0.3, hit = 0.5 },
			headbutt = { D = 0.6, reach = 0.25, hop = 0, hp = 0.9, leg = 0.25, roll = 0, wind = 0.35, hit = 0.55 },
			stomp = { D = 1.0, reach = 0.6, hop = 0.03, hp = 0.35, leg = 0.5, roll = 0, wind = 0.45, hit = 0.65 },
		},
		Attack2 = {
			howl = { D = 1.0, headUp = 0.8, shake = 0.03, stomp = 0, n = 0 },
			stomp = { D = 0.9, headUp = 0.1, shake = 0.02, stomp = 0.7, n = 3 },
		},
	},
	bird = {
		Attack1 = {
			peck = { D = 0.6, reach = 0.3, dive = 0.12, hp = 0.8, wing = 0.3 },
			wingslap = { D = 0.6, reach = 0.1, dive = 0, hp = 0.1, wing = 1.0 },
		},
		Attack2 = {
			screech = { D = 0.9, headUp = 0.7, flapN = 3, flapAmp = 0.4, shake = 0.04, hop = 0.03 },
			gust = { D = 1.0, headUp = 0.1, flapN = 3, flapAmp = 0.9, shake = 0, hop = 0.08 },
		},
	},
	serpent = {
		Attack1 = {
			whip = { D = 0.8, reach = 0.1, whip = 1.4, hp = 0.2, wind = 0.25, hit = 0.5 },
			bite = { D = 0.55, reach = 0.35, whip = 0.25, hp = 0.7, wind = 0.3, hit = 0.5 },
		},
		Attack2 = {
			breath = { D = 1.1, headUp = 0.7, wave = 0.2, shake = 0.01 },
			hiss = { D = 0.8, headUp = 0.9, wave = 0.35, shake = 0.04 },
		},
	},
	squid = {
		Attack1 = {
			lash = { D = 0.9, lash = 1.0, lift = 0.5, reach = 0.08, together = 0 },
			slam = { D = 0.8, lash = 1.3, lift = 0.8, reach = 0.1, together = 1 },
		},
		Attack2 = {
			jet = { D = 0.7, recoil = 0.12, reach = 0.5, trail = 0.7, spread = 0, wobble = 0 },
			flare = { D = 1.0, recoil = 0, reach = 0, trail = 0, spread = 0.8, wobble = 0.3 },
		},
	},
	bug = {
		Attack1 = {
			sting = { D = 0.55, reach = 0.25, tailAmp = 1.0, buzz = 0.4, wind = 0.3, hit = 0.5 },
			ram = { D = 0.6, reach = 0.4, tailAmp = 0.2, buzz = 0.3, wind = 0.3, hit = 0.5 },
		},
		Attack2 = {
			buzz = { D = 1.0, rise = 0.1, flutter = 0.8, zig = 0.05 },
		},
	},
	shell = {
		Attack1 = {
			ram = { D = 0.7, reach = 0.2, neck = 0.18, wind = 0.35, hit = 0.55 },
			bite = { D = 0.6, reach = 0.1, neck = 0.25, wind = 0.3, hit = 0.5 },
		},
		Attack2 = {
			spin = { D = 1.0, turns = 1, retract = 0.05 },
			retreat = { D = 0.8, turns = 0, retract = 0.12 },
		},
	},
	swim = {
		Attack1 = {
			bite = { D = 0.6, reach = 0.35, hp = 0.6, sway = 0.25, wind = 0.3, hit = 0.5 },
			slam = { D = 0.7, reach = 0.15, hp = 0.2, sway = 0.7, wind = 0.35, hit = 0.55 },
		},
		Attack2 = {
			jet = { D = 0.8, recoil = 0.15, headUp = 0.4, flick = 0.5, roll = 0 },
			spiral = { D = 1.0, recoil = 0.05, headUp = 0.1, flick = 0.4, roll = 1 },
		},
	},
	frog = {
		Attack1 = {
			tongue = { D = 0.5, reach = 0.12, head = 0.35, crouch = 0.05, wind = 0.3, hit = 0.45 },
			hop = { D = 0.6, reach = 0.3, head = 0.15, crouch = 0.06, wind = 0.3, hit = 0.5 },
		},
		Attack2 = {
			leap = { D = 1.0, reach = 0.5, height = 0.3, crouch = 0.06 },
			croak = { D = 0.9, reach = 0, height = 0.04, crouch = 0.02 },
		},
	},
	biped = {
		Attack1 = {
			punch = { D = 0.6, reach = 0.2, arm = 1.5, hp = 0.2, wind = 0.3, hit = 0.5 },
			charge = { D = 1.0, reach = 0.55, arm = 0.4, hp = 0.6, wind = 0.4, hit = 0.6 },
			stomp = { D = 0.8, reach = 0.08, arm = 0.5, hp = 0.1, wind = 0.35, hit = 0.55 },
		},
		Attack2 = {
			roar = { D = 1.1, headUp = 0.6, spread = 0.7, shake = 0.04, rise = 0.02 },
			stare = { D = 1.2, headUp = 0.15, spread = 0.3, shake = 0, rise = 0.06 },
			drain = { D = 1.2, headUp = 0.1, spread = 0.2, shake = 0.01, rise = 0.07 },
		},
	},
	arachn = {
		Attack1 = {
			pincer = { D = 0.6, reach = 0.15, snaps = 2, tail = 0.2, hp = 0.1, wind = 0.3, hit = 0.5 },
			sting = { D = 0.6, reach = 0.2, snaps = 0, tail = 1.2, hp = 0.1, wind = 0.35, hit = 0.55 },
			fang = { D = 0.5, reach = 0.25, snaps = 0, tail = 0.1, hp = 0.6, wind = 0.25, hit = 0.45 },
		},
		Attack2 = {
			web = { D = 0.9, recoil = 0.1, raise = 0.6, sway = 0.1 },
			drain = { D = 1.2, recoil = 0, raise = 0.3, sway = 0.25 },
		},
	},
}
C.VARIANTS = VARIANTS
local DEFAULT: { [string]: { string } } = {
	quad = { "pounce", "howl" },
	bird = { "peck", "screech" },
	serpent = { "whip", "breath" },
	squid = { "lash", "jet" },
	bug = { "sting", "buzz" },
	shell = { "ram", "spin" },
	swim = { "bite", "jet" },
	frog = { "tongue", "leap" },
	biped = { "punch", "roar" },
	arachn = { "pincer", "web" },
}
C.DEFAULT = DEFAULT
local HURT_D, FAINT_D = 0.4, 1.2

-- Variante effective (retombe sur la variante par defaut de la famille si le nom est inconnu ou nil). Renvoie (nomVariante, parametres), ou nil, nil.
function C.resolve(family: string, state: string, variant: string?): (string?, P?)
	local fam = VARIANTS[family]
	if not fam then
		return nil, nil
	end
	if state == "Hurt" then
		return "Hurt", { D = HURT_D }
	elseif state == "Faint" then
		return "Faint", { D = FAINT_D }
	end
	local set = fam[state]
	if not set then
		return nil, nil
	end
	local v = variant
	if not v or not set[v] then
		v = DEFAULT[family][state == "Attack1" and 1 or 2]
	end
	return v, set[v :: string]
end

-- Duree d'un etat en secondes (toujours dans [0.4 ; 1.2]) ; nil si (famille, etat) inconnus.
function C.duration(family: string, state: string, variant: string?): number?
	local _, p = C.resolve(family, state, variant)
	if not p then
		return nil
	end
	return p.D
end
-- Etat qui tient sa pose finale au lieu de revenir a zero.
function C.holds(state: string): boolean
	return state == "Faint"
end

-- ---------------------------------------------------------------- courbes par famille
-- Signature : (role, k, p, x, z, ph, idx) -> px,py,pz,rx,ry,rz ; k = t/D dans ]0,1[ ; x : cote de la piece (>=0 droite) ; z : avant < 0 ; ph : phase ; idx : Seg3 -> 3.
type Fn = (string, number, P, number, number, number, number) -> (number, number, number, number, number, number)
type RootFn = (number, P) -> (number, number, number, number, number, number)
local function side(x: number): number
	if x >= 0 then
		return 1
	end
	return -1
end

local A1: { [string]: Fn } = {}
local A2: { [string]: Fn } = {}
local ROOT1: { [string]: RootFn } = {}
local ROOT2: { [string]: RootFn } = {}

-- quad
A1.quad = function(role, k, p, _x, z, ph, _idx)
	local s = strike(k, p.wind, p.hit)
	if role == "head" or role == "neck" then
		return 0, 0, 0, p.hp * s, 0, 0
	elseif role == "leg" or role == "arm" then
		local front = if z < 0 then 1 else 0.3
		return 0, 0, 0, -p.leg * s * front, 0, 0
	elseif role == "tail" or role == "seg" then
		return 0, 0, 0, -0.3 * bell(k), osc(k, 2, ph) * 0.4, 0
	elseif role == "ear" then
		return 0, 0, 0, -0.25 * max(0, s), 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT1.quad = function(k, p)
	local s = strike(k, p.wind, p.hit)
	return 0, p.hop * max(0, s) - 0.03 * max(0, -s), -p.reach * s, -0.08 * s, 0, p.roll * s
end
A2.quad = function(role, k, p, x, z, ph, _idx)
	local pl = plateau(k)
	if role == "head" or role == "neck" then
		return 0, 0, 0, -p.headUp * pl, 0, 0
	elseif role == "ear" then
		return 0, 0, 0, 0.3 * pl, 0, 0
	elseif (role == "leg" or role == "arm") and p.n > 0 then
		local off = if x >= 0 then 0 else pi
		local lift = max(0, sin(2 * pi * p.n * k + off)) * bell(k)
		local front = if z < 0 then 1 else 0.5
		return 0, 0.03 * lift, 0, -p.stomp * lift * front, 0, 0
	elseif role == "tail" or role == "seg" then
		return 0, 0, 0, 0, osc(k, 3, ph) * 0.3, 0
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT2.quad = function(k, p)
	local pl = plateau(k)
	return 0, 0.03 * pl, 0, -0.1 * pl, 0, p.shake * sin(k * 60) * pl
end

-- bird
A1.bird = function(role, k, p, x, _z, _ph, _idx)
	local s = strike(k, 0.3, 0.5)
	if role == "head" or role == "neck" then
		return 0, 0, 0, p.hp * s, 0, 0
	elseif role == "wing" then
		return 0, 0, 0, 0, 0, side(x) * p.wing * s
	elseif role == "tail" then
		return 0, 0, 0, -0.3 * bell(k), 0, 0
	elseif role == "leg" then
		return 0, 0, 0, 0.4 * max(0, s), 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT1.bird = function(k, p)
	local s = strike(k, 0.3, 0.5)
	local slap = if p.wing > 0.9 then 0.1 * s else 0
	return 0, -p.dive * max(0, s) + 0.02 * max(0, -s), -p.reach * s, 0.1 * s, 0, slap
end
A2.bird = function(role, k, p, x, _z, _ph, _idx)
	local pl = plateau(k)
	if role == "head" or role == "neck" then
		return 0, 0, 0, -p.headUp * pl, 0, 0
	elseif role == "wing" then
		return 0, 0, 0, 0, 0, side(x) * (p.flapAmp * sin(2 * pi * p.flapN * k) * bell(k) + 0.25 * pl)
	elseif role == "tail" then
		return 0, 0, 0, -0.2 * pl, 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT2.bird = function(k, p)
	local pl = plateau(k)
	return 0, p.hop * bell(k), 0.04 * pl, -0.12 * pl, 0, p.shake * sin(k * 70) * pl
end

-- serpent
A1.serpent = function(role, k, p, x, _z, _ph, idx)
	local s = strike(k, p.wind, p.hit)
	if role == "head" or role == "neck" then
		return 0, 0, 0, p.hp * s, 0, 0
	elseif role == "tail" or role == "seg" then
		local n = if role == "tail" then 6 else min(idx, 8) -- plus on va vers l'arriere, plus le fouet est ample
		return 0, 0, 0, 0, p.whip * s * (0.5 + 0.12 * n), 0
	elseif role == "wing" then
		return 0, 0, 0, 0, 0, side(x) * 0.3 * max(0, s)
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT1.serpent = function(k, p)
	local s = strike(k, p.wind, p.hit)
	return 0, 0, -p.reach * s, 0, -0.15 * s, 0
end
A2.serpent = function(role, k, p, x, _z, ph, idx)
	local pl = plateau(k)
	if role == "head" or role == "neck" then
		return 0, 0, 0, -p.headUp * pl, 0, 0
	elseif role == "tail" or role == "seg" then
		return 0, 0, 0, 0, p.wave * osc(k, 3, idx * 0.6 + ph), 0
	elseif role == "wing" then
		return 0, 0, 0, 0, 0, side(x) * 0.5 * pl
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT2.serpent = function(k, p)
	local pl = plateau(k)
	return 0, 0.03 * pl, 0.02 * pl, -0.08 * pl, 0, p.shake * sin(k * 60) * pl
end

-- squid : 3 groupes de tentacules, chacun frappe dans sa fenetre decalee ; together=1 : tous ensemble
A1.squid = function(role, k, p, x, _z, _ph, idx)
	if role == "tentacle" or role == "seg" then
		local s
		if p.together > 0 then
			s = strike(k, 0.35, 0.55)
		else
			local g = (idx + (if x >= 0 then 0 else 1)) % 3
			s = strike((k - g * 0.2) / 0.55, 0.3, 0.5)
		end
		return 0, 0, 0, -p.lift * max(0, -s) + p.lash * max(0, s), 0, side(x) * 0.25 * s
	elseif role == "head" or role == "body" then
		local s = strike(k, 0.35, 0.55)
		return 0, 0, -p.reach * 0.5 * s, -0.08 * s, 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT1.squid = function(k, p)
	local s = strike(k, 0.35, 0.55)
	return 0, 0.02 * bell(k), -p.reach * s, 0, 0, 0
end
A2.squid = function(role, k, p, x, _z, ph, _idx)
	if role == "tentacle" or role == "seg" then
		if p.trail > 0 then
			local s = strike(k, 0.3, 0.45)
			return 0, 0, 0, p.trail * max(0, s) - 0.2 * max(0, -s), 0, 0
		end
		return 0, 0, 0, p.wobble * osc(k, 3, ph), 0, side(x) * p.spread * plateau(k)
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT2.squid = function(k, p)
	if p.trail > 0 then
		local s = strike(k, 0.3, 0.45)
		return 0, 0.02 * bell(k), -p.reach * max(0, s) + p.recoil * max(0, -s), 0, 0, 0
	end
	return 0, 0.05 * plateau(k), 0, 0, 0, 0
end

-- bug
A1.bug = function(role, k, p, x, _z, _ph, _idx)
	local s = strike(k, p.wind, p.hit)
	if role == "tail" or role == "seg" then
		return 0, 0, 0, p.tailAmp * s, 0, 0
	elseif role == "wing" then
		return 0, 0, 0, 0, 0, side(x) * p.buzz * sin(k * 90) * bell(k)
	elseif role == "head" then
		return 0, 0, 0, 0.35 * s, 0, 0
	elseif role == "leg" then
		return 0, 0, 0, -0.3 * max(0, s), 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT1.bug = function(k, p)
	local s = strike(k, p.wind, p.hit)
	return 0, 0.04 * max(0, s), -p.reach * s, -0.12 * s, 0, 0
end
A2.bug = function(role, k, p, x, _z, _ph, _idx)
	local pl = plateau(k)
	if role == "wing" then
		return 0, 0, 0, 0, 0, side(x) * p.flutter * sin(k * 110) * pl
	elseif role == "leg" then
		return 0, 0, 0, -0.3 * pl, 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT2.bug = function(k, p)
	local pl = plateau(k)
	return p.zig * sin(2 * pi * 2 * k) * pl, p.rise * pl, 0, 0, 0, 0
end

-- shell
A1.shell = function(role, k, p, _x, _z, _ph, _idx)
	local s = strike(k, p.wind, p.hit)
	if role == "head" or role == "neck" then
		return 0, 0, -p.neck * s, 0.2 * s, 0, 0 -- preparation : la tete rentre ; coup : elle part vers l'avant
	elseif role == "leg" or role == "arm" then
		return 0, 0, 0, -0.3 * max(0, s), 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT1.shell = function(k, p)
	local s = strike(k, p.wind, p.hit)
	return 0, 0, -p.reach * s, 0, 0, 0
end
A2.shell = function(role, k, p, x, z, _ph, _idx)
	local pl = plateau(k)
	if role == "head" or role == "neck" or role == "leg" or role == "arm" or role == "tail" then
		-- pieces rentrees vers le centre : decalage proportionnel a leur position relative
		return -x * p.retract * 4 * pl, 0.01 * pl, -z * p.retract * 4 * pl, 0, 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT2.shell = function(k, p)
	local pl = plateau(k)
	return 0, -0.02 * pl, 0, 0, 2 * pi * p.turns * smooth(k), 0
end

-- swim
A1.swim = function(role, k, p, x, _z, ph, _idx)
	local s = strike(k, p.wind, p.hit)
	if role == "head" or role == "neck" then
		return 0, 0, 0, p.hp * s, 0, 0
	elseif role == "tail" or role == "seg" then
		return 0, 0, 0, 0, p.sway * (0.6 + osc(k, 2.5, ph)) * s, 0
	elseif role == "wing" or role == "arm" then
		return 0, 0, 0, 0, 0, side(x) * 0.5 * max(0, s)
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT1.swim = function(k, p)
	local s = strike(k, p.wind, p.hit)
	return 0, 0, -p.reach * s, -0.08 * s, 0.12 * s * p.sway, 0
end
A2.swim = function(role, k, p, x, _z, ph, _idx)
	local pl = plateau(k)
	if role == "head" or role == "neck" then
		return 0, 0, 0, -p.headUp * pl, 0, 0
	elseif role == "tail" or role == "seg" then
		return 0, 0, 0, 0, p.flick * osc(k, 4, ph), 0
	elseif role == "wing" or role == "arm" then
		return 0, 0, 0, 0, 0, side(x) * 0.4 * pl
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT2.swim = function(k, p)
	local s = strike(k, 0.3, 0.45)
	return 0, 0.04 * bell(k), p.recoil * max(0, -s) - 0.25 * max(0, s), -0.1 * plateau(k), 0, 2 * pi * p.roll * smooth(k)
end

-- frog
A1.frog = function(role, k, p, _x, z, _ph, _idx)
	local s = strike(k, p.wind, p.hit)
	if role == "head" or role == "neck" then
		return 0, 0, -p.head * max(0, s) + 0.05 * max(0, -s), 0.15 * s, 0, 0
	elseif role == "leg" then
		local f = if z >= 0 then 0.6 else -0.4
		return 0, 0, 0, f * s, 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT1.frog = function(k, p)
	local s = strike(k, p.wind, p.hit)
	local up = if p.reach > 0.2 then 0.1 * max(0, s) else 0
	return 0, -p.crouch * max(0, -s) + up, -p.reach * s, 0, 0, 0
end
A2.frog = function(role, k, p, _x, z, _ph, _idx)
	local pl = plateau(k)
	if role == "leg" and p.reach > 0 then
		local f = if z >= 0 then 0.7 else -0.5
		return 0, 0, 0, f * sin(pi * k), 0, 0
	elseif role == "head" or role == "neck" then
		return 0, 0, 0, -0.3 * pl, 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT2.frog = function(k, p)
	if p.reach > 0 then
		-- accroupi [0,.25], saut en arc [.25,.85], reception ecrasee [.85,1]
		local arc = 0
		if k > 0.25 and k < 0.85 then
			arc = sin(pi * (k - 0.25) / 0.6)
		end
		local fwd = smooth((k - 0.25) / 0.6) * (1 - smooth((k - 0.85) / 0.15))
		local sq = 0
		if k < 0.25 then
			sq = bell(k / 0.25)
		elseif k > 0.85 then
			sq = bell((k - 0.85) / 0.15)
		end
		return 0, p.height * arc - p.crouch * sq, -p.reach * fwd, 0, 0, 0
	end
	local pl = plateau(k)
	return 0, p.height * pl, 0, 0, 0, 0.02 * sin(k * 50) * pl
end

-- biped
A1.biped = function(role, k, p, x, _z, ph, _idx)
	local s = strike(k, p.wind, p.hit)
	if role == "arm" then
		local w = if x >= 0 then s else strike((k - 0.2) / 0.8, p.wind, p.hit) * 0.85 -- coups alternes : droite puis gauche
		return 0, 0, 0, -p.arm * w, 0, 0
	elseif role == "head" or role == "neck" then
		return 0, 0, 0, p.hp * s, 0, 0
	elseif role == "leg" then
		local f = if x >= 0 then 1 else 0.2
		return 0, 0, 0, -0.5 * max(0, s) * f, 0, 0
	elseif role == "tail" or role == "seg" then
		return 0, 0, 0, 0, osc(k, 2, ph) * 0.35, 0
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT1.biped = function(k, p)
	local s = strike(k, p.wind, p.hit)
	return 0, -0.03 * max(0, s) + 0.015 * max(0, -s), -p.reach * s, -0.1 * s, 0, 0
end
A2.biped = function(role, k, p, x, _z, _ph, _idx)
	local pl = plateau(k)
	if role == "arm" then
		local up = if p.rise > 0.05 then 1 else 0.2
		return 0, 0, 0, -1.0 * pl * up, 0, side(x) * p.spread * pl
	elseif role == "head" or role == "neck" then
		return 0, 0, 0, -p.headUp * pl, 0, 0
	elseif role == "wing" then
		return 0, 0, 0, 0, 0, side(x) * p.spread * pl
	elseif role == "ear" then
		return 0, 0, 0, 0.25 * pl, 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT2.biped = function(k, p)
	local pl = plateau(k)
	return 0, p.rise * pl, 0, -0.1 * pl, 0, p.shake * sin(k * 60) * pl
end

-- arachn
A1.arachn = function(role, k, p, x, z, _ph, _idx)
	local s = strike(k, p.wind, p.hit)
	if role == "arm" then
		local snap = 0
		if p.snaps > 0 then
			snap = side(x) * 0.55 * max(0, sin(2 * pi * p.snaps * k)) * bell(k) -- pinces x2
		end
		return 0, 0, 0, -(if p.snaps > 0 then 0.4 else 0.3) * max(0, s), 0, snap
	elseif role == "tail" or role == "seg" then
		return 0, 0, 0, p.tail * s, 0, 0
	elseif role == "head" or role == "neck" then
		return 0, 0, 0, p.hp * s, 0, 0
	elseif role == "leg" then
		local f = if z < 0 then -0.5 else 0.2
		return 0, 0, 0, f * max(0, s), 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT1.arachn = function(k, p)
	local s = strike(k, p.wind, p.hit)
	return 0, 0, -p.reach * s, -0.08 * s, 0, 0
end
A2.arachn = function(role, k, p, _x, z, ph, _idx)
	local pl = plateau(k)
	if role == "leg" or role == "arm" then
		local f = if z < 0 then -p.raise else 0.1
		return 0, 0, 0, f * pl, 0, p.sway * osc(k, 3, ph)
	elseif role == "tail" or role == "seg" then
		return 0, 0, 0, 0.3 * pl, 0, 0
	elseif role == "head" or role == "neck" then
		return 0, 0, 0, -0.25 * pl, 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end
ROOT2.arachn = function(k, p)
	local s = strike(k, 0.3, 0.45)
	local lift = if p.recoil == 0 then 0.04 * plateau(k) else 0
	return 0, lift, p.recoil * max(0, -s), -0.1 * plateau(k), 0, 0
end

-- ---------------------------------------------------------------- Hurt / Faint (communs aux 10 familles, ajustes par role)
local function hurtPart(role: string, k: number, x: number, ph: number, idx: number): (number, number, number, number, number, number)
	local i = impulse(k)
	local sh = osc(k, 3, ph)
	if role == "head" or role == "neck" then
		return 0, 0, 0, -0.35 * i, 0.12 * sh, 0
	elseif role == "ear" then
		return 0, 0, 0, 0.4 * i, 0, 0
	elseif role == "tail" or role == "seg" then
		return 0, 0, 0, 0, 0.35 * sh * (1 + 0.1 * min(idx, 8)), 0
	elseif role == "wing" then
		return 0, 0, 0, 0, 0, side(x) * -0.5 * i
	elseif role == "tentacle" then
		return 0, 0, 0, -0.5 * i + 0.2 * sh, 0, 0
	elseif role == "leg" or role == "arm" then
		return 0, 0, 0, 0.2 * sh, 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end
local function hurtRoot(k: number): (number, number, number, number, number, number)
	local i = impulse(k)
	return 0, 0.02 * i, 0.12 * i, 0.12 * i, 0, 0.08 * osc(k, 2.5)
end
-- Faint : roulis final par famille (bug / arachn : sur le dos ; squid : s'affaisse peu)
local FAINT_ROLL: { [string]: number } = { quad = 1.45, bird = 1.45, serpent = 1.2, squid = 0.6, bug = 3.0, shell = 1.45, swim = 1.5, frog = 1.45, biped = 1.45, arachn = 3.0 }
local function faintPart(role: string, k: number): (number, number, number, number, number, number)
	local f = smooth(k)
	if role == "head" or role == "neck" then
		return 0, 0, 0, 0.35 * f, 0, 0
	elseif role == "ear" or role == "tentacle" then
		return 0, 0, 0, 0.5 * f, 0, 0
	elseif role == "leg" or role == "arm" then
		return 0, 0, 0, -0.5 * f, 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end

-- ---------------------------------------------------------------- API
-- k dans ]0,1[ ; 1 si Faint termine (pose tenue) ; nil => pose nulle.
local function progress(t: number, D: number, hold: boolean): number?
	if t <= 0 then
		return nil
	end
	if t >= D then
		if hold then
			return 1
		end
		return nil
	end
	return t / D
end

-- Pose locale d'une piece (role = body/head/...). x, z, ph, idx optionnels (valeurs par defaut 0).
function C.part(family: string, state: string, variant: string?, role: string, t: number, x: number?, z: number?, ph: number?, idx: number?): (number, number, number, number, number, number)
	local _, p = C.resolve(family, state, variant)
	if not p then
		return 0, 0, 0, 0, 0, 0
	end
	local k = progress(t, p.D, C.holds(state))
	if not k then
		return 0, 0, 0, 0, 0, 0
	end
	local px, pz, pph, pidx = x or 0, z or 0, ph or 0, idx or 0
	if state == "Attack1" then
		return A1[family](role, k, p, px, pz, pph, pidx)
	elseif state == "Attack2" then
		return A2[family](role, k, p, px, pz, pph, pidx)
	elseif state == "Hurt" then
		return hurtPart(role, k, px, pph, pidx)
	end
	return faintPart(role, k)
end

-- Mouvement du modele entier (applique autour du PrimaryPart). Faint : chute laterale + affaissement.
function C.root(family: string, state: string, variant: string?, t: number): (number, number, number, number, number, number)
	local _, p = C.resolve(family, state, variant)
	if not p then
		return 0, 0, 0, 0, 0, 0
	end
	local k = progress(t, p.D, C.holds(state))
	if not k then
		return 0, 0, 0, 0, 0, 0
	end
	if state == "Attack1" then
		return ROOT1[family](k, p)
	elseif state == "Attack2" then
		return ROOT2[family](k, p)
	elseif state == "Hurt" then
		return hurtRoot(k)
	end
	local f = smooth(k)
	return 0, -0.1 * f, 0, 0, 0, (FAINT_ROLL[family] or 1.45) * f
end

return C
