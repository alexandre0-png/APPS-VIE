-- Shared/UI/RaceModel : états de course (RaceState) et résultat (RaceResult) pour l'interface. Pur.
-- Le serveur est l'autorité du chrono, des places et des récompenses ; ici : validation de forme et formatage seulement.

local RaceModel = {}

RaceModel.Modes = { "time_trial", "classic", "slalom" } -- « cross » (tours) pas encore proposé dans l'interface

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local PHASES = { lobby = true, countdown = true, running = true, event = true, cancelled = true, left = true }

-- Modes proposés pour une piste (déduits de la config ; le serveur valide à la demande de départ).
function RaceModel.modesFor(track): { string }
	local out = {}
	for _, mode in RaceModel.Modes do
		if mode ~= "slalom" or (type(track.gates) == "table" and #track.gates > 0) then
			table.insert(out, mode)
		end
	end
	return out
end

-- Etat de course reçu (non fiable) -> { phase, raceId, startsAt?, goAt?, runners?, event? } ou nil.
function RaceModel.normalizeState(state: any)
	if type(state) ~= "table" or not PHASES[state.phase] or type(state.raceId) ~= "string" then
		return nil
	end
	return {
		phase = state.phase,
		raceId = state.raceId,
		trackId = if type(state.trackId) == "string" then state.trackId else nil,
		mode = if type(state.mode) == "string" then state.mode else nil,
		startsAt = if isFinite(state.startsAt) then state.startsAt else nil,
		goAt = if isFinite(state.goAt) then state.goAt else nil,
		runners = if isFinite(state.runners) then math.floor(state.runners) else nil,
		event = if type(state.event) == "table" and type(state.event.type) == "string" then state.event else nil,
	}
end

-- Suivi de l'épreuve en cours, UNE seule règle pour l'interface, le décor et les sons : `current` = dernier état retenu (ou nil), raw =
-- RaceState reçu. Retour : nouvel état courant (nil = plus de course), accepté (faux : message d'une AUTRE course, à ignorer).
-- Un `lobby` ouvre toujours une nouvelle course ; un `event` ne change pas l'état ; `cancelled` et `left` le ferment.
function RaceModel.track(current: any, raw: any): (any, boolean)
	local s = RaceModel.normalizeState(raw)
	if not s then
		return current, false
	end
	if s.phase ~= "lobby" then
		if current == nil then
			-- interface chargée en cours de route : un décompte ou un départ suffit à reprendre ; le reste vient d'une course quittée
			if s.phase ~= "countdown" and s.phase ~= "running" then
				return nil, false
			end
		elseif current.raceId ~= s.raceId then
			return current, false
		end
	end
	if s.phase == "event" then
		return current, true
	elseif s.phase == "cancelled" or s.phase == "left" then
		return nil, true
	end
	return s, true
end

-- Le résultat reçu conclut-il la course en cours ? Un résultat d'une course quittée ne touche ni au chrono ni à l'écran.
function RaceModel.concludes(current: any, result: any): boolean
	return type(current) == "table" and type(result) == "table" and type(result.raceId) == "string" and current.raceId == result.raceId
end

-- Secondes entières restantes avant `at` (horloge serveur) ; 0 si passé ; nil si inconnu.
function RaceModel.secondsUntil(at: any, now: number): number?
	if not isFinite(at) then
		return nil
	end
	return math.max(0, math.ceil(at - now))
end

-- Motifs (codes serveur) -> clés de texte. Un code inconnu ne montre rien plutôt qu'un texte faux.
local WHY = {
	too_many_missed_gates = "ui.race.why.gates.body",
	implausible_movement = "ui.race.why.movement.body",
	impossible_time = "ui.race.why.movement.body",
	impossible_split = "ui.race.why.movement.body",
	invalid_sample = "ui.race.why.movement.body",
	too_many_gaps = "ui.race.why.connection.body",
	timeout = "ui.race.why.timeout.body",
	first_finish_window = "ui.race.why.window.body",
}
local NO_REWARD = {
	not_finished = "ui.race.noreward.not_finished.body",
	cooldown = "ui.race.noreward.cooldown.body",
	too_short = "ui.race.noreward.too_short.body",
	unavailable = "ui.race.noreward.unavailable.body",
	-- concours de freestyle
	dq = "ui.freestyle.why.dq.body",
	incomplete = "ui.freestyle.why.incomplete.body",
	no_score = "ui.freestyle.why.no_score.body",
}

-- Texte expliquant un classement refusé (dq / dnf) ; nil si le motif est inconnu.
function RaceModel.whyKey(reason: any): string?
	return if type(reason) == "string" then WHY[reason] else nil
end

-- Ligne « récompense » d'un résultat : clé et paramètres (versée, ou motif d'absence) ; nil si le serveur n'a rien dit.
function RaceModel.rewardLine(view: any): (string?, { [string]: any }?)
	if view.reward then
		return "ui.race.reward.label", nil
	end
	local key = if type(view.rewardReason) == "string" then NO_REWARD[view.rewardReason] else nil
	if key == NO_REWARD.cooldown then
		local s = view.cooldownSec
		if not s then
			return "ui.race.noreward.unavailable.body", nil
		end
		return key, { time = string.format("%d:%02d", math.floor(s / 60), s % 60) }
	end
	return key, nil
end

-- Résultat reçu -> vue d'affichage ou nil. Aucune récompense chiffrée : « reward » (versée ou non) et le motif d'absence.
function RaceModel.normalizeResult(result: any)
	if type(result) ~= "table" or type(result.raceId) ~= "string" then
		return nil
	end
	local status = if result.status == "finished" or result.status == "dnf" or result.status == "dq" then result.status else "dnf"
	return {
		raceId = result.raceId,
		status = status,
		rank = if isFinite(result.rank) then math.max(1, math.floor(result.rank)) else nil,
		runners = if isFinite(result.runners) then math.max(1, math.floor(result.runners)) else nil,
		time = if status == "finished" and isFinite(result.time) then math.max(0, result.time) else nil,
		penalty = if isFinite(result.penalty) and result.penalty > 0 then result.penalty else nil,
		personalBest = result.personalBest == true,
		dayBest = result.dayBest == true,
		weekBest = result.weekBest == true,
		reward = result.reward == true,
		reason = if type(result.reason) == "string" then result.reason else nil,
		rewardReason = if type(result.rewardReason) == "string" then result.rewardReason else nil,
		cooldownSec = if isFinite(result.cooldownSec) then math.clamp(math.ceil(result.cooldownSec), 0, 3600) else nil,
	}
end

return RaceModel
