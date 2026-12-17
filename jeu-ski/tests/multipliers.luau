-- Intégration passes x activités (Boutique GamePassCore + Progression/Multipliers + câblage Main) :
-- descente x2 (XP) / x1,5 (pièces) avec Double progression, course x1, réputation et missions jamais multipliées.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local Multipliers = require("../src/ServerScriptService/Progression/Multipliers")
local GamePassCore = require("../src/ServerScriptService/Boutique/GamePassCore")
local Products = require("../src/ReplicatedStorage/Config/Products")
local EconomyConfig = require("../src/ReplicatedStorage/Config/Economy")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local clock = H.clock(0)

-- Passes réels avec ids fictifs (aucun n'est créé en vrai) : le joueur de test les possède tous.
local function core(ownAll: boolean, passes)
	return GamePassCore.new({
		passes = passes,
		ownsAsync = function()
			return ownAll
		end,
		now = clock.now,
		wait = clock.wait,
		maxMultiplier = EconomyConfig.MaxMultiplier,
	})
end
local owned = {}
for key, pass in Products.GamePasses do
	owned[key] = table.clone(pass)
	owned[key].id = 1
end
local gp = core(true, owned)

-- Reproduit l'appel de Progression.reportActivity : multiplicateur par monnaie ET par activité.
local function pay(amounts, activity, g)
	return (Multipliers.apply(amounts, activity, function(currency, act)
		return (g or gp):multiplier(1, currency, act)
	end))
end

local base = { coins = 100, xp = 60, tokens = 2, reputation = 5 }
local dp = Products.GamePasses.double_progress

H.test("descente : XP x2 et pièces x1,5 (Double progression)", function()
	local out = pay(base, "descent")
	H.eq(out.xp, math.floor(60 * dp.multiplier.xp), "xp")
	H.eq(out.coins, math.floor(100 * dp.multiplier.coins), "pièces")
	H.eq(dp.multiplier.xp, 2, "Double progression = x2 XP")
end)

H.test("course : x1 (hors appliesTo)", function()
	local out = pay(base, "race")
	H.eq(out.coins, 100, "pièces")
	H.eq(out.xp, 60, "xp")
	H.eq(out.tokens, 2, "jetons")
end)

H.test("réputation jamais multipliée, même sur une activité couverte", function()
	H.eq(pay(base, "descent").reputation, 5, "réputation")
end)

H.test("sans activité ou passe non possédé : x1", function()
	H.eq(pay(base, nil).coins, 100, "sans activité")
	H.eq(pay(base, "descent", core(false, owned)).xp, 60, "non possédé")
	local unborn = {}
	for key, def in Products.GamePasses do
		local copy = table.clone(def)
		copy.id = 0
		unborn[key] = copy
	end
	H.eq(pay(base, "descent", core(true, unborn)).xp, 60, "passes non créés (id 0) : jamais actifs")
end)

H.test("missions : leur versement ne passe pas par les multiplicateurs", function()
	local missions = fs.readFile(ROOT .. "/ServerScriptService/Missions/init.luau")
	H.ok(not string.find(missions, "multiplier"), "Missions ne lit aucun multiplicateur")
	local progression = fs.readFile(ROOT .. "/ServerScriptService/Progression/init.luau")
	H.ok(string.find(progression, "Multipliers.apply(paid.amounts, req.activity", 1, true), "Progression transmet l'activité")
end)

H.test("câblage : Main passe GamePasses.multiplier (enveloppé par le week-end double XP de Live) à Progression", function()
	local main = fs.readFile(ROOT .. "/ServerScriptService/Main.server.luau")
	H.ok(string.find(main, "local pass = Boutique and Boutique.GamePasses and Boutique.GamePasses.multiplier", 1, true), "Main lit le multiplicateur des passes")
	H.ok(string.find(main, "if Live then Live.wrapMultiplier(pass) else pass", 1, true), "Main enveloppe avec Live, repli sur les passes seules")
end)

H.finish("multipliers")
