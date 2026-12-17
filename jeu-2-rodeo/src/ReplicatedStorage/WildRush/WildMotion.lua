-- WildMotion : mouvement CONTINU des animaux sauvages (regles R2, R3 ; logique PURE, Lune).
-- Mesures des videos de reference (audit-final/J) : tous les animaux courent dans le sens du joueur, a 10-30 % de sa
-- vitesse (mesure indirecte, +/- 50 % relatif : buffle ~6 m/s, elephant ~9 m/s pour un cavalier a 16-34 m/s), avec une
-- legere derive laterale ; aucun ne fuit, n'esquive ni ne fonce vers le joueur, aucun n'est immobile.
-- Retours v95 (R1) : « un peu trop lents » en Studio : 20-45 % (haut de la fourchette mesuree, marge d'erreur comprise).
-- Retours v103 : « juste un peu trop lents AU DEPART » : facteur de depart (earlyBoost ; x1,25 -> x1 a 400 m depuis v112).
-- Etat par animal (table simple, modifiee sur place par step) :
--   x, z : position (repere piste, avant = -Z) ; frac : fraction de la vitesse du joueur (par individu, groupe proche) ;
--   cx : centre de la derive ; amp / period / phase : derive sinusoidale douce ; t : horloge propre ;
--   flyer : oiseau (altitude, tangage, traversee en diagonale) ; dir : sens de la traversee ; alt : altitude.
-- Le joueur n'apparait JAMAIS dans step : aucune reaction possible a sa position (pas d'esquive, pas de fuite).
-- Seuls les obstacles (contournement doux) et les autres animaux (pas de chevauchement) modifient la trajectoire.
local WildMotion = {}

WildMotion.CONFIG = {
	FracMin = 0.20, -- vitesse propre = frac x vitesse du joueur (mesure J : 10-30 % +/- 50 % ; retours v95 : 20-45 %)
	FracMax = 0.50, -- equilibrage v112 (T3) : enveloppe relevee a 50 % pour les coureurs (joueur toujours >= 1,25x)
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
	-- contournement des obstacles (jamais du joueur). Equilibrage v112 (T7 « les animaux traversent les obstacles ») :
	-- l'anticipation depend de la vitesse (AvoidAhead + AvoidTime x vitesse), la cible laterale est une position LIBRE de
	-- tous les obstacles devant (pas seulement du premier), et deux garde-fous durs : aucun pas lateral vers un obstacle
	-- touche, et un animal coince S'ARRETE a StopMargin de l'obstacle (exception a MinSpeed) au lieu de le traverser.
	AvoidAhead = 24,
	AvoidTime = 0.9, -- s d'anticipation en plus (a 58 studs/s : ~76 studs devant)
	AvoidLateral = 9, -- studs/s : ecart plus franc pour contourner (toujours borne)
	AvoidClear = 5.5, -- demi-largeur a degager (obstacle 3 + corps 2 + marge)
	AvoidMargin = 0.6, -- marge laterale visee autour de la boite de l'obstacle (studs)
	StopMargin = 0.3, -- distance d'arret derriere un obstacle infranchissable (studs)
	BodyHalfWidth = 1.3, -- corps de l'animal (= GameConfig.Hitbox.AnimalHalfWidth, a l'echelle de l'espece : opts.Scale)
	BodyHalfLength = 2.0,
	-- separation entre animaux
	Gap = 9, -- un animal ne rattrape jamais un autre a moins de 9 studs dans le meme axe
	GapLateral = 5,
	-- DEPART PLUS VIF (retours v103 : « juste un peu trop lents AU DEPART, sinon ca va ») : au debut de la course, le joueur
	-- est lent (Difficulty.SpeedModel : 0,6 au depart) et les sauvages, a 20-45 % de cette vitesse, paraissaient presque
	-- immobiles. Facteur multiplie a la fraction : EarlyBoost a 0 m, retombe en douceur (smoothstep) a x1 a EarlyFadeEnd m ;
	-- au-dela, les bandes SpeciesBand (20-45 %) sont inchangees. Le meme facteur pour toutes les especes : l'ordre des allures
	-- (zebre < buffle < autruche...) est conserve a toute distance.
	-- Equilibrage v112 (T5) : le joueur atteint sa vitesse de base plus tot (~450 m, courbe exponentielle) : facteur adouci
	-- (x1,4 -> x1,25) et retombe a x1 des 400 m.
	EarlyBoost = 1.25,
	EarlyFadeEnd = 400,
	-- PLANCHER DE RATTRAPAGE : le joueur va toujours au moins 1,25 x plus vite que l'animal le plus rapide (des qu'il roule a
	-- plus de MinSpeed x 1,25 ; en dessous, a l'arret du tutoriel, les sauvages gardent MinSpeed : regle R2, jamais immobiles).
	PlayerMinRatio = 1.25,
}
local C = WildMotion.CONFIG

