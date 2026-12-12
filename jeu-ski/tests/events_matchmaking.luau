-- Tests EventSchedule (calendrier UTC, annonces, compte à rebours, départ tardif, conflits) et Matchmaker.
local H = require("./lib/harness")
local ES = require("../src/ServerScriptService/Events/EventSchedule")
local Matchmaker = require("../src/ServerScriptService/SnowBattle/Matchmaker")
local Competitions = require("../src/ReplicatedStorage/Config/Competitions")
local Events = require("../src/ReplicatedStorage/Config/Events")

local RT = Competitions.EventRuntime
local MM = Competitions.Matchmaking
local DAY = 86400
local MONDAY = 1796601600 -- lundi 2026-12-07 00:00 UTC

local function def(entry)
	local d, err = ES.normalize(entry, RT)
	assert(d, err)
	return d
end

local flash = {
	id = "flash",
	activity = { type = "race", trackId = "test_slope", mode = "classic" },
	recurrence = { type = "interval", everyMinutes = 30, offsetMinutes = 0 },
	durationMinutes = 5,
}

H.test("config existante (Rotation) acceptée par normalize", function()
	for _, entry in Events.Rotation do
		local d, err = ES.normalize(entry, RT)
		H.ok(d, tostring(err))
		H.eq(d.recurrence.type, "interval")
	end
end)

