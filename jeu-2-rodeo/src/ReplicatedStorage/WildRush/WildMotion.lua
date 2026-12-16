-- WildMotion : mouvement CONTINU des animaux sauvages (regles R2, R3 ; logique PURE, Lune).
-- Mesures des videos de reference (audit-final/J) : tous les animaux courent dans le sens du joueur, a 10-30 % de sa
-- vitesse (mesure indirecte, +/- 50 % relatif : buffle ~6 m/s, elephant ~9 m/s pour un cavalier a 16-34 m/s), avec une
-- legere derive laterale ; aucun ne fuit, n'esquive ni ne fonce vers le joueur, aucun n'est immobile.
-- Retours v95 (R1) : « un peu trop lents » en Studio : 20-45 % (haut de la fourchette mesuree, marge d'erreur comprise).
-- Retours v103 : « juste un peu trop lents AU DEPART » : facteur de depart x1,4 -> x1 a 500 m (earlyBoost).
-- Etat par animal (table simple, modifiee sur place par step) :
--   x, z : position (repere piste, avant = -Z) ; frac : fraction de la vitesse du joueur (par individu, groupe proche) ;
--   cx : centre de la derive ; amp / period / phase : derive sinusoidale douce ; t : horloge propre ;
--   flyer : oiseau (altitude, tangage, traversee en diagonale) ; dir : sens de la traversee ; alt : altitude.
-- Le joueur n'apparait JAMAIS dans step : aucune reaction possible a sa position (pas d'esquive, pas de fuite).
-- Seuls les obstacles (contournement doux) et les autres animaux (pas de chevauchement) modifient la trajectoire.
local WildMotion = {}

WildMotion.CONFIG = {
	FracMin = 0.20, -- vitesse propre = frac x vitesse du joueur (mesure J : 10-30 % +/- 50 % ; retours v95 : 20-45 %)
	FracMax = 0.45,
	MinSpeed = 3, -- studs/s : jamais immobile, meme si le joueur est lent
	GroupJitter = 0.04, -- ecart de frac entre membres d'un meme groupe (vitesses differentes, groupe qui reste lache)
	DriftAmp = { 1.2, 3.5 }, -- derive laterale (studs)
	DriftPeriod = { 3.5, 7 }, -- s
	MaxLateral = 4, -- studs/s : derive toujours douce
	XHalf = 19.5, -- bornes laterales (= Behaviour.bounds, en deca des falaises : Canyon.WallMin = 29)
	-- oiseaux (R3)
	FlyAlt = { 10, 16 }, -- altitude (studs)
	FlyBob = 0.8, -- oscillation verticale (studs)
	FlyBobHz = 0.6,
	FlyPitch = 0.12, -- tangage (rad)
	FlyDiagonal = 5, -- studs/s : traversee en diagonale
	-- contournement des obstacles (jamais du joueur)
	AvoidAhead = 24,
	AvoidLateral = 9, -- studs/s : ecart plus franc pour contourner (toujours borne)
	AvoidClear = 5.5, -- demi-largeur a degager (obstacle 3 + corps 2 + marge)
	-- separation entre animaux
	Gap = 9, -- un animal ne rattrape jamais un autre a moins de 9 studs dans le meme axe
	GapLateral = 5,
	-- DEPART PLUS VIF (retours v103 : « juste un peu trop lents AU DEPART, sinon ca va ») : au debut de la course, le joueur
	-- est lent (Difficulty.SpeedCurve 0,6 -> 0,88 a 450 m) et les sauvages, a 20-45 % de cette vitesse, paraissaient presque
	-- immobiles. Facteur multiplie a la fraction : EarlyBoost a 0 m, retombe en douceur (smoothstep) a x1 a EarlyFadeEnd m ;
	-- au-dela, les bandes SpeciesBand (20-45 %) sont inchangees. Le meme facteur pour toutes les especes : l'ordre des allures
	-- (zebre < buffle < autruche...) est conserve a toute distance.
	EarlyBoost = 1.4,
	EarlyFadeEnd = 500,
	-- PLANCHER DE RATTRAPAGE : le joueur va toujours au moins 1,25 x plus vite que l'animal le plus rapide (des qu'il roule a
	-- plus de MinSpeed x 1,25 ; en dessous, a l'arret du tutoriel, les sauvages gardent MinSpeed : regle R2, jamais immobiles).
	PlayerMinRatio = 1.25,
}
local C = WildMotion.CONFIG

