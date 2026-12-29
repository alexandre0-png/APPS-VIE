-- RaceCore : logique pure d'UNE course (classique, slalom, contre-la-montre, cross). Sans dépendance Roblox.
-- Le service (init) alimente `sample(key, pos, t)` avec la position SERVEUR du personnage et l'horloge SERVEUR ;
-- le client ne fournit jamais ni position ni temps. Tout l'anti-triche est ici : ordre des points de contrôle,
-- portes, vraisemblance des déplacements, bornes physiques de temps, faux départ, trous d'échantillonnage.
--
-- Dépendances injectées (opts) : glideMax? (vitesse plafond de glisse), geo = Competitions/Geometry, plausibility = AntiExploit/Plausibility,
-- validator = Competitions/TrackValidator, cfg = Config/Competitions.Race, limits = Config/Limits.Movement.
-- Phases : "lobby" -> "countdown" -> "running" -> "closed".

local RaceCore = {}
RaceCore.__index = RaceCore

RaceCore.Errors = {
	NotLobby = "not_lobby",
	Full = "full",
	Duplicate = "duplicate",
	NotEnough = "not_enough_runners",
	Unknown = "unknown_runner",
}

local function round3(x: number): number
	return math.floor(x * 1000 + 0.5) / 1000
end

-- Retour : course ou nil, erreurs (piste/mode invalides).
function RaceCore.new(opts)
	local ok, errors = opts.validator.validate(opts.track, opts.mode, opts.cfg, opts.geo)
	if not ok then
		return nil, errors
	end
	local self = setmetatable({}, RaceCore)
	self.geo = opts.geo
	self.plaus = opts.plausibility
	self.cfg = opts.cfg
	self.limits = opts.limits
	self.track = opts.track
	self.mode = opts.mode
	self.rules = opts.cfg.ModeRules[opts.mode]
	self.race = opts.track.race
	self.raceId = opts.raceId or "race"
	self.laps = self.race.laps or 1
	self.checkpoints = self.race.checkpoints or {}
	self.gates = if self.rules.gates then (self.race.gates or {}) else {}
	-- vitesse plafond en glisse (GlisseConfig.world.maxSpeed, fournie par le service) ; repli Limits.GlideFallbackSpeed
	self.glideMax = opts.glideMax or opts.limits.GlideFallbackSpeed
	self.legMin = opts.validator.legMinTimes(self.race, opts.cfg, opts.limits, opts.geo, self.glideMax)
	self.minTime = opts.validator.minTime(self.race, opts.cfg, opts.limits, opts.geo, self.glideMax)
	self.phase = "lobby"
	self.runners = {}
	self.order = {}
	self.goAt = nil
	self.firstFinishAt = nil
	self.closedAt = nil
	self.closeReason = nil
	return self
end

----------------------------------------------------------------------------------------------------
-- Inscriptions et cycle de vie
----------------------------------------------------------------------------------------------------

function RaceCore:addRunner(key: string, meta: any?)
	if self.phase ~= "lobby" then
		return false, RaceCore.Errors.NotLobby
	end
	if self.runners[key] then
		return false, RaceCore.Errors.Duplicate
	end
	if #self.order >= self.rules.maxRunners then
		return false, RaceCore.Errors.Full
	end
	self.runners[key] = {
		key = key,
		meta = meta,
		index = #self.order + 1,
		status = "waiting", -- waiting | running | finished | dnf | dq
		lap = 1,
		cp = 0,
		nextGate = 1,
		gatesMissed = 0,
		gatesPassed = 0,
		implausible = 0,
		gaps = 0,
		falseStart = false,
		splits = {},
	}
	table.insert(self.order, key)
	return true
end

-- Retire un inscrit (lobby) ou abandonne sa course (en cours).
function RaceCore:removeRunner(key: string)
	local r = self.runners[key]
	if not r then
		return false, RaceCore.Errors.Unknown
	end
	if self.phase == "lobby" then
		self.runners[key] = nil
		for i, k in self.order do
			if k == key then
				table.remove(self.order, i)
				break
			end
		end
		for i, k in self.order do
			self.runners[k].index = i
		end
		return true
	end
	self:abandon(key, "left")
	return true
end

function RaceCore:runnerCount(): number
	return #self.order
end

