--!strict
-- AvalancheKit : avalanche de signalisation des itinéraires freeride. Module PUR (testé sous Lune) : plan des coulées à partir des zones
-- `deepSnow` des pistes et état en fonction de l'heure serveur. Purement visuel : aucune force, aucun dégât, aucune donnée de gameplay.
local AvalancheKit = {}

local function hash(n: number): number
	local h = (n * 73856093 + 19349663) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 13))
	h = (h * 1103515) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 16))
	return h / 4294967296
end

export type Slot = { id: string, trackId: string, zoneId: string, s0: number, s1: number, lateral: number, side: number, phase: number }

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Une coulée par zone `deepSnow` des pistes non balisées (freeride). La coulée longe le bord extérieur de la zone, au-delà de la limite
-- jouable (jamais sur le ruban de piste), sur `cfg.length` studs au plus.
function AvalancheKit.plan(tracks: { any }, cfg: any): { Slot }
	local out: { Slot } = {}
	if not cfg.enabled then
		return out
	end
	for _, track in ipairs(tracks) do
		if track.unmarked and not track.devOnly and track.loadAtStart then
			for _, z in ipairs(track.zones) do
				if z.kind == "deepSnow" then
					local side = if (z.lat0 + z.lat1) / 2 >= 0 then 1 else -1
					local id = track.id .. ":" .. z.id
					local seed = #id * 97 + string.byte(id, 1) * 13 + string.byte(id, #id) * 5 + math.floor(z.s0)
					table.insert(out, {
						id = id,
						trackId = track.id,
						zoneId = z.id,
						s0 = z.s0,
						s1 = math.min(z.s1, z.s0 + cfg.length),
						lateral = side * (track.bounds.playableHalfWidth + cfg.offsetBeyond),
						side = side,
						phase = hash(seed),
					})
				end
			end
		end
	end
	return out
end

export type State = { phase: string, warn: number, progress: number, intensity: number }

-- Phases : "idle" | "warn" (warn 0..1) | "run" (progress 0..1, intensity 0..1) | "settle" (intensity décroissante).
function AvalancheKit.state(slot: Slot, cfg: any, t: number): State
	local u = (t + slot.phase * cfg.period) % cfg.period
	local warnAt = cfg.period - cfg.warnSeconds - cfg.runSeconds - cfg.settleSeconds
	if u < warnAt then
		return { phase = "idle", warn = 0, progress = 0, intensity = 0 }
	end
	u -= warnAt
	if u < cfg.warnSeconds then
		return { phase = "warn", warn = u / cfg.warnSeconds, progress = 0, intensity = 0 }
	end
	u -= cfg.warnSeconds
	if u < cfg.runSeconds then
		local p = u / cfg.runSeconds
		return { phase = "run", warn = 1, progress = p, intensity = smooth(p / 0.15) * (1 - 0.6 * smooth((p - 0.6) / 0.4)) }
	end
	u -= cfg.runSeconds
	return { phase = "settle", warn = 1, progress = 1, intensity = 0.4 * (1 - smooth(u / cfg.settleSeconds)) }
end

-- Abscisse de la tête de coulée (studs le long de la piste).
function AvalancheKit.headS(slot: Slot, progress: number): number
	return slot.s0 + (slot.s1 - slot.s0) * math.clamp(progress, 0, 1)
end

AvalancheKit.hash = hash
return AvalancheKit
