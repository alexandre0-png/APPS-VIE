-- Tests QA complémentaires (PlayerDataCore + EconomyCore) : réessais, écritures concurrentes (coroutines),
-- déconnexion brutale / serveur zombie, données anciennes ou corrompues, plafonds, idempotence txId.
-- Un test en échec ici signale un défaut du code de production (src/ non modifié par la QA).
local H = require("./lib/harness")
local Core = require("../src/ServerScriptService/PlayerData/PlayerDataCore")
local Schema = require("../src/ServerScriptService/PlayerData/Schema")
local Mock = require("../src/ServerScriptService/PlayerData/MockDataStore")
local EconomyCore = require("../src/ServerScriptService/Economy/EconomyCore")
local ReasonTable = require("../src/ServerScriptService/Economy/ReasonTable")
local EconomyConfig = require("../src/ReplicatedStorage/Config/Economy")
local Rewards = require("../src/ReplicatedStorage/Config/Rewards")
local Products = require("../src/ReplicatedStorage/Config/Products")

local S = Core.Status
local E = EconomyCore.Errors
local REASONS = ReasonTable.build(EconomyConfig, Rewards, Products)

local function server(shared, clock, jobId, extra, store)
	store = store or Mock.new(shared)
	local opts = {
		store = store,
		jobId = jobId,
		schema = Schema,
		starting = EconomyConfig.StartingBalances,
		now = clock.now,
		wait = clock.wait,
	}
	for k, v in extra or {} do
		opts[k] = v
	end
	return Core.new(opts), store
end

-- Reprend une coroutine jusqu'à sa fin (les suspensions "in_update" sont relâchées aussitôt).
local function drive(co, maxSteps)
	local last
	for _ = 1, maxSteps or 100 do
		local res = table.pack(coroutine.resume(co))
		assert(res[1], "coroutine en erreur : " .. tostring(res[2]))
		last = res
		if coroutine.status(co) == "dead" then
			return table.unpack(last, 2, last.n)
		end
	end
	error("coroutine non terminée")
end

-- Store qui écrit réellement puis lève une erreur (délai réseau : UpdateAsync validé côté Roblox, réponse perdue).
local function commitThenFail(shared)
	local inner = Mock.new(shared)
	local w = { armed = 0, inner = inner }
	function w:update(key, transform, userIds)
		local r = inner:update(key, transform, userIds)
		if self.armed > 0 then
			self.armed -= 1
			error("timeout après validation")
		end
		return r
	end
	return w
end

local function economy(pd, clock, cfg)
	local cap = pd:claimWalletCapability()
	return EconomyCore.new({
		config = cfg or EconomyConfig,
		reasons = REASONS,
		rewards = Rewards,
		now = clock.now,
		access = {
			get = function(key, section)
				return pd:get(key, section)
			end,
			mutate = function(key, section, fn)
				return pd:updateProtected(cap, key, section, fn)
			end,
		},
	})
end

-- ===================== PlayerDataCore : réessais =====================

