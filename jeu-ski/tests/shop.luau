-- Tests catalogue (règles du cahier des charges), InventoryCore, ShopCore, SeasonCore, GamePassCore.
local H = require("./lib/harness")
local Items = require("../src/ReplicatedStorage/Config/Items")
local Prices = require("../src/ReplicatedStorage/Config/Prices")
local Products = require("../src/ReplicatedStorage/Config/Products")
local Season = require("../src/ReplicatedStorage/Config/Season")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local ShopConfig = require("../src/ReplicatedStorage/Config/Shop")
local Economy = require("../src/ReplicatedStorage/Config/Economy")
local Rewards = require("../src/ReplicatedStorage/Config/Rewards")
local InventoryCore = require("../src/ServerScriptService/Boutique/InventoryCore")
local ShopCore = require("../src/ServerScriptService/Boutique/ShopCore")
local SeasonCore = require("../src/ServerScriptService/Boutique/SeasonCore")
local GamePassCore = require("../src/ServerScriptService/Boutique/GamePassCore")

local ItemPricing = require("../src/ReplicatedStorage/Shared/ItemPricing")
local ErrorCodes = require("../src/ServerScriptService/Boutique/ErrorCodes")
local EconomyCore = require("../src/ServerScriptService/Economy/EconomyCore")
local inv = InventoryCore.new(Items)

local function isInt(n)
	return type(n) == "number" and n >= 0 and math.floor(n) == n
end

-- ===== Catalogue =====

H.test("catalogue : emplacements, raretés et sources valides ; aucune statistique de performance", function()
	local rarities, sources = {}, {}
	for _, r in Items.Rarities do
		rarities[r] = true
	end
	for _, src in Items.Sources do
		sources[src] = true
	end
	local forbidden = { speed = true, power = true, stats = true, boost = true, grip = true, aerodynamics = true, handling = true }
	for _, item in Items.List do
		H.ok(Items.Slots[item.slot], "emplacement " .. item.id)
		H.ok(rarities[item.rarity], "rareté " .. item.id)
		H.ok(sources[item.source], "source " .. item.id)
		for field in item do
			H.ok(not forbidden[field], "champ de performance interdit " .. field .. " sur " .. item.id)
		end
		H.ok(item.name ~= "" or item.nameKey, "nom " .. item.id)
		if item.nameKey then
			H.ok(Locale.Strings[item.nameKey], "traduction " .. item.nameKey)
		end
		H.ok(not string.find(item.id, "^_"), "id sans underscore initial")
	end
	for _, slot in Items.SlotOrder do
		H.ok(Items.Slots[slot], "ordre " .. slot)
		H.ok(Locale.Strings["slot." .. slot], "libellé " .. slot)
	end
	for _, r in Items.Rarities do
		H.ok(Locale.Strings["rarity." .. r], "libellé rareté " .. r)
	end
end)

H.test("catalogue : 16 types d'équipement demandés couverts, 5 raretés utilisées", function()
	local slots, rarities = {}, {}
	for _, item in Items.List do
		slots[item.slot] = true
		rarities[item.rarity] = true
	end
	for _, s in
		{
			"skis",
			"snowboard",
			"poles",
			"bindings_ski",
			"boots_ski",
			"helmet",
			"goggles",
			"gloves",
			"jacket",
			"pants",
			"bag",
			"accessory",
			"trail",
			"emote",
			"title",
			"badge",
		}
	do
		H.ok(slots[s], "type " .. s)
	end
	for _, r in Items.Rarities do
		H.ok(rarities[r], "rareté utilisée " .. r)
	end
end)

H.test("catalogue : aucun prix en dur ; prix dérivés de Config/Prices dans le palier ; prestige sans avantage", function()
	for _, item in Items.List do
		H.eq(item.price, nil, "pas de prix dans Items " .. item.id)
		local price = ItemPricing.priceOf(Prices, item)
		if item.source == "shop" then
			local t = Prices.Tiers[item.tier]
			H.ok(t and isInt(price) and price >= t.min and price <= t.max and price > 0, "prix " .. item.id)
		else
			H.eq(price, nil, "pas de prix en pièces " .. item.id)
		end
	end
	H.ok(Prices.Tiers.prestige.cosmeticOnly, "prestige visuel")
end)

H.test("catalogue : la rareté n'impose pas le prix (au moins un rare/épique par palier bas et un commun cher n'est pas requis)", function()
	-- Rareté visuelle : des objets rares existent aux paliers standard à avancé, pas seulement au sommet.
	local seen = {}
	for _, item in Items.List do
		if item.source == "shop" then
			seen[item.rarity] = seen[item.rarity] or {}
			seen[item.rarity][item.tier] = true
		end
	end
	H.ok(seen.uncommon.standard and seen.uncommon.intermediate, "peu commun sur plusieurs paliers")
end)

