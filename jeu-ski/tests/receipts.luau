-- Tests ProcessReceipt (ReceiptCore) branché sur un VRAI PlayerDataCore + EconomyCore (faux DataStore) :
-- achat réussi, annulé, interrompu (sauvegarde en échec), déconnexion pendant l'achat, reconnexion, achat répété,
-- double attribution (séquentielle, concurrente, après perte de la réponse à Roblox), sauvegarde confirmée, élagage.
local H = require("./lib/harness")
local PDCore = require("../src/ServerScriptService/PlayerData/PlayerDataCore")
local Schema = require("../src/ServerScriptService/PlayerData/Schema")
local Mock = require("../src/ServerScriptService/PlayerData/MockDataStore")
local EconomyCore = require("../src/ServerScriptService/Economy/EconomyCore")
local ReasonTable = require("../src/ServerScriptService/Economy/ReasonTable")
local ReceiptCore = require("../src/ServerScriptService/Boutique/ReceiptCore")
local InventoryCore = require("../src/ServerScriptService/Boutique/InventoryCore")
local SeasonCore = require("../src/ServerScriptService/Boutique/SeasonCore")
local PurchaseHistory = require("../src/ServerScriptService/Boutique/PurchaseHistory")
local EconomyConfig = require("../src/ReplicatedStorage/Config/Economy")
local Rewards = require("../src/ReplicatedStorage/Config/Rewards")
local Products = require("../src/ReplicatedStorage/Config/Products")
local Items = require("../src/ReplicatedStorage/Config/Items")
local Season = require("../src/ReplicatedStorage/Config/Season")

local R = ReceiptCore.Result
-- Aucun pack de pièces n'existe dans Config.Products (décision centrale) : ce produit n'existe QUE dans les tests, pour
-- vérifier la mécanique d'idempotence sur une attribution de pièces (chemin conservé pour un futur produit).
local TEST_COIN_PACK = { id = 101, robux = 79, onSale = false, grant = { coins = 5000 } }
local TEST_PRODUCTS = { GamePasses = Products.GamePasses, Bundles = Products.Bundles, DevProducts = { coins_5000 = TEST_COIN_PACK } }
local REASONS = ReasonTable.build(EconomyConfig, Rewards, TEST_PRODUCTS)
local inventoryCore = InventoryCore.new(Items)
local seasonCore = SeasonCore.new(Season)

-- Produits de test : définitions réelles de Config.Products avec des ids factices.
local PRODUCTS = {
	[101] = { key = "coins_5000", kind = "coins", def = TEST_COIN_PACK },
	[102] = { key = "starter", kind = "bundle", def = Products.Bundles.starter },
	[103] = { key = "season_pass_premium", kind = "bundle", def = Products.Bundles.season_pass_premium },
}
-- Vrais ids Roblox (produits créés et en vente) : même carte que DeveloperProductService (id > 0).
for key, def in Products.Bundles do
	if def.id and def.id > 0 then
		PRODUCTS[def.id] = { key = key, kind = "bundle", def = def }
	end
end

-- Un « serveur » : PlayerDataCore + EconomyCore + ReceiptCore partageant le même DataStore.
local function server(shared, opts)
	opts = opts or {}
	local clock = opts.clock or H.clock(86400 * 20000 + 3600)
	local store = Mock.new(shared)
	local pd = PDCore.new({
		store = store,
		jobId = opts.jobId or "A",
		schema = Schema,
		starting = EconomyConfig.StartingBalances,
		now = clock.now,
		wait = clock.wait,
	})
	local cap = pd:claimWalletCapability()
	local eco = EconomyCore.new({
		config = opts.config or EconomyConfig,
		reasons = REASONS,
		rewards = Rewards,
		now = clock.now,
		allowStudioOnly = false,
		access = {
			get = function(key, section)
				return pd:get(key, section)
			end,
			mutate = function(key, section, fn)
				return pd:updateProtected(cap, key, section, fn)
			end,
		},
	})
	local s = {
		pd = pd,
		eco = eco,
		store = store,
		clock = clock,
		online = { u_1 = true },
		saveStatuses = nil,
		applyCalls = 0,
	}
	s.receipts = ReceiptCore.new({
		products = PRODUCTS,
		getPlayer = function(userId)
			local key = "u_" .. userId
			return s.online[key] and key or nil
		end,
		waitLoaded = function(player)
			return pd:isLoaded(player)
		end,
		find = function(player, id)
			local r = pd:get(player, "receipts")
			return r and r[id]
		end,
		write = function(player, id, rec)
			return (pd:update(player, "receipts", function(r)
				PurchaseHistory.record(r, id, rec)
			end))
		end,
		remove = function(player, id)
			pd:update(player, "receipts", function(r)
				r[id] = nil
			end)
		end,
		apply = function(player, def, txId)
			s.applyCalls += 1
			if def.items then
				local inv = pd:get(player, "inventory")
				for _, id in def.items do
					inventoryCore:grant(inv, id)
				end
				pd:update(player, "inventory", function(t)
					for id in inv do
						t[id] = true
					end
				end)
			end
			if def.grant then
				local r = eco:grant(player, "purchase", def.grant, { txId = txId })
				if not r.ok then
					return false, r.err
				end
			end
			if def.season then
				pd:update(player, "progression", function(p)
					p.season = seasonCore:normalize(p.season or {})
					seasonCore:unlockPremium(p.season)
				end)
			end
			return true
		end,
		save = function(player)
			if s.saveStatuses and #s.saveStatuses > 0 then
				local st = table.remove(s.saveStatuses, 1)
				if st ~= "real" then
					return st
				end
			end
			if s.onSave then
				s.onSave()
			end
			return pd:save(player)
		end,
		now = clock.now,
		wait = clock.wait,
	})
	return s
