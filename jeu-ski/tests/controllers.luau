-- Tests RaceController et BattleController avec environnement simulé (horloge, positions, remotes, Progression, Missions).
local H = require("./lib/harness")
local F = require("./lib/race_fixture")
local B = require("./lib/battle_fixture")
local RaceController = require("../src/ServerScriptService/Competitions/RaceController")
local BattleController = require("../src/ServerScriptService/SnowBattle/BattleController")
local RaceCore = require("../src/ServerScriptService/Competitions/RaceCore")
local TrackValidator = require("../src/ServerScriptService/Competitions/TrackValidator")
local RaceRewards = require("../src/ServerScriptService/Competitions/RaceRewards")
local RewardBridge = require("../src/ServerScriptService/Competitions/RewardBridge")
local Records = require("../src/ServerScriptService/Competitions/Records")
local Plausibility = require("../src/ServerScriptService/AntiExploit/Plausibility")
local BattleCore = require("../src/ServerScriptService/SnowBattle/BattleCore")
local BattleRewards = require("../src/ServerScriptService/SnowBattle/BattleRewards")
local Competitions = require("../src/ReplicatedStorage/Config/Competitions")
local Economy = require("../src/ReplicatedStorage/Config/Economy")

local GlobalBoards = require("../src/ServerScriptService/Competitions/GlobalBoards")

local function memBoards()
	local data = {}
	return GlobalBoards.new({
		cacheSeconds = 0,
		adapter = {
			update = function(board, key, fn)
				data[board] = data[board] or {}
				local new = fn(data[board][key])
				if new ~= nil then
					data[board][key] = new
				end
				return true
			end,
			top = function(board, ascending, count)
				local rows = {}
				for k, v in data[board] or {} do
					table.insert(rows, { key = k, value = v })
				end
				table.sort(rows, function(a, b)
					if ascending then
						return a.value < b.value
					end
					return a.value > b.value
				end)
				while #rows > count do
					table.remove(rows)
				end
				return rows
			end,
		},
	})
end

local v = F.v
local MIN_RUN = Economy.AntiFarm.minRunSeconds

local function world(opts)
	opts = opts or {}
	local w = { t = 1000000, sent = {}, reports = {}, missions = {}, books = {}, positions = {}, respawns = {}, speed = {}, teleports = {}, locked = {}, lockLog = {}, inRace = {}, inRaceLog = {} }
	local track = F.track(opts.race)
	local prepared = { id = "fixture", difficulty = "blue", race = track.race }
	w.deps = {
		now = function()
			return w.t
		end,
		cfg = F.cfg,
		bridgeCfg = Competitions.Bridge,
		limits = F.limits,
		minRunSeconds = MIN_RUN,
		modules = {
			RaceCore = RaceCore,
			TrackValidator = TrackValidator,
			RaceRewards = RaceRewards,
			RewardBridge = RewardBridge,
			Records = Records,
			Geometry = F.Geometry,
			Plausibility = Plausibility,
		},
		getTrack = function(id)
			return if id == "fixture" then prepared else nil
		end,
		positionOf = function(key)
			return w.positions[key]
		end,
		discipline = function()
			return "ski"
		end,
		teleport = function(key, pos, lookAt)
			w.teleports[key] = { pos = pos, lookAt = lookAt }
		end,
		setInRace = function(key, value)
			w.inRace[key] = value
			table.insert(w.inRaceLog, { key = key, value = value })
		end,
		setLocked = function(key, value)
			w.locked[key] = value
			table.insert(w.lockLog, { key = key, value = value, t = w.t })
		end,
		send = function(key, remote, payload)
			table.insert(w.sent, { key = key, remote = remote, payload = payload })
		end,
		recordsGet = function(key)
			return w.books[key]
		end,
		recordsUpdate = function(key, fn)
			w.books[key] = w.books[key] or {}
			fn(w.books[key])
			return true
		end,
		playerOf = function(key)
			return { key = key }
		end,
		progression = {
			reportPlan = function(player, plan, ctx)
				table.insert(w.reports, { key = player.key, plan = plan, ctx = ctx })
				if w.progressionError then
					error("boom")
				end
				return { ok = true, granted = { coins = 1 } }
			end,
		},
	}
	w.deps.boards = memBoards()
	w.c = RaceController.new(w.deps)
	-- avance l'horloge de dt en appelant tick à chaque pas ; positions pilotées par w.pos(key, t)
	function w.run(untilT, dt, drive)
		while w.t < untilT do
			w.t += dt or 0.1
			if drive then
				drive(w.t)
			end
			w.c:tick(w.t)
		end
	end
	function w.lastOf(key, remote)
		for i = #w.sent, 1, -1 do
			if w.sent[i].key == key and w.sent[i].remote == remote then
				return w.sent[i].payload
			end
		end
		return nil
	end
	return w
end

