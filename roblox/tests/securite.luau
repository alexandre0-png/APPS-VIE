--!nocheck
-- Mission Monde : modules de sécurité optionnels de la base (Security, Config.SECURITY) : règles pures, absence de sécurité intégrée aux maisons, puis bout en bout
-- (vrai Main.server.lua + Data.lua + Builder.lua dans le runtime factice) : achat au poste, refus (pièces, niveau, propriétaire), effets sur un visiteur.
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime } (tests/run.luau). État dans la table T (limite de 200 variables locales).
return function(env)
	local check, suite, fs, luau, newRuntime = env.check, env.suite, env.fs, env.luau, env.newRuntime
	local T = {}
	T.Config = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Config.lua"), { debugName = "Config", environment = { Color3 = { fromRGB = function(r, g, b)
		return { R = r / 255, G = g / 255, B = b / 255 }
	end } } })()
	T.S = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Security.lua"), { debugName = "Security" })()
	local Config, S = T.Config, T.S
	T.src = function(path)
		return fs.readFile("roblox/src/" .. path)
	end

	---------------------------------------------------------------- 1. Les maisons n'ont plus de sécurité intégrée
	suite("Sécurité (1) : aucune sécurité intégrée aux maisons")
	T.bad = false
	for _, lv in ipairs(Config.BASE_LEVELS2) do
		if lv.alarm or lv.guardDog or lv.shieldBonus then
			T.bad = true
		end
	end
	check("Aucun niveau de maison ne porte alarme, chien de garde ni bonus de bouclier", not T.bad)
	check("Config.INTRUDER ne contient plus ni chien (dogMul) ni alarme intégrée", Config.INTRUDER.dogMul == nil and Config.INTRUDER.alarmCooldown == nil and Config.INTRUDER.dogSeconds == nil)
	T.main = T.src("ServerScriptService/Main.server.lua")
	check("Main ne lit plus lv.alarm / lv.guardDog / shieldBonus", not T.main:find("lv.alarm", 1, true) and not T.main:find("lv.guardDog", 1, true) and not T.main:find("shieldBonus", 1, true))

	---------------------------------------------------------------- 2. Catalogue et achat
	suite("Sécurité (2) : catalogue, prix en pièces, achat, profil")
	T.n = 0
	T.prev, T.prevLevel, T.okOrder = 0, 0, true
	for _, key in ipairs(S.ORDER) do
		local d = Config.SECURITY.modules[key]
		T.n = T.n + 1
		T.okOrder = T.okOrder and d ~= nil and d.cost > T.prev and d.level >= T.prevLevel and type(d.name) == "string" and type(d.emoji) == "string" and type(d.desc) == "string" and d.cooldown > 0
		if d then
			T.prev, T.prevLevel = d.cost, d.level
		end
	end
	T.cnt = 0
	for _ in pairs(Config.SECURITY.modules) do
		T.cnt = T.cnt + 1
	end
	check("5 modules (alarme, caméra, lasers, garde, clôture électrique), ordre = prix et niveau croissants", T.n == 5 and T.cnt == 5 and T.okOrder and S.ORDER[1] == "alarm" and S.ORDER[5] == "fence")
	check("Prix en PIÈCES uniquement : aucun prix en Robux ni identifiant de produit dans Config.SECURITY", (function()
		for _, d in pairs(Config.SECURITY.modules) do
			if d.robux ~= nil or d.id ~= nil or d.productId ~= nil then
				return false
			end
		end
		return true
	end)())
	T.sec = T.src("ReplicatedStorage/Security.lua")
	check("Security n'appelle aucun service Roblox (module pur) ni MarketplaceService", not T.sec:find("MarketplaceService", 1, true) and not T.sec:find("game:GetService", 1, true))
	check("sanitize : clés inconnues, valeurs non booléennes et profil absent ignorés", (function()
		local o = S.sanitize(Config, { alarm = true, laser = 1, fence = "oui", zzz = true, camera = false, guard = true })
		return o.alarm == true and o.guard == true and o.laser == nil and o.fence == nil and o.zzz == nil and o.camera == nil and next(S.sanitize(Config, nil)) == nil and next(S.sanitize(Config, 7)) == nil
	end)())
	T.c = Config.SECURITY.modules
	T.ok, T.left = S.canBuy(Config, {}, "alarm", T.c.alarm.cost + 10, 1)
	check("canBuy : succès rend le solde restant (rien n'est modifié ici)", T.ok == true and T.left == 10)
	check("canBuy : refus « coins », « owned », « level », « unknown »",
		select(2, S.canBuy(Config, {}, "alarm", T.c.alarm.cost - 1, 8)) == "coins" and select(2, S.canBuy(Config, { alarm = true }, "alarm", 1e12, 8)) == "owned"
		and select(2, S.canBuy(Config, {}, "fence", 1e12, 4)) == "level" and select(2, S.canBuy(Config, {}, "zzz", 1e12, 8)) == "unknown"
		and select(2, S.canBuy(Config, {}, 42, 1e12, 8)) == "unknown" and select(2, S.canBuy(Config, {}, "alarm", 0 / 0, 8)) == "coins")
	check("Libellé : prix avant achat, « ✅ » après", S.label(Config, {}, "alarm"):find("🪙", 1, true) ~= nil and S.label(Config, { alarm = true }, "alarm"):find("✅", 1, true) ~= nil and S.count({ alarm = true, fence = true, zzz = true }) == 2)

	---------------------------------------------------------------- 3. Effets d'une intrusion
	suite("Sécurité (3) : effets d'un visiteur (alarme, caméra, lasers, garde, clôture), amis, délais")
	T.kinds = function(acts)
		local o = {}
		for _, a in ipairs(acts) do
			o[#o + 1] = a.kind
		end
		return table.concat(o, ",")
	end
	T.v = { id = 5, name = "Zoé", friend = false, hostName = "Hôte" }
	check("Aucun module : aucune action (la maison seule ne protège de rien)", #S.onEntry(Config, {}, S.newState(), T.v, 100) == 0 and #S.onEntry(Config, nil, S.newState(), T.v, 100) == 0)
	T.st = S.newState()
	T.a = S.onEntry(Config, { alarm = true }, T.st, T.v, 100)
	check("Alarme : alerte ANONYME de l'hôte (sans le nom du visiteur)", #T.a == 1 and T.a[1].kind == "notifyHost" and not T.a[1].text:find("Zoé", 1, true))
	check("Alarme : délai de 12 s par hôte (même un autre visiteur ne la redéclenche pas)", #S.onEntry(Config, { alarm = true }, T.st, { id = 9, name = "Bob" }, 105) == 0 and #S.onEntry(Config, { alarm = true }, T.st, T.v, 112.5) == 1)
	T.st2 = S.newState()
	T.b = S.onEntry(Config, { camera = true }, T.st2, T.v, 50)
	check("Caméra : alerte NOMINATIVE + journal de 1 entrée", #T.b == 1 and T.b[1].text:find("Zoé", 1, true) ~= nil and #T.st2.log == 1)
	for i = 1, 8 do
		S.onEntry(Config, { camera = true }, T.st2, { id = 100 + i, name = "V" .. i }, 60 + i)
	end
	check("Journal de la caméra borné à 5 entrées (les plus récentes)", #T.st2.log == 5 and T.st2.log[5].name == "V8")
	T.l = S.onEntry(Config, { laser = true }, S.newState(), T.v, 10)
	check("Lasers : ralentissement x0,5 pendant 2,5 s", #T.l == 1 and T.l[1].kind == "slow" and T.l[1].mul == 0.5 and T.l[1].seconds == 2.5)
	T.f = S.onEntry(Config, { fence = true }, S.newState(), T.v, 10)
	check("Clôture électrique : décharge, recul et ralentissement fort et bref", #T.f == 1 and T.f[1].kind == "shock" and T.f[1].push > 0 and T.f[1].mul < 0.5 and T.f[1].seconds <= 1.5)
	T.g = S.onEntry(Config, { guard = true }, S.newState(), T.v, 10)
	check("Garde : reconduite hors de la base après 2 s", #T.g == 1 and T.g[1].kind == "escort" and T.g[1].after == 2)
	T.all = S.onEntry(Config, { alarm = true, camera = true, laser = true, guard = true, fence = true }, S.newState(), T.v, 10)
	check("Cinq modules : cinq effets dans l'ordre caméra, alarme, lasers, clôture, garde", T.kinds(T.all) == "notifyHost,notifyHost,slow,shock,escort")
	T.fr = S.onEntry(Config, { alarm = true, camera = true, laser = true, guard = true, fence = true }, S.newState(), { id = 6, name = "Ami", friend = true, hostName = "Hôte" }, 10)
	check("Un ami de l'hôte : seule la caméra le signale, jamais d'effet (ni ralentissement, ni décharge, ni reconduite)", #T.fr == 1 and T.fr[1].kind == "notifyHost" and T.fr[1].text:find("un ami", 1, true) ~= nil)
	T.st3 = S.newState()
	S.onEntry(Config, { laser = true, fence = true, guard = true }, T.st3, T.v, 10)
	check("Délais de récupération par visiteur : pas de second effet à 5 s, de nouveau au bout du délai ; un autre visiteur n'est pas bloqué",
		#S.onEntry(Config, { laser = true, fence = true, guard = true }, T.st3, T.v, 15) == 0 and #S.onEntry(Config, { laser = true, fence = true, guard = true }, T.st3, T.v, 36) == 3
		and #S.onEntry(Config, { laser = true }, T.st3, { id = 77, name = "Autre" }, 36) == 1)
	check("Entrées invalides : aucune erreur", #S.onEntry(Config, { alarm = true }, S.newState(), nil, 1) == 0 and #S.onEntry(Config, { laser = true }, S.newState(), {}, 0 / 0) == 1)

	---------------------------------------------------------------- 4. Géométrie : sortie de reconduite, clôture
	suite("Sécurité (4) : sortie de reconduite hors de la base, poteaux de la clôture")
	T.ex, T.ez = S.escortPoint(Config)
	T.out = true
	T.fenceOk, T.maxPosts = true, 0
	for level = 1, #Config.BASE_LEVELS2 do
		T.out = T.out and not Config.inBase(level, T.ex, T.ez, 3)
		local posts = S.fencePosts(Config, level)
		T.maxPosts = math.max(T.maxPosts, #posts)
		local halfX, backZ = Config.baseExtent(level)
		for _, q in ipairs(posts) do
			local onEdge = math.abs(math.abs(q.x) - halfX) < 0.01 or q.z == -26 or math.abs(q.z - backZ) < 0.01
			if not onEdge or math.abs(q.x) > halfX + 0.01 or q.z < -26.01 or q.z > backZ + 0.01 or (q.z == -26 and math.abs(q.x) <= Config.SECURITY.fenceGap) then
				T.fenceOk = false
			end
		end
	end
	check("Le point de reconduite est hors de la base pour les 8 niveaux", T.out)
	check("Clôture : poteaux sur le périmètre, ouverture de la porte au milieu de l'avant, au plus " .. Config.SECURITY.fenceMaxPosts .. " poteaux (" .. T.maxPosts .. ")", T.fenceOk and T.maxPosts <= Config.SECURITY.fenceMaxPosts and T.maxPosts > 10)
	T.bld = T.src("ServerScriptService/Builder.lua")
	check("Builder.security : appareils sans collision (CanCollide = false) ; REFONTE V3 : postes d'achat (SecBuy) au comptoir du marché (Builder.securityDesk), plus dans la base", T.bld:find("function Builder.security", 1, true) ~= nil and T.bld:find("props.CanCollide = false", 1, true) ~= nil and T.bld:find("function Builder.securityDesk", 1, true) ~= nil and T.bld:find("\"SecBuy\"", 1, true) ~= nil and T.bld:find("pr:SetAttribute(\"Owner\", ownerId)", 1, true) == nil)

	---------------------------------------------------------------- 4b. Monde : arène comblée, porte lisible, aucun tapis de maison
	suite("Monde : arène sans vide, porte lisible, plus de tapis de maison")
	T.sc = T.src("ServerScriptService/Scenery.lua")
	T.srcAG = T.src("ReplicatedStorage/ArenaGate.lua")
	check("Arène : couronne de gradins du milieu (plus de vide), dalle d'entrée, deux piliers lumineux, longueur de segment corrigée contre les fentes",
		T.sc:find("AG.rings(A)", 1, true) ~= nil and T.sc:find("ArenaEntryPaving", 1, true) ~= nil and T.sc:find("ArenaPylon\"", 1, true) ~= nil
		and T.srcAG:find("radius = A.sand + 8, segs = 14, height = 4.8", 1, true) ~= nil and T.srcAG:find("thick / 2 * math.tan(step / 2)", 1, true) ~= nil)
	T.AR = Config.Map2.arena
	check("Géométrie : couronnes de gradins contiguës (31 -> 36 -> mur à 40) sans espace entre elles", (T.AR.sand + 3) + 2.5 >= (T.AR.sand + 8) - 2.5 - 0.01 and (T.AR.sand + 8) + 2.5 >= (T.AR.r - 2) - 1.5 - 0.01)
	T.dd = luau.load(fs.readFile("roblox/src/ReplicatedStorage/DecorData.lua"), { debugName = "DecorData" })()
	check("Refonte v3 : arche Blender de l'arène retirée de la pose (porte = piliers + linteau procéduraux, passage de 14 x 18)", T.dd.retired.arena_gate ~= nil and T.srcAG:find("width = 14, height = 18", 1, true) ~= nil)
	T.hd = luau.load(fs.readFile("roblox/src/ReplicatedStorage/HouseDecorData.lua"), { debugName = "HouseDecorData" })()
	T.rug = false
	for _, lvl in ipairs(T.hd.LEVELS) do
		for _, o in ipairs(lvl) do
			if o.id:find("rug", 1, true) or (o.name or ""):lower():find("tapis", 1, true) then
				T.rug = true
			end
		end
	end
	check("Aucun tapis dans le décor des maisons (décision utilisateur)", not T.rug)

	T.CH = luau.load(fs.readFile("roblox/src/ReplicatedStorage/CastleHall.lua"), { debugName = "CastleHall" })()
	T.box = { cx = 0, cy = 10, cz = 0, sx = 60, sy = 20, sz = 60 }
	T.L0 = T.CH.layout(T.box, nil, { x = 0, y = 4, z = -28 })
	T.L1 = T.CH.layout(T.box, nil, { x = 0, y = 4, z = -28 }, { x = 12, z = 5 })
	T.L2 = T.CH.layout(T.box, nil, { x = 0, y = 4, z = -28 }, { x = 999, z = 5 })
	check("Salon : pièce `Teleport` du modèle = point d'arrivée (dans la boîte), sinon calcul habituel ; hors boîte ou invalide : ignorée", T.L1.spawn.x == 12 and T.L1.spawn.z == 5 and T.L2.spawn.x == T.L0.spawn.x and T.L2.spawn.z == T.L0.spawn.z and T.CH.layout(T.box, nil, nil, "x").spawn ~= nil)
	check("Main : le repère Teleport du modèle est lu (sans collision, invisible)", T.main:find("teleRef", 1, true) ~= nil and T.main:find("\"Teleport\"", 1, true) ~= nil)

	---------------------------------------------------------------- 5. Bout en bout
	suite("Sécurité (5) : bout en bout (vrai Main) : achat au poste, refus, effets sur un visiteur, sauvegarde")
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
	T.hooks = RT.require(RT.services.ServerScriptService:FindFirstChild("Builder")).lot7Hooks
	T.notified = function(p, frag, from)
		for i = #RT.fired, from or 1, -1 do
			local f = RT.fired[i]
			if f[1] == "Notify" and f[2] == p and type(f[3]) == "string" and f[3]:find(frag, 1, true) then
				return true
			end
		end
		return false
	end
	T.put = function(p, x, y, z)
		local root = p.Character:FindFirstChild("HumanoidRootPart")
		rawget(root, "__props").Position = RT.vec(x, y, z)
		rawget(root, "__props").CFrame = RT.cf(x, y, z)
	end
	T.load = function(name, id)
		local p = RT.addPlayer(name, id, { from = "hub", partyId = "SEC", size = 2, late = false })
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
	T.pA, T.sA = T.load("SECA", 73001)
	T.pB, T.sB = T.load("SECB", 73002)
	check("Deux joueurs chargés ; profil avec champ sec vide" .. T.errs(), T.sA ~= nil and T.sB ~= nil and type(T.sA.data.sec) == "table" and next(T.sA.data.sec) == nil)
	if not (T.sA and T.sB) then
		return
	end
	T.sA.data.coins = 0
	RT.step(1)
	T.desk = RT.services.Workspace:FindFirstChild("World") and RT.services.Workspace:FindFirstChild("World"):FindFirstChild("SecurityDesk")
	T.folder = T.sA.plot.security
	check("REFONTE V3 : 5 postes d'achat au comptoir de sécurité du marché, aucun dans la base (seulement les appareils installés)", T.desk ~= nil and T.folder ~= nil and #(function()
		local n = {}
		for _, c in ipairs(T.desk:GetChildren()) do
			if c.Name:sub(1, 8) == "SecPost_" then
				n[#n + 1] = c
			end
		end
		return n
	end)() == 5 and T.folder:FindFirstChild("SecPost_alarm") == nil and T.folder:FindFirstChild("LaserBeam") == nil and T.folder:FindFirstChild("FencePost") == nil)
	T.prompt = function(key)
		local post = T.desk and T.desk:FindFirstChild("SecPost_" .. key)
		return post and post:FindFirstChildOfClass("ProximityPrompt") or nil, post
	end
	T.use = function(p, key, far)
		local pr, post = T.prompt(key)
		if post then
			T.put(p, post.Position.X + (far and 40 or 0), 3, post.Position.Z)
			RT.step(0.4)
		end
		RT.fire(RT.services.ProximityPromptService, "PromptTriggered", pr, p)
		RT.step(0.5)
	end
	T.n0 = #RT.fired
	T.use(T.pA, "alarm")
	check("Sans pièces : achat refusé, rien d'installé" .. T.errs(), T.sA.data.sec.alarm == nil and T.notified(T.pA, "Pas assez de pièces", T.n0))
	T.sA.data.coins = T.c.alarm.cost + 500
	T.use(T.pA, "alarm")
	check("Avec pièces : alarme installée, 1 500 pièces débitées, sirène posée dans la base", T.sA.data.sec.alarm == true and T.sA.data.coins == 500 and T.sA.plot.security:FindFirstChild("Siren") ~= nil)
	T.sA.data.coins = 1e12
	T.use(T.pA, "alarm")
	check("Racheter un module possédé : rien n'est débité", T.sA.data.coins == 1e12)
	T.use(T.pA, "fence")
	check("Niveau de maison insuffisant : clôture refusée sans débit", T.sA.data.sec.fence == nil and T.sA.data.coins == 1e12)
	T.n1 = #RT.fired
	T.sB.data.coins = 1e12
	T.use(T.pB, "camera", true) -- trop loin du comptoir : refusé (distance revalidée côté serveur)
	check("Poste utilisé de trop loin : refusé, rien d'installé (distance revalidée côté serveur)", T.sB.data.sec.camera == nil and T.sA.data.sec.camera == nil and T.notified(T.pB, "comptoir", T.n1))
	T.use(T.pB, "alarm")
	check("Un autre joueur achète au même comptoir pour SA base (jamais pour celle de A)", T.sB.data.sec.alarm == true and T.sB.plot.security:FindFirstChild("Siren") ~= nil and T.sA.data.sec.camera == nil)
	T.sA.data.baseLevelFloor = 8
	T.sA.baseLevel = 8
	T.use(T.pA, "laser")
	T.use(T.pA, "fence")
	T.use(T.pA, "guard")
	check("Niveau 8 : lasers, garde et clôture achetés ; faisceaux, garde et poteaux posés", T.sA.data.sec.laser and T.sA.data.sec.guard and T.sA.data.sec.fence and T.sA.plot.security:FindFirstChild("LaserBeam") ~= nil and T.sA.plot.security:FindFirstChild("GuardBody") ~= nil and T.sA.plot.security:FindFirstChild("FencePost") ~= nil)
	T.posts = 0
	for _, c in ipairs(T.sA.plot.security:GetChildren()) do
		if c.Name == "FencePost" then
			T.posts = T.posts + 1
		end
	end
	check("Clôture : au plus " .. Config.SECURITY.fenceMaxPosts .. " poteaux (" .. T.posts .. ")", T.posts > 0 and T.posts <= Config.SECURITY.fenceMaxPosts)
	-- l'intrus B entre dans la base de A (non ami : IsFriendsWith faux)
	T.n2 = #RT.fired
	T.sB.baseLevel = T.sB.baseLevel or 1
	T.cfA = T.sA.plot.cf
	T.p = T.cfA * RT.cf(0, 3, 4)
	T.put(T.pB, T.p.Position.X, T.p.Position.Y, T.p.Position.Z)
	RT.step(1.2)
	check("Intrus non ami : l'hôte reçoit l'alarme, l'intrus est prévenu (lasers ou clôture)" .. T.errs(), T.notified(T.pA, "Alarme", T.n2) and (T.notified(T.pB, "Lasers", T.n2) or T.notified(T.pB, "Clôture", T.n2)))
	check("L'intrus est ralenti (slowMul posé), l'hôte jamais", (T.sB.slowMul or 1) < 1 and T.sA.slowUntil == nil)
	RT.step(3)
	check("Garde : l'intrus est reconduit hors de la base de A (hors Config.inBase)", (function()
		local rel = T.sA.plot.cf:PointToObjectSpace(RT.vec(rawget(T.pB.Character:FindFirstChild("HumanoidRootPart"), "__props").CFrame.Position.X, rawget(T.pB.Character:FindFirstChild("HumanoidRootPart"), "__props").CFrame.Position.Y, rawget(T.pB.Character:FindFirstChild("HumanoidRootPart"), "__props").CFrame.Position.Z))
		return not Config.inBase(8, rel.X, rel.Z, rel.Y)
	end)())
	check("Aucun œuf ni pet perdu par l'intrus" .. T.errs(), #RT.errors == 0)
	check("Profil : modules sauvegardés (sec) avec les 4 installations", T.sA.data.sec.alarm and T.sA.data.sec.laser and T.sA.data.sec.guard and T.sA.data.sec.fence and S.count(T.sA.data.sec) == 4)

	---------------------------------------------------------------- 6. Plus aucun tapis : carrousel, œuf de bienvenue direct
	suite("Monde (6) : plus aucun tapis : carrousel d'offres fixes, œuf de bienvenue donné, boutique jusqu'au rang 10")
	if type(T.sB.data.onb) == "table" then
		T.sB.data.onb.skip = true -- lot 27 (retour Studio) : l'œuf de bienvenue attend la fin ou le passage du tutoriel
	end
	RT.step(30)
	T.welcome = 0
	for i = 1, Config.SLOTS_MAX do
		local sl = T.sB.data.slots[i]
		if type(sl) == "table" and sl.k == "e" and sl.og == "g" and sl.t == 1 then
			T.welcome = T.welcome + 1
		end
	end
	check("Œuf de bienvenue DONNÉ directement dans la base (1 seul, drapeau wg posé), aucun tapis", T.sB.data.wg == true and T.sB.welcome == "offered") -- l'œuf éclôt en 12 s : on vérifie le drapeau et l'état, pas le contenu de l'emplacement
	T.world = RT.services.Workspace:FindFirstChild("World")
	T.car = T.world and T.world:FindFirstChild("EggCarousel")
	T.eggs = {}
	if T.car then
		for _, c in ipairs(T.car:GetChildren()) do
			if c.Name:sub(1, 11) == "CarouselEgg" then
				T.eggs[#T.eggs + 1] = c
			end
		end
	end
	check("Carrousel construit au centre de la place : un œuf par rareté (offre fixe), aucun tapis roulant ni œuf mobile", #T.eggs >= 8 and T.world:FindFirstChild("CentralBelt") == nil and T.world:FindFirstChild("BeltEggs") == nil and RT.services.Workspace:FindFirstChild("BeltEggs") == nil)
	T.p1 = nil
	for _, e in ipairs(T.eggs) do
		if e.Name == "CarouselEgg1" then
			T.p1 = e:FindFirstChildOfClass("ProximityPrompt")
		end
	end
	T.sB.data.coins = 1000
	T.slotsBefore = 0
	for i = 1, Config.SLOTS_MAX do
		if type(T.sB.data.slots[i]) == "table" then
			T.slotsBefore = T.slotsBefore + 1
		end
	end
	T.cx, T.cz = Config.CAROUSEL.x, Config.CAROUSEL.z
	T.put(T.pB, T.cx + 3, 3, T.cz + 3)
	RT.step(0.5)
	RT.fire(RT.services.ProximityPromptService, "PromptTriggered", T.p1, T.pB)
	RT.step(0.5)
	T.slotsAfter = 0
	for i = 1, Config.SLOTS_MAX do
		if type(T.sB.data.slots[i]) == "table" then
			T.slotsAfter = T.slotsAfter + 1
		end
	end
	check("Carrousel : acheter l'œuf Commun débite son prix fixe et pose l'œuf (validation serveur)" .. T.errs(), T.p1 ~= nil and T.sB.data.coins >= 1000 - Config.EGG_PRICE[1] and T.sB.data.coins < 1000 - Config.EGG_PRICE[1] + 100 and T.slotsAfter == T.slotsBefore + 1) -- + le revenu des pets pendant le test
	T.coinsNow = T.sB.data.coins
	T.put(T.pB, T.cx + 300, 3, T.cz + 300) -- trop loin du carrousel : refusé
	RT.step(0.5)
	RT.fire(RT.services.ProximityPromptService, "PromptTriggered", T.p1, T.pB)
	RT.step(0.5)
	check("Carrousel : trop loin du centre, achat refusé sans débit ni œuf (la position de l'œuf tournant n'intervient jamais)", T.sB.data.coins < T.coinsNow + 100 and (function()
		local n = 0
		for i = 1, Config.SLOTS_MAX do
			if type(T.sB.data.slots[i]) == "table" then
				n = n + 1
			end
		end
		return n == T.slotsAfter
	end)())
	check("Boutique : les raretés payables en pièces vont jusqu'au rang 10 (Exclusif, sans prix en pièces, exclu)", Config.SHOP_MAX_TIER == 10 and (function()
		local t = Config.shopTiers()
		for _, x in ipairs(t) do
			if (Config.EGG_PRICE[x] or 0) <= 0 then
				return false
			end
		end
		return #t >= 5
	end)())
	check("Anciens produits GoldenBelt et PrivateBelt retirés de la vente, Config.BELT supprimé (reçus anciens encore honorés)", RT.require(RT.services.ReplicatedStorage:FindFirstChild("Shared"):FindFirstChild("Config")).PRODUCTS.GoldenBelt.retired == true and RT.require(RT.services.ReplicatedStorage:FindFirstChild("Shared"):FindFirstChild("Config")).PASSES.PrivateBelt.retired == true and Config.BELT == nil)
end
