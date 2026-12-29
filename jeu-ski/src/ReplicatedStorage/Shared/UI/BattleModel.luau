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

-- Durée d'affichage de « Partez ! » après le signal (même valeur que le bandeau de course).
BattleModel.GO_SECONDS = 1.5

-- Bandeau de bataille : "waiting" (en file), "countdown", "go" (signal donné depuis moins de GO_SECONDS) ou nil (rien à afficher).
function BattleModel.bannerPhase(view: any, now: number): string?
	if not view then
		return nil
	elseif view.phase == "queued" then
		return "waiting"
	elseif view.phase == "countdown" and view.goAt then
		if now < view.goAt then
			return "countdown"
		elseif now - view.goAt < BattleModel.GO_SECONDS then
			return "go"
		end
	end
	return nil
end

-- L'état reçu concerne-t-il la bataille affichée ? Faux seulement pour la fin ou l'abandon d'un AUTRE match.
function BattleModel.concerns(current: any, incoming: any): boolean
	if type(incoming) ~= "table" or (incoming.phase ~= "ended" and incoming.phase ~= "left") then
		return true
	end
	local a, b = type(current) == "table" and current.matchId or nil, incoming.matchId
	return a == nil or b == nil or a == b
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
