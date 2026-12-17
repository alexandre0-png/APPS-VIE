--!strict
-- Service Missions (logique pure, serveur). Config injectée, versement via une fonction `grant` injectée
-- (= Economy.grant de la session Technique). Le client ne peut qu'appeler claim(id) : la progression vient
-- d'événements serveur (onEvent) et la récompense est lue dans la config, jamais dans la requête.
--
-- État par joueur (à sauvegarder via PlayerData) :
-- { dailyDay, weeklyWeek, active = { [id] = { step, progress } }, ready = { [id] = true }, claimed = { [id] = true } }
-- `claimed` des missions quotidiennes/hebdomadaires est purgé au changement de jour/semaine ; career/sponsor restent.

export type State = {
	dailyDay: number,
	weeklyWeek: number,
	active: { [string]: { step: number, progress: number } },
	ready: { [string]: boolean },
	claimed: { [string]: boolean },
	done: { [string]: boolean }, -- historique permanent des missions terminées (conditions missionDone)
}
export type Context = {
	level: number,
	licenses: { [string]: boolean },
	reputationTier: string,
	reputationTierRank: number,
}

local Service = {}
Service.__index = Service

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
	return { dailyDay = -1, weeklyWeek = -1, active = {}, ready = {}, claimed = {}, done = {} }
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

-- Appelé à la connexion et avant chaque lecture : renouvelle quotidiennes/hebdomadaires selon le jour UTC.
function Service.refresh(self: any, state: State, nowUnix: number, ctx: Context)
	local day = math.floor(nowUnix / 86400)
	local week = math.floor(day / 7)
	if day ~= state.dailyDay then
		for _, list in { self.cfg.Missions.Daily } do
			for _, m in list do
				state.active[m.id], state.ready[m.id], state.claimed[m.id] = nil, nil, nil
			end
		end
		state.dailyDay = day
		for _, m in self.cfg.Missions.pickDaily(day) do
			if meetsRequires(self, state, m, ctx) then
				state.active[m.id] = { step = 1, progress = 0 }
			end
		end
	end
	if week ~= state.weeklyWeek then
		for _, m in self.cfg.Missions.Weekly do
			state.active[m.id], state.ready[m.id], state.claimed[m.id] = nil, nil, nil
		end
		state.weeklyWeek = week
		for _, m in self.cfg.Missions.pickWeekly(week, self.cfg.Economy.WeeklyMissionCount) do
			if meetsRequires(self, state, m, ctx) then
				state.active[m.id] = { step = 1, progress = 0 }
			end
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
		local step = m.steps[st.step]
		if step.event == event and conditionsMatch(step.conditions, payload) then
			local inc = 1
			if step.mode == "sum" then
				local v = payload[evCfg.sumField]
				inc = if type(v) == "number" and v > 0 and v < 1e7 then v else 0
			end
			st.progress += inc
			if st.progress >= step.target then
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
	local r = m.reward
	local amounts: { [string]: number } = {}
	for _, key in { "coins", "tokens", "xp", "reputation" } do
		if r[key] and r[key] > 0 then
			amounts[key] = r[key]
		end
	end
	local ok = pcall(grant, "mission:" .. id, amounts)
	if not ok then
		state.claimed[id] = nil
		state.ready[id] = true
		return false, "grant_failed"
	end
	return true, nil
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
		local cur = m.steps[math.min(step, #m.steps)]
		table.insert(out, {
			id = id,
			kind = m.kind,
			slot = m.slot,
			sponsor = m.sponsor,
			titleKey = m.titleKey,
			status = status,
			step = step,
			steps = #m.steps,
			progress = math.min(progress, cur.target),
			target = cur.target,
			reward = table.clone(m.reward),
			estimatedMinutes = m.estimatedMinutes,
		})
	end
	for id, st in state.active do
		entry(id, "active", st.step, st.progress)
	end
	for id in state.ready do
		local m = self.byId[id]
		entry(id, "ready", #m.steps, m.steps[#m.steps].target)
	end
	table.sort(out, function(a, b)
		if a.kind ~= b.kind then
			return KIND_ORDER[a.kind] < KIND_ORDER[b.kind]
		end
		return a.id < b.id
	end)
	return out
end

-- Prochaines réinitialisations (secondes Unix) : minuit UTC pour les quotidiennes, lundi-époque pour les hebdomadaires.
function Service.resetTimes(_self: any, nowUnix: number): { daily: number, weekly: number }
	local day = math.floor(nowUnix / 86400)
	local week = math.floor(day / 7)
	return { daily = (day + 1) * 86400, weekly = (week + 1) * 7 * 86400 }
end

return Service
