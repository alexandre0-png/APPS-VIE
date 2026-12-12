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

-- Vitesse cible : base de l'animal, augmentee avec la distance (plafonnee), jamais au-dela de MaxSpeed.
function Rules.speed(baseSpeed: number, distance: number, cfg): number
	local growth = math.min(cfg.SpeedGrowthMax, math.max(0, distance) * cfg.SpeedGrowthPerStud)
	return math.min(cfg.MaxSpeed, baseSpeed * (1 + growth))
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

-- Deplacement lateral avec acceleration ; position bornee, vitesse annulee contre le bord.
function Rules.stepLateral(x: number, vel: number, dir: number, dt: number, cfg): (number, number)
	local newVel = Rules.approach(vel, dir * cfg.LateralSpeed, cfg.LateralAccel * dt)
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
Rules.planarDistance = planarDistance

-- Lasso : peut-on lancer ? state = { Active, Taming, LastTame } ; now en secondes.
-- Retourne (ok, raison, distance). Raisons : "invalid", "not_active", "busy", "cooldown", "out_of_range".
function Rules.lassoCheck(
	state,
	px: number,
	pz: number,
	ax: number,
	az: number,
	now: number,
	cfg
): (boolean, string?, number)
	local dist = planarDistance(px, pz, ax, az)
	if dist ~= dist then
		return false, "invalid", 0
	end
	if not state.Active then
		return false, "not_active", dist
	end
	if state.Taming then
		return false, "busy", dist
	end
	if now - (state.LastTame or -math.huge) < cfg.LassoCooldown then
		return false, "cooldown", dist
	end
	if dist > cfg.LassoRange then
		return false, "out_of_range", dist
	end
	return true, nil, dist
end

-- Duree d'apprivoisement (secondes) : TameTime de l'espece, jamais sous MinTameTime.
function Rules.tameDuration(animal, cfg): number
	return math.max(cfg.MinTameTime, animal.TameTime * cfg.TameTimeScale)
end

-- Etat d'un apprivoisement : "broken" si le lasso est trop tendu, "done" si la duree est atteinte, sinon "progress".
function Rules.tameStep(elapsed: number, duration: number, dist: number, cfg): string
	if dist > cfg.LassoLeash then
		return "broken"
	end
	if elapsed >= duration then
		return "done"
	end
	return "progress"
end

-- Recompense : pleine a la premiere decouverte, reduite ensuite (anti-farm). Entier >= 0.
-- mult (optionnel) : multiplicateur de rarete de la variante.
function Rules.captureReward(animal, alreadyDiscovered: boolean, cfg, mult: number?): number
	local base = animal.Reward * (mult or 1)
	if alreadyDiscovered then
		return math.floor(base * cfg.RepeatRewardFactor)
	end
	return math.floor(base)
end

-- Duree (secondes) du ralenti visuel de decouverte, ou nil si la capture n'est pas une nouvelle espece.
-- firstInSession : premiere decouverte vue par ce client (ralenti long), sinon ralenti court.
function Rules.discoveryDuration(newSpecies: boolean, firstInSession: boolean, cfg): number?
	if not newSpecies then
		return nil
	end
	return if firstInSession then cfg.Discovery.FirstSeconds else cfg.Discovery.NextSeconds
end

-- Collision joueur / obstacle (boite). py = hauteur du saut : franchi si au-dessus de H.
function Rules.obstacleHit(px: number, pz: number, py: number, o, cfg): boolean
	return math.abs(px - o.X) < o.W / 2 + cfg.PlayerRadius
		and math.abs(pz - o.Z) < o.D / 2 + cfg.PlayerRadius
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

-- Fin de course : "Obstacle" (choc) ou nil. La colere pleine n'est PAS une fin de course (voir stepAnger : secousse).
function Rules.endReason(crashed: boolean): string?
	if crashed then
		return "Obstacle"
	end
	return nil
end

return Rules