-- Fige le départ : compte à rebours puis signal. Retour : ok, goAt | erreur.
function RaceCore:start(now: number)
	if self.phase ~= "lobby" then
		return false, RaceCore.Errors.NotLobby
	end
	if #self.order < self.rules.minRunners then
		return false, RaceCore.Errors.NotEnough
	end
	self.phase = "countdown"
	self.goAt = now + self.cfg.CountdownSeconds
	for i, key in self.order do
		local interval = if self.rules.massStart then 0 else (self.rules.startInterval or 0)
		self.runners[key].startAt = self.goAt + (i - 1) * interval
	end
	return true, self.goAt
end

function RaceCore:abandon(key: string, reason: string?)
	local r = self.runners[key]
	if r and (r.status == "waiting" or r.status == "running") then
		r.status = "dnf"
		r.reason = reason or "abandon"
	end
end

local function disqualify(r, reason: string, events)
	if r.status == "waiting" or r.status == "running" then
		r.status = "dq"
		r.reason = reason
		table.insert(events, { type = "dq", key = r.key, reason = reason })
	end
end

local function close(self, now: number, reason: string, events)
	if self.phase == "closed" then
		return
	end
	for _, key in self.order do
		local r = self.runners[key]
		if r.status == "waiting" or r.status == "running" then
			r.status = "dnf"
			r.reason = reason
		end
	end
	self.phase = "closed"
	self.closedAt = now
	self.closeReason = reason
	table.insert(events, { type = "closed", reason = reason })
end

-- À appeler régulièrement avec l'horloge serveur. Retour : liste d'événements { type = "go" | "closed", ... }.
function RaceCore:update(now: number)
	local events = {}
	if self.phase == "countdown" and now >= self.goAt then
		self.phase = "running"
		table.insert(events, { type = "go", at = self.goAt })
	end
	if self.phase == "countdown" or self.phase == "running" then
		-- départs individuels (slalom) : le délai de clôture ne court pas avant le DERNIER départ, sinon les derniers partis
		-- d'une course nombreuse seraient fermés en pleine descente (12 inscrits : dernier départ 66 s après le premier)
		local lastStart = self.goAt
		for _, key in self.order do
			lastStart = math.max(lastStart, self.runners[key].startAt)
		end
		local active = 0
		for _, key in self.order do
			local s = self.runners[key].status
			if s == "waiting" or s == "running" then
				active += 1
			end
		end
		if active == 0 then
			close(self, now, "all_done", events)
		elseif self.phase == "countdown" then
			return events -- les autres fins ne s'appliquent qu'une fois la course lancée
		elseif now - lastStart > self.cfg.MaxRaceSeconds then
			close(self, now, "timeout", events)
		elseif self.firstFinishAt and now - math.max(self.firstFinishAt, lastStart) > self.cfg.CloseAfterFirstFinishSeconds then
			close(self, now, "first_finish_window", events)
		end
	end
	return events
end

----------------------------------------------------------------------------------------------------
-- Échantillons de position (serveur)
----------------------------------------------------------------------------------------------------

-- Téléportation légitime (réapparition après chute) : la prochaine mesure repart de cette position sans segment.
-- reason : motif d'une correction AntiExploit ("speed" | "upward" | "teleport") = infraction COMPTÉE (jamais de DQ immédiate :
-- elle passe par le compteur) ; "server"/nil = légitime. Un incident déjà compté par un échantillon dans les
-- `IncidentDedupSeconds` n'est pas compté une seconde fois. Retour : événements (ex. `dq`) pour notification en direct.
function RaceCore:reposition(key: string, pos, t: number, reason: string?)
	local events = {}
	local r = self.runners[key]
	if r then
		if reason == "speed" or reason == "upward" or reason == "teleport" then
			local dup = r.sampleIncidentT and math.abs(t - r.sampleIncidentT) < self.cfg.IncidentDedupSeconds
			if not dup and (r.status == "waiting" or r.status == "running") then
				r.implausible += 1
				if r.implausible > self.cfg.MaxImplausibleSamples then
					disqualify(r, "implausible_movement", events)
				end
			end
		end
		r.lastPos = pos
		r.lastT = t
		r.prevPos, r.prevT = pos, t
		r.suspectRef = false
		if r.status == "waiting" then
			-- Une correction AntiExploit ne déplace jamais la ligne : elle offrirait au tricheur les studs déjà pris.
			local legit = reason == nil or reason == "server"
			if legit or r.originPos == nil then
				r.originPos = pos -- nouvelle ligne de départ : le faux départ se mesure depuis ici
			end
			-- Le client possède la position de son personnage : jusqu'à ce qu'il ait pris en compte le placement (latence), le
			-- serveur lit encore son ANCIENNE position. Ces échantillons périmés ne sont pas un faux départ (voir sample).
			-- Jamais après une correction AntiExploit : un tricheur la provoquerait pour partir avant le signal sans pénalité.
			r.settleUntil = if legit then t + (self.cfg.StartSettleSeconds or 0) else nil
		end
	end
	return events
