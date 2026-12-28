-- QA ciblée (2026-12-16, branche claude/ski-integration, a710b048) sur les fusions Compétitions 5cbac50b et Montagne 432edc28 :
-- concours freestyle (FreestyleController + FreestyleContestCore + FreestyleApi) branché sur le VRAI Progression/init.luau
-- (chargé sous Lune via @lune/luau, chargeur recopié de tests/qa_competitions.luau) et la vraie EconomyCore ; score de manche
-- produit par le VRAI FreestyleValidator (trajectoire physique recopiée de tests/glisse_freestyle.luau) ; RequestEvents ;
-- arène de bataille (Config/Arenas, ArenaBuilder exécuté avec des Instances factices, BattleController réel) ; secteur
-- Mélèzes (Config/Lifts, Config/Tracks, TrackKit.validate, Progression.canEnterTrack). Aucun module de src/ n'est modifié.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local H = require("./lib/harness")
local B = require("./lib/battle_fixture")
local Terrain = require("./lib/Terrain")

local Rewards = require("../src/ReplicatedStorage/Config/Rewards")
local EconomyConfig = require("../src/ReplicatedStorage/Config/Economy")
local Products = require("../src/ReplicatedStorage/Config/Products")
local ProgressionConfig = require("../src/ReplicatedStorage/Config/Progression")
local Competitions = require("../src/ReplicatedStorage/Config/Competitions")
local EventsConfig = require("../src/ReplicatedStorage/Config/Events")
local Arenas = require("../src/ReplicatedStorage/Config/Arenas")
local World = require("../src/ReplicatedStorage/Config/World")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local Limits = require("../src/ReplicatedStorage/Config/Limits")
local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")
local ArenaKit = require("../src/ReplicatedStorage/Shared/ArenaKit")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local GlisseConfig = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local GlissePhysics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local GlisseTricks = require("../src/ReplicatedStorage/Modules/Glisse/GlisseTricks")
local Registry = require("../tools/lib/track_registry")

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
local ES = require("../src/ServerScriptService/Events/EventSchedule")
local FsCore = require("../src/ServerScriptService/Competitions/FreestyleContestCore")
local FsController = require("../src/ServerScriptService/Competitions/FreestyleController")
local FsValidator = require("../src/ServerScriptService/Glisse/FreestyleValidator")
local BattleController = require("../src/ServerScriptService/SnowBattle/BattleController")
local BattleCore = require("../src/ServerScriptService/SnowBattle/BattleCore")
local BattleRewards = require("../src/ServerScriptService/SnowBattle/BattleRewards")
local RewardBridge = require("../src/ServerScriptService/Competitions/RewardBridge")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local reasons = ReasonTable.build(EconomyConfig, Rewards, Products)
local MIN_RUN = EconomyConfig.AntiFarm.minRunSeconds
local DAY = 20000 * 86400
local FC = Competitions.Freestyle
local N = Defs.Names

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

local function scan(dir, out)
	for _, e in fs.readDir(dir) do
		local p = dir .. "/" .. e
		if fs.isDir(p) then
			scan(p, out)
		elseif string.match(e, "%.luau$") then
			table.insert(out, { path = p, src = fs.readFile(p) })
		end
	end
	return out
end
local ALL_SRC = scan(ROOT, {})

----------------------------------------------------------------------------------------------------
-- Chaîne réelle Progression (init.luau) -> EconomyCore (recopiée de qa_competitions.luau, + Config.Tracks)
----------------------------------------------------------------------------------------------------
local TracksReg = {}
do
	local byId = {}
	for _, d in Registry.all() do
		byId[d.id] = d
	end
	function TracksReg.get(id)
		return byId[id]
	end
	function TracksReg.list(includeDev)
		local out = {}
		for _, d in Registry.all() do
			if includeDev or not d.devOnly then
				table.insert(out, d)
			end
		end
		return out
	end
end

local function allPassesMultiplier()
	local owned = {}
	for key, pass in Products.GamePasses do
		owned[key] = table.clone(pass)
		owned[key].id = 1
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
		Config = { Progression = node(ProgressionConfig), Rewards = node(Rewards), Economy = node(EconomyConfig), Tracks = node(TracksReg), UI = node(UIConfig) },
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
	local ch = { P = P, store = {}, data = {}, grants = {}, reports = {}, players = {} }
	local clock = { t = DAY + 3600 }
	local function section(key, name)
		ch.store[key] = ch.store[key] or {
			wallet = table.clone(EconomyConfig.StartingBalances),
			economy = { daily = { day = math.floor(clock.t / 86400) }, recentTx = {}, journal = {} },
		}
		return ch.store[key][name]
	end
	ch.section = section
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
		missions = { report = function() end },
		multiplier = opts.multiplier,
	})
	function ch.player(key)
		ch.players[key] = ch.players[key] or { UserId = tonumber(key), Parent = {}, key = key }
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