H.test("normalize : refuse les définitions invalides avec un message", function()
	local function bad(entry)
		local d, err = ES.normalize(entry, RT)
		H.eq(d, nil)
		H.ok(type(err) == "string" and #err > 0)
	end
	bad(nil)
	bad({})
	bad({ id = "x" })
	bad({ id = "x", recurrence = { type = "interval", everyMinutes = 30 }, durationMinutes = 0 })
	bad({ id = "x", recurrence = { type = "interval", everyMinutes = 0 }, durationMinutes = 5 })
	bad({ id = "x", recurrence = { type = "interval", everyMinutes = 10 }, durationMinutes = 20 })
	bad({ id = "x", recurrence = { type = "daily", at = { "25:00" } }, durationMinutes = 5 })
	bad({ id = "x", recurrence = { type = "daily", at = {} }, durationMinutes = 5 })
	bad({ id = "x", recurrence = { type = "weekly", days = { 8 }, at = { "10:00" } }, durationMinutes = 5 })
	bad({ id = "x", recurrence = { type = "weekly", days = {}, at = { "10:00" } }, durationMinutes = 5 })
	bad({ id = "x", recurrence = { type = "lune" }, durationMinutes = 5 })
	bad({ id = "x", recurrence = { type = "once", at = 0 / 0 }, durationMinutes = 5 })
	bad({
		id = "x",
		recurrence = { type = "interval", everyMinutes = 30 },
		durationMinutes = 5,
		announceMinutes = { -1 },
	})
end)

H.test("jour de la semaine UTC : lundi = 1", function()
	H.eq(ES.weekday(0), 4, "1970-01-01 = jeudi")
	H.eq(ES.weekday(math.floor(MONDAY / DAY)), 1)
	H.eq(ES.weekday(math.floor(MONDAY / DAY) + 6), 7)
end)

H.test("récurrences : intervalle, quotidien, hebdomadaire, unique, fenêtre de validité", function()
	local d = def(flash)
	local list = ES.startsBetween(d, MONDAY, MONDAY + 3600)
	H.eq(#list, 2)
	H.eq(list[1], MONDAY)
	H.eq(list[2], MONDAY + 1800)
	H.eq(#ES.startsBetween(d, MONDAY + 1, MONDAY + 1800), 0, "borne haute exclue, début exclu avant from")
	local off = def({
		id = "o",
		recurrence = { type = "interval", everyMinutes = 45, offsetMinutes = 15 },
		durationMinutes = 6,
	})
	H.eq(ES.startsBetween(off, MONDAY, MONDAY + 3600)[1], MONDAY + 900)
	local daily = def({ id = "d", recurrence = { type = "daily", at = { "20:30", "18:00" } }, durationMinutes = 20 })
	local dl = ES.startsBetween(daily, MONDAY, MONDAY + 2 * DAY)
	H.eq(#dl, 4)
	H.eq(dl[1], MONDAY + 18 * 3600)
	H.eq(dl[2], MONDAY + 20.5 * 3600)
	local weekly = def({ id = "w", recurrence = { type = "weekly", days = { 1, 3 }, at = { "18:00" } }, durationMinutes = 20 })
	local wl = ES.startsBetween(weekly, MONDAY, MONDAY + 7 * DAY)
	H.eq(#wl, 2)
	H.eq(wl[1], MONDAY + 18 * 3600)
	H.eq(wl[2], MONDAY + 2 * DAY + 18 * 3600)
	local once = def({ id = "u", recurrence = { type = "once", at = MONDAY + 500 }, durationMinutes = 5 })
	H.eq(#ES.startsBetween(once, MONDAY, MONDAY + DAY), 1)
	H.eq(#ES.startsBetween(once, MONDAY + 501, MONDAY + DAY), 0)
	local bounded = def({
		id = "b",
		recurrence = { type = "daily", at = { "12:00" } },
		durationMinutes = 5,
		validFrom = MONDAY + DAY,
		validUntil = MONDAY + 3 * DAY,
	})
	H.eq(#ES.startsBetween(bounded, MONDAY, MONDAY + 10 * DAY), 2)
	local disabled = def({ id = "z", enabled = false, recurrence = { type = "daily", at = { "12:00" } }, durationMinutes = 5 })
	H.eq(#ES.startsBetween(disabled, MONDAY, MONDAY + 10 * DAY), 0)
end)

H.test("occurrence en cours, suivante et calendrier à venir", function()
	local d = def(flash)
	local cur = ES.current(d, MONDAY + 1800 + 120)
	H.eq(cur.startAt, MONDAY + 1800)
	H.eq(cur.endAt, MONDAY + 1800 + 300)
	H.eq(ES.current(d, MONDAY + 1800 + 300), nil, "fin exclue")
	H.eq(ES.current(d, MONDAY + 1799), nil)
	H.eq(ES.nextStart(d, MONDAY + 10).startAt, MONDAY + 1800)
	H.eq(ES.nextStart(d, MONDAY).startAt, MONDAY + 1800, "strictement après")
	local up = ES.upcoming({
		d,
		def({
			id = "o",
			recurrence = { type = "interval", everyMinutes = 45, offsetMinutes = 15 },
			durationMinutes = 6,
		}),
	}, MONDAY + 100, 7200, 5)
	H.eq(#up, 5)
	for i = 2, #up do
		H.ok(up[i - 1].startAt <= up[i].startAt, "trié")
	end
	H.ok(ES.nextStart(def({ id = "x", recurrence = { type = "once", at = MONDAY }, durationMinutes = 5 }), MONDAY + 5) == nil)
end)

local function runTicks(sch, from, to, step)
	local all = {}
	for t = from, to, step do
		for _, a in sch:tick(t) do
			table.insert(all, a)
		end
	end
	return all
end

local function ofType(list, kind)
	local out = {}
	for _, a in list do
		if a.type == kind then
			table.insert(out, a)
		end
	end
	return out
end

H.test("déclencheur : annonces 10/5/1 min, compte à rebours 10..1, départ, fin — une fois chacun", function()
	local start = MONDAY + 1800
	local sch = ES.newScheduler({ def(flash) }, RT)
	local actions = runTicks(sch, start - 900, start + 400, 1)
	local ann = ofType(actions, "announce")
	H.eq(#ann, 3)
	H.eq(ann[1].minutes, 10)
	H.eq(ann[2].minutes, 5)
	H.eq(ann[3].minutes, 1)
	local cd = ofType(actions, "countdown")
	H.eq(#cd, RT.CountdownFromSeconds)
	H.eq(cd[1].seconds, 10)
	H.eq(cd[#cd].seconds, 1)
	local starts = ofType(actions, "start")
	H.eq(#starts, 1)
	H.eq(starts[1].startAt, start)
	H.ok(not starts[1].late)
	H.eq(#ofType(actions, "end"), 1)
	H.eq(#ofType(actions, "skipped"), 0)
	-- les occurrences suivantes se déclenchent aussi (toutes les 30 min)
	local more = runTicks(sch, start + 401, start + 3700, 1)
	H.eq(#ofType(more, "start"), 2, "occurrences à +30 et +60 min")
	H.eq(#ofType(more, "end"), 1, "la 2e occurrence finit après la fenêtre")
end)

H.test("déclencheur : pas de doublon avec des ticks espacés et des retards", function()
	local start = MONDAY + 1800
	local sch = ES.newScheduler({ def(flash) }, RT)
	local actions = runTicks(sch, start - 1000, start + 400, 7)
	H.eq(#ofType(actions, "start"), 1)
	H.eq(#ofType(actions, "end"), 1)
	H.ok(#ofType(actions, "announce") <= 3)
	local seen = {}
	for _, a in ofType(actions, "countdown") do
		H.ok(not seen[a.seconds], "décompte unique : " .. a.seconds)
		seen[a.seconds] = true
	end
end)

H.test("déclencheur : démarrage du serveur en retard sur les annonces, une seule annonce utile", function()
	local start = MONDAY + 1800
	local sch = ES.newScheduler({ def(flash) }, RT)
	local actions = runTicks(sch, start - 200, start + 5, 5)
	local ann = ofType(actions, "announce")
	H.eq(#ann, 2, "5 min (rattrapage) puis 1 min")
	H.eq(ann[1].minutes, 5)
	H.eq(ann[2].minutes, 1)
end)

H.test("déclencheur : serveur lancé en cours d'événement (départ tardif) ou trop tard", function()
	local start = MONDAY + 1800
	local sch = ES.newScheduler({ def(flash) }, RT)
	local a = sch:tick(start + 100) -- reste 200 s ≥ 120 : on suit l'événement
	H.eq(#ofType(a, "start"), 1)
	H.ok(ofType(a, "start")[1].late)
	H.eq(#ofType(sch:tick(start + 100.5), "start"), 0, "idempotent")
	local sch2 = ES.newScheduler({ def(flash) }, RT)
	local b = sch2:tick(start + 250) -- reste 50 s < 120 : ignoré
	H.eq(#ofType(b, "start"), 0)
	H.eq(ofType(b, "skipped")[1].reason, "too_late")
	local sch3 = ES.newScheduler({ def(flash) }, RT)
	local c = sch3:tick(start + RT.LateStartGraceSeconds - 1)
	H.ok(not ofType(c, "start")[1].late, "dans la tolérance : départ normal")
end)

H.test("déclencheur : deux événements du même groupe ne se chevauchent pas", function()
	local start = MONDAY + 1800
	local a = def({ id = "A", group = "race", recurrence = { type = "interval", everyMinutes = 30 }, durationMinutes = 10 })
	local b = def({
		id = "B",
		group = "race",
		recurrence = { type = "interval", everyMinutes = 30, offsetMinutes = 5 },
		durationMinutes = 10,
	})
	local c = def({
		id = "C",
		recurrence = { type = "interval", everyMinutes = 30, offsetMinutes = 5 },
		durationMinutes = 10,
	})
	local sch = ES.newScheduler({ a, b, c }, RT)
	local actions = runTicks(sch, start - 5, start + 20 * 60, 1)
	local started = {}
	for _, x in ofType(actions, "start") do
		started[x.id] = (started[x.id] or 0) + 1
	end
	H.eq(started.A, 1)
	H.eq(started.B, nil, "B écarté pendant A")
	H.eq(started.C, 1, "sans groupe : autorisé")
	H.eq(ofType(actions, "skipped")[1].reason, "conflict")
end)

H.test("le calendrier est identique sur deux serveurs (même horloge, même config)", function()
	local d1, d2 = def(flash), def(flash)
	local s1, s2 = ES.newScheduler({ d1 }, RT), ES.newScheduler({ d2 }, RT)
	local a1 = runTicks(s1, MONDAY, MONDAY + 7200, 1)
	local a2 = runTicks(s2, MONDAY + 0, MONDAY + 7200, 1)
	H.eq(#a1, #a2)
	for i = 1, #a1 do
		H.eq(a1[i].type, a2[i].type)
		H.eq(a1[i].startAt, a2[i].startAt)
	end
end)

----------------------------------------------------------------------------------------------------
-- Matchmaker
----------------------------------------------------------------------------------------------------

local function q(key, level, at)
	return { key = key, level = level, queuedAt = at or 0 }
end

H.test("matchmaking désactivé : file simple par ancienneté", function()
	local cfg = table.clone(MM)
	cfg.Enabled = false
	local queue = { q("c", 40, 3), q("a", 1, 1), q("b", 20, 2), q("d", 99, 4) }
	local groups = Matchmaker.form(queue, 10, cfg, 3, 3)
	H.eq(#groups, 1)
	H.eq(table.concat(groups[1], ","), "a,b,c")
	H.eq(#Matchmaker.form({ q("a", 1), q("b", 1) }, 10, cfg, 3, 8), 0, "minimum non atteint")
end)

H.test("matchmaking par niveau : écart accepté, fenêtre qui s'élargit avec l'attente", function()
	local cfg = table.clone(MM)
	cfg.Enabled = true
	local low = { q("l1", 1), q("l2", 3), q("l3", 5), q("h1", 50), q("h2", 52), q("h3", 55) }
	local groups = Matchmaker.form(low, 0, cfg, 3, 8)
	H.eq(#groups, 2)
	for _, g in groups do
		local lv = {}
		for _, k in g do
			lv[string.sub(k, 1, 1)] = true
		end
		H.eq(next(lv) ~= nil and (lv.l == nil or lv.h == nil), true, "niveaux séparés")
	end
	-- un joueur de niveau intermédiaire seul n'est pas apparié dans la fenêtre initiale
	H.eq(#Matchmaker.form({ q("a", 1), q("b", 30), q("c", 60) }, 0, cfg, 3, 8), 0)
	-- après MaxWaitSeconds : tout niveau accepté
	H.eq(#Matchmaker.form({ q("a", 1), q("b", 30), q("c", 60) }, cfg.MaxWaitSeconds + 1, cfg, 3, 8), 1)
	H.ok(Matchmaker.window(0, cfg) == cfg.LevelWindow)
	H.ok(Matchmaker.window(cfg.WindowGrowthPerSeconds * 2, cfg) == cfg.LevelWindow + 2 * cfg.WindowGrowthAmount)
	H.ok(Matchmaker.window(cfg.MaxWaitSeconds, cfg) == math.huge)
end)

H.test("matchmaking : taille maximale respectée, restants conservés, aucune clé en double", function()
	local cfg = table.clone(MM)
	cfg.Enabled = true
	local queue = {}
	for i = 1, 20 do
		table.insert(queue, q("p" .. i, 10 + (i % 3), i))
	end
	local groups = Matchmaker.form(queue, 0, cfg, 4, 8)
	local seen, total = {}, 0
	for _, g in groups do
		H.ok(#g >= 4 and #g <= 8, "taille " .. #g)
		for _, k in g do
			H.ok(not seen[k], "doublon " .. k)
			seen[k] = true
			total += 1
		end
	end
	H.ok(total >= 16)
	H.eq(#Matchmaker.form({}, 0, cfg, 3, 8), 0)
end)

H.test("répartition en équipes : tailles à ±1 et niveaux équilibrés", function()
	local players = {}
	for i = 1, 11 do
		table.insert(players, { key = "p" .. i, level = i * i })
	end
	local map = Matchmaker.balanceTeams(players, 2)
	local n, sum = { 0, 0 }, { 0, 0 }
	for _, p in players do
		local t = map[p.key]
		H.ok(t == 1 or t == 2)
		n[t] += 1
		sum[t] += p.level
	end
	H.ok(math.abs(n[1] - n[2]) <= 1)
	local total = sum[1] + sum[2]
	H.ok(math.abs(sum[1] - sum[2]) < total * 0.2, "écart de niveau : " .. sum[1] .. " vs " .. sum[2])
	-- déterminisme
	local again = Matchmaker.balanceTeams(players, 2)
	for k, t in map do
		H.eq(again[k], t)
	end
	local three = Matchmaker.balanceTeams(players, 3)
	local c = { 0, 0, 0 }
	for _, t in three do
		c[t] += 1
	end
	H.ok(math.max(c[1], c[2], c[3]) - math.min(c[1], c[2], c[3]) <= 1)
end)

H.finish("events_matchmaking")
