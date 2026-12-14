-- Tests PlayerDataCore : chargement, réessais, verrou de session, déconnexion brutale, doubles écritures,
-- migration, version future, sections protégées, taille, sauvegarde auto, fermeture.
local H = require("./lib/harness")
local Core = require("../src/ServerScriptService/PlayerData/PlayerDataCore")
local Schema = require("../src/ServerScriptService/PlayerData/Schema")
local Mock = require("../src/ServerScriptService/PlayerData/MockDataStore")
local EconomyConfig = require("../src/ReplicatedStorage/Config/Economy")

local S = Core.Status

local function server(shared, clock, jobId, extra)
	local store = Mock.new(shared)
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

H.test("nouveau profil : valeurs par défaut, verrou posé, compteur de sessions", function()
	local clock = H.clock()
	local shared = {}
	local a = server(shared, clock, "A")
	local st, p = a:load("u_1", 1)
	H.eq(st, S.OK, "statut")
	H.eq(p.data.wallet.coins, EconomyConfig.StartingBalances.coins, "solde de départ")
	H.eq(p.data.meta.sessions, 1, "sessions")
	H.eq(shared.u_1.lock.job, "A", "verrou A")
	H.eq(shared.u_1.version, Schema.VERSION, "version")
end)

H.test("aller-retour : données relues par un autre serveur après libération", function()
	local clock = H.clock()
	local shared = {}
	local a = server(shared, clock, "A")
	a:load("u_1", 1)
	H.ok(a:update("u_1", "stats", function(s)
		s.runs = 3
	end))
	H.eq(a:save("u_1", { release = true }), S.OK, "libération")
	H.eq(shared.u_1.lock, nil, "verrou retiré")
	H.ok(not a:isLoaded("u_1"), "déchargé")
	local b = server(shared, clock, "B")
	local st, p = b:load("u_1", 1)
	H.eq(st, S.OK, "B charge sans attendre")
	H.eq(p.data.stats.runs, 3, "donnée relue")
	H.eq(p.data.meta.sessions, 2, "2e session")
	H.eq(#clock.waits, 0, "aucune attente")
end)

H.test("réessais au chargement : 2 pannes puis succès, attentes 1 puis 2 s", function()
	local clock = H.clock()
	local a, store = server({}, clock, "A")
	store:failNext(2)
	local st = a:load("u_1", 1)
	H.eq(st, S.OK, "statut")
	H.eq(store.calls, 3, "3 appels")
	H.eq(clock.waits[1], 1, "attente 1")
	H.eq(clock.waits[2], 2, "attente 2")
end)

H.test("réessais épuisés au chargement : statut error, aucun profil", function()
	local clock = H.clock()
	local a, store = server({}, clock, "A")
	store:failNext(99)
	local st = a:load("u_1", 1)
	H.eq(st, S.ERROR, "statut")
	H.eq(store.calls, 5, "5 tentatives")
	H.ok(not a:isLoaded("u_1"), "pas chargé")
end)

H.test("réessais à la sauvegarde : panne transitoire puis donnée écrite", function()
	local clock = H.clock()
	local shared = {}
	local a, store = server(shared, clock, "A")
	a:load("u_1", 1)
	a:update("stats", "stats", function() end) -- clé inconnue : sans effet
	a:update("u_1", "stats", function(s)
		s.falls = 7
	end)
	store:failNext(3)
	H.eq(a:save("u_1"), S.OK, "statut")
	H.eq(shared.u_1.data.stats.falls, 7, "écrit")
	H.ok(not a.profiles.u_1.dirty, "propre")
end)

H.test("sauvegarde en échec total : statut error, profil conservé et toujours modifiable", function()
	local clock = H.clock()
	local a, store = server({}, clock, "A")
	a:load("u_1", 1)
	store:failNext(99)
	H.eq(a:save("u_1"), S.ERROR, "statut")
	H.ok(a:isLoaded("u_1"), "toujours chargé")
	store:failNext(0)
	H.eq(a:save("u_1"), S.OK, "réessai ultérieur")
end)

H.test("verrou : un 2e serveur attend puis abandonne (locked) tant que le 1er est actif", function()
	local clock = H.clock()
	local shared = {}
	local a = server(shared, clock, "A")
	local b = server(shared, clock, "B")
	a:load("u_1", 1)
	local st, holder = b:load("u_1", 1)
	H.eq(st, S.LOCKED, "statut")
	H.eq(holder, "A", "détenteur")
	H.ok(clock.t - 1000000 >= 30, "a attendu lockWait")
	H.eq(shared.u_1.lock.job, "A", "verrou intact")
end)

H.test(
	"déconnexion brutale : verrou périmé repris, données de la dernière sauvegarde auto, zombie refusé",
	function()
		local clock = H.clock()
		local shared = {}
		local a = server(shared, clock, "A")
		a:load("u_1", 1)
		a:update("u_1", "stats", function(s)
			s.runs = 1
		end)
		clock.advance(60)
		H.eq(a:autosaveTick(), 1, "sauvegarde auto")
		a:update("u_1", "stats", function(s)
			s.runs = 2 -- jamais sauvegardé : le serveur A « plante »
		end)
		local b = server(shared, clock, "B")
		clock.advance(10)
		H.eq((b:load("u_1", 1)), S.LOCKED, "verrou encore frais")
		clock.advance(200) -- > lockTtl depuis la dernière sauvegarde de A
		local st, p = b:load("u_1", 1)
		H.eq(st, S.OK, "reprise après péremption")
		H.eq(p.data.stats.runs, 1, "dernière sauvegarde auto")
		-- A revient (serveur zombie) et tente d'écrire : refusé, B intact.
		H.eq(a:save("u_1"), S.LOST, "écriture zombie refusée")
		H.eq(shared.u_1.lock.job, "B", "verrou de B")
		H.eq(shared.u_1.data.stats.runs, 1, "pas d'écrasement")
		H.ok(not a:isLoaded("u_1"), "A a déchargé le profil")
	end
)

H.test("événement lost émis quand le verrou est repris", function()
	local clock = H.clock()
	local shared = {}
	local a = server(shared, clock, "A")
	local lostKey
	a:on("lost", function(key)
		lostKey = key
	end)
	a:load("u_1", 1)
	clock.advance(500)
	server(shared, clock, "B"):load("u_1", 1)
	a:save("u_1")
	H.eq(lostKey, "u_1", "lost")
end)

H.test("doubles écritures entrelacées : la 2e est fusionnée, la donnée finale est complète", function()
	local clock = H.clock()
	local shared = {}
	local a, store = server(shared, clock, "A")
	a:load("u_1", 1)
	store.yieldInUpdate = true
	a:update("u_1", "stats", function(s)
		s.v = 1
	end)
	local co = coroutine.create(function()
		return a:save("u_1")
	end)
	local _, tag = coroutine.resume(co)
	H.eq(tag, "in_update", "1re écriture suspendue dans UpdateAsync")
	a:update("u_1", "stats", function(s)
		s.v = 2
	end)
	H.eq(a:save("u_1"), S.COALESCED, "2e demande fusionnée")
	local writesBefore = store.writes
	local okResume, res = coroutine.resume(co) -- termine la 1re passe, enchaîne la 2e (qui se suspend)
	H.ok(okResume, "reprise")
	H.eq(res, "in_update", "2e passe lancée")
	local _, final = coroutine.resume(co)
	H.eq(final, S.OK, "statut final")
	H.eq(store.writes, writesBefore + 2, "deux écritures séquentielles, aucune perdue")
	H.eq(shared.u_1.data.stats.v, 2, "valeur finale")
	H.ok(not a.profiles.u_1.saving, "plus en écriture")
end)

H.test("réentrance pendant une écriture : fusion sans boucle infinie", function()
	local clock = H.clock()
	local shared = {}
	local a, store = server(shared, clock, "A")
	a:load("u_1", 1)
	local inner
	local fired = false
	store.onUpdate = function()
		if not fired then
			fired = true
			inner = a:save("u_1")
		end
	end
	H.eq(a:save("u_1"), S.OK, "externe")
	H.eq(inner, S.COALESCED, "interne fusionnée")
end)

H.test(
	"libération demandée pendant une sauvegarde auto : profil libéré à la fin, modifications refusées",
	function()
		local clock = H.clock()
		local shared = {}
		local a, store = server(shared, clock, "A")
		a:load("u_1", 1)
		store.yieldInUpdate = true
		local co = coroutine.create(function()
			return a:save("u_1")
		end)
		coroutine.resume(co)
		H.eq(a:save("u_1", { release = true }), S.COALESCED, "libération fusionnée")
		local ok = a:update("u_1", "stats", function(s)
			s.late = true
		end)
		H.ok(not ok, "modification refusée pendant la libération")
		coroutine.resume(co)
		local _, final = coroutine.resume(co)
		H.eq(final, S.OK, "statut")
		H.eq(shared.u_1.lock, nil, "verrou libéré")
		H.ok(not a:isLoaded("u_1"), "déchargé")
		H.eq(shared.u_1.data.stats.late, nil, "rien de tardif")
	end
)

H.test("migration : données v1 -> v3 avec schéma de test", function()
	local clock = H.clock()
	local TestSchema = {
		VERSION = 3,
		default = function()
			return { coins = 0, gear = {}, meta = { createdAt = 0, lastJoinAt = 0, sessions = 0 } }
		end,
		migrations = {
			[1] = function(d)
				d.coins = d.money
				d.money = nil
				return d
			end,
			[2] = function(d)
				d.gear = { "ski_starter" }
				return d
			end,
		},
		reconcile = function(d)
			d.meta = d.meta or { createdAt = 0, lastJoinAt = 0, sessions = 0 }
			return d
		end,
	}
	local shared = { u_1 = { version = 1, data = { money = 42 } } }
	local a =
		Core.new({ store = Mock.new(shared), jobId = "A", schema = TestSchema, now = clock.now, wait = clock.wait })
	local st, p = a:load("u_1", 1)
	H.eq(st, S.OK, "statut")
	H.eq(p.data.coins, 42, "renommage")
	H.eq(p.data.money, nil, "ancien champ retiré")
	H.eq(p.data.gear[1], "ski_starter", "ajout v3")
	H.eq(shared.u_1.version, 3, "réécrit en v3")
end)

H.test("reconcile : champ ajouté au schéma complété sans écraser l'existant", function()
	local clock = H.clock()
	local shared = { u_1 = { version = Schema.VERSION, data = { wallet = { coins = 5 } } } }
	local a = server(shared, clock, "A")
	local _, p = a:load("u_1", 1)
	H.eq(p.data.wallet.coins, 5, "conservé")
	H.eq(p.data.wallet.tokens, 0, "complété")
	H.ok(type(p.data.economy.daily) == "table", "section complétée")
end)

H.test("version future : refus de charger, enregistrement intact", function()
	local clock = H.clock()
	local shared = { u_1 = { version = 99, data = { x = 1 } } }
	local a = server(shared, clock, "A")
	H.eq((a:load("u_1", 1)), S.FUTURE, "statut")
	H.eq(shared.u_1.version, 99, "intact")
	H.eq(shared.u_1.lock, nil, "pas de verrou")
end)

H.test("sections protégées : wallet/economy via capacité unique seulement", function()
	local clock = H.clock()
	local a = server({}, clock, "A")
	a:load("u_1", 1)
	local ok, err = a:update("u_1", "wallet", function(w)
		w.coins = 999
	end)
	H.ok(not ok and string.find(err, "protégée"), "update wallet refusé")
	local cap = a:claimWalletCapability()
	H.ok(not pcall(function()
		a:claimWalletCapability()
	end), "2e remise refusée")
	H.ok(not a:updateProtected({}, "u_1", "wallet", function() end), "fausse capacité refusée")
	H.ok(not a:updateProtected(cap, "u_1", "stats", function() end), "capacité limitée aux sections protégées")
	H.ok(
		a:updateProtected(cap, "u_1", "wallet", function(w)
			w.coins += 10
		end),
		"capacité valide"
	)
	H.eq(a:get("u_1", "wallet").coins, 10, "écrit")
end)

H.test("get renvoie une copie", function()
	local clock = H.clock()
	local a = server({}, clock, "A")
	a:load("u_1", 1)
	local w = a:get("u_1", "wallet")
	w.coins = 1e9
	H.eq(a:get("u_1", "wallet").coins, 0, "non modifié")
end)

H.test("taille : sauvegarde refusée au-delà de maxBytes, profil conservé", function()
	local clock = H.clock()
	local shared = {}
	local a = server(shared, clock, "A", {
		sizeOf = function()
			return 5000000
		end,
	})
	a:load("u_1", 1)
	H.eq(a:save("u_1"), S.TOO_LARGE, "refus")
	H.ok(a:isLoaded("u_1"), "conservé")
end)

H.test("mutateur en erreur : rien n'est marqué modifié", function()
	local clock = H.clock()
	local a = server({}, clock, "A")
	a:load("u_1", 1)
	local ok = a:update("u_1", "stats", function()
		error("boum")
	end)
	H.ok(not ok, "erreur remontée")
	H.ok(not a.profiles.u_1.dirty, "pas sale")
end)

H.test("sauvegarde auto : seulement les profils échus, verrou rafraîchi", function()
	local clock = H.clock()
	local shared = {}
	local a = server(shared, clock, "A")
	a:load("u_1", 1)
	clock.advance(30)
	a:load("u_2", 2)
	clock.advance(31)
	H.eq(a:autosaveTick(), 1, "u_1 seul échu")
	H.eq(shared.u_1.lock.at, clock.t, "verrou u_1 rafraîchi")
	H.ok(shared.u_2.lock.at < clock.t, "u_2 non réécrit")
end)

H.test("fermeture : releaseAll libère tous les verrous", function()
	local clock = H.clock()
	local shared = {}
	local a = server(shared, clock, "A")
	for i = 1, 5 do
		a:load("u_" .. i, i)
	end
	local res = a:releaseAll()
	for i = 1, 5 do
		H.eq(res["u_" .. i], S.OK, "statut " .. i)
		H.eq(shared["u_" .. i].lock, nil, "verrou " .. i)
	end
	H.eq(next(a.profiles), nil, "plus aucun profil")
end)

H.test("verrou orphelin du même serveur (libération ratée) : repris sans attendre", function()
	local clock = H.clock()
	local shared = {}
	local a = server(shared, clock, "A")
	a:load("u_1", 1)
	a.profiles.u_1 = nil -- simulation : profil abandonné localement, verrou encore en base
	local st = a:load("u_1", 1)
	H.eq(st, S.OK, "repris")
	H.eq(#clock.waits, 0, "sans attente")
end)

H.test("profil non chargé : save/update/get renvoient un refus propre", function()
	local clock = H.clock()
	local a = server({}, clock, "A")
	H.eq(a:save("u_9"), S.NOT_LOADED, "save")
	H.ok(not a:update("u_9", "stats", function() end), "update")
	H.eq(a:get("u_9"), nil, "get")
end)

H.test("deux chargements simultanés du même joueur : une seule session, même profil", function()
	local clock = H.clock()
	local shared = {}
	local a, store = server(shared, clock, "A")
	local loadedEvents = 0
	a:on("loaded", function()
		loadedEvents += 1
	end)
	store.yieldInUpdate = true
	local co = coroutine.create(function()
		return a:load("u_1", 1)
	end)
	coroutine.resume(co) -- 1er chargement suspendu dans UpdateAsync
	store.yieldInUpdate = false
	local co2 = coroutine.create(function()
		return a:load("u_1", 1)
	end)
	-- le 2e attend (wait factice) : on termine le 1er pendant l'attente
	local waits = 0
	a.wait = function()
		waits += 1
		if waits == 1 then
			coroutine.resume(co)
		end
	end
	local ok2, st2, p2 = coroutine.resume(co2)
	H.ok(ok2, "reprise 2")
	H.eq(st2, S.OK, "2e statut")
	H.eq(p2, a.profiles.u_1, "même profil")
	H.eq(shared.u_1.data.meta.sessions, 1, "une seule session ouverte")
	H.eq(shared.u_1.lock.session, a.profiles.u_1.session, "verrou de la session unique")
	a.wait = function() end
	if coroutine.status(co) == "suspended" then
		coroutine.resume(co)
	end
	H.eq(coroutine.status(co), "dead", "1er chargement terminé")
	H.eq(loadedEvents, 1, "un seul événement loaded")
	H.eq(shared.u_1.data.meta.sessions, 1, "toujours une seule session")
end)

H.test("libération en échec : réessayée par la sauvegarde auto jusqu'au succès", function()
	local clock = H.clock()
	local shared = {}
	local a, store = server(shared, clock, "A")
	a:load("u_1", 1)
	a:update("u_1", "stats", function(s)
		s.runs = 9
	end)
	store:failNext(99)
	H.eq(a:save("u_1", { release = true }), S.ERROR, "1re libération en échec")
	H.ok(a.profiles.u_1 and a.profiles.u_1.releasing, "en attente de libération")
	H.eq(a:autosaveTick(), 1, "toujours retenu par l'auto-save (store encore en panne)")
	store:failNext(0)
	H.eq(a:autosaveTick(), 1, "réessai")
	H.eq(a.profiles.u_1, nil, "libéré")
	H.eq(shared.u_1.lock, nil, "verrou rendu")
	H.eq(shared.u_1.data.stats.runs, 9, "données écrites")
end)

H.test("retour rapide pendant une libération en cours : vrai rechargement après déchargement", function()
	local clock = H.clock()
	local shared = {}
	local a, store = server(shared, clock, "A")
	local _, old = a:load("u_1", 1)
	store:failNext(99)
	a:save("u_1", { release = true })
	store:failNext(0)
	local polls = 0
	a.wait = function()
		polls += 1
		if polls == 1 then
			a:autosaveTick() -- la libération aboutit pendant l'attente du nouveau chargement
		end
	end
	local st, p = a:load("u_1", 1)
	H.eq(st, S.OK, "statut")
	H.ok(p ~= old, "nouveau profil")
	H.ok(a:isLoaded("u_1"), "utilisable")
	H.eq(shared.u_1.data.meta.sessions, 2, "2e session")
end)

H.test("fermeture : nouveaux chargements refusés, busy() suit chargements et profils", function()
	local clock = H.clock()
	local a = server({}, clock, "A")
	a:load("u_1", 1)
	H.ok(a:busy(), "profil chargé")
	a:releaseAll()
	H.ok(not a:busy(), "plus rien")
	H.eq((a:load("u_2", 2)), S.ERROR, "chargement refusé en fermeture")
end)

H.finish("playerdata")
