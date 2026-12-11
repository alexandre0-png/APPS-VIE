--!strict
-- Missions : logique pure (aucun service Roblox). Le serveur appelle applyEvent / claim ;
-- le client ne peut jamais modifier la progression. Récompense renvoyée, appliquée par Economy.

local Missions = {}

local CONFIG = {
	StateVersion = 1,
	SecondsPerDay = 86400, -- jour UTC, horodatage serveur (os.time / DateTime)
	DailyCount = 3, -- missions quotidiennes actives par jour
	-- plafond d'un seul événement (anti-exploit : un événement ne peut pas tout valider d'un coup)
	MaxAmountPerEvent = {
		distance = 1000,
		coins = 500,
		capture = 1,
		obstacle = 1,
		discover = 1,
		finish_run = 1,
		habitat_upgrade = 1,
		boss = 1,
	},
	-- event : type d'événement serveur ; filter : champs de l'événement à égaliser (optionnel)
	Defs = {
		{
			id = "d_distance",
			kind = "daily",
			event = "distance",
			target = 500,
			reward = { coins = 100 },
			label = "Parcourir 500 m",
		},
		{
			id = "d_capture",
			kind = "daily",
			event = "capture",
			target = 3,
			reward = { coins = 120 },
			label = "Capturer 3 animaux",
		},
		{
			id = "d_coins",
			kind = "daily",
			event = "coins",
			target = 400, -- D11 : pieces reellement gagnees en course (caisses d'argent), ~3 explorations de debutant
			reward = { coins = 80 },
			label = "Récolter 400 pièces",
		},
		{
			id = "d_obstacles",
			kind = "daily",
			event = "obstacle",
			target = 5,
			reward = { coins = 100 },
			label = "Détruire 5 obstacles",
		},
		{
			id = "d_tiger_run",
			kind = "daily",
			event = "finish_run",
			filter = { animal = "Tiger" },
			target = 1,
			reward = { coins = 150 },
			label = "Terminer une course avec un tigre",
		},
		{
			id = "p_discover",
			kind = "permanent",
			event = "discover",
			target = 1,
			reward = { coins = 200 },
			label = "Découvrir un nouvel animal",
		},
		{
			id = "p_habitat",
			kind = "permanent",
			event = "habitat_upgrade",
			target = 1,
			reward = { coins = 250, gems = 1 },
			label = "Améliorer un habitat",
		},
		{
			id = "p_boss",
			kind = "permanent",
			event = "boss",
			boss = "LionAncestral", -- filtre optionnel sur l'identifiant du boss (LionBoss.BOSSES)
			target = 1,
			reward = { coins = 300, gems = 2 },
			label = "Vaincre le Lion ancestral",
		},
		{
			id = "p_rare",
			kind = "permanent",
			event = "capture",
			filter = { rare = true },
			target = 1,
			reward = { coins = 300, gems = 2 },
			label = "Capturer une variante rare ou mieux",
		},
	},
}
Missions.CONFIG = CONFIG

export type State = {
	version: number,
	dayKey: number,
	daily: { string },
	progress: { [string]: number },
	claimed: { [string]: boolean },
}

local defsById: { [string]: any } = {}
for _, def in CONFIG.Defs do
	defsById[def.id] = def
end

function Missions.dayKey(now: number): number
	return math.floor(now / CONFIG.SecondsPerDay)
end

