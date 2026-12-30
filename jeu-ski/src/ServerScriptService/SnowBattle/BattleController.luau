-- BattleController : orchestration serveur des batailles de neige (file d'attente, matchmaking, arènes, simulation,
-- réapparitions, résultats, récompenses). Sans API Roblox : environnement injecté, testé sous Lune avec des faux.
--
-- deps = { now, cfg = Config/Competitions.Battle, mmCfg = Config/Competitions.Matchmaking, bridgeCfg, minRunSeconds,
--   modules = { BattleCore, ProjectilePool, Ballistics, ZoneControl, Matchmaker, Geometry, BattleRewards, RewardBridge },
--   positionOf(key) -> position serveur | nil, levelOf(key) -> number, discipline(key) -> string?,
--   send(key, remoteName, payload), playerOf(key), raycast(a, b) -> point | nil,
--   others? () -> { clés des joueurs présents } (appel aux joueurs libres quand une file manque de monde),
--   activity? = Competitions/Activity (exclusion mutuelle course/bataille/freestyle), respawn(key, pos, { valid }), setInMatch(key, bool) (attribut de personnage InMatch pour AntiExploit), progression = { reportPlan } }

local Controller = {}
Controller.__index = Controller

Controller.Errors = {
	Cooldown = "cooldown",
	Busy = "already_in_battle",
	BadMode = "bad_mode",
	NoArena = "no_arena",
	TooManyMatches = "too_many_matches",
	NotInBattle = "not_in_battle",
}

Controller.NotEnoughPlayers = "not_enough_players" -- motif de sortie automatique de la file

