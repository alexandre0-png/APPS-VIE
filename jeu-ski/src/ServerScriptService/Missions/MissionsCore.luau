--!strict
-- Service Missions (logique pure, serveur). Config injectée, versement via une fonction `grant` injectée
-- (= Economy.grant de la session Technique). Le client ne peut qu'appeler claim(id) : la progression vient
-- d'événements serveur (onEvent) et la récompense est lue dans la config, jamais dans la requête.
--
-- État par joueur (à sauvegarder via PlayerData) :
-- { dailyDay, weeklyWeek, active = { [id] = { step, progress } }, ready = { [id] = true }, claimed = { [id] = true } }
-- `claimed` des missions quotidiennes/hebdomadaires est purgé au changement de jour/semaine ; career/sponsor restent.
-- Missions terminées mais non réclamées à ce moment-là : passées dans `owed` (jamais effacées sans versement), puis versées par le
-- service avec un identifiant fondé sur la période où elles ont été gagnées (le même que celui d'une réclamation : jamais deux fois).
-- `targets` : cible propre au joueur fixée au tirage (débutant) ; absente = cible de la config. Ces deux champs manquent aux anciennes
-- sauvegardes : absents = vides.

export type State = {
	dailyDay: number,
	weeklyWeek: number,
	active: { [string]: { step: number, progress: number } },
	ready: { [string]: boolean },
	claimed: { [string]: boolean },
	done: { [string]: boolean }, -- historique permanent des missions terminées (conditions missionDone)
	owed: { [string]: { id: string, period: number } }?, -- terminées, non réclamées, période écoulée : à verser
	targets: { [string]: number }?, -- cible fixée au tirage pour ce joueur
}
export type Context = {
	level: number,
	licenses: { [string]: boolean },
	reputationTier: string,
	reputationTierRank: number,
}

-- Une entrée due, prête à verser (montants lus dans la config).
export type OwedEntry = { key: string, id: string, kind: string, period: number, amounts: { [string]: number } }

local Service = {}
Service.__index = Service

-- Garde-fou de taille de sauvegarde : versements en attente gardés (un versement refusé, solde plein par exemple, est retenté).
Service.MaxOwed = 30

-- cfg = { Missions, Economy, Progression } (modules de Config)
function Service.new(cfg: any)
	local byId: { [string]: any } = {}
	for _, list in { cfg.Missions.Daily, cfg.Missions.Weekly, cfg.Missions.Career, cfg.Missions.Sponsor } do
		for _, m in list do
			byId[m.id] = m
		end
	end
	return setmetatable({ cfg = cfg, byId = byId }, Service)
end

function Service.newState(_self: any): State
	return { dailyDay = -1, weeklyWeek = -1, active = {}, ready = {}, claimed = {}, done = {}, owed = {}, targets = {} }
end

local function tierRank(cfg: any, id: string): number
	for i, t in cfg.Progression.Reputation.tiers do
		if t.id == id then
			return i
		end
	end
	return 0
end

-- Contexte d'accès construit côté serveur depuis les données joueur.
function Service.context(self: any, level: number, licenses: { string }, reputationPoints: number): Context
	local set: { [string]: boolean } = {}
	for _, l in licenses do
		set[l] = true
	end
	local tier = self.cfg.Progression.reputationTier(reputationPoints)
	return { level = level, licenses = set, reputationTier = tier, reputationTierRank = tierRank(self.cfg, tier) }
end

local function meetsRequires(self: any, state: State, m: any, ctx: Context): boolean
	local req = m.requires
	if not req then
		return true
	end
	if req.level and ctx.level < req.level then
		return false
	end
	if req.license and not ctx.licenses[req.license] then
		return false
	end
	if req.reputationTier and ctx.reputationTierRank < tierRank(self.cfg, req.reputationTier) then
		return false
	end
	if req.missionDone and not state.done[req.missionDone] then
		return false
	end
	return true
end

local function activate(state: State, id: string)
	if not state.active[id] and not state.ready[id] and not state.claimed[id] and not state.done[id] then
		state.active[id] = { step = 1, progress = 0 }
	end
end

-- Tirage d'une mission quotidienne ou hebdomadaire. Débutant (`beginner` dans la config) : cible plus courte, fixée pour toute la
-- période ; monter de niveau dans la journée ne la rallonge pas.
local function begin(state: State, m: any, ctx: Context)
	state.active[m.id] = { step = 1, progress = 0 }
	local b = m.beginner
	if b and ctx.level < b.belowLevel then
		state.targets = state.targets or {}
		(state.targets :: any)[m.id] = b.target
	end
end

-- Cible d'une étape pour ce joueur : celle fixée au tirage si elle est valide (jamais au-dessus de la config), sinon celle de la config.
local function targetOf(state: State, m: any, step: any): number
	local own = m.beginner and state.targets and state.targets[m.id]
	if type(own) == "number" and own == own and own > 0 and own < step.target then
		return own
	end
	return step.target
end

function Service.targetFor(self: any, state: State, id: string): number?
	local m = self.byId[id]
	return m and targetOf(state, m, m.steps[#m.steps]) or nil
end

local function amountsOf(m: any): { [string]: number }
	local amounts: { [string]: number } = {}
	for _, key in { "coins", "tokens", "xp", "reputation" } do
		if m.reward[key] and m.reward[key] > 0 then
			amounts[key] = m.reward[key]
		end
	end
	return amounts
end

-- Fin de période : les missions prêtes de `list` deviennent dues, puis tout l'état de la période est effacé.
local function closePeriod(state: State, list: { any }, period: any)
	local owed = state.owed or {}
	state.owed = owed
	local p = if type(period) == "number" and period == period then period else 0
	for _, m in list do
		if state.ready[m.id] and not state.claimed[m.id] then
			owed[string.format("%s:%d", m.id, p)] = { id = m.id, period = p }
		end
		state.active[m.id], state.ready[m.id], state.claimed[m.id] = nil, nil, nil
		if state.targets then
			state.targets[m.id] = nil
		end
	end
	-- borne : les plus anciennes d'abord
	local keys = {}
	for key in owed do
		table.insert(keys, key)
	end
	if #keys > Service.MaxOwed then
		-- date commune : `period` compte des jours (≈ 20 800) pour le quotidien et des semaines (≈ 3 000) pour l'hebdomadaire, dont le dernier jour
		-- est retenu. Comparés bruts, les hebdomadaires, les plus grosses, partaient toujours les premières.
		local function dayOf(key: string): number
			local period = tonumber(owed[key].period) or 0
			return if period < 10000 then period * 7 + 3 else period
		end
		table.sort(keys, function(a, b)
			local pa, pb = dayOf(a), dayOf(b)
			return if pa ~= pb then pa < pb else a < b
		end)
		for i = 1, #keys - Service.MaxOwed do
			warn("[Missions] récompense due abandonnée (liste pleine) : " .. keys[i])
			owed[keys[i]] = nil
		end
	end
end

-- Semaine d'index `week` = lundi 00:00 UTC au lundi suivant (jour 0 = jeudi 1970-01-01), comme la course hebdomadaire.
local function weekOf(day: number): number
	return math.floor((day + 3) / 7)
end

-- Retire les missions qui n'existent plus dans la config (ancien profil). Renvoie, par type, le nombre d'entrées retirées
-- qui étaient encore en cours ou prêtes (les réclamées ne sont jamais remplacées : pas de seconde récompense).
local function dropUnknown(self: any, state: State): (number, number)
	local daily, weekly = 0, 0
	for _, map in { state.active :: any, state.ready :: any, state.claimed :: any } do
		for id in map do
			if not self.byId[id] then
				map[id] = nil
				if map ~= state.claimed then
					if string.sub(id, 1, 6) == "daily." then
						daily += 1
					elseif string.sub(id, 1, 7) == "weekly." then
						weekly += 1
					end
				end
			end
		end
	end
	for id in state.targets or {} do
		if not self.byId[id] then
			(state.targets :: any)[id] = nil
		end
	end
	return daily, weekly
end

local function present(state: State, id: string): boolean
	return state.active[id] ~= nil or state.ready[id] ~= nil or state.claimed[id] ~= nil
end

-- Appelé à la connexion et avant chaque lecture : renouvelle quotidiennes (jour UTC) et hebdomadaires (lundi UTC).
function Service.refresh(self: any, state: State, nowUnix: number, ctx: Context)
	local day = math.floor(nowUnix / 86400)
	local week = weekOf(day)
	local staleDaily, staleWeekly = dropUnknown(self, state)
	local function accept(m): boolean
		return meetsRequires(self, state, m, ctx)
	end
	if day ~= state.dailyDay then
		closePeriod(state, self.cfg.Missions.Daily, state.dailyDay)
		state.dailyDay = day
		for _, m in self.cfg.Missions.pickDaily(day, accept) do
			begin(state, m, ctx)
		end
	elseif staleDaily > 0 then
		-- mission du jour disparue en cours de journée : seul son créneau resté vide est rempli
		local used: { [string]: boolean } = {}
		for _, m in self.cfg.Missions.Daily do
			if present(state, m.id) then
				used[m.slot] = true
			end
		end
		for _, m in self.cfg.Missions.pickDaily(day, accept) do
			if not used[m.slot] then
				begin(state, m, ctx)
			end
		end
	end
	local count = self.cfg.Economy.WeeklyMissionCount
	if week ~= state.weeklyWeek then
		closePeriod(state, self.cfg.Missions.Weekly, state.weeklyWeek)
		state.weeklyWeek = week
		for _, m in self.cfg.Missions.pickWeekly(week, count, accept) do
			begin(state, m, ctx)
		end
	elseif staleWeekly > 0 then
		local have = 0
		for _, m in self.cfg.Missions.Weekly do
			if present(state, m.id) then
				have += 1
			end
		end
		for _, m in self.cfg.Missions.pickWeekly(week, count, accept) do
			if staleWeekly > 0 and have < count and not present(state, m.id) then
				begin(state, m, ctx)
				have += 1
				staleWeekly -= 1
			end
		end
	end
	-- étape sauvegardée hors bornes (mission raccourcie depuis) : reprise à la première
	for id, st in state.active do
		if not self.byId[id].steps[st.step] then
			st.step, st.progress = 1, 0
		end
	end
	-- carrière et sponsors : actives dès que l'accès est ouvert
	for _, list in { self.cfg.Missions.Career, self.cfg.Missions.Sponsor } do
		for _, m in list do
			if meetsRequires(self, state, m, ctx) then
				activate(state, m.id)
			end
		end
	end
end

local MEDAL_RANK = { bronze = 1, silver = 2, gold = 3 }

-- Course solo (moins de 3 arrivants : aucune place transmise) réussie avec au moins la médaille demandée.
-- `solo` et `medal` sont calculés par le serveur (Adapter.missionEvent / RewardBridge).
local function soloMedal(payload: { [string]: any }, minimum: string): boolean
	local need = MEDAL_RANK[minimum]
	return payload.solo == true and need ~= nil and (MEDAL_RANK[payload.medal] or 0) >= need
end

local function conditionsMatch(conditions: { [string]: any }?, payload: { [string]: any }): boolean
	if not conditions then
		return true
	end
	for key, expected in conditions do
		local v = payload[key]
		if key == "placeMax" then
			if type(payload.place) ~= "number" or payload.place > expected then
				return false
			end
		elseif key == "podiumOrMedal" then
			local podium = type(payload.place) == "number" and payload.place <= 3
			if not podium and not soloMedal(payload, expected) then
				return false
			end
		elseif key == "winOrMedal" then
			if payload.win ~= true and not soloMedal(payload, expected) then
				return false
			end
		elseif key == "redOrBlack" then
			local steep = payload.difficulty == "red" or payload.difficulty == "black"
			if steep ~= expected then
				return false
			end
		elseif key == "minScore" then
			if type(payload.score) ~= "number" or payload.score < expected then
				return false
			end
		elseif key == "minLevel" then
			if type(payload.level) ~= "number" or payload.level < expected then
				return false
			end
		elseif v ~= expected then
			return false
		end
	end
	return true
end

Service.conditionsMatch = conditionsMatch

-- Événement serveur (ex. "race_finished", { place = 2, difficulty = "red" }). Renvoie les ids passés à "prêt".
function Service.onEvent(self: any, state: State, event: string, payload: { [string]: any }): { string }
	local evCfg = self.cfg.Missions.Events[event]
	local completed: { string } = {}
	if not evCfg then
		return completed -- événement inconnu : ignoré
	end
	for id, st in state.active do
		local m = self.byId[id]
		local step = m and m.steps[st.step] -- ancien id ou ancienne étape : ignoré, nettoyé par refresh
		if step and step.event == event and conditionsMatch(step.conditions, payload) then
			local inc = 1
			if step.mode == "sum" then
				local v = payload[evCfg.sumField]
				inc = if type(v) == "number" and v > 0 and v < 1e7 then v else 0
			end
			st.progress += inc
			if st.progress >= targetOf(state, m, step) then
				if st.step >= #m.steps then
					state.active[id] = nil
					state.ready[id] = true
					state.done[id] = true
					table.insert(completed, id)
				else
					st.step += 1
					st.progress = 0
				end
			end
		end
	end
	table.sort(completed)
	return completed
end

-- Réclamation (seul point d'entrée client). grant(reason, amounts) : la couche Roblox y recueille les montants
-- (reason = "mission:<id>") puis verse via Economy.grant avec un txId ; une erreur de grant annule la réclamation.
-- Idempotent : un second appel ne verse rien. Renvoie ok, raison d'échec.
function Service.claim(self: any, state: State, id: any, grant: (string, { [string]: number }) -> any): (boolean, string?)
	if type(id) ~= "string" then
		return false, "invalid_id"
	end
	local m = self.byId[id]
	if not m then
		return false, "unknown_mission"
	end
	if state.claimed[id] then
		return false, "already_claimed"
	end
	if not state.ready[id] then
		return false, "not_ready"
	end
	state.claimed[id] = true -- marqué avant le versement : jamais de double paiement même si grant lève une erreur
	state.ready[id] = nil
	local ok = pcall(grant, "mission:" .. id, amountsOf(m))
	if not ok then
		state.claimed[id] = nil
		state.ready[id] = true
		return false, "grant_failed"
	end
	return true, nil
end

-- Période où la mission a été gagnée : jour UTC (quotidienne) ou semaine (hebdomadaire) du tirage ; nil pour les missions uniques.
function Service.periodOf(self: any, state: State, id: string): number?
	local m = self.byId[id]
	if m and m.kind == "daily" then
		return state.dailyDay
	elseif m and m.kind == "weekly" then
		return state.weeklyWeek
	end
	return nil
end

-- Versements dus, triés (période puis identifiant). Une entrée illisible ou une mission disparue de la config est ignorée.
function Service.owedList(self: any, state: State): { OwedEntry }
	local out: { OwedEntry } = {}
	for key, e in state.owed or {} do
		local m = type(e) == "table" and self.byId[e.id]
		if m and type(e.period) == "number" and e.period == e.period then
			table.insert(out, { key = key, id = e.id, kind = m.kind, period = e.period, amounts = amountsOf(m) })
		end
	end
	table.sort(out, function(a, b)
		return if a.period ~= b.period then a.period < b.period else a.id < b.id
	end)
	return out
end

-- Dates des versements dus, pour le message : "yesterday" (tout vient d'hier), "week" (semaine passée), "past" (plus ancien ou mêlé).
function Service.owedWhen(_self: any, entries: { OwedEntry }, nowUnix: number): string
	local day = math.floor(nowUnix / 86400)
	local yesterday, week = true, true
	for _, e in entries do
		yesterday = yesterday and e.kind == "daily" and e.period == day - 1
		week = week and e.kind == "weekly" and e.period == weekOf(day) - 1
	end
	return if yesterday then "yesterday" elseif week then "week" else "past"
end

-- Vue pour l'interface : données d'affichage seulement (titre = clé Locale, récompense lue dans la config).
-- Jamais de valeur modifiable par le client. Une entrée par mission active ou prête, triées par type puis identifiant.
export type ViewEntry = {
	id: string,
	kind: string,
	slot: string?,
	sponsor: string?,
	titleKey: string,
	status: string, -- "active" | "ready"
	step: number,
	steps: number,
	progress: number,
	target: number,
	reward: { coins: number?, tokens: number?, xp: number?, reputation: number?, unlock: string? },
	estimatedMinutes: number,
}

local KIND_ORDER = { daily = 1, weekly = 2, career = 3, sponsor = 4 }

function Service.view(self: any, state: State): { ViewEntry }
	local out: { ViewEntry } = {}
	local function entry(id: string, status: string, step: number, progress: number)
		local m = self.byId[id]
		if not m then
			return
		end
		local target = targetOf(state, m, m.steps[math.min(step, #m.steps)])
		table.insert(out, {
			id = id,
			kind = m.kind,
			slot = m.slot,
			sponsor = m.sponsor,
			titleKey = m.titleKey,
			status = status,
			step = step,
			steps = #m.steps,
			progress = math.min(progress, target),
			target = target,
			reward = table.clone(m.reward),
			estimatedMinutes = m.estimatedMinutes,
		})
	end
	for id, st in state.active do
		entry(id, "active", st.step, st.progress)
	end
	for id in state.ready do
		local m = self.byId[id]
		if m then
			entry(id, "ready", #m.steps, math.huge)
		end
	end
	table.sort(out, function(a, b)
		if a.kind ~= b.kind then
			return KIND_ORDER[a.kind] < KIND_ORDER[b.kind]
		end
		return a.id < b.id
	end)
	return out
end

-- Prochaines réinitialisations (secondes Unix) : minuit UTC pour les quotidiennes, lundi 00:00 UTC pour les hebdomadaires.
function Service.resetTimes(_self: any, nowUnix: number): { daily: number, weekly: number }
	local day = math.floor(nowUnix / 86400)
	-- semaine suivante : lundi 00:00 UTC
	return { daily = (day + 1) * 86400, weekly = ((weekOf(day) + 1) * 7 - 3) * 86400 }
end

return Service