----------------------------------------------------------------------------------------------------
-- Concours freestyle : contrôleur réel + chaîne réelle ; fausse FreestyleApi qui reproduit FreestyleService.finishRun
-- (handler de concours appelé avec le résumé mesuré, aucun versement libre pendant un concours).
----------------------------------------------------------------------------------------------------
local function fsWorld(ch, opts)
	opts = opts or {}
	local cfg = table.clone(FC)
	cfg.Zones = { { id = "snowpark_qa", spawns = { { X = 0, Y = 5, Z = 0 }, { X = 10, Y = 5, Z = 0 } } } }
	local w = { t = 7000000, sent = {}, handlers = {}, ended = {}, summaries = opts.summaries or {}, gone = {}, freeReports = 0 }
	w.api = {
		setContestHandler = function(player, fn)
			w.handlers[player.key] = fn
		end,
		endSession = function(player)
			table.insert(w.ended, { key = player.key, t = w.t })
			local mk = w.summaries[player.key]
			if not mk then
				return
			end
			local summary, plan = mk(w)
			local h = w.handlers[player.key]
			if h then
				h(summary, plan)
			elseif plan then
				w.freeReports += 1
			end
		end,
	}
	w.deps = {
		now = function()
			return w.t
		end,
		cfg = cfg,
		bridgeCfg = Competitions.Bridge,
		minRunSeconds = MIN_RUN,
		modules = { ContestCore = FsCore },
		api = w.api,
		send = function(key, remote, payload)
			table.insert(w.sent, { key = key, remote = remote, payload = payload })
		end,
		playerOf = function(key)
			return if w.gone[key] then nil else ch.player(key)
		end,
		teleport = function() end,
		progression = ch.progression,
	}
	w.c = FsController.new(w.deps)
	function w.run(untilT, dt, hook)
		while w.t < untilT do
			w.t += dt or 0.5
			if hook then
				hook(w.t)
			end
			w.c:tick(w.t)
		end
	end
	function w.join(keys)
		for _, k in keys do
			local ok, err = w.c:join(k)
			assert(ok, tostring(err))
			w.t += cfg.ActionCooldown + 0.01
		end
	end
	function w.play(keys, hook)
		w.join(keys)
		w.run(w.t + cfg.LobbySeconds + 1, 0.5, hook)
		w.run(w.t + (cfg.RunSeconds + cfg.SummaryGraceSeconds + cfg.IntermissionSeconds + 2) * cfg.Rounds, 0.5, hook)
	end
	function w.last(key, remote)
		for i = #w.sent, 1, -1 do
			if w.sent[i].key == key and w.sent[i].remote == remote then
				return w.sent[i].payload
			end
		end
	end
	return w
end

local function summary(score, extra)
	return function()
		local s = { score = score, factor = math.min(1, score / 8000), durationSec = FC.RunSeconds, bestCombo = math.floor(score / 4), suspicious = 0, discipline = "snowboard" }
		for k, val in extra or {} do
			s[k] = val
		end
		return s, nil
	end
end

