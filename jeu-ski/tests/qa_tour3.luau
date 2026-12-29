-- QA tour 3 (2026-12-16, branche claude/ski-integration, 964eac40). Exécute le VRAI code partout où c'est possible :
--   G : GlisseTricks + FreestyleValidator (trajectoires paraboliques synthétiques poussées dans runPush, grabs annoncés) ;
--   R : GlisseServer.server.luau chargé sous Lune (@lune/luau) avec un faux moteur (CollectionService, personnages,
--       AntiExploit, RemoteRouter, Progression.canEnterTrack, FreestyleApi) : retour au départ et choix du TrackSpawn ;
--   C : FreestyleController + FreestyleContestCore + vrai Progression/init.luau + vraie EconomyCore (chaîne recopiée de
--       tests/qa_freestyle.luau) ; Competitions/init.luau chargé avec un faux moteur pour exécuter la vraie closure isBusy ;
--   D : DescentValidator (vrai) sur la géométrie réelle des pistes (TrackKit.prepare) + Rewards.payout + vrai Progression ;
--   E : PlayerSettings/init.luau (vrai) branché sur le vrai Progression (prime de tutoriel) et la vraie EconomyCore.
-- Aucun module de src/ n'est modifié.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local H = require("./lib/harness")

local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame

local Rewards = require("../src/ReplicatedStorage/Config/Rewards")
local EconomyConfig = require("../src/ReplicatedStorage/Config/Economy")
local Products = require("../src/ReplicatedStorage/Config/Products")
local ProgressionConfig = require("../src/ReplicatedStorage/Config/Progression")
local Competitions = require("../src/ReplicatedStorage/Config/Competitions")
local FreestyleZones = require("../src/ReplicatedStorage/Config/FreestyleZones")
local Limits = require("../src/ReplicatedStorage/Config/Limits")
local UIConfig = require("../src/ReplicatedStorage/Config/UI")
local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local GlisseConfig = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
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
local GlissePolicy = require("../src/ServerScriptService/Glisse/GlissePolicy")
local FsValidator = require("../src/ServerScriptService/Glisse/FreestyleValidator")
local DescentValidator = require("../src/ServerScriptService/Glisse/DescentValidator")
local DescentRewards = require("../src/ServerScriptService/Descent/DescentRewards")
local FsCore = require("../src/ServerScriptService/Competitions/FreestyleContestCore")
local FsController = require("../src/ServerScriptService/Competitions/FreestyleController")
local Activity = require("../src/ServerScriptService/Competitions/Activity")
local SettingsCore = require("../src/ServerScriptService/PlayerSettings/SettingsCore")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local reasons = ReasonTable.build(EconomyConfig, Rewards, Products)
local MIN_RUN = EconomyConfig.AntiFarm.minRunSeconds
local DAY = 20000 * 86400
local FC = Competitions.Freestyle
local N = Defs.Names
local TC = GlisseConfig.tricks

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
-- Chaîne réelle Progression (init.luau) -> EconomyCore (recopiée de tests/qa_freestyle.luau)
----------------------------------------------------------------------------------------------------
local TracksReg = {}
do
	local byId = {}
	for _, d in Registry.all() do
		byId[d.id] = d
		if d.race == nil then
			d.race = TrackKit.race(TrackKit.prepare(d, 4)) -- comme Config/Tracks/init.luau
		end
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

local function node(mod)
	return { __mod = mod }
end

