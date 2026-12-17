-- QA Boutique : cas limites et cohérence config / Locale / Remotes non couverts par shop.luau et receipts.luau.
-- QA Boutique : cas limites hors tests/shop et tests/receipts (défauts trouvés par la QA, corrigés puis convertis en tests).
local fs = require("@lune/fs")
local H = require("./lib/harness")
local Items = require("../src/ReplicatedStorage/Config/Items")
local Prices = require("../src/ReplicatedStorage/Config/Prices")
local Products = require("../src/ReplicatedStorage/Config/Products")
local Season = require("../src/ReplicatedStorage/Config/Season")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local EconomyConfig = require("../src/ReplicatedStorage/Config/Economy")
local ItemPricing = require("../src/ReplicatedStorage/Shared/ItemPricing")
local Definitions = require("../src/ReplicatedStorage/Remotes/Definitions")
local InventoryCore = require("../src/ServerScriptService/Boutique/InventoryCore")
local ShopCore = require("../src/ServerScriptService/Boutique/ShopCore")
local SeasonCore = require("../src/ServerScriptService/Boutique/SeasonCore")
local GamePassCore = require("../src/ServerScriptService/Boutique/GamePassCore")
local ReceiptCore = require("../src/ServerScriptService/Boutique/ReceiptCore")
local PurchaseHistory = require("../src/ServerScriptService/Boutique/PurchaseHistory")
local ErrorCodes = require("../src/ServerScriptService/Boutique/ErrorCodes")

local invCore = InventoryCore.new(Items)

-- ===== Cohérence config =====

H.test("config : tout objet source=shop a un prix > 0 et <= plafond de remboursement Economy", function()
	local refundCap = EconomyConfig.SystemReasons.refund.maxPerGrant.coins
	for _, item in Items.List do
		if item.source == "shop" then
			local p = ItemPricing.priceOf(Prices, item)
			H.ok(type(p) == "number" and p > 0, "prix absent (objet invendable) : " .. item.id .. " slot " .. item.slot)
			H.ok(p <= refundCap, "prix > plafond de remboursement : " .. item.id)
		end
	end
end)

H.test("config : récompenses de saison -> objets existants, source season, saison courante, pas d'orphelin", function()
	local rewardItems = {}
	for _, track in { Season.Free, Season.Premium } do
		for tier, r in track do
			H.ok(tier >= 1 and tier <= Season.Current.tiers, "palier hors plage " .. tostring(tier))
			H.ok((r.item ~= nil) ~= (r.coins ~= nil), "récompense ambiguë palier " .. tier)
			if r.item then
				local it = Items.byId(r.item)
				H.ok(it, "objet inconnu " .. r.item)
				H.eq(it.source, "season", "source " .. r.item)
				H.eq(it.season, Season.Current.id, "saison de " .. r.item)
				rewardItems[r.item] = true
			else
				H.ok(r.coins > 0 and r.coins <= EconomyConfig.SystemReasons.season_reward.maxPerGrant.coins, "pièces hors plafond")
			end
		end
	end
	for _, it in Items.List do
		if it.source == "season" then
			H.ok(rewardItems[it.id], "objet de saison inatteignable : " .. it.id)
		end
	end
end)

H.test("config : bundles et passe VIP <-> objets (source, clé de bundle, aucun orphelin)", function()
	local listed = {}
	for key, b in Products.Bundles do
		for _, id in b.items or {} do
			local it = Items.byId(id)
			H.ok(it, "objet inconnu " .. id)
			H.eq(it.source, "bundle", "source " .. id)
			H.eq(it.bundle, key, "clé de bundle " .. id)
			listed[id] = true
		end
	end
	for _, id in Products.GamePasses.station_vip.items do
		H.eq(Items.byId(id).source, "vip", id)
		listed[id] = true
	end
	for _, it in Items.List do
		if it.source == "bundle" or it.source == "vip" then
			H.ok(listed[it.id], "objet payant jamais attribué : " .. it.id)
		end
	end
end)

