-- Tests des concours de freestyle (cœur + contrôleur avec fausse FreestyleApi), calendrier RequestEvents, arènes réelles.
local H = require("./lib/harness")
local B = require("./lib/battle_fixture")
local Core = require("../src/ServerScriptService/Competitions/FreestyleContestCore")
local Controller = require("../src/ServerScriptService/Competitions/FreestyleController")
local Jury = require("../src/ServerScriptService/Competitions/Jury")
local Records = require("../src/ServerScriptService/Competitions/Records")
local Boards = require("../src/ServerScriptService/Competitions/GlobalBoards")
local ES = require("../src/ServerScriptService/Events/EventSchedule")
local Competitions = require("../src/ReplicatedStorage/Config/Competitions")
local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")
local Arenas = require("../src/ReplicatedStorage/Config/Arenas")
local Economy = require("../src/ReplicatedStorage/Config/Economy")
local FreestyleZones = require("../src/ReplicatedStorage/Config/FreestyleZones")
local LocaleUI = require("../src/ReplicatedStorage/Config/LocaleUI")
local fs = require("@lune/fs")

local cfg = Competitions.Freestyle

local function world(opts)
	opts = opts or {}
	local c = table.clone(cfg)
	c.Zones = if opts.noZone then {} else { { id = "snowpark", spawns = { { X = 0, Y = 5, Z = 0 }, { X = 10, Y = 5, Z = 0 } } } }
	local w = { books = {}, t = 5000000, sent = {}, reports = {}, teleports = {}, handlers = {}, ended = {}, summaries = opts.summaries or {} }
	w.live = {}
	w.api = {
		getLive = function(player)
			return w.live[player.key]
		end,
		setContestHandler = function(player, fn)
			w.handlers[player.key] = fn
		end,
		endSession = function(player)
			table.insert(w.ended, player.key)
			local s = w.summaries[player.key]
			if s and w.handlers[player.key] then
				w.handlers[player.key](s(), nil)
			end
		end,
	}
	local store = {}
	w.boards = Boards.new({
		cacheSeconds = 0,
		adapter = {
			update = function(board, key, fn)
				store[board] = store[board] or {}
				local new = fn(store[board][key])
				if new ~= nil then
					store[board][key] = new
				end
				return true
			end,
			top = function(board, asc, n)
				local rows = {}
				for k, v in store[board] or {} do
					table.insert(rows, { key = k, value = v })
				end
				table.sort(rows, function(a, b)
					return if asc then a.value < b.value else a.value > b.value
				end)
				while #rows > n do
					table.remove(rows)
				end
				return rows
			end,
		},
	})
	w.deps = {
		now = function()
			return w.t
		end,
		cfg = c,
		bridgeCfg = Competitions.Bridge,
		minRunSeconds = Economy.AntiFarm.minRunSeconds,
		modules = { ContestCore = Core, Jury = Jury, Records = Records },
		books = {},
		recordsUpdate = function(key, fn)
			w.books[key] = w.books[key] or {}
			fn(w.books[key])
			return true
		end,
		api = w.api,
		boards = w.boards,
		send = function(key, remote, payload)
			table.insert(w.sent, { key = key, remote = remote, payload = payload })
		end,
		playerOf = function(key)
			return { key = key }
		end,
		teleport = function(key, pos)
			w.teleports[key] = pos
		end,
		progression = {
			reportPlan = function(player, plan, ctx)
				table.insert(w.reports, { key = player.key, plan = plan, ctx = ctx })
				return { ok = true }
			end,
		},
	}
	w.c = Controller.new(w.deps)
	function w.run(untilT, dt)
		while w.t < untilT do
			w.t += dt or 0.5
			w.c:tick(w.t)
		end
	end
	function w.last(key)
		for i = #w.sent, 1, -1 do
			if w.sent[i].key == key then
				return w.sent[i].payload
			end
		end
	end
	return w
end

local function summary(score, extra)
	local s = { score = score, factor = math.min(1, score / 8000), durationSec = cfg.RunSeconds, bestCombo = math.floor(score / 4), suspicious = 0, discipline = "snowboard" }
	for k, v in extra or {} do
		s[k] = v
	end
	return function()
		return s
	end
end

local function play(w, keys)
	for _, k in keys do
		H.ok(w.c:join(k))
		w.t += cfg.ActionCooldown + 0.01
	end
	w.run(w.t + cfg.LobbySeconds + 1)
	w.run(w.t + (cfg.RunSeconds + cfg.SummaryGraceSeconds + cfg.IntermissionSeconds + 2) * cfg.Rounds)
end

