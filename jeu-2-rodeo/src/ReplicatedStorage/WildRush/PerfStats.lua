-- PerfStats : mesures de FLUIDITE en course (logique PURE, tests Lune). Fluidite (C, retour v114) : une ligne
-- « [Perf] » discrete (drapeau DIAGNOSTICS, RenderDiag) donne la cadence d'image moyenne et minimale sur Window s et les
-- compteurs du moment (animaux sauvages animes, rigs animes, pieces de decor, particules), pour que l'utilisateur envoie
-- des mesures reelles de Studio ou d'un telephone. Aucun effet sur le jeu.
local PerfStats = {}

PerfStats.Window = 5 -- s : fenetre de la moyenne et du minimum
PerfStats.MaxFrames = 600 -- images gardees au plus (5 s a 120 i/s)
PerfStats.Prefix = "[Perf]"

function PerfStats.new()
	return { T = {}, D = {}, Head = 0, N = 0, Counts = {} }
end

-- Etat partage du client (rempli par AnimalAnimator a chaque image, lu par RenderDiag toutes les quelques secondes).
PerfStats.shared = PerfStats.new()

-- Une image de duree dt terminee a l'instant now (tampon circulaire : aucune allocation par image).
function PerfStats.frame(s, dt: number, now: number)
	if type(dt) ~= "number" or dt ~= dt or dt <= 0 then
		return
	end
	s.Head = s.Head % PerfStats.MaxFrames + 1
	s.T[s.Head], s.D[s.Head] = now, dt
	s.N = math.min(s.N + 1, PerfStats.MaxFrames)
end

-- Compteur nomme (ex. Wild, Rigs, RigsFull, Parts, Particles).
function PerfStats.count(s, name: string, value: number)
	s.Counts[name] = value
end

-- { Fps = moyenne, MinFps = pire image, Frames = n } sur les Window dernieres secondes avant now.
function PerfStats.summary(s, now: number)
	local n, total, worst = 0, 0, 0
	local i = s.Head
	for _ = 1, s.N do
		if now - s.T[i] > PerfStats.Window then
			break
		end
		n += 1
		total += s.D[i]
		worst = math.max(worst, s.D[i])
		i = (i - 2) % PerfStats.MaxFrames + 1
	end
	if n == 0 or total <= 0 then
		return { Fps = 0, MinFps = 0, Frames = 0 }
	end
	return { Fps = n / total, MinFps = 1 / worst, Frames = n }
end

local function num(v)
	return type(v) == "number" and v == v and tostring(math.floor(v + 0.5)) or "?"
end

-- Ligne imprimee : « [Perf] fps 58.7 (min 41.0) sur 5 s | sauvages 14 | rigs 9 (60 Hz 6) | pieces 412 | particules 30/s »
function PerfStats.format(sum, counts): string
	counts = counts or {}
	return string.format(
		"%s fps %.1f (min %.1f) sur %d s | sauvages %s | rigs %s (60 Hz %s) | pieces %s | particules %s/s",
		PerfStats.Prefix,
		sum.Fps or 0,
		sum.MinFps or 0,
		PerfStats.Window,
		num(counts.Wild),
		num(counts.Rigs),
		num(counts.RigsFull),
		num(counts.Parts),
		num(counts.Particles)
	)
end

return PerfStats
