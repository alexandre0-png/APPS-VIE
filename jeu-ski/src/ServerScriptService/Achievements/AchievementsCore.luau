--!strict
-- AchievementsCore : progression des succès (logique pure, testée sous Lune). Aucune dépendance Roblox.
-- État (persisté dans PlayerData.progression.ach) : { progress = { [id] = n }, seen = { [id] = { [valeur] = true } }, done = { [id] = true }, pending = { [id] = true } }
--   done    : succès obtenu (jamais retiré) ; pending : obtenu mais récompense cosmétique pas encore remise (reprise idempotente).
-- Entrées : événements serveur (mêmes que les missions) ; les valeurs du payload sont revalidées ici (type, taille, bornes).

local Core = {}
Core.__index = Core

local MAX_VALUE_LEN = 40
local MAX_SUM_STEP = 1e7

-- cfg = { List = { succès }, conditionsMatch = (conditions, payload) -> boolean, trackCounts = { [difficulté] = n } }
function Core.new(cfg: any)
	local self = setmetatable({ cfg = cfg, byId = {}, list = {} }, Core)
	for _, def in cfg.List do
		local copy = table.clone(def)
		if copy.tracksOf then
			copy.target = (cfg.trackCounts and cfg.trackCounts[copy.tracksOf]) or 0
		end
		-- un succès sans cible atteignable (aucune piste de cette couleur) est ignoré : jamais obtenu par erreur
		if type(copy.target) == "number" and copy.target >= 1 then
			self.byId[copy.id] = copy
			table.insert(self.list, copy)
		end
	end
	return self
end

function Core:newState()
	return { progress = {}, seen = {}, done = {}, pending = {} }
end

local function isCount(n: any, max: number): boolean
	return type(n) == "number" and n == n and n >= 0 and n <= max and math.floor(n) == n
end

-- Profil ancien ou altéré : champs créés, valeurs nettoyées, ensembles bornés par la cible.
function Core:normalize(state: any)
	state.progress = type(state.progress) == "table" and state.progress or {}
	state.seen = type(state.seen) == "table" and state.seen or {}
	state.done = type(state.done) == "table" and state.done or {}
	state.pending = type(state.pending) == "table" and state.pending or {}
	for id in state.progress do
		local def = self.byId[id]
		if not def or not isCount(state.progress[id], def.target) then
			state.progress[id] = if def and type(state.progress[id]) == "number" and state.progress[id] == state.progress[id] then math.clamp(math.floor(state.progress[id]), 0, def.target) else nil
		end
	end
	for id, set in state.seen do
		local def = self.byId[id]
		if not def or def.mode ~= "distinct" or type(set) ~= "table" then
			state.seen[id] = nil
		else
			local n = 0
			for k, v in set do
				n += 1
				if type(k) ~= "string" or #k > MAX_VALUE_LEN or v ~= true or n > def.target then
					set[k] = nil
				end
			end
		end
	end
	for id in state.done do
		if not self.byId[id] then
			state.done[id] = nil
		else
			state.done[id] = true
		end
	end
	for id in state.pending do
		if not self.byId[id] or not state.done[id] then
			state.pending[id] = nil
		end
	end
	return state
end

-- Applique un événement serveur. Retour : liste triée des succès nouvellement obtenus.
function Core:onEvent(state: any, event: string, payload: any): { string }
	local completed = {}
	if type(payload) ~= "table" then
		payload = {}
	end
	for _, def in self.list do
		if def.event == event and not state.done[def.id] and self.cfg.conditionsMatch(def.conditions, payload) then
			local mode = def.mode or "count"
			local progress = state.progress[def.id] or 0
			if mode == "count" then
				progress += 1
			elseif mode == "sum" then
				local v = payload[def.sumField]
				if type(v) == "number" and v == v and v > 0 and v < MAX_SUM_STEP then
					progress += math.floor(v)
				end
			elseif mode == "distinct" then
				local v = payload[def.distinct]
				if type(v) == "string" and #v > 0 and #v <= MAX_VALUE_LEN then
					local set = state.seen[def.id] or {}
					state.seen[def.id] = set
					if not set[v] then
						set[v] = true
						progress = 0
						for _ in set do
							progress += 1
						end
					end
				end
			end
			progress = math.min(progress, def.target)
			state.progress[def.id] = progress
			if progress >= def.target then
				state.done[def.id] = true
				state.pending[def.id] = true
				state.seen[def.id] = nil -- ensemble inutile une fois le succès obtenu
				table.insert(completed, def.id)
			end
		end
	end
	table.sort(completed)
	return completed
end

-- Liste d'affichage (ordre de la config) : { id, titleKey, descKey, progress, target, done, item }.
function Core:view(state: any, itemIdOf: (any) -> string)
	local out = {}
	for _, def in self.list do
		local done = state.done[def.id] == true
		table.insert(out, {
			id = def.id,
			titleKey = def.titleKey,
			descKey = def.descKey,
			progress = if done then def.target else (state.progress[def.id] or 0),
			target = def.target,
			done = done,
			item = itemIdOf(def),
		})
	end
	return out
end

return Core
