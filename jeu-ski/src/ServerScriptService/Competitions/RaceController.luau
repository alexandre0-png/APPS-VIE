-- RaceController : orchestration serveur des courses (lobbys, départs, échantillonnage, clôture, records, récompenses).
-- Logique sans API Roblox : tout l'environnement est injecté (deps), donc testée sous Lune avec des faux.
-- Les clés de joueur sont des chaînes (UserId). Aucune valeur du client n'entre ici hormis (trackId, mode), validés.
--
-- deps = {
--   now = () -> secondes serveur,             cfg = Config/Competitions.Race,      bridgeCfg = Config/Competitions.Bridge,
--   limits = Config/Limits.Movement,          minRunSeconds = Economy.AntiFarm.minRunSeconds,
--   modules = { RaceCore, TrackValidator, RaceRewards, RewardBridge, Records, Geometry, Plausibility },
--   getTrack = (trackId) -> piste préparée { id, difficulty, race } | nil,
--   positionOf = (key) -> position serveur | nil,       discipline = (key) -> string?,       glideMax = () -> number?,
--   canEnter = (key, trackId) -> boolean (optionnel : accès à la piste), send = (key, remoteName, payload), teleport = (key, pos, lookAt, { valid, arrived, cancelled }) -> place le personnage sur la ligne de départ (AntiExploit),                  recordsGet = (key) -> carnet | nil,
--   boards? = GlobalBoards (classements globaux),
--   recordsUpdate = (key, fn(carnet)) -> boolean,       progression = { reportPlan }, (Progression émet les événements de mission),
--   playerOf = (key) -> objet joueur (transmis tel quel à progression),
-- }

local Controller = {}
Controller.__index = Controller

Controller.Errors = {
	Cooldown = "cooldown",
	Busy = "already_in_race",
	UnknownTrack = "unknown_track",
	Locked = "track_locked",
	BadMode = "bad_mode",
	ModeUnavailable = "mode_unavailable",
	TooManyRaces = "too_many_races",
	NotInRace = "not_in_race",
	RaceNotOpen = "race_not_open",
	Full = "full",
}

function Controller.new(deps)
	local self = setmetatable({}, Controller)
	self.d = deps
	self.races = {} -- [raceId] = { core, trackId, mode, createdAt, lastSample, solo }
	self.byPlayer = {} -- [key] = raceId
	self.openLobby = {} -- ["track:mode"] = raceId
	self.lastAction = {} -- [key] = { [action] = t }
	self.lastReward = {} -- [key] = { ["track:mode"] = t } récompense solo
	self.counter = 0
	self.lastPurge = 0
	self.registry = deps.modules.Records.newRegistry(deps.cfg.LeaderboardSize)
	self.stats = { created = 0, finished = 0, cancelled = 0, rewarded = 0, rejected = 0 }
	return self
end

local function allowAction(self, key: string, action: string, now: number): boolean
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

local function raceCount(self): number
	local n = 0
	for _ in self.races do
		n += 1
	end
	return n
end

-- Le joueur est-il encore rattaché à CETTE course ? Un coureur parti reste dans core.order (classé DNF) mais ne reçoit plus rien
-- d'elle, et elle ne touche plus à ses attributs : il est peut-être déjà dans une autre épreuve.
local function attached(self, race, key: string): boolean
	return self.byPlayer[key] == race.id
end

local function broadcast(self, race, remote: string, payload)
	for _, key in race.core.order do
		if attached(self, race, key) then
			self.d.send(key, remote, payload)
		end
	end
end

local function newRace(self, track, mode: string, now: number)
	self.counter += 1
	local raceId = string.format("r%d_%d", self.counter, math.floor(now))
	local core, errors = self.d.modules.RaceCore.new({
		geo = self.d.modules.Geometry,
		plausibility = self.d.modules.Plausibility,
		validator = self.d.modules.TrackValidator,
		cfg = self.d.cfg,
		limits = self.d.limits,
		track = track,
		mode = mode,
		raceId = raceId,
		glideMax = self.d.glideMax and self.d.glideMax() or nil,
	})
	if not core then
		return nil, errors
	end
	local race = {
		id = raceId,
		core = core,
		track = track,
		trackId = track.id,
		mode = mode,
		createdAt = now,
		lastSample = -math.huge,
		solo = core.rules.solo == true,
	}
	self.races[raceId] = race
	self.stats.created += 1
	return race
end

