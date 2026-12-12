-- ModuleScript : ReplicatedStorage/Shared/Guard
-- Perception et état des gardiens (chien de Gus, loup de Mara, ours de Zed) : champ de vision (cône + distance), ouïe (le bruit dépend de la
-- vitesse du joueur), machine à états Patrouille / Alerte / Poursuite / Perte de cible / Retour, dégâts avec invulnérabilité courte et régénération.
-- PUR (aucun service Roblox, positions = tables { x, z }) : testé hors de Roblox. Main n'applique que ces décisions au monde.
local Guard = {}

local sqrt, acos, deg = math.sqrt, math.acos, math.deg

local function len(x, z)
	return sqrt(x * x + z * z)
end

-- Angle en degrés (0..180) entre le regard (fx, fz) et la direction (dx, dz). 0 si l'un des vecteurs est nul.
function Guard.angle(fx, fz, dx, dz)
	local a, b = len(fx, fz), len(dx, dz)
	if a < 1e-9 or b < 1e-9 then
		return 0
	end
	local c = (fx * dx + fz * dz) / (a * b)
	return deg(acos(math.max(-1, math.min(1, c))))
end

-- Le gardien g = { x, z, fx, fz } voit-il la cible t = { x, z } ? Cône de `viewAngle` degrés (total) et distance max `viewDist`.
function Guard.sees(g, t, viewDist, viewAngle)
	local dx, dz = t.x - g.x, t.z - g.z
	local d = len(dx, dz)
	if d > viewDist then
		return false
	end
	if d < 1.5 then
		return true -- collé au gardien : toujours vu
	end
	return Guard.angle(g.fx, g.fz, dx, dz) <= viewAngle / 2
end

-- Niveau de bruit (0..1) selon la vitesse : immobile = silence, marche lente = discret, course = plein bruit.
function Guard.noise(speed, cfg)
	if type(speed) ~= "number" or speed ~= speed or speed <= cfg.stillSpeed then
		return 0
	elseif speed < cfg.sneakSpeed then
		return cfg.sneakNoise
	end
	return 1
end

-- Entend-il la cible ? Rayon d'ouïe réduit proportionnellement au bruit.
function Guard.hears(dist, noise, hearRadius)
	return noise > 0 and dist <= hearRadius * noise
end

-- Perception complète : { sees, hears, dist }. g = { x, z, fx, fz }, t = { x, z, speed }, rival = { viewDist, viewAngle, hearRadius }.
function Guard.perceive(g, t, rival, cfg)
	local d = len(t.x - g.x, t.z - g.z)
	return { sees = Guard.sees(g, t, rival.viewDist, rival.viewAngle), hears = Guard.hears(d, Guard.noise(t.speed, cfg), rival.hearRadius), dist = d }
end

-- Machine à états. st = { state, timer, lost } ; percept = { sees, hears, atHome, dist } ; retourne le nouvel état (nouvelle table) et un événement
-- éventuel : "alert" (intrigué), "spotted" (poursuite), "lost" (cible perdue), "calm" (retour au calme).
--   patrol  : voit -> alert ; entend -> alert
--   alert   : s'arrête et regarde ; voit pendant alertDelay -> chase ; ne perçoit plus alertMax secondes -> return
--   chase   : voit ou entend -> poursuite continue ; ne perçoit plus -> lostChase ; trop loin (giveUpDist) -> return
--   lostChase : continue vers la dernière position connue loseDelay secondes (perte de cible), retrouve la cible -> chase, sinon -> return
--   return  : revient à la patrouille ; en route, voit -> alert
function Guard.nextState(st, dt, p, cfg)
	local s, timer, lost = st.state, st.timer or 0, st.lost or 0
	local event = nil
	if s == "patrol" then
		if p.sees or p.hears then
			s, timer, event = "alert", 0, "alert"
		end
	elseif s == "alert" then
		if p.sees then
			timer = timer + dt
			if timer >= cfg.alertDelay then
				s, timer, lost, event = "chase", 0, 0, "spotted"
			end
		elseif p.hears then
			timer = math.max(0, timer - dt * 0.25) -- bruit seul : reste méfiant mais ne poursuit pas
		else
			timer = timer + dt
			if timer >= cfg.alertMax then
				s, timer, event = "return", 0, "calm"
			end
		end
	elseif s == "chase" then
		if p.dist > cfg.giveUpDist then
			s, lost, event = "return", 0, "lost"
		elseif p.sees or p.hears then
			lost = 0
		else
			s, lost = "lostChase", 0
		end
	elseif s == "lostChase" then
		if p.sees or p.hears then
			s, lost, event = "chase", 0, "spotted"
		else
			lost = lost + dt
			if lost >= cfg.loseDelay then
				s, lost, event = "return", 0, "lost"
			end
		end
	else -- return
		if p.sees then
			s, timer, event = "alert", 0, "alert"
		elseif p.atHome then
			s, timer, event = "patrol", 0, "calm"
		end
	end
	return { state = s, timer = timer, lost = lost }, event
