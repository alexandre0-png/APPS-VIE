-- Tests de l'enchaînement client des achats Robux (Shared/UI/ProductsFlow) : événements, délai d'attente (180 s), double clic,
-- achat tardif, une seule fenêtre à la fois, envoi PromptPurchase uniquement sur l'action « prompt », plan d'équipement,
-- repli d'icône, clés de texte de l'écran. Pur : aucune instance Roblox.
local H = require("./lib/harness")
local Products = require("../src/ReplicatedStorage/Config/Products")
local Items = require("../src/ReplicatedStorage/Config/Items")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local LocaleUI = require("../src/ReplicatedStorage/Config/LocaleUI")
local ProductsModel = require("../src/ReplicatedStorage/Shared/UI/ProductsModel")
local ProductsFlow = require("../src/ReplicatedStorage/Shared/UI/ProductsFlow")

local S = ProductsModel.State

-- Flux de test : horloge factice, enregistre les envois et les changements.
local function newFlow(owned, sendResult)
	local clock = { t = 1000 }
	local log = { prompts = {}, changes = {} }
	local flow = ProductsFlow.new(ProductsModel, ProductsModel.rows(Products, Items, owned or {}), {
		now = function()
			return clock.t
		end,
		prompt = function(kind, key)
			table.insert(log.prompts, { kind, key })
			return sendResult ~= false
		end,
		changed = function(key, new, old)
			table.insert(log.changes, { key, old, new })
		end,
	})
	return flow, clock, log
end

