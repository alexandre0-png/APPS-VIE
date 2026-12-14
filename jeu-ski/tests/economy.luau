-- Tests EconomyCore branché sur un vrai PlayerDataCore (faux DataStore) : plafonds par versement, plafonds journaliers,
-- solde maximal, idempotence, dépenses atomiques, raisons, montants invalides, persistance, journal.
local H = require("./lib/harness")
local PDCore = require("../src/ServerScriptService/PlayerData/PlayerDataCore")
local Schema = require("../src/ServerScriptService/PlayerData/Schema")
local Mock = require("../src/ServerScriptService/PlayerData/MockDataStore")
local EconomyCore = require("../src/ServerScriptService/Economy/EconomyCore")
local ReasonTable = require("../src/ServerScriptService/Economy/ReasonTable")
local EconomyConfig = require("../src/ReplicatedStorage/Config/Economy")
local Rewards = require("../src/ReplicatedStorage/Config/Rewards")
local Products = require("../src/ReplicatedStorage/Config/Products")

local E = EconomyCore.Errors
local Fx = require("./lib/econ_fixture")
local REASONS = Fx.reasons
local RealConfig = EconomyConfig
EconomyConfig = Fx.config -- mécanique testée sur des valeurs figées (voir lib/econ_fixture)

local function setup(opts)
	opts = opts or {}
	local clock = opts.clock or H.clock(86400 * 20000 + 3600)
	local shared = opts.shared or {}
	local pd = PDCore.new({
		store = Mock.new(shared),
		jobId = opts.jobId or "A",
		schema = Schema,
		starting = EconomyConfig.StartingBalances,
		now = clock.now,
		wait = clock.wait,
	})
	local cap = pd:claimWalletCapability()
	local changes = {}
	local eco = EconomyCore.new({
		config = opts.config or EconomyConfig,
		reasons = opts.reasons or REASONS,
		lookup = opts.lookup,
		rewards = Rewards,
		now = clock.now,
		allowStudioOnly = opts.studio == true,
		access = {
			get = function(key, section)
				return pd:get(key, section)
			end,
			mutate = function(key, section, fn)
				return pd:updateProtected(cap, key, section, fn)
			end,
		},
		onChange = function(key, wallet, delta, reason)
			table.insert(changes, { key = key, wallet = wallet, delta = delta, reason = reason })
		end,
	})
	if opts.load ~= false then
		pd:load("u_1", 1)
	end
	return eco, pd, clock, changes, shared
end

