-- ModuleScript : ReplicatedStorage/Shared/Agenda
-- AGENDA : liste triée des événements et récompenses en cours ou à venir, calculée à partir de la logique EXISTANTE (aucune règle nouvelle) :
--   Config.TIMED_EVENTS (week-end chanceux, heure dorée), Config.EVENTS_CAL (événements limités annuels), SeasonData.SEASON (passe de combat),
--   Config.WEEKLY_ROTATION (type de la semaine, via Rewards.rotation), Config.CALENDAR (récompenses des prochains jours, via Calendar.rewardText).
-- PUR : aucun service Roblox, aucune horloge (l'appelant passe `now` en secondes UNIX : le client utilise l'heure du serveur (GetServerTimeNow), le serveur son horloge Unix,
-- jamais l'heure locale du joueur). Tout est en UTC, comme le reste des événements. Testé hors de Roblox (tests/agenda.luau).
-- Usage : local list = Agenda.build(Config, Rewards, SeasonData, now, { cal = state.cal, Calendar = Calendar })
--         local groups = Agenda.groups(list)          -- { { id = "now" | "soon" | "later", title, items } ... } (groupes vides omis)
-- Entrée : { id, kind, icon, title, desc, startsAt, endsAt, active, secondsLeft (en cours) | secondsTo (à venir) }
-- Style : pas de `+=`, pas de `continue`, valeurs d'origine incertaine gardées par type avant toute comparaison numérique.
local Agenda = {}

local DAY = 86400
Agenda.DAY = DAY
Agenda.SOON_DAYS = 7 -- au-delà : groupe « Plus tard »
Agenda.MAX_ITEMS = 12

local function isnum(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- « 2 j 4 h », « 3 h 12 min », « 5 min », « moins d'une minute ». Une durée invalide ou négative donne « maintenant ».
function Agenda.countdown(seconds)
	if not isnum(seconds) or seconds <= 0 then
		return "maintenant"
	end
	local s = math.floor(seconds)
	local d = math.floor(s / DAY)
	local h = math.floor((s % DAY) / 3600)
	local m = math.floor((s % 3600) / 60)
	if d >= 1 then
		return d .. " j" .. (h > 0 and (" " .. h .. " h") or "")
	elseif h >= 1 then
		return h .. " h" .. (m > 0 and (" " .. m .. " min") or "")
	elseif m >= 1 then
		return m .. " min"
	end
	return "moins d'une minute"
end

-- « 21/03 » (jour/mois UTC) d'un instant UNIX.
function Agenda.dateLabel(Rewards, ts)
	if not isnum(ts) then
		return ""
	end
	local _, m, d = Rewards.civil(math.floor(ts / DAY))
	return string.format("%02d/%02d", d, m)
end

local function entry(id, kind, icon, title, desc, startsAt, endsAt, now)
	local active = now >= startsAt and (endsAt == nil or now < endsAt)
	local e = { id = id, kind = kind, icon = icon, title = title, desc = desc, startsAt = startsAt, endsAt = endsAt, active = active }
	if active then
		e.secondsLeft = endsAt and (endsAt - now) or nil
	else
		e.secondsTo = startsAt - now
	end
	return e
end

-- Prochaine fenêtre (début, fin) de l'heure dorée : aujourd'hui si elle n'est pas finie, sinon demain.
local function goldenWindow(Config, today, now)
	local G = Config.TIMED_EVENTS.goldenHour
	local a, b = today * DAY + G.fromHour * 3600, today * DAY + G.toHour * 3600
	if now >= b then
		a, b = a + DAY, b + DAY
	end
	return a, b
end

-- Prochaine fenêtre du week-end chanceux (suite de jours consécutifs de Config.TIMED_EVENTS.weekend.days, fin = minuit exclu) : en cours ou à venir.
local function weekendWindow(Config, Rewards, today, now)
	local set, n = {}, 0
	for _, x in ipairs(Config.TIMED_EVENTS.weekend.days) do
		if not set[x] then
			set[x] = true
			n = n + 1
		end
	end
	if n == 0 or n >= 7 then
		return nil
	end
	for d = today - 7, today + 14 do
		if set[Rewards.dow(d)] and not set[Rewards.dow(d - 1)] then
			local e = d
			while set[Rewards.dow(e)] and e - d <= 7 do
				e = e + 1
			end
			if e * DAY > now then
				return d * DAY, e * DAY
			end
		end
	end
	return nil
end

-- Prochaine occurrence (début, fin, année) d'un événement limité « MM-JJ » -> « MM-JJ » : en cours ou à venir ; nil si les dates sont invalides.
local function limitedWindow(Rewards, e, today, now)
	local fm, fd = string.match(tostring(e.from), "^(%d+)%-(%d+)$")
	local tm, td = string.match(tostring(e.to), "^(%d+)%-(%d+)$")
	if not (fm and tm) then
		return nil
	end
	local y0 = Rewards.civil(today)
	for y = y0, y0 + 1 do
		local a = Rewards.daysFromCivil(y, tonumber(fm), tonumber(fd))
		local b = Rewards.daysFromCivil(y, tonumber(tm), tonumber(td))
		if b >= a and (b + 1) * DAY > now then
			return a * DAY, (b + 1) * DAY, y
		end
	end
	return nil
end

local function seasonName(SD, n)
	if type(SD) == "table" and type(SD.get) == "function" and n >= 1 then
		local ok, def = pcall(SD.get, n)
		if ok and type(def) == "table" and type(def.name) == "string" then
			return def.name
		end
	end
	return "Saison " .. n
end

-- Liste complète triée (en cours d'abord, par fin la plus proche ; puis à venir par début). opts = { cal = vue du calendrier (state.cal), Calendar = module, max = n,
-- rewardDays = n }. `SD` peut être nil (pas de ligne de saison).
function Agenda.build(Config, Rewards, SD, now, opts)
	opts = type(opts) == "table" and opts or {}
	if not isnum(now) or now < 0 then
		return {}
	end
	now = math.floor(now)
	local today = math.floor(now / DAY)
	local out = {}

	-- Nouvelle journée (quêtes du jour, calendrier, série) : toujours dans moins de 24 h.
	out[#out + 1] = entry("daily", "daily", "🌅", "Nouvelle journée", "Quêtes du jour, calendrier et série se renouvellent (minuit UTC).", (today + 1) * DAY, nil, now)

	-- Heure dorée (tous les jours) et week-end chanceux.
	local G = Config.TIMED_EVENTS.goldenHour
	local ga, gb = goldenWindow(Config, today, now)
	out[#out + 1] = entry("golden", "event", "💰", "Heure dorée", "Revenus x2 de " .. G.fromHour .. " h à " .. G.toHour .. " h (UTC), tous les jours.", ga, gb, now)
	local W = Config.TIMED_EVENTS.weekend
	local wa, wb = weekendWindow(Config, Rewards, today, now)
	if wa then
		out[#out + 1] = entry("weekend", "event", "🍀", "Week-end chanceux", "+" .. W.upgradePoints .. " points d'amélioration pour tous.", wa, wb, now)
	end

	-- Type en forme de la semaine (+20 % de dégâts PvE) et espèce vedette ; la semaine suivante est annoncée.
	local week = Rewards.weekOf(today)
	local rot = Rewards.rotation(Config, week)
	local nextRot = Rewards.rotation(Config, week + 1)
	local ws = week * 7 - 3 -- lundi UTC de la semaine (Rewards.weekOf commence la semaine le lundi)
	if type(rot) == "table" then
		out[#out + 1] = entry("rotation", "event", "🌀", "Semaine du type " .. tostring(rot.type), "Type en forme (+20 % de dégâts PvE) ; espèce vedette : " .. tostring(rot.featured) .. ". Quêtes de la semaine renouvelées au changement.", ws * DAY, (ws + 7) * DAY, now)
	end
	if type(nextRot) == "table" then
		out[#out + 1] = entry("rotation_next", "event", "🌀", "Semaine du type " .. tostring(nextRot.type), "Espèce vedette : " .. tostring(nextRot.featured) .. ".", (ws + 7) * DAY, (ws + 14) * DAY, now)
	end

	-- Événements limités annuels (Config.EVENTS_CAL) : l'espèce exclusive de l'événement est affichée.
	for _, e in ipairs(Config.EVENTS_CAL) do
		local a, b = limitedWindow(Rewards, e, today, now)
		if a then
			local sp = type(e.species) == "number" and Config.PETS[e.species] or nil
			local reward = ""
			if type(sp) == "table" then
				-- 2026-12-16 : rareté Exclusif = œuf contre plumes d'événement ; autre rareté (Divin #75 / #76) = tirage normal de son œuf, pendant la fenêtre seulement
				local tn = Config.TIERS and Config.TIERS[sp.tier] and Config.TIERS[sp.tier].name or ""
				local ex = Config.PLUMES and Config.PLUMES.exclusiveName or "Exclusif"
				if tn == ex then
					reward = " Espèce exclusive : " .. tostring(sp.name) .. " (plumes d'événement)."
				else
					reward = " Espèce exclusive : " .. tostring(sp.name) .. " (œuf " .. tn .. ", seulement pendant l'événement)."
				end
			end
			out[#out + 1] = entry("limited_" .. tostring(e.id), "event", "🎉", tostring(e.name), "Du " .. Agenda.dateLabel(Rewards, a) .. " au " .. Agenda.dateLabel(Rewards, b - 1) .. "." .. reward, a, b, now)
		end
	end

	-- Passe de combat : saison en cours (fin) puis suivante (début).
	local S = type(SD) == "table" and SD.SEASON or nil
	if type(S) == "table" and isnum(S.start) and isnum(S.days) and S.days > 0 then
		local len = S.days * DAY
		if now < S.start then
			out[#out + 1] = entry("season_next", "season", "🏅", "Passe de combat : saison 1", seasonName(SD, 1) .. " commence le " .. Agenda.dateLabel(Rewards, S.start) .. ".", S.start, S.start + len, now)
		else
			local n = math.floor((now - S.start) / len) + 1
			local a = S.start + (n - 1) * len
			local grace = isnum(S.graceDays) and S.graceDays or 0
			out[#out + 1] = entry("season", "season", "🏅", "Passe de combat : saison " .. n, seasonName(SD, n) .. " : fin le " .. Agenda.dateLabel(Rewards, a + len - 1) .. " (récompenses réclamables " .. grace .. " j après).", a, a + len, now)
			out[#out + 1] = entry("season_next", "season", "🏅", "Passe de combat : saison " .. (n + 1), seasonName(SD, n + 1) .. " commence le " .. Agenda.dateLabel(Rewards, a + len) .. ".", a + len, a + 2 * len, now)
		end
	end

	-- Récompenses du calendrier de 30 jours : aujourd'hui puis les prochains jours (états du serveur : c réclamé, t à réclamer, m manqué, f à venir).
	local cal, Calendar = opts.cal, opts.Calendar
	if type(cal) == "table" and type(cal.states) == "string" and isnum(cal.idx) and type(Calendar) == "table" and cal.started == true then
		local days = Config.CALENDAR.days
		local shown = 0
		local want = isnum(opts.rewardDays) and math.max(0, math.floor(opts.rewardDays)) or 3
		for k = 0, days do
			local day = math.floor(cal.idx) + k
			if shown >= want or day > days then
				break
			end
			local st = string.sub(cal.states, day, day)
			if st ~= "c" and st ~= "" then
				local txt = Calendar.rewardText(Config, day)
				local a = (today + k) * DAY
				local title = k == 0 and ("Calendrier : jour " .. day .. " (aujourd'hui)") or ("Calendrier : jour " .. day)
				out[#out + 1] = entry("cal_" .. day, "reward", "📅", title, txt ~= "" and txt or "Récompense du jour.", a, a + DAY, now)
				shown = shown + 1
			end
		end
	end

	table.sort(out, function(x, y)
		if x.active ~= y.active then
			return x.active
		end
		if x.active then
			local xe, ye = x.endsAt or math.huge, y.endsAt or math.huge
			if xe ~= ye then
				return xe < ye
			end
		elseif x.startsAt ~= y.startsAt then
			return x.startsAt < y.startsAt
		end
		return x.id < y.id
	end)
	local max = isnum(opts.max) and math.max(1, math.floor(opts.max)) or Agenda.MAX_ITEMS
	while #out > max do
		out[#out] = nil
	end
	return out
end

-- Regroupe la liste de `build` : « En cours », « Bientôt » (début dans moins de SOON_DAYS jours), « Plus tard ». Les groupes vides sont omis.
function Agenda.groups(list)
	local g = {
		{ id = "now", title = "▶ En cours", items = {} },
		{ id = "soon", title = "⏳ Bientôt", items = {} },
		{ id = "later", title = "📆 Plus tard", items = {} },
	}
	for _, e in ipairs(type(list) == "table" and list or {}) do
		if e.active then
			g[1].items[#g[1].items + 1] = e
		elseif isnum(e.secondsTo) and e.secondsTo <= Agenda.SOON_DAYS * DAY then
			g[2].items[#g[2].items + 1] = e
		else
			g[3].items[#g[3].items + 1] = e
		end
	end
	local out = {}
	for _, grp in ipairs(g) do
		if #grp.items > 0 then
			out[#out + 1] = grp
		end
	end
	return out
end

-- Ligne de statut d'une entrée : « encore 2 j 4 h » (en cours), « dans 3 h 12 min » (à venir), ou « en permanence » (en cours sans fin).
function Agenda.status(e)
	if type(e) ~= "table" then
		return ""
	end
	if e.active then
		return e.secondsLeft and ("encore " .. Agenda.countdown(e.secondsLeft)) or "en permanence"
	end
	return "dans " .. Agenda.countdown(e.secondsTo)
end

---------------------------------------------------------------- Refonte v3 : calendrier TRÈS VISUEL (7 cases, jour courant, icône + nombre court, jauge de série)
-- Le calendrier reste celui de 30 jours (Config.CALENDAR, décidé par le serveur) ; l'écran n'en montre qu'UNE semaine à la fois (7 cases), celle du jour
-- courant par défaut. Aucun paragraphe : chaque case = icône de la récompense principale + nombre court (« x2 », « 8 min »).
Agenda.WEEK = 7

-- Récompense principale d'un jour : genre (draw, egg, cosm, title, plumes, tokens, scrolls, coins) et texte court. nil si le jour n'existe pas.
function Agenda.calMain(Config, day)
	local C = type(Config) == "table" and Config.CALENDAR
	local r = C and C.rewards and C.rewards[day]
	if type(r) ~= "table" then
		return nil
	end
	if r.draw then
		return { kind = "draw", short = "x1" }
	elseif r.egg then
		return { kind = "egg", short = "x1", tier = r.egg }
	elseif r.cosm then
		return { kind = "cosm", short = "x1" }
	elseif r.title then
		return { kind = "title", short = "x1" }
	elseif r.plumes then
		return { kind = "plumes", short = "x" .. r.plumes }
	elseif r.tokens then
		return { kind = "tokens", short = "x" .. r.tokens }
	elseif r.scrolls then
		return { kind = "scrolls", short = "x" .. r.scrolls }
	end
	return { kind = "coins", short = tostring(r.c or 0) .. " min" }
end

-- Semaine affichée. cal = vue serveur (Calendar.view : states, idx, streak, claimed) ; week = numéro voulu (nil : celle du jour courant).
-- Retourne { week, weeks, idx, total, streak, claimed, streakFrac, days = { { d, st, today, legendary, milestone, kind, short } } } ou nil.
function Agenda.week(Config, cal, week)
	local C = type(Config) == "table" and Config.CALENDAR
	if not C or type(cal) ~= "table" or type(cal.states) ~= "string" then
		return nil
	end
	local total = C.days
	local weeks = math.ceil(total / Agenda.WEEK)
	local idx = (isnum(cal.idx) and cal.idx >= 1) and math.min(total, math.floor(cal.idx)) or 1
	local w = (isnum(week) and week >= 1) and math.min(weeks, math.floor(week)) or math.ceil(idx / Agenda.WEEK)
	local ms = {}
	for _, m in ipairs(C.milestones or {}) do
		ms[m] = true
	end
	local days = {}
	local from = (w - 1) * Agenda.WEEK + 1
	for d = from, math.min(total, from + Agenda.WEEK - 1) do
		local main = Agenda.calMain(Config, d) or { kind = "coins", short = "" }
		local st = string.sub(cal.states, d, d)
		days[#days + 1] = { d = d, st = st ~= "" and st or "f", today = st == "t" or (d == idx and st ~= "c" and st ~= "m"), legendary = d == C.legendaryDay, milestone = ms[d] == true, kind = main.kind, short = main.short, tier = main.tier }
	end
	local streak = isnum(cal.streak) and math.max(0, math.floor(cal.streak)) or 0
	return {
		week = w, weeks = weeks, idx = idx, total = total, streak = streak, claimed = isnum(cal.claimed) and cal.claimed or 0,
		streakFrac = math.min(1, streak / Agenda.WEEK), days = days,
	}
end

-- Missions du jour (refonte v3) : 3 au plus, titre <= 24 caractères, jauge (0..1). quests = state.quests ; textFn(q) = texte complet (Config.questText) ; fmt = format des nombres.
Agenda.MISSIONS_MAX, Agenda.MISSION_TITLE = 3, 24
-- Titres courts (<= 24 caractères, ~4 mots) par type de mission ; {n} = objectif. Type inconnu : texte complet coupé à 24 caractères.
Agenda.SHORT = {
	steal = "Chiper {n} œufs", hatch = "Éclore {n} œufs", earn = "Gagner {n} pièces", train = "Courir {n} s", pvp = "Chiper {n} œufs (PvP)",
	discover = "Découvrir {n} espèces", sell = "Vendre {n} pet(s)", castle = "Finir le Château", rare = "Éclore {n} Épique+",
	secret = "Fouiller {n} secret(s)", pve = "Gagner {n} combats", duel = "Jouer {n} duel(s)", npcTrade = "{n} échange(s) PNJ",
	typeWin = "{n} victoires (type)", odds = "Pet 1 sur 1 000+",
}
function Agenda.shortQuest(q, fmt)
	if type(q) ~= "table" then
		return ""
	end
	local tpl = Agenda.SHORT[q.t]
	if type(tpl) ~= "string" then
		return nil
	end
	local n = isnum(q.goal) and q.goal or 0
	local txt = type(fmt) == "function" and fmt(n) or tostring(math.floor(n))
	return (string.gsub(tpl, "{n}", txt))
end
function Agenda.missions(quests, textFn, fmt)
	local out = {}
	for i, q in ipairs(type(quests) == "table" and quests or {}) do
		if #out >= Agenda.MISSIONS_MAX then
			break
		end
		if type(q) == "table" then
			local goal = isnum(q.goal) and q.goal > 0 and q.goal or 1
			local prog = isnum(q.prog) and math.max(0, q.prog) or 0
			local full = type(textFn) == "function" and textFn(q) or tostring(q.t or "")
			local title = Agenda.shortQuest(q, fmt) or full
			local n = 0
			for _ in string.gmatch(title, "[\1-\127\194-\244][\128-\191]*") do
				n = n + 1
			end
			if n > Agenda.MISSION_TITLE then
				local chars = {}
				for ch in string.gmatch(title, "[\1-\127\194-\244][\128-\191]*") do
					if #chars < Agenda.MISSION_TITLE - 1 then
						chars[#chars + 1] = ch
					end
				end
				title = (string.gsub(table.concat(chars), "%s+$", "")) .. "…"
			end
			out[#out + 1] = { index = i, title = title, full = full, prog = math.min(prog, goal), goal = goal, frac = math.min(1, prog / goal), done = prog >= goal, claimed = q.claimed == true }
		end
	end
	return out
end

return Agenda
