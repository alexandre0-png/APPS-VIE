-- QA ciblée Compétitions (2026-12-16, demandée sur 35a988c6, exécutée sur 6d63017e) : RaceController / BattleController branchés sur le VRAI
-- Progression/init.luau (chargé sous Lune via @lune/luau, game/script/require/task injectés), lui-même branché sur
-- l'EconomyCore réel et la vraie Config (ReasonTable, Rewards, Economy, Products). Aucun module de src/ n'est modifié.
-- Couvre : un versement par joueur classé, txId stables, rejeu -> duplicate, abandon/déconnexion/annulation,
-- minRunSeconds, contre-la-montre solo, plafonds, alias, anti-répétition, passe Double progression sans effet,
-- InMatch, remotes et Validator, records (égalités, DNF, DQ).
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local H = require("./lib/harness")
local F = require("./lib/race_fixture")
local B = require("./lib/battle_fixture")

local Rewards = require("../src/ReplicatedStorage/Config/Rewards")
local EconomyConfig = require("../src/ReplicatedStorage/Config/Economy")
local Products = require("../src/ReplicatedStorage/Config/Products")
local ProgressionConfig = require("../src/ReplicatedStorage/Config/Progression")
local Competitions = require("../src/ReplicatedStorage/Config/Competitions")
local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local LocaleUI = require("../src/ReplicatedStorage/Config/LocaleUI")

local Payout = require("../src/ServerScriptService/Progression/Payout")
local Hints = require("../src/ServerScriptService/Progression/Hints")
local UIConfig = require("../src/ReplicatedStorage/Config/UI")
local Multipliers = require("../src/ServerScriptService/Progression/Multipliers")
local Adapter = require("../src/ServerScriptService/Progression/Adapter")
local Access = require("../src/ServerScriptService/Progression/Access")
local ProgressionCore = require("../src/ServerScriptService/Progression/ProgressionCore")
local ReasonTable = require("../src/ServerScriptService/Economy/ReasonTable")
local EconomyCore = require("../src/ServerScriptService/Economy/EconomyCore")
local GamePassCore = require("../src/ServerScriptService/Boutique/GamePassCore")
local Validator = require("../src/ServerScriptService/RemoteRouter/Validator")
local Plausibility = require("../src/ServerScriptService/AntiExploit/Plausibility")

local RaceController = require("../src/ServerScriptService/Competitions/RaceController")
local RaceCore = require("../src/ServerScriptService/Competitions/RaceCore")
local TrackValidator = require("../src/ServerScriptService/Competitions/TrackValidator")
local RaceRewards = require("../src/ServerScriptService/Competitions/RaceRewards")
local RewardBridge = require("../src/ServerScriptService/Competitions/RewardBridge")
local Records = require("../src/ServerScriptService/Competitions/Records")
local BattleController = require("../src/ServerScriptService/SnowBattle/BattleController")
local BattleCore = require("../src/ServerScriptService/SnowBattle/BattleCore")
local BattleRewards = require("../src/ServerScriptService/SnowBattle/BattleRewards")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local reasons = ReasonTable.build(EconomyConfig, Rewards, Products)
local MIN_RUN = EconomyConfig.AntiFarm.minRunSeconds
local DAY = 20000 * 86400
local v = F.v

local function deepCopy(t)
	if type(t) ~= "table" then
		return t
	end
	local o = {}
	for k, val in t do
		o[k] = deepCopy(val)
	end
	return o
end

----------------------------------------------------------------------------------------------------
-- Chaîne réelle : Progression (init.luau) -> EconomyCore (vraie Config), plusieurs joueurs
----------------------------------------------------------------------------------------------------
local function allPassesMultiplier()
	local owned = {}
	for key, pass in Products.GamePasses do
		owned[key] = table.clone(pass)
		owned[key].id = 1 -- ids fictifs : le joueur possède tous les passes
	end
	local c = H.clock(0)
	local gp = GamePassCore.new({
		passes = owned,
		ownsAsync = function()
			return true
		end,
		now = c.now,
		wait = c.wait,
		maxMultiplier = EconomyConfig.MaxMultiplier,
	})
	return function(player, currency, activity)
		return gp:multiplier(player.UserId, currency, activity)
	end
end

local function chain(opts)
	opts = opts or {}
	local function node(mod)
		return { __mod = mod }
	end
	local RS = {
		Config = { Progression = node(ProgressionConfig), Rewards = node(Rewards), Economy = node(EconomyConfig), UI = node(UIConfig) },
		Remotes = { Definitions = node(Defs) },
	}
	local env = {
		game = {
			GetService = function(_, name)
				if name == "Players" then
					return { PlayerRemoving = { Connect = function() end } }
				end
				return RS
			end,
		},
		task = {
			wait = function()
				assert(coroutine.isyieldable(), "task.wait hors fil : verrou par joueur tenu")
				coroutine.yield()
			end,
		},
		script = {
			Access = node(Access),
			Adapter = node(Adapter),
			Payout = node(Payout),
			Hints = node(Hints),
			Multipliers = node(Multipliers),
			ProgressionCore = node(ProgressionCore),
		},
		require = function(n)
			return n.__mod
		end,
	}
	local P = luau.load(fs.readFile(ROOT .. "/ServerScriptService/Progression/init.luau"), { debugName = "Progression", environment = env })()
	local ch = { P = P, store = {}, data = {}, grants = {}, missions = {}, reports = {}, players = {} }
	local clock = { t = DAY + 3600 }
	local function section(key, name)
		ch.store[key] = ch.store[key] or {
			wallet = table.clone(EconomyConfig.StartingBalances),
			economy = { daily = { day = math.floor(clock.t / 86400) }, recentTx = {}, journal = {} },
		}
		return ch.store[key][name]
	end
	local core = EconomyCore.new({
		config = EconomyConfig,
		reasons = reasons,
		rewards = Rewards,
		lookup = ReasonTable.lookup,
		now = function()
			return clock.t
		end,
		access = {
			get = function(key, name)
				local s = section(key, name)
				return s and table.clone(s)
			end,
			mutate = function(key, name, fn)
				return pcall(fn, section(key, name))
			end,
		},
	})
	P.init({
		playerData = {
			isLoaded = function()
				return true
			end,
			get = function(player, name)
				local d = ch.data[player.UserId] or {}
				return deepCopy(d[name])
			end,
			update = function(player, name, fn)
				ch.data[player.UserId] = ch.data[player.UserId] or {}
				local d = ch.data[player.UserId]
				d[name] = d[name] or {}
				fn(d[name])
				return true
			end,
		},
		economy = {
			grant = function(player, reason, amounts, o)
				local key = tostring(player.UserId)
				local r = core:grant(key, reason, amounts, o)
				table.insert(ch.grants, { key = key, reason = reason, amounts = table.clone(amounts), txId = o and o.txId, r = r })
				return r
			end,
			getBalance = function(player)
				local s = ch.store[tostring(player.UserId)]
				return s and table.clone(s.wallet) or { xp = 0, reputation = 0 }
			end,
		},
		missions = {
			report = function(player, event, payload)
				table.insert(ch.missions, { key = tostring(player.UserId), event = event, payload = payload })
			end,
		},
		multiplier = opts.multiplier,
	})
	function ch.player(key)
		ch.players[key] = ch.players[key] or { UserId = tonumber(key), Parent = {} }
		return ch.players[key]
	end
	ch.progression = {
		reportPlan = function(player, plan, ctx)
			table.insert(ch.reports, { key = tostring(player.UserId), plan = plan, ctx = ctx })
			return P.reportPlan(player, plan, ctx)
		end,
	}
	function ch.reportsOf(key)
		local out = {}
		for _, r in ch.reports do
			if r.key == key then
				table.insert(out, r)
			end
		end
		return out
	end
	function ch.credited(key, reason)
		local out = {}
		for _, g in ch.grants do
			if g.key == key and g.reason == reason and g.r.ok and not g.r.duplicate then
				table.insert(out, g)
			end
		end
		return out
	end
	function ch.wallet(key)
		local s = ch.store[key]
		return s and table.clone(s.wallet) or {}
	end
	return ch
