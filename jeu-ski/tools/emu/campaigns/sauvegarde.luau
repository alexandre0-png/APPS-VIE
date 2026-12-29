--!nocheck
-- Campagne « sauvegarde » : le profil du joueur face à un DataStore fidèle (tools/emu/lib/platform.luau) : budgets, files,
-- latence, pannes, taille, stockage PARTAGÉ entre deux serveurs.
-- Ce qu'elle prouve : création, sauvegarde périodique, au départ et à la fermeture, retour à l'identique, migration d'un ancien
-- profil, profil d'une version future jamais écrasé, échec de chargement (profil non chargé jamais écrasé), échec de sauvegarde
-- puis reprise, budget épuisé, latence forte, verrou de session entre deux serveurs (serveur lent, serveur planté), classements.
-- 2 joueurs sur le serveur principal (Alice, Bruno) ; les autres comptes ne font que passer (chargement refusé, migration).
local Kit = require("../kit")
local B = require("../lib/boutique")
local E = Kit.E

local Items = require("../../../src/ReplicatedStorage/Config/Items")
local Prices = require("../../../src/ReplicatedStorage/Config/Prices")
local ItemPricing = require("../../../src/ReplicatedStorage/Shared/ItemPricing")

local PLATFORM = E.newPlatform()
local JOB_A = "11111111-0000-4000-8000-000000000001"
local JOB_B = "22222222-0000-4000-8000-000000000002"

local function priceOf(id: string): number
	return ItemPricing.priceOf(Prices, Items.byId(id))
end

-- Sections du profil qui ne doivent JAMAIS différer entre le départ et le retour.
local STABLE = { "wallet", "inventory", "equipped", "settings", "receipts" }

local function sameSections(x, y): string
	for _, name in STABLE do
		local d = B.same(x[name], y[name], name)
		if d ~= "" then
			return d
		end
	end
	return ""
end

