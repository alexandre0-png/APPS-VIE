-- BattleCore : logique pure d'UN match de bataille de neige (général, équipes, capture de fort, roi de la montagne).
-- Sans dépendance Roblox. Le service alimente `setPosition` (positions SERVEUR) puis `update(now)` à chaque Heartbeat ;
-- les clients n'envoient que l'intention de tir (direction + charge) : origine, vitesse, dégâts, touches, éliminations,
-- scores et réapparitions sont décidés ici.
--
-- Dépendances injectées (opts) : geo = Competitions/Geometry, pool = SnowBattle/ProjectilePool (instance),
-- ballistics = SnowBattle/Ballistics, zonesModule = SnowBattle/ZoneControl, matchmaker = SnowBattle/Matchmaker,
-- cfg = Config/Competitions.Battle, arena = { zones = {...} }, raycast = function(a, b) -> point? (collision décor).
-- Phases : "lobby" -> "countdown" -> "running" -> "ended".

local Battle = {}
Battle.__index = Battle

Battle.Errors = {
	NotRunning = "not_running",
	Unknown = "unknown_player",
	Dead = "dead",
	Cooldown = "cooldown",
	NoAmmo = "no_ammo",
	BadDirection = "bad_direction",
	BadCharge = "bad_charge",
	NotLobby = "not_lobby",
	Full = "full",
	Duplicate = "duplicate",
	NotEnough = "not_enough_players",
	BadMode = "bad_mode",
}

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function Battle.new(opts)
	local rules = opts.cfg.ModeRules[opts.mode]
	if not rules then
		return nil, Battle.Errors.BadMode
	end
	local self = setmetatable({}, Battle)
	self.geo, self.cfg, self.mode, self.rules = opts.geo, opts.cfg, opts.mode, rules
	self.ball = opts.ballistics
	self.pool = opts.pool
	self.raycast = opts.raycast
	self.matchId = opts.matchId or "match"
	self.matchmaker = opts.matchmaker
	self.zones = if rules.zoneScoring and opts.arena and opts.arena.zones then opts.zonesModule.new(opts.arena.zones, opts.cfg.Zones, self.rules.teams) else nil
	self.phase = "lobby"
	self.players = {}
	self.order = {}
	self.scores = {} -- [faction] = score (flottant ; l'affichage prend le plancher)
	self.feed = {} -- [killer][victim] = éliminations comptées
	self.lastUpdate = nil
	self.goAt, self.endAt, self.endReason = nil, nil, nil
	-- manches : round = manche courante ; roundStart = début de la manche ; roundWins[faction] = manches gagnées
	self.round, self.roundStart, self.roundWins, self.rounds = 1, nil, {}, rules.rounds or 1
	self.ring = nil
	if opts.cfg.Ring and opts.cfg.Ring.Modes[opts.mode] and opts.arena then
		local a = opts.arena
		local ring = a.ring
		if not ring and a.spawns and #a.spawns > 0 then
			local cx, cz = 0, 0
			for _, p in a.spawns do
				cx += p.X / #a.spawns
				cz += p.Z / #a.spawns
			end
			local far = 0
			for _, p in a.spawns do
				far = math.max(far, math.sqrt((p.X - cx) ^ 2 + (p.Z - cz) ^ 2))
			end
			ring = { X = cx, Z = cz, radius = far + opts.cfg.Ring.DefaultMargin }
		end
		self.ring = ring
	end
	self.intermissionUntil = nil
	self.stats = { elapsed = 0 }
	return self
end

local function factionOf(self, p)
	return if self.rules.teams > 0 then p.team else p.key
end

----------------------------------------------------------------------------------------------------
-- Joueurs
----------------------------------------------------------------------------------------------------

function Battle:addPlayer(key: string, level: number?, now: number?)
	if self.phase == "ended" then
		return false, Battle.Errors.NotLobby
	end
	if self.players[key] then
		return false, Battle.Errors.Duplicate
	end
	if #self.order >= self.rules.maxPlayers then
		return false, Battle.Errors.Full
	end
	local cfg = self.cfg
	local p = {
		key = key,
		level = if isFinite(level) then level else 1,
		hp = cfg.MaxHealth,
		alive = true,
		ammo = cfg.Snowball.MaxAmmo,
		lastThrowAt = -math.huge,
		lastDamagedAt = -math.huge,
		protectedUntil = -math.huge,
		respawnAt = nil,
		joinedAt = now,
		connected = true,
		eliminations = 0,
		deaths = 0,
		throws = 0,
		hits = 0,
		damageDealt = 0,
		activeSeconds = 0,
		score = 0,
	}
	self.players[key] = p
	table.insert(self.order, key)
	if self.phase == "running" then
		-- arrivée en cours de match : équipe la moins fournie, protégée à l'arrivée
		if self.rules.teams > 0 then
			p.team = self:smallestTeam()
		end
		p.protectedUntil = (now or 0) + cfg.Respawn.ProtectionSeconds
	end
	return true
end

function Battle:smallestTeam(): number
	local counts = {}
	for t = 1, self.rules.teams do
		counts[t] = 0
	end
	for _, k in self.order do
		local p = self.players[k]
		if p.team and p.connected then
			counts[p.team] += 1
		end
	end
	local best = 1
	for t = 2, self.rules.teams do
		if counts[t] < counts[best] then
			best = t
		end
	end
	return best
end

-- Départ du joueur : ses projectiles en vol sont libérés (pas de fuite du pool).
function Battle:removePlayer(key: string)
	local p = self.players[key]
	if not p then
		return false
	end
	self.pool:releaseAllOf(key)
	p.connected = false
	p.alive = false
	if self.phase == "lobby" then
		self.players[key] = nil
		for i, k in self.order do
			if k == key then
				table.remove(self.order, i)
				break
			end
		end
	end
	return true
end

function Battle:setPosition(key: string, pos)
	local p = self.players[key]
	if p and self.geo.validVec(pos) then
		p.pos = pos
	end
end

function Battle:playerCount(connectedOnly: boolean?): number
	local n = 0
	for _, k in self.order do
		if not connectedOnly or self.players[k].connected then
			n += 1
		end
	end
	return n
end

----------------------------------------------------------------------------------------------------
-- Cycle de vie
----------------------------------------------------------------------------------------------------

function Battle:start(now: number)
	if self.phase ~= "lobby" then
		return false, Battle.Errors.NotLobby
	end
	if #self.order < self.rules.minPlayers then
		return false, Battle.Errors.NotEnough
	end
	if self.rules.teams > 0 then
		local list = {}
		for _, k in self.order do
			table.insert(list, { key = k, level = self.players[k].level })
		end
		local map = self.matchmaker.balanceTeams(list, self.rules.teams)
		for k, team in map do
			self.players[k].team = team
		end
	end
	for _, k in self.order do
		local p = self.players[k]
		self.scores[factionOf(self, p)] = 0
		self.roundWins[factionOf(self, p)] = 0
	end
	if self.zones then
		self.zones:reset()
	end
	self.phase = "countdown"
	self.goAt = now + self.cfg.CountdownSeconds
	self.lastUpdate = now
	return true, self.goAt
end

function Battle:isProtected(p, now: number): boolean
	return now < p.protectedUntil
end

local function scoreFor(self, p, points: number)
	local f = factionOf(self, p)
	self.scores[f] = (self.scores[f] or 0) + points
	p.score += points
end

local function eliminate(self, victim, killer, now: number, events)
	victim.alive = false
	victim.hp = 0
	victim.deaths += 1
	victim.respawnAt = now + self.cfg.Respawn.Delay
	self.pool:releaseAllOf(victim.key) -- les boules en vol d'un joueur éliminé disparaissent
	local counted = false
	if killer and killer ~= victim then
		killer.eliminations += 1
		self.feed[killer.key] = self.feed[killer.key] or {}
		local n = (self.feed[killer.key][victim.key] or 0) + 1
		self.feed[killer.key][victim.key] = n
		if n <= self.cfg.Scoring.FeedLimitPerVictim then
			local pts = if self.rules.zoneScoring then self.cfg.Scoring.ElimPointsInZoneModes else self.cfg.Scoring.PointsPerElimination
			scoreFor(self, killer, pts) -- score d'équipe (faction) et score individuel mis à jour ensemble
			counted = true
		end
	end
	table.insert(events, {
		type = "eliminated",
		victim = victim.key,
		killer = killer and killer.key,
		counted = counted,
		respawnAt = victim.respawnAt,
	})
end

local function damagePlayer(self, victim, attacker, amount: number, now: number, events, at)
	victim.hp -= amount
	victim.lastDamagedAt = now
	if attacker then
		attacker.hits += 1
		attacker.damageDealt += amount
	end
	table.insert(events, {
		type = "hit",
		victim = victim.key,
		attacker = attacker and attacker.key,
		damage = amount,
		hp = math.max(0, victim.hp),
		pos = at, -- point d'impact (chiffre de dégâts flottant)
		from = attacker and attacker.pos or nil, -- position du tireur au moment du coup (flèche de provenance chez la victime)
	})
	if victim.hp <= 0 then
		eliminate(self, victim, attacker, now, events)
	end
end

-- Tir demandé par un joueur. dir = { X, Y, Z } (direction de visée, normalisée côté serveur), charge ∈ [0, 1].
-- Retour : true, événement "throw" | false, erreur.
function Battle:throw(key: string, dir, charge: number, now: number)
	local p = self.players[key]
	if not p or not p.connected then
		return false, Battle.Errors.Unknown
	end
	if self.phase ~= "running" then
		return false, Battle.Errors.NotRunning
	end
	if not p.alive or not p.pos then
		return false, Battle.Errors.Dead
	end
	if not isFinite(charge) then
		return false, Battle.Errors.BadCharge
	end
	if type(dir) ~= "table" and type(dir) ~= "userdata" and type(dir) ~= "vector" then
		return false, Battle.Errors.BadDirection
	end
	local unit, len = self.geo.normalize(dir.X, dir.Y, dir.Z)
	if not unit or len < 0.5 or len > 1.5 then
		return false, Battle.Errors.BadDirection
	end
	local sb = self.cfg.Snowball
	if now - p.lastThrowAt < sb.FireCooldown then
		return false, Battle.Errors.Cooldown
	end
	if p.ammo < 1 then
		return false, Battle.Errors.NoAmmo
	end
	local slot, err = self.pool:acquire(key)
	if not slot then
		return false, err
	end
	p.ammo -= 1
	p.lastThrowAt = now
	p.throws += 1
	local origin = { X = p.pos.X, Y = p.pos.Y + sb.SpawnHeight, Z = p.pos.Z }
	slot.origin = origin
	slot.pos = { X = origin.X, Y = origin.Y, Z = origin.Z }
	slot.vel = self.ball.launchVelocity(unit, math.clamp(charge, sb.ChargeMin, sb.ChargeMax), sb)
	slot.team = p.team
	if self:isProtected(p, now) and self.cfg.Respawn.ProtectionEndsOnThrow then
		p.protectedUntil = math.min(p.protectedUntil, now + self.cfg.Respawn.MinProtectionAfterThrow)
	end
	return true, {
		type = "throw",
		id = slot.id,
		owner = key,
		origin = origin,
		vel = { X = slot.vel.X, Y = slot.vel.Y, Z = slot.vel.Z },
		at = now,
	}
end

----------------------------------------------------------------------------------------------------
-- Simulation
----------------------------------------------------------------------------------------------------

-- Première entrée du segment [a, b] dans une capsule VERTICALE de centre c, de hauteur totale `height` et de rayon r.
-- (hauteur <= 2r : sphère). Retour : s ∈ [0, 1] ou nil ; 0 si `a` est déjà dedans.
local function capsuleEntry(geo, a, b, c, height: number, r: number): number?
	local half = math.max(0, height / 2 - r)
	local top, bottom = { X = c.X, Y = c.Y + half, Z = c.Z }, { X = c.X, Y = c.Y - half, Z = c.Z }
	local best = geo.segmentSphereEntry(a, b, bottom, r)
	local s2 = if half > 0 then geo.segmentSphereEntry(a, b, top, r) else nil
	if s2 and (not best or s2 < best) then
		best = s2
	end
	-- partie cylindrique : cercle dans le plan XZ, entrée retenue seulement entre les deux centres
	local dx, dz = b.X - a.X, b.Z - a.Z
	local fx, fz = a.X - c.X, a.Z - c.Z
	local cc = fx * fx + fz * fz - r * r
	if cc <= 0 then
		return if math.abs(a.Y - c.Y) <= half then 0 else best
	end
	local aa = dx * dx + dz * dz
	local bb = 2 * (fx * dx + fz * dz)
	local disc = bb * bb - 4 * aa * cc
	if aa < 1e-12 or disc < 0 then
		return best
	end
	local s = (-bb - math.sqrt(disc)) / (2 * aa)
	if s >= 0 and s <= 1 and math.abs(a.Y + (b.Y - a.Y) * s - c.Y) <= half and (not best or s < best) then
		best = s
	end
	return best
end

local function stepProjectile(self, slot, dt: number, now: number, events)
	local sb = self.cfg.Snowball
	local owner = self.players[slot.owner]
	local remaining = dt
	while remaining > 1e-9 and slot.active do
		local sub = math.min(self.ball.MaxSubstep, remaining)
		remaining -= sub
		local a = slot.pos
		local b = self.ball.advance(a, slot.vel, sub, sb)
		local segLen = self.geo.dist(a, b)
		-- collisions : joueur le plus proche sur le segment contre point d'impact du décor
		local bestS, victim = nil, nil
		for _, k in self.order do
			local t = self.players[k]
			if t ~= owner and t.alive and t.connected and t.pos and not self:isProtected(t, now) then
				local friendly = self.rules.teams > 0 and t.team == owner.team
				if not friendly or self.cfg.AllowFriendlyFire then
					local center = { X = t.pos.X, Y = t.pos.Y + sb.HitCenterHeight, Z = t.pos.Z }
					local s = capsuleEntry(self.geo, a, b, center, sb.HitBodyHeight + 2 * sb.Radius, sb.HitRadius + sb.Radius)
					if s and (not bestS or s < bestS) then
						bestS, victim = s, t
					end
				end
			end
		end
		local worldS, worldPoint
		if self.raycast then
			local hit = self.raycast(a, b)
			if hit then
				worldPoint = hit
				worldS = if segLen > 1e-9 then math.clamp(self.geo.dist(a, hit) / segLen, 0, 1) else 0
			end
		end
		slot.travelled += segLen
		slot.age += sub
		if victim and (not worldS or bestS <= worldS) then
			local dmg = self.ball.damage(slot.travelled, sb)
			local at = self.geo.lerp(a, b, bestS)
			table.insert(events, { type = "impact", id = slot.id, pos = at, reason = "player" })
			damagePlayer(self, victim, owner, dmg, now, events, at)
			self.pool:release(slot)
			return
		elseif worldS then
			table.insert(events, { type = "impact", id = slot.id, pos = worldPoint, reason = "world" })
			self.pool:release(slot)
			return
		end
		slot.pos = b
		if slot.age >= sb.MaxLifetime or slot.travelled >= sb.MaxRange then
			table.insert(events, { type = "impact", id = slot.id, pos = b, reason = "expired" })
			self.pool:release(slot)
			return
		end
	end
end

local function endMatch(self, now: number, reason: string, events)
	if self.phase == "ended" then
		return
	end
	self.phase = "ended"
	self.endAt = now
	self.endReason = reason
	self.pool:releaseAll()
	table.insert(events, { type = "ended", reason = reason })
end

-- Au moins deux camps connectés : sinon le match est interrompu (aucune récompense).
local function enoughPlayers(self): boolean
	local factions, count = {}, 0
	for _, k in self.order do
		local p = self.players[k]
		if p.connected then
			factions[factionOf(self, p)] = true
		end
	end
	for _ in factions do
		count += 1
	end
	return count >= 2
end

local function roundWinner(self)
	local best, winner, tie = -1, nil, false
	for f, score in self.scores do
		if score > best then
			best, winner, tie = score, f, false
		elseif score == best then
			tie = true
		end
	end
	return if tie then nil else winner
end

-- Fin de manche : désigne le vainqueur, puis termine le match (majorité atteinte ou dernière manche) ou ouvre l'entracte.
local function endRound(self, now: number, reason: string, events)
	local winner = roundWinner(self)
	if winner ~= nil then
		self.roundWins[winner] = (self.roundWins[winner] or 0) + 1
	end
	table.insert(events, { type = "round_end", round = self.round, winner = winner, reason = reason, wins = table.clone(self.roundWins) })
	if self.rounds <= 1 then
		endMatch(self, now, reason, events)
		return
	end
	local majority = math.floor(self.rounds / 2) + 1
	local decided = false
	for _, w in self.roundWins do
		if w >= majority then
			decided = true
		end
	end
	if decided or self.round >= self.rounds then
		endMatch(self, now, "rounds", events)
		return
	end
	self.pool:releaseAll()
	self.phase = "intermission"
	self.intermissionUntil = now + self.cfg.Rounds.IntermissionSeconds
end

local function startNextRound(self, now: number, events)
	self.round += 1
	self.roundStart = now
	self.phase = "running"
	self.intermissionUntil = nil
	for f in self.scores do
		self.scores[f] = 0
	end
	for _, k in self.order do
		local p = self.players[k]
		if p.connected then
			p.alive = true
			p.hp = self.cfg.MaxHealth
			p.ammo = self.cfg.Snowball.MaxAmmo
			p.respawnAt = nil
			p.protectedUntil = now + self.cfg.Respawn.ProtectionSeconds
		end
	end
	if self.zones then
		self.zones:reset()
	end
	table.insert(events, { type = "round_start", round = self.round, rounds = self.rounds })
end

local function checkEnd(self, now: number, events)
	if self.phase ~= "running" then
		return
	end
	if not enoughPlayers(self) then
		endMatch(self, now, "not_enough_players", events)
		return
	end
	if now - self.roundStart >= self.rules.timeLimit then
		endRound(self, now, "time", events)
		return
	end
	for _, score in self.scores do
		if score >= self.rules.scoreLimit then
			endRound(self, now, "score", events)
			return
		end
	end
end

-- Rayon du cercle sûr à l'instant `now` (nil sans zone). Constant au début de la manche, puis linéaire jusqu'au rayon final.
function Battle:ringRadius(now: number): number?
	local ring = self.ring
	if not ring or not self.roundStart then
		return nil
	end
	local rc = self.cfg.Ring
	local span = self.rules.timeLimit
	local t = math.clamp((now - self.roundStart) / span, 0, 1)
	local f = math.clamp((t - rc.StartFraction) / (1 - rc.StartFraction), 0, 1)
	return ring.radius * (1 - f * (1 - rc.MinRadiusFraction))
end

-- État personnel pour le HUD client (valeurs SERVEUR) : vie, munitions, protection, scores, manche, zone, forts.
function Battle:snapshot(key: string, now: number)
	local p = self.players[key]
	if not p then
		return nil
	end
	local scores = {}
	for f, v in self.scores do
		scores[tostring(f)] = math.floor(v)
	end
	-- coéquipiers seulement (repère « allié ») : ni la liste ni la position des adversaires ne sont données
	local allies = nil
	if self.rules.teams > 0 then
		allies = {}
		for _, k in self.order do
			local q = self.players[k]
			if q ~= p and q.connected and q.team == p.team then
				table.insert(allies, k)
			end
		end
	end
	local roundEndsAt = if self.roundStart and self.phase == "running" then self.roundStart + self.rules.timeLimit else nil
	local ring = if self.ring then { X = self.ring.X, Z = self.ring.Z, radius = self:ringRadius(now) } else nil
	return {
		type = "status",
		phase = self.phase,
		hp = math.max(0, math.floor(p.hp)),
		maxHp = self.cfg.MaxHealth,
		ammo = math.floor(p.ammo),
		maxAmmo = self.cfg.Snowball.MaxAmmo,
		alive = p.alive,
		protectedUntil = if now < p.protectedUntil then p.protectedUntil else nil,
		respawnAt = p.respawnAt,
		team = p.team,
		faction = factionOf(self, p),
		allies = allies,
		score = math.floor(p.score),
		scores = scores,
		round = self.round,
		rounds = self.rounds,
		roundWins = table.clone(self.roundWins),
		roundEndsAt = roundEndsAt,
		scoreLimit = self.rules.scoreLimit,
		ring = ring,
		zones = if self.zones then self.zones:snapshot() else nil,
	}
end

-- Avance la simulation jusqu'à `now` (horloge serveur). Retour : liste d'événements.
function Battle:update(now: number)
	local events = {}
	if self.phase == "lobby" or self.phase == "ended" then
		return events
	end
	local dt = math.clamp(now - (self.lastUpdate or now), 0, 0.25)
	self.lastUpdate = now
	if self.phase == "countdown" then
		if now >= self.goAt then
			self.phase = "running"
			for _, k in self.order do
				local p = self.players[k]
				p.protectedUntil = math.max(p.protectedUntil, now + self.cfg.Respawn.ProtectionSeconds)
			end
			self.roundStart = self.goAt
			table.insert(events, { type = "go", at = self.goAt, round = 1, rounds = self.rounds })
		else
			return events
		end
	end
	if self.phase == "intermission" then
		if not enoughPlayers(self) then
			endMatch(self, now, "not_enough_players", events)
		elseif now >= self.intermissionUntil then
			startNextRound(self, now, events)
		end
		return events
	end
	local cfg = self.cfg
	-- joueurs : munitions, régénération, réapparition, temps de présence
	for _, k in self.order do
		local p = self.players[k]
		if p.connected then
			if p.alive then
				p.activeSeconds += dt
				p.ammo = math.min(cfg.Snowball.MaxAmmo, p.ammo + dt / cfg.Snowball.AmmoRegenSeconds)
				if p.hp < cfg.MaxHealth and now - p.lastDamagedAt >= cfg.RegenDelay then
					p.hp = math.min(cfg.MaxHealth, p.hp + cfg.RegenPerSecond * dt)
				end
			elseif p.respawnAt and now >= p.respawnAt then
				p.alive = true
				p.hp = cfg.MaxHealth
				p.ammo = cfg.Snowball.MaxAmmo
				p.respawnAt = nil
				p.protectedUntil = now + cfg.Respawn.ProtectionSeconds
				table.insert(events, { type = "respawn", player = k, protectedUntil = p.protectedUntil })
			end
		end
	end
	-- zone qui rétrécit : dégâts continus hors du cercle sûr (joueurs vivants, non protégés)
	local radius = self:ringRadius(now)
	if radius then
		for _, k in self.order do
			local p = self.players[k]
			if p.connected and p.alive and p.pos and not self:isProtected(p, now) then
				local d = math.sqrt((p.pos.X - self.ring.X) ^ 2 + (p.pos.Z - self.ring.Z) ^ 2)
				if d > radius then
					p.hp -= cfg.Ring.DamagePerSecond * dt
					p.lastDamagedAt = now
					if p.hp <= 0 then
						eliminate(self, p, nil, now, events)
					end
				end
			end
		end
	end
	-- projectiles
	for _, slot in self.pool.slots do
		if slot.active then
			stepProjectile(self, slot, dt, now, events)
		end
	end
	-- zones
	if self.zones then
		local entrants = {}
		for _, k in self.order do
			local p = self.players[k]
			if p.connected and p.alive and p.pos and not self:isProtected(p, now) then
				table.insert(entrants, { faction = factionOf(self, p), pos = p.pos })
			end
		end
		local zoneEvents, accrued = self.zones:tick(dt, self.zones:occupants(entrants))
		for _, e in zoneEvents do
			table.insert(events, { type = "zone_" .. e.type, zone = e.zone, faction = e.faction })
		end
		for f, pts in accrued do
			self.scores[f] = (self.scores[f] or 0) + pts * cfg.Scoring.ZonePointsPerSecond
		end
	end
	checkEnd(self, now, events)
	return events
end

----------------------------------------------------------------------------------------------------
-- Résultats
----------------------------------------------------------------------------------------------------

function Battle:score(faction): number
	return math.floor(self.scores[faction] or 0)
end

-- Résultats (match terminé). Retour : { winners = {factions}, draw, aborted, players = classement individuel }.
function Battle:results()
	if self.phase ~= "ended" then
		return nil
	end
	local aborted = self.endReason == "not_enough_players"
	local list = {}
	for _, k in self.order do
		local p = self.players[k]
		table.insert(list, {
			key = k,
			team = p.team,
			level = p.level,
			faction = factionOf(self, p),
			score = math.floor(p.score),
			-- manches : le classement d'équipe est le nombre de manches gagnées ; sinon le score de la partie
			factionScore = if self.rounds > 1 then (self.roundWins[factionOf(self, p)] or 0) else math.floor(self.scores[factionOf(self, p)] or 0),
			eliminations = p.eliminations,
			deaths = p.deaths,
			throws = p.throws,
			hits = p.hits,
			activeSeconds = p.activeSeconds,
			connected = p.connected,
		})
	end
	-- classement : score de faction (équipe) puis score personnel, moins de morts, plus de touches
	table.sort(list, function(a, b)
		if a.factionScore ~= b.factionScore then
			return a.factionScore > b.factionScore
		end
		if a.score ~= b.score then
			return a.score > b.score
		end
		if a.deaths ~= b.deaths then
			return a.deaths < b.deaths
		end
		if a.hits ~= b.hits then
			return a.hits > b.hits
		end
		return a.key < b.key
	end)
	local top = list[1] and list[1].factionScore or 0
	local winners = {}
	for _, e in list do
		if e.factionScore == top and not winners[e.faction] then
			winners[e.faction] = true
		end
	end
	local winnerList = {}
	for f in winners do
		table.insert(winnerList, f)
	end
	-- égalité de camps (équipes) ou de joueurs (général) au meilleur score : match nul, personne ne « gagne »
	local draw = #winnerList ~= 1 and not aborted
	if self.rules.teams == 0 and #winnerList > 1 and list[1] and list[2] then
		-- mode individuel : départage par morts puis touches (déjà trié) ; nul seulement si tout est égal
		local a, b = list[1], list[2]
		if a.factionScore == b.factionScore and a.deaths == b.deaths and a.hits == b.hits then
			draw = true
		else
			draw = false
			winnerList = { a.faction }
		end
	end
	for i, e in list do
		e.rank = i
		e.win = not aborted and not draw and e.faction == winnerList[1]
	end
	return {
		rounds = self.rounds,
		roundsPlayed = self.round,
		roundWins = table.clone(self.roundWins),
		winners = winnerList,
		draw = draw,
		aborted = aborted,
		reason = self.endReason,
		players = list,
		matchId = self.matchId,
		mode = self.mode,
	}
end

return Battle
