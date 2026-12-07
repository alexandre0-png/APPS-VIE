-- Flight : saut-lasso en pleine course, logique PURE (aucun service Roblox, aucun temps client).
-- Cycle : air -> rope -> pull -> done ("captured"), ou air -> done ("missed") si aucune cible n'a ete lassee.
-- Le serveur cree l'etat avec Flight.new, l'avance avec Flight.step et applique les evenements (visuels, recompenses).

local Flight = {}

Flight.RANGE_MULT_MAX = 1.5 -- bornes des multiplicateurs d'avantages d'habitat (HabitatPerks.LIMITS)
Flight.DISTANCE_MULT_MAX = 1.5

local function clamp(v: number, lo: number, hi: number): number
	return math.max(lo, math.min(hi, v))
end

local function finite(v: any): boolean
	return type(v) == "number" and v == v and v > -math.huge and v < math.huge
end

-- Duree du saut : plus la monture est rapide, plus le cavalier reste en l'air (donc plus il va loin).
function Flight.airTime(speed: number, cfg): number
	local f = cfg.Flight
	return clamp(f.AirBase + f.AirPerSpeed * math.max(speed, 0), f.AirBase, f.AirMax)
end

function Flight.peak(speed: number, cfg): number
	local f = cfg.Flight
	return clamp(f.PeakBase + f.PeakPerSpeed * math.max(speed, 0), f.PeakBase, f.PeakMax)
end

-- Distance parcourue vers l'avant pendant un saut (vitesse conservee).
function Flight.distance(speed: number, cfg): number
	return math.max(speed, 0) * Flight.airTime(speed, cfg)
end

-- Rayon du cercle de ciblage : diminue avec la distance parcourue (difficulte progressive), jamais sous RangeMin.
function Flight.radius(distance: number, cfg): number
	local f = cfg.Flight
	return math.max(f.RangeMin, cfg.LassoRange - math.max(distance, 0) * f.RangeShrinkPerStud)
end

-- Temps de maintien requis pour lancer la corde : plus long pour les especes difficiles a apprivoiser.
function Flight.holdTime(animal, cfg): number
	local f = cfg.Flight
	return clamp((animal.TameTime or 1) * f.HoldScale, f.HoldMin, f.HoldMax)
end

-- Duree de la traction selon la distance a parcourir.
function Flight.pullTime(distance: number, cfg): number
	local f = cfg.Flight
	return clamp(distance / f.PullSpeed, f.PullMinTime, f.PullMaxTime)
end

local function smooth(u: number): number
	u = clamp(u, 0, 1)
	return u * u * (3 - 2 * u)
end

-- Trajectoire de traction de (x0,y0,z0) vers (x1,y1,z1) a l'avancement u (0..1), avec un arc.
function Flight.pullPosition(
	x0: number,
	y0: number,
	z0: number,
	x1: number,
	y1: number,
	z1: number,
	u: number,
	arc: number
)
	local s = smooth(u)
	return x0 + (x1 - x0) * s, y0 + (y1 - y0) * s + math.sin(math.pi * s) * arc, z0 + (z1 - z0) * s
end