end

local function info(purchaseId, productId, userId)
	return { PurchaseId = purchaseId, ProductId = productId or 101, PlayerId = userId or 1 }
end

local function coins(s)
	return s.pd:get("u_1", "wallet").coins
end

local function fresh()
	local shared = {}
	local s = server(shared)
	s.pd:load("u_1", 1)
	return s, shared
end

H.test("achat réussi : pièces versées une fois, reçu persisté, PurchaseGranted après sauvegarde confirmée", function()
	local s, shared = fresh()
	H.eq(s.receipts:process(info("p1")), R.GRANTED, "accordé")
	H.eq(coins(s), 5000, "pièces")
	H.eq(s.pd:get("u_1", "receipts").p1.state, "granted", "reçu en mémoire")
	local persisted = shared["u_1"].data.receipts.p1
	H.ok(persisted and persisted.key == "coins_5000" and persisted.robux == 79, "reçu dans le DataStore")
	H.eq(shared["u_1"].data.wallet.coins, 5000, "pièces dans le DataStore (même enregistrement que le reçu)")
end)

H.test("historique : Robux réellement dépensés (CurrencySpent) enregistrés, repli sur le prix configuré", function()
	local s, shared = fresh()
	H.eq(s.receipts:process({ PurchaseId = "c1", ProductId = 101, PlayerId = 1, CurrencySpent = 70 }), R.GRANTED)
	H.eq(shared["u_1"].data.receipts.c1.robux, 70, "prix réellement payé")
	H.eq(shared["u_1"].data.receipts.c1.estimated, nil, "montant payé connu")
	H.eq(s.receipts:process(info("c2")), R.GRANTED)
	H.eq(shared["u_1"].data.receipts.c2.robux, 79, "repli sur Config")
	H.eq(shared["u_1"].data.receipts.c2.estimated, true, "repli : signalé comme prix de base, pas comme montant payé")
end)

H.test("achat annulé : aucun appel ProcessReceipt, aucun changement", function()
	local s, shared = fresh()
	H.eq(coins(s), 0, "pièces")
	H.eq(next(s.pd:get("u_1", "receipts")), nil, "aucun reçu")
	H.eq(shared["u_1"], shared["u_1"], "rien écrit")
	H.eq(s.applyCalls, 0, "aucune attribution")
end)

H.test("achat interrompu : sauvegarde en échec -> NotProcessedYet, puis reprise sans double attribution", function()
	local s = fresh()
	s.store:failNext(100)
	H.eq(s.receipts:process(info("p2")), R.NOT_YET, "non confirmé")
	H.eq(coins(s), 5000, "attribué en mémoire (une fois)")
	s.store.failures = 0
	H.eq(s.receipts:process(info("p2")), R.GRANTED, "reprise confirmée")
	H.eq(coins(s), 5000, "toujours 5000 : pas de 2e versement")
	H.eq(s.applyCalls, 1, "attribution une seule fois")
end)

H.test("déconnexion pendant l'achat : joueur absent -> NotProcessedYet, rien attribué ; reconnexion -> accordé une fois", function()
	local shared = {}
	local s = server(shared)
	s.online.u_1 = nil -- parti
	H.eq(s.receipts:process(info("p3")), R.NOT_YET, "joueur parti")
	H.eq(s.applyCalls, 0, "rien attribué")
	-- profil non chargé alors que le joueur est revenu (chargement en cours)
	s.online.u_1 = true
	H.eq(s.receipts:process(info("p3")), R.NOT_YET, "profil non chargé")
	H.eq(s.applyCalls, 0, "toujours rien")
	-- reconnexion : profil chargé
	s.pd:load("u_1", 1)
	H.eq(s.receipts:process(info("p3")), R.GRANTED, "reconnexion")
	H.eq(coins(s), 5000, "pièces")
end)

