-- SessionLock : verrou de session avec faux store, faux horloge (acquisition, refus, expiration, rafraichissement, liberation, panne).
local process = require("@lune/process")
local SessionLock = require("../src/ReplicatedStorage/WildRush/SessionLock")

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

-- Faux MemoryStore : meme semantique que HashMap:UpdateAsync (transform nil -> annule) ; expiration geree par le store.
local function makeStore()
	local s = { data = {} :: any, broken = false, removes = 0 }
	local function live(key)
		local e = s.data[key]
		if e and e.expires <= clock.t then
			s.data[key] = nil
			return nil
		end
		return e
	end
	function s:update(key, transform, ttl)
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
		self.removes += 1
		self.data[key] = nil
	end
	return s
end

local function wait(seconds: number)
	clock.t += seconds
end

local store = makeStore()
local A = SessionLock.new(store, "job-A", { now = now, wait = wait })
local B = SessionLock.new(store, "job-B", { now = now, wait = wait })

-- acquisition
check("A prend le verrou", A:tryAcquire("u1") == "ok")
check("A reprend son propre verrou", A:tryAcquire("u1") == "ok")
-- refus par un autre JobId
local st, holder = B:tryAcquire("u1")
check("B refuse tant que A detient", st == "busy" and holder == "job-A")
-- un autre joueur n'est pas concerne
check("autre joueur libre", B:tryAcquire("u2") == "ok")

-- B attend la fenetre (25 s) sans que A libere : refus final apres le delai
local t0 = clock.t
local stB = B:acquire("u1")
check("B abandonne apres la fenetre", stB == "busy")
check("B a attendu toute la fenetre", clock.t - t0 >= SessionLock.RETRY_WINDOW)

-- rafraichissement par A : repousse l'expiration
clock.t += 15 -- encore dans le TTL (45 s) de la prise initiale
check("A rafraichit", A:refresh("u1") == "ok")
clock.t += 30 -- plus de 45 s apres la prise initiale, mais 30 s apres le rafraichissement : encore valide
check("verrou rafraichi toujours valide pour B", B:tryAcquire("u1") == "busy")

-- liberation par A pendant l'attente de B : B obtient le verrou
local released = false
local B2 = SessionLock.new(store, "job-B", {
	now = now,
	wait = function(s)
		clock.t += s
		if not released then
			released = true
			A:release("u1")
		end
	end,
})
check("B obtient apres liberation par A", B2:acquire("u1") == "ok")
check("le verrou appartient a B", store:get("u1").Job == "job-B")

-- release ne supprime jamais le verrou d'un autre
local before = store.removes
check("A ne libere pas le verrou de B", A:release("u1") == true and store.removes == before and store:get("u1") ~= nil)
-- A a perdu : refresh -> lost
check("refresh signale la perte", A:refresh("u1") == "lost")

-- expiration (serveur A mort : plus de rafraichissement)
clock.t += SessionLock.TTL + 1
check("verrou expire : A le reprend", A:tryAcquire("u1") == "ok")
-- expiration selon l'horodatage meme si le store ne l'a pas purge
local store2 = makeStore()
store2.data["u9"] = { value = { Job = "job-X", At = clock.t - 1000 }, expires = clock.t + 9999 }
local C = SessionLock.new(store2, "job-C", { now = now, wait = wait })
check("horodatage trop vieux ignore", C:tryAcquire("u9") == "ok")

-- valeur corrompue : traitee comme absente
local store3 = makeStore()
store3.data["u8"] = { value = "n'importe quoi", expires = clock.t + 100 }
local D = SessionLock.new(store3, "job-D", { now = now, wait = wait })
check("valeur corrompue ecrasee", D:tryAcquire("u8") == "ok")

-- constantes : TTL 45 s, rafraichissement 15 s (au moins 3 rafraichissements par TTL), fenetre d'attente 25 s
check("TTL 45 s", SessionLock.TTL == 45)
check("rafraichissement 15 s", SessionLock.REFRESH_INTERVAL == 15)
check("fenetre d'attente 25 s", SessionLock.RETRY_WINDOW == 25)
check("fenetre > rafraichissement", SessionLock.RETRY_WINDOW > SessionLock.REFRESH_INTERVAL)

-- jeton de session par profil : l'ancienne session (jeton Job:1) ne supprime pas le verrou de la nouvelle (Job:2)
local store4 = makeStore()
local old = SessionLock.new(store4, "job-A:1", { now = now, wait = wait })
local new = SessionLock.new(store4, "job-A:2", { now = now, wait = wait })
check("ancienne session prend le verrou", old:tryAcquire("u7") == "ok")
check("nouvelle session (meme serveur) attend", new:tryAcquire("u7") == "busy")
check("ancienne session libere", old:release("u7") == true and store4:get("u7") == nil)
check("nouvelle session prend le verrou", new:tryAcquire("u7") == "ok")
local removesBefore = store4.removes
check(
	"liberation tardive de l'ancienne : verrou de la nouvelle intact",
	old:release("u7") == true and store4.removes == removesBefore and store4:get("u7").Job == "job-A:2"
)

-- panne du store : "error", jamais "busy" (le joueur n'est pas bloque)
store.broken = true
local se = A:tryAcquire("u5")
check("panne : tryAcquire -> error", se == "error")
check("panne : acquire -> error sans attente", A:acquire("u5") == "error")
check("panne : refresh -> error", A:refresh("u5") == "error")
check("panne : release ne plante pas", A:release("u5") == false)
store.broken = false

print(("sessionlock : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
