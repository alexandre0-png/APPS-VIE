--!strict
-- AmbientKit : mouvement des dameuses et cycle des canons à neige. Module PUR (testé sous Lune) : tout est fonction de l'heure
-- serveur `t` (Workspace:GetServerTimeNow), donc identique pour tous les joueurs sans aucune réplication par objet.
local AmbientKit = {}

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function hash(n: number): number
	local h = (n * 73856093 + 19349663) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 13))
	h = (h * 1103515) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 16))
	return h / 4294967296
end
AmbientKit.hash = hash

-- Dameuse : cycle = descente (travail) → arrêt bas + demi-tour → remontée (retour) → arrêt haut + demi-tour.
-- Retourne { s = abscisse sur la piste, dir = +1 (descente) | -1 (remontée), working = descente en cours, turn = angle de lacet (0..2π) par rapport au sens de la piste }.
function AmbientKit.groomer(def: any, length: number, t: number): { s: number, dir: number, working: boolean, turn: number }
	local run = length / def.speed
	local cycle = 2 * (run + def.dwell)
	local u = (t + def.phase * cycle) % cycle
	if u < run then
		return { s = u * def.speed, dir = 1, working = true, turn = 0 }
	end
	u -= run
	if u < def.dwell then
		return { s = length, dir = 1, working = false, turn = math.pi * smooth(u / def.dwell) }
	end
	u -= def.dwell
	if u < run then
		return { s = length - u * def.speed, dir = -1, working = false, turn = math.pi }
	end
	u -= run
	return { s = 0, dir = -1, working = false, turn = math.pi + math.pi * smooth(u / def.dwell) }
end

-- Canon : { on = projection en cours, power = 0..1 (montée/descente douces) }.
function AmbientKit.cannon(c: any, cfg: any, t: number): (boolean, number)
	local u = (t + c.phase * cfg.period) % cfg.period
	if u >= cfg.onTime then
		return false, 0
	end
	local power = math.min(smooth(u / cfg.ramp), smooth((cfg.onTime - u) / cfg.ramp))
	return power > 0.01, power
end

-- Canons d'une piste : { s, lateral, phase, id } ; en quinconce (droite/gauche), hors piste (au-delà de pisteHalfWidth), dans la zone jouable.
function AmbientKit.planCannons(track: any, cfg: any): { { s: number, lateral: number, phase: number, id: string } }
	local out = {}
	local L = track.length
	local b = track.bounds
	local lateral = b.pisteHalfWidth + cfg.offset
	local s = cfg.margin
	local i = 0
	while s <= L - cfg.margin and i < cfg.maxPerTrack do
		local side = if i % 2 == 0 then 1 else -1
		local id = track.id .. "#" .. i
		table.insert(out, { s = s, lateral = side * lateral, phase = hash(i * 131 + #track.id * 7 + math.floor(s)), id = id })
		s += cfg.spacing
		i += 1
	end
	return out
end

return AmbientKit