local function chain(opts)
	opts = opts or {}
	local RS = {
		Config = { Progression = node(ProgressionConfig), Rewards = node(Rewards), Economy = node(EconomyConfig), Tracks = node(TracksReg), UI = node(UIConfig) },
		Remotes = { Definitions = node(Defs) },
	}
	local env = {
		game = {
			BindToClose = function() end,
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
		warn = function() end,
	}
	local P = luau.load(fs.readFile(ROOT .. "/ServerScriptService/Progression/init.luau"), { debugName = "Progression", environment = env })()
	local ch = { P = P, store = {}, data = {}, grants = {}, reports = {}, players = {}, failGrant = nil }
	local clock = { t = DAY + 3600 }
	ch.clock = clock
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
	ch.playerData = {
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
	}
	P.init({
		playerData = ch.playerData,
		economy = {
			grant = function(player, reason, amounts, o)
				local key = tostring(player.UserId)
				if ch.failGrant and ch.failGrant(reason) then
					local r = { ok = false, err = "qa_forced_failure" }
					table.insert(ch.grants, { key = key, reason = reason, amounts = table.clone(amounts), txId = o and o.txId, r = r })
					return r
				end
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
-- Trajectoires synthétiques (sol plat y = 0, glisse vers -Z à 30 studs/s, vol parabolique à la gravité de glisse)
----------------------------------------------------------------------------------------------------
local DT = 1 / GlisseConfig.freestyle.sampleRate

-- o = { airTime, spin (rad), grab?, grabAt? (s après le décollage), hold?, gravity?, gap? (s au sol avant) }
-- Retour : événements runPush, résultats claimGrab, instant de fin.
local function jump(run, t0, o)
	local evs, claims = {}, {}
	local t, z = t0, o.z0 or 0
	local function push(s)
		for _, e in FsValidator.runPush(run, s) do
			table.insert(evs, e)
		end
	end
	local groundN = math.max(6, math.floor((o.gap or 0) / DT))
	for _ = 1, groundN do
		push({ t = t, x = 0, y = 0, z = z, groundY = 0, yaw = 0 })
		t += DT
		z -= 30 * DT
	end
	local g = o.gravity or GlisseConfig.world.gravity
	local T = o.airTime
	local v0 = GlisseConfig.world.gravity * T / 2 -- vitesse de décollage calculée pour la gravité RÉELLE
	local tk = t - DT
	local grabbed = false
	while true do
		local tau = t - tk
		local y = v0 * tau - 0.5 * g * tau * tau
		if y <= 0 then
			break
		end
		push({ t = t, x = 0, y = y, z = z, groundY = 0, yaw = (o.spin or 0) * math.min(1, tau / T) })
		if o.grab and not grabbed and tau >= (o.grabAt or 0.3) then
			grabbed = true
			table.insert(claims, table.pack(FsValidator.claimGrab(run.tracker, o.grab, o.hold or 1, t)))
		end
		t += DT
		z -= 30 * DT
	end
	for _ = 1, 4 do
		push({ t = t, x = 0, y = 0, z = z, groundY = 0, yaw = o.spin or 0 })
		t += DT
		z -= 30 * DT
	end
	return evs, claims, t
end

local function tricksOf(evs)
	local out = {}
	for _, e in evs do
		if e.trick then
			table.insert(out, e.trick)
		end
	end
	return out
end

local TWO_PI = 2 * math.pi

----------------------------------------------------------------------------------------------------
-- G : Glisse — grabs et figures
----------------------------------------------------------------------------------------------------
H.test("G1 grab seul (vol < bigAirTime, rotation 0 ou 90°) : aucune figure, grab non décompté", function()
	-- logique pure
	H.eq(GlisseTricks.evaluate(TC, { airTime = TC.bigAirTime - 1e-3, airYaw = 0, grab = "method", grabHold = 3 }), nil, "grab seul pur")
	H.eq(GlisseTricks.evaluate(TC, { airTime = TC.bigAirTime - 1e-3, airYaw = math.rad(90), grab = "method", grabHold = 3 }), nil, "grab + 90°")
	H.eq(GlisseTricks.evaluate(TC, { airTime = TC.bigAirTime - 1e-3, airYaw = math.rad(130), grab = "nose", grabHold = 3 }), nil, "grab + 130° (hors tolérance 180)")
	H.ok(GlisseTricks.evaluate(TC, { airTime = TC.bigAirTime, airYaw = 0, grab = "method", grabHold = 3 }), "témoin : grand vol (bigAirTime) compté")
	-- chaîne serveur : vrai FreestyleValidator + vraie session GlisseTricks, grab annoncé pendant le vol
	local run = FsValidator.newRun(GlisseConfig, GlisseTricks, "ski", 0, "g1")
	local evs, claims = jump(run, 0, { airTime = 0.6, spin = 0, grab = "method", grabAt = 0.3, hold = 3 })
	H.eq(#claims, 1, "grab annoncé en vol")
	H.ok(claims[1][1] == true, "grab accepté par claimGrab : " .. tostring(claims[1][2]))
	local landed = false
	for _, e in evs do
		if e.type == "land" then
			landed = true
			H.eq(e.air.grab, "method", "le grab est bien transmis à la réception")
		end
		H.ok(e.type ~= "rejected", "rejet inattendu : " .. tostring(e.reason))
	end
	H.ok(landed, "réception vue par le serveur")
	H.eq(#tricksOf(evs), 0, "aucune figure")
	H.eq(run.session.tricksLanded, 0)
	H.eq(run.session.grabsCounted, 0, "grab non décompté du plafond")
	local s = FsValidator.finishRun(run, 30, 1)
	H.eq(s.score, 0, "score")
end)

H.test("G2 au-delà de maxGrabsPerSession : figures toujours comptées, grab ignoré ; les grabs seuls n'usent pas le quota", function()
	local run = FsValidator.newRun(GlisseConfig, GlisseTricks, "ski", 0, "g2")
	local t = 0
	-- 3 grabs seuls d'abord (ne doivent pas consommer le quota)
	for _ = 1, 3 do
		local _, _, t2 = jump(run, t, { airTime = 0.6, spin = 0, grab = "method", gap = 3 })
		t = t2
	end
	H.eq(run.session.grabsCounted, 0)
	local all = {}
	local n = TC.maxGrabsPerSession + 3
	for _ = 1, n do
		local evs, claims, t2 = jump(run, t, { airTime = 0.9, spin = TWO_PI, grab = "method", gap = 3 })
		t = t2
		H.ok(claims[1] and claims[1][1] == true, "grab annoncé accepté")
		for _, tr in tricksOf(evs) do
			table.insert(all, tr)
		end
	end
	H.eq(#all, n, "toutes les figures honnêtes comptées")
	local withGrab = 0
	for i, tr in all do
		H.eq(tr.spin, 360, "rotation " .. i)
		if tr.grab then
			withGrab += 1
			H.ok(i <= TC.maxGrabsPerSession, "grab compté après le plafond (figure " .. i .. ")")
		end
	end
	H.eq(withGrab, TC.maxGrabsPerSession, "grabs comptés")
	H.eq(run.session.grabsCounted, TC.maxGrabsPerSession)
	-- la figure après plafond vaut la même chose qu'une figure sans grab
	H.ok(all[n].points > 0 and all[n].points < all[1].points, "points après plafond : sans le grab")
	H.eq(all[1].points - all[n].points, TC.grabs.method, "écart = valeur du grab")
end)

H.test("G3 figure honnête avec grab (360 + method, grand vol 0° + indy) toujours comptée, grab inclus", function()
	local a = FsValidator.newRun(GlisseConfig, GlisseTricks, "ski", 0, "g3a")
	local b = FsValidator.newRun(GlisseConfig, GlisseTricks, "ski", 0, "g3b")
	local ea = jump(a, 0, { airTime = 0.9, spin = TWO_PI, grab = "method" })
	local eb = jump(b, 0, { airTime = 0.9, spin = TWO_PI })
	local ta, tb = tricksOf(ea)[1], tricksOf(eb)[1]
	H.ok(ta and tb, "figures comptées")
	H.eq(ta.grab, "method")
	H.eq(ta.points - tb.points, TC.grabs.method, "grab ajouté aux points")
	-- grand vol sans rotation + grab
	local c = FsValidator.newRun(GlisseConfig, GlisseTricks, "snowboard", 0, "g3c")
	local tc = tricksOf((jump(c, 0, { airTime = 1.0, spin = 0, grab = "indy" })))[1]
	H.ok(tc, "grand vol + grab compté")
	H.eq(tc.grab, "indy")
	-- grab annoncé trop tôt (maintien observé < grabMinHold) : la figure reste comptée, sans grab
	local d = FsValidator.newRun(GlisseConfig, GlisseTricks, "ski", 0, "g3d")
	local td = tricksOf((jump(d, 0, { airTime = 0.9, spin = TWO_PI, grab = "method", grabAt = 0.05, hold = 3 })))[1]
	H.ok(td, "figure comptée")
	H.eq(td.grab, nil, "maintien borné par la durée observée")
	H.eq(d.session.grabsCounted, 0)
	-- annonces invalides
	local e = FsValidator.newRun(GlisseConfig, GlisseTricks, "ski", 0, "g3e")
	H.eq(select(2, FsValidator.claimGrab(e.tracker, "method", 1, 0)), "not_airborne")
	H.eq(select(2, FsValidator.claimGrab(e.tracker, "kangaroo", 1, 0)), "unknown_grab")
	e.tracker.inAir, e.tracker.phase = true, { t0 = 0, grab = nil, grabHold = 0 }
	H.eq(select(2, FsValidator.claimGrab(e.tracker, "method", 0 / 0, 1)), "invalid_hold")
	H.eq(select(2, FsValidator.claimGrab(e.tracker, "method", -1, 1)), "invalid_hold")
	H.ok(FsValidator.claimGrab(e.tracker, "method", 1, 1))
	H.eq(select(2, FsValidator.claimGrab(e.tracker, "indy", 1, 1)), "already_grabbed")
end)

H.test("G4 FreestyleValidator.lineResidual stable quand os.clock est grand (horloge serveur de plusieurs semaines)", function()
	-- trajectoire horizontale PARFAITEMENT rectiligne (30 studs/s, 27 échantillons à 30 Hz), décalée dans le temps
	local worst, at = 0, 0
	for _, off in { 1e5, 1e6, 3e6, 5e6, 7e6 } do
		for k = 0, 100 do
			local base = off + k * 0.37 + 0.0123
			local ts, zs = {}, {}
			for i = 0, 26 do
				table.insert(ts, base + i / 30)
				table.insert(zs, -30 * i / 30)
			end
			local r = FsValidator.lineResidual(ts, zs)
			if r > worst then
				worst, at = r, off
			end
		end
	end
	H.ok(
		worst <= GlisseConfig.freestyle.horizontalMaxResidual,
		string.format(
			"résidu %.2f studs (seuil %.1f) pour une droite parfaite à t ~ %.0e s : saut honnête rejeté « ballistic » + AntiExploit.flag",
			worst,
			GlisseConfig.freestyle.horizontalMaxResidual,
			at
		)
	)
end)

----------------------------------------------------------------------------------------------------
-- R : GlisseServer.server.luau exécuté avec un faux moteur
----------------------------------------------------------------------------------------------------
local function fakePart(props)
	return {
		Position = props.pos,
		Size = props.size or Vector3.new(16, 0.4, 16),
		attrs = props.attrs or {},
		IsA = function(_, cls)
			return cls == "BasePart" or cls == "Part"
		end,
		IsDescendantOf = function()
			return true
		end,
		GetAttribute = function(self, n)
			return self.attrs[n]
		end,
	}
end

local function loadGlisseServer(o)
	local log = {}
	local handlers = {}
	local tagged = { [GlisseConfig.tracks.spawnTag] = o.pads or {}, [GlisseConfig.tracks.gateTag] = o.gates or {} }
	local onTrack = if o.onTrack == nil then true else o.onTrack
	local RS = {
		Modules = {
			Glisse = {
				GlisseConfig = node(GlisseConfig),
				GlisseZones = node(o.zones or {
					newTrackArea = function()
						return {}
					end,
					restartOrder = function()
						return {}
					end,
					onTrack = function()
						return onTrack
					end,
				}),
			},
		},
		Remotes = { Definitions = node(Defs) },
		Config = { Limits = node(Limits), Tracks = node(TracksReg) },
		Shared = { TrackKit = node(TrackKit) },
	}
	local AntiExploit = {
		flag = function(_, kind, why)
			table.insert(log, "flag:" .. tostring(kind) .. ":" .. tostring(why))
		end,
		allowMovement = function(_, s)
			table.insert(log, "allowMovement:" .. tostring(s))
		end,
	}
	if o.closeWindow ~= false then
		AntiExploit.closeWindow = function(_, ref)
			table.insert(log, "closeWindow")
			log.ref = ref
		end
	end
	local SSS = {
		RemoteRouter = node({
			on = function(name, fn)
				handlers[name] = fn
			end,
			fire = function(name, _, payload)
				table.insert(log, "fire:" .. name)
				log.fired = payload
			end,
		}),
		Progression = node(o.progression),
		AntiExploit = node(AntiExploit),
	}
	local services = {
		CollectionService = {
			GetTagged = function(_, tag)
				return tagged[tag] or {}
			end,
		},
		Players = {
			PlayerAdded = { Connect = function() end },
			PlayerRemoving = { Connect = function() end },
			GetPlayers = function()
				return {}
			end,
		},
		PhysicsService = {
			RegisterCollisionGroup = function() end,
			CollisionGroupSetCollidable = function() end,
		},
		ReplicatedStorage = RS,
		ServerScriptService = {
			FindFirstChild = function(_, n)
				return SSS[n]
			end,
		},
		Workspace = {
			GetAttribute = function()
				return nil
			end,
			FindFirstChild = function()
				return nil
			end,
			SetAttribute = function() end,
		},
		RunService = {
			IsStudio = function()
				return false
			end,
		},
	}
	local env = {
		game = {
			BindToClose = function() end,
			GetService = function(_, n)
				return assert(services[n], "service " .. n)
			end,
		},
		script = {
			Parent = {
				GlissePolicy = node(GlissePolicy),
				GlisseEquipment = node({
					rootOffset = function()
						return 3
					end,
					equip = function() end,
				}),
				DevTrack = node({
					build = function()
						return nil
					end,
				}),
				DescentApi = if o.descentApi then node(o.descentApi) else nil,
				FreestyleApi = node({
					endSession = function()
						table.insert(log, "endSession")
					end,
				}),
			},
		},
		require = function(n)
			return n.__mod
		end,
		task = {
			spawn = function(f, ...)
				local co = coroutine.create(f)
				local ok, err = coroutine.resume(co, ...)
				if not ok then
					table.insert(log, "spawnError:" .. tostring(err))
				end
			end,
			wait = function()
				coroutine.yield()
			end,
		},
		warn = function() end,
		Vector3 = Vector3,
		CFrame = CFrame,
	}
	luau.load(fs.readFile(ROOT .. "/ServerScriptService/Glisse/GlisseServer.server.luau"), { debugName = "GlisseServer", environment = env })()
	local gs = { log = log, handlers = handlers }
	function gs.player(userId, pos, attrs)
		local rootData = { Position = pos, CFrame = CFrame.new(pos) }
		local root = setmetatable({}, {
			__index = rootData,
			__newindex = function(_, k, v)
				if k == "CFrame" then
					table.insert(log, "teleport")
					log.teleportTo = v
				end
				rootData[k] = v
			end,
		})
		local cattrs = attrs or { GlisseDiscipline = "ski" }
		local character = {
			GetAttribute = function(_, n)
				return cattrs[n]
			end,
			FindFirstChildOfClass = function(_, cls)
				if cls == "Humanoid" then
					return { Health = 100, SeatPart = nil }
				end
				return nil
			end,
			FindFirstChild = function(_, n)
				if n == "HumanoidRootPart" then
					return root
				end
				return nil
			end,
		}
		local player = { UserId = userId, Parent = {}, Character = character }
		function player.GetAttribute()
			return nil
		end
		function player.RequestStreamAroundAsync()
			table.insert(log, "stream")
		end
		return player
	end
	function gs.restart(player)
		return pcall(handlers[N.GlisseRestart], player)
	end
	return gs
end

local PAD_A = Vector3.new(0, 100, 0) -- proche, piste bleue
local PAD_B = Vector3.new(400, 50, 0) -- loin, piste verte
local function twoPads()
	return {
		fakePart({ pos = PAD_A, attrs = { TrackId = "bleue_meleze" } }),
		fakePart({ pos = PAD_B, attrs = { TrackId = "verte_ecureuils" } }),
	}, {
		fakePart({ pos = Vector3.new(0, 100, -30), attrs = { TrackId = "bleue_meleze", Kind = "start" } }),
		fakePart({ pos = Vector3.new(400, 50, -30), attrs = { TrackId = "verte_ecureuils", Kind = "start" } }),
	}
end

local function indexOf(log, what)
	for i, e in ipairs(log) do
		if e == what then
			return i
		end
	end
	return nil
end

H.test("R1 canEnterTrack { ok = false } sur la piste la plus proche : placé sur le TrackSpawn accessible, jamais sur l'autre", function()
	local pads, gates = twoPads()
	local calls = {}
	local gs = loadGlisseServer({
		pads = pads,
		gates = gates,
		progression = {
			canEnterTrack = function(player, trackId)
				table.insert(calls, { player = player, trackId = trackId })
				return { ok = trackId ~= "bleue_meleze", reason = "level", minLevel = 5 }
			end,
		},
	})
	H.ok(gs.handlers[N.GlisseRestart], "gestionnaire GlisseRestart enregistré")
	local p = gs.player(1, Vector3.new(5, 103, 5))
	local ok, err = gs.restart(p)
	H.ok(ok, tostring(err))
	H.ok(#calls >= 2, "canEnterTrack consulté pour chaque plateforme")
	for _, c in calls do
		H.ok(c.player == p, "canEnterTrack reçoit le joueur serveur")
	end
	H.ok(indexOf(gs.log, "teleport"), "téléporté : " .. table.concat(gs.log, ","))
	local dest = gs.log.teleportTo.Position
	H.ok((dest - PAD_B).Magnitude < 5, "placé sur la plateforme verte (accessible) : " .. tostring(dest))
	H.ok((dest - PAD_A).Magnitude > 100, "jamais sur la plateforme bleue refusée")
	H.ok(gs.log.fired and (gs.log.fired.Position - PAD_B).Magnitude < 5, "GlisseRestartOk porte la destination accessible")
	-- toutes les pistes refusées : aucune téléportation, aucune réponse, aucune fin de session
	local gs2 = loadGlisseServer({
		pads = pads,
		gates = gates,
		progression = {
			canEnterTrack = function()
				return { ok = false, reason = "level" }
			end,
		},
	})
	local ok2 = gs2.restart(gs2.player(2, Vector3.new(5, 103, 5)))
	H.ok(ok2)
	H.eq(indexOf(gs2.log, "teleport"), nil, "aucune téléportation")
	H.eq(indexOf(gs2.log, "fire:" .. N.GlisseRestartOk), nil, "aucune réponse")
	H.eq(indexOf(gs2.log, "endSession"), nil, "aucune session terminée pour rien")
	-- contrat non respecté (booléen, chaîne) : traité comme refus (comportement sûr)
	for _, bad in { true, { ok = "true" }, { ok = 1 }, "ok" } do
		local gs3 = loadGlisseServer({
			pads = { pads[1] },
			gates = gates,
			progression = {
				canEnterTrack = function()
					return bad
				end,
			},
		})
		gs3.restart(gs3.player(3, Vector3.new(5, 103, 5)))
		H.eq(indexOf(gs3.log, "teleport"), nil, "retour non table {ok=true} refusé : " .. tostring(bad))
	end
end)

H.test("R2 canEnterTrack qui lève une erreur : sans danger (pas d'erreur propagée, piste ignorée, autre piste choisie)", function()
	local pads, gates = twoPads()
	local gs = loadGlisseServer({
		pads = pads,
		gates = gates,
		progression = {
			canEnterTrack = function(_, trackId)
				if trackId == "bleue_meleze" then
					error("panne Progression")
				end
				return { ok = true }
			end,
		},
	})
	local ok, err = gs.restart(gs.player(4, Vector3.new(5, 103, 5)))
	H.ok(ok, "erreur propagée : " .. tostring(err))
	H.ok(gs.log.teleportTo and (gs.log.teleportTo.Position - PAD_B).Magnitude < 5, "placé sur la piste dont l'accès a été vérifié")
	-- erreur sur toutes les pistes : rien
	local gs2 = loadGlisseServer({
		pads = pads,
		gates = gates,
		progression = {
			canEnterTrack = function()
				error("panne totale")
			end,
		},
	})
	local ok2, err2 = gs2.restart(gs2.player(5, Vector3.new(5, 103, 5)))
	H.ok(ok2, tostring(err2))
	H.eq(indexOf(gs2.log, "teleport"), nil)
	H.eq(indexOf(gs2.log, "fire:" .. N.GlisseRestartOk), nil)
	for _, e in gs2.log do
		H.ok(not string.find(e, "spawnError", 1, true), e)
	end
end)

H.test("R2bis « Recommencer » sur les vraies pistes : mi-pente et arrivée -> départ de SA piste ; refusée -> accessible ; en remontée ou bataille -> rien", function()
	local pads, starts = {}, {}
	for _, def in TracksReg.list(false) do
		local s = TrackKit.pointAt(TrackKit.prepare(def), 0)
		starts[def.id] = Vector3.new(s.x, s.y, s.z)
		table.insert(pads, fakePart({ pos = starts[def.id], attrs = { TrackId = def.id } }))
	end
	local live, last, denied = nil, nil, {}
	local gs = loadGlisseServer({
		pads = pads,
		gates = {},
		zones = require("../src/ReplicatedStorage/Modules/Glisse/GlisseZones"),
		descentApi = {
			getLive = function()
				return live and { trackId = live }
			end,
			lastTrack = function()
				return last
			end,
		},
		progression = {
			canEnterTrack = function(_, trackId)
				return { ok = not denied[trackId] }
			end,
		},
	})
	local uid = 100
	local function restartFrom(id: string, fraction: number, attrs)
		uid += 1
		gs.log.teleportTo = nil
		local prep = TrackKit.prepare(TracksReg.get(id))
		local p = TrackKit.pointAt(prep, prep.length * fraction)
		local ok, err = gs.restart(gs.player(uid, Vector3.new(p.x, TrackKit.heightAt(prep, p.x, p.z) + 3.5, p.z), attrs))
		H.ok(ok, tostring(err))
		if not gs.log.teleportTo then
			return nil
		end
		for trackId, pos in starts do
			if (gs.log.teleportTo.Position - pos).Magnitude < 6 then
				return trackId
			end
		end
		return "ailleurs"
	end
	for _, id in { "verte_prairie", "verte_ecureuils", "verte_sousbois", "bleue_cime", "bleue_vallee" } do
		for _, f in { 0.5, 0.8, 1 } do
			live, last = nil, nil
			H.eq(restartFrom(id, f), id, "sans descente, " .. id .. " à " .. f)
			live = id
			H.eq(restartFrom(id, f), id, "descente en cours")
			live, last = nil, id
			H.eq(restartFrom(id, f), id, "dernière descente")
		end
	end
	live, last = nil, "bleue_cime"
	H.eq(restartFrom("verte_prairie", 0.5), "verte_prairie", "une ancienne descente lointaine ne sert pas de téléporteur")
	denied.verte_prairie = true
	live, last = "verte_prairie", "verte_prairie"
	local other = restartFrom("verte_prairie", 0.9)
	H.ok(other ~= nil and other ~= "verte_prairie", "piste refusée par Progression : jamais choisie, même en cours")
	denied = {}
	H.eq(restartFrom("verte_prairie", 0.5, { GlisseDiscipline = "ski", OnLift = true }), nil, "en remontée")
	H.eq(restartFrom("verte_prairie", 0.5, { GlisseDiscipline = "ski", [Limits.InMatchAttribute] = true }), nil, "en bataille")
end)

H.test("R3 endSession (FreestyleApi) appelé AVANT la téléportation (closeWindow) et avant allowMovement (mode dégradé)", function()
	local pads, gates = twoPads()
	local prog = {
		canEnterTrack = function()
			return { ok = true }
		end,
	}
	local gs = loadGlisseServer({ pads = pads, gates = gates, progression = prog })
	gs.restart(gs.player(6, Vector3.new(5, 103, 5)))
	local iEnd, iTp, iClose, iFire = indexOf(gs.log, "endSession"), indexOf(gs.log, "teleport"), indexOf(gs.log, "closeWindow"), indexOf(gs.log, "fire:" .. N.GlisseRestartOk)
	H.ok(iEnd and iTp and iClose and iFire, table.concat(gs.log, ","))
	H.ok(iEnd < iTp and iEnd < iClose and iEnd < iFire, "ordre : " .. table.concat(gs.log, ","))
	H.ok((gs.log.teleportTo.Position - PAD_A).Magnitude < 5, "piste accessible la plus proche")
	H.ok(gs.log.ref == gs.log.teleportTo, "référence AntiExploit = CFrame imposée")
	-- mode dégradé (AntiExploit sans closeWindow)
	local gd = loadGlisseServer({ pads = pads, gates = gates, progression = prog, closeWindow = false })
	gd.restart(gd.player(7, Vector3.new(5, 103, 5)))
	local jEnd, jAllow, jFire = indexOf(gd.log, "endSession"), nil, indexOf(gd.log, "fire:" .. N.GlisseRestartOk)
	for i, e in ipairs(gd.log) do
		if string.find(e, "allowMovement", 1, true) then
			jAllow = i
		end
	end
	H.ok(jEnd and jAllow and jFire, table.concat(gd.log, ","))
	H.ok(jEnd < jAllow and jEnd < jFire, "ordre dégradé : " .. table.concat(gd.log, ","))
	H.eq(indexOf(gd.log, "teleport"), nil, "mode dégradé : le client se déplace")
	-- refus de contexte (hors piste, en remontée) : ni fin de session ni téléportation
	local go = loadGlisseServer({ pads = pads, gates = gates, progression = prog, onTrack = false })
	go.restart(go.player(8, Vector3.new(5, 103, 5)))
	H.eq(indexOf(go.log, "endSession"), nil)
	H.eq(indexOf(go.log, "teleport"), nil)
	local gl = loadGlisseServer({ pads = pads, gates = gates, progression = prog })
	gl.restart(gl.player(9, Vector3.new(5, 103, 5), { GlisseDiscipline = "ski", OnLift = true }))
	H.eq(indexOf(gl.log, "teleport"), nil, "OnLift : refusé")
end)

----------------------------------------------------------------------------------------------------
-- C : concours freestyle
----------------------------------------------------------------------------------------------------
local function fsWorld(ch, opts)
	opts = opts or {}
	local cfg = table.clone(FC)
	cfg.Zones = opts.zones or { { id = "snowpark_qa", spawns = { { X = 0, Y = 5, Z = 0 }, { X = 10, Y = 5, Z = 0 } } } }
	local w = { t = opts.t0 or 10000, sent = {}, handlers = {}, ended = {}, summaries = opts.summaries or {}, gone = {}, freeReports = 0, teleports = {} }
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
			if summary == nil then
				return
			end
			local h = w.handlers[player.key]
			if h then
				h(summary, plan)
			elseif plan then
				w.freeReports += 1
			end
		end,
		getLive = function()
			return nil
		end,
	}
	w.activity = opts.activity
	w.deps = {
		now = function()
			return w.t
		end,
		cfg = cfg,
		bridgeCfg = Competitions.Bridge,
		minRunSeconds = MIN_RUN,
		modules = { ContestCore = FsCore },
		api = w.api,
		activity = opts.activity,
		isBusy = opts.isBusy,
		canEnter = opts.canEnter,
		contentKey = GlisseConfig.freestyle.contentKey, -- comme Competitions/init.luau (freestyleContentKey)
		send = function(key, remote, payload)
			table.insert(w.sent, { key = key, remote = remote, payload = payload })
		end,
		playerOf = function(key)
			return if w.gone[key] then nil else ch.player(key)
		end,
		teleport = function(key, pos)
			table.insert(w.teleports, { key = key, pos = pos, t = w.t })
		end,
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
	function w.contestOf(key)
		local id = w.c.byPlayer[key]
		return id and w.c.contests[id]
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

H.test("C1 release : le handler d'un joueur passé dans un autre concours n'est pas retiré à la fin du premier", function()
	local ch = chain()
	local act = Activity.new()
	local w = fsWorld(ch, {
		activity = act,
		summaries = { ["1"] = summary(5000), ["2"] = summary(6000), ["3"] = summary(4000), ["4"] = summary(3000) },
	})
	w.join({ "1", "2", "3" })
	local A = w.c.byPlayer["1"]
	w.run(w.t + FC.LobbySeconds + 1)
	H.eq(w.c.contests[A].core.phase, "running", "concours A démarré")
	H.ok(w.handlers["1"], "handler A posé")
	-- le joueur 1 quitte A en cours de manche puis rejoint un nouveau lobby B avec le joueur 4
	H.ok(w.c:leave("1"))
	H.eq(w.handlers["1"], nil, "handler retiré au départ")
	H.eq(act:current("1"), nil, "activité libérée")
	w.t += FC.ActionCooldown + 0.1
	local okB, B = w.c:join("1")
	H.ok(okB, tostring(B))
	H.ok(B ~= A, "nouveau concours")
	w.t += FC.ActionCooldown + 0.1
	H.ok(w.c:join("4"))
	w.run(w.t + FC.LobbySeconds + 1)
	H.eq(w.c.contests[B].core.phase, "running", "B démarré pendant que A tourne")
	H.ok(w.c.contests[A], "A toujours en cours")
	local hB = w.handlers["1"]
	H.ok(hB, "handler B posé")
	-- A se termine (finalize -> release) pendant que B continue
	while w.c.contests[A] do
		w.run(w.t + 0.5)
	end
	H.ok(w.c.contests[B], "B toujours en cours")
	H.ok(w.handlers["1"] == hB, "handler B conservé après la fin de A")
	H.eq(w.c.byPlayer["1"], B)
	H.eq(act:current("1"), "freestyle", "activité B conservée")
	H.eq(#ch.reportsOf("1"), 0, "rien versé pour A (abandon)")
	-- B jusqu'au bout : joueur 1 classé et payé dans B
	while w.c.contests[B] do
		w.run(w.t + 0.5)
	end
	H.eq(w.handlers["1"], nil, "handler retiré à la fin de B")
	H.eq(act:current("1"), nil)
	local rs = ch.reportsOf("1")
	H.eq(#rs, 1, "un versement (concours B)")
	H.ok(string.find(rs[1].plan.txId, B, 1, true), "txId du concours B")
end)

-- Charge Competitions/init.luau (RaceService) avec un faux moteur ; FreestyleController réel, deps capturées.
local function loadCompetitions(players, progression)
	local captured = {}
	local handlers, fired = {}, {}
	local function real(path)
		return node(require(path))
	end
	local script = {
		RaceController = real("../src/ServerScriptService/Competitions/RaceController"),
		FreestyleController = node({
			new = function(deps)
				captured.deps = deps
				captured.controller = FsController.new(deps)
				return captured.controller
			end,
			Errors = FsController.Errors,
		}),
		FreestyleContestCore = node(FsCore),
		GlobalBoards = real("../src/ServerScriptService/Competitions/GlobalBoards"),
		OrderedStoreAdapter = node({
			new = function()
				return {
					update = function()
						return false
					end,
					top = function()
						return nil
					end,
				}
			end,
		}),
		Teleport = node({
			to = function(_, player, pos)
				table.insert(fired, { name = "teleport", player = player, pos = pos })
			end,
		}),
		Activity = node(Activity),
		Geometry = real("../src/ServerScriptService/Competitions/Geometry"),
		TrackValidator = real("../src/ServerScriptService/Competitions/TrackValidator"),
		TrackRaceAdapter = real("../src/ServerScriptService/Competitions/TrackRaceAdapter"),
		RaceCore = real("../src/ServerScriptService/Competitions/RaceCore"),
		RaceRewards = real("../src/ServerScriptService/Competitions/RaceRewards"),
		RewardBridge = real("../src/ServerScriptService/Competitions/RewardBridge"),
		Records = real("../src/ServerScriptService/Competitions/Records"),
		Jury = real("../src/ServerScriptService/Competitions/Jury"),
	}
	local RS = {
		Config = {
			Competitions = node(Competitions),
			Economy = node(EconomyConfig),
			Limits = node(Limits),
			Tracks = node(TracksReg),
			FreestyleZones = node(FreestyleZones),
		},
		Shared = { TrackKit = node(TrackKit) },
		Remotes = { Definitions = node(Defs) },
	}
	-- lookups dynamiques (freestyleContentKey, glideMax) : FindFirstChild/IsA sur des nœuds factices
	local function inst(children, mod)
		local o = { __mod = mod, children = children or {} }
		function o.FindFirstChild(self, n)
			return self.children[n]
		end
		function o.IsA(self, cls)
			return cls == "ModuleScript" and self.__mod ~= nil
		end
		return o
	end
	local glisseNode = inst({ GlisseConfig = inst(nil, GlisseConfig) })
	RS.Modules = inst({ Glisse = glisseNode })
	RS.FindFirstChild = function(self, n)
		local v = rawget(self, n)
		return if type(v) == "table" and v.FindFirstChild then v else nil
	end
	local services = {
		Players = {
			GetPlayers = function()
				return players
			end,
			PlayerAdded = { Connect = function() end },
			PlayerRemoving = { Connect = function() end },
		},
		ReplicatedStorage = RS,
		RunService = {
			IsStudio = function()
				return false
			end,
			Heartbeat = { Connect = function() end },
		},
		ServerScriptService = {
			AntiExploit = { Plausibility = real("../src/ServerScriptService/AntiExploit/Plausibility") },
			FindFirstChild = function()
				return nil
			end,
		},
	}
	local now = { t = 5000000 }
	local env = {
		game = {
			BindToClose = function() end,
			GetService = function(_, n)
				return assert(services[n], n)
			end,
		},
		script = script,
		require = function(n)
			return n.__mod
		end,
		workspace = {
			GetServerTimeNow = function()
				return now.t
			end,
		},
		task = {
			wait = function() end,
			spawn = function(f, ...)
				f(...)
			end,
		},
		warn = function() end,
	}
	local RaceService = luau.load(fs.readFile(ROOT .. "/ServerScriptService/Competitions/init.luau"), { debugName = "Competitions", environment = env })()
	RaceService.init({
		playerData = {
			get = function()
				return nil
			end,
			update = function()
				return true
			end,
		},
		router = {
			on = function(name, fn)
				handlers[name] = fn
			end,
			onInvoke = function() end,
			fire = function(name, player, payload)
				table.insert(fired, { name = name, player = player, payload = payload })
			end,
		},
		progression = progression,
		freestyleApi = {
			setContestHandler = function() end,
			endSession = function() end,
			getLive = function()
				return nil
			end,
		},
	})
	return { svc = RaceService, captured = captured, handlers = handlers, fired = fired, now = now }
end

local function mockPlayer(uid, cattrs)
	return {
		UserId = uid,
		Parent = {},
		key = tostring(uid),
		Character = {
			GetAttribute = function(_, n)
				return cattrs[n]
			end,
		},
	}
end

H.test("C2 FreestyleJoin (Competitions/init réel) : refusé en course, en bataille, InMatch, OnLift, sans licence park ; joueur libre et licencié inscrit", function()
	local ch = chain()
	local ps = {
		mockPlayer(101, {}), -- en course (activité)
		mockPlayer(102, {}), -- en bataille (activité)
		mockPlayer(103, { [Limits.InMatchAttribute] = true }),
		mockPlayer(104, { [GlisseConfig.tracks.liftAttr] = true }),
		mockPlayer(105, {}), -- libre, niveau élevé
		mockPlayer(106, {}), -- libre, niveau 1
	}
	for _, uid in { "101", "102", "103", "104", "105" } do
		ch.section(uid, "wallet").xp = 10 ^ 7
	end
	ch.section("106", "wallet")
	local L = loadCompetitions(ps, ch.P)
	local act = L.svc.activity()
	H.ok(act, "registre d'activité exposé")
	local deps = L.captured.deps
	H.ok(deps and deps.activity == act, "FreestyleController reçoit le registre partagé")
	H.ok(type(deps.isBusy) == "function" and type(deps.canEnter) == "function", "isBusy et canEnter branchés")
	H.eq(deps.contentKey, GlisseConfig.freestyle.contentKey, "clé de contenu lue dans GlisseConfig")
	H.ok(#deps.cfg.Zones >= 1 and deps.cfg.Zones[1].id == FreestyleZones[1].id, "zones de Config/FreestyleZones branchées")
	H.ok(act:claim("101", "race"))
	H.ok(act:claim("102", "battle"))
	local join = L.handlers[N.FreestyleJoin]
	H.ok(join, "gestionnaire FreestyleJoin")
	local E = FsController.Errors
	local expected = {
		[101] = "freestyle.error." .. E.Elsewhere,
		[102] = "freestyle.error." .. E.Elsewhere,
		[103] = "freestyle.error." .. E.Elsewhere,
		[104] = "freestyle.error." .. E.Elsewhere,
		[105] = nil,
		[106] = "freestyle.error." .. E.NoLicense,
	}
	for _, p in ps do
		local before = #L.fired
		join(p)
		local got
		for i = before + 1, #L.fired do
			if L.fired[i].name == N.Notify then
				got = L.fired[i].payload
			end
		end
		H.eq(got, expected[p.UserId], "Notify joueur " .. p.UserId)
	end
	local c = L.captured.controller
	H.ok(c.byPlayer["105"], "joueur libre et licencié inscrit")
	for _, uid in { "101", "102", "103", "104", "106" } do
		H.eq(c.byPlayer[uid], nil, uid .. " non inscrit")
	end
	H.eq(act:current("105"), "freestyle", "activité réservée")
	H.ok(not act:claim("105", "race"), "inscrit : course refusée")
	H.ok(not act:claim("105", "battle"), "inscrit : bataille refusée")
end)

H.test("C2b isBusy revérifié au placement : monté au télésiège pendant le lobby -> retiré, ni téléporté ni payé", function()
	local ch = chain()
	local act = Activity.new()
	local lift = {}
	local w = fsWorld(ch, {
		activity = act,
		isBusy = function(k)
			return lift[k] == true
		end,
		summaries = { ["1"] = summary(5000), ["2"] = summary(6000), ["3"] = summary(4000) },
	})
	w.join({ "1", "2", "3" })
	lift["2"] = true -- monte au télésiège pendant le lobby
	w.run(w.t + FC.LobbySeconds + 1)
	for _, tp in w.teleports do
		H.ok(tp.key ~= "2", "joueur sur le télésiège téléporté")
	end
	H.eq(w.c.byPlayer["2"], nil, "retiré du concours")
	H.eq(act:current("2"), nil, "activité libérée")
	H.eq(w.handlers["2"], nil, "handler retiré")
	lift["2"] = nil
	w.run(w.t + (FC.RunSeconds + FC.SummaryGraceSeconds + FC.IntermissionSeconds + 2) * FC.Rounds)
	H.eq(#ch.reportsOf("2"), 0, "rien versé au partant")
	H.eq(#ch.reportsOf("1"), 1, "les autres terminent")
end)

-- Faux FreestyleService à partir du VRAI validateur : une session par joueur, endSession la termine et en ouvre une neuve.
local function liveService(w, keys)
	local runs = {}
	for _, k in keys do
		runs[k] = FsValidator.newRun(GlisseConfig, GlisseTricks, "snowboard", w.t, "s" .. k)
		w.summaries[k] = function(world)
			local r = runs[k]
			runs[k] = FsValidator.newRun(GlisseConfig, GlisseTricks, "snowboard", world.t, "n" .. k)
			return FsValidator.finishRun(r, world.t, tonumber(k))
		end
	end
	return runs
end

H.test("C3 figures du lobby et de l'entracte non comptées ; figure de la manche 2 comptée une seule fois", function()
	local ch = chain()
	local w = fsWorld(ch)
	local runs = liveService(w, { "1", "2", "3" })
	w.join({ "1", "2", "3" })
	local function doJump(k)
		local _, _, tEnd = jump(runs[k], w.t, { airTime = 0.9, spin = TWO_PI, grab = "method" })
		return tEnd
	end
	doJump("1") -- lobby
	local id = w.c.byPlayer["1"]
	local c = w.c.contests[id]
	local didInter, didR2, refScore = false, false, nil
	w.run(w.t + 1000, 0.5, function()
		if not w.c.contests[id] then
			return
		end
		if c.core.phase == "intermission" and not didInter then
			didInter = true
			doJump("1")
		elseif c.core.phase == "running" and c.core.round == 2 and not didR2 then
			didR2 = true
			doJump("1")
			refScore = GlisseTricks.comboValue(runs["1"].session) + runs["1"].session.score
		end
	end)
	H.ok(didInter and didR2, "scénario déroulé")
	H.eq(c.core.players["1"].runs[1].score, 0, "manche 1 : figure du lobby non comptée")
	H.eq(c.core.players["1"].runs[2].score, refScore, "manche 2 : seule la figure de la manche (pas celle de l'entracte)")
	H.ok(refScore > 0)
end)

H.test("C4 rejets « ballistic » (mesurés par le vrai validateur) : pas de DQ ; spin_rate au-delà de MaxSuspicious : DQ", function()
	-- résumé réel : saut à gravité anormale -> rejet ballistic, compteur suspicious de Glisse = 1
	local run = FsValidator.newRun(GlisseConfig, GlisseTricks, "ski", 0, "bal")
	local t = 0
	for _ = 1, 3 do
		local evs, _, t2 = jump(run, t, { airTime = 0.9, spin = TWO_PI, gravity = 60, gap = 3 })
		t = t2
		local rej = false
		for _, e in evs do
			rej = rej or (e.type == "rejected" and e.reason == "ballistic")
		end
		H.ok(rej, "rejet ballistic produit")
	end
	local _, _, t3 = jump(run, t, { airTime = 0.9, spin = TWO_PI, gap = 3 }) -- une figure honnête
	local s = FsValidator.finishRun(run, t3 + 30, 1)
	H.eq(s.rejected.ballistic, 3)
	H.eq(s.suspicious, 3, "Glisse compte les ballistic dans suspicious")
	H.ok(s.score > 0)
	-- concours de bout en bout, 3 joueurs : 1 envoie ce résumé à chaque manche, 2 triche en rotation, 3 honnête
	local ch = chain()
	local w = fsWorld(ch, {
		summaries = {
			["1"] = function()
				return table.clone(s), nil
			end,
			["2"] = summary(9000, { rejected = { spin_rate = 2 }, suspicious = 2 }),
			["3"] = summary(3000, { rejected = {}, suspicious = 0 }),
			["4"] = summary(2000, { rejected = { air_too_long = 1, ballistic = 4 }, suspicious = 5 }),
		},
	})
	w.play({ "1", "2", "3", "4" })
	H.eq(w.last("1", "FreestyleState").status, "ranked", "ballistic x6 : classé")
	H.eq(#ch.credited("1", "freestyle"), 1, "ballistic : payé")
	H.eq(w.last("2", "FreestyleState").status, "dq", "spin_rate 2+2 > MaxSuspicious : DQ")
	H.eq(#ch.reportsOf("2"), 0)
	H.eq(w.last("4", "FreestyleState").status, "ranked", "air_too_long 1+1 = MaxSuspicious (pas au-delà) : classé")
end)

H.test("C5 Freestyle.Zones : Config/FreestyleZones prête (zone le_park, 8 spawns) ; concours de bout en bout avec ces zones", function()
	H.ok(#FreestyleZones >= 1, "zone générée")
	local z = FreestyleZones[1]
	H.eq(z.id, "le_park")
	H.ok(#z.spawns >= 1)
	-- concours de bout en bout avec les zones livrées (branchement simulé : Freestyle.Zones = FreestyleZones)
	local ch = chain()
	local w = fsWorld(ch, { zones = FreestyleZones })
	local keys = {}
	for i = 1, FC.MaxPlayers do
		table.insert(keys, tostring(200 + i))
	end
	local runs = liveService(w, keys)
	w.join(keys)
	local id = w.c.byPlayer[keys[1]]
	local c = w.c.contests[id]
	local jumped = {}
	w.run(w.t + 2000, 0.5, function()
		if w.c.contests[id] and c.core.phase == "running" then
			local r = c.core.round
			for i, k in keys do
				local tag = k .. ":" .. r
				-- chaque joueur fait i sauts par manche (classement strict), espacés pour encaisser les combos
				if not jumped[tag] and w.t > (c.core.runEndsAt - FC.RunSeconds) + 2 then
					jumped[tag] = true
					local tt = w.t
					for _ = 1, i do
						local _, _, t2 = jump(runs[k], tt, { airTime = 0.9, spin = TWO_PI, gap = 3 })
						tt = t2
					end
				end
			end
		end
	end)
	H.eq(w.c.contests[id], nil, "concours terminé")
	-- téléportations vers les spawns livrés, répartis (modulo) pour 12 joueurs
	local seen = {}
	for _, tp in w.teleports do
		local ok = false
		for _, sp in z.spawns do
			ok = ok or (sp == tp.pos)
		end
		H.ok(ok, "téléporté hors des spawns livrés")
		seen[tp.pos] = true
	end
	H.ok(#w.teleports >= FC.MaxPlayers * FC.Rounds, "placement à chaque manche")
	for _, k in keys do
		H.eq(#ch.reportsOf(k), 1, "un versement " .. k)
		local r = ch.reportsOf(k)[1]
		H.eq(r.ctx.content, GlisseConfig.freestyle.contentKey, "clé commune avec les sessions libres")
		H.eq(r.ctx.trackId, "le_park")
		H.ok(r.ctx.score > 0)
	end
	H.eq(ch.reportsOf(keys[#keys])[1].plan.result, "win", "le plus de sauts gagne")
end)

H.test("C6 Freestyle.Zones branché en jeu (Competitions/init : freestyleCfg.Zones = Config/FreestyleZones) ; Config/Competitions reste vide", function()
	local src = fs.readFile(ROOT .. "/ServerScriptService/Competitions/init.luau")
	H.ok(string.find(src, "local FreestyleZones = require(Config.FreestyleZones)", 1, true), "require Config.FreestyleZones")
	H.ok(string.find(src, "freestyleCfg.Zones = FreestyleZones", 1, true), "zones injectées")
	H.ok(string.find(src, "cfg = freestyleCfg,", 1, true), "cfg du contrôleur = freestyleCfg")
	-- exécution : cf. C2 (vrai init, joueur licencié inscrit) ; ici la Config brute, non utilisée en jeu
	H.eq(#FC.Zones, 0, "Config/Competitions.Freestyle.Zones inchangé (vide) : seul init.luau branche les zones")
end)

H.test("C7 join refusé (no_license) si canEnterTrack(snowpark_lepark) refuse ; accepté au niveau requis", function()
	local ch = chain()
	H.eq(ch.P.canEnterTrack(ch.player("301"), "snowpark_lepark").ok, false, "précondition : niveau 1 refusé au snowpark")
	local canEnter = function(key, trackId)
		local r = ch.P.canEnterTrack(ch.player(key), trackId)
		return type(r) == "table" and r.ok == true
	end
	local w = fsWorld(ch, { zones = FreestyleZones, canEnter = canEnter })
	local ok, err = w.c:join("301")
	H.ok(not ok, "niveau 1 inscrit")
	H.eq(err, FsController.Errors.NoLicense)
	H.eq(w.c.byPlayer["301"], nil)
	ch.section("302", "wallet").xp = 10 ^ 7
	H.ok(w.c:join("302"), "niveau élevé inscrit")
end)

H.test("C8 clé d'anti-répétition commune concours / freestyle libre (GlisseConfig.freestyle.contentKey)", function()
	local ch = chain()
	local w = fsWorld(ch, { zones = FreestyleZones, summaries = { ["1"] = summary(9000), ["2"] = summary(6000), ["3"] = summary(3000) } })
	w.play({ "1", "2", "3" })
	H.eq(ch.reportsOf("1")[1].ctx.content, GlisseConfig.freestyle.contentKey)
	-- effet réel : un versement libre (même clé) après le concours est dégressif (2e passage -> 0,8)
	local d = ch.reportsOf("1")[1].plan
	local free = ch.P.reportPlan(ch.player("1"), { rewardKey = "freestyle", quality = d.quality, result = "finish", txId = "fs:free:qa" }, {
		content = GlisseConfig.freestyle.contentKey,
		durationSec = 60,
		discipline = "ski",
		score = 5000,
	})
	H.ok(free.ok, tostring(free.err))
	H.ok(free.detail and free.detail.repeatMultiplier < 1, "session libre après concours : dégressivité commune (" .. tostring(free.detail and free.detail.repeatMultiplier) .. ")")
end)

----------------------------------------------------------------------------------------------------
-- D : descente — temps minimal, récompense, farm
----------------------------------------------------------------------------------------------------
local DC = GlisseConfig.descent
local MAXV = GlisseConfig.world.maxSpeed
local PUBLIC = {}
for _, t in Registry.all() do
	if not t.devOnly then
		table.insert(PUBLIC, { def = t, prep = TrackKit.prepare(t) })
	end
end

-- Descente synthétique le long de l'axe : segments { { s0, s1, seconds } } (s0 == s1 : arrêt), 10 Hz, position réelle (TrackKit).
local function ride(tr, segs, opts)
	opts = opts or {}
	local first = segs[1][1]
	local run = DescentValidator.newRun(GlisseConfig, TrackKit, tr.def, tr.prep, 0, first, opts.runId or "d")
	local t, reason = 0, nil
	local dt = 1 / DC.sampleRate
	for _, sg in segs do
		local s0, s1, dur = sg[1], sg[2], sg[3]
		local n = math.max(1, math.floor(dur / dt + 0.5))
		for i = 1, n do
			t += dt
			local s = s0 + (s1 - s0) * i / n
			local p = TrackKit.worldPoint(tr.prep, s, sg.offset or 0)
			reason = DescentValidator.push(run, { t = t, x = p.x, y = p.y + 0.5, z = p.z })
			if reason then
				break
			end
		end
		if reason then
			break
		end
	end
	return DescentValidator.finish(run, reason or opts.reason, {
		trackDifficulty = ProgressionConfig.TrackDifficulty,
		discipline = "ski",
		userId = opts.userId or 1,
	})
end

local function trackById(id)
	for _, x in PUBLIC do
		if x.def.id == id then
			return x
		end
	end
	error("piste " .. id)
end
local function minFor(tr)
	return DescentValidator.minRunSeconds(GlisseConfig, tr.def, 1, EconomyConfig.minRunSecondsFor)
end

H.test("D1 seuil par piste : > 0, = Economy.minRunSecondsFor(or), appliqué (seuil - 1 s refusé), même seuil côté Payout (Progression réel)", function()
	H.eq(type(EconomyConfig.minRunSecondsFor), "function", "règle Économie présente")
	for _, tr in PUBLIC do
		local L = tr.prep.length
		local gold = tr.def.medals.gold
		local tMin = minFor(tr)
		H.ok(tMin > 0, tr.def.id)
		H.eq(tMin, EconomyConfig.minRunSecondsFor(gold), tr.def.id .. " seuil Glisse = règle Économie")
		H.eq(DescentValidator.goldSeconds(tr.def), gold, tr.def.id .. " or = race.parTime.fast = medals.gold")
		-- atteignable : un skieur au temps d'or (simulé) dépasse le seuil ; le seuil n'exige pas une vitesse > maxSpeed
		H.ok(gold >= tMin, tr.def.id .. " temps d'or " .. gold .. " < seuil " .. tMin)
		local tOk = math.max(tMin, L / MAXV) + 0.5
		local s1, r1 = ride(tr, { { 0, L, tOk } }, { runId = "ok" })
		H.ok(r1 ~= nil, tr.def.id .. " : complète en " .. tOk .. " s refusée (" .. tostring(s1.reason) .. ")")
		local _, r2 = ride(tr, { { 0, L, tMin - 1 } })
		H.eq(r2, nil, tr.def.id .. " : seuil - 1 s accepté")
		-- chemin de versement réel : DescentRewards (goldSeconds) -> Progression.reportActivity -> Payout (même seuil)
		local ch = chain()
		local job = DescentRewards.prepare(s1, r1, TracksReg.get(tr.def.id), false)
		H.ok(job, tr.def.id .. " job")
		H.ok(math.abs(job.req.goldSeconds - gold) < 1e-6, tr.def.id .. " goldSeconds transmis : " .. tostring(job.req.goldSeconds))
		local g = ch.P.reportActivity(ch.player("1"), job.req)
		H.ok(g.ok, tr.def.id .. " : Glisse accepte, Payout refuse (" .. tostring(g.err) .. ")")
		local coins = Rewards.payout("descent", job.req.difficulty, job.req.factor)
		H.ok(coins >= Rewards.Activities.descent.min and coins <= Rewards.maxPayout("descent"), tr.def.id .. " coins " .. coins)
	end
end)

H.test("D2 une descente complète au rythme de référence (avgTimeSec et temps d'or) est récompensée sur chaque piste publique", function()
	local bad = {}
	for _, tr in PUBLIC do
		local L = tr.prep.length
		local _, req = ride(tr, { { 0, L, tr.def.avgTimeSec } })
		local _, reqGold = ride(tr, { { 0, L, tr.def.medals.gold } })
		if not req or not reqGold then
			table.insert(bad, string.format("%s (avg %d s, or %d s, seuil %d s)", tr.def.id, tr.def.avgTimeSec, tr.def.medals.gold, minFor(tr)))
		end
	end
	H.eq(#bad, 0, "pistes où une descente complète honnête ne rapporte rien : " .. table.concat(bad, " ; "))
end)

H.test("D3 l'attente immobile sur la piste ne compte pas dans la durée récompensée (sinon 25 % de piste en 3 s + arrêt = payé)", function()
	local tr = trackById("bleue_vallee")
	local L = tr.prep.length
	local tMin = minFor(tr)
	local _, fast = ride(tr, { { 0, L * 0.26, 3 } })
	H.eq(fast, nil, "témoin : 26 % en 3 s non payé (sous le seuil)")
	local _, idle = ride(tr, { { 5, 5, tMin }, { 5, 5 + L * 0.26, 3 } })
	H.eq(idle, nil, string.format("même tronçon précédé d'un arrêt de %d s sur la piste : payé (durée = arrêt compris)", tMin))
end)

-- DescentService.server.luau exécuté avec un faux moteur (Heartbeat piloté, os.clock factice) : délai entre descentes.
local function loadDescentService()
	local clk = { t = 1000 }
	local hb
	local players = {}
	local finished = {}
	local guid = 0
	local RS = {
		Modules = { Glisse = { GlisseConfig = node(GlisseConfig) } },
		Config = {
			Rewards = node(Rewards),
			Economy = node(EconomyConfig),
			Limits = node(require("../src/ReplicatedStorage/Config/Limits")),
			Tracks = node(TracksReg),
			Progression = node(ProgressionConfig),
		},
		Shared = { TrackKit = node(TrackKit) },
	}
	local services = {
		CollectionService = {
			GetTagged = function()
				return {} -- aucune zone piétonne dans ce faux monde
			end,
		},
		HttpService = {
			GenerateGUID = function()
				guid += 1
				return "g" .. guid
			end,
		},
		Players = {
			GetPlayers = function()
				return players
			end,
			PlayerRemoving = { Connect = function() end },
		},
		ReplicatedStorage = RS,
		RunService = {
			IsStudio = function()
				return false
			end,
			Heartbeat = {
				Connect = function(_, fn)
					hb = fn
				end,
			},
		},
		Workspace = {
			GetAttribute = function()
				return nil
			end,
			GetServerTimeNow = function()
				return clk.t
			end,
		},
	}
	local env = {
		game = {
			BindToClose = function() end,
			GetService = function(_, n)
				return assert(services[n], n)
			end,
		},
		script = {
			Parent = {
				DescentValidator = node(DescentValidator),
				GlissePolicy = node(GlissePolicy),
				GlisseEquipment = node({
					rootOffset = function()
						return 3
					end,
				}),
				DescentApi = node({
					descentFinished = {
						fire = function(_, player, summary, req)
							table.insert(finished, { player = player, summary = summary, req = req, t = clk.t })
						end,
					},
				}),
			},
		},
		require = function(n)
			return n.__mod
		end,
		task = {
			spawn = function(f, ...)
				f(...)
			end,
		},
		os = {
			clock = function()
				return clk.t
			end,
		},
		warn = function() end,
		Vector3 = Vector3,
	}
	luau.load(fs.readFile(ROOT .. "/ServerScriptService/Glisse/DescentService.server.luau"), { debugName = "DescentService", environment = env })()
	local ds = { clk = clk, finished = finished, players = players }
	function ds.rider(uid)
		local rootData = { Position = Vector3.new(0, -1e5, 0) }
		local cattrs = { GlisseDiscipline = "ski" }
		local character = {
			GetAttribute = function(_, n)
				return cattrs[n]
			end,
			FindFirstChild = function(_, n)
				return if n == "HumanoidRootPart" then rootData else nil
			end,
			FindFirstChildOfClass = function(_, n)
				return if n == "Humanoid" then { Health = 100 } else nil
			end,
		}
		local p = { UserId = uid, Character = character, Parent = {}, root = rootData }
		table.insert(players, p)
		return p
	end
	-- avance de `seconds` à 10 Hz en plaçant le joueur au point (s, offset) de la piste à chaque pas
	function ds.move(p, tr, s0, s1, seconds, offset)
		local n = math.max(1, math.floor(seconds * 10 + 0.5))
		for i = 1, n do
			clk.t += 0.1
			local pt = TrackKit.worldPoint(tr.prep, s0 + (s1 - s0) * i / n, offset or 0)
			p.root.Position = Vector3.new(pt.x, pt.y + 0.5 + 3, pt.z)
			hb(0.1)
		end
	end
	assert(hb, "Heartbeat non connecté")
	return ds
end

H.test("D4 DescentService réel : tronçons enchaînés (sortie de piste) -> un seul versement par délai Policy.rewardAllowed ; versé de nouveau après le délai", function()
	local tr = trackById("bleue_vallee")
	local L = tr.prep.length
	local ds = loadDescentService()
	local p = ds.rider(1)
	local tMin = minFor(tr)
	local off = tr.def.bounds.playableHalfWidth + 40
	for i = 0, 3 do
		local a = L * 0.245 * i
		ds.move(p, tr, a, a + L * 0.252, tMin + 1)
		ds.move(p, tr, a + L * 0.252, a + L * 0.252, DC.offTrackSeconds + 1, off)
	end
	local paid, cooled = 0, 0
	for _, f in ds.finished do
		if f.req then
			paid += 1
		elseif f.summary.cooldownSec then
			cooled += 1
		end
	end
	H.ok(#ds.finished >= 4, "4 tronçons mesurés (" .. #ds.finished .. ")")
	H.eq(paid, 1, "un seul tronçon récompensable dans le délai")
	H.ok(cooled >= 3, "les suivants portent cooldownSec")
	-- après le délai (cycleMinutes x 60 x rewardCycleFraction) : de nouveau récompensable
	local cycle = Rewards.Activities.descent.cycleMinutes * 60 * GlisseConfig.rewardCycleFraction
	ds.clk.t += cycle
	ds.move(p, tr, 0, L * 0.3, tMin + 1)
	ds.move(p, tr, L * 0.3, L * 0.3, DC.offTrackSeconds + 1, off)
	H.ok(ds.finished[#ds.finished].req ~= nil, "récompensable après " .. cycle .. " s")
	-- plafond horaire induit : au plus 3600 / délai descentes payées par heure
	local perHour = math.floor(3600 / cycle) + 1
	local maxCoins = perHour * Rewards.maxPayout("descent")
	print(string.format("    [D4] délai %.1f s -> au plus %d descentes payées/h, <= %d pièces/h (%.0f/min) avant anti-répétition", cycle, perHour, maxCoins, maxCoins / 60))
	H.ok(maxCoins / 60 <= Rewards.average("race") / Rewards.Activities.race.cycleMinutes, "descente bornée sous le rythme d'une course")
end)

H.test("D5 récompense par minute de descente (tableau ; signale les pistes aberrantes)", function()
	local race = Rewards.average("race") / Rewards.Activities.race.cycleMinutes
	local design = Rewards.average("descent") / Rewards.Activities.descent.cycleMinutes
	local cycle = Rewards.Activities.descent.cycleMinutes * 60 * GlisseConfig.rewardCycleFraction
	print(string.format("    [D5] repères : course %.0f pièces/min de cycle ; descente (conception) %.0f ; délai serveur entre descentes payées %.1f s", race, design, cycle))
	for _, tr in PUBLIC do
		local L = tr.prep.length
		local d = ProgressionConfig.TrackDifficulty[tr.def.difficulty] or 0
		local pay = Rewards.payout("descent", d, 1)
		local tMin = minFor(tr)
		local _, honest = ride(tr, { { 0, L, tr.def.avgTimeSec } })
		local bounded = pay / math.max(cycle, tMin) * 60
		print(
			string.format(
				"    [D5] %-16s %-8s L=%5.0f avg=%3d or=%3d seuil=%2d s paye=%d %s ; %.0f pièces/min de piste, %.0f/min avec le délai",
				tr.def.id,
				tr.def.difficulty,
				L,
				tr.def.avgTimeSec,
				tr.def.medals.gold,
				tMin,
				pay,
				if honest then "payée au rythme moyen" else "NON payée",
				pay / math.max(tMin, tr.def.avgTimeSec) * 60,
				bounded
			)
		)
		H.ok(pay <= Rewards.maxPayout("descent"))
		H.ok(bounded <= race, tr.def.id .. " : rythme borné supérieur à une course")
	end
end)

----------------------------------------------------------------------------------------------------
-- E : prime de tutoriel et SetTutorialState (PlayerSettings réel + Progression réel)
----------------------------------------------------------------------------------------------------
local function settingsWorld(ch)
	local handlers = {}
	local RS = {
		Remotes = { Definitions = node(Defs) },
		Config = {
			FindFirstChild = function(_, n)
				if n == "UI" then
					return node(UIConfig)
				end
				return nil
			end,
		},
	}
	local env = {
		game = {
			BindToClose = function() end,
			GetService = function()
				return RS
			end,
		},
		script = { SettingsCore = node(SettingsCore) },
		require = function(n)
			return n.__mod
		end,
		warn = function() end,
	}
	local PS = luau.load(fs.readFile(ROOT .. "/ServerScriptService/PlayerSettings/init.luau"), { debugName = "PlayerSettings", environment = env })()
	PS.init({
		playerData = ch.playerData,
		router = {
			on = function(name, fn)
				handlers[name] = fn
			end,
		},
		onTutorialState = ch.P.onTutorialState,
	})
	local maxSteps = #UIConfig.Tutorial.Steps
	return {
		PS = PS,
		max = maxSteps,
		send = function(player, status, index)
			handlers[N.SetTutorialState](player, status, index)
		end,
		state = function(player)
			local sec = ch.playerData.get(player, "progression") or {}
			return sec.tutorial
		end,
	}
end

local function walkTutorial(sw, player, final)
	local i = 1
	sw.send(player, "active", 1)
	while i < sw.max do
		i = math.min(sw.max, i + 2)
		sw.send(player, "active", i)
	end
	sw.send(player, final or "done", sw.max)
end

local DESCENT_REQ = { activity = "descent", difficulty = 0.1, factor = 1, result = "finish", content = "verte_ecureuils", durationSec = 30 }

H.test("E1 prime de tutoriel : rien sur « done » seul ; versée une fois à la 1re action observée ; jamais deux fois", function()
	local ch = chain()
	local sw = settingsWorld(ch)
	local p = ch.player("401")
	walkTutorial(sw, p, "done")
	H.eq(sw.state(p).status, "done")
	H.eq(#ch.credited("401", "onboarding"), 0, "aucune prime sans action observée")
	local r = ch.P.reportActivity(p, table.clone(DESCENT_REQ))
	H.ok(r.ok, tostring(r.err))
	H.eq(#ch.credited("401", "onboarding"), 1, "prime versée après l'action")
	local g = ch.credited("401", "onboarding")[1]
	H.eq(g.amounts.coins, EconomyConfig.Onboarding.tutorialCoins)
	H.eq(g.txId, "onboarding:401")
	-- nouvelles actions, nouveaux « done », appel direct : jamais une 2e fois
	ch.clock.t += 600
	ch.P.reportActivity(p, { activity = "descent", difficulty = 0.1, factor = 1, result = "finish", content = "verte_prairie", durationSec = 30 })
	sw.send(p, "done", sw.max)
	ch.P.onTutorialState(p, "done")
	ch.P.onTutorialState(p, "done")
	ch.P.payPendingMilestones(p)
	ch.P.finishTutorial(p) -- appel direct : idempotent par txId
	H.eq(#ch.credited("401", "onboarding"), 1, "toujours une seule prime")
	-- ordre inverse : action d'abord, « done » ensuite -> prime au « done »
	local q = ch.player("402")
	ch.P.reportActivity(q, table.clone(DESCENT_REQ))
	H.eq(#ch.credited("402", "onboarding"), 0)
	walkTutorial(sw, q, "done")
	H.eq(#ch.credited("402", "onboarding"), 1)
end)

H.test("E2 « skipped » ne verse rien ; une action non payée (duplicate, refus) n'est pas une action observée", function()
	local ch = chain()
	local sw = settingsWorld(ch)
	local p = ch.player("411")
	sw.send(p, "active", 1)
	sw.send(p, "skipped", 1)
	H.eq(sw.state(p).status, "skipped")
	ch.P.reportActivity(p, table.clone(DESCENT_REQ))
	H.eq(#ch.credited("411", "onboarding"), 0, "skipped : rien")
	-- refus (durée < minRunSeconds) et rejeu exact (duplicate) : pas d'action observée
	local q = ch.player("412")
	walkTutorial(sw, q, "done")
	local bad = ch.P.reportActivity(q, { activity = "descent", difficulty = 0.1, factor = 1, result = "finish", content = "x", durationSec = MIN_RUN - 1 })
	H.ok(not bad.ok)
	H.eq(#ch.credited("412", "onboarding"), 0, "refus : aucune prime")
	local sec = ch.playerData.get(q, "progression") or {}
	H.ok(not sec.observedAction, "refus : aucune action observée")
	-- client qui envoie « done » sans jamais jouer, en boucle
	for _ = 1, 5 do
		sw.send(q, "done", sw.max)
	end
	H.eq(#ch.credited("412", "onboarding"), 0)
end)

H.test("E3 SetTutorialState monotone : aucun retour depuis done ou skipped, étape jamais en baisse, valeurs invalides refusées", function()
	local ch = chain()
	local sw = settingsWorld(ch)
	local p = ch.player("421")
	walkTutorial(sw, p, "done")
	local before = sw.PS.rejected
	for _, m in { { "new", 1 }, { "active", 1 }, { "active", sw.max }, { "skipped", sw.max }, { "done", sw.max }, { "done", 1 } } do
		sw.send(p, m[1], m[2])
		H.eq(sw.state(p).status, "done", "depuis done : " .. m[1] .. " " .. m[2])
		H.eq(sw.state(p).index, sw.max)
	end
	H.eq(sw.PS.rejected - before, 6, "6 rejets comptés")
	local q = ch.player("422")
	sw.send(q, "active", 2)
	sw.send(q, "skipped", 2)
	for _, m in { { "active", 3 }, { "new", 1 }, { "done", sw.max }, { "skipped", 3 } } do
		sw.send(q, m[1], m[2])
		H.eq(sw.state(q).status, "skipped", "depuis skipped : " .. m[1])
		H.eq(sw.state(q).index, 2)
	end
	-- règle actuelle : sauts permis (la prime exige une action observée), recul interdit, done seulement à la dernière étape
	local r = ch.player("423")
	sw.send(r, "done", sw.max - 1)
	H.eq(sw.state(r), nil, "done avant la dernière étape refusé")
	sw.send(r, "active", 5)
	H.eq(sw.state(r).index, 5, "saut accepté")
	sw.send(r, "active", 4)
	H.eq(sw.state(r).index, 5, "recul refusé")
	sw.send(r, "skipped", 6)
	H.eq(sw.state(r).status, "active", "skipped avec changement d'étape refusé")
	for _, v in { 0 / 0, math.huge, 2.5, -1, sw.max + 1 } do
		sw.send(r, "active", v)
		H.eq(sw.state(r).index, 5, "index invalide " .. tostring(v))
	end
	sw.send(r, "hacked", 6)
	H.eq(sw.state(r).status, "active")
	-- « done » direct depuis new : accepté, mais aucune prime sans action observée
	local d = ch.player("424")
	sw.send(d, "done", sw.max)
	H.eq(sw.state(d).status, "done")
	H.eq(#ch.credited("424", "onboarding"), 0, "done direct sans jouer : rien")
	-- état sauvegardé corrompu / ancienne version : remis à new, pas d'exception
	ch.playerData.update(r, "progression", function(sec)
		sec.tutorial = { status = "bogus", index = 0 / 0 }
	end)
	sw.send(r, "active", 2)
	H.eq(sw.state(r).status, "active", "état corrompu : reprise depuis new")
end)

H.test("E5 ancienne sauvegarde (tutorial.status = done, sans tutorialDone) : prime versée une fois à la 1re action, au chargement", function()
	local ch = chain()
	local p = ch.player("441")
	ch.playerData.update(p, "progression", function(sec)
		sec.tutorial = { status = "done", index = 12 }
	end)
	ch.P.payPendingMilestones(p) -- chargement du profil : pas encore d'action
	H.eq(#ch.credited("441", "onboarding"), 0, "pas d'action observée")
	H.ok(ch.playerData.get(p, "progression").tutorialDone, "done déduit de l'état persistant")
	ch.P.reportActivity(p, table.clone(DESCENT_REQ))
	H.eq(#ch.credited("441", "onboarding"), 1, "prime à la 1re action")
	ch.P.payPendingMilestones(p)
	ch.P.payPendingMilestones(p)
	H.eq(#ch.credited("441", "onboarding"), 1, "une seule fois")
	-- ancienne sauvegarde « skipped » : jamais de prime
	local q = ch.player("442")
	ch.playerData.update(q, "progression", function(sec)
		sec.tutorial = { status = "skipped", index = 3 }
	end)
	ch.P.payPendingMilestones(q)
	ch.P.reportActivity(q, table.clone(DESCENT_REQ))
	H.eq(#ch.credited("442", "onboarding"), 0)
end)

H.test("E4 échec du versement de la prime : en attente, repris une seule fois (txId), pas de double versement", function()
	local ch = chain()
	local sw = settingsWorld(ch)
	local p = ch.player("431")
	walkTutorial(sw, p, "done")
	ch.failGrant = function(reason)
		return reason == "onboarding"
	end
	ch.P.reportActivity(p, table.clone(DESCENT_REQ))
	H.eq(#ch.credited("431", "onboarding"), 0, "échec forcé")
	local sec = ch.playerData.get(p, "progression")
	H.ok(sec.tutorialPending and not sec.tutorialRewarded, "en attente")
	ch.failGrant = nil
	ch.P.payPendingMilestones(p) -- chargement du profil
	ch.P.payPendingMilestones(p)
	H.eq(#ch.credited("431", "onboarding"), 1, "repris une fois")
	sec = ch.playerData.get(p, "progression")
	H.ok(sec.tutorialRewarded and not sec.tutorialPending)
	-- simulateur de crash entre versement et marque : drapeau effacé, txId empêche le double versement
	ch.playerData.update(p, "progression", function(s)
		s.tutorialRewarded = nil
		s.tutorialPending = true
	end)
	ch.P.payPendingMilestones(p)
	H.eq(#ch.credited("431", "onboarding"), 1, "txId : aucun 2e crédit")
end)

H.finish("qa_tour3")