H.test("catalogue : objets de départ gratuits et uniques par emplacement ; discipline cohérente", function()
	local perSlot = {}
	for _, id in Items.StarterIds do
		local item = Items.byId(id)
		H.ok(item and item.source == "starter", "départ " .. id)
		perSlot[item.slot] = (perSlot[item.slot] or 0) + 1
		H.eq(perSlot[item.slot], 1, "un seul objet de départ pour " .. item.slot)
	end
	for key, slot in
		{
			bindings_ski = "ski",
			bindings_board = "snowboard",
			boots_ski = "ski",
			boots_board = "snowboard",
			skis = "ski",
			snowboard = "snowboard",
			poles = "ski",
		}
	do
		H.eq(Items.Slots[key].discipline, slot, "discipline " .. key)
	end
end)

H.test("catalogue : objets season/vip/bundle/reward rattachés à une source réelle", function()
	local inSeason, inBundle, inVip = {}, {}, {}
	for _, track in { Season.Free, Season.Premium } do
		for _, r in track do
			if r.item then
				inSeason[r.item] = true
			end
		end
	end
	for _, b in Products.Bundles do
		for _, id in b.items or {} do
			inBundle[id] = true
			H.ok(Items.byId(id), "pack : objet inconnu " .. id)
		end
	end
	for _, p in Products.GamePasses do
		for _, id in p.items or {} do
			inVip[id] = true
			H.ok(Items.byId(id), "passe : objet inconnu " .. id)
		end
	end
	for _, item in Items.List do
		if item.source == "season" then
			H.ok(inSeason[item.id], "saison orpheline " .. item.id)
			H.eq(item.season, Season.Current.id, "saison " .. item.id)
		elseif item.source == "bundle" then
			H.ok(inBundle[item.id], "pack orphelin " .. item.id)
		elseif item.source == "vip" then
			H.ok(inVip[item.id], "vip orphelin " .. item.id)
		elseif item.source == "reward" then
			H.ok(item.reward, "récompense sans succès " .. item.id)
		end
	end
	for id in inSeason do
		H.ok(Items.byId(id) and Items.byId(id).source == "season", "récompense de saison " .. id)
	end
	for id in inBundle do
		H.eq(Items.byId(id).source, "bundle", "objet de pack " .. id)
	end
end)

H.test("Products : tous en vente (ordre utilisateur 2026-12-16), ids réels, aucun achat de vitesse, aucun plafond de confirmation de prix", function()
	local over = 0
	for _, group in { Products.GamePasses, Products.DevProducts, Products.Bundles } do
		for key, p in group do
			H.eq(p.onSale, true, key .. " onSale")
			H.eq(type(p.id), "number", key .. " id numérique (créé sur Roblox le 2026-12-16)")
			if p.robux > Products.ConfirmAboveRobux then
				over += 1
			end
		end
	end
	H.eq(over, 0, "plus de plafond de confirmation (instruction utilisateur 2026-12-16 : pas de limite de prix)")
	H.eq(Products.Bundles.season_pass_premium.robux, 399)
	-- Aucune vente de pièces (décision centrale) : ni pack, ni pièces dans un pack cosmétique.
	H.eq(next(Products.DevProducts), nil, "aucun pack de pièces")
	for key, b in Products.Bundles do
		H.eq(b.grant, nil, "pas de pièces dans " .. key)
	end
	for _, tier in Prices.Tiers do
		H.eq(tier.power, nil, "aucune puissance par palier")
	end
end)

H.test("Season Pass : aucun palier ni saut de palier à vendre (seule la piste premium se débloque)", function()
	for group, products in { GamePasses = Products.GamePasses, DevProducts = Products.DevProducts, Bundles = Products.Bundles } do
		for key, p in products do
			H.ok(not string.find(key, "tier") and not string.find(key, "skip") and not string.find(key, "level"), group .. "." .. key)
			H.eq(p.points, nil, key .. " ne vend pas de points de saison")
			H.eq(p.tiers, nil, key .. " ne vend pas de paliers")
		end
	end
	H.ok(Products.Bundles.season_pass_premium.season, "le produit saison ne fait qu'ouvrir la piste premium")
	H.eq(Products.Bundles.season_pass_premium.items, nil)
	H.eq(Products.Bundles.season_pass_premium.grant, nil)
	H.eq(SeasonCore.new(Season).addTier, nil)
	H.eq(SeasonCore.new(Season).setPoints, nil)
end)

