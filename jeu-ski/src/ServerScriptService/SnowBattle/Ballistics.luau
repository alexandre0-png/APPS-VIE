-- Ballistics : trajectoire d'une boule de neige (gravité + amortissement), dégâts selon la distance. Logique pure.
-- Les clients rejouent la même formule à partir de (origine, vitesse) pour l'affichage ; seul le serveur décide des touches.

local Ballistics = {}

Ballistics.MaxSubstep = 1 / 60

-- Vitesse initiale d'un tir. dir = vecteur unitaire, charge ∈ [0, 1].
function Ballistics.launchVelocity(dir, charge: number, cfg)
	local speed = cfg.MinSpeed + (cfg.MaxSpeed - cfg.MinSpeed) * math.clamp(charge, 0, 1)
	return { X = dir.X * speed, Y = dir.Y * speed, Z = dir.Z * speed }
end

-- Avance de dt secondes (intégration semi-implicite). Retourne la nouvelle position ; modifie vel en place.
function Ballistics.advance(pos, vel, dt: number, cfg)
	vel.Y -= cfg.Gravity * dt
	local damp = math.max(0, 1 - cfg.Drag * dt)
	vel.X *= damp
	vel.Y *= damp
	vel.Z *= damp
	return { X = pos.X + vel.X * dt, Y = pos.Y + vel.Y * dt, Z = pos.Z + vel.Z * dt }
end

-- Position à t secondes (sans modifier l'entrée) : sert aux tests et à la prédiction côté client.
function Ballistics.positionAt(origin, vel0, t: number, cfg)
	local pos = { X = origin.X, Y = origin.Y, Z = origin.Z }
	local vel = { X = vel0.X, Y = vel0.Y, Z = vel0.Z }
	local remaining = t
	while remaining > 1e-9 do
		local dt = math.min(Ballistics.MaxSubstep, remaining)
		pos = Ballistics.advance(pos, vel, dt, cfg)
		remaining -= dt
	end
	return pos
end

-- Direction unitaire pour toucher `target` depuis `origin` à la vitesse `speed` (recherche par dichotomie sur l'élévation).
-- Sert aux PNJ, aux tests et aux aides de visée serveur. Retour : direction ou nil (hors de portée / même point).
function Ballistics.solveAim(origin, target, speed: number, cfg)
	local dx, dz = target.X - origin.X, target.Z - origin.Z
	local dist = math.sqrt(dx * dx + dz * dz)
	if dist < 1e-6 then
		return nil
	end
	local hx, hz = dx / dist, dz / dist
	local function heightError(theta: number): number
		local c, s = math.cos(theta), math.sin(theta)
		local pos = { X = origin.X, Y = origin.Y, Z = origin.Z }
		local vel = { X = hx * c * speed, Y = s * speed, Z = hz * c * speed }
		local travelled, elapsed = 0, 0
		while elapsed < 6 do
			local nxt = Ballistics.advance(pos, vel, Ballistics.MaxSubstep, cfg)
			local step = math.sqrt((nxt.X - pos.X) ^ 2 + (nxt.Z - pos.Z) ^ 2)
			if travelled + step >= dist then
				local f = (dist - travelled) / math.max(step, 1e-9)
				return pos.Y + (nxt.Y - pos.Y) * f - target.Y
			end
			travelled += step
			pos = nxt
			elapsed += Ballistics.MaxSubstep
		end
		return -math.huge
	end
	local lo, hi = -0.6, 1.2
	if heightError(hi) < 0 then
		return nil
	end
	for _ = 1, 40 do
		local mid = (lo + hi) / 2
		if heightError(mid) < 0 then
			lo = mid
		else
			hi = mid
		end
	end
	local theta = (lo + hi) / 2
	return { X = hx * math.cos(theta), Y = math.sin(theta), Z = hz * math.cos(theta) }
end

-- Dégâts selon la distance parcourue : pleins jusqu'à FalloffStart, décroissants jusqu'à MinDamageFraction.
function Ballistics.damage(distance: number, cfg): number
	if distance <= cfg.FalloffStart then
		return cfg.Damage
	end
	if distance >= cfg.FalloffEnd then
		return cfg.Damage * cfg.MinDamageFraction
	end
	local f = (distance - cfg.FalloffStart) / (cfg.FalloffEnd - cfg.FalloffStart)
	return cfg.Damage * (1 - f * (1 - cfg.MinDamageFraction))
end

return Ballistics
