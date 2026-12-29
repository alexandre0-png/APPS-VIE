-- Shared/UI/FreestyleModel : états du concours de freestyle (FreestyleState) et résultat de session (FreestyleResult). Pur.
-- Le score est MESURÉ par le serveur (Glisse) ; ici : validation de forme et formatage seulement. Aucun montant.

local FreestyleModel = {}

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- round_result (entracte : carte détaillée de CompetitionFeedback) et left (départ du concours) sont ajoutées par Compétitions.
local PHASES = { lobby = true, running = true, live = true, collecting = true, ended = true, cancelled = true, round_result = true, left = true }

local STATUS = { ranked = true, incomplete = true, dq = true, finished = true, dnf = true }

local function count(n: any): number?
	return if isFinite(n) then math.max(0, math.floor(n)) else nil
end

-- waiting = { count, min } (facultatif, serveur) : joueurs en attente et minimum pour démarrer.
local function waiting(raw: any)
	if type(raw) ~= "table" then
		return nil
	end
	local n, min = count(raw.count), count(raw.min)
	return if n and min and min >= 1 then { count = n, min = min } else nil
end

-- FreestyleState reçu (non fiable) -> vue ou nil.
function FreestyleModel.normalizeState(state: any)
	if type(state) ~= "table" or not PHASES[state.phase] then
		return nil
	end
	-- statuts du serveur : ranked | incomplete | dq (finished / dnf : ancien format)
	local status = if type(state.status) == "string" and STATUS[state.status] then state.status else nil
	return {
		phase = state.phase,
		contestId = if type(state.contestId) == "string" then state.contestId else nil,
		startsAt = if isFinite(state.startsAt) then state.startsAt else nil,
		runEndsAt = if isFinite(state.runEndsAt) then state.runEndsAt else nil,
		waiting = waiting(state.waiting),
		round = count(state.round),
		rounds = count(state.rounds),
		rank = count(state.rank),
		status = status,
		total = count(state.total),
		-- score en direct (phase « live », mesuré par le serveur) : tous facultatifs
		score = count(state.score),
		combo = if isFinite(state.combo) then math.max(0, state.combo) else nil,
		tricksLanded = count(state.tricksLanded),
		players = count(state.players),
		reward = state.reward == true,
		rewardReason = if type(state.rewardReason) == "string" then state.rewardReason else nil,
		-- écran final détaillé (notes du jury, médaille, manches) : fourni par CompetitionFeedback, on ne double pas sa carte
		detailed = state.notes ~= nil or state.medal ~= nil or type(state.rounds) == "table",
	}
end

-- FreestyleResult reçu -> { score, tricks, combos, bestCombo, rewarded } ou nil.
function FreestyleModel.normalizeResult(result: any)
	if type(result) ~= "table" or not isFinite(result.score) then
		return nil
	end
	return {
		score = count(result.score) or 0,
		tricks = count(result.tricks) or 0,
		combos = count(result.combos) or 0,
		bestCombo = count(result.bestCombo) or 0,
		rewarded = result.rewarded == true,
	}
end

return FreestyleModel
