-- Comportement des animaux sauvages : logique PURE (aucun service Roblox, testable sous Lune).
-- Quatre schémas : wander (errance), flee (fuite), charge (charge), stay (stable). Un état = une table simple ;
-- step() ne modifie jamais l'état reçu et renvoie un nouvel état. Tout hasard passe par le rng injecté.
-- Le schéma de chaque espèce est dans AnimalConfig (champ Behaviour) ; ce module ne contient que les paramètres des schémas.
local Behaviour = {}

local CONFIG = {
	Lanes = { Count = 6, Width = 8, Margin = 4 }, -- piste = Count*Width (48), centrée sur 0 (comme GameConfig) ; +-20 : toujours en deçà des falaises (Canyon.WallMin = 29)
	Sense = 40, -- distance (studs) a laquelle l'animal percoit le cavalier (fuite et charge)
	MaxDt = 0.25, -- un dt plus grand est écrêté (pause, lag) pour éviter les téléportations
	-- Schémas : paramètres communs et par schéma (vitesses latérales en studs/s, durées en secondes).
	Patterns = {
		wander = { Speed = 6, Accel = 18, MinTime = 1.2, MaxTime = 3.0 },
		flee = { Speed = 14, Accel = 40, Radius = 40, MinTime = 0.8, MaxTime = 1.8, DriftSpeed = 3 },
		charge = {
			Speed = 4,
			Accel = 18,
			MinTime = 1.5,
			MaxTime = 3.0,
			WindupTime = 0.6,
			DashSpeed = 26,
			DashTime = 1.2,
			RecoverTime = 1.0,
			Arrive = 1.5,
		},
		stay = { Speed = 0, Accel = 30, MinTime = 2, MaxTime = 4 },
	},
}
Behaviour.CONFIG = CONFIG

local MOD = 2147483647 -- 2^31 - 1
local MULT = 48271

