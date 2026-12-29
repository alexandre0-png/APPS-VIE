--!nocheck
-- Campagne « boutique » : la boutique SANS aucun achat réel. Marketplace factice fidèle (tools/emu/lib/platform.luau) :
-- le client demande l'achat par les vraies remotes ou les vrais boutons, le scénario accepte, refuse ou ferme l'invite, la
-- plateforme appelle le vrai callback ProcessReceipt du jeu avec un reçu réaliste.
-- Ce qu'elle prouve : chaque produit et chaque passe (accepté, refusé, fermé, double clic, reçu rejoué, panne DataStore pendant
-- l'achat, départ entre le paiement et le reçu), la monnaie du jeu (refus, déjà possédé, client tricheur), les tenues, les
-- couleurs et le salon VIP, l'historique, le remboursement, et qu'AUCUN achat ne change l'état de jeu (zéro pay-to-win).
-- 2 joueurs : Alice (revient avec 30 000 pièces gagnées en jeu), Bruno (nouveau, 0 pièce).
local Kit = require("../kit")
local B = require("../lib/boutique")
local E, I, P = Kit.E, Kit.I, Kit.P
local CFrame = Kit.CFrame

local Items = require("../../../src/ReplicatedStorage/Config/Items")
local Prices = require("../../../src/ReplicatedStorage/Config/Prices")
local ItemPricing = require("../../../src/ReplicatedStorage/Shared/ItemPricing")
local Products = B.Products

local function priceOf(id: string): number
	return ItemPricing.priceOf(Prices, Items.byId(id))
end

local function statuses(log, from: number, key: string): string
	local out = {}
	for i = from + 1, #log do
		local a = log[i].args
		if a[2] == key then
			table.insert(out, tostring(a[3]))
		end
	end
	return table.concat(out, ",")
end

local function ownsAll(inv, ids): boolean
	for _, id in ids do
		if not (inv and inv[id] == true) then
			return false
		end
	end
	return true
end

