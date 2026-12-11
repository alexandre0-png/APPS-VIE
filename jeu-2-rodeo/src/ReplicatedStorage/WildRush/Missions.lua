--!strict
-- Missions : SUCCES permanents (logique pure, aucun service Roblox). Chaque succes se reclame UNE SEULE FOIS, pour toujours
-- (lot 7 : plus de renouvellement horaire, B6). Les missions quotidiennes et hebdomadaires sont dans MissionCycle.
-- Le serveur appelle applyEvent / claim ; le client ne peut jamais modifier la progression.

local Missions = {}

local CONFIG = {
	StateVersion = 1,
	-- plafond d'un seul événement (anti-exploit : un événement ne peut pas tout valider d'un coup)
	MaxAmountPerEvent = {
		distance = 1000,
		coins = 7000, -- D11 : total de caisses d'une course (garde-fou 2 000 x 3,2)
		crate = 1,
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
	progress: { [string]: number },
	claimed: { [string]: boolean },
}

local defsById: { [string]: any } = {}
for _, def in CONFIG.Defs do
	defsById[def.id] = def
end

function Missions.newState(_now: number?): State
	return { version = CONFIG.StateVersion, progress = {}, claimed = {} }
end

local function isActive(_state: State, id: string): boolean
	return defsById[id] ~= nil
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
function Missions.applyEvent(state: State, event: any, _now: number?): { string }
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
function Missions.claim(state: State, id: string, _now: number?): (boolean, any)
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

-- Vue pour l'interface : objectif, progression, récompense, statut.
function Missions.view(state: State, _now: number?): { any }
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

-- Migration/lecture rétrocompatible d'un état sauvegardé (les anciennes données quotidiennes sont ignorées).
function Missions.fromSaved(saved: any, now: number?): State
	local state = Missions.newState(now)
	if type(saved) == "table" then
		for id, v in pairs(type(saved.progress) == "table" and saved.progress or {}) do
			if defsById[id] and type(v) == "number" and v >= 0 and v == v then
				state.progress[id] = math.min(v, defsById[id].target)
			end
		end
		for id, v in pairs(type(saved.claimed) == "table" and saved.claimed or {}) do
			if defsById[id] and v == true then
				state.claimed[id] = true
			end
		end
	end
	return state
end

return Missions
