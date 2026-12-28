-- Corrections d'audit, vrais modules sous Lune : « Recommencer » (piste choisie), descentes comptées sans prime et cinq premières
-- sans délai (vrai DescentService sur de vraies pistes), files de bataille et de freestyle, accès au snowpark par la télécabine.
-- Chaque point a ses tentatives d'abus. Ne remplace pas un test dans Studio.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local H = require("./lib/harness")

local Vector3 = roblox.Vector3
local GlisseConfig = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Zones = require("../src/ReplicatedStorage/Modules/Glisse/GlisseZones")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local LiftLogic = require("../src/ReplicatedStorage/Shared/LiftLogic")
local DescentModel = require("../src/ReplicatedStorage/Shared/UI/DescentModel")
local Economy = require("../src/ReplicatedStorage/Config/Economy")
local Rewards = require("../src/ReplicatedStorage/Config/Rewards")
local Limits = require("../src/ReplicatedStorage/Config/Limits")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local ProgressionConfig = require("../src/ReplicatedStorage/Config/Progression")
local Competitions = require("../src/ReplicatedStorage/Config/Competitions")
local Locale = require("../src/ReplicatedStorage/Config/LocaleUI")
local Registry = require("../tools/lib/track_registry")
local Access = require("../src/ServerScriptService/Progression/Access")
local Validator = require("../src/ServerScriptService/Glisse/DescentValidator")
local Policy = require("../src/ServerScriptService/Glisse/GlissePolicy")
local DescentRewards = require("../src/ServerScriptService/Descent/DescentRewards")
local BattleController = require("../src/ServerScriptService/SnowBattle/BattleController")
local Matchmaker = require("../src/ServerScriptService/SnowBattle/Matchmaker")
local BattleRewards = require("../src/ServerScriptService/SnowBattle/BattleRewards")
local FreestyleController = require("../src/ServerScriptService/Competitions/FreestyleController")
local ContestCore = require("../src/ServerScriptService/Competitions/FreestyleContestCore")
local Activity = require("../src/ServerScriptService/Competitions/Activity")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"

local tracks, prepOf, defOf = {}, {}, {}
for _, def in Registry.all() do
	if not def.devOnly then
		table.insert(tracks, def)
		prepOf[def.id], defOf[def.id] = TrackKit.prepare(def), def
	end
end

----------------------------------------------------------------------------------------------------
-- 1. « Recommencer »
----------------------------------------------------------------------------------------------------
local area = Zones.newTrackArea(GlisseConfig, TrackKit, tracks)
local function feetAt(id: string, fraction: number)
	local prep = prepOf[id]
	local p = TrackKit.pointAt(prep, prep.length * fraction)
	return p.x, TrackKit.heightAt(prep, p.x, p.z) + 0.5, p.z
end
local function order(ctx, id: string, fraction: number)
	ctx.x, ctx.y, ctx.z = feetAt(id, fraction)
	return Zones.restartOrder(area, ctx)
end

H.test("recommencer : à mi-pente et en bas de chaque piste, la piste visée est celle où l'on est", function()
	for _, def in tracks do
		for _, f in { 0.05, 0.5, 0.75, 0.98 } do
			H.eq(order({}, def.id, f)[1], def.id, def.id .. " à " .. f)
		end
	end
end)