end

local function gateCrossed(self, g, a, b): boolean
	local s = self.geo.segmentsCrossXZ(a, b, g.a, g.b)
	if not s then
		return false
	end
	if g.y ~= nil then
		local y = a.Y + (b.Y - a.Y) * s
		if math.abs(y - g.y) > self.cfg.GateHeightTolerance then
			return false
		end
	end
	return true
end

local function processGates(self, r, a, b, events)
	local total = #self.gates
	while r.nextGate <= total and r.status == "running" do
		local found = false
		for j = r.nextGate, total do
			if gateCrossed(self, self.gates[j], a, b) then
				for m = r.nextGate, j - 1 do
					r.gatesMissed += 1
					table.insert(events, { type = "gate_missed", key = r.key, gate = m, missed = r.gatesMissed, penalty = self.cfg.MissedGatePenalty })
				end
				r.gatesPassed += 1
				table.insert(events, { type = "gate_passed", key = r.key, gate = j })
				r.nextGate = j + 1
				found = true
				break
			end
		end
		if not found then
			break
		end
	end
	if r.gatesMissed > self.cfg.MaxMissedGates then
		r.status = "dq"
		r.reason = "too_many_missed_gates"
		table.insert(events, { type = "dq", key = r.key, reason = r.reason })
	end
end

local function finishRunner(self, r, finishT: number, events)
	local missedTail = #self.gates - r.nextGate + 1
	if missedTail > 0 then
		for m = r.nextGate, #self.gates do
			r.gatesMissed += 1
			table.insert(events, { type = "gate_missed", key = r.key, gate = m, missed = r.gatesMissed, penalty = self.cfg.MissedGatePenalty })
		end
		r.nextGate = #self.gates + 1
	end
	local raw = finishT - r.startAt
	local par = self.race.parTime
	if raw < self.minTime * self.cfg.MinTimeFraction or (par and par.fast and raw < par.fast * self.cfg.ParFloorFactor) then
		disqualify(r, "impossible_time", events)
		return
	end
	if r.gatesMissed > self.cfg.MaxMissedGates then
		disqualify(r, "too_many_missed_gates", events)
		return
	end
	local penalty = r.gatesMissed * self.cfg.MissedGatePenalty
	if r.falseStart then
		penalty += self.cfg.FalseStartPenalty
	end
	r.status = "finished"
	r.finishT = finishT
	r.rawTime = round3(raw)
	r.penalty = penalty
	r.time = round3(raw + penalty)
	if not self.firstFinishAt then
		self.firstFinishAt = finishT
	end
	-- Arrivée : ordre d'arrivée, écart au premier à la ligne (hors pénalités) et photo-finish si l'écart est < PhotoFinishGap.
	self.arrived = (self.arrived or 0) + 1
	r.place = self.arrived
	local gap = round3(finishT - self.firstFinishAt)
	table.insert(events, {
		type = "finish",
		key = r.key,
		time = r.time,
		rawTime = r.rawTime,
		penalty = penalty,
		place = r.place,
		gap = gap,
		photo = r.place > 1 and gap < (self.cfg.PhotoFinishGap or 0.15),
	})
end

