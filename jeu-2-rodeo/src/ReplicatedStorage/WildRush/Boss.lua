-- Boss : machine a etats pure du Lion ancestral (aucun service Roblox, aucun temps client).
-- Cycle : idle -> intro -> [telegraph -> charge -> gap] x Waves -> idle (apres la derniere charge : Defeated).
-- Le serveur appelle Boss.step(etat, distance, dt, cfg) a chaque pas et Boss.hit(etat, x, cfg) pour la collision.

local Boss = {}

-- Centre du couloir i (1..LaneCount), repere piste.
function Boss.laneCenter(i: number, cfg): number
	return (i - (cfg.LaneCount + 1) / 2) * cfg.LaneWidth
end

-- Generateur congruentiel lineaire : deterministe pour une graine donnee.
local function nextRandom(state): number
	state.Rng = (state.Rng * 1103515245 + 12345) % 2147483648
	return state.Rng / 2147483648
end

function Boss.newState(cfg, seed: number?)
	return {
		Phase = "idle",
		NextAt = cfg.Boss.FirstDistance,
		Wave = 0,
		Timer = 0,
		Lanes = {},
		Rng = math.floor(math.abs(seed or 1)) % 2147483648,
		Wins = 0,
	}
end

-- Couloirs d'une charge : nombre croissant avec la vague, jamais plus de MaxLanes (donc >= 2 libres).
function Boss.laneCount(wave: number, cfg): number
	local b = cfg.Boss
	return math.clamp(b.MinLanes + math.floor((wave - 1) / 3), b.MinLanes, math.min(b.MaxLanes, cfg.LaneCount - 2))
end

-- Aucun groupe de 3 couloirs consecutifs : un couloir libre est toujours a portee d'un seul deplacement.
local function reachable(lanes, cfg): boolean
	local hit = {}
	for _, l in ipairs(lanes) do
		hit[l] = true
	end
	for i = 1, cfg.LaneCount - 2 do
		if hit[i] and hit[i + 1] and hit[i + 2] then
			return false
		end
	end
	return true
end

function Boss.pickLanes(state, wave: number, cfg)
	local count = Boss.laneCount(wave, cfg)
	for _ = 1, 50 do
		local pool = {}
		for i = 1, cfg.LaneCount do
			table.insert(pool, i)
		end
		local lanes = {}
		for _ = 1, count do
			local index = math.floor(nextRandom(state) * #pool) + 1
			table.insert(lanes, table.remove(pool, index))
		end
		table.sort(lanes)
		if reachable(lanes, cfg) then
			return lanes
		end
	end
	-- repli deterministe (ne devrait jamais servir) : paires de couloirs separees par un couloir libre
	local lanes = {}
	for i = 1, cfg.LaneCount do
		if i % 3 ~= 0 and #lanes < count then
			table.insert(lanes, i)
		end
	end
	return lanes
end

local function beginTelegraph(state, cfg, events)
	state.Wave += 1
	state.Lanes = Boss.pickLanes(state, state.Wave, cfg)
	state.Phase = "telegraph"
	state.Timer = cfg.Boss.TelegraphTime
	table.insert(events, { type = "Telegraph", Lanes = state.Lanes, Wave = state.Wave, Waves = cfg.Boss.Waves })
end

-- Avance la machine. Retourne la liste des evenements : Start, Telegraph, Charge, WaveCleared, Defeated.
function Boss.step(state, distance: number, dt: number, cfg)
	local events = {}
	local b = cfg.Boss
	local phase = state.Phase
	if phase == "idle" then
		if distance >= state.NextAt then
			state.Phase, state.Timer, state.Wave = "intro", b.IntroTime, 0
			table.insert(events, { type = "Start", Name = b.Name })
		end
		return events
	end
	state.Timer -= dt
	if state.Timer > 0 then
		return events
	end
	if phase == "intro" or phase == "gap" then
		beginTelegraph(state, cfg, events)
	elseif phase == "telegraph" then
		state.Phase, state.Timer = "charge", b.ChargeTime
		table.insert(events, { type = "Charge", Lanes = state.Lanes, Wave = state.Wave })
	elseif phase == "charge" then
		table.insert(events, { type = "WaveCleared", Wave = state.Wave })
		if state.Wave >= b.Waves then
			state.Phase, state.Lanes = "idle", {}
			state.NextAt = distance + b.Interval
			state.Wins += 1
			table.insert(events, { type = "Defeated", Reward = b.Reward })
		else
			state.Phase, state.Timer, state.Lanes = "gap", b.GapTime, {}
		end
	end
	return events
end

-- Le joueur (position laterale x) est-il ecrase ? Uniquement pendant la charge, dans un couloir vise.
function Boss.hit(state, x: number, cfg): boolean
	if state.Phase ~= "charge" or type(x) ~= "number" or x ~= x then
		return false
	end
	for _, lane in ipairs(state.Lanes) do
		if math.abs(x - Boss.laneCenter(lane, cfg)) <= cfg.LaneWidth / 2 then
			return true
		end
	end
	return false
end

function Boss.active(state): boolean
	return state.Phase ~= "idle"
end

return Boss
