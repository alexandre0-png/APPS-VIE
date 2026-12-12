--!nocheck
-- Audit sécurité (8 correctifs) : règles pures d'AntiTeleport, puis bout en bout dans le vrai Main.server.lua + Data.lua (runtime factice, serveur PUBLIC :
-- PrivateServerId = "") : téléportation recalée dès la première fois (aucun dépôt), maintien exigé pour voler, reçu Robux refusé sur un profil en lecture
-- seule, aucun verrou posé sur un profil plus récent, sauvegarde différée jamais préférée à un profil plus récent, TeleportData ignoré hors serveur
-- réservé, action inconnue sans écriture, passe livré seulement si UserOwnsGamePassAsync le confirme.
-- Forme : `return function(env) ... end` (tests/run.luau). État dans la table T (limite de 200 variables locales). Aussi : python3 roblox/tests/run_securite_audit.py
return function(env)
	local check, suite, fs, luau, newRuntime = env.check, env.suite, env.fs, env.luau, env.newRuntime
	local T = {}
	T.A = luau.load(fs.readFile("roblox/src/ServerScriptService/AntiTeleport.lua"), { debugName = "AntiTeleport" })()
	local A = T.A

	---------------------------------------------------------------- 1. Règles pures
	suite("Audit sécurité (1) : AntiTeleport (règles pures)")
	T.h, T.up = A.limits(16, 0.25)
	check("Limites : marche 16, 0,25 s -> horizontale 14,2 studs, montée > saut standard (50 studs/s x 0,25)", math.abs(T.h - 14.2) < 1e-6 and T.up > 50 * 0.25)
	T.v, T.f = A.judge(0, 200, 0, 0, 16, 0.25, false)
	check("Téléportation unique (200 studs en 0,25 s) : recalée DÈS la première fois", T.v == "snap" and T.f == 0)
	T.v, T.f = A.judge(0, 200, 0, 0, 16, 0.25, true)
	check("Mode banc de test (lenient) : ancien comportement (simple anomalie notée)", T.v == "soft" and T.f == 1)
	T.v, T.f = A.judge(0, 20, 0, 0, 16, 0.25, false)
	check("Écart modéré (entre 1 et 2 fois la limite) : anomalie notée, pas de recalage immédiat", T.v == "soft" and T.f == 1)
	T.v, T.f = A.judge(0, 0, 70, 0, 16, 0.25, false)
	check("Axe Y : montée de 70 studs en 0,25 s (téléportation verticale) recalée", T.v == "snap")
	T.v, T.f = A.judge(0, 2, -80, 0, 16, 0.25, false)
	check("Axe Y : une chute rapide n'est jamais recalée", T.v == "ok")
	T.v, T.f = A.judge(0, 3, 12, 0, 16, 0.25, false)
	check("Saut normal (12 studs de montée en 0,25 s) : accepté", T.v == "ok")
	T.f = 0
	T.seq = {}
	for i = 1, 12 do
		T.v, T.f = A.judge(T.f, i % 2 == 1 and 20 or 1, 0, 0, 16, 0.25, false)
		T.seq[#T.seq + 1] = T.v
	end
	check("Anomalie un tick sur deux : finit recalée (l'ancien code remettait le compteur à 0 à chaque tick normal) : " .. table.concat(T.seq, ","), (function()
		for _, v in ipairs(T.seq) do
			if v == "snap" then
				return true
			end
		end
		return false
	end)())
	T.v = A.judge(0, 0 / 0, 0, 0, 16, 0.25, false)
	check("Position invalide (NaN) : recalée", T.v == "snap")
	check("Château : salles comptées dans l'ordre (1 -> 2 oui, 1 -> 5 non, 4 -> 5 oui, recul sans effet)", A.nextRoom(1, 2) == 2 and A.nextRoom(1, 5) == 1 and A.nextRoom(4, 5) == 5 and A.nextRoom(3, 1) == 3 and A.nextRoom(2, nil) == 2)

	---------------------------------------------------------------- 2. Bout en bout
	suite("Audit sécurité (2) : bout en bout (vrai Main, serveur public)")
	T.Config = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Config.lua"), { debugName = "Config", environment = { Color3 = { fromRGB = function(r, g, b)
		return { R = r / 255, G = g / 255, B = b / 255 }
	end } } })()
	T.RT = newRuntime({ fs = fs, luau = luau, placeId = T.Config.Game.Places.game })
	if not T.RT then
		return
	end
	local RT = T.RT
	rawget(RT.game, "__props").PrivateServerId = "" -- serveur PUBLIC (MOYEN 6)
	T.mainScript = RT.buildTree("roblox/src", false)
	RT.task.spawn(function()
		RT.runScript(T.mainScript)
	end)
	RT.step(1)
	T.errs = function()
		return #RT.errors == 0 and "" or (" : " .. tostring(RT.errors[1]))
	end
	check("Démarrage sans erreur" .. T.errs(), #RT.errors == 0)
	T.SSS = RT.services.ServerScriptService
	T.hooks = RT.require(T.SSS:FindFirstChild("Builder")).lot7Hooks
	T.Data = RT.require(T.SSS:FindFirstChild("Data"))
	T.cfg = RT.require(RT.services.ReplicatedStorage:FindFirstChild("Shared"):FindFirstChild("Config"))
	T.RAction = RT.services.ReplicatedStorage:FindFirstChild("Remotes"):FindFirstChild("Action")
	T.rawProcess = RT.services.MarketplaceService.ProcessReceipt
	T.PPS = RT.services.ProximityPromptService
	T.ds = RT.dataStores["ChipeOeufs_v1"]
	T.now0 = RT.env.os.time()
	T.ver = T.Data.VERSION
	-- A : propriétaire de trois œufs ; B : voleur ; N : profil d'une version PLUS RÉCENTE du jeu (lecture seule)
	T.ds.data.P_75001 = { v = { ver = T.ver, coins = 0, newbieOff = true, played = 99999, wg = true, slots = { { k = "e", t = 1, ends = T.now0 + 1e6, shield = 0 }, { k = "e", t = 1, ends = T.now0 + 1e6, shield = 0 }, { k = "e", t = 1, ends = T.now0 + 1e6, shield = 0 } } }, t = T.now0 - 5000 }
	T.ds.data.P_75002 = { v = { ver = T.ver, coins = 0, newbieOff = true, played = 99999, wg = true }, t = T.now0 - 5000 }
	T.ds.data.P_75003 = { v = { ver = T.ver + 1, coins = 777, newbieOff = true, played = 99999, wg = true }, t = T.now0 - 5000 }
	T.ds.data.P_75004 = { v = { ver = T.ver, coins = 100, newbieOff = true, played = 99999, wg = true }, t = T.now0 - 5000 }
	T.load = function(name, id, data)
		local p = RT.addPlayer(name, id, data)
		local s
		for _ = 1, 80 do
			RT.step(0.25)
			s = T.hooks.session(p)
			if s and s.data then
				break
			end
		end
		if s and s.data then
			s.graceUntil = 0
			s.stun = 0
		end
		return p, s
	end
	-- MOYEN 6 : le premier joueur d'un serveur PUBLIC envoie un faux partyId et le mode Château
	T.pA, T.sA = T.load("AUDA", 75001, { from = "hub", partyId = "PIEGE", size = 2, late = false, mode = "castle" })
	T.pB, T.sB = T.load("AUDB", 75002, nil) -- arrivée directe, sans TeleportData
	check("Serveur public : un faux partyId du premier joueur ne verrouille plus le serveur (le joueur suivant entre)" .. T.errs(), T.sA ~= nil and T.sB ~= nil)
	if not (T.sA and T.sB) then
		return
	end
	RT.step(1)
	check("Serveur public : le mode « castle » du TeleportData est ignoré (aucune entrée forcée au Château)", T.sA.castle == nil)

	-- MOYEN 7 : action inconnue
	RT.now = RT.now + 1
	RT.fire(T.RAction, "OnServerEvent", T.pB, "zzzInconnue" .. string.rep("x", 10), nil)
	RT.fire(T.RAction, "OnServerEvent", T.pB, string.rep("y", 5000), nil)
	check("Action inconnue ou trop longue : rejetée avant toute écriture (s.lastActBy ne grossit pas)", T.sB.lastActBy == nil or (T.sB.lastActBy["zzzInconnuexxxxxxxxxx"] == nil and T.sB.lastActBy[string.rep("y", 5000)] == nil))
	RT.now = RT.now + 1
	RT.fire(T.RAction, "OnServerEvent", T.pB, "sync", nil)
	check("Action connue (sync) : toujours traitée et horodatée", T.sB.lastActBy ~= nil and T.sB.lastActBy.sync ~= nil)

	-- ÉLEVÉ 2 : maintien exigé
	T.pads = function(slot)
		for _, o in ipairs(RT.all) do
			if o.ClassName == "ProximityPrompt" and o:GetAttribute("Kind") == "Pad" and o:GetAttribute("Owner") == T.pA.UserId and o:GetAttribute("Slot") == slot then
				local cur, inWs = o, false
				while cur ~= nil do
					if cur == RT.services.Workspace then
						inWs = true
					end
					cur = rawget(cur, "__props").Parent
				end
				if inWs then
					return o
				end
			end
		end
		return nil
	end
	T.stand = function(p, prompt)
		local padPart = prompt.Parent.Parent.Parent
		rawget(padPart, "__props").Position = rawget(padPart, "__props").CFrame.Position
		local pos = rawget(prompt.Parent, "__props").CFrame.Position
		local root = p.Character:FindFirstChild("HumanoidRootPart")
		rawget(root, "__props").Position = RT.vec(pos.X, 3, pos.Z)
		rawget(root, "__props").CFrame = RT.cf(pos.X, 3, pos.Z)
		return pos
	end
	T.sA.lockUntil = 0
	T.sA.data.sec = {}
	RT.step(1.2)
	T.pr1 = T.pads(1)
	check("Invite de vol du pad 1 de A trouvée", T.pr1 ~= nil)
	if not T.pr1 then
		return
	end
	T.stand(T.pB, T.pr1)
	RT.step(0.4)
	T.c0 = #T.sB.carry
	RT.now = RT.now + 5
	RT.fire(T.PPS, "PromptTriggered", T.pr1, T.pB) -- client modifié : aucun PromptButtonHoldBegan
	RT.step(0.3)
	check("Vol SANS PromptButtonHoldBegan : refusé par le serveur, l'œuf reste" .. T.errs(), #T.sB.carry == T.c0 and type(T.sA.data.slots[1]) == "table" and T.sA.data.slots[1].k == "e")
	RT.fire(T.PPS, "PromptButtonHoldBegan", T.pr1, T.pB)
	RT.step(0.2)
	RT.fire(T.PPS, "PromptTriggered", T.pr1, T.pB)
	RT.step(0.3)
	check("Maintien trop court (0,2 s) : refusé", #T.sB.carry == T.c0 and type(T.sA.data.slots[1]) == "table")
	RT.fire(T.PPS, "PromptButtonHoldBegan", T.pr1, T.pB)
	RT.step(1.4)
	RT.fire(T.PPS, "PromptTriggered", T.pr1, T.pB)
	RT.step(0.3)
	check("Maintien complet : le vol réussit (témoin positif)" .. T.errs(), #T.sB.carry == T.c0 + 1 and T.sA.data.slots[1] == false)

	-- ÉLEVÉ 1 : téléportation recalée dès la première fois, aucun dépôt dans le même tick
	T.SSS:SetAttribute("TestHarnessLenientMove", false) -- vrai contrôle (le banc de test le relâche par défaut)
	T.rootB = T.pB.Character:FindFirstChild("HumanoidRootPart")
	T.before = rawget(T.rootB, "__props").Position
	RT.step(0.6) -- deux ticks immobiles : position de référence
	T.slotsB = 0
	for i = 1, T.cfg.SLOTS_MAX do
		if type(T.sB.data.slots[i]) == "table" then
			T.slotsB = T.slotsB + 1
		end
	end
	T.home = T.sB.plot.cf * RT.cf(0, 3, 0)
	rawget(T.rootB, "__props").Position = RT.vec(T.home.Position.X, 3, T.home.Position.Z) -- téléportation dans sa base, œuf en main
	RT.step(0.3)
	T.cfAfter = rawget(T.rootB, "__props").CFrame.Position
	T.slotsB2 = 0
	for i = 1, T.cfg.SLOTS_MAX do
		if type(T.sB.data.slots[i]) == "table" then
			T.slotsB2 = T.slotsB2 + 1
		end
	end
	check("Téléportation unique vers sa base : recalée DÈS le premier tick (CFrame remise à la position précédente)", (T.cfAfter - T.before).Magnitude < 1 and T.sB.snapAt ~= nil)
	check("Téléportation unique vers sa base : aucun dépôt d'œuf (l'œuf volé reste porté)" .. T.errs(), #T.sB.carry == T.c0 + 1 and T.slotsB2 == T.slotsB)
	-- Téléportation voulue par le serveur (sauvetage SpawnGuard / retour base : noCheckUntil) : jamais recalée
	T.sB.noCheckUntil = RT.now + 2
	rawget(T.rootB, "__props").Position = RT.vec(T.before.X + 300, 3, T.before.Z)
	rawget(T.rootB, "__props").CFrame = RT.cf(T.before.X + 300, 3, T.before.Z)
	RT.step(0.3)
	check("Téléportation voulue (noCheckUntil posé) : aucun recalage", math.abs(rawget(T.rootB, "__props").CFrame.Position.X - (T.before.X + 300)) < 1)
	RT.step(2.5)
	T.near = rawget(T.rootB, "__props").CFrame.Position
	rawget(T.rootB, "__props").Position = RT.vec(T.near.X + 4, 3, T.near.Z) -- marche normale ensuite
	RT.step(0.3)
	check("Marche normale après la téléportation voulue : aucun recalage (lastPos mis à jour pendant la fenêtre)", math.abs(rawget(T.rootB, "__props").CFrame.Position.X - T.near.X) < 1)
	T.SSS:SetAttribute("TestHarnessLenientMove", true)

	-- ÉLEVÉ 3 + MOYEN 4 : profil plus récent = lecture seule, aucun verrou, reçu non livré
	T.pN, T.sN = T.load("AUDN", 75003, nil)
	check("Profil d'une version plus récente : session en lecture seule" .. T.errs(), T.sN ~= nil and T.sN.noSave == true)
	check("Profil d'une version plus récente : AUCUN verrou de session posé (le joueur peut charger ailleurs tout de suite)", T.ds.data.P_75003 ~= nil and T.ds.data.P_75003.lock == nil)
	if T.sN then
		T.coinsN = T.sN.data.coins
		T.out = nil
		RT.task.spawn(function()
			T.out = T.rawProcess({ PlayerId = 75003, PurchaseId = "AUD-R1", ProductId = T.cfg.PRODUCTS.CoinPack.id })
		end)
		RT.step(0.6)
		check("Reçu Robux sur une session qui ne peut pas sauvegarder : NotProcessedYet, rien livré (Roblox le rappellera ailleurs)", T.out ~= nil and tostring(T.out):find("NotProcessedYet", 1, true) ~= nil and T.sN.data.coins == T.coinsN and T.sN.data.receipts["AUD-R1"] == nil and T.sN.pendingReceipts["AUD-R1"] == nil)
	end
	T.out = nil
	RT.task.spawn(function()
		T.out = T.rawProcess({ PlayerId = 75002, PurchaseId = "AUD-R2", ProductId = T.cfg.PRODUCTS.CoinPack.id })
	end)
	RT.step(0.6)
	check("Reçu Robux sur une session normale : toujours livré (témoin positif)", T.out ~= nil and tostring(T.out):find("Granted", 1, true) ~= nil)

	-- MOYEN 8 : passe confirmé par UserOwnsGamePassAsync
	RT.ownedPasses = nil
	RT.fire(RT.services.MarketplaceService, "PromptGamePassPurchaseFinished", T.pB, T.cfg.PASSES.Lucky.id, true)
	RT.step(0.2)
	check("Passe annoncé acheté (purchased = true) mais non possédé selon Roblox : rien livré", T.sB.passes.Lucky ~= true)
	RT.ownedPasses = { [T.cfg.PASSES.Lucky.id] = true }
	RT.fire(RT.services.MarketplaceService, "PromptGamePassPurchaseFinished", T.pB, T.cfg.PASSES.Lucky.id, true)
	RT.step(0.2)
	RT.ownedPasses = nil
	check("Passe confirmé par UserOwnsGamePassAsync : livré", T.sB.passes.Lucky == true)

	-- MOYEN 5 : sauvegarde différée jamais préférée à un profil plus récent, jamais écrite par-dessus
	T.ghost = { UserId = 75099, Name = "fantome" }
	T.ds.data.P_75099 = { v = { ver = T.ver, coins = 5000, last = T.now0 + 500 }, t = T.now0 }
	T.okS, T.why = T.Data.save(T.ghost, { coins = 1, speed = 0 }, true, T.now0)
	check("Data.save(notAfter) : profil stocké sauvegardé APRÈS -> écriture refusée (stale), profil plus récent intact", T.okS == false and T.why == "stale" and T.ds.data.P_75099.v.coins == 5000)
	T.okS2 = T.Data.save(T.ghost, { coins = 2, speed = 0 }, true, T.now0 + 1000)
	check("Data.save(notAfter) : profil stocké plus ancien -> écriture normale", T.okS2 == true and T.ds.data.P_75099.v.coins == 2)
	T.pD, T.sD = T.load("AUDD", 75004, nil)
	check("Joueur D chargé" .. T.errs(), T.sD ~= nil)
	if T.sD then
		T.sD.data.coins = 111
		RT.dataStoreFail = "panne"
		RT.dataStoreFailOnly = "ChipeOeufs_v1"
		RT.removePlayer(T.pD)
		RT.step(6) -- sauvegarde de départ en échec : profil mis de côté (saveLater)
		RT.dataStoreFail, RT.dataStoreFailOnly = nil, nil
		-- pendant ce temps, D a joué et sauvegardé sur un AUTRE serveur (profil plus récent, verrou libéré)
		T.ds.data.P_75004 = { v = { ver = T.ver, coins = 4242, newbieOff = true, played = 99999, wg = true, last = RT.env.os.time() + 100 }, t = RT.env.os.time() }
		T.pD2, T.sD2 = T.load("AUDD", 75004, nil)
		check("Retour sur ce serveur : le profil stocké PLUS RÉCENT fait foi (l'ancien profil en attente est jeté)" .. T.errs(), T.sD2 ~= nil and T.sD2.data.coins >= 4242)
	end
end
