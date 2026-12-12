-- EventSchedule : calendrier et déclenchement des événements automatiques (logique pure, horloge UTC injectée).
-- Tous les serveurs lisent la même horloge UTC (os.time / GetServerTimeNow) et la même Config/Events : les occurrences
-- sont donc synchronisées sans MessagingService. Aucun état partagé entre serveurs ; chaque serveur déclenche seul.
--
-- Schéma d'une entrée de Config/Events.Schedule (voir docs/INTERFACES.md) :
--   { id, activity = { type = "race", trackId, mode } | { type = "battle", mode },
--     recurrence = { type = "interval", everyMinutes, offsetMinutes? }
--                | { type = "daily", at = { "HH:MM", ... } }                       -- heure UTC
--                | { type = "weekly", days = { 1..7 }, at = { "HH:MM", ... } }     -- 1 = lundi
--                | { type = "once", at = secondesUTC },
--     durationMinutes, rewardKey?, multiplier?, announceMinutes? = { ... }, group?, enabled?,
--     validFrom? = secondesUTC, validUntil? = secondesUTC }
-- Ancien format Config/Events.Rotation ({ id, everyMinutes, offsetMinutes, durationMinutes, rewardKey }) : accepté par
-- `normalize` (récurrence « interval »).

local EventSchedule = {}

local DAY = 86400

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function parseClock(s: any): number?
	if type(s) ~= "string" then
		return nil
	end
	local h, m = string.match(s, "^(%d%d?):(%d%d)$")
	if not h then
		return nil
	end
	h, m = tonumber(h), tonumber(m)
	if h > 23 or m > 59 then
		return nil
	end
	return h * 3600 + m * 60
end

-- Jour de la semaine (1 = lundi … 7 = dimanche) d'un indice de jour UTC (jour 0 = jeudi 1970-01-01).
function EventSchedule.weekday(dayIndex: number): number
	return ((dayIndex + 3) % 7) + 1
end

-- Retour : définition normalisée ou nil, erreur.
function EventSchedule.normalize(entry, runtimeCfg)
	if type(entry) ~= "table" or type(entry.id) ~= "string" or entry.id == "" then
		return nil, "id manquant"
	end
	local err = function(msg)
		return nil, entry.id .. " : " .. msg
	end
	local rec = entry.recurrence
	if rec == nil and entry.everyMinutes ~= nil then
		rec = { type = "interval", everyMinutes = entry.everyMinutes, offsetMinutes = entry.offsetMinutes }
	end
	if type(rec) ~= "table" then
		return err("recurrence manquante")
	end
	local def = {
		id = entry.id,
		group = entry.group,
		enabled = entry.enabled ~= false,
		validFrom = entry.validFrom,
		validUntil = entry.validUntil,
		rewardKey = entry.rewardKey,
		multiplier = entry.multiplier,
		activity = entry.activity,
		announceSeconds = {},
	}
	if not (isFinite(entry.durationMinutes) and entry.durationMinutes > 0) then
		return err("durationMinutes invalide")
	end
	def.durationSeconds = entry.durationMinutes * 60
	local ann = entry.announceMinutes or runtimeCfg.AnnounceMinutes
	for _, m in ann do
		if not (isFinite(m) and m > 0) then
			return err("announceMinutes invalide")
		end
		table.insert(def.announceSeconds, m * 60)
	end
	table.sort(def.announceSeconds, function(a, b)
		return a > b
	end)
	if rec.type == "interval" then
		if not (isFinite(rec.everyMinutes) and rec.everyMinutes >= 1) then
			return err("everyMinutes invalide")
		end
		if entry.durationMinutes > rec.everyMinutes then
			return err("durationMinutes supérieure à l'intervalle (chevauchement)")
		end
		def.recurrence = { type = "interval", every = rec.everyMinutes * 60, offset = (rec.offsetMinutes or 0) * 60 }
	elseif rec.type == "daily" or rec.type == "weekly" then
		local times = {}
		for _, c in rec.at or {} do
			local s = parseClock(c)
			if not s then
				return err("heure invalide " .. tostring(c))
			end
			table.insert(times, s)
		end
		if #times == 0 then
			return err("aucune heure")
		end
		table.sort(times)
		local days
		if rec.type == "weekly" then
			days = {}
			for _, d in rec.days or {} do
				if not (isFinite(d) and d >= 1 and d <= 7 and d == math.floor(d)) then
					return err("jour invalide")
				end
				days[d] = true
			end
			if next(days) == nil then
				return err("aucun jour")
			end
		end
		def.recurrence = { type = rec.type, times = times, days = days }
	elseif rec.type == "once" then
		if not isFinite(rec.at) then
			return err("date invalide")
		end
		def.recurrence = { type = "once", at = rec.at }
	else
		return err("type de récurrence inconnu")
	end
	return def
end

-- Débuts d'occurrences dans [from, to[ (secondes UTC), triés.
function EventSchedule.startsBetween(def, from: number, to: number)
	local out = {}
	if not def.enabled or to <= from then
		return out
	end
	local rec = def.recurrence
	local function add(s)
		if
			s >= from
			and s < to
			and (not def.validFrom or s >= def.validFrom)
			and (not def.validUntil or s < def.validUntil)
		then
			table.insert(out, s)
		end
	end
	if rec.type == "interval" then
		local n = math.ceil((from - rec.offset) / rec.every)
		local s = rec.offset + n * rec.every
		while s < to do
			add(s)
			s += rec.every
		end
	elseif rec.type == "once" then
		add(rec.at)
	else
		for day = math.floor(from / DAY), math.floor((to - 1) / DAY) do
			if rec.type == "daily" or rec.days[EventSchedule.weekday(day)] then
				for _, t in rec.times do
					add(day * DAY + t)
				end
			end
		end
	end
	table.sort(out)
	return out