H.test("F1 concours 3 joueurs (chaîne réelle) : un reportPlan par joueur, txId freestyle:<id>:<clé>, crédit unique, rejeu = duplicate", function()
	local ch = chain()
	local w = fsWorld(ch, { summaries = { ["1"] = summary(9000), ["2"] = summary(6000), ["3"] = summary(3000) } })
	w.play({ "1", "2", "3" })
	H.eq(next(w.c.contests), nil, "concours libéré")
	local id
	for _, k in { "1", "2", "3" } do
		local rs = ch.reportsOf(k)
		H.eq(#rs, 1, "un appel pour " .. k)
		local c = string.match(rs[1].plan.txId, "^freestyle:(.-):" .. k .. "$")
		H.ok(c, "txId " .. rs[1].plan.txId)
		id = id or c
		H.eq(c, id, "même id de concours")
		H.ok(#rs[1].plan.txId <= 64)
		H.eq(#ch.credited(k, "freestyle"), 1, "crédit freestyle " .. k)
		H.eq(rs[1].ctx.score, ({ ["1"] = 18000, ["2"] = 12000, ["3"] = 6000 })[k], "score = somme des manches mesurées")
		H.ok(w.last(k, "FreestyleState").reward == true)
	end
	H.eq(ch.reportsOf("1")[1].plan.result, "win")
	H.eq(ch.reportsOf("2")[1].plan.result, "podium")
	-- rejeu exact du plan : duplicate, aucun crédit ; ticks suivants sans appel
	local before, n = ch.wallet("1"), #ch.reports
	local r = ch.reportsOf("1")[1]
	local again = ch.P.reportPlan(ch.player("1"), r.plan, r.ctx)
	H.ok(again.ok and again.duplicate, "duplicate")
	H.eq(ch.wallet("1").coins, before.coins)
	H.eq(ch.wallet("1").xp, before.xp)
	w.run(w.t + 60)
	H.eq(#ch.reports, n, "aucun reportPlan après la fin")
	H.eq(w.freeReports, 0, "aucun versement libre pendant le concours")
end)

H.test("F2 aucune valeur client : FreestyleJoin/Leave sans argument, join(key, score...) ignore l'extra, handler = seul canal", function()
	for _, name in { N.FreestyleJoin, N.FreestyleLeave } do
		local d = Defs.Definitions[name]
		H.eq(d.kind, "Event")
		H.eq(d.direction, "c2s")
		H.eq(#d.args, 0, name .. " args")
		H.ok(d.rate and d.rate.max > 0, name .. " rate")
		H.ok(not Validator.checkArgs(d.args, { 99999 }, 1, type), name .. " refuse un nombre")
		H.ok(not Validator.checkArgs(d.args, { { score = 1 } }, 1, type), name .. " refuse une table")
		H.ok(Validator.checkArgs(d.args, {}, 0, type))
	end
	-- grab : seule remote freestyle c2s porteuse de valeur, bornée (liste fermée, maintien 0..3)
	local g = Defs.Definitions[N.GlisseTrickGrab].args
	H.ok(not Validator.checkArgs(g, { "kangaroo", 1 }, 2, type))
	H.ok(not Validator.checkArgs(g, { "mute", 4 }, 2, type))
	H.ok(not Validator.checkArgs(g, { "mute", 0 / 0 }, 2, type))
	H.ok(Validator.checkArgs(g, { "mute", 1 }, 2, type))
	-- aucune remote c2s ne déclare un argument nommé ou documenté comme score/points
	for name, d in Defs.Definitions do
		if d.direction == "c2s" and string.find(string.lower(name), "freestyle") then
			H.eq(#(d.args or {}), 0, name)
		end
	end
	-- gestionnaires : join/leave appelés avec la seule clé serveur (UserId)
	local src = fs.readFile(ROOT .. "/ServerScriptService/Competitions/init.luau")
	H.ok(string.find(src, "router.on(Names.FreestyleJoin, function(player: Player)\n\t\t\tlocal ok, err = freestyle:join(keyOf(player))", 1, true), "FreestyleJoin -> join(keyOf(player))")
	H.ok(string.find(src, "router.on(Names.FreestyleLeave, function(player: Player)\n\t\t\tfreestyle:requestLeave(keyOf(player))", 1, true), "FreestyleLeave -> requestLeave(keyOf(player))")
	local function count(pat)
		local n = 0
		for _, f in ALL_SRC do
			for _ in string.gmatch(f.src, pat) do
				n += 1
			end
		end
		return n
	end
	H.eq(count("router%.on%(Names%.FreestyleJoin,"), 1, "un seul gestionnaire FreestyleJoin")
	H.eq(count("router%.on%(Names%.FreestyleLeave,"), 1, "un seul gestionnaire FreestyleLeave")
	-- contrôleur : arguments supplémentaires ignorés, clé non chaîne refusée
	local ch = chain()
	local w = fsWorld(ch, { summaries = { a = summary(1) } })
	H.ok(not w.c:join(12345), "clé nombre refusée")
	H.ok(w.c:join("10", 999999, { score = 1e9 }), "extra ignoré")
	-- résumé injecté hors bornes (score énorme, NaN, négatif) : manche comptée 0 et signalée
	local core = FsCore.new(FC, "x")
	core:addPlayer("a", 0)
	core:addPlayer("b", 0)
	core:start(0)
	H.ok(core:recordRun("a", { score = 1e12, factor = 1, durationSec = 90 }))
	H.eq(core.players.a.runs[1].score, 0, "score > MaxRunScore -> 0")
	H.ok(core:recordRun("b", { score = 0 / 0 }))
	H.eq(core.players.b.runs[1].score, 0, "NaN -> 0")
	H.eq(core.players.a.suspicious, 1)
end)

H.test("F3 DQ, abandon, durée trop courte, lobby annulé, départ avant la fin : aucun versement", function()
	-- DQ : suspicious cumulé > MaxSuspicious ; durée < minRunSeconds sur tout le concours
	local ch = chain()
	local w = fsWorld(ch, {
		summaries = {
			["1"] = summary(8000, { suspicious = FC.MaxSuspicious }), -- 2 manches -> 2 × MaxSuspicious > MaxSuspicious
			["2"] = summary(7000, { durationSec = (MIN_RUN - 1) / FC.Rounds }),
			["3"] = summary(6000),
			["4"] = summary(5000),
			["5"] = summary(4000),
		},
	})
	local left = false
	w.play({ "1", "2", "3", "4", "5" }, function()
		local id = w.c.byPlayer["4"]
		local c = id and w.c.contests[id]
		if not left and c and c.core.phase == "running" then
			left = true
			H.ok(w.c:leave("4"), "abandon en cours")
			w.gone["4"] = true
		end
	end)
	H.ok(left)
	H.eq(#ch.reportsOf("1"), 0, "DQ : aucun appel")
	H.eq(w.last("1", "FreestyleState").status, "dq")
	H.eq(#ch.reportsOf("2"), 0, "durée totale < minRunSeconds")
	H.eq(#ch.reportsOf("4"), 0, "abandon : aucun appel")
	H.eq(#ch.credited("4", "freestyle"), 0)
	H.eq(#ch.reportsOf("3"), 1, "contrôle : joueur honnête payé")
	H.eq(#ch.reportsOf("5"), 1)
	-- lobby à 1 joueur (MinPlayers = 2) : sorti avec un motif, rien
	local ch2 = chain()
	local w2 = fsWorld(ch2, { summaries = { ["9"] = summary(9000) } })
	w2.play({ "9" })
	H.eq(#ch2.reports, 0)
	H.eq(w2.last("9", "FreestyleState").phase, "left")
	H.eq(w2.last("9", "FreestyleState").reason, "not_enough_players")
	H.eq(next(w2.c.contests), nil)
	-- tous partent pendant la 1re manche : concours terminé, aucun versement
	local ch3 = chain()
	local w3 = fsWorld(ch3, { summaries = { ["1"] = summary(9000), ["2"] = summary(9000) } })
	local gone = false
	w3.play({ "1", "2" }, function()
		local id = w3.c.byPlayer["1"]
		local c = id and w3.c.contests[id]
		if not gone and c and c.core.phase == "running" then
			gone = true
			w3.c:leave("1")
			w3.c:leave("2")
		end
	end)
	H.ok(gone)
	H.eq(#ch3.reports, 0)
	H.eq(next(w3.c.contests), nil, "concours vide libéré")
end)

H.test("F4 Double progression possédé : AUCUN effet sur le concours freestyle (ni sur le freestyle libre)", function()
	local function play(mult)
		local ch = chain({ multiplier = mult })
		fsWorld(ch, { summaries = { ["1"] = summary(9000), ["2"] = summary(6000), ["3"] = summary(3000) } }).play({ "1", "2", "3" })
		return ch
	end
	local a, b = play(nil), play(allPassesMultiplier())
	for _, k in { "1", "2", "3" } do
		H.eq(#a.reportsOf(k), 1)
		for _, c in { "coins", "xp", "tokens", "reputation" } do
			H.eq(b.wallet(k)[c], a.wallet(k)[c], k .. " " .. c)
		end
	end
	-- freestyle libre (FreestyleService -> reportPlan rewardKey freestyle) : identique aussi
	local plan = { rewardKey = "freestyle", quality = 0.8, result = "finish", txId = "fs:free:1" }
	local ctx = { content = "snowpark:A", durationSec = 60, discipline = "ski", score = 5000 }
	local ra, rb = a.P.reportPlan(a.player("7"), plan, ctx), b.P.reportPlan(b.player("7"), plan, ctx)
	H.ok(ra.ok and rb.ok)
	H.eq(rb.granted.xp, ra.granted.xp, "XP freestyle libre")
	H.eq(rb.granted.coins, ra.granted.coins, "pièces freestyle libre")
	-- témoin : le passe agit sur la descente
	local d = b.P.reportActivity(b.player("8"), { activity = "descent", difficulty = 0.3, factor = 1, result = "finish", content = "d:1", durationSec = 60 })
	local d0 = a.P.reportActivity(a.player("8"), { activity = "descent", difficulty = 0.3, factor = 1, result = "finish", content = "d:1", durationSec = 60 })
	H.ok(d.granted.xp > d0.granted.xp, "témoin descente x2")
end)

-- Trajectoire physique réelle avec un saut à 360° (recopiée de tests/glisse_freestyle.luau) -> échantillons serveur.
local V = Terrain.V
local segs = { { 160, 14, "damee" }, { 40, 4, "artificielle" }, { 220, 32, "damee" } }
local _, baseH, snowAt = Terrain.profile(GlisseConfig, segs, 4)
local function kickH(_, z)
	local d = -z
	local y = baseH(d)
	local u = (d - 180) / 20
	if u > 0 and u < 1 then
		y += 10 * u * u
	end
	return y
end
local kicker = Terrain.fromHeight(GlisseConfig, kickH, function(p)
	return snowAt(-p.Z)
end)
local function jumpSamples(t0)
	local ctx = GlissePhysics.newContext(GlisseConfig, V, "snowboard")
	local g = kicker(V.new(0, baseH(100) + 1, -100))
	local s = GlissePhysics.newState(ctx, g.position, 0)
	s.grounded, s.normal = true, g.normal
	local f = GlissePhysics.yawVector(V, 0)
	f = f - g.normal * f:Dot(g.normal)
	s.vel = f * (90 / f.Magnitude)
	local out, t, nextSample = {}, 0, 0
	for _ = 1, 360 do
		local spin = if not s.grounded and not s.crashed and math.abs(s.airYaw) < math.rad(345) then 1 else 0
		GlissePhysics.step(ctx, s, { steer = 0, tuck = 0, brake = 0, jump = false, spin = spin }, kicker, 1 / 60)
		t += 1 / 60
		if t >= nextSample then
			nextSample = t + 1 / GlisseConfig.freestyle.sampleRate
			table.insert(out, { t = t0 + t, x = s.pos.X, y = s.pos.Y, z = s.pos.Z, groundY = kickH(s.pos.X, s.pos.Z), yaw = s.yaw + (if s.switch then math.pi else 0), crashed = s.crashed })
		end
	end
	return out
end

H.test("F5 vrai FreestyleValidator : la figure mesurée par le serveur alimente la manche (score > 0, aucun champ client)", function()
	local run = FsValidator.newRun(GlisseConfig, GlisseTricks, "snowboard", 100, "qa")
	local landed = 0
	for _, smp in jumpSamples(100) do
		for _, e in FsValidator.runPush(run, smp) do
			if e.trick then
				landed += 1
			end
		end
	end
	H.ok(landed >= 1, "figure validée par le serveur")
	local s = FsValidator.finishRun(run, 100 + FC.RunSeconds, 1)
	H.ok(s.score > 0 and s.score <= FC.MaxRunScore, "score " .. tostring(s.score))
	H.ok(s.score <= GlisseConfig.tricks.maxRunScore and FC.MaxRunScore >= GlisseConfig.tricks.maxRunScore, "plafonds cohérents")
	local core = FsCore.new(FC, "v")
	core:addPlayer("a", 0)
	core:addPlayer("b", 0)
	core:start(0)
	H.ok(core:recordRun("a", s))
	H.eq(core.players.a.runs[1].score, math.floor(s.score))
end)

-- Défaut : la session Glisse n'est ni terminée ni remise à zéro au départ d'une manche (ni au départ de la 2e) : les
-- figures faites pendant le lobby (20 s) ou l'entracte comptent dans la manche suivante, et leur durée aide à franchir
-- minRunSeconds. FreestyleService ne coupe une session que sur sortie de zone / changement de discipline / maxRunSeconds
-- (180 s) / endSession ; FreestyleController n'appelle endSession qu'en fin de manche ("run_end").
H.test("F6 figures faites pendant le lobby non comptées dans la manche 1 (session remise à zéro au départ)", function()
	local ch = chain()
	local runs = {}
	local w
	local function liveSummary(key)
		return function(world)
			local r = runs[key]
			runs[key] = FsValidator.newRun(GlisseConfig, GlisseTricks, "snowboard", world.t, "next") -- nouvelle session (joueur resté en zone)
			return FsValidator.finishRun(r, world.t, tonumber(key))
		end
	end
	w = fsWorld(ch, { summaries = { ["1"] = liveSummary("1"), ["2"] = liveSummary("2") } })
	local t0 = w.t
	-- les deux joueurs sont déjà dans le snowpark : session ouverte avant l'inscription (comme FreestyleService)
	runs["1"] = FsValidator.newRun(GlisseConfig, GlisseTricks, "snowboard", t0, "s1")
	runs["2"] = FsValidator.newRun(GlisseConfig, GlisseTricks, "snowboard", t0, "s2")
	w.join({ "1", "2" })
	-- joueur 1 saute (360°) pendant le lobby, puis reste immobile toute la manche ; joueur 2 ne fait rien
	for _, smp in jumpSamples(w.t + 1) do
		FsValidator.runPush(runs["1"], smp)
	end
	local startedAt
	w.run(w.t + FC.LobbySeconds + 1, 0.5, function()
		local id = w.c.byPlayer["1"]
		local c = id and w.c.contests[id]
		if not startedAt and c and c.core.phase == "running" then
			startedAt = w.t
		end
	end)
	H.ok(startedAt, "manche démarrée")
	local endedAtStart = 0
	for _, e in w.ended do
		if e.t <= startedAt + 0.5 then
			endedAtStart += 1
		end
	end
	local id = w.c.byPlayer["1"]
	local c = w.c.contests[id]
	w.run(startedAt + FC.RunSeconds + FC.SummaryGraceSeconds + 1, 0.5)
	local r1 = c.core.players["1"].runs[1]
	H.ok(r1 ~= nil, "manche 1 enregistrée")
	H.eq(r1.score, 0, string.format("score manche 1 du joueur 1 (sessions coupées au départ : %d)", endedAtStart))
end)

H.test("F7 zones de concours : Config/Competitions vide (no_zone) mais Competitions/init branche Config/FreestyleZones ; join accepté avec ces zones", function()
	local ch = chain()
	local deps = fsWorld(ch).deps
	deps.cfg = FC
	local c = FsController.new(deps)
	local ok, err = c:join("1")
	H.ok(not ok)
	H.eq(err, FsController.Errors.NoZone, "Config brute sans zone")
	local src = fs.readFile(ROOT .. "/ServerScriptService/Competitions/init.luau")
	H.ok(string.find(src, "freestyleCfg.Zones = FreestyleZones", 1, true), "init.luau branche Config/FreestyleZones (concours de bout en bout : tests/qa_tour3.luau C2, C5)")
	local Zones = require("../src/ReplicatedStorage/Config/FreestyleZones")
	deps.cfg = table.clone(FC)
	deps.cfg.Zones = Zones
	H.ok(FsController.new(deps):join("1"), "join accepté avec les zones livrées")
end)

----------------------------------------------------------------------------------------------------
-- RequestEvents
----------------------------------------------------------------------------------------------------
H.test("R1 RequestEvents : Definitions (Function c2s, rate, args vides), un seul gestionnaire, upcoming réel borné (20, 7 jours)", function()
	local d = Defs.Definitions[N.RequestEvents]
	H.ok(d, "déclarée")
	H.eq(d.kind, "Function")
	H.eq(d.direction, "c2s")
	H.ok(type(d.rate) == "table" and d.rate.max >= 1 and d.rate.per > 0, "rate")
	H.eq(#d.args, 0)
	H.ok(not Validator.checkArgs(d.args, { 1e9 }, 1, type), "argument refusé")
	local handlers = {}
	for _, f in ALL_SRC do
		for _ in string.gmatch(f.src, "router%.onInvoke%(Names%.RequestEvents,") do
			table.insert(handlers, f.path)
		end
	end
	H.eq(#handlers, 1, "gestionnaires : " .. table.concat(handlers, ", "))
	local src = fs.readFile(ROOT .. "/ServerScriptService/Events/init.luau")
	H.ok(string.find(src, "EventSchedule%.upcoming%(defs, [%w_%.%(%)]+, 7 %* 86400, 20%)"), "fenêtre 7 j / 20 entrées")
	-- calendrier réel (normalisé comme Events/init), plusieurs instants dont un pendant un événement
	local defs = {}
	for _, entry in EventsConfig.Schedule or EventsConfig.Rotation or {} do
		local def = ES.normalize(entry, Competitions.EventRuntime)
		H.ok(def, "entrée Config/Events invalide : " .. tostring(entry.id))
		table.insert(defs, def)
	end
	H.eq(#defs, 0, "aucun événement programmé sans effet réel")
	local allowed = { id = true, startAt = true, endAt = true, running = true, activity = true, rewardKey = true }
	local sawRunning = false
	for i = 0, 7 * 24 * 4 do
		local now = 1796601600 + i * 900 + 7
		local up = ES.upcoming(defs, now, 7 * 86400, 20)
		H.ok(#up <= 20, "≤ 20 : " .. #up)
		for j, e in up do
			H.ok(e.startAt <= now + 7 * 86400, "dans 7 jours")
			H.ok(e.endAt > now, "pas d'événement fini")
			if j > 1 then
				H.ok(up[j - 1].startAt <= e.startAt, "trié")
			end
			sawRunning = sawRunning or e.running
			for k in e do
				H.ok(allowed[k], "champ inattendu " .. tostring(k))
			end
		end
		-- copie : modifier la réponse ne touche pas la config
		if up[1] then
			up[1].id = "x"
			H.ok(defs[1].id ~= "x" or #defs == 0)
		end
	end
	H.ok(not sawRunning, "aucun événement en cours : calendrier vide")
end)

----------------------------------------------------------------------------------------------------
-- Arène de bataille
----------------------------------------------------------------------------------------------------
-- Instances factices minimales pour exécuter ArenaBuilder.build (aucune rotation : CFrame = translation).
local function fakeRoblox()
	local tags = {}
	local parts = {}
	local function vec3(x, y, z)
		return { X = x, Y = y, Z = z }
	end
	local function cf(x, y, z)
		if type(x) == "table" then
			x, y, z = x.X, x.Y, x.Z
		end
		local c = { Position = vec3(x, y, z) }
		return setmetatable(c, {
			__mul = function(a)
				return a
			end,
		})
	end
	local function inst(class)
		local o = { ClassName = class, _children = {}, _attr = {}, Name = class }
		function o:SetAttribute(k, val)
			self._attr[k] = val
		end
		function o:FindFirstChild(name)
			for _, ch in self._children do
				if ch.Name == name then
					return ch
				end
			end
			return nil
		end
		function o:Destroy() end
		return setmetatable(o, {
			__newindex = function(t, k, val)
				if k == "Parent" and val then
					table.insert(val._children, t)
				end
				rawset(t, k, val)
			end,
		})
	end
	local workspace = inst("Workspace")
	local env = {
		game = {
			GetService = function(_, name)
				if name == "CollectionService" then
					return {
						AddTag = function(_, o, tag)
							tags[o] = tags[o] or {}
							tags[o][tag] = true
						end,
					}
				elseif name == "Workspace" then
					return workspace
				end
				return {
					WaitForChild = function(self2, n)
						return { __name = n, WaitForChild = self2.WaitForChild }
					end,
				}
			end,
		},
		Instance = {
			new = function(class)
				local o = inst(class)
				if class == "Part" then
					table.insert(parts, o)
				end
				return o
			end,
		},
		Vector3 = { new = vec3 },
		CFrame = {
			new = cf,
			Angles = function()
				return cf(0, 0, 0)
			end,
		},
		Color3 = {
			new = function()
				return {}
			end,
			fromRGB = function()
				return {}
			end,
		},
		Enum = setmetatable({}, {
			__index = function(_, k)
				return setmetatable({}, {
					__index = function(_, v2)
						return k .. "." .. v2
					end,
				})
			end,
		}),
		math = math,
		string = string,
		table = table,
		ipairs = ipairs,
		pairs = pairs,
		assert = assert,
		tostring = tostring,
		type = type,
		require = function(n)
			local map = { Arenas = Arenas, World = World, Limits = Limits, Competitions = Competitions, ArenaKit = ArenaKit }
			return assert(map[n.__name], "require " .. tostring(n.__name))
		end,
	}
	return env, parts, tags
end

H.test("A1 arène : ArenaKit.validate OK, ArenaBuilder exécuté, NoGlideZone englobe sol, abris, spawns, joueur debout et en saut", function()
	for _, a in Arenas do
		local errs = ArenaKit.validate(a, World, Competitions)
		H.eq(#errs, 0, table.concat(errs, " ; "))
	end
	local env, parts, tags = fakeRoblox()
	local AB = luau.load(fs.readFile(ROOT .. "/ServerScriptService/Tracks/ArenaBuilder.luau"), { debugName = "ArenaBuilder", environment = env })()
	AB.buildAll()
	for _, a in Arenas do
		local box
		for _, p in parts do
			if tags[p] and tags[p][Limits.NoGlideTag] then
				box = box or p
			end
		end
		H.ok(box, "zone NoGlide taguée")
		H.ok(box.CanCollide == false and box.Transparency == 1, "invisible et traversable")
		local function inside(x, y, z)
			local c = box.CFrame.Position
			return Plausibility.insideBox({ X = x - c.X, Y = y - c.Y, Z = z - c.Z }, box.Size)
		end
		for _, p in parts do
			if p ~= box then
				local c = p.CFrame.Position
				for _, sx in { -1, 1 } do
					for _, sz in { -1, 1 } do
						H.ok(inside(c.X + sx * p.Size.X / 2, c.Y, c.Z + sz * p.Size.Z / 2), "part hors zone : " .. p.Name)
					end
				end
			end
		end
		for _, sp in a.spawns do
			H.ok(inside(sp.X, sp.Y + 0.5, sp.Z), "spawn debout")
			H.ok(inside(sp.X, sp.Y + 25, sp.Z), "spawn en saut (+25)")
		end
		for _, list in a.teamSpawns do
			for _, sp in list do
				H.ok(inside(sp.X, sp.Y + 0.5, sp.Z), "spawn d'équipe")
			end
		end
	end
end)

local function arenaBattleWorld(ch, mode)
	local cfg = table.clone(Competitions.Battle)
	cfg.Arenas = Arenas -- comme SnowBattle/init.luau (battleCfg.Arenas = Config/Arenas)
	local w = { t = 3000000, sent = {}, positions = {}, inMatch = {}, respawns = {}, gone = {} }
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
		end,
		respawn = function(key, pos)
			w.positions[key] = pos
			table.insert(w.respawns, pos)
		end,
		progression = ch.progression,
	}
	w.c = BattleController.new(w.deps)
	w.mode = mode
	return w
end

H.test("A2 bataille sur l'arène réelle (ffa et teams) : InMatch posé puis retiré, apparitions dans le plateau, un versement par joueur", function()
	local plain
	for _, p in World.plains do
		if p.id == Arenas[1].plain then
			plain = p
		end
	end
	for _, mode in { "ffa", "teams" } do
		local ch = chain()
		local w = arenaBattleWorld(ch, mode)
		local keys = { "1", "2", "3", "4" }
		for _, k in keys do
			local ok, err = w.c:join(k, mode)
			H.ok(ok, mode .. " join " .. tostring(err))
			w.t += Competitions.Battle.ActionCooldown + 0.01
		end
		local deadline = w.t + 400
		local sawRunning, match = false, nil
		while w.t < deadline do
			w.t += 0.1
			local _, m = next(w.c.matches)
			match = match or m
			if m and m.core.phase == "running" and not sawRunning then
				sawRunning = true
				for _, k in keys do
					H.eq(w.inMatch[k], true, mode .. " InMatch " .. k)
				end
			end
			w.c:tick(w.t)
			if sawRunning and next(w.c.matches) == nil then
				break
			end
		end
		H.ok(sawRunning, mode .. " : match démarré")
		H.eq(next(w.c.matches), nil, mode .. " : match terminé (limite de temps)")
		H.eq(match.arena.id, Arenas[1].id)
		for _, k in keys do
			H.eq(w.inMatch[k], false, mode .. " InMatch retiré " .. k)
			H.ok(#ch.reportsOf(k) <= 1, mode .. " au plus un versement " .. k)
		end
		H.ok(#w.respawns >= 4, mode .. " : apparitions")
		for _, p in w.respawns do
			H.ok(math.abs(p.X - plain.cx) <= plain.halfX and math.abs(p.Z - plain.cz) <= plain.halfZ, mode .. " apparition hors plateau")
		end
	end
end)

----------------------------------------------------------------------------------------------------
-- Secteur Mélèzes : pistes, remontées, accès
----------------------------------------------------------------------------------------------------
H.test("M1 Mélèzes : pistes valides (TrackKit.validate), remontées ouvertes = secteur validé (piste desservie valide, gares sur un plateau d'où part une piste)", function()
	local bySector = {}
	for _, d in Registry.all() do
		local errs = TrackKit.validate(d)
		H.eq(#errs, 0, d.id .. " : " .. table.concat(errs, " ; "))
		bySector[d.sector or "?"] = bySector[d.sector or "?"] or {}
		table.insert(bySector[d.sector or "?"], d)
	end
	H.ok(bySector.melezes and #bySector.melezes >= 3, "3 bleues Mélèzes au moins")
	local function plainAt(x, z, margin)
		for _, p in World.plains do
			if math.abs(x - p.cx) <= p.halfX + margin and math.abs(z - p.cz) <= p.halfZ + margin then
				return p
			end
		end
		return nil
	end
	local starts = {}
	for _, d in Registry.all() do
		if not d.devOnly then
			local r = TrackKit.race(TrackKit.prepare(d, 4))
			table.insert(starts, { id = d.id, X = r.start.X, Z = r.start.Z })
		end
	end
	for _, l in Lifts.list(false) do
		if l.id == "telecabine_village" or l.id == "telesiege_melezes" then
			H.eq(l.enabled, true, l.id .. " ouverte")
			-- La télécabine ouvre par une licence au choix (bleue ou parc), sans piste imposée ; elle dessert toujours la Vallée.
			local gate = TracksReg.get(if l.anyLicense then "bleue_vallee" else l.gateTrack)
			H.ok(gate, l.id .. " gateTrack connu : " .. tostring(l.gateTrack))
			H.eq(gate.sector, "melezes", l.id .. " dessert le secteur Mélèzes")
			for _, t in bySector[gate.sector] do
				H.eq(#TrackKit.validate(t), 0, t.id)
			end
			H.ok(table.find(l.anyLicense or { l.license }, TrackKit.requiredLicense(gate)), l.id .. " licence remontée = licence de la piste desservie")
			local top = plainAt(l.top.x, l.top.z, 0)
			H.ok(top, l.id .. " gare haute sur un plateau")
			local served = 0
			for _, s in starts do
				if math.abs(s.X - top.cx) <= top.halfX + 10 and math.abs(s.Z - top.cz) <= top.halfZ + 10 then
					served += 1
				end
			end
			H.ok(served >= 1, l.id .. " : au moins une piste part du plateau d'arrivée " .. top.id)
		end
		if l.enabled then
			if l.gateTrack then
				H.ok(TracksReg.get(l.gateTrack), l.id .. " gateTrack inconnu")
			end
		end
	end
end)

H.test("M2 canEnterTrack réel : niveau 1 refusé sur bleue Mélèzes (minLevel >= 5), niveau élevé accepté", function()
	local ch = chain()
	local low, high = ch.player("21"), ch.player("22")
	ch.section("22", "wallet").xp = 10 ^ 7
	for _, id in { "bleue_meleze", "bleue_cime", "bleue_combe", "bleue_vallee" } do
		local r = ch.P.canEnterTrack(low, id)
		H.eq(type(r), "table", "contrat : table { ok, reason?, minLevel? }")
		H.eq(r.ok, false, id .. " niveau 1")
		H.ok(r.minLevel >= ProgressionConfig.Sectors.melezes.minLevel, id .. " minLevel " .. tostring(r.minLevel))
		H.eq(ch.P.canEnterTrack(high, id).ok, true, id .. " niveau élevé")
	end
	-- remontées : LiftService lit res.ok (contrat table) avant LiftLogic.board
	local lift = fs.readFile(ROOT .. "/ServerScriptService/Lifts/LiftService.server.luau")
	H.ok(
		string.find(lift, 'if not ok or type(res) ~= "table" then\n\t\t\t\t\t\tallowed = false\n\t\t\t\t\telse\n\t\t\t\t\t\tallowed = res.ok == true', 1, true),
		"LiftService : contrat table respecté"
	)
end)

-- Régression : Competitions/init.luau comparait le retour de canEnterTrack (table { ok, ... }) à `true` -> toute inscription
-- refusée (signalé par cette QA, corrigé en 4638b47d). Exécute la closure réelle avec le vrai Progression.
H.test("M3 RaceService.canEnter (closure réelle + vrai Progression) : un joueur autorisé par canEnterTrack doit pouvoir s'inscrire", function()
	local src = fs.readFile(ROOT .. "/ServerScriptService/Competitions/init.luau")
	local body = string.match(src, "canEnter = function%(key, trackId%)(.-)\n\t\tend,")
	H.ok(body, "closure canEnter introuvable")
	local ch = chain()
	ch.section("31", "wallet").xp = 10 ^ 7
	local canEnter = luau.load("return function(key, trackId)" .. body .. "\nend", {
		debugName = "canEnter",
		environment = { playersByKey = { ["31"] = ch.player("31"), ["33"] = ch.player("33") }, progression = ch.P, pcall = pcall, type = type },
	})()
	H.eq(canEnter("33", "bleue_meleze"), false, "niveau 1 refusé sur bleue Mélèzes")
	H.eq(ch.P.canEnterTrack(ch.player("31"), "bleue_meleze").ok, true, "Progression autorise")
	H.eq(canEnter("31", "bleue_meleze"), true, "RaceService.canEnter autorise")
	H.eq(canEnter("32", "bleue_meleze"), true, "joueur inconnu : contrat non disponible -> pas de restriction")
end)

H.finish("qa_freestyle")