H.test("versement d'activité dans la fourchette : soldes, journal, notification", function()
	local eco, pd, _, changes = setup()
	local r = eco:grant("u_1", "race", { coins = 150, tokens = 2, xp = 80 })
	H.ok(r.ok, tostring(r.err))
	H.ok(not r.truncated, "non tronqué")
	local w = pd:get("u_1", "wallet")
	H.eq(w.coins, 150, "pièces")
	H.eq(w.tokens, 2, "jetons")
	H.eq(w.xp, 80, "xp")
	H.eq(#eco:journal("u_1"), 1, "journal mémoire")
	H.eq(#pd:get("u_1", "economy").journal, 1, "journal persisté")
	H.eq(changes[1].wallet.coins, 150, "notification avec solde")
	H.eq(changes[1].reason, "race", "raison notifiée")
end)

H.test("raison inconnue refusée", function()
	local eco, pd = setup()
	H.eq(eco:grant("u_1", "free_money", { coins = 10 }).err, E.UNKNOWN_REASON, "refus")
	H.eq(pd:get("u_1", "wallet").coins, 0, "inchangé")
end)

H.test("montants invalides refusés (négatif, décimal, NaN, infini, texte, monnaie inconnue, vide, zéro)", function()
	local eco, pd = setup()
	local bad = {
		{ coins = -5 },
		{ coins = 1.5 },
		{ coins = 0 / 0 },
		{ coins = math.huge },
		{ coins = "100" },
		{ gems = 10 },
		{},
		{ coins = 0 },
		"100",
	}
	for i, amounts in bad do
		H.eq(eco:grant("u_1", "race", amounts).err, E.INVALID_AMOUNT, "cas " .. i)
	end
	H.eq(pd:get("u_1", "wallet").coins, 0, "inchangé")
end)

H.test("monnaie non prévue pour l'activité refusée (jetons sur une descente)", function()
	local eco = setup()
	H.eq(eco:grant("u_1", "descent_small", { coins = 50, tokens = 1 }).err, E.CURRENCY_NOT_ALLOWED, "refus")
end)

H.test("plafond par versement : > max x MaxMultiplier refusé en bloc", function()
	local eco, pd = setup()
	local cap = REASONS.race.maxPerGrant.coins
	H.eq(cap, 180 * EconomyConfig.MaxMultiplier, "plafond calculé depuis Config")
	H.eq(eco:grant("u_1", "race", { coins = cap + 1 }).err, E.OVER_GRANT_CAP, "refus")
	H.ok(eco:grant("u_1", "race", { coins = cap }).ok, "plafond exact accepté")
	H.eq(pd:get("u_1", "wallet").coins, cap, "seul le versement valide compte")
end)

H.test("plafond journalier anti-farm : tronqué à DailyCaps, remis à zéro le lendemain UTC", function()
	local eco, pd, clock = setup()
	local capDay = EconomyConfig.DailyCaps.coins
	local total, truncatedSeen = 0, false
	for _ = 1, 20 do
		local r = eco:grant("u_1", "mission_weekly", { coins = 1500 })
		H.ok(r.ok, "ok")
		total += r.granted.coins
		truncatedSeen = truncatedSeen or r.truncated
	end
	H.eq(total, capDay, "total du jour")
	H.eq(pd:get("u_1", "wallet").coins, capDay, "solde")
	H.ok(truncatedSeen, "troncature signalée")
	clock.advance(86400)
	local r = eco:grant("u_1", "mission_weekly", { coins = 1500 })
	H.eq(r.granted.coins, 1500, "nouveau jour")
end)

H.test("achat : exempté du plafond journalier, plafonné au plus gros pack de Config.Products", function()
	local eco, pd = setup()
	for _ = 1, 9 do
		eco:grant("u_1", "mission_weekly", { coins = 1500 })
	end
	H.eq(REASONS.purchase.maxPerGrant.coins, 75000, "plafond achat")
	local r = eco:grant("u_1", "purchase", { coins = 75000 }, { txId = "receipt-1" })
	H.ok(r.ok and r.granted.coins == 75000, "achat intégral malgré plafond du jour atteint")
	H.eq(eco:grant("u_1", "purchase", { coins = 75001 }).err, E.OVER_GRANT_CAP, "au-delà refusé")
	H.eq(eco:grant("u_1", "purchase", { xp = 10 }).err, E.CURRENCY_NOT_ALLOWED, "XP non vendable")
	H.eq(pd:get("u_1", "economy").daily.coins, EconomyConfig.DailyCaps.coins, "achat non compté")
end)

H.test("solde maximal : versement tronqué au plafond absolu", function()
	local cfg = table.clone(EconomyConfig)
	cfg.MaxBalance = { coins = 1000, tokens = 10, xp = 1000 }
	local eco, pd = setup({ config = cfg })
	eco:grant("u_1", "mission_weekly", { coins = 900 })
	local r = eco:grant("u_1", "race", { coins = 180 })
	H.eq(r.granted.coins, 100, "tronqué")
	H.ok(r.truncated, "signalé")
	H.eq(pd:get("u_1", "wallet").coins, 1000, "au plafond")
end)

H.test("idempotence : même txId versé une seule fois, y compris après rechargement sur un autre serveur", function()
	local clock = H.clock(86400 * 20000)
	local shared = {}
	local eco, pd = setup({ clock = clock, shared = shared })
	H.ok(eco:grant("u_1", "race", { coins = 100 }, { txId = "race:42:1" }).ok, "1er")
	local dup = eco:grant("u_1", "race", { coins = 100 }, { txId = "race:42:1" })
	H.ok(dup.ok and dup.duplicate, "doublon détecté")
	H.eq(pd:get("u_1", "wallet").coins, 100, "versé une fois")
	pd:save("u_1", { release = true })
	local eco2, pd2 = setup({ clock = clock, shared = shared, jobId = "B" })
	H.ok(eco2:grant("u_1", "race", { coins = 100 }, { txId = "race:42:1" }).duplicate, "doublon après rechargement")
	H.eq(pd2:get("u_1", "wallet").coins, 100, "toujours une fois")
end)

H.test("txId invalide refusé", function()
	local eco = setup()
	H.eq(eco:grant("u_1", "race", { coins = 1 }, { txId = 12 }).err, E.INVALID_AMOUNT, "nombre")
	H.eq(eco:grant("u_1", "race", { coins = 1 }, { txId = string.rep("x", 65) }).err, E.INVALID_AMOUNT, "trop long")
end)

H.test("raison réservée à Studio refusée en production, acceptée en Studio", function()
	local eco = setup({ studio = false })
	H.eq(eco:grant("u_1", "admin_test", { coins = 10 }).err, E.STUDIO_ONLY, "prod")
	local eco2 = setup({ studio = true })
	H.ok(eco2:grant("u_1", "admin_test", { coins = 10 }).ok, "studio")
end)

H.test("dépense : fonds insuffisants refusés sans effet, dépense exacte acceptée", function()
	local eco, pd, _, changes = setup()
	eco:grant("u_1", "race", { coins = 150, tokens = 2 })
	local ok, err = eco:spend("u_1", "shop_item", { coins = 151 })
	H.ok(not ok and err == E.INSUFFICIENT_FUNDS, "insuffisant")
	H.eq(pd:get("u_1", "wallet").coins, 150, "inchangé")
	H.ok(eco:spend("u_1", "shop_item", { coins = 150 }), "exact")
	H.eq(pd:get("u_1", "wallet").coins, 0, "débité")
	H.eq(changes[#changes].delta.coins, -150, "delta négatif notifié")
end)

H.test("dépense multi-monnaie atomique : une monnaie insuffisante -> rien débité", function()
	local eco, pd = setup()
	eco:grant("u_1", "race", { coins = 150, tokens = 1 })
	local ok = eco:spend("u_1", "competition_entry", { coins = 100, tokens = 2 })
	H.ok(not ok, "refus")
	local w = pd:get("u_1", "wallet")
	H.eq(w.coins, 150, "pièces intactes")
	H.eq(w.tokens, 1, "jetons intacts")
end)

H.test("dépense : raison inconnue et montants invalides refusés", function()
	local eco = setup()
	eco:grant("u_1", "race", { coins = 150 })
	H.eq(select(2, eco:spend("u_1", "steal", { coins = 1 })), E.UNKNOWN_REASON, "raison")
	H.eq(select(2, eco:spend("u_1", "shop_item", { coins = -1 })), E.INVALID_AMOUNT, "négatif")
	H.eq(select(2, eco:spend("u_1", "admin_test", { coins = 1 })), E.STUDIO_ONLY, "admin hors studio")
end)

H.test("joueur non chargé ou parti : versement et dépense refusés", function()
	local eco, pd = setup({ load = false })
	H.eq(eco:grant("u_1", "race", { coins = 100 }).err, E.NOT_LOADED, "non chargé")
	pd:load("u_1", 1)
	pd:save("u_1", { release = true })
	H.eq(eco:grant("u_1", "race", { coins = 100 }).err, E.NOT_LOADED, "après départ")
	H.eq(select(2, eco:spend("u_1", "shop_item", { coins = 1 })), E.NOT_LOADED, "dépense après départ")
end)

H.test("versements persistés : relus par un autre serveur", function()
	local clock = H.clock(86400 * 20000)
	local shared = {}
	local eco, pd = setup({ clock = clock, shared = shared })
	eco:grant("u_1", "exploration", { coins = 300, xp = 150 })
	pd:save("u_1", { release = true })
	local _, pd2 = setup({ clock = clock, shared = shared, jobId = "B" })
	local w = pd2:get("u_1", "wallet")
	H.eq(w.coins, 300, "pièces")
	H.eq(w.xp, 150, "xp")
	H.eq(pd2:get("u_1", "economy").daily.coins, 300, "compteur du jour persisté (pas de remise à zéro en changeant de serveur)")
end)

H.test("journaux bornés (persisté et mémoire) et oubli au départ", function()
	local eco, pd = setup()
	for _ = 1, 250 do
		eco:grant("u_1", "descent_small", { coins = 1 })
	end
	H.eq(#pd:get("u_1", "economy").journal, EconomyConfig.JournalSizePersisted, "persisté borné")
	H.eq(#eco:journal("u_1"), EconomyConfig.JournalSizeMemory, "mémoire bornée")
	eco:forget("u_1")
	H.eq(#eco:journal("u_1"), 0, "oublié")
end)

H.test("achat qui dépasserait MaxBalance : refusé en bloc (jamais tronqué)", function()
	local cfg = table.clone(EconomyConfig)
	cfg.MaxBalance = { coins = 80000, tokens = 10, xp = 1000 }
	local eco, pd = setup({ config = cfg })
	eco:grant("u_1", "purchase", { coins = 75000 })
	local r = eco:grant("u_1", "purchase", { coins = 12000 })
	H.ok(not r.ok and r.err == E.OVER_MAX_BALANCE, "refus")
	H.eq(pd:get("u_1", "wallet").coins, 75000, "inchangé")
end)

H.test("Config réelle : gain maximal d'une course accepté, raison mission:<id> exemptée, réputation non dépensable", function()
	local reasons = ReasonTable.build(RealConfig, Rewards, Products)
	local eco, pd = setup({ config = RealConfig, reasons = reasons, lookup = ReasonTable.lookup })
	local coins = Rewards.payout("race", 1, 1)
	local r = eco:grant("u_1", "race", { coins = coins, tokens = Rewards.Activities.race.tokens.win, reputation = 15 })
	H.ok(r.ok and r.granted.coins == coins, "course : " .. tostring(r.err))
	local m = eco:grant("u_1", "mission:weekly_3", { coins = 1500, xp = 1000 })
	H.ok(m.ok, "mission : " .. tostring(m.err))
	H.eq(pd:get("u_1", "economy").daily.coins, coins, "mission non comptée dans le plafond journalier")
	H.eq(eco:grant("u_1", "mission:../x", { coins = 1 }).err, E.UNKNOWN_REASON, "identifiant de mission invalide")
	local ok, err = eco:spend("u_1", "shop_item", { reputation = 1 })
	H.ok(not ok and err == E.INVALID_AMOUNT, "réputation non dépensable")
	H.eq(pd:get("u_1", "wallet").reputation, 15, "réputation versée")
end)

H.test("Config réelle : plafond souple puis plafond dur des pièces d'activité", function()
	local reasons = ReasonTable.build(RealConfig, Rewards, Products)
	local eco, pd = setup({ config = RealConfig, reasons = reasons, lookup = ReasonTable.lookup })
	local soft = RealConfig.DailySoftCaps.coins
	local hard = RealConfig.DailyCaps.coins
	local total = 0
	while total < soft.cap do
		total += eco:grant("u_1", "race", { coins = 200 }).granted.coins
	end
	H.eq(total, soft.cap, "plein tarif jusqu'au plafond souple")
	local r = eco:grant("u_1", "race", { coins = 200 })
	H.eq(r.granted.coins, math.floor(200 * soft.multiplier), "taux réduit au-delà")
	H.ok(r.truncated, "réduction signalée")
	for _ = 1, 500 do
		eco:grant("u_1", "race", { coins = 200 })
	end
	H.eq(pd:get("u_1", "economy").daily.coins, hard, "plafond dur atteint, jamais dépassé")
	H.eq(eco:grant("u_1", "race", { coins = 200 }).granted.coins, 0, "plus rien au-delà du plafond dur")
end)

H.test("écriture du solde en échec après le journal : txId, journal et compteur du jour annulés", function()
	local eco, pd = setup()
	local realMutate = eco.access.mutate
	eco.access.mutate = function(key, section, fn)
		if section == "wallet" then
			return false, "panne simulée"
		end
		return realMutate(key, section, fn)
	end
	local r = eco:grant("u_1", "race", { coins = 100 }, { txId = "tx-fail" })
	H.eq(r.err, E.WRITE_FAILED, "échec remonté")
	local e = pd:get("u_1", "economy")
	H.eq(#e.recentTx, 0, "txId retiré")
	H.eq(#e.journal, 0, "journal annulé")
	H.eq(e.daily.coins or 0, 0, "compteur du jour annulé")
	eco.access.mutate = realMutate
	local r2 = eco:grant("u_1", "race", { coins = 100 }, { txId = "tx-fail" })
	H.ok(r2.ok and not r2.duplicate, "réessai crédité (pas pris pour un doublon)")
	H.eq(pd:get("u_1", "wallet").coins, 100, "solde")
end)

H.finish("economy")