-- ALLURE PAR ESPECE (retours v98 S10, recherche S12 ; EQUILIBRAGE v112 T3 « le zebre est trop rapide, le buffle trop
-- lent ») : bande { min, max } de la fraction de la vitesse du joueur, TOUJOURS dans l'enveloppe FracMin..FracMax (20-50 %).
-- Le jeu de reference (Rodeo Stampedia, fiches « Behaviour / Wild ») decrit l'allure SAUVAGE par famille ; aucun chiffre
-- n'est publie, les bandes sont relatives au buffle (reference, releve a 30-40 %) :
--   * lourds (elephant, hippopotame, rhinoceros, morse, tortue, yack, bison, boeuf musque, panda, gorille, crocodile,
--     anaconda) : 20-28 % ;
--   * herbivores moyens et petits (zebre « lent », girafe « lente », lama, chameau, chevre, phoque, pingouins, singe, coq,
--     pangolin, sanglier) : 22-32 % ; le ZEBRE est le plus lent des herbivores de la Savane (22-28 %, nettement sous le
--     buffle) ;
--   * buffle (reference « relativement lent » mais vif au depart) : 30-40 % ;
--   * predateurs et felins (lion « allure moyenne », leopard, tigre, jaguar, lynx, ours, ours polaire, hyene, loup,
--     renards) : 34-44 % ;
--   * coureurs (autruche, guepard, cheval, cerf, renne, elan, lievre, kirin) : 40-50 % ;
--   * oiseaux en vol (vautour, flamant, perroquet, toucan, aigle, harfang, grue) : 30-42 % ;
--   * fantastiques (minotaure, hydre, dragon) : 32-42 %.
-- Especes absentes : ancienne regle (vitesse montee / 40, bornee 0,8-1,25).
local HEAVY, GRAZER, PREDATOR, RUNNER, BIRD, MYTH =
	{ 0.20, 0.28 }, { 0.22, 0.32 }, { 0.34, 0.44 }, { 0.40, 0.50 }, { 0.30, 0.42 }, { 0.32, 0.42 }
