-- Rules : regles pures de course WILD RUSH (vitesse, colere, saut, lasso, collisions, fin de course).
-- Aucun service Roblox, aucun Vector3 : positions en nombres. `animal` = entree d'AnimalConfig, `cfg` = GameConfig.
-- Le serveur est le seul a appeler ces regles avec des etats de confiance.

local Rules = {}

function Rules.approach(current: number, target: number, maxDelta: number): number
	if current < target then
		return math.min(target, current + maxDelta)
	end
	return math.max(target, current - maxDelta)
end

function Rules.smoothstep(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Facteur de vitesse selon la distance (GameConfig.Difficulty.SpeedModel, equilibrage v112 T5) : rampe de depart lente
-- (smoothstep Start -> RampTo sur RampEnd m), long milieu lent, puis croissance EXPONENTIELLE (ExpScale x (e^(d/ExpDist) - 1)),
-- plafonnee a FactorMax. Monotone croissante ; distance negative ou NaN = depart. Repli : ancienne table SpeedCurve.
function Rules.speedFactor(distance: number, cfg): number
	local d = (type(distance) == "number" and distance == distance) and math.max(distance, 0) or 0
	local m = cfg.Difficulty.SpeedModel
	if m then
		if d == math.huge then
			return m.FactorMax
		end
		local ramp = m.Start + (m.RampTo - m.Start) * Rules.smoothstep(d / m.RampEnd)
		local grow = m.ExpScale * (math.exp(math.min(d / m.ExpDist, 50)) - 1)
		return math.min(m.FactorMax, ramp + grow)
	end
	local curve = cfg.Difficulty.SpeedCurve
	if d <= curve[1][1] then
		return curve[1][2]
	end
	for i = 2, #curve do
		local a, b = curve[i - 1], curve[i]
		if d <= b[1] then
			return a[2] + (b[2] - a[2]) * (d - a[1]) / (b[1] - a[1])
		end
	end
	return curve[#curve][2]
end

-- Vitesse cible : base de l'animal x facteur de distance (depart lent, exponentielle tardive), jamais au-dela de MaxSpeed.
function Rules.speed(baseSpeed: number, distance: number, cfg): number
	return math.min(cfg.MaxSpeed, baseSpeed * Rules.speedFactor(distance, cfg))
end

-- Colere : monte avec le temps, plus lentement pour les animaux resistants (AngerRateMult).
-- Colere pleine = SECOUSSE (cabrage, ruade, tremblement ~ TANTRUM_TIME s) : JAMAIS une fin de course ni une ejection.
-- La jauge repart de zero et la course continue ; pas de penalite de pieces, pas d'offre de seconde chance.
-- Retourne (nouvelle colere, secousse declenchee a ce pas).
Rules.TANTRUM_TIME = 1.2 -- s : duree de la secousse (la colere reste a zero pendant ce temps)

function Rules.stepAnger(anger: number, dt: number, animal): (number, boolean)
	local value = anger + math.max(0, dt) * (animal.AngerRateMult or 1)
	if value >= animal.AngerTime then
		return 0, true
	end
	return value, false
end

-- Secousse en cours : temps restant apres dt (nil = terminee). `t` nil = aucune secousse.
function Rules.stepTantrum(t: number?, dt: number): number?
	if t == nil then
		return nil
	end
	local left = t - math.max(0, dt)
	if left <= 0 then
		return nil
	end
	return left
end

function Rules.angerRatio(anger: number, animal): number
	return math.clamp(anger / animal.AngerTime, 0, 1)
end

-- Echelle de la vitesse laterale selon la distance (Difficulty.LateralScaleMax) : racine du facteur de vitesse, bornee a
-- [1, LateralScaleMax]. Plus on va vite, plus on se deplace vite de cote (le temps de changer de couloir reste humain).
function Rules.lateralScale(distance: number, cfg): number
	return math.clamp(math.sqrt(Rules.speedFactor(distance, cfg)), 1, cfg.Difficulty.LateralScaleMax)
end

-- Deplacement lateral avec acceleration ; position bornee, vitesse annulee contre le bord. scale (facultatif) : Rules.lateralScale.
function Rules.stepLateral(x: number, vel: number, dir: number, dt: number, cfg, scale: number?): (number, number)
	local k = scale or 1
	local newVel = Rules.approach(vel, dir * cfg.LateralSpeed * k, cfg.LateralAccel * k * dt)
	local newX = x + newVel * dt
	if newX > cfg.FieldHalf then
		return cfg.FieldHalf, 0
	elseif newX < -cfg.FieldHalf then
		return -cfg.FieldHalf, 0
	end
	return newX, newVel
end

-- Saut parabolique : hauteur a l'instant t (0 hors de [0, duration]).
function Rules.jumpHeight(t: number, duration: number, peak: number): number
	if t <= 0 or t >= duration then
		return 0
	end
	local u = t / duration
	return peak * 4 * u * (1 - u)
end

-- Valeur d'une capacite de l'espece (0 si l'espece n'a pas ce type). Source unique : AnimalConfig.Capacity.
function Rules.capacityValue(animal, kind: string): number
	local c = animal and animal.Capacity
	if type(c) == "table" and c.Kind == kind and type(c.Value) == "number" then
		return c.Value
	end
	return 0
end

-- Saut : HighJump multiplie la hauteur (girafe x1,3).
function Rules.jumpPeak(animal, cfg): number
	local m = Rules.capacityValue(animal, "HighJump")
	return cfg.JumpHeight * (m > 0 and m or 1)
end

-- Chance de casser un obstacle (0 si l'espece ne casse pas).
function Rules.breakChance(animal): number
	return math.max(
		Rules.capacityValue(animal, "BreakWood"),
		Rules.capacityValue(animal, "BreakObstacle"),
		Rules.capacityValue(animal, "ChargeBreak")
	)
end

local function planarDistance(ax: number, az: number, bx: number, bz: number): number
	local dx, dz = ax - bx, az - bz
	return math.sqrt(dx * dx + dz * dz)
end

-- Duree (secondes) du ralenti visuel de decouverte, ou nil si la capture n'est pas une nouvelle espece.
-- firstInSession : premiere decouverte vue par ce client (ralenti long), sinon ralenti court.
function Rules.discoveryDuration(newSpecies: boolean, firstInSession: boolean, cfg): number?
	if not newSpecies then
		return nil
	end
	return if firstInSession then cfg.Discovery.FirstSeconds else cfg.Discovery.NextSeconds
end

-- Collision joueur / obstacle : HITBOX HONNETE (R14) = corps reel de la monture (cfg.Hitbox, a l'echelle de l'espece
-- mountDef ; sans espece : buffle de reference) contre la boite de l'obstacle, moins Tolerance. py = hauteur du saut :
-- franchi si au-dessus de H. Entrees non finies : pas de choc.
function Rules.obstacleHit(px: number, pz: number, py: number, o, cfg, mountDef: any?): boolean
	if not (type(px) == "number" and px == px and type(pz) == "number" and pz == pz and type(py) == "number") then
		return false
	end
	local h = cfg.Hitbox
	local s = mountDef and Rules.bodyScale(mountDef, cfg) or 1
	return math.abs(px - o.X) < o.W / 2 + h.BodyHalfWidth * s - h.Tolerance
		and math.abs(pz - o.Z) < o.D / 2 + h.BodyHalfLength * s - h.Tolerance
		and py < o.H
end

-- Issue d'un contact : "break" (pouvoir destruction), sinon "crash".
-- roll dans [0, 1) : chance de casse (BreakChance). Sans capacite de casse, l'espece casse toujours (Breaks).
function Rules.resolveObstacle(o, animal, roll: number?): string
	if o.Breakable and animal.Breaks then
		local chance = Rules.breakChance(animal)
		if chance <= 0 or (roll or 0) < chance then
			return "break"
		end
	end
	return "crash"
end

-- Contact avec une caisse d'argent : simple proximite, jamais un obstacle (la course continue).
function Rules.crateTouched(px: number, pz: number, c, cfg): boolean
	return planarDistance(px, pz, c.X, c.Z) < cfg.CrateRadius
end

-- MORT (regles de base, section A) : trois causes et seulement celles-la. « Boss » = le boss (un animal) a percute le
-- cavalier : cause (b). La colere ne tue jamais (secousse), une sortie, une erreur ou la fin du tutoriel non plus.
Rules.DEATHS = {
	Missed = "a", -- (a) rater un animal : retombee sans animal (hors tutoriel)
	Animal = "b", -- (b) percuter un animal sauvage sans le chevaucher
	Boss = "b", -- (b) le boss est un animal
	Obstacle = "c", -- (c) percuter un obstacle (rocher, arbre, termitiere ; les falaises sont hors de portee : FieldHalf)
}

function Rules.isDeath(reason: any): boolean
	return type(reason) == "string" and Rules.DEATHS[reason] ~= nil
end

-- Fin de course : "Obstacle" (choc), "Animal" (choc avec un animal sauvage) ou nil.
function Rules.endReason(crashed: boolean, animalHit: boolean?): string?
	if crashed then
		return "Obstacle"
	elseif animalHit then
		return "Animal"
	end
	return nil
end

local function finiteNumber(v: any): boolean
	return type(v) == "number" and v == v and v > -math.huge and v < math.huge
end

-- Echelle du corps d'une espece (hitbox) : RideHeight / reference, bornee. Buffle = 1.
function Rules.bodyScale(def, cfg): number
	local h = cfg.Hitbox
	local rh = def and def.RideHeight
	if not finiteNumber(rh) then
		return 1
	end
	return math.clamp(rh / h.ReferenceRideHeight, h.ScaleMin, h.ScaleMax)
end

-- Demi-dimensions (largeur, longueur) de la zone de choc MORTEL monture / animal sauvage : coeur des deux corps
-- (Hitbox.AnimalInnerWidth / AnimalInnerLength, zone d'acceptabilite S6 v98), moins la tolerance. Sans coefficients : 1.
function Rules.animalHitHalf(mountDef, specDef, cfg): (number, number)
	local h = cfg.Hitbox
	local ms, as = Rules.bodyScale(mountDef, cfg), Rules.bodyScale(specDef, cfg)
	local kw, kl = h.AnimalInnerWidth or 1, h.AnimalInnerLength or 1
	local halfW = (h.BodyHalfWidth * ms + h.AnimalHalfWidth * as) * kw - h.Tolerance
	local halfL = (h.BodyHalfLength * ms + h.AnimalHalfLength * as) * kl - h.Tolerance
	return halfW, halfL
end

-- Contact MORTEL monture (cavalier en selle) / animal sauvage : coeurs des deux corps (zone d'acceptabilite) ; un
-- effleurement de bord ne tue pas, un impact frontal ou central tue.
function Rules.animalHit(px: number, pz: number, mountDef, spec, specDef, cfg): boolean
	if not (finiteNumber(px) and finiteNumber(pz) and spec and finiteNumber(spec.X) and finiteNumber(spec.Z)) then
		return false
	end
	local halfW, halfL = Rules.animalHitHalf(mountDef, specDef, cfg)
	return math.abs(px - spec.X) < halfW and math.abs(pz - spec.Z) < halfL
end

-- Issue d'un contact avec un animal : "kill" (cause b), "push" (charge reussie : l'animal est ecarte) ou nil (rien).
-- ctx = { Taken, Flying, Charging, Tutorial, Scripted, Landing, Protected }.
function Rules.animalContact(ctx): string?
	if ctx.Taken or ctx.Flying or ctx.Scripted then
		return nil -- deja capture / en vol (l'atterrissage decide) / animal de la lecon
	end
	if ctx.Charging then
		return "push"
	end
	if ctx.Tutorial or ctx.Landing or ctx.Protected then
		return nil -- tutoriel : on ne perd jamais ; atterrissage en cours ; protection apres un revive
	end
	return "kill"
end

return Rules