H.test("états initiaux : idle, possédé selon ProductsState, aucun envoi au chargement", function()
	local flow, _, log = newFlow({ station_vip = true })
	H.eq(flow:get("station_vip"), S.OWNED)
	H.eq(flow:get("starter"), S.IDLE)
	H.eq(#log.prompts, 0)
end)

H.test("clic : un seul PromptPurchase (kind, clé), état loading ; double clic ignoré", function()
	local flow, _, log = newFlow()
	local ok = flow:click("starter")
	H.ok(ok)
	H.eq(flow:get("starter"), S.LOADING)
	H.eq(#log.prompts, 1)
	H.eq(log.prompts[1][1], "product")
	H.eq(log.prompts[1][2], "starter")
	local again, why = flow:click("starter")
	H.ok(not again)
	H.eq(why, "ignored")
	H.eq(#log.prompts, 1, "double clic : aucun second envoi")
end)

H.test("kind gamepass pour les passes, product pour les packs et la saison", function()
	local flow, _, log = newFlow()
	flow:click("station_vip")
	flow:result("gamepass", "station_vip", "cancelled")
	flow:click("season_pass_premium")
	H.eq(log.prompts[1][1], "gamepass")
	H.eq(log.prompts[2][1], "product")
end)

H.test("annulation : retour à idle, on peut recliquer", function()
	local flow, _, log = newFlow()
	flow:click("starter")
	H.ok(flow:result("product", "starter", "cancelled"))
	H.eq(flow:get("starter"), S.IDLE)
	H.ok(flow:click("starter"))
	H.eq(#log.prompts, 2)
end)

H.test("chemin heureux : loading -> confirming -> success -> owned (settle), objets mémorisés", function()
	local flow, clock = newFlow()
	flow:click("mountain")
	flow:result("product", "mountain", "pending")
	H.eq(flow:get("mountain"), S.CONFIRMING)
	flow:result("product", "mountain", "granted", { "ski_pack_mountain", "badge_pack_mountain" })
	H.eq(flow:get("mountain"), S.SUCCESS)
	H.eq(#flow:grantedItems("mountain"), 2)
	clock.t += ProductsFlow.SettleDelay - 0.1
	H.eq(flow:tick(), 0, "pas encore réglé")
	H.eq(flow:get("mountain"), S.SUCCESS)
	clock.t += 0.2
	flow:tick()
	H.eq(flow:get("mountain"), S.OWNED)
end)

H.test("granted direct depuis loading (sans pending) accepté", function()
	local flow = newFlow()
	flow:click("starter")
	flow:result("product", "starter", "granted", { "jacket_pack_start" })
	H.eq(flow:get("starter"), S.SUCCESS)
end)

H.test("délai d'attente (180 s) : loading et confirming passent en échec, puis Réessayer renvoie une demande", function()
	local flow, clock, log = newFlow()
	flow:click("starter")
	clock.t += ProductsFlow.Timeout - 1
	flow:tick()
	H.eq(flow:get("starter"), S.LOADING)
	clock.t += 2
	flow:tick()
	H.eq(flow:get("starter"), S.FAILED)
	H.ok(flow:click("starter"), "Réessayer")
	H.eq(#log.prompts, 2)
	H.eq(flow:get("starter"), S.LOADING)
	flow:result("product", "starter", "pending")
	clock.t += ProductsFlow.Timeout + 1
	flow:tick()
	H.eq(flow:get("starter"), S.FAILED, "confirming expire aussi")
end)

H.test("pending remet le compteur d'attente à zéro (confirmation en cours)", function()
	local flow, clock = newFlow()
	flow:click("starter")
	clock.t += ProductsFlow.Timeout - 10
	flow:result("product", "starter", "pending")
	clock.t += ProductsFlow.Timeout - 10
	flow:tick()
	H.eq(flow:get("starter"), S.CONFIRMING)
	clock.t += 11
	flow:tick()
	H.eq(flow:get("starter"), S.FAILED)
end)

H.test("failed serveur : échec puis Réessayer", function()
	local flow = newFlow()
	flow:click("double_progress")
	flow:result("gamepass", "double_progress", "failed")
	H.eq(flow:get("double_progress"), S.FAILED)
	H.ok(flow:click("double_progress"))
end)

H.test("achat confirmé après le délai : célébration, jamais bloqué sur Réessayer", function()
	local flow, clock = newFlow()
	flow:click("starter")
	clock.t += ProductsFlow.Timeout + 1
	flow:tick()
	H.eq(flow:get("starter"), S.FAILED)
	flow:result("product", "starter", "granted", { "helmet_pack_start" })
	H.eq(flow:get("starter"), S.SUCCESS)
	clock.t += ProductsFlow.SettleDelay + 0.1
	flow:tick()
	H.eq(flow:get("starter"), S.OWNED)
end)

H.test("possédé et indisponible : inertes (aucun envoi)", function()
	local flow, _, log = newFlow({ starter = true })
	local ok, why = flow:click("starter")
	H.ok(not ok and why == "ignored")
	H.eq(#log.prompts, 0)
	-- Hors vente : produit factice.
	local rows = ProductsModel.rows(Products, Items, {})
	rows[1].onSale = false
	local f = ProductsFlow.new(ProductsModel, rows, {
		prompt = function()
			error("ne doit pas partir")
		end,
	})
	H.eq(f:get(rows[1].key), S.UNAVAILABLE)
	H.ok(not f:click(rows[1].key))
end)

H.test("une seule fenêtre d'achat à la fois : le second produit est bloqué tant que le premier est en loading", function()
	local flow, _, log = newFlow()
	flow:click("starter")
	local ok, why = flow:click("mountain")
	H.ok(not ok)
	H.eq(why, "blocked")
	H.eq(#log.prompts, 1)
	H.eq(flow:busyKey(), "starter")
	flow:result("product", "starter", "pending") -- payé : la fenêtre est fermée
	H.eq(flow:busyKey(), nil)
	H.ok(flow:click("mountain"))
end)

H.test("demande non partie (anti-rebond, remote absente) : retour à idle, pas de blocage", function()
	local flow, _, log = newFlow(nil, false)
	local ok, why = flow:click("starter")
	H.ok(not ok)
	H.eq(why, "not_sent")
	H.eq(flow:get("starter"), S.IDLE)
	H.eq(#log.prompts, 1)
	H.eq(flow:busyKey(), nil)
end)

H.test("résultats invalides ignorés : mauvais kind, clé inconnue, statut inconnu, types", function()
	local flow = newFlow()
	flow:click("starter")
	H.ok(not flow:result("gamepass", "starter", "granted"), "mauvais kind")
	H.ok(not flow:result("product", "inconnu", "granted"))
	H.ok(not flow:result("product", "starter", "bizarre"))
	H.ok(not flow:result("product", 12, "granted"))
	H.ok(not flow:result("product", "starter", nil))
	H.eq(flow:get("starter"), S.LOADING)
	flow:result("product", "starter", "granted", { 1, "ok_id", {}, string.rep("x", 100) })
	H.eq(#flow:grantedItems("starter"), 1, "ids filtrés")
end)

H.test("syncOwned : passe en possédé, sans couper une célébration", function()
	local flow = newFlow()
	flow:click("starter")
	flow:result("product", "starter", "granted", {})
	flow:syncOwned({ starter = true, station_vip = true })
	H.eq(flow:get("starter"), S.SUCCESS)
	H.eq(flow:get("station_vip"), S.OWNED)
	flow:syncOwned(nil)
end)

H.test("changed : appelé à chaque transition réelle seulement", function()
	local flow, _, log = newFlow()
	flow:click("starter")
	flow:click("starter")
	H.eq(#log.changes, 1)
	flow:result("product", "starter", "cancelled")
	H.eq(#log.changes, 2)
	H.eq(log.changes[2][3], S.IDLE)
end)

H.test("plan d'équipement : compatible, non équipé, une clé une fois", function()
	local ids = { "ski_pack_mountain", "board_pack_mountain", "bag_pack_mountain", "trail_pack_mountain", "badge_pack_mountain" }
	local ski = ProductsFlow.equipPlan(Items, ids, {}, "ski")
	local got = {}
	for _, s in ski do
		got[s.id] = s.key
	end
	H.ok(got.ski_pack_mountain, "skis en ski")
	H.ok(got.board_pack_mountain == nil, "snowboard pas en ski")
	H.eq(got.bag_pack_mountain, "bag")
	local board = ProductsFlow.equipPlan(Items, ids, {}, "snowboard")
	local hasBoard = false
	for _, s in board do
		hasBoard = hasBoard or s.id == "board_pack_mountain"
		H.ok(s.id ~= "ski_pack_mountain")
	end
	H.ok(hasBoard)
	-- déjà équipé : exclu
	local plan = ProductsFlow.equipPlan(Items, ids, { bag = "bag_pack_mountain" }, "ski")
	for _, s in plan do
		H.ok(s.id ~= "bag_pack_mountain")
	end
	H.eq(#ProductsFlow.equipPlan(Items, nil, {}, "ski"), 0)
	H.eq(#ProductsFlow.equipPlan(Items, { "inconnu" }, {}, "ski"), 0)
end)

H.test("plan d'équipement : emote sur la première clé libre", function()
	local plan = ProductsFlow.equipPlan(Items, { "emote_vip" }, { emote1 = "autre" }, "ski")
	H.eq(#plan, 1)
	H.eq(plan[1].key, "emote2")
end)

H.test("iconImage : repli (nil) tant que iconAsset est vide, sinon rbxassetid", function()
	H.eq(ProductsFlow.iconImage(nil), nil)
	H.eq(ProductsFlow.iconImage(""), nil)
	H.eq(ProductsFlow.iconImage(0), nil)
	H.eq(ProductsFlow.iconImage("abc"), nil)
	H.eq(ProductsFlow.iconImage(123), "rbxassetid://123")
	H.eq(ProductsFlow.iconImage("456"), "rbxassetid://456")
	H.eq(ProductsFlow.iconImage("rbxassetid://789"), "rbxassetid://789")
	-- icônes téléversées (Config/Products.iconAsset) : image si l'id est renseigné, repli sinon
	for _, row in ProductsModel.rows(Products, Items, {}) do
		local expected = if type(row.iconAsset) == "string" and string.match(row.iconAsset, "^rbxassetid://%d+$") then row.iconAsset else nil
		H.eq(ProductsFlow.iconImage(row.iconAsset), expected, "icône " .. row.key)
	end
end)

H.test("clés de texte de l'écran produits : 6 langues, suffixes de longueur valides", function()
	Locale.merge(LocaleUI)
	local limits = { btn = 22, tag = 14, title = 26, label = 36, hint = 70, body = 150 }
	local keys = {}
	for key in LocaleUI do
		if string.sub(key, 1, 12) == "ui.products." or string.sub(key, 1, 12) == "ui.shop.tab_" then
			table.insert(keys, key)
		end
	end
	H.ok(#keys >= 12, "clés produits : " .. #keys)
	for _, key in keys do
		local suffix = string.match(key, "%.(%a+)$")
		H.ok(limits[suffix], "suffixe " .. key)
		for _, lang in Locale.Languages do
			local s = Locale.Strings[key][lang]
			H.ok(s and #s > 0, key .. " " .. lang)
			H.ok((utf8.len(s) or #s) <= limits[suffix], key .. " " .. lang .. " trop long")
		end
	end
end)

H.finish("ui_products")
