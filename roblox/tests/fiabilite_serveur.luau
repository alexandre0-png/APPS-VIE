--!nocheck
-- Fiabilité serveur (audit) : bout en bout dans le vrai Main.server.lua + Data.lua (runtime factice).
--   #1 erreur injectée dans un crochet de départ : sauvegarde écrite quand même, verrou libéré, base libérée, session retirée ;
--   #2 reconnexion rapide pendant l'attente du calendrier : le chargement attend la sauvegarde de départ (aucun retour en arrière) ;
--   #3 départ pendant l'attente réseau d'onJoin (UserOwnsGamePassAsync lent) : arrivée arrêtée, aucune base reconstruite ;
--   #4 sauvegarde sans release après le départ : aucun verrou reposé ; #8 tour par défaut en erreur : combat clos ; #6/#7/#17 : contrôles de source.
-- Forme : `return function(env) ... end` (tests/run.luau). État dans la table T. Aussi : python3 roblox/tests/run_fiabilite_serveur.py
return function(env)
	local check, suite, fs, luau, newRuntime = env.check, env.suite, env.fs, env.luau, env.newRuntime
	local T = {}
	suite("Fiabilité serveur (1) : contrôles de source (Heartbeat, slowTick, cache des noms)")
	T.main = fs.readFile("roblox/src/ServerScriptService/Main.server.lua")
	T.data = fs.readFile("roblox/src/ServerScriptService/Data.lua")
	check("Heartbeat : guardsStep, castleStep, fastTick et slowTick appelés sous pcall", T.main:find("pcall(guardsStep, dg)", 1, true) ~= nil and T.main:find("pcall(castleStep, d3)", 1, true) ~= nil
		and T.main:find("pcall(fastTick, d2)", 1, true) ~= nil and T.main:find("pcall(slowTick, d1)", 1, true) ~= nil)
	check("slowTick : eventStep isolé (pcall)", T.main:find("pcall(eventStep, dt)", 1, true) ~= nil)
	check("Data : cache des noms borné (NAME_CACHE_MAX = 200)", T.data:find("local NAME_CACHE_MAX = 200", 1, true) ~= nil)

	suite("Fiabilité serveur (2) : départs et arrivées (vrai Main, runtime factice)")
	T.Config = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Config.lua"), { debugName = "Config", environment = { Color3 = { fromRGB = function(r, g, b)
		return { R = r / 255, G = g / 255, B = b / 255 }
	end } } })()
	T.RT = newRuntime({ fs = fs, luau = luau, placeId = T.Config.Game.Places.game })
	if not T.RT then
		return
	end
	local RT = T.RT
	rawget(RT.game, "__props").PrivateServerId = ""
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
	T.ds = RT.dataStores["ChipeOeufs_v1"]
	T.now0 = RT.env.os.time()
	T.ver = T.Data.VERSION
	for _, id in ipairs({ 76001, 76002, 76003, 76004 }) do
		T.ds.data["P_" .. id] = { v = { ver = T.ver, coins = 10, newbieOff = true, played = 99999, wg = true }, t = T.now0 - 5000 }
	end
	T.load = function(name, id)
		local p = RT.addPlayer(name, id, nil)
		local s
		for _ = 1, 120 do
			RT.step(0.25)
			s = T.hooks.session(p)
			if s and s.data and s.baseLevel ~= nil then
				break
			end
		end
		return p, s
	end
	T.warned = function(text)
		for _, w in ipairs(RT.warns) do
			if tostring(w):find(text, 1, true) then
				return true
			end
		end
		return false
	end

	-- #1 : erreur dans un crochet de départ (Lot7.Live.onLeave)
	T.pA, T.sA = T.load("FIAA", 76001)
	check("Joueur A chargé" .. T.errs(), T.sA ~= nil)
	if T.sA then
		T.plotA = T.sA.plot
		T.sA.data.coins = 4321
		T.live = T.hooks.live()
		T.liveLeave = T.live.onLeave
		T.live.onLeave = function()
			error("panne injectée")
		end
		RT.removePlayer(T.pA)
		RT.step(2)
		T.live.onLeave = T.liveLeave
		T.recA = T.ds.data.P_76001
		check("#1 Crochet de départ en erreur : sauvegarde de départ écrite quand même", T.recA ~= nil and T.recA.v ~= nil and T.recA.v.coins == 4321)
		check("#1 Crochet de départ en erreur : verrou de session libéré", T.recA ~= nil and T.recA.lock == nil)
		check("#1 Crochet de départ en erreur : base libérée", T.plotA ~= nil and T.plotA.owner == nil)
		check("#1 Crochet de départ en erreur : session retirée", T.hooks.session(T.pA) == nil)
		check("#1 Erreur journalisée ([Leave] Live.onLeave)", T.warned("[Leave] Live.onLeave"))
		-- #4 : sauvegarde SANS release arrivée après le départ (autosave lente) : aucun verrou reposé
		T.sA.data.coins = 4322
		T.Data.save(T.pA, T.sA.data)
		check("#4 Sauvegarde sans release après le départ : écrite SANS verrou", T.ds.data.P_76001.v.coins == 4322 and T.ds.data.P_76001.lock == nil)
	end

	-- #4 (témoin positif) et #8 : joueur présent
	T.pB, T.sB = T.load("FIAB", 76002)
	check("Joueur B chargé" .. T.errs(), T.sB ~= nil)
	if T.sB then
		T.Data.save(T.pB, T.sB.data)
		check("#4 Témoin : sauvegarde sans release d'un joueur présent : verrou posé", T.ds.data.P_76002.lock ~= nil)
		T.sB.battle = { st = { over = false }, floor = 0, deadline = 0 } -- état de combat corrompu : Battle.turn lève une erreur
		RT.step(2.5)
		check("#8 Tour par défaut en erreur : combat clos (s.battle vidé)", T.sB.battle == nil)
		check("#8 Erreur journalisée ([Battle])", T.warned("[Battle] tour par défaut"))
	end

	-- #2 : reconnexion rapide pendant l'attente du calendrier
	T.pC, T.sC = T.load("FIAC", 76003)
	check("Joueur C chargé" .. T.errs(), T.sC ~= nil)
	if T.sC then
		T.sC.data.coins = 9999
		T.sC.calBusy = true
		RT.removePlayer(T.pC)
		RT.step(0.5)
		T.pC2 = RT.addPlayer("FIAC", 76003, nil)
		RT.step(2)
		check("#2 Reconnexion pendant l'attente du départ : pas encore de session (le chargement attend la sauvegarde)", T.hooks.session(T.pC2) == nil)
		T.sC.calBusy = false
		T.sC2 = nil
		for _ = 1, 80 do
			RT.step(0.25)
			T.sC2 = T.hooks.session(T.pC2)
			if T.sC2 and T.sC2.baseLevel ~= nil then
				break
			end
		end
		check("#2 Reconnexion rapide : profil chargé APRÈS la sauvegarde de départ (aucun retour en arrière)" .. T.errs(), T.sC2 ~= nil and T.sC2.data.coins >= 9999)
	end

	-- #3 : départ pendant l'attente de UserOwnsGamePassAsync
	T.mps = rawget(RT.services.MarketplaceService, "__props")
	T.owns = T.mps.UserOwnsGamePassAsync
	T.mps.UserOwnsGamePassAsync = function()
		RT.task.wait(1)
		return false
	end
	T.pD = RT.addPlayer("FIAD", 76004, nil)
	T.sD = nil
	for _ = 1, 40 do
		RT.step(0.1)
		T.sD = T.hooks.session(T.pD)
		if T.sD then
			break
		end
	end
	check("#3 Session D posée (attente des passes en cours)", T.sD ~= nil and T.sD.baseLevel == nil)
	if T.sD then
		T.plotD = T.sD.plot
		RT.removePlayer(T.pD)
		RT.step(12)
		check("#3 Départ pendant l'attente réseau : arrivée arrêtée (base jamais construite)", T.sD.baseLevel == nil)
		check("#3 Départ pendant l'attente réseau : base libre, session retirée" .. T.errs(), T.plotD ~= nil and T.plotD.owner == nil and T.hooks.session(T.pD) == nil)
		check("#3 Départ pendant l'attente réseau : verrou libéré", T.ds.data.P_76004 ~= nil and T.ds.data.P_76004.lock == nil)
	end
	T.mps.UserOwnsGamePassAsync = T.owns
	check("Aucune erreur de script pendant la suite" .. T.errs(), #RT.errors == 0)
end