-- Demande de participation. Retour : true, raceId | false, erreur.
function Controller:join(key: string, trackId: any, mode: any)
	local now = self.d.now()
	local E = Controller.Errors
	if type(key) ~= "string" or type(trackId) ~= "string" or type(mode) ~= "string" then
		self.stats.rejected += 1
		return false, E.BadMode
	end
	if not allowAction(self, key, "join", now) then
		return false, E.Cooldown
	end
	if self.byPlayer[key] or (self.d.activity and self.d.activity:current(key) ~= nil) then
		return false, E.Busy
	end
	if not self.d.cfg.ModeRules[mode] then
		self.stats.rejected += 1
		return false, E.BadMode
	end
	local track = self.d.getTrack(trackId)
	if not track then
		self.stats.rejected += 1
		return false, E.UnknownTrack
	end
	if not self.d.modules.TrackValidator.validate(track, mode, self.d.cfg, self.d.modules.Geometry) then
		return false, E.ModeUnavailable
	end
	-- licence / niveau requis pour la piste (Progression.canEnterTrack) : refus avant toute inscription
	if self.d.canEnter and not self.d.canEnter(key, trackId) then
		return false, E.Locked
	end
	local lobbyKey = trackId .. ":" .. mode
	local race = self.openLobby[lobbyKey] and self.races[self.openLobby[lobbyKey]]
	if race and (race.core.phase ~= "lobby" or race.solo) then
		race = nil
	end
	if not race then
		if raceCount(self) >= self.d.cfg.MaxConcurrentRaces then
			return false, E.TooManyRaces
		end
		local err
		race, err = newRace(self, track, mode, now)
		if not race then
			return false, err and err[1] or E.ModeUnavailable
		end
		if not race.solo then
			self.openLobby[lobbyKey] = race.id
		end
	end
	local ok, err = race.core:addRunner(key, { discipline = self.d.discipline and self.d.discipline(key) or nil })
	if not ok then
		return false, if err == "full" then E.Full else E.RaceNotOpen
	end
	self.byPlayer[key] = race.id
	if self.d.activity then
		self.d.activity:claim(key, "race")
	end
	self.d.send(key, "RaceState", { phase = "lobby", raceId = race.id, trackId = trackId, mode = mode, startsAt = race.createdAt + self.d.cfg.LobbySeconds })
	if race.solo then
		self:startRace(race, now)
	end
	return true, race.id
end

-- Emplacements de départ : sur la ligne, répartis latéralement (4 studs), face au premier point à franchir.
function Controller.startSlots(race, count: number)
	local geo_start = race.track.race.start
	local target = (race.track.race.checkpoints[1] and race.track.race.checkpoints[1].pos) or race.track.race.finish.pos
	local dx, dz = target.X - geo_start.X, target.Z - geo_start.Z
	local len = math.sqrt(dx * dx + dz * dz)
	if len < 1e-6 then
		dx, dz, len = 0, 1, 1
	end
	local fx, fz = dx / len, dz / len
	local rx, rz = fz, -fx -- perpendiculaire (droite)
	local slots = {}
	for i = 1, count do
		local offset = (i - (count + 1) / 2) * 4
		slots[i] = { X = geo_start.X + rx * offset, Y = geo_start.Y, Z = geo_start.Z + rz * offset }
	end
	return slots, target
end