local function pickDaily(dayKey: number): { string }
	local pool = {}
	for _, def in CONFIG.Defs do
		if def.kind == "daily" then
			table.insert(pool, def.id)
		end
	end
	local picked = {}
	local count = math.min(CONFIG.DailyCount, #pool)
	for i = 0, count - 1 do
		table.insert(picked, pool[(dayKey + i) % #pool + 1]) -- rotation déterministe
	end
	return picked
end

local function resetDaily(state: State, key: number)
	for _, id in state.daily do
		state.progress[id] = nil
		state.claimed[id] = nil
	end
	state.dayKey = key
	state.daily = pickDaily(key)
end

function Missions.newState(now: number): State
	local key = Missions.dayKey(now)
	return { version = CONFIG.StateVersion, dayKey = key, daily = pickDaily(key), progress = {}, claimed = {} }
end

-- Appelé avant toute lecture/écriture. Renvoie true si un reset quotidien a eu lieu.
function Missions.rollover(state: State, now: number): boolean
	local key = Missions.dayKey(now)
	if key > state.dayKey then -- jamais de retour en arrière (horloge incohérente ignorée)
		resetDaily(state, key)
		return true
	end
	return false
end

local function isActive(state: State, id: string): boolean
	local def = defsById[id]
	if not def then
		return false
	end
	if def.kind == "permanent" then
		return true
	end
	return table.find(state.daily, id) ~= nil
end

local function matches(def: any, event: any): boolean
	if def.event ~= event.type then
		return false
	end
	-- filtre boss : un evenement qui porte un identifiant de boss different ne valide pas la mission.
	-- Sans champ boss dans l'evenement (ancien serveur), le comportement historique est conserve.
	if def.boss ~= nil and event.boss ~= nil and event.boss ~= def.boss then
		return false
	end
	if def.filter then
		for k, v in def.filter do
			if event[k] ~= v then
				return false
			end
		end
	end
	return true
end

-- event = { type = "capture", amount = 1 (optionnel, défaut 1), animal = "Tiger", rarity = "Rare" }
-- Evenement boss : { type = "boss", boss = "LionAncestral" } (boss optionnel).
-- Renvoie la liste des ids de missions nouvellement terminées.
function Missions.applyEvent(state: State, event: any, now: number): { string }
	Missions.rollover(state, now)
	local completed = {}
	if type(event) ~= "table" or type(event.type) ~= "string" then
		return completed
	end
	local cap = CONFIG.MaxAmountPerEvent[event.type]
	if not cap then
		return completed -- événement hors missions : ignoré
	end
	local amount = event.amount == nil and 1 or event.amount
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount == math.huge then
		return completed
	end
	amount = math.min(amount, cap)
	for _, def in CONFIG.Defs do
		if isActive(state, def.id) and matches(def, event) then
			local before = state.progress[def.id] or 0
			if before < def.target then
				local after = math.min(def.target, before + amount)
				state.progress[def.id] = after
				if after >= def.target then
					table.insert(completed, def.id)
				end
			end
		end
	end
	return completed
end

-- Renvoie ok, reward|raison. Réclamer deux fois = une seule récompense.
function Missions.claim(state: State, id: string, now: number): (boolean, any)
	Missions.rollover(state, now)
	if type(id) ~= "string" or not isActive(state, id) then
		return false, "inconnue"
	end
	if state.claimed[id] then
		return false, "deja_reclamee"
	end
	local def = defsById[id]
	if (state.progress[id] or 0) < def.target then
		return false, "incomplete"
	end
	state.claimed[id] = true
	return true, { coins = def.reward.coins or 0, gems = def.reward.gems or 0 }
end

-- Renouvellement (MissionBoard) : une mission reclamee redevient disponible, progression remise a zero.
function Missions.renewOne(state: State, id: string): boolean
	if state.claimed[id] then
		state.claimed[id] = nil
		state.progress[id] = nil
		return true
	end
	return false
end

function Missions.anyClaimed(state: State): boolean
	return next(state.claimed) ~= nil
end

-- Renouvelle toutes les missions reclamees ; renvoie leur nombre.
function Missions.renewClaimed(state: State): number
	local ids = {}
	for id in pairs(state.claimed) do
		table.insert(ids, id)
	end
	for _, id in ids do
		Missions.renewOne(state, id)
	end
	return #ids
end

-- Vue pour l'interface : objectif, progression, récompense, statut.
function Missions.view(state: State, now: number): { any }
	Missions.rollover(state, now)
	local out = {}
	for _, def in CONFIG.Defs do
		if isActive(state, def.id) then
			local p = state.progress[def.id] or 0
			local status = state.claimed[def.id] and "claimed" or (p >= def.target and "claimable" or "active")
			table.insert(out, {
				id = def.id,
				kind = def.kind,
				label = def.label,
				target = def.target,
				progress = p,
				reward = def.reward,
				status = status,
			})
		end
	end
	return out
end

-- Migration/lecture rétrocompatible d'un état sauvegardé.
function Missions.fromSaved(saved: any, now: number): State
	local state = Missions.newState(now)
	if type(saved) == "table" then
		if type(saved.dayKey) == "number" then
			state.dayKey = saved.dayKey
		end
		if type(saved.daily) == "table" then
			state.daily = saved.daily
		end
		for id, v in pairs(type(saved.progress) == "table" and saved.progress or {}) do
			if defsById[id] and type(v) == "number" and v >= 0 then
				state.progress[id] = math.min(v, defsById[id].target)
			end
		end
		for id, v in pairs(type(saved.claimed) == "table" and saved.claimed or {}) do
			if defsById[id] and v == true then
				state.claimed[id] = true
			end
		end
	end
	Missions.rollover(state, now)
	return state
end

return Missions
