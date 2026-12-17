-- Événements en direct : LiveCore (pur) et service Live réel chargé sous Lune avec environnement simulé.
local H = require("./lib/harness")
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local LiveEvents = require("../src/ReplicatedStorage/Config/LiveEvents")
local Economy = require("../src/ReplicatedStorage/Config/Economy")
local Products = require("../src/ReplicatedStorage/Config/Products")
local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")
local Core = require("../src/ServerScriptService/Live/LiveCore")
local BoardStore = require("../src/ServerScriptService/Live/LiveBoardStore")
local ReasonTable = require("../src/ServerScriptService/Economy/ReasonTable")
local Rewards = require("../src/ReplicatedStorage/Config/Rewards")

local DAY = 86400
-- Repères réels : lundi 1er janvier 2024 00:00 UTC ; samedi 6 janvier 2024 00:00 UTC.
local MON = 1704067200
local SAT = MON + 5 * DAY

H.test("calendrier : jours ISO et semaines commencent le lundi", function()
	H.eq(Core.isoWeekday(0), 4, "1970-01-01 est un jeudi")
	H.eq(Core.isoWeekday(Core.utcDay(MON)), 1, "lundi")
	H.eq(Core.isoWeekday(Core.utcDay(SAT)), 6, "samedi")
	H.eq(Core.weekIndex(Core.utcDay(MON)), Core.weekIndex(Core.utcDay(MON + 6 * DAY + 86399)), "même semaine du lundi au dimanche")
	H.eq(Core.weekIndex(Core.utcDay(MON + 7 * DAY)), Core.weekIndex(Core.utcDay(MON)) + 1, "semaine suivante")
end)

H.test("week-end double XP : fenêtres réelles samedi 00:00 à lundi 00:00 UTC", function()
	local cfg = LiveEvents.XpWeekend
	local fri = Core.xpWeekend(cfg, SAT - 1)
	H.ok(not fri.active and fri.startAt == SAT and fri.endAt == SAT + 2 * DAY, "vendredi 23:59:59 : pas actif, dates réelles")
	H.ok(Core.xpWeekend(cfg, SAT).active, "samedi 00:00 actif")
	H.ok(Core.xpWeekend(cfg, SAT + 2 * DAY - 1).active, "dimanche 23:59:59 actif")
	local mon = Core.xpWeekend(cfg, SAT + 2 * DAY)
	H.ok(not mon.active and mon.startAt == SAT + 7 * DAY, "lundi 00:00 : terminé, prochain week-end dans 5 jours")
	H.eq(Core.xpWeekend({ enabled = false }, SAT), nil, "désactivé : aucune fenêtre inventée")
end)

H.test("multiplicateur : XP seulement, additif avec les passes, borné par Economy.MaxMultiplier", function()
	local we = { active = true, multiplier = 2 }
	H.eq(Core.combine("xp", 1, we, Economy.MaxMultiplier), 2, "XP x2 sans passe")
	H.eq(Core.combine("coins", 1, we, Economy.MaxMultiplier), 1, "jamais les pièces")
	H.eq(Core.combine("xp", 2, we, Economy.MaxMultiplier), 3, "passe x2 + événement x2 = 3 (additif, pas 4)")
	H.eq(Core.combine("xp", 3, we, Economy.MaxMultiplier), Economy.MaxMultiplier, "borné")
	H.eq(Core.combine("xp", 1, { active = false, multiplier = 2 }, Economy.MaxMultiplier), 1, "hors fenêtre")
	H.eq(Core.combine("xp", 0 / 0, we, Economy.MaxMultiplier), 2, "passe NaN ignorée")
	H.eq(Core.combine("coins", 2, we, Economy.MaxMultiplier), 2, "la passe de pièces garde sa règle")
	H.ok(LiveEvents.XpWeekend.xpMultiplier <= Economy.MaxMultiplier, "config bornée")
end)

local tracks = {
	{ id = "verte_b", difficulty = "green" },
	{ id = "bleue_a", difficulty = "blue" },
	{ id = "park", difficulty = "snowpark" },
	{ id = "dev", difficulty = "blue", devOnly = true },
	{ id = "verte_a", difficulty = "green" },
}