-- Pilote : chaque coureur avance à `speed` studs/s à partir de l'instant de départ de sa course.
local function driver(w, speeds)
	return function(t)
		for key, speed in speeds do
			local race = w.c:raceOf(key)
			if race and race.core.goAt then
				local r = race.core:runner(key)
				local d = math.clamp((t - (r.startAt or race.core.goAt)) * speed, 0, 950)
				w.positions[key] = F.posAt(d)
			else
				w.positions[key] = F.posAt(0)
			end
		end
	end
end

H.test("course classique complète : lobby, départ, arrivée, records, récompenses, missions, nettoyage", function()
	local w = world()
	H.ok(w.c:join("1", "fixture", "classic"))
	w.t += 2
	H.ok(w.c:join("2", "fixture", "classic"))
	H.eq(#w.c:raceOf("1").core.order, 2, "même lobby")
	w.run(w.t + F.cfg.LobbySeconds + 1, 0.1, driver(w, { ["1"] = 0, ["2"] = 0 }))
	H.eq(w.lastOf("1", "RaceState").phase, "countdown")
	w.run(w.t + 80, 0.1, driver(w, { ["1"] = 38, ["2"] = 33 }))
	H.eq(w.c:raceOf("1"), nil, "course nettoyée")
	H.eq(w.c.byPlayer["1"], nil)
	local r1, r2 = w.lastOf("1", "RaceResult"), w.lastOf("2", "RaceResult")
	H.eq(r1.rank, 1)
	H.eq(r2.rank, 2)
	H.ok(r1.time < r2.time)
	H.ok(r1.personalBest and r1.dayBest and r1.weekBest)
	H.eq(#w.reports, 2)
	local plan, ctx = w.reports[1].plan, w.reports[1].ctx
	H.eq(plan.rewardKey, "race")
	H.eq(plan.result, "finish", "2 arrivants : pas de podium")
	H.ok(plan.quality >= 0 and plan.quality <= 1)
	H.eq(plan.txId, "race:" .. r1.raceId .. ":1")
	H.eq(ctx.content, "fixture:classic")
	H.eq(ctx.trackId, "fixture")
	H.eq(ctx.difficultyColor, "blue")
	H.eq(ctx.discipline, "ski")
	H.ok(ctx.durationSec >= MIN_RUN)
	H.eq(w.books["1"]["fixture:classic"].best, r1.time)
	H.ok(r1.reward)
	local top = w.deps.boards:topRace("fixture", "classic", "all", w.t, 10)
	H.eq(#top, 2, "classement global alimenté")
	H.eq(top[1].key, "1")
	H.eq(top[1].value, r1.time)
end)

H.test("accès piste : refus avant inscription si Progression.canEnterTrack le refuse ; contexte de récompense avec nuit", function()
	local w = world()
	w.deps.canEnter = function(key)
		return key ~= "1"
	end
	w.c = RaceController.new(w.deps)
	local ok, err = w.c:join("1", "fixture", "classic")
	H.ok(not ok)
	H.eq(err, "track_locked")
	H.eq(w.c:raceOf("1"), nil, "aucune inscription")
	H.ok(w.c:join("2", "fixture", "classic"))
	local night = RewardBridge.raceContext(
		{ status = "finished", rawTime = 60 },
		{ track = { id = "n", difficulty = "blue", night = true }, mode = "classic", minRunSeconds = 20, bridge = Competitions.Bridge }
	)
	H.eq(night.night, true)
	local day = RewardBridge.raceContext({ status = "finished", rawTime = 60 }, { track = { id = "d", difficulty = "blue" }, mode = "classic", minRunSeconds = 20, bridge = Competitions.Bridge })
	H.eq(day.night, false)
end)

H.test("finalisation non ré-entrante : un reportPlan qui cède la main ne fait rien rejouer", function()
	local w = world()
	local calls = 0
	w.deps.progression = {
		reportPlan = function(player, plan, ctx)
			calls += 1
			table.insert(w.reports, { key = player.key, plan = plan, ctx = ctx })
			-- pendant le paiement, un autre tick s'exécute (cession de la main simulée)
			w.c:tick(w.t + 0.1)
			return { ok = true }
		end,
	}
	w.c = RaceController.new(w.deps)
	w.c:join("1", "fixture", "classic")
	w.t += 2
	w.c:join("2", "fixture", "classic")
	w.run(w.t + F.cfg.LobbySeconds + 1, 0.1, driver(w, { ["1"] = 0, ["2"] = 0 }))
	w.run(w.t + 80, 0.1, driver(w, { ["1"] = 38, ["2"] = 33 }))
	H.eq(calls, 2, "un seul versement par coureur")
	local results = 0
	for _, s in w.sent do
		if s.remote == "RaceResult" and s.key == "1" then
			results += 1
		end
	end
	H.eq(results, 1, "un seul RaceResult")
end)

H.test("purge mémoire : cadences et délais solo expirés supprimés, joueur oublié à la déconnexion", function()
	local w = world()
	w.c:join("1", "fixture", "time_trial")
	w.run(w.t + 90, 0.1, driver(w, { ["1"] = 40 }))
	H.eq(w.c.lastAction["1"], nil, "cadence ancienne déjà purgée")
	H.ok(w.c.lastReward["1"], "délai solo mémorisé")
	w.c:forget("1")
	H.eq(w.c.lastAction["1"], nil)
	w.t += F.cfg.Reward.SoloCooldownSeconds + 1
	w.c:join("2", "fixture", "classic")
	w.c:tick(w.t)
	H.eq(w.c.lastReward["1"], nil, "délai solo expiré purgé")
end)

H.test("départ : placement sur la ligne (téléportation légitime), emplacements distincts, aucun faux départ ni disqualification", function()
	local w = world()
	w.c:join("1", "fixture", "classic")
	w.t += 2
	w.c:join("2", "fixture", "classic")
	w.t += 2
	w.c:join("3", "fixture", "classic")
	w.run(w.t + F.cfg.LobbySeconds + 1, 0.1)
	local a, b, c = w.teleports["1"], w.teleports["2"], w.teleports["3"]
	H.ok(a and b and c, "les trois coureurs sont placés")
	local start = F.track().race.start
	local xs = { a.pos.X, b.pos.X, c.pos.X }
	table.sort(xs)
	H.ok(xs[1] < xs[2] and xs[2] < xs[3], "emplacements distincts")
	H.ok(xs[3] - xs[1] <= 8.001, "largeur de départ 4 studs par coureur")
	for _, t in { a, b, c } do
		H.eq(t.pos.Z, start.Z)
		H.eq(t.pos.Y, start.Y)
		H.ok(t.lookAt.Z > start.Z, "face au premier point de contrôle")
	end
	local race = w.c:raceOf("1")
	-- le cœur repart de la ligne : un mouvement ultérieur depuis ces positions n'est pas une téléportation
	for _, k in { "1", "2", "3" } do
		w.positions[k] = w.teleports[k].pos
	end
	w.run(w.t + F.cfg.CountdownSeconds + 1, 0.1)
	for _, k in { "1", "2", "3" } do
		H.eq(race.core:runner(k).implausible, 0)
		H.eq(race.core:runner(k).falseStart, false)
	end
end)

H.test("verrou de départ : immobile pendant le compte à rebours, libéré au signal ; libéré si le joueur quitte", function()
	local w = world()
	w.c:join("1", "fixture", "classic")
	w.t += 2
	w.c:join("2", "fixture", "classic")
	w.run(w.t + F.cfg.LobbySeconds + 0.5, 0.1)
	H.eq(w.locked["1"], true, "verrouillé au placement")
	H.eq(w.locked["2"], true)
	local goAt = w.c:raceOf("1").core.goAt
	H.ok(w.t < goAt, "toujours en compte à rebours")
	w.c:leave("2")
	H.eq(w.locked["2"], false, "quitter pendant le compte à rebours libère")
	w.run(goAt + 0.4, 0.1)
	H.eq(w.locked["1"], false, "libéré au signal de départ")
	local unlockedAt
	for _, e in w.lockLog do
		if e.key == "1" and e.value == false then
			unlockedAt = e.t
		end
	end
	H.ok(unlockedAt >= goAt - 1e-6 and unlockedAt <= goAt + 0.4, "jamais libéré avant le signal")
	-- fin de course : plus de verrou résiduel
	w.run(w.t + 90, 0.1, driver(w, { ["1"] = 38 }))
	H.eq(w.locked["1"], false)
end)

H.test("participation trop courte : pas de récompense, mission quand même ; erreur Progression sans plantage", function()
	local w = world()
	w.c:join("1", "fixture", "time_trial")
	w.run(w.t + 40, 0.1, driver(w, { ["1"] = 95 })) -- ≈ 10 s < minRunSeconds
	H.eq(#w.reports, 0, "trop court")
	H.ok(w.lastOf("1", "RaceResult").status == "finished")
	local w2 = world()
	w2.progressionError = true
	w2.c:join("1", "fixture", "time_trial")
	w2.run(w2.t + 80, 0.1, driver(w2, { ["1"] = 40 }))
	H.eq(#w2.reports, 1)
	H.eq(w2.lastOf("1", "RaceResult").reward, false, "échec de Progression non récompensé, jeu intact")
end)

H.test("anti-farm solo : une récompense par fenêtre, repartie après le délai ou sur record", function()
	local w = world()
	local function solo(speed)
		w.t += F.cfg.ActionCooldown + 0.1
		H.ok(w.c:join("1", "fixture", "time_trial"))
		w.run(w.t + 90, 0.1, driver(w, { ["1"] = speed }))
	end
	solo(40)
	H.eq(#w.reports, 1)
	solo(40) -- même temps : pas de record, dans la fenêtre
	H.eq(#w.reports, 1, "bloqué par le délai")
	solo(44) -- record personnel : débloque
	H.eq(#w.reports, 2)
	H.ok(w.lastOf("1", "RaceResult").personalBest)
end)

H.test("validations de join : cooldown, déjà en course, piste/mode inconnus, mode indisponible, trop de courses", function()
	local w = world()
	local E = RaceController.Errors
	H.ok(w.c:join("1", "fixture", "classic"))
	local ok, err = w.c:join("1", "fixture", "classic")
	H.ok(not ok)
	H.eq(err, E.Cooldown)
	w.t += 2
	ok, err = w.c:join("1", "fixture", "classic")
	H.eq(err, E.Busy)
	ok, err = w.c:join("2", "nope", "classic")
	H.eq(err, E.UnknownTrack)
	w.t += 2
	ok, err = w.c:join("2", "fixture", "drift")
	H.eq(err, E.BadMode)
	w.t += 2
	ok, err = w.c:join("2", "fixture", "slalom")
	H.eq(err, E.ModeUnavailable, "pas de portes sur la piste")
	for _, bad in { 12, true, {}, "" } do
		w.t += 2
		local o = w.c:join("3", bad, "classic")
		H.ok(not o)
	end
	H.ok(not w.c:join(42, "fixture", "classic"))
	-- plafond de courses simultanées (modes solo : une course par joueur)
	local w2 = world()
	local created = 0
	for i = 1, F.cfg.MaxConcurrentRaces + 3 do
		local o, e = w2.c:join("p" .. i, "fixture", "time_trial")
		if o then
			created += 1
		else
			H.eq(e, E.TooManyRaces)
		end
	end
	H.eq(created, F.cfg.MaxConcurrentRaces)
end)

H.test("départ et déconnexion : lobby vide supprimé, coureur en course = abandon sans bloquer les autres", function()
	local w = world()
	w.c:join("1", "fixture", "classic")
	H.ok(w.c:leave("1"))
	H.eq(w.c:raceOf("1"), nil)
	H.eq(next(w.c.races), nil, "lobby vide supprimé")
	H.ok(not w.c:leave("1"))
	w.t += 2
	w.c:join("1", "fixture", "classic")
	w.t += 2
	w.c:join("2", "fixture", "classic")
	w.run(w.t + F.cfg.LobbySeconds + 1, 0.1, driver(w, { ["1"] = 0, ["2"] = 0 }))
	w.c:leave("1")
	w.run(w.t + 80, 0.1, driver(w, { ["2"] = 40 }))
	H.eq(w.lastOf("2", "RaceResult").rank, 1)
	H.eq(#w.reports, 1)
	H.eq(w.c:raceOf("2"), nil)
end)

H.test("tricheur : téléportation en course = disqualifié, aucune récompense ni record", function()
	local w = world()
	w.c:join("1", "fixture", "time_trial")
	w.run(w.t + 8, 0.1, driver(w, { ["1"] = 0 }))
	local race = w.c:raceOf("1")
	-- sauts répétés de 400 studs
	for i = 1, 6 do
		w.t += 0.25
		w.positions["1"] = F.posAt((i % 2) * 400 + 10)
		w.c:tick(w.t)
	end
	w.run(w.t + F.cfg.MaxRaceSeconds + 5, 1, function()
		w.positions["1"] = F.posAt(10)
	end)
	H.eq(#w.reports, 0)
	H.eq(w.books["1"], nil)
	H.eq(w.lastOf("1", "RaceResult").status, "dq")
	_ = race
end)

----------------------------------------------------------------------------------------------------
-- Batailles
----------------------------------------------------------------------------------------------------

local function battleWorld(modes)
	local cfg = table.clone(B.cfg)
	cfg.Arenas = { { id = "a1", modes = modes or { "ffa" }, spawns = { v(0, 1, 0), v(50, 1, 0), v(0, 1, 50), v(50, 1, 50) } } }
	local w = { t = 2000000, sent = {}, reports = {}, missions = {}, positions = {}, respawns = {}, inMatch = {} }
	w.deps = {
		now = function()
			return w.t
		end,
		cfg = cfg,
		mmCfg = Competitions.Matchmaking,
		bridgeCfg = Competitions.Bridge,
		minRunSeconds = MIN_RUN,
		modules = {
			BattleCore = BattleCore,
			ProjectilePool = B.Pool,
			Ballistics = B.Ballistics,
			ZoneControl = B.Zones,
			Matchmaker = B.Matchmaker,
			Geometry = B.Geometry,
			BattleRewards = BattleRewards,
			RewardBridge = RewardBridge,
		},
		positionOf = function(key)
			return w.positions[key]
		end,
		levelOf = function()
			return 5
		end,
		discipline = function()
			return "ski"
		end,
		send = function(key, remote, payload)
			table.insert(w.sent, { key = key, remote = remote, payload = payload, t = w.t })
		end,
		playerOf = function(key)
			return { key = key }
		end,
		raycast = B.raycaster(nil),
		setInMatch = function(key, value)
			w.inMatch[key] = value
		end,
		respawn = function(key, pos)
			w.respawns[key] = pos
			w.positions[key] = pos
		end,
		progression = {
			reportPlan = function(player, plan, ctx)
				table.insert(w.reports, { key = player.key, plan = plan, ctx = ctx })
				return { ok = true }
			end,
		},
	}
	w.cfg = cfg
	w.deps.boards = memBoards()
	w.c = BattleController.new(w.deps)
	function w.run(untilT, dt, each)
		while w.t < untilT do
			w.t += dt or 0.05
			if each then
				each(w.t)
			end
			w.c:tick(w.t)
		end
	end
	return w
end

H.test("bataille : file, formation du match après le délai, départ, tirs validés, fin, récompenses", function()
	local w = battleWorld()
	local keys = { "1", "2", "3", "4" }
	for _, k in keys do
		H.ok(w.c:join(k, "ffa"))
		w.positions[k] = v(0, 1, 0)
		w.t += w.cfg.ActionCooldown + 0.01
	end
	H.eq(next(w.c.matches), nil, "pas de match avant le délai de lobby")
	w.run(w.t + w.cfg.LobbySeconds + 1, 0.1)
	local m = select(2, next(w.c.matches))
	H.ok(m, "match créé")
	H.eq(m.core:playerCount(), 4)
	H.ok(w.respawns["1"], "placé sur un point d'apparition")
	H.eq(w.inMatch["1"], true, "attribut InMatch posé pendant le match")
	H.ok(w.c:isInMatch("1"))
	-- chacun tire 4 fois vers le ciel pendant le match (participation valide)
	local nextThrow = {}
	local dirUp = v(0, 1, 0)
	w.run(w.t + w.cfg.CountdownSeconds + w.cfg.Respawn.ProtectionSeconds + 1, 0.05)
	for _, k in keys do
		w.positions[k] = v(1000 + tonumber(k) * 300, 1, 1000) -- loin les uns des autres : aucune touche
		nextThrow[k] = 0
	end
	w.run(w.t + w.cfg.ModeRules.ffa.timeLimit + 2, 0.05, function(t)
		for _, k in keys do
			if t >= nextThrow[k] and w.c.byPlayer[k] then
				local ok = w.c:throw(k, dirUp, 0.5)
				nextThrow[k] = t + (if ok then 30 else 0.6)
			end
		end
	end)
	H.eq(next(w.c.matches), nil, "match terminé et nettoyé")
	H.eq(w.c.byPlayer["1"], nil)
	H.eq(w.inMatch["1"], false, "attribut InMatch retiré à la fin")
	H.ok(not w.c:isInMatch("1"))
	H.eq(#w.reports, 4, "4 participants valides")
	H.eq(w.reports[1].plan.rewardKey, "battle")
	H.eq(w.reports[1].ctx.content, "battle:ffa:a1", "contenu stable : l'anti-répétition de Progression s'applique")
	H.eq(w.reports[1].plan.result, "finish", "égalité : nul")
	H.ok(w.reports[1].ctx.durationSec >= MIN_RUN)
	local last
	for i = #w.sent, 1, -1 do
		if w.sent[i].key == "1" and w.sent[i].remote == "BattleState" and w.sent[i].payload.phase == "ended" then
			last = w.sent[i].payload
			break
		end
	end
	H.ok(last and last.draw)
end)

H.test("bataille : AFK sans tir exclu des récompenses ; départ en cours de file", function()
	local w = battleWorld()
	for _, k in { "1", "2", "3", "4" } do
		w.c:join(k, "ffa")
		w.positions[k] = v(1000 + tonumber(k) * 300, 1, 1000)
		w.t += w.cfg.ActionCooldown + 0.01
	end
	H.ok(w.c:leave("4"))
	w.t += 2
	H.ok(w.c:join("4", "ffa"))
	w.run(w.t + w.cfg.LobbySeconds + 1, 0.1)
	local nextThrow = {}
	w.run(w.t + w.cfg.ModeRules.ffa.timeLimit + w.cfg.CountdownSeconds + 2, 0.05, function(t)
		for _, k in { "1", "2", "3" } do -- le 4 reste AFK
			if t >= (nextThrow[k] or 0) and w.c.byPlayer[k] then
				local ok = w.c:throw(k, v(0, 1, 0), 0.5)
				nextThrow[k] = t + (if ok then 30 else 0.6)
			end
		end
	end)
	local rewarded = {}
	for _, r in w.reports do
		rewarded[r.key] = true
	end
	H.ok(rewarded["1"] and rewarded["2"] and rewarded["3"])
	H.ok(not rewarded["4"], "AFK sans tir exclu")
end)

H.test("bataille : validations (mode, arène absente, cooldown, doublon, tir hors match)", function()
	local w = battleWorld({ "ffa" })
	local E = BattleController.Errors
	local ok, err = w.c:join("1", "teams")
	H.eq(err, E.NoArena)
	ok, err = w.c:join("1", "rodeo")
	H.eq(err, E.BadMode)
	H.ok(not w.c:join(7, "ffa"))
	w.t += 2
	H.ok(w.c:join("1", "ffa"))
	ok, err = w.c:join("1", "ffa")
	H.eq(err, E.Cooldown)
	w.t += 2
	ok, err = w.c:join("1", "ffa")
	H.eq(err, E.Busy)
	ok, err = w.c:throw("1", v(0, 0, 1), 1)
	H.eq(err, E.NotInBattle, "en file : pas de tir")
	ok, err = w.c:throw("ghost", v(0, 0, 1), 1)
	H.eq(err, E.NotInBattle)
	H.ok(w.c:leave("1"))
	H.eq(#w.c.queues.ffa, 0)
end)

H.test("bataille : cadence et projectiles bornés côté contrôleur, direction invalide refusée", function()
	local w = battleWorld()
	for _, k in { "1", "2", "3" } do
		w.c:join(k, "ffa")
		w.positions[k] = v(1000 + tonumber(k) * 300, 1, 1000)
		w.t += w.cfg.ActionCooldown + 0.01
	end
	w.run(w.t + w.cfg.LobbySeconds + w.cfg.CountdownSeconds + w.cfg.Respawn.ProtectionSeconds + 2, 0.05)
	local ok1 = w.c:throw("1", v(0, 1, 0), 1)
	H.ok(ok1)
	local ok2, e2 = w.c:throw("1", v(0, 1, 0), 1)
	H.ok(not ok2)
	H.eq(e2, "cooldown")
	local _, e3 = w.c:throw("2", v(0, 0, 0), 1)
	H.eq(e3, "bad_direction")
	local _, e4 = w.c:throw("2", v(0, 1, 0), 0 / 0)
	H.eq(e4, "bad_charge")
	H.ok(w.c.stats.rejectedThrows >= 3)
	local events = 0
	for _, s in w.sent do
		if s.remote == "BattleEvent" and s.payload.type == "throw" then
			events += 1
		end
	end
	H.ok(events >= 1)
end)

H.test("bonus de progression : jamais appliqué aux classements, records ni requêtes de récompense", function()
	local function play(withBonus)
		local w = world()
		if withBonus then
			w.deps.multiplier = function()
				return 2 -- un bonus « Double progression » éventuel ne doit rien changer ici
			end
			w.deps.gamePasses = {
				multiplier = function()
					return 2
				end,
			}
		end
		w.c:join("1", "fixture", "classic")
		w.t += 2
		w.c:join("2", "fixture", "classic")
		w.run(w.t + F.cfg.LobbySeconds + 1, 0.1, driver(w, { ["1"] = 0, ["2"] = 0 }))
		w.run(w.t + 80, 0.1, driver(w, { ["1"] = 38, ["2"] = 33 }))
		return w
	end
	local a, b = play(false), play(true)
	H.eq(a.lastOf("1", "RaceResult").time, b.lastOf("1", "RaceResult").time)
	H.eq(a.lastOf("1", "RaceResult").rank, b.lastOf("1", "RaceResult").rank)
	H.eq(a.books["1"]["fixture:classic"].best, b.books["1"]["fixture:classic"].best)
	H.eq(#a.reports, #b.reports)
	for i, r in a.reports do
		local rb = b.reports[i]
		for field, value in r.plan do
			H.eq(rb.plan[field], value, "plan." .. field)
		end
		for field, value in r.ctx do
			H.eq(rb.ctx[field], value, "ctx." .. field)
		end
		H.eq(type(r.plan.rewardKey), "string", "le type d'activité est transmis")
		for _, tbl in { r.plan, r.ctx } do
			for field in tbl do
				local f = string.lower(field)
				H.ok(not string.find(f, "mult") and not string.find(f, "bonus"), "aucun champ multiplicateur : " .. field)
			end
		end
	end
end)

H.test("bataille : état personnel diffusé à 4 Hz maximum (valeurs serveur), aucun tir sans match", function()
	local w = battleWorld()
	for _, k in { "1", "2", "3" } do
		w.c:join(k, "ffa")
		w.positions[k] = v(1000 + tonumber(k) * 300, 1, 1000)
		w.t += w.cfg.ActionCooldown + 0.01
	end
	w.run(w.t + w.cfg.LobbySeconds + w.cfg.CountdownSeconds + 3, 0.05)
	local statuses = {}
	for _, s in w.sent do
		if s.key == "1" and s.remote == "BattleEvent" and s.payload.type == "status" then
			table.insert(statuses, s.payload)
		end
	end
	H.ok(#statuses >= 4, "diffusion régulière")
	local last = statuses[#statuses]
	H.eq(last.hp, w.cfg.MaxHealth)
	H.eq(last.maxAmmo, w.cfg.Snowball.MaxAmmo)
	H.ok(last.phase == "running" or last.phase == "countdown")
	-- fréquence : deux états consécutifs sont séparés d'au moins StatusInterval (un pas de simulation de tolérance)
	local times = {}
	for _, s in w.sent do
		if s.key == "1" and s.remote == "BattleEvent" and s.payload.type == "status" then
			table.insert(times, s.t)
		end
	end
	for i = 2, #times do
		H.ok(times[i] - times[i - 1] >= w.cfg.StatusInterval - 0.051, "écart " .. (times[i] - times[i - 1]))
	end
end)

H.test("exclusion mutuelle course / bataille / freestyle : une seule activité à la fois, libérée à la sortie", function()
	local Activity = require("../src/ServerScriptService/Competitions/Activity")
	local act = Activity.new()
	local w = world()
	w.deps.activity = act
	w.c = RaceController.new(w.deps)
	H.ok(w.c:join("1", "fixture", "classic"))
	H.eq(act:current("1"), "race")
	-- la bataille refuse un joueur déjà en course
	local bw = battleWorld()
	bw.deps.activity = act
	bw.c = BattleController.new(bw.deps)
	local ok, err = bw.c:join("1", "ffa")
	H.ok(not ok)
	H.eq(err, "already_in_battle")
	-- une bataille en file bloque la course
	bw.t += 2
	H.ok(bw.c:join("2", "ffa"))
	w.t += 2
	local ok2, err2 = w.c:join("2", "fixture", "classic")
	H.ok(not ok2)
	H.eq(err2, "already_in_race")
	-- libération : quitter la course libère le joueur
	H.ok(w.c:leave("1"))
	H.eq(act:current("1"), nil)
	w.t += 2
	H.ok(bw.c:leave("2"))
	H.eq(act:current("2"), nil)
	bw.t += 2
	H.ok(bw.c:join("1", "ffa"), "joueur libre : bataille acceptée")
	H.eq(act:current("1"), "battle")
	-- idempotence et exclusivité du registre
	H.ok(act:claim("9", "race"))
	H.ok(act:claim("9", "race"))
	local c3, cur = act:claim("9", "battle")
	H.ok(not c3)
	H.eq(cur, "race")
	act:release("9", "battle")
	H.eq(act:current("9"), "race", "on ne libère que sa propre activité")
end)

H.test("temps intermédiaires comparés au meilleur temps ; podium et ancien record dans RaceResult", function()
	local w = world()
	local function solo(speed)
		w.t += 400
		H.ok(w.c:join("1", "fixture", "classic"))
		w.run(w.t + F.cfg.LobbySeconds + 1, 0.1, driver(w, { ["1"] = 0 }))
		local from = #w.sent
		w.run(w.t + 90, 0.1, driver(w, { ["1"] = speed }))
		local cps = {}
		for i = from + 1, #w.sent do
			local m = w.sent[i]
			if m.remote == "RaceState" and m.payload.phase == "event" and m.payload.event.type == "checkpoint" then
				table.insert(cps, m.payload.event)
			end
		end
		return cps, w.lastOf("1", "RaceResult")
	end
	local cps1, res1 = solo(30)
	H.ok(#cps1 >= 1, "points de contrôle franchis")
	for _, e in cps1 do
		H.eq(e.ref, nil, "première course : aucune référence")
	end
	H.eq(res1.previousBest, nil)
	local cps2, res2 = solo(40)
	H.eq(#cps2, #cps1)
	for i, e in cps2 do
		H.ok(e.ref ~= nil and math.abs(e.ref - cps1[i].t) < 1e-6, "référence = temps de la course précédente")
		H.ok(e.delta < 0 and math.abs(e.delta - (e.t - e.ref)) < 0.002, "en avance : écart négatif")
	end
	H.ok(res2.personalBest)
	H.eq(res2.previousBest, res1.time, "ancien record fourni pour afficher l'écart")
	H.ok(res2.podium ~= nil and #res2.podium <= 3)
	-- course plus lente : écart positif, pas de nouveau record, référence conservée
	local cps3, res3 = solo(20)
	H.ok(cps3[1].delta > 0, "en retard : écart positif")
	H.ok(not res3.personalBest)
end)

H.test("bataille : joueur coincé ou tombé hors de l'arène remis à un point d'apparition, sans pénalité ; les autres intacts", function()
	local Recovery = require("../src/ServerScriptService/SnowBattle/Recovery")
	local w = battleWorld()
	w.deps.modules.Recovery = Recovery
	for _, k in { "1", "2", "3", "4" } do
		w.c:join(k, "ffa")
		w.positions[k] = v(0, 1, 0)
		w.t += w.cfg.ActionCooldown + 0.01
	end
	w.run(w.t + w.cfg.LobbySeconds + 1, 0.1)
	local m = select(2, next(w.c.matches))
	H.ok(m ~= nil, "match créé")
	H.ok(m.recovery ~= nil, "filet actif (" .. tostring(w.cfg.Recovery) .. ")")
	w.run(w.t + w.cfg.CountdownSeconds + 1, 0.1)
	H.eq(m.core.phase, "running")
	local spawn1 = w.respawns["1"]
	w.positions["1"] = v(9000, 1, 9000) -- tombé / sorti du terrain
	for _, k in { "2", "3", "4" } do
		w.positions[k] = w.respawns[k] -- restent en place
	end
	local before = 0
	for _, e in w.sent do
		if e.remote == "BattleEvent" and e.payload.type == "recovered" then
			before += 1
		end
	end
	local cfgR = w.cfg.Recovery
	w.run(w.t + cfgR.Seconds + 1, 0.1, function()
		for _, k in { "2", "3", "4" } do
			w.positions[k] = w.respawns[k]
		end
	end)
	local recovered = {}
	for _, e in w.sent do
		if e.remote == "BattleEvent" and e.payload.type == "recovered" then
			table.insert(recovered, e)
		end
	end
	H.eq(#recovered - before, 1, "une seule remise")
	H.eq(recovered[#recovered].key, "1", "envoyée au joueur concerné uniquement")
	H.ok(w.positions["1"] ~= nil and math.abs(w.positions["1"].X) < 5000, "replacé dans l'arène")
	H.ok(spawn1 ~= nil)
	H.ok(m.core.players["1"].alive and m.core.players["1"].hp > 0, "aucune pénalité de vie")
end)

H.test("attribut InRace : posé au départ propre de chaque coureur, retiré à l'arrivée, à l'abandon et à la fin ; jamais avant le départ", function()
	local w = world()
	H.ok(w.c:join("1", "fixture", "classic"))
	w.t += 2
	H.ok(w.c:join("2", "fixture", "classic"))
	w.run(w.t + F.cfg.LobbySeconds + 1, 0.1, driver(w, { ["1"] = 0, ["2"] = 0 }))
	H.eq(w.inRace["1"], nil, "pas pendant le compte à rebours")
	local race = w.c:raceOf("1")
	w.run(race.core.goAt + 0.5, 0.1, driver(w, { ["1"] = 0, ["2"] = 0 }))
	H.eq(w.inRace["1"], true, "posé au signal de départ")
	H.eq(w.inRace["2"], true)
	H.ok(w.c:leave("2"))
	H.eq(w.inRace["2"], false, "abandon")
	w.run(w.t + 80, 0.1, driver(w, { ["1"] = 38 }))
	H.eq(w.inRace["1"], false, "arrivée / fin de course")
end)

H.test("départ différé (ligne en cours de chargement) : pas de faux départ depuis l'ancienne position ; valide seulement pour CETTE course", function()
	local w = world()
	local late = {}
	w.deps.teleport = function(key, pos, _lookAt, opts)
		late[key] = { pos = pos, opts = opts }
		w.positions[key] = nil -- Teleport.isPending : aucune position tant que la ligne se charge
		return "pending"
	end
	w.c:join("1", "fixture", "classic")
	w.t += 2
	w.c:join("2", "fixture", "classic")
	w.positions["1"], w.positions["2"] = v(4000, 0, 0), v(4000, 0, 0)
	w.run(w.t + F.cfg.LobbySeconds, 0.1)
	local race = w.c:raceOf("1")
	H.ok(late["1"].opts.valid() and late["2"].opts.valid(), "valide pendant le compte à rebours")
	w.run(race.core.goAt - F.cfg.CountdownSeconds + Competitions.Teleport.MaxWaitSeconds, 0.1) -- pire cas
	for _, k in { "1", "2" } do
		w.positions[k] = v(4000, 0, 0) -- le client renvoie encore son ancienne position (latence)
		late[k].opts.arrived()
	end
	w.run(w.t + 0.5, 0.1)
	for _, k in { "1", "2" } do
		w.positions[k] = late[k].pos
	end
	w.run(w.t + F.cfg.CountdownSeconds, 0.1)
	for _, k in { "1", "2" } do
		H.eq(race.core:runner(k).falseStart, false)
		H.eq(race.core:runner(k).implausible, 0)
	end
	H.ok(not late["1"].opts.valid(), "course lancée : un déplacement encore en attente ne vaut plus")
	w.c:leave("2")
	H.ok(not late["2"].opts.valid(), "joueur parti")
end)

H.finish("controllers")
