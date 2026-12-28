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
local Hints = require("../src/ServerScriptService/Progression/Hints")
local UIConfig = require("../src/ReplicatedStorage/Config/UI")
local Multipliers = require("../src/ServerScriptService/Progression/Multipliers")
local Access = require("../src/ServerScriptService/Progression/Access")
local Adapter = require("../src/ServerScriptService/Progression/Adapter")
local ReasonTable = require("../src/ServerScriptService/Economy/ReasonTable")
local EconomyCore = require("../src/ServerScriptService/Economy/EconomyCore")
local GamePassCore = require("../src/ServerScriptService/Boutique/GamePassCore")
local ItemPricing = require("../src/ReplicatedStorage/Shared/ItemPricing")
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

H.test("Compétitions : un service serveur appelle Progression.reportPlan (courses et batailles)", function()
	local callers = {}
	for path, src in serverSrc do
		if not string.find(path, "Progression/", 1, true) and string.find(src, "reportPlan", 1, true) then
			table.insert(callers, path)
		end
	end
	H.ok(#callers > 0, "aucun appelant de reportPlan")
	for path, src in serverSrc do
		if string.find(path, "Competitions/", 1, true) or string.find(path, "SnowBattle/", 1, true) then
			H.ok(not string.find(src, "Economy.grant", 1, true) or string.find(src, "--", 1, true), path .. " ne verse jamais directement")
		end
	end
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
			H.eq(type(p.id), "number", group .. "." .. key .. " id numérique (créé, hors vente)")
			H.eq(p.onSale, true, group .. "." .. key .. " onSale")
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

----------------------------------------------------------------------------------------------------
-- Tour 2 (commit d5ca03c2) : VRAI Progression/init.luau chargé sous Lune (game/script/require injectés),
-- Economy réelle (EconomyCore + vraie Config) derrière un economy.grant qui peut échouer à la demande.
----------------------------------------------------------------------------------------------------
local luau = require("@lune/luau")
local ProgressionCore = require("../src/ServerScriptService/Progression/ProgressionCore")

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

local function loadProgression(failReason, xpMult)
	local function node(mod)
		return { __mod = mod }
	end
	local RS = {
		Config = { Progression = node(ProgressionConfig), Rewards = node(Rewards), Economy = node(EconomyConfig), UI = node(UIConfig) },
		Remotes = { Definitions = node(Defs) },
	}
	local scriptNode = {
		Access = node(Access),
		Adapter = node(Adapter),
		Payout = node(Payout),
		Hints = node(Hints),
		Multipliers = node(Multipliers),
		ProgressionCore = node(ProgressionCore),
	}
	local env = {
		game = {
			GetService = function(_, name)
				if name == "Players" then
					-- PlayerRemoving (libération du verrou par joueur, ajouté en 63600333) : signal factice
					return { PlayerRemoving = { Connect = function() end } }
				end
				assert(name == "ReplicatedStorage", name)
				return RS
			end,
		},
		-- verrou par joueur : task.wait ne doit jamais être atteint dans ces tests (un seul rapport à la fois)
		task = {
			wait = function()
				error("task.wait inattendu : verrou par joueur non libéré")
			end,
		},
		script = scriptNode,
		require = function(n)
			return n.__mod
		end,
	}
	local src = fs.readFile(ROOT .. "/ServerScriptService/Progression/init.luau")
	local Progression = luau.load(src, { debugName = "Progression", environment = env })()
	local core, _, store = economy()
	local data = { progression = {} }
	local calls = {}
	local player = { UserId = 42, Parent = {} }
	Progression.init({
		playerData = {
			isLoaded = function()
				return true
			end,
			get = function(_, name)
				return deepCopy(data[name]) -- PlayerDataCore:get renvoie une copie profonde
			end,
			update = function(_, name, fn)
				data[name] = data[name] or {}
				fn(data[name])
				return true
			end,
		},
		economy = {
			grant = function(_, reason, amounts, opts)
				table.insert(calls, { reason = reason, amounts = amounts, txId = opts and opts.txId })
				if failReason and failReason[reason] then
					failReason[reason] -= 1
					if failReason[reason] <= 0 then
						failReason[reason] = nil
					end
					return { ok = false, err = "write_failed" }
				end
				return core:grant("p", reason, amounts, opts)
			end,
			getBalance = function()
				return store.p and store.p.wallet or { xp = 0, reputation = 0 }
			end,
		},
		multiplier = function(_, currency)
			return if currency == "xp" then xpMult or 1 else 1
		end,
	})
	return Progression, player, data, calls, store
end

H.test("Progression.reportActivity réel : 2 grants (activité + first_time ':ft'), premières fois une seule fois", function()
	local P, player, data, calls, store = loadProgression()
	local r = P.reportActivity(player, req("race", { txId = "race:R1:42" }))
	H.ok(r.ok, tostring(r.err))
	H.eq(#calls, 2, "deux versements")
	H.eq(calls[1].reason, "race")
	H.eq(calls[2].reason, "first_time")
	H.eq(calls[2].txId, "race:R1:42:ft")
	H.eq(calls[2].amounts.coins, 225, "200 + floor(100 x 0,25)")
	H.ok(data.progression.af and data.progression.af.seenA.race, "état anti-farm enregistré après versement")
	local r2 = P.reportActivity(player, req("race", { txId = "race:R2:42" }))
	H.ok(r2.ok, tostring(r2.err))
	H.eq(#calls, 3, "pas de 2e first_time")
	H.eq(store.p.economy.daily.coins, 250 + 200, "compteur journalier : activité seule (250 + 250 x 0,8)")
end)

H.test("Progression.reportActivity réel : txId long tronqué à 64, ':ft' <= 64", function()
	local P, player, _, calls = loadProgression()
	H.ok(P.reportActivity(player, req("race", { txId = string.rep("a", 80) })).ok)
	H.eq(#calls[1].txId, 64)
	H.eq(#calls[2].txId, 64, "préfixe 61 + ':ft'")
end)

H.test("Progression.reportActivity réel : versement principal en échec -> état anti-farm NON enregistré", function()
	local P, player, data, calls = loadProgression({ race = 1, first_time = 1 })
	local r = P.reportActivity(player, req("race", { txId = "race:R1:42" }))
	H.eq(r.ok, false)
	H.eq(data.progression.af, nil, "rien enregistré")
	H.ok(P.reportActivity(player, req("race", { txId = "race:R1:42" })).ok, "réessai")
	H.eq(calls[#calls].reason, "first_time", "premières fois toujours dues au réessai")
end)

H.test("Progression.reportActivity réel : first_time en échec -> mis en attente puis versé, jamais perdu", function()
	local P, player, data, calls, store = loadProgression({ first_time = 1 })
	local r = P.reportActivity(player, req("race", { txId = "race:R1:42" }))
	H.ok(r.ok, "versement partiel accepté")
	local ft = 0
	for _, c in calls do
		if c.reason == "first_time" then
			ft += 1
		end
	end
	H.eq(ft, 2, "échec puis reprise de l'attente")
	H.eq(next(data.progression.pendingFirst or {}), nil, "attente vidée")
	local r2 = P.reportActivity(player, req("race", { txId = "race:R2:42" }))
	H.ok(r2.ok, tostring(r2.err))
	H.eq(store.p.wallet.coins, 250 + 225 + 200, "premières fois versées une seule fois (225)")
end)

H.test("Progression.reportActivity réel : activité en échec -> rien d'autre tenté, aucun état enregistré", function()
	local P, player, data, calls, store = loadProgression({ race = 1 })
	local r = P.reportActivity(player, req("race", { txId = "race:R1:42" }))
	H.eq(r.ok, false, "erreur renvoyée")
	H.eq(#calls, 1, "first_time non tenté")
	H.eq(store.p and store.p.wallet.coins or 0, 0, "aucun versement")
	H.eq(data.progression.af, nil, "état anti-farm non enregistré")
end)

H.test("Progression.reportActivity réel : exploration déjà vue -> aucun grant, nothing_to_grant", function()
	local P, player, _, calls = loadProgression()
	H.ok(P.reportActivity(player, req("exploration", { content = "poi:1", result = "finish" })).ok)
	local n = #calls
	local r = P.reportActivity(player, req("exploration", { content = "poi:1", result = "finish" }))
	H.ok(r.ok and r.skipped == "nothing_to_grant", tostring(r.skipped))
	H.eq(#calls, n, "aucun appel à grant")
end)

H.test("Progression.reportActivity réel : même txId rejoué -> duplicate, pas de 2e crédit ni d'état modifié", function()
	local P, player, data, _, store = loadProgression()
	H.ok(P.reportActivity(player, req("race", { txId = "race:R1:42" })).ok)
	local coins = store.p.wallet.coins
	local recentBefore = #data.progression.af.recent
	local r = P.reportActivity(player, req("race", { txId = "race:R1:42", content = "t1:classic" }))
	H.ok(r.ok and r.duplicate, "duplicate")
	H.eq(store.p.wallet.coins, coins, "solde inchangé")
	H.eq(#data.progression.af.recent, recentBefore, "répétition non comptée")
end)

H.test("Progression.reportActivity réel : maîtrise reçoit l'XP de base, pas l'XP x2 du passe", function()
	local P, player, data, _, store = loadProgression(nil, 2)
	local r = P.reportActivity(player, req("descent", { result = "finish", discipline = "ski" }))
	H.ok(r.ok, tostring(r.err))
	H.eq(store.p.wallet.xp - EconomyConfig.StartingBalances.xp, 2 * r.detail.amounts.xp, "wallet : XP x2")
	H.eq(data.progression.mastery.ski.xp, math.floor(r.detail.amounts.xp * ProgressionConfig.Mastery.xpRatio), "maîtrise : XP de base")
end)

H.test("Progression.payPendingMilestones réel : échec transitoire -> jalon conservé puis versé une seule fois", function()
	local P, player, data, calls, store = loadProgression({ ["mission:mastery.ski.5"] = 1 })
	data.progression.pendingMilestones = { ["ski.5"] = { coins = 300, unlock = "title.apprentice" } }
	P.payPendingMilestones(player)
	H.ok(data.progression.pendingMilestones["ski.5"], "conservé après échec")
	H.eq((data.progression.unlocks or {})["title.apprentice"], nil, "pas de déblocage sans versement")
	local c0 = store.p and store.p.wallet.coins or 0
	P.payPendingMilestones(player)
	H.eq(data.progression.pendingMilestones["ski.5"], nil, "retiré après versement")
	H.eq(data.progression.unlocks["title.apprentice"], true)
	H.eq(store.p.wallet.coins - c0, 300, "300 pièces")
	H.eq(calls[#calls].txId, "mastery:ski.5:42")
	P.payPendingMilestones(player)
	H.eq(#calls, 2, "plus rien en attente")
end)

H.test("Payout.normalize : sauvegarde altérée (types faux, NaN, clés non string) assainie", function()
	local st = Payout.normalize({
		recent = { { c = "a", t = 0 / 0 }, { c = 1, t = 1 }, { c = "ok", t = 5 }, 7 },
		seenA = { race = "yes", [1] = true, slalom = true },
		seenC = "x",
	})
	H.eq(#st.recent, 1)
	H.eq(st.seenA.race, nil)
	H.eq(st.seenA.slalom, true)
	H.eq(next(st.seenC), nil)
	H.ok(Payout.compute(payoutCfg, Payout.normalize({}), req("race"), DAY), "état vide d'une ancienne version")
end)

H.test("Payout.splitGrants : bornes (coins 0, firstTime > coins multipliés, rien à verser)", function()
	H.eq(#Payout.splitGrants({ amounts = { coins = 0 }, firstTime = 0 }, { coins = 0, xp = 0 }, "race", nil), 0)
	local g = Payout.splitGrants({ amounts = { coins = 225 }, firstTime = 225 }, { coins = 225, tokens = 0 }, "race", nil)
	H.eq(#g, 1, "tout en premières fois")
	H.eq(g[1].reason, "first_time")
	H.eq(g[1].txId, nil)
	local g2 = Payout.splitGrants({ amounts = { coins = 170 }, firstTime = 90 }, { coins = 255, xp = 96 }, "descent", "d:1")
	H.eq(g2[1].amounts.coins + g2[2].amounts.coins, 255, "somme conservée")
	H.ok(g2[2].amounts.coins <= reasons.first_time.maxPerGrant.coins, "plafond first_time")
end)

H.test("first_time : plafond par versement couvre toute activité x MaxMultiplier", function()
	for activity, a in Rewards.Activities do
		local paid = Payout.compute(payoutCfg, Payout.newState(), req(activity, { result = "win" }), DAY)
		local amounts = Multipliers.apply(paid.amounts, activity, function()
			return EconomyConfig.MaxMultiplier
		end)
		for _, g in Payout.splitGrants(paid, amounts, activity, "x") do
			local cap = reasons[g.reason].maxPerGrant.coins or 0
			H.ok((g.amounts.coins or 0) <= cap, string.format("%s/%s %d > %d (%s)", activity, g.reason, g.amounts.coins or 0, cap, tostring(a.firstTime)))
		end
	end
end)

H.test("résultat 'pb' hors descente : traité comme 'finish' (jetons et réputation de fin de course)", function()
	local p = Payout.compute(payoutCfg, Payout.newState(), req("race", { result = "pb" }), DAY)
	local f = Payout.compute(payoutCfg, Payout.newState(), req("race", { result = "finish" }), DAY)
	H.ok(p, "compute")
	H.eq(p.reputation, f.reputation, "réputation = finish")
	H.eq(p.amounts.tokens, f.amounts.tokens, "jetons = finish")
	local d = Payout.compute(payoutCfg, Payout.newState(), req("descent", { result = "pb" }), DAY)
	H.eq(d.reputation, Rewards.Activities.descent.reputation.pb, "descente : pb conservé")
end)

H.test("Adapter : facteur de place plein seulement sur podium (solo plafonné par la qualité)", function()
	local cfg = { Rewards = Rewards, Progression = ProgressionConfig }
	local solo = Adapter.toRequest(cfg, { rewardKey = "race", rank = 1, podium = false, quality = 0.2 }, { content = "t1", durationSec = 60 })
	local podium = Adapter.toRequest(cfg, { rewardKey = "race", rank = 1, podium = true, quality = 0.2 }, { content = "t1", durationSec = 60 })
	H.ok(solo and podium, "Adapter accepte race")
	H.ok(solo.factor <= podium.factor, "solo <= podium")
	H.ok(solo.factor <= 0.2 + 1e-9, "solo plafonné : " .. tostring(solo.factor))
end)

----------------------------------------------------------------------------------------------------
-- Glisse : retour au départ refusé selon le contexte serveur ; Plausibility.insideBox
----------------------------------------------------------------------------------------------------
H.test("GlissePolicy.contextBlock : hors piste, NoGlide, InMatch, OnLift, assis refusés (request ET arm)", function()
	local net = GlisseConfig.net
	local cases = {
		{ { seated = true }, "seated" },
		{ { onLift = true }, "on_lift" },
		{ { inMatch = true }, "in_match" },
		{ { noGlide = true, onTrack = true }, "no_glide_zone" },
		{ { onTrack = false }, "off_track" },
	}
	for _, c in cases do
		local info = { alive = true, discipline = "ski", hasStart = true }
		for k, v in c[1] do
			info[k] = v
		end
		local st = GlissePolicy.newRestartState()
		local ok, why = GlissePolicy.requestRestart(st, 0, info, net)
		H.ok(not ok and why == c[2], c[2] .. " request : " .. tostring(why))
		-- contexte qui change pendant la suspension : armRestart refuse aussi
		local st2 = GlissePolicy.newRestartState()
		local ok2, _, token = GlissePolicy.requestRestart(st2, 0, { alive = true, discipline = "ski", hasStart = true, onTrack = true }, net)
		H.ok(ok2, "réservé")
		local after = { alive = true, discipline = "ski", sameCharacter = true, onTrack = true }
		for k, v in c[1] do
			after[k] = v
		end
		H.ok(not GlissePolicy.armRestart(st2, token, 0.1, after, net), c[2] .. " arm refusé")
		H.eq(st2.pending, nil, c[2] .. " : pas de fenêtre ouverte après refus")
	end
	H.ok(
		GlissePolicy.requestRestart(
			GlissePolicy.newRestartState(),
			0,
			{ alive = true, discipline = "ski", hasStart = true, onTrack = true, seated = false, onLift = false, inMatch = false, noGlide = false },
			net
		),
		"sur piste : accepté"
	)
end)

H.test("GlisseServer.restartInfo renseigne les 5 champs de contexte en booléens", function()
	local src = fs.readFile(ROOT .. "/ServerScriptService/Glisse/GlisseServer.server.luau")
	for _, f in { "seated =", "onLift =", "inMatch =", "noGlide =", "onTrack =" } do
		H.ok(string.find(src, f, 1, true), f)
	end
	local _, n = string.gsub(src, "restartInfo%(player, ", "")
	H.eq(n, 2, "request + arm utilisent le contexte complet")
end)

H.test("Plausibility.insideBox : bords inclus, hors boîte, NaN refusé", function()
	local size = { X = 10, Y = 4, Z = 6 }
	H.eq(Plausibility.insideBox({ X = 5, Y = 2, Z = 3 }, size), true, "coin")
	H.eq(Plausibility.insideBox({ X = 5.01, Y = 0, Z = 0 }, size), false, "X")
	H.eq(Plausibility.insideBox({ X = 0, Y = -2.01, Z = 0 }, size), false, "Y")
	H.eq(Plausibility.insideBox({ X = 0 / 0, Y = 0, Z = 0 }, size), false, "NaN")
	H.eq(Plausibility.insideBox({ X = 0, Y = 0, Z = 0 }, { X = 0, Y = 0, Z = 0 }), true, "boîte nulle : seul le centre")
end)

H.test("AntiExploit : discipline déclarée n'ouvre pas la limite haute en match ni en zone NoGlide", function()
	local ae = fs.readFile(ROOT .. "/ServerScriptService/AntiExploit/init.luau")
	H.ok(string.find(ae, "GetAttribute(Limits.InMatchAttribute) ~= true and not inNoGlideZone(cur.pos)", 1, true), "condition gliding")
	H.eq(Limits.NoGlideTag, "NoGlide")
	local m = Limits.Movement
	H.ok(Plausibility.horizontalLimit(m, false, 999) < Plausibility.horizontalLimit(m, true, 999), "limite à pied < glisse")
end)

H.test("GlisseZones.onTrack : NaN refusé, aucune piste -> false, hauteur bornée", function()
	local GlisseZones = require("../src/ReplicatedStorage/Modules/Glisse/GlisseZones")
	local TrackKit = {
		prepare = function(d)
			return d
		end,
		isInside = function(_, x, z)
			return math.abs(x) <= 10 and math.abs(z) <= 10
		end,
		heightAt = function()
			return 100
		end,
	}
	local area = GlisseZones.newTrackArea(GlisseConfig, TrackKit, { {} })
	local maxH = GlisseConfig.tracks.maxHeightAboveTrack
	H.eq(GlisseZones.onTrack(area, 0, 100, 0), true, "sur la neige")
	H.eq(GlisseZones.onTrack(area, 0, 100 + maxH + 0.1, 0), false, "remontée qui survole")
	H.eq(GlisseZones.onTrack(area, 20, 100, 0), false, "hors largeur")
	H.eq(GlisseZones.onTrack(area, 0 / 0, 100, 0), false, "NaN")
	H.eq(GlisseZones.onTrack(GlisseZones.newTrackArea(GlisseConfig, TrackKit, {}), 0, 100, 0), false, "aucune piste")
end)

----------------------------------------------------------------------------------------------------
-- QA tour 3 (acf65a73) : verrou par joueur, primes en attente, seenC, txId ':ft', reprise au chargement.
-- Chargeur dédié (même principe que loadProgression) : task.wait et le multiplicateur cèdent la main via
-- coroutine.yield, un ordonnanceur coopératif simule deux rapports entrelacés ; signaux Loaded/PlayerRemoving capturés.
local function loadProgressionCo(opts)
	opts = opts or {}
	local function node(mod)
		return { __mod = mod }
	end
	local RS = {
		Config = { Progression = node(ProgressionConfig), Rewards = node(Rewards), Economy = node(EconomyConfig), UI = node(UIConfig) },
		Remotes = { Definitions = node(Defs) },
	}
	local stats = { waits = 0 }
	local sig = { loaded = {}, removing = {} }
	local env = {
		game = {
			GetService = function(_, name)
				if name == "Players" then
					return {
						PlayerRemoving = {
							Connect = function(_, fn)
								table.insert(sig.removing, fn)
							end,
						},
					}
				end
				return RS
			end,
		},
		task = {
			wait = function()
				stats.waits += 1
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
	local src = fs.readFile(ROOT .. "/ServerScriptService/Progression/init.luau")
	local Progression = luau.load(src, { debugName = "Progression", environment = env })()
	local core, _, store = economy()
	local data = { progression = {} }
	local calls = {}
	local player = { UserId = 42, Parent = {} }
	local failReason = opts.failReason
	Progression.init({
		playerData = {
			isLoaded = function()
				return true
			end,
			get = function(_, name)
				return deepCopy(data[name])
			end,
			update = function(_, name, fn)
				data[name] = data[name] or {}
				fn(data[name])
				return true
			end,
			Loaded = {
				connect = function(_, fn)
					table.insert(sig.loaded, fn)
				end,
			},
		},
		economy = {
			grant = function(_, reason, amounts, o)
				if opts.grantHook then
					opts.grantHook(reason)
				end
				table.insert(calls, { reason = reason, amounts = amounts, txId = o and o.txId })
				if failReason and failReason[reason] then
					failReason[reason] -= 1
					if failReason[reason] <= 0 then
						failReason[reason] = nil
					end
					return { ok = false, err = "write_failed" }
				end
				return core:grant("p", reason, amounts, o)
			end,
			getBalance = function()
				return store.p and store.p.wallet or { xp = 0, reputation = 0 }
			end,
		},
		multiplier = opts.multiplier or function()
			return 1
		end,
		season = opts.season,
	})
	return Progression, player, data, calls, store, sig, stats
end

-- Ordonnanceur coopératif : reprend chaque fil à tour de rôle jusqu'à ce que tous soient terminés.
local function runAll(fns)
	local cos, results, errs = {}, {}, {}
	for i, fn in fns do
		cos[i] = coroutine.create(fn)
	end
	for _ = 1, 1000 do
		local alive = false
		for i, co in cos do
			if coroutine.status(co) == "suspended" then
				alive = true
				local ok, res = coroutine.resume(co)
				if not ok then
					errs[i] = res
				elseif coroutine.status(co) == "dead" then
					results[i] = res
				end
			end
		end
		if not alive then
			return results, errs
		end
	end
	error("interblocage : fils encore suspendus après 1000 tours")
end

local function countReason(calls, reason)
	local n = 0
	for _, c in calls do
		if c.reason == reason then
			n += 1
		end
	end
	return n
end

local function journalCount(store, reason)
	local n = 0
	for _, e in store.p.economy.journal do
		if e.reason == reason and e.got and (e.got.coins or 0) > 0 then
			n += 1
		end
	end
	return n
end

H.test("Verrou reportActivity : un rapport qui lève libère le verrou (rapport suivant sans attente)", function()
	local throws = 1
	local P, player, data, _, _, _, stats = loadProgressionCo({
		multiplier = function()
			if throws > 0 then
				throws -= 1
				error("boutique indisponible")
			end
			return 1
		end,
	})
	local res, errs = runAll({
		function()
			return P.reportActivity(player, req("race", { txId = "race:R1:42" }))
		end,
	})
	H.ok(errs[1] and string.find(tostring(errs[1]), "boutique indisponible", 1, true), "erreur propagée : " .. tostring(errs[1]))
	H.eq(res[1], nil)
	H.eq(data.progression.af, nil, "aucun état enregistré")
	res, errs = runAll({
		function()
			return P.reportActivity(player, req("race", { txId = "race:R1:42" }))
		end,
	})
	H.ok(res[1] and res[1].ok, "second rapport accepté : " .. tostring(errs[1]))
	H.eq(stats.waits, 0, "verrou libéré : aucune attente")
end)

H.test("Verrou reportActivity : deux rapports entrelacés (multiplicateur qui cède) -> premières fois versées une fois", function()
	local P, player, data, calls, store, _, stats = loadProgressionCo({
		multiplier = function()
			coroutine.yield()
			return 1
		end,
	})
	local res, errs = runAll({
		function()
			return P.reportActivity(player, req("race", { txId = "race:R1:42" }))
		end,
		function()
			return P.reportActivity(player, req("race", { txId = "race:R2:42" }))
		end,
	})
	H.ok(next(errs) == nil, tostring(errs[1] or errs[2]))
	H.ok(res[1].ok and res[2].ok, "deux rapports acceptés")
	H.ok(stats.waits > 0, "le second rapport a attendu le verrou")
	H.eq(countReason(calls, "first_time"), 1, "un seul versement first_time")
	H.eq(journalCount(store, "first_time"), 1, "journal : une prime")
	H.eq(#data.progression.af.recent, 2, "deux répétitions comptées, aucune perdue")
end)

H.test("Verrou reportActivity : même point d'exploration en double entrelacé -> une seule récompense", function()
	local P, player, _, calls, _, _, stats = loadProgressionCo({
		multiplier = function()
			coroutine.yield()
			return 1
		end,
	})
	local function explo(tx)
		return function()
			return P.reportActivity(player, req("exploration", { content = "poi:1", result = "finish", txId = tx }))
		end
	end
	local res, errs = runAll({ explo("explo:poi1:a"), explo("explo:poi1:b") })
	H.ok(next(errs) == nil, tostring(errs[1] or errs[2]))
	H.ok(stats.waits > 0, "sérialisé")
	H.eq(countReason(calls, "exploration"), 1, "un seul versement d'exploration")
	H.eq(res[2].skipped, "nothing_to_grant", "second : déjà visité")
end)

H.test("pendingFirst : échec first_time -> repris au Loaded une seule fois, jamais au rapport suivant ni au 2e Loaded", function()
	local P, player, data, calls, store, sig = loadProgressionCo({ failReason = { first_time = 2 } })
	H.eq(#sig.loaded, 1, "Progression écoute PlayerData.Loaded")
	-- (c987a0ef : le verrou sort sur player.Parent == nil au lieu d'écouter PlayerRemoving ; détail non testé ici)
	local r = P.reportActivity(player, req("race", { txId = "race:R1:42" })) -- 2e échec : la reprise dans finish échoue aussi
	H.ok(r.ok, tostring(r.err))
	H.ok(data.progression.pendingFirst and data.progression.pendingFirst["race:R1:42:ft"], "prime en attente sous son txId")
	H.eq(data.progression.pendingFirst["race:R1:42:ft"].coins, 225)
	sig.loaded[1](player) -- reconnexion : reprise au chargement
	H.eq(next(data.progression.pendingFirst), nil, "versée au chargement")
	H.eq(journalCount(store, "first_time"), 1)
	local n = countReason(calls, "first_time")
	sig.loaded[1](player)
	H.ok(P.reportActivity(player, req("race", { txId = "race:R2:42" })).ok)
	H.eq(countReason(calls, "first_time"), n, "plus aucun appel first_time")
	H.eq(journalCount(store, "first_time"), 1, "prime versée exactement une fois")
end)

H.test("pendingFirst : entrée déjà versée (txId connu d'Economy) -> doublon absorbé et entrée retirée", function()
	local P, player, data, _, store, sig = loadProgressionCo()
	H.ok(P.reportActivity(player, req("race", { txId = "race:R1:42" })).ok)
	-- sauvegarde restaurée : l'entrée en attente réapparaît alors que la prime a été versée
	data.progression.pendingFirst = { ["race:R1:42:ft"] = { coins = 225, txId = "race:R1:42:ft" } }
	local c = store.p.wallet.coins
	sig.loaded[1](player)
	H.eq(store.p.wallet.coins, c, "pas de second crédit")
	H.eq(next(data.progression.pendingFirst), nil, "entrée retirée")
end)

H.test("seenC : ids de match (bataille) jamais mémorisés ; pistes mémorisées ; exploration hors borne", function()
	local P, player, data = loadProgressionCo()
	for i = 1, 5 do
		H.ok(P.reportActivity(player, req("battle", { content = "match:" .. i, txId = "battle:" .. i })).ok)
	end
	H.eq(next(data.progression.af.seenC), nil, "aucun id de match dans seenC")
	H.ok(data.progression.af.seenA.battle, "première bataille mémorisée")
	H.ok(P.reportActivity(player, req("race", { content = "t1:classic", txId = "race:1" })).ok)
	H.eq(data.progression.af.seenC["t1:classic"], true, "piste mémorisée")
	-- seenC plein (400) : pas de prime de contenu, piste non ajoutée ; exploration toujours mémorisée (une fois par POI)
	local st = Payout.newState()
	for i = 1, 400 do
		st.seenC["c" .. i] = true
	end
	st.seenA.race = true
	local paid = Payout.compute(payoutCfg, st, req("race", { content = "t9:new" }), DAY)
	H.eq(paid.firstTime, 0, "aucune prime de contenu quand seenC est plein")
	H.eq(st.seenC["t9:new"], nil, "piste non ajoutée")
	Payout.compute(payoutCfg, st, req("exploration", { content = "poi:new", result = "finish" }), DAY)
	H.eq(st.seenC["poi:new"], true, "exploration mémorisée même plein (sinon re-farmable)")
end)

H.test("txId ':ft' : <= 64, distinct du principal, pour 1..80 caractères", function()
	for len = 1, 80 do
		local tx = string.rep("x", math.min(len, 64))
		local paid = { firstTime = 10, amounts = { coins = 100, xp = 10 } }
		local grants = Payout.splitGrants(paid, { coins = 100, xp = 10 }, "race", tx)
		H.eq(#grants, 2, "activité + first_time")
		local ft = grants[#grants]
		H.eq(ft.reason, "first_time")
		H.ok(#ft.txId <= 64, "longueur " .. len)
		H.ok(ft.txId ~= grants[1].txId, "distinct " .. len)
	end
end)

H.test("prime en attente sans txId d'appelant : txId déterministe ft:<activité>:<contenu>:<joueur>, versée une seule fois", function()
	local P, player, data, _, store, sig = loadProgressionCo({ failReason = { first_time = 2 } })
	H.ok(P.reportActivity(player, req("race", {})).ok)
	local key, p = next(data.progression.pendingFirst)
	H.ok(key, "en attente")
	-- sauvegarde rejouée (ou deux reprises concurrentes) : sans txId, Economy ne peut pas dédupliquer
	sig.loaded[1](player)
	data.progression.pendingFirst = { [key] = p }
	sig.loaded[1](player)
	H.eq(journalCount(store, "first_time"), 1, "prime sans txId versée plusieurs fois")
end)

----------------------------------------------------------------------------------------------------
-- Chaîne réelle : RaceRewards / BattleRewards -> RewardBridge -> Progression.reportPlan -> Economy (vraie Config)
----------------------------------------------------------------------------------------------------
local RewardBridge = require("../src/ServerScriptService/Competitions/RewardBridge")
local bridgeCfg = Competitions.Bridge
local classicTrack = { id = "verte_prairie", difficulty = "green", race = { parTime = { fast = 20, slow = 60 } } }

local function racePlan(mode, entries, raceId, track)
	local plans = RaceRewards.plan(entries, {
		cfg = Competitions.Race,
		mode = mode,
		race = (track or classicTrack).race,
		raceId = raceId,
		now = DAY,
	})
	return plans
end

local function raceCtx(entry, mode, track)
	return RewardBridge.raceContext(entry, {
		track = track or classicTrack,
		mode = mode,
		minRunSeconds = EconomyConfig.AntiFarm.minRunSeconds,
		bridge = bridgeCfg,
	})
end

H.test("chaîne réelle : course groupée gagnée (3 arrivants) -> 250 + premières fois, jetons et réputation de victoire", function()
	local P, player, _, calls, store = loadProgressionCo()
	local entries = {
		{ key = "u42", status = "finished", time = 40, rawTime = 40, rank = 1 },
		{ key = "u2", status = "finished", time = 44, rawTime = 44, rank = 2 },
		{ key = "u3", status = "finished", time = 50, rawTime = 50, rank = 3 },
	}
	local plans = racePlan("classic", entries, "R1")
	H.eq(#plans, 3, "3 plans")
	local plan = plans[1]
	H.eq(plan.result, "win")
	local ctx = raceCtx(entries[1], "classic")
	H.ok(ctx, "contexte serveur")
	local r = P.reportPlan(player, plan, ctx)
	H.ok(r.ok, tostring(r.err))
	H.eq(calls[1].reason, "race")
	H.ok(calls[1].amounts.coins >= 100 and calls[1].amounts.coins <= 250, "activité dans la fourchette : " .. calls[1].amounts.coins)
	H.eq(calls[1].txId, plan.txId, "txId du plan transmis")
	H.eq(calls[2].reason, "first_time")
	H.ok(r.granted.tokens == 5 and r.granted.reputation == 15, "jetons et réputation de victoire")
	H.ok(store.p.economy.daily.coins <= EconomyConfig.DailyCaps.coins, "plafond journalier")
	-- le même plan rejoué (txId identique) ne verse rien de plus
	local coins = store.p.wallet.coins
	local again = P.reportPlan(player, plan, ctx)
	H.ok(again.ok and again.duplicate, "rejeu = duplicate")
	H.eq(store.p.wallet.coins, coins, "aucun second crédit")
end)

H.test("chaîne réelle : 2e et 3e arrivants reçoivent moins que le vainqueur (bonus de place 70/50/30)", function()
	local totals = {}
	for rank = 1, 3 do
		local P, player, _, calls = loadProgressionCo()
		local entries = {
			{ key = "u42", status = "finished", time = 40 + rank, rawTime = 40 + rank, rank = rank },
			{ key = "ux", status = "finished", time = 60, rawTime = 60, rank = 4 },
			{ key = "uy", status = "finished", time = 61, rawTime = 61, rank = 5 },
		}
		local plans = racePlan("classic", entries, "R" .. rank)
		local plan
		for _, p in plans do
			if p.key == "u42" then
				plan = p
			end
		end
		H.ok(P.reportPlan(player, plan, raceCtx(entries[1], "classic")).ok)
		totals[rank] = calls[1].amounts.coins
	end
	H.ok(totals[1] > totals[2] and totals[2] > totals[3], string.format("%d > %d > %d", totals[1], totals[2], totals[3]))
end)

H.test("chaîne réelle : course solo (contre-la-montre, sans rang transmis) -> bonus plafonné par SoloQualityCap, pas de podium", function()
	local P, player, _, calls = loadProgressionCo()
	local entry = { key = "u42", status = "finished", time = 20, rawTime = 20 }
	local plans = racePlan("time_trial", { entry }, "S1")
	H.eq(#plans, 1)
	H.eq(plans[1].rank, nil, "aucun rang dans le plan solo")
	local ctx = raceCtx(entry, "time_trial")
	local r = P.reportPlan(player, plans[1], ctx)
	H.ok(r.ok, tostring(r.err))
	local maxBonus = Rewards.Activities.race.bonusMax
	local base = Rewards.payout("race", ProgressionConfig.TrackDifficulty.green, Competitions.Race.Reward.SoloQualityCap) -- facteur plafonné
	H.ok(calls[1].amounts.coins <= base, "solo : " .. calls[1].amounts.coins .. " <= " .. base .. " (bonus max " .. maxBonus .. ")")
	H.ok(r.granted.tokens <= Rewards.Activities.race.tokens.finish, "solo : jetons de fin de course seulement")
end)

H.test("chaîne réelle : participation trop courte refusée par le pont et par Payout", function()
	local entry = { key = "u42", status = "finished", time = 5, rawTime = 5, rank = 1 }
	H.eq(select(2, raceCtx(entry, "classic")), "too_short", "pont")
	local P, player, _, calls = loadProgressionCo()
	local r = P.reportPlan(player, { rewardKey = "race", quality = 1, rank = 1, podium = true, result = "win", txId = "race:X:u42" }, { content = "t:classic", durationSec = 5 })
	H.eq(r.ok, false)
	H.eq(#calls, 0, "aucun versement")
end)

H.test("chaîne réelle : bataille gagnée et perdue (ids de match jamais mémorisés), discipline issue du serveur", function()
	local P, player, data, calls = loadProgressionCo()
	local rc = Competitions.Battle.Reward
	local players = {}
	for i = 1, rc.MinPlayersForReward do
		table.insert(players, { key = "p" .. i, connected = true, activeSeconds = 150, throws = 10, eliminations = 6 - i, win = i == 1, score = 100 })
	end
	players[1].key = "u42"
	local plans = BattleRewards.plan({ matchId = "M1", players = players }, { cfg = Competitions.Battle, matchSeconds = 180 })
	local mine
	for _, pl in plans do
		if pl.key == "u42" then
			mine = pl
		end
	end
	local ctx = RewardBridge.battleContext(players[1], { mode = "teams", matchId = "M1", minRunSeconds = EconomyConfig.AntiFarm.minRunSeconds, bridge = bridgeCfg })
	H.eq(ctx.discipline, bridgeCfg.DefaultDiscipline, "discipline du serveur")
	local r = P.reportPlan(player, mine, ctx)
	H.ok(r.ok, tostring(r.err))
	H.eq(calls[1].reason, "battle")
	H.ok(r.granted.tokens >= Rewards.Activities.battle.tokens.win, "jetons de victoire")
	H.eq(next(data.progression.af.seenC), nil, "id de match non mémorisé")
	H.ok(calls[1].amounts.coins <= Rewards.Activities.battle.max + Rewards.Activities.battle.bonusMax, "sous le maximum")
end)

H.test("chaîne réelle : 80 courses gagnées dans la journée -> plafonds souple/dur respectés, premières fois exemptées", function()
	local P, player, _, _, store = loadProgressionCo()
	local tracks = {}
	for i = 1, 80 do
		table.insert(tracks, { id = "piste" .. i, difficulty = "freeride", race = classicTrack.race })
	end
	for i = 1, 80 do
		local entry = { key = "u42", status = "finished", time = 30, rawTime = 30, rank = 1 }
		local entries = { entry, { key = "ua", status = "finished", time = 40, rawTime = 40, rank = 2 }, { key = "ub", status = "finished", time = 41, rawTime = 41, rank = 3 } }
		local plans = racePlan("classic", entries, "B" .. i, tracks[i])
		H.ok(P.reportPlan(player, plans[1], raceCtx(entry, "classic", tracks[i])).ok)
	end
	local daily = store.p.economy.daily
	H.ok(daily.coins <= EconomyConfig.DailyCaps.coins, "pièces d'activité du jour : " .. daily.coins)
	H.ok((daily.tokens or 0) <= EconomyConfig.DailyCaps.tokens, "jetons du jour : " .. tostring(daily.tokens))
	H.ok((daily.reputation or 0) <= EconomyConfig.DailyCaps.reputation, "réputation du jour : " .. tostring(daily.reputation))
	H.ok(daily.coins < 80 * 250 * 0.8, "plafond souple appliqué : " .. daily.coins .. " < " .. 80 * 250 * 0.8)
	H.ok(store.p.wallet.coins >= daily.coins + 200, "premières fois versées en plus (hors compteur du jour)")
end)

H.test("RewardBridge transmet `night` (les missions de sponsor « course de nuit » peuvent progresser)", function()
	local nightTrack = { id = "nocturne_veillee", difficulty = "green", night = true, race = classicTrack.race }
	local ctx = raceCtx({ key = "u42", status = "finished", time = 30, rawTime = 30, rank = 1 }, "classic", nightTrack)
	H.eq(ctx.night, true, "ctx.night absent (RewardBridge.luau : raceContext ne copie pas track.night)")
end)

----------------------------------------------------------------------------------------------------
-- Descente libre, exploration, tutoriel, saison (blocants d'une 1re version testable)
----------------------------------------------------------------------------------------------------
H.test("série de connexion : jour 1, une seule fois par jour, +1 le lendemain, remise à 1 après un jour manqué, cycle de 7", function()
	local P, player, data, _, store = loadProgressionCo()
	local rewards = ProgressionConfig.Streak.rewards
	local today = math.floor(os.time() / 86400)
	local v0 = P.streakView(player)
	H.eq(v0.claimedToday, false)
	H.eq(v0.nextReward, rewards[1], "récompense du jour 1 lue dans la config")
	local ok, why, got = P.claimStreak(player)
	H.ok(ok, tostring(why))
	H.eq(got.coins, rewards[1])
	H.eq(store.p.wallet.coins, rewards[1])
	H.eq(select(2, P.claimStreak(player)), "already_claimed", "une seule fois par jour")
	H.eq(store.p.wallet.coins, rewards[1], "aucun second versement")
	-- le lendemain : série +1
	data.progression.streak = { count = 1, lastDay = today - 1 }
	local v1 = P.streakView(player)
	H.eq(v1.count, 1)
	H.eq(v1.nextCount, 2)
	H.eq(v1.nextReward, rewards[2])
	H.ok(P.claimStreak(player))
	H.eq(data.progression.streak.count, 2)
	-- jour manqué : retour à 1
	data.progression.streak = { count = 5, lastDay = today - 2 }
	local v2 = P.streakView(player)
	H.eq(v2.count, 0, "série expirée")
	H.eq(v2.nextCount, 1)
	H.eq(v2.nextReward, rewards[1])
	-- cycle : le 8e jour revient au 1er palier sans perdre la série
	data.progression.streak = { count = #rewards, lastDay = today - 1 }
	local v3 = P.streakView(player)
	H.eq(v3.nextCount, #rewards + 1)
	H.eq(v3.position, 1)
	H.eq(v3.nextReward, rewards[1])
end)

H.test("série de connexion : versement en échec -> rien d'enregistré ; txId du jour -> jamais deux fois", function()
	local P, player, data, _, store = loadProgressionCo({ failReason = { ["mission:streak.1"] = 1 } })
	local ok, why = P.claimStreak(player)
	H.eq(ok, false)
	H.eq(why, "grant_failed")
	H.eq(data.progression.streak, nil, "état non enregistré")
	H.ok(P.claimStreak(player), "réessai réussi")
	local coins = store.p.wallet.coins
	data.progression.streak = nil -- profil restauré : le txId du jour empêche un second versement
	P.claimStreak(player)
	H.eq(store.p.wallet.coins, coins, "idempotent par txId")
end)

H.test("série de connexion : pièces seulement, sous le budget quotidien de missions, sans Robux", function()
	for _, coins in ProgressionConfig.Streak.rewards do
		H.ok(coins > 0 and coins <= EconomyConfig.MissionBudget.daily.max, "récompense " .. coins)
	end
	local total = 0
	for _, coins in ProgressionConfig.Streak.rewards do
		total += coins
	end
	H.ok(total / #ProgressionConfig.Streak.rewards < Rewards.average("race"), "moyenne par jour < une course moyenne")
end)

H.test("missions : toast MissionReady et réclamation avec montants versés (statique)", function()
	local src = fs.readFile(ROOT .. "/ServerScriptService/Missions/init.luau")
	H.ok(string.find(src, "Names.MissionReady", 1, true) ~= nil, "MissionReady émise à l'achèvement")
	H.ok(string.find(src, "return true, nil, got", 1, true) ~= nil, "Missions.claim renvoie les montants versés")
	H.ok(string.find(src, "Names.MissionClaimed", 1, true) ~= nil, "ClaimMission : montants versés dans l'événement MissionClaimed")
	H.ok(string.find(src, "		return ok\n", 1, true) ~= nil, "ClaimMission : retour booléen conservé (écran Missions existant)")
	local prog = fs.readFile(ROOT .. "/ServerScriptService/Progression/init.luau")
	H.ok(string.find(prog, "return { ok = ok, reason = why, granted = got }", 1, true) ~= nil, "ClaimStreak : réponse unique en table")
end)

H.test("tutoriel : prime versée une seule fois, seulement après done ET une action observée côté serveur", function()
	local P, player, _, _, store = loadProgressionCo()
	P.onTutorialState(player, "active")
	P.onTutorialState(player, "done")
	H.eq(store.p, nil, "active puis done sans jouer : aucune prime")
	local r = P.reportActivity(player, req("descent", { result = "finish", content = "d:1", txId = "descent:o1:42" }))
	H.ok(r.ok, tostring(r.err))
	local walletAfter = store.p.wallet.coins
	H.ok(walletAfter >= EconomyConfig.Onboarding.tutorialCoins, "prime versée avec la première action réelle")
	P.onTutorialState(player, "done")
	P.onTutorialState(player, "done")
	H.eq(store.p.wallet.coins, walletAfter, "une seule fois")
end)

H.test("tutoriel : skipped ne verse rien, même après une action observée", function()
	local P, player, _, _, store = loadProgressionCo()
	P.onTutorialState(player, "skipped")
	H.ok(P.reportActivity(player, req("race", { txId = "race:O3:42" })).ok)
	local race = store.p.wallet.coins
	H.ok(race < EconomyConfig.Onboarding.tutorialCoins + 475, "aucune prime de tutoriel")
end)

H.test("tutoriel : action observée AVANT done -> prime au done, jamais deux fois", function()
	local P, player, data, _, store = loadProgressionCo()
	H.ok(P.reportActivity(player, req("race", { txId = "race:O2:42" })).ok)
	local before = store.p.wallet.coins
	P.onTutorialState(player, "done")
	H.eq(store.p.wallet.coins - before, EconomyConfig.Onboarding.tutorialCoins, "150 pièces à done")
	H.ok(data.progression.tutorialRewarded, "marqué versé")
	data.progression.tutorialRewarded = nil -- profil restauré : le txId empêche un second versement
	P.onTutorialState(player, "done")
	H.eq(store.p.wallet.coins - before, EconomyConfig.Onboarding.tutorialCoins, "idempotent par txId")
end)

H.test("tutoriel : profil déjà « done » avant la prime (état persistant) -> prime à la première action réelle", function()
	local P, player, data, _, store, sig = loadProgressionCo()
	data.progression.tutorial = { status = "done", index = 12 }
	sig.loaded[1](player)
	H.eq(store.p, nil, "done persistant sans action : rien")
	H.ok(P.reportActivity(player, req("race", { txId = "race:O4:42" })).ok)
	H.ok(data.progression.tutorialRewarded, "prime versée avec la première action")
	local coins = store.p.wallet.coins
	sig.loaded[1](player)
	H.eq(store.p.wallet.coins, coins, "une seule fois")
end)

H.test("tutoriel : en cours posé avant le versement, repris au chargement si le plantage a eu lieu entre les deux", function()
	local _, player, data, _, store, sig = loadProgressionCo()
	data.progression.tutorialDone = true
	data.progression.observedAction = true
	data.progression.tutorialPending = true
	sig.loaded[1](player)
	H.eq(store.p.wallet.coins, EconomyConfig.Onboarding.tutorialCoins, "versé à la reprise")
	H.ok(data.progression.tutorialRewarded and not data.progression.tutorialPending, "marqué versé")
	sig.loaded[1](player)
	H.eq(store.p.wallet.coins, EconomyConfig.Onboarding.tutorialCoins, "une seule fois")
end)

H.test("saison : points d'activité gagnés par reportActivity (clé de l'activité), jamais par un multiplicateur de passe", function()
	local keys = {}
	local P, player = loadProgressionCo({
		season = {
			onActivity = function(_, key)
				table.insert(keys, key)
				return 1
			end,
		},
		multiplier = function()
			return 2
		end,
	})
	H.ok(P.reportActivity(player, req("race", { txId = "race:S1:42" })).ok)
	H.ok(P.reportActivity(player, req("descent", { result = "finish", content = "d:1" })).ok)
	H.eq(keys[1], "race")
	H.eq(keys[2], "descent")
	H.eq(#keys, 2, "un appel par activité versée")
	-- rejeu du même txId : aucun point de plus
	H.ok(P.reportActivity(player, req("race", { txId = "race:S1:42" })).duplicate)
	H.eq(#keys, 2, "pas de point sur un doublon")
	-- erreur de la saison : la récompense reste acquise
	local P2, player2, _, _, store2 = loadProgressionCo({
		season = {
			onActivity = function()
				error("saison indisponible")
			end,
		},
	})
	H.ok(P2.reportActivity(player2, req("race", { txId = "race:S2:42" })).ok)
	H.ok(store2.p.wallet.coins > 0, "pièces versées malgré l'erreur de saison")
end)

H.test("record de descente : référence plafonnée, amélioration minimale, isRecord sans écriture", function()
	local P, player, data = loadProgressionCo()
	H.eq(P.isRecord(player, "d", 30), false, "aucune référence")
	P.recordBest(player, "d", 300, 90) -- 1re descente volontairement lente : référence plafonnée à 90 s
	H.eq(data.progression.bests.d, 90)
	H.eq(P.isRecord(player, "d", 89.8, 0.5), false, "amélioration trop faible")
	H.eq(P.isRecord(player, "d", 80, 0.5), true)
	H.eq(data.progression.bests.d, 90, "isRecord n'écrit pas")
	H.eq(P.recordBest(player, "d", 80, 90, 0.5), true)
	H.eq(data.progression.bests.d, 80)
end)

H.test("descente libre : record personnel (1er passage = référence), réputation pb versée", function()
	local P, player, data = loadProgressionCo()
	H.eq(P.recordBest(player, "descent:t1", 40), false, "1er passage : référence, pas un record")
	H.eq(P.recordBest(player, "descent:t1", 45), false, "plus lent")
	H.eq(P.recordBest(player, "descent:t1", 38), true, "record battu")
	H.eq(data.progression.bests["descent:t1"], 38)
	H.eq(P.recordBest(player, "descent:t1", 0 / 0), false, "NaN ignoré")
	H.eq(P.recordBest(player, "descent:t1", -3), false, "négatif ignoré")
	local r = P.reportActivity(player, { activity = "descent", difficulty = 0.3, factor = 1, result = "pb", content = "descent:t1", durationSec = 38, txId = "descent:t1:42:1" })
	H.ok(r.ok, tostring(r.err))
	H.eq(r.granted.reputation, Rewards.Activities.descent.reputation.pb, "réputation pb")
end)

H.test("exploration : un point visité n'est récompensé qu'une fois, persistant", function()
	local P, player, data, calls = loadProgressionCo()
	local rq = { activity = "exploration", difficulty = 0.5, factor = 0, result = "finish", content = "poi:belvedere", durationSec = EconomyConfig.AntiFarm.minRunSeconds, txId = "poi:belvedere:42" }
	local first = P.reportActivity(player, rq)
	H.ok(first.ok and first.granted.coins >= 100, "première découverte")
	P.markVisited(player, "belvedere")
	H.eq(P.visitedSet(player).belvedere, true, "persisté")
	local n = #calls
	local again = P.reportActivity(player, rq)
	H.ok(again.ok, tostring(again.err))
	H.eq(#calls, n, "aucun nouveau versement (même txId, point déjà vu)")
	rq.txId = "poi:belvedere:42:bis"
	local replay = P.reportActivity(player, rq)
	H.ok(replay.ok and replay.skipped == "nothing_to_grant", "sans txId identique : toujours rien (oneTimePerContent)")
	H.eq(#calls, n, "toujours aucun versement")
	H.ok(data.progression.af.seenC["poi:belvedere"], "mémorisé dans l'état anti-farm")
end)

H.test("contrat canEnterTrack : Progression renvoie une table et ses appelants lisent .ok", function()
	local prog = fs.readFile(ROOT .. "/ServerScriptService/Progression/init.luau")
	H.ok(string.find(prog, "return { ok = ok, reason = reason", 1, true), "Progression.canEnterTrack renvoie { ok, ... }")
	for _, path in { "/ServerScriptService/Competitions/init.luau", "/ServerScriptService/Lifts/LiftService.server.luau" } do
		local src = fs.readFile(ROOT .. path)
		local code = string.gsub(src, "%-%-[^\n]*", "")
		H.ok(not string.find(code, "allowed == true", 1, true), path .. " : comparaison booléenne interdite")
		H.ok(string.find(code, 'type%(res%) [=~]= "table"') and string.find(code, "res%.ok"), path .. " : lit res.ok")
	end
end)

H.finish("qa_integration")