-- ALLURE PAR ESPECE (retours v98 S10 « le zebre va trop vite », recherche S12) : bande { min, max } de la fraction de la
-- vitesse du joueur, TOUJOURS dans l'enveloppe FracMin..FracMax (20-45 %). Avant, l'allure suivait la vitesse MONTEE de
-- l'espece (Speed / 40 : zebre 48 -> x1,2, donc parmi les plus rapides). Le jeu de reference (Rodeo Stampedia, fiches
-- « Behaviour / Wild ») decrit l'allure SAUVAGE : buffle « relativement lent », zebre « lent », elephant « lent, rare »,
-- girafe « lente », autruche « marche » puis tres rapide montee (on la garde un peu plus vive, demande S10), lion « allure
-- moyenne ». Buffle = reference (milieu de l'enveloppe) ; zebre nettement plus lent ; gros animaux plus lents ; coureurs
-- (autruche, guepard) et predateurs plus vifs. Especes absentes : ancienne regle (vitesse montee / 40, bornee 0,8-1,25).
WildMotion.SpeciesBand = {
	Buffalo = { 0.27, 0.37 }, -- reference
	Zebra = { 0.20, 0.28 }, -- S10 : plus lent que le buffle (moyenne 0,24 < 0,32)
	Elephant = { 0.20, 0.26 }, -- lourd, lent
	Giraffe = { 0.21, 0.29 },
	Hippo = { 0.20, 0.27 },
	Rhino = { 0.22, 0.30 },
	Ostrich = { 0.36, 0.45 }, -- coureur : plus rapide que le buffle
	Cheetah = { 0.38, 0.45 },
	Hyena = { 0.30, 0.40 },
	Lion = { 0.32, 0.42 }, -- « allure moyenne » : un peu plus vif que les herbivores
	Leopard = { 0.32, 0.42 },
	Flamingo = { 0.24, 0.32 },
}

-- Bande d'allure { min, max } d'une espece (nil = ancienne regle).
function WildMotion.band(species: string?)
	return species and WildMotion.SpeciesBand[species] or nil
end

local MOD = 2147483647

local function rand01(seed: number, salt: number): number
	local s = (math.floor(math.abs(seed)) % MOD) * 16807 + salt * 7919 + 13
	s = s % MOD
	s = (s * 48271) % MOD
	s = (s * 48271) % MOD
	return s / MOD
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- Etat initial. seed = graine stable de l'animal (partie + identifiant) ; groupSeed (optionnel) = graine du groupe : les
-- membres d'un groupe ont des vitesses proches mais differentes. Species (optionnel) : allure propre (SpeciesBand, S10) ;
-- sinon SpeedRatio (optionnel) : vitesse montee de l'espece / 40 (ancienne regle).
function WildMotion.newState(seed: number, x: number, z: number, opts)
	opts = opts or {}
	local base = rand01(opts.GroupSeed or seed, 1)
	local band = WildMotion.band(opts.Species)
	local frac
	if band then
		-- allure propre a l'espece (S10) ; le petit ecart entre membres d'un groupe reste dans la bande
		frac = lerp(band[1], band[2], base) + (rand01(seed, 2) * 2 - 1) * C.GroupJitter * 0.5
		frac = math.clamp(frac, math.max(band[1], C.FracMin), math.min(band[2], C.FracMax))
	else
		frac = lerp(C.FracMin, C.FracMax, base) * math.clamp(opts.SpeedRatio or 1, 0.8, 1.25)
		frac += (rand01(seed, 2) * 2 - 1) * C.GroupJitter
		frac = math.clamp(frac, C.FracMin, C.FracMax)
	end
	local st = {
		x = math.clamp(x, -C.XHalf, C.XHalf),
		z = z,
		cx = math.clamp(x, -C.XHalf, C.XHalf),
		frac = frac,
		amp = lerp(C.DriftAmp[1], C.DriftAmp[2], rand01(seed, 3)),
		period = lerp(C.DriftPeriod[1], C.DriftPeriod[2], rand01(seed, 4)),
		phase = rand01(seed, 5) * math.pi * 2,
		t = 0,
		speed = 0,
		vx = 0,
		flyer = opts.Flyer == true,
		alt = 0,
		pitch = 0,
		dir = rand01(seed, 6) < 0.5 and -1 or 1,
	}
	if st.flyer then
		st.baseAlt = lerp(C.FlyAlt[1], C.FlyAlt[2], rand01(seed, 7))
		st.alt = st.baseAlt
	end
	return st
end

-- Facteur de depart (retours v103) : EarlyBoost a 0 m -> 1 a EarlyFadeEnd m (smoothstep), 1 au-dela ou si distance absente.
function WildMotion.earlyBoost(distance: number?): number
	if type(distance) ~= "number" or distance ~= distance then
		return 1
	end
	local u = math.clamp(distance / C.EarlyFadeEnd, 0, 1)
	local s = u * u * (3 - 2 * u)
	return C.EarlyBoost + (1 - C.EarlyBoost) * s
end

-- Vitesse propre (studs/s) pour une vitesse de joueur donnee. boost (optionnel) : facteur de depart (earlyBoost). Jamais
-- au-dela de vitesse du joueur / PlayerMinRatio (rattrapage toujours possible), jamais sous MinSpeed.
function WildMotion.forwardSpeed(st, playerSpeed: number, boost: number?): number
	local p = (type(playerSpeed) == "number" and playerSpeed == playerSpeed) and math.max(playerSpeed, 0) or 0
	local b = (type(boost) == "number" and boost == boost) and math.clamp(boost, 1, C.EarlyBoost) or 1
	return math.max(C.MinSpeed, math.min(st.frac * b * p, p / C.PlayerMinRatio))
end

-- Avance d'un pas. obstacles (optionnel) : liste { X, Z, W, Destroyed } proches ; cap (optionnel) : vitesse maxi imposee par
-- la separation (animal plus lent juste devant). Ne lit JAMAIS la position du joueur.
function WildMotion.step(st, dt: number, playerSpeed: number, obstacles, cap, boost: number?)
	if type(dt) ~= "number" or dt ~= dt or dt <= 0 then
		return st
	end
	dt = math.min(dt, 0.25)
	st.t += dt
	local v = WildMotion.forwardSpeed(st, playerSpeed, boost)
	if cap and cap < v then
		v = math.max(C.MinSpeed, cap)
	end
	st.speed = v
	st.z -= v * dt
	if st.flyer then
		-- traversee en diagonale : le centre glisse d'un bord a l'autre
		st.cx += st.dir * C.FlyDiagonal * dt
		if st.cx >= C.XHalf then
			st.cx, st.dir = C.XHalf, -1
		elseif st.cx <= -C.XHalf then
			st.cx, st.dir = -C.XHalf, 1
		end
		st.alt = st.baseAlt + math.sin(st.t * math.pi * 2 * C.FlyBobHz + st.phase) * C.FlyBob
		st.pitch = math.cos(st.t * math.pi * 2 * C.FlyBobHz + st.phase) * C.FlyPitch
	else
		-- contournement doux : un obstacle juste devant dans l'axe decale le centre de derive
		for _, o in ipairs(obstacles or {}) do
			if not o.Destroyed then
				local ahead = st.z - o.Z -- > 0 : obstacle devant (avant = -Z)
				local half = (o.W or 6) / 2 + 2.5
				if ahead > 0 and ahead < C.AvoidAhead and math.abs(st.x - o.X) < half then
					local side = st.x >= o.X and 1 or -1
					if math.abs(o.X + side * (half + 0.5)) > C.XHalf then
						side = -side
					end
					st.cx = math.clamp(o.X + side * (half + 0.5), -C.XHalf, C.XHalf)
					st.avoidT = 0.6
				end
			end
		end
	end
	local target = st.cx + (st.flyer and 0 or st.amp * math.sin(st.t * math.pi * 2 / st.period + st.phase))
	target = math.clamp(target, -C.XHalf, C.XHalf)
	local lat = C.MaxLateral
	if st.avoidT and st.avoidT > 0 then
		st.avoidT -= dt
		lat = C.AvoidLateral
		target = st.cx -- pendant le contournement, pas de derive
	end
	local dx = math.clamp(target - st.x, -lat * dt, lat * dt)
	if st.flyer then
		dx = math.clamp(target - st.x, -(C.FlyDiagonal + 1) * dt, (C.FlyDiagonal + 1) * dt)
	end
	st.vx = dx / dt
	st.x = math.clamp(st.x + dx, -C.XHalf, C.XHalf)
	return st
end

-- Separation : pour chaque animal, vitesse maxi = celle de l'animal juste devant dans son axe (a moins de Gap), pour qu'aucun
-- ne rattrape ni ne traverse un autre. states : liste d'etats ; renvoie { [etat] = cap }. O(n^2), n <= 40.
function WildMotion.caps(states, playerSpeed: number, boost: number?)
	local out = {}
	for _, a in ipairs(states) do
		for _, b in ipairs(states) do
			if a ~= b and not a.flyer and not b.flyer then
				local ahead = a.z - b.z -- > 0 : b devant a
				if ahead > 0 and ahead < C.Gap and math.abs(a.x - b.x) < C.GapLateral then
					local vb = WildMotion.forwardSpeed(b, playerSpeed, boost)
					if out[b] then
						vb = math.min(vb, out[b])
					end
					local cap = vb * (ahead < C.Gap * 0.8 and 0.9 or 1)
					if not out[a] or cap < out[a] then
						out[a] = cap
					end
				end
			end
		end
	end
	return out
end

-- Vitesse d'animation (0..1, meme echelle que la monture : vitesse / MaxSpeed) : la cadence suit la vitesse reelle.
function WildMotion.animSpeed(st, maxSpeed: number): number
	return math.clamp((st.speed or 0) / math.max(maxSpeed or 80, 1), 0, 1)
end

return WildMotion
