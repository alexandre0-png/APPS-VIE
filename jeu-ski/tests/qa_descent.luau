-- QA ciblée (2026-12-16, commit ed77ee52) : fusion Économie b10fb506 — service Descent (descente libre + exploration),
-- passe Double progression, prime de tutoriel (onTutorialState), points de saison.
-- VRAIS modules chargés sous Lune (game/script/require/os/workspace/task injectés) : Descent/init.luau,
-- Progression/init.luau, Boutique/SeasonPassService.luau, EconomyCore + vraie Config. Seuls la piste et le point
-- d'intérêt sont des fixtures (ExplorationPois est remplacé ici, les vraies pistes dépendent de la géométrie Montagne).
-- Aucun module de src/ n'est modifié.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local H = require("./lib/harness")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"

local Rewards = require("../src/ReplicatedStorage/Config/Rewards")
local EconomyConfig = require("../src/ReplicatedStorage/Config/Economy")
local Products = require("../src/ReplicatedStorage/Config/Products")
local ProgressionConfig = require("../src/ReplicatedStorage/Config/Progression")
local SeasonConfig = require("../src/ReplicatedStorage/Config/Season")
local DescentConfig = require("../src/ReplicatedStorage/Config/Descent")
local Limits = require("../src/ReplicatedStorage/Config/Limits")
local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")

local Payout = require("../src/ServerScriptService/Progression/Payout")
local Hints = require("../src/ServerScriptService/Progression/Hints")
local UIConfig = require("../src/ReplicatedStorage/Config/UI")
local Multipliers = require("../src/ServerScriptService/Progression/Multipliers")
local Access = require("../src/ServerScriptService/Progression/Access")
local Adapter = require("../src/ServerScriptService/Progression/Adapter")
local ProgressionCore = require("../src/ServerScriptService/Progression/ProgressionCore")
local ReasonTable = require("../src/ServerScriptService/Economy/ReasonTable")
local EconomyCore = require("../src/ServerScriptService/Economy/EconomyCore")
local GamePassCore = require("../src/ServerScriptService/Boutique/GamePassCore")
local SeasonCore = require("../src/ServerScriptService/Boutique/SeasonCore")
local Geometry = require("../src/ServerScriptService/Competitions/Geometry")
local ExplorationCore = require("../src/ServerScriptService/Descent/ExplorationCore")
local DescentRewards = require("../src/ServerScriptService/Descent/DescentRewards")

local reasons = ReasonTable.build(EconomyConfig, Rewards, Products)
local DAY = 20000 * 86400

local function node(mod)
	return { __mod = mod }
end
local function req(n)
	return n.__mod
end
local function deepCopy(t)
	if type(t) ~= "table" then
		return t
	end
	local o = {}
	for k, v in t do
		o[k] = deepCopy(v)
	end
	return o
end
local function v(x, y, z)
	return { X = x, Y = y, Z = z }
end