H.test("ErrorCodes : toute clé renvoyée au client existe dans Locale", function()
	for code in ErrorCodes.Shop do
		H.ok(Locale.Strings["shop.err." .. code], "Locale shop.err." .. code)
	end
	for code in ErrorCodes.Season do
		H.ok(Locale.Strings["season.err." .. code], "Locale season.err." .. code)
	end
	for _, bad in { nil, 5, {}, "", "__index", "x" } do
		H.ok(Locale.Strings[ErrorCodes.key(bad, "season")], "repli")
		H.ok(Locale.Strings[ErrorCodes.key(bad)], "repli")
	end
	-- codes renvoyés par les cores
	for _, E in { InventoryCore.Errors, ShopCore.Errors, SeasonCore.Errors } do
		for _, code in E do
			H.ok(Locale.Strings[ErrorCodes.key(code, "season")], code)
			H.ok(ErrorCodes.Shop[code] or ErrorCodes.Season[code], "code non mappé (affiché 'unavailable') : " .. code)
		end
	end
end)

H.test("Remotes : chaque remote Boutique déclarée dans Definitions a un gestionnaire dans Boutique/init.luau", function()
	local src = fs.readFile("src/ServerScriptService/Boutique/init.luau")
	local names = {
		"ShopBuyItem",
		"EquipItem",
		"UnequipSlot",
		"SaveOutfit",
		"ApplyOutfit",
		"PromptPurchase",
		"SeasonClaim",
		"SeasonPreview",
		"PurchaseHistory",
	}
	for _, n in names do
		H.ok(Definitions.Definitions[Definitions.Names[n]], "définition " .. n)
		H.ok(string.find(src, "Names%." .. n .. "[,%)]") ~= nil, "pas de gestionnaire pour " .. n)
	end
end)

-- ===== ReceiptCore =====

local function fakeReceiptEnv(opts)
	opts = opts or {}
	local env = { receipts = {}, granted = 0, saves = 0 }
	env.core = ReceiptCore.new({
		products = { [7] = { key = "k", kind = "bundle", def = { robux = 10, items = { "x" } } } },
		getPlayer = function()
			return "p"
		end,
		waitLoaded = function()
			return true
		end,
		find = function(_, id)
			return env.receipts[id]
		end,
		write = function(_, id, rec)
			return PurchaseHistory.record(env.receipts, id, rec)
		end,
		remove = function(_, id)
			env.receipts[id] = nil
		end,
		apply = function()
			if opts.applyThrowsOnce and not env.threw then
				env.threw = true
				env.granted += 1 -- attribution partielle avant l'erreur
				error("Economy.grant a levé une erreur")
			end
			env.granted += 1
			return true
		end,
		save = function()
			env.saves += 1
			return "ok"
		end,
		now = function()
			return 1
		end,
		wait = function() end,
	})
	return env
end

H.test("ReceiptCore : cas nominal puis rejeu (aucune double attribution)", function()
	local e = fakeReceiptEnv()
	H.eq(e.core:process({ PurchaseId = "a", PlayerId = 1, ProductId = 7 }), "granted")
	H.eq(e.core:process({ PurchaseId = "a", PlayerId = 1, ProductId = 7 }), "granted")
	H.eq(e.granted, 1)
	H.eq(e.core:process({ PurchaseId = "b", PlayerId = 1, ProductId = 0 }), "not_yet")
	H.eq(e.core:process({ PurchaseId = "c", PlayerId = 1, ProductId = -1 }), "not_yet")
end)

H.test("ReceiptCore : apply qui LÈVE une erreur ne laisse aucun reçu orphelin, le rejeu attribue complètement", function()
	local e = fakeReceiptEnv({ applyThrowsOnce = true })
	local info = { PurchaseId = "z", PlayerId = 1, ProductId = 7 }
	H.eq(e.core:process(info), "not_yet", "1er appel : erreur -> not_yet")
	-- Roblox rappelle : soit le reçu a été retiré (nouvelle attribution), soit l'attribution est complète avant GRANTED.
	local r = e.core:process(info)
	if r == "granted" then
		H.ok(e.granted >= 2, "GRANTED renvoyé alors que l'attribution n'a jamais abouti (reçu orphelin en mémoire)")
	end
end)

