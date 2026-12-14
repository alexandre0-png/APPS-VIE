-- Tests Config : cohérence des valeurs de test, règles du cahier des charges (rien en vente, pas de pay-to-win,
-- prix dans les paliers, multiplicateurs <= MaxMultiplier, traductions complètes, références croisées).
local H = require("./lib/harness")
local Economy = require("../src/ReplicatedStorage/Config/Economy")
local Rewards = require("../src/ReplicatedStorage/Config/Rewards")
local Prices = require("../src/ReplicatedStorage/Config/Prices")
local Items = require("../src/ReplicatedStorage/Config/Items")
local Products = require("../src/ReplicatedStorage/Config/Products")
local Events = require("../src/ReplicatedStorage/Config/Events")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local ReasonTable = require("../src/ServerScriptService/Economy/ReasonTable")
local ItemPricing = require("../src/ServerScriptService/Boutique/ItemPricing")

local currencies = {}
for _, c in Economy.Currencies do
	currencies[c] = true
end

local function isInt(n)
	return type(n) == "number" and n >= 0 and math.floor(n) == n
end

H.test("Rewards : fourchettes entières, min <= max, jetons/réputation entiers", function()
	for key, a in Rewards.Activities do
		H.ok(isInt(a.min) and isInt(a.max) and a.min <= a.max, key .. " min/max")
		H.ok(isInt(a.bonusMax), key .. " bonusMax")
		for result, n in a.tokens or {} do
			H.ok(isInt(n), key .. " jetons " .. result)
		end
		for result, n in a.reputation or {} do
			H.ok(isInt(n), key .. " réputation " .. result)
		end
	end
end)

H.test("Economy (socle) : plafonds journaliers >= récompense unitaire maximale, soldes de départ", function()
	for key in Rewards.Activities do
		H.ok(Economy.DailyCaps.coins >= Rewards.maxPayout(key), "cap pièces >= " .. key)
	end
	H.ok(Economy.DailySoftCaps.coins.cap < Economy.DailyCaps.coins, "souple < dur")
	for _, c in Economy.Currencies do
		H.ok(isInt(Economy.StartingBalances[c]), "départ " .. c)
		H.ok(isInt(Economy.MaxBalance[c]), "max " .. c)
	end
	for _, c in Economy.GrantableStats do
		H.ok(isInt(Economy.StartingBalances[c]), "départ " .. c)
		H.ok(not currencies[c], c .. " n'est pas une monnaie dépensable")
	end
end)

H.test("ReasonTable : construit sans doublon, achat plafonné au plus gros pack", function()
	local t = ReasonTable.build(Economy, Rewards, Products)
	local biggest = 0
	for _, product in Products.DevProducts do
		biggest = math.max(biggest, product.grant.coins or 0)
	end
	H.eq(t.purchase.maxPerGrant.coins, biggest, "achat plafonné au plus gros pack de Config.Products")
	H.ok(t.purchase.exemptDailyCap, "achat exempté")
	H.ok(not t.race.exemptDailyCap, "activité non exemptée")
	H.ok(t.admin_test.studioOnly, "admin réservé Studio")
	H.ok(t.mission and t.mission.exemptDailyCap, "missions hors plafond journalier")
	H.eq(ReasonTable.lookup(t, "mission:daily_easy_1"), t.mission, "raison mission:<id>")
	H.eq(ReasonTable.lookup(t, "inconnue:x"), nil, "préfixe inconnu")
	for key in Rewards.Activities do
		H.ok(t[key].maxPerGrant.coins >= Rewards.maxPayout(key), key .. " : plafond >= gain maximal")
	end
	H.ok(t.onboarding.maxPerGrant.coins == Economy.Onboarding.tutorialCoins, "onboarding dérivé de Config")
end)

H.test("Prices/Items : ids uniques, emplacements connus, prix (Prices.priceOf) dans le palier, départ gratuit", function()
	local seen = {}
	for _, item in Items.List do
		H.ok(not seen[item.id], "doublon " .. item.id)
		seen[item.id] = true
		local tier = Prices.Tiers[item.tier]
		H.ok(tier, "palier " .. item.tier)
		H.ok(Items.Slots[item.slot], "emplacement " .. item.slot)
		if item.source == "shop" then
			H.ok(ItemPricing.SlotGroup[item.slot] or ItemPricing.ExtraWeights[item.slot], "emplacement vendable " .. item.slot)
		end
		H.eq(item.price, nil, item.id .. " : pas de prix en dur dans Items")
		local price = ItemPricing.priceOf(Prices, item)
		if item.source == "shop" then
			H.ok(isInt(price) and price >= tier.min and price <= tier.max and price > 0, "prix " .. item.id)
		else
			H.eq(price, nil, "pas de prix en pièces " .. item.id)
		end
	end
	for _, id in Items.StarterIds do
		H.ok(seen[id], "départ " .. id)
	end
	for _, item in Items.List do
		if table.find(Items.StarterIds, item.id) then
			H.eq(item.source, "starter", "départ gratuit " .. item.id)
			H.eq(Prices.Tiers[item.tier].max, 0, "palier gratuit " .. item.id)
		end
	end
end)

H.test("Products : RIEN EN VENTE (id = 0 et onSale = false partout)", function()
	for _, group in { Products.GamePasses, Products.DevProducts, Products.Bundles } do
		for key, p in group do
			H.eq(p.onSale, false, key .. " onSale")
			H.eq(p.id, 0, key .. " id")
			H.ok(isInt(p.robux) and p.robux > 0, key .. " prix")
		end
	end
end)

H.test("Products : aucun passe de vitesse/puissance (pas de pay-to-win)", function()
	for key, p in Products.GamePasses do
		for field in p do
			H.ok(field ~= "speed" and field ~= "power" and field ~= "stats", key .. " champ interdit " .. field)
		end
		for currency in p.multiplier or {} do
			H.ok(currencies[currency] or table.find(Economy.GrantableStats, currency), key .. " multiplicateur sur valeur connue")
		end
	end
end)

H.test("multiplicateurs combinés (passe x événement) <= Economy.MaxMultiplier", function()
	for key, p in Products.GamePasses do
		for currency, m in p.multiplier or {} do
			H.ok(m * Events.RewardMultiplier <= Economy.MaxMultiplier, key .. " " .. currency)
		end
	end
end)

H.test("Events : clés de récompense existantes, horaires cohérents", function()
	for _, e in Events.Rotation do
		H.ok(Rewards.Activities[e.rewardKey], "événement " .. e.id)
		H.ok(e.durationMinutes < e.everyMinutes, "durée < période " .. e.id)
	end
end)

H.test("Locale : chaque clé traduite dans les 6 langues, repli correct", function()
	for key, entry in Locale.Strings do
		for _, lang in Locale.Languages do
			H.ok(type(entry[lang]) == "string" and #entry[lang] > 0, key .. " " .. lang)
		end
	end
	H.eq(Locale.get("kick.abuse", "zz"), Locale.Strings["kick.abuse"].fr, "repli langue par défaut")
	H.eq(Locale.get("absent", "fr"), "absent", "repli clé")
end)

H.finish("config")