local function processProgress(self, r, a, b, t0: number, t1: number, events)
	local geo = self.geo
	local curA, curT0 = a, t0
	local n = #self.checkpoints
	while r.status == "running" do
		local s, targetTime
		if r.cp < n then
			local cp = self.checkpoints[r.cp + 1]
			s = geo.segmentSphereEntry(curA, b, cp.pos, cp.radius or self.cfg.CheckpointRadius)
			if s then
				targetTime = curT0 + (t1 - curT0) * s
				if r.lap == 1 then
					local minLeg = self.legMin[r.cp + 1] * self.cfg.MinTimeFraction
					if targetTime - r.lastEventT < minLeg then
						disqualify(r, "impossible_split", events)
						return
					end
				end
				r.cp += 1
				r.lastEventT = targetTime
				table.insert(r.splits, round3(targetTime - r.startAt))
				table.insert(events, { type = "checkpoint", key = r.key, index = r.cp, lap = r.lap, t = round3(targetTime - r.startAt) })
			end
		else
			local fin = self.race.finish
			s = geo.segmentSphereEntry(curA, b, fin.pos, fin.radius or self.cfg.FinishRadius)
			if s then
				targetTime = curT0 + (t1 - curT0) * s
				if r.lap < self.laps then
					r.lap += 1
					r.cp = 0
					r.lastEventT = targetTime
					table.insert(events, { type = "lap", key = r.key, lap = r.lap })
				else
					finishRunner(self, r, targetTime, events)
					return
				end
			end
		end
		if not s then
			break
		end
		curA = geo.lerp(curA, b, s)
		curT0 = targetTime
	end
end