H.test("réessais : paliers 1,2,4,8 puis le dernier se répète (retries = 7)", function()
	local clock = H.clock()
	local a, store = server({}, clock, "A", { retries = 7 })
	store:failNext(6)
	H.eq((a:load("u_1", 1)), S.OK, "succès à la 7e tentative")
	H.eq(store.calls, 7, "7 appels")
	local expected = { 1, 2, 4, 8, 8, 8 }
	H.eq(#clock.waits, #expected, "nombre d'attentes")
	for i, w in expected do
		H.eq(clock.waits[i], w, "attente " .. i)
	end
end)

H.test("chargement en échec total : aucun enregistrement ni verrou créé", function()
	local clock = H.clock()
	local shared = {}
	local a, store = server(shared, clock, "A")
	store:failNext(99)
	H.eq((a:load("u_1", 1)), S.ERROR, "statut")
	H.eq(shared.u_1, nil, "rien en base")
	H.eq(#clock.waits, 4, "4 attentes entre 5 tentatives (pas d'attente après la dernière)")
end)

H.test("libération en échec puis réessai (comme releasePlayer) : verrou finalement retiré", function()
	local clock = H.clock()
	local shared = {}
	local a, store = server(shared, clock, "A")
	a:load("u_1", 1)
	a:update("u_1", "stats", function(s)
		s.runs = 4
	end)
	store:failNext(5)
	H.eq(a:save("u_1", { release = true }), S.ERROR, "1re libération en erreur")
	H.ok(a.profiles.u_1 ~= nil, "profil gardé en mémoire")
	H.eq(a:save("u_1", { release = true }), S.OK, "réessai")
	H.eq(shared.u_1.lock, nil, "verrou retiré")
	H.eq(shared.u_1.data.stats.runs, 4, "donnée écrite")
end)

H.test("sauvegarde validée mais réponse perdue : le réessai réussit, pas de faux verrou perdu", function()
	local clock = H.clock()
	local shared = {}
	local store = commitThenFail(shared)
	local a = server(shared, clock, "A", nil, store)
	H.eq((a:load("u_1", 1)), S.OK, "chargement")
	a:update("u_1", "stats", function(s)
		s.x = 1
	end)
	store.armed = 1
	H.eq(a:save("u_1"), S.OK, "réessai idempotent")
	H.ok(a:isLoaded("u_1"), "toujours chargé")
	H.eq(shared.u_1.data.stats.x, 1, "écrit")
end)

H.test("chargement validé mais réponse perdue : le réessai ne compte pas deux sessions", function()
	local clock = H.clock()
	local shared = {}
	local store = commitThenFail(shared)
	store.armed = 1
	local a = server(shared, clock, "A", nil, store)
	local st, p = a:load("u_1", 1)
	H.eq(st, S.OK, "repris grâce à la même session")
	H.eq(p.data.meta.sessions, 1, "meta.sessions")
end)

-- ===================== Verrou, déconnexion brutale, zombie =====================

H.test("verrou qui périme pendant l'attente : le 2e serveur l'obtient avant lockWait", function()
	local clock = H.clock()
	local shared = {}
	local a = server(shared, clock, "A")
	a:load("u_1", 1)
	clock.advance(170)
	local b = server(shared, clock, "B")
	local st = b:load("u_1", 1)
	H.eq(st, S.OK, "repris à la péremption (180 s)")
	H.eq(#clock.waits, 2, "deux attentes de 5 s")
	H.eq(shared.u_1.lock.job, "B", "verrou B")
end)

H.test("zombie après libération par le repreneur : écriture refusée, données de B intactes", function()
	local clock = H.clock()
	local shared = {}
	local a = server(shared, clock, "A")
	a:load("u_1", 1)
	clock.advance(500)
	local b = server(shared, clock, "B")
	b:load("u_1", 1)
	b:update("u_1", "stats", function(s)
		s.owner = "B"
	end)
	H.eq(b:save("u_1", { release = true }), S.OK, "B libère")
	a:update("u_1", "stats", function(s)
		s.owner = "A"
	end)
	H.eq(a:save("u_1", { release = true }), S.LOST, "libération zombie refusée")
	H.eq(shared.u_1.data.stats.owner, "B", "données de B")
	H.eq(shared.u_1.lock, nil, "pas de verrou recréé")
end)

H.test("zombie en pleine écriture : reprise du verrou pendant UpdateAsync -> lost, pas d'écrasement", function()
	local clock = H.clock()
	local shared = {}
	local a, storeA = server(shared, clock, "A")
	a:load("u_1", 1)
	a:update("u_1", "stats", function(s)
		s.owner = "A"
	end)
	clock.advance(200)
	storeA.yieldInUpdate = true
	local co = coroutine.create(function()
		return a:save("u_1")
	end)
	local _, tag = coroutine.resume(co)
	H.eq(tag, "in_update", "A suspendu")
	local b = server(shared, clock, "B")
	H.eq((b:load("u_1", 1)), S.OK, "B reprend le verrou périmé")
	H.eq(drive(co), S.LOST, "A détecte la perte à la relecture")
	H.eq(shared.u_1.lock.job, "B", "verrou B")
	H.eq(shared.u_1.data.stats.owner, nil, "écriture de A absente")
end)

H.test("deux serveurs chargent un nouveau profil en même temps : un seul propriétaire", function()
	local clock = H.clock()
	local shared = {}
	local a, sa = server(shared, clock, "A")
	local b, sb = server(shared, clock, "B", { lockWait = 0 })
	sa.yieldInUpdate, sb.yieldInUpdate = true, true
	local coA = coroutine.create(function()
		return a:load("u_1", 1)
	end)
	local coB = coroutine.create(function()
		return b:load("u_1", 1)
	end)
	coroutine.resume(coA)
	coroutine.resume(coB) -- les deux ont lu « vide »
	H.eq((drive(coA)), S.OK, "A")
	H.eq((drive(coB)), S.LOCKED, "B refusé à la relecture")
	H.eq(shared.u_1.lock.job, "A", "verrou A")
	H.ok(not b:isLoaded("u_1"), "B sans profil")
end)

-- Ordonnanceur coopératif : reprend chaque coroutine à tour de rôle jusqu'à ce que toutes soient terminées.
local function runAll(cos, maxSteps)
	local results = {}
	for _ = 1, maxSteps or 10000 do
		local alive = false
		for i, co in cos do
			if coroutine.status(co) == "suspended" then
				alive = true
				local res = table.pack(coroutine.resume(co))
				assert(res[1], "coroutine " .. i .. " en erreur : " .. tostring(res[2]))
				if coroutine.status(co) == "dead" then
					results[i] = res
				end
			end
		end
		if not alive then
			return results
		end
	end
	error("coroutines non terminées")
end

H.test("même serveur, deux chargements simultanés du même joueur : le 2e obtient le profil chargé", function()
	-- Cas réel : onPlayerAdded lancé deux fois (PlayerAdded + boucle GetPlayers au démarrage).
	local clock = H.clock()
	local shared = {}
	-- wait() qui rend la main (comme task.wait) pour que l'autre chargement progresse.
	local function yieldingWait(s)
		clock.wait(s)
		if coroutine.isyieldable() then
			coroutine.yield("wait")
		end
	end
	local a, store = server(shared, clock, "A", { wait = yieldingWait })
	store.yieldInUpdate = true
	local co1 = coroutine.create(function()
		return a:load("u_1", 1)
	end)
	local co2 = coroutine.create(function()
		return a:load("u_1", 1)
	end)
	local res = runAll({ co1, co2 })
	H.eq(res[1][2], S.OK, "1er")
	H.eq(res[2][2], S.OK, "2e chargement (obtenu : " .. tostring(res[2][2]) .. " / " .. tostring(res[2][3]) .. ")")
	H.ok(res[1][3] == res[2][3], "même profil")
	H.eq(shared.u_1.lock.session, res[1][3].session, "une seule session en base")
end)

H.test("retour du joueur sur le même serveur pendant sa libération : profil utilisable", function()
	local clock = H.clock()
	local shared = {}
	local a, store = server(shared, clock, "A")
	a:load("u_1", 1)
	store.yieldInUpdate = true
	local co = coroutine.create(function()
		return a:save("u_1", { release = true })
	end)
	coroutine.resume(co) -- libération en cours (UpdateAsync en vol)
	store.yieldInUpdate = false
	local st = a:load("u_1", 1)
	H.eq(drive(co), S.OK, "libération terminée")
	H.ok(st ~= S.OK or a:isLoaded("u_1"), "load a renvoyé OK mais le profil n'est plus chargé")
end)

H.test("retour du joueur après une libération restée en échec : profil utilisable", function()
	local clock = H.clock()
	local shared = {}
	local a, store = server(shared, clock, "A")
	a:load("u_1", 1)
	store:failNext(99)
	for _ = 1, 3 do -- releasePlayer : 3 essais
		a:save("u_1", { release = true })
	end
	store:failNext(0)
	local st = a:load("u_1", 1)
	H.ok(st ~= S.OK or a:isLoaded("u_1"), "load a renvoyé OK sur un profil en libération (mutations refusées)")
end)

H.test("modification pendant une écriture sans nouvelle demande : profil reste marqué modifié", function()
	local clock = H.clock()
	local a, store = server({}, clock, "A")
	a:load("u_1", 1)
	store.yieldInUpdate = true
	local co = coroutine.create(function()
		return a:save("u_1")
	end)
	coroutine.resume(co)
	a:update("u_1", "stats", function(s)
		s.after = true -- absent de l'instantané en cours d'écriture
	end)
	H.eq(drive(co), S.OK, "écriture")
	H.ok(a.profiles.u_1.dirty, "dirty remis à false alors que la modification n'est pas écrite")
end)

-- ===================== Données anciennes / corrompues =====================

H.test(
	"sauvegarde sans version (pré-versionnement) : migrée, données conservées, réécrite en version courante",
	function()
		local clock = H.clock()
		local shared = { u_1 = { data = { wallet = { coins = 7 }, meta = { createdAt = 5, sessions = 3 } } } }
		local a = server(shared, clock, "A")
		local st, p = a:load("u_1", 1)
		H.eq(st, S.OK, "statut")
		H.eq(p.data.wallet.coins, 7, "pièces")
		H.eq(p.data.meta.sessions, 4, "sessions")
		H.eq(p.data.meta.createdAt, 5, "createdAt conservé")
		H.eq(shared.u_1.version, Schema.VERSION, "version")
	end
)

H.test("verrou d'ancien format (booléen, sans horodatage) : ignoré, profil chargé", function()
	local clock = H.clock()
	for i, lock in { true, { job = "X", session = "X#1" }, { job = "X", at = "hier" } } do
		local shared = { u_1 = { version = 1, data = {}, lock = lock } }
		local a = server(shared, clock, "A")
		H.eq((a:load("u_1", 1)), S.OK, "format " .. i)
		H.eq(shared.u_1.lock.job, "A", "verrou réécrit " .. i)
	end
end)

H.test("enregistrement corrompu (data absente, chaîne) : erreur, base non écrasée", function()
	for i, rec in { { version = 1 }, "garbage" } do
		local clock = H.clock()
		local shared = { u_1 = rec }
		local a = server(shared, clock, "A")
		H.eq((a:load("u_1", 1)), S.ERROR, "statut " .. i)
		H.ok(shared.u_1 == rec or (type(rec) == "table" and shared.u_1.lock == nil), "intact " .. i)
		H.ok(not a:isLoaded("u_1"), "non chargé " .. i)
	end
end)

-- ===================== EconomyCore : plafonds =====================

local DAY0 = 86400 * 20000 + 3600

local function eco(opts)
	opts = opts or {}
	local clock = opts.clock or H.clock(DAY0)
	local shared = opts.shared or {}
	local pd, store = server(shared, clock, opts.jobId or "A")
	local e = economy(pd, clock, opts.config)
	pd:load("u_1", 1)
	return e, pd, clock, shared, store
end

H.test("plafond journalier : reste exact accepté sans troncature, puis versement à 0 (ok, tronqué)", function()
	local e, pd = eco()
	local capDay = EconomyConfig.DailyCaps.coins
	local fills = math.floor(capDay / 1500)
	for _ = 1, fills do
		H.ok(e:grant("u_1", "mission_weekly", { coins = 1500 }).ok, "remplissage")
	end
	local r = e:grant("u_1", "mission_weekly", { coins = capDay - fills * 1500 })
	H.ok(r.ok and not r.truncated, "reste exact")
	local z = e:grant("u_1", "race", { coins = 100 }, { txId = "t-zero" })
	H.ok(z.ok and z.truncated and z.granted.coins == 0, "versement à 0")
	H.ok(e:grant("u_1", "race", { coins = 100 }, { txId = "t-zero" }).duplicate, "txId consommé même à 0")
	H.eq(pd:get("u_1", "wallet").coins, capDay, "solde")
end)

H.test("plafonds journaliers indépendants par monnaie", function()
	local e, pd = eco()
	for _ = 1, 30 do
		e:grant("u_1", "mission_weekly", { coins = 1500, xp = 1000 })
	end
	local w = pd:get("u_1", "wallet")
	H.eq(w.coins, EconomyConfig.DailyCaps.coins, "pièces")
	H.eq(w.xp, EconomyConfig.DailyCaps.xp, "xp")
end)

H.test("remboursement : exempté du plafond journalier et non compté", function()
	local e, pd = eco()
	for _ = 1, math.ceil(EconomyConfig.DailyCaps.coins / 1500) do
		e:grant("u_1", "mission_weekly", { coins = 1500 })
	end
	local r = e:grant("u_1", "refund", { coins = 35000 })
	H.ok(r.ok and r.granted.coins == 35000, "intégral")
	H.eq(pd:get("u_1", "economy").daily.coins, EconomyConfig.DailyCaps.coins, "non compté")
end)

H.test("solde déjà au-dessus de MaxBalance (ancienne donnée) : versement à 0, solde non réduit", function()
	local cfg = table.clone(EconomyConfig)
	cfg.MaxBalance = { coins = 1000, tokens = 10, xp = 1000 }
	local clock = H.clock(DAY0)
	local shared = { u_1 = { version = 1, data = { wallet = { coins = 5000, tokens = 0, xp = 0 } } } }
	local e, pd = eco({ clock = clock, shared = shared, config = cfg })
	local r = e:grant("u_1", "race", { coins = 100 })
	H.ok(r.ok and r.truncated and r.granted.coins == 0, "0 versé")
	H.eq(pd:get("u_1", "wallet").coins, 5000, "pas de réduction")
end)

H.test("plafond journalier et MaxBalance combinés : le plus restrictif s'applique", function()
	local cfg = table.clone(EconomyConfig)
	cfg.MaxBalance = { coins = 11000, tokens = 1000, xp = 100000 }
	local e = eco({ config = cfg })
	for _ = 1, 7 do
		e:grant("u_1", "mission_weekly", { coins = 1500 }) -- 10500 (reste jour 1500, reste solde 500)
	end
	H.eq(e:grant("u_1", "mission_weekly", { coins = 1500 }).granted.coins, 500, "MaxBalance plus restrictif")
end)

H.test("plafond par versement multi-monnaie : une monnaie au-delà -> rien versé", function()
	local e, pd = eco()
	local capTok = REASONS.race.maxPerGrant.tokens
	H.ok(capTok ~= nil, "race verse des jetons")
	local r = e:grant("u_1", "race", { coins = 10, tokens = capTok + 1 })
	H.eq(r.err, E.OVER_GRANT_CAP, "refus")
	H.eq(pd:get("u_1", "wallet").coins, 0, "pièces non versées")
	H.eq(#pd:get("u_1", "economy").journal, 0, "rien journalisé")
end)

H.test("changement de jour UTC à la seconde près", function()
	local clock = H.clock(86400 * 20001 - 1)
	local e = eco({ clock = clock })
	for _ = 1, math.ceil(EconomyConfig.DailyCaps.coins / 1500) do
		e:grant("u_1", "mission_weekly", { coins = 1500 })
	end
	H.eq(e:grant("u_1", "race", { coins = 100 }).granted.coins, 0, "23:59:59 plafonné")
	clock.advance(1)
	H.eq(e:grant("u_1", "race", { coins = 100 }).granted.coins, 100, "00:00:00 remis à zéro")
end)

-- ===================== EconomyCore : idempotence =====================

H.test("txId : doublon avec montants différents ignoré ; vide refusé ; 64 caractères accepté", function()
	local e, pd = eco()
	H.ok(e:grant("u_1", "race", { coins = 100 }, { txId = "r1" }).ok, "1er")
	local d = e:grant("u_1", "race", { coins = 180 }, { txId = "r1" })
	H.ok(d.duplicate, "doublon")
	H.eq(pd:get("u_1", "wallet").coins, 100, "pas de 2e versement")
	H.eq(e:grant("u_1", "race", { coins = 1 }, { txId = "" }).err, E.INVALID_AMOUNT, "vide")
	H.ok(e:grant("u_1", "race", { coins = 1 }, { txId = string.rep("y", 64) }).ok, "64 car.")
end)

H.test("txId : fenêtre RecentTxKept (64) ; au-delà, le plus ancien serait reversé (limite documentée)", function()
	local e, pd = eco()
	for i = 1, EconomyConfig.RecentTxKept + 1 do
		H.ok(e:grant("u_1", "descent_small", { coins = 1 }, { txId = "tx" .. i }).ok, "tx" .. i)
	end
	H.eq(#pd:get("u_1", "economy").recentTx, EconomyConfig.RecentTxKept, "borné")
	H.ok(e:grant("u_1", "descent_small", { coins = 1 }, { txId = "tx2" }).duplicate, "récent dédoublonné")
	H.ok(not e:grant("u_1", "descent_small", { coins = 1 }, { txId = "tx1" }).duplicate, "tx1 sorti de la fenêtre")
end)

H.test("versement pendant une sauvegarde en vol : doublon bloqué, versement persisté à la passe suivante", function()
	local e, pd, _, shared, store = eco()
	store.yieldInUpdate = true
	local co = coroutine.create(function()
		return pd:save("u_1")
	end)
	coroutine.resume(co)
	H.ok(e:grant("u_1", "race", { coins = 120 }, { txId = "race:9:1" }).ok, "versement")
	H.ok(e:grant("u_1", "race", { coins = 120 }, { txId = "race:9:1" }).duplicate, "doublon")
	H.eq(drive(co), S.OK, "1re écriture")
	H.eq(shared.u_1.data.wallet.coins, 0, "instantané antérieur")
	store.yieldInUpdate = false
	H.eq(pd:save("u_1", { release = true }), S.OK, "libération")
	H.eq(shared.u_1.data.wallet.coins, 120, "persisté")
	H.eq(shared.u_1.data.economy.recentTx[1], "race:9:1", "txId persisté")
end)

H.test("serveur zombie : après perte du verrou, versement et dépense refusés, base intacte", function()
	local clock = H.clock(DAY0)
	local shared = {}
	local e, pd = eco({ clock = clock, shared = shared })
	H.ok(e:grant("u_1", "race", { coins = 150 }).ok, "avant")
	H.eq(pd:save("u_1"), S.OK, "sauvé")
	clock.advance(500)
	server(shared, clock, "B"):load("u_1", 1)
	H.eq(pd:save("u_1"), S.LOST, "perte détectée")
	H.eq(e:grant("u_1", "race", { coins = 100 }).err, E.NOT_LOADED, "versement")
	H.eq(select(2, e:spend("u_1", "shop_item", { coins = 10 })), E.NOT_LOADED, "dépense")
	H.eq(shared.u_1.data.wallet.coins, 150, "base intacte")
end)

H.test("versement pendant la libération : refusé, solde inchangé", function()
	local e, pd, _, shared, store = eco()
	store.yieldInUpdate = true
	local co = coroutine.create(function()
		return pd:save("u_1", { release = true })
	end)
	coroutine.resume(co)
	local r = e:grant("u_1", "race", { coins = 100 })
	H.ok(not r.ok, "refusé (err = " .. tostring(r.err) .. ")")
	H.eq(drive(co), S.OK, "libéré")
	H.eq(shared.u_1.data.wallet.coins, 0, "rien de tardif")
	H.eq(shared.u_1.data.economy.daily.coins, 0, "compteur du jour non pollué")
end)

H.test("dépenses successives : jamais de solde négatif", function()
	local e, pd = eco()
	e:grant("u_1", "race", { coins = 150 })
	local okCount = 0
	for _ = 1, 5 do
		if e:spend("u_1", "shop_item", { coins = 40 }) then
			okCount += 1
		end
	end
	H.eq(okCount, 3, "3 dépenses acceptées")
	H.eq(pd:get("u_1", "wallet").coins, 30, "reste")
end)

H.finish("qa_extra")
