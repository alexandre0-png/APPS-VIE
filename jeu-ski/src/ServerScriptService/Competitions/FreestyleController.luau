-- FreestyleController : orchestration serveur des concours de freestyle (inscription, manches, classement, récompenses).
-- Sans API Roblox : environnement injecté, testé sous Lune avec une fausse FreestyleApi.
-- Le score vient de Glisse (FreestyleApi.sessionFinished → handler de concours) ; ce contrôleur ne mesure rien et ne
-- reçoit aucune valeur du client. Récompenses : Progression.reportPlan uniquement (plan + ctx mesurés côté serveur).
--
-- deps = { now, cfg = Config/Competitions.Freestyle, bridgeCfg, minRunSeconds, modules = { ContestCore },
--   api = { setContestHandler(player, fn?), endSession(player), getLive(player) } (FreestyleApi), send(key, remote, payload),
--   contentKey? (GlisseConfig.freestyle.contentKey), canEnter?(key, trackId), isBusy?(key) (inscription refusée), isBlocked?(key) (non plaçable : retiré avec motif ; défaut isBusy), playerOf(key), teleport(key, pos, lookAt?, { valid, arrived, cancelled }?) -> "pending" si différé, progression = { reportPlan }, boards? = GlobalBoards }

local Controller = {}
Controller.__index = Controller

Controller.Errors = {
	Cooldown = "cooldown",
	Busy = "already_in_contest",
	Elsewhere = "busy_elsewhere", -- sur une remontée, en bataille ou dans une course : pas « déjà inscrit »
	NoZone = "no_zone",
	TooMany = "too_many_contests",
	NotInContest = "not_in_contest",
	Full = "full",
	NotOpen = "contest_not_open",
	NoLicense = "no_license",
}

Controller.NotEnoughPlayers = "not_enough_players" -- motif de sortie automatique de l'inscription
Controller.Unplaceable = "busy_elsewhere" -- motif d'un retrait au placement (jamais muet : Notify freestyle.left.busy)

function Controller.new(deps)
	return setmetatable({
		d = deps,
		contests = {},
		byPlayer = {},
		openLobby = nil,
		lastAction = {},
		counter = 0,
		stats = { contests = 0, ended = 0, rewarded = 0 },
	}, Controller)
end

local function allow(self, key, action, now): boolean
	local a = self.lastAction[key]
	if not a then
		a = {}
		self.lastAction[key] = a
	end
	if a[action] and now - a[action] < self.d.cfg.ActionCooldown then
		return false
	end
	a[action] = now
	return true
end

local function count(t): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

local function broadcast(self, c, payload)
	for _, k in c.core.order do
		if c.core.players[k].connected then
			self.d.send(k, "FreestyleState", payload)
		end
	end
end