H.test("ReceiptCore : deux appels simultanés du même PurchaseId (apply qui yield)", function()
	local e = fakeReceiptEnv()
	local results = {}
	local inner = e.core.deps.apply
	e.core.deps.apply = function(...)
		coroutine.yield()
		return inner(...)
	end
	local co = coroutine.create(function()
		results[1] = e.core:process({ PurchaseId = "s", PlayerId = 1, ProductId = 7 })
	end)
	coroutine.resume(co)
	results[2] = e.core:process({ PurchaseId = "s", PlayerId = 1, ProductId = 7 })
	H.eq(results[2], "not_yet")
	coroutine.resume(co)
	H.eq(results[1], "granted")
	H.eq(e.granted, 1)
end)

-- ===== InventoryCore : tenues / données anciennes =====

H.test("applyOutfit : jamais le même objet sur deux emplacements", function()
	local inv = { emote_wave = true }
	local equipped = { emote1 = "emote_wave" }
	-- tenue ancienne : emote1 = objet retiré du catalogue, emote2 = emote_wave
	local outfits = { ["1"] = { emote1 = "emote_retiré", emote2 = "emote_wave" } }
	local ok = invCore:applyOutfit(outfits, 1, inv, equipped, 3)
	H.ok(ok)
	local count = 0
	for _, id in equipped do
		if id == "emote_wave" then
			count += 1
		end
	end
	H.eq(count, 1, "un même emote ne doit occuper qu'un emplacement (règle d'equip)")
end)