end

-- Tous les versements effectifs sont sous le plafond par versement de leur raison et jamais tronqués (jour neuf).
local function assertCaps(ch)
	for _, g in ch.grants do
		H.ok(g.r.ok, string.format("grant %s refusé : %s", g.reason, tostring(g.r.err)))
		local caps = reasons[g.reason] and reasons[g.reason].maxPerGrant
		H.ok(caps, "raison inconnue " .. g.reason)
		for currency, n in g.amounts do
			H.ok(caps[currency] ~= nil and n <= caps[currency], string.format("%s %s=%d plafond=%s", g.reason, currency, n, tostring(caps[currency])))
		end
		H.eq(g.r.truncated, false, "tronqué " .. g.reason)
	end
end

----------------------------------------------------------------------------------------------------
-- Course : RaceController réel + chaîne réelle
----------------------------------------------------------------------------------------------------
local function raceWorld(ch, opts)
	opts = opts or {}
	local w = { t = 1000000, sent = {}, books = {}, positions = {}, override = {} }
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
			return nil -- comme le service réel : discipline par défaut du Bridge
		end,
		send = function(key, remote, payload)
			table.insert(w.sent, { key = key, remote = remote, payload = payload })
		end,
		recordsUpdate = function(key, fn)
			w.books[key] = w.books[key] or {}
			fn(w.books[key])
			return true
		end,
		playerOf = function(key)
			return if w.gone and w.gone[key] then nil else ch.player(key)
		end,
		progression = ch.progression,
	}
	w.c = RaceController.new(w.deps)
	w.speeds = {}
	function w.drive(t)
		for key, speed in w.speeds do
			local race = w.c:raceOf(key)
			if w.override[key] then
				w.positions[key] = w.override[key](t)
			elseif race and race.core.goAt then
				local r = race.core:runner(key)
				w.positions[key] = F.posAt(math.clamp((t - (r.startAt or race.core.goAt)) * speed, 0, 950))
			else
				w.positions[key] = F.posAt(0)
			end
		end
	end
	function w.run(untilT, dt)
		while w.t < untilT do
			w.t += dt or 0.1
			w.drive(w.t)
			w.c:tick(w.t)
		end
	end
	function w.all(key, remote)
		local out = {}
		for _, s in w.sent do
			if s.key == key and s.remote == remote then
				table.insert(out, s.payload)
			end
		end
		return out
	end
	function w.last(key, remote)
		local l = w.all(key, remote)
		return l[#l]
	end
	-- Inscrit les clés (cooldown respecté), attend le lobby puis court aux vitesses données.
	function w.race(mode, speeds, dur)
		for key in speeds do
			w.speeds[key] = 0
		end
		local keys = {}
		for key in speeds do
			table.insert(keys, key)
		end
		table.sort(keys)
		for _, key in keys do
			w.t += F.cfg.ActionCooldown + 0.01
			assert(w.c:join(key, "fixture", mode))
		end
		if not F.cfg.ModeRules[mode].solo then
			w.run(w.t + F.cfg.LobbySeconds + 0.5, 0.1)
		end
		for key, s in speeds do
			w.speeds[key] = s
		end
		w.run(w.t + (dur or 90), 0.1)
	end
	return w
end

H.test("course classique 3 joueurs : reportPlan une fois par classé, txId uniques, versé dans les plafonds", function()
	local ch = chain()
	local w = raceWorld(ch)
	w.race("classic", { ["1"] = 40, ["2"] = 36, ["3"] = 33 })
	H.eq(w.c:raceOf("1"), nil, "course nettoyée")
	local seen = {}
	for _, key in { "1", "2", "3" } do
		local rs = ch.reportsOf(key)
		H.eq(#rs, 1, "un seul reportPlan pour " .. key)
		local res = w.last(key, "RaceResult")
		H.eq(rs[1].plan.txId, "race:" .. res.raceId .. ":" .. key, "txId stable")
		H.ok(not seen[rs[1].plan.txId], "txId unique")
		seen[rs[1].plan.txId] = true
		H.eq(rs[1].ctx.content, "fixture:classic")
		H.eq(rs[1].ctx.discipline, Competitions.Bridge.DefaultDiscipline)
		H.eq(#ch.credited(key, "race"), 1, "un seul crédit race pour " .. key)
		H.ok(res.reward, "reward annoncé")
	end
	H.eq(ch.reportsOf("1")[1].plan.result, "win")
	H.eq(ch.reportsOf("3")[1].plan.result, "podium")
	H.eq(ch.wallet("1").tokens, Rewards.Activities.race.tokens.win, "jetons de victoire")
	H.eq(ch.wallet("2").tokens, Rewards.Activities.race.tokens.podium, "jetons de podium")
	assertCaps(ch)
	local ev = 0
	for _, m in ch.missions do
		if m.event == "race_finished" then
			ev += 1
		end
	end
	H.eq(ev, 3, "un événement de mission par classé")
end)

H.test("rejouer la fin : même plan -> duplicate, aucun 2e crédit, aucune mission ; ticks suivants sans appel", function()
	local ch = chain()
	local w = raceWorld(ch)
	w.race("classic", { ["1"] = 40, ["2"] = 36 })
	local before = ch.wallet("1")
	local nMissions, nGrants = #ch.missions, #ch.grants
	local r = ch.reportsOf("1")[1]
	local again = ch.P.reportPlan(ch.player("1"), r.plan, r.ctx)
	H.ok(again.ok and again.duplicate, "duplicate attendu")
	H.eq(#ch.missions, nMissions, "pas de mission rejouée")
	H.eq(#ch.grants, nGrants + 1, "un seul grant tenté (principal), rejeté en doublon")
	for c, n in before do
		H.eq(ch.wallet("1")[c], n, "solde inchangé " .. c)
	end
	local nReports = #ch.reports
	w.run(w.t + 30, 0.1)
	H.eq(#ch.reports, nReports, "aucun appel après nettoyage")
end)

H.test("abandon en course, déconnexion après l'arrivée, lobby annulé : aucun versement", function()
	local ch = chain()
	local w = raceWorld(ch)
	w.gone = {}
	w.speeds["1"], w.speeds["2"], w.speeds["3"], w.speeds["4"] = 0, 0, 0, 0
	for _, k in { "1", "2", "3", "4" } do
		w.t += 2
		assert(w.c:join(k, "fixture", "classic"))
	end
	w.run(w.t + F.cfg.LobbySeconds + 0.5, 0.1)
	w.speeds["1"], w.speeds["2"], w.speeds["3"], w.speeds["4"] = 40, 30, 38, 15 -- 4 encore en course (≈ 60 s)
	w.run(w.t + 12, 0.1)
	H.ok(w.c:requestLeave("2"), "abandon volontaire")
	w.run(w.t + 20, 0.1) -- 3 est arrivé (≈ 24 s après le départ), 4 roule encore : course ouverte
	local race = w.c:raceOf("1")
	H.ok(race and race.core.phase == "running", "course encore ouverte")
	H.eq(race.core:runner("3").status, "finished", "3 arrivé")
	-- 3 se déconnecte après l'arrivée (service : leave puis playersByKey[key] = nil)
	w.c:leave("3")
	w.gone["3"] = true
	w.run(w.t + 90, 0.1)
	H.eq(#ch.reportsOf("2"), 0, "abandon : aucun appel")
	H.eq(w.last("2", "RaceState").phase, "left", "abandon : l'écran du partant est fermé")
	H.eq(w.last("2", "RaceResult"), nil, "abandon : aucun résultat tardif (il est peut-être dans une autre épreuve)")
	H.eq(#ch.reportsOf("3"), 0, "déconnecté : aucun appel (joueur introuvable)")
	H.eq(#ch.credited("3", "race"), 0)
	H.eq(#ch.reportsOf("1"), 1)
	H.eq(#ch.reportsOf("4"), 1)
	-- cross : 2 coureurs minimum ; un seul inscrit -> annulée
	local ch2 = chain()
	local w2 = raceWorld(ch2)
	w2.speeds["9"] = 0
	assert(w2.c:join("9", "fixture", "cross"))
	w2.run(w2.t + F.cfg.LobbySeconds + 2, 0.1)
	H.eq(w2.last("9", "RaceState").phase, "cancelled")
	H.eq(#ch2.reports, 0)
	H.eq(w2.c:raceOf("9"), nil)
end)

H.test("minRunSeconds : bornes de RewardBridge et rejet final par Progression (NaN)", function()
	local track = { id = "t", difficulty = "blue" }
	local ctx = { track = track, mode = "classic", minRunSeconds = MIN_RUN, bridge = Competitions.Bridge }
	H.ok(RewardBridge.raceContext({ status = "finished", rawTime = MIN_RUN }, ctx), "égal au seuil accepté")
	H.eq(select(2, RewardBridge.raceContext({ status = "finished", rawTime = MIN_RUN - 0.001 }, ctx)), "too_short")
	H.eq(select(2, RewardBridge.raceContext({ status = "dq", rawTime = 50 }, ctx)), "not_finished")
	H.eq(select(2, RewardBridge.raceContext({ status = "finished" }, ctx)), "not_finished")
	local bctx = { mode = "ffa", matchId = "b1", minRunSeconds = MIN_RUN, bridge = Competitions.Bridge }
	H.eq(select(2, RewardBridge.battleContext({ activeSeconds = MIN_RUN - 0.1, score = 0 }, bctx)), "too_short")
	-- NaN passe le pont (NaN < seuil est faux) mais Progression refuse : défense en profondeur effective
	local nanCtx = RewardBridge.raceContext({ status = "finished", rawTime = 0 / 0 }, ctx)
	local ch = chain()
	local r = ch.P.reportPlan(ch.player("1"), { rewardKey = "race", quality = 1, txId = "race:x:1" }, nanCtx)
	H.eq(r.ok, false)
	H.eq(r.err, "too_short")
	H.eq(#ch.grants, 0)
	-- course réelle trop courte (≈ 9,5 s) : aucun appel
	local w = raceWorld(ch)
	w.race("time_trial", { ["5"] = 95 }, 40)
	H.eq(w.last("5", "RaceResult").status, "finished")
	H.eq(#ch.reportsOf("5"), 0, "aucun appel sous minRunSeconds")
end)

H.test("contre-la-montre seul : un versement, sans rang, qualité <= SoloQualityCap, délai solo puis dégressif", function()
	local ch = chain()
	local w = raceWorld(ch)
	w.race("time_trial", { ["1"] = 40 }, 40)
	local rs = ch.reportsOf("1")
	H.eq(#rs, 1)
	H.eq(rs[1].plan.rank, nil, "solo : pas de rang")
	H.eq(rs[1].plan.result, "finish")
	H.ok(rs[1].plan.quality <= F.cfg.Reward.SoloQualityCap)
	H.eq(w.last("1", "RaceResult").runners, 1)
	local first = ch.credited("1", "race")[1].r.granted.coins
	w.race("time_trial", { ["1"] = 40 }, 40) -- même temps, dans la fenêtre : bloqué avant Progression
	H.eq(#ch.reportsOf("1"), 1, "délai solo")
	w.t += F.cfg.Reward.SoloCooldownSeconds
	w.race("time_trial", { ["1"] = 40 }, 40)
	H.eq(#ch.reportsOf("1"), 2, "après le délai")
	local second = ch.credited("1", "race")[2].r.granted.coins
	H.ok(second < first, string.format("anti-répétition même contenu : %d < %d", second, first))
	assertCaps(ch)
end)

H.test("anti-répétition sur le même contenu (course multi) : 1 puis 0,8, premières fois une seule fois", function()
	local ch = chain()
	local w = raceWorld(ch)
	-- 3 coureurs : un peloton de moins de MinFieldForPodium est traité comme solo (voir RaceRewards)
	w.race("classic", { ["1"] = 40, ["2"] = 36, ["3"] = 33 })
	w.race("classic", { ["1"] = 40, ["2"] = 36, ["3"] = 33 })
	local g = ch.credited("1", "race")
	H.eq(#g, 2)
	H.eq(#ch.credited("1", "first_time"), 1, "premières fois une seule fois")
	local base1, base2 = g[1].amounts.coins, g[2].amounts.coins
	H.eq(base2, math.floor(base1 * EconomyConfig.AntiFarm.repeatMultiplier[2] + 0.5), "x0,8")
	H.ok(g[1].txId ~= g[2].txId, "txId distinct par course")
end)

H.test("alias race_podium / battle_win acceptés par le vrai reportPlan ; clé inconnue refusée", function()
	local ch = chain()
	local ctx = { content = "fixture:classic", durationSec = 40, difficultyColor = "blue", discipline = "ski", trackId = "fixture" }
	local r1 = ch.P.reportPlan(ch.player("1"), { rewardKey = "race_podium", quality = 1, rank = 2, podium = true, txId = "a:1" }, ctx)
	H.ok(r1.ok, tostring(r1.err))
	H.eq(ch.grants[1].reason, "race")
	local r2 = ch.P.reportPlan(ch.player("1"), { rewardKey = "battle_win", quality = 1, win = true, txId = "a:2" }, {
		content = "match:b9",
		durationSec = 70,
		discipline = "ski",
	})
	H.ok(r2.ok, tostring(r2.err))
	H.eq(ch.credited("1", "battle")[1].reason, "battle")
	local r3 = ch.P.reportPlan(ch.player("1"), { rewardKey = "drift", quality = 1, txId = "a:3" }, ctx)
	H.eq(r3.err, "unknown_activity")
	assertCaps(ch)
end)

H.test("Double progression possédé : AUCUN effet sur course (versements identiques), effet sur descente", function()
	local function play(mult)
		local ch = chain({ multiplier = mult })
		local w = raceWorld(ch)
		w.race("classic", { ["1"] = 40, ["2"] = 36, ["3"] = 33 })
		return ch
	end
	local mult = allPassesMultiplier()
	local a, b = play(nil), play(mult)
	for _, key in { "1", "2", "3" } do
		for _, c in { "coins", "xp", "tokens", "reputation" } do
			H.eq(b.wallet(key)[c], a.wallet(key)[c], key .. " " .. c)
		end
	end
	-- contrôle : le passe agit bien sur la descente (sinon le test ci-dessus ne prouverait rien)
	local d = b.P.reportActivity(b.player("1"), { activity = "descent", difficulty = 0.3, factor = 1, result = "finish", content = "d:1", durationSec = 60 })
	local d0 = a.P.reportActivity(a.player("1"), { activity = "descent", difficulty = 0.3, factor = 1, result = "finish", content = "d:1", durationSec = 60 })
	H.ok(d.ok and d0.ok)
	H.ok(d.granted.xp > d0.granted.xp, "XP x2 en descente avec le passe")
end)

-- Rejeu concurrent de la fin : Heartbeat relance tick à chaque image ; si reportPlan cède la main (verrou par joueur
-- tenu par un autre rapport, ex. descente dont UserOwnsGamePassAsync attend), la course reste dans `races` en phase
-- « closed » et finalize est relancé par chaque tick suivant.
H.test("finalize non ré-entrant si reportPlan cède : reportPlan/RaceResult/records rejoués à chaque tick", function()
	local hold = true
	local ch = chain({
		multiplier = function(_, _, activity)
			while activity == "descent" and hold do
				coroutine.yield() -- GamePassCore:owns -> UserOwnsGamePassAsync en attente
			end
			return 1
		end,
	})
	local w = raceWorld(ch)
	local descent = coroutine.create(function()
		return ch.P.reportActivity(ch.player("1"), { activity = "descent", difficulty = 0.3, factor = 1, result = "finish", content = "d:1", durationSec = 60 })
	end)
	coroutine.resume(descent) -- tient le verrou du joueur 1
	w.speeds["1"] = 0
	assert(w.c:join("1", "fixture", "time_trial"))
	w.speeds["1"] = 40
	local pending = {}
	while #pending < 6 and w.t < 1000000 + 120 do
		w.t += 0.1
		w.drive(w.t)
		local co = coroutine.create(function()
			w.c:tick(w.t)
		end)
		local ok, err = coroutine.resume(co)
		assert(ok, err)
		if coroutine.status(co) == "suspended" then
			table.insert(pending, co)
		end
	end
	hold = false
	for _ = 1, 50 do
		coroutine.resume(descent)
		for _, co in pending do
			if coroutine.status(co) == "suspended" then
				coroutine.resume(co)
			end
		end
	end
	H.eq(#ch.credited("1", "race"), 1, "crédit unique (txId)") -- protégé par Economy
	local nResult, nReport = #w.all("1", "RaceResult"), #ch.reportsOf("1")
	H.ok(
		nResult == 1 and nReport == 1 and w.c.stats.finished == 1,
		string.format("finalize x%d : RaceResult x%d, reportPlan x%d (crédit unique grâce au txId)", w.c.stats.finished, nResult, nReport)
	)
end)

----------------------------------------------------------------------------------------------------
-- Bataille : BattleController réel + chaîne réelle
----------------------------------------------------------------------------------------------------
local function battleWorld(ch, timeLimit)
	local cfg = table.clone(B.cfg)
	cfg.ModeRules = table.clone(B.cfg.ModeRules)
	cfg.ModeRules.ffa = table.clone(B.cfg.ModeRules.ffa)
	cfg.ModeRules.ffa.timeLimit = timeLimit or 70
	cfg.Arenas = { { id = "a1", modes = { "ffa" }, spawns = { v(0, 1, 0), v(50, 1, 0), v(0, 1, 50), v(50, 1, 50) } } }
	local w = { t = 2000000, sent = {}, positions = {}, inMatch = {}, inMatchLog = {}, cfg = cfg, gone = {} }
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
			return 3
		end,
		discipline = function()
			return nil
		end,
		send = function(key, remote, payload)
			table.insert(w.sent, { key = key, remote = remote, payload = payload })
		end,
		playerOf = function(key)
			return if w.gone[key] then nil else ch.player(key)
		end,
		raycast = B.raycaster(nil),
		setInMatch = function(key, value)
			w.inMatch[key] = value
			table.insert(w.inMatchLog, { key = key, value = value })
		end,
		respawn = function(key, pos)
			w.positions[key] = pos
		end,
		progression = ch.progression,
	}
	w.c = BattleController.new(w.deps)
	-- Inscrit, laisse le lobby se remplir puis joue jusqu'à la fin : joueurs éloignés, un tir vers le ciel toutes les 5 s.
	function w.play(keys, hook)
		for _, k in keys do
			assert(w.c:join(k, "ffa"))
			w.t += cfg.ActionCooldown + 0.01
		end
		while next(w.c.matches) == nil and w.t < 2000000 + 200 do
			w.t += 0.1
			w.c:tick(w.t)
		end
		w.match = select(2, next(w.c.matches))
		local nextThrow = {}
		local stop = w.t + cfg.CountdownSeconds + cfg.ModeRules.ffa.timeLimit + 5
		while w.t < stop do
			w.t += 0.05
			for i, k in keys do
				if w.c.byPlayer[k] then
					w.positions[k] = v(1000 + i * 300, 1, 1000)
					if w.t >= (nextThrow[k] or 0) then
						local ok = w.c:throw(k, v(0, 1, 0), 0.5)
						nextThrow[k] = w.t + (if ok then 5 else 0.6)
					end
				end
			end
			if hook then
				hook(w.t)
			end
			w.c:tick(w.t)
		end
	end
	return w
end

H.test("bataille 4 joueurs : reportPlan une fois chacun, txId battle:<match>:<clé>, plafonds, rejeu = duplicate", function()
	local ch = chain()
	local w = battleWorld(ch)
	w.play({ "1", "2", "3", "4" })
	H.eq(next(w.c.matches), nil, "match nettoyé")
	local seen = {}
	for _, k in { "1", "2", "3", "4" } do
		local rs = ch.reportsOf(k)
		H.eq(#rs, 1, "un appel pour " .. k)
		H.eq(rs[1].plan.txId, "battle:" .. w.match.id .. ":" .. k)
		H.ok(not seen[rs[1].plan.txId])
		seen[rs[1].plan.txId] = true
		H.ok(string.find(rs[1].ctx.content, "^battle:ffa:") ~= nil, "contenu stable mode + arène : " .. rs[1].ctx.content)
		H.ok(rs[1].ctx.durationSec >= MIN_RUN)
		H.eq(#ch.credited(k, "battle"), 1)
	end
	assertCaps(ch)
	local nGrants, before = #ch.grants, ch.wallet("1")
	local r = ch.reportsOf("1")[1]
	local again = ch.P.reportPlan(ch.player("1"), r.plan, r.ctx)
	H.ok(again.ok and again.duplicate, "duplicate")
	H.eq(#ch.grants, nGrants + 1)
	H.eq(ch.wallet("1").coins, before.coins)
	-- état anti-farm : l'id de match n'est jamais mémorisé (seenC)
	local af = ch.data[1].progression.af
	for k in af.seenC do
		H.ok(string.sub(k, 1, 6) ~= "match:", "seenC contient " .. k)
	end
end)

H.test("bataille : InMatch posé à l'entrée, retiré au départ en cours et à la fin ; partant non récompensé", function()
	local ch = chain()
	local w = battleWorld(ch)
	local checked = false
	local leaveAt
	w.play({ "1", "2", "3", "4" }, function(t)
		if not checked and w.match and w.match.core.phase == "running" then
			checked = true
			for _, k in { "1", "2", "3", "4" } do
				H.eq(w.inMatch[k], true, "InMatch " .. k)
			end
			leaveAt = t + 20
		end
		if leaveAt and t >= leaveAt then
			leaveAt = nil
			H.ok(w.c:requestLeave("4"))
			H.eq(w.inMatch["4"], false, "InMatch retiré au départ")
			H.eq(w.inMatch["1"], true, "les autres restent en match")
			w.gone["4"] = true
		end
	end)
	H.ok(checked)
	for _, k in { "1", "2", "3" } do
		H.eq(w.inMatch[k], false, "InMatch retiré à la fin " .. k)
		H.eq(#ch.reportsOf(k), 1)
	end
	H.eq(#ch.reportsOf("4"), 0, "partant : aucun appel")
	-- file d'attente seule : jamais d'InMatch
	local w2 = battleWorld(chain())
	assert(w2.c:join("7", "ffa"))
	H.ok(w2.c:leave("7"))
	H.eq(#w2.inMatchLog, 0, "aucun InMatch pour une file quittée")
end)

H.test("bataille avortée (joueurs partis) : aucun versement, InMatch retiré", function()
	local ch = chain()
	local w = battleWorld(ch)
	local left = false
	w.play({ "1", "2", "3" }, function()
		if not left and w.match and w.match.core.phase == "running" then
			left = true
			w.c:leave("2")
			w.c:leave("3")
		end
	end)
	H.ok(left)
	H.eq(#ch.reports, 0, "aucun reportPlan")
	H.eq(#ch.grants, 0)
	H.eq(w.inMatch["1"], false)
	local ended
	for _, s in w.sent do
		if s.key == "1" and s.remote == "BattleState" and s.payload.phase == "ended" then
			ended = s.payload
		end
	end
	H.ok(ended and ended.aborted and ended.reward == false)
end)

H.test("Double progression possédé : AUCUN effet sur la bataille", function()
	local a, b = chain(), chain({ multiplier = allPassesMultiplier() })
	battleWorld(a).play({ "1", "2", "3", "4" })
	battleWorld(b).play({ "1", "2", "3", "4" })
	for _, k in { "1", "2", "3", "4" } do
		for _, c in { "coins", "xp", "tokens", "reputation" } do
			H.eq(b.wallet(k)[c], a.wallet(k)[c], k .. " " .. c)
		end
	end
end)

----------------------------------------------------------------------------------------------------
-- Arènes NoGlide, remotes, Validator, textes d'erreur
----------------------------------------------------------------------------------------------------
H.test("arène NoGlide : boîte englobante invisible (SnowBattle/init.luau tagArena) contenant un joueur debout sur le sol", function()
	-- Sol 100 x 1 x 100 centré en y = 0 : la boîte taguée couvre [-0,5 ; -0,5 + 1 + NoGlideHeadroom] ; le
	-- HumanoidRootPart (≈ 3,5 studs) y est DANS ; un point hors de l'emprise horizontale n'y est pas.
	local headroom = Competitions.Battle.NoGlideHeadroom
	local height = 1 + headroom
	local centerY = -0.5 + height / 2
	local boxSize = { X = 100, Y = height, Z = 100 }
	H.ok(Plausibility.insideBox({ X = 0, Y = 3.5 - centerY, Z = 0 }, boxSize), "joueur sur le sol : dans la zone NoGlide")
	H.ok(Plausibility.insideBox({ X = 49, Y = 30 - centerY, Z = -49 }, boxSize), "joueur en saut au-dessus de l'arène")
	H.ok(not Plausibility.insideBox({ X = 80, Y = 3.5 - centerY, Z = 0 }, boxSize), "hors de l'emprise de l'arène")
end)

local function vec(x, y, z)
	return { __vec = true, X = x, Y = y, Z = z, Magnitude = math.sqrt(x * x + y * y + z * z) }
end
local function typeOf(val)
	return if type(val) == "table" and val.__vec then "Vector3" else type(val)
end
local function check(name, ...)
	local n = select("#", ...)
	return Validator.checkArgs(Defs.Definitions[name].args, { ... }, n, typeOf)
end

H.test("Validator : ThrowSnowball (NaN, inf, magnitude, charge, arguments) et RaceJoin/BattleJoin", function()
	local N = Defs.Names
	H.ok(check(N.ThrowSnowball, vec(0, 0, 1), 0.5))
	H.ok(not check(N.ThrowSnowball, vec(0 / 0, 0, 1), 0.5), "NaN")
	H.ok(not check(N.ThrowSnowball, vec(math.huge, 0, 0), 0.5), "inf")
	H.ok(not check(N.ThrowSnowball, vec(0, 0, 2), 0.5), "magnitude 2")
	H.ok(not check(N.ThrowSnowball, vec(0, 0, 1), 0 / 0), "charge NaN")
	H.ok(not check(N.ThrowSnowball, vec(0, 0, 1), -0.01), "charge < 0")
	H.ok(not check(N.ThrowSnowball, vec(0, 0, 1), 1.01), "charge > 1")
	H.ok(not check(N.ThrowSnowball, vec(0, 0, 1), 0.5, 1), "argument en trop")
	H.ok(not check(N.ThrowSnowball, { X = 0, Y = 0, Z = 1 }, 0.5), "table non Vector3")
	H.ok(not check(N.ThrowSnowball, vec(0, 0, 1)), "charge manquante")
	H.ok(check(N.RaceJoin, "piste_inconnue", "classic"), "piste inconnue : forme valide, rejet par le contrôleur")
	H.ok(not check(N.RaceJoin, "fixture", "drift"), "mode hors enum")
	H.ok(not check(N.RaceJoin, string.rep("a", 49), "classic"), "id trop long")
	H.ok(not check(N.RaceJoin, "\255\254", "classic"), "UTF-8 invalide")
	H.ok(not check(N.RaceJoin, 12, "classic"), "nombre")
	H.ok(not check(N.BattleJoin, "rodeo"), "mode bataille hors enum")
	H.ok(not check(N.RaceLeave, 1), "RaceLeave sans argument")
	-- enums du schéma = modes réels de la Config
	local function same(a, b)
		local s = {}
		for _, x in a do
			s[x] = true
		end
		for _, x in b do
			if not s[x] then
				return false
			end
		end
		return #a == #b
	end
	H.ok(same(Defs.Definitions[N.RaceJoin].args[2].enum, Competitions.Race.Modes), "enum RaceJoin = Race.Modes")
	H.ok(same(Defs.Definitions[N.BattleJoin].args[1].enum, Competitions.Battle.Modes), "enum BattleJoin = Battle.Modes")
	-- piste inconnue au contrôleur
	local w = raceWorld(chain())
	local ok, err = w.c:join("1", "piste_inconnue", "classic")
	H.ok(not ok)
	H.eq(err, RaceController.Errors.UnknownTrack)
end)

H.test("remotes Compétitions : chaque c2s a exactement un gestionnaire dans Competitions/SnowBattle", function()
	local N = Defs.Names
	local src = fs.readFile(ROOT .. "/ServerScriptService/Competitions/init.luau") .. fs.readFile(ROOT .. "/ServerScriptService/SnowBattle/init.luau")
	for _, name in { N.RaceJoin, N.RaceLeave, N.BattleJoin, N.BattleLeave, N.ThrowSnowball } do
		local d = Defs.Definitions[name]
		H.eq(d.direction, "c2s", name)
		H.eq(d.kind, "Event", name)
		local count = 0
		for _ in string.gmatch(src, "router%.on%(Names%." .. name .. ",") do
			count += 1
		end
		H.eq(count, 1, "gestionnaire " .. name)
	end
	-- les records ne viennent que de RaceController (temps serveur) : aucun autre appel de Records.submit
	local function scan(dir, out)
		for _, e in fs.readDir(dir) do
			local p = dir .. "/" .. e
			if fs.isDir(p) then
				scan(p, out)
			elseif string.match(e, "%.luau$") and e ~= "Records.luau" and string.find(fs.readFile(p), "Records.submit(", 1, true) then
				table.insert(out, e)
			end
		end
		return out
	end
	local users = scan(ROOT, {})
	H.eq(#users, 1, "Records.submit appelé dans : " .. table.concat(users, ", "))
	H.eq(users[1], "RaceController.luau")
	-- aucune remote c2s de course ne transporte de nombre (temps, position)
	for _, name in { N.RaceJoin, N.RaceLeave } do
		for _, a in Defs.Definitions[name].args do
			H.ok(a.type == "string", name .. " transporte un " .. a.type)
		end
	end
end)

H.test("Notify race.error.* / battle.error.* : chaque code d'erreur a sa clé Locale (sinon le client ignore le message)", function()
	Locale.merge(LocaleUI)
	local missing = {}
	for _, e in RaceController.Errors do
		if not Locale.Strings["race.error." .. e] then
			table.insert(missing, "race.error." .. e)
		end
	end
	for _, e in BattleController.Errors do
		if not Locale.Strings["battle.error." .. e] then
			table.insert(missing, "battle.error." .. e)
		end
	end
	H.eq(#missing, 0, "clés manquantes : " .. table.concat(missing, ", "))
end)

----------------------------------------------------------------------------------------------------
-- Records : temps serveur, égalités, DNF, DQ
----------------------------------------------------------------------------------------------------
H.test("records : égalité exacte = même rang et record pour chacun ; DNF et DQ sans record ni versement", function()
	local ch = chain()
	local w = raceWorld(ch)
	-- 1 et 2 à vitesse identique (même temps serveur), 3 téléporté (DQ), 4 immobile (DNF à la clôture)
	local tele = 0
	w.override["3"] = function()
		tele += 1
		return F.posAt((tele % 2) * 400 + 10)
	end
	w.race("classic", { ["1"] = 40, ["2"] = 40, ["3"] = 40, ["4"] = 0 }, 100)
	local r1, r2, r3, r4 = w.last("1", "RaceResult"), w.last("2", "RaceResult"), w.last("3", "RaceResult"), w.last("4", "RaceResult")
	H.eq(r1.time, r2.time, "temps identiques")
	H.eq(r1.rank, 1)
	H.eq(r2.rank, 1, "égalité : même rang")
	H.ok(r1.personalBest and r2.personalBest)
	H.eq(w.books["1"]["fixture:classic"].best, r1.time, "record = temps serveur")
	H.eq(r3.status, "dq")
	H.eq(r4.status, "dnf")
	H.eq(r3.rank, nil)
	H.eq(r4.rank, nil)
	H.eq(w.books["3"], nil, "DQ : aucun record")
	H.eq(w.books["4"], nil, "DNF : aucun record")
	H.eq(#ch.reportsOf("3"), 0)
	H.eq(#ch.reportsOf("4"), 0)
	H.eq(#ch.reportsOf("1"), 1)
	H.eq(#ch.reportsOf("2"), 1)
	-- classement jour : égalité départagée par clé, pas d'écrasement
	local board = w.c.registry.getBoard("fixture", "classic", "day", Records.dayIndex(w.t))
	local top = board:top(5)
	H.eq(#top, 2, "seuls les arrivés au classement")
	H.eq(top[1].key, "1")
	H.eq(top[2].key, "2")
end)

H.test("Records.submit : temps invalides refusés, égalité non record, période jour/semaine", function()
	local book = {}
	local t0 = DAY + 100
	for _, bad in { 0, -5, 0 / 0, math.huge, 600, 601, "30" } do
		H.eq(Records.submit(book, "t", "classic", bad :: any, t0, 600).accepted, false, "refusé " .. tostring(bad))
	end
	H.eq(next(book), nil, "carnet inchangé")
	H.eq(Records.submit("x" :: any, "t", "classic", 30, t0, 600).accepted, false, "carnet invalide")
	H.ok(Records.submit(book, "t", "classic", 30, t0, 600).isPersonalBest)
	local same = Records.submit(book, "t", "classic", 30, t0 + 10, 600)
	H.ok(same.accepted and not same.isPersonalBest and not same.isDayBest, "égalité : pas de nouveau record")
	local nextDay = Records.submit(book, "t", "classic", 31, t0 + 86400, 600)
	H.ok(nextDay.isDayBest and not nextDay.isPersonalBest, "nouveau jour : meilleur du jour sans record perso")
	local b = Records.newBoard(2)
	b:submit("b", 10)
	b:submit("a", 10)
	b:submit("c", 9)
	H.eq(b:top(2)[1].key, "c")
	H.eq(b:top(2)[2].key, "a", "égalité départagée par clé")
	H.eq(b:rankOf("b"), nil, "taille bornée")
end)

----------------------------------------------------------------------------------------------------
-- Tour 2 (2026-12-16, 67dce68e) : corrections depuis b7f61867 (RaceCore, reposition, finalize, peloton, purge)
----------------------------------------------------------------------------------------------------
local function coreRun(mode, keys, opts)
	local race, goAt = F.started(mode, keys, opts)
	race:update(goAt)
	return race, goAt
end

H.test("T2 RaceCore : un échantillon « teleport » disqualifie immédiatement", function()
	local race = coreRun("classic", { "a", "b" })
	local _, t = F.drive(race, "a", 0, 100, 40, race.goAt, 0.2)
	local evs = race:sample("a", F.posAt(400), t + 0.2) -- 300 studs en 0,2 s > MaxTeleportDistance × Tolerance
	H.eq(F.find(evs, "ignored")[1].reason, "teleport")
	H.eq(#F.find(evs, "dq"), 1, "événement dq")
	H.eq(race:runner("a").status, "dq")
	H.eq(race:runner("a").reason, "implausible_movement")
	H.eq(race:runner("a").implausible, 1, "DQ dès la 1re occurrence")
	H.eq(race:runner("b").status, "waiting", "l'autre coureur n'est pas touché")
end)

H.test("T2 RaceCore : « speed » puis « upward » isolés -> référence figée, pas de porte/contrôle crédité, arrivée normale", function()
	local race = coreRun("classic", { "a", "b" })
	local r = race.runners["a"]
	local _, t = F.drive(race, "a", 0, 280, 100, race.goAt, 0.2)
	-- pic de 80 studs en 0,2 s (400 studs/s, < 187,5 studs) qui franchirait le contrôle à 300
	local evs = race:sample("a", F.posAt(360), t + 0.2)
	H.eq(F.find(evs, "ignored")[1].reason, "speed")
	H.eq(#F.find(evs, "checkpoint"), 0, "le pic ne crédite pas le contrôle")
	H.eq(r.lastPos.Z, 280, "référence non avancée (position)")
	H.eq(r.lastT, t, "référence non avancée (temps)")
	H.eq(r.cp, 0)
	-- retour à la trajectoire réelle (280 + 100 × 0,4 = 320) : mesuré depuis la référence figée = 100 studs/s, accepté
	local evs2 = race:sample("a", F.posAt(320), t + 0.4)
	H.eq(#F.find(evs2, "ignored"), 0, "retour à la normale accepté")
	H.eq(#F.find(evs2, "checkpoint"), 1, "contrôle crédité par le segment honnête")
	local _, t2 = F.drive(race, "a", 320, 500, 100, t + 0.4, 0.2)
	local up = F.posAt(520)
	up.Y += 40 -- 200 studs/s vers le haut > MaxUpwardSpeed × Tolerance
	H.eq(F.find(race:sample("a", up, t2 + 0.2), "ignored")[1].reason, "upward")
	F.drive(race, "a", 540, 900, 100, t2 + 0.4, 0.2)
	H.eq(r.status, "finished", "coureur honnête arrivé")
	H.eq(r.implausible, 2)
	H.ok(r.rawTime > 8.8 and r.rawTime < 9.05, "temps serveur ≈ 9 s (rayon d'arrivée 12) : " .. tostring(r.rawTime))
	-- 3e anomalie (> MaxImplausibleSamples) : DQ
	local race2 = coreRun("classic", { "a", "b" })
	local _, u = F.drive(race2, "a", 0, 100, 100, race2.goAt, 0.2)
	for i = 1, 3 do
		race2:sample("a", F.posAt(100 + 80 * i), u + 0.2 * i)
	end
	H.eq(race2:runner("a").status, "dq", "3 échantillons « speed » consécutifs")
end)

-- Lag réseau réaliste : la position serveur d'un personnage possédé par le client se fige pendant le décrochage puis
-- rattrape d'un coup. Avec la référence figée, chaque échantillon suivant est mesuré depuis l'ancienne position : la
-- vitesse apparente reste au-dessus du seuil pendant plusieurs échantillons (5 Hz) -> 3 anomalies -> DQ.
H.test("T2 RaceCore : coureur honnête à 100 studs/s figé 0,6 s par un lag puis rattrapage : ni DQ ni bloqué", function()
	local race = coreRun("classic", { "a", "b" })
	local r = race.runners["a"]
	local _, t = F.drive(race, "a", 0, 200, 100, race.goAt, 0.2)
	for i = 1, 3 do
		race:sample("a", F.posAt(200), t + 0.2 * i) -- position figée (aucun paquet reçu)
	end
	local ignoredReasons = {}
	for _, e in F.find(F.drive(race, "a", 200 + 100 * 0.8, 900, 100, t + 0.8, 0.2), "ignored") do
		table.insert(ignoredReasons, e.reason)
	end
	H.ok(r.status == "finished", string.format("statut %s (%s) après lag ; ignorés : %s", r.status, tostring(r.reason), table.concat(ignoredReasons, ",")))
end)

H.test("T2 RaceCore : plancher parTime.fast × ParFloorFactor -> impossible_time (et temps au-dessus accepté)", function()
	local track = F.track({ parTime = { fast = 20, slow = 60 } }) -- plancher 12 s
	local race = coreRun("classic", { "a", "b" }, { track = track })
	H.ok(9 >= race.minTime * F.cfg.MinTimeFraction, "le temps physique minimal seul n'aurait pas rejeté 9 s")
	F.drive(race, "a", 0, 900, 100, race.goAt, 0.2) -- 9 s
	H.eq(race:runner("a").status, "dq")
	H.eq(race:runner("a").reason, "impossible_time")
	F.drive(race, "b", 0, 900, 70, race.goAt, 0.2) -- 12,86 s
	H.eq(race:runner("b").status, "finished")
	-- piste sans parTime : pas de plancher, pas d'erreur
	local noPar = F.track()
	noPar.race.parTime = nil
	local race3 = coreRun("classic", { "a", "b" }, { track = noPar })
	F.drive(race3, "a", 0, 900, 100, race3.goAt, 0.2)
	H.eq(race3:runner("a").status, "finished")
end)

H.test("T2 reposition(reason) : « server » neutre, correction comptée, « teleport » = DQ ; un recalage ne saute pas de porte", function()
	local track = F.track({ gates = F.slalomGates(4) }) -- portes à z = 100, 150, 200, 250
	local race = coreRun("slalom", { "a" }, { track = track })
	local r = race.runners["a"]
	local _, t = F.drive(race, "a", 0, 60, 40, race.goAt, 0.2)
	race:reposition("a", F.posAt(60), t, "server")
	race:reposition("a", F.posAt(60), t, nil)
	H.eq(r.implausible, 0, "server / nil : légitime")
	-- triche : pic par-dessus les portes 1-2, ignoré, puis AntiExploit recale à la dernière position valide
	local evs = race:sample("a", F.posAt(160), t + 0.2)
	H.eq(#F.find(evs, "gate_passed"), 0, "le pic ne valide aucune porte")
	H.eq(r.nextGate, 1)
	race:reposition("a", F.posAt(60), t + 0.3, "speed")
	H.eq(r.implausible, 1, "échantillon + recalage = un seul incident (déduplication)")
	H.eq(r.status, "running")
	F.drive(race, "a", 60, 900, 40, t + 0.4, 0.2)
	H.eq(r.status, "finished")
	H.eq(r.gatesPassed, 4)
	H.eq(r.gatesMissed, 0)
	-- un repositionnement « server » au-delà des portes : portes comptées manquées (pénalité), jamais passées
	local race2 = coreRun("slalom", { "a" }, { track = track })
	local r2 = race2.runners["a"]
	local _, u = F.drive(race2, "a", 0, 60, 40, race2.goAt, 0.2)
	race2:reposition("a", F.posAt(300), u + 0.2, "server")
	F.drive(race2, "a", 300, 900, 40, u + 0.2, 0.2)
	H.eq(r2.gatesPassed, 0)
	H.eq(r2.gatesMissed, 4)
	H.eq(r2.penalty, 4 * F.cfg.MissedGatePenalty)
	-- « teleport » AntiExploit : compté (pas de DQ immédiate) ; « upward » x3 : DQ
	local race3 = coreRun("classic", { "a", "b" })
	race3:reposition("a", F.posAt(0), race3.goAt, "teleport")
	H.ok(race3:runner("a").status ~= "dq", "pas de DQ immédiate")
	H.eq(race3:runner("a").implausible, 1)
	for _ = 1, 3 do
		race3:reposition("b", F.posAt(0), race3.goAt, "upward")
	end
	H.eq(race3:runner("b").status, "dq")
	-- coureur arrivé : un recalage après l'arrivée ne le disqualifie pas
	race:reposition("a", F.posAt(900), t + 60, "teleport")
	H.eq(r.status, "finished", "arrivé : statut figé")
	-- contrôleur : le motif est transmis ; joueur hors course = sans effet
	local w = raceWorld(chain())
	w.speeds["1"], w.speeds["2"] = 0, 0
	assert(w.c:join("1", "fixture", "classic"))
	w.t += 2
	assert(w.c:join("2", "fixture", "classic"))
	w.run(w.t + F.cfg.LobbySeconds + 0.5, 0.1)
	w.c:reposition("1", F.posAt(0), w.t, "teleport")
	w.c:reposition("2", F.posAt(0), w.t, "server")
	w.c:reposition("inconnu", F.posAt(0), w.t, "teleport")
	H.eq(w.c:raceOf("1").core:runner("1").implausible, 1)
	H.eq(w.c:raceOf("2").core:runner("2").implausible, 0)
end)

H.test("T2 finalize : reportPlan ok=false ou erreur -> un seul appel, RaceResult envoyé (reward=false), les autres payés", function()
	local ch = chain()
	local calls = {}
	local real = ch.progression.reportPlan
	ch.progression.reportPlan = function(player, plan, ctx)
		local key = tostring(player.UserId)
		calls[key] = (calls[key] or 0) + 1
		if key == "2" then
			return { ok = false, err = "store_error" }
		elseif key == "3" then
			error("Progression a levé une erreur")
		end
		return real(player, plan, ctx)
	end
	local w = raceWorld(ch)
	w.race("classic", { ["1"] = 40, ["2"] = 38, ["3"] = 36, ["4"] = 33 })
	w.run(w.t + 30, 0.1)
	for _, k in { "1", "2", "3", "4" } do
		H.eq(calls[k], 1, "un seul reportPlan pour " .. k)
		H.eq(#w.all(k, "RaceResult"), 1, "un seul RaceResult pour " .. k)
	end
	H.eq(w.last("1", "RaceResult").reward, true)
	H.eq(w.last("2", "RaceResult").reward, false, "échec signalé")
	H.eq(w.last("3", "RaceResult").reward, false, "erreur signalée")
	H.eq(w.last("4", "RaceResult").reward, true, "le suivant est payé malgré l'erreur précédente")
	H.eq(#ch.credited("2", "race"), 0)
	H.eq(#ch.credited("3", "race"), 0)
	H.eq(#ch.credited("4", "race"), 1)
	H.eq(w.c:raceOf("1"), nil, "course retirée")
	H.eq(w.c.stats.finished, 1)
	H.ok(w.books["2"] and w.books["2"]["fixture:classic"], "record conservé malgré l'échec de récompense")
	-- solo en échec : pas de délai posé (rien n'a été versé), la course suivante retente sans doublon
	local ch2 = chain()
	local fail = true
	local real2 = ch2.progression.reportPlan
	ch2.progression.reportPlan = function(player, plan, ctx)
		if fail then
			return { ok = false, err = "store_error" }
		end
		return real2(player, plan, ctx)
	end
	local w2 = raceWorld(ch2)
	w2.race("time_trial", { ["5"] = 40 }, 40)
	H.eq(w2.c.lastReward["5"], nil, "échec : aucun délai solo")
	fail = false
	w2.race("time_trial", { ["5"] = 40 }, 40)
	H.eq(#ch2.credited("5", "race"), 1, "versé une seule fois à la course suivante")
end)

H.test("T2 peloton < MinFieldForPodium : solo (qualité <= cap, rang nil, résultat finish) et délai entre courses", function()
	H.eq(F.cfg.Reward.MinFieldForPodium, 3)
	local ch = chain()
	local w = raceWorld(ch)
	w.race("classic", { ["1"] = 40, ["2"] = 36 })
	for _, k in { "1", "2" } do
		local rs = ch.reportsOf(k)
		H.eq(#rs, 1)
		H.eq(rs[1].plan.rank, nil, "rang non transmis " .. k)
		H.eq(rs[1].plan.result, "finish")
		H.eq(rs[1].plan.solo, true)
		H.ok(rs[1].plan.quality <= F.cfg.Reward.SoloQualityCap, "qualité plafonnée " .. k)
	end
	H.eq(w.last("1", "RaceResult").rank, 1, "rang affiché au joueur")
	H.eq(ch.wallet("1").tokens, ch.wallet("2").tokens, "aucun bonus de victoire")
	w.race("classic", { ["1"] = 40, ["2"] = 36 }) -- mêmes temps, sans record : bloqué par le délai
	H.eq(#ch.reportsOf("1"), 1, "délai solo (duel)")
	H.eq(#ch.reportsOf("2"), 1)
	-- 4 inscrits dont 2 inactifs (DNF) : 2 arrivants -> solo
	local ch2 = chain()
	local w2 = raceWorld(ch2)
	w2.race("classic", { ["1"] = 40, ["2"] = 36, ["3"] = 0, ["4"] = 0 }, 100)
	H.eq(ch2.reportsOf("1")[1].plan.rank, nil, "comptes inactifs ne gonflent pas le peloton")
	H.eq(ch2.reportsOf("1")[1].plan.result, "finish")
	H.eq(#ch2.reportsOf("3"), 0)
end)

H.test("T2 bataille : contenu battle:ffa:a1 stable -> anti-répétition 1 puis 0,8 entre deux matchs", function()
	local ch = chain()
	battleWorld(ch).play({ "1", "2", "3", "4" })
	-- second match : nouveau contrôleur de fixture, horloge et compteur décalés (sinon même matchId, artefact de fixture)
	local w2 = battleWorld(ch)
	w2.t += 100
	w2.c.counter = 10
	w2.play({ "1", "2", "3", "4" })
	local rs = ch.reportsOf("1")
	H.eq(#rs, 2)
	H.eq(rs[1].ctx.content, "battle:ffa:a1")
	H.eq(rs[2].ctx.content, "battle:ffa:a1")
	H.ok(rs[1].plan.txId ~= rs[2].plan.txId, "txId distincts")
	local g = ch.credited("1", "battle")
	H.eq(#g, 2)
	H.eq(rs[1].plan.quality, rs[2].plan.quality, "même qualité : seule l'anti-répétition diffère")
	H.eq(g[2].amounts.coins, math.floor(g[1].amounts.coins * EconomyConfig.AntiFarm.repeatMultiplier[2] + 0.5), "x0,8")
	assertCaps(ch)
end)

H.test("T2 purge/forget : cadences et délais solo expirés libérés (course et bataille)", function()
	local ch = chain()
	local w = raceWorld(ch)
	w.race("time_trial", { ["1"] = 40 }, 40)
	H.ok(w.c.lastReward["1"], "délai solo posé après la course")
	H.eq(w.c.lastAction["1"], nil, "cadence expirée purgée pendant la course (purge toutes les 30 s)")
	w.run(w.t + 31, 0.5)
	H.ok(w.c.lastReward["1"], "délai solo encore actif conservé")
	w.run(w.t + F.cfg.Reward.SoloCooldownSeconds, 1)
	H.eq(w.c.lastReward["1"], nil, "délai solo expiré purgé")
	assert(w.c:join("2", "fixture", "classic"))
	H.ok(w.c.lastAction["2"])
	w.c:forget("2")
	H.eq(w.c.lastAction["2"], nil, "forget")
	H.ok(w.c:raceOf("2"), "forget ne retire pas de la course (leave le fait)")
	-- bataille
	local bw = battleWorld(chain())
	assert(bw.c:join("7", "ffa"))
	H.ok(bw.c.lastAction["7"])
	bw.c:forget("7")
	H.eq(bw.c.lastAction["7"], nil)
	bw.t += 2
	assert(bw.c:join("8", "ffa"))
	bw.t += 31
	bw.c:tick(bw.t)
	bw.t += 31
	bw.c:tick(bw.t)
	H.eq(bw.c.lastAction["8"], nil, "purge bataille")
end)

H.test("T2 tous abandonnent pendant le compte à rebours : course close (all_done), retirée, aucun versement", function()
	local ch = chain()
	local w = raceWorld(ch)
	w.speeds["1"], w.speeds["2"] = 0, 0
	assert(w.c:join("1", "fixture", "classic"))
	w.t += 2
	assert(w.c:join("2", "fixture", "classic"))
	w.run(w.t + F.cfg.LobbySeconds + 0.2, 0.1)
	local race = w.c:raceOf("1")
	H.eq(race.core.phase, "countdown")
	w.c:leave("1")
	w.c:leave("2")
	w.run(w.t + 0.2, 0.1)
	H.eq(race.core.phase, "closed")
	H.eq(race.core.closeReason, "all_done")
	H.eq(next(w.c.races), nil, "course retirée")
	H.eq(#ch.reports, 0)
	H.eq(w.last("1", "RaceState").phase, "left")
	H.eq(w.last("1", "RaceResult"), nil, "parti : aucun résultat")
	-- un seul part : la course continue
	local w2 = raceWorld(chain())
	w2.speeds["1"], w2.speeds["2"] = 0, 0
	assert(w2.c:join("1", "fixture", "classic"))
	w2.t += 2
	assert(w2.c:join("2", "fixture", "classic"))
	w2.run(w2.t + F.cfg.LobbySeconds + 0.2, 0.1)
	w2.c:leave("1")
	w2.run(w2.t + 1, 0.1)
	H.ok(w2.c:raceOf("2"), "course maintenue avec un coureur")
end)

H.finish("qa_competitions")