H.test("recommencer : descente en cours > dernière descente > piste sous le joueur", function()
	local list = order({ current = "verte_prairie", last = "verte_retour" }, "verte_retour", 0.2)
	H.eq(list[1], "verte_prairie")
	H.eq(list[2], "verte_retour")
	-- dernière descente : arrêté un peu après la ligne (hors de l'axe), encore près de l'arrivée
	local prep = prepOf.verte_ecureuils
	local e = TrackKit.pointAt(prep, prep.length)
	local n = math.sqrt(e.tx * e.tx + e.tz * e.tz)
	local r = GlisseConfig.net.restartArrivalRadius
	local near = Zones.restartOrder(area, { last = "verte_ecureuils", x = e.x + e.tx / n * (r - 5), y = e.y, z = e.z + e.tz / n * (r - 5) })
	H.eq(near[1], "verte_ecureuils", "près de l'arrivée")
	local far = Zones.restartOrder(area, { last = "verte_ecureuils", x = e.x + e.tx / n * (r + 60), y = e.y, z = e.z + e.tz / n * (r + 60) })
	H.ok(table.find(far, "verte_ecureuils") == nil, "parti ailleurs : la dernière descente ne compte plus")
end)

H.test("recommencer, abus : ancienne piste lointaine, remontée qui survole, positions invalides", function()
	local list = order({ last = "bleue_meleze" }, "verte_prairie", 0.5)
	H.eq(#list, 1)
	H.eq(list[1], "verte_prairie", "pas de téléportation vers une piste descendue plus tôt")
	local x, y, z = feetAt("verte_prairie", 0.5)
	H.eq(#Zones.restartOrder(area, { last = "verte_prairie", x = x, y = y + 60, z = z }), 0, "60 studs au-dessus de la neige")
	H.eq(#Zones.restartOrder(area, { last = "verte_prairie", x = 0 / 0, y = y, z = z }), 0, "NaN")
	H.eq(#Zones.restartOrder(area, { last = 12, current = {}, x = x, y = y, z = z }), 1, "identifiants invalides ignorés")
	-- chute sous le monde : la piste au-dessus reste la bonne
	H.eq(Zones.restartOrder(area, { last = "verte_prairie", x = x, y = -400, z = z, inVoid = true })[1], "verte_prairie")
end)

----------------------------------------------------------------------------------------------------
-- Vrai Progression/init.luau (compteur des premières descentes, accès) ; dépendances inutiles ici remplacées par des tables.
----------------------------------------------------------------------------------------------------
local function node(mod)
	return { __mod = mod }
end
local function req(n)
	return n.__mod
end
local TracksReg = {
	get = function(id)
		return defOf[id]
	end,
	list = function()
		return tracks
	end,
}
local function loadProgression(level: number)
	local W = { data = { progression = {} }, loaded = true, writes = 0, level = level }
	local stub = setmetatable({}, {
		__index = function()
			return function()
				return {}
			end
		end,
	})
	local env = {
		game = {
			GetService = function()
				return {
					Config = {
						Progression = node(ProgressionConfig),
						Rewards = node(Rewards),
						Economy = node(Economy),
						UI = node({ Hints = { Defs = {} } }),
						Tracks = node(TracksReg),
					},
					Remotes = { Definitions = node({ Names = {} }) },
				}
			end,
		},
		script = { Access = node(Access), Adapter = node(stub), Payout = node(stub), Hints = node(stub), Multipliers = node(stub), ProgressionCore = node(stub) },
		require = req,
		task = task,
		os = os,
	}
	local P = luau.load(fs.readFile(ROOT .. "/ServerScriptService/Progression/init.luau"), { debugName = "Progression", environment = env })()
	P.init({
		playerData = {
			isLoaded = function()
				return W.loaded
			end,
			get = function(_, name)
				return table.clone(W.data[name] or {})
			end,
			update = function(_, name, fn)
				W.writes += 1
				fn(W.data[name])
				return true
			end,
		},
		economy = {
			getBalance = function()
				return { xp = ProgressionConfig.totalXpForLevel(W.level), reputation = 0 }
			end,
		},
	})
	W.P = P
	return W
end

-- Vrai DescentService : un skieur, positions imposées, horloge du test.
local function loadDescentService(W)
	local S = { t = 1000, results = {}, attrs = { GlisseDiscipline = "ski" } }
	local root = { Position = Vector3.new(0, 0, 0) }
	local character = {
		GetAttribute = function(_, k)
			return S.attrs[k]
		end,
		FindFirstChild = function(_, n)
			return if n == "HumanoidRootPart" then root else nil
		end,
		FindFirstChildOfClass = function()
			return { Health = 100 }
		end,
	}
	local player = { UserId = 7, Character = character, Parent = {} }
	local heartbeat, removing = nil, {}
	local listeners = {}
	local api: any = {
		descentFinished = {
			fire = function(_, _, summary, request)
				table.insert(S.results, { summary = summary, req = request })
			end,
			connect = function(_, fn)
				table.insert(listeners, fn)
			end,
		},
	}
	local progressionNode = node(W.P)
	progressionNode.IsA = function()
		return true
	end
	local services = {
		CollectionService = {
			GetTagged = function()
				return {}
			end,
		},
		HttpService = {
			GenerateGUID = function()
				return "guid"
			end,
		},
		Players = {
			GetPlayers = function()
				return { player }
			end,
			PlayerRemoving = {
				Connect = function(_, fn)
					table.insert(removing, fn)
				end,
			},
		},
		RunService = {
			Heartbeat = {
				Connect = function(_, fn)
					heartbeat = fn
				end,
			},
		},
		Workspace = {
			GetAttribute = function()
				return nil
			end,
			GetServerTimeNow = function()
				return S.t
			end,
		},
		ReplicatedStorage = {
			Modules = { Glisse = { GlisseConfig = node(GlisseConfig) } },
			Config = { Rewards = node(Rewards), Limits = node(Limits), Economy = node(Economy), Tracks = node(TracksReg), Progression = node(ProgressionConfig) },
			Shared = { TrackKit = node(TrackKit) },
		},
	}
	local env = {
		game = {
			GetService = function(_, n)
				return assert(services[n], n)
			end,
		},
		script = {
			Parent = {
				DescentValidator = node(Validator),
				GlissePolicy = node(Policy),
				GlisseEquipment = node({
					rootOffset = function()
						return 0
					end,
				}),
				DescentApi = node(api),
				FindFirstChild = function()
					return nil
				end,
				Parent = {
					FindFirstChild = function(_, n)
						return if n == "Progression" then progressionNode else nil
					end,
				},
			},
		},
		require = req,
		Vector3 = Vector3,
		os = {
			clock = function()
				return S.t
			end,
		},
		task = {
			spawn = function(f, ...)
				f(...)
			end,
		},
		warn = function(m)
			error(m)
		end,
	}
	luau.load(fs.readFile(ROOT .. "/ServerScriptService/Glisse/DescentService.server.luau"), { debugName = "DescentService", environment = env })()
	-- descend la piste de la part f0 à la part f1, puis déchausse (fin « ended ») ou franchit la ligne
	function S.ride(id: string, f0: number, f1: number, speed: number?): any
		local prep = prepOf[id]
		S.attrs.GlisseDiscipline = "ski"
		local n = #S.results
		local s = prep.length * f0
		while s <= prep.length * f1 + 1e-6 and #S.results == n do
			local p = TrackKit.pointAt(prep, s)
			root.Position = Vector3.new(p.x, TrackKit.heightAt(prep, p.x, p.z) + 0.5, p.z)
			S.t += 0.1
			heartbeat(0.1)
			s += (speed or 30) * 0.1
		end
		if #S.results == n then
			S.attrs.GlisseDiscipline = "none"
			S.t += 0.1
			heartbeat(0.1)
		end
		S.attrs.GlisseDiscipline = "none"
		H.eq(#S.results, n + 1, "une descente mesurée")
		return S.results[#S.results]
	end
	function S.leave()
		for _, fn in removing do
			fn(player)
		end
	end
	S.api, S.player = api, player
	return S
end

----------------------------------------------------------------------------------------------------
-- 2. Descentes comptées, premières descentes
----------------------------------------------------------------------------------------------------
local FIRST = Economy.AntiFarm.firstDescentsNoDelay
local CYCLE = Rewards.Activities.descent.cycleMinutes * 60 * GlisseConfig.rewardCycleFraction

H.test("les 5 premières descentes d'un compte sont récompensables sans délai ; la 6e retrouve le délai inchangé et compte quand même", function()
	H.eq(FIRST, 5)
	local W = loadProgression(1)
	local S = loadDescentService(W)
	for i = 1, FIRST do
		local r = S.ride("verte_prairie", 0, 1)
		H.ok(r.req ~= nil, "descente " .. i .. " récompensable")
		H.eq(r.summary.cooldownSec, nil)
		H.eq(W.data.progression.firstDescents, i)
	end
	local sixth = S.ride("verte_prairie", 0, 1)
	H.eq(sixth.req, nil, "6e : délai")
	H.ok(sixth.summary.cooldownSec > 100 and sixth.summary.cooldownSec <= CYCLE, "attente " .. tostring(sixth.summary.cooldownSec))
	H.eq(sixth.summary.countable, true, "mais comptée")
	H.eq(sixth.summary.discipline, "ski")
	S.t += CYCLE
	H.ok(S.ride("verte_prairie", 0, 1).req ~= nil, "payée de nouveau après le délai")
	H.eq(W.data.progression.firstDescents, FIRST, "compteur borné")
end)

H.test("premières descentes, abus : reconnexion, compteur altéré, profil non chargé, descente trop courte", function()
	local W = loadProgression(1)
	local S = loadDescentService(W)
	S.ride("verte_prairie", 0, 0.1)
	H.eq(W.data.progression.firstDescents, nil, "descente trop courte : ni prime, ni compteur")
	H.eq(S.results[1].summary.countable, nil, "ni mission")
	W.data.progression.firstDescents = 4
	S.leave()
	H.ok(S.ride("verte_prairie", 0, 1).req ~= nil)
	H.eq(S.ride("verte_prairie", 0, 1).req, nil, "le compteur survit à la reconnexion")
	for _, bad in { "3", -1, 0 / 0, 2.5, 1e9, true, {} } do
		W.data.progression.firstDescents = bad
		H.eq(W.P.useFirstDescent(S.player), false, "valeur invalide = épuisé : " .. tostring(bad))
	end
	W.data.progression.firstDescents = nil
	W.loaded = false
	H.eq(W.P.useFirstDescent(S.player), false, "profil non chargé")
end)

H.test("abus : 26 % de piste puis « Recommencer » en boucle ne compte pas une fois les descentes offertes épuisées", function()
	local W = loadProgression(30)
	local S = loadDescentService(W)
	W.data.progression.firstDescents = 5
	S.ride("bleue_vallee", 0, 0.27, 25)
	local counted = 0
	for _ = 1, 4 do
		local r = S.ride("bleue_vallee", 0, 0.27, 25)
		counted += if r.summary.countable and not r.req then 1 else 0
	end
	H.eq(counted, 0)
end)

H.test("abus : une piste découpée en quatre arrêts ne compte qu'une fois et ne consomme qu'une première descente", function()
	local W = loadProgression(30)
	local S = loadDescentService(W)
	W.data.progression.firstDescents = 0
	local counted, paid = 0, 0
	for q = 0, 3 do
		local r = S.ride("bleue_vallee", q * 0.25 + 0.005, math.min(q * 0.25 + 0.262, 1), 25)
		counted += if r.summary.countable then 1 else 0
		paid += if r.req then 1 else 0
	end
	H.eq(counted, 1, "descentes comptées")
	H.eq(paid, 1, "descentes payées")
	H.eq(W.data.progression.firstDescents, 1)
	H.eq(S.ride("bleue_vallee", 0, 0.7, 35).summary.countable, true, "remonté au départ : nouvelle descente")
end)

H.test("piste interdite : ni mesurée, ni comptée ; DescentApi.lastTrack donne la dernière piste puis oublie le joueur", function()
	local W = loadProgression(3)
	local S = loadDescentService(W)
	local ok = pcall(S.ride, "bleue_meleze", 0, 0.5)
	H.ok(not ok and #S.results == 0, "niveau 3 sur une bleue : aucune mesure")
	S.ride("verte_prairie", 0, 1)
	H.eq(S.api._last(S.player), "verte_prairie")
	S.leave()
	H.eq(S.api._last(S.player), nil)
end)

H.test("descente non payée : état neutre côté client (aucun son d'erreur), texte propre", function()
	local summary = { trackId = "verte_prairie", distance = 700, durationSec = 24, valid = true, reason = "finished", cooldownSec = 90, countable = true }
	local payload = DescentRewards.result(summary, nil, nil)
	H.eq(payload.counted, true)
	H.eq(payload.rewarded, false)
	H.eq(payload.coins + payload.xp + payload.tokens, 0)
	local m = DescentModel.messages(DescentModel.normalize(payload))
	H.eq(#m, 1)
	H.eq(m[1].key, "descent.result.counted")
	H.eq(m[1].params.s, 90)
	H.eq(m[1].sound, nil)
end)

----------------------------------------------------------------------------------------------------
-- 3. Files d'attente
----------------------------------------------------------------------------------------------------
local function queueWorld(kind: string)
	local w = { t = 1000, sent = {}, act = Activity.new(), handlers = {} }
	local function common(cfg)
		return {
			now = function()
				return w.t
			end,
			cfg = cfg,
			activity = w.act,
			send = function(key, remote, payload)
				table.insert(w.sent, { key = key, remote = remote, payload = payload })
			end,
			playerOf = function(key)
				return { key = key }
			end,
		}
	end
	if kind == "battle" then
		w.cfg = table.clone(Competitions.Battle)
		w.cfg.Arenas = { { id = "a1", modes = { "ffa", "teams" }, spawns = {} } }
		local deps: any = common(w.cfg)
		deps.mmCfg = Competitions.Matchmaking
		deps.modules = { Matchmaker = Matchmaker }
		deps.levelOf = function()
			return 1
		end
		w.c = BattleController.new(deps)
	else
		w.cfg = table.clone(Competitions.Freestyle)
		w.cfg.Zones = { { id = "z", trackId = "snowpark_lepark", spawns = {} } }
		local deps: any = common(w.cfg)
		deps.modules = { ContestCore = ContestCore }
		deps.api = {
			setContestHandler = function(player, fn)
				w.handlers[player.key] = fn
			end,
			endSession = function() end,
			getLive = function() end,
		}
		w.c = FreestyleController.new(deps)
	end
	w.remote = if kind == "battle" then "BattleState" else "FreestyleState"
	function w.last(key, remote)
		for i = #w.sent, 1, -1 do
			if w.sent[i].key == key and w.sent[i].remote == (remote or w.remote) then
				return w.sent[i].payload
			end
		end
		return nil
	end
	function w.join(key)
		w.t += w.cfg.ActionCooldown + 0.1
		H.ok(if kind == "battle" then w.c:join(key, "teams") else w.c:join(key), "inscription " .. key)
	end
	function w.run(seconds)
		for _ = 1, math.floor(seconds * 2) do
			w.t += 0.5
			w.c:tick(w.t)
		end
	end
	return w
end

H.test("bataille : un match qui démarre au minimum de joueurs peut payer (3 = 3) ; à 2, toujours rien", function()
	local least = math.huge
	for _, rules in Competitions.Battle.ModeRules do
		least = math.min(least, rules.minPlayers)
	end
	H.eq(Competitions.Battle.Reward.MinPlayersForReward, 3)
	H.eq(least, 3)
	local function results(n)
		local players = {}
		for i = 1, n do
			table.insert(players, { key = tostring(i), connected = true, activeSeconds = 100, throws = 5, eliminations = 1, win = i == 1 })
		end
		return { matchId = "m", players = players }
	end
	local opts = { cfg = Competitions.Battle, matchSeconds = 120 }
	H.eq(#BattleRewards.plan(results(3), opts), 3)
	local plans, skipped = BattleRewards.plan(results(2), opts)
	H.eq(#plans, 0)
	H.eq(skipped[1].reason, "too_few_players")
	-- anti-AFK inchangé à 3
	local r = results(3)
	r.players[2].throws, r.players[3].activeSeconds = 0, 5
	H.eq(#BattleRewards.plan(r, opts), 1)
end)

for _, kind in { "battle", "freestyle" } do
	local phase = if kind == "battle" then "queued" else "lobby"
	H.test(kind .. " : `waiting` { count, min } envoyé à chaque changement ; sortie automatique à 90 s, motif, message, activité libérée", function()
		local w = queueWorld(kind)
		local min = if kind == "battle" then w.cfg.ModeRules.teams.minPlayers else w.cfg.MinPlayers
		w.join("1")
		H.eq(w.last("1").phase, phase)
		H.eq(w.last("1").waiting.count, 1)
		H.eq(w.last("1").waiting.min, min)
		H.eq(w.last("1").startsAt, nil, "aucun compte à rebours trompeur")
		local t1 = w.t
		w.join("2")
		H.eq(w.last("1").waiting.count, 2, "le premier apprend l'arrivée du second")
		H.eq(w.last("2").waiting.count, 2)
		w.t += w.cfg.ActionCooldown + 0.1
		H.ok(w.c:requestLeave("2"))
		H.eq(w.last("1").waiting.count, 1, "et son départ")
		H.eq(w.act:current("2"), nil)
		local n = #w.sent
		w.run(t1 + w.cfg.QueueTimeoutSeconds - w.t - 1)
		H.eq(#w.sent, n, "aucun envoi sans changement")
		H.eq(w.act:current("1"), kind, "encore en attente avant 90 s")
		w.run(2)
		H.eq(w.last("1").phase, "left")
		H.eq(w.last("1").reason, "not_enough_players")
		H.eq(w.last("1", "Notify"), kind .. ".queue.timeout")
		H.eq(w.act:current("1"), nil, "activité libérée")
		H.eq(w.c.byPlayer["1"], nil)
		H.eq(w.handlers["1"], nil)
		w.join("1") -- peut revenir aussitôt
		H.eq(w.last("1").phase, phase)
		local text = Locale[kind .. ".queue.timeout"] or (Locale.Strings and Locale.Strings[kind .. ".queue.timeout"])
		for _, lang in { "fr", "en", "es", "de", "pt", "it" } do
			H.ok(type(text[lang]) == "string" and #text[lang] > 10, lang)
		end
	end)
end

H.test("bataille, abus : entrer et sortir en boucle est limité ; une file remplie mais sans arène libre n'expire pas", function()
	local w = queueWorld("battle")
	w.join("1")
	H.ok(w.c:requestLeave("1"))
	H.eq(w.c:join("1", "teams"), false, "délai entre deux inscriptions")
	w.cfg.MaxConcurrentMatches = 0
	for i = 2, 5 do
		w.join(tostring(i))
	end
	local n = #w.sent
	w.run(120)
	H.eq(#w.sent, n, "aucun envoi en rafale pendant l'attente d'une arène")
	H.eq(w.act:current("2"), "battle")
end)

H.test("freestyle : un second inscrit tardif déclenche un préavis, puis la manche ; seul le joueur arrivé depuis 90 s sort", function()
	local w = queueWorld("freestyle")
	w.join("1")
	w.run(60)
	w.join("2")
	local s = w.last("2")
	H.eq(s.startsAt, w.last("1").startsAt)
	H.ok(s.startsAt - w.t >= w.cfg.ReadySeconds - 0.01, "préavis")
	w.run(w.cfg.ReadySeconds + 1)
	H.eq(w.last("1").phase, "running")
	H.eq(w.last("2").phase, "running")
	-- second arrivé à 80 s, premier parti à 85 s : le second garde ses propres 90 s
	local v = queueWorld("freestyle")
	v.join("1")
	v.run(80)
	v.join("2")
	v.run(3)
	H.ok(v.c:leave("1"))
	v.run(60)
	H.eq(v.last("2").phase, "lobby")
	v.run(30)
	H.eq(v.last("2").reason, "not_enough_players")
	H.eq(next(v.c.contests), nil, "aucun concours orphelin")
end)

----------------------------------------------------------------------------------------------------
-- 4 et 5. Remontées
----------------------------------------------------------------------------------------------------
-- Même décision que LiftService.tryBoard (piste desservie ET une des licences), avec le vrai Progression.
local function boards(P, player, lift): boolean
	if lift.gateTrack and not P.canEnterTrack(player, lift.gateTrack).ok then
		return false
	end
	local list = lift.anyLicense or (lift.license and { lift.license }) or {}
	for _, id in list do
		if P.hasLicense(player, id) then
			return true
		end
	end
	return #list == 0
end

H.test("niveau 3 : télécabine puis télésiège du snowpark ouverts ; les bleues et les autres remontées restent fermées", function()
	local player = {}
	local W2, W3 = loadProgression(2), loadProgression(3)
	local gondola, park, melezes = Lifts.get("telecabine_village"), Lifts.get("telesiege_park"), Lifts.get("telesiege_melezes")
	H.eq(boards(W2.P, player, gondola), false, "niveau 2 refusé")
	H.eq(boards(W3.P, player, gondola), true)
	H.eq(boards(W3.P, player, park), true)
	H.eq(boards(W3.P, player, melezes), false)
	H.eq(W3.P.canEnterTrack(player, "snowpark_lepark").ok, true)
	for _, id in { "bleue_vallee", "bleue_meleze", "bleue_cime", "bleue_combe" } do
		local r = W3.P.canEnterTrack(player, id)
		H.eq(r.ok, false, id)
		H.eq(r.minLevel, 5, id)
	end
end)

H.test("niveau minimal publié = premier niveau qui embarque réellement, pour chaque remontée", function()
	local player = {}
	for _, lift in Lifts.list(true) do
		H.eq(#LiftLogic.validate(lift), 0, lift.id)
		local W = loadProgression(1)
		local first = nil
		for level = 1, 40 do
			W.level = level
			if boards(W.P, player, lift) then
				first = level
				break
			end
		end
		H.eq(W.P.liftMinLevel(lift), first, lift.id)
	end
	local W = loadProgression(1)
	H.eq(W.P.liftMinLevel(Lifts.get("telecabine_village")), 3)
	H.eq(W.P.liftMinLevel(Lifts.get("telesiege_crete")), 12, "refus par licence seule")
	H.eq(W.P.liftMinLevel({ license = "inconnue" }), nil, "licence inconnue : aucun niveau inventé")
end)

H.test("anyLicense mal rempli refusé par la validation des remontées", function()
	for _, bad in { {}, "park", { 1 } } do
		local lift = table.clone(Lifts.get("telecabine_village"))
		lift.anyLicense = bad
		H.ok(#LiftLogic.validate(lift) > 0)
	end
	local both = table.clone(Lifts.get("telecabine_village"))
	both.license = "blue"
	H.ok(#LiftLogic.validate(both) > 0, "license et anyLicense ensemble")
end)

H.test("LiftService publie le niveau sur TOUT refus de licence, avant d'informer le client", function()
	local src = fs.readFile(ROOT .. "/ServerScriptService/Lifts/LiftService.server.luau")
	local level = string.find(src, "Progression.liftMinLevel(rt.lift)", 1, true)
	local refusal = string.find(src, 'refuse(player, liftId, "licence")', 1, true)
	H.ok(level ~= nil and refusal ~= nil and level < refusal)
	H.eq(string.find(src, 'LiftDeniedMinLevel", res.minLevel', 1, true), nil, "plus de niveau partiel")
end)

H.finish("corrections_audit")
