--!nocheck
-- Vague 1 « GAMEPLAY » du correctif global : tests purs puis de bout en bout (vrai Main.server.lua + Data.lua, runtime factice tests/FakeRuntime.lua).
-- (2) achats Robux (retours, rangement annoncé, rareté fixe), (4) porte et Corbeau, (6) arrivée sans animation, (7) guidage unique, (8) Gus.
-- Les suites (1), (3), (5) et (9) couvraient l'ancien tapis du marché, le tapis privé et l'œuf de bienvenue sur tapis : retirées avec le tapis
-- (l'œuf de bienvenue donné directement est couvert par tests/securite.luau et tests/run.luau).
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime } (tests/run.luau).
-- Style : pas de `+=`, pas de `continue`, pas de math.atan2, pas de math.random. État dans une table T (limite de 200 variables locales).
return function(env)
	local check, suite, fs, luau, newRuntime = env.check, env.suite, env.fs, env.luau, env.newRuntime
	local T = {}
	local function color3()
		return { fromRGB = function(r, g, b)
			return { R = r / 255, G = g / 255, B = b / 255 }
		end }
	end
	T.Config = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Config.lua"), { debugName = "Config", environment = { Color3 = color3() } })()
	local Config = T.Config
	T.src = function(path)
		return fs.readFile("roblox/src/" .. path)
	end

	T.main = T.src("ServerScriptService/Main.server.lua")

	-- bout en bout : vrai Main
	suite("Vague 1 : démarrage du vrai Main.server.lua (runtime factice)")
	T.RT = newRuntime({ fs = fs, luau = luau, placeId = Config.Game.Places.game })
	if not T.RT then
		return
	end
	local RT = T.RT
	T.mainScript = RT.buildTree("roblox/src", false)
	RT.task.spawn(function()
		RT.runScript(T.mainScript)
	end)
	RT.step(1)
	T.errs = function()
		return #RT.errors == 0 and "" or (" : " .. tostring(RT.errors[1]))
	end
	check("Démarrage sans erreur" .. T.errs(), #RT.errors == 0)
	T.cfg = RT.require(RT.services.ReplicatedStorage:FindFirstChild("Shared"):FindFirstChild("Config"))
	T.hooks = RT.require(RT.services.ServerScriptService:FindFirstChild("Builder")).lot7Hooks

	---------------------------------------------------------------- 2. Achats Robux : retours, rangement annoncé, rareté fixe, un crédit par reçu
	suite("Vague 1 (2) : achats Robux d'œufs (vrai Main) : retour au joueur, œuf rangé et annoncé, rareté fixe sans amélioration, un crédit par reçu")
	local cfg = T.cfg
	T.RAction = RT.services.ReplicatedStorage:FindFirstChild("Remotes"):FindFirstChild("Action")
	T.rawProcess = RT.services.MarketplaceService.ProcessReceipt
	T.act = function(p, a, arg)
		RT.now = RT.now + 1.1
		RT.fire(T.RAction, "OnServerEvent", p, a, arg)
		RT.step(0.2)
	end
	T.receipt = function(p, rid, product)
		local out
		RT.task.spawn(function()
			out = T.rawProcess({ PlayerId = p.UserId, PurchaseId = rid, ProductId = cfg.PRODUCTS[product].id })
		end)
		RT.step(0.6)
		return out ~= nil and tostring(out):find("Granted", 1, true) ~= nil
	end
	T.notified = function(p, frag, from)
		for i = #RT.fired, from or 1, -1 do
			local f = RT.fired[i]
			if f[1] == "Notify" and f[2] == p and type(f[3]) == "string" and f[3]:find(frag, 1, true) then
				return true
			end
		end
		return false
	end
	T.p = RT.addPlayer("V1A", 71001, { from = "hub", partyId = "V1A", size = 2, late = false })
	RT.step(3)
	T.s = T.hooks.session(T.p)
	local d = T.s and T.s.data
	check("Joueur de test chargé (PolicyService répondu)" .. T.errs(), d ~= nil and T.s.restricted == false)
	if not d then
		return
	end
	T.s.graceUntil, d.coins = 0, 1e9
	-- PolicyService pas encore répondu : message d'attente, aucune invite
	T.s.restricted = nil
	T.pr0 = #RT.prompts
	T.f0 = #RT.fired + 1
	T.act(T.p, "shopBuy", "EggR3")
	check("Achat d'un œuf garanti sans créature choisie (PolicyService sans réponse : sans objet, aucun hasard) : aucune invite, écran de choix demandé", #RT.prompts == T.pr0 and T.notified(T.p, "Choisis d'abord ta créature", T.f0))
	T.s.restricted = true
	T.f0 = #RT.fired + 1
	T.act(T.p, "eggSelect", { mode = "A", key = "EggR3", speciesIdx = cfg.speciesPool(3)[1] })
	RT.step(1)
	check("Compte restreint : l'œuf GARANTI reste achetable (lot 18 : contenu exact), invite lancée après le choix", #RT.prompts == T.pr0 + 1 and T.notified(T.p, "Tu reçois", T.f0))
	T.pr0 = #RT.prompts
	T.s.restricted = false
	-- l'invite lève une erreur : retour au joueur
	T.mps = RT.services.MarketplaceService
	T.oldPrompt = rawget(T.mps, "PromptProductPurchase")
	rawset(T.mps, "PromptProductPurchase", function()
		error("produit inconnu (test)")
	end)
	T.f0 = #RT.fired + 1
	T.act(T.p, "eggSelect", { mode = "A", key = "EggR4", speciesIdx = cfg.speciesPool(4)[1] })
	RT.step(1)
	rawset(T.mps, "PromptProductPurchase", T.oldPrompt)
	check("Invite d'achat en erreur : message « n'a pas pu s'ouvrir, rien n'est débité »", T.notified(T.p, "pas pu s'ouvrir", T.f0))
	-- livraison de chaque produit d'œuf : bonne rareté, rareté fixe, emplacement annoncé
	T.keys = {}
	for k, def in pairs(cfg.PRODUCTS) do
		if type(def.eggTier) == "number" and cfg.purchasable(def) then
			T.keys[#T.keys + 1] = k
		end
	end
	table.sort(T.keys)
	T.okAll, T.bad = true, ""
	for n, k in ipairs(T.keys) do
		local tier = cfg.PRODUCTS[k].eggTier
		for i = 1, cfg.SLOTS_MAX do
			d.slots[i] = false
		end
		T.f0 = #RT.fired + 1
		local okR = T.receipt(T.p, "V1-" .. n, k)
		local sl = d.slots[1]
		local ok = okR and type(sl) == "table" and sl.k == "e" and sl.t == tier and type(sl.fx) == "number" and cfg.PETS[sl.fx].tier == tier and T.notified(T.p, "emplacement 1", T.f0) -- lot 18 : fx = créature garantie
		local okAgain = T.receipt(T.p, "V1-" .. n, k)
		local count = 0
		for i = 1, cfg.SLOTS_MAX do
			if d.slots[i] and d.slots[i].k == "e" then
				count = count + 1
			end
		end
		if not (ok and okAgain and count == 1 and cfg.tierLive(tier)) then
			T.okAll = false
			T.bad = T.bad .. " " .. k
		end
	end
	check("Chaque produit d'œuf (" .. table.concat(T.keys, ", ") .. ") : livré avec SA rareté, créature garantie (fx), « ton œuf est sur l'emplacement 1 », reçu rejoué = aucun second œuf" .. T.bad .. T.errs(), #T.keys >= 8 and T.okAll)
	-- base pleine -> sac, sac plein -> coffre (annoncés), puis sortie : la rareté fixe suit l'œuf
	for i = 1, cfg.SLOTS_MAX do
		d.slots[i] = { k = "e", t = 1, ends = 1700000000 + RT.now + 1e6, shield = 0 }
	end
	T.f0 = #RT.fired + 1
	T.receipt(T.p, "V1-bag", "EggR4")
	T.inBag = d.eggBag[#d.eggBag] == 4 and T.notified(T.p, "sac d'œufs", T.f0)
	while #d.eggBag < cfg.EGG_BAG.size do
		d.eggBag[#d.eggBag + 1] = 1
	end
	T.f0 = #RT.fired + 1
	T.ov = d.overflow["5"] or 0
	T.receipt(T.p, "V1-ovf", "EggR5")
	T.inOvf = (d.overflow["5"] or 0) == T.ov + 1 and T.notified(T.p, "coffre de débordement", T.f0)
	check("Base pleine : l'œuf acheté va au sac (annoncé) ; base et sac pleins : au coffre (annoncé), jamais perdu ; compteurs de rareté fixe", T.inBag and T.inOvf and d.fixEgg["4"] == 1 and d.fixEgg["5"] == 1)
	d.slots[2] = false
	T.act(T.p, "overflowTake")
	check("Œuf fixe sorti du coffre : posé avec sa créature garantie (fx = espèce Légendaire), compteurs consommés", type(d.slots[2]) == "table" and d.slots[2].t == 5 and type(d.slots[2].fx) == "number" and cfg.PETS[d.slots[2].fx].tier == 5 and d.fixEgg["5"] == nil and d.fixSp["5"] == nil)
	-- éclosion : aucune amélioration sur un œuf fixe, même avec une chance maximale
	for k in pairs(cfg.PETS) do
		d.dex[tostring(k)] = { n = 1, b = 1 }
	end
	d.up.luck = 50
	d.luckUntil = 1700000000 + RT.now + 1e5
	d.doubleUntil = 1700000000 + RT.now + 1e5
	T.hatchBatch = function(fixed)
		for i = 1, 4 do
			d.slots[i] = { k = "e", t = 3, ends = 1700000000 + RT.now - 1, shield = 0, fx = fixed or nil }
		end
		T.s.quiet = false
		RT.step(1.2)
		local same, up = 0, 0
		for i = 1, 4 do
			local sl = d.slots[i]
			if type(sl) == "table" and sl.k == "p" then
				if cfg.PETS[sl.p].tier == 3 then
					same = same + 1
				else
					up = up + 1
				end
			end
		end
		return same, up
	end
	T.same, T.up = 0, 0
	for _ = 1, 10 do
		local a, b = T.hatchBatch(true)
		T.same, T.up = T.same + a, T.up + b
	end
	check("40 œufs Rares FIXES éclos avec " .. tostring(T.hooks.luckPoints(T.s)) .. " points de chance : " .. T.same .. " Rares, " .. T.up .. " améliorés (attendu 0)", T.same == 40 and T.up == 0)
	T.up2 = 0
	for _ = 1, 10 do
		local _, b = T.hatchBatch(false)
		T.up2 = T.up2 + b
	end
	check("Témoin : 40 œufs Rares NON fixes avec la même chance : amélioration possible (" .. T.up2 .. "/40 améliorés)", T.up2 >= 1)

	---------------------------------------------------------------- 4. Porte de base : elle arrête aussi le Corbeau (comportement = message)
	suite("Vague 1 (4) : porte fermée = aucun vol, Corbeau compris (au départ et à l'arrivée) ; message et bouton cohérents")
	T.Raven = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Raven.lua"), { debugName = "Raven" })()
	T.thief = { userId = 1, tokens = 1, level = 3, playMinutes = 999, freeSlot = true, dailyDone = 0, accountAgeDays = 999 }
	T.victim = function(door)
		return { userId = 2, level = 3, playMinutes = 999, newbie = false, inCastle = false, graceUntil = 0, shieldUntil = 0, ravenCooldownUntil = 0, accountAgeDays = 999, doorUntil = door }
	end
	T.egg = { tier = 2, incubating = true, eggShieldUntil = 0, endsAt = 1e9 }
	T.okOpen = T.Raven.canLaunch(Config, T.thief, T.victim(0), T.egg, 1000)
	T.okShut, T.whyShut = T.Raven.canLaunch(Config, T.thief, T.victim(1010), T.egg, 1000)
	T.okAfter = T.Raven.canLaunch(Config, T.thief, T.victim(1010), T.egg, 1010)
	check("Raven.canLaunch : porte ouverte -> autorisé ; porte fermée -> « doorClosed » ; à sa réouverture -> autorisé", T.okOpen == true and T.okShut == false and T.whyShut == "doorClosed" and T.okAfter == true)
	T.w = { thiefHere = true, victimHere = true, eggStill = true, eggLeft = 100, chased = false, shielded = false, thiefFreeSlot = true, now = 5, endsAt = 10, doorClosed = true }
	T.d1 = T.Raven.settle(T.w)
	T.w.now = 10
	T.d2, T.r2 = T.Raven.settle(T.w)
	T.w.doorClosed = false
	T.d3 = T.Raven.settle(T.w)
	check("Raven.settle : porte fermée pendant le vol -> le corbeau rentre à l'arrivée (« aborted », « door ») ; porte ouverte -> succès", T.d1 == "pending" and T.d2 == "aborted" and T.r2 == "door" and T.d3 == "success")
	check("Serveur : victimCtx et worldOf lisent la porte (lockUntil) ; message d'échec « door » pour les deux joueurs ; texte du Corbeau « doorClosed »",
		T.main:find("doorUntil = doorLeft > 0", 1, true) ~= nil and T.main:find("doorClosed = (vs.lockUntil or 0) > os.clock()", 1, true) ~= nil and T.main:find('reason == "door"', 1, true) ~= nil and T.main:find("doorClosed = \"🔒", 1, true) ~= nil)
	T.client = T.src("StarterPlayerScripts/Client.client.lua")
	-- retour Studio : la fin de la protection débutant n'est plus une bulle permanente du HUD, elle est rangée dans « Plus »
	check("Client : bouton de porte à 3 états lisibles (FERMÉE / recharge / Fermer), masqué sous protection débutant ; fin de protection dans « Plus »",
		T.client:find("Porte FERMÉE", 1, true) ~= nil and T.client:find("doorBtn.Visible = not newbie", 1, true) ~= nil and T.client:find('title = "Protection débutant"', 1, true) ~= nil)
	T.s.data.newbieOff = true
	T.s.data.played = 1e6
	T.s.lockUntil, T.s.lockReadyAt = 0, 0
	T.f0 = #RT.fired + 1
	T.act(T.p, "lockDoor")
	T.closedMsg = T.notified(T.p, "ni par corbeau", T.f0) or T.notified(T.p, "Protection débutant", T.f0)
	T.f0 = #RT.fired + 1
	T.act(T.p, "lockDoor")
	check("« Fermer la porte » (vrai Main) : message « aucun vol possible, ni à pied ni par corbeau » ; second appui : « déjà fermée » (plus de silence)" .. T.errs(), T.closedMsg and (T.notified(T.p, "déjà fermée", T.f0) or T.notified(T.p, "Protection débutant", T.f0)))

	---------------------------------------------------------------- 6. Arrivée : aucune animation de jeu avant le premier geste ; intro / survol une seule fois
	suite("Vague 1 (6) : arrivée : œufs finis hors ligne éclos SANS animation puis résumés au premier geste ; intro et survol du hub une seule fois")
	T.ds = RT.dataStores["ChipeOeufs_v1"]
	T.past = 1700000000 + math.floor(RT.now) - 600
	T.ds.data.P_71003 = { v = { ver = 14, coins = 100, hatched = 20, played = 99999, slots = { { k = "e", t = 1, ends = T.past, shield = 0 }, { k = "e", t = 3, ends = T.past, shield = 0 }, { k = "e", t = 2, ends = T.past + 5000, shield = 0 } } }, t = 1700000000 + RT.now - 5000 }
	T.hatchFired = function(p, from)
		local n = 0
		for i = from or 1, #RT.fired do
			local f = RT.fired[i]
			if f[1] == "Hatch" and f[2] == p then
				n = n + 1
			end
		end
		return n
	end
	T.f0 = #RT.fired + 1
	T.pq = RT.addPlayer("V1Q", 71003, { from = "hub", partyId = "V1A", size = 2, late = false })
	RT.step(6)
	T.sq = T.hooks.session(T.pq)
	T.dq = T.sq and T.sq.data
	check("Arrivée avec 2 œufs finis hors ligne : éclos (pets posés) mais AUCUN événement d'éclosion envoyé (pas de rafale) ; l'œuf en cours reste un œuf" .. T.errs(),
		T.dq ~= nil and T.dq.slots[1] and T.dq.slots[1].k == "p" and T.dq.slots[2] and T.dq.slots[2].k == "p" and T.dq.slots[3].k == "e" and T.hatchFired(T.pq, T.f0) == 0 and T.sq.quiet == true)
	T.f1 = #RT.fired + 1
	T.act(T.pq, "sync")
	check("Une action passive (sync) ne termine pas l'arrivée discrète", T.sq and T.sq.quiet == true and not T.notified(T.pq, "Pendant ton absence", T.f1))
	T.act(T.pq, "claimQuest", 1)
	check("Premier geste du joueur : UN seul message de résumé (« Pendant ton absence, 2 œuf(s) ont éclos »), aucune animation rejouée", T.sq and T.sq.quiet == false and T.notified(T.pq, "Pendant ton absence, 2 œuf(s)", T.f1) and T.hatchFired(T.pq, T.f1) == 0)
	T.f2 = #RT.fired + 1
	T.act(T.pq, "claimQuest", 1)
	check("Le résumé n'est donné qu'une fois", not T.notified(T.pq, "Pendant ton absence", T.f2))
	T.cine = T.src("StarterPlayerScripts/Cinematics.client.lua")
	check("Cinématiques : intro mémorisée dès son démarrage (markSeen) ; tutoriel caméra non enchaîné quand le guidage serveur (onb) est actif",
		T.cine:find('if begin("intro", Config.CINE.intro, {}, false) then', 1, true) ~= nil and T.cine:find('markSeen("intro")', 1, true) ~= nil and T.cine:find('type(state.onb) ~= "table"', 1, true) ~= nil)

	-- survol du hub : vrai Hub.server.lua + vrai HubClient
	T.bootHub = function()
		local R = newRuntime({ fs = fs, luau = luau, placeId = Config.Game.Places.hub })
		if not R then
			return nil
		end
		local m = R.buildTree("roblox/src", true)
		R.task.spawn(function()
			R.runScript(m)
		end)
		R.step(1)
		return R
	end
	T.hubGui = function(R)
		for _, o in ipairs(R.all) do
			if rawget(o, "__props").Name == "HubCine" then
				return o
			end
		end
		return nil
	end
	T.visit = function(R, name, uid)
		local client = R.buildClient("roblox/src/Hub")
		local me = R.addPlayer(name, uid)
		R.setLocalPlayer(me)
		me:LoadCharacterAsync()
		R.step(1)
		R.task.spawn(function()
			R.runScript(client.HubClient)
		end)
		R.step(4)
		local g = T.hubGui(R)
		local shown = g ~= nil and rawget(g, "__props").Enabled == true
		R.step(10)
		return shown, me
	end
	T.H = T.bootHub()
	if T.H then
		T.first, T.me = T.visit(T.H, "Neuf", 72001)
		check("Hub : nouveau joueur (aucun profil) : survol à la première visite, mémorisé (ChipeOeufs_HubSeen_v1)" .. (#T.H.errors == 0 and "" or (" : " .. tostring(T.H.errors[1]))),
			T.first == true and T.H.dataStores["ChipeOeufs_HubSeen_v1"] ~= nil and T.H.dataStores["ChipeOeufs_HubSeen_v1"].data.P_72001 ~= nil)
	end
	T.H2 = T.bootHub()
	if T.H2 then
		T.H2.dataStores["ChipeOeufs_HubSeen_v1"] = nil
		local seen = T.H2.services.DataStoreService:GetDataStore("ChipeOeufs_HubSeen_v1")
		seen.data.P_72001 = 1700000000
		T.again = T.visit(T.H2, "Neuf", 72001)
		T.H2.services.DataStoreService:GetDataStore("ChipeOeufs_v1").data.P_72002 = { v = { ver = 14, coins = 5 }, t = 1700000000 }
		T.old = T.visit(T.H2, "Ancien", 72002)
		check("Hub : deuxième visite (déjà vu) -> aucun survol ; ancien joueur (profil existant) -> aucun survol" .. (#T.H2.errors == 0 and "" or (" : " .. tostring(T.H2.errors[1]))), T.again == false and T.old == false)
	end
	T.H3 = T.bootHub()
	if T.H3 then
		rawget(T.H3.services.DataStoreService, "__props").GetDataStore = function()
			error("DataStore indisponible (test)")
		end
		T.down = T.visit(T.H3, "Panne", 72003)
		check("Hub : mémoire indisponible -> aucun survol (au moindre doute, rien ne se lance)", T.down == false)
	end

	---------------------------------------------------------------- 7. Guidage : une seule source, « Passer » enregistré côté serveur
	suite("Vague 1 (7) : guidage unique (séquence serveur onb) ; l'ancien onboarding 4 étapes ne revient plus ; « Passer » persiste côté serveur")
	T.client = T.src("StarterPlayerScripts/Client.client.lua")
	T.step = T.client:match("local function onboardStep%(%).-\nend\n") or ""
	check("Client : onboardStep ne lit plus que state.onb (aucun appel à Config.onboarding, aucune mémoire locale « onboardSkipped »)",
		T.step ~= "" and not T.step:find("Config.onboarding", 1, true) and T.step:find("state.onb", 1, true) ~= nil and not T.client:find("onboardSkipped", 1, true))
	check("Client : « Passer » envoie onbSkip au serveur", T.client:find('RAction:FireServer("onbSkip")', 1, true) ~= nil)
	T.pk = RT.addPlayer("V1K", 71004, { from = "hub", partyId = "V1A", size = 2, late = false })
	RT.step(4)
	T.sk = T.hooks.session(T.pk)
	T.onbBefore = T.sk and type(T.sk.data.onb) == "table" and T.sk.data.onb
	T.act(T.pk, "onbSkip")
	T.snapOf = function(p)
		for i = #RT.fired, 1, -1 do
			local f = RT.fired[i]
			if f[1] == "State" and f[2] == p and type(f[3]) == "table" then
				return f[3]
			end
		end
		return nil
	end
	T.sn = T.snapOf(T.pk)
	check("Nouveau joueur : guidage serveur actif ; « Passer » (onbSkip) -> plus d'étape envoyée (state.onb absent), enregistré dans le profil (sauvegardé)" .. T.errs(),
		T.onbBefore ~= false and T.onbBefore ~= nil and T.sn ~= nil and T.sn.onb == nil and T.sk.data.onb ~= nil)
	RT.removePlayer(T.pk)
	RT.step(4)
	T.pk = RT.addPlayer("V1K", 71004, { from = "hub", partyId = "V1A", size = 2, late = false })
	RT.step(4)
	T.sn2 = T.snapOf(T.pk)
	check("Reconnexion après « Passer » : toujours aucun guidage (persisté côté serveur, pas en mémoire locale)", T.sn2 ~= nil and T.sn2.onb == nil)

	---------------------------------------------------------------- 8. Gus et gardiens : demi-tours progressifs, patrouille variée, cadence réduite
	suite("Vague 1 (8) : gardiens : Guard.turn (vitesse de rotation bornée), patrouille à points de passage avec pauses, enquête, pas à 30 Hz")
	T.G = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Guard.lua"), { debugName = "Guard" })()
	T.GC = Config.GUARD
	T.maxStep, T.okTurn = 0, true
	T.fx, T.fz = 1, 0
	for _ = 1, 60 do
		local nx, nz = T.G.turn(T.fx, T.fz, -1, 0, math.rad(T.GC.turnRate) / 30)
		local ang = math.acos(math.max(-1, math.min(1, nx * T.fx + nz * T.fz)))
		T.maxStep = math.max(T.maxStep, ang)
		if math.abs(math.sqrt(nx * nx + nz * nz) - 1) > 1e-6 then
			T.okTurn = false
		end
		T.fx, T.fz = nx, nz
	end
	check("Guard.turn : demi-tour en " .. string.format("%.2f", math.pi / math.rad(T.GC.turnRate)) .. " s (jamais plus de " .. T.GC.turnRate .. " °/s), vecteur unitaire, cible atteinte",
		T.okTurn and T.maxStep <= math.rad(T.GC.turnRate) / 30 + 1e-6 and T.fx < -0.999)
	local tx, tz = T.G.turn(0, 1, 1, 0, 10)
	local ux, uz = T.G.turn(0, 1, 0, 0, 0.1)
	check("Guard.turn : petit écart rejoint d'un coup ; direction cible nulle = direction gardée", math.abs(tx - 1) < 1e-9 and math.abs(tz) < 1e-9 and ux == 0 and uz == 1)
	-- patrouille : 10 minutes simulées à 30 Hz, Park-Miller 48271 (mod 2^31 - 1)
	T.seed = 12345
	T.rand = function()
		T.seed = (T.seed * 48271) % 2147483647
		return T.seed / 2147483647
	end
	T.pt, T.x, T.cx, T.half = {}, 100, 100, 10
	T.goals, T.idles, T.inRange, T.legOk, T.idleOk = {}, 0, true, true, true
	T.prevMode, T.idleT, T.lastGoal = "walk", 0, nil
	for _ = 1, 30 * 600 do
		local mode, goal = T.G.patrolStep(T.pt, 1 / 30, T.x, T.cx, T.half, T.rand(), T.GC.patrol)
		if mode == "walk" then
			if goal ~= T.lastGoal then
				if T.lastGoal and math.abs(goal - T.lastGoal) < T.GC.patrol.minLeg * T.half * 2 - 1e-6 then
					T.legOk = false
				end
				T.goals[#T.goals + 1] = goal
				T.lastGoal = goal
			end
			if goal < T.cx - T.half or goal > T.cx + T.half then
				T.inRange = false
			end
			local dx = goal - T.x
			T.x = T.x + (dx >= 0 and 1 or -1) * math.min(math.abs(dx), 4.5 / 30)
			if T.prevMode == "idle" and (T.idleT < T.GC.patrol.idleMin - 0.05 or T.idleT > T.GC.patrol.idleMax + 0.05) then
				T.idleOk = false
			end
			T.idleT = 0
		else
			if T.prevMode == "walk" then
				T.idles = T.idles + 1
			end
			T.idleT = T.idleT + 1 / 30
		end
		T.prevMode = mode
	end
	T.distinct = {}
	T.nd = 0
	for _, g in ipairs(T.goals) do
		local k = math.floor(g * 10)
		if not T.distinct[k] then
			T.distinct[k] = true
			T.nd = T.nd + 1
		end
	end
	check("Patrouille (10 min) : " .. #T.goals .. " points de passage, " .. T.nd .. " positions distinctes (pas de va-et-vient fixe), " .. T.idles .. " pauses de " .. T.GC.patrol.idleMin .. " à " .. T.GC.patrol.idleMax .. " s, tous dans la zone, étapes >= " .. (T.GC.patrol.minLeg * 2) .. " x demi-longueur",
		#T.goals >= 40 and T.nd >= 20 and T.idles >= 40 and T.inRange and T.legOk and T.idleOk)
	T.mainG = T.src("ServerScriptService/Main.server.lua")
	check("Serveur : guardsStep appelé à " .. T.GC.stepHz .. " Hz au plus (accumulateur), rotation par Guard.turn, patrouille 2D par GuardAI.patrol2D, enquête au bruit",
		T.mainG:find("K8.guardAcc >= 1 / (GC.stepHz or 30)", 1, true) ~= nil and T.mainG:find("Guard.turn(g.look.X", 1, true) ~= nil and T.mainG:find("AI.patrol2D(g.pt", 1, true) ~= nil and T.mainG:find('g.sub = "investigate"', 1, true) ~= nil
		and not T.mainG:find("RunService.Heartbeat:Connect(function(dt)\n\tguardsStep(dt)", 1, true))
	-- bout en bout : 60 s de vrai Main, gardiens qui bougent, restent dans leur territoire, ne pivotent jamais d'un coup
	T.guards = T.hooks.guards and T.hooks.guards() or nil
	if T.guards then
		T.prevLook, T.worst, T.moved, T.inside = {}, 0, {}, true
		T.start = {}
		for _, g in ipairs(T.guards) do
			T.start[g] = g.pos
		end
		for _ = 1, 600 do
			RT.step(0.1)
			for _, g in ipairs(T.guards) do
				local l = g.look
				local p = T.prevLook[g]
				if p and l then
					local a = math.acos(math.max(-1, math.min(1, p.X * l.X + p.Z * l.Z)))
					T.worst = math.max(T.worst, a)
				end
				T.prevLook[g] = l
				if (g.pos - T.start[g]).Magnitude > 2 then
					T.moved[g] = true
				end
				if math.sqrt((g.pos.X - g.tx) ^ 2 + (g.pos.Z - g.tz) ^ 2) > g.clampR + 0.01 then
					T.inside = false
				end
			end
		end
		T.nm = 0
		for _ in pairs(T.moved) do
			T.nm = T.nm + 1
		end
		check("60 s de vrai Main : " .. T.nm .. "/" .. #T.guards .. " gardiens ont patrouillé, tous restés dans leur territoire, rotation max " .. string.format("%.0f", math.deg(T.worst)) .. "° par 0,1 s (borne " .. string.format("%.0f", T.GC.turnRate * T.GC.chaseTurn * 0.1 + 1) .. "°)" .. T.errs(),
			T.nm == #T.guards and T.inside and math.deg(T.worst) <= T.GC.turnRate * T.GC.chaseTurn * 0.1 + 1 and #RT.errors == 0)
	else
		check("Crochet de test des gardiens disponible (lot7Hooks.guards)", false)
	end

	---------------------------------------------------------------- 10. « Combattre » : bouton client -> remote -> serveur -> moteur de combat
	suite("Vague 1 (10) : « Combattre » (arène) : setTeam puis towerStart envoyés dans la MÊME image -> le combat démarre")
	T.pb = RT.addPlayer("V1B", 71005, { from = "hub", partyId = "V1A", size = 2, late = false })
	RT.step(4)
	T.sb = T.hooks.session(T.pb)
	if T.sb then
		T.sb.data.slots[1] = { k = "p", p = 1, s = 2, m = 1 }
		T.sb.data.slots[2] = { k = "p", p = 2, s = 2, m = 1 }
		T.f0 = #RT.fired + 1
		RT.now = RT.now + 2
		-- exactement ce que fait BattleUi au clic sur « ⚔️ Combattre » : fire("setTeam", team) puis fire("towerStart", floor), sans attente
		RT.fire(T.RAction, "OnServerEvent", T.pb, "setTeam", { 1, 2 })
		RT.fire(T.RAction, "OnServerEvent", T.pb, "towerStart", 1)
		RT.step(0.3)
		T.started = false
		for i = T.f0, #RT.fired do
			local f = RT.fired[i]
			if f[1] == "Battle" and f[2] == T.pb and type(f[3]) == "table" and f[3].k == "start" then
				T.started = true
			end
		end
		check("Clic « Combattre » (setTeam + towerStart dans la même image) : combat démarré côté serveur et événement « start » envoyé" .. T.errs(), T.started and T.sb.battle ~= nil)
		-- un tour : l'action client est acceptée par le moteur
		T.f1 = #RT.fired + 1
		RT.now = RT.now + 1
		RT.fire(T.RAction, "OnServerEvent", T.pb, "battleAct", "attack")
		RT.step(0.3)
		T.turned = false
		for i = T.f1, #RT.fired do
			local f = RT.fired[i]
			if f[1] == "Battle" and f[2] == T.pb then
				T.turned = true
			end
		end
		check("Tour de combat : « attaquer » accepté, le serveur renvoie le tour joué", T.turned)
		T.f2 = #RT.fired + 1
		RT.now = RT.now + 1
		RT.fire(T.RAction, "OnServerEvent", T.pb, "towerStart", 1)
		RT.step(0.2)
		check("Second « Combattre » pendant un combat : refus explicite « Un combat est déjà en cours »", T.notified(T.pb, "déjà en cours", T.f2))
		for _ = 1, 40 do
			if not T.sb.battle then
				break
			end
			RT.now = RT.now + 1
			RT.fire(T.RAction, "OnServerEvent", T.pb, "battleAct", "attack")
			RT.step(0.3)
		end
		T.ended = false
		for i = T.f1, #RT.fired do
			local f = RT.fired[i]
			if f[1] == "Battle" and f[2] == T.pb and type(f[3]) == "table" and f[3].k == "end" then
				T.ended = true
			end
		end
		check("Le combat se termine (victoire ou défaite) et libère le joueur (récompense versée par le serveur)" .. T.errs(), T.sb.battle == nil and T.ended)
	else
		check("Joueur de combat chargé", false)
	end

	---------------------------------------------------------------- 11. Calendrier : réclamer chaque jour et chaque jalon, jamais deux fois
	suite("Vague 1 (11) : calendrier : la carte du jour réclame ; chaque jour (1 à 30, jalons compris) se réclame UNE fois")
	T.clientC = T.src("StarterPlayerScripts/Client.client.lua")
	check("Client : bouton « Réclamer » en HAUT du calendrier dès qu'un jour est à réclamer", T.clientC:find('Name = "CalClaim"', 1, true) ~= nil and T.clientC:find("🎁 Récupérer", 1, true) ~= nil) -- refonte v3 : un seul gros bouton « Récupérer »
	check("Client : toucher la carte du jour (état « t ») envoie calClaim (avant : simple sélection)", T.clientC:find('if st == "t" then\n\t\t\t\t\t\tRAction:FireServer("calClaim", { day = day.d, how = "today" })', 1, true) ~= nil) -- refonte v3 : 7 cases (Agenda.week)
	if T.sb then
		T.dc = T.sb.data
		T.dc.played = 1e6
		for i = 1, cfg.SLOTS_MAX do
			T.dc.slots[i] = false
		end
		T.calOk, T.calBad, T.dupOk = 0, "", true
		T.mile = {}
		for _, m in ipairs(cfg.CALENDAR.milestones) do
			T.mile[m] = true
		end
		T.mileSeen = 0
		RT.step(1.5)
		for day = 1, cfg.CALENDAR.days do
			for i = 1, cfg.SLOTS_MAX do
				T.dc.slots[i] = false
			end
			T.dc.eggBag = {}
			T.f0 = #RT.fired + 1
			T.act(T.pb, "calClaim", { day = day, how = "today" })
			RT.step(0.5)
			local got = T.notified(T.pb, "Jour " .. day .. " :", T.f0)
			T.f1 = #RT.fired + 1
			T.act(T.pb, "calClaim", { day = day, how = "today" })
			RT.step(0.5)
			local dup = T.notified(T.pb, "déjà réclamée", T.f1) or T.notified(T.pb, "pas encore arrivé", T.f1)
			if got then
				T.calOk = T.calOk + 1
				if T.mile[day] then
					T.mileSeen = T.mileSeen + 1
				end
			else
				T.calBad = T.calBad .. " " .. day
			end
			if not dup then
				T.dupOk = false
			end
			RT.now = RT.now + 86400 -- jour UTC suivant
			RT.step(1.5)
		end
		check("30 jours réclamés un par un (" .. T.calOk .. "/30, jalons " .. T.mileSeen .. "/" .. #cfg.CALENDAR.milestones .. ")" .. (T.calBad ~= "" and (" ; refusés :" .. T.calBad) or "") .. T.errs(), T.calOk == cfg.CALENDAR.days and T.mileSeen == #cfg.CALENDAR.milestones)
		check("Chaque jour réclamé une seconde fois : refusé (« déjà réclamée »), aucune double récompense", T.dupOk)
	end

	---------------------------------------------------------------- 12. Vente d'œufs et de pets : place libérée, pièces versées, message clair
	suite("Vague 1 (12) : vente : œuf et pet vendus -> pièces versées, emplacement libéré, message ; base pleine : le message dit comment vendre")
	if T.sb then
		local d2 = T.sb.data
		d2.slots[1] = { k = "e", t = 3, ends = 1700000000 + RT.now + 9999, shield = 0 }
		d2.slots[2] = { k = "p", p = 1, s = 2, m = 1 }
		d2.equip = { 2 }
		d2.battle.team = { 2 }
		T.c0 = d2.coins
		T.f0 = #RT.fired + 1
		T.act(T.pb, "sellEgg", 1)
		T.eggGain = d2.coins - T.c0
		T.c1 = d2.coins
		T.act(T.pb, "sell", 2)
		T.petGain = d2.coins - T.c1
		check("Vendre un œuf : +" .. cfg.eggSellValue(3) .. " pièces, emplacement 1 libéré, message « vendu, emplacement 1 libéré »", math.abs(T.eggGain - cfg.eggSellValue(3)) < 50 and not d2.slots[1] and T.notified(T.pb, "emplacement 1 libéré", T.f0))
		check("Vendre un pet : pièces versées, emplacement libéré, le pet ne suit plus le joueur", T.petGain >= cfg.sellValue(1, 2, 1) - 1 and not d2.slots[2] and #d2.equip == 0 and #d2.battle.team == 0 and T.notified(T.pb, "emplacement 2 libéré", T.f0)) -- vague 1 : quitte aussi l'équipe de combat
		check("Base pleine : le message indique où vendre (📖 Pets, « Vendre ») et pourquoi (pièces, emplacement libéré)", T.main:find("Ouvre 📖 Pets et touche « Vendre »", 1, true) ~= nil)
		check("Client : notes « Vendre … libères un emplacement » dans les onglets Œufs et Pets", T.clientC:find("« Vendre » un œuf : tu récupères des pièces et tu libères un emplacement", 1, true) ~= nil and T.clientC:find("« Vendre » un pet : tu récupères des pièces", 1, true) ~= nil)
	end

	---------------------------------------------------------------- 13. Voyages rapides : chaque destination, arrivée dégagée
	suite("Vague 1 (13) : voyages rapides : chaque arche / portail téléporte au bon point, jamais dans un bâtiment ou un objet solide")
	T.travel = {}
	for _, o in ipairs(RT.all) do
		if o.ClassName == "ProximityPrompt" and RT.services.CollectionService:HasTag(o, "FastTravel") then
			T.travel[#T.travel + 1] = o
		end
	end
	T.blocked = function(x, z)
		local hits = {}
		for _, o in ipairs(RT.services.Workspace:GetDescendants()) do
			if o:IsA("BasePart") then
				local pr = rawget(o, "__props")
				local cf, sz = pr.CFrame, pr.Size
				local pp = pr.Position
				if pp and (pp.X ~= 0 or pp.Y ~= 0 or pp.Z ~= 0) then
					cf = RT.cf(pp.X, pp.Y, pp.Z) -- pièce posée par Position (le runtime factice ne met pas CFrame à jour)
				end
				if pr.CanCollide ~= false and cf and sz then
					for _, y in ipairs({ 2.5, 4.5 }) do
						local okL, lp = pcall(function()
							return cf:PointToObjectSpace(RT.vec(x, y, z))
						end)
						if okL and lp and math.abs(lp.X) < sz.X / 2 + 0.8 and math.abs(lp.Y) < sz.Y / 2 and math.abs(lp.Z) < sz.Z / 2 + 0.8 then
							hits[#hits + 1] = tostring(pr.Name)
						end
					end
				end
			end
		end
		return hits
	end
	if T.sb then
		T.sb.data.story.ch = 99
		T.sb.carry = {}
		T.okTp, T.badTp, T.nTp = 0, "", 0
		local root = T.pb.Character:FindFirstChild("HumanoidRootPart")
		for _, pr in ipairs(T.travel) do
			local dest = pr:GetAttribute("Dest")
			local own = type(dest) == "number" and (dest >= 0 or (T.sb.plot and T.sb.plot.index == -dest))
			if own then
				T.nTp = T.nTp + 1
				local pp = rawget(pr.Parent, "__props").CFrame.Position
				rawget(root, "__props").Position = RT.vec(pp.X, 3, pp.Z)
				rawget(root, "__props").CFrame = RT.cf(pp.X, 3, pp.Z)
				RT.now = RT.now + 6
				T.sb.sinceHit = 99
				RT.pressHold(pr, T.pb)
				RT.fire(RT.services.ProximityPromptService, "PromptTriggered", pr, T.pb)
				RT.step(0.2)
				local at = rawget(root, "__props").CFrame.Position
				local ex, ez
				if dest < 0 then
					local sp = T.sb.plot.spawn.CFrame.Position
					ex, ez = sp.X, sp.Z
				else
					ex, ez = cfg.travelDest(dest)
				end
				local hits = T.blocked(at.X, at.Z)
				if math.abs(at.X - ex) < 0.01 and math.abs(at.Z - ez) < 0.01 and #hits == 0 then
					T.okTp = T.okTp + 1
				else
					T.badTp = T.badTp .. string.format(" [dest %s -> %.0f,%.0f : %s]", tostring(dest), at.X, at.Z, table.concat(hits, ","))
				end
			end
		end
		check("Voyages rapides : " .. T.okTp .. "/" .. T.nTp .. " destinations (place, " .. #cfg.TRAVEL2.portals .. " portails, retour à sa base) au bon point et dégagées" .. T.badTp .. T.errs(), T.nTp >= #cfg.TRAVEL2.portals and T.okTp == T.nTp)
	end
	T.env = { RT = RT, T = T }
	env.vague1 = T
end