function Controller:startRace(race, now: number)
	local ok, goAt = race.core:start(now)
	if ok then
		-- Placement sur la ligne : téléportation légitime (fenêtre AntiExploit ouverte par deps.teleport), le cœur repart de là.
		if self.d.teleport then
			local slots, lookAt = Controller.startSlots(race, #race.core.order)
			for i, key in race.core.order do
				-- différé si la ligne n'est pas encore chargée chez ce coureur : à l'arrivée, la référence repart de la ligne
				self.d.teleport(key, slots[i], lookAt, {
					valid = function()
						return self.races[race.id] == race and self.byPlayer[key] == race.id and race.core.phase == "countdown"
					end,
					arrived = function()
						race.core:reposition(key, slots[i], self.d.now())
					end,
				})
				race.core:reposition(key, slots[i], now)
			end
		end
		-- verrou de départ : immobile sur la ligne jusqu'au signal PROPRE à chaque coureur (départs individuels : slalom)
		if self.d.setLocked then
			for _, key in race.core.order do
				self.d.setLocked(key, true)
			end
			race.locked = true
		end
		if self.openLobby[race.trackId .. ":" .. race.mode] == race.id then
			self.openLobby[race.trackId .. ":" .. race.mode] = nil
		end
		-- goAt = signal PROPRE à chacun : commun en départ groupé, décalé de startInterval en départ individuel (slalom)
		for _, key in race.core.order do
			if attached(self, race, key) then
				self.d.send(key, "RaceState", { phase = "countdown", raceId = race.id, goAt = race.core:runner(key).startAt or goAt, runners = #race.core.order })
			end
		end
	end
	return ok
end

local function unlockAll(self, race)
	if race.locked and self.d.setLocked then
		for _, key in race.core.order do
			if attached(self, race, key) then
				self.d.setLocked(key, false)
			end
		end
	end
	race.locked = false
end

local function dropRace(self, race)
	unlockAll(self, race)
	for _, key in race.core.order do
		if attached(self, race, key) then
			if self.d.setInRace then
				self.d.setInRace(key, false)
			end
			self.byPlayer[key] = nil
			if self.d.activity then
				self.d.activity:release(key, "race")
			end
		end
	end
	self.races[race.id] = nil
	local lk = race.trackId .. ":" .. race.mode
	if self.openLobby[lk] == race.id then
		self.openLobby[lk] = nil
	end
end

-- Départ volontaire ou déconnexion.
function Controller:leave(key: string)
	local raceId = self.byPlayer[key]
	if not raceId then
		return false, Controller.Errors.NotInRace
	end
	local race = self.races[raceId]
	self.byPlayer[key] = nil
	if self.d.setLocked then
		self.d.setLocked(key, false) -- un joueur qui quitte pendant le compte à rebours est libéré
	end
	if self.d.setInRace then
		self.d.setInRace(key, false)
	end
	if self.d.activity then
		self.d.activity:release(key, "race")
	end
	self.d.send(key, "RaceState", { phase = "left", raceId = raceId }) -- l'écran du partant se ferme (aucun lobby ni chrono orphelin)
	if race then
		race.core:removeRunner(key)
		if race.core.phase == "lobby" and race.core:runnerCount() == 0 then
			dropRace(self, race)
		end
	end
	return true
end

-- Autorise un joueur à demander explicitement un « leave » avec cooldown (appel remote).
function Controller:requestLeave(key: string)
	if not allowAction(self, key, "leave", self.d.now()) then
		return false, Controller.Errors.Cooldown
	end
	return self:leave(key)
end

-- Enrichit un événement avant envoi au coureur : temps intermédiaire comparé à son meilleur temps (ref/delta, delta < 0 =
-- en avance). Le carnet n'est lu qu'une fois par coureur et par course ; aucune donnée d'un autre joueur n'est divulguée.
local function decorate(self, race, key: string, ev)
	if ev.type ~= "checkpoint" or type(ev.t) ~= "number" then
		return ev
	end
	race.refs = race.refs or {}
	local refs = race.refs[key]
	if refs == nil then
		refs = false
		if self.d.recordsGet then
			local ok, book = pcall(self.d.recordsGet, key)
			local list = if ok then self.d.modules.Records.referenceSplits(book, race.trackId, race.mode) else nil
			if list then
				refs = list
			end
		end
		race.refs[key] = refs
	end
	local ordinal = (ev.lap - 1) * #race.track.race.checkpoints + ev.index
	local ref = if refs then refs[ordinal] else nil
	if ref then
		local out = table.clone(ev)
		out.ref = ref
		out.delta = math.floor((ev.t - ref) * 1000 + 0.5) / 1000
		return out
	end
	return ev
end

local FORWARD = { checkpoint = true, gate_passed = true, gate_missed = true, false_start = true, dq = true, finish = true, lap = true }

-- Déverrouille chaque coureur à SON signal de départ (startAt propre ; commun en départ groupé).
local function releaseLocks(self, race, now: number)
	if not race.locked or not self.d.setLocked then
		return
	end
	local remaining = 0
	race.unlocked = race.unlocked or {}
	for _, key in race.core.order do
		local r = race.core:runner(key)
		if not race.unlocked[key] and attached(self, race, key) then
			if r.startAt and now >= r.startAt then
				race.unlocked[key] = true
				self.d.setLocked(key, false)
				if self.d.setInRace then
					self.d.setInRace(key, true) -- attribut InRace (aspiration de la glisse) : posé au signal de départ propre du coureur
				end
			else
				remaining += 1
			end
		end
	end
	if remaining == 0 then
		race.locked = false
	end
end

-- Phase « running » envoyée à chaque coureur à SON signal (goAt = son startAt), une seule fois ; le chrono de l'écran part de là.
local function announceStarts(self, race, now: number)
	race.announced = race.announced or {}
	for _, key in race.core.order do
		local r = race.core:runner(key)
		if not race.announced[key] and r.startAt and now >= r.startAt then
			race.announced[key] = true
			if attached(self, race, key) and (r.status == "waiting" or r.status == "running") then
				self.d.send(key, "RaceState", { phase = "running", raceId = race.id, goAt = r.startAt })
			end
		end
	end
end

local function sampleRace(self, race, now: number)
	releaseLocks(self, race, now)
	if now - race.lastSample < self.d.cfg.SampleInterval then
		return
	end
	race.lastSample = now
	for _, key in race.core.order do
		local pos = if attached(self, race, key) then self.d.positionOf(key) else nil
		if pos then
			for _, ev in race.core:sample(key, pos, now) do
				if FORWARD[ev.type] then
					self.d.send(key, "RaceState", { phase = "event", raceId = race.id, event = decorate(self, race, key, ev) })
				end
				if (ev.type == "finish" or ev.type == "dq") and self.d.setInRace then
					self.d.setInRace(key, false) -- arrivée ou disqualification : plus d'aspiration
				end
			end
		end
	end
end

-- Motif affichable d'une absence de récompense (codes stables lus par l'interface ; aucun détail interne transmis).
function Controller.rewardReason(status: string, skipReason: string?, err: string?): string
	if status ~= "finished" then
		return "not_finished"
	elseif skipReason == "cooldown" then
		return "cooldown"
	elseif err == "too_short" then
		return "too_short"
	end
	return "unavailable"
end

local function finalize(self, race, now: number)
	local d = self.d
	local present = {} -- encore rattachés à la fin : seuls destinataires du résultat
	for _, key in race.core.order do
		present[key] = attached(self, race, key)
	end
	-- La course est retirée AVANT tout paiement : si reportPlan cède la main, un tick suivant ne la rejouera pas.
	dropRace(self, race)
	local M = d.modules
	local results = race.core:results()
	self.stats.finished += 1
	-- records (personnel / jour / semaine)
	local flags = {}
	for _, e in results do
		if e.status == "finished" then
			local result
			-- Une erreur de sauvegarde ou de classement ne doit jamais faire perdre la course aux autres : tout est isolé.
			pcall(d.recordsUpdate, e.key, function(book)
				result = M.Records.submit(book, race.trackId, race.mode, e.time, now, d.cfg.MaxRaceSeconds, e.splits)
			end)
			if result and result.accepted then
				flags[e.key] = result
				pcall(self.registry.submit, race.trackId, race.mode, e.key, e.time, now)
				if d.boards then
					pcall(
						d.boards.submitRaceTime,
						d.boards,
						race.trackId,
						race.mode,
						e.key,
						e.time,
						now,
						{ day = result.isDayBest == true, week = result.isWeekBest == true, all = result.isPersonalBest == true }
					)
				end
			end
		end
	end
	local personalBest = {}
	for k, f in flags do
		personalBest[k] = f.isPersonalBest == true
	end
	-- podium : 3 premiers classés (clé, temps), partagé par tous les participants de la course
	local podium = {}
	for _, e in results do
		if e.status == "finished" and e.rank and e.rank <= (d.cfg.Reward.PodiumRanks or 3) and #podium < 3 then
			table.insert(podium, { key = e.key, rank = e.rank, time = e.time })
		end
	end
	-- récompenses
	local soloKey = race.trackId .. ":" .. race.mode
	local lastReward = {}
	for _, e in results do
		lastReward[e.key] = self.lastReward[e.key] and self.lastReward[e.key][soloKey]
	end
	local plans, skipped = M.RaceRewards.plan(results, {
		cfg = d.cfg,
		mode = race.mode,
		race = race.track.race,
		raceId = race.id,
		now = now,
		lastReward = lastReward,
		personalBest = personalBest,
	})
	local planByKey = {}
	for _, p in plans do
		planByKey[p.key] = p
	end
	local skipByKey = {}
	for _, s in skipped do
		skipByKey[s.key] = s
	end
	for _, e in results do
		local plan = planByKey[e.key]
		local ctx = {
			track = race.track,
			mode = race.mode,
			discipline = e.meta and e.meta.discipline,
			minRunSeconds = d.minRunSeconds,
			minRunFor = d.minRunFor, -- Economy.minRunSecondsFor (seuil par piste), optionnel
			bridge = d.bridgeCfg,
		}
		local rewardOutcome
		local skip = skipByKey[e.key]
		if plan then
			local rctx, why = M.RewardBridge.raceContext(e, ctx)
			if rctx then
				local player = d.playerOf(e.key)
				if player then
					-- Progression applique anti-répétition, passes par type d'activité et émet l'événement de mission.
					local ok, res = pcall(d.progression.reportPlan, player, plan, rctx)
					rewardOutcome = if ok then res else { ok = false, err = "progression_error" }
					if ok and res and res.ok then
						self.stats.rewarded += 1
						if plan.solo then
							self.lastReward[e.key] = self.lastReward[e.key] or {}
							self.lastReward[e.key][soloKey] = now
						end
					end
				end
			else
				rewardOutcome = { ok = false, err = why }
			end
		end
		local f = flags[e.key]
		local rewarded = rewardOutcome ~= nil and rewardOutcome.ok == true
		local why = if rewarded then nil else Controller.rewardReason(e.status, skip and skip.reason, rewardOutcome and rewardOutcome.err)
		if not present[e.key] or self.byPlayer[e.key] ~= nil then
			continue -- parti avant la fin, ou déjà inscrit ailleurs (reportPlan peut céder la main)
		end
		d.send(e.key, "RaceResult", {
			podium = podium,
			previousBest = f and f.previousBest or nil, -- ancien record personnel (écran de résultat : écart = time - previousBest)
			raceId = race.id,
			trackId = race.trackId,
			mode = race.mode,
			rank = e.rank,
			status = e.status,
			reason = e.reason,
			time = e.time,
			penalty = e.penalty,
			personalBest = f and f.isPersonalBest or false,
			dayBest = f and f.isDayBest or false,
			weekBest = f and f.isWeekBest or false,
			reward = rewarded,
			rewardReason = why, -- motif d'absence de récompense : not_finished | cooldown | too_short | unavailable
			cooldownSec = if why == "cooldown" then skip.cooldownSec else nil, -- secondes avant la prochaine récompense solo sur ce parcours
			runners = #results,
		})
	end
end

-- À appeler à chaque pas (≈ 10 Hz suffit : l'échantillonnage est limité par cfg.SampleInterval).
function Controller:tick(now: number)
	if now - self.lastPurge >= 30 then
		self.lastPurge = now
		self:purge(now)
	end
	local list = {}
	for _, race in self.races do
		table.insert(list, race)
	end
	for _, race in list do
		local core = race.core
		if core.phase == "lobby" then
			if not race.solo and now - race.createdAt >= self.d.cfg.LobbySeconds then
				if not self:startRace(race, now) then
					broadcast(self, race, "RaceState", { phase = "cancelled", raceId = race.id })
					self.stats.cancelled += 1
					dropRace(self, race)
				end
			end
		else
			sampleRace(self, race, now)
			for _, ev in core:update(now) do
				if ev.type == "go" then
					race.gone = true
				end
			end
			if race.gone then
				announceStarts(self, race, now)
			end
			if core.phase == "closed" then
				finalize(self, race, now)
			end
		end
	end
end

-- Repositionnement : reason "server" = légitime (départ, chute) ; "speed"/"upward"/"teleport" = correction AntiExploit
-- (compte comme infraction dans la course).
function Controller:reposition(key: string, pos, now: number, reason: string?)
	local race = self.byPlayer[key] and self.races[self.byPlayer[key]]
	if race then
		for _, ev in race.core:reposition(key, pos, now, reason) do
			if FORWARD[ev.type] then
				self.d.send(key, "RaceState", { phase = "event", raceId = race.id, event = decorate(self, race, key, ev) }) -- ex. disqualification en direct
			end
			if ev.type == "dq" and self.d.setInRace then
				self.d.setInRace(key, false)
			end
		end
	end
end

-- Purge mémoire : cadences d'action et délais solo expirés (appelée depuis tick, et à la déconnexion pour lastAction).
function Controller:forget(key: string)
	self.lastAction[key] = nil
end

function Controller:purge(now: number)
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
	for key, byTrack in self.lastReward do
		for k, t in byTrack do
			if now - t >= self.d.cfg.Reward.SoloCooldownSeconds then
				byTrack[k] = nil
			end
		end
		if next(byTrack) == nil then
			self.lastReward[key] = nil
		end
	end
end

function Controller:raceOf(key: string)
	return self.byPlayer[key] and self.races[self.byPlayer[key]] or nil
end

return Controller