-- Mesure serveur. pos = position du personnage, t = horloge serveur. Retour : liste d'événements.
function RaceCore:sample(key: string, pos, t: number)
	local events = {}
	local r = self.runners[key]
	if not r or (self.phase ~= "countdown" and self.phase ~= "running") then
		return events
	end
	if r.status ~= "waiting" and r.status ~= "running" then
		return events
	end
	if not (self.geo.validVec(pos) and self.geo.isFinite(t)) then
		r.implausible += 1
		if r.implausible > self.cfg.MaxImplausibleSamples then
			disqualify(r, "invalid_sample", events)
		end
		return events
	end
	local prevPos, prevT = r.lastPos, r.lastT
	if prevT and t <= prevT then
		return events -- horodatage non croissant : ignoré
	end
	r.lastPos, r.lastT = pos, t
	if not prevPos then
		r.originPos = pos
		r.prevPos, r.prevT = pos, t
		return events
	end

	-- Faux départ : mouvement notable avant le signal.
	if t < r.startAt then
		local moved = self.geo.horizontalDist(r.originPos or pos, pos)
		-- Juste après le placement sur la ligne : tant que le coureur n'a pas été VU sur la ligne, une position éloignée est
		-- l'ancienne position renvoyée par son client (pas un mouvement). Fenêtre courte et bornée (StartSettleSeconds) :
		-- passé ce délai, ou dès qu'il a été vu sur la ligne, tout écart compte comme faux départ.
		if r.settleUntil then
			if moved <= self.cfg.FalseStartDistance or t >= r.settleUntil then
				r.settleUntil = nil
			else
				return events
			end
		end
		if not r.falseStart and moved > self.cfg.FalseStartDistance then
			r.falseStart = true
			table.insert(events, { type = "false_start", key = key, penalty = self.cfg.FalseStartPenalty })
		end
		return events
	end

	-- Passage en course.
	local segA, segT0 = prevPos, prevT
	if r.status == "waiting" then
		r.status = "running"
		r.lastEventT = r.startAt
		if prevT < r.startAt then
			segA = self.geo.lerp(prevPos, pos, (r.startAt - prevT) / (t - prevT))
			segT0 = r.startAt
		end
	end

	-- Trou d'échantillonnage : segment non raccordé.
	if t - prevT > self.cfg.MaxSampleGap then
		r.gaps += 1
		if r.gaps > self.cfg.MaxGapsAllowed then
			disqualify(r, "too_many_gaps", events)
		end
		r.suspectRef = false
		r.prevPos, r.prevT = pos, t
		table.insert(events, { type = "ignored", key = key, reason = "gap" })
		return events
	end

	-- Vraisemblance du déplacement (mêmes seuils que l'anti-triche de mouvement).
	local verdict = self.plaus.check({ pos = prevPos, t = prevT }, { pos = pos, t = t }, self.limits, self.glideMax)
	local lastPos, lastT = r.prevPos, r.prevT -- dernier échantillon reçu (≠ référence quand elle est figée)
	r.prevPos, r.prevT = pos, t
	if verdict ~= "ok" then
		-- Récupération d'un gel réseau : la référence est figée depuis un moment, mais le mouvement entre deux échantillons
		-- consécutifs est plausible (la position a « rattrapé » d'un coup puis évolue normalement) : on repart de la position
		-- actuelle, sans créditer le segment ni compter une nouvelle infraction.
		if r.suspectRef and lastPos and self.plaus.check({ pos = lastPos, t = lastT }, { pos = pos, t = t }, self.limits, self.glideMax) == "ok" then
			r.lastPos, r.lastT = pos, t
			r.suspectRef = false
			table.insert(events, { type = "ignored", key = key, reason = "lag_recovery" })
			return events
		end
		-- La référence NE avance PAS : un saut ne devient jamais la nouvelle base d'un mouvement « valide ».
		r.lastPos, r.lastT = prevPos, prevT
		r.suspectRef = true
		r.sampleIncidentT = t
		r.implausible += 1
		table.insert(events, { type = "ignored", key = key, reason = verdict })
		if verdict == "teleport" or r.implausible > self.cfg.MaxImplausibleSamples then
			disqualify(r, "implausible_movement", events)
		end
		return events
	end
	r.suspectRef = false

	if #self.gates > 0 then
		processGates(self, r, segA, pos, events)
	end
	if r.status == "running" then
		processProgress(self, r, segA, pos, segT0, t, events)
	end
	return events
end

----------------------------------------------------------------------------------------------------
-- Classement et résultats
----------------------------------------------------------------------------------------------------

local function progressOf(self, r): number
	return (r.lap - 1) * (#self.checkpoints + 1) + r.cp
end

local function distToNext(self, r): number
	if not r.lastPos then
		return math.huge
	end
	local target
	if r.cp < #self.checkpoints then
		target = self.checkpoints[r.cp + 1].pos
	else
		target = self.race.finish.pos
	end
	return self.geo.dist(r.lastPos, target)
end

-- Classement courant : arrivés par temps, puis en course par progression, puis DNF/DQ. Aucune écriture.
function RaceCore:standings()
	local list = {}
	for _, key in self.order do
		local r = self.runners[key]
		table.insert(list, {
			key = key,
			status = r.status,
			time = r.time,
			rawTime = r.rawTime,
			penalty = r.penalty,
			reason = r.reason,
			progress = progressOf(self, r),
			dist = if r.status == "running" or r.status == "waiting" then distToNext(self, r) else math.huge,
			gatesMissed = r.gatesMissed,
			falseStart = r.falseStart,
			index = r.index,
		})
	end
	local group = { finished = 1, running = 2, waiting = 2, dnf = 3, dq = 4 }
	table.sort(list, function(a, b)
		local ga, gb = group[a.status], group[b.status]
		if ga ~= gb then
			return ga < gb
		end
		if ga == 1 then
			if a.time ~= b.time then
				return a.time < b.time
			end
			if a.gatesMissed ~= b.gatesMissed then
				return a.gatesMissed < b.gatesMissed
			end
			return a.index < b.index
		elseif ga == 2 then
			if a.progress ~= b.progress then
				return a.progress > b.progress
			end
			if a.dist ~= b.dist then
				return a.dist < b.dist
			end
			return a.index < b.index
		end
		return a.index < b.index
	end)
	-- Rang : égalités exactes (temps arrondi à la ms) = même rang (1, 2, 2, 4) ; nil pour DNF/DQ.
	for i, e in list do
		if e.status == "finished" then
			if i > 1 and list[i - 1].status == "finished" and list[i - 1].time == e.time then
				e.rank = list[i - 1].rank
			else
				e.rank = i
			end
		elseif e.status == "running" or e.status == "waiting" then
			e.position = i
		end
	end
	return list
end

function RaceCore:finishers(): number
	local n = 0
	for _, key in self.order do
		if self.runners[key].status == "finished" then
			n += 1
		end
	end
	return n
end

-- Résultats définitifs (course fermée). Retour : liste classée ou nil si la course n'est pas fermée.
function RaceCore:results()
	if self.phase ~= "closed" then
		return nil
	end
	local list = self:standings()
	for _, e in list do
		local r = self.runners[e.key]
		e.splits = r.splits
		e.meta = r.meta
		e.raceId = self.raceId
		e.mode = self.mode
		e.trackId = self.track.id
	end
	return list
end

function RaceCore:runner(key: string)
	return self.runners[key]
end

return RaceCore
