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
		run = 1, -- evenement a champs (fin de course) : plafonds par champ (FieldCap)
		collection = 1, -- evenement a champs (taille de la collection)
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
		-- v98 S4 : succes par paliers (longs). `field` : champ d'un evenement « run » (fin de course) ou « collection »
		-- (taille de la collection apres une capture) ; `best` : record (pas de cumul) ; `seed` : statistique du profil qui
		-- rattrape un joueur existant au chargement (Missions.seed) : rien de deja accompli n'est a refaire.
		{
			id = "p_capture_25",
			kind = "permanent",
			event = "capture",
			seed = "captures",
			target = 25,
			reward = { coins = 300 },
			label = "Capturer 25 animaux",
		},
		{
			id = "p_capture_100",
			kind = "permanent",
			event = "capture",
			seed = "captures",
			target = 100,
			reward = { coins = 1000 },
			label = "Capturer 100 animaux",
		},
		{
			id = "p_capture_300",
			kind = "permanent",
			event = "capture",
			seed = "captures",
			target = 300,
			reward = { coins = 2500 },
			label = "Capturer 300 animaux",
		},
		{
			id = "p_species_8",
			kind = "permanent",
			event = "collection",
			field = "species",
			best = true,
			seed = "species",
			target = 8,
			reward = { coins = 600 },
			label = "Posséder 8 espèces",
		},
		{
			id = "p_species_20",
			kind = "permanent",
			event = "collection",
			field = "species",
			best = true,
			seed = "species",
			target = 20,
			reward = { coins = 1500 },
			label = "Posséder 20 espèces",
		},
		{
			id = "p_species_40",
			kind = "permanent",
			event = "collection",
			field = "species",
			best = true,
			seed = "species",
			target = 40,
			reward = { coins = 3000 },
			label = "Posséder 40 espèces",
		},
		{
			id = "p_variants_15",
			kind = "permanent",
			event = "collection",
			field = "variants",
			best = true,
			seed = "variants",
			target = 15,
			reward = { coins = 500 },
			label = "Collectionner 15 variantes",
		},
		{
			id = "p_variants_40",
			kind = "permanent",
			event = "collection",
			field = "variants",
			best = true,
			seed = "variants",
			target = 40,
			reward = { coins = 1500 },
			label = "Collectionner 40 variantes",
		},
		{
			id = "p_dist_2000",
			kind = "permanent",
			event = "run",
			field = "distance",
			best = true,
			seed = "distance",
			target = 2000,
			reward = { coins = 400 },
			label = "Parcourir 2 000 m en une seule course",
		},
		{
			id = "p_dist_5000",
			kind = "permanent",
			event = "run",
			field = "distance",
			best = true,
			seed = "distance",
			target = 5000,
			reward = { coins = 1500 },
			label = "Parcourir 5 000 m en une seule course",
		},
		{
			id = "p_dist_10000",
			kind = "permanent",
			event = "run",
			field = "distance",
			best = true,
			seed = "distance",
			target = 10000,
			reward = { coins = 3500 },
			label = "Parcourir 10 000 m en une seule course",
		},
		{
			id = "p_swaps_25",
			kind = "permanent",
			event = "run",
			field = "swaps",
			best = true,
			seed = "swaps",
			target = 25,
			reward = { coins = 600 },
			label = "Enchaîner 25 sauts en une seule course",
		},
		{
			id = "p_distinct_6",
			kind = "permanent",
			event = "run",
			field = "distinct",
			best = true,
			seed = "distinct",
			target = 6,
			reward = { coins = 600 },
			label = "Monter 6 espèces différentes en une seule course",
		},
		{
			id = "p_distinct_10",
			kind = "permanent",
			event = "run",
			field = "distinct",
			best = true,
			seed = "distinct",
			target = 10,
			reward = { coins = 1500 },
			label = "Monter 10 espèces différentes en une seule course",
		},
	},
	-- plafond des champs des evenements « run » / « collection » (valeurs serveur, bornees quand meme)
	FieldCap = { distance = 1e6, swaps = 1000, distinct = 100, species = 1000, variants = 5000 },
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
		amount = nil -- un evenement a champs (« run », « collection ») n'a pas de montant
	else
		amount = math.min(amount, cap)
	end
	for _, def in CONFIG.Defs do
		if isActive(state, def.id) and matches(def, event) then
			local before = state.progress[def.id] or 0
			local value = amount
			if def.field then
				local v = event[def.field]
				value = (type(v) == "number" and v == v and v > 0 and v < math.huge)
						and math.min(math.floor(v), CONFIG.FieldCap[def.field] or 0)
					or nil
			end
			if value and value > 0 and before < def.target then
				local after = def.best and math.min(def.target, math.max(before, value))
					or math.min(def.target, before + value)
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

-- Rattrapage d'un joueur existant (au chargement, serveur) : stats = { captures, species, variants, distance, swaps,
-- distinct } lues dans le profil. Chaque succes a `seed` prend max(progression, stat) borne a sa cible ; rien n'est
-- verse ici (le succes devient reclamable). Renvoie les ids nouvellement termines.
function Missions.seed(state: State, stats: any): { string }
	local completed = {}
	if type(stats) ~= "table" then
		return completed
	end
	for _, def in CONFIG.Defs do
		local v = def.seed and stats[def.seed]
		if type(v) == "number" and v == v and v > 0 and v < math.huge then
			local before = state.progress[def.id] or 0
			local after = math.min(def.target, math.max(before, math.floor(v)))
			if after > before then
				state.progress[def.id] = after
				if after >= def.target then
					table.insert(completed, def.id)
				end
			end
		end
	end
	return completed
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
