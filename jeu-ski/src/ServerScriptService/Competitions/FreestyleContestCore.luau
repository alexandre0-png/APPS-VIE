-- FreestyleContestCore : logique pure d'UN concours de freestyle (manches, scores, classement). Sans dépendance Roblox.
-- Le score de chaque manche est MESURÉ par Glisse (FreestyleApi.sessionFinished → résumé) ; le client ne fournit rien.
-- Phases : "lobby" -> "running" -> "collecting" (attente des résumés) -> "intermission" -> "running" … -> "ended".

local Core = {}
Core.__index = Core

Core.Errors = { NotLobby = "not_lobby", Full = "full", Duplicate = "duplicate", NotEnough = "not_enough_players" }

local function isNum(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function Core.new(cfg, contestId: string)
	return setmetatable({
		cfg = cfg,
		id = contestId,
		phase = "lobby",
		players = {},
		order = {},
		round = 0,
		runEndsAt = nil,
		graceEndsAt = nil,
		intermissionUntil = nil,
		createdAt = nil,
	}, Core)
end

function Core:addPlayer(key: string, now: number?)
	if self.phase ~= "lobby" then
		return false, Core.Errors.NotLobby
	end
	if self.players[key] then
		return false, Core.Errors.Duplicate
	end
	if #self.order >= self.cfg.MaxPlayers then
		return false, Core.Errors.Full
	end
	self.createdAt = self.createdAt or now
	self.players[key] = { key = key, runs = {}, connected = true, suspicious = 0 }
	table.insert(self.order, key)
	return true
end

function Core:removePlayer(key: string)
	local p = self.players[key]
	if not p then
		return false
	end
	if self.phase == "lobby" then
		self.players[key] = nil
		for i, k in self.order do
			if k == key then
				table.remove(self.order, i)
				break
			end
		end
	else
		p.connected = false
	end
	return true
end

local function connected(self): number
	local n = 0
	for _, k in self.order do
		if self.players[k].connected then
			n += 1
		end
	end
	return n
end

function Core:start(now: number)
	if self.phase ~= "lobby" then
		return false, Core.Errors.NotLobby
	end
	if #self.order < self.cfg.MinPlayers then
		return false, Core.Errors.NotEnough
	end
	self.round = 1
	self.phase = "running"
	self.runEndsAt = now + self.cfg.RunSeconds
	return true, self.runEndsAt
end

-- Ajoute un résumé de session de Glisse à la manche courante. summary = { score, factor, durationSec, suspicious,
-- discipline?, bestCombo?, tricksLanded?, startedAtServer? }. Une descente du parc dure moins de 20 s et ferme sa session en
-- sortant de la zone : une manche de RunSeconds en contient plusieurs, TOUTES comptées (score cumulé borné par MaxRunScore, qualité
-- cumulée bornée à 1, durées additionnées, figures suspectes cumulées). Session hors bornes : 0 point et signalée.
function Core:recordRun(key: string, summary)
	local p = self.players[key]
	if not p or (self.phase ~= "running" and self.phase ~= "collecting") then
		return false
	end
	-- Résumé d'une session ANTÉRIEURE à la manche (figures du lobby, de l'entracte, du placement) : refusé dès que Glisse fournit
	-- `startedAtServer` (horloge GetServerTimeNow, même que runEndsAt ; `startedAt` est en os.clock, non comparable). Un résumé
	-- sans `startedAtServer` n'est refusé que si `RequireSummaryStart` est actif.
	local run = p.runs[self.round]
	if type(summary) == "table" and isNum(summary.startedAtServer) then
		if summary.startedAtServer < self.runEndsAt - self.cfg.RunSeconds - 1 or summary.startedAtServer > self.runEndsAt then
			return false -- ouverte avant la manche, ou après sa fin (pendant l'attente des résumés)
		end
		if run and run.lastStart and summary.startedAtServer <= run.lastStart then
			return false -- même session livrée deux fois : comptée une seule fois
		end
	elseif self.cfg.RequireSummaryStart then
		return false
	end
	local ok = type(summary) == "table" and isNum(summary.score) and summary.score >= 0 and summary.score <= self.cfg.MaxRunScore
	if not run then
		run = { score = 0, factor = 0, durationSec = 0, bestCombo = 0, tricks = 0, sessions = 0, invalid = false }
		p.runs[self.round] = run
	end
	run.sessions += 1
	if type(summary) == "table" and isNum(summary.startedAtServer) then
		run.lastStart = summary.startedAtServer
	end
	if ok then
		run.score = math.min(self.cfg.MaxRunScore, run.score + math.floor(summary.score))
		run.factor = math.min(1, run.factor + (if isNum(summary.factor) then math.clamp(summary.factor, 0, 1) else 0))
		run.durationSec += if isNum(summary.durationSec) then math.max(0, summary.durationSec) else 0
		run.bestCombo = math.max(run.bestCombo, if isNum(summary.bestCombo) then summary.bestCombo else 0)
		run.tricks += if isNum(summary.tricksLanded) then math.max(0, math.floor(summary.tricksLanded)) else 0
		run.discipline = run.discipline or (if type(summary.discipline) == "string" then summary.discipline else nil)
	else
		run.invalid = true
	end
	-- Figures suspectes : seuls les rejets de type triche (rotation, durée de vol) comptent ; les rejets balistiques d'un
	-- joueur honnête (latence) ne mènent pas à la disqualification. Sans détail `rejected`, on retient le compteur de Glisse.
	if type(summary) == "table" and type(summary.rejected) == "table" then
		for reason, n in summary.rejected do
			if self.cfg.SuspiciousReasons[reason] and isNum(n) and n > 0 then
				p.suspicious += math.floor(n)
			end
		end
	elseif type(summary) == "table" and isNum(summary.suspicious) and summary.suspicious > 0 then
		p.suspicious += math.floor(summary.suspicious)
	end
	if not ok then
		p.suspicious += 1
	end
	if self.phase == "collecting" then
		p.settled = self.round -- dernière session de la manche reçue
	end
	return true
end

-- Rien d'autre à attendre de ce joueur pour la manche (aucune session ouverte à la fin de manche, sessions déjà comptées).
function Core:settle(key: string)
	local p = self.players[key]
	if p and p.runs[self.round] then
		p.settled = self.round
	end
end

local function allRecorded(self): boolean
	for _, k in self.order do
		local p = self.players[k]
		if p.connected and p.settled ~= self.round then
			return false
		end
	end
	return true
end

-- Avance le temps. Retour : actions { type = "run_start"|"run_end"|"ended", round }.
-- "run_end" : le contrôleur doit appeler FreestyleApi.endSession pour chaque joueur connecté (sa session encore ouverte se
-- ferme et s'ajoute à la manche), puis Core:settle s'il n'avait plus de session ouverte.
function Core:update(now: number)
	local actions = {}
	if self.phase == "ended" or self.phase == "lobby" then
		return actions
	end
	if connected(self) < 1 then
		self.phase = "ended"
		table.insert(actions, { type = "ended", reason = "empty" })
		return actions
	end
	if self.phase == "running" and now >= self.runEndsAt then
		self.phase = "collecting"
		self.graceEndsAt = now + self.cfg.SummaryGraceSeconds
		table.insert(actions, { type = "run_end", round = self.round })
	end
	if self.phase == "collecting" and (allRecorded(self) or now >= self.graceEndsAt) then
		for _, k in self.order do
			local p = self.players[k]
			if p.connected and not p.runs[self.round] then
				p.runs[self.round] = { score = 0, factor = 0, durationSec = 0, bestCombo = 0, invalid = true, missing = true }
			end
		end
		if self.round >= self.cfg.Rounds then
			self.phase = "ended"
			table.insert(actions, { type = "ended", reason = "complete" })
		else
			self.phase = "intermission"
			self.intermissionUntil = now + self.cfg.IntermissionSeconds
		end
	elseif self.phase == "intermission" and now >= self.intermissionUntil then
		self.round += 1
		self.phase = "running"
		self.runEndsAt = now + self.cfg.RunSeconds
		table.insert(actions, { type = "run_start", round = self.round })
	end
	return actions
end

-- Classement final : total des manches valides, départage par meilleur combo. Disqualifiés (trop de figures suspectes) et
-- déconnectés sans manche complète en fin de liste, sans rang. Retour : liste { key, rank?, total, status, ... } ou nil.
function Core:results()
	if self.phase ~= "ended" then
		return nil
	end
	local list = {}
	for _, k in self.order do
		local p = self.players[k]
		local total, best, duration, factor, discipline = 0, 0, 0, 0, nil
		local played = 0
		for _, r in p.runs do
			if not r.missing then
				played += 1
			end
			total += r.score
			best = math.max(best, r.bestCombo)
			duration += r.durationSec
			factor = math.max(factor, r.factor)
			discipline = discipline or r.discipline
		end
		local status = "ranked"
		if p.suspicious > self.cfg.MaxSuspicious then
			status = "dq"
		elseif not p.connected or played < self.cfg.Rounds then
			status = "incomplete"
		end
		table.insert(list, {
			key = k,
			status = status,
			total = total,
			bestCombo = best,
			durationSec = duration,
			factor = factor,
			discipline = discipline,
			played = played,
			suspicious = p.suspicious,
		})
	end
	local group = { ranked = 1, incomplete = 2, dq = 3 }
	table.sort(list, function(a, b)
		if group[a.status] ~= group[b.status] then
			return group[a.status] < group[b.status]
		end
		if a.total ~= b.total then
			return a.total > b.total
		end
		if a.bestCombo ~= b.bestCombo then
			return a.bestCombo > b.bestCombo
		end
		return a.key < b.key
	end)
	local prev
	for i, e in list do
		if e.status == "ranked" then
			if prev and prev.total == e.total and prev.bestCombo == e.bestCombo then
				e.rank = prev.rank
			else
				e.rank = i
			end
			prev = e
		end
	end
	return list
end

return Core