function Controller.new(deps)
	local self = setmetatable({}, Controller)
	self.d = deps
	self.queues = {} -- [mode] = { { key, level, queuedAt } }
	self.matches = {}
	self.byPlayer = {} -- [key] = "queue:<mode>" | matchId
	self.lastAction = {}
	self.inviters = {} -- [clé] = dernier appel lancé pour ce joueur (gardé après sa sortie de file : pas d'appels en boucle)
	self.counter = 0
	self.lastPurge = 0
	self.stats = { matches = 0, ended = 0, rewarded = 0, throws = 0, rejectedThrows = 0 }
	return self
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

local function arenaFor(self, mode: string, index: number)
	local list = {}
	for _, a in self.d.cfg.Arenas do
		for _, m in a.modes or {} do
			if m == mode then
				table.insert(list, a)
				break
			end
		end
	end
	if #list == 0 then
		return nil
	end
	return list[(index % #list) + 1]
end

-- File d'attente du mode : état envoyé à chaque joueur qui attend, à chaque changement (arrivée, départ, match formé).
local function sendQueue(self, mode: string)
	local q = self.queues[mode] or {}
	local waiting = { count = #q, min = self.d.cfg.ModeRules[mode].minPlayers }
	for _, e in q do
		self.d.send(e.key, "BattleState", { phase = "queued", mode = mode, waiting = table.clone(waiting) })
	end
end

-- Une file manque de monde : les joueurs libres du serveur sont prévenus (ils ne voyaient rien ; trois joueurs pouvaient ne jamais se trouver).
-- Appelé par tick : après InviteAfterSeconds de vraie attente (un aller-retour dans la file n'appelle personne), une fois par serveur toutes les
-- InviteCooldownSeconds et une fois par demandeur toutes les InviteRepeatSeconds.
local function invite(self, now: number)
	if not self.d.others or (self.lastInvite and now - self.lastInvite < self.d.cfg.InviteCooldownSeconds) then
		return
	end
	local caller: string? = nil
	for mode, q in self.queues do
		if #q < self.d.cfg.ModeRules[mode].minPlayers then
			for _, e in q do
				local last = self.inviters[e.key]
				if now - e.queuedAt >= self.d.cfg.InviteAfterSeconds and (last == nil or now - last >= self.d.cfg.InviteRepeatSeconds) then
					caller = e.key
				end
			end
		end
	end
	if not caller then
		return
	end
	local sent = false
	for _, key in self.d.others() do
		if not self.byPlayer[key] and not (self.d.activity and self.d.activity:current(key) ~= nil) then
			self.d.send(key, "Notify", "battle.queue.invite")
			sent = true
		end
	end
	if sent then
		self.lastInvite = now
		self.inviters[caller] = now
	end
end

function Controller:join(key: any, mode: any)
	local now = self.d.now()
	local E = Controller.Errors
	if type(key) ~= "string" or type(mode) ~= "string" or not self.d.cfg.ModeRules[mode] then
		return false, E.BadMode
	end
	if not allow(self, key, "join", now) then
		return false, E.Cooldown
	end
	if self.byPlayer[key] or (self.d.activity and self.d.activity:current(key) ~= nil) then
		return false, E.Busy
	end
	if not arenaFor(self, mode, 0) then
		return false, E.NoArena
	end
	local q = self.queues[mode]
	if not q then
		q = {}
		self.queues[mode] = q
	end
	table.insert(q, { key = key, level = self.d.levelOf(key), queuedAt = now })
	self.byPlayer[key] = "queue:" .. mode
	if self.d.activity then
		self.d.activity:claim(key, "battle")
	end
	sendQueue(self, mode)
	return true
end

local function releaseActivity(self, key: string)
	if self.d.activity then
		self.d.activity:release(key, "battle")
	end
end

local function setInMatch(self, key: string, value: boolean)
	if self.d.setInMatch then
		self.d.setInMatch(key, value)
	end
end

-- Événement de simulation pour UN joueur, marqué de son match ; rien si le joueur n'y est plus rattaché (abandon, autre activité).
local function sendEvent(self, m, key: string, ev)
	if self.byPlayer[key] == m.id then
		ev.matchId = m.id
		self.d.send(key, "BattleEvent", ev)
	end
end

local function broadcast(self, m, ev)
	for _, k in m.core.order do
		sendEvent(self, m, k, ev)
	end
end

local function dropMatch(self, m)
	for _, k in m.core.order do
		if self.byPlayer[k] == m.id then
			self.byPlayer[k] = nil
			setInMatch(self, k, false)
			releaseActivity(self, k)
		end
	end
	self.matches[m.id] = nil
end

function Controller:leave(key: string)
	local where = self.byPlayer[key]
	if not where then
		return false, Controller.Errors.NotInBattle
	end
	self.byPlayer[key] = nil
	releaseActivity(self, key)
	local mode = string.match(where, "^queue:(.+)$")
	if mode then
		local q = self.queues[mode] or {}
		for i, e in q do
			if e.key == key then
				table.remove(q, i)
				break
			end
		end
		sendQueue(self, mode)
		return true
	end
	setInMatch(self, key, false)
	local m = self.matches[where]
	if m then
		m.core:removePlayer(key)
	end
	return true
end

function Controller:forget(key: string)
	self.lastAction[key] = nil
end

function Controller:requestLeave(key: string)
	if not allow(self, key, "leave", self.d.now()) then
		return false, Controller.Errors.Cooldown
	end
	local where = self.byPlayer[key]
	local m = where and self.matches[where]
	local ok, err = self:leave(key)
	-- Réponse au demandeur, même s'il n'est plus nulle part : son interface se ferme toujours. (Une file en cours a son propre mode.)
	self.d.send(key, "BattleState", {
		phase = "left",
		matchId = m and m.id or nil,
		mode = if m then m.mode else where and string.match(where, "^queue:(.+)$") or nil,
	})
	return ok, err
end

local function spawnFor(m, key)
	local p = m.core.players[key]
	local arena = m.arena
	local list = (p and p.team and arena.teamSpawns and arena.teamSpawns[p.team]) or arena.spawns or {}
	if #list == 0 then
		return nil
	end
	m.spawnIndex += 1
	return list[((m.spawnIndex - 1) % #list) + 1]
end

-- Apparition différée possible (arène en cours de chargement chez le client) : elle ne vaut que si CE match continue pour CE joueur.
local function respawn(self, m, key: string, pos)
	self.d.respawn(key, pos, {
		valid = function()
			return self.matches[m.id] == m and self.byPlayer[key] == m.id
		end,
	})
end

local function createMatch(self, mode: string, group, now: number)
	local M = self.d.modules
	self.counter += 1
	local id = string.format("b%d_%d", self.counter, math.floor(now))
	local arena = arenaFor(self, mode, self.counter)
	local core = M.BattleCore.new({
		geo = M.Geometry,
		cfg = self.d.cfg,
		mode = mode,
		pool = M.ProjectilePool.new(self.d.cfg.Pool.Size, self.d.cfg.Pool.MaxActivePerPlayer),
		ballistics = M.Ballistics,
		zonesModule = M.ZoneControl,
		matchmaker = M.Matchmaker,
		arena = arena,
		raycast = self.d.raycast,
		matchId = id,
	})
	if not core then
		return nil
	end
	local m = { id = id, core = core, mode = mode, arena = arena, createdAt = now, lastUpdate = -math.huge, spawnIndex = 0 }
	if M.Recovery and self.d.cfg.Recovery then
		m.recovery = M.Recovery.new(M.Recovery.bounds(arena, self.d.cfg.Recovery), self.d.cfg.Recovery)
	end
	for _, k in group do
		core:addPlayer(k, self.d.levelOf(k), now)
		self.byPlayer[k] = id
		setInMatch(self, k, true)
	end
	local ok = core:start(now)
	if not ok then
		dropMatch(self, m)
		return nil
	end
	self.matches[id] = m
	self.stats.matches += 1
	for _, k in group do
		local pos = spawnFor(m, k)
		if pos then
			respawn(self, m, k, pos)
		end
		self.d.send(k, "BattleState", { phase = "countdown", matchId = id, mode = mode, goAt = core.goAt, team = core.players[k].team })
	end
	return m
end

-- Files incomplètes : trois joueurs dans trois modes, ou dans un même mode à quatre, attendaient 90 s puis échouaient tous. Dès que le plus ancien attend depuis
-- MergeAfterSeconds, elles sont réunies dans le mode le plus demandé que l'effectif total permet (à égalité : le plus petit effectif requis).
-- Chacun garde son ancienneté ; les joueurs déplacés sont prévenus.
local function mergeQueues(self, now: number)
	local short, total, oldest = {}, 0, math.huge
	for mode, q in self.queues do
		if #q > 0 and #q < self.d.cfg.ModeRules[mode].minPlayers then
			table.insert(short, mode)
			total += #q
			for _, e in q do
				oldest = math.min(oldest, e.queuedAt)
			end
		end
	end
	if #short == 0 or now - oldest < self.d.cfg.MergeAfterSeconds then
		return
	end
	local target: string? = nil
	local best, bestMin = -1, math.huge
	for mode, rules in self.d.cfg.ModeRules do
		local votes = if table.find(short, mode) then #self.queues[mode] else 0
		if rules.minPlayers <= total and arenaFor(self, mode, 0) then
			if votes > best or (votes == best and (rules.minPlayers < bestMin or (rules.minPlayers == bestMin and mode < (target :: string)))) then
				target, best, bestMin = mode, votes, rules.minPlayers
			end
		end
	end
	if not target then
		return
	end
	local q = self.queues[target] or {}
	self.queues[target] = q
	for _, mode in short do
		if mode ~= target then
			for _, e in self.queues[mode] do
				table.insert(q, e)
				self.byPlayer[e.key] = "queue:" .. target
				self.d.send(e.key, "Notify", "battle.queue.merged")
			end
			self.queues[mode] = {}
		end
	end
	sendQueue(self, target)
end

-- Attente trop longue sans assez de joueurs : le joueur est sorti de la file (activité libérée) avec son motif, et le message
-- lui propose une activité qui se joue seul. Une file assez remplie (arènes occupées) n'expire jamais.
local function expireQueue(self, mode: string, now: number)
	local q = self.queues[mode]
	if not q or #q == 0 or #q >= self.d.cfg.ModeRules[mode].minPlayers then
		return
	end
	local expired = {}
	for _, e in q do
		if now - e.queuedAt >= self.d.cfg.QueueTimeoutSeconds then
			table.insert(expired, e.key)
		end
	end
	for _, key in expired do
		self:leave(key)
		self.d.send(key, "BattleState", { phase = "left", mode = mode, reason = Controller.NotEnoughPlayers })
		self.d.send(key, "Notify", "battle.queue.timeout")
	end
end

local function formGroups(self, mode: string, now: number)
	local q = self.queues[mode]
	if not q or #q == 0 then
		return
	end
	local rules = self.d.cfg.ModeRules[mode]
	local oldest = math.huge
	for _, e in q do
		oldest = math.min(oldest, e.queuedAt)
	end
	if #q < rules.maxPlayers and now - oldest < self.d.cfg.LobbySeconds then
		return -- on laisse la file se remplir
	end
	local active = 0
	for _ in self.matches do
		active += 1
	end
	local formed = false
	local groups = self.d.modules.Matchmaker.form(q, now, self.d.mmCfg, rules.minPlayers, rules.maxPlayers)
	for _, group in groups do
		if active >= self.d.cfg.MaxConcurrentMatches then
			break
		end
		local taken = {}
		for _, k in group do
			taken[k] = true
		end
		local rest = {}
		for _, e in q do
			if not taken[e.key] then
				table.insert(rest, e)
			end
		end
		self.queues[mode] = rest
		q = rest
		formed = true
		if createMatch(self, mode, group, now) then
			active += 1
		else
			for _, k in group do
				self.byPlayer[k] = nil
				setInMatch(self, k, false)
				releaseActivity(self, k)
			end
		end
	end
	if formed then
		sendQueue(self, mode) -- joueurs restés en file après la formation d'un match
	end
end

-- Tir demandé (direction + charge). Tout est revalidé par le cœur (cadence, munitions, norme, pool, état).
-- Vrai si le joueur est dans un match en cours (pour reposer l'attribut après une réapparition du personnage).
function Controller:isInMatch(key: string): boolean
	local where = self.byPlayer[key]
	return where ~= nil and self.matches[where] ~= nil
end

function Controller:throw(key: string, dir, charge)
	local m = self.byPlayer[key] and self.matches[self.byPlayer[key]]
	if not m then
		return false, Controller.Errors.NotInBattle
	end
	local now = self.d.now()
	local pos = self.d.positionOf(key)
	if pos then
		m.core:setPosition(key, pos) -- origine du tir = position serveur actuelle
	end
	local ok, ev = m.core:throw(key, dir, charge, now)
	if not ok then
		self.stats.rejectedThrows += 1
		return false, ev
	end
	self.stats.throws += 1
	broadcast(self, m, ev)
	return true
end

local function finalize(self, m, now: number)
	local d = self.d
	-- Un joueur parti du match (abandon) ne reçoit pas sa fin : il est peut-être déjà ailleurs.
	local attached = {}
	for _, k in m.core.order do
		attached[k] = self.byPlayer[k] == m.id
	end
	-- Le match est retiré AVANT tout paiement : un tick suivant ne le rejouera pas si reportPlan cède la main.
	dropMatch(self, m)
	local M = d.modules
	local results = m.core:results()
	self.stats.ended += 1
	local plans = M.BattleRewards.plan(results, { cfg = d.cfg, matchSeconds = (m.core.endAt or now) - (m.core.goAt or now) })
	local planByKey = {}
	for _, p in plans do
		planByKey[p.key] = p
	end
	for _, e in results.players do
		local ctx = {
			mode = m.mode,
			matchId = m.id,
			arenaId = m.arena and m.arena.id,
			minRunSeconds = d.minRunSeconds,
			bridge = d.bridgeCfg,
			discipline = d.discipline(e.key),
		}
		local plan = planByKey[e.key]
		local rewarded = false
		if plan then
			local rctx = M.RewardBridge.battleContext(e, ctx)
			local player = d.playerOf(e.key)
			if rctx and player then
				local ok, res = pcall(d.progression.reportPlan, player, plan, rctx)
				rewarded = ok and res ~= nil and res.ok == true
				if rewarded then
					self.stats.rewarded += 1
				end
				-- classement global : seules les victoires de participants valides (même condition que la récompense)
				if plan.win and d.boards then
					pcall(d.boards.addBattleWin, d.boards, m.mode, e.key, now)
				end
			end
		end
		if attached[e.key] then
			d.send(e.key, "BattleState", {
				phase = "ended",
				matchId = m.id,
				mode = m.mode,
				rank = e.rank,
				win = e.win,
				score = e.score,
				eliminations = e.eliminations,
				deaths = e.deaths,
				aborted = results.aborted,
				draw = results.draw,
				reward = rewarded,
			})
		end
	end
end

function Controller:tick(now: number)
	if now - self.lastPurge >= 30 then
		self.lastPurge = now
		for key, t in self.inviters do
			if now - t >= self.d.cfg.InviteRepeatSeconds then
				self.inviters[key] = nil
			end
		end
		for key, a in self.lastAction do
			local fresh = false
			for _, t in a do
				if now - t < self.d.cfg.ActionCooldown then
					fresh = true
				end
			end
			if not fresh then
				self.lastAction[key] = nil
			end
		end
	end
	mergeQueues(self, now)
	invite(self, now)
	for mode in self.d.cfg.ModeRules do
		formGroups(self, mode, now)
		expireQueue(self, mode, now)
	end
	local list = {}
	for _, m in self.matches do
		table.insert(list, m)
	end
	for _, m in list do
		if now - m.lastUpdate >= self.d.cfg.UpdateInterval then
			m.lastUpdate = now
			for _, k in m.core.order do
				local pos = self.d.positionOf(k)
				if pos then
					m.core:setPosition(k, pos)
					-- filet de sécurité : joueur vivant sorti de l'arène ou tombé sous le plancher = remis à un point d'apparition
					local p = m.core.players[k]
					if m.recovery and p and p.alive and p.connected and m.core.phase == "running" and m.recovery:step(k, pos, now) then
						local spawn = spawnFor(m, k)
						if spawn then
							respawn(self, m, k, spawn)
							sendEvent(self, m, k, { type = "recovered", player = k })
						end
					end
				end
			end
			-- état personnel (vie, munitions, scores, zone) : valeurs serveur, diffusées à StatusInterval
			if now - (m.lastStatus or -math.huge) >= self.d.cfg.StatusInterval then
				m.lastStatus = now
				for _, k in m.core.order do
					local snap = if m.core.players[k].connected then m.core:snapshot(k, now) else nil
					if snap then
						sendEvent(self, m, k, snap)
					end
				end
			end
			for _, ev in m.core:update(now) do
				if ev.type == "round_start" then
					-- nouvelle manche : tout le monde repart de son point d'apparition (téléportation légitime)
					for _, k in m.core.order do
						local pos = spawnFor(m, k)
						if pos and m.core.players[k].connected then
							respawn(self, m, k, pos)
						end
					end
				end
				if ev.type == "respawn" then
					local pos = spawnFor(m, ev.player)
					if pos then
						respawn(self, m, ev.player, pos)
					end
				end
				if ev.type ~= "impact" or ev.reason ~= "expired" then
					broadcast(self, m, ev)
				end
			end
			if m.core.phase == "ended" then
				finalize(self, m, now)
			end
		end
	end
end

return Controller
