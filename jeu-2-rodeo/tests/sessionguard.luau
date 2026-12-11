-- LockGuard + Purchases : application du verrou de session (faux MemoryStore, fausse horloge).
-- Perte du verrou -> credits geles ; reprise ; expulsion apres delai ; panne MemoryStore -> mode degrade sans expulsion ;
-- achat paye pendant le gel livre apres la reprise, une seule fois.
local process = require("@lune/process")
local SessionLock = require("../src/ReplicatedStorage/WildRush/SessionLock")
local LockGuard = require("../src/ReplicatedStorage/WildRush/LockGuard")
local Purchases = require("../src/ReplicatedStorage/WildRush/Purchases")
local ShopCatalog = require("../src/ReplicatedStorage/WildRush/ShopCatalog")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local clock = { t = 1000 }
local function now()
	return clock.t
end

local function makeStore()
	local s = { data = {} :: any, broken = false, calls = 0 }
	local function live(key)
		local e = s.data[key]
		if e and e.expires <= clock.t then
			s.data[key] = nil
			return nil
		end
		return e
	end
	function s:update(key, transform, ttl)
		self.calls += 1
		if self.broken then
			error("MemoryStore 500")
		end
		local e = live(key)
		local new = transform(e and e.value or nil)
		if new == nil then
			return nil
		end
		self.data[key] = { value = new, expires = clock.t + ttl }
		return new
	end
	function s:get(key)
		if self.broken then
			error("MemoryStore 500")
		end
		local e = live(key)
		return e and e.value or nil
	end
	function s:remove(key)
		if self.broken then
			error("MemoryStore 500")
		end
		self.data[key] = nil
	end
	return s
end

-- Avance le temps par pas de CHECK_INTERVAL en appelant step ; renvoie la liste des evenements.
local function run(guard, seconds: number)
	local events = {}
	local stop = clock.t + seconds
	while clock.t < stop do
		clock.t += LockGuard.CHECK_INTERVAL
		local e = guard:step()
		if e then
			table.insert(events, { e = e, t = clock.t })
		end
	end
	return events
end
local function has(events, name)
	for _, ev in ipairs(events) do
		if ev.e == name then
			return ev
		end
	end
	return nil
end
local function count(events, name)
	local n = 0
	for _, ev in ipairs(events) do
		if ev.e == name then
			n += 1
		end
	end
	return n
end

