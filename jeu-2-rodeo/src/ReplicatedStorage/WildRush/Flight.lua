-- Flight : saut-lasso en pleine course, logique PURE (aucun service Roblox, aucun temps client).
-- Cycle : air -> rope -> pull -> done ("captured"), ou air -> done ("missed") si aucun animal n'a ete atteint.
-- v87 : en l'air, le bouton lasso PLONGE vers l'animal le plus proche devant/en dessous (diveTarget, portee DiveRange) ;
-- au-dessus d'un animal (zone d'accroche Radius), la vitesse horizontale freine (brakeSpeed) et le cavalier se pose dessus
-- a la fin de l'arc sans rien presser. "missed" = DEFAITE (regle du jeu : rater un animal fait perdre) hors tutoriel ; dans le tutoriel le serveur remet le cavalier en selle.
-- R6 (refonte A) : au saut, la monture s'arrete ; le cavalier garde sa vitesse d'avant-saut, decroissante (AirDrag), et sa
-- vitesse laterale (pilotee progressivement, AirSteerAccel) : aucune poussee vers l'avant.
-- Retours v95 (R2) : la vitesse en l'air ne tombe JAMAIS sous AirMinFrac (75 %) de la vitesse d'avant-saut : la decroissance
-- s'arrete a AirFloor (80 %) et le freinage au-dessus d'un animal ralentit seulement un peu (BrakeFloor 75 %). Le vol reste
-- borne (Duration + Grace) et finit par une chute ("missed") si aucun animal n'est atteint : sauter et attendre fait perdre.
-- Le serveur cree l'etat avec Flight.new, l'avance avec Flight.step et applique les evenements (visuels, recompenses).

local Flight = {}

Flight.RANGE_MULT_MAX = 1.5 -- bornes des multiplicateurs d'avantages d'habitat (HabitatPerks.LIMITS)
Flight.DISTANCE_MULT_MAX = 1.5
-- Tolerance de VISEE par appareil (calculee par le serveur, opts.AimMult : tactile x1,15, manette x1,1, clavier x1) : agrandit SEULEMENT la
-- portee du plongeon (geste explicite obligatoire), jamais la zone d'atterrissage Radius (regle de mort identique partout).
-- Produit avec les avantages d'habitat plafonne a RANGE_MULT_MAX : aucun cumul au-dela du maximum deja permis.
Flight.AIM_MULT_MAX = 1.15

local function clamp(v: number, lo: number, hi: number): number
	return math.max(lo, math.min(hi, v))
end

local function finite(v: any): boolean
	return type(v) == "number" and v == v and v > -math.huge and v < math.huge
end

-- Duree NOMINALE du saut : plus la monture est rapide, plus le cavalier reste en l'air (donc plus il va loin), jusqu'a
-- AirNominalMax (equilibrage v112 : 1,7 s ; avant 2,24 s = sauts trop longs a haute vitesse). Sans AirNominalMax : AirMax.
function Flight.airTime(speed: number, cfg): number
	local f = cfg.Flight
	local s = finite(speed) and math.max(speed, 0) or 0
	return clamp(f.AirBase + f.AirPerSpeed * s, f.AirBase, f.AirNominalMax or f.AirMax)
end

function Flight.peak(speed: number, cfg): number
	local f = cfg.Flight
	return clamp(f.PeakBase + f.PeakPerSpeed * math.max(speed, 0), f.PeakBase, f.PeakMax)
end

-- Plancher absolu de la vitesse en l'air (R2 v95) : AirMinFrac x vitesse d'avant-saut.
function Flight.minAirSpeed(speed0: number, cfg): number
	return (finite(speed0) and math.max(speed0, 0) or 0) * (cfg.Flight.AirMinFrac or 0)
end

