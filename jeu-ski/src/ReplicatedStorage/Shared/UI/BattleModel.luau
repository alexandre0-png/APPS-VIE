-- Shared/UI/BattleModel : états de bataille de neige (BattleState) pour l'interface. Pur ; le serveur décide de tout
-- (place, victoire, score, éliminations, récompense versée oui/non).

local BattleModel = {}

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local PHASES = { queued = true, countdown = true, ended = true, intermission = true, running = true, left = true }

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

-- BattleState reçu (non fiable) -> vue ou nil.
function BattleModel.normalize(state: any)
	if type(state) ~= "table" or not PHASES[state.phase] then
		return nil
	end
	return {
		phase = state.phase,
		matchId = if type(state.matchId) == "string" then state.matchId else nil,
		mode = if type(state.mode) == "string" then state.mode else nil,
		goAt = if isFinite(state.goAt) then state.goAt else nil,
		team = if type(state.team) == "string" or isFinite(state.team) then state.team else nil,
		waiting = waiting(state.waiting),
		-- fin de match
		rank = count(state.rank),
		win = state.win == true,
		score = count(state.score),
		eliminations = count(state.eliminations),
		deaths = count(state.deaths),
		aborted = state.aborted == true,
		draw = state.draw == true,
		reward = state.reward == true,
	}
end

-- Issue affichée à la fin : "win" | "lose" | "draw" | "aborted".
function BattleModel.outcome(view): string
	if view.aborted then
		return "aborted"
	elseif view.draw then
		return "draw"
	elseif view.win then
		return "win"
	end
	return "lose"
end

return BattleModel