-- 1. Verrou pris : credits permis, rafraichis toutes les 15 s, toujours permis
do
	local store = makeStore()
	local lockA = SessionLock.new(store, "A", { now = now })
	local g = LockGuard.new(lockA, "u1", { now = now })
	g:start(lockA:acquire("u1"))
	check("verrou pris : credits permis", g:canCredit())
	local ev = run(g, 120)
	check("rafraichissements reussis : aucun evenement, credits permis", #ev == 0 and g:canCredit())
	check("rafraichi (verrou toujours a A)", store.data.u1.value.Job == "A")
end

-- 2. Perte du verrou (autre serveur) -> gel, reprise avec backoff quand l'autre libere
do
	local store = makeStore()
	local lockA = SessionLock.new(store, "A", { now = now })
	local lockB = SessionLock.new(store, "B", { now = now })
	local g = LockGuard.new(lockA, "u2", { now = now })
	g:start(lockA:acquire("u2"))
	store.data.u2 = { value = { Job = "B", At = clock.t }, expires = clock.t + 45 } -- B a pris le verrou
	local ev = run(g, 20)
	check("perte detectee : evenement lost", has(ev, "lost") ~= nil and g.state == "lost")
	check("perte : credits geles", not g:canCredit())
	check("perte : titulaire memorise", g.holder == "B")
	local before = store.calls
	run(g, 20)
	check("reprise : nouveaux essais pendant le gel", store.calls > before and not g:canCredit())
	lockB:release("u2") -- B rend le verrou
	ev = run(g, 30)
	check("reprise du verrou : evenement recovered", has(ev, "recovered") ~= nil)
	check("reprise : credits de nouveau permis", g:canCredit() and store.data.u2.value.Job == "A")
	check("reprise : pas d'expulsion", has(ev, "kick") == nil)
end

-- 3. Verrou perdu et jamais repris -> une seule expulsion apres LOST_GRACE
do
	local store = makeStore()
	local lockA = SessionLock.new(store, "A", { now = now })
	local g = LockGuard.new(lockA, "u3", { now = now })
	g:start(lockA:acquire("u3"))
	local function bRefresh()
		store.data.u3 = { value = { Job = "B", At = clock.t }, expires = clock.t + 45 }
	end
	bRefresh()
	local events = {}
	for _ = 1, 40 do
		clock.t += LockGuard.CHECK_INTERVAL
		bRefresh() -- B rafraichit son verrou en continu
		local e = g:step()
		if e then
			table.insert(events, { e = e, t = clock.t })
		end
	end
	local lost, kick = has(events, "lost"), has(events, "kick")
	check("expulsion apres le delai", lost ~= nil and kick ~= nil)
	check("expulsion pas avant LOST_GRACE", kick and lost and kick.t - lost.t >= LockGuard.LOST_GRACE)
	check("expulsion pas trop tard (< grace + 2 pas)", kick and lost and kick.t - lost.t <= LockGuard.LOST_GRACE + 10)
	check("une seule expulsion", count(events, "kick") == 1 and g.state == "kicked")
	check("credits geles jusqu'au bout", not g:canCredit())
	-- backoff : delais croissants bornes
	local g2 = LockGuard.new(lockA, "u3", { now = now })
	g2:_lost(clock.t, "B")
	local d1 = g2.nextAt - clock.t
	g2:_backoff(clock.t)
	local d2 = g2.nextAt - clock.t
	for _ = 1, 10 do
		g2:_backoff(clock.t)
	end
	check(
		"backoff croissant et borne",
		d1 == LockGuard.RETRY_BASE and d2 == 2 * d1 and g2.nextAt - clock.t == LockGuard.RETRY_MAX
	)
end

-- 4. MemoryStore en panne des le chargement : mode degrade, gel, AUCUNE expulsion, reprise quand le service revient
do
	local store = makeStore()
	store.broken = true
	local lockA = SessionLock.new(store, "A", { now = now })
	local g = LockGuard.new(lockA, "u4", { now = now })
	g:start(lockA:acquire("u4"))
	check("panne au chargement : degrade, credits geles", g.state == "degraded" and not g:canCredit())
	local before = store.calls
	local ev = run(g, 600)
	check("panne 10 min : jamais d'expulsion", has(ev, "kick") == nil and g.state == "degraded")
	check("panne : essais bornes (backoff, pas a chaque pas)", store.calls - before < 600 / LockGuard.CHECK_INTERVAL)
	check("panne : des essais quand meme", store.calls - before >= 600 / LockGuard.RETRY_MAX - 1)
	store.broken = false
	ev = run(g, 40)
	check("service revenu : verrou repris, credits permis", has(ev, "recovered") ~= nil and g:canCredit())
end

-- 5. Rafraichissements en echec : credits permis tant que le verrou est confirme, puis gel sans expulsion
do
	local store = makeStore()
	local lockA = SessionLock.new(store, "A", { now = now })
	local g = LockGuard.new(lockA, "u5", { now = now })
	g:start(lockA:acquire("u5"))
	local t0 = clock.t
	store.broken = true
	local okEarly = true
	local events = {}
	while clock.t < t0 + 120 do
		clock.t += LockGuard.CHECK_INTERVAL
		local e = g:step()
		if e then
			table.insert(events, { e = e, t = clock.t })
		end
		if clock.t - t0 < LockGuard.CONFIRM_WINDOW and not g:canCredit() then
			okEarly = false
		end
	end
	check("echec de rafraichissement : credits permis dans la fenetre de confirmation", okEarly)
	local deg = has(events, "degraded")
	check("au-dela de la fenetre : degrade et gel", deg ~= nil and deg.t - t0 >= LockGuard.CONFIRM_WINDOW)
	check("fenetre < TTL (aucun autre serveur n'a pu prendre le verrou)", LockGuard.CONFIRM_WINDOW < SessionLock.TTL)
	check("panne de rafraichissement : pas d'expulsion", has(events, "kick") == nil and not g:canCredit())
	-- verrou expire pendant la panne, un autre serveur le prend : degrade -> lost -> expulsion
	store.broken = false
	store.data.u5 = { value = { Job = "B", At = clock.t }, expires = clock.t + 1e6 }
	local function bRefresh()
		store.data.u5.value.At = clock.t
	end
	events = {}
	for _ = 1, 30 do
		clock.t += LockGuard.CHECK_INTERVAL
		bRefresh()
		local e = g:step()
		if e then
			table.insert(events, e)
		end
	end
	check(
		"degrade puis verrou vu chez un autre : lost puis kick",
		table.find(events, "lost") ~= nil and table.find(events, "kick") ~= nil
	)
end

-- 6. Pas de MemoryStore du tout (lock = nil) : degrade permanent, aucune erreur
do
	local g = LockGuard.new(nil, "u6", { now = now })
	g:start("error")
	local ev = run(g, 300)
	check("sans MemoryStore : degrade, credits geles, sans evenement", #ev == 0 and not g:canCredit())
end

-- 7. Arret (joueur parti) pendant le gel : plus aucun essai
do
	local store = makeStore()
	store.broken = true
	local lockA = SessionLock.new(store, "A", { now = now })
	local g = LockGuard.new(lockA, "u7", { now = now })
	g:start(lockA:acquire("u7"))
	g:stop()
	store.broken = false
	local before = store.calls
	local ev = run(g, 60)
	check("arrete : aucun essai, verrou jamais repris", #ev == 0 and store.calls == before and store.data.u7 == nil)
end

-- 8. Achat Robux paye pendant le gel : en attente (NotProcessedYet), livre a la reprise, jamais en double
do
	local fake = { Key = "GuardPack", Kind = "DeveloperProduct", Name = "t", Id = 990777, Grant = { Coins = 300 } }
	table.insert(ShopCatalog.Products, fake)
	local frozen = true
	local data = { Coins = 10, Receipts = {} }
	local saves = 0
	local deps = {
		canCredit = function(_userId)
			return not frozen
		end,
		dataOf = function(userId)
			return userId == 42 and data or nil
		end,
		save = function(_userId)
			saves += 1
			return true
		end,
	}
	local receipt = { PurchaseId = "g-1", ProductId = 990777, PlayerId = 42 }
	local r1 = Purchases.process(receipt, deps)
	check("gel : recu non confirme (NotProcessedYet)", r1 == "NotProcessedYet")
	check("gel : aucun credit, aucun recu, aucune ecriture", data.Coins == 10 and #data.Receipts == 0 and saves == 0)
	check("gel : recu mis en attente", Purchases.deferredCount(42) == 1)
	check(
		"rejeu Roblox pendant le gel : toujours en attente, sans doublon",
		Purchases.process(receipt, deps) == "NotProcessedYet" and Purchases.deferredCount(42) == 1
	)
	check(
		"rejeu serveur pendant le gel : rien de livre",
		Purchases.replayDeferred(42, deps) == 0 and data.Coins == 10 and Purchases.deferredCount(42) == 1
	)
	frozen = false
	local n = Purchases.replayDeferred(42, deps)
	check("reprise : achat livre une fois", n == 1 and data.Coins == 310 and data.Receipts[1] == "g-1")
	check("reprise : file vide", Purchases.deferredCount(42) == 0)
	local r2 = Purchases.process(receipt, deps)
	check(
		"rejeu Roblox apres reprise : confirme sans nouveau credit",
		r2 == "PurchaseGranted" and data.Coins == 310 and #data.Receipts == 1
	)
	-- recu accorde en memoire mais non ecrit, puis gel : jamais confirme pendant le gel
	local saveOk = false
	deps.save = function()
		return saveOk
	end
	local rc = { PurchaseId = "g-2", ProductId = 990777, PlayerId = 42 }
	check("ecriture en echec : en attente", Purchases.process(rc, deps) == "NotProcessedYet" and data.Coins == 610)
	frozen = true
	saveOk = true
	check(
		"recu en memoire + gel : pas confirme, pas de nouveau credit",
		Purchases.process(rc, deps) == "NotProcessedYet" and data.Coins == 610
	)
	frozen = false
	Purchases.replayDeferred(42, deps)
	check(
		"reprise : recu en memoire confirme sans double credit",
		Purchases.process(rc, deps) == "PurchaseGranted" and data.Coins == 610
	)
	-- joueur parti pendant le gel : attente oubliee (Roblox rejouera sur le prochain serveur)
	frozen = true
	Purchases.process({ PurchaseId = "g-3", ProductId = 990777, PlayerId = 42 }, deps)
	Purchases.forgetDeferred(42)
	check("depart : attente oubliee, rien credite", Purchases.deferredCount(42) == 0 and data.Coins == 610)
	-- sans canCredit (anciens appelants) : comportement inchange
	deps.canCredit = nil
	check(
		"sans canCredit : achat accorde comme avant",
		Purchases.process({ PurchaseId = "g-4", ProductId = 990777, PlayerId = 42 }, deps) == "PurchaseGranted"
			and data.Coins == 910
	)
	for i, p in ipairs(ShopCatalog.Products) do
		if p == fake then
			table.remove(ShopCatalog.Products, i)
			break
		end
	end
end

print(("sessionguard : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
