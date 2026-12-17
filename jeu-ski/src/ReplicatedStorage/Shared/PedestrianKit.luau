--!strict
-- PedestrianKit : piétons figurants du village (cosmétiques, locaux). Module PUR (testé sous Lune), fonction de l'heure serveur et de l'heure de jeu.
local PedestrianKit = {}

local function hash(n: number): number
	local h = (n * 73856093 + 19349663) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 13))
	h = (h * 1103515) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 16))
	return h / 4294967296
end

export type Def = { id: string, street: any, speed: number, pause: number, phase: number, side: number, colorIndex: number }

-- `streets` : Config/Village.streets ; réparti en tournant sur les rues, plus de piétons sur les rues longues.
function PedestrianKit.plan(streets: { any }, cfg: any): { Def }
	local out: { Def } = {}
	if #streets == 0 then
		return out
	end
	local total = 0
	for _, st in ipairs(streets) do
		total += st.b - st.a
	end
	for i = 1, cfg.count do
		-- rue choisie proportionnellement à sa longueur, déterministe
		local pick = hash(i * 31 + 7) * total
		local street = streets[#streets]
		for _, st in ipairs(streets) do
			pick -= st.b - st.a
			if pick <= 0 then
				street = st
				break
			end
		end
		local h = hash(i * 131 + 5)
		out[i] = {
			id = "ped" .. i,
			street = street,
			speed = cfg.speed[1] + (cfg.speed[2] - cfg.speed[1]) * hash(i * 17 + 1),
			pause = cfg.pauseSeconds[1] + (cfg.pauseSeconds[2] - cfg.pauseSeconds[1]) * hash(i * 53 + 2),
			phase = h,
			side = if hash(i * 7 + 3) < 0.5 then -1 else 1, -- côté de la rue (trottoir)
			colorIndex = 1 + math.floor(hash(i * 11 + 9) * #cfg.palette) % #cfg.palette,
		}
	end
	return out
end

-- Position le long de la rue (coordonnée axiale `u` entre a et b, décalage latéral `v`) et sens de marche (+1 / -1).
-- Cycle : marche aller, pause, marche retour, pause.
function PedestrianKit.state(def: Def, t: number): { u: number, v: number, dir: number, walking: boolean }
	local len = def.street.b - def.street.a
	local walk = len / def.speed
	local cycle = 2 * (walk + def.pause)
	local x = (t + def.phase * cycle) % cycle
	local v = def.side * (def.street.width / 2 - 1.5)
	if x < walk then
		return { u = def.street.a + x * def.speed, v = v, dir = 1, walking = true }
	end
	x -= walk
	if x < def.pause then
		return { u = def.street.b, v = v, dir = 1, walking = false }
	end
	x -= def.pause
	if x < walk then
		return { u = def.street.b - x * def.speed, v = v, dir = -1, walking = true }
	end
	return { u = def.street.a, v = v, dir = -1, walking = false }
end

-- Visibilité 0..1 selon l'heure de jeu (ClockTime 0..24) : seulement de jour, fondu aux bords.
function PedestrianKit.daylight(cfg: any, clock: number): number
	local c = clock % 24
	local rise = math.clamp((c - cfg.dayStart) / cfg.fadeHours, 0, 1)
	local set = math.clamp((cfg.dayEnd - c) / cfg.fadeHours, 0, 1)
	return math.min(rise, set)
end

PedestrianKit.hash = hash
return PedestrianKit