-- Cible la plus proche dans le cercle (centre = joueur), animaux non pris uniquement. specs : { X, Z, Taken, ... }.
-- mults (optionnel) : { [espece] = multiplicateur de portee [1, RANGE_MULT_MAX] } (avantage d'habitat : lasso agrandi pour une espece).
function Flight.pickTarget(px: number, pz: number, specs, radius: number, mults)
	local best, bestDist = nil, math.huge
	for _, spec in ipairs(specs) do
		if not spec.Taken then
			local dx, dz = spec.X - px, spec.Z - pz
			local d = math.sqrt(dx * dx + dz * dz)
			local reach = radius
			local m = mults and mults[spec.Name]
			if finite(m) then
				reach = radius * clamp(m, 1, Flight.RANGE_MULT_MAX)
			end
			if d <= reach and d < bestDist then
				best, bestDist = spec, d
			end
		end
	end
	return best, bestDist
end

-- Animaux dans le cercle (pour le surlignage).
function Flight.inCircle(px: number, pz: number, specs, radius: number)
	local out = {}
	for _, spec in ipairs(specs) do
		if not spec.Taken and math.sqrt((spec.X - px) ^ 2 + (spec.Z - pz) ^ 2) <= radius then
			table.insert(out, spec)
		end
	end
	return out
end

-- Etat initial. start = { X, Z, Y (hauteur du cavalier sur sa monture), Speed, LateralVel, Distance }.
-- opts (optionnel, avantages d'habitat) : { DistanceMult (saut plus loin), RangeMult (cercle de lasso plus grand) }, bornes a 1.5 ;
-- sans opts, l'etat est identique a l'ancien.
function Flight.new(start, cfg, opts)
	local speed = finite(start.Speed) and math.max(start.Speed, 0) or 0
	local distMult, rangeMult = 1, 1
	if type(opts) == "table" then
		distMult = finite(opts.DistanceMult) and clamp(opts.DistanceMult, 1, Flight.DISTANCE_MULT_MAX) or 1
		rangeMult = finite(opts.RangeMult) and clamp(opts.RangeMult, 1, Flight.RANGE_MULT_MAX) or 1
	end
	return {
		Phase = "air",
		T = 0,
		Duration = Flight.airTime(speed, cfg) * distMult,
		Peak = Flight.peak(speed, cfg),
		Speed = speed,
		X = start.X,
		Z = start.Z,
		BaseY = start.Y,
		Y = start.Y,
		Height = 0, -- hauteur au-dessus du sol/selle (collisions)
		Radius = Flight.radius(start.Distance or 0, cfg) * rangeMult,
		HoldTarget = nil,
		HoldT = 0,
		HoldNeeded = 0,
		Target = nil,
		Candidate = nil,
		Rope = 0,
		Pull = 0,
		From = nil,
		PullTime = 0,
		Result = nil,
	}
end

-- Avance d'un pas. ctx = { Dir (-1/0/1), Held (bool), Specs (animaux vivants), Animals (AnimalConfig.Animals) }.
-- Retourne la liste des evenements : Candidate (cible possible changee), Rope (corde lancee), Captured, Missed.
function Flight.step(state, dt: number, ctx, cfg)
	local events = {}
	local f = cfg.Flight
	if state.Phase == "done" or not finite(dt) or dt <= 0 then
		return events
	end
	state.T += dt

	if state.Phase == "air" or state.Phase == "rope" then
		-- avance : vitesse conservee, direction laterale limitee, hauteur parabolique
		state.Z -= state.Speed * dt
		local dir = finite(ctx.Dir) and clamp(ctx.Dir, -1, 1) or 0
		state.X = clamp(state.X + dir * f.AirSteer * dt, -cfg.FieldHalf, cfg.FieldHalf)
		local u = clamp(state.T / state.Duration, 0, 1)
		state.Height = state.Peak * 4 * u * (1 - u)
		state.Y = state.BaseY + state.Height
	end

	if state.Phase == "air" then
		local window = state.T >= f.LassoDelay and state.T <= state.Duration + f.Grace - f.LandingGuard
		local candidate = nil
		if window then
			candidate = Flight.pickTarget(state.X, state.Z, ctx.Specs, state.Radius, ctx.RadiusMults)
		end
		if candidate ~= state.Candidate then
			state.Candidate = candidate
			table.insert(events, { type = "Candidate", Spec = candidate })
		end
		if ctx.Held and candidate then
			if candidate ~= state.HoldTarget then
				state.HoldTarget, state.HoldT = candidate, 0
				state.HoldNeeded = Flight.holdTime(ctx.Animals[candidate.Name], cfg)
			end
			state.HoldT += dt
			if state.HoldT >= state.HoldNeeded then
				state.Target, state.Phase, state.Rope = candidate, "rope", 0
				table.insert(events, { type = "Rope", Spec = candidate })
			end
		else
			-- relache ou cible perdue : la jauge redescend (au lieu de tout perdre) ; changer de cible la remet a zero
			state.HoldT = math.max(0, state.HoldT - dt * f.HoldDecay)
			if candidate ~= state.HoldTarget then
				state.HoldTarget, state.HoldT = nil, 0
			end
		end
		if state.Phase == "air" and state.T >= state.Duration + f.Grace then
			state.Phase, state.Result = "done", "missed"
			state.Height, state.Y = 0, state.BaseY
			table.insert(events, { type = "Missed" })
		end
	elseif state.Phase == "rope" then
		state.Rope = math.min(1, state.Rope + dt / f.RopeTime)
		if state.Rope >= 1 then
			state.Phase = "pull"
			state.From = { X = state.X, Y = state.Y, Z = state.Z }
			local t = state.Target
			state.PullTime = Flight.pullTime(math.sqrt((t.X - state.X) ^ 2 + (t.Z - state.Z) ^ 2), cfg)
			state.Pull = 0
		end
	elseif state.Phase == "pull" then
		state.Pull = math.min(1, state.Pull + dt / state.PullTime)
		local t, from = state.Target, state.From
		local ty = ctx.TargetY or from.Y
		state.X, state.Y, state.Z = Flight.pullPosition(from.X, from.Y, from.Z, t.X, ty, t.Z, state.Pull, f.PullArc)
		state.Height = math.max(0, state.Y - state.BaseY)
		if state.Pull >= 1 then
			state.Phase, state.Result = "done", "captured"
			state.X, state.Z = t.X, t.Z
			table.insert(events, { type = "Captured", Spec = t })
		end
	end
	return events
end

return Flight
