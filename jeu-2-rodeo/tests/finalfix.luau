-- Correctifs finaux : caisse de niveau et gel du verrou (texte client), victoire de boss gelee, monture fantome Runaway,
-- adaptateur MemoryStore recree par le LockGuard, limite de cles des caisses, revive Robux paye pendant un gel.
-- (La caisse gelee cote serveur, le fantome sans WRMount/Highlight et la reprise sont aussi joues dans tests/runtime.luau.)
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local LionBoss = require("../src/ReplicatedStorage/WildRush/LionBoss")
local LockGuard = require("../src/ReplicatedStorage/WildRush/LockGuard")
local SessionLock = require("../src/ReplicatedStorage/WildRush/SessionLock")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local LevelCrates = require("../src/ReplicatedStorage/WildRush/LevelCrates")
local Islands = require("../src/ReplicatedStorage/WildRush/Islands")
local Purchases = require("../src/ReplicatedStorage/WildRush/Purchases")
local ShopCatalog = require("../src/ReplicatedStorage/WildRush/ShopCatalog")
local Revive = require("../src/ReplicatedStorage/WildRush/Revive")
local MapModel = require("../src/StarterPlayer/StarterPlayerScripts/MapModel")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- 1. Caisse de niveau pendant un gel : refus lisible cote client ---------------------------------------------------------
do
	local ErrorText = require("../src/ReplicatedStorage/WildRush/ErrorText")
	local text = MapModel.openResultText({ Ok = false, Reason = "credits_paused" }, LevelCrates.Names)
	check(
		"caisse gelee : texte francais dedie (pas le refus generique)",
		text == ErrorText.REASONS.credits_paused and text:find("credits_paused", 1, true) == nil
	)
	check(
		"caisse : un refus inconnu garde le texte generique",
		MapModel.openResultText({ Ok = false, Reason = "x" }) == "Ouverture impossible."
	)
	local src = fs.readFile("src/ServerScriptService/Services/Progress.lua")
	local fnStart = src:find("function Progress.openCrate", 1, true)
	local paused = src:find("credits_paused", fnStart, true)
	local open = src:find("LevelCrates.open(data, key)", fnStart, true)
	check(
		"openCrate : le gel est teste AVANT LevelCrates.open",
		fnStart ~= nil and paused ~= nil and open ~= nil and paused < open
	)
end

-- 2. Victoire de boss pendant un gel : boss battu, pieces en attente, versees une fois --------------------------------------
do
	local cfg = nil
	local bossId = "BuffleAlpha"
	local R = LionBoss.BOSSES[bossId].Reward
	local data = { Coins = 100, Trophies = {}, ExclusiveAnimals = {}, UnlockedIslands = {} }
	local r = LionBoss.applyVictory(data, cfg, bossId, 20000, true)
	check("gel : FirstBonus non verse", r.First and r.Coins == 0 and r.Deferred == R.FirstBonus and data.Coins == 100)
	check(
		"gel : le boss reste battu (trophee, animal)",
		table.find(data.Trophies, R.Trophy) ~= nil and table.find(data.ExclusiveAnimals, R.Animal) ~= nil
	)
	local pending = {}
	LionBoss.hold(pending, "p1", r.Deferred)
	check(
		"reprise : versement unique",
		LionBoss.release(pending, "p1", data) == R.FirstBonus and data.Coins == 100 + R.FirstBonus
	)
	check(
		"reprise : second appel = rien (pas de doublon)",
		LionBoss.release(pending, "p1", data) == 0 and data.Coins == 100 + R.FirstBonus
	)
	-- rejeu paye gele : compte dans la limite du jour, pieces differees ; non gele ensuite : verse comme avant
	local r2 = LionBoss.applyVictory(data, cfg, bossId, 20000, true)
	check(
		"gel : rejeu paye non verse mais compte",
		not r2.First and r2.Coins == 0 and r2.Deferred == R.Coins and data.BossReplay.Count == 1
	)
	LionBoss.hold(pending, "p1", r2.Deferred)
	LionBoss.hold(pending, "p1", 5)
	check("attente cumulee puis versee", LionBoss.release(pending, "p1", data) == R.Coins + 5)
	local r3 = LionBoss.applyVictory(data, cfg, bossId, 20000)
	check("sans gel : comportement inchange (pieces versees, rien differe)", r3.Coins == R.Coins and r3.Deferred == 0)
	-- victoires sans pieces : rien a mettre en attente
	LionBoss.hold(pending, "p2", 0)
	check("rien a retenir : file vide", pending.p2 == nil and LionBoss.release(pending, "p2", data) == 0)
