--!strict
-- NpcSkierKit : skieurs figurants (cosmétiques, locaux). Module PUR (testé sous Lune) : tout est fonction de l'heure serveur `t`,
-- donc identique pour tous les joueurs sans réplication. Un figurant descend sa piste (s de 0 à la longueur) puis disparaît hors de vue.
local NpcSkierKit = {}

local function hash(n: number): number
	local h = (n * 73856093 + 19349663) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 13))
	h = (h * 1103515) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 16))
	return h / 4294967296
end

export type Def = {
	id: string,
	trackId: string,
	difficulty: string,
	speed: number,
	phase: number,
	amplitude: number, -- studs
	wavelength: number,
	wavePhase: number,
	colorIndex: number,
}

-- Définitions déterministes pour les pistes `tracks` (liste de Config/Tracks) ; pistes hors difficultés de `cfg.perTrack` ignorées,
-- pistes de développement, non chargées au démarrage, snowpark et freeride (balisage absent) exclues.
function NpcSkierKit.plan(tracks: { any }, cfg: any): { Def }
	local out: { Def } = {}
	for _, track in ipairs(tracks) do
		local count = cfg.perTrack[track.difficulty]
		if count and not track.devOnly and track.loadAtStart and not track.park and not track.unmarked then
			for i = 1, count do
				local seed = #track.id * 131 + i * 17 + string.byte(track.id, 1) * 7 + string.byte(track.id, #track.id) * 3
				local h1, h2, h3, h4 = hash(seed), hash(seed + 1), hash(seed + 2), hash(seed + 3)
				table.insert(out, {
					id = track.id .. "#" .. i,
					trackId = track.id,
					difficulty = track.difficulty,
					speed = cfg.speed[track.difficulty] * (0.85 + 0.3 * h1),
					phase = (hash(seed + 4) + (i - 1) / count) % 1,
					amplitude = track.bounds.pisteHalfWidth * cfg.weave.amplitude * (0.6 + 0.4 * h2),
					wavelength = cfg.weave.wavelengthMin + (cfg.weave.wavelengthMax - cfg.weave.wavelengthMin) * h3,
					wavePhase = h4 * 2 * math.pi,
					colorIndex = 1 + math.floor(hash(seed + 5) * #cfg.palette) % #cfg.palette,
				})
			end
		end
	end
	return out
end

export type State = { active: boolean, s: number, lateral: number, fade: number }

-- État d'un figurant à l'instant `t` : actif pendant la descente, inactif pendant la pause. `fade` 0..1 (fondu aux extrémités).
-- La déviation latérale est amortie dans le fondu : aucun figurant n'apparaît au bord de la piste.
function NpcSkierKit.state(def: Def, length: number, cfg: any, t: number): State
	local run = length / def.speed
	local cycle = run + cfg.restSeconds
	local u = (t + def.phase * cycle) % cycle
	if u >= run then
		return { active = false, s = 0, lateral = 0, fade = 0 }
	end
	local s = u * def.speed
	local fade = math.min(1, u / cfg.fadeSeconds, (run - u) / cfg.fadeSeconds)
	local envelope = math.min(1, s / 25, (length - s) / 25)
	local lateral = def.amplitude * math.sin(2 * math.pi * s / def.wavelength + def.wavePhase) * math.max(envelope, 0)
	return { active = true, s = s, lateral = lateral, fade = math.max(fade, 0) }
end

-- Sélection des figurants à matérialiser : candidats { id, dist } ; ceux de `current` (set d'ids) gardent leur place jusqu'à
-- `hysteresis` × rayon. Au plus `max`, les plus proches d'abord. Retourne un set d'ids.
function NpcSkierKit.select(cands: { { id: string, dist: number } }, max: number, radius: number, current: { [string]: boolean }, hysteresis: number): { [string]: boolean }
	local list = {}
	for _, c in ipairs(cands) do
		local limit = if current[c.id] then radius * hysteresis else radius
		if c.dist <= limit then
			table.insert(list, c)
		end
	end
	table.sort(list, function(a, b)
		if a.dist ~= b.dist then
			return a.dist < b.dist
		end
		return a.id < b.id
	end)
	local out: { [string]: boolean } = {}
	for i = 1, math.min(math.floor(max), #list) do
		out[list[i].id] = true
	end
	return out
end

-- Plafond de figurants vivants selon l'échelle d'effets (0..1, AmbientKit.effectScale) : 12 à 1, 6 à 0,5, 2 à 0,2 ; 0 si désactivé.
function NpcSkierKit.maxActive(cfg: any, effectScale: number): number
	if not cfg.enabled then
		return 0
	end
	return math.max(2, math.floor(cfg.maxActive * math.clamp(effectScale, 0, 1) + 0.5))
end

NpcSkierKit.hash = hash
return NpcSkierKit