-- R6 : en l'air, la vitesse horizontale d'avant-saut DECROIT (x AirDrag par seconde, jamais d'acceleration), sans descendre
-- sous AirFloor x speed0 (R2 v95 : on continue d'avancer). speed0 absent : decroissance seule (ancien comportement).
function Flight.dragSpeed(speed: number, dt: number, cfg, speed0: number?): number
	if not (finite(speed) and finite(dt)) or dt <= 0 then
		return finite(speed) and math.max(speed, 0) or 0
	end
	local v = math.max(speed, 0)
	local floor = finite(speed0) and math.max(speed0 :: number, 0) * (cfg.Flight.AirFloor or 0) or 0
	if v <= floor then
		return v -- deja sous le plancher de decroissance (freinage) : inchange
	end
	return math.max(floor, v * cfg.Flight.AirDrag ^ dt)
end

-- Distance parcourue vers l'avant pendant l'arc NOMINAL (vitesse decroissante jusqu'au plancher AirFloor, sans freinage).
function Flight.distance(speed: number, cfg): number
	return Flight.distanceAt(speed, Flight.airTime(speed, cfg), cfg)
end

-- Distance parcourue vers l'avant en t secondes de vol (meme loi de vitesse, sans freinage).
function Flight.distanceAt(speed: number, t: number, cfg): number
	local v, k = finite(speed) and math.max(speed, 0) or 0, cfg.Flight.AirDrag
	t = finite(t) and math.max(t, 0) or 0
	if k >= 1 then
		return v * t
	end
	local floorFrac = cfg.Flight.AirFloor or 0
	local tFloor = floorFrac > 0 and math.log(floorFrac) / math.log(k) or math.huge -- instant ou le plancher est atteint
	if t <= tFloor then
		return v * (1 - k ^ t) / -math.log(k)
	end
	return v * (1 - floorFrac) / -math.log(k) + v * floorFrac * (t - tFloor)
end

-- SAUT ADAPTATIF (equilibrage v112, T6 « sauts parfois trop longs, parfois trop courts ») : bornes de la duree autour de
-- la duree nominale (AdaptMin..AdaptMax x airTime, jamais sous AirHopMin ni au-dela d'AirMax x distMult).
function Flight.airBounds(speed: number, cfg, distMult: number?): (number, number)
	local f = cfg.Flight
	local m = finite(distMult) and clamp(distMult :: number, 1, Flight.DISTANCE_MULT_MAX) or 1
	local nominal = Flight.airTime(speed, cfg)
	local lo = math.max(f.AirHopMin or f.AirBase, nominal * (f.AdaptMin or 1)) -- jamais plus court qu'un petit bond lisible
	local hi = math.min(nominal * (f.AdaptMax or 1) * m, f.AirMax * m)
	return math.min(lo, hi), hi
end

-- Vitesse d'un animal sauvage (studs/s vers l'avant) d'apres sa fiche de piste (Speed, ou etat WildMotion BState.speed).
local function specSpeed(spec): number
	local v = spec.Speed
	if not finite(v) and type(spec.BState) == "table" then
		v = spec.BState.speed
	end
	return finite(v) and math.max(v, 0) or 0
end

-- Animal VISE au saut et duree d'arc qui pose le cavalier dessus. Cible = animal non pris le plus proche DEVANT (dans
-- l'axe : ecart lateral <= zone d'accroche + pilotage en l'air atteignable), dont la rencontre (avance du cavalier =
-- avance de l'animal pendant le vol) tombe dans les bornes Flight.airBounds. Retourne (cible, duree) ou nil : sans cible,
-- le saut garde sa duree nominale (l'adaptation n'allonge ni ne raccourcit jamais un saut au-dela des bornes ; elle ne
-- deplace jamais le cavalier lateralement : viser reste au joueur).
function Flight.aim(start, specs, cfg, distMult: number?)
	local f = cfg.Flight
	local speed = finite(start.Speed) and math.max(start.Speed, 0) or 0
	if speed <= 0 or type(specs) ~= "table" or not (finite(start.X) and finite(start.Z)) then
		return nil
	end
	local lo, hi = Flight.airBounds(speed, cfg, distMult)
	local radius = Flight.radius(start.Distance or 0, cfg)
	local best, bestT, bestDz = nil, nil, math.huge
	for _, spec in ipairs(specs) do
		if not spec.Taken and finite(spec.X) and finite(spec.Z) then
			local dz = start.Z - spec.Z -- > 0 : devant (avant = -Z)
			local va = specSpeed(spec)
			if dz > 0 and dz < bestDz then
				-- rencontre : distanceAt(T) = dz + va x T, monotone (le cavalier va toujours plus vite que l'animal)
				local function gap(t)
					return Flight.distanceAt(speed, t, cfg) - dz - va * t
				end
				if gap(lo) <= 0 and gap(hi) >= 0 then
					local a, b = lo, hi
					for _ = 1, 30 do
						local m = (a + b) / 2
						if gap(m) < 0 then
							a = m
						else
							b = m
						end
					end
					local t = (a + b) / 2
					local reach = radius + f.AirSteer * math.max(0, t - f.LassoDelay) * (f.AimSteerShare or 0.5)
					if math.abs(spec.X - start.X) <= reach then
						best, bestT, bestDz = spec, t, dz
					end
				end
			end
		end
	end
	return best, bestT
end

-- Rayon de la zone d'accroche (cercle au sol sous le cavalier) : CatchRadius, diminue avec la distance parcourue
-- (difficulte progressive : 9 -> 4,5 a 2 000 m, puis lentement jusqu'au plancher RangeMin vers 8 000 m).
function Flight.radius(distance: number, cfg): number
	local f = cfg.Flight
	local d = finite(distance) and math.max(distance, 0) or 0
	local from = f.LateShrinkFrom or math.huge
	local shrink = math.min(d, from) * f.RangeShrinkPerStud + math.max(0, d - from) * (f.LateShrinkPerStud or 0)
	return math.max(f.RangeMin, f.CatchRadius - shrink)
end

-- Portee du plongeon (bouton lasso en l'air) : retrecit avec la distance dans la meme proportion que la zone d'accroche.
function Flight.diveRange(cfg, distance: number?): number
	local f = cfg.Flight
	return f.DiveRange * Flight.radius(distance or 0, cfg) / f.CatchRadius
end

-- Cible du plongeon : animal non pris le plus proche a moins de range (x multiplicateur d'espece), devant le cavalier ou en
-- dessous (au plus DiveBehind studs derriere lui ; l'avant de la piste est -Z). nil si aucun.
function Flight.diveTarget(px: number, pz: number, specs, range: number, mults, cfg)
	local behind = cfg and cfg.Flight.DiveBehind or 4
	local best, bestDist = nil, math.huge
	for _, spec in ipairs(specs) do
		if not spec.Taken and pz - spec.Z >= -behind then
			local dx, dz = spec.X - px, spec.Z - pz
			local d = math.sqrt(dx * dx + dz * dz)
			local reach = range
			local m = mults and mults[spec.Name]
			if finite(m) then
				reach = range * clamp(m, 1, Flight.RANGE_MULT_MAX)
			end
			if d <= reach and d < bestDist then
				best, bestDist = spec, d
			end
		end
	end
	return best, bestDist
end

-- Freinage au-dessus d'un animal : la vitesse est multipliee par BrakeFactor toutes les BrakeTau secondes, sans descendre
-- sous BrakeFloor x vitesse du saut (speed0) (R2 v95 : 75 %, ralentir un peu, jamais l'arret). Pur ; jamais NaN.
function Flight.brakeSpeed(speed: number, speed0: number, dt: number, cfg): number
	local f = cfg.Flight
	if not (finite(speed) and finite(speed0) and finite(dt)) or dt <= 0 then
		return finite(speed) and speed or 0
	end
	local floor = math.max(speed0, 0) * f.BrakeFloor
	if speed <= floor then
		return speed
	end
	return math.max(floor, speed * f.BrakeFactor ^ (dt / f.BrakeTau))
end

-- Temps de maintien requis pour lancer la corde : plus long pour les especes difficiles a apprivoiser.
function Flight.holdTime(animal, cfg): number
	local f = cfg.Flight
	return clamp((animal.CaptureLevel or animal.TameTime or 1) * f.HoldScale, f.HoldMin, f.HoldMax)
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
	local distMult, rangeMult, aimMult = 1, 1, 1
	if type(opts) == "table" then
		distMult = finite(opts.DistanceMult) and clamp(opts.DistanceMult, 1, Flight.DISTANCE_MULT_MAX) or 1
		rangeMult = finite(opts.RangeMult) and clamp(opts.RangeMult, 1, Flight.RANGE_MULT_MAX) or 1
		aimMult = finite(opts.AimMult) and clamp(opts.AimMult, 1, Flight.AIM_MULT_MAX) or 1
	end
	local diveMult = math.max(rangeMult, math.min(rangeMult * aimMult, Flight.RANGE_MULT_MAX))
	-- saut adaptatif (T6) : duree ajustee pour se poser sur l'animal vise (opts.Specs), dans les bornes airBounds ;
	-- sans cible (ou projection de colere : opts.NoAim) : duree nominale x avantage d'habitat
	local duration = Flight.airTime(speed, cfg) * distMult
	local aimed = nil
	if type(opts) == "table" and type(opts.Specs) == "table" and not opts.NoAim then
		local target, t = Flight.aim(start, opts.Specs, cfg, distMult)
		if target and t then
			aimed, duration = target, t
		end
	end
	return {
		Phase = "air",
		T = 0,
		Duration = duration,
		Aimed = aimed, -- animal vise au depart (nil : saut nominal)
		Peak = Flight.peak(speed, cfg),
		Speed = speed,
		X = start.X,
		Z = start.Z,
		BaseY = start.Y,
		Y = start.Y,
		Height = 0, -- hauteur au-dessus du sol/selle (collisions)
		Radius = Flight.radius(start.Distance or 0, cfg) * rangeMult, -- zone d'accroche (freinage, atterrissage)
		DiveRange = Flight.diveRange(cfg, start.Distance or 0) * diveMult, -- portee du plongeon (visee comprise)
		Speed0 = speed, -- vitesse du saut (plancher du freinage)
		-- R6 : direction coherente : la vitesse laterale d'avant-saut est conservee (bornee a AirSteer), puis pilotee
		LateralVel = finite(start.LateralVel) and clamp(start.LateralVel, -cfg.Flight.AirSteer, cfg.Flight.AirSteer)
			or 0,
		BrakeT = 0, -- freinage cumule (borne BrakeMaxTime)
		Braking = false,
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
-- Retourne la liste des evenements : Candidate (cible du plongeon changee), Brake (freinage au-dessus d'un animal, On),
-- Rope (corde lancee ; Landing = pose en fin d'arc), Captured, Missed (retombe sans animal : defaite hors tutoriel, remis en selle dans le tutoriel).
function Flight.step(state, dt: number, ctx, cfg)
	local events = {}
	local f = cfg.Flight
	if state.Phase == "done" or not finite(dt) or dt <= 0 then
		return events
	end
	state.T += dt

	local window = state.T >= f.LassoDelay and state.T <= state.Duration + f.Grace - f.LandingGuard
	if state.Phase == "air" then
		-- freinage au-dessus d'un animal (zone d'accroche) : jamais au-dessus d'un obstacle ni dans le vide
		local under = window and Flight.pickTarget(state.X, state.Z, ctx.Specs, state.Radius, ctx.RadiusMults) or nil
		local braking = under ~= nil and state.BrakeT < f.BrakeMaxTime
		if braking then
			state.BrakeT += dt
			state.Speed = Flight.brakeSpeed(state.Speed, state.Speed0, dt, cfg)
		end
		if braking ~= state.Braking then
			state.Braking = braking
			table.insert(events, { type = "Brake", On = braking })
		end
	end

	if state.Phase == "air" or state.Phase == "rope" then
		-- avance (R6) : vitesse d'avant-saut decroissante (jamais de poussee), vitesse laterale continue (pas de cassure de
		-- direction), hauteur parabolique
		state.Speed = math.max(
			Flight.dragSpeed(state.Speed, dt, cfg, state.Speed0),
			Flight.minAirSpeed(state.Speed0, cfg) -- R2 v95 : jamais sous 75 % de la vitesse d'avant-saut
		)
		state.Z -= state.Speed * dt
		local dir = finite(ctx.Dir) and clamp(ctx.Dir, -1, 1) or 0
		local lv = state.LateralVel or 0
		local want = dir * f.AirSteer
		local maxDelta = f.AirSteerAccel * dt
		lv = lv < want and math.min(want, lv + maxDelta) or math.max(want, lv - maxDelta)
		state.LateralVel = lv
		local nx = clamp(state.X + lv * dt, -cfg.FieldHalf, cfg.FieldHalf)
		if nx ~= state.X + lv * dt then
			state.LateralVel = 0 -- contre le bord : plus de glissement lateral
		end
		state.X = nx
		local u = clamp(state.T / state.Duration, 0, 1)
		state.Height = state.Peak * 4 * u * (1 - u)
		state.Y = state.BaseY + state.Height
	end

	if state.Phase == "air" then
		local candidate = nil
		if window then
			candidate = Flight.diveTarget(state.X, state.Z, ctx.Specs, state.DiveRange, ctx.RadiusMults, cfg)
		end
		if candidate ~= state.Candidate then
			state.Candidate = candidate
			table.insert(events, { type = "Candidate", Spec = candidate })
		end
		if ctx.Held and candidate then
			if candidate ~= state.HoldTarget then
				state.HoldTarget, state.HoldT = candidate, 0
				state.HoldNeeded = Flight.holdTime(ctx.Animals[candidate.Name] or {}, cfg)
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
		if state.Phase == "air" and state.T >= state.Duration then
			-- fin de l'arc : un animal dans la zone d'accroche sous le cavalier => il se pose dessus (sans rien presser)
			local landing = Flight.pickTarget(state.X, state.Z, ctx.Specs, state.Radius, ctx.RadiusMults)
			if landing then
				state.Target, state.Phase, state.Rope = landing, "rope", 0
				state.Landing = true
				table.insert(events, { type = "Rope", Spec = landing, Landing = true })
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