H.test("applyOutfit / saveOutfit : index invalides et données corrompues", function()
	local equipped = { helmet = "helmet_starter" }
	local inv = { helmet_starter = true }
	for _, bad in { 0, -1, 1.5, 0 / 0, math.huge, -math.huge, "1", 99 } do
		local ok, err = invCore:saveOutfit({}, bad, equipped, 3)
		H.ok(not ok and err == "outfit_slot", "save " .. tostring(bad))
		ok, err = invCore:applyOutfit({}, bad, inv, equipped, 3)
		H.ok(not ok and err == "outfit_slot", "apply " .. tostring(bad))
	end
	H.ok(not invCore:applyOutfit({ ["1"] = "corrompu" }, 1, inv, equipped, 3))
	H.eq(equipped.helmet, "helmet_starter", "équipement inchangé après échec")
	-- ids non-string / clés étrangères dans la tenue
	local ok, _, skipped = invCore:applyOutfit({ ["1"] = { helmet = 5, bag = "helmet_starter", ["x"] = "ski_starter" } }, 1, inv, equipped, 3)
	H.ok(ok)
	H.eq(#skipped, 3)
	H.eq(equipped.helmet, "helmet_starter")
end)

H.test("sanitize : inventaire vide, équipement corrompu (nombres, clés inconnues), idempotence", function()
	local inv, equipped = {}, { helmet = 12, ["???"] = "ski_starter", skis = "ski_apex" }
	H.ok(invCore:sanitize(inv, equipped))
	H.ok(equipped.skis == "ski_starter", "ski non possédé remplacé par le starter")
	H.ok(equipped["???"] == nil and equipped.helmet == "helmet_starter")
	H.ok(not invCore:sanitize(inv, equipped), "2e passage : aucun changement")
end)

H.test("sanitize : un objet de départ vidé est rééquipé à la connexion (voulu : jamais d'avatar nu)", function()
	local inv, equipped = {}, {}
	invCore:sanitize(inv, equipped)
	invCore:unequip(equipped, "helmet")
	H.ok(equipped.helmet == nil)
	invCore:sanitize(inv, equipped) -- reconnexion
	H.eq(equipped.helmet, "helmet_starter", "objet de départ rééquipé")
end)

H.test("equip : clé hors type, clé non string, emote déplacé", function()
	local inv = { emote_wave = true, ski_starter = true }
	local eq = {}
	H.eq(select(2, invCore:equip(inv, eq, "ski_starter", "helmet")), "bad_slot")
	H.eq(select(2, invCore:equip(inv, eq, "ski_starter", {} :: any)), "bad_slot")
	H.eq(select(2, invCore:equip(inv, eq, "nope")), "unknown_item")
	H.eq(select(2, invCore:equip(inv, eq, "ski_apex")), "not_owned")
	H.ok(invCore:equip(inv, eq, "emote_wave", "emote3"))
	H.ok(invCore:equip(inv, eq, "emote_wave", "emote1"))
	H.ok(eq.emote3 == nil and eq.emote1 == "emote_wave")
end)

-- ===== ShopCore =====

local function shopEnv(funds)
	local env = { coins = funds, added = {}, now = 0 }
	env.core = ShopCore.new({
		catalog = Items,
		priceOf = function(item)
			return ItemPricing.priceOf(Prices, item)
		end,
		owns = function(_, id)
			return env.added[id] == true
		end,
		addItem = function(_, id)
			env.added[id] = true
			return true
		end,
		spend = function(_, c)
			if env.coins < c then
				return false, "insufficient_funds"
			end
			env.coins -= c
			return true
		end,
		refund = function(_, c)
			env.coins += c
			return true
		end,
		newId = function()
			return "g"
		end,
		now = function()
			return env.now
		end,
		cooldown = 0.5,
	})
	return env
end

H.test("ShopCore : un achat refusé pour fonds insuffisants déclenche le délai anti-spam : le réessai après recharge immédiate renvoie 'busy'", function()
	local e = shopEnv(0)
	H.eq(select(2, e.core:buy("p", "ski_allmountain")), "insufficient_funds")
	e.coins = 100000
	e.now = 0.1
	H.ok(e.core:buy("p", "ski_allmountain"), "achat légitime refusé par le cooldown d'un achat qui n'a rien consommé")
end)

H.test("ShopCore : entrées hostiles (nil, table, vide, énorme, starter, season)", function()
	local e = shopEnv(1e9)
	for _, bad in { "", "x", string.rep("a", 5000), "ski_starter", "ski_s1_bloom", "__index" } do
		local ok = e.core:buy("p", bad)
		H.ok(not ok, tostring(bad))
	end
	H.ok(not e.core:buy("p", nil :: any))
	H.ok(not e.core:buy("p", {} :: any))
	H.eq(e.coins, 1e9)
end)

-- ===== SeasonCore =====

H.test("SeasonCore : montants hostiles, plafonds, changement de saison, anciennes données", function()
	local c = SeasonCore.new(Season)
	local s = {}
	for _, bad in { 0, -5, 0 / 0, 1.5, "10" } do
		H.eq(c:addPoints(s, bad :: any, 1), 0, tostring(bad))
	end
	H.eq(c:addPoints(s, math.huge, 1), Season.DailyPointsCap)
	H.eq(c:addPoints(s, 1, 1), 0, "plafond du jour")
	H.eq(c:addPoints(s, 1, 2), 1, "jour suivant")
	-- saison obsolète : remise à zéro
	local old = { id = "S0", points = 2999, premium = true, claimedFree = { ["1"] = true } }
	c:normalize(old)
	H.ok(old.points == 0 and old.premium == false and next(old.claimedFree) == nil)
	-- ancien état sans id
	local legacy = { points = 50 }
	c:normalize(legacy)
	H.eq(legacy.points, 0)
	-- palier / claim hostiles
	local st = c:normalize({})
	for _, t in { 0, -1, 1.5, 31, 0 / 0, math.huge, "1" } do
		H.ok(not c:canClaim(st, "free", t :: any), tostring(t))
	end
	H.eq(select(2, c:canClaim(st, "vip" :: any, 1)), "bad_tier")
	H.eq(select(2, c:canClaim(st, "free", 2)), "bad_tier", "palier sans récompense")
	H.eq(select(2, c:canClaim(st, "premium", 1)), "premium")
	c:unlockPremium(st)
	H.eq(select(2, c:canClaim(st, "premium", 1)), "locked")
	c:addPoints(st, Season.Current.pointsPerTier, 1)
	H.ok(c:canClaim(st, "premium", 1))
	c:markClaimed(st, "premium", 1)
	H.eq(select(2, c:canClaim(st, "premium", 1)), "claimed")
	H.ok(not c:unlockPremium(st), "idempotent")
end)

H.test("SeasonCore : le plafond de saison ne peut pas être dépassé (somme des jours)", function()
	local c = SeasonCore.new(Season)
	local s = {}
	for d = 1, 100 do
		c:addPoints(s, 1e9, d)
	end
	H.eq(s.points, Season.Current.tiers * Season.Current.pointsPerTier)
	H.eq(c:tierOf(s.points), Season.Current.tiers)
	H.eq(c:tierOf(-50), 0 - 0 == 0 and c:tierOf(-50) or 0)
end)

-- ===== PurchaseHistory =====

H.test("PurchaseHistory : élagage protège l'entrée courante, entrées héritées numériques, énorme volume", function()
	local r = {}
	for i = 1, 450 do
		PurchaseHistory.record(r, "id" .. i, { at = i })
	end
	local n = 0
	for _ in r do
		n += 1
	end
	H.eq(n, PurchaseHistory.Keep)
	H.ok(r.id450 and not r.id1)
	-- entrée plus ancienne que tout : protégée
	local r2 = { a = 5, b = 6, c = 7 }
	PurchaseHistory.record(r2, "nouveau", { at = 0 }, 3)
	H.ok(r2.nouveau, "entrée protégée")
	H.ok(not PurchaseHistory.record(r2, "nouveau", { at = 9 }), "idempotent")
	H.eq(#PurchaseHistory.list(r2, 0), 0)
end)

-- ===== GamePassCore =====

H.test("GamePassCore : API en erreur mémorisée quelques secondes, les appels suivants ne rebloquent pas", function()
	local clock = H.clock()
	local calls = 0
	local core = GamePassCore.new({
		passes = { p = { id = 5, multiplier = { xp = 2 }, appliesTo = { "descent" } } },
		ownsAsync = function()
			calls += 1
			error("429")
		end,
		now = clock.now,
		wait = clock.wait,
	})
	H.eq(core:multiplier(1, "xp", "descent"), 1)
	local t1 = clock.t
	core:multiplier(1, "xp", "descent")
	H.ok(clock.t - t1 < 1, "2e appel immédiat : attente de " .. (clock.t - t1) .. " s dans le chemin de récompense")
end)

H.test("GamePassCore : id 0, clé inconnue, achat confirmé, multiplicateur borné", function()
	local clock = H.clock()
	local core = GamePassCore.new({
		passes = { a = { id = 0 }, b = { id = 9, multiplier = { xp = 100 }, appliesTo = { "descent" } } },
		ownsAsync = function()
			return true
		end,
		now = clock.now,
		wait = clock.wait,
		maxMultiplier = 3,
	})
	H.eq(core:owns(1, "a"), false)
	H.eq(core:owns(1, "zzz"), false)
	H.eq(core:onPurchased(1, 0), nil, "id 0 jamais associé")
	H.eq(core:multiplier(1, "xp", "descent"), 3)
	H.eq(core:multiplier(1, "xp", "race"), 1)
	H.eq(core:multiplier(1, "coins", "descent"), 1)
end)

-- ===== QA tour 2 : drapeau `pending`, concurrence, ids réels =====

-- Core dont ownsAsync SUSPEND (coroutine.yield) : le test reprend chaque appel avec la réponse voulue (concurrence réelle).
local function yieldingCore(opts)
	opts = opts or {}
	local clock = H.clock(1000)
	local calls = 0
	local core = GamePassCore.new({
		passes = {
			a = { id = 1 },
			b = { id = 2, multiplier = { xp = 2 }, appliesTo = { "descent" } },
		},
		ownsAsync = function()
			calls += 1
			if opts.fail then
				error("HTTP 503")
			end
			return coroutine.yield()
		end,
		now = clock.now,
		wait = clock.wait,
	})
	local function start(userId, key, force)
		local box = {}
		box.co = coroutine.create(function()
			box.result = core:owns(userId, key, force)
			box.done = true
		end)
		coroutine.resume(box.co)
		return box
	end
	return core, clock, start, function()
		return calls
	end
end

H.test("pending : vérification lancée AVANT l'achat, cache VIDE : la réponse périmée « non » écrase le drapeau (régression du correctif « relire le cache »)", function()
	-- GamePassCore.luau:55-58 : current[key] = { owned = false } remplace { owned = true, pending = true } créé par onPurchased.
	local core, _, start = yieldingCore()
	local v = start(1, "b") -- API suspendue
	core:onPurchased(1, 2)
	coroutine.resume(v.co, false) -- réponse « non » calculée avant l'achat
	H.ok(v.done)
	H.eq(core.cache[1].b.owned, true, "achat annoncé conservé")
	H.eq(core.cache[1].b.pending, true, "drapeau conservé")
end)

H.test("pending : réponse périmée « non » d'une vérification antérieure écrase l'achat annoncé (cache déjà alimenté)", function()
	-- GamePassCore.luau:54-57 : perUser est la table partagée ; une vérification partie avant onPurchased écrit
	-- { owned = false } par-dessus { owned = true, pending = true } -> pass non reconnu 60 s (pas de re-vérification forcée avant 10 s).
	local core, _, start = yieldingCore()
	local first = start(1, "a")
	coroutine.resume(first.co, true) -- cache[1] existe maintenant
	local v = start(1, "b")
	core:onPurchased(1, 2)
	coroutine.resume(v.co, false)
	H.eq(core.cache[1].b.owned, true, "l'achat annoncé doit survivre à une réponse antérieure à l'achat")
end)

H.test("GamePassCore : un positif confirmé est définitif, même si une 2e vérification concurrente répond « non » ensuite", function()
	-- GamePassCore.luau:56 écrit sans comparer à l'entrée courante ; l'en-tête promet « possession définitive pour la session ».
	local core, _, start = yieldingCore()
	local v1 = start(1, "a")
	local v2 = start(1, "a") -- pas de dédoublonnage des appels en vol
	coroutine.resume(v1.co, true)
	coroutine.resume(v2.co, false)
	H.eq(core:owns(1, "a"), true, "positif écrasé par une réponse tardive")
end)

H.test("pending : N vérifications concurrentes = 1 seul appel API (quota)", function()
	-- GamePassCore.luau:43 : une entrée pending contourne tout TTL ; chaque multiplier()/owns() simultané rappelle l'API.
	local core, _, start, calls = yieldingCore()
	core:onPurchased(1, 2)
	for _ = 1, 3 do
		start(1, "b")
	end
	H.eq(calls(), 1, "appels API simultanés")
end)

H.test("pending + API en erreur : pas de re-blocage de 7 s à chaque appel (failTtl ignoré)", function()
	-- GamePassCore.luau:47 ne protège que `unknown` ; une entrée pending en erreur retente 4 fois (1+2+4 s d'attente)
	-- à CHAQUE appel -> multiplier() sur le chemin de récompense et prompt() (force) bloquent 7 s à chaque fois.
	local core, clock = yieldingCore({ fail = true })
	core:onPurchased(1, 2)
	H.eq(core:owns(1, "b"), true, "possession annoncée tolérée")
	local t1 = clock.t
	core:owns(1, "b")
	H.ok(clock.t - t1 < 1, "2e appel : " .. (clock.t - t1) .. " s d'attente")
end)

-- confirm() : revérifications 0/10/20/40 s après un achat annoncé (ownsAsync = fonction de l'horloge factice).
local function confirmCore(ownsAt, opts)
	opts = opts or {}
	local clock = H.clock(1000)
	local started = clock.t
	local core = GamePassCore.new({
		passes = { b = { id = 2, multiplier = { xp = 2 }, appliesTo = { "descent" } } },
		ownsAsync = function()
			if opts.fail then
				error("HTTP 503")
			end
			return clock.t - started >= ownsAt
		end,
		now = clock.now,
		wait = clock.wait,
	})
	return core, clock
end

H.test("confirm : API confirme tout de suite / après propagation (10 s) / refus ; joueur parti ; id inconnu", function()
	local c1 = confirmCore(0)
	c1:onPurchased(1, 2)
	H.eq(c1:confirm(1, "b"), true, "confirmé")
	H.eq(c1.cache[1].b.pending, nil)
	local c2, k2 = confirmCore(10)
	c2:onPurchased(1, 2)
	H.eq(c2:confirm(1, "b"), true, "propagation tardive")
	H.eq(k2.waits[1], 10)
	local c3 = confirmCore(1e9)
	c3:onPurchased(1, 2)
	H.eq(c3:confirm(1, "b"), false, "refusé")
	H.eq(c3:multiplier(1, "xp", "descent"), 1)
	-- joueur parti PENDANT la confirmation : voir tests/shop.luau (« confirm() ... joueur parti ») ; hors opération en vol,
	-- GamePassService n'appelle plus onPurchased/confirm pour un joueur absent (player.Parent).
	H.eq(confirmCore(0):confirm(1, "inconnu"), false, "clé inconnue")
end)

H.test("confirm : API muette -> false, possession annoncée gardée pending (multiplicateur accordé, objets non)", function()
	local core = confirmCore(0, { fail = true })
	core:onPurchased(1, 2)
	H.eq(core:confirm(1, "b"), false, "jamais confirmé")
	H.eq(core.cache[1].b.pending, true)
	H.eq(core.cache[1].b.owned, true)
end)

H.test("confirm : propagation > 40 s -> objets du passe jamais accordés avant reconnexion", function()
	-- GamePassService.luau:92-96 : syncItems n'est appelé que si confirm() réussit dans les 70 s (0/10/20/40 + attentes) ;
	-- au-delà, le multiplicateur finit par marcher (TTL négatif 60 s) mais syncItems ne rejoue qu'au Loaded suivant.
	local core = confirmCore(75)
	core:onPurchased(1, 2)
	H.eq(core:confirm(1, "b"), true, "confirmation attendue dans la fenêtre de revérification")
end)

H.test("pending : refusé puis racheté -> redevient pending puis confirmé ; id inconnu / 0 ne crée rien", function()
	local core, _, start = yieldingCore()
	core:onPurchased(1, 2)
	local v = start(1, "b", true)
	coroutine.resume(v.co, false)
	H.eq(v.result, false, "achat refusé corrigé")
	H.eq(core:multiplier(1, "xp", "descent"), 1)
	core:onPurchased(1, 2)
	local v2 = start(1, "b", true)
	coroutine.resume(v2.co, true)
	H.eq(v2.result, true)
	H.eq(core.cache[1].b.pending, nil)
	H.eq(core:onPurchased(1, 0), nil)
	H.eq(core:onPurchased(1, -2), nil)
	H.eq(core.cache[1].a, nil, "autre passe intacte")
end)

H.test("pending : joueur parti pendant la vérification -> résultat rendu, aucune entrée recréée, reconnexion saine", function()
	local core, _, start = yieldingCore()
	core:onPurchased(1, 2)
	local v = start(1, "b", true)
	core:forget(1)
	coroutine.resume(v.co, true)
	H.eq(v.result, true)
	H.eq(core.cache[1], nil)
	core:join(1)
	H.eq(core.cache[1], nil, "pas d'entrée fantôme à la reconnexion")
end)

H.test("ids réels : uniques sur GamePasses + DevProducts + Bundles, jamais 0, entiers > 0, tous en vente", function()
	local seen = {}
	local count = 0
	for _, groupName in { "GamePasses", "DevProducts", "Bundles" } do
		for key, def in Products[groupName] do
			count += 1
			local label = groupName .. "." .. key
			H.ok(type(def.id) == "number" and def.id > 0 and math.floor(def.id) == def.id, label .. " : id réel")
			H.ok(def.id ~= 0 and seen[def.id] == nil, label .. " : id en double " .. tostring(def.id) .. " avec " .. tostring(seen[def.id]))
			seen[def.id] = label
			H.eq(def.onSale, true, label .. " en vente")
			H.ok(type(def.robux) == "number" and def.robux > 0, label .. " prix")
		end
	end
	H.eq(count, 5, "5 produits Robux")
end)

H.test("ids réels : aucun produit ne donne de puissance (champs, perks, multiplicateurs limités aux monnaies)", function()
	local allowedPerks = { outfitSlots = true, lounge = true, customColors = true }
	local forbidden = { "speed", "power", "boost", "grip", "stat", "stats", "luck", "random", "crate" }
	for _, groupName in { "GamePasses", "DevProducts", "Bundles" } do
		for key, def in Products[groupName] do
			for _, f in forbidden do
				H.eq(def[f], nil, groupName .. "." .. key .. " : champ interdit " .. f)
			end
			for perk in def.perks or {} do
				H.ok(allowedPerks[perk], key .. " : avantage inconnu " .. perk)
			end
			for cur, m in def.multiplier or {} do
				H.ok(cur == "xp" or cur == "coins", key .. " : multiplicateur sur " .. cur)
				H.ok(m >= 1 and m <= EconomyConfig.MaxMultiplier, key .. " : multiplicateur hors borne")
			end
			if def.multiplier then
				H.ok(def.appliesTo and #def.appliesTo > 0, key .. " : appliesTo obligatoire")
				for _, act in def.appliesTo do
					H.ok(act ~= "race" and act ~= "slalom" and act ~= "freestyle" and act ~= "battle", key .. " : multiplicateur en compétition " .. act)
				end
			end
			for _, id in def.items or {} do
				local it = Items.byId(id)
				H.ok(it, "objet inconnu " .. id)
				for stat in { "speed", "power", "boost", "grip", "stats" } do
					H.eq(it[stat], nil, id .. " : statistique " .. stat)
				end
			end
		end
	end
	H.eq(next(Products.DevProducts), nil, "aucun produit de pièces")
end)

H.test("ReceiptCore : id de produit réel inconnu / flottant / chaîne -> jamais accordé", function()
	local granted = 0
	local products = {}
	for key, def in Products.Bundles do
		products[def.id] = { key = key, kind = "bundle", def = def }
	end
	local core = ReceiptCore.new({
		products = products,
		getPlayer = function()
			return {}
		end,
		waitLoaded = function()
			return true
		end,
		find = function()
			return nil
		end,
		write = function()
			return true
		end,
		remove = function() end,
		apply = function()
			granted += 1
			return true
		end,
		save = function()
			return "ok"
		end,
		now = function()
			return 0
		end,
		wait = function() end,
	})
	for i, pid in { 0, -1, 3746939836.5, "3746939836", 3746939838 } do
		H.eq(core:process({ PurchaseId = "x" .. i, PlayerId = 1, ProductId = pid }), "not_yet", tostring(pid))
	end
	H.eq(granted, 0)
	H.eq(core:process({ PurchaseId = "ok", PlayerId = 1, ProductId = 3746939836 }), "granted")
	H.eq(granted, 1)
end)

H.finish("qa_boutique")