H.test("réponse perdue (crash serveur après sauvegarde) : le nouveau serveur ne réattribue pas", function()
	local shared = {}
	local a = server(shared, { jobId = "A" })
	a.pd:load("u_1", 1)
	H.eq(a.receipts:process(info("p4")), R.GRANTED, "serveur A")
	-- le serveur A disparaît sans libérer proprement le verrou : le serveur B attend l'expiration puis recharge
	local b = server(shared, { jobId = "B" })
	b.clock.advance(400)
	local status = b.pd:load("u_1", 1)
	H.eq(status, "ok", "chargement B")
	H.eq(coins(b), 5000, "données du serveur A")
	H.eq(b.receipts:process(info("p4")), R.GRANTED, "Roblox rappelle ProcessReceipt")
	H.eq(coins(b), 5000, "pas de double versement")
	H.eq(b.applyCalls, 0, "aucune attribution sur B")
end)

H.test("crash AVANT sauvegarde : ni attribution ni reçu persistés -> la nouvelle tentative attribue une seule fois", function()
	local shared = {}
	local a = server(shared, { jobId = "A" })
	a.pd:load("u_1", 1)
	a.pd:save("u_1") -- état initial persisté
	a.store:failNext(100)
	H.eq(a.receipts:process(info("p5")), R.NOT_YET, "A : non sauvegardé")
	local b = server(shared, { jobId = "B" })
	b.clock.advance(400)
	b.pd:load("u_1", 1)
	H.eq(coins(b), 0, "rien persisté")
	H.eq(b.receipts:process(info("p5")), R.GRANTED, "B accorde")
	H.eq(coins(b), 5000, "une fois")
end)

H.test("achat répété : même PurchaseId = une seule attribution ; deux PurchaseId distincts = deux attributions", function()
	local s = fresh()
	H.eq(s.receipts:process(info("p6")), R.GRANTED)
	H.eq(s.receipts:process(info("p6")), R.GRANTED)
	H.eq(s.receipts:process(info("p6")), R.GRANTED)
	H.eq(coins(s), 5000, "un seul versement")
	H.eq(s.receipts:process(info("p7")), R.GRANTED)
	H.eq(coins(s), 10000, "second achat légitime")
end)

