-- Shared/UI/EventsModel : calendrier des événements automatiques (UTC). Pur. Le serveur (EventSchedule) calcule les
-- occurrences ; ici : validation de la liste reçue et formatage de décomptes. Aucun fuseau horaire : on affiche « dans X ».

local EventsModel = {}

EventsModel.MaxRows = 30

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- Liste reçue (non fiable) -> occurrences { id, startAt, endAt, running, kind } triées, bornées. now = secondes UTC.
-- Les occurrences déjà terminées sont ignorées.
function EventsModel.normalize(list: any, now: number)
	local out = {}
	if type(list) ~= "table" then
		return out
	end
	for _, e in list do
		if type(e) == "table" and type(e.id) == "string" and #e.id <= 48 and isFinite(e.startAt) and isFinite(e.endAt) and e.endAt > e.startAt and e.endAt > now then
			local kind = if type(e.activity) == "table" and (e.activity.type == "race" or e.activity.type == "battle") then e.activity.type else nil
			table.insert(out, {
				id = e.id,
				startAt = e.startAt,
				endAt = e.endAt,
				running = e.startAt <= now,
				kind = kind,
			})
		end
	end
	table.sort(out, function(a, b)
		if a.running ~= b.running then
			return a.running
		end
		if a.startAt ~= b.startAt then
			return a.startAt < b.startAt
		end
		return a.id < b.id
	end)
	while #out > EventsModel.MaxRows do
		table.remove(out)
	end
	return out
end

-- « 2h 05m » (heures:minutes) ou « 4m 10s » sous l'heure ; 0 si passé.
function EventsModel.countdown(at: number, now: number): string
	local remaining = math.max(0, math.floor(at - now))
	if remaining >= 3600 then
		return string.format("%dh %02dm", remaining // 3600, (remaining % 3600) // 60)
	end
	return string.format("%dm %02ds", remaining // 60, remaining % 60)
end

-- Annonce reçue (EventAnnounce) -> { type, id, minutes? } ou nil. Types : announce | countdown | start | end.
function EventsModel.normalizeAnnounce(a: any)
	if type(a) ~= "table" or type(a.id) ~= "string" or #a.id > 48 then
		return nil
	end
	if a.type ~= "announce" and a.type ~= "countdown" and a.type ~= "start" and a.type ~= "end" then
		return nil
	end
	return { type = a.type, id = a.id, minutes = if isFinite(a.minutes) then math.max(0, math.floor(a.minutes)) else nil }
end

return EventsModel