H.test("pistes éligibles : triées, sans snowpark ni pistes de développement", function()
	local pool = Core.trackPool(tracks, LiveEvents.ExcludedDifficulties)
	H.eq(table.concat(pool, ","), "bleue_a,verte_a,verte_b")
	H.eq(#Core.trackPool({}, {}), 0)
	H.eq(Core.dailyChallenge({}, MON), nil, "aucune piste : pas de défi")
	H.eq(Core.weeklyRace({}, MON), nil)
end)

H.test("défi quotidien : déterministe, tourne sur toutes les pistes, change à minuit UTC", function()
	local pool = Core.trackPool(tracks, LiveEvents.ExcludedDifficulties)
	local seen = {}
	for d = 0, 5 do
		local c = Core.dailyChallenge(pool, MON + d * DAY)
		seen[c.trackId] = true
		H.eq(Core.dailyChallenge(pool, MON + d * DAY + 80000).trackId, c.trackId, "même piste toute la journée")
		H.eq(c.endsAt, (c.day + 1) * DAY)
	end
	H.eq(#pool, 3)
	local n = 0
	for _ in seen do
		n += 1
	end
	H.eq(n, 3, "toutes les pistes passent")
	H.ok(Core.dailyChallenge(pool, MON).trackId ~= Core.dailyChallenge(pool, MON + DAY).trackId, "change le lendemain")
end)

H.test("course hebdomadaire : une piste par semaine du lundi au lundi", function()
	local pool = Core.trackPool(tracks, LiveEvents.ExcludedDifficulties)
	local w = Core.weeklyRace(pool, MON + 3 * DAY)
	H.eq(w.startsAt, MON)
	H.eq(w.endsAt, MON + 7 * DAY)
	H.eq(Core.weeklyRace(pool, MON + 7 * DAY - 1).trackId, w.trackId, "stable toute la semaine")
	H.eq(Core.weeklyRace(pool, MON + 7 * DAY).week, w.week + 1)
end)

local pool = Core.trackPool(tracks, LiveEvents.ExcludedDifficulties)
local NOW = MON + 2 * DAY + 3600

H.test("défi : seule la piste du jour compte, une fois ; réclamation une seule fois, txId stable", function()
	local daily, weekly = Core.dailyChallenge(pool, NOW), Core.weeklyRace(pool, NOW)
	local st = Core.normalize({})
	local other = if daily.trackId == "verte_a" then "verte_b" else "verte_a"
	H.eq(Core.onEvent(LiveEvents, st, daily, weekly, "descent_finished", { trackId = other }).dailyDone, false, "mauvaise piste")
	H.eq(select(2, Core.canClaim("daily", st, daily, weekly, 9)), "not_done")
	H.eq(Core.onEvent(LiveEvents, st, daily, weekly, "descent_finished", { trackId = daily.trackId }).dailyDone, true)
	H.eq(Core.onEvent(LiveEvents, st, daily, weekly, "descent_finished", { trackId = daily.trackId }).dailyDone, false, "une seule fois")
	H.eq(Core.onEvent(LiveEvents, st, daily, weekly, "lift_ridden", { trackId = daily.trackId }).dailyDone, false, "événement non éligible")
	local ok, _, key, tx = Core.canClaim("daily", st, daily, weekly, 9)
	H.ok(ok and key == "dailyChallenge" and tx == string.format("live:daily:%d:9", daily.day), "réclamable")
	Core.markClaimed("daily", st)
	H.eq(select(2, Core.canClaim("daily", st, daily, weekly, 9)), "claimed")
	-- lendemain : état remis à zéro, réclamable à nouveau seulement après le nouveau défi
	local d2, w2 = Core.dailyChallenge(pool, NOW + DAY), Core.weeklyRace(pool, NOW + DAY)
	H.eq(select(2, Core.canClaim("daily", st, d2, w2, 9)), "not_done", "nouveau jour, nouvel état")
end)

H.test("course hebdomadaire : meilleur temps validé seulement, temps hostiles refusés", function()
	local daily, weekly = Core.dailyChallenge(pool, NOW), Core.weeklyRace(pool, NOW)
	local st = Core.normalize({})
	local function ev(t, track)
		return Core.onEvent(LiveEvents, st, daily, weekly, "race_finished", { trackId = track or weekly.trackId, durationSec = t })
	end
	for _, bad in { 0, -3, 1, 4.99, 3601, 1e12, 0 / 0, math.huge, "30", true } do
		H.eq(ev(bad :: any).weeklyBest, nil, "refusé " .. tostring(bad))
	end
	H.eq(ev(40, "autre_piste").weeklyBest, nil, "autre piste")
	H.eq(ev(60.0004).weeklyBest, 60, "premier temps (arrondi à la milliseconde)")
	H.eq(ev(70).weeklyBest, nil, "plus lent : ignoré")
	H.eq(ev(55.5).weeklyBest, 55.5, "plus rapide : amélioré")
	H.eq(st.weekly.best, 55.5)
	local d2, w2 = Core.dailyChallenge(pool, NOW + 7 * DAY), Core.weeklyRace(pool, NOW + 7 * DAY)
	local later = { daily = table.clone(st.daily), weekly = table.clone(st.weekly) }
	H.eq(select(2, Core.canClaim("weekly", later, d2, w2, 9)), "not_done", "semaine suivante : remise à zéro")
	local ok, _, key, tx = Core.canClaim("weekly", st, daily, weekly, 9)
	H.ok(ok and key == "weeklyRace" and tx == string.format("live:weekly:%d:9", weekly.week), "réclamable")
	Core.markClaimed("weekly", st)
	H.eq(select(2, Core.canClaim("weekly", st, daily, weekly, 9)), "claimed")
	H.eq(select(2, Core.canClaim("autre" :: any, st, daily, weekly, 9)), "bad_kind")
end)

H.test("classement : meilleur temps par joueur, tri stable, borné, rang", function()
	local b = {}
	b = Core.boardInsert(b, 1, 50, 3)
	b = Core.boardInsert(b, 2, 40, 3)
	b = Core.boardInsert(b, 3, 40, 3)
	H.eq(b[1].userId, 2, "égalité : plus petit identifiant d'abord")
	b = Core.boardInsert(b, 1, 60, 3)
	H.eq(Core.rankOf(b, 1), 3, "un temps plus lent ne remplace pas")
	H.eq(b[3].seconds, 50)
	b = Core.boardInsert(b, 4, 10, 3)
	H.eq(#b, 3, "borné")
	H.eq(Core.rankOf(b, 1), nil, "dernier évincé")
	H.eq(b[1].userId, 4)
end)

H.test("profil ancien ou altéré : état normalisé sans erreur", function()
	local st = { daily = "x", weekly = { best = -5, week = 0 / 0, trackId = 12, claimed = "oui" } }
	Core.normalize(st)
	H.ok(st.weekly.best == nil and st.weekly.week == nil and st.weekly.trackId == nil and st.weekly.claimed == false)
	H.ok(type(st.daily) == "table" and st.daily.done == false)
	Core.sync(Core.normalize({}), nil, nil) -- sans défi ni course : aucune erreur
end)

H.test("économie : montants en direct bornés, raisons déclarées, hors plafond journalier", function()
	local reasons = ReasonTable.build(Economy, Rewards, Products)
	for _, r in { "live_daily", "live_weekly" } do
		local rule = reasons[r]
		H.ok(rule ~= nil and rule.exemptDailyCap == true, r)
	end
	local d, w = Economy.LiveRewards.dailyChallenge, Economy.LiveRewards.weeklyRace
	H.ok(d.coins > 0 and w.coins > d.coins and d.coins <= 400, "montants quotidiens modestes")
	H.eq(reasons.live_daily.maxPerGrant.coins, d.coins)
	H.eq(reasons.live_weekly.maxPerGrant.xp, w.xp)
end)

H.test("remotes déclarées", function()
	local N = Defs.Names
	local r = Defs.Definitions[N.RequestLive]
	H.ok(r.kind == "Function" and r.direction == "c2s" and #r.args == 0 and r.rate ~= nil, "RequestLive")
	local c = Defs.Definitions[N.ClaimLive]
	H.ok(c.kind == "Function" and c.args[1].enum ~= nil and #c.args[1].enum == 2 and c.rate ~= nil, "ClaimLive")
	H.eq(Defs.Definitions[N.LiveReady].direction, "s2c")
end)

----------------------------------------------------------------------------------------------------
-- Service Roblox réel (Live/init.luau), environnement simulé
----------------------------------------------------------------------------------------------------
local function copy(t)
	if type(t) ~= "table" then
		return t
	end
	local o = {}
	for k, v in t do
		o[k] = copy(v)
	end
	return o
end

local function loadLive(opts)
	opts = opts or {}
	local clock = { t = opts.t or NOW }
	local function node(mod)
		return { __mod = mod }
	end
	local tracksFake = {
		list = function()
			return tracks
		end,
		get = function(id)
			for _, t in tracks do
				if t.id == id then
					return t
				end
			end
			return nil
		end,
	}
	local RS = {
		Config = { LiveEvents = node(LiveEvents), Economy = node(Economy), Tracks = node(tracksFake) },
		Remotes = { Definitions = node(Defs) },
	}
	local stores = {}
	local env = {
		Enum = { DataStoreRequestType = { SetIncrementSortedAsync = "set", GetSortedAsync = "get" } },
		game = {
			BindToClose = function() end,
			GetService = function(_, name)
				if name == "DataStoreService" then
					return {
						GetRequestBudgetForRequestType = function()
							return 100
						end,
						GetOrderedDataStore = function(_, n)
							stores[n] = stores[n] or { data = {} }
							local s = stores[n]
							return {
								UpdateAsync = function(_, key, fn)
									s.data[key] = fn(s.data[key])
								end,
								GetSortedAsync = function()
									local list = {}
									for k, v in s.data do
										table.insert(list, { key = k, value = v })
									end
									table.sort(list, function(a, b)
										return a.value < b.value
									end)
									return {
										GetCurrentPage = function()
											return list
										end,
									}
								end,
							}
						end,
					}
				elseif name == "Players" then
					return {
						GetPlayerByUserId = function()
							return nil
						end,
						GetNameFromUserIdAsync = function(_, id)
							return "joueur" .. id
						end,
					}
				end
				return RS
			end,
		},
		os = {
			time = function()
				return clock.t
			end,
			clock = os.clock,
		},
		task = {
			spawn = function(fn, ...)
				fn(...)
			end,
			wait = function() end,
		},
		script = { LiveCore = node(Core), LiveBoardStore = node(BoardStore) },
		require = function(n)
			return n.__mod
		end,
		warn = function() end,
		pcall = pcall,
	}
	local src = fs.readFile("src/ServerScriptService/Live/init.luau")
	local Live = luau.load(src, { debugName = "Live", environment = env })()
	local perPlayer = {}
	local grants, fired, handlers = {}, {}, {}
	local function dataOf(p)
		perPlayer[p.UserId] = perPlayer[p.UserId] or { progression = {} }
		return perPlayer[p.UserId]
	end
	local seenTx = {}
	Live.init({
		playerData = {
			isLoaded = function()
				return true
			end,
			get = function(p, name)
				return copy(dataOf(p)[name])
			end,
			update = function(p, name, fn)
				local d = dataOf(p)
				d[name] = d[name] or {}
				fn(d[name])
				return true
			end,
		},
		economy = {
			grant = function(_, reason, amounts, o)
				if opts.failGrant then
					return { ok = false, err = "boom" }
				end
				if seenTx[o.txId] then
					return { ok = true, duplicate = true }
				end
				seenTx[o.txId] = true
				table.insert(grants, { reason = reason, amounts = amounts, txId = o.txId })
				return { ok = true }
			end,
		},
		router = {
			onInvoke = function(name, fn)
				handlers[name] = fn
			end,
			fire = function(name, _, payload)
				table.insert(fired, { name = name, payload = payload })
			end,
		},
	})
	return Live, perPlayer, grants, fired, handlers, clock, stores
end

local function player(id)
	return { UserId = id, Parent = {} }
end

H.test("service : défi du jour terminé -> LiveReady ; réclamation versée une fois (ClaimLive renvoie UNE table)", function()
	local Live, _, grants, fired, handlers = loadLive()
	local p = player(11)
	local daily = Core.dailyChallenge(pool, NOW)
	Live.report(p, "descent_finished", { trackId = daily.trackId })
	H.eq(#fired, 1)
	H.eq(fired[1].name, "LiveReady")
	local r1 = handlers.ClaimLive(p, "daily")
	H.ok(type(r1) == "table" and r1.ok == true and r1.granted.coins == Economy.LiveRewards.dailyChallenge.coins, "versé")
	H.eq(grants[1].reason, "live_daily")
	local r2 = handlers.ClaimLive(p, "daily")
	H.ok(r2.ok == false and r2.reason == "claimed", "deuxième réclamation refusée")
	H.eq(#grants, 1, "un seul versement")
	for _, bad in { "weekly", "x" } do
		local r = handlers.ClaimLive(p, bad)
		H.ok(r.ok == false, "refusé " .. bad)
	end
end)

H.test("service : échec du versement -> rien de marqué, réessayable", function()
	local fail = { failGrant = true }
	local Live, _, _, _, handlers = loadLive(fail)
	local p = player(12)
	Live.report(p, "descent_finished", { trackId = Core.dailyChallenge(pool, NOW).trackId })
	local r = handlers.ClaimLive(p, "daily")
	H.ok(r.ok == false and r.reason == "grant_failed", "échec signalé")
	fail.failGrant = false -- la table `opts` est lue à chaque appel : le versement fonctionne ensuite
	H.ok(handlers.ClaimLive(p, "daily").ok, "réessai accepté")
end)

H.test("service : course hebdomadaire -> classement partagé, rang, vue complète", function()
	local Live, _, _, _, handlers, _, stores = loadLive()
	local weekly = Core.weeklyRace(pool, NOW)
	Live.report(player(21), "race_finished", { trackId = weekly.trackId, durationSec = 70 })
	Live.report(player(22), "race_finished", { trackId = weekly.trackId, durationSec = 55 })
	Live.report(player(21), "race_finished", { trackId = weekly.trackId, durationSec = 65 })
	local view = handlers.RequestLive(player(21))
	H.eq(view.weekly.trackId, weekly.trackId)
	H.eq(view.weekly.best, 65)
	H.eq(#view.weekly.board, 2)
	H.eq(view.weekly.board[1].name, "joueur22")
	H.eq(view.weekly.rank, 2)
	H.ok(view.daily ~= nil and view.xpWeekend ~= nil and view.now == NOW, "vue complète")
	local n = 0
	for _ in stores do
		n += 1
	end
	H.eq(n, 1, "un magasin ordonné par semaine et par piste")
	H.ok(handlers.ClaimLive(player(21), "weekly").ok, "participation réclamable")
	H.eq(handlers.ClaimLive(player(21), "weekly").reason, "claimed")
end)

H.test("service : temps plus rapide que le seuil de durée minimale de la piste refusé", function()
	-- temps d'or 100 s : seuil = Economy.minRunSecondsFor(100) = 20 s ; 12 s est refusé, 25 s accepté
	for _, t in tracks do
		t.race = { parTime = { fast = 100 } }
	end
	local Live, _, _, _, handlers = loadLive()
	local weekly = Core.weeklyRace(pool, NOW)
	Live.report(player(31), "race_finished", { trackId = weekly.trackId, durationSec = 12 })
	H.eq(handlers.RequestLive(player(31)).weekly.best, nil, "trop rapide : refusé")
	Live.report(player(31), "race_finished", { trackId = weekly.trackId, durationSec = 25 })
	H.eq(handlers.RequestLive(player(31)).weekly.best, 25)
	for _, t in tracks do
		t.race = nil
	end
end)

H.test("service : multiplicateur week-end appliqué à l'XP seulement, et hors week-end rien", function()
	local weekday = loadLive({ t = MON + 2 * DAY })
	-- signature réelle (Progression) : multiplier(player, currency, activity)
	local P = { UserId = 1 }
	local m1 = weekday.wrapMultiplier(function(player, currency)
		assert(player == P, "le joueur est transmis au multiplicateur des passes")
		return if currency == "xp" then 2 else 1
	end)
	H.eq(m1(P, "xp", "race"), 2, "mercredi : passe seule")
	local weekend = loadLive({ t = SAT + 3600 })
	local m2 = weekend.wrapMultiplier(function(_player, currency)
		return if currency == "xp" then 2 else 1
	end)
	H.eq(m2(P, "xp", "race"), 3, "samedi : passe + événement (additif)")
	H.eq(m2(P, "coins", "race"), 1, "pièces inchangées")
	local m3 = weekend.wrapMultiplier(nil)
	H.eq(m3(P, "xp", "descent"), 2, "sans passe : x2 pour tous")
end)

H.finish("live")