H.test("concours : classement par total des manches, rangs, récompenses via reportPlan (rang 1 = win, 2-3 = podium)", function()
	local w = world({
		summaries = {
			["1"] = summary(6000),
			["2"] = summary(9000),
			["3"] = summary(3000),
			["4"] = summary(500),
		},
	})
	play(w, { "1", "2", "3", "4" })
	H.eq(next(w.c.contests), nil, "concours nettoyé")
	H.eq(#w.reports, 4)
	local by = {}
	for _, r in w.reports do
		by[r.key] = r
	end
	H.eq(by["2"].plan.result, "win")
	H.eq(by["2"].plan.rank, 1)
	H.eq(by["1"].plan.result, "podium")
	H.eq(by["3"].plan.result, "podium")
	H.eq(by["4"].plan.result, "finish")
	H.eq(by["2"].plan.rewardKey, "freestyle")
	H.ok(by["2"].plan.txId == "freestyle:" .. w.reports[1].plan.txId:match("freestyle:(.-):") .. ":2")
	H.eq(by["2"].ctx.score, 9000 * cfg.Rounds, "total de 2 manches")
	H.eq(by["2"].ctx.discipline, "snowboard", "discipline mesurée par Glisse")
	H.eq(by["2"].ctx.trackId, "snowpark")
	H.ok(by["2"].ctx.durationSec >= Economy.AntiFarm.minRunSeconds)
	for _, k in { "1", "2", "3", "4" } do
		H.eq(w.handlers[k], nil, "handler de concours retiré")
	end
	local top = w.boards:topFreestyle("snowpark", "all", w.t)
	H.eq(top[1].key, "2")
	H.eq(top[1].value, 9000 * cfg.Rounds)
	H.ok(w.last("2").reward)
end)

H.test("FreestyleState « live » : score, combo et total serveur, 2 Hz maximum, seulement pendant une manche", function()
	local w = world({ summaries = { ["1"] = summary(6000), ["2"] = summary(5000) } })
	w.c:join("1")
	w.t += 2
	w.c:join("2")
	w.live["1"] = { score = 1200, combo = 350, tricksLanded = 4, startedAt = 0 }
	w.live["2"] = { score = 0, combo = 0, tricksLanded = 0, startedAt = 0 }
	-- avant le départ : aucun message live
	w.run(w.t + cfg.LobbySeconds - 3, 0.1)
	for _, s in w.sent do
		H.ok(s.payload.phase ~= "live", "pas de live en lobby")
	end
	w.run(w.t + 6, 0.1) -- départ puis quelques secondes de manche
	local lives = {}
	for _, s in w.sent do
		if s.key == "1" and s.payload.phase == "live" then
			table.insert(lives, s.payload)
		end
	end
	H.ok(#lives >= 2, "diffusion régulière")
	local p = lives[#lives]
	H.eq(p.score, 1200)
	H.eq(p.combo, 350)
	H.eq(p.tricksLanded, 4)
	H.eq(p.total, 1200)
	H.eq(p.round, 1)
	H.ok(p.runEndsAt and p.contestId)
	-- fréquence : 6 s de simulation à 0,1 s => au plus ~2 messages/s
	H.ok(#lives <= 2 * 7, "au plus 2 Hz : " .. #lives)
	-- manche 2 : total = score encaissé de la manche 1 + score courant
	w.run(w.t + cfg.RunSeconds + cfg.SummaryGraceSeconds + cfg.IntermissionSeconds + 5, 0.5)
	w.live["1"] = { score = 300, combo = 0, tricksLanded = 1, startedAt = 0 }
	w.run(w.t + 2, 0.5)
	local last
	for i = #w.sent, 1, -1 do
		local s = w.sent[i]
		if s.key == "1" and s.payload.phase == "live" then
			last = s.payload
			break
		end
	end
	H.eq(last.round, 2)
	H.eq(last.total, 6000 + 300, "score de la manche 1 encaissé + score courant")
end)

H.test("peloton trop petit (duel, complices) : traité comme solo, qualité plafonnée, aucun rang", function()
	local w = world({ summaries = { ["1"] = summary(20000, { factor = 1 }), ["2"] = summary(10) } })
	play(w, { "1", "2" })
	H.eq(#w.reports, 2)
	for _, r in w.reports do
		H.eq(r.plan.rank, nil)
		H.eq(r.plan.result, "finish")
		H.ok(r.plan.quality <= cfg.SoloQualityCap)
		H.ok(r.plan.solo)
	end
end)

H.test("anti-triche : figures suspectes cumulées = disqualifié ; manche sans résumé = 0 ; score hors bornes refusé", function()
	local w = world({
		summaries = {
			["1"] = summary(6000),
			["2"] = summary(15000, { suspicious = 2 }), -- 2 par manche × 2 manches = 4 > MaxSuspicious
			["3"] = summary(3000),
			["4"] = summary(cfg.MaxRunScore + 1), -- invalide
			-- "5" ne répond jamais (aucun résumé)
		},
	})
	play(w, { "1", "2", "3", "4", "5" })
	local by = {}
	for _, r in w.reports do
		by[r.key] = r
	end
	H.eq(by["2"], nil, "disqualifié : aucune récompense")
	H.eq(by["4"], nil, "score invalide : 0 point, aucune récompense")
	H.eq(by["5"], nil, "sans résumé : aucune récompense")
	H.ok(by["1"] and by["3"])
	H.eq(w.last("2").status, "dq")
	H.eq(w.last("5").total, 0)
	-- le tricheur n'entre pas au classement global
	local top = w.boards:topFreestyle("snowpark", "all", w.t)
	for _, row in top do
		H.ok(row.key ~= "2" and row.key ~= "4")
	end
end)

H.test("une manche trop courte ne rapporte rien (minRunSeconds) ; départ en cours de concours = incomplet", function()
	local w = world({ summaries = { ["1"] = summary(6000, { durationSec = 5 }), ["2"] = summary(5000), ["3"] = summary(4000) } })
	play(w, { "1", "2", "3" })
	local keys = {}
	for _, r in w.reports do
		keys[r.key] = true
	end
	H.ok(not keys["1"], "durée insuffisante")
	H.ok(keys["2"] and keys["3"])
	local w2 = world({ summaries = { ["1"] = summary(6000), ["2"] = summary(5000), ["3"] = summary(4000) } })
	for _, k in { "1", "2", "3" } do
		w2.c:join(k)
		w2.t += 2
	end
	w2.run(w2.t + cfg.LobbySeconds + 1)
	w2.c:leave("3")
	w2.run(w2.t + (cfg.RunSeconds + cfg.SummaryGraceSeconds + cfg.IntermissionSeconds + 2) * cfg.Rounds)
	local got = {}
	for _, r in w2.reports do
		got[r.key] = true
	end
	H.ok(not got["3"], "parti : pas de récompense")
end)

H.test("validations : zone absente, cooldown, déjà inscrit, plafond de concours, pas de finalisation rejouée", function()
	local E = Controller.Errors
	local w0 = world({ noZone = true })
	local ok, err = w0.c:join("1")
	H.ok(not ok)
	H.eq(err, E.NoZone)
	local w = world({ summaries = { ["1"] = summary(6000), ["2"] = summary(5000), ["3"] = summary(4000) } })
	H.ok(w.c:join("1"))
	ok, err = w.c:join("1")
	H.eq(err, E.Cooldown)
	w.t += 2
	ok, err = w.c:join("1")
	H.eq(err, E.Busy)
	H.ok(not w.c:join(5))
	-- lobby unique rempli : au plus MaxPlayers
	for i = 2, cfg.MaxPlayers + 2 do
		w.t += 2
		w.c:join(tostring(i))
	end
	H.ok(#w.c.contests[w.c.openLobby].core.order <= cfg.MaxPlayers)
	-- finalisation non ré-entrante
	local w2 = world({ summaries = { ["1"] = summary(6000), ["2"] = summary(5000), ["3"] = summary(4000) } })
	local calls = 0
	w2.deps.progression = {
		reportPlan = function(player, plan, ctx)
			calls += 1
			table.insert(w2.reports, { key = player.key, plan = plan, ctx = ctx })
			w2.c:tick(w2.t + 0.1)
			return { ok = true }
		end,
	}
	w2.c = Controller.new(w2.deps)
	play(w2, { "1", "2", "3" })
	H.eq(calls, 3)
end)

H.test("cœur : même session comptée une seule fois, lobby : retrait sans trace, démarrage minimum", function()
	local core = Core.new(cfg, "t")
	H.ok(core:addPlayer("a", 0))
	local ok, err = core:start(1)
	H.ok(not ok)
	H.eq(err, "not_enough_players")
	H.ok(core:addPlayer("b", 0))
	H.ok(not core:addPlayer("b", 0))
	core:removePlayer("b")
	H.eq(#core.order, 1)
	core:addPlayer("b", 0)
	H.ok(core:start(1))
	H.ok(core:recordRun("a", { score = 100, factor = 0.1, durationSec = 90, suspicious = 0, startedAtServer = 2 }))
	H.ok(not core:recordRun("a", { score = 100, factor = 1, durationSec = 90, startedAtServer = 2 }), "doublon refusé")
	H.eq(core.players["a"].runs[1].score, 100)
	H.ok(not core:recordRun("ghost", { score = 1 }))
	H.eq(core:results(), nil, "pas de résultats avant la fin")
end)

H.test("RequestEvents : lecture seule, limitée, sans argument ; calendrier à 7 jours borné à 20 entrées et trié", function()
	local d = Defs.Definitions.RequestEvents
	H.eq(d.kind, "Function")
	H.eq(d.direction, "c2s")
	H.eq(#d.args, 0)
	H.ok(d.rate.max <= 6 and d.rate.per >= 30)
	local RT = Competitions.EventRuntime
	local defs = {}
	for i = 1, 8 do
		local def = assert(ES.normalize({ id = "e" .. i, recurrence = { type = "interval", everyMinutes = 10 + i, offsetMinutes = i }, durationMinutes = 5 }, RT))
		table.insert(defs, def)
	end
	local up = ES.upcoming(defs, 1796601600, 7 * 86400, 20)
	H.eq(#up, 20)
	for i = 2, #up do
		H.ok(up[i - 1].startAt <= up[i].startAt)
	end
	for _, e in up do
		H.ok(e.startAt <= 1796601600 + 7 * 86400)
	end
end)

H.test("arènes de Montagne : format attendu par BattleCore, modes valides, spawns suffisants, capture de fort et colline jouables", function()
	H.ok(#Arenas >= 1)
	for _, a in Arenas do
		H.ok(type(a.id) == "string" and #a.modes > 0 and #a.spawns >= 1)
		for _, m in a.modes do
			H.ok(Competitions.Battle.ModeRules[m], "mode inconnu " .. m)
		end
		for _, z in a.zones or {} do
			H.ok(z.pos and z.pos.X and z.pos.Z, "zone " .. tostring(z.id))
		end
		H.ok(#a.teamSpawns[1] >= 3 and #a.teamSpawns[2] >= 3)
	end
	-- match koth sur la colline réelle : un joueur seul dans la zone marque
	local arena = Arenas[1]
	local hill
	for _, z in arena.zones do
		if z.captureSeconds == 0 then
			hill = z
		end
	end
	H.ok(hill, "colline à contrôle instantané")
	local players = {
		{ key = "a", pos = { X = hill.pos.X, Y = hill.pos.Y, Z = hill.pos.Z } },
		{ key = "b", pos = { X = hill.pos.X + 500, Y = hill.pos.Y, Z = hill.pos.Z } },
		{ key = "c", pos = { X = hill.pos.X - 500, Y = hill.pos.Y, Z = hill.pos.Z } },
	}
	local m, _, t = B.running("koth", players, { arena = arena })
	B.run(m, t, t + 10, 0.25)
	H.ok(m.scores.a > 5, "points de colline : " .. tostring(m.scores.a))
end)

H.test("handler posé au départ (pas au lobby) ; sessions antérieures vidées et ignorées avant chaque manche", function()
	local calls = {}
	local w = world({
		summaries = {
			["1"] = function()
				calls["1"] = (calls["1"] or 0) + 1
				return { score = calls["1"] * 100, factor = 0.5, durationSec = cfg.RunSeconds, bestCombo = 10, suspicious = 0 }
			end,
			["2"] = function()
				calls["2"] = (calls["2"] or 0) + 1
				return { score = calls["2"] * 100, factor = 0.5, durationSec = cfg.RunSeconds, bestCombo = 10, suspicious = 0 }
			end,
			["3"] = summary(50),
		},
	})
	for _, k in { "1", "2", "3" } do
		w.c:join(k)
		w.t += 2
		H.eq(w.handlers[k], nil, "lobby : Glisse verse normalement (aucun handler)")
	end
	w.run(w.t + cfg.LobbySeconds + 1)
	H.ok(w.handlers["1"], "handler posé au départ")
	-- le vidage de départ a appelé endSession (1 appel pour chaque joueur) sans que son résumé soit enregistré
	H.eq(calls["1"], 1, "vidage avant la 1re manche")
	local core
	for _, c in w.c.contests do
		core = c.core
	end
	H.eq(core.players["1"].runs[1], nil, "résumé du vidage ignoré")
	w.run(w.t + cfg.RunSeconds + cfg.SummaryGraceSeconds + 1)
	H.eq(core.players["1"].runs[1].score, 200, "la manche compte le résumé de la fin de manche (2e appel), pas celui du vidage")
	w.run(w.t + cfg.IntermissionSeconds + 1)
	H.eq(calls["1"], 3, "vidage avant la 2e manche")
end)

H.test("figures suspectes : seuls spin_rate et air_too_long comptent ; joueur déjà occupé refusé", function()
	local w = world({
		summaries = {
			["1"] = summary(6000, { rejected = { ballistic = 9 }, suspicious = 9 }),
			["2"] = summary(5000, { rejected = { spin_rate = 3 }, suspicious = 3 }),
			["3"] = summary(4000),
		},
	})
	play(w, { "1", "2", "3" })
	local by = {}
	for _, r in w.reports do
		by[r.key] = r
	end
	H.ok(by["1"], "rejets balistiques seuls : pas de disqualification")
	H.eq(by["2"], nil, "rotation impossible répétée : disqualifié")
	H.ok(by["3"])
	H.eq(by["1"].ctx.content, "snowpark", "clé de contenu commune avec Glisse (une seule échelle de dégressivité)")
	local w2 = world({ summaries = {} })
	w2.deps.isBusy = function()
		return true
	end
	w2.c = Controller.new(w2.deps)
	local ok, err = w2.c:join("1")
	H.ok(not ok)
	H.eq(err, "already_in_contest")
end)

-- Identifiants de pistes déclarés dans Config/Tracks (lus dans les fichiers : le registre utilise `script`, absent sous Lune).
local TRACK_DIR = if fs.isDir("src") then "src/ReplicatedStorage/Config/Tracks" else "jeu-ski/src/ReplicatedStorage/Config/Tracks"
local trackIds = {}
for _, name in fs.readDir(TRACK_DIR) do
	if name ~= "init.luau" then
		local id = string.match(fs.readFile(TRACK_DIR .. "/" .. name), '\n%s*id = "([%w_]+)"')
		if id then
			trackIds[id] = true
		end
	end
end

H.test("zones de freestyle (Montagne) : 8 emplacements valides, piste existante, jouables par le contrôleur", function()
	H.ok(#FreestyleZones >= 1)
	local ids = {}
	for _, z in FreestyleZones do
		H.ok(type(z.id) == "string" and z.id ~= "" and not ids[z.id], "id unique " .. tostring(z.id))
		ids[z.id] = true
		H.eq(#z.spawns, 8, z.id .. " : 8 emplacements")
		for i, p in z.spawns do
			H.ok(type(p.X) == "number" and type(p.Y) == "number" and type(p.Z) == "number", z.id .. " emplacement " .. i)
			H.ok(p.X == p.X and p.Y == p.Y and p.Z == p.Z and math.abs(p.X) < 1e5 and math.abs(p.Z) < 1e5)
		end
		H.ok(trackIds[z.trackId], z.id .. " : piste « " .. tostring(z.trackId) .. " » inexistante")
	end
	-- un concours complet sur la vraie zone : les 3 joueurs sont placés sur des emplacements distincts de la zone
	local w = world({ summaries = { ["1"] = summary(6000), ["2"] = summary(5000), ["3"] = summary(4000) } })
	w.deps.cfg.Zones = FreestyleZones
	w.c = Controller.new(w.deps)
	for _, k in { "1", "2", "3" } do
		w.c:join(k)
		w.t += 2
	end
	w.run(w.t + cfg.LobbySeconds + 1)
	local seen = {}
	for _, k in { "1", "2", "3" } do
		local pos = w.teleports[k]
		H.ok(pos, "placé " .. k)
		local key = pos.X .. ":" .. pos.Z
		H.ok(not seen[key], "emplacements distincts")
		seen[key] = true
	end
end)

H.test("licence du parc exigée à l'inscription ; occupé au placement = retiré sans téléportation", function()
	local w = world({ summaries = { ["1"] = summary(6000), ["2"] = summary(5000), ["3"] = summary(4000) } })
	local seenTrack
	w.deps.canEnter = function(key, trackId)
		seenTrack = trackId
		return key ~= "1"
	end
	w.deps.cfg.Zones = { { id = "le_park", trackId = "snowpark_lepark", spawns = { { X = 0, Y = 5, Z = 0 }, { X = 10, Y = 5, Z = 0 } } } }
	w.c = Controller.new(w.deps)
	local ok, err = w.c:join("1")
	H.ok(not ok)
	H.eq(err, "no_license")
	H.eq(seenTrack, "snowpark_lepark", "licence vérifiée sur la piste de la zone")
	H.eq(w.c.byPlayer["1"], nil)
	-- occupé APRÈS l'inscription (monté au télésiège pendant le lobby) : jamais arraché de son siège
	local busy = {}
	w.deps.isBusy = function(key)
		return busy[key] == true
	end
	w.deps.canEnter = nil
	w.c = Controller.new(w.deps)
	for _, k in { "1", "2", "3" } do
		w.t += 2
		H.ok(w.c:join(k))
	end
	busy["2"] = true
	w.run(w.t + cfg.LobbySeconds + 1)
	H.eq(w.teleports["2"], nil, "occupé : non téléporté")
	H.ok(w.teleports["1"] and w.teleports["3"])
	H.eq(w.c.byPlayer["2"], nil, "retiré du concours")
	-- jamais muet : motif dans l'état et message traduit
	local reason, note
	for _, m in w.sent do
		if m.key == "2" and m.remote == "Notify" then
			note = m.payload
		elseif m.key == "2" and m.payload.phase == "left" then
			reason = m.payload.reason
		end
	end
	H.eq(reason, Controller.Unplaceable)
	H.eq(note, "freestyle.left.busy")
	H.eq(#note > 0 and LocaleUI[note] ~= nil and LocaleUI[note].de ~= nil, true, "texte traduit")
	-- isBlocked distingue « occupé » (inscription refusée) de « non plaçable » : une remontée ne coûte plus sa place
	w.deps.isBlocked = function()
		return false
	end
	w.t += 200
	w.c = Controller.new(w.deps)
	w.teleports, busy["2"] = {}, false
	for _, k in { "1", "2", "3" } do
		w.t += 2
		H.ok(w.c:join(k))
	end
	busy["2"] = true
	w.run(w.t + cfg.LobbySeconds + 1)
	H.ok(w.teleports["2"], "sur une remontée : placé")
	H.ok(w.c.byPlayer["2"], "toujours inscrit")
end)

H.test("manche : sessions cumulées, score et qualité bornés, durées additionnées, suspects cumulés, hors manche refusé", function()
	local core = Core.new(cfg, "t")
	core:addPlayer("a", 0)
	core:addPlayer("b", 0)
	core:start(1000)
	local function s(score, at, extra)
		local t = { score = score, factor = score / 8000, durationSec = 18, bestCombo = score / 2, tricksLanded = 3, suspicious = 0, rejected = {}, startedAtServer = at, discipline = "ski" }
		for k, v in extra or {} do
			t[k] = v
		end
		return t
	end
	H.ok(core:recordRun("a", s(2000, 1001)))
	H.ok(core:recordRun("a", s(3000, 1030, { rejected = { spin_rate = 1 } })))
	H.ok(core:recordRun("a", s(500, 1060, { rejected = { spin_rate = 1 } })))
	local r = core.players["a"].runs[1]
	H.eq(r.score, 5500)
	H.eq(r.durationSec, 54)
	H.eq(r.bestCombo, 1500)
	H.eq(r.tricks, 9)
	H.ok(math.abs(r.factor - 5500 / 8000) < 1e-9, "qualité = celle du score cumulé")
	H.eq(core.players["a"].suspicious, 2)
	H.ok(core:recordRun("a", s(cfg.MaxRunScore, 1080)))
	H.eq(r.score, cfg.MaxRunScore, "plafond de manche inchangé")
	H.eq(r.factor, 1)
	core:update(1000 + cfg.RunSeconds)
	H.eq(core.phase, "collecting")
	H.ok(not core:recordRun("a", s(900, 1000 + cfg.RunSeconds + 1)), "session ouverte après la fin de manche : refusée")
	H.ok(core:recordRun("b", s(700, 1085)), "session en cours à la fin de manche : comptée")
	core:update(1000 + cfg.RunSeconds + 0.1)
	H.eq(core.phase, "collecting", "a : dernière session encore attendue")
	core:settle("a")
	core:update(1000 + cfg.RunSeconds + 0.2)
	H.eq(core.phase, "intermission", "plus rien à attendre : pas de délai de grâce inutile")
end)

H.test("seuil de durée par piste : une piste courte paie ses vainqueurs, sinon seuil global", function()
	local RewardBridge = require("../src/ServerScriptService/Competitions/RewardBridge")
	local base = { mode = "classic", minRunSeconds = 20, bridge = Competitions.Bridge }
	local function ctxFor(track)
		local c = table.clone(base)
		c.track = track
		return c
	end
	H.eq(RewardBridge.raceContext({ status = "finished", rawTime = 18 }, ctxFor({ id = "t", difficulty = "green" })), nil, "seuil global : 18 s refusé")
	H.ok(RewardBridge.raceContext({ status = "finished", rawTime = 18 }, ctxFor({ id = "t", difficulty = "green", minRunSeconds = 15 })), "seuil de piste 15 s : 18 s payé")
	H.eq(RewardBridge.raceContext({ status = "finished", rawTime = 12 }, ctxFor({ id = "t", difficulty = "green", minRunSeconds = 15 })), nil)
end)

H.test("durée minimale par piste : Economy.minRunSecondsFor(temps d'or), goldSeconds transmis à reportPlan, batailles à 20 s", function()
	local RewardBridge = require("../src/ServerScriptService/Competitions/RewardBridge")
	local function minRunFor(gold) -- règle d'Économie : max(8, min(20, floor(0,6 × temps d'or)))
		return math.max(8, math.min(20, math.floor(0.6 * gold)))
	end
	local function ctxFor(gold)
		return {
			track = { id = "t", difficulty = "green", race = { parTime = { fast = gold, slow = gold * 2 } } },
			mode = "classic",
			minRunSeconds = 20,
			minRunFor = minRunFor,
			bridge = Competitions.Bridge,
		}
	end
	local short = RewardBridge.raceContext({ status = "finished", rawTime = 11 }, ctxFor(18)) -- seuil = 10 s
	H.ok(short, "piste courte (or 18 s) : 11 s payé")
	H.eq(short.goldSeconds, 18)
	H.eq(RewardBridge.raceContext({ status = "finished", rawTime = 9 }, ctxFor(18)), nil, "sous le seuil de la piste")
	H.eq(RewardBridge.raceContext({ status = "finished", rawTime = 3 }, ctxFor(5)), nil, "plancher 8 s")
	H.ok(RewardBridge.raceContext({ status = "finished", rawTime = 9 }, ctxFor(5)), "plancher 8 s : 9 s payé")
	H.eq(RewardBridge.raceContext({ status = "finished", rawTime = 19 }, ctxFor(90)), nil, "piste longue : plafond 20 s")
	-- surcharge explicite de la piste : prioritaire sur la règle
	local o = ctxFor(18)
	o.track.minRunSeconds = 14
	H.eq(RewardBridge.raceContext({ status = "finished", rawTime = 11 }, o), nil, "surcharge 14 s > règle 10 s")
	H.ok(RewardBridge.raceContext({ status = "finished", rawTime = 15 }, o))
	-- sans fonction fournie (Économie non intégrée) : seuil global, goldSeconds tout de même transmis
	local c = ctxFor(18)
	c.minRunFor = nil
	H.eq(RewardBridge.raceContext({ status = "finished", rawTime = 11 }, c), nil)
	-- bataille : 20 s, pas de goldSeconds
	local b = RewardBridge.battleContext({ activeSeconds = 25 }, { mode = "ffa", matchId = "m", minRunSeconds = 20, bridge = Competitions.Bridge })
	H.ok(b and b.goldSeconds == nil)
	H.eq(RewardBridge.battleContext({ activeSeconds = 19 }, { mode = "ffa", matchId = "m", minRunSeconds = 20, bridge = Competitions.Bridge }), nil)
end)

H.test("durée minimale : la vraie Economy.minRunSecondsFor (config intégrée) est utilisée par le pont", function()
	local EconomyConfig = require("../src/ReplicatedStorage/Config/Economy")
	H.eq(type(EconomyConfig.minRunSecondsFor), "function", "fonction d'Économie intégrée")
	local RewardBridge = require("../src/ServerScriptService/Competitions/RewardBridge")
	local ctx = {
		track = { id = "t", difficulty = "green", race = { parTime = { fast = 18, slow = 40 } } },
		mode = "classic",
		minRunSeconds = Economy.AntiFarm.minRunSeconds,
		minRunFor = EconomyConfig.minRunSecondsFor,
		bridge = Competitions.Bridge,
	}
	local need = EconomyConfig.minRunSecondsFor(18)
	H.ok(need < Economy.AntiFarm.minRunSeconds, "piste courte : seuil abaissé (" .. need .. " s)")
	H.ok(RewardBridge.raceContext({ status = "finished", rawTime = need + 0.5 }, ctx), "vainqueur d'une piste courte payé")
	H.eq(RewardBridge.raceContext({ status = "finished", rawTime = need - 0.5 }, ctx), nil)
end)

H.test("vidage asynchrone : un résumé livré APRÈS le vidage (task.spawn) est écarté grâce à startedAtServer", function()
	local w = world({ summaries = { ["1"] = summary(6000), ["2"] = summary(5000), ["3"] = summary(4000) } })
	local queue = {}
	w.api.endSession = function(player)
		-- Glisse livre le résumé plus tard (sans que la flag de vidage soit encore levée)
		table.insert(queue, player.key)
	end
	w.c = Controller.new(w.deps)
	for _, k in { "1", "2", "3" } do
		w.c:join(k)
		w.t += 2
	end
	w.run(w.t + cfg.LobbySeconds + 1)
	local core
	for _, c in w.c.contests do
		core = c.core
	end
	H.ok(#queue >= 3, "vidage demandé")
	-- livraison tardive des résumés du vidage : session démarrée avant la manche
	for _, k in queue do
		w.handlers[k]({ score = 9999, factor = 1, durationSec = 90, suspicious = 0, startedAtServer = w.t - 60 })
	end
	for _, k in { "1", "2", "3" } do
		H.eq(core.players[k].runs[1], nil, "résumé du vidage écarté : " .. k)
	end
	-- résumé réel de la manche : accepté
	w.handlers["1"]({ score = 1234, factor = 0.2, durationSec = 90, suspicious = 0, startedAtServer = w.t })
	H.eq(core.players["1"].runs[1].score, 1234)
end)

local function trick(spin, air, extra)
	local t = { points = 300, spin = spin, grab = "indy", airTime = air, switch = false, sketchy = false }
	for k, v in extra or {} do
		t[k] = v
	end
	return t
end

H.test("jury : notes détaillées 0..10, pondération par épreuve, figures invalides ignorées", function()
	local jc = cfg.Jury
	local none = Jury.score(jc, {}, "slopestyle")
	H.eq(none.total, 0)
	H.eq(none.tricks, 0)
	local easy = { Jury.cleanTrick(jc, trick(0, 0.5, { grab = false })) }
	local hard = {
		Jury.cleanTrick(jc, trick(1080, 2.4, { switch = true })),
		Jury.cleanTrick(jc, trick(720, 2.0)),
		Jury.cleanTrick(jc, trick(540, 1.8)),
		Jury.cleanTrick(jc, trick(360, 1.6)),
		Jury.cleanTrick(jc, trick(180, 1.4)),
		Jury.cleanTrick(jc, trick(900, 2.2)),
	}
	local a, b = Jury.score(jc, easy, "slopestyle"), Jury.score(jc, hard, "slopestyle")
	H.ok(b.total > a.total, "enchaînement difficile mieux noté")
	for _, k in { "difficulty", "execution", "amplitude", "chaining" } do
		H.ok(b.notes[k] >= 0 and b.notes[k] <= 10, k)
	end
	H.ok(b.total >= 0 and b.total <= 100)
	H.eq(b.best.spin, 1080)
	-- big air : l'amplitude pèse davantage qu'en slopestyle ; l'enchaînement presque rien
	local big = { Jury.cleanTrick(jc, trick(720, 2.6)) }
	local sBig, sSlope = Jury.score(jc, big, "bigair"), Jury.score(jc, big, "slopestyle")
	H.ok(sBig.total > sSlope.total, "une seule grosse figure vaut plus en big air")
	-- exécution : réceptions douteuses pénalisées
	local sketchy = { Jury.cleanTrick(jc, trick(720, 2, { sketchy = true })), Jury.cleanTrick(jc, trick(720, 2, { sketchy = true })) }
	H.eq(Jury.score(jc, sketchy, "slopestyle").notes.execution, 0)
	H.eq(Jury.score(jc, hard, "slopestyle").notes.execution, 10)
	-- valeurs invalides refusées
	for _, bad in { "x", { spin = 0 / 0, airTime = 1 }, { spin = 99999, airTime = 1 }, { spin = 360, airTime = -1 }, { spin = 360, airTime = 99 }, { spin = 360 } } do
		H.eq(Jury.cleanTrick(jc, bad), nil)
	end
	H.eq(Jury.score(jc, hard, "inconnue").total, Jury.score(jc, hard, "slopestyle").total, "épreuve inconnue = épreuve par défaut")
	H.eq(Jury.medal(1, false), "gold")
	H.eq(Jury.medal(2, false), "silver")
	H.eq(Jury.medal(3, false), "bronze")
	H.eq(Jury.medal(4, false), nil)
	H.eq(Jury.medal(1, true), nil, "pas de médaille en peloton réduit")
end)

H.test("jury : plafond de figures par manche, moyenne sur les manches jouées", function()
	local j = Jury.new(cfg.Jury)
	for i = 1, cfg.Jury.MaxTricksPerRound + 10 do
		j:add("1", 1, trick(360, 1.5))
	end
	H.eq(j:round("1", 1, "slopestyle").tricks, cfg.Jury.MaxTricksPerRound)
	j:add("1", 2, trick(720, 2))
	local sum = j:summary("1", 2, "slopestyle")
	H.eq(sum.rounds, 2)
	H.eq(j:summary("zzz", 2, "slopestyle").rounds, 0)
	j:forget("1")
	H.eq(j:summary("1", 2, "slopestyle").tricks, 0)
end)

H.test("concours : résultat de manche (entracte) puis écran final avec notes, médaille, record et podium", function()
	local w = world({
		summaries = { ["1"] = summary(6000), ["2"] = summary(9000), ["3"] = summary(3000) },
	})
	for _, k in { "1", "2", "3" } do
		H.ok(w.c:join(k))
		w.t += cfg.ActionCooldown + 0.01
	end
	w.run(w.t + cfg.LobbySeconds + 1)
	local c = w.c.contests[next(w.c.contests)]
	-- figures hors manche (lobby) ignorées ; pendant la manche retenues ; joueur inconnu ignoré
	H.ok(not w.c:onTrick("9", trick(360, 1.5)), "joueur hors concours")
	H.ok(w.c:onTrick("2", trick(720, 2.2)))
	H.ok(w.c:onTrick("2", trick(360, 1.5)))
	H.ok(not w.c:onTrick("2", { spin = "x" }), "figure invalide")
	-- fin de la manche 1 -> entracte : round_result
	w.run(w.t + cfg.RunSeconds + cfg.SummaryGraceSeconds + 1)
	local rr
	for _, m in w.sent do
		if m.key == "2" and m.payload.phase == "round_result" then
			rr = m.payload
		end
	end
	H.ok(rr ~= nil, "résultat de manche envoyé")
	H.eq(rr.round, 1)
	H.eq(rr.score, 9000)
	H.eq(rr.rank, 1)
	H.eq(rr.tricks, 2)
	H.ok(rr.notes.difficulty > 0 and rr.jury > 0)
	H.eq(rr.top[1].key, "2")
	H.ok(#rr.top <= 5)
	local others = 0
	for _, m in w.sent do
		if m.payload.phase == "round_result" then
			others += 1
		end
	end
	H.eq(others, 3, "une fois par joueur, pas de doublon")
	-- manche 2 puis fin
	w.run(w.t + (cfg.RunSeconds + cfg.SummaryGraceSeconds + cfg.IntermissionSeconds + 2))
	local ended = w.last("2")
	H.eq(ended.phase, "ended")
	H.eq(ended.rank, 1)
	H.eq(ended.medal, "gold")
	H.eq(ended.total, 18000)
	H.eq(#ended.rounds, cfg.Rounds)
	H.ok(ended.record, "premier concours : record personnel")
	H.eq(ended.previousBest, nil)
	H.eq(#ended.podium, 3)
	H.eq(ended.podium[1].key, "2")
	H.eq(w.last("1").medal, "silver")
	H.eq(w.last("3").medal, "bronze")
	H.eq(w.books["2"]["fs:snowpark"].best, 18000)
	H.eq(c.core.phase, "ended")
end)

H.test("concours : peloton réduit = ni médaille ni podium ; départ en cours = pas de record", function()
	local w = world({ summaries = { ["1"] = summary(6000), ["2"] = summary(5000) } })
	play(w, { "1", "2" })
	local e = w.last("1")
	H.eq(e.phase, "ended")
	H.eq(e.medal, nil)
	H.eq(#e.podium, 0)
end)

H.test("jury : saltos (flips) valent plus en difficulté, combo flip + vrille + saisie bonifié en enchaînement, flips invalides = 0", function()
	local jc = cfg.Jury
	local function one(extra)
		return { Jury.cleanTrick(jc, trick(360, 1.5, extra)) }
	end
	local plain = Jury.score(jc, one({ grab = false, flips = 0 }), "slopestyle")
	local back = Jury.score(jc, one({ grab = false, flips = 1 }), "slopestyle")
	local front2 = Jury.score(jc, one({ grab = false, flips = -2 }), "slopestyle")
	H.ok(back.notes.difficulty > plain.notes.difficulty, "salto arrière")
	H.ok(front2.notes.difficulty > back.notes.difficulty, "double salto avant")
	H.eq(Jury.cleanTrick(jc, trick(360, 1.5, { flips = 5 })).flips, 0, "flips hors borne")
	H.eq(Jury.cleanTrick(jc, trick(360, 1.5, { flips = 0 / 0 })).flips, 0)
	H.eq(Jury.cleanTrick(jc, trick(360, 1.5)).flips, 0, "ancien format sans flips")
	-- combo : mêmes figures, avec / sans association d'éléments
	local mk = function(spin, flips, grab)
		local list = {}
		for i = 1, 6 do
			table.insert(list, Jury.cleanTrick(jc, { spin = spin + i * 180 % 540, flips = flips, grab = grab, airTime = 1.5 + i * 0.1, switch = false, sketchy = false }))
		end
		return list
	end
	local combo = Jury.score(jc, mk(180, 1, "indy"), "slopestyle")
	local single = Jury.score(jc, mk(0, 0, false), "slopestyle")
	H.ok(combo.notes.chaining > single.notes.chaining, "combo bonifié")
	H.ok(combo.total <= 100 and combo.notes.chaining <= 10)
	H.eq(combo.best.flips, 1)
end)

H.test("placement différé (parc en cours de chargement) : figures ignorées jusqu'à l'arrivée ; occupé entre-temps = retiré", function()
	local w = world({ summaries = { ["1"] = summary(6000), ["2"] = summary(5000), ["3"] = summary(4000) } })
	local late, busy = {}, {}
	w.deps.isBusy = function(key)
		return busy[key] == true
	end
	w.deps.teleport = function(key, _pos, _lookAt, opts)
		late[key] = opts
		return "pending"
	end
	w.c = Controller.new(w.deps)
	for _, k in { "1", "2", "3" } do
		w.t += 2
		H.ok(w.c:join(k))
	end
	w.run(w.t + cfg.LobbySeconds + 1)
	local trick = { id = "spin360", name = "360", points = 500, spin = 360, flips = 0, quality = 1, combo = 1, airTime = 1 }
	H.ok(not w.c:onTrick("1", trick), "figure pendant le chargement : hors concours")
	H.ok(late["1"].valid())
	local before = #w.ended
	late["1"].arrived()
	H.eq(#w.ended, before + 1, "session ouverte pendant l'attente close")
	local c = w.c.contests[w.c.byPlayer["1"]]
	H.eq(c.core.players["1"].runs[1], nil, "son résumé n'est pas compté dans la manche")
	H.eq(c.placing["1"], nil)
	busy["2"] = true
	H.ok(not late["2"].valid(), "monté au télésiège pendant l'attente")
	late["2"].cancelled()
	H.eq(w.c.byPlayer["2"], nil, "retiré du concours")
	late["3"].cancelled()
	H.ok(w.c.byPlayer["3"] ~= nil, "simple abandon du déplacement : reste inscrit")
end)

H.finish("freestyle")
