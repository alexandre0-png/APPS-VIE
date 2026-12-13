--!nocheck
-- LOT 27 (retour de test Studio du propriétaire, décembre 2026) : début de partie, cinématiques, combat de PNJ, chien de Gus.
-- 1) pur : durée de lecture des messages (1,5 s + 0,06 s par caractère, 9 s au plus), mini-tutoriel du premier combat (3 étapes), plus d'événements de zone
--    en rotation (Config.EVENTS = Pluie de chance seule), textes .Text protégés contre nil dans Cinematics.client ;
-- 2) bout en bout (vrai Main.server.lua + Data.lua + scripts client Client et Cinematics) : profil neuf -> visite puis tutoriel, rien de donné pendant le
--    tutoriel (œuf de bienvenue après), postes de sécurité masqués sous leur niveau, aucune rotation d'événements, combat de PNJ sans équipe -> sélecteur
--    ouvert + mini-tutoriel, puis combat lancé ; prise par le chien de Gus -> coup visible, retour à la base, œuf GARDÉ (déposé si place libre, sinon porté).
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime }. Style : pas de `+=`, pas de `continue`, état dans une table.
-- Ne remplace pas un playtest Roblox Studio (aucun rendu).
return function(env)
	local check, suite, fs, luau, newRuntime = env.check, env.suite, env.fs, env.luau, env.newRuntime
	local T = {}
	local function load(path, name, environment)
		return luau.load(fs.readFile(path), { debugName = name, environment = environment })()
	end
	local color = { fromRGB = function(r, g, b)
		return { R = r / 255, G = g / 255, B = b / 255 }
	end }
	local Config = load("roblox/src/ReplicatedStorage/Config.lua", "Config", { Color3 = color })
	local Onb = load("roblox/src/ReplicatedStorage/Onboarding.lua", "Onboarding")
	local Kit = load("roblox/src/ReplicatedStorage/CinematicKit.lua", "CinematicKit")

	---------------------------------------------------------------- 1. Pur
	suite("Lot 27 : lisibilité des messages, mini-tutoriel de combat, événements de zone retirés, textes protégés")
	check("readSeconds : vide = 1,5 s ; 10 caractères = 2,1 s ; 300 caractères plafonnés à 9 s ; non-texte = 1,5 s",
		math.abs(Onb.readSeconds("") - 1.5) < 1e-9 and math.abs(Onb.readSeconds("abcdefghij") - 2.1) < 1e-9 and Onb.readSeconds(string.rep("a", 300)) == 9 and Onb.readSeconds(nil) == 1.5)
	check("readSeconds compte les caractères (UTF-8), pas les octets : « Aïe ! » = 5 caractères", math.abs(Onb.readSeconds("Aïe !") - (1.5 + 0.3)) < 1e-9)
	check("Mini-tutoriel de combat : 3 étapes (choisir, valider, combattre), identifiant fightTuto", #Onb.FIGHT_STEPS == 3 and Onb.FIGHT_STEPS[1].text:find("3 pets", 1, true) ~= nil
		and Onb.FIGHT_STEPS[2].text:find("Valide", 1, true) ~= nil and Onb.FIGHT_STEPS[3].text:find("Combattre", 1, true) ~= nil and Onb.FIGHT_TUTO_ID == "fightTuto")
	check("fightStep : pas d'avance sans pet ; 1 -> 2 dès un pet ; valider -> 3 ; Combattre ou Passer -> terminé (4) ; étape douteuse ramenée à 1",
		Onb.fightStep(1, 0, "pick") == 1 and Onb.fightStep(1, 1, "pick") == 2 and Onb.fightStep(1, 2, "next") == 2 and Onb.fightStep(2, 0, "validate") == 2
		and Onb.fightStep(2, 1, "validate") == 3 and Onb.fightStep(3, 1, "fight") == 4 and Onb.fightStep(1, 0, "skip") == 4 and Onb.fightStep("x", 3, "pick") == 2)
	T.keys = {}
	for _, e in ipairs(Config.EVENTS) do
		T.keys[#T.keys + 1] = e.key
	end
	check("Événements de zone retirés : Config.EVENTS = Pluie de chance seule (récompense de l'énigme), plus de délai de rotation", table.concat(T.keys, ",") == "luck" and Config.EVENT_GAP == nil)
	T.main = fs.readFile("roblox/src/ServerScriptService/Main.server.lua")
	T.cli = fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua")
	T.cine = fs.readFile("roblox/src/StarterPlayerScripts/Cinematics.client.lua")
	check("Serveur : plus de tirage d'événement au hasard, ni Marathon (x3), ni Ruée vers l'or, ni Biome Alien",
		T.main:find("Config.EVENTS[rng:NextInteger", 1, true) == nil and T.main:find('evKey() == "run"', 1, true) == nil and T.main:find('evKey() == "gold"', 1, true) == nil and T.main:find('evKey() == "alien"', 1, true) == nil)
	T.noText = false
	for _, plan in pairs(Kit.PLANS or {}) do
		for _, sh in ipairs(plan.shots or {}) do
			if sh.text == nil then
				T.noText = true
			end
		end
	end
	check("Cinématiques : un plan sans sous-titre existe (cause de « string expected, got nil ») et chaque .Text de la légende passe par safeText",
		T.noText and T.cine:find("caption.Text = safeText(shot.text)", 1, true) ~= nil and T.cine:find("caption.Text = shot.text", 1, true) == nil and T.cine:find('label.Text = A.title', 1, true) == nil)
	check("Notifications : une seule à la fois, durée = Onboarding.readSeconds (plus de 3,2 s fixes)", T.cli:find("toastVisible() < 1", 1, true) ~= nil and T.cli:find("Debris:AddItem(t, L15.Onboarding.readSeconds(msg))", 1, true) ~= nil)
	check("Studio : chemin de test ChipeTestIntro (visite puis tutoriel rejoués), réservé à Studio", T.cine:find('RunService:IsStudio() and workspace:GetAttribute("ChipeTestIntro") == true', 1, true) ~= nil)

	---------------------------------------------------------------- 2. Bout en bout
	suite("Lot 27 : bout en bout (profil neuf, rien donné pendant le tutoriel, combat de PNJ sans équipe, chien de Gus)")
	T.RT = newRuntime({ fs = fs, luau = luau, placeId = Config.Game.Places.game })
	if not T.RT then
		return
	end
	local RT = T.RT
	local main = RT.buildTree("roblox/src", false)
	local client = RT.buildClient("roblox/src")
	RT.task.spawn(function()
		RT.runScript(main)
	end)
	RT.step(1)
	local Shared = RT.services.ReplicatedStorage:FindFirstChild("Shared")
	local cfg = RT.require(Shared:FindFirstChild("Config"))
	if cfg.HATCH_3D then
		cfg.HATCH_3D.Enabled = false
	end
	local hooks = RT.require(RT.services.ServerScriptService:FindFirstChild("Builder")).lot7Hooks
	local RAction = RT.services.ReplicatedStorage:FindFirstChild("Remotes"):FindFirstChild("Action")
	local function errs()
		return #RT.errors == 0 and "" or (" : " .. tostring(RT.errors[1]))
	end
	local function act(p, a, arg)
		RT.fire(RAction, "OnServerEvent", p, a, arg)
		RT.step(0.15)
	end
	local function named(name)
		for _, o in ipairs(RT.all) do
			if rawget(o, "__props").Name == name then
				return o
			end
		end
		return nil
	end
	local function lastFired(name, p, from, pred)
		for i = #RT.fired, from or 1, -1 do
			local f = RT.fired[i]
			if f[1] == name and f[2] == p and (pred == nil or pred(f[3])) then
				return f[3], i
			end
		end
		return nil
	end
	local function notified(p, frag, from)
		return lastFired("Notify", p, from, function(m)
			return type(m) == "string" and m:find(frag, 1, true) ~= nil
		end) ~= nil
	end
	local function cineOn()
		local g = named("ChipeCine")
		return g ~= nil and rawget(g, "__props").Enabled == true
	end

	T.me = RT.addPlayer("Neuf", 27001, { from = "hub", partyId = "L27", size = 1, late = false })
	RT.setLocalPlayer(T.me)
	RT.step(2)
	local s = hooks.session(T.me)
	local d = s and s.data
	check("Profil neuf chargé : tutoriel actif (étape 1), visite jamais vue", d ~= nil and type(d.onb) == "table" and d.onb.step == 1 and d.cine.tour ~= true)
	if not d then
		return
	end
	for _, name in ipairs({ "Client", "Cinematics" }) do
		RT.task.spawn(function()
			RT.runScript(client[name])
		end)
	end
	RT.step(4)
	for _ = 1, 40 do
		if not cineOn() then
			RT.step(0.5)
		end
	end
	check("Profil neuf : la visite (cinématique de départ) démarre d'elle-même" .. errs(), cineOn() and d.cine.tour == true)
	RT.step(16) -- visite de 14 s jusqu'au bout
	check("Après la visite : caméra rendue, tutoriel toujours actif (étape 1 : chiper un œuf), dans cet ordre" .. errs(), not cineOn() and d.onb.step == 1 and d.onb.skip ~= true)
	RT.step(30) -- Config.WELCOME.delay = 20 s : dépassé
	check("Pendant le tutoriel : AUCUN œuf de bienvenue donné (ni drapeau wg, ni œuf dans la base)", d.wg ~= true and s.welcome == "wait")
	check("Pendant le tutoriel : calendrier non débloqué", d.cal.start == 0)
	check("Aucune rotation d'événement de zone (aucun EventKey après 60 s)", RT.services.Workspace:GetAttribute("EventKey") == nil)
	T.post = s.plot and s.plot.security
	T.pr = function(key)
		local post = T.post and T.post:FindFirstChild("SecPost_" .. key)
		return post and post:FindFirstChildOfClass("ProximityPrompt"), post
	end
	T.prL, T.postL = T.pr("laser")
	T.prA, T.postA = T.pr("alarm")
	T.prC = T.pr("camera")
	check("Base niveau 1 : postes Lasers / Caméra sans invite ni panneau (niveau non atteint), Alarme disponible (invite à 6 studs)",
		T.prL ~= nil and T.prL.Enabled == false and T.postL:FindFirstChild("Label") == nil and T.prC ~= nil and T.prC.Enabled == false
		and T.prA ~= nil and T.prA.Enabled == true and T.prA.MaxActivationDistance == 6 and T.postA:FindFirstChild("Label") ~= nil)
	act(T.me, "onbSkip")
	RT.step(4)
	check("Tutoriel passé : l'œuf de bienvenue arrive alors (une fois)" .. errs(), d.onb.skip == true and d.wg == true and s.welcome == "offered")

	-- Combat de PNJ sans équipe : sélecteur ouvert (needTeam) + mini-tutoriel, puis combat lancé une fois l'équipe choisie
	for i = 1, cfg.SLOTS_MAX do
		d.slots[i] = false
	end
	d.slots[1] = { k = "p", p = 4, s = 2, m = 1 }
	d.slots[2] = { k = "p", p = 5, s = 2, m = 1 }
	d.battle.team = {}
	d.played = 99999
	d.npc.nextAt, d.npc.off = 0, false
	local root = T.me.Character and T.me.Character:FindFirstChild("HumanoidRootPart")
	if root then
		rawget(root, "__props").Position = RT.vec(0, 3, 30)
	end
	s.npcStart = 1700000000 + math.floor(RT.now) - 9 * 60
	s.carry = {}
	T.n0 = #RT.fired + 1
	RT.step(6)
	T.offer = lastFired("Npc", T.me, T.n0, function(m)
		return type(m) == "table" and m.k == "offer"
	end)
	check("Rencontre de PNJ proposée (combat)", T.offer ~= nil and (T.offer.kind == "fight" or T.offer.kind == "champion"))
	if T.offer then
		T.n1 = #RT.fired + 1
		act(T.me, "npcAnswer", { id = T.offer.id, action = "accept" })
		RT.step(0.5)
		T.need = lastFired("Npc", T.me, T.n1, function(m)
			return type(m) == "table" and m.k == "needTeam"
		end)
		T.said = lastFired("Npc", T.me, T.n1, function(m)
			return type(m) == "table" and m.k == "said"
		end)
		check("« Combattre » sans équipe : pas de combat, message clair (« Choisis d'abord ton équipe ») et demande d'ouverture du sélecteur pour CETTE offre" .. errs(),
			s.battle == nil and T.need ~= nil and T.need.id == T.offer.id and T.said ~= nil and T.said.text:find("Choisis d'abord ton équipe", 1, true) ~= nil)
		T.panel = named("ArenaPanel")
		T.tuto = named("FightTuto")
		check("Client : sélecteur d'équipe ouvert (« Combat : » + nom du PNJ) et mini-tutoriel étape 1/3 affiché" .. errs(),
			T.panel ~= nil and rawget(T.panel, "__props").Visible == true and T.tuto ~= nil and rawget(T.tuto, "__props").Visible == true and tostring(rawget(T.tuto:FindFirstChild("Text"), "__props").Text):find("1/3", 1, true) ~= nil)
		act(T.me, "setTeam", { 1, 2 })
		act(T.me, "npcAnswer", { id = T.offer.id, action = "accept" })
		check("Équipe choisie : le même bouton relance l'offre, le combat démarre" .. errs(), s.battle ~= nil and s.battle.npc ~= nil)
		act(T.me, "battleQuit")
		RT.step(1)
	end
	act(T.me, "cineSeen", "fightTuto")
	check("Mini-tutoriel de combat mémorisé (cine.fightTuto), clé inconnue toujours refusée", d.cine.fightTuto == true and (function()
		act(T.me, "cineSeen", "nimporte")
		return d.cine.nimporte == nil
	end)())

	-- Chien de Gus : coup visible, retour à la base, œuf GARDÉ (déposé si place libre)
	local gx, gz = cfg.rivalCenter(1)
	T.catch = function()
		local from = #RT.fired + 1
		for _ = 1, 160 do
			if notified(T.me, "t'a attrapé", from) then
				return true
			end
			local r = T.me.Character and T.me.Character:FindFirstChild("HumanoidRootPart")
			if r and #s.carry > 0 then
				rawget(r, "__props").Position = RT.vec(gx + 6, 3, gz)
			end
			RT.step(0.25)
		end
		return false
	end
	for i = 1, cfg.SLOTS_MAX do
		d.slots[i] = false
	end
	d.slots[1] = { k = "p", p = 4, s = 2, m = 1 }
	T.bite0 = T.me:GetAttribute("GuardBite") or 0
	s.gentleUntil = 0
	s.carry = { { t = 1, rem = 30, rival = 1, terr = cfg.TERR and next(cfg.TERR) or nil, og = "g" } }
	T.caught = T.catch()
	RT.step(2)
	T.eggs = 0
	for i = 1, cfg.SLOTS_MAX do
		if type(d.slots[i]) == "table" and d.slots[i].k == "e" and d.slots[i].t == 1 then
			T.eggs = T.eggs + 1
		end
	end
	check("Prise par le chien de Gus : coup visible (attribut GuardBite, « Aïe ! »), aucun pv perdu" .. errs(), T.caught and (T.me:GetAttribute("GuardBite") or 0) > T.bite0 and notified(T.me, "Aïe", 1) and T.me:GetAttribute("Hp") == cfg.GUARD.maxHp)
	check("Retour à la base en GARDANT l'œuf : déposé dans un emplacement libre par le dépôt normal (un seul, pas de copie)", T.caught and #s.carry == 0 and T.eggs == 1)
	-- base pleine : l'œuf reste porté
	for i = 1, cfg.SLOTS_MAX do
		d.slots[i] = { k = "p", p = 4, s = 2, m = 1 }
	end
	RT.step(7) -- répit de Gus (6 s)
	s.gentleUntil = 0
	s.carry = { { t = 1, rem = 30, rival = 1, og = "g" } }
	T.caught2 = T.catch()
	RT.step(2)
	check("Base pleine : après la prise, l'œuf reste PORTÉ (ni perdu, ni rendu au nid)" .. errs(), T.caught2 and #s.carry == 1)
	check("Fin du scénario sans erreur" .. errs(), #RT.errors == 0)
end
