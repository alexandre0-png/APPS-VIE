-- Rapport de performance basique (Lune, faux DataStore) : coût CPU des opérations socle.
-- Mesure la logique Luau seule ; la latence réelle des DataStore Roblox n'est pas simulée.
local H = require("./lib/harness")
local PDCore = require("../src/ServerScriptService/PlayerData/PlayerDataCore")
local Schema = require("../src/ServerScriptService/PlayerData/Schema")
local Mock = require("../src/ServerScriptService/PlayerData/MockDataStore")
local EconomyCore = require("../src/ServerScriptService/Economy/EconomyCore")
local ReasonTable = require("../src/ServerScriptService/Economy/ReasonTable")
local Validator = require("../src/ServerScriptService/RemoteRouter/Validator")
local RateLimiter = require("../src/ServerScriptService/RemoteRouter/RateLimiter")
local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")
local EconomyConfig = require("../src/ReplicatedStorage/Config/Economy")
local Rewards = require("../src/ReplicatedStorage/Config/Rewards")
local Products = require("../src/ReplicatedStorage/Config/Products")

local PLAYERS = 100
local results = {}

local function bench(label, n, fn)
	local t0 = os.clock()
	fn()
	local dt = os.clock() - t0
	local per = dt / n * 1e6
	table.insert(results, string.format("%-44s n=%6d  total=%7.1f ms  %8.2f µs/op", label, n, dt * 1000, per))
	return per
end

local clock = H.clock(86400 * 20000)
local pd = PDCore.new({
	store = Mock.new({}),
	jobId = "A",
	schema = Schema,
	starting = EconomyConfig.StartingBalances,
	now = clock.now,
	wait = clock.wait,
})
local cap = pd:claimWalletCapability()
local eco = EconomyCore.new({
	config = EconomyConfig,
	reasons = ReasonTable.build(EconomyConfig, Rewards, Products),
	lookup = ReasonTable.lookup,
	rewards = Rewards,
	now = clock.now,
	access = {
		get = function(k, s)
			return pd:get(k, s)
		end,
		mutate = function(k, s, fn)
			return pd:updateProtected(cap, k, s, fn)
		end,
	},
})

local loadUs = bench("chargement profil (verrou + migration)", PLAYERS, function()
	for i = 1, PLAYERS do
		pd:load("u_" .. i, i)
	end
end)

local grantUs = bench("Economy.grant (journal plein, idempotence)", 20000, function()
	for i = 1, 20000 do
		local r = eco:grant("u_" .. (i % PLAYERS + 1), "descent", { coins = 1, xp = 1 }, { txId = "t" .. i })
		assert(r.ok)
	end
end)

bench("Economy.spend", 10000, function()
	for i = 1, 10000 do
		eco:spend("u_" .. (i % PLAYERS + 1), "shop_item", { coins = 1 })
	end
end)

local saveUs = bench("sauvegarde (copie + UpdateAsync simulé)", PLAYERS * 10, function()
	for _ = 1, 10 do
		for i = 1, PLAYERS do
			pd:save("u_" .. i)
		end
	end
end)

local perfDef = Defs.Definitions[Defs.Names.ClientPerfReport]
local validUs = bench("Validator.checkArgs (7 arguments)", 100000, function()
	for _ = 1, 100000 do
		Validator.checkArgs(perfDef.args, { 60, 41, 80, 900, 3, 2, true }, 7)
	end
end)

local rl = RateLimiter.new(clock.now)
local rlUs = bench("RateLimiter.allow", 100000, function()
	for i = 1, 100000 do
		rl:allow((i % PLAYERS) .. ":X", perfDef.rate)
	end
end)

bench("libération de tous les profils", PLAYERS, function()
	pd:releaseAll()
end)

print("\n=== Rapport de perf (Lune, " .. PLAYERS .. " joueurs simulés) ===")
for _, line in results do
	print(line)
end

-- Seuils très larges : détectent une régression d'ordre de grandeur, pas une variation de machine.
H.test("grant < 500 µs", function()
	H.ok(grantUs < 500, string.format("%.1f µs", grantUs))
end)
H.test("chargement < 2 ms", function()
	H.ok(loadUs < 2000, string.format("%.1f µs", loadUs))
end)
H.test("sauvegarde < 2 ms", function()
	H.ok(saveUs < 2000, string.format("%.1f µs", saveUs))
end)
H.test("filtre remote (validation + limiteur) < 50 µs", function()
	H.ok(validUs + rlUs < 50, string.format("%.1f µs", validUs + rlUs))
end)
H.finish("perf")
