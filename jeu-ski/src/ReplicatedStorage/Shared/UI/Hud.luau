-- Shared/UI/Hud : état et formatage du HUD de descente (vitesse, discipline, chrono, score/combo, rang, point de contrôle). Pur.
-- Les valeurs de jeu viennent des autres systèmes (Glisse, Compétitions) via l'API du contrôleur ; ici : validation et affichage.
-- Le chrono affiché est cosmétique : le temps officiel est décidé par le serveur (Compétitions).

local Hud = {}

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function Hud.new(cfg)
	return {
		cfg = cfg,
		mode = "free",
		speed = 0, -- studs/s
		discipline = "ski",
		timerRunning = false,
		timerStart = 0, -- horloge locale (secondes) au démarrage
		timerElapsed = 0, -- temps accumulé figé quand le chrono est arrêté
		score = 0,
		combo = 0,
		rank = nil, -- { position, total }
		checkpoint = nil, -- { index, total, distance? }
	}
end

function Hud.setMode(state, mode: string): boolean
	if state.cfg.Modes[mode] then
		state.mode = mode
		return true
	end
	return false
end

-- Widgets visibles dans le mode courant (ensemble).
function Hud.visible(state): { [string]: boolean }
	local set = {}
	for _, w in state.cfg.Modes[state.mode] or {} do
		set[w] = true
	end
	return set
end

function Hud.setSpeed(state, studsPerSecond: any)
	state.speed = if isFinite(studsPerSecond) then math.max(0, studsPerSecond) else 0
end

function Hud.setDiscipline(state, discipline: any): boolean
	if discipline == "ski" or discipline == "snowboard" then
		state.discipline = discipline
		return true
	end
	return false
end

function Hud.startTimer(state, now: number)
	state.timerRunning = true
	state.timerStart = now
	state.timerElapsed = 0
end

function Hud.stopTimer(state, now: number)
	if state.timerRunning then
		state.timerElapsed = math.max(0, now - state.timerStart)
		state.timerRunning = false
	end
end

function Hud.resetTimer(state)
	state.timerRunning = false
	state.timerElapsed = 0
end

function Hud.elapsed(state, now: number): number
	if state.timerRunning then
		return math.max(0, now - state.timerStart)
	end
	return state.timerElapsed
end

function Hud.setScore(state, score: any, combo: any)
	state.score = if isFinite(score) then math.max(0, math.floor(score)) else 0
	state.combo = if isFinite(combo) then math.max(0, combo) else 0
end

function Hud.setRank(state, position: any, total: any)
	if isFinite(position) and isFinite(total) and total >= 1 and position >= 1 and position <= total then
		state.rank = { position = math.floor(position), total = math.floor(total) }
	else
		state.rank = nil
	end
end

function Hud.setCheckpoint(state, index: any, total: any, distance: any)
	if isFinite(index) and isFinite(total) and total >= 1 and index >= 1 and index <= total then
		state.checkpoint = {
			index = math.floor(index),
			total = math.floor(total),
			distance = if isFinite(distance) then math.max(0, distance) else nil,
		}
	else
		state.checkpoint = nil
	end
end

-- Formatage -------------------------------------------------------------------------------------

-- Vitesse affichée (entier, plafonnée).
function Hud.speedValue(state): number
	local v = state.speed * state.cfg.StudToMeter * state.cfg.MsToKmh
	return math.clamp(math.floor(v + 0.5), 0, state.cfg.MaxSpeedShown)
end

-- « m:ss.cc » ; plafonné à MaxTimeShown.
function Hud.formatTime(cfg, seconds: number): string
	local s = math.clamp(if isFinite(seconds) then seconds else 0, 0, cfg.MaxTimeShown)
	local centis = math.floor(s * 100 + 0.5)
	local minutes = centis // 6000
	local rest = centis - minutes * 6000
	return string.format("%d:%02d.%02d", minutes, rest // 100, rest % 100)
end

-- « x3 » ou « x2.5 ».
function Hud.formatCombo(combo: number): string
	if combo % 1 == 0 then
		return string.format("x%d", combo)
	end
	return string.format("x%.1f", combo)
end

-- « 2/8 ».
function Hud.formatRank(rank): string
	return string.format("%d/%d", rank.position, rank.total)
end

-- « 3/10 ».
function Hud.formatCheckpoint(cp): string
	return string.format("%d/%d", cp.index, cp.total)
end

-- Distance au prochain point de contrôle en mètres (arrondie à 5 m), nil si inconnue.
function Hud.checkpointMeters(cfg, cp): number?
	if not cp or cp.distance == nil then
		return nil
	end
	local meters = cp.distance * cfg.StudToMeter
	return math.min(math.floor(meters / 5 + 0.5) * 5, cfg.CheckpointMaxDistanceShown)
end

return Hud