local function isNum(v): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- Park-Miller (minimal standard, 48271) : 48271 * (2^31-2) < 2^53, donc exact en double. Renvoie un rng() dans ]0,1[.
function Behaviour.newRng(seed)
	local s = isNum(seed) and math.floor(math.abs(seed)) % MOD or 1
	if s == 0 then
		s = 1
	end
	return function(): number
		s = (s * MULT) % MOD
		return s / MOD
	end
end

-- Graine dépendant de la partie : même (partie, entité, espèce) = même graine ; une autre partie = une autre graine.
function Behaviour.seedFor(runId, entityId, speciesId): number
	local h = 17
	local function mix(v)
		local str = tostring(v)
		for i = 1, #str do
			h = (h * 31 + string.byte(str, i)) % MOD
		end
		h = (h * 131 + 7) % MOD
	end
	mix(runId)
	mix(entityId)
	mix(speciesId)
	return h == 0 and 1 or h
end

-- Bornes latérales du corps de l'animal (jamais en dehors de la piste).
function Behaviour.bounds(): (number, number)
	local half = CONFIG.Lanes.Count * CONFIG.Lanes.Width / 2 - CONFIG.Lanes.Margin
	return -half, half
end

-- Schéma d'une espèce : "wander" | "flee" | "charge" | "stay", ou nil, "unknown_species".
-- Schéma d'une espèce, lu dans la table des animaux (AnimalConfig.Animals).
function Behaviour.pattern(speciesId, animals)
	local a = type(speciesId) == "string" and type(animals) == "table" and animals[speciesId] or nil
	local p = a and a.Behaviour
	if type(p) ~= "string" or CONFIG.Patterns[p] == nil then
		return nil, "unknown_species"
	end
	return p
end

local function between(rng, a: number, b: number): number
	return a + (b - a) * rng()
end

local function pickDir(rng): number
	return rng() < 0.5 and -1 or 1
end

local function clampX(x: number): number
	local lo, hi = Behaviour.bounds()
	return math.clamp(x, lo, hi)
end

-- État initial. x est écrêté aux bornes (nil = centre). Renvoie nil, "unknown_species" pour une espèce inconnue.
function Behaviour.newState(speciesId, x, rng, animals)
	local pattern, err = Behaviour.pattern(speciesId, animals)
	if not pattern then
		return nil, err
	end
	local p = CONFIG.Patterns[pattern]
	return {
		species = speciesId,
		pattern = pattern,
		x = clampX(isNum(x) and x or 0),
		vx = 0,
		dir = pickDir(rng),
		timer = between(rng, p.MinTime, p.MaxTime),
		cycle = 0,
		mode = pattern == "charge" and "idle" or nil,
		threatX = nil, -- fuite : position latérale de la menace (le jeu la renseigne)
		targetX = nil, -- charge : position latérale visée (le jeu la renseigne)
	}
end

local function copy(s)
	local c = {}
	for k, v in pairs(s) do
		c[k] = v
	end
	return c
end

-- Vitesse vers la cible avec accélération bornée.
local function approach(vx: number, target: number, accel: number, dt: number): number
	local dv = target - vx
	local maxDv = accel * dt
	return vx + math.clamp(dv, -maxDv, maxDv)
end

local function stepCharge(n, p, dt: number, rng)
	local mode = n.mode
	n.timer -= dt
	if mode == "idle" then
		n.vx = approach(n.vx, n.dir * p.Speed, p.Accel, dt)
		if n.timer <= 0 then
			n.mode, n.timer, n.vx = "windup", p.WindupTime, 0
			if isNum(n.targetX) then
				n.dir = n.targetX >= n.x and 1 or -1
			else
				n.dir = pickDir(rng)
			end
		end
	elseif mode == "windup" then
		n.vx = 0
		if n.timer <= 0 then
			n.mode, n.timer = "dash", p.DashTime
		end
	elseif mode == "dash" then
		n.vx = approach(n.vx, n.dir * p.DashSpeed, p.Accel * 4, dt)
		local arrived = isNum(n.targetX) and (n.targetX - n.x) * n.dir <= p.Arrive
		if n.timer <= 0 or arrived then
			n.mode, n.timer, n.vx = "recover", p.RecoverTime, 0
		end
	else -- recover
		n.vx = approach(n.vx, 0, p.Accel * 2, dt)
		if n.timer <= 0 then
			n.mode, n.timer = "idle", between(rng, p.MinTime, p.MaxTime)
			n.dir = pickDir(rng)
			n.cycle += 1
		end
	end
end

local function stepSimple(n, p, dt: number, rng)
	n.timer -= dt
	local target = n.dir * p.Speed
	if n.pattern == "flee" then
		if isNum(n.threatX) and math.abs(n.x - n.threatX) <= p.Radius then
			local away = n.x >= n.threatX and 1 or -1
			n.dir = away
			target = away * p.Speed
			-- Menace active : on ne change pas de direction au timer, on ne fait que le relancer.
			if n.timer <= 0 then
				n.timer = between(rng, p.MinTime, p.MaxTime)
				n.cycle += 1
			end
			n.vx = approach(n.vx, target, p.Accel, dt)
			return
		end
		target = n.dir * p.DriftSpeed
	end
	n.vx = approach(n.vx, target, p.Accel, dt)
	if n.timer <= 0 then
		n.timer = between(rng, p.MinTime, p.MaxTime)
		n.dir = pickDir(rng)
		n.cycle += 1
	end
end

-- Avance l'état de dt secondes. Renvoie (nouvelEtat, nil) ou (nil, raison). dt <= 0 ou invalide : état inchangé
-- (copie) et le rng n'est PAS consommé. Ne sort jamais de la piste : au contact d'une borne, la direction s'inverse.
function Behaviour.step(state, dt, rng)
	if type(state) ~= "table" or type(rng) ~= "function" then
		return nil, "bad_args"
	end
	local pattern = state.pattern
	if type(pattern) ~= "string" or CONFIG.Patterns[pattern] == nil or not isNum(state.x) then
		return nil, "unknown_species"
	end
	if not isNum(dt) or dt <= 0 then
		return copy(state)
	end
	dt = math.min(dt, CONFIG.MaxDt)
	local p = CONFIG.Patterns[pattern]
	local n = copy(state)
	n.pattern = pattern
	if pattern == "charge" then
		stepCharge(n, p, dt, rng)
	else
		stepSimple(n, p, dt, rng)
	end
	if not isNum(n.vx) then
		n.vx = 0
	end
	local lo, hi = Behaviour.bounds()
	local nx = n.x + n.vx * dt
	if nx <= lo or nx >= hi then
		n.dir = nx <= lo and 1 or -1
		n.vx = 0
		if n.mode == "dash" then
			n.mode, n.timer = "recover", p.RecoverTime
		end
		nx = math.clamp(nx, lo, hi)
	end
	n.x = nx
	return n
end

return Behaviour