return {
	id = "sauvegarde",
	title = "Sauvegarde du profil : création, périodique, départ, retour, migration, pannes, budget, latence, verrou entre 2 serveurs",
	boot = B.boot({ platform = PLATFORM, jobId = JOB_A }),
	run = function(ctx)
		local ds = B.store(ctx)
		-- Alice revient avec un profil existant (pièces gagnées en jeu) ; Bruno est nouveau.
		B.seed(ctx, 1001, { wallet = { coins = 20000 } })
		local a = ctx:join(1001, "Alice")
		local b = ctx:join(1002, "Bruno")
		B.ready(ctx)
		local PlayerData = ctx:smod("ServerScriptService", "PlayerData")
		ctx:step("démarrage : profils chargés", B.waitLoaded(ctx, a, 30) and B.waitLoaded(ctx, b, 30))
		ctx:step("démarrage : le jeu écrit dans le vrai DataStore (pas le repli en mémoire de Studio)", PlayerData.isUsingMock() == false)

		ctx:section("creation", "Création : nouveau joueur, profil par défaut écrit avec le verrou de CE serveur", function()
			local rec = B.stored(ctx, 1002)
			ctx:step("enregistrement créé dans SkiPlayerData/v1 sous u_1002", rec ~= nil and rec.version == 1 and type(rec.data) == "table")
			if not rec then
				return
			end
			ctx:step(
				"verrou de session : JobId de ce serveur",
				type(rec.lock) == "table" and rec.lock.job == JOB_A and string.find(rec.lock.session, JOB_A, 1, true) == 1,
				rec.lock and rec.lock.session
			)
			ctx:step(
				"soldes de départ (0 pièce), 1re session comptée",
				rec.data.wallet.coins == 0 and rec.data.meta.sessions == 1 and rec.data.meta.createdAt > 0,
				("sessions=%s"):format(tostring(rec.data.meta.sessions))
			)
			local inv = B.profile(ctx, b, "inventory")
			ctx:step("objets de départ accordés en mémoire", inv.ski_starter == true and inv.helmet_starter == true and inv.jacket_starter == true)
			local recA = B.stored(ctx, 1001)
			ctx:step(
				"profil existant d'Alice : pièces conservées, sections manquantes complétées",
				recA.data.wallet.coins == 20000 and type(recA.data.inventory) == "table" and type(recA.data.progression) == "table" and recA.data.meta.sessions == 1
			)
			local okP, snap = B.invoke(ctx, b, "RequestProfile")
			ctx:step(
				"RequestProfile : le client reçoit la vue publique, sans reçus ni journal",
				okP and type(snap) == "table" and snap.wallet ~= nil and snap.receipts == nil and snap.economy == nil and snap.meta == nil
			)
		end)

		ctx:section("periodique", "Sauvegarde périodique : un achat est écrit sans que le joueur parte ; le verrou est rafraîchi", function()
			local lock0 = B.stored(ctx, 1001).lock.at
			local okB, rB = B.invoke(ctx, a, "ShopBuyItem", "ski_allmountain")
			ctx:step("Alice achète un objet en pièces", okB and rB.ok == true, okB and tostring(rB.err))
			ctx:fire(b, "SetLanguage", "en")
			ctx:run(0.5)
			ctx:step("juste après : le DataStore n'a pas encore l'achat (écriture différée)", B.stored(ctx, 1001).data.inventory.ski_allmountain == nil)
			local saved = B.waitUntil(ctx, function()
				local r = B.stored(ctx, 1001)
				return r.data.inventory.ski_allmountain == true
			end, 80)
			local recA = B.stored(ctx, 1001)
			ctx:step(
				"moins de 80 s plus tard : achat et débit dans le DataStore",
				saved and recA.data.wallet.coins == 20000 - priceOf("ski_allmountain"),
				("pièces=%s"):format(tostring(recA.data.wallet.coins))
			)
			ctx:step("verrou conservé et rafraîchi (battement)", recA.lock ~= nil and recA.lock.job == JOB_A and recA.lock.at > lock0, ("%d s"):format(recA.lock.at - lock0))
			local savedB = B.waitUntil(ctx, function()
				return B.stored(ctx, 1002).data.settings.language == "en"
			end, 80)
			ctx:step("réglage de langue de Bruno écrit", savedB)
			local stats = ds:stats()
			ctx:step(
				"aucune requête rejetée ni mise en file en régime normal",
				(stats.queued or 0) == 0 and (stats.dropped or 0) == 0 and (stats.throttled or 0) == 0,
				("%d appel(s)"):format(stats.calls or 0)
			)
		end)

		ctx:section("depart", "Départ puis retour : sauvegarde immédiate, verrou libéré, profil identique", function()
			local okE, rE = B.invoke(ctx, a, "EquipItem", "ski_allmountain")
			ctx:step("Alice équipe l'objet", okE and rE.ok == true)
			ctx:run(0.5)
			local before = B.profile(ctx, a)
			ctx:leave(a)
			B.wait(ctx, 5)
			local rec = B.stored(ctx, 1001)
			ctx:step("départ : verrou libéré en moins de 5 s", rec.lock == nil)
			ctx:step("départ : le DataStore contient l'état exact du joueur", sameSections(before, rec.data) == "", sameSections(before, rec.data))
			local okBack
			a, okBack = B.join(ctx, 1001, "Alice")
			ctx:step("retour : profil chargé", okBack)
			local after = B.profile(ctx, a)
			ctx:step("retour : portefeuille, inventaire, équipement, réglages, reçus identiques", sameSections(before, after) == "", sameSections(before, after))
			ctx:step("retour : 2e session comptée, verrou repris", after.meta.sessions == before.meta.sessions + 1 and B.stored(ctx, 1001).lock ~= nil, after.meta.sessions)
			if not B.LIGHT then
				ctx:waitFor(function()
					return ctx:pos(a) ~= nil and ctx:grounded(a)
				end, 60)
			end
		end)

		ctx:section("migration", "Ancien profil (avant progression, saison, succès) et profil d'une version future", function()
			-- Profil d'avant les lots progression / saison / succès / événements : version absente, sections manquantes.
			ds:put(B.STORE, B.SCOPE, "u_1003", {
				data = {
					wallet = { coins = 1234, xp = 500 },
					inventory = { ski_carve = true },
					progression = { af = { recent = {}, seenA = {}, seenC = {} }, season = { id = "S0", points = 120, premium = false }, tutorial = { status = "done", index = 5 } },
				},
			})
			local e0 = #ctx.w.errors
			local c, okC = B.join(ctx, 1003, "Chloe")
			ctx:step("ancien profil : chargé sans erreur ni exclusion", okC and B.kicked(ctx, c) == nil and #ctx.w.errors == e0, table.concat(B.errorsOf(ctx, e0), " | "))
			if okC then
				local p = B.profile(ctx, c)
				ctx:step(
					"pièces, XP et objet de l'ancien profil conservés",
					p.wallet.coins == 1234 and p.wallet.xp == 500 and p.inventory.ski_carve == true,
					("pièces=%s xp=%s"):format(tostring(p.wallet.coins), tostring(p.wallet.xp))
				)
				ctx:step(
					"sections manquantes créées (équipement, réglages, reçus, méta)",
					type(p.equipped) == "table" and type(p.settings) == "table" and type(p.receipts) == "table" and p.meta.sessions == 1
				)
				ctx:step("objets de départ ajoutés à l'ancien inventaire", p.inventory.ski_starter == true and p.inventory.jacket_starter == true)
				local okS, prev = B.invoke(ctx, c, "SeasonPreview")
				ctx:step(
					"saison ancienne (S0) remplacée par la saison courante, sans premium offert",
					okS and type(prev) == "table" and prev.premium == false,
					okS and tostring(prev and prev.seasonId)
				)
				local okM, missions = B.invoke(ctx, c, "RequestMissions")
				ctx:step("missions disponibles pour l'ancien profil", okM and type(missions) == "table")
				ctx:leave(c)
				B.wait(ctx, 5)
				local rec = B.stored(ctx, 1003)
				ctx:step("réécrit en version 1, verrou libéré", rec.version == 1 and rec.lock == nil and rec.data.wallet.coins == 1234)
			end
			-- Profil écrit par une version PLUS RÉCENTE du jeu : refus de chargement, jamais écrasé.
			ds:put(B.STORE, B.SCOPE, "u_1004", { version = 99, data = { wallet = { coins = 777 }, futur = { champ = true } } })
			ctx:expectWarning("chargement 1004")
			local t0 = ctx.w.now
			local d = ctx:join(1004, "Dana")
			B.wait(ctx, 8)
			local kick = B.kicked(ctx, d, t0)
			ctx:step("version future : joueur exclu avec un message", kick ~= nil and type(kick.msg) == "string" and #kick.msg > 0, kick and kick.msg)
			local rec = B.stored(ctx, 1004)
			ctx:step(
				"version future : enregistrement intact (version 99, 777 pièces, champ inconnu, pas de verrou)",
				rec.version == 99 and rec.data.wallet.coins == 777 and rec.data.futur.champ == true and rec.lock == nil
			)
			ctx:step("version future : aucun profil en mémoire pour ce joueur", PlayerData.isLoaded(d.sp) == false)
		end)

		ctx:section("chargement", "Échec de chargement (DataStore en panne) : joueur exclu, profil jamais écrasé, puis retour normal", function()
			ds:put(B.STORE, B.SCOPE, "u_1005", { version = 1, data = { wallet = { coins = 4321 }, inventory = { ski_powder = true } }, savedAt = 1 })
			ds:outage(nil)
			ctx:expectWarning("load u_1005")
			ctx:expectWarning("chargement 1005")
			ctx:expectWarning("tentative") -- battements et sauvegardes des autres joueurs pendant la panne
			ctx:expectWarning("heartbeat")
			local t0 = ctx.w.now
			local e = ctx:join(1005, "Emma")
			B.wait(ctx, 25)
			local kick = B.kicked(ctx, e, t0)
			ctx:step("panne au chargement : joueur exclu (pas de partie sans profil)", kick ~= nil, kick and kick.msg)
			ctx:step("aucun profil par défaut en mémoire", PlayerData.isLoaded(e.sp) == false)
			local rec = B.stored(ctx, 1005)
			ctx:step("enregistrement intact pendant la panne", rec.data.wallet.coins == 4321 and rec.data.inventory.ski_powder == true and rec.lock == nil and rec.savedAt == 1)
			ds:restore()
			B.wait(ctx, 20)
			rec = B.stored(ctx, 1005)
			ctx:step("après la panne : toujours intact (aucune écriture tardive d'un profil vide)", rec.data.wallet.coins == 4321 and rec.lock == nil and rec.savedAt == 1)
			local e2, okE = B.join(ctx, 1005, "Emma")
			ctx:step(
				"retour après la panne : profil chargé avec ses 4 321 pièces et son objet",
				okE and B.profile(ctx, e2, "wallet").coins == 4321 and B.profile(ctx, e2, "inventory").ski_powder == true
			)
			ctx:leave(e2)
			B.wait(ctx, 5)
			-- Réponse perdue : l'écriture de chargement est appliquée mais le serveur reçoit une erreur, puis réessaie.
			ds:put(B.STORE, B.SCOPE, "u_1006", { version = 1, data = { wallet = { coins = 50 } } })
			ds:failNext(1, { lost = true, methods = { "UpdateAsync" } })
			ctx:expectWarning("load u_1006")
			local f, okF = B.join(ctx, 1006, "Farid")
			ctx:step("réponse perdue au chargement : chargé au 2e essai, session comptée UNE fois", okF and B.profile(ctx, f, "meta").sessions == 1, okF and B.profile(ctx, f, "meta").sessions)
			ctx:leave(f)
			B.wait(ctx, 5)
		end)

		ctx:section("reprise", "Échec de sauvegarde puis reprise : rien n'est perdu, y compris un départ PENDANT la panne", function()
			local okB, rB = B.invoke(ctx, a, "ShopBuyItem", "helmet_bastion")
			ctx:step("Alice achète un casque", okB and rB.ok == true, okB and tostring(rB.err))
			local coins = B.profile(ctx, a, "wallet").coins
			ds:outage(nil)
			ctx:expectWarning("tentative")
			ctx:expectWarning("heartbeat")
			ctx:expectWarning("libération")
			B.wait(ctx, 75) -- au moins une sauvegarde périodique tentée et échouée
			local st = ds:stats()
			ctx:step("pendant la panne : sauvegardes tentées et refusées", (st.failed or 0) > 0, ("%d échec(s)"):format(st.failed or 0))
			ctx:step(
				"pendant la panne : le DataStore n'a pas l'achat, le joueur joue toujours",
				B.stored(ctx, 1001).data.inventory.helmet_bastion == nil and PlayerData.isLoaded(a.sp) and B.kicked(ctx, a) == nil
			)
			-- Bruno part pendant la panne, avec une modification non sauvegardée.
			ctx:fire(b, "SetLanguage", "es")
			ctx:run(0.5)
			ctx:leave(b)
			B.wait(ctx, 30)
			ctx:step(
				"Bruno parti pendant la panne : son réglage n'est pas encore écrit, son verrou reste posé",
				B.stored(ctx, 1002).data.settings.language == "en" and B.stored(ctx, 1002).lock ~= nil
			)
			ds:restore()
			local okA = B.waitUntil(ctx, function()
				return B.stored(ctx, 1001).data.inventory.helmet_bastion == true
			end, 90)
			ctx:step("reprise : l'achat d'Alice est écrit sans action du joueur", okA and B.stored(ctx, 1001).data.wallet.coins == coins)
			local okBr = B.waitUntil(ctx, function()
				local r = B.stored(ctx, 1002)
				return r.data.settings.language == "es" and r.lock == nil
			end, 90)
			ctx:step("reprise : le départ de Bruno est rejoué (réglage écrit, verrou libéré)", okBr, B.stored(ctx, 1002).data.settings.language)
			local okBack
			b, okBack = B.join(ctx, 1002, "Bruno")
			ctx:step("Bruno revient : profil chargé avec son réglage", okBack and B.profile(ctx, b, "settings").language == "es")
		end)

		ctx:section("budget", "Budget DataStore épuisé puis latence forte : écritures retardées, jamais perdues", function()
			ctx:fire(b, "SetLanguage", "de")
			ctx:run(0.5)
			ds:setBudget("StandardWrite", 0, true) -- plus aucune écriture possible, budget gelé
			ctx:expectWarning("DataStore request was added to queue")
			ctx:expectWarning("tentative")
			ctx:expectWarning("heartbeat")
			local budget = ds:budget("StandardWrite")
			ctx:step("GetRequestBudgetForRequestType(StandardWrite) = 0", budget == 0, budget)
			B.wait(ctx, 70)
			local stats = ds:stats()
			ctx:step(
				"budget épuisé : requêtes mises en file par Roblox, aucune écriture",
				B.stored(ctx, 1002).data.settings.language == "es" and ((stats.queued or 0) > 0 or ds:queued("set") > 0),
				("file=%d mises en file=%d"):format(ds:queued("set"), stats.queued or 0)
			)
			ctx:step("les joueurs restent en jeu", PlayerData.isLoaded(a.sp) and PlayerData.isLoaded(b.sp))
			ds:thaw()
			local okW = B.waitUntil(ctx, function()
				return B.stored(ctx, 1002).data.settings.language == "de"
			end, 90)
			ctx:step("budget revenu : le réglage en attente est écrit", okW)
			ctx:step("verrous toujours détenus par ce serveur (aucun profil perdu)", B.stored(ctx, 1001).lock.job == JOB_A and B.stored(ctx, 1002).lock.job == JOB_A)
			-- Latence forte : 4 s par appel.
			ds:setLatency(4)
			ctx:fire(b, "SetLanguage", "it")
			ctx:run(0.5)
			ctx:leave(b)
			ctx:run(1)
			ctx:step("latence 4 s : 1 s après le départ, l'écriture n'est pas terminée", B.stored(ctx, 1002).data.settings.language == "de")
			-- Bruno revient tout de suite sur le MÊME serveur : il doit attendre la fin de l'écriture, pas charger l'ancien état.
			b = ctx:join(1002, "Bruno")
			local okL = B.waitUntil(ctx, function()
				return PlayerData.isLoaded(b.sp)
			end, 60)
			ctx:step(
				"retour immédiat pendant l'écriture lente : profil chargé avec le DERNIER réglage",
				okL and B.profile(ctx, b, "settings").language == "it",
				okL and B.profile(ctx, b, "settings").language
			)
			ds:setLatency(0.05)
			ctx:run(3)
		end)

		ctx:section("taille", "Valeur trop grande (4 Mo) et valeur non stockable : refus de Roblox, erreurs fidèles", function()
			local okS, errS = ctx:onServer(function()
				local DSS = ctx.server.services.DataStoreService
				local store = DSS:GetDataStore("EmuProbe")
				local big = string.rep("x", 4194304)
				local ok1, e1 = pcall(store.SetAsync, store, "gros", { blob = big })
				local ok2, e2 = pcall(store.SetAsync, store, "ok", { blob = string.rep("x", 100000) })
				local ok3, e3 = pcall(store.SetAsync, store, "cle", { [1] = "a", texte = "mixte" })
				local ok4, e4 = pcall(store.SetAsync, store, string.rep("k", 51), 1)
				return { ok1, tostring(e1), ok2, tostring(e2), ok3, tostring(e3), ok4, tostring(e4) }
			end, 30)
			local r = okS and errS or {}
			ctx:step("essais d'écriture exécutés côté serveur", okS, tostring(errS))
			ctx:step("valeur de plus de 4 Mo refusée", okS and r[1] == false and string.find(r[2], "4MB", 1, true) ~= nil, r[2])
			ctx:step("valeur de 100 ko acceptée", okS and r[3] == true, r[4])
			ctx:step("clé de plus de 50 caractères refusée", okS and r[7] == false, r[8])
			ctx:step("le profil d'Alice pèse loin de la limite", #(require("@lune/serde").encode("json", B.stored(ctx, 1001))) < 400000, #(require("@lune/serde").encode("json", B.stored(ctx, 1001))))
		end)

		local ctx2 = nil
		ctx:section("verrou", "Deux serveurs : Alice change de serveur pendant que le 1er sauvegarde encore (verrou de session)", function()
			ctx2 = B.secondServer(ctx, { jobId = JOB_B })
			B.both(ctx, ctx2, 6)
			local e2 = #ctx2.w.errors
			local ds2 = B.store(ctx2)
			local PD2 = ctx2:smod("ServerScriptService", "PlayerData")
			ctx:step("2e serveur démarré sur le même stockage, JobId distinct", ds2:raw(B.STORE, B.SCOPE, "u_1001") ~= nil and ds2:raw(B.STORE, B.SCOPE, "u_1001").lock.job == JOB_A)
			-- Alice fait un dernier achat sur le serveur 1 puis change de serveur ; le serveur 1 est lent (6 s par appel).
			local okB, rB = B.invoke(ctx, a, "ShopBuyItem", "gloves_grip")
			ctx:step("Alice achète des gants sur le serveur 1", okB and rB.ok == true, okB and tostring(rB.err))
			local coins = B.profile(ctx, a, "wallet").coins
			ds:setLatency(6)
			ctx:leave(a)
			local a2 = ctx2:join(1001, "Alice")
			B.both(ctx, ctx2, 3)
			ctx:step(
				"3 s après : le serveur 2 attend (verrou du serveur 1 encore posé), aucun profil chargé",
				PD2.isLoaded(a2.sp) == false and ds2:raw(B.STORE, B.SCOPE, "u_1001").lock.job == JOB_A
			)
			local okL = B.both(ctx, ctx2, 60, function()
				return PD2.isLoaded(a2.sp)
			end)
			ds:setLatency(0.05)
			ctx:step("le serveur 2 charge le profil dès que le serveur 1 a fini", okL, ("%.0f s après le changement"):format(ctx2.w.now - a2.joinedAt))
			if okL then
				local p = PD2.get(a2.sp)
				ctx:step(
					"serveur 2 : dernier achat et solde du serveur 1 présents (rien de perdu, rien de dupliqué)",
					p.inventory.gloves_grip == true and p.wallet.coins == coins,
					("pièces=%s"):format(tostring(p.wallet.coins))
				)
				ctx:step("verrou désormais détenu par le serveur 2", ds2:raw(B.STORE, B.SCOPE, "u_1001").lock.job == JOB_B)
			end
			ctx:step("aucune erreur de script sur le serveur 2", #ctx2.w.errors == e2, table.concat(B.errorsOf(ctx2, e2), " | "))
			ctx:step("Alice n'a pas été exclue", B.kicked(ctx2, a2) == nil)
			-- Bruno, toujours sur le serveur 1, tente de se connecter AUSSI au serveur 2 (compte ouvert deux fois).
			local t0 = ctx2.w.now
			local b2 = ctx2:join(1002, "Bruno")
			B.both(ctx, ctx2, 45)
			local kick = B.kicked(ctx2, b2, t0)
			ctx:step("compte déjà en jeu sur le serveur 1 : le serveur 2 refuse après 30 s d'attente (exclusion avec message)", kick ~= nil and PD2.isLoaded(b2.sp) == false, kick and kick.msg)
			ctx:step("le profil de Bruno reste verrouillé par le serveur 1, données intactes", ds2:raw(B.STORE, B.SCOPE, "u_1002").lock.job == JOB_A and PlayerData.isLoaded(b.sp))
		end)

		ctx:section("plante", "Serveur planté : le verrou expire, l'autre serveur reprend le profil ; le serveur fantôme ne peut plus écrire", function()
			if not ctx2 then
				ctx:step("2e serveur disponible", false)
				return
			end
			local ds2 = B.store(ctx2)
			local PD2 = ctx2:smod("ServerScriptService", "PlayerData")
			-- Bruno modifie son profil sur le serveur 1 ; la sauvegarde périodique l'écrit ; puis le serveur 1 se fige (plantage).
			ctx:fire(b, "SetLanguage", "pt")
			local okW = B.both(ctx, ctx2, 80, function()
				return B.stored(ctx, 1002).data.settings.language == "pt"
			end)
			ctx:step("dernier état de Bruno écrit par le serveur 1", okW)
			ctx:fire(b, "SetLanguage", "fr") -- modification jamais sauvegardée : le serveur 1 plante maintenant
			ctx:run(0.5)
			local frozenAt = ctx.w.now
			-- Le serveur 1 ne tourne plus. Bruno se reconnecte sur le serveur 2.
			local t0 = ctx2.w.now
			local b2 = ctx2:join(1002, "Bruno")
			B.wait(ctx2, 40)
			local kick = B.kicked(ctx2, b2, t0)
			ctx:step("verrou du serveur planté encore valide : refus (aucun vol de verrou avant 60 s)", kick ~= nil and PD2.isLoaded(b2.sp) == false, kick and kick.msg)
			B.wait(ctx2, 40) -- plus de 60 s sans battement du serveur 1
			local b3, okB = B.join(ctx2, 1002, "Bruno")
			ctx:step("verrou expiré : le serveur 2 charge le profil", okB)
			if okB then
				ctx:step(
					"état repris = dernière sauvegarde du serveur planté (« pt »), la modification non sauvegardée est perdue",
					PD2.get(b3.sp, "settings").language == "pt",
					PD2.get(b3.sp, "settings").language
				)
				ctx2:fire(b3, "SetLanguage", "en")
				ctx2:run(0.5)
			end
			-- Le serveur fantôme repart (il croit toujours détenir Bruno, avec « fr » en mémoire).
			ctx:expectWarning("verrou")
			ctx.w.epoch += (ctx2.w.epoch + ctx2.w.now) - (ctx.w.epoch + ctx.w.now) -- son horloge murale a continué
			local t1 = ctx.w.now
			B.both(ctx, ctx2, 90)
			local kick1 = B.kicked(ctx, b, t1)
			ctx:step("serveur fantôme : il constate la perte du verrou et exclut sa copie du joueur", kick1 ~= nil and PlayerData.isLoaded(b.sp) == false, kick1 and kick1.msg)
			local rec = ds2:raw(B.STORE, B.SCOPE, "u_1002")
			ctx:step(
				"serveur fantôme : son état périmé (« fr ») n'a JAMAIS écrasé le profil",
				rec.lock ~= nil and rec.lock.job == JOB_B and rec.data.settings.language ~= "fr",
				rec.data.settings.language
			)
			local okE = B.both(ctx, ctx2, 80, function()
				return ds2:raw(B.STORE, B.SCOPE, "u_1002").data.settings.language == "en"
			end)
			ctx:step("le serveur 2 continue de sauvegarder normalement", okE)
			local _ = frozenAt
		end)

		ctx:section("classements", "Classements (OrderedDataStore) : lecture partagée entre serveurs, panne sans erreur", function()
			local Boards = require("../../../src/ServerScriptService/Competitions/GlobalBoards")
			local board = Boards.boardName("battle", "ffa", nil, "all", B.unix(ctx))
			for key, wins in { ["2001"] = 12, ["2002"] = 31, ["2003"] = 7 } do
				ds:put("SkiBoards_" .. board, "global", key, wins, true)
			end
			local g, okG = B.join(ctx, 1007, "Gina") -- plus personne sur le serveur 1 : une nouvelle joueuse y lit le classement
			ctx:step("nouvelle joueuse sur le serveur 1", okG)
			local okR, rows = B.invoke(ctx, g, "RequestBattleBoard", "ffa", "all")
			ctx:step(
				"classement lu par le client du serveur 1 : 3 lignes triées (31, 12, 7)",
				okR and type(rows) == "table" and #rows == 3 and rows[1].value == 31 and rows[2].value == 12 and rows[3].value == 7 and rows[1].rank == 1,
				okR and type(rows) == "table" and #rows
			)
			if ctx2 and ctx2.players[1] then
				local ok2, rows2 = B.invoke(ctx2, ctx2.players[1], "RequestBattleBoard", "ffa", "all")
				ctx:step("même classement lu depuis le serveur 2", ok2 and type(rows2) == "table" and #rows2 == 3 and rows2[1].value == 31, ok2 and type(rows2) == "table" and #rows2)
			end
			-- valeur non entière : refusée par un OrderedDataStore
			local okO, resO = ctx:onServer(function()
				local ods = ctx.server.services.DataStoreService:GetOrderedDataStore("EmuProbeOrdered")
				local ok1, e1 = pcall(ods.SetAsync, ods, "a", 1.5)
				local ok2 = pcall(ods.SetAsync, ods, "b", 42)
				local pages = ods:GetSortedAsync(false, 10)
				return { ok1, tostring(e1), ok2, #pages:GetCurrentPage() }
			end, 30)
			ctx:step("OrderedDataStore : valeur non entière refusée, entier accepté et relu", okO and resO[1] == false and resO[3] == true and resO[4] == 1, okO and resO[2])
			ds:outage(nil, { methods = { "GetSortedAsync" } })
			ctx:run(31) -- cache de lecture du jeu (30 s) expiré
			local e0 = #ctx.w.errors
			local okR2, rows2 = B.invoke(ctx, g, "RequestBattleBoard", "ffa", "week")
			ctx:step("panne de lecture : classement vide, aucune erreur de script", okR2 and type(rows2) == "table" and #rows2 == 0 and #ctx.w.errors == e0, table.concat(B.errorsOf(ctx, e0), " | "))
			ds:restore()
		end)

		ctx:section("fermeture", "Fermeture des deux serveurs (BindToClose) avec joueurs connectés : tout est écrit, tous les verrous libérés", function()
			local okB, rB = false, nil
			local alice2 = ctx2 and ctx2.players[1]
			if alice2 then
				okB, rB = B.invoke(ctx2, alice2, "ShopBuyItem", "goggles_clear")
				ctx:step("dernier achat d'Alice sur le serveur 2, juste avant la fermeture", okB and rB.ok == true, okB and tostring(rB.err))
				ctx2:run(0.3)
				Kit.M.close(ctx2.w)
				B.wait(ctx2, 10)
				local rec = B.stored(ctx, 1001)
				ctx:step("serveur 2 fermé : achat de dernière seconde écrit, verrou libéré", rec.lock == nil and rec.data.inventory.goggles_clear == true)
				local rb = B.stored(ctx, 1002)
				ctx:step("serveur 2 fermé : profil de Bruno libéré", rb.lock == nil, rb.data.settings.language)
			end
			Kit.M.close(ctx.w)
			B.wait(ctx, 10)
			local locks = {}
			for _, key in ds:keys(B.STORE, B.SCOPE) do
				local rec = ds:raw(B.STORE, B.SCOPE, key)
				if type(rec) == "table" and rec.lock ~= nil then
					table.insert(locks, key)
				end
			end
			ctx:step("serveur 1 fermé : plus aucun verrou dans le DataStore", #locks == 0, table.concat(locks, ", "))
			if ctx2 then
				local w2 = ctx2.w
				ctx:step("serveur 2 : aucune erreur de script sur toute sa durée", #w2.errors == 0, table.concat(B.errorsOf(ctx2, 0), " | "))
			end
		end)
	end,
}