end

-- Vague 1 (A2-F2) : demi-tour progressif. Fait tourner la direction (fx, fz) vers (tx, tz) d'au plus `maxRad` radians ; retourne un vecteur unitaire.
-- Sans math.atan2 : angle par le produit scalaire (acos borné), sens par le produit vectoriel. Direction cible nulle ou invalide : direction actuelle.
function Guard.turn(fx, fz, tx, tz, maxRad)
	local fl, tl = len(fx, fz), len(tx, tz)
	if type(maxRad) ~= "number" or maxRad ~= maxRad or maxRad < 0 then
		maxRad = 0
	end
	if fl < 1e-6 then
		if tl < 1e-6 then
			return 1, 0
		end
		return tx / tl, tz / tl
	end
	fx, fz = fx / fl, fz / fl
	if tl < 1e-6 then
		return fx, fz
	end
	tx, tz = tx / tl, tz / tl
	local dot = math.max(-1, math.min(1, fx * tx + fz * tz))
	local ang = math.acos(dot)
	if ang <= maxRad then
		return tx, tz
	end
	local cross = fx * tz - fz * tx
	local a = (cross >= 0 and 1 or -1) * maxRad
	if cross == 0 and dot < 0 then
		a = maxRad -- demi-tour exact : sens arbitraire mais stable
	end
	local c, s = math.cos(a), math.sin(a)
	return fx * c - fz * s, fx * s + fz * c
end

-- Vague 1 (A2-F1) : patrouille à points de passage avec pauses (états « walk » et « idle »), sans motif répétitif.
-- pt = { mode, goal, idle, scan, last } (modifiée en place) ; x = abscisse actuelle ; cx, half = poste et demi-longueur ; r = nombre dans [0, 1) ;
-- cfg = { idleMin, idleMax, minLeg, arrive }. Retourne (mode, goal) : « walk » vers goal, ou « idle » (regarde autour, ne bouge pas).
-- Garanties (testées) : goal toujours dans [cx - half, cx + half], deux points successifs à au moins minLeg x half l'un de l'autre, pause bornée.
function Guard.patrolStep(pt, dt, x, cx, half, r, cfg)
	half = math.max(0, half)
	local lo, hi = cx - half, cx + half
	if pt.mode ~= "walk" and pt.mode ~= "idle" then
		pt.mode, pt.goal, pt.idle, pt.scan = "walk", nil, 0, 0
	end
	local function newGoal()
		local leg = (cfg.minLeg or 0.4) * half * 2
		local g = lo + r * (hi - lo)
		if math.abs(g - x) < leg then -- trop près : on part du côté où il y a le plus de place (au moins `leg` plus loin)
			if x - lo > hi - x then
				g = lo + r * math.max(0, x - leg - lo)
			else
				g = x + leg + r * math.max(0, hi - x - leg)
			end
		end
		return math.max(lo, math.min(hi, g))
	end
	if pt.mode == "idle" then
		pt.idle = pt.idle - dt
		pt.scan = (pt.scan or 0) + dt
		if pt.idle <= 0 then
			pt.mode, pt.goal, pt.scan = "walk", newGoal(), 0
		end
		return pt.mode, pt.goal
	end
	if type(pt.goal) ~= "number" or pt.goal < lo or pt.goal > hi then
		pt.goal = newGoal()
	end
	if math.abs(pt.goal - x) <= (cfg.arrive or 0.5) then
		pt.last = pt.goal
		pt.mode = "idle"
		pt.idle = (cfg.idleMin or 1.5) + r * ((cfg.idleMax or 3) - (cfg.idleMin or 1.5))
		pt.scan = 0
	end
	return pt.mode, pt.goal
end

