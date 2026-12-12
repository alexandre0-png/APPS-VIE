-- Tests Config : cohérence des valeurs de test, règles du cahier des charges (rien en vente, pas de pay-to-win,
-- prix dans les paliers, multiplicateurs <= MaxMultiplier, traductions complètes, références croisées).
local H = require("./lib/harness")
local Economy = require("../src/config/Economy")
local Rewards = require("../src/config/Rewards")
local Prices = require("../src/config/Prices")
local Items = require("../src/config/Items")
local Products = require("../src/config/Products")
local Events = require("../src/config/Events")
local Tracks = require("../src/config/Tracks")
local Locale = require("../src/config/Locale")
local ReasonTable = require("../src/server/Economy/ReasonTable")

local currencies = {}
for _, c in Economy.Currencies do
	currencies[c] = true
end

local function isInt(n)
	return type(n) == "number" and n >= 0 and math.floor(n) == n
end

H.test("Rewards : fourchettes entières, min <= max, monnaies connues", function()
	for key, ranges in Rewards.Activities do
		for currency, range in ranges do
			H.ok(currencies[currency], key .. " monnaie " .. currency)
			H.ok(isInt(range[1]) and isInt(range[2]) and range[1] <= range[2], key .. "." .. currency)
		end
	end
end)

H.test("Economy : plafonds journaliers >= plus grosse récompense unitaire", function()
	for _, ranges in Rewards.Activities do
		for currency, range in ranges do
			H.ok(Economy.DailyCaps[currency] >= range[2], "cap " .. currency)
		end
	end
	for _, c in Economy.Currencies do
		H.ok(isInt(Economy.StartingBalances[c]), "départ " .. c)
		H.ok(isInt(Economy.MaxBalance[c]), "max " .. c)
	end
end)

H.test("ReasonTable : construit sans doublon, achat plafonné au plus gros pack", function()
	local t = ReasonTable.build(Economy, Rewards, Products)
	local biggest = 0
	for _, product in Products.DevProducts do
		biggest = math.max(biggest, product.grant.coins or 0)
	end
	H.eq(t.purchase.maxPerGrant.coins, biggest, "achat")
	H.ok(t.purchase.exemptDailyCap, "achat exempté")
	H.ok(not t.race.exemptDailyCap, "activité non exemptée")
	H.ok(t.admin_test.studioOnly, "admin réservé Studio")
end)

H.test("Prices/Items : ids uniques, prix entiers dans le palier, objets de départ gratuits", function()
	local seen = {}
	for _, item in Items.List do
		H.ok(not seen[item.id], "doublon " .. item.id)
		seen[item.id] = true
		local tier = Prices.Tiers[item.tier]
		H.ok(tier, "palier " .. item.tier)
		if item.source == "shop" or item.source == "starter" then
			H.ok(isInt(item.price) and item.price >= tier.min and item.price <= tier.max, "prix " .. item.id)
		else
			H.eq(item.price, nil, "objet hors boutique sans prix en pièces " .. item.id)
		end
	end
	for _, id in Items.StarterIds do
		H.ok(seen[id], "départ " .. id)
	end
	for _, name in Prices.TierOrder do
		H.ok(Prices.Tiers[name], "ordre " .. name)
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
			H.ok(currencies[currency], key .. " multiplicateur sur monnaie connue")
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

H.test("Events / Tracks : clés de récompense existantes, horaires cohérents", function()
	for _, e in Events.Rotation do
		H.ok(Rewards.Activities[e.rewardKey], "événement " .. e.id)
		H.ok(e.durationMinutes < e.everyMinutes, "durée < période " .. e.id)
	end
	local diffs = {}
	for _, d in Tracks.Difficulties do
		diffs[d] = true
	end
	for _, t in Tracks.List do
		H.ok(diffs[t.difficulty], "difficulté " .. t.id)
		H.ok(Rewards.Activities[t.rewardKey], "récompense " .. t.id)
		H.ok(Rewards.Activities[t.raceRewardKey], "course " .. t.id)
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
