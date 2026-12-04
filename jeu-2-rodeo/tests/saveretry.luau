local SaveRetry = require("../src/ReplicatedStorage/WildRush/SaveRetry")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local function makeStore(failFirst: number)
	local s = { calls = 0, saved = nil :: any, loads = 0 }
	function s:save(_key, data)
		self.calls += 1
		if self.calls <= failFirst then
			error("429 throttled")
		end
		self.saved = data
	end
	function s:load(_key)
		self.loads += 1
		if self.loads <= failFirst then
			error("503")
		end
		return self.saved
	end
	return s
end

-- succès direct
local s0 = makeStore(0)
local r0 = SaveRetry.save(s0, "k", { Coins = 1 })
check("succès 1er essai", r0.ok and r0.attempts == 1 and #r0.errors == 0)

-- réussi au 2e essai, délais injectés croissants
local waits = {}
local s1 = makeStore(1)
local r1 = SaveRetry.save(s1, "k", { Coins = 5 }, {
	attempts = 4,
	wait = function(t)
		table.insert(waits, t)
	end,
})
check("2e essai ok", r1.ok and r1.attempts == 2)
check(
	"1 erreur journalisée",
	#r1.errors == 1 and r1.errors[1].attempt == 1 and string.find(r1.errors[1].message, "429") ~= nil
)
check("1 attente", #waits == 1 and waits[1] == 1)
check("données sauvées", s1.saved.Coins == 5)

-- backoff croissant et plafonné
waits = {}
local s2 = makeStore(99)
local data = { Coins = 42, Discovered = { "Buffalo" } }
local r2 = SaveRetry.save(s2, "k", data, {
	attempts = 6,
	delay = SaveRetry.backoff(1, 8),
	wait = function(t)
		table.insert(waits, t)
	end,
})
check("abandon", not r2.ok and r2.gaveUp and r2.attempts == 6 and #r2.errors == 6)
check(
	"backoff 1,2,4,8,8",
	#waits == 5 and waits[1] == 1 and waits[2] == 2 and waits[3] == 4 and waits[4] == 8 and waits[5] == 8
)
check("état mémoire intact", data.Coins == 42 and data.Discovered[1] == "Buffalo" and s2.saved == nil)

-- pas d'attente après le dernier essai ; attempts minimal = 1
waits = {}
local r3 = SaveRetry.save(makeStore(99), "k", {}, {
	attempts = 0,
	wait = function(t)
		table.insert(waits, t)
	end,
})
check("au moins 1 essai", r3.attempts == 1 and #waits == 0 and r3.gaveUp)

-- le store ne reçoit pas la table vivante (mutation concurrente sans effet)
local live = { Coins = 1 }
local s4 = makeStore(0)
SaveRetry.save(s4, "k", live)
live.Coins = 999
check("copie isolée", s4.saved.Coins == 1)

-- chargement
local s5 = makeStore(0)
check("load empty", SaveRetry.load(s5, "k").status == "empty")
s5.saved = { Coins = 3 }
local l5 = SaveRetry.load(s5, "k")
check("load ok", l5.status == "ok" and l5.data.Coins == 3)
local s6 = makeStore(1)
s6.saved = { Coins = 8 }
local l6 = SaveRetry.load(s6, "k")
check("load 2e essai", l6.status == "ok" and l6.attempts == 2 and l6.data.Coins == 8)
local l7 = SaveRetry.load(makeStore(99), "k", { attempts = 3 })
check("load failed", l7.status == "failed" and l7.data == nil and #l7.errors == 3)

print(("saveretry : %d OK, %d échec(s)"):format(passed, failed))
if failed > 0 then
	error("tests saveretry en échec")
end