return {
	id = "boutique",
	title = "Boutique sans achat réel : produits, passes, pièces, tenues, VIP, remboursement",
	boot = B.boot(),
	run = function(ctx)
		-- Alice revient : profil déjà en stockage, avec des pièces gagnées en jeu.
		B.seed(ctx, 1001, { wallet = { coins = 30000 } })
		local a = ctx:join(1001, "Alice")
		local b = ctx:join(1002, "Bruno")
		B.ready(ctx)
		local mk = B.market(ctx)
		local ds = B.store(ctx)
		local Boutique = ctx:smod("ServerScriptService", "Boutique")
		local resA, resB = ctx:listen(a, "PurchaseResult"), ctx:listen(b, "PurchaseResult")
		local notA, notB = ctx:listen(a, "Notify"), ctx:listen(b, "Notify")
		local invA = ctx:listen(a, "InventoryChanged")
		local walA = ctx:listen(a, "WalletChanged")
		ctx:step("démarrage : profils chargés (Alice 30 000 pièces, Bruno 0)", B.waitLoaded(ctx, a, 30) and B.waitLoaded(ctx, b, 30))
		local base = { a = B.fingerprint(ctx, a), b = B.fingerprint(ctx, b) } -- état de jeu AVANT tout achat

		local function ui(pl, tab: string?)
			local UIC = ctx:cmod(pl, "PlayerScripts", "UIController")
			ctx:onClient(pl, function()
				UIC.openMenu("shop")
			end)
			ctx:run(0.6)
			local menu = I.FindFirstChild(ctx:gui(pl), "SkiMenu")
			if tab and menu then
				local btn = ctx:findGui(pl, "Tab_" .. tab, menu)
				if btn then
					ctx:click(btn)
					ctx:run(1.2)
				end
			end
			return menu, UIC
		end
		local function closeUi(pl)
			local UIC = ctx:cmod(pl, "PlayerScripts", "UIController")
			ctx:onClient(pl, function()
				UIC.closeMenu()
			end)
			ctx:run(0.3)
		end

		ctx:section("ecran", "Ouverture de la boutique : 4 onglets, prix réels égaux aux prix configurés", function()
			local okS, state = B.invoke(ctx, a, "ProductsState")
			ctx:step("ProductsState répond", okS and type(state) == "table", tostring(state))
			ctx:step("aucun produit bloqué : GetProductInfo renvoie le prix de Config/Products", okS and B.count(state.blocked) == 0, okS and B.count(state.blocked))
			ctx:step("aucune alerte « prix réel <> configuré »", #ctx:warningsSince({ w = 0 }, "prix réel") == 0, table.concat(ctx:warningsSince({ w = 0 }, "prix réel"), " | "))
			local menu = ui(a, nil)
			ctx:step("écran boutique construit", menu ~= nil)
			ctx:step("onglet Objets : bouton d'achat en pièces présent", menu and ctx:findGui(a, "Buy_ski_allmountain", menu) ~= nil)
			mk.ms.cfg.catalog[Products.GamePasses.double_progress.id].regional = 149 -- prix régional d'Alice (vu de son client seulement)
			ui(a, "premium")
			local function priceText(key: string): any
				local card = menu and ctx:findGui(a, "Product_" .. key, menu)
				local label = card and ctx:findGui(a, "Price", card)
				return label and P(label).Text
			end
			ctx:step(
				"prix régional affiché (149), prix de base ailleurs (299)",
				priceText("double_progress") == "R$ 149" and priceText("station_vip") == "R$ 299",
				("%s / %s"):format(tostring(priceText("double_progress")), tostring(priceText("station_vip")))
			)
			for _, key in { "station_vip", "double_progress", "season_pass_premium", "starter", "mountain" } do
				local btn = menu and ctx:findGui(a, "Buy_" .. key, menu)
				ctx:step("onglet Premium : bouton du produit « " .. key .. " »", btn ~= nil and P(btn).Active ~= false)
			end
			ui(a, "outfits")
			ctx:step("onglet Tenues : 3 emplacements sans la passe VIP", menu and ctx:findGui(a, "Save_3", menu) ~= nil and ctx:findGui(a, "Save_4", menu) == nil)
			ui(a, "history")
			ctx:step("onglet Historique : s'ouvre sans erreur", menu ~= nil)
			closeUi(a)
		end)

		ctx:section("pieces", "Monnaie du jeu : solde insuffisant, achat, déjà possédé, client tricheur, double clic", function()
			local pSki, pCarve, pHelmet = priceOf("ski_allmountain"), priceOf("ski_powder"), priceOf("helmet_bastion")
			local okB, rB = B.invoke(ctx, b, "ShopBuyItem", "ski_allmountain")
			ctx:step("Bruno (0 pièce) : refus « insufficient_funds »", okB and rB.ok == false and rB.err == "shop.err.insufficient_funds", okB and rB.err or tostring(rB))
			ctx:step("Bruno : rien débité, rien gagné", B.profile(ctx, b, "wallet").coins == 0 and B.profile(ctx, b, "inventory").ski_allmountain == nil)
			local before = B.fingerprint(ctx, a)
			local w0, i0 = #walA, #invA
			local okA, rA = B.invoke(ctx, a, "ShopBuyItem", "ski_allmountain")
			ctx:step("Alice : achat accepté", okA and rA.ok == true, okA and tostring(rA.err) or tostring(rA))
			ctx:run(0.3)
			ctx:step("débit exact du prix serveur", B.profile(ctx, a, "wallet").coins == 30000 - pSki, ("%s (prix %d)"):format(tostring(B.profile(ctx, a, "wallet").coins), pSki))
			ctx:step("objet dans l'inventaire", B.profile(ctx, a, "inventory").ski_allmountain == true)
			ctx:step("client prévenu (WalletChanged, InventoryChanged)", #walA > w0 and #invA > i0, ("%d / %d"):format(#walA - w0, #invA - i0))
			ctx:step(
				"zéro pay-to-win : seul le solde de pièces a changé",
				B.diff(before, B.fingerprint(ctx, a, { ["wallet.coins"] = true })) == "wallet.coins : " .. 30000 .. " → nil",
				B.diff(before, B.fingerprint(ctx, a))
			)
			ctx:run(0.6)
			local ok2, r2 = B.invoke(ctx, a, "ShopBuyItem", "ski_allmountain")
			ctx:step(
				"2e achat du même objet : « already_owned », aucun débit",
				ok2 and r2.ok == false and r2.err == "shop.err.already_owned" and B.profile(ctx, a, "wallet").coins == 30000 - pSki,
				ok2 and r2.err
			)
			local ok3, r3 = B.invoke(ctx, a, "ShopBuyItem", "objet_inexistant")
			ctx:step("objet inconnu : refus", ok3 and r3.ok == false and r3.err == "shop.err.unknown_item", ok3 and r3.err)
			local ok4, r4 = B.invoke(ctx, a, "ShopBuyItem", "jacket_pack_start")
			ctx:step("objet d'un pack Robux : pas achetable en pièces", ok4 and r4.ok == false and r4.err == "shop.err.not_for_sale", ok4 and r4.err)
			ctx:run(1)
			-- Client tricheur : il joint un prix, puis remplace l'identifiant par une table { id, price }.
			local coins0 = B.profile(ctx, a, "wallet").coins
			local ok5, r5 = B.invoke(ctx, a, "ShopBuyItem", "ski_powder", 1)
			ctx:run(0.3)
			local coins1 = B.profile(ctx, a, "wallet").coins
			local got = B.profile(ctx, a, "inventory").ski_powder == true
			ctx:step(
				"tricheur (prix joint = 1) : jamais vendu à un autre prix que celui du serveur",
				ok5 and ((not got and coins1 == coins0) or (got and coins0 - coins1 == pCarve)),
				("objet=%s débit=%d prix serveur=%d réponse=%s"):format(tostring(got), coins0 - coins1, pCarve, ok5 and tostring(r5 and (r5.err or r5.ok)) or tostring(r5))
			)
			ctx:run(1)
			local coins2 = B.profile(ctx, a, "wallet").coins
			local ok6, r6 = B.invoke(ctx, a, "ShopBuyItem", { id = "helmet_bastion", price = 1 })
			ctx:run(0.3)
			ctx:step(
				"tricheur (table à la place de l'identifiant) : refus, aucun débit, aucun objet",
				B.profile(ctx, a, "wallet").coins == coins2 and B.profile(ctx, a, "inventory").helmet_bastion == nil and not (ok6 and type(r6) == "table" and r6.ok == true),
				tostring(ok6) .. " " .. tostring(type(r6) == "table" and r6.err or r6)
			)
			ctx:run(1)
			-- Double clic : deux demandes du même objet dans la même image.
			local coins3 = B.profile(ctx, a, "wallet").coins
			local results = {}
			for n = 1, 2 do
				ctx.w:resume(ctx.w:newThread(function()
					local Remotes = E.require(a.peer, Kit.child(a.peer.services.ReplicatedStorage, "Remotes", "Client"))
					results[n] = Remotes.get("ShopBuyItem"):InvokeServer("helmet_bastion")
				end, { peer = a.peer }))
			end
			ctx:run(1.5)
			local okCount = 0
			for n = 1, 2 do
				if type(results[n]) == "table" and results[n].ok == true then
					okCount += 1
				end
			end
			ctx:step(
				"double clic : un seul achat, un seul débit",
				okCount == 1 and coins3 - B.profile(ctx, a, "wallet").coins == pHelmet,
				("%d accepté(s), débit %d, prix %d"):format(okCount, coins3 - B.profile(ctx, a, "wallet").coins, pHelmet)
			)
		end)

		ctx:section("tenues", "Tenues : équiper, refus d'un objet non possédé, sauvegarder, appliquer, 4e emplacement refusé sans VIP", function()
			local okE, rE = B.invoke(ctx, a, "EquipItem", "ski_allmountain")
			ctx:step("équiper l'objet acheté", okE and rE.ok == true, okE and tostring(rE.err))
			local eq = B.profile(ctx, a, "equipped")
			local slotKey = nil
			for k, id in eq do
				if id == "ski_allmountain" then
					slotKey = k
				end
			end
			ctx:step("équipement serveur à jour", slotKey ~= nil, slotKey)
			local okN, rN = B.invoke(ctx, a, "EquipItem", "ski_aurora")
			ctx:step("équiper un objet non possédé : refus", okN and rN.ok == false and B.profile(ctx, a, "equipped")[slotKey] == "ski_allmountain", okN and rN.err)
			local okW, rW = B.invoke(ctx, a, "EquipItem", "ski_allmountain", "helmet")
			ctx:step("équiper des skis dans l'emplacement du casque : refus", okW and rW.ok == false, okW and rW.err)
			local okS, rS = B.invoke(ctx, a, "SaveOutfit", 1)
			ctx:step(
				"SaveOutfit(1) : tenue enregistrée, 3 emplacements",
				okS and rS.ok == true and rS.slots == 3 and rS.outfits["1"] ~= nil and rS.outfits["1"][slotKey] == "ski_allmountain",
				okS and tostring(rS.err or rS.slots)
			)
			local okH, rH = B.invoke(ctx, a, "EquipItem", "helmet_bastion")
			ctx:step("changer de casque", okH and rH.ok == true, okH and tostring(rH.err))
			ctx:run(0.5)
			local okA2, rA2 = B.invoke(ctx, a, "ApplyOutfit", 1)
			local eq2 = B.profile(ctx, a, "equipped")
			ctx:step(
				"ApplyOutfit(1) : la tenue enregistrée revient (casque de départ)",
				okA2 and rA2.ok == true and eq2.helmet == "helmet_starter" and eq2[slotKey] == "ski_allmountain",
				okA2 and tostring(rA2.err or eq2.helmet)
			)
			local okF, rF = B.invoke(ctx, a, "SaveOutfit", 4)
			ctx:step("SaveOutfit(4) sans VIP : « outfit_slot »", okF and rF.ok == false and rF.err == "shop.err.outfit_slot", okF and rF.err)
			local okC, rC = B.invoke(ctx, a, "SetColor", "jacket", "c2")
			ctx:step("SetColor sans VIP : « no_pass »", okC and rC.ok == false and rC.err == "shop.err.no_pass", okC and rC.err)
			local okCS, rCS = B.invoke(ctx, a, "ColorsState")
			ctx:step("ColorsState sans VIP : owned = false, aucune couleur", okCS and rCS.owned == false and B.count(rCS.colors) == 0)
		end)

		ctx:section("refus", "Produit et passe : invite refusée, invite fermée, puis nouvelle invite possible", function()
			local r0 = #resA
			local p1 = B.buy(ctx, a, "product", "starter", "decline")
			ctx:run(0.5)
			ctx:step("invite ouverte par le serveur pour le Pack Départ", p1 ~= nil and p1.id == Products.Bundles.starter.id and p1.from == "serveur", p1 and p1.from)
			ctx:step("refus : le client reçoit « cancelled »", statuses(resA, r0, "starter") == "cancelled", statuses(resA, r0, "starter"))
			ctx:step("refus : aucun reçu, aucun objet", #mk:pendingReceipts(1001) == 0 and not ownsAll(B.profile(ctx, a, "inventory"), Products.Bundles.starter.items))
			ctx:run(1.6)
			r0 = #resA
			local p2 = B.buy(ctx, a, "product", "starter", "close")
			ctx:run(0.5)
			ctx:step("fermeture de l'invite : « cancelled », réservation levée", p2 ~= nil and p2.state == "closed" and statuses(resA, r0, "starter") == "cancelled", statuses(resA, r0, "starter"))
			ctx:run(1.6)
			r0 = #resA
			local p3 = B.buy(ctx, a, "gamepass", "station_vip", "decline")
			ctx:run(0.5)
			ctx:step(
				"passe refusée : « cancelled », passe non possédée",
				p3 ~= nil and statuses(resA, r0, "station_vip") == "cancelled" and not mk:owns(1001, Products.GamePasses.station_vip.id),
				statuses(resA, r0, "station_vip")
			)
			ctx:step("passe refusée : Boutique.hasVip = false", Boutique.hasVip(a.sp) == false)
			ctx:run(1.6)
			local n0 = #notA
			r0 = #resA
			ctx:fire(a, "PromptPurchase", "product", "produit_inconnu")
			ctx:run(0.6)
			ctx:step(
				"produit inconnu : aucune invite, « failed » + notification",
				mk:open(1001) == nil and statuses(resA, r0, "produit_inconnu") == "failed" and #notA > n0,
				statuses(resA, r0, "produit_inconnu")
			)
			ctx:run(1.6)
		end)

		local starterReceipt
		ctx:section("produit", "Pack Départ accepté par le BOUTON de l'écran : reçu réaliste, ProcessReceipt, objets, sauvegarde, zéro pay-to-win", function()
			local before = B.fingerprint(ctx, a)
			local r0 = #resA
			local menu = ui(a, "premium")
			local btn = menu and ctx:findGui(a, "Buy_starter", menu)
			ctx:step("bouton « Buy_starter » présent", btn ~= nil)
			if btn then
				ctx:click(btn)
			end
			local prompt = B.promptFor(ctx, a, 4)
			ctx:step("clic → remote PromptPurchase → invite Roblox ouverte par le serveur", prompt ~= nil and prompt.id == Products.Bundles.starter.id)
			if not prompt then
				return
			end
			ctx:run(0.5)
			mk:accept(prompt)
			local receipt = prompt.receipt
			starterReceipt = receipt
			ctx:step(
				"reçu réaliste (PurchaseId unique, PlayerId, ProductId, CurrencySpent = prix, PlaceIdWherePurchased)",
				receipt ~= nil
					and #receipt.PurchaseId >= 20
					and receipt.PlayerId == 1001
					and receipt.ProductId == Products.Bundles.starter.id
					and receipt.CurrencySpent == 99
					and receipt.PlaceIdWherePurchased == 1234567,
				receipt and receipt.PurchaseId
			)
			local granted = B.waitUntil(ctx, function()
				return mk:resolved(receipt.PurchaseId)
			end, 30)
			ctx:step("ProcessReceipt renvoie PurchaseGranted", granted, ("%d appel(s)"):format(mk:deliveries(receipt.PurchaseId)))
			ctx:step("un seul appel de ProcessReceipt", mk:deliveries(receipt.PurchaseId) == 1, mk:deliveries(receipt.PurchaseId))
			ctx:run(0.5)
			ctx:step("client : « pending » puis « granted »", statuses(resA, r0, "starter") == "pending,granted", statuses(resA, r0, "starter"))
			local inv = B.profile(ctx, a, "inventory")
			ctx:step("les 3 objets du pack sont dans l'inventaire", ownsAll(inv, Products.Bundles.starter.items))
			local stored = B.stored(ctx, 1001)
			local rec = stored and stored.data.receipts[receipt.PurchaseId]
			ctx:step(
				"reçu ET objets déjà dans le DataStore quand PurchaseGranted est renvoyé",
				rec ~= nil and rec.robux == 99 and rec.key == "starter" and ownsAll(stored.data.inventory, Products.Bundles.starter.items),
				rec and rec.robux
			)
			ctx:step("zéro pay-to-win : état de jeu identique avant / après l'achat", B.diff(before, B.fingerprint(ctx, a)) == "", B.diff(before, B.fingerprint(ctx, a)))
			ctx:run(1.2)
			local buy2 = menu and ctx:findGui(a, "Buy_starter", menu)
			ctx:step("écran : le bouton du pack n'est plus cliquable (possédé)", buy2 == nil or P(buy2).Active == false or P(buy2).AutoButtonColor == false, buy2 and tostring(P(buy2).Active))
			closeUi(a)
			ctx:run(1.6)
			-- pack déjà possédé : le serveur n'ouvre plus d'invite
			r0 = #resA
			ctx:fire(a, "PromptPurchase", "product", "starter")
			ctx:run(0.8)
			ctx:step("pack déjà possédé : aucune nouvelle invite, « failed »", mk:open(1001) == nil and statuses(resA, r0, "starter") == "failed", statuses(resA, r0, "starter"))
			ctx:run(1.6)
		end)

		ctx:section("rejeu", "Reçu rejoué par la plateforme : confirmé de nouveau, rien n'est accordé deux fois", function()
			if not starterReceipt then
				ctx:step("reçu du Pack Départ disponible", false)
				return
			end
			local hist0 = select(2, B.invoke(ctx, a, "PurchaseHistory"))
			local before = B.fingerprint(ctx, a)
			local inv0 = B.count(B.profile(ctx, a, "inventory"))
			local d1 = mk:replay(starterReceipt)
			local d2 = mk:replay(starterReceipt)
			ctx:step("même reçu présenté 2 fois de plus : PurchaseGranted, sans erreur", d1 == "PurchaseGranted" and d2 == "PurchaseGranted", d1 .. " / " .. d2)
			ctx:step("inventaire inchangé", B.count(B.profile(ctx, a, "inventory")) == inv0)
			ctx:step("état de jeu inchangé", B.diff(before, B.fingerprint(ctx, a)) == "", B.diff(before, B.fingerprint(ctx, a)))
			ctx:run(3.5)
			local hist1 = select(2, B.invoke(ctx, a, "PurchaseHistory"))
			ctx:step("historique : toujours une seule ligne pour ce reçu", type(hist0) == "table" and type(hist1) == "table" and #hist1 == #hist0 and #hist1 == 1, type(hist1) == "table" and #hist1)
			-- reçu d'un produit qui n'existe pas dans le jeu : jamais confirmé, rien accordé
			local d3 = mk:replay({ PurchaseId = "faux-recu-0001", PlayerId = 1001, ProductId = 999999, PlaceIdWherePurchased = 1234567, CurrencySpent = 1 })
			ctx:expectWarning("produit inconnu")
			ctx:step("reçu d'un produit inconnu : NotProcessedYet, rien accordé", d3 == "NotProcessedYet" and B.count(B.profile(ctx, a, "inventory")) == inv0, d3)
		end)

		ctx:section("double", "Double clic sur un produit + ordre hostile (reçu AVANT la fin de l'invite) : un seul paiement, un seul octroi", function()
			mk:set("order", "receiptFirst")
			local r0 = #resA
			local p0 = #mk:prompts()
			ctx:fire(a, "PromptPurchase", "product", "mountain")
			ctx:fire(a, "PromptPurchase", "product", "mountain")
			local prompt = B.promptFor(ctx, a, 4)
			ctx:run(0.6)
			local opened = 0
			for i = p0 + 1, #mk:prompts() do
				if mk:prompts()[i].state ~= "ignored" then
					opened += 1
				end
			end
			ctx:step("deux demandes dans la même image : une seule invite ouverte", prompt ~= nil and opened == 1, opened)
			if not prompt then
				return
			end
			mk:accept(prompt)
			local receipt = prompt.receipt
			local granted = B.waitUntil(ctx, function()
				return mk:resolved(receipt.PurchaseId)
			end, 30)
			ctx:run(1)
			ctx:step("reçu confirmé une fois", granted and mk:deliveries(receipt.PurchaseId) == 1, mk:deliveries(receipt.PurchaseId))
			ctx:step("un seul reçu créé", #mk:pendingReceipts(1001) == 0)
			ctx:step("les 5 objets du Pack Montagne accordés", ownsAll(B.profile(ctx, a, "inventory"), Products.Bundles.mountain.items))
			local seq = statuses(resA, r0, "mountain")
			ctx:step("le client reçoit « granted » (la 2e demande a reçu « cancelled »)", string.find(seq, "granted", 1, true) ~= nil and string.find(seq, "cancelled", 1, true) ~= nil, seq)
			-- « pending » arrive ici APRÈS « granted » (fin d'invite après le reçu) : l'écran ne doit pas revenir en attente.
			ctx:run(1.6)
			local n1 = #resA
			ctx:fire(a, "PromptPurchase", "product", "mountain")
			ctx:run(0.8)
			ctx:step(
				"ordre hostile : le pack reste « possédé » (nouvelle demande refusée, aucune invite)",
				mk:open(1001) == nil and statuses(resA, n1, "mountain") == "failed",
				statuses(resA, n1, "mountain")
			)
			local okS, state = B.invoke(ctx, a, "ProductsState")
			ctx:step("ProductsState : Pack Montagne possédé", okS and state.owned.mountain == true)
			mk:set("order", "finishedFirst")
			ctx:run(1.6)
		end)

		ctx:section("panne", "Season Pass acheté PENDANT une panne DataStore : pas confirmé, puis confirmé une seule fois au retour du joueur", function()
			local before = B.fingerprint(ctx, a)
			local r0 = #resA
			ds:outage(nil)
			ctx:expectWarning("tentative") -- réessais de sauvegarde attendus pendant la panne
			ctx:expectWarning("sauvegarde")
			local prompt = B.buy(ctx, a, "product", "season_pass_premium", "accept")
			ctx:step("invite du Season Pass ouverte et payée", prompt ~= nil and prompt.receipt ~= nil)
			if not (prompt and prompt.receipt) then
				ds:restore()
				return
			end
			local pid = prompt.receipt.PurchaseId
			local decided = B.waitUntil(ctx, function()
				for _, d in mk:decisions() do
					if d.purchaseId == pid then
						return true
					end
				end
				return false
			end, 90)
			local decision = nil
			for _, d in mk:decisions() do
				if d.purchaseId == pid then
					decision = d.decision
				end
			end
			ctx:step("panne : ProcessReceipt renvoie NotProcessedYet (sauvegarde non confirmée)", decided and decision == "NotProcessedYet", tostring(decision))
			ctx:step("le reçu reste dû par la plateforme", #mk:pendingReceipts(1001) == 1 and not mk:resolved(pid))
			ctx:step(
				"client : « pending », jamais « granted » pendant la panne",
				statuses(resA, r0, "season_pass_premium") == "pending,pending" or statuses(resA, r0, "season_pass_premium") == "pending",
				statuses(resA, r0, "season_pass_premium")
			)
			local stored = B.stored(ctx, 1001)
			ctx:step("rien dans le DataStore pendant la panne", stored.data.receipts[pid] == nil)
			ds:restore()
			-- Roblox ne rappelle ProcessReceipt qu'au retour du joueur (ou à un autre achat) : Alice se reconnecte.
			ctx:leave(a)
			B.wait(ctx, 8)
			local okBack
			a, okBack = B.join(ctx, 1001, "Alice")
			resA, notA = ctx:listen(a, "PurchaseResult"), ctx:listen(a, "Notify")
			invA, walA = ctx:listen(a, "InventoryChanged"), ctx:listen(a, "WalletChanged")
			ctx:step("Alice revenue, profil chargé", okBack)
			local granted = B.waitUntil(ctx, function()
				return mk:resolved(pid)
			end, 60)
			ctx:step("au retour : ProcessReceipt rappelé avec le MÊME reçu, PurchaseGranted", granted, ("%d appel(s) au total"):format(mk:deliveries(pid)))
			local okP, preview = B.invoke(ctx, a, "SeasonPreview")
			ctx:step("piste premium active", okP and type(preview) == "table" and preview.premium == true, okP and tostring(preview and preview.premium))
			local stored2 = B.stored(ctx, 1001)
			ctx:step("reçu sauvegardé (399 R$ réellement dépensés)", stored2.data.receipts[pid] ~= nil and stored2.data.receipts[pid].robux == 399)
			if not B.LIGHT then
				ctx:waitFor(function()
					return ctx:pos(a) ~= nil and ctx:grounded(a)
				end, 60)
				ctx:run(2)
			end
			ctx:step("zéro pay-to-win : état de jeu identique avant / après", B.diff(before, B.fingerprint(ctx, a)) == "", B.diff(before, B.fingerprint(ctx, a)))
		end)

		ctx:section("depart", "Bruno paie puis quitte AVANT ProcessReceipt : rien d'accordé sans lui, accordé une fois à son retour", function()
			mk:set("receiptDelay", 3)
			local prompt = B.buy(ctx, b, "product", "starter", "accept")
			ctx:step("Bruno paie le Pack Départ", prompt ~= nil and prompt.receipt ~= nil)
			if not (prompt and prompt.receipt) then
				return
			end
			local pid = prompt.receipt.PurchaseId
			ctx:run(0.5)
			ctx:leave(b)
			B.wait(ctx, 6)
			local decision = nil
			for _, d in mk:decisions() do
				if d.purchaseId == pid then
					decision = d.decision
				end
			end
			ctx:step("reçu présenté sans le joueur : NotProcessedYet", decision == "NotProcessedYet", tostring(decision))
			local stored = B.stored(ctx, 1002)
			ctx:step(
				"profil sauvegardé au départ, sans les objets ni le reçu",
				stored ~= nil and stored.lock == nil and stored.data.receipts[pid] == nil and not ownsAll(stored.data.inventory, Products.Bundles.starter.items)
			)
			mk:set("receiptDelay", 0.3)
			B.wait(ctx, 4)
			local okBack
			b, okBack = B.join(ctx, 1002, "Bruno")
			resB, notB = ctx:listen(b, "PurchaseResult"), ctx:listen(b, "Notify")
			ctx:step("Bruno revenu, profil chargé", okBack)
			local granted = B.waitUntil(ctx, function()
				return mk:resolved(pid)
			end, 60)
			ctx:step("retour : reçu confirmé", granted, ("%d appel(s)"):format(mk:deliveries(pid)))
			ctx:step("objets accordés une fois", ownsAll(B.profile(ctx, b, "inventory"), Products.Bundles.starter.items))
			local okH, hist = B.invoke(ctx, b, "PurchaseHistory")
			ctx:step("historique de Bruno : une ligne (pack, 99 R$)", okH and #hist == 1 and hist[1].key == "starter" and hist[1].robux == 99, okH and #hist)
			if not B.LIGHT then
				ctx:waitFor(function()
					return ctx:pos(b) ~= nil and ctx:grounded(b)
				end, 60)
			end
		end)

		ctx:section("passes", "Passes : Station VIP et Double progression achetées (API des passes en panne 2 fois), avantages cosmétiques seulement", function()
			local before = B.fingerprint(ctx, a)
			local r0 = #resA
			mk:failOwns(2) -- les 2 prochaines vérifications réelles échouent (HTTP 503)
			ctx:expectWarning("[GamePass]")
			local prompt = B.buy(ctx, a, "gamepass", "station_vip", "accept")
			ctx:step("invite de la passe ouverte et payée", prompt ~= nil and prompt.state == "accepted")
			local okVip = B.waitUntil(ctx, function()
				return Boutique.hasVip(a.sp) == true
			end, 120)
			ctx:step("possession CONFIRMÉE par UserOwnsGamePassAsync malgré 2 pannes", okVip)
			ctx:run(1)
			ctx:step("client : « pending » puis « granted »", statuses(resA, r0, "station_vip") == "pending,granted", statuses(resA, r0, "station_vip"))
			ctx:run(1)
			ctx:step("les 5 objets VIP accordés", ownsAll(B.profile(ctx, a, "inventory"), Products.GamePasses.station_vip.items))
			local okO, o = B.invoke(ctx, a, "OutfitsState")
			ctx:step("6 emplacements de tenues", okO and o.slots == 6, okO and o.slots)
			local okF, rF = B.invoke(ctx, a, "SaveOutfit", 4)
			ctx:step("SaveOutfit(4) accepté avec la passe", okF and rF.ok == true, okF and tostring(rF.err))
			local okC, rC = B.invoke(ctx, a, "SetColor", "jacket", "c2")
			ctx:step("SetColor(jacket, c2) accepté", okC and rC.ok == true and rC.colors.jacket == "c2", okC and tostring(rC.err))
			local okBad, rBad = B.invoke(ctx, a, "SetColor", "jacket", "c99")
			local colors = Boutique.colorsOf(a.sp)
			ctx:step(
				"couleur hors palette (c99) : refusée par le serveur, la couleur reste c2",
				not (okBad and type(rBad) == "table" and rBad.ok == true) and colors.jacket == "c2",
				tostring(type(rBad) == "table" and rBad.err or rBad)
			)
			ctx:step("zéro pay-to-win : Station VIP ne change aucun état de jeu", B.diff(before, B.fingerprint(ctx, a)) == "", B.diff(before, B.fingerprint(ctx, a)))
			ctx:run(1.6)
			-- Double progression
			r0 = #resA
			local before2 = B.fingerprint(ctx, a)
			local p2 = B.buy(ctx, a, "gamepass", "double_progress", "accept")
			ctx:step("Double progression payée", p2 ~= nil and p2.state == "accepted")
			local okD = B.waitUntil(ctx, function()
				return Boutique.GamePasses.cachedOwns(a.sp, "double_progress") == true
			end, 120)
			ctx:step("Double progression confirmée", okD)
			local after2 = B.fingerprint(ctx, a)
			local allowed = { ["multiplier.descent.xp"] = true, ["multiplier.descent.coins"] = true, ["multiplier.exploration.xp"] = true, ["multiplier.exploration.coins"] = true }
			local other = {}
			for k, v in after2 do
				if before2[k] ~= v and not allowed[k] then
					table.insert(other, k)
				end
			end
			ctx:step("seuls changent les multiplicateurs de la descente libre et de l'exploration (annoncés)", #other == 0, table.concat(other, ", "))
			ctx:step(
				"course, slalom, freestyle, bataille, missions : multiplicateur 1 (aucune récompense de compétition achetable)",
				after2["multiplier.race.xp"] == 1
					and after2["multiplier.race.coins"] == 1
					and after2["multiplier.slalom.xp"] == 1
					and after2["multiplier.freestyle.xp"] == 1
					and after2["multiplier.battle.xp"] == 1
					and after2["multiplier.battle.coins"] == 1
					and after2["multiplier.mission.xp"] == 1
			)
			ctx:step(
				"descente libre : XP ×2, pièces ×1,5 (annoncé)",
				after2["multiplier.descent.xp"] == 2 and after2["multiplier.descent.coins"] == 1.5,
				("%s / %s"):format(tostring(after2["multiplier.descent.xp"]), tostring(after2["multiplier.descent.coins"]))
			)
			ctx:run(1.6)
			r0 = #resA
			ctx:fire(a, "PromptPurchase", "gamepass", "station_vip")
			ctx:run(0.8)
			ctx:step("passe déjà possédée : aucune invite", mk:open(1001) == nil and statuses(resA, r0, "station_vip") == "failed", statuses(resA, r0, "station_vip"))
			-- Bruno n'a aucune passe
			local okNB, rNB = B.invoke(ctx, b, "SetColor", "jacket", "c2")
			ctx:step("Bruno sans passe : SetColor refusé", okNB and rNB.ok == false and rNB.err == "shop.err.no_pass", okNB and rNB.err)
		end)

		local lounge = nil
		-- Entrée dans le salon comme le ferait le client : il déplace son propre personnage (propriété réseau), pas le serveur.
		local function enterLounge(pl)
			local g = lounge
			if not ctx:place(pl, g.exit.x, g.exit.y, g.exit.z, "spawn") then
				return false
			end
			ctx:run(1)
			local target = Kit.Vector3.new(g.interior.cx, g.interior.cy - g.interior.hy + E.HIP + 0.2, g.interior.cz)
			local chr = pl.client.map[ctx:character(pl)]
			local hrp = chr and I.FindFirstChild(chr, "HumanoidRootPart")
			if not hrp then
				return false
			end
			local start = E.partCF(hrp).Position
			local dist = (target - start).Magnitude
			local steps = math.ceil(dist / (14 * ctx.w.dt))
			for s = 1, steps do
				local pos = start:Lerp(target, s / steps)
				ctx:onClient(pl, function()
					hrp.CFrame = CFrame.new(pos)
				end, 0)
				ctx.w:step()
			end
			return true
		end
		ctx:section("salon", "Salon VIP : Bruno (sans passe) reconduit dehors, Alice (passe) reste à l'intérieur", function()
			if B.LIGHT then
				ctx:step("(mode allégé : section non jouée, le village n'existe pas)", true)
				return
			end
			local okG, g = ctx:onServer(function()
				local RS = ctx.server.services.ReplicatedStorage
				local VKit = E.require(ctx.server, Kit.child(RS, "Shared", "VipLoungeKit"))
				local VillageKit = E.require(ctx.server, Kit.child(RS, "Shared", "VillageKit"))
				local Village = E.require(ctx.server, Kit.child(RS, "Config", "Village"))
				return VKit.geometry(Village, VillageKit.layout(Village))
			end)
			lounge = okG and g or nil
			ctx:step("géométrie du salon lue dans la configuration", lounge ~= nil)
			if not lounge then
				return
			end
			local function inside(pl): boolean
				local p = ctx:pos(pl)
				local i = lounge.interior
				return p ~= nil and math.abs(p.X - i.cx) <= i.hx + 1 and math.abs(p.Y - i.cy) <= i.hy + 1 and math.abs(p.Z - i.cz) <= i.hz + 1
			end
			local n0 = #notB
			ctx:step("Bruno marche jusqu'à l'intérieur du salon", enterLounge(b))
			ctx:run(2)
			local pb = ctx:pos(b)
			ctx:step("Bruno n'est plus à l'intérieur (reconduit à la sortie)", not inside(b), pb and ("%.0f, %.0f, %.0f"):format(pb.X, pb.Y, pb.Z))
			local denied = false
			for i = n0 + 1, #notB do
				if notB[i].args[1] == "vip.denied" then
					denied = true
				end
			end
			ctx:step("Bruno reçoit la notification « vip.denied »", denied)
			ctx:step("Alice marche jusqu'à l'intérieur du salon", enterLounge(a))
			ctx:run(3)
			local pa = ctx:pos(a)
			ctx:step("Alice est toujours à l'intérieur après 3 s", inside(a), pa and ("%.0f, %.0f, %.0f"):format(pa.X, pa.Y, pa.Z))
		end)

		ctx:section("remboursement", "Station VIP remboursée : couleurs, salon et emplacements retirés sans reconnexion ; objets déjà accordés conservés", function()
			mk:refundPass(1001, Products.GamePasses.station_vip.id)
			ctx:step("juste après le remboursement : le cache du serveur dit encore « possédée »", Boutique.hasVip(a.sp) == true)
			-- cache « vrai » de Roblox (plusieurs minutes) + balayage du jeu toutes les 180 s
			local lost = B.waitUntil(ctx, function()
				return Boutique.hasVip(a.sp) == false
			end, 600)
			ctx:step("le jeu constate la perte de la passe sans reconnexion", lost, ("%.0f s après le remboursement au plus"):format(600))
			local colors = Boutique.colorsOf(a.sp)
			ctx:step("couleurs VIP retirées du rendu", B.count(colors) == 0)
			local okCS, rCS = B.invoke(ctx, a, "ColorsState")
			ctx:step("ColorsState : owned = false", okCS and rCS.owned == false)
			local okO, o = B.invoke(ctx, a, "OutfitsState")
			ctx:step("emplacements de tenues revenus à 3", okO and o.slots == 3, okO and o.slots)
			local prog = B.profile(ctx, a, "progression")
			ctx:step("le choix de couleur reste en veille dans le profil (rendu si la passe revient)", prog.colors ~= nil and prog.colors.jacket == "c2")
			ctx:step("objets VIP déjà accordés conservés (cosmétiques, choix documenté)", ownsAll(B.profile(ctx, a, "inventory"), Products.GamePasses.station_vip.items))
			ctx:step("Double progression toujours possédée", Boutique.GamePasses.cachedOwns(a.sp, "double_progress") == true)
			if lounge and not B.LIGHT then
				enterLounge(a)
				ctx:run(2)
				local p = ctx:pos(a)
				local i = lounge.interior
				local stillIn = p ~= nil and math.abs(p.X - i.cx) <= i.hx + 1 and math.abs(p.Y - i.cy) <= i.hy + 1 and math.abs(p.Z - i.cz) <= i.hz + 1
				ctx:step("salon : Alice remboursée est reconduite dehors", not stillIn)
			end
		end)

		ctx:section("historique", "Historique des achats : une ligne par achat confirmé, prix réellement payé, plus récent d'abord", function()
			ctx:run(3.5)
			local okH, hist = B.invoke(ctx, a, "PurchaseHistory")
			ctx:step("PurchaseHistory répond", okH and type(hist) == "table", tostring(hist))
			if not (okH and type(hist) == "table") then
				return
			end
			local byKey, n = {}, 0
			for _, h in hist do
				byKey[h.key] = (byKey[h.key] or 0) + 1
				n += 1
			end
			ctx:step(
				"5 lignes : 3 produits + 2 passes, aucune en double",
				n == 5 and byKey.starter == 1 and byKey.mountain == 1 and byKey.season_pass_premium == 1 and byKey.station_vip == 1 and byKey.double_progress == 1,
				n
			)
			local prices = { starter = 99, mountain = 249, season_pass_premium = 399, station_vip = 299, double_progress = 299 }
			local okPrices, sorted = true, true
			for idx, h in hist do
				if h.robux ~= prices[h.key] then
					okPrices = false
				end
				if idx > 1 and hist[idx - 1].at < h.at then
					sorted = false
				end
			end
			ctx:step("Robux de chaque ligne = prix payé (produits) ou prix de base (passes)", okPrices)
			local okEst = true
			for _, h in hist do
				okEst = okEst and h.estimated == (h.kind == "gamepass")
			end
			ctx:step("passes signalés « prix de base », produits « montant payé »", okEst)
			ctx:step("plus récent d'abord", sorted)
			local okS, state = B.invoke(ctx, a, "ProductsState")
			ctx:step(
				"ProductsState : packs, Season Pass et Double progression possédés ; Station VIP remboursée absente",
				okS and state.owned.starter and state.owned.mountain and state.owned.season_pass_premium and state.owned.double_progress and not state.owned.station_vip
			)
			local menu = ui(a, "history")
			ctx:step("écran Historique ouvert après les achats", menu ~= nil)
			closeUi(a)
		end)

		ctx:section("persistance", "Départ et retour : inventaire, équipement, tenues, reçus et passes retrouvés ; aucun reçu rejoué", function()
			local before = { inv = B.profile(ctx, a, "inventory"), eq = B.profile(ctx, a, "equipped"), coins = B.profile(ctx, a, "wallet").coins }
			local receiptsBefore = B.count(B.profile(ctx, a, "receipts"))
			local decisions0 = #mk:decisions()
			ctx:leave(a)
			B.wait(ctx, 8)
			local stored = B.stored(ctx, 1001)
			ctx:step("profil sauvegardé et verrou libéré au départ", stored ~= nil and stored.lock == nil and stored.data.wallet.coins == before.coins)
			local okBack
			a, okBack = B.join(ctx, 1001, "Alice")
			ctx:step("retour : profil chargé", okBack)
			B.wait(ctx, 6)
			local inv, eq = B.profile(ctx, a, "inventory"), B.profile(ctx, a, "equipped")
			local same = B.count(inv) == B.count(before.inv)
			for id in before.inv do
				if inv[id] ~= true then
					same = false
				end
			end
			ctx:step("inventaire identique", same, ("%d / %d objets"):format(B.count(inv), B.count(before.inv)))
			local sameEq = B.count(eq) == B.count(before.eq)
			for k, id in before.eq do
				if eq[k] ~= id then
					sameEq = false
				end
			end
			ctx:step("équipement identique", sameEq)
			local okO, o = B.invoke(ctx, a, "OutfitsState")
			ctx:step("tenue n° 1 retrouvée", okO and o.outfits["1"] ~= nil)
			ctx:step("reçus conservés", B.count(B.profile(ctx, a, "receipts")) == receiptsBefore, B.count(B.profile(ctx, a, "receipts")))
			ctx:step("aucun reçu représenté au retour (tous confirmés)", #mk:decisions() == decisions0 and #mk:pendingReceipts(1001) == 0, #mk:decisions() - decisions0)
			local okD = B.waitUntil(ctx, function()
				return Boutique.GamePasses.cachedOwns(a.sp, "double_progress") == true
			end, 30)
			ctx:step(
				"Double progression reconnue au retour, Station VIP remboursée non",
				okD and Boutique.hasVip(a.sp) == false,
				("double=%s vip=%s"):format(tostring(okD), tostring(Boutique.hasVip(a.sp)))
			)
			local okPS, ps = B.invoke(ctx, a, "ProductsState")
			ctx:step("écran des produits au retour : Double progression affichée « possédée »", okPS and ps.owned.double_progress == true and not ps.owned.station_vip)
			ctx:step("pièces inchangées", B.profile(ctx, a, "wallet").coins == before.coins)
		end)

		ctx:section("fermeture", "Tous quittent, BindToClose : profils libérés", function()
			for _, pl in table.clone(ctx.players) do
				ctx:leave(pl)
			end
			B.wait(ctx, 5)
			Kit.M.close(ctx.w)
			B.wait(ctx, 10)
			local sa, sb = B.stored(ctx, 1001), B.stored(ctx, 1002)
			ctx:step("verrous libérés dans le DataStore", sa ~= nil and sa.lock == nil and sb ~= nil and sb.lock == nil)
			local _ = base
		end)
	end,
}
