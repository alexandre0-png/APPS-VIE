-- Tests écran des produits Robux : ProductsModel (lignes, machine d'états, libellés), PreviewModel (essayer avant d'acheter),
-- cohérence Products/Locale/icônes/Remotes. Aucune puissance vendue.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local Products = require("../src/ReplicatedStorage/Config/Products")
local Items = require("../src/ReplicatedStorage/Config/Items")
local Shop = require("../src/ReplicatedStorage/Config/Shop")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local Definitions = require("../src/ReplicatedStorage/Remotes/Definitions")
local ProductsModel = require("../src/ReplicatedStorage/Shared/UI/ProductsModel")
local PreviewModel = require("../src/ReplicatedStorage/Shared/UI/PreviewModel")
local PurchaseGuards = require("../src/ServerScriptService/Boutique/PurchaseGuards")
local ErrorCodes = require("../src/ServerScriptService/Boutique/ErrorCodes")
local SeasonConfig = require("../src/ReplicatedStorage/Config/Season")

local S = ProductsModel.State

local function allKeys()
	local out = {}
	for _, group in { Products.GamePasses, Products.DevProducts, Products.Bundles } do
		for key in group do
			table.insert(out, key)
		end
	end
	return out
end

H.test("5 produits affichés, ordre fixe, prix R$ exact, aucun produit oublié", function()
	local rows = ProductsModel.rows(Products, Items, {})
	H.eq(#rows, 5)
	local keys = allKeys()
	H.eq(#keys, 5, "tout produit de Config/Products est dans l'écran")
	for i, row in rows do
		H.eq(row.key, ProductsModel.Order[i])
		local def = Products.GamePasses[row.key] or Products.Bundles[row.key]
		H.eq(row.robux, def.robux, "prix exact " .. row.key)
		H.eq(row.priceLabel, "R$ " .. def.robux)
		H.eq(row.kind, if Products.GamePasses[row.key] then "gamepass" else "product")
		H.ok(row.onSale, "en vente " .. row.key)
	end
	H.eq(rows[3].key, "season_pass_premium")
	H.eq(rows[3].priceLabel, "R$ 399")
end)

H.test("textes de chaque produit et de chaque état en 6 langues ; icône présente", function()
	local function check(key)
		local e = Locale.Strings[key]
		H.ok(e, "clé manquante " .. key)
		for _, lang in Locale.Languages do
			H.ok(e[lang] and #e[lang] > 0, key .. " " .. lang)
		end
	end
	for _, row in ProductsModel.rows(Products, Items, {}) do
		check(row.nameKey)
		check(row.descKey)
		H.ok(row.iconFile and fs.isFile("assets/icones/" .. string.match(row.iconFile, "[^/]+$")), "icône " .. tostring(row.iconFile))
	end
	for _, key in { "buy", "loading", "confirming", "success", "owned", "retry", "error", "unavailable", "equip", "try", "contents" } do
		check("shop.robux." .. key)
	end
	for _, state in S do
		local b = ProductsModel.button(state)
		check(b.textKey)
		if b.errorKey then
			check(b.errorKey)
		end
	end
end)

H.test("icônes : rbxassetid approuvés renseignés pour les 5 produits, repli si absent ou mal formé", function()
	local expected = {
		station_vip = "124602960010039",
		double_progress = "99507258345410",
		season_pass_premium = "115199592831158",
		starter = "75032578494119",
		mountain = "102156257110391",
	}
	for _, row in ProductsModel.rows(Products, Items, {}) do
		H.eq(row.iconAsset, "rbxassetid://" .. expected[row.key], "icône " .. row.key)
	end
	-- repli : id absent ou invalide -> nil (l'interface affiche un repère)
	local fake = {
		GamePasses = { station_vip = { id = 1, robux = 1, onSale = true, iconAsset = "n'importe quoi" } },
		Bundles = {},
		DevProducts = {},
	}
	local rows = ProductsModel.rows(fake, Items, {})
	H.eq(rows[1].iconAsset, nil, "id mal formé : repli")
	fake.GamePasses.station_vip.iconAsset = nil
	H.eq(ProductsModel.rows(fake, Items, {})[1].iconAsset, nil, "id absent : repli")
end)

H.test("contenu des packs : cosmétiques existants, aperçu possible, passes sans objets à essayer = VIP seulement", function()
	local rows = ProductsModel.rows(Products, Items, {})
	for _, row in rows do
		for _, c in row.contents do
			H.ok(Items.byId(c.id), c.id)
			H.ok(Items.byId(c.id).source == "bundle" or Items.byId(c.id).source == "vip", "objet vendu non cosmétique de boutique " .. c.id)
		end
	end
	local byKey = {}
	for _, r in rows do
		byKey[r.key] = r
	end
	H.eq(#byKey.starter.contents, 3)
	H.eq(#byKey.mountain.contents, 5)
	H.ok(byKey.starter.canPreview and byKey.mountain.canPreview and byKey.station_vip.canPreview)
	H.ok(not byKey.double_progress.canPreview and not byKey.season_pass_premium.canPreview)
end)

H.test("machine d'états : achat réussi (clic -> chargement -> payé -> confirmé -> succès -> possédé)", function()
	local st, action = ProductsModel.step(S.IDLE, "click")
	H.eq(st, S.LOADING)
	H.eq(action, "prompt")
	st = ProductsModel.step(st, "purchased")
	H.eq(st, S.CONFIRMING)
	st = ProductsModel.step(st, "granted")
	H.eq(st, S.SUCCESS)
	st = ProductsModel.step(st, "settle")
	H.eq(st, S.OWNED)
	H.ok(ProductsModel.button(S.SUCCESS).celebrate)
end)

H.test("machine d'états : double clic = un seul envoi ; annulé -> retour ; échec -> réessayer ; possédé/indisponible inertes", function()
	local st, a1 = ProductsModel.step(S.IDLE, "click")
	local st2, a2 = ProductsModel.step(st, "click")
	H.eq(a1, "prompt")
	H.eq(a2, nil, "2e clic ignoré")
	H.eq(st2, S.LOADING)
	H.eq(ProductsModel.step(S.CONFIRMING, "click"), S.CONFIRMING)
	H.eq(ProductsModel.step(S.SUCCESS, "click"), S.SUCCESS)
	H.eq(ProductsModel.step(S.LOADING, "cancel"), S.IDLE)
	H.eq(ProductsModel.step(S.LOADING, "timeout"), S.FAILED)
	H.eq(ProductsModel.step(S.CONFIRMING, "timeout"), S.FAILED)
	H.eq(ProductsModel.step(S.CONFIRMING, "failed"), S.FAILED)
	local retry, action = ProductsModel.step(S.FAILED, "click")
	H.eq(retry, S.LOADING)
	H.eq(action, "prompt", "nouvel essai possible")
	H.ok(ProductsModel.button(S.FAILED).enabled)
	H.eq(ProductsModel.step(S.OWNED, "click"), S.OWNED)
	H.eq(select(2, ProductsModel.step(S.OWNED, "click")), nil)
	H.eq(ProductsModel.step(S.UNAVAILABLE, "click"), S.UNAVAILABLE)
	H.eq(ProductsModel.step(S.IDLE, "owned"), S.OWNED, "synchronisation serveur")
	H.eq(ProductsModel.step(S.LOADING, "granted"), S.SUCCESS, "reçu accordé avant l'événement payé")
	H.ok(not ProductsModel.button(S.LOADING).enabled and ProductsModel.button(S.LOADING).spinner)
	H.ok(not ProductsModel.button(S.CONFIRMING).enabled)
end)

H.test("état initial : possédé, hors vente, disponible ; statuts serveur -> événements", function()
	H.eq(ProductsModel.initial({ owned = true, onSale = true }), S.OWNED)
	H.eq(ProductsModel.initial({ owned = false, onSale = false }), S.UNAVAILABLE)
	H.eq(ProductsModel.initial({ owned = false, onSale = true }), S.IDLE)
	H.eq(ProductsModel.eventOfStatus("cancelled"), "cancel")
	H.eq(ProductsModel.eventOfStatus("pending"), "purchased")
	H.eq(ProductsModel.eventOfStatus("granted"), "granted")
	H.eq(ProductsModel.eventOfStatus("failed"), "failed")
	H.eq(ProductsModel.eventOfStatus("busy"), "busy")
	H.eq(ProductsModel.eventOfStatus("bizarre"), nil)
	-- « busy » : un achat déjà en attente ne sort pas de la confirmation ni ne propose « Réessayer »
	H.eq(ProductsModel.step(S.LOADING, "busy"), S.CONFIRMING)
	H.eq(ProductsModel.step(S.CONFIRMING, "busy"), S.CONFIRMING)
	H.eq(ProductsModel.step(S.IDLE, "busy"), S.IDLE)
	H.eq(ProductsModel.step(S.OWNED, "busy"), S.OWNED)
end)

H.test("aperçu : équipement réel + objets essayés, compatibilité ski/snowboard, un objet = un emplacement, bornes", function()
	local equipped = { skis = "ski_starter", snowboard = "board_starter", helmet = "helmet_starter", jacket = "jacket_starter" }
	local r = PreviewModel.compose(Items, Shop, equipped, { "jacket_pack_start", "helmet_pack_start", "goggles_pack_start" }, "ski")
	H.eq(r.loadout.jacket, "jacket_pack_start")
	H.eq(r.loadout.helmet, "helmet_pack_start")
	H.eq(r.loadout.goggles, "goggles_pack_start")
	H.eq(r.loadout.skis, "ski_starter", "équipement non essayé conservé")
	H.eq(r.loadout.snowboard, nil, "planche non affichée en ski")
	H.eq(#r.applied, 3)
	-- skis du pack Montagne en profil snowboard : ignorés
	local board = PreviewModel.compose(Items, Shop, equipped, { "ski_pack_mountain", "board_pack_mountain" }, "snowboard")
	H.eq(board.loadout.snowboard, "board_pack_mountain")
	H.eq(board.loadout.skis, nil)
	H.eq(board.skipped[1].reason, "other_discipline")
	-- inconnu et trop d'objets
	local many = {}
	for _ = 1, Shop.Preview.maxPreviewItems + 2 do
		table.insert(many, "badge_pack_mountain")
	end
	local m = PreviewModel.compose(Items, Shop, {}, { "nope", table.unpack(many) }, "ski")
	H.eq(m.skipped[1].reason, "unknown")
	H.ok(#m.applied <= Shop.Preview.maxPreviewItems)
	-- l'équipement réel n'est jamais modifié
	H.eq(equipped.jacket, "jacket_starter")
	-- emotes : première clé libre
	local e = PreviewModel.compose(Items, Shop, { emote1 = "emote_wave" }, { "emote_vip" }, "ski")
	H.eq(e.loadout.emote2, "emote_vip")
end)

H.test("remotes de l'écran produits déclarées (PurchaseResult s2c, ProductsState c2s) ; aucun champ de puissance dans les produits", function()
	local N = Definitions.Names
	H.eq(Definitions.Definitions[N.PurchaseResult].direction, "s2c")
	H.eq(Definitions.Definitions[N.ProductsState].direction, "c2s")
	H.eq(Definitions.Definitions[N.ProductsState].kind, "Function")
	H.eq(Definitions.Definitions[N.OutfitsState].direction, "c2s")
	H.eq(Definitions.Definitions[N.OutfitsState].kind, "Function")
	for _, group in { Products.GamePasses, Products.Bundles } do
		for key, def in group do
			for _, bad in { "speed", "power", "grip", "stability", "stats" } do
				H.eq(def[bad], nil, key .. "." .. bad)
			end
		end
	end
end)

H.test("double paiement : un 2e achat du même produit est refusé tant que le 1er est en attente (même après 1,5 s)", function()
	local t = 0
	local guard = PurchaseGuards.PromptGuard.new(function()
		return t
	end, 180)
	H.ok(guard:begin(1, "starter"), "1er clic")
	t += 5
	H.ok(not guard:begin(1, "starter"), "2e clic pendant la fenêtre ouverte")
	H.ok(guard:begin(1, "mountain"), "autre produit : permis")
	H.ok(guard:begin(2, "starter"), "autre joueur : permis")
	-- fenêtre fermée sans achat : levée
	guard:finish(1, "starter", false)
	H.ok(guard:begin(1, "starter"), "après annulation")
	-- payé : la réservation reste jusqu'au reçu traité
	guard:finish(1, "starter", true)
	t += 30
	H.ok(not guard:begin(1, "starter"), "payé, reçu pas encore traité")
	guard:settle(1, "starter")
	H.ok(guard:begin(1, "starter"), "reçu traité : le contrôle « déjà possédé » prend le relais")
	-- ttl : jamais bloqué à vie
	t += 200
	H.ok(guard:begin(1, "starter") == true, "expire après le ttl")
	guard:forget(1)
	H.ok(guard:begin(1, "starter"), "oublié au départ")
end)

H.test("prix réel : un écart entre Config/Products et GetProductInfo est détecté ; information absente : pas de blocage", function()
	local def = { robux = 99 }
	local mismatch, real = PurchaseGuards.priceMismatch(def, { PriceInRobux = 149 })
	H.ok(mismatch and real == 149)
	H.ok(not PurchaseGuards.priceMismatch(def, { PriceInRobux = 99 }))
	H.ok(not PurchaseGuards.priceMismatch(def, nil))
	H.ok(not PurchaseGuards.priceMismatch(def, { PriceInRobux = "x" }))
	-- prix régional (30 % à 100 % du prix de base) : vente légitime, jamais bloquée ; en dessous ou gratuit : mauvaise configuration
	for _, price in { 98, 60, 30, 29 } do
		local bad, paid, regional = PurchaseGuards.priceMismatch(def, { PriceInRobux = price })
		H.ok(not bad and paid == price and regional == true, "régional " .. price)
	end
	for _, price in { 0, 10, 28, 100, 999 } do
		H.ok(PurchaseGuards.priceMismatch(def, { PriceInRobux = price }), "bloqué " .. price)
	end
end)

H.test("Season Pass : vente fermée dans les derniers jours d'une saison dont la fin est annoncée ; ouverte sans fin annoncée", function()
	local now = 1000000
	H.ok(PurchaseGuards.seasonSaleOpen({ endsAt = 0 }, now), "aucune fin annoncée")
	H.ok(PurchaseGuards.seasonSaleOpen({ endsAt = now + 10 * 86400, noSaleDays = 3 }, now))
	H.ok(not PurchaseGuards.seasonSaleOpen({ endsAt = now + 2 * 86400, noSaleDays = 3 }, now), "2 jours avant la fin")
	H.ok(not PurchaseGuards.seasonSaleOpen({ endsAt = now - 1, noSaleDays = 3 }, now), "saison terminée")
	H.ok(SeasonConfig.Current.noSaleDays >= 1, "délai configuré")
	H.eq(ErrorCodes.key("season_ending"), "shop.err.season_ending")
	H.ok(Locale.Strings["shop.err.season_ending"])
end)

H.test("écran : produit bloqué (prix réel différent) ou saison finissante = indisponible ; fin de saison exposée", function()
	local rows = ProductsModel.rows(Products, Items, {}, { starter = true }, { nameKey = "season.s1.name", endsAt = 5000, saleOpen = false })
	local by = {}
	for _, r in rows do
		by[r.key] = r
	end
	H.ok(not by.starter.onSale, "bloqué")
	H.ok(by.mountain.onSale)
	H.ok(not by.season_pass_premium.onSale and by.season_pass_premium.seasonEnding)
	H.eq(by.season_pass_premium.seasonEndsAt, 5000)
	H.eq(by.season_pass_premium.seasonNameKey, "season.s1.name")
	H.eq(by.mountain.seasonEndsAt, nil)
	local open = ProductsModel.rows(Products, Items, {}, {}, { nameKey = "season.s1.name", endsAt = 0, saleOpen = true })
	for _, r in open do
		if r.key == "season_pass_premium" then
			H.ok(r.onSale and r.seasonEndsAt == nil, "aucune fin annoncée : pas de compte à rebours")
		end
	end
end)

H.finish("boutique_ui")
