--!nocheck
-- LOT 24 : tests de la VISITE GUIDÉE des 10 lieux (TourPlan + Cinematics.client) et des INFOBULLES (TooltipsData + Tooltips.client).
-- 1) plan pur : 10 prises dans l'ordre, positions dérivées des vrais repères (Config.Map2, TERR, CAROUSEL, MapGeo, base), replis si un repère manque,
--    sous-titres courts, conditions de lecture (une fois par profil, profil corrompu, jamais en combat / château / danger) ;
-- 2) infobulles pures : textes courts sans emoji de créature, icônes PNG connues, reconnaissance par nom et par début de texte, placement dans l'écran ;
-- 3) bout en bout dans le runtime factice (vrai Main.server.lua + Data.lua + vrais scripts client Client, Cinematics, Tooltips) : lecture à la première
--    arrivée, mémorisation serveur dès le démarrage, bouton Passer (>= 44 px), caméra restituée (passage, mort, combat), rejouable depuis le menu,
--    profil corrompu assaini, pas de seconde lecture après reconnexion.
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime }. Style : pas de `+=`, pas de `continue`, état dans une table.
-- Ne remplace pas un playtest Roblox Studio (aucun rendu : on ne voit pas l'image filmée).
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
	local MG = load("roblox/src/ReplicatedStorage/MapGeo.lua", "MapGeo")
	local TP = load("roblox/src/ReplicatedStorage/TourPlan.lua", "TourPlan")
	local TD = load("roblox/src/ReplicatedStorage/TooltipsData.lua", "TooltipsData")
	local G = MG.new(Config)
	local function near(a, b, eps)
		return math.abs(a - b) <= (eps or 1e-6)
	end

	---------------------------------------------------------------- 1. Plan pur
	suite("Lot 24 (refonte) : visite guidée, plan pur (4 lieux en 14 s, repères réels, replis ; enclos sauvage retiré le 2026-12-17)")
	T.base = { x = 0, y = 1, z = -140, fx = 0, fz = 1 } -- base 1 : façade vers la place (+Z)
	T.plan = TP.build(Config, G, T.base)
	T.ok, T.why = TP.check(T.plan)
	check("4 prises valides dans l'ordre base, boutique, zones sauvages, arène (" .. T.why .. ")", T.ok and #T.plan.shots == 4)
	T.keys = {}
	for _, s in ipairs(T.plan.shots) do
		T.keys[#T.keys + 1] = s.key
	end
	check("Les 4 lieux essentiels sont présents ; les 5 autres restent calculés (plan.extra) sans être filmés ; plus aucune prise de l'enclos sauvage", table.concat(T.keys, ",") == "base,shop,wild,arena"
		and T.plan.extra.pen == nil and TP.PLACES.pen == nil and T.plan.extra.house ~= nil and T.plan.extra.sell ~= nil and T.plan.extra.upgrades ~= nil and T.plan.extra.eggs ~= nil and T.plan.extra.kiosk ~= nil)
	T.total = 0
	for _, s in ipairs(T.plan.shots) do
		T.total = T.total + s.dur
	end
	check("Durée totale : 15 s au plus (demande utilisateur), au moins 10 s : " .. T.total .. " s", T.total >= 10 and T.total <= 15 and TP.MAX_TOTAL <= 15)
	check("Passable d'un appui dès la première image (skipOnTap)", T.plan.skipOnTap == true)
	T.by = {}
	for _, s in ipairs(T.plan.shots) do
		T.by[s.key] = s
	end
	for k, s in pairs(T.plan.extra) do
		T.by[k] = s
	end
	check("Kiosque : point visé = Config.Map2.kiosk (repère réel)", near(T.by.kiosk.look[1], Config.Map2.kiosk.x) and near(T.by.kiosk.look[3], Config.Map2.kiosk.z))
	check("Œufs : point visé = Config.CAROUSEL", near(T.by.eggs.look[1], Config.CAROUSEL.x) and near(T.by.eggs.look[3], Config.CAROUSEL.z))
	check("Boutique : point visé = la halle (Config.Map2.hall)", near(T.by.shop.look[1], Config.Map2.hall.x) and near(T.by.shop.look[3], Config.Map2.hall.z))
	check("Arène : point visé = Config.Map2.arena, caméra du côté de l'entrée", near(T.by.arena.look[1], Config.Map2.arena.x) and near(T.by.arena.look[3], Config.Map2.arena.z) and ((T.by.arena.pos[1] - Config.Map2.arena.x) * (Config.Map2.arena.entry.x - Config.Map2.arena.x) + (T.by.arena.pos[3] - Config.Map2.arena.z) * (Config.Map2.arena.entry.z - Config.Map2.arena.z)) > 0) -- REFONTE V3 : côté de l'entrée dérivé (plus en dur « +X »)
	check("Zones sauvages : point visé = Config.TERR.gusNW (premier vol chez Gus)", near(T.by.wild.look[1], Config.TERR.gusNW.x) and near(T.by.wild.look[3], Config.TERR.gusNW.z) and T.by.wild.text:find("Gus", 1, true) ~= nil)
	check("Base : point visé = centre de la base du joueur ; caméra devant la façade (côté place)", near(T.by.base.look[1], 0) and near(T.by.base.look[3], -140) and T.by.base.pos[3] > -140)
	check("Maison : au fond de la base (z local +16 = monde -156 pour une façade +Z)", near(T.by.house.look[3], -156) and near(T.by.house.look[1], 0))
	check("Aucun repli avec la carte réelle et une base valide", next(T.plan.fallbacks) == nil)
	T.allAbs, T.allFade, T.allShort = true, true, true
	for _, s in ipairs(T.plan.shots) do
		T.allAbs = T.allAbs and s.anchor == "abs"
		T.allFade = T.allFade and s.fade == true
		T.allShort = T.allShort and utf8.len(s.text) <= TP.TEXT_MAX and not s.text:find("[\240-\244]")
	end
	check("Prises en coordonnées monde (ancre « abs »), fondu entre lieux, sous-titres courts sans emoji", T.allAbs and T.allFade and T.allShort)
	T.src = fs.readFile("roblox/src/StarterPlayerScripts/Cinematics.client.lua")
	check("Sous-titres affichés en ÉCRAN (TextLabel du bandeau bas de ChipeCine), jamais en BillboardGui 3D", T.src:find("caption.Text = safeText(shot.text)", 1, true) ~= nil and T.src:find("BillboardGui", 1, true) == nil)
	check("Ancre « abs » déclarée côté client", T.src:find("abs = function()", 1, true) ~= nil)

	-- Base tournée autrement : la maison suit l'orientation de la base
	T.p2 = TP.build(Config, G, { x = 200, y = 1, z = -45, fx = -1, fz = 0 })
	T.h2 = T.p2.extra.house
	check("Base orientée ouest : maison 16 studs à l'est du centre", near(T.h2.look[1], 216) and near(T.h2.look[3], -45) and TP.check(T.p2))

	-- Replis
	T.pNil = TP.build(Config, G, nil)
	check("Sans base (PlotCF absent) : repli sur la première base de la carte, plan complet", TP.check(T.pNil) and T.pNil.fallbacks.base == true and near(T.pNil.shots[1].look[1], G.bases[1].x))
	T.pNan = TP.build(Config, G, { x = 0 / 0, z = 5 })
	check("Base corrompue (NaN) : repli, aucune coordonnée invalide", TP.check(T.pNan) and T.pNan.fallbacks.base == true)
	T.pZero = TP.build(Config, G, { x = 50, z = 50, fx = 0, fz = 0 })
	check("Façade nulle : orientation vers la place, plan valide", TP.check(T.pZero) and T.pZero.fallbacks.base == nil)
	T.cfg2 = setmetatable({ Map2 = setmetatable({ kiosk = false, hall = nil, arena = "x" }, { __index = function(_, k)
		if k == "hall" then
			return nil
		end
		return Config.Map2[k]
	end }), TERR = {}, CAROUSEL = false, padLocal = function()
		error("cassé")
	end }, { __index = Config })
	T.pMiss = TP.build(T.cfg2, nil, nil)
	T.ok2, T.why2 = TP.check(T.pMiss)
	check("Repères manquants (kiosque, halle, arène, TERR, carrousel, padLocal en erreur, sans MapGeo) : 4 prises valides (" .. T.why2 .. ")", T.ok2)
	check("Repères manquants signalés (kiosk, shop, arena, eggs, wild, sell, base)", T.pMiss.fallbacks.kiosk and T.pMiss.fallbacks.shop and T.pMiss.fallbacks.arena and T.pMiss.fallbacks.eggs and T.pMiss.fallbacks.wild and T.pMiss.fallbacks.sell and T.pMiss.fallbacks.base)
	check("Config vide : plan quand même complet", TP.check(TP.build({}, nil, nil)) == true)
	check("check refuse un plan tronqué ou une coordonnée NaN", not TP.check({ shots = {} }) and not TP.check(nil) and not (function()
		local p = TP.build(Config, G, T.base)
		p.shots[3].pos = { 0 / 0, 1, 1 }
		return TP.check(p)
	end)())

	suite("Lot 24 : visite guidée, conditions de lecture (une fois par profil, profil corrompu, combat, château)")
	T.fresh = { story = { ch = 0 }, hatched = 0, cine = {} }
	T.calm = { enabled = true }
	check("Profil neuf, calme : lecture automatique", TP.shouldAutoPlay(T.fresh, T.calm) == true)
	check("Déjà vue (cine.tour = true) : pas de seconde lecture", TP.shouldAutoPlay({ story = { ch = 0 }, hatched = 0, cine = { tour = true } }, T.calm) == false)
	check("Profil corrompu (cine.tour = « oui », cine = 5, story absent) : jamais d'erreur ; « oui » = pas vue", TP.seen({ cine = { tour = "oui" } }) == false and TP.seen({ cine = 5 }) == false and TP.seen(nil) == false
		and TP.shouldAutoPlay({ cine = { tour = "oui" }, story = { ch = 0 }, hatched = 0 }, T.calm) == true and TP.shouldAutoPlay({ cine = 5 }, T.calm) == false)
	check("Profil existant (chapitre 2 ou éclosions) : pas imposée", TP.shouldAutoPlay({ story = { ch = 2 }, hatched = 0, cine = {} }, T.calm) == false and TP.shouldAutoPlay({ story = { ch = 0 }, hatched = 3, cine = {} }, T.calm) == false)
	T.a, T.ra = TP.shouldAutoPlay(T.fresh, { enabled = true, battle = true })
	T.b, T.rb = TP.shouldAutoPlay(T.fresh, { enabled = true, castle = true })
	T.c, T.rc = TP.shouldAutoPlay(T.fresh, { enabled = true, carrying = true })
	T.d, T.rd = TP.shouldAutoPlay(T.fresh, { enabled = true, busy = true })
	check("Jamais en combat, au château, œuf porté, ni pendant une autre cinématique (raisons transitoires)", not T.a and T.ra == "combat" and not T.b and T.rb == "château" and not T.c and T.rc == "danger" and not T.d and T.rd == "occupé")
	check("Désactivée par Config : jamais", TP.shouldAutoPlay(T.fresh, { enabled = false }) == false)
	check("Config : interrupteur Cinematics.tour et identifiant « tour » mémorisé (liste blanche CINE_IDS)", Config.cineEnabled("tour") and table.concat(Config.CINE_IDS, ","):find("tour", 1, true) ~= nil)

	---------------------------------------------------------------- 2. Infobulles pures
	suite("Lot 24 : infobulles (TooltipsData)")
	T.okT, T.whyT = TD.check()
	check("Textes courts (<= 90), titres et textes non vides, aucun emoji de créature (" .. T.whyT .. ")", T.okT)
	T.iconsOk = true
	for _, t in pairs(TD.BY_NAME) do
		T.iconsOk = T.iconsOk and (t.icon == nil or Config.ICONS[t.icon] ~= nil)
	end
	for _, t in ipairs(TD.BY_TEXT) do
		T.iconsOk = T.iconsOk and (t.icon == nil or Config.ICONS[t.icon] ~= nil)
	end
	check("Icônes : toutes des clés PNG connues de Config.ICONS", T.iconsOk)
	check("Les 5 explications demandées : vendre, agrandir, protéger, ouvrir, combattre",
		TD.resolve(nil, "Vendre 25").title == "Vendre" and TD.resolve(nil, "Agrandir").title == "Agrandir" and TD.resolve(nil, "Installer 800").title == "Protéger"
			and TD.resolve(nil, "Ouvrir").title == "Ouvrir" and TD.resolve(nil, "Combattre !").title == "Combattre")
	check("Comparaison sans accents ni casse, symboles de tête ignorés (« ÉCLORE », « › Améliorer »)", TD.resolve(nil, "ÉCLORE").title == "Faire éclore" and TD.resolve(nil, "› Améliorer").title == "Améliorer")
	check("Mot entier en début de texte seulement (« Revendre », « Ouvrirai », « Rien » : aucune infobulle)", TD.resolve(nil, "Revendre") == nil and TD.resolve(nil, "Ouvrirai") == nil and TD.resolve(nil, "Rien") == nil and TD.resolve(nil, nil) == nil and TD.resolve(5, {}) == nil)
	check("Boutons du HUD reconnus par leur nom (Nav_shop ... Nav_more, ArenaButton)", TD.resolve("Nav_shop", "").title == "Boutique" and TD.resolve("Nav_more", "").text:find("visite", 1, true) ~= nil and TD.resolve("ArenaButton", "⚔️").title == "Arène")
	T.x, T.y = TD.place({ x = 5, y = 5, w = 52, h = 52 }, { w = 260, h = 74 }, { w = 400, h = 300 })
	check("Placement : sous la cible quand le haut manque, toujours dans l'écran", T.x >= 8 and T.y >= 57 and T.x + 260 <= 392)
	T.x, T.y = TD.place({ x = 380, y = 280, w = 20, h = 20 }, { w = 260, h = 74 }, { w = 400, h = 300 })
	check("Placement : au-dessus, ramené dans l'écran à droite", T.x + 260 <= 392 and T.y + 74 <= 280)
	check("Réglages : survol 0,45 s, appui long 0,5 s, cible tactile 44 px", TD.HOVER_DELAY > 0.2 and TD.LONG_PRESS >= 0.4 and TD.MIN_TOUCH == 44)
	T.tsrc = fs.readFile("roblox/src/StarterPlayerScripts/Tooltips.client.lua")
	check("Tooltips.client : appui long bloque l'action (Interactable) puis la rend ; aucune action serveur", T.tsrc:find("btn.Interactable = false", 1, true) ~= nil and T.tsrc:find("btn.Interactable = true", 1, true) ~= nil and T.tsrc:find("FireServer", 1, true) == nil)

	---------------------------------------------------------------- 3. Bout en bout
	suite("Lot 24 : bout en bout (vrai Main.server.lua + Data.lua + scripts client)")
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
	local ds = RT.dataStores["ChipeOeufs_v1"]
	local Remotes = RT.services.ReplicatedStorage:FindFirstChild("Remotes")
	local function errs()
		return #RT.errors == 0 and "" or (" : " .. tostring(RT.errors[1]))
	end
	local function named(name)
		for _, o in ipairs(RT.all) do
			if rawget(o, "__props").Name == name then
				return o
			end
		end
		return nil
	end
	local function withText(fragment)
		for _, o in ipairs(RT.all) do
			local t = rawget(o, "__props").Text
			if type(t) == "string" and t:find(fragment, 1, true) then
				return o
			end
		end
		return nil
	end
	local cam = RT.services.Workspace.CurrentCamera
	local function camType()
		return tostring(rawget(cam, "__props").CameraType)
	end
	local function cineOn()
		local g = named("ChipeCine")
		return g ~= nil and rawget(g, "__props").Enabled == true
	end
	-- profil corrompu déjà présent : cine.tour = « oui » (doit valoir « pas vue »), cine.intro = 5
	ds.data.P_24001 = { v = { ver = 14, coins = 50, played = 5, hatched = 0, cine = { tour = "oui", intro = 5, inconnu = true } } }
	T.me = RT.addPlayer("Visite", 24001, { from = "hub", partyId = "L24", size = 1, late = false })
	RT.setLocalPlayer(T.me)
	RT.step(2)
	local s = hooks.session(T.me)
	check("Profil corrompu assaini par Data (tour = false, intro = false, clé inconnue retirée), sans changer la version", s ~= nil and s.data.cine.tour == false and s.data.cine.intro == false and s.data.cine.inconnu == nil and s.data.ver == 14)
	for _, name in ipairs({ "Client", "Cinematics", "Tooltips" }) do
		RT.task.spawn(function()
			RT.runScript(client[name])
		end)
	end
	RT.step(4)
	check("Démarrage des scripts client sans erreur" .. errs(), #RT.errors == 0)
	for _ = 1, 40 do -- la visite attend le personnage et la base (PlotCF), puis 1,5 s (runtime factice : ~12 s)
		if not cineOn() then
			RT.step(0.5)
		end
	end
	RT.step(0.5)
	s = hooks.session(T.me)
	check("Première arrivée : la visite démarre (ChipeCine actif, caméra scriptée, en-tête « Visite des lieux »)", cineOn() and camType():find("Scriptable", 1, true) ~= nil and withText("Visite des lieux") ~= nil)
	check("Sous-titre de la première prise affiché en écran", withText(TP.PLACES.base.text) ~= nil or withText(TP.PLACES.house.text) ~= nil)
	check("Mémorisée côté serveur DÈS le démarrage (départ en cours de route : pas rejouée), intro conte non imposée en plus", s.data.cine.tour == true and s.data.cine.intro == true)
	check("Attribut local CineActive posé (carte d'objectif masquée pendant la visite)", T.me:GetAttribute("CineActive") == true)
	T.skip = withText("Passer ▶")
	check("Bouton Passer présent, 44 px de haut (bandeau haut d'au moins 60 px)", T.skip ~= nil and T.src:find("b.Size = UDim2.fromOffset(width, 44)", 1, true) ~= nil and T.src:find("MinSize = Vector2.new(0, 60)", 1, true) ~= nil)
	RT.fire(T.skip, "Activated")
	RT.step(0.5)
	check("Passer : cinématique fermée, caméra rendue au joueur (plus scriptée), CineActive retiré" .. errs(), not cineOn() and camType():find("Scriptable", 1, true) == nil and T.me:GetAttribute("CineActive") == nil and #RT.errors == 0)
	RT.step(40)
	check("Aucune relance après le passage (jouée une seule fois)", not cineOn())

	-- Rejouer depuis le menu Plus (événement local), puis interruption par la mort : caméra rendue
	T.replay = RT.services.ReplicatedStorage:FindFirstChild("ReplayCinematic")
	check("Événement local ReplayCinematic présent (menu Plus : « Revoir la visite des lieux »)", T.replay ~= nil and fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua"):find('replay("tour")', 1, true) ~= nil)
	RT.fire(T.replay, "Event", "tour")
	RT.step(1)
	check("Menu : la visite se rejoue", cineOn() and camType():find("Scriptable", 1, true) ~= nil)
	T.hum = T.me.Character and T.me.Character:FindFirstChildOfClass("Humanoid")
	if T.hum then
		RT.fire(T.hum, "Died")
	end
	RT.step(0.5)
	check("Mort pendant la visite : arrêt immédiat, caméra rendue" .. errs(), T.hum ~= nil and not cineOn() and camType():find("Scriptable", 1, true) == nil and #RT.errors == 0)

	-- Combat qui démarre pendant la visite : arrêt, caméra rendue ; puis la visite est refusée tant que le combat dure
	RT.fire(T.replay, "Event", "tour")
	RT.step(1)
	T.wasOn = cineOn()
	RT.fire(Remotes:FindFirstChild("Battle"), "OnClientEvent", { k = "start", floor = 1 })
	RT.step(0.5)
	check("Combat qui démarre : visite arrêtée, caméra rendue", T.wasOn and not cineOn() and camType():find("Scriptable", 1, true) == nil)
	RT.fire(T.replay, "Event", "tour")
	RT.step(1)
	check("Pendant un combat : la visite n'est pas lancée, message bref affiché", not cineOn() and withText("hors combat") ~= nil)
	RT.fire(Remotes:FindFirstChild("Battle"), "OnClientEvent", { k = "end", win = true })
	RT.step(4)

	-- Visite jusqu'au bout : la caméra revient seule à la fin
	RT.fire(T.replay, "Event", "tour")
	RT.step(1)
	T.on2 = cineOn()
	RT.step(TP.SHOT_SECONDS * #TP.ORDER + 2)
	check("Visite complète : fin naturelle, caméra rendue, aucune erreur" .. errs(), T.on2 and not cineOn() and camType():find("Scriptable", 1, true) == nil and #RT.errors == 0)

	-- Refonte : un appui (clic, toucher ou une touche quelconque) passe la visite dès la première seconde
	RT.fire(T.replay, "Event", "tour")
	RT.step(0.6)
	T.on3 = cineOn()
	T.uis = RT.services.UserInputService
	if T.uis then
		RT.fire(T.uis, "InputBegan", { UserInputType = RT.Enum.UserInputType.Keyboard, KeyCode = RT.Enum.KeyCode.W }, false)
	end
	RT.step(0.4)
	check("Visite passée par une touche du clavier dès la première seconde (skipOnTap), caméra rendue" .. errs(), T.uis ~= nil and T.on3 and not cineOn() and camType():find("Scriptable", 1, true) == nil and #RT.errors == 0)
	check("Client : la visite se passe avec n'importe quelle touche (Keyboard) ou bouton de manette", T.src:find("input.UserInputType == Enum.UserInputType.Keyboard or pad", 1, true) ~= nil)

	-- Reconnexion : l'état envoyé dit « vue », aucune lecture automatique
	RT.removePlayer(T.me)
	RT.step(2)
	T.saved = ds.data.P_24001 and ds.data.P_24001.v
	check("Sauvegarde : cine.tour = true conservé après le départ", T.saved ~= nil and type(T.saved.cine) == "table" and T.saved.cine.tour == true)
	T.me2 = RT.addPlayer("Visite", 24001, { from = "hub", partyId = "L24", size = 1, late = false })
	RT.step(3)
	T.snap = nil
	for i = #RT.fired, 1, -1 do
		local f = RT.fired[i]
		if f[1] == "State" and f[2] == T.me2 and type(f[3]) == "table" then
			T.snap = f[3]
			break
		end
	end
	check("Reconnexion : l'état client dit « visite vue », la lecture automatique est refusée", T.snap ~= nil and TP.seen(T.snap) and TP.shouldAutoPlay(T.snap, { enabled = true }) == false)
	check("Fin du scénario sans erreur" .. errs(), #RT.errors == 0)
end
