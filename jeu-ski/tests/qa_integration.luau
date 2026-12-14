-- QA intégration entre sessions (2026-12-14, commit 255fe0c5) : chemin des récompenses avec la VRAIE Config
-- (Payout + Multipliers + ReasonTable + EconomyCore), plans des Compétitions -> Adapter -> ReasonTable, prix de la
-- Boutique, câblage des remotes, limites Glisse/AntiExploit. Aucun module de src/ n'est modifié.
-- Les tests marqués [DÉFAUT] échouent volontairement tant que le défaut n'est pas corrigé.
local fs = require("@lune/fs")
local H = require("./lib/harness")

local Rewards = require("../src/ReplicatedStorage/Config/Rewards")
local EconomyConfig = require("../src/ReplicatedStorage/Config/Economy")
local Products = require("../src/ReplicatedStorage/Config/Products")
local ProgressionConfig = require("../src/ReplicatedStorage/Config/Progression")
local Competitions = require("../src/ReplicatedStorage/Config/Competitions")
local Items = require("../src/ReplicatedStorage/Config/Items")
local Prices = require("../src/ReplicatedStorage/Config/Prices")
local Limits = require("../src/ReplicatedStorage/Config/Limits")
local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")
local GlisseConfig = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")

local Payout = require("../src/ServerScriptService/Progression/Payout")
local Multipliers = require("../src/ServerScriptService/Progression/Multipliers")
local Adapter = require("../src/ServerScriptService/Progression/Adapter")
local ReasonTable = require("../src/ServerScriptService/Economy/ReasonTable")
local EconomyCore = require("../src/ServerScriptService/Economy/EconomyCore")
local GamePassCore = require("../src/ServerScriptService/Boutique/GamePassCore")
local ItemPricing = require("../src/ServerScriptService/Boutique/ItemPricing")
local RaceRewards = require("../src/ServerScriptService/Competitions/RaceRewards")
local BattleRewards = require("../src/ServerScriptService/SnowBattle/BattleRewards")
local GlissePolicy = require("../src/ServerScriptService/Glisse/GlissePolicy")
local Plausibility = require("../src/ServerScriptService/AntiExploit/Plausibility")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local payoutCfg = { Rewards = Rewards, Economy = EconomyConfig }
local reasons = ReasonTable.build(EconomyConfig, Rewards, Products)
local DAY = 20000 * 86400

-- Economy réelle (vraie Config) sur un stockage mémoire. now réglable.
local function economy(startDaily)
	local clock = { t = DAY + 3600 }
	local store = {}
	local function section(key, name)
		store[key] = store[key] or {
			wallet = table.clone(EconomyConfig.StartingBalances),
			economy = { daily = { day = math.floor(clock.t / 86400) }, recentTx = {}, journal = {} },
		}
		return store[key][name]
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
	if startDaily then
		for c, n in startDaily do
			section("p", "economy").daily[c] = n
		end
	end
	return core, clock, store
end