end

-- Occurrence en cours à `now` ou nil. Retour : { startAt, endAt }.
function EventSchedule.current(def, now: number)
	for _, s in EventSchedule.startsBetween(def, now - def.durationSeconds + 1e-6, now + 1e-6) do
		if s <= now and now < s + def.durationSeconds then
			return { startAt = s, endAt = s + def.durationSeconds }
		end
	end
	return nil
end

-- Prochaine occurrence qui commence strictement après `now` (recherche sur `horizonDays`, 40 par défaut).
function EventSchedule.nextStart(def, now: number, horizonDays: number?)
	local list = EventSchedule.startsBetween(def, now + 1e-6, now + (horizonDays or 40) * DAY)
	local s = list[1]
	if s then
		return { startAt = s, endAt = s + def.durationSeconds }
	end
	return nil
end

-- Calendrier à venir pour l'interface : { { id, startAt, endAt, activity, rewardKey } } trié, au plus `limit` entrées.
function EventSchedule.upcoming(defs, now: number, withinSeconds: number, limit: number)
	local list = {}
	for _, def in defs do
		local cur = EventSchedule.current(def, now)
		if cur then
			table.insert(list, {
				id = def.id,
				startAt = cur.startAt,
				endAt = cur.endAt,
				running = true,
				activity = def.activity,
				rewardKey = def.rewardKey,
			})
		end
		for _, s in EventSchedule.startsBetween(def, now + 1e-6, now + withinSeconds) do
			table.insert(list, {
				id = def.id,
				startAt = s,
				endAt = s + def.durationSeconds,
				running = false,
				activity = def.activity,
				rewardKey = def.rewardKey,
			})
		end
	end
	table.sort(list, function(a, b)
		if a.startAt ~= b.startAt then
			return a.startAt < b.startAt
		end
		return a.id < b.id
	end)
	while #list > limit do
		table.remove(list)
	end
	return list
end

----------------------------------------------------------------------------------------------------
-- Déclencheur (état local d'un serveur)
----------------------------------------------------------------------------------------------------

local Scheduler = {}
Scheduler.__index = Scheduler

function EventSchedule.newScheduler(defs, runtimeCfg)
	return setmetatable({ defs = defs, cfg = runtimeCfg, state = {}, running = {} }, Scheduler)
end

-- Actions dues à l'instant `now`. Chaque action est émise une seule fois par occurrence :
--   { type = "announce", id, startAt, minutes } | { type = "countdown", id, startAt, seconds }
--   { type = "start", id, startAt, endAt, late } | { type = "end", id, startAt } | { type = "skipped", id, startAt, reason }
function Scheduler:tick(now: number)
	local actions = {}
	local cfg = self.cfg
	for _, def in self.defs do
		local maxAnnounce = def.announceSeconds[1] or 0
		local from = now - def.durationSeconds
		local to = now + math.max(maxAnnounce, cfg.CountdownFromSeconds) + 1
		for _, startAt in EventSchedule.startsBetween(def, from, to) do
			local key = def.id .. "@" .. startAt
			local st = self.state[key]
			if not st then
				st = {
					id = def.id,
					group = def.group,
					endAt = startAt + def.durationSeconds,
					startAt = startAt,
					announced = {},
					lastCount = math.huge,
					started = false,
					ended = false,
					skipped = false,
				}
				self.state[key] = st
			end
			local endAt = startAt + def.durationSeconds
			if now < startAt then
				-- annonce : une seule, la plus récente due
				local due
				for _, sec in def.announceSeconds do
					if now >= startAt - sec and not st.announced[sec] then
						st.announced[sec] = true
						if not due or sec < due then
							due = sec
						end
					end
				end
				if due then
					table.insert(
						actions,
						{ type = "announce", id = def.id, startAt = startAt, minutes = math.floor(due / 60 + 0.5) }
					)
				end
				local remaining = math.ceil(startAt - now)
				if remaining <= cfg.CountdownFromSeconds and remaining >= 1 and remaining < st.lastCount then
					st.lastCount = remaining
					table.insert(actions, { type = "countdown", id = def.id, startAt = startAt, seconds = remaining })
				end
			elseif not st.started and not st.skipped then
				local late = now - startAt > cfg.LateStartGraceSeconds
				local conflict = def.group ~= nil and self.running[def.group] ~= nil and self.running[def.group] ~= key
				if conflict then
					st.skipped = true
					table.insert(actions, { type = "skipped", id = def.id, startAt = startAt, reason = "conflict" })
				elseif late and endAt - now < cfg.LateJoinMinRemainingSeconds then
					st.skipped = true
					table.insert(actions, { type = "skipped", id = def.id, startAt = startAt, reason = "too_late" })
				elseif now < endAt then
					st.started = true
					if def.group then
						self.running[def.group] = key
					end
					table.insert(
						actions,
						{ type = "start", id = def.id, startAt = startAt, endAt = endAt, late = late }
					)
				end
			end
		end
	end
	-- fin : traitée sur l'état mémorisé (indépendant de la fenêtre de recherche, donc robuste aux ticks espacés)
	for key, st in self.state do
		if st.started and not st.ended and now >= st.endAt then
			st.ended = true
			if st.group and self.running[st.group] == key then
				self.running[st.group] = nil
			end
			table.insert(actions, { type = "end", id = st.id, startAt = st.startAt })
		end
	end
	-- purge des occurrences terminées depuis plus de 2 jours
	for key, st in self.state do
		if (st.ended or st.skipped) and now - st.startAt > 2 * DAY then
			self.state[key] = nil
		end
	end
	return actions
end

return EventSchedule
