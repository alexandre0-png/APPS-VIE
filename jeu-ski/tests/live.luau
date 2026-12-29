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
local Items = require("../src/ReplicatedStorage/Config/Items")
local Season = require("../src/ReplicatedStorage/Config/Season")
local Sim = require("../tools/lib/simcore")
local LiveBudget = require("../tools/lib/livebudget")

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
	H.ok(c.kind == "Function" and c.args[1].enum ~= nil and #c.args[1].enum == 3 and c.rate ~= nil, "ClaimLive")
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
	local clock = { t = opts.t or NOW, m = 1000 } -- t : os.time ; m : os.clock (monotone, avancé par les tests)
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
		Config = {
			LiveEvents = node(LiveEvents),
			Economy = node(Economy),
			Tracks = node(tracksFake),
			Progression = node(require("../src/ReplicatedStorage/Config/Progression")),
		},
		Remotes = { Definitions = node(Defs) },
	}
	local stores = {}
	local env = {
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
									if opts.failRead then
										error("lecture refusée (simulée)")
									end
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
			clock = function()
				return clock.m
			end,
		},
		task = {
			spawn = function(fn, ...)
				fn(...)
			end,
			wait = function() end,
		},
		script = {
			LiveCore = node(Core),
			LiveBoardStore = node(BoardStore),
			Parent = {
				DataStoreBudget = node({
					orderedWrite = function()
						return 100
					end,
					takeList = function()
						return true
					end,
				}),
				Progression = { Access = node(require("../src/ServerScriptService/Progression/Access")) },
			},
		},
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
	local inv = { owned = {}, log = {} }
	Live.init({
		playerData = {
			isLoaded = function(p)
				return not (opts.unloaded and opts.unloaded[p.UserId])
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
		inventory = if opts.noInventory
			then nil
			else {
				grant = function(p, id)
					if opts.failItem then
						return false, "boom"
					end
					if opts.onItemGrant then
						opts.onItemGrant(p, id)
					end
					inv.owned[p.UserId] = inv.owned[p.UserId] or {}
					table.insert(inv.log, { uid = p.UserId, id = id })
					local had = inv.owned[p.UserId][id]
					inv.owned[p.UserId][id] = true
					return true, if had then "owned" else "added"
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
	return Live, perPlayer, grants, fired, handlers, clock, stores, inv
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

----------------------------------------------------------------------------------------------------
-- Récompense de rang de la semaine écoulée
----------------------------------------------------------------------------------------------------
local RANK = LiveEvents.WeeklyRank

H.test("rang : étiquette ISO 8601 des semaines (années à 53 semaines, début et fin d'année)", function()
	local function label(y, m, d)
		return Core.isoLabel(Core.weekIndex(math.floor(os.time({ year = y, month = m, day = d, hour = 12 }) / DAY)))
	end
	H.eq(label(2026, 12, 17), "2026-W51")
	H.eq(label(2021, 1, 3), "2020-W53", "dimanche 3 janvier 2021 : encore la semaine 53 de 2020")
	H.eq(label(2024, 12, 30), "2025-W01", "lundi 30 décembre 2024 : semaine 1 de 2025")
	H.eq(label(2026, 12, 28), "2026-W53", "2026 compte 53 semaines")
	H.eq(label(2024, 1, 1), "2024-W01")
	H.eq(Core.rankTxId(Core.weekIndex(Core.utcDay(MON)), 42), "semaine-2024-W01-42", "txId = semaine-<iso>-<userId>")
	H.eq(Core.weekEnd(Core.weekIndex(Core.utcDay(MON))) - Core.weekStart(Core.weekIndex(Core.utcDay(MON))), 7 * DAY)
	H.eq(Core.weekStart(Core.weekIndex(Core.utcDay(MON))), MON, "début = lundi 00:00 UTC")
end)

H.test("rang : config cohérente (pièces décroissantes et modestes, cosmétiques seulement pour le top 3, aucun XP, aucun hasard)", function()
	local amounts = Economy.LiveRewards.weeklyRank
	local last = math.huge
	for _, tier in RANK.tiers do
		local a = amounts[tier.id]
		H.ok(a ~= nil and a.coins > 0 and a.coins <= last, "pièces décroissantes : " .. tier.id)
		H.eq(a.xp, nil, tier.id .. " : aucun XP")
		H.ok(a.coins <= Economy.LiveRewards.weeklyRace.coins, tier.id .. " : modeste (<= participation à la course)")
		last = a.coins
		for _, id in tier.items do
			local it = Items.byId(id)
			H.ok(it ~= nil and it.source == "reward" and (it.slot == "title" or it.slot == "badge"), id .. " : titre ou badge de source reward")
		end
		H.ok(tier.maxRank == nil or tier.maxRank >= 1, tier.id .. " : borne")
	end
	H.eq(RANK.tiers[#RANK.tiers].maxRank, nil, "dernier palier = participation (sans borne)")
	for _, tier in RANK.tiers do
		if tier.maxRank == nil or tier.maxRank > 3 then
			H.eq(#tier.items, 0, tier.id .. " : pas d'objet au-delà du top 3")
		end
	end
	H.ok(#RANK.tiers[1].items >= 1 and #RANK.tiers[2].items >= 1, "top 1 et top 3 reçoivent un cosmétique")
	local reasons = ReasonTable.build(Economy, Rewards, Products)
	H.ok(reasons.live_rank ~= nil and reasons.live_rank.exemptDailyCap == true, "raison live_rank déclarée")
	H.eq(reasons.live_rank.maxPerGrant.coins, amounts.top1.coins, "plafond par versement = plus forte récompense")
	H.eq(reasons.live_rank.maxPerGrant.xp, nil, "aucun XP")
end)

H.test("rang : palier selon le rang (1, 3, 10, participation), valeurs hostiles = participation", function()
	local function tierOf(r)
		return Core.rankTier(RANK, r).id
	end
	H.eq(tierOf(1), "top1")
	H.eq(tierOf(2), "top3")
	H.eq(tierOf(3), "top3")
	H.eq(tierOf(4), "top10")
	H.eq(tierOf(10), "top10")
	H.eq(tierOf(11), "participation")
	H.eq(tierOf(20), "participation")
	H.eq(tierOf(nil), "participation", "hors classement")
	H.eq(tierOf(0), "participation")
	H.eq(tierOf(-4), "participation")
	H.eq(tierOf(0 / 0), "participation")
end)

H.test("rang : la semaine écoulée est archivée au changement de semaine (participants seulement), sans perte", function()
	local d1, w1 = Core.dailyChallenge(pool, NOW), Core.weeklyRace(pool, NOW)
	local d2, w2 = Core.dailyChallenge(pool, NOW + 7 * DAY), Core.weeklyRace(pool, NOW + 7 * DAY)
	local st = Core.normalize({})
	Core.sync(st, d1, w1)
	Core.sync(st, d2, w2)
	H.eq(#st.past, 0, "sans temps : rien à archiver")
	local st2 = Core.normalize({})
	Core.onEvent(LiveEvents, st2, d1, w1, "race_finished", { trackId = w1.trackId, durationSec = 61 })
	Core.sync(st2, d2, w2)
	H.eq(#st2.past, 1)
	H.ok(st2.past[1].week == w1.week and st2.past[1].trackId == w1.trackId and st2.past[1].best == 61 and st2.past[1].claimed == false and st2.past[1].rank == nil, "entrée de la semaine terminée")
	Core.sync(st2, d2, w2)
	H.eq(#st2.past, 1, "idempotent : pas de doublon")
	-- deux semaines sautées : l'ancienne reste, jamais d'expiration
	local d4, w4 = Core.dailyChallenge(pool, NOW + 28 * DAY), Core.weeklyRace(pool, NOW + 28 * DAY)
	Core.sync(st2, d4, w4)
	H.eq(#st2.past, 1)
	H.eq(st2.past[1].week, w1.week, "conservée sans expiration")
	-- même semaine, piste modifiée (liste de pistes changée) : pas d'archive, pas d'erreur
	local st3 = Core.normalize({})
	Core.onEvent(LiveEvents, st3, d1, w1, "race_finished", { trackId = w1.trackId, durationSec = 61 })
	Core.sync(st3, d1, { week = w1.week, trackId = "autre", startsAt = w1.startsAt, endsAt = w1.endsAt })
	H.eq(#st3.past, 0)
end)

H.test("rang : états de la semaine à réclamer (aucune, rangs pas définitifs, prête), la plus ancienne d'abord", function()
	local st = Core.normalize({ past = {} })
	local e, status = Core.nextRank(RANK, st, NOW)
	H.ok(e == nil and status == "none")
	local w = Core.weekIndex(Core.utcDay(NOW))
	st.past = { { week = w - 1, trackId = "a", best = 60, claimed = false }, { week = w - 2, trackId = "b", best = 61, claimed = false } }
	Core.normalizePast(st)
	local endOfOldest = Core.weekEnd(w - 2)
	local e1, s1, at = Core.nextRank(RANK, st, endOfOldest + RANK.settleSeconds - 1)
	H.ok(e1.week == w - 2 and s1 == "settling" and at == endOfOldest + RANK.settleSeconds, "une seconde avant : pas définitif, date réelle fournie")
	local _, s2 = Core.nextRank(RANK, st, endOfOldest + RANK.settleSeconds)
	H.eq(s2, "ready")
	Core.markRankClaimed(st, w - 2, "b")
	local e3 = Core.nextRank(RANK, st, NOW)
	H.eq(e3.week, w - 1, "la suivante")
	H.eq(Core.pendingRankCount(st), 1)
	H.eq(select(2, Core.nextRank({ enabled = false, settleSeconds = 0, tiers = {} }, st, NOW)), "none", "désactivé : rien")
end)

H.test("rang : état altéré ou ancien profil normalisé (doublons, valeurs hostiles, borne, réclamées retirées d'abord)", function()
	local st = { past = "x" }
	Core.normalizePast(st)
	H.eq(#st.past, 0)
	local hostile = {
		past = {
			5,
			"a",
			{ week = 0 / 0, trackId = "t", best = 3 },
			{ week = 10, trackId = 5, best = 3 },
			{ week = 10, trackId = "t", best = -1 },
			{ week = 10, trackId = "t", best = 50, rank = 1e12 },
			{ week = 10, trackId = "t", best = 50 },
		},
	}
	Core.normalizePast(hostile)
	H.eq(#hostile.past, 1, "une entrée valide, sans doublon")
	H.eq(hostile.past[1].rank, nil, "rang hors bornes ignoré")
	local many = { past = {} }
	for i = 1, Core.MaxPast + 10 do
		table.insert(many.past, { week = i, trackId = "t", best = 50, claimed = i % 2 == 0 })
	end
	Core.normalizePast(many)
	H.eq(#many.past, Core.MaxPast, "borné")
	local unclaimed = 0
	for _, e in many.past do
		if not e.claimed then
			unclaimed += 1
		end
	end
	H.eq(unclaimed, (Core.MaxPast + 10) // 2, "les réclamées partent d'abord : aucune semaine non réclamée perdue")
	local src = { daily = {}, weekly = {}, past = { { week = 1, trackId = "t", best = 5, claimed = false } } }
	local cp = Core.copy(src)
	cp.past[1].rank = 3
	H.eq(src.past[1].rank, nil, "copie profonde : la vue ne modifie jamais le profil")
end)

H.test("rang : le classement confirmé n'existe qu'après une vraie lecture du magasin partagé", function()
	local reads = { fail = true, rows = { { userId = 7, ms = 61000 } } }
	local store = BoardStore.new({
		adapter = {
			write = function()
				return true
			end,
			read = function()
				if reads.fail then
					return nil
				end
				return reads.rows
			end,
		},
		clock = function()
			return reads.t or 0
		end,
		spawn = function(fn)
			fn()
		end,
		wait = function() end,
		insert = Core.boardInsert,
		boardSize = 20,
	})
	store:submit("B", 8, 50) -- soumission locale de CE serveur
	local rows, confirmed = store:confirmedRows("B")
	H.ok(not confirmed and rows[1].userId == 8, "lecture en échec : liste locale seulement, NON confirmée")
	reads.fail, reads.t = false, 500
	rows, confirmed = store:confirmedRows("B")
	H.ok(confirmed and #rows == 2 and rows[1].userId == 8 and rows[2].userId == 7, "lecture réussie : confirmé, fusionné avec la mémoire locale")
	reads.t = 500 + 60 * 2 + 1
	reads.fail = true
	local _, again = store:confirmedRows("B")
	H.ok(not again, "lecture ancienne (plus de 2 x cacheSeconds) : plus confirmé")
end)

local function tierBoard(Live, handlers, clock, weekly)
	-- 22 coureurs : rangs 1 à 22 (temps croissants), identifiants 101 à 122 ; le classement affiche 20 places
	for i = 1, 22 do
		Live.report(player(100 + i), "race_finished", { trackId = weekly.trackId, durationSec = 40 + i })
	end
	clock.t = Core.weekEnd(weekly.week) + RANK.settleSeconds + 5
	clock.m += 200 -- le cache de lecture du classement est périmé
	return handlers
end

H.test("service rang : top 1 / top 3 / top 10 / participation, versés une seule fois (txId semaine-<iso>-<userId>)", function()
	local Live, perPlayer, grants, _, handlers, clock, _, inv = loadLive()
	local weekly = Core.weeklyRace(pool, NOW)
	tierBoard(Live, handlers, clock, weekly)
	local amounts = Economy.LiveRewards.weeklyRank
	local expectations = {
		{ uid = 101, rank = 1, tier = "top1", items = 2 },
		{ uid = 103, rank = 3, tier = "top3", items = 1 },
		{ uid = 110, rank = 10, tier = "top10", items = 0 },
		{ uid = 115, rank = 15, tier = "participation", items = 0 },
		{ uid = 122, rank = nil, tier = "participation", items = 0 }, -- au-delà des 20 places : participation, rang inconnu
	}
	for _, x in expectations do
		local p = player(x.uid)
		local view = handlers.RequestLive(p)
		local lw = view.lastWeek
		H.ok(lw ~= nil and lw.status == "ready", x.uid .. " : prête")
		H.eq(lw.rank, x.rank, x.uid .. " : rang")
		H.eq(lw.tier, x.tier, x.uid .. " : palier")
		H.eq(lw.reward.coins, amounts[x.tier].coins, x.uid .. " : pièces annoncées")
		H.eq(#lw.reward.items, x.items, x.uid .. " : objets annoncés")
		H.eq(lw.week, weekly.week)
		H.eq(lw.best, 40 + (x.uid - 100))
		local before = #grants
		local r = handlers.ClaimLive(p, "rank")
		H.ok(r.ok == true and r.granted.coins == amounts[x.tier].coins and #r.granted.items == x.items and r.granted.rank == x.rank, x.uid .. " : versé")
		H.eq(#grants, before + 1)
		H.eq(grants[#grants].reason, "live_rank")
		H.eq(grants[#grants].txId, string.format("semaine-%s-%d", Core.isoLabel(weekly.week), x.uid))
		H.eq(grants[#grants].amounts.xp, nil, "aucun XP")
		-- deuxième réclamation : rien de plus
		local again = handlers.ClaimLive(p, "rank")
		H.ok(again.ok == false and again.reason == "no_rank", x.uid .. " : double réclamation refusée")
		H.eq(#grants, before + 1, x.uid .. " : un seul versement")
		H.eq(handlers.RequestLive(p).lastWeek, nil, x.uid .. " : plus rien à réclamer (état vide)")
	end
	H.eq(#inv.log, 3, "objets : 2 (top 1) + 1 (top 3) seulement")
	local owned101 = inv.owned[101]
	H.ok(owned101.badge_weekly_podium and owned101.title_weekly_champion, "top 1 : badge et titre")
	H.ok(inv.owned[103].badge_weekly_podium and not inv.owned[103].title_weekly_champion, "top 3 : badge seulement")
	H.eq(inv.owned[110], nil, "top 10 : aucun objet")
	-- l'état de la semaine est réclamé et conservé
	H.eq(perPlayer[101].progression.live.past[1].claimed, true)
	H.eq(perPlayer[101].progression.live.past[1].rank, 1, "rang figé")
end)

H.test("service rang : rangs pas définitifs avant la fin du délai d'attente, aucune réclamation", function()
	local Live, _, grants, _, handlers, clock = loadLive()
	local weekly = Core.weeklyRace(pool, NOW)
	Live.report(player(201), "race_finished", { trackId = weekly.trackId, durationSec = 60 })
	clock.t = Core.weekEnd(weekly.week) + RANK.settleSeconds - 1
	clock.m += 200
	local lw = handlers.RequestLive(player(201)).lastWeek
	H.ok(lw.status == "settling" and lw.availableAt == Core.weekEnd(weekly.week) + RANK.settleSeconds and lw.rank == nil and lw.reward == nil, "en attente, date réelle, aucun montant annoncé")
	local r = handlers.ClaimLive(player(201), "rank")
	H.ok(r.ok == false and r.reason == "settling", "refusée")
	H.eq(#grants, 0)
	clock.t += 1
	H.eq(handlers.RequestLive(player(201)).lastWeek.status, "ready")
end)

H.test("service rang : sans participation ou sans semaine écoulée, état vide et réclamation refusée", function()
	local Live, _, grants, _, handlers, clock = loadLive()
	local weekly = Core.weeklyRace(pool, NOW)
	H.eq(handlers.RequestLive(player(301)).lastWeek, nil, "jamais joué")
	H.eq(handlers.ClaimLive(player(301), "rank").reason, "no_rank")
	Live.report(player(302), "race_finished", { trackId = weekly.trackId, durationSec = 60 })
	H.eq(handlers.RequestLive(player(302)).lastWeek, nil, "semaine en cours : pas encore de rang")
	H.eq(handlers.ClaimLive(player(302), "rank").reason, "no_rank")
	clock.t = Core.weekEnd(weekly.week) + RANK.settleSeconds
	-- participant d'une autre semaine précise : un joueur qui n'a rien couru cette semaine-là n'a rien
	H.eq(handlers.RequestLive(player(301)).lastWeek, nil)
	H.eq(#grants, 0)
end)

H.test("service rang : classement partagé illisible = aucune récompense de rang (pas de repli local), puis réclamable au retour", function()
	local opts = { failRead = true }
	local Live, perPlayer, grants, _, handlers, clock = loadLive(opts)
	local weekly = Core.weeklyRace(pool, NOW)
	Live.report(player(401), "race_finished", { trackId = weekly.trackId, durationSec = 60 }) -- seul coureur de CE serveur : rang 1 local
	clock.t = Core.weekEnd(weekly.week) + RANK.settleSeconds + 1
	clock.m += 200
	local lw = handlers.RequestLive(player(401)).lastWeek
	H.ok(lw.status == "unavailable" and lw.rank == nil and lw.reward == nil, "indisponible, ni rang ni montant annoncés")
	local r = handlers.ClaimLive(player(401), "rank")
	H.ok(r.ok == false and r.reason == "rank_unavailable", "refusée")
	H.eq(#grants, 0, "rien versé")
	H.ok(perPlayer[401].progression.live.past == nil or (perPlayer[401].progression.live.past[1] or {}).rank == nil, "aucun rang figé sur une liste non confirmée")
	opts.failRead = false
	clock.m += 500 -- fin de l'attente après échec de lecture
	lw = handlers.RequestLive(player(401)).lastWeek
	H.ok(lw.status == "ready" and lw.rank == 1, "classement revenu")
	H.ok(handlers.ClaimLive(player(401), "rank").ok, "réclamable")
	H.eq(#grants, 1)
end)

H.test("service rang : classement partagé lisible mais vide pour cette semaine = participation, rang inconnu", function()
	local _, perPlayer, grants, _, handlers, _, _, inv = loadLive()
	local weekly = Core.weeklyRace(pool, NOW)
	local prev = weekly.week - 1
	perPlayer[501] = { progression = { live = { weekly = { week = prev, trackId = weekly.trackId, best = 70, claimed = false } } } }
	local lw = handlers.RequestLive(player(501)).lastWeek
	H.ok(lw.status == "ready" and lw.rank == nil and lw.tier == "participation", "écritures perdues : participation")
	local r = handlers.ClaimLive(player(501), "rank")
	H.ok(r.ok and r.granted.coins == Economy.LiveRewards.weeklyRank.participation.coins and #r.granted.items == 0, "participation versée")
	H.eq(grants[1].txId, string.format("semaine-%s-501", Core.isoLabel(prev)))
	H.eq(#inv.log, 0)
end)

H.test("service rang : joueur absent plusieurs semaines retrouve sa semaine (sans expiration) ; plusieurs semaines une à une", function()
	local Live, perPlayer, grants, _, handlers, clock = loadLive()
	local weekly = Core.weeklyRace(pool, NOW)
	Live.report(player(601), "race_finished", { trackId = weekly.trackId, durationSec = 70 })
	Live.report(player(602), "race_finished", { trackId = weekly.trackId, durationSec = 60 })
	clock.t = NOW + 21 * DAY -- trois semaines plus tard
	clock.m += 200
	local lw = handlers.RequestLive(player(601)).lastWeek
	H.ok(lw ~= nil and lw.week == weekly.week and lw.status == "ready" and lw.rank == 2, "la semaine manquée est toujours là, rang 2")
	-- il rejoue : deux semaines non réclamées à la suite
	local weekly2 = Core.weeklyRace(pool, clock.t)
	Live.report(player(601), "race_finished", { trackId = weekly2.trackId, durationSec = 65 })
	clock.t += 7 * DAY
	clock.m += 200
	lw = handlers.RequestLive(player(601)).lastWeek
	H.ok(lw.week == weekly.week and lw.more == 1, "la plus ancienne d'abord, une autre en attente")
	H.ok(handlers.ClaimLive(player(601), "rank").ok, "première semaine réclamée")
	lw = handlers.RequestLive(player(601)).lastWeek
	H.ok(lw.week == weekly2.week and lw.more == 0 and lw.rank == 1, "la suivante apparaît (rang 1, seul coureur)")
	H.ok(handlers.ClaimLive(player(601), "rank").ok)
	H.eq(#grants, 2, "deux versements, deux txId distincts")
	H.ok(grants[1].txId ~= grants[2].txId)
	H.eq(#perPlayer[601].progression.live.past, 2)
end)

H.test("service rang : joueur non chargé ou parti = rien versé ; réclamation concurrente refusée", function()
	local opts = { unloaded = {} }
	local Live, _, grants, _, handlers, clock = loadLive(opts)
	local weekly = Core.weeklyRace(pool, NOW)
	Live.report(player(701), "race_finished", { trackId = weekly.trackId, durationSec = 60 })
	clock.t = Core.weekEnd(weekly.week) + RANK.settleSeconds + 1
	clock.m += 200
	opts.unloaded[701] = true
	local r = handlers.ClaimLive(player(701), "rank")
	H.ok(r.ok == false and r.reason == "not_loaded", "profil non chargé")
	H.eq(#grants, 0)
	opts.unloaded[701] = nil
	-- réentrée pendant le versement (double clic, remote rapide) : un seul appel à la fois par joueur
	local nested
	opts.onItemGrant = function(p)
		if not nested then
			nested = handlers.ClaimLive(p, "rank")
		end
	end
	local ok = handlers.ClaimLive(player(701), "rank")
	H.ok(ok.ok, "première réclamation versée")
	H.ok(nested ~= nil and nested.ok == false and nested.reason == "busy", "appel imbriqué refusé")
	H.eq(#grants, 1)
end)

H.test("service rang : échec de versement ou d'objet = rien de marqué, rang figé, réessai sans double versement", function()
	local opts = { failItem = true }
	local Live, perPlayer, grants, _, handlers, clock, stores, inv = loadLive(opts)
	local weekly = Core.weeklyRace(pool, NOW)
	Live.report(player(801), "race_finished", { trackId = weekly.trackId, durationSec = 50 })
	Live.report(player(802), "race_finished", { trackId = weekly.trackId, durationSec = 60 })
	clock.t = Core.weekEnd(weekly.week) + RANK.settleSeconds + 1
	clock.m += 200
	local r = handlers.ClaimLive(player(801), "rank")
	H.ok(r.ok == false and r.reason == "grant_failed", "objet refusé : échec signalé")
	local entry = perPlayer[801].progression.live.past[1]
	H.ok(entry.claimed == false and entry.rank == 1, "non marqué, rang figé")
	H.eq(#grants, 1, "pièces déjà versées (idempotentes)")
	-- le classement change ensuite (un coureur plus rapide d'un autre serveur) : le rang figé ne bouge plus
	for _, st in stores do
		st.data["999"] = 1000
	end
	clock.m += 500
	opts.failItem = false
	r = handlers.ClaimLive(player(801), "rank")
	H.ok(r.ok == true and r.granted.rank == 1 and r.granted.coins == Economy.LiveRewards.weeklyRank.top1.coins, "réessai : même rang, même palier")
	H.eq(#grants, 1, "txId identique : pas de second versement de pièces")
	H.ok(inv.owned[801].badge_weekly_podium and inv.owned[801].title_weekly_champion)
	-- sans inventaire disponible : les paliers à objets refusent sans rien verser, la participation passe
	local L3, _, g3, _, h3, c3 = loadLive({ noInventory = true })
	L3.report(player(811), "race_finished", { trackId = weekly.trackId, durationSec = 50 })
	c3.t = Core.weekEnd(weekly.week) + RANK.settleSeconds + 1
	c3.m += 200
	local nr = h3.ClaimLive(player(811), "rank")
	H.ok(nr.ok == false and nr.reason == "grant_failed" and #g3 == 0, "top 1 sans inventaire : aucune pièce seule")
	-- pièces refusées par l'économie
	local opts3 = { failGrant = true }
	local L4, _, g4, _, h4, c4 = loadLive(opts3)
	L4.report(player(821), "race_finished", { trackId = weekly.trackId, durationSec = 50 })
	c4.t = Core.weekEnd(weekly.week) + RANK.settleSeconds + 1
	c4.m += 200
	local fr = h4.ClaimLive(player(821), "rank")
	H.ok(fr.ok == false and fr.reason == "grant_failed" and #g4 == 0)
end)

H.test("service rang : la vue de rang ne modifie jamais le profil (lecture seule)", function()
	local Live, perPlayer, _, _, handlers, clock = loadLive()
	local weekly = Core.weeklyRace(pool, NOW)
	Live.report(player(901), "race_finished", { trackId = weekly.trackId, durationSec = 60 })
	clock.t = Core.weekEnd(weekly.week) + RANK.settleSeconds + 1
	clock.m += 200
	local before = copy(perPlayer[901].progression)
	for _ = 1, 5 do
		handlers.RequestLive(player(901))
	end
	H.eq(#perPlayer[901].progression.live.past, #before.live.past, "aucune entrée ajoutée par la vue")
	H.eq(perPlayer[901].progression.live.weekly.week, before.live.weekly.week, "semaine du profil inchangée")
end)

H.test("rang : budget économique, la part hors activité principale reste sous 40 % (3 profils, pire cas = top 1 chaque semaine)", function()
	for _, name in { "novice", "average", "expert" } do
		local r = Sim.simulate(Sim.Profiles[name], { days = 90, hoursPerDay = 2, seed = 20261212 })
		for _, sc in LiveBudget.scenarios(Economy) do
			local b = LiveBudget.share(r, Economy, Season, 90, sc.rankCoinsPerWeek)
			H.ok(b.share < LiveBudget.Limit, string.format("%s / %s : %.1f %%", name, sc.name, b.share * 100))
		end
		-- la récompense de rang pèse peu : au plus 1 % du revenu total sur 90 jours, même en top 1 chaque semaine
		local worst = LiveBudget.liveCoins(Economy, Season, 90, Economy.LiveRewards.weeklyRank.top1.coins).rank
		H.ok(worst <= 0.01 * (r.coinsEarned + worst), name .. " : rang <= 1 % du revenu")
	end
end)

H.finish("live")