-- Passes réels avec ids fictifs (aucun n'est créé en vrai) : le joueur les possède tous.
local function allPasses()
	local owned = {}
	for key, pass in Products.GamePasses do
		owned[key] = table.clone(pass)
		owned[key].id = 1
	end
	local c = H.clock(0)
	return GamePassCore.new({
		passes = owned,
		ownsAsync = function()
			return true
		end,
		now = c.now,
		wait = c.wait,
		maxMultiplier = EconomyConfig.MaxMultiplier,
	})
end

-- Reproduit Progression.reportActivity (init.luau) : Payout -> Multipliers(activité) -> splitGrants -> Economy.grant.
local function report(core, st, req, now, gp)
	local paid, why = Payout.compute(payoutCfg, st, req, now)
	if not paid then
		return nil, why
	end
	local amounts = Multipliers.apply(paid.amounts, req.activity, gp and function(currency, activity)
		return gp:multiplier(1, currency, activity)
	end)
	-- Même découpage que Progression.reportActivity : activité (plafonnée) + premières fois (raison exemptée).
	local merged = { ok = true, granted = {}, truncated = false }
	for _, g in Payout.splitGrants(paid, amounts, req.activity, nil) do
		local r = core:grant("p", g.reason, g.amounts, if g.txId then { txId = g.txId } else nil)
		if not r.ok then
			merged.ok, merged.err = false, r.err
		else
			for currency, n in r.granted do
				merged.granted[currency] = (merged.granted[currency] or 0) + n
			end
			merged.truncated = merged.truncated or r.truncated
		end
	end
	return merged, amounts, paid
end

local function req(activity, extra)
	local r = { activity = activity, difficulty = 1, factor = 1, result = "win", content = "t1:classic", durationSec = 60 }
	for k, v in extra or {} do
		r[k] = v
	end
	return r
end

----------------------------------------------------------------------------------------------------
-- Récompenses
----------------------------------------------------------------------------------------------------
H.test("course gagnée au maximum (premières fois incluses) sous le plafond par versement", function()
	local core = economy()
	local g, amounts = report(core, Payout.newState(), req("race"), DAY, allPasses())
	H.eq(amounts.coins, 250 + 200 + 25, "pièces = 250 + firstTime 200 + firstOnContent 25")
	H.eq(amounts.coins, 475, "aucun passe sur une course")
	H.ok(g.ok, "grant refusé : " .. tostring(g.err))
	H.eq(g.truncated, false, "non tronqué")
	H.eq(g.granted.tokens, 5, "jetons de victoire")
	H.eq(g.granted.reputation, 15, "réputation de victoire")
end)

H.test("descente max + passe Double progression : multipliée et sous le plafond", function()
	local core = economy()
	local g, amounts = report(core, Payout.newState(), req("descent", { result = "finish" }), DAY, allPasses())
	-- 80 + firstTime 80 + floor(40 x 0,25) = 170 pièces x 1,5 ; XP floor(80 x 0,6 + 0,5) = 48 x 2
	H.eq(amounts.coins, 255, "pièces x1,5")
	H.eq(amounts.xp, 96, "XP x2")
	H.ok(g.ok, "grant refusé : " .. tostring(g.err))
	H.ok(amounts.coins <= reasons.descent.maxPerGrant.coins, "plafond pièces descente")
end)

H.test("toute activité x MaxMultiplier, premier passage, meilleur résultat : jamais OVER_GRANT_CAP", function()
	for activity in Rewards.Activities do
		for _, result in { "finish", "podium", "win" } do
			local paid = Payout.compute(payoutCfg, Payout.newState(), req(activity, { result = result }), DAY)
			local amounts = Multipliers.apply(paid.amounts, activity, function()
				return EconomyConfig.MaxMultiplier
			end)
			for currency, n in amounts do
				local cap = reasons[activity].maxPerGrant[currency]
				H.ok(n == 0 or (cap ~= nil and n <= cap), string.format("%s/%s %s=%d cap=%s", activity, result, currency, n, tostring(cap)))
			end
		end
	end
end)

H.test("plafond souple appliqué une seule fois (9 900 déjà gagnées, course de 250 + premières fois 225 hors plafond)", function()
	local core, _, store = economy({ coins = 9900 })
	local g = report(core, Payout.newState(), req("race"), DAY)
	H.ok(g.ok, tostring(g.err))
	H.eq(g.granted.coins, 100 + math.floor(150 * 0.3) + 225, "100 plein tarif + 150 x 0,3 + 225 de premières fois exemptées")
	H.eq(store.p.economy.daily.coins, 9900 + 100 + math.floor(150 * 0.3), "compteur journalier = activité seule (premières fois exclues)")
end)

H.test("plafond dur : 16 000 atteintes -> 0 pièce d'activité répétée, jetons toujours versés", function()
	local core = economy({ coins = EconomyConfig.AntiFarm.dailyCoinHardCap })
	local st = Payout.newState()
	st.seenA.race = true
	st.seenC["t1:classic"] = true
	local g = report(core, st, req("race"), DAY)
	H.ok(g.ok, tostring(g.err))
	H.eq(g.granted.coins, 0, "pièces")
	H.eq(g.truncated, true, "tronqué")
	H.eq(g.granted.tokens, 5, "jetons (plafond séparé)")
end)

H.test("premières fois exemptées du plafond dur (Config/Economy AntiFarm + DailyCaps)", function()
	-- Economy.luau:363 « missions et premières fois exclues », :406 « premières fois ... exemptés » ;
	-- Payout.luau:109 les ajoute aux pièces d'activité, EconomyCore les plafonne avec le reste.
	local core = economy({ coins = EconomyConfig.AntiFarm.dailyCoinHardCap })
	local g = report(core, Payout.newState(), req("race"), DAY)
	H.ok(g.ok, tostring(g.err))
	H.ok(g.granted.coins >= 225, "première course après le plafond : bonus 225 attendu, obtenu " .. tostring(g.granted.coins))
end)

H.test("anti-répétition : 1 / 0,8 / 0,6 / 0,4 / 0,25, premières fois une seule fois, fenêtre de 1 h", function()
	local st = Payout.newState()
	local expected = { 1, 0.8, 0.6, 0.4, 0.25, 0.25 }
	for i, m in expected do
		local p = Payout.compute(payoutCfg, st, req("race"), DAY + i * 60)
		H.eq(p.repeatMultiplier, m, "passage " .. i)
		H.eq(p.firstTime, if i == 1 then 225 else 0, "premières fois passage " .. i)
	end
	local p = Payout.compute(payoutCfg, st, req("race"), DAY + 6 * 60 + EconomyConfig.AntiFarm.windowSeconds + 1)
	H.eq(p.repeatMultiplier, 1, "fenêtre expirée")
	H.eq(Payout.compute(payoutCfg, st, req("race", { content = "t2:classic" }), DAY + 9000).repeatMultiplier, 1, "autre piste")
end)

H.test("minRunSeconds et durées invalides", function()
	local min = EconomyConfig.AntiFarm.minRunSeconds
	for _, d in { min - 0.01, -5, 0 / 0, nil, "60" } do
		local p, why = Payout.compute(payoutCfg, Payout.newState(), req("race", { durationSec = d }), DAY)
		H.ok(p == nil and why == "too_short", "durée " .. tostring(d))
	end
	H.ok(Payout.compute(payoutCfg, Payout.newState(), req("race", { durationSec = min }), DAY), "durée = minimum acceptée")
	H.eq(select(2, Payout.compute(payoutCfg, Payout.newState(), req("race", { content = string.rep("x", 65) }), DAY)), "invalid_content")
	H.eq(select(2, Payout.compute(payoutCfg, Payout.newState(), req("nope"), DAY)), "unknown_activity")
end)

H.test("difficulté/facteur NaN, négatifs ou énormes : bornés", function()
	local lo = Payout.compute(payoutCfg, Payout.newState(), req("race", { difficulty = 0 / 0, factor = -1e9 }), DAY)
	local hi = Payout.compute(payoutCfg, Payout.newState(), req("race", { difficulty = 1e300, factor = math.huge }), DAY)
	H.eq(lo.baseCoins, 100, "min")
	H.eq(hi.baseCoins, 250, "max")
end)

H.test("état anti-farm d'une sauvegarde altérée (entrée recent sans t) : pas d'erreur", function()
	local st = Payout.normalize({ recent = { { c = "t1:classic" }, "x" }, seenA = 3 })
	local ok, err = pcall(Payout.compute, payoutCfg, st, req("race"), DAY)
	H.ok(ok, "Payout.compute lève : " .. tostring(err))
end)

H.test("descente avec record personnel : réputation « pb » (Rewards.descent.reputation.pb) atteignable", function()
	local p = Payout.compute(payoutCfg, Payout.newState(), req("descent", { result = "pb" }), DAY)
	H.eq(p.reputation, Rewards.Activities.descent.reputation.pb, "réputation pb (Payout.luau:53 force « finish »)")
end)

H.test("deux versements simultanés même txId : un seul crédité", function()
	local core, _, store = economy()
	local a = core:grant("p", "race", { coins = 100 }, { txId = "race:R1:p" })
	local b = core:grant("p", "race", { coins = 100 }, { txId = "race:R1:p" })
	H.ok(a.ok and not a.duplicate and b.ok and b.duplicate, "idempotence")
	H.eq(store.p.wallet.coins, 100, "solde")
end)

----------------------------------------------------------------------------------------------------
-- Compétitions -> Progression -> Economy
----------------------------------------------------------------------------------------------------
local function finishers(n)
	local out = {}
	for i = 1, n do
		table.insert(out, { key = "p" .. i, status = "finished", time = 30 + i, rank = i })
	end
	return out
end

local function checkPlan(plan, ctx)
	local r, why = Adapter.toRequest({ Rewards = Rewards, Progression = ProgressionConfig }, plan, ctx)
	H.ok(r, "Adapter refuse " .. tostring(plan.rewardKey) .. " : " .. tostring(why))
	H.ok(ReasonTable.lookup(reasons, r.activity), "ReasonTable refuse " .. r.activity)
	local core = economy()
	local g = report(core, Payout.newState(), r, DAY)
	H.ok(g and g.ok, "grant " .. r.activity .. " : " .. tostring(g and g.err))
	return r
end

H.test("RaceRewards.plan (tous les modes, vraie Config) -> rewardKey acceptées", function()
	for mode, rules in Competitions.Race.ModeRules do
		local n = if rules.solo then 1 else 4
		local plans = RaceRewards.plan(finishers(n), {
			cfg = Competitions.Race,
			mode = mode,
			race = { parTime = { fast = 20, slow = 60 } },
			raceId = "R1",
			now = DAY,
		})
		H.eq(#plans, n, "plans " .. mode)
		for _, plan in plans do
			checkPlan(plan, { content = "t1:" .. mode, durationSec = 40, difficultyColor = "red" })
			H.ok(#plan.txId <= 64, "txId")
		end
		if rules.podiumRewardKey then
			checkPlan({ rewardKey = rules.podiumRewardKey, rank = 1, result = "win" }, { content = "t1:" .. mode, durationSec = 40 })
		end
	end
end)

H.test("BattleRewards.plan (vraie Config) -> rewardKey acceptées, alias battle_win", function()
	local rc = Competitions.Battle.Reward
	local players = {}
	for i = 1, rc.MinPlayersForReward do
		table.insert(players, { key = "p" .. i, connected = true, activeSeconds = 120, throws = 10, eliminations = i, win = i == 1 })
	end
	local plans = BattleRewards.plan({ matchId = "M1", players = players }, { cfg = Competitions.Battle, matchSeconds = 180 })
	H.eq(#plans, #players, "plans")
	for _, plan in plans do
		local r = checkPlan(plan, { content = "match:M1", durationSec = 180 })
		H.eq(r.result, if plan.win then "win" else "finish", "résultat")
	end
	checkPlan({ rewardKey = "battle_win", win = true, quality = 1 }, { content = "match:M2", durationSec = 180 })
end)

H.test("contre-la-montre solo : facteur plafonné par SoloQualityCap (Adapter.luau:33)", function()
	-- Coureur seul, temps = parTime.slow -> qualité 0 ; Adapter remplace la qualité par placeFactor(rang 1) = 1.
	local plans = RaceRewards.plan({ { key = "p1", status = "finished", time = 60, rank = 1 } }, {
		cfg = Competitions.Race,
		mode = "time_trial",
		race = { parTime = { fast = 20, slow = 60 } },
		raceId = "R9",
		now = DAY,
	})
	H.eq(plans[1].quality, 0, "qualité du plan")
	local r = Adapter.toRequest({ Rewards = Rewards, Progression = ProgressionConfig }, plans[1], { content = "t1:time_trial", durationSec = 60 })
	H.ok(r.factor <= Competitions.Race.Reward.SoloQualityCap, "facteur = " .. r.factor .. " (bonus de victoire plein en solo)")
end)

local function readAll(dir, out)
	for _, name in fs.readDir(dir) do
		local p = dir .. "/" .. name
		if fs.isDir(p) then
			readAll(p, out)
		elseif string.match(name, "%.luau$") then
			out[p] = fs.readFile(p)
		end
	end
	return out
end
local serverSrc = readAll(ROOT .. "/ServerScriptService", {})
local allSrc = readAll(ROOT, {})

H.known("Compétitions", "[DÉFAUT] un service serveur appelle Progression.reportPlan (courses/batailles réellement versées)", function()
	local callers = {}
	for path, src in serverSrc do
		if not string.find(path, "Progression/", 1, true) and string.find(src, "reportPlan", 1, true) then
			table.insert(callers, path)
		end
	end
	H.ok(#callers > 0, "aucun appelant : RaceRewards/BattleRewards.plan ne sont utilisés par aucun service démarré")
end)

----------------------------------------------------------------------------------------------------
-- Boutique
----------------------------------------------------------------------------------------------------
H.test("prix : chaque objet « shop » a un prix > 0 multiple de 50, les autres n'en ont pas", function()
	local n = 0
	for _, item in Items.List do
		local price = ItemPricing.priceOf(Prices, item)
		if item.source == "shop" then
			n += 1
			H.ok(type(price) == "number" and price > 0 and price % 50 == 0, item.id .. " prix " .. tostring(price))
			H.eq(price, Prices.priceOf(item.tier, ItemPricing.SlotGroup[item.slot]), item.id)
		else
			H.eq(price, nil, item.id .. " non vendu en pièces")
		end
	end
	H.ok(n > 0, "objets en boutique")
end)

H.test("produits Robux : rien en vente, objets référencés existants et de la bonne source", function()
	for group, list in { GamePasses = Products.GamePasses, Bundles = Products.Bundles, DevProducts = Products.DevProducts } do
		for key, p in list do
			H.eq(p.id, 0, group .. "." .. key .. " id")
			H.eq(p.onSale, false, group .. "." .. key .. " onSale")
			for _, id in p.items or {} do
				local item = Items.byId(id)
				H.ok(item, group .. "." .. key .. " objet inconnu " .. id)
				H.eq(item.source, if group == "GamePasses" then "vip" else "bundle", id .. " source")
			end
		end
	end
	H.eq(next(Products.DevProducts), nil, "aucun produit de pièces")
end)

----------------------------------------------------------------------------------------------------
-- Remotes
----------------------------------------------------------------------------------------------------
H.test("chaque Names.X utilisé dans src est déclaré", function()
	for path, src in allSrc do
		local code = string.gsub(src, "%-%-[^\n]*", "") -- commentaires retirés
		-- identifiant exact `Names.X` (pas `devGateNames.X` ni `obj.Names.X`)
		for name in string.gmatch(code, "%f[%w_%.]Names%.([%a_]+)") do
			H.ok(Defs.Names[name] and Defs.Definitions[name], path .. " : remote non déclarée " .. name)
		end
	end
end)

H.test("chaque remote c2s a exactement un gestionnaire serveur du bon type ; fire = s2c", function()
	local handlers = {}
	for path, src in serverSrc do
		for fn, name in string.gmatch(src, "%.(onInvoke)%(%s*Names%.([%a_]+)") do
			table.insert(handlers, { fn = fn, name = name, path = path })
		end
		for fn, name in string.gmatch(src, "%.(on)%(%s*Names%.([%a_]+)") do
			table.insert(handlers, { fn = fn, name = name, path = path })
		end
		for name in string.gmatch(src, "%.fire[A-Za-z]*%(%s*Names%.([%a_]+)") do
			local d = Defs.Definitions[name]
			H.ok(d and d.direction == "s2c" and d.kind == "Event", path .. " : fire sur " .. name)
		end
	end
	local count = {}
	for _, h in handlers do
		local d = Defs.Definitions[h.name]
		H.ok(d and d.direction == "c2s", h.path .. " : gestionnaire sur remote non c2s " .. h.name)
		H.eq(h.fn, if d.kind == "Function" then "onInvoke" else "on", h.path .. " " .. h.name)
		count[h.name] = (count[h.name] or 0) + 1
	end
	for name, d in Defs.Definitions do
		if d.direction == "c2s" then
			H.eq(count[name], 1, "gestionnaires de " .. name)
		end
	end
end)

----------------------------------------------------------------------------------------------------
-- Glisse / AntiExploit
----------------------------------------------------------------------------------------------------
H.test("limite horizontale en glisse dérivée de GlisseConfig.world.maxSpeed", function()
	local m = Limits.Movement
	local glide = Plausibility.horizontalLimit(m, true, GlisseConfig.world.maxSpeed)
	H.eq(glide, GlisseConfig.world.maxSpeed, "glisse")
	H.eq(Plausibility.horizontalLimit(m, false, GlisseConfig.world.maxSpeed), m.MaxHorizontalSpeed, "à pied")
	H.eq(Plausibility.horizontalLimit(m, true, nil), m.GlideFallbackSpeed, "repli")
	H.eq(m.GlideFallbackSpeed, GlisseConfig.world.maxSpeed, "repli = vitesse plafond actuelle")
	local v = GlisseConfig.world.maxSpeed
	-- vitesse plafond, en diagonale descendante, échantillon nominal : accepté
	local s = v / math.sqrt(3)
	local cur = { pos = { X = s * m.SampleInterval, Y = -s * m.SampleInterval, Z = s * m.SampleInterval }, t = m.SampleInterval }
	H.eq(Plausibility.check({ pos = { X = 0, Y = 0, Z = 0 }, t = 0 }, cur, m, glide), "ok", "plafond accepté")
	-- 30 % au-dessus du plafond : refusé
	local fast = { pos = { X = v * 1.3 * m.SampleInterval, Y = 0, Z = 0 }, t = m.SampleInterval }
	H.eq(Plausibility.check({ pos = { X = 0, Y = 0, Z = 0 }, t = 0 }, fast, m, glide), "speed", "au-delà refusé")
	-- marge : téléportation détectée seulement si un échantillon arrive > 1,5 s après le précédent à pleine vitesse
	H.ok(m.MaxTeleportDistance * m.Tolerance / v >= 3 * m.SampleInterval, "marge de 3 échantillons")
end)

H.test("GlissePolicy : retour au départ réservé, armé, refusé pendant la fenêtre et le délai", function()
	local net = GlisseConfig.net
	local st = GlissePolicy.newRestartState()
	local info = { alive = true, discipline = "ski", hasStart = true }
	H.eq(select(2, GlissePolicy.requestRestart(st, 0 / 0, info, net)), "invalid", "NaN")
	H.eq(select(2, GlissePolicy.requestRestart(st, 0, { alive = true, discipline = "none", hasStart = true }, net)), "not_riding")
	local ok, _, token = GlissePolicy.requestRestart(st, 0, info, net)
	H.ok(ok and token, "réservé")
	H.eq(select(2, GlissePolicy.requestRestart(st, 0.1, info, net)), "pending", "double demande")
	H.ok(GlissePolicy.armRestart(st, token, 1, { alive = true, discipline = "ski", sameCharacter = true }, net), "armé")
	H.eq(GlissePolicy.checkArrival(st, 1.5, 100, net), "waiting")
	H.eq(GlissePolicy.checkArrival(st, 1 + net.restartAllowSeconds, 100, net), "missed")
	H.eq(select(2, GlissePolicy.requestRestart(st, net.restartCooldown - 0.01, info, net)), "cooldown")
	H.ok(GlissePolicy.requestRestart(st, net.restartCooldown, info, net), "après délai")
	H.ok(net.restartAllowSeconds < net.restartCooldown, "fenêtre < délai : pas de fenêtres enchaînées")
	H.ok(GlissePolicy.missedIsSuspicious(0 / 0, net), "NaN suspect")
end)

H.finish("qa_integration")