WildMotion.SpeciesBand = {
	-- Savane
	Buffalo = { 0.30, 0.40 }, -- reference (T3 : « trop lent », releve de 27-37 %)
	Zebra = { 0.22, 0.28 }, -- T3 : « trop rapide » : nettement plus lent que le buffle
	Elephant = HEAVY,
	Giraffe = GRAZER,
	Ostrich = RUNNER,
	Hyena = PREDATOR,
	Lion = PREDATOR,
	Leopard = PREDATOR,
	Cheetah = { 0.42, 0.50 }, -- le plus rapide de la Savane
	Vulture = BIRD,
	Flamingo = BIRD,
	-- Jungle
	Gorilla = HEAVY,
	Crocodile = HEAVY,
	Boar = GRAZER,
	Parrot = BIRD,
	Toucan = BIRD,
	Hippo = HEAVY,
	Tiger = PREDATOR,
	Rhino = HEAVY,
	Jaguar = PREDATOR,
	Anaconda = HEAVY,
	-- Montagnes glacees
	Goat = GRAZER,
	Llama = GRAZER,
	Fox = PREDATOR,
	Wolf = PREDATOR,
	Yak = HEAVY,
	Moose = RUNNER,
	Bison = HEAVY,
	Lynx = PREDATOR,
	Bear = PREDATOR,
	Eagle = BIRD,
	-- Terrains polaires
	Seal = GRAZER,
	Reindeer = RUNNER,
	ArcticFox = PREDATOR,
	Hare = RUNNER,
	Walrus = HEAVY,
	KingPenguin = GRAZER,
	MuskOx = HEAVY,
	SnowOwl = BIRD,
	EmperorPenguin = GRAZER,
	PolarBear = PREDATOR,
	-- Antique
	Deer = RUNNER,
	Tortoise = HEAVY,
	Minotaur = MYTH,
	Hydra = MYTH,
	Horse = RUNNER,
	Camel = GRAZER,
	Monkey = GRAZER,
	Rooster = GRAZER,
	Crane = BIRD,
	Pangolin = GRAZER,
	Panda = HEAVY,
	Kirin = RUNNER,
	ChineseDragon = MYTH,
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
	local scale = (type(opts.Scale) == "number" and opts.Scale == opts.Scale) and math.clamp(opts.Scale, 0.5, 2) or 1
	local st = {
		halfW = C.BodyHalfWidth * scale, -- corps (evitement des obstacles, T7)
		halfL = C.BodyHalfLength * scale,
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

-- Boite de l'animal (centre x, z) en contact avec l'obstacle o ? (corps st.halfW / st.halfL ; inegalites strictes)
local function touches(st, x: number, z: number, o): boolean
	return not o.Destroyed
		and math.abs(x - o.X) < (o.W or 6) / 2 + (st.halfW or C.BodyHalfWidth)
		and math.abs(z - o.Z) < (o.D or 6) / 2 + (st.halfL or C.BodyHalfLength)
end
WildMotion.touches = touches

-- Position laterale libre la plus proche de x pour tous les obstacles de la bande [zFar, zNear] (devant l'animal), avec
-- AvoidMargin ; nil si aucune.
local function freeX(st, x: number, zNear: number, zFar: number, obstacles): number?
	local hw = st.halfW or C.BodyHalfWidth
	local best, bestD = nil, math.huge
	for i = -80, 80 do
		local cx = i * 0.25
		if math.abs(cx) <= C.XHalf and math.abs(cx - x) < bestD then
			local clear = true
			for _, o in ipairs(obstacles) do
				if not o.Destroyed and o.Z + (o.D or 6) / 2 > zFar and o.Z - (o.D or 6) / 2 < zNear then
					if math.abs(cx - o.X) < (o.W or 6) / 2 + hw + C.AvoidMargin then
						clear = false
						break
					end
				end
			end
			if clear then
				best, bestD = cx, math.abs(cx - x)
			end
		end
	end
	return best
end

-- Avance d'un pas. obstacles (optionnel) : liste { X, Z, W, D, Destroyed } proches ; cap (optionnel) : vitesse maxi imposee
-- par la separation (animal plus lent juste devant). Ne lit JAMAIS la position du joueur.
-- GARANTIE (T7) : un animal au sol qui ne touche aucun obstacle avant le pas n'en touche aucun apres (pas lateral refuse
-- s'il cree un contact, avance bornee a la ligne d'arret de l'obstacle le plus proche dans son axe).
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
	obstacles = obstacles or {}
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
		-- contournement : un obstacle devant dans l'axe (anticipation proportionnelle a la vitesse) => cible laterale libre
		local hl = st.halfL or C.BodyHalfLength
		local look = C.AvoidAhead + C.AvoidTime * v
		local blocked = false
		for _, o in ipairs(obstacles) do
			if not o.Destroyed then
				local ahead = st.z - o.Z -- > 0 : obstacle devant (avant = -Z)
				local half = (o.W or 6) / 2 + (st.halfW or C.BodyHalfWidth) + C.AvoidMargin * 0.5
				if ahead > -((o.D or 6) / 2 + hl) and ahead < look + (o.D or 6) / 2 and math.abs(st.x - o.X) < half then
					blocked = true
					break
				end
			end
		end
		if blocked then
			local fx = freeX(st, st.x, st.z + hl, st.z - look - hl, obstacles)
			if fx then
				st.cx = fx
			end
			st.avoidT = 0.6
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
	local nx = math.clamp(st.x + dx, -C.XHalf, C.XHalf)
	local nz = st.z - v * dt
	if not st.flyer then
		-- garde-fou 1 : jamais de pas lateral qui cree un contact (obstacle a cote)
		for _, o in ipairs(obstacles) do
			if touches(st, nx, st.z, o) and not touches(st, st.x, st.z, o) then
				nx = st.x
				break
			end
		end
		-- garde-fou 2 : un obstacle dans l'axe => arret a sa ligne d'arret (jamais au travers)
		local hl = st.halfL or C.BodyHalfLength
		local free = nz
		for _, o in ipairs(obstacles) do
			if not o.Destroyed and math.abs(nx - o.X) < (o.W or 6) / 2 + (st.halfW or C.BodyHalfWidth) then
				local stop = o.Z + (o.D or 6) / 2 + hl
				if st.z >= stop - 1e-9 and nz < stop + C.StopMargin then
					nz = math.min(st.z, math.max(nz, stop + C.StopMargin))
				end
			end
		end
		st.stopped = nz > free + 1e-9 -- coince derriere un obstacle (la separation en tient compte)
	end
	st.vx = (nx - st.x) / dt
	st.speed = (st.z - nz) / dt
	st.x, st.z = nx, nz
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
					if b.stopped then
						vb = math.min(vb, b.speed or vb) -- animal devant arrete par un obstacle (T7)
					end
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

return WildMotion