H.test("Double progression : ne s'applique ni aux classements, ni aux records, ni aux compétitions/batailles (roam seulement)", function()
	local roam = { descent = true, exploration = true }
	local forbidden = { "race", "slalom", "freestyle", "battle", "mission_daily", "mission_weekly" }
	for key, p in Products.GamePasses do
		if p.multiplier then
			H.ok(type(p.appliesTo) == "table" and #p.appliesTo > 0, key .. " : appliesTo obligatoire pour un multiplicateur")
			for _, a in p.appliesTo do
				H.ok(roam[a] and Rewards.Activities[a], key .. " : activité non autorisée " .. a)
				H.ok(not table.find(forbidden, a), key .. " : " .. a)
			end
			for _, a in forbidden do
				H.ok(not table.find(p.appliesTo, a), key .. " ne doit pas multiplier " .. a)
			end
		end
	end
end)

H.test("Saison : récompenses valides, pièces <= plafond du motif season_reward, points par activité connus", function()
	local cap = Economy.SystemReasons.season_reward.maxPerGrant.coins
	for _, track in { Season.Free, Season.Premium } do
		for tier, r in track do
			H.ok(isInt(tier) and tier >= 1 and tier <= Season.Current.tiers, "palier " .. tier)
			H.ok((r.item ~= nil) ~= (r.coins ~= nil), "une seule récompense par palier")
			if r.coins then
				H.ok(isInt(r.coins) and r.coins <= cap, "pièces <= plafond")
			end
			if r.item then
				H.ok(Items.byId(r.item), "objet " .. r.item)
			end
		end
	end
	for activity, pts in Season.PointsByActivity do
		H.ok(Rewards.Activities[activity] or string.find(activity, "^mission_"), "activité " .. activity)
		H.ok(isInt(pts) and pts > 0, "points " .. activity)
	end
	H.ok(Season.DailyPointsCap >= 100, "au moins un palier par jour atteignable")
	H.ok(Locale.Strings[Season.Current.nameKey], "nom de saison traduit")
end)

H.test("Locale boutique : toutes les clés shop.err.* utilisées par les services existent en 6 langues", function()
	for _, e in
		{
			"unknown_item",
			"not_for_sale",
			"already_owned",
			"insufficient_funds",
			"busy",
			"not_loaded",
			"not_owned",
			"bad_slot",
			"outfit_slot",
			"not_on_sale",
			"already_have",
		}
	do
		local entry = Locale.Strings["shop.err." .. e]
		H.ok(entry, e)
		for _, lang in Locale.Languages do
			H.ok(entry[lang] and #entry[lang] > 0, e .. " " .. lang)
		end
	end
end)

H.test("erreurs : tout code produit par la Boutique ou l'Economy a une clé de Locale en 6 langues, jamais de code interne exposé", function()
	local function check(key, code)
		local entry = Locale.Strings[key]
		H.ok(entry, "clé manquante " .. key .. " pour " .. tostring(code))
		for _, lang in Locale.Languages do
			H.ok(entry[lang] and #entry[lang] > 0, key .. " " .. lang)
		end
	end
	local shopCodes = {}
	for _, group in { ShopCore.Errors, InventoryCore.Errors } do
		for _, code in group do
			table.insert(shopCodes, code)
		end
	end
	for _, code in { "not_on_sale", "already_have", "not_loaded", "over_max_balance" } do
		table.insert(shopCodes, code)
	end
	for _, code in shopCodes do
		check(ErrorCodes.key(code), code)
		H.eq(ErrorCodes.key(code), "shop.err." .. code, "clé " .. code)
	end
	for _, code in SeasonCore.Errors do
		check(ErrorCodes.key(code, "season"), code)
		H.eq(ErrorCodes.key(code, "season"), "season.err." .. code)
	end
	-- Codes internes d'Economy et inconnus : jamais exposés, remplacés par "unavailable".
	for _, code in EconomyCore.Errors do
		local key = ErrorCodes.key(code)
		check(key, code)
		if code ~= "insufficient_funds" and code ~= "not_loaded" and code ~= "over_max_balance" then
			H.eq(key, "shop.err.unavailable", "code interne masqué " .. code)
		end
	end
	H.eq(ErrorCodes.key(nil), "shop.err.unavailable")
	H.eq(ErrorCodes.key({} :: any), "shop.err.unavailable")
	H.eq(ErrorCodes.key("locked"), "shop.err.unavailable", "code de saison hors portée saison")
end)

-- ===== InventoryCore =====

local function starterState()
	local i, e = {}, {}
	inv:sanitize(i, e)
	return i, e
end

H.test("inventaire : départ équipé, sanitize idempotent", function()
	local i, e = starterState()
	H.eq(e.skis, "ski_starter")
	H.eq(e.snowboard, "board_starter")
	H.eq(e.bindings_ski, "bindski_starter")
	H.eq(e.jacket, "jacket_starter")
	H.eq(inv:sanitize(i, e), false, "2e passage sans changement")
end)

H.test("inventaire : équiper exige la possession et le bon emplacement ; id inconnu refusé", function()
	local i, e = starterState()
	H.eq(select(2, inv:equip(i, e, "ski_apex")), "not_owned")
	H.eq(select(2, inv:equip(i, e, "nope")), "unknown_item")
	H.eq(select(2, inv:equip(i, e, 42 :: any)), "unknown_item")
	inv:grant(i, "ski_apex")
	H.eq(select(2, inv:equip(i, e, "ski_apex", "helmet")), "bad_slot")
	H.eq(e.skis, "ski_starter", "refus sans modification")
	H.ok(inv:equip(i, e, "ski_apex"))
	H.eq(e.skis, "ski_apex")
	H.eq(inv:grant(i, "ski_apex"), "owned")
	H.eq(inv:grant(i, "nope"), "unknown")
end)

H.test("inventaire : compatibilité ski/snowboard (loadout par discipline)", function()
	local i, e = starterState()
	local ski = inv:loadout(e, "ski")
	local board = inv:loadout(e, "snowboard")
	H.eq(ski.skis, "ski_starter")
	H.eq(ski.snowboard, nil, "pas de planche en ski")
	H.eq(ski.bindings_board, nil)
	H.eq(board.snowboard, "board_starter")
	H.eq(board.skis, nil)
	H.eq(board.boots_ski, nil)
	H.eq(ski.jacket, "jacket_starter", "cosmétique commun")
	H.eq(board.jacket, "jacket_starter")
end)

H.test("inventaire : emotes sur 4 emplacements, déplacement sans doublon", function()
	local i, e = starterState()
	for _, id in { "emote_cheer", "emote_bow", "emote_dance" } do
		inv:grant(i, id)
	end
	H.eq(select(3, inv:equip(i, e, "emote_cheer")), "emote2", "1re clé libre après emote_wave")
	inv:equip(i, e, "emote_bow")
	inv:equip(i, e, "emote_dance")
	H.eq(e.emote4, "emote_dance")
	inv:equip(i, e, "emote_dance", "emote1")
	H.eq(e.emote1, "emote_dance")
	H.eq(e.emote4, nil, "déplacé, pas dupliqué")
	H.eq(select(2, inv:equip(i, e, "emote_cheer", "title")), "bad_slot")
end)

H.test("inventaire : sanitize retire équipements invalides (non possédé, retiré du catalogue, mauvaise clé)", function()
	local i, e = starterState()
	e.helmet = "helmet_crystal" -- non possédé
	e.trail = "objet_retire"
	e.goggles = "ski_starter" -- mauvais emplacement
	H.eq(inv:sanitize(i, e), true)
	H.eq(e.helmet, "helmet_starter", "retour à l'objet de départ")
	H.eq(e.trail, nil)
	H.eq(e.goggles, nil)
end)

H.test("tenues : sauvegarde, application partielle sur objets non possédés, emplacements vidés, bornes", function()
	local i, e = starterState()
	local outfits = {}
	inv:grant(i, "helmet_bastion")
	inv:equip(i, e, "helmet_bastion")
	H.ok(inv:saveOutfit(outfits, 1, e, 3))
	H.eq(outfits["1"].helmet, "helmet_bastion")
	H.eq(select(2, inv:saveOutfit(outfits, 4, e, 3)), "outfit_slot", "au-delà du nombre d'emplacements")
	H.eq(select(2, inv:saveOutfit(outfits, 0, e, 3)), "outfit_slot")
	H.eq(select(2, inv:saveOutfit(outfits, 1.5, e, 3)), "outfit_slot")
	-- tenue contenant un objet non possédé / inconnu
	outfits["2"] = { helmet = "helmet_crystal", jacket = "objet_retire", skis = "ski_starter", trail = "trail_powder" }
	e.trail = nil
	local ok, _, skipped = inv:applyOutfit(outfits, 2, i, e, 3)
	H.ok(ok)
	H.eq(#skipped, 3, "trois entrées ignorées")
	H.eq(e.skis, "ski_starter", "entrée valide appliquée")
	H.eq(e.helmet, "helmet_bastion", "entrée invalide : emplacement inchangé")
	H.eq(select(2, inv:applyOutfit(outfits, 3, i, e, 3)), "outfit_slot", "tenue vide")
	H.eq(select(2, inv:applyOutfit(outfits, 1, i, e, 0)), "outfit_slot")
	e.helmet = nil
	inv:applyOutfit(outfits, 1, i, e, 3)
	H.eq(e.helmet, "helmet_bastion", "tenue 1 réappliquée")
end)

-- ===== ShopCore =====

local function shop(opts)
	opts = opts or {}
	local state = { coins = opts.coins or 5000, owned = {}, spent = 0, refunds = {}, clock = 100 }
	local core = ShopCore.new({
		catalog = Items,
		priceOf = function(item)
			return ItemPricing.priceOf(Prices, item)
		end,
		newId = function()
			state.guid = (state.guid or 0) + 1
			return (opts.serverId or "A") .. "-" .. state.guid
		end,
		cooldown = ShopConfig.PurchaseCooldown,
		now = function()
			return state.clock
		end,
		owns = function(_, id)
			if opts.unloaded then
				return nil
			end
			return state.owned[id] == true
		end,
		addItem = function(_, id)
			if opts.addFails then
				return false, "not_loaded"
			end
			if opts.addThrows == "before" and not state.throwMode then
				state.throwMode = true
				error("exception avant ajout")
			end
			state.owned[id] = true
			if opts.addThrows == "after" then
				error("exception après ajout")
			end
			return true
		end,
		spend = function(_, coins)
			if opts.spendThrows and not state.spendOk then
				error("exception spend")
			end
			if state.coins < coins then
				return false, "insufficient_funds"
			end
			state.coins -= coins
			state.spent += coins
			return true
		end,
		refund = function(_, coins, txId)
			if opts.refundFails then
				return false
			end
			state.coins += coins
			table.insert(state.refunds, txId)
			return true
		end,
	})
	return core, state
end

H.test("boutique : achat réussi débite le prix du catalogue et ajoute l'objet", function()
	local core, st = shop()
	local ok, err, price = core:buy("p", "ski_allmountain")
	H.ok(ok, tostring(err))
	H.eq(price, ItemPricing.priceOf(Prices, Items.byId("ski_allmountain")))
	H.eq(st.coins, 5000 - price)
	H.ok(st.owned.ski_allmountain)
end)

H.test("boutique : refus (inconnu, hors boutique, déjà possédé, fonds, non chargé) sans débit", function()
	local core, st = shop()
	H.eq(select(2, core:buy("p", "nope")), "unknown_item")
	H.eq(select(2, core:buy("p", "ski_starter")), "not_for_sale", "départ gratuit non vendu")
	H.eq(select(2, core:buy("p", "ski_s1_bloom")), "not_for_sale", "objet de saison")
	H.eq(select(2, core:buy("p", "helmet_vip")), "not_for_sale", "objet VIP")
	H.eq(select(2, core:buy("p", "title_racer")), "not_for_sale", "titre de succès")
	H.eq(select(2, core:buy("p", 7 :: any)), "unknown_item")
	H.eq(st.coins, 5000, "aucun débit")
	core:buy("p", "ski_allmountain")
	st.clock += 5
	H.eq(select(2, core:buy("p", "ski_allmountain")), "already_owned")
	st.clock += 5
	H.eq(select(2, core:buy("p", "ski_aurora")), "insufficient_funds", "26000 > solde")
	local c2 = shop({ unloaded = true })
	H.eq(select(2, c2:buy("p", "ski_allmountain")), "not_loaded")
end)

H.test("boutique : exception pendant l'achat -> joueur jamais bloqué, remboursé ou accepté selon l'état réel", function()
	-- exception dans addItem AVANT l'ajout : débit remboursé, joueur libéré
	local core, st = shop({ addThrows = "before" })
	local ok, err = core:buy("p", "ski_allmountain")
	H.ok(not ok and err == "not_loaded", "refus")
	H.eq(st.coins, 5000, "remboursé")
	st.clock += 5
	H.ok(core:buy("p", "ski_allmountain"), "le joueur peut réacheter (busy libéré)")
	-- exception APRÈS l'ajout (ex. notification) : objet possédé -> succès, aucun remboursement
	local c2, s2 = shop({ addThrows = "after" })
	H.ok(c2:buy("p", "ski_allmountain"), "objet ajouté malgré l'exception")
	H.eq(#s2.refunds, 0, "pas de double bénéfice")
	H.ok(s2.coins < 5000, "débit conservé")
	-- exception dans spend : rien débité, joueur libéré
	local c3, s3 = shop({ spendThrows = true })
	H.ok(not c3:buy("p", "ski_allmountain"))
	H.eq(s3.coins, 5000)
	s3.clock += 5
	s3.spendOk = true
	-- remboursement en échec : anomalie journalisée
	local c4, s4 = shop({ addFails = true, refundFails = true })
	c4.deps.log = function(_l, msg)
		s4.logged = msg
	end
	H.ok(not c4:buy("p", "ski_allmountain"))
	H.ok(s4.logged and string.find(s4.logged, "REMBOURSEMENT"), "remboursement échoué journalisé")
end)

H.test("boutique : un refus de fonds ne déclenche pas le délai entre achats", function()
	local core, st = shop({ coins = 100 })
	H.eq(select(2, core:buy("p", "ski_allmountain")), "insufficient_funds")
	st.coins = 5000
	H.ok(core:buy("p", "ski_allmountain"), "achat immédiat possible après un refus de fonds")
end)

H.test("boutique : txId de remboursement unique entre serveurs (GUID) et entre achats", function()
	local a, sa = shop({ addFails = true, serverId = "A" })
	local b, sb = shop({ addFails = true, serverId = "B" })
	a:buy("p", "ski_allmountain")
	sa.clock += 5
	a:buy("p", "ski_allmountain")
	b:buy("p", "ski_allmountain")
	local ids = {}
	for _, id in { sa.refunds[1], sa.refunds[2], sb.refunds[1] } do
		H.ok(id ~= nil and not ids[id], "txId unique " .. tostring(id))
		ids[id] = true
	end
end)

H.test("boutique : remboursement si l'ajout à l'inventaire échoue ; délai entre achats", function()
	local core, st = shop({ addFails = true })
	H.eq(select(2, core:buy("p", "ski_allmountain")), "not_loaded")
	H.eq(st.coins, 5000, "remboursé")
	H.eq(#st.refunds, 1)
	local c2, s2 = shop()
	H.ok(c2:buy("p", "goggles_clear"))
	H.eq(select(2, c2:buy("p", "gloves_grip")), "busy", "trop rapide")
	s2.clock += 1
	H.ok(c2:buy("p", "gloves_grip"))
	c2:forget("p")
	H.ok(c2:buy("p", "pants_trail"), "état oublié au départ")
end)

-- ===== SeasonCore =====

local season = SeasonCore.new(Season)

H.test("saison : points plafonnés par jour et par saison, paliers", function()
	local st = season:normalize({})
	local ppt = Season.Current.pointsPerTier
	H.eq(season:addPoints(st, ppt + 20, 10), ppt + 20)
	H.eq(season:tierOf(st.points), 1)
	H.eq(season:addPoints(st, 500, 10), Season.DailyPointsCap - ppt - 20, "plafond du jour")
	H.eq(season:addPoints(st, 5, 10), 0)
	H.eq(season:addPoints(st, 50, 11), 50, "jour suivant")
	H.eq(season:addPoints(st, -5, 11), 0)
	H.eq(season:addPoints(st, 0.5, 11), 0)
	H.eq(season:addPoints(st, 0 / 0, 11), 0)
	local big = season:normalize({})
	for d = 1, 100 do
		season:addPoints(big, 300, d)
	end
	H.eq(big.points, Season.Current.tiers * Season.Current.pointsPerTier, "plafond de saison")
	H.eq(season:tierOf(big.points), Season.Current.tiers)
end)

H.test("saison : récupération (palier atteint, premium requis, une seule fois, palier sans récompense)", function()
	local st = season:normalize({})
	H.eq(select(2, season:canClaim(st, "free", 1)), "locked")
	season:addPoints(st, Season.Current.pointsPerTier, 1)
	local ok, _, reward = season:canClaim(st, "free", 1)
	H.ok(ok and reward.coins == 100)
	season:markClaimed(st, "free", 1)
	H.eq(select(2, season:canClaim(st, "free", 1)), "claimed")
	H.eq(select(2, season:canClaim(st, "premium", 1)), "premium")
	H.eq(select(2, season:canClaim(st, "free", 2)), "bad_tier", "pas de récompense au palier 2")
	H.eq(select(2, season:canClaim(st, "free", 99)), "bad_tier")
	H.eq(select(2, season:canClaim(st, "vip" :: any, 1)), "bad_tier")
	H.eq(select(2, season:canClaim(st, "free", 1.5)), "bad_tier")
	season:unlockPremium(st)
	H.ok(season:canClaim(st, "premium", 1), "paliers déjà atteints récupérables après achat")
end)

H.test("saison : changement de saison réinitialise points et premium ; aperçu complet avant achat", function()
	local st = season:normalize({})
	st.points = 900
	st.premium = true
	local other = SeasonCore.new({
		Current = { id = "S2", nameKey = "season.s1.name", endsAt = 0, tiers = 30, pointsPerTier = 100 },
		PointsByActivity = {},
		DailyPointsCap = 300,
		Free = {},
		Premium = {},
	})
	other:normalize(st)
	H.eq(st.id, "S2")
	H.eq(st.points, 0)
	H.eq(st.premium, false)
	local p = season:preview(season:normalize({}))
	H.eq(p.premium, false)
	local freeCount, premCount = 0, 0
	for _, row in p.rows do
		freeCount += row.free and 1 or 0
		premCount += row.premium and 1 or 0
	end
	local nf, np = 0, 0
	for _ in Season.Free do
		nf += 1
	end
	for _ in Season.Premium do
		np += 1
	end
	H.eq(freeCount, nf, "toutes les récompenses gratuites visibles")
	H.eq(premCount, np, "toutes les récompenses premium visibles AVANT achat")
	H.eq(p.endsAt, 0, "aucune fin annoncée : pas de compte à rebours")
end)

-- ===== GamePassCore =====

local function passes(owned, opts)
	opts = opts or {}
	local clock = H.clock(1000)
	local calls = 0
	local core = GamePassCore.new({
		passes = {
			station_vip = { id = 11 },
			double_progress = { id = 12, multiplier = { xp = 2, coins = 1.5 }, appliesTo = { "descent", "exploration" } },
			unborn = { id = 0 },
		},
		ownsAsync = function(_, passId)
			calls += 1
			if opts.failures and opts.failures > 0 then
				opts.failures -= 1
				error("HTTP 503")
			end
			return owned[passId] == true
		end,
		now = clock.now,
		wait = clock.wait,
		maxMultiplier = 3,
	})
	return core, clock, function()
		return calls
	end
end

H.test("passes : possession vérifiée côté serveur, id 0 = jamais possédé, cache positif définitif", function()
	local core, _, calls = passes({ [11] = true })
	H.eq(core:owns(1, "station_vip"), true)
	H.eq(core:owns(1, "station_vip"), true)
	H.eq(calls(), 1, "positif en cache")
	H.eq(core:owns(1, "unborn"), false)
	H.eq(calls(), 1, "id 0 : aucun appel")
	H.eq(core:owns(1, "inconnu"), false)
	H.eq(core:owns(2, "double_progress"), false)
end)

H.test("passes : erreur API -> réessais puis nil (ni accordé ni retiré) ; négatif revérifié après TTL ou à la demande", function()
	local core, clock, calls = passes({}, { failures = 99 })
	H.eq(core:owns(1, "station_vip"), nil, "inconnu")
	H.eq(calls(), 4, "4 essais")
	H.eq(#clock.waits, 3, "attentes 1/2/4")
	local c2, k2, n2 = passes({ [11] = true }, { failures = 2 })
	H.eq(c2:owns(1, "station_vip"), true, "réussit au 3e essai")
	H.eq(n2(), 3)
	local c3, k3, n3 = passes({})
	H.eq(c3:owns(1, "station_vip"), false)
	H.eq(c3:owns(1, "station_vip"), false)
	H.eq(n3(), 1, "négatif en cache")
	k3.advance(61)
	c3:owns(1, "station_vip")
	H.eq(n3(), 2, "revérifié après TTL")
	c3:owns(1, "station_vip", true)
	H.eq(n3(), 2, "forcé trop tôt : quota d'API préservé")
	k3.advance(11)
	c3:owns(1, "station_vip", true)
	H.eq(n3(), 3, "forcé après forceMinAge")
	H.ok(k2 ~= nil)
end)

H.test("passes : un joueur parti pendant la vérification ne recrée pas d'entrée de cache", function()
	local gone
	local core = GamePassCore.new({
		passes = { station_vip = { id = 11 } },
		ownsAsync = function()
			gone:forget(1) -- le joueur part pendant l'appel API
			return true
		end,
		now = function()
			return 0
		end,
		wait = function() end,
	})
	gone = core
	H.eq(core:owns(1, "station_vip"), true, "résultat rendu à l'appelant")
	H.eq(core.cache[1], nil, "aucune entrée orpheline")
	H.eq(core.gone[1], nil, "pierre tombale effacée dès la fin de l'opération en vol")
	H.eq(core.busy[1], nil)
end)

H.test("passes : aucune pierre tombale ni compteur résiduel après le départ de nombreux joueurs", function()
	local core = passes({ [11] = true })
	for uid = 1, 200 do
		core:owns(uid, "station_vip")
		core:forget(uid)
	end
	local n = 0
	for _ in core.gone do
		n += 1
	end
	for _ in core.busy do
		n += 1
	end
	for _ in core.cache do
		n += 1
	end
	H.eq(n, 0, "aucune entrée par joueur parti")
end)

H.test("passes : peek lit le cache sans jamais appeler l'API (affichage sans attente)", function()
	local core, _, calls = passes({ [11] = true })
	H.eq(core:peek(1, "station_vip"), false, "cache vide : faux")
	H.eq(calls(), 0)
	core:owns(1, "station_vip")
	H.eq(calls(), 1)
	H.eq(core:peek(1, "station_vip"), true)
	H.eq(calls(), 1, "peek sans appel")
	-- achat annoncé mais pas encore vérifié : faux (échec fermé pour une porte)
	local fresh = passes({ [12] = true })
	fresh:onPurchased(1, 12)
	H.eq(fresh:peek(1, "double_progress"), false, "en attente : non confirmé")
	fresh:owns(1, "double_progress")
	H.eq(fresh:peek(1, "double_progress"), true, "confirmé par l'API")
end)

H.test("passes : achat annoncé = possédé en attente, revérifié par l'API (refus/remboursement corrigé, erreur API tolérée)", function()
	-- confirmé par l'API
	local ok, _, calls = passes({ [12] = true })
	H.eq(ok:onPurchased(1, 12), "double_progress")
	H.eq(ok.cache[1].double_progress.pending, true)
	H.eq(ok:owns(1, "double_progress"), true)
	H.eq(calls(), 1, "vérifié par l'API")
	H.eq(ok.cache[1].double_progress.pending, nil, "drapeau effacé")
	H.eq(ok:owns(1, "double_progress"), true)
	H.eq(calls(), 1, "ensuite en cache")
	-- API dit non (achat annulé/remboursé) : corrigé
	local no = passes({})
	no:onPurchased(1, 12)
	H.eq(no:owns(1, "double_progress"), false, "corrigé")
	H.eq(no:multiplier(1, "xp", "descent"), 1)
	-- API en erreur : on garde la possession annoncée, drapeau conservé pour retenter
	local err = passes({}, { failures = 99 })
	err:onPurchased(1, 12)
	H.eq(err:owns(1, "double_progress"), true, "erreur API : possession annoncée conservée")
	H.eq(err.cache[1].double_progress.pending, true)
end)

H.test("passes : confirm() revérifie jusqu'à ce que l'API confirme (propagation retardée), sinon false", function()
	-- l'API répond non au début puis oui (propagation Roblox)
	local clock = H.clock(1000)
	local apiSaysYes = false
	local calls = 0
	local core = GamePassCore.new({
		passes = { station_vip = { id = 11 } },
		ownsAsync = function()
			calls += 1
			return apiSaysYes
		end,
		now = clock.now,
		wait = function(s)
			clock.wait(s)
			if clock.t >= 1000 + 18 then
				apiSaysYes = true
			end
		end,
	})
	core:onPurchased(1, 11)
	H.eq(core:confirm(1, "station_vip"), true, "confirmé après propagation")
	H.eq(core.cache[1].station_vip.pending, nil)
	H.ok(calls >= 2, "revérifié plusieurs fois")
	-- jamais confirmé (achat remboursé)
	local never = GamePassCore.new({
		passes = { station_vip = { id = 11 } },
		ownsAsync = function()
			return false
		end,
		now = clock.now,
		wait = clock.wait,
	})
	never:onPurchased(1, 11)
	H.eq(never:confirm(1, "station_vip"), false)
	H.eq(never:owns(1, "station_vip"), false, "pas de possession fantôme")
	-- joueur parti pendant la confirmation
	local leaving
	leaving = GamePassCore.new({
		passes = { station_vip = { id = 11 } },
		ownsAsync = function()
			return false
		end,
		now = clock.now,
		wait = function(s)
			clock.wait(s)
			leaving:forget(1)
		end,
	})
	leaving:onPurchased(1, 11)
	H.eq(leaving:confirm(1, "station_vip"), false)
	H.eq(leaving.cache[1], nil, "aucune entrée orpheline")
end)

H.test("passes : achat confirmé, multiplicateurs bornés par MaxMultiplier, oubli au départ", function()
	local owned = {}
	local core = passes(owned)
	H.eq(core:multiplier(1, "xp", "descent"), 1)
	owned[12] = true -- l'achat aboutit côté Roblox
	core.cache = {} -- (le négatif mis en cache est revérifié après l'achat grâce à onPurchased)
	H.eq(core:onPurchased(1, 12), "double_progress")
	H.eq(core:onPurchased(1, 999), nil)
	H.eq(core:multiplier(1, "xp", "descent"), 2)
	H.eq(core:multiplier(1, "coins", "exploration"), 1.5)
	H.eq(core:multiplier(1, "tokens", "descent"), 1)
	H.eq(core.cache[2], nil, "l'achat du joueur 1 ne touche pas le cache du joueur 2")
	for _, a in { "race", "slalom", "freestyle", "battle", "mission_daily" } do
		H.eq(core:multiplier(1, "xp", a), 1, "aucun multiplicateur sur " .. a)
		H.eq(core:multiplier(1, "coins", a), 1, "aucun multiplicateur sur " .. a)
	end
	H.eq(core:multiplier(1, "xp"), 1, "activité absente : 1")
	core:forget(1)
	H.eq(core.cache[1], nil, "cache oublié au départ")
	local big = GamePassCore.new({
		passes = {
			a = { id = 1, multiplier = { xp = 2 }, appliesTo = { "descent" } },
			b = { id = 2, multiplier = { xp = 2 }, appliesTo = { "descent" } },
		}, -- cas limite du plafond
		ownsAsync = function()
			return true
		end,
		now = function()
			return 0
		end,
		wait = function() end,
		maxMultiplier = 3,
	})
	H.eq(big:multiplier(1, "xp", "descent"), 3, "borné à 3")
	-- passe sans appliesTo : jamais de multiplicateur (pas de valeur par défaut)
	local open = GamePassCore.new({
		passes = { a = { id = 1, multiplier = { xp = 2 } } },
		ownsAsync = function()
			return true
		end,
		now = function()
			return 0
		end,
		wait = function() end,
		maxMultiplier = 3,
	})
	H.eq(open:multiplier(1, "xp", "descent"), 1, "sans appliesTo : 1")
	H.eq(open:multiplier(1, "xp"), 1)
end)

H.finish("shop")