end

-- 3. Monture fantome : FindMount (RideFX) l'ignore ; sur le mock -------------------------------------------------------------
do
	local function node(name: string, attrs: any)
		return {
			Name = name,
			Parent = nil :: any,
			GetAttribute = function(self, k)
				return attrs[k]
			end,
		}
	end
	local stubModule = setmetatable({}, {
		__index = function()
			return function() end
		end,
	})
	local services = {}
	local fakeGame = {
		GetService = function(_, name)
			services[name] = services[name]
				or {
					WaitForChild = function()
						return {
							WaitForChild = function()
								return {}
							end,
						}
					end,
				}
			return services[name]
		end,
	}
	local env = {
		game = fakeGame,
		require = function()
			return stubModule
		end,
		setmetatable = setmetatable,
		ipairs = ipairs,
		pairs = pairs,
		math = math,
		table = table,
		string = string,
		pcall = pcall,
		tostring = tostring,
		type = type,
		workspace = {},
	}
	local fn = luau.load(
		fs.readFile("src/StarterPlayer/StarterPlayerScripts/RideFX.lua"),
		{ debugName = "RideFX", environment = env }
	)
	local RideFX = fn()
	local ghost = node("Runaway", { WRMount = true }) -- ancien comportement : le clone copiait l'attribut
	local real = node("Buffle", { WRMount = true })
	local folder: any = {
		GetChildren = function()
			return { ghost, real }
		end,
	}
	for _, n in ipairs({ ghost, real }) do
		n.Parent = folder
	end
	folder.Parent = {}
	local fx: any = setmetatable({ Track = folder }, { __index = RideFX })
	check("FindMount : ignore le fantome Runaway, prend la vraie monture", fx:FindMount() == real)
	fx.MountRef = ghost -- reference perimee vers le fantome : on ne la garde pas
	check("FindMount : une reference au fantome n'est jamais conservee", fx:FindMount() == real)
	local only: any = {
		GetChildren = function()
			return { ghost }
		end,
		Parent = {},
	}
	ghost.Parent = only
	local fx2: any = setmetatable({ Track = only }, { __index = RideFX })
	check("FindMount : seul le fantome present -> nil", fx2:FindMount() == nil)
	local srv = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	check(
		"serveur : le fantome perd WRMount et ses Highlight apres le Clone",
		srv:find('ghost:SetAttribute("WRMount", nil)', 1, true) ~= nil
			and srv:find('child.ClassName == "Highlight"', 1, true) ~= nil
	)
end