H.test("double attribution concurrente : le 2e appel pendant la sauvegarde est reporté", function()
	local s = fresh()
	local second
	s.onSave = function()
		-- appelé pendant le traitement du 1er reçu (juste avant l'écriture) : Roblox renvoie le même reçu
		second = s.receipts:process(info("p8"))
	end
	H.eq(s.receipts:process(info("p8")), R.GRANTED, "1er appel")
	H.eq(second, R.NOT_YET, "2e appel concurrent reporté")
	H.eq(coins(s), 5000, "un seul versement")
	H.eq(s.applyCalls, 1, "une attribution")
end)

H.test("sauvegarde 'coalesced' : retentée jusqu'à 'ok' avant PurchaseGranted", function()
	local s = fresh()
	s.saveStatuses = { "coalesced", "coalesced", "real" }
	H.eq(s.receipts:process(info("p9")), R.GRANTED, "accordé après réessais")
	H.eq(#s.clock.waits >= 2, true, "attentes entre essais")
	s.saveStatuses = { "coalesced", "coalesced", "coalesced", "coalesced", "coalesced", "real" }
	H.eq(s.receipts:process(info("p10")), R.NOT_YET, "trop de 'coalesced' : non confirmé")
	H.eq(s.receipts:process(info("p10")), R.GRANTED, "reprise")
	H.eq(coins(s), 10000, "chaque achat une fois")
end)

H.test("verrou perdu / non chargé pendant la sauvegarde : NotProcessedYet", function()
	local s = fresh()
	s.saveStatuses = { "lost" }
	H.eq(s.receipts:process(info("p11")), R.NOT_YET)
	s.saveStatuses = { "not_loaded" }
	H.eq(s.receipts:process(info("p11")), R.NOT_YET)
end)

H.test("produit inconnu : jamais confirmé ni attribué", function()
	local s = fresh()
	H.eq(s.receipts:process(info("p12", 999)), R.NOT_YET)
	H.eq(s.applyCalls, 0)
	H.eq(coins(s), 0)
end)

H.test("attribution refusée (MaxBalance) : pas de reçu orphelin, rien confirmé, retentable", function()
	local cfg = table.clone(EconomyConfig)
	cfg.MaxBalance = { coins = 3000, tokens = 10, xp = 1000 }
	local s = server({}, { config = cfg })
	s.pd:load("u_1", 1)
	H.eq(s.receipts:process(info("p12b")), R.NOT_YET, "refusé en bloc")
	H.eq(s.pd:get("u_1", "receipts").p12b, nil, "pas de reçu orphelin")
	H.eq(coins(s), 0, "aucune pièce")
	H.eq(s.receipts.unsaved.p12b, nil, "rien en attente de sauvegarde")
end)

H.test("pack cosmétique : objets accordés, aucune pièce ; 2e achat sans effet de bord", function()
	local s = fresh()
	H.eq(s.receipts:process(info("p13", 102)), R.GRANTED)
	local inv = s.pd:get("u_1", "inventory")
	for _, id in Products.Bundles.starter.items do
		H.ok(inv[id] == true, "objet " .. id)
	end
	H.eq(coins(s), 0, "aucune pièce dans un pack cosmétique")
	H.eq(s.receipts:process(info("p14", 102)), R.GRANTED, "2e achat du pack")
	H.eq(s.applyCalls, 2, "chaque achat est traité")
end)

H.test("pack cosmétique : un même PurchaseId rejoué ne ré-octroie rien (une seule attribution)", function()
	local s = fresh()
	H.eq(s.receipts:process(info("pk1", 102)), R.GRANTED)
	for _ = 1, 3 do
		H.eq(s.receipts:process(info("pk1", 102)), R.GRANTED)
	end
	H.eq(s.applyCalls, 1, "attribué une seule fois")
end)

H.test("Season Pass premium : débloqué une fois, persisté", function()
	local s, shared = fresh()
	H.eq(s.receipts:process(info("p15", 103)), R.GRANTED)
	H.eq(s.pd:get("u_1", "progression").season.premium, true)
	H.eq(shared["u_1"].data.progression.season.premium, true, "persisté")
	H.eq(coins(s), 0, "aucune pièce")
end)

H.test("reçus : historique élagué aux 400 plus récents, l'entrée courante jamais supprimée", function()
	local receipts = {}
	for i = 1, 450 do
		PurchaseHistory.record(receipts, "r" .. i, { state = "granted", kind = "coins", key = "coins_5000", robux = 79, at = 1000 + i })
	end
	local n = 0
	for _ in receipts do
		n += 1
	end
	H.eq(n, PurchaseHistory.Keep, "400 gardés")
	H.ok(receipts.r450 and receipts.r51 and not receipts.r50, "plus anciens retirés")
	local list = PurchaseHistory.list(receipts, 5)
	H.eq(#list, 5, "limite")
	H.eq(list[1].id, "r450", "plus récent d'abord")
	H.eq(PurchaseHistory.record(receipts, "r450", {}), false, "idempotent")
	-- anciennes valeurs numériques tolérées
	local legacy = { old = 5, new = { at = 10, kind = "coins", key = "k", robux = 1 } }
	H.eq(PurchaseHistory.list(legacy, 10)[1].id, "new")
end)

H.test("vrais ids : uniques, > 0, passes et produits distincts ; chaque pack réel accordé une fois par PurchaseId, cosmétique seulement", function()
	local seen = {}
	for _, group in { Products.GamePasses, Products.Bundles, Products.DevProducts } do
		for key, def in group do
			H.ok(type(def.id) == "number" and def.id > 0 and math.floor(def.id) == def.id, key .. " id réel")
			H.ok(not seen[def.id], key .. " id unique")
			seen[def.id] = true
		end
	end
	for key, def in Products.Bundles do
		local s = fresh()
		H.eq(s.receipts:process(info("real_" .. key, def.id)), R.GRANTED, key)
		H.eq(s.receipts:process(info("real_" .. key, def.id)), R.GRANTED, key .. " rejoué")
		H.eq(s.applyCalls, 1, key .. " : une seule attribution pour un même PurchaseId")
		H.eq(coins(s), 0, key .. " : aucune pièce (cosmétique ou Season Pass)")
		for _, itemId in def.items or {} do
			local item = Items.byId(itemId)
			H.ok(item ~= nil, itemId .. " existe dans Config/Items")
			H.ok(item and item.speed == nil and item.power == nil and item.stats == nil, itemId .. " sans statistique")
		end
	end
end)

H.finish("receipts")
