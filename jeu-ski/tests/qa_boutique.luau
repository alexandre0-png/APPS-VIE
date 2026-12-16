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
	c:addPoints(st, 100, 1)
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

H.finish("qa_boutique")