-- Regard d'un gardien à l'arrêt (pause de patrouille ou enquête) : balaie ±`amp` radians autour de la direction (fx, fz), période ~3 s.
function Guard.scanLook(fx, fz, t, amp)
	local a = math.sin(t * 2.1) * (amp or 0.7)
	local c, s = math.cos(a), math.sin(a)
	return fx * c - fz * s, fx * s + fz * c
end

-- Alarme du nid (cour de Zed, lot 8A) : l'ours réveillé passe directement en poursuite du voleur (nouvelle table d'état).

function Guard.charge(_st)
	return { state = "chase", timer = 0, lost = 0 }
end

-- Dégâts : retourne (nouveaux points de vie, touché ?, invulnérabilité restante). Pendant l'invulnérabilité ou si hp <= 0 : aucun dégât.
function Guard.applyDamage(hp, damage, iframes, cfg)
	if iframes > 0 or hp <= 0 or damage <= 0 then
		return hp, false, iframes
	end
	return math.max(0, hp - damage), true, cfg.iframes
end

-- Régénération : après regenDelay secondes sans coup, regenPerSec par seconde (baseRegen par seconde dans la base du joueur). Plafonnée à maxHp.
-- Ramène (x, z) dans le disque de centre (cx, cz) et de rayon `radius` (territoire : le gardien ne quitte jamais son plateau ni ne traverse la douve).
function Guard.clampToDisc(x, z, cx, cz, radius)
	local dx, dz = x - cx, z - cz
	local d = len(dx, dz)
	if d <= radius or d < 1e-9 then
		return x, z
	end
	return cx + dx / d * radius, cz + dz / d * radius
end

-- Détection d'un gardien bloqué : `tr` = { t = 0 } conservé par gardien. Renvoie true quand il devrait bouger (want) mais avance de moins de cfg.stuckSpeed studs/s
-- depuis cfg.stuckSeconds secondes ; tout mouvement ou toute immobilité voulue (alerte) remet le compteur à zéro.
function Guard.stuckStep(tr, dt, moved, want, cfg)
	if not want or moved > cfg.stuckSpeed * dt then
		tr.t = 0
		return false
	end
	tr.t = tr.t + dt
	if tr.t >= cfg.stuckSeconds then
		tr.t = 0
		return true
	end
	return false
end

-- Pose de marche procédurale : rebond vertical et roulis en marchant (selon la vitesse), respiration à l'arrêt. `t` en secondes. Retourne (y, roulis en radians).
function Guard.walkPose(t, speed)
	if speed > 0.5 then
		local ph = t * speed * 0.9
		return math.abs(math.sin(ph)) * math.min(0.35, 0.04 * speed), math.sin(ph) * 0.06
	end
	return math.sin(t * 2) * 0.04, 0
end

-- Vigilance d'un territoire (Config.VIGILANCE) : `steals` = horodatages (s) des vols réussis dans CE territoire. Bonus de vue et d'ouïe = perSteal par vol
-- des `window` dernières secondes, plafonné à `max` ; retour à zéro `decay` secondes après le dernier vol. Retourne un nombre (0 .. max).
function Guard.vigilance(steals, now, cfg)
	local last, n = nil, 0
	for _, t in ipairs(steals) do
		if t <= now then
			if now - t <= cfg.window then
				n = n + 1
			end
			if last == nil or t > last then
				last = t
			end
		end
	end
	if last == nil or now - last >= cfg.decay then
		return 0
	end
	return math.min(cfg.max, n * cfg.perSteal)
end

-- Retire les vols trop anciens pour compter (hors de la fenêtre) : la liste ne grossit jamais. Retourne la nouvelle liste.
function Guard.vigilancePrune(steals, now, cfg)
	local out = {}
	for _, t in ipairs(steals) do
		if now - t <= cfg.window then
			out[#out + 1] = t
		end
	end
	return out
end

-- Réglages de perception majorés par la vigilance (vue et ouïe x (1 + bonus)) ; l'angle de vue ne change pas. Nouvelle table.
function Guard.boosted(rival, bonus)
	return { viewDist = rival.viewDist * (1 + bonus), viewAngle = rival.viewAngle, hearRadius = rival.hearRadius * (1 + bonus) }
end

function Guard.regen(hp, sinceHit, dt, atBase, cfg)
	if hp <= 0 or hp >= cfg.maxHp then
		return math.min(hp, cfg.maxHp)
	end
	local rate = atBase and cfg.baseRegen or (sinceHit >= cfg.regenDelay and cfg.regenPerSec or 0)
	return math.min(cfg.maxHp, hp + rate * dt)
end

return Guard