----------------------------------------------------------------------------------------------------
-- Monde simulé : horloge unique (os.time, GetServerTimeNow, EconomyCore.now), PlayerData mémoire, Economy réelle.
----------------------------------------------------------------------------------------------------
local function newWorld(opts)
	opts = opts or {}
	local W = { clock = { t = DAY + 3600 }, data = { progression = {} }, calls = {}, missions = {}, season = {} }
	W.fakeOs = setmetatable({
		time = function()
			return math.floor(W.clock.t)
		end,
	}, { __index = os })
	W.player = { UserId = 42, Parent = {}, Name = "qa" }
	local store = opts.store or {}
	W.store = store
	function W.section(key, name)
		store[key] = store[key] or {
			wallet = table.clone(EconomyConfig.StartingBalances),
			economy = { daily = { day = math.floor(W.clock.t / 86400) }, recentTx = {}, journal = {} },
		}
		return store[key][name]
	end
	W.core = EconomyCore.new({
		config = EconomyConfig,
		reasons = reasons,
		rewards = Rewards,
		lookup = ReasonTable.lookup,
		now = function()
			return W.clock.t
		end,
		access = {
			get = function(key, name)
				local s = W.section(key, name)
				return s and deepCopy(s)
			end,
			mutate = function(key, name, fn)
				return pcall(fn, W.section(key, name))
			end,
		},
	})
	W.playerData = {
		isLoaded = function()
			return true
		end,
		get = function(_, name)
			return deepCopy(W.data[name])
		end,
		update = function(_, name, fn)
			W.data[name] = W.data[name] or {}
			return true, fn(W.data[name])
		end,
		Loaded = {
			connect = function(_, fn)
				W.onLoaded = W.onLoaded or {}
				table.insert(W.onLoaded, fn)
			end,
		},
	}
	W.fail = opts.fail or {}
	W.economy = {
		grant = function(_, reason, amounts, o)
			table.insert(W.calls, { reason = reason, amounts = amounts, txId = o and o.txId })
			if opts.grantHook then
				opts.grantHook(reason)
			end
			if (W.fail[reason] or 0) > 0 then
				W.fail[reason] -= 1
				return { ok = false, err = "write_failed" }
			end
			return W.core:grant("p", reason, amounts, o)
		end,
		getBalance = function()
			return store.p and store.p.wallet or { xp = 0, reputation = 0 }
		end,
	}
	-- Season réel (SeasonPassService + SeasonCore + Config/Season), espionné.
	local seasonEnv = {
		game = {
			GetService = function()
				return { Config = { Season = node(SeasonConfig) }, Remotes = { Definitions = node(Defs) } }
			end,
		},
		script = { Parent = { SeasonCore = node(SeasonCore) } },
		require = req,
		os = W.fakeOs,
	}
	local Season = luau.load(fs.readFile(ROOT .. "/ServerScriptService/Boutique/SeasonPassService.luau"), {
		debugName = "SeasonPassService",
		environment = seasonEnv,
	})()
	Season.init({ playerData = W.playerData, economy = W.economy })
	W.Season = Season
	W.seasonSpy = {
		onActivity = function(player, key)
			local added = Season.onActivity(player, key)
			table.insert(W.season, { key = key, added = added })
			return added
		end,
	}
	-- Passe Double progression (GamePassCore réel, id fictif) si opts.owner.
	local multiplier = nil
	if opts.owner then
		local owned = { double_progress = table.clone(Products.GamePasses.double_progress) }
		owned.double_progress.id = 1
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
		multiplier = function(player, currency, activity)
			return gp:multiplier(player.UserId, currency, activity)
		end
	end
	W.multiplier = multiplier
	W.loadProgression = function()
		local env = {
			game = {
				GetService = function(_, name)
					if name == "Players" then
						return { PlayerRemoving = { Connect = function() end } }
					end
					return {
						Config = {
							Progression = node(ProgressionConfig),
							Rewards = node(Rewards),
							Economy = node(EconomyConfig),
							UI = node(UIConfig),
						},
						Remotes = { Definitions = node(Defs) },
					}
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
			require = req,
			os = W.fakeOs,
		}
		local P = luau.load(fs.readFile(ROOT .. "/ServerScriptService/Progression/init.luau"), {
			debugName = "Progression",
			environment = env,
		})()
		P.init({
			playerData = W.playerData,
			economy = W.economy,
			missions = {
				report = function(_, ev, payload)
					table.insert(W.missions, { ev = ev, payload = payload })
				end,
			},
			multiplier = multiplier,
			season = W.seasonSpy,
		})
		return P
	end
	W.P = W.loadProgression()
	return W
end

-- Piste fixture rectiligne (axe Z) : départ z=0, portes z=200 et z=400, arrivée z=600, référence rapide 30 s.
local TRACK = {
	id = "qa_piste",
	difficulty = "blue",
	race = {
		start = v(0, 100, 0),
		checkpoints = { { pos = v(0, 80, 200), radius = 20 }, { pos = v(0, 60, 400), radius = 20 } },
		finish = { pos = v(0, 40, 600), radius = 24 },
		parTime = { fast = 30, slow = 90 },
	},
}
local POI = { id = "belvedere", nameKey = "poi.qa", pos = v(1000, 50, 0), value = 0.5 }

-- Charge le VRAI Descent/init.luau sur le monde W. Retour : contrôleur { char, at(pos), tick(n), results }.
local function loadDescent(W)
	local listeners = {}
	local D = { results = {}, attrs = { GlisseDiscipline = "ski" }, tags = {}, pos = v(0, 100, -40) }
	-- DescentApi factice (mesure seule, comme celle de la Glisse) : descentFinished:connect + déclenchement par D.descend
	D.api = {
		descentFinished = {
			connect = function(_, fn)
				table.insert(listeners, fn)
			end,
		},
	}
	local root = {}
	local char = {
		GetAttribute = function(_, k)
			return D.attrs[k]
		end,
		FindFirstChild = function(_, n)
			return if n == "HumanoidRootPart" then root else nil
		end,
	}
	W.player.Character = char
	local hb, removing
	local services = {
		CollectionService = {
			HasTag = function(_, _inst, tag)
				return D.tags[tag] == true
			end,
		},
		Players = {
			GetPlayers = function()
				return { W.player }
			end,
			PlayerRemoving = {
				Connect = function(_, fn)
					removing = fn
				end,
			},
		},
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
		ReplicatedStorage = {
			Remotes = { Definitions = node(require("../src/ReplicatedStorage/Remotes/Definitions")) },
			Config = {
				Descent = node(DescentConfig),
				Exploration = node({ DefaultRadius = 24, List = { POI } }),
				Limits = node(Limits),
				Economy = node(EconomyConfig),
				Rewards = node(Rewards),
				Progression = node(ProgressionConfig),
				Tracks = node({
					list = function()
						return { TRACK }
					end,
					get = function(id)
						return if id == TRACK.id then TRACK else nil
					end,
				}),
			},
		},
		ServerScriptService = {
			Competitions = { Geometry = node(Geometry) },
			Glisse = {
				FindFirstChild = function(_, n)
					return if n == "DescentApi" then node(D.api) else nil
				end,
			},
			FindFirstChild = function(self, n)
				return rawget(self, n)
			end,
		},
	}
	local env = {
		game = {
			GetService = function(_, name)
				return assert(services[name], name)
			end,
		},
		workspace = {
			GetServerTimeNow = function()
				return W.clock.t
			end,
		},
		task = {
			spawn = function(fn, ...)
				fn(...)
			end,
			delay = function(_, fn)
				W.delayed = W.delayed or {}
				table.insert(W.delayed, fn)
			end,
		},
		script = { DescentRewards = node(DescentRewards), ExplorationCore = node(ExplorationCore), ExplorationPois = node({ DefaultRadius = 24, List = { POI } }) },
		require = req,
		os = W.fakeOs,
	}
	local Descent = luau.load(fs.readFile(ROOT .. "/ServerScriptService/Descent/init.luau"), {
		debugName = "Descent",
		environment = env,
	})()
	local P = W.P
	D.fired = {}
	Descent.init({
		router = {
			fire = function(name, player, payload)
				table.insert(D.fired, { name = name, player = player, payload = payload })
			end,
			onInvoke = function(name, fn)
				D.invoke = D.invoke or {}
				D.invoke[name] = fn
			end,
		},
		playerData = W.playerData,
		progression = {
			recordBest = P.recordBest,
			isRecord = P.isRecord,
			visitedSet = P.visitedSet,
			markVisited = P.markVisited,
			reportActivity = function(player, r)
				local res = P.reportActivity(player, r)
				table.insert(D.results, { req = r, res = res })
				return res
			end,
		},
		missions = {
			report = function(_, ev, payload)
				table.insert(W.missions, { ev = ev, payload = payload })
			end,
		},
	})
	for _, fn in W.onLoaded or {} do
		fn(W.player)
	end
	D.removing = removing
	-- Un échantillon serveur : la position est appliquée, l'horloge avance de 0,5 s, Heartbeat déclenche step().
	function D.at(p)
		D.pos = p
		root.Position = p
		W.clock.t += 0.5
		hb(0.5)
	end
	-- Descente mesurée par la Glisse (DescentApi.descentFinished) : summary + req comme le fait DescentService.
	function W.runDelayed()
		local list = W.delayed or {}
		W.delayed = {}
		for _, fn in list do
			fn()
		end
	end
	local runId = 0
	function D.descend(opts)
		opts = opts or {}
		runId += 1
		local duration = opts.durationSec or 31
		local summary = {
			cooldownSec = opts.cooldownSec,
			trackId = "qa_piste",
			distance = opts.distance or 600,
			durationSec = duration,
			valid = if opts.valid == nil then true else opts.valid,
			completed = if opts.completed == nil then true else opts.completed,
			countable = opts.countable,
			discipline = "ski",
		}
		local req = if opts.noReq
			then nil
			else {
				activity = "descent",
				difficulty = ProgressionConfig.TrackDifficulty.blue,
				factor = 0.9,
				result = "finish",
				content = "qa_piste",
				durationSec = duration,
				discipline = "ski",
				txId = "descent:run" .. runId .. ":" .. W.player.UserId,
			}
		for _, fn in listeners do
			fn(W.player, summary, req)
		end
	end
	-- Approche d'un point d'intérêt par un déplacement plausible (pas de 20 studs), puis 2 échantillons dans le rayon.
	function D.visitPoi()
		D.at(v(940, 50, 0))
		D.at(v(980, 50, 0))
		D.at(v(1000, 50, 0))
		D.at(v(1000, 50, 1))
	end
	return D
end

local function count(list, pred)
	local n = 0
	for _, x in list do
		if pred(x) then
			n += 1
		end
	end
	return n
end
local function missionCount(W, ev)
	return count(W.missions, function(m)
		return m.ev == ev
	end)
end
local function reasonCount(W, reason)
	return count(W.calls, function(c)
		return c.reason == reason
	end)
end
local function okResults(D, activity)
	local out = {}
	for _, r in D.results do
		if r.req.activity == activity and r.res.ok and not r.res.duplicate and not r.res.skipped then
			table.insert(out, r)
		end
	end
	return out
end

----------------------------------------------------------------------------------------------------
-- 1. Descent : détection serveur et versement
----------------------------------------------------------------------------------------------------
H.test("descente mesurée par la Glisse : un seul reportActivity réussi + descent_finished", function()
	local W = newWorld()
	local D = loadDescent(W)
	D.descend()
	H.eq(#D.results, 1, "un rapport")
	local r = D.results[1]
	H.ok(r.res.ok, "versement : " .. tostring(r.res.err))
	H.eq(r.req.activity, "descent")
	H.eq(r.req.content, "qa_piste")
	H.eq(r.req.difficulty, ProgressionConfig.TrackDifficulty.blue)
	H.eq(r.req.discipline, "ski")
	H.eq(missionCount(W, "descent_finished"), 1, "mission descent_finished")
	local m
	for _, x in W.missions do
		if x.ev == "descent_finished" then
			m = x.payload
		end
	end
	H.eq(m.trackId, "qa_piste")
	H.eq(m.difficulty, "blue")
	H.eq(m.night, false)
	H.eq(m.distance, 600)
	H.ok((W.store.p.wallet.coins or 0) > EconomyConfig.StartingBalances.coins, "pièces versées")
end)

H.test("DescentResult : descente payée -> gains réels, record, aucune valeur du client", function()
	local W = newWorld()
	local D = loadDescent(W)
	D.descend({ durationSec = 40 })
	H.eq(#D.fired, 1, "un événement")
	local e = D.fired[1]
	H.eq(e.name, "DescentResult")
	H.eq(e.payload.kind, "descent")
	H.ok(e.payload.rewarded and e.payload.coins > 0 and e.payload.xp > 0, "gains versés")
	H.eq(e.payload.coins, D.results[1].res.granted.coins, "pièces = versement réel d'Economy")
	H.eq(e.payload.record, false, "1er passage : référence")
	H.eq(e.payload.cooldownSec, 0)
end)

H.test("DescentResult : délai entre deux descentes -> raison cooldown et secondes serveur, aucun versement", function()
	local W = newWorld()
	local D = loadDescent(W)
	D.descend({ noReq = true, cooldownSec = 37 })
	H.eq(#D.results, 0, "rien versé")
	H.eq(#D.fired, 1)
	H.eq(D.fired[1].payload.reason, "cooldown")
	H.eq(D.fired[1].payload.cooldownSec, 37)
	H.eq(D.fired[1].payload.rewarded, false)
end)

H.test("DescentResult : au plus un envoi par seconde et par type (anti-spam)", function()
	local W = newWorld()
	local D = loadDescent(W)
	D.descend({ noReq = true, cooldownSec = 10 })
	D.descend({ noReq = true, cooldownSec = 9 })
	H.eq(#D.fired, 1, "second envoi immédiat supprimé")
end)

H.test("DescentResult : découverte de point d'intérêt -> kind poi avec identifiant et clé de nom", function()
	local W = newWorld()
	local D = loadDescent(W)
	D.visitPoi()
	H.eq(#D.fired, 1)
	local p = D.fired[1].payload
	H.eq(p.kind, "poi")
	H.ok(p.rewarded and p.coins > 0, "gain de découverte")
	H.eq(p.discoveries[1].id, "belvedere")
	H.eq(p.discoveries[1].nameKey, "poi.qa")
end)

H.test("carnet de découvertes : lecture seule, aucune position, récompense annoncée, état persistant", function()
	local W = newWorld()
	local D = loadDescent(W)
	local before = D.invoke.RequestDiscoveries(W.player)
	H.eq(before.total, 1)
	H.eq(before.found, 0)
	H.eq(before.entries[1].discovered, false)
	H.ok(before.entries[1].reward > 0, "récompense annoncée")
	H.eq(before.entries[1].pos, nil, "aucune position envoyée")
	D.visitPoi()
	local after = D.invoke.RequestDiscoveries(W.player)
	H.eq(after.found, 1)
	H.eq(after.entries[1].discovered, true)
	H.eq(after.entries[1].id, "belvedere")
end)

H.test("descente invalide ou sans requête (Glisse : < 20 s, hors piste, délai) : rien", function()
	local W = newWorld()
	local D = loadDescent(W)
	D.descend({ valid = false })
	D.descend({ noReq = true })
	H.eq(#D.results, 0)
	H.eq(#W.calls, 0)
	H.eq(missionCount(W, "descent_finished"), 0)
end)

H.test("descente valide non payée (délai, ou versement refusé) : missions comptées une fois ; ni pièce, ni record, ni point de saison", function()
	local W = newWorld()
	local D = loadDescent(W)
	D.descend({ noReq = true, cooldownSec = 90, countable = true })
	H.eq(missionCount(W, "descent_finished"), 1)
	local payload = W.missions[1].payload
	H.eq(payload.trackId, "qa_piste")
	H.eq(payload.discipline, "ski")
	H.eq(payload.distance, 600)
	H.eq(#W.calls, 0, "aucun versement")
	H.eq(#W.season, 0, "aucun point de saison")
	H.eq(W.data.progression.bests, nil, "aucun record")
	H.eq(D.fired[1].payload.counted, true)
	-- suite d'une descente déjà comptée (countable = false) : rien
	D.descend({ noReq = true, cooldownSec = 80, countable = false })
	H.eq(missionCount(W, "descent_finished"), 1)
	-- versement refusé par Économie : la descente compte ; versement réussi : une seule fois
	local W2 = newWorld({ fail = { descent = 1 } })
	local D2 = loadDescent(W2)
	D2.descend({ countable = true })
	H.eq(D2.results[1].res.ok, false)
	H.eq(missionCount(W2, "descent_finished"), 1)
	D2.descend({ countable = true })
	H.eq(D2.results[2].res.ok, true)
	H.eq(missionCount(W2, "descent_finished"), 2)
end)

H.test("une descente partielle, même payée, n'est jamais un record : le vrai temps reste battable", function()
	local W = newWorld()
	local D = loadDescent(W)
	D.descend({ durationSec = 31 })
	local best = table.clone(W.data.progression.bests)
	D.descend({ durationSec = 21, completed = false })
	H.eq(D.results[2].req.result, "finish", "pas de prime de record")
	for key, v in best do
		H.eq(W.data.progression.bests[key], v, key)
	end
	D.descend({ durationSec = 25 })
	H.eq(D.results[3].req.result, "pb", "vrai record")
end)

H.test("deux descentes de suite : anti-répétition 1 puis 0,8 ; 2e sans prime de première fois", function()
	local W = newWorld()
	local D = loadDescent(W)
	D.descend()
	D.descend()
	local ok = okResults(D, "descent")
	H.eq(#ok, 2, "deux versements")
	H.eq(ok[1].res.detail.repeatMultiplier, 1, "1re")
	H.eq(ok[2].res.detail.repeatMultiplier, 0.8, "2e")
	H.ok(ok[1].res.detail.firstTime > 0, "premières fois au 1er passage")
	H.eq(ok[2].res.detail.firstTime, 0, "pas de première fois au 2e")
	H.eq(missionCount(W, "descent_finished"), 2)
	H.ok(ok[1].req.txId ~= ok[2].req.txId, "txId distincts")
end)

H.test("record personnel : 1er passage = référence (finish), 2e nettement plus rapide = pb, record après versement", function()
	local W = newWorld()
	local D = loadDescent(W)
	D.descend({ durationSec = 40 })
	D.descend({ durationSec = 36 })
	local ok = okResults(D, "descent")
	H.eq(#ok, 2, "deux versements")
	H.eq(ok[1].req.result, "finish")
	H.eq(ok[2].req.result, "pb")
	H.eq(W.data.progression.bests["descent:qa_piste"], 36, "record enregistré")
	-- amélioration négligeable (< 0,5 s) : pas un record
	D.descend({ durationSec = 35.8 })
	H.eq(D.results[3].req.result, "finish", "amélioration trop faible")
end)

H.test("record : une descente non payée n'enregistre ni référence ni record", function()
	local W = newWorld({ fail = { descent = 1 } })
	local D = loadDescent(W)
	D.descend({ durationSec = 40 })
	H.eq(D.results[1].res.ok, false, "échec du versement")
	H.eq(W.data.progression.bests, nil, "aucune référence enregistrée")
end)

H.test("record : la référence d'un 1er passage est plafonnée au temps de référence lent de la piste (90 s)", function()
	local W = newWorld()
	local D = loadDescent(W)
	D.descend({ durationSec = 300 })
	H.eq(W.data.progression.bests["descent:qa_piste"], 90)
end)

H.test("point d'intérêt : versé une seule fois (rester dedans, revenir, recharger le service)", function()
	local W = newWorld()
	local D = loadDescent(W)
	D.visitPoi()
	for _ = 1, 4 do
		D.at(v(1000, 50, 5))
	end
	D.at(v(900, 50, 0))
	D.at(v(960, 50, 0))
	D.at(v(1000, 50, 0))
	D.at(v(1000, 50, 1))
	local ok = okResults(D, "exploration")
	H.eq(#ok, 1, "un versement")
	H.eq(#D.results, 1, "un seul rapport malgré les échantillons dans le rayon et le retour")
	H.eq(missionCount(W, "poi_discovered"), 1)
	H.ok(W.data.progression.pois and W.data.progression.pois.belvedere, "persisté")
	-- reconnexion : nouveau service sur les mêmes données
	W.P = W.loadProgression()
	local D2 = loadDescent(W)
	D2.visitPoi()
	H.eq(#D2.results, 0, "aucun rapport après reconnexion")
	H.eq(missionCount(W, "poi_discovered"), 1)
end)

H.test("point d'intérêt : téléportation dans le rayon puis immobilité -> aucune découverte", function()
	local W = newWorld()
	local D = loadDescent(W)
	for _ = 1, 8 do
		D.at(v(1000, 50, 0))
	end
	H.eq(#D.results, 0, "aucun rapport")
end)

H.test("point d'intérêt : versement en échec -> pas de marque, nouvel essai après le délai, une seule prime au final", function()
	local W = newWorld({ fail = { exploration = 1 } })
	local D = loadDescent(W)
	D.visitPoi()
	H.eq(D.results[1].res.ok, false, "1er échec")
	H.eq(W.data.progression.pois, nil, "non marqué")
	H.eq(#D.results, 1, "pas de rapport répété avant le délai")
	-- le délai (task.delay du service) expire, puis nouvelle entrée plausible
	W.runDelayed()
	D.at(v(900, 50, 0))
	D.visitPoi()
	H.eq(#okResults(D, "exploration"), 1, "réessai réussi une fois")
	H.eq(missionCount(W, "poi_discovered"), 1)
end)

H.test("point d'intérêt : données d'une ancienne version (progression sans pois/bests/af) acceptées", function()
	local W = newWorld()
	W.data.progression = { tutorial = { status = "done", index = 3 } }
	local D = loadDescent(W)
	D.visitPoi()
	D.descend()
	H.eq(#okResults(D, "exploration"), 1)
	H.eq(#okResults(D, "descent"), 1)
end)

H.test("lift_ridden : émis par LiftService à l'arrivée (hors périmètre Descent, vérification statique)", function()
	local src = fs.readFile(ROOT .. "/ServerScriptService/Lifts/LiftService.server.luau")
	H.ok(src:find('Missions.report, player, "lift_ridden"', 1, true) ~= nil, "appel lift_ridden absent")
end)

H.test("départ du joueur : état d'exploration oublié (pas de fuite), sans erreur", function()
	local W = newWorld()
	local D = loadDescent(W)
	D.at(v(940, 50, 0))
	D.removing(W.player)
	W.player.Character = nil
	D.at(v(0, 0, 0)) -- personnage absent : step ignore le joueur
	H.eq(#D.results, 0)
end)

----------------------------------------------------------------------------------------------------
-- 2. Double progression (possédé)
----------------------------------------------------------------------------------------------------
local function firstDescentAndPoi(owner, startDaily)
	local W = newWorld({ owner = owner })
	if startDaily then
		W.section("p", "economy")
		W.store.p.economy.daily.coins = startDaily
	end
	local D = loadDescent(W)
	D.descend()
	D.visitPoi()
	return W, D
end

H.test("Double progression : descente et exploration x1,5 pièces / x2 XP, sous maxPerGrant", function()
	local _, Dn = firstDescentAndPoi(false)
	local _, Do = firstDescentAndPoi(true)
	for _, activity in { "descent", "exploration" } do
		local n = okResults(Dn, activity)[1].res.granted
		local o = okResults(Do, activity)[1].res.granted
		local paid = okResults(Do, activity)[1].res.detail.amounts
		H.ok(o.xp == math.floor(paid.xp * 2), activity .. " XP x2 : " .. tostring(o.xp) .. " / " .. tostring(paid.xp))
		H.ok(o.coins > n.coins, activity .. " pièces augmentées")
		H.ok(o.coins <= reasons[activity].maxPerGrant.coins, activity .. " plafond pièces")
		H.ok(o.xp <= reasons[activity].maxPerGrant.xp, activity .. " plafond XP")
	end
end)

H.test("Double progression : plafond journalier dur atteint -> 0 pièce d'activité, compteur jamais dépassé", function()
	local W, D = firstDescentAndPoi(true, EconomyConfig.AntiFarm.dailyCoinHardCap)
	H.eq(#okResults(D, "descent"), 1)
	H.ok(W.store.p.economy.daily.coins <= EconomyConfig.AntiFarm.dailyCoinHardCap, "compteur journalier")
	local activityCoins = 0
	for _, e in W.store.p.economy.journal do
		if (e.reason == "descent" or e.reason == "exploration") and e.got then
			activityCoins += e.got.coins or 0
		end
	end
	H.eq(activityCoins, 0, "pièces d'activité au-delà du plafond dur")
end)

H.test("Double progression : jamais appliqué aux autres activités (race)", function()
	local W = newWorld({ owner = true })
	local r = W.P.reportActivity(W.player, {
		activity = "race",
		difficulty = 1,
		factor = 1,
		result = "win",
		content = "t1:classic",
		durationSec = 60,
	})
	H.ok(r.ok)
	H.eq(r.granted.xp, r.detail.amounts.xp, "XP course non multipliée")
end)

----------------------------------------------------------------------------------------------------
-- 3. Tutoriel
----------------------------------------------------------------------------------------------------
-- Prime : « done » (client) ET action réelle observée côté serveur (première récompense d'activité versée).
local function realAction(W)
	return W.P.reportActivity(W.player, {
		activity = "race",
		difficulty = 0,
		factor = 0,
		result = "finish",
		content = "t1:classic",
		durationSec = 60,
		txId = "race:tuto:" .. tostring(W.clock.t),
	})
end

H.test("tutoriel : done puis une action réelle -> prime onboarding une fois (150 pièces, 60 XP)", function()
	local W = newWorld()
	W.P.onTutorialState(W.player, "active")
	W.P.onTutorialState(W.player, "done")
	H.eq(reasonCount(W, "onboarding"), 0, "done seul : rien")
	H.ok(realAction(W).ok)
	H.eq(reasonCount(W, "onboarding"), 1)
	H.eq(W.data.progression.tutorialRewarded, true)
end)

H.test("tutoriel : done sans jouer, même longtemps après -> rien", function()
	local W = newWorld()
	W.P.onTutorialState(W.player, "active")
	W.clock.t += 3600
	W.P.onTutorialState(W.player, "done")
	H.eq(reasonCount(W, "onboarding"), 0)
	H.eq(W.data.progression.tutorialRewarded, nil)
end)

H.test("tutoriel : action avant done -> prime au done ; skipped, répétitions, reconnexion -> jamais deux fois", function()
	local W = newWorld()
	W.P.onTutorialState(W.player, "skipped")
	H.ok(realAction(W).ok)
	H.eq(reasonCount(W, "onboarding"), 0, "skipped : rien")
	W.P.onTutorialState(W.player, "done")
	W.P.onTutorialState(W.player, "done")
	W.P = W.loadProgression() -- reconnexion (nouveau serveur, mêmes données)
	W.P.onTutorialState(W.player, "done")
	H.eq(reasonCount(W, "onboarding"), 1, "appels grant onboarding")
end)

H.test("tutoriel : drapeau perdu mais txId mémorisé -> grant dupliqué, pièces versées une fois", function()
	local W = newWorld()
	H.ok(realAction(W).ok)
	W.P.onTutorialState(W.player, "done")
	local coins = W.store.p.wallet.coins
	W.data.progression.tutorialRewarded = nil
	W.P.onTutorialState(W.player, "done")
	H.eq(W.store.p.wallet.coins, coins)
end)

H.test("tutoriel : grant en échec -> pas de drapeau, réessai à la prochaine action ou au done suivant", function()
	local W = newWorld({ fail = { onboarding = 1 } })
	H.ok(realAction(W).ok)
	W.P.onTutorialState(W.player, "done")
	H.eq(W.data.progression.tutorialRewarded, nil)
	W.P.onTutorialState(W.player, "done")
	H.eq(W.data.progression.tutorialRewarded, true)
end)

H.test("tutoriel : deux done simultanés (grant qui cède) -> une seule prime", function()
	local W
	W = newWorld({
		grantHook = function(reason)
			if reason == "onboarding" then
				coroutine.yield()
			end
		end,
	})
	H.ok(realAction(W).ok)
	local a = coroutine.create(W.P.onTutorialState)
	local b = coroutine.create(W.P.onTutorialState)
	coroutine.resume(a, W.player, "done")
	coroutine.resume(b, W.player, "done")
	coroutine.resume(a)
	coroutine.resume(b)
	H.eq(reasonCount(W, "onboarding"), 2, "deux tentatives, une seule prime créditée")
	local onboarding = 0
	for _, e in W.store.p.economy.journal do
		if e.reason == "onboarding" then
			onboarding += 1
		end
	end
	H.eq(onboarding, 1, "une seule entrée de journal")
end)

----------------------------------------------------------------------------------------------------
-- 4. Saison
----------------------------------------------------------------------------------------------------
H.test("saison : onActivity après versement réussi (descente 4, exploration 10)", function()
	local W = newWorld()
	local D = loadDescent(W)
	D.descend()
	D.visitPoi()
	H.eq(#W.season, 2)
	H.eq(W.season[1].key, "descent")
	H.eq(W.season[1].added, SeasonConfig.PointsByActivity.descent)
	H.eq(W.season[2].key, "exploration")
	H.eq(W.data.progression.season.points, SeasonConfig.PointsByActivity.descent + SeasonConfig.PointsByActivity.exploration)
end)

H.test("saison : rien si versement en échec, txId rejoué (duplicate) ou rien à verser", function()
	local W = newWorld({ fail = { descent = 1 } })
	local r = {
		activity = "descent",
		difficulty = 0.3,
		factor = 0,
		result = "finish",
		content = "descent:x",
		durationSec = 30,
		txId = "descent:x:42:1",
	}
	H.eq(W.P.reportActivity(W.player, r).ok, false)
	H.eq(#W.season, 0, "échec")
	H.ok(W.P.reportActivity(W.player, r).ok)
	H.eq(#W.season, 1, "réussi")
	local dup = W.P.reportActivity(W.player, r)
	H.eq(dup.duplicate, true)
	H.eq(#W.season, 1, "duplicate")
	local poi = {
		activity = "exploration",
		difficulty = 0.5,
		factor = 0,
		result = "finish",
		content = "poi:a",
		durationSec = 20,
		txId = "poi:a:42",
	}
	H.ok(W.P.reportActivity(W.player, poi).ok)
	poi.txId = "poi:a:42:bis"
	local again = W.P.reportActivity(W.player, poi)
	H.eq(again.skipped, "nothing_to_grant")
	H.eq(#W.season, 2, "exploration déjà versée : pas de points")
end)

H.test("saison : plafond journalier (300) puis remise à zéro le jour UTC suivant", function()
	local W = newWorld()
	local total = 0
	for _ = 1, 40 do
		total += W.Season.onActivity(W.player, "race")
	end
	H.eq(total, SeasonConfig.DailyPointsCap)
	H.eq(W.Season.onActivity(W.player, "descent"), 0, "plafond atteint")
	W.clock.t += 86400
	H.eq(W.Season.onActivity(W.player, "descent"), SeasonConfig.PointsByActivity.descent, "jour suivant")
end)

H.test("saison : plafond presque atteint (298) -> descente n'ajoute que 2 points ; onActivity qui lève n'annule pas le versement", function()
	local W = newWorld()
	W.data.progression.season = { id = SeasonConfig.Current.id, points = 298, day = math.floor(W.clock.t / 86400), dayPoints = 298 }
	local D = loadDescent(W)
	D.descend()
	H.eq(W.season[1].added, 2)
	local W2 = newWorld()
	W2.seasonSpy.onActivity = function()
		error("boutique indisponible")
	end
	local D2 = loadDescent(W2)
	D2.descend()
	H.eq(#okResults(D2, "descent"), 1, "versement conservé")
end)

H.test("saison : mission quotidienne/hebdomadaire -> seasonPoints mission_* (statique, Missions.claim)", function()
	local src = fs.readFile(ROOT .. "/ServerScriptService/Missions/init.luau")
	H.ok(src:find('seasonPoints(player, "mission_" .. def.kind)', 1, true) ~= nil)
	H.eq(SeasonConfig.PointsByActivity.mission_daily, 25)
end)

H.finish("qa_descent")
