--!strict
-- SnowBallistics : trajectoire d'une boule de neige, côté CLIENT (affichage). Copie exacte des formules de
-- ServerScriptService/SnowBattle/Ballistics (le serveur reste seul juge des touches) ; tests/battle_client.luau vérifie la parité.
-- Tables { X, Y, Z } ou Vector3 (même interface).

local SnowBallistics = {}

SnowBallistics.MaxSubstep = 1 / 60

-- Avance de dt secondes (intégration semi-implicite). Retourne la nouvelle position ; modifie vel en place.
function SnowBallistics.advance(pos: any, vel: any, dt: number, cfg: any): any
	vel.Y -= cfg.Gravity * dt
	local damp = math.max(0, 1 - cfg.Drag * dt)
	vel.X *= damp
	vel.Y *= damp
	vel.Z *= damp
	return { X = pos.X + vel.X * dt, Y = pos.Y + vel.Y * dt, Z = pos.Z + vel.Z * dt }
end

-- Position à t secondes (sans modifier les entrées).
function SnowBallistics.positionAt(origin: any, vel0: any, t: number, cfg: any): any
	local pos = { X = origin.X, Y = origin.Y, Z = origin.Z }
	local vel = { X = vel0.X, Y = vel0.Y, Z = vel0.Z }
	local remaining = t
	while remaining > 1e-9 do
		local dt = math.min(SnowBallistics.MaxSubstep, remaining)
		pos = SnowBallistics.advance(pos, vel, dt, cfg)
		remaining -= dt
	end
	return pos
end

return SnowBallistics
