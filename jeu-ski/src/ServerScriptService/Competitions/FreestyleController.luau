-- FreestyleController : orchestration serveur des concours de freestyle (inscription, manches, classement, récompenses).
-- Sans API Roblox : environnement injecté, testé sous Lune avec une fausse FreestyleApi.
-- Le score vient de Glisse (FreestyleApi.sessionFinished → handler de concours) ; ce contrôleur ne mesure rien et ne
-- reçoit aucune valeur du client. Récompenses : Progression.reportPlan uniquement (plan + ctx mesurés côté serveur).
--
-- deps = { now, cfg = Config/Competitions.Freestyle, bridgeCfg, minRunSeconds, modules = { ContestCore },
--   api = { setContestHandler(player, fn?), endSession(player), getLive(player) } (FreestyleApi), send(key, remote, payload),
--   contentKey? (GlisseConfig.freestyle.contentKey), canEnter?(key, trackId), isBusy?(key), playerOf(key), teleport(key, pos, lookAt?), progression = { reportPlan }, boards? = GlobalBoards }

local Controller = {}
Controller.__index = Controller

Controller.Errors = {
	Cooldown = "cooldown",
	Busy = "already_in_contest",
	NoZone = "no_zone",
	TooMany = "too_many_contests",
	NotInContest = "not_in_contest",
	Full = "full",
	NotOpen = "contest_not_open",
	NoLicense = "no_license",
}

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
			if ok and type(live) == "table" then
				local banked = 0
				for round, run in p.runs do
					if round < c.core.round then
						banked += run.score
					end
				end
				self.d.send(k, "FreestyleState", {
					phase = "live",
					contestId = c.id,
					round = c.core.round,
					score = live.score or 0,
					combo = live.combo or 0,
					tricksLanded = live.tricksLanded or 0,
					total = banked + (live.score or 0),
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
local function flush(self, c)
	c.flushing = true
	for _, k in c.core.order do
		local p = c.core.players[k]
		local player = self.d.playerOf(k)
		if p.connected and player then
			pcall(self.d.api.endSession, player)
		end
	end
	c.flushing = false
end

local function place(self, c)
	local spawns = c.zone.spawns or {}
	if #spawns == 0 then
		return
	end
	for i, k in c.core.order do
		if c.core.players[k].connected then
			-- re-contrôle au placement : un joueur monté entre-temps au télésiège (ou entré en bataille) n'est pas arraché
			-- de son siège ; il est retiré du concours
			if self.d.isBusy and self.d.isBusy(k) then
				self:leave(k)
			else
				self.d.teleport(k, spawns[((i - 1) % #spawns) + 1], nil)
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
	if self.byPlayer[key] or (self.d.activity and self.d.activity:current(key) ~= nil) or (self.d.isBusy and self.d.isBusy(key)) then
		return false, E.Busy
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
		c = { id = id, zone = zone, core = self.d.modules.ContestCore.new(self.d.cfg, id) }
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
	self.d.send(key, "FreestyleState", { phase = "lobby", contestId = c.id, startsAt = c.core.createdAt + self.d.cfg.LobbySeconds })
	return true, c.id
end

function Controller:leave(key: string)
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
	if c then
		c.core:removePlayer(key)
		if c.core.phase == "lobby" and #c.core.order == 0 then
			release(self, c)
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

local function finalize(self, c, now: number)
	local d = self.d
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
	for _, e in results do
		local rewarded = false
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
					self.stats.rewarded += 1
				end
			end
			if d.boards then
				pcall(d.boards.submitScore, d.boards, c.zone.id, e.key, e.total, now)
			end
		end
		d.send(e.key, "FreestyleState", {
			phase = "ended",
			contestId = c.id,
			rank = e.rank,
			status = e.status,
			total = e.total,
			players = #results,
			reward = rewarded,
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
			if core.createdAt and now - core.createdAt >= self.d.cfg.LobbySeconds then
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
						if p.connected and player and not p.runs[a.round] then
							pcall(self.d.api.endSession, player) -- déclenche le handler de concours avec le résumé mesuré
						end
					end
				elseif a.type == "run_start" then
					flush(self, c)
					place(self, c)
					broadcast(self, c, { phase = "running", contestId = c.id, round = a.round, rounds = self.d.cfg.Rounds, runEndsAt = core.runEndsAt })
				end
			end
			if core.phase == "ended" then
				finalize(self, c, now)
			end
		end
	end
end

return Controller
