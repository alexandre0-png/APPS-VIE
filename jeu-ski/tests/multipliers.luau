-- Intégration passes x activités : le multiplicateur d'un passe ne s'applique qu'aux activités de son appliesTo,
-- et seulement si l'activité est transmise (Progression -> Multipliers -> Boutique.GamePasses.multiplier).
local H = require("./lib/harness")
local Multipliers = require("../src/ServerScriptService/Progression/Multipliers")
local GamePassCore = require("../src/ServerScriptService/Boutique/GamePassCore")
local Products = require("../src/ReplicatedStorage/Config/Products")
local EconomyConfig = require("../src/ReplicatedStorage/Config/Economy")

-- Copie des passes réels avec des ids fictifs (non créés en vrai) : tous possédés par le joueur de test.
local passes = {}
for key, pass in Products.GamePasses do
	local p = table.clone(pass)
	p.id = 1
	passes[key] = p
end
local clock = H.clock(0)
local core = GamePassCore.new({
	passes = passes,
	ownsAsync = function()
		return true
	end,
	now = clock.now,
	wait = clock.wait,
	maxMultiplier = EconomyConfig.MaxMultiplier,
})
local function fn(currency, activity)
	return core:multiplier(1, currency, activity)
end

local multiplied = {}
for key, pass in Products.GamePasses do
	if pass.multiplier then
		for _, a in pass.appliesTo or {} do
			multiplied[a] = true
		end
	end
end

H.test("au moins un passe multiplicateur déclaré avec appliesTo", function()
	H.ok(next(multiplied) ~= nil, "aucun appliesTo")
end)

H.test("activité couverte : montants multipliés (borné par MaxMultiplier)", function()
	local activity = next(multiplied)
	local out = Multipliers.apply({ coins = 100, xp = 60, tokens = 2 }, activity, fn)
	H.ok(out.coins > 100 or out.xp > 60, "au moins une valeur multipliée")
	H.ok(out.coins <= 100 * EconomyConfig.MaxMultiplier and out.xp <= 60 * EconomyConfig.MaxMultiplier, "borné")
	H.eq(out.tokens, 2, "jetons jamais multipliés")
end)

H.test("activité non couverte (course) : aucun multiplicateur", function()
	H.ok(not multiplied.race, "la course ne doit pas être dans appliesTo")
	local out = Multipliers.apply({ coins = 100, xp = 60 }, "race", fn)
	H.eq(out.coins, 100, "pièces")
	H.eq(out.xp, 60, "xp")
end)

H.test("activité absente : multiplicateur 1 (jamais par défaut)", function()
	local out = Multipliers.apply({ coins = 100, xp = 60 }, nil, fn)
	H.eq(out.coins, 100, "sans activité")
	H.eq(core:multiplier(1, "coins", nil), 1, "GamePassCore sans activité")
end)

H.test("passes non créés (id = 0) : personne ne les possède, multiplicateur 1", function()
	local real = GamePassCore.new({
		passes = Products.GamePasses,
		ownsAsync = function()
			return true
		end,
		now = clock.now,
		wait = clock.wait,
		maxMultiplier = EconomyConfig.MaxMultiplier,
	})
	for a in multiplied do
		H.eq(real:multiplier(1, "coins", a), 1, a)
	end
end)

H.finish("multipliers")