-- Inscriptions : état envoyé à chaque inscrit, à chaque changement. `startsAt` n'existe que si le nombre requis est atteint.
local function sendLobby(self, c)
	local waiting = { count = #c.core.order, min = self.d.cfg.MinPlayers }
	broadcast(self, c, {
		phase = "lobby",
		contestId = c.id,
		startsAt = if waiting.count >= waiting.min then c.startsAt else nil,
		waiting = waiting,
	})
end

-- Score et combo en direct (valeurs SERVEUR de FreestyleApi.getLive), diffusés à 2 Hz maximum par concours.
local LIVE_INTERVAL = 0.5

local function pushLive(self, c, now: number)
	if now - (c.lastLive or -math.huge) < LIVE_INTERVAL then
		return
	end
	c.lastLive = now
	for _, k in c.core.order do
		local p = c.core.players[k]
		local player = self.d.playerOf(k)
		if p.connected and player then
			local ok, live = pcall(self.d.api.getLive, player)
			-- entre deux descentes (aucune session ouverte), le cumul de la manche reste affiché
			local run = p.runs[c.core.round]
			if ok and (type(live) == "table" or run) then
				live = if type(live) == "table" then live else {}
				local banked = 0
				for round, past in p.runs do
					if round < c.core.round then
						banked += past.score
					end
				end
				local score = math.min(self.d.cfg.MaxRunScore, (if run then run.score else 0) + (live.score or 0))
				self.d.send(k, "FreestyleState", {
					phase = "live",
					contestId = c.id,
					round = c.core.round,
					score = score,
					combo = live.combo or 0,
					tricksLanded = (if run then run.tricks or 0 else 0) + (live.tricksLanded or 0),
					total = banked + score,
					runEndsAt = c.core.runEndsAt,
				})
			end
		end
	end
end

-- Pose le handler de concours (Glisse ne verse plus rien) de chaque joueur connecté : au DÉPART du concours seulement, pour
-- que les sessions libres du lobby soient récompensées normalement par Glisse.
local function arm(self, c)
	for _, k in c.core.order do
		local p = c.core.players[k]
		local player = self.d.playerOf(k)
		if p.connected and player then
			self.d.api.setContestHandler(player, function(summary)
				if c.flushing then
					return -- session antérieure à la manche : ignorée
				end
				c.core:recordRun(k, summary)
			end)
		end
	end
end

-- Termine toute session de freestyle en cours AVANT la téléportation de départ de manche : les figures du lobby, de
-- l'entracte ou du placement ne comptent pas (le résumé reçu pendant le vidage est ignoré).
local function flushOne(self, c, k: string)
	local p = c.core.players[k]
	local player = self.d.playerOf(k)
	if p and p.connected and player then
		local was = c.flushing
		c.flushing = true
		pcall(self.d.api.endSession, player)
		c.flushing = was
	end
end

local function flush(self, c)
	for _, k in c.core.order do
		flushOne(self, c, k)
	end
end

-- Joueur que le concours ne peut pas déplacer (match de bataille en cours…). Une remontée n'en fait PAS partie : le placement
-- passe par AntiExploit.reposition, qui le descend proprement (LiftService libère son siège).
local function blocked(self, k: string): boolean
	local check = self.d.isBlocked or self.d.isBusy
	return check ~= nil and check(k) == true
end

-- Retrait décidé par le serveur au placement : motif dans l'état et message traduit, jamais d'exclusion muette.
local function removeBusy(self, k: string)
	if self:leave(k, Controller.Unplaceable) then
		self.d.send(k, "Notify", "freestyle.left.busy")
	end
end

local function place(self, c)
	local spawns = c.zone.spawns or {}
	if #spawns == 0 then
		return
	end
	for i, k in c.core.order do
		if c.core.players[k].connected then
			-- re-contrôle au placement : un joueur entré entre-temps en bataille est retiré du concours, avec son motif
			if blocked(self, k) then
				removeBusy(self, k)
			else
				local state = self.d.teleport(k, spawns[((i - 1) % #spawns) + 1], nil, {
					valid = function()
						return self.contests[c.id] == c and self.byPlayer[k] == c.id and not blocked(self, k)
					end,
					arrived = function()
						c.placing[k] = nil
						flushOne(self, c, k) -- figures faites pendant le chargement du parc : hors concours
					end,
					cancelled = function()
						c.placing[k] = nil
						if self.byPlayer[k] == c.id and blocked(self, k) then
							removeBusy(self, k)
						end
					end,
				})
				c.placing[k] = if state == "pending" then true else nil
			end
		end
	end
end

local function release(self, c)
	for _, k in c.core.order do
		-- seuls les joueurs encore rattachés à CE concours perdent leur handler (un joueur parti vers un autre concours le garde)
		if self.byPlayer[k] == c.id then
			local player = self.d.playerOf(k)
			if player then
				self.d.api.setContestHandler(player, nil)
			end
		end
		if self.byPlayer[k] == c.id then
			self.byPlayer[k] = nil
			if self.d.activity then
				self.d.activity:release(k, "freestyle")
			end
		end
	end
	self.contests[c.id] = nil
	if self.openLobby == c.id then
		self.openLobby = nil
	end
end

function Controller:join(key: any)
	local now = self.d.now()
	local E = Controller.Errors
	if type(key) ~= "string" then
		return false, E.NotOpen
	end
	if not allow(self, key, "join", now) then
		return false, E.Cooldown
	end
	if self.byPlayer[key] then
		return false, E.Busy
	end
	if (self.d.activity and self.d.activity:current(key) ~= nil) or (self.d.isBusy and self.d.isBusy(key)) then
		return false, E.Elsewhere
	end
	local zone = self.d.cfg.Zones[1]
	if not zone then
		return false, E.NoZone
	end
	-- licence / niveau de la piste du parc : sinon le concours téléporterait au parc en contournant le télésiège
	if self.d.canEnter and not self.d.canEnter(key, zone.trackId) then
		return false, E.NoLicense
	end
	local c = self.openLobby and self.contests[self.openLobby]
	if c and c.core.phase ~= "lobby" then
		c = nil
	end
	if not c then
		if count(self.contests) >= self.d.cfg.MaxConcurrentContests then
			return false, E.TooMany
		end
		self.counter += 1
		local id = string.format("f%d_%d", self.counter, math.floor(now))
		c = { id = id, zone = zone, startsAt = now + self.d.cfg.LobbySeconds, joinedAt = {}, placing = {}, core = self.d.modules.ContestCore.new(self.d.cfg, id) }
		local J = self.d.modules.Jury
		if J and self.d.cfg.Jury then
			c.jury = J.new(self.d.cfg.Jury)
			c.event = zone.event or self.d.cfg.Jury.DefaultEvent
		end
		self.contests[id] = c
		self.openLobby = id
		self.stats.contests += 1
	end
	local ok, err = c.core:addPlayer(key, now)
	if not ok then
		return false, if err == "full" then E.Full else E.NotOpen
	end
	self.byPlayer[key] = c.id
	if self.d.activity then
		self.d.activity:claim(key, "freestyle")
	end
	c.joinedAt[key] = now
	if #c.core.order == self.d.cfg.MinPlayers then
		c.startsAt = math.max(c.startsAt, now + self.d.cfg.ReadySeconds) -- joueur requis arrivé tard : pas de départ immédiat
	end
	sendLobby(self, c)
	return true, c.id
end

-- reason : motif d'une sortie décidée par le serveur (nil : départ demandé par le joueur).
function Controller:leave(key: string, reason: string?)
	local id = self.byPlayer[key]
	if not id then
		return false, Controller.Errors.NotInContest
	end
	local c = self.contests[id]
	self.byPlayer[key] = nil
	if self.d.activity then
		self.d.activity:release(key, "freestyle")
	end
	local player = self.d.playerOf(key)
	if player then
		self.d.api.setContestHandler(player, nil)
	end
	self.d.send(key, "FreestyleState", { phase = "left", contestId = id, reason = reason }) -- l'écran du joueur parti se ferme (aucun état orphelin)
	if c then
		c.core:removePlayer(key)
		-- le joueur parti garde ses figures jusqu'à la fin (classement « incomplet ») : rien à purger ici, le jury meurt avec le concours
		if c.core.phase == "lobby" then
			if #c.core.order == 0 then
				release(self, c)
			else
				sendLobby(self, c)
			end
		end
	end
	return true
end

function Controller:requestLeave(key: string)
	if not allow(self, key, "leave", self.d.now()) then
		return false, Controller.Errors.Cooldown
	end
	return self:leave(key)
end

function Controller:forget(key: string)
	self.lastAction[key] = nil
end

-- Figure validée par Glisse (FreestyleApi.trickLanded) : retenue pour la note du jury de la manche EN COURS seulement
-- (hors manche, entracte ou lobby : ignorée). Le client ne fournit rien.
function Controller:onTrick(key: string, trick: any)
	local id = self.byPlayer[key]
	local c = id and self.contests[id]
	if not c or not c.jury or c.core.phase ~= "running" then
		return false
	end
	local p = c.core.players[key]
	if not p or not p.connected or c.placing[key] then
		return false
	end
	return c.jury:add(key, c.core.round, trick)
end

-- Classement provisoire (total des manches jouées) : { { key, total } } trié, 5 premiers.
local function provisional(c)
	local list = {}
	for _, k in c.core.order do
		local p = c.core.players[k]
		local total = 0
		for _, r in p.runs do
			total += r.score
		end
		table.insert(list, { key = k, total = total, connected = p.connected })
	end
	table.sort(list, function(a, b)
		if a.total ~= b.total then
			return a.total > b.total
		end
		return a.key < b.key
	end)
	return list
end

-- Résultat de la manche qui vient de se terminer : score mesuré, notes du jury, rang provisoire, tableau des 5 premiers.
local function sendRoundResult(self, c, round: number)
	local list = provisional(c)
	local top = {}
	for i = 1, math.min(5, #list) do
		top[i] = { key = list[i].key, total = list[i].total }
	end
	for i, e in list do
		local p = c.core.players[e.key]
		if p.connected then
			local run = p.runs[round]
			local jury = if c.jury then c.jury:round(e.key, round, c.event) else nil
			self.d.send(e.key, "FreestyleState", {
				phase = "round_result",
				contestId = c.id,
				round = round,
				rounds = self.d.cfg.Rounds,
				score = if run then run.score else 0,
				total = e.total,
				rank = i,
				players = #list,
				notes = if jury then jury.notes else nil,
				jury = if jury then jury.total else nil,
				tricks = if jury then jury.tricks else nil,
				best = if jury then jury.best else nil,
				missing = run ~= nil and run.missing == true,
				top = top,
				nextAt = c.core.intermissionUntil,
			})
		end
	end
end

local function finalize(self, c, now: number)
	local d = self.d
	local present = {} -- encore rattachés : seuls destinataires de l'écran final (un joueur parti est peut-être dans une autre épreuve)
	for _, k in c.core.order do
		present[k] = self.byPlayer[k] == c.id
	end
	release(self, c) -- retiré AVANT tout paiement (aucune finalisation rejouée si reportPlan cède la main)
	local results = c.core:results()
	self.stats.ended += 1
	local ranked = 0
	for _, e in results do
		if e.status == "ranked" and e.total > 0 then
			ranked += 1
		end
	end
	-- peloton trop petit (concours à deux, complices) : traité comme solo — qualité plafonnée, aucun rang transmis
	local solo = ranked < d.cfg.MinPlayersForRewards
	local podium = {}
	for _, e in results do
		if e.status == "ranked" and e.rank and e.rank <= 3 and e.total > 0 and not solo and #podium < 3 then
			table.insert(podium, { key = e.key, rank = e.rank, total = e.total })
		end
	end
	for _, e in results do
		local rewarded = false
		local rewardReason = nil
		if e.status ~= "ranked" then
			rewardReason = e.status -- dq | incomplete
		elseif e.total <= 0 then
			rewardReason = "no_score"
		elseif e.durationSec < d.minRunSeconds then
			rewardReason = "too_short"
		else
			rewardReason = "unavailable" -- effacé si le versement aboutit
		end
		if e.status == "ranked" and e.total > 0 and e.durationSec >= d.minRunSeconds then
			local plan = {
				rewardKey = "freestyle",
				quality = if solo then math.min(e.factor, d.cfg.SoloQualityCap) else e.factor,
				rank = if solo then nil else e.rank,
				result = if solo then "finish" elseif e.rank == 1 then "win" elseif e.rank <= 3 then "podium" else "finish",
				txId = string.sub("freestyle:" .. c.id .. ":" .. e.key, 1, 64),
				solo = solo,
			}
			local ctx = {
				-- clé de contenu COMMUNE avec les sessions libres de Glisse (GlisseConfig.freestyle.contentKey) : une seule échelle de dégressivité
				content = string.sub(d.contentKey or "snowpark", 1, d.bridgeCfg.MaxContentLength),
				durationSec = e.durationSec,
				discipline = e.discipline or d.bridgeCfg.DefaultDiscipline, -- mesurée par Glisse (serveur)
				trackId = c.zone.id,
				score = e.total,
			}
			local player = d.playerOf(e.key)
			if player then
				local ok, res = pcall(d.progression.reportPlan, player, plan, ctx)
				rewarded = ok and res ~= nil and res.ok == true
				if rewarded then
					rewardReason = nil
					self.stats.rewarded += 1
				end
			end
			if d.boards then
				pcall(d.boards.submitScore, d.boards, c.zone.id, e.key, e.total, now)
			end
		end
		-- record personnel de score sur ce parc (si le carnet est branché) : ancien meilleur fourni pour l'écran de résultat
		local newRecord, previousBest = false, nil
		if e.status == "ranked" and e.total > 0 and d.recordsUpdate and d.modules.Records then
			pcall(d.recordsUpdate, e.key, function(book)
				local r = d.modules.Records.submitScore(book, c.zone.id, e.total, now)
				newRecord, previousBest = r.isPersonalBest == true, r.previousBest
			end)
		end
		local jury = if c.jury then c.jury:summary(e.key, d.cfg.Rounds, c.event) else nil
		local roundScores = {}
		local p = c.core.players[e.key]
		for r = 1, d.cfg.Rounds do
			roundScores[r] = if p.runs[r] then p.runs[r].score else 0
		end
		if not present[e.key] or self.byPlayer[e.key] ~= nil then
			continue
		end
		d.send(e.key, "FreestyleState", {
			phase = "ended",
			contestId = c.id,
			rank = e.rank,
			status = e.status,
			total = e.total,
			players = #results,
			reward = rewarded,
			rewardReason = rewardReason, -- dq | incomplete | no_score | too_short | unavailable
			medal = if e.status == "ranked" and d.modules.Jury and not solo then d.modules.Jury.medal(e.rank, false) else nil,
			event = c.event,
			notes = jury and jury.notes or nil,
			jury = jury and jury.total or nil,
			tricks = jury and jury.tricks or nil,
			best = jury and jury.best or nil,
			rounds = roundScores,
			record = newRecord,
			previousBest = previousBest,
			podium = podium,
		})
	end
end

function Controller:tick(now: number)
	local list = {}
	for _, c in self.contests do
		table.insert(list, c)
	end
	for _, c in list do
		local core = c.core
		if core.phase == "lobby" then
			if #core.order < self.d.cfg.MinPlayers then
				-- pas assez d'inscrits : l'attente continue, puis chacun sort au bout de QueueTimeoutSeconds
				for _, k in table.clone(core.order) do
					if now - (c.joinedAt[k] or now) >= self.d.cfg.QueueTimeoutSeconds then
						self:leave(k, Controller.NotEnoughPlayers)
						self.d.send(k, "Notify", "freestyle.queue.timeout")
					end
				end
			elseif now >= c.startsAt then
				local ok, endsAt = core:start(now)
				if ok then
					self.openLobby = if self.openLobby == c.id then nil else self.openLobby
					arm(self, c)
					flush(self, c)
					place(self, c)
					broadcast(self, c, { phase = "running", contestId = c.id, round = core.round, rounds = self.d.cfg.Rounds, runEndsAt = endsAt })
				else
					broadcast(self, c, { phase = "cancelled", contestId = c.id })
					release(self, c)
				end
			end
		else
			if core.phase == "running" then
				pushLive(self, c, now)
			end
			for _, a in core:update(now) do
				if a.type == "run_end" then
					broadcast(self, c, { phase = "collecting", contestId = c.id, round = a.round })
					for _, k in core.order do
						local p = core.players[k]
						local player = self.d.playerOf(k)
						if p.connected and player then
							local okLive, live = pcall(self.d.api.getLive, player)
							pcall(self.d.api.endSession, player) -- session ouverte : le handler de concours l'ajoute à la manche
							if okLive and live == nil then
								core:settle(k) -- aucune session ouverte : les descentes déjà comptées suffisent, pas d'attente
							end
						end
					end
				elseif a.type == "run_start" then
					flush(self, c)
					place(self, c)
					broadcast(self, c, { phase = "running", contestId = c.id, round = a.round, rounds = self.d.cfg.Rounds, runEndsAt = core.runEndsAt })
				end
			end
			if core.phase == "intermission" and c.reportedRound ~= core.round then
				c.reportedRound = core.round
				sendRoundResult(self, c, core.round)
			end
			if core.phase == "ended" then
				finalize(self, c, now)
			end
		end
	end
end

return Controller