-- 4. Adaptateur MemoryStore absent au demarrage : recree avec backoff borne, sans expulsion -------------------------------
do
	local clock = { t = 5000 }
	local function now()
		return clock.t
	end
	local store = { data = {} :: any }
	function store:update(key, transform, ttl)
		local e = self.data[key]
		local new = transform(e and e.value or nil)
		if new == nil then
			return nil
		end
		self.data[key] = { value = new, expires = clock.t + ttl }
		return new
	end
	function store:get(key)
		local e = self.data[key]
		return e and e.value or nil
	end
	function store:remove(key)
		self.data[key] = nil
	end
	local available = false
	local attempts = {}
	local guard = LockGuard.new(nil, "u9", {
		now = now,
		lockFactory = function()
			table.insert(attempts, clock.t)
			if not available then
				error("MemoryStore indisponible")
			end
			return SessionLock.new(store, "job", { now = now })
		end,
	})
	guard:start("error")
	check("adaptateur absent : degrade, credits geles", not guard:canCredit())
	local kicked, recoveredAt = false, nil
	for _ = 1, 40 do -- 200 s
		clock.t += LockGuard.CHECK_INTERVAL
		local e = guard:step()
		kicked = kicked or e == "kick"
		if e == "recovered" and not recoveredAt then
			recoveredAt = clock.t
		end
	end
	check(
		"adaptateur absent 200 s : jamais d'expulsion, toujours gele",
		not kicked and not guard:canCredit() and guard.state == "degraded"
	)
	local gaps_ok = #attempts >= 3
	for i = 2, #attempts do
		local gap = attempts[i] - attempts[i - 1]
		gaps_ok = gaps_ok and gap >= 30 and gap <= 60
	end
	check("reessais espaces de 30 a 60 s (pas de rafale)", gaps_ok and #attempts <= 6)
	available = true
	for _ = 1, 24 do -- 120 s
		clock.t += LockGuard.CHECK_INTERVAL
		local e = guard:step()
		if e == "recovered" and not recoveredAt then
			recoveredAt = clock.t
		end
	end
	check(
		"le faux store revient : verrou pris, credits permis",
		recoveredAt ~= nil and guard.state == "held" and guard:canCredit()
	)
	check("le verrou est ecrit dans le store", store.data.u9 ~= nil and store.data.u9.value.Job == "job")
	check(
		"sans fabrique (ancien appel) : reste degrade sans erreur",
		(function()
			local g = LockGuard.new(nil, "u10", { now = now })
			g:start("error")
			clock.t += 600
			return g:step() == nil and g.state == "degraded"
		end)()
	)
	local ds = fs.readFile("src/ServerScriptService/Services/DataService.lua")
	check(
		"DataService : adaptateur recree par une fabrique (ensureLockAdapter)",
		ds:find("lockFactory", 1, true) ~= nil and ds:find("local function ensureLockAdapter", 1, true) ~= nil
	)
end

-- 5. Caisses de niveau : 5 iles x 3 paliers + anciennes cles ----------------------------------------------------------------
do
	local crates = {}
	local total = 0
	for _, island in ipairs(Islands.Order) do
		for _, tier in ipairs(LevelCrates.Tiers) do
			crates[LevelCrates.key(tier, island) :: string] = 2
			total += 1
		end
	end
	crates.Amelioree, crates.Rare, crates.Legendaire = 1, 1, 1 -- anciennes cles (palier seul)
	total += 3
	local cleaned = Profile.cleanLevelCrates(crates)
	local n = 0
	for _ in pairs(cleaned) do
		n += 1
	end
	check("caisses : 15 cles d'ile + 3 anciennes toutes conservees", total == 18 and n == 18)
	local junk = {}
	for i = 1, 40 do
		junk["k" .. i] = 1
	end
	local m = 0
	for _ in pairs(Profile.cleanLevelCrates(junk)) do
		m += 1
	end
	check("caisses : plafond de 24 cles", m == 24)
end

-- 6. Revive Robux paye pendant un gel : reapparition si l'offre tient, sinon credit stocke ---------------------------------
do
	local revive = ShopCatalog.byId(3740428299)
	check("produit revive du catalogue", revive ~= nil and revive.Grant ~= nil and revive.Grant.Revive == true)
	local frozen = true
	local data = { Coins = 0, Revives = 0, Receipts = {} }
	local deps = {
		canCredit = function()
			return not frozen
		end,
		dataOf = function(userId)
			return userId == 77 and data or nil
		end,
		save = function()
			return true
		end,
	}
	local receipt = { PurchaseId = "rv-1", ProductId = 3740428299, PlayerId = 77 }
	check(
		"revive paye pendant le gel : rien credite, en attente",
		Purchases.process(receipt, deps) == "NotProcessedYet" and data.Revives == 0 and Purchases.deferredCount(77) == 1
	)
	frozen = false
	local granted, revives = Purchases.replayDeferred(77, deps)
	check("reprise : revive accorde une fois et signale", granted == 1 and revives == 1 and data.Revives == 1)
	check("offre toujours valable : reapparition demandee", Revive.settlePaid(data, true, 0) == "revive")
	check(
		"offre expiree : le credit reste stocke (Revives = 1)",
		Revive.settlePaid(data, false, 0) == "stored" and data.Revives == 1
	)
	check(
		"limite de 3 par course atteinte : credit stocke",
		Revive.settlePaid(data, true, Revive.LIMIT_PER_RUN) == "stored"
	)
	check(
		"rejeu Roblox apres reprise : aucun doublon",
		Purchases.process(receipt, deps) == "PurchaseGranted" and data.Revives == 1
	)
	-- achat non revive : jamais compte comme revive
	local fake = { Key = "FFPack", Kind = "DeveloperProduct", Name = "t", Id = 990888, Grant = { Coins = 5 } }
	table.insert(ShopCatalog.Products, fake)
	frozen = true
	Purchases.process({ PurchaseId = "rv-2", ProductId = 990888, PlayerId = 77 }, deps)
	frozen = false
	local g2, r2 = Purchases.replayDeferred(77, deps)
	check("achat de pieces rejoue : accorde mais pas un revive", g2 == 1 and r2 == 0 and data.Revives == 1)
	table.remove(ShopCatalog.Products, #ShopCatalog.Products)
	local srv = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	check("serveur : la reprise du gel appelle settlePaidRevive", srv:find("settlePaidRevive(player)", 1, true) ~= nil)
end

print(string.format("finalfix : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
