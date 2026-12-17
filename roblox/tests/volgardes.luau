--!nocheck
-- Mission « vol et gardiens » (audit C, décisions utilisateur du 2026-12-10) : modules purs Heist, GuardAI, ZoneIntro, CastleHall, puis bout en bout
-- (vrai Main.server.lua + Data.lua, runtime factice tests/FakeRuntime.lua) : vol refusé en zone sûre, délai par joueur, rareté verrouillée au début,
-- deux joueurs, gardien qui poursuit hors de l'axe X puis revient, salon du Château (aller, retour, Arène, anti-coincé).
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
	T.Heist = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Heist.lua"), { debugName = "Heist" })()
	T.AI = luau.load(fs.readFile("roblox/src/ReplicatedStorage/GuardAI.lua"), { debugName = "GuardAI" })()
	T.ZI = luau.load(fs.readFile("roblox/src/ReplicatedStorage/ZoneIntro.lua"), { debugName = "ZoneIntro" })()
	T.CH = luau.load(fs.readFile("roblox/src/ReplicatedStorage/CastleHall.lua"), { debugName = "CastleHall" })()
	local Config, Heist, AI, ZI, CH = T.Config, T.Heist, T.AI, T.ZI, T.CH
	T.src = function(path)
		return fs.readFile("roblox/src/" .. path)
	end

	---------------------------------------------------------------- 1. Heist (pur)
	suite("Vol/gardiens (1) : Heist : zone sûre, délai, verrou de rareté, réapparition, revente, Château")
	check("Config : zone sûre de l'entrée réduite à 8 studs (décision « vol plus dur »)", Config.GUARD.safeRadius == 8)
	T.ex, T.ez = Config.territoryEntry("mara")
	T.tm = Config.TERR.mara
	T.inX, T.inZ = T.tm.x, T.tm.z -- centre du territoire (loin de l'entrée)
	check("decide : à l'entrée de Mara -> « safe » ; à 9 studs -> plus « safe »",
		Heist.decide(Config, { terr = "mara", tier = 1, best = 0, x = T.ex, z = T.ez, now = 100, cd = {} }) == "safe"
		and Heist.decide(Config, { terr = "mara", tier = 1, best = 0, x = T.ex + 9, z = T.ez, now = 100, cd = {} }) ~= "safe")
	check("Enclos sauvage retiré (2026-12-17) : plus de territoire « wild » (Config, ordre, délais, verrous de Heist, cinématique zone_wild)",
		Config.TERR.wild == nil and table.concat(Config.TERR_ORDER, ",") == "gusNW,gusSW,mara,zed" and Heist.CFG.cooldown.wild == nil and Heist.CFG.lockSteps.wild == nil and not ZI.isId("zone_wild") and ZI.def("wild") == nil)
	T.noWildPath = true
	for _, pth in ipairs(Config.Map2.paths) do
		if pth.name == "Wild" then
			T.noWildPath = false
		end
	end
	T.srcB = fs.readFile("roblox/src/ServerScriptService/Builder.lua")
	check("Enclos sauvage retiré : ni Map2.wildPen, ni sentier « Wild », ni clôture / panneau (PenRail, PenPost, « Enclos sauvage ») dans Builder, ni dossier WildPen",
		Config.Map2.wildPen == nil and T.noWildPath and T.srcB:find("PenRail", 1, true) == nil and T.srcB:find("PenPost", 1, true) == nil and T.srcB:find("Enclos sauvage", 1, true) == nil
			and fs.readFile("roblox/src/ReplicatedStorage/Config.lua"):find('"WildPen"', 1, true) == nil)
	T.cd = {}
	check("startCooldown : Mara 60 s, Zed 120 s, Gus 0", Heist.startCooldown(T.cd, "mara", 1000) == 60 and Heist.startCooldown(T.cd, "zed", 1000) == 120
		and Heist.startCooldown(T.cd, "gusNW", 1000) == 0 and T.cd.gusNW == nil)
	T.c1, T.i1 = Heist.decide(Config, { terr = "mara", tier = 1, best = 0, x = T.inX, z = T.inZ, now = 1030, cd = T.cd })
	T.c2 = Heist.decide(Config, { terr = "mara", tier = 1, best = 0, x = T.inX, z = T.inZ, now = 1060, cd = T.cd })
	check("decide : délai Mara -> « cooldown » 30 s restantes à t+30, libre à t+60", T.c1 == "cooldown" and T.i1 == 30 and T.c2 == "ok")
	check("capFor : aucun pet -> Commun seulement ; meilleur pet Épique -> rareté publiée suivante", Heist.capFor(Config, 0, "zed") == 1 and Heist.capFor(Config, 4, "zed") == (Config.nextLiveTier(4) or 4))
	T.c3, T.i3 = Heist.decide(Config, { terr = "zed", tier = 5, best = 0, x = Config.TERR.zed.x, z = Config.TERR.zed.z, now = 1, cd = {} })
	check("decide : œuf Légendaire sans pet -> « locked » (maximum Commun), message explicite", T.c3 == "locked" and T.i3 == 1 and Heist.refusal(Config, T.c3, T.i3):find("trop précieux", 1, true) ~= nil)
	T.rOk = true
	for _, k in ipairs({ "gusNW", "gusSW", "mara", "zed" }) do
		local rs = Config.TERR[k].respawn
		local a, b = Heist.respawn(Config, k, 0), Heist.respawn(Config, k, 0.999)
		if not (type(rs) == "table" and a == rs[1] and b <= rs[2] and b >= rs[2] - 0.2) then
			T.rOk = false
		end
	end
	check("respawn : lit Config.TERR[terr].respawn (Mara 40-70, Zed 60-100)", T.rOk and Config.TERR.mara.respawn[1] == 40 and Config.TERR.zed.respawn[2] == 100)
	T.base5 = Config.eggSellValue(5)
	check("sellValue : œuf de nid plafonné à min(prix, 3 min de revenu), plancher 1 ; œuf normal inchangé",
		Heist.sellValue(Config, 5, 10, true) == math.min(T.base5, 1800) and Heist.sellValue(Config, 5, 0, true) == 1 and Heist.sellValue(Config, 5, 10, false) == T.base5)
	T.h = { cd = {}, day = 0, cl = 0 }
	T.day0 = 86400 * 20000 + 10
	T.cs = { Heist.castleEgg(Config, T.h, 6, T.day0), Heist.castleEgg(Config, T.h, 5, T.day0), Heist.castleEgg(Config, T.h, 5, T.day0), Heist.castleEgg(Config, T.h, 6, T.day0), Heist.castleEgg(Config, T.h, 3, T.day0), Heist.castleEgg(Config, T.h, 5, T.day0 + 86400) }
	check("castleEgg : 3 œufs Légendaire+ du Château par jour UTC, puis Épique ; une rareté basse inchangée ; remise à zéro le lendemain",
		T.cs[1] == 6 and T.cs[2] == 5 and T.cs[3] == 5 and T.cs[4] == 4 and T.cs[5] == 3 and T.cs[6] == 5)
	T.san = Heist.sanitize(Config, { cd = { mara = 1e12, zed = "x", bogus = 5 }, day = -3, cl = 99 }, 1000)
	check("sanitize : délais bornés (<= 600 s), clés inconnues retirées, compteur borné", type(T.san.cd) == "table" and (T.san.cd.mara or 0) <= 1600 and T.san.cd.zed == nil and T.san.cd.bogus == nil and T.san.cl <= Heist.CFG.castleLegendPerDay)

	---------------------------------------------------------------- 2. GuardAI (pur)
	suite("Vol/gardiens (2) : GuardAI : états patrouille -> alerte -> poursuite -> recherche -> retour, interception, patrouille 2D, aucun angle mort")
	T.cfg = { alertDelay = 0.5, alertMax = 3, loseDelay = 2, giveUpDist = 80, searchTime = 4, interceptMax = 4 }
	T.st = { state = "patrol" }
	T.seq = {}
	local function stepS(p, n)
		for _ = 1, n do
			T.st = AI.nextState(T.st, 0.1, p, T.cfg)
		end
		T.seq[#T.seq + 1] = T.st.state
	end
	stepS({ sees = true, dist = 10 }, 1)
	stepS({ sees = true, dist = 10 }, 6)
	stepS({ sees = false, hears = false, dist = 10 }, 1)
	stepS({ sees = false, hears = false, dist = 10 }, 41)
	stepS({ sees = false, dist = 30, atHome = true }, 1)
	check("nextState : patrol -> alert -> chase -> lostChase -> return (après searchTime) -> patrol (" .. table.concat(T.seq, ",") .. ")",
		T.seq[1] == "alert" and T.seq[2] == "chase" and T.seq[3] == "lostChase" and T.seq[4] == "return" and T.seq[5] == "patrol")
	T.st2 = AI.nextState(AI.intercept(nil), 0.1, { sees = true, dist = 5 }, T.cfg)
	T.st3 = AI.nextState(AI.intercept(nil), 0.1, { sees = false, dist = 5, atGoal = true }, T.cfg)
	check("nextState : interception -> poursuite s'il voit, recherche au point de coupure", T.st2.state == "chase" and T.st3.state == "lostChase")
	check("perceive : sens proche à 360° (une cible dans le dos à 5 studs est vue)",
		AI.perceive({ perceive = function()
			return { sees = false, hears = false, dist = 5 }
		end }, {}, {}, {}, {}, 9).sees == true)
	T.px, T.pz = AI.interceptPoint(0, 0, 10, 0, 0.6, 0, 0, 100)
	T.qx, T.qz = AI.interceptPoint(90, 0, 50, 0, 1, 0, 0, 100)
	check("interceptPoint : devant le voleur (6 studs à 10 studs/s), ramené dans le territoire", math.abs(T.px - 6) < 1e-9 and T.pz == 0 and math.abs(T.qx - 100) < 1e-9)
	check("chaseSpeed : Gus = base ; Zed suit la marche du voleur, plafonnée", AI.chaseSpeed(8, 16, 0, 0) == 8 and AI.chaseSpeed(14, 16, 1.0, 34) == 16 and AI.chaseSpeed(14, 60, 1.0, 34) == 34)
	-- patrouille 2D : 10 min simulées, buts dans le rectangle, z varie (plus seulement l'axe X)
	T.pt, T.gx, T.gz = {}, 0, 0
	T.zmin, T.zmax, T.inRect = 0, 0, true
	T.seed = 12345
	local function rnd()
		T.seed = (T.seed * 1103515245 + 12345) % 2147483648
		return T.seed / 2147483648
	end
	for _ = 1, 6000 do
		local mode, gx, gz = AI.patrol2D(T.pt, 0.1, T.gx, T.gz, 0, 0, 12, 8, rnd(), rnd(), { minLeg = 0.4, idleMin = 1.5, idleMax = 3, arrive = 0.6 })
		if math.abs(gx) > 12 + 1e-6 or math.abs(gz) > 8 + 1e-6 then
			T.inRect = false
		end
		if mode == "walk" then
			local dx, dz = gx - T.gx, gz - T.gz
			local d = math.sqrt(dx * dx + dz * dz)
			if d > 0 then
				local k = math.min(d, 0.6) / d
				T.gx, T.gz = T.gx + dx * k, T.gz + dz * k
			end
		end
		T.zmin, T.zmax = math.min(T.zmin, T.gz), math.max(T.zmax, T.gz)
	end
	check("patrol2D : 10 min, buts dans le rectangle 24 x 16, la patrouille couvre la profondeur (z de " .. string.format("%.1f", T.zmin) .. " à " .. string.format("%.1f", T.zmax) .. ")",
		T.inRect and T.zmax - T.zmin >= 10)
	check("fitDepth : rectangle ramené dans le disque", AI.fitDepth(0, 0, 10, 10, 0, 0, 12) <= math.sqrt(144 - 100) + 1e-9 and AI.fitDepth(0, 0, 13, 5, 0, 0, 12) == 0)
	T.hl = AI.helpers({ { id = "a", terr = "zed", state = "patrol", x = 1, z = 0 }, { id = "b", terr = "zed", state = "chase", x = 0, z = 0 }, { id = "c", terr = "mara", state = "patrol", x = 0, z = 0 }, { id = "d", terr = "zed", state = "return", x = 5, z = 0 }, { id = "e", terr = "zed", state = "patrol", x = 9, z = 0 } }, "zed", "b", 0, 0, 2)
	check("helpers : 2 aides au plus, même territoire, hors poursuivant, du plus proche au plus loin", #T.hl == 2 and T.hl[1] == "a" and T.hl[2] == "d")
	T.sw = {}
	for k = 0, 11 do
		local fx, fz = AI.sweep(k * 0.25, 3)
		T.sw[#T.sw + 1] = { fx, fz }
	end
	T.cover = true
	for a = 0, 7 do
		local ux, uz = math.cos(a * math.pi / 4), math.sin(a * math.pi / 4)
		local best = -2
		for _, v in ipairs(T.sw) do
			best = math.max(best, v[1] * ux + v[2] * uz)
		end
		if best < 0.85 then
			T.cover = false
		end
	end
	check("sweep : le regard de recherche couvre les 8 directions en 3 s (aucun angle mort)", T.cover)
	check("Config.INTERCEPT : activé, 3 gardiens (Gus sans interception, Mara et Zed avec)", Config.INTERCEPT.enabled == true and #Config.INTERCEPT.speed == 3 and Config.INTERCEPT.speed[1].k == 0 and Config.INTERCEPT.leash[1] == 0 and Config.INTERCEPT.leash[2] > 0)

	---------------------------------------------------------------- 3. ZoneIntro et CastleHall (purs)
	suite("Vol/gardiens (3) : cinématiques de zone (une fois, jamais en danger) et salon du Château (plan, anti-coincé)")
	T.zOk = true
	for _, key in ipairs(Config.TERR_ORDER) do
		local t = Config.TERR[key]
		local want = (t.rival == 1 and "gus") or (t.rival == 2 and "mara") or "zed"
		if ZI.zoneAt(Config, t.x, t.z, false) ~= want then
			T.zOk = false
		end
	end
	check("ZoneIntro.zoneAt : chaque territoire au centre ; salon prioritaire", T.zOk and ZI.zoneAt(Config, 0, 0, true) == "hall")
	T.zm = ZI.def("mara")
	check("ZoneIntro : une définition par zone (ids zone_*), <= 8 s, titre au premier plan", T.zm ~= nil and T.zm.id == "zone_mara" and ZI.isId("zone_mara") and not ZI.isId("intro") and #T.zm.shots >= 1 and T.zm.shots[1].title ~= nil
		and (T.zm.shots[1].dur or 0) + ((T.zm.shots[2] and T.zm.shots[2].dur) or 0) <= 8)
	check("ZoneIntro.shouldPlay : oui la première fois ; non si déjà vue, œuf porté, poursuivi, blessé, autre cinématique ou trop tôt",
		ZI.shouldPlay("mara", { seen = {}, now = 100 }) and not ZI.shouldPlay("mara", { seen = { zone_mara = true } }) and not ZI.shouldPlay("mara", { seen = {}, carrying = true })
		and not ZI.shouldPlay("mara", { seen = {}, chased = true }) and not ZI.shouldPlay("mara", { seen = {}, hurtRecently = true }) and not ZI.shouldPlay("mara", { seen = {}, busy = true })
		and not ZI.shouldPlay("mara", { seen = {}, lastAt = 90, now = 100 }))
	T.L = CH.fallback()
	check("CastleHall.fallback : 9 socles, arrivée et sortie dans la boîte, hors carte (y >= 200)", #T.L.slots == 9 and CH.inside(T.L, T.L.spawn.x, T.L.spawn.y, T.L.spawn.z, 0) and CH.inside(T.L, T.L.exit.x, T.L.exit.y, T.L.exit.z, 0) and T.L.floorY >= 200)
	check("CastleHall.needsRescue : tombé sous la dalle ou sorti de la boîte -> replacé ; à l'arrivée -> non",
		CH.needsRescue(T.L, T.L.spawn.x, T.L.floorY - 30, T.L.spawn.z) and CH.needsRescue(T.L, T.L.box.cx + 200, T.L.floorY + 2, T.L.box.cz) and not CH.needsRescue(T.L, T.L.spawn.x, T.L.spawn.y, T.L.spawn.z))
	T.L2 = CH.layout({ cx = 10, cy = 310, cz = 1200, sx = 80, sy = 20, sz = 60 }, { { x = 1, y = 301, z = 1190 } }, { x = 10, y = 304, z = 1172 })
	check("CastleHall.layout : arrivée à l'opposé de la Porte de l'Arène, SlotPet manquants complétés", #T.L2.slots == 9 and T.L2.slots[1].x == 1 and T.L2.spawn.z > 1200 and T.L2.exit.z > T.L2.spawn.z and T.L2.floorY == 300)
	T.ox, T.oz = CH.outside(0, -200, 12)
	check("CastleHall.outside : retour 12 studs devant la porte, côté place", math.abs(T.ox) < 1e-9 and math.abs(T.oz + 188) < 1e-9)
	check("Assets : intérieur du Château castle_interior_r2 référencé (110242432541818)", Config.Assets and Config.Assets.models and Config.Assets.models.castle and Config.Assets.models.castle.interior == 110242432541818)

	---------------------------------------------------------------- 4. Câblage serveur et client (lecture du source)
	suite("Vol/gardiens (4) : câblage serveur (décision avant le vol, réapparition, délais) et client (verrou affiché, cinématiques)")
	T.main = T.src("ServerScriptService/Main.server.lua")
	T.iDecide = T.main:find("Lot7.Heist.decide(Config", 1, true)
	T.iTake = T.main:find("setNestEgg(n, nil)", 1, true)
	check("Serveur : Heist.decide AVANT de retirer l'œuf du nid ; réapparition par Heist.respawn ; délai démarré au vol", T.iDecide ~= nil and T.iTake ~= nil and T.iDecide < T.iTake
		and T.main:find("Lot7.Heist.respawn(Config, n.terr", 1, true) ~= nil and T.main:find("Lot7.Heist.startCooldown(s.data.heist.cd, n.terr", 1, true) ~= nil)
	check("Serveur : revente plafonnée (Heist.sellValue), œuf du Château plafonné (Heist.castleEgg), plus d'ancienne formule de réapparition",
		T.main:find("Lot7.Heist.sellValue(Config", 1, true) ~= nil and T.main:find("Lot7.Heist.castleEgg(Config", 1, true) ~= nil and not T.main:find("n.rt = 20 + ", 1, true))
	T.data = T.src("ServerScriptService/Data.lua")
	check("Data : champ heist assaini (Heist.sanitize), ids des cinématiques de zone acceptés, sans changement de version", T.data:find("Heist.sanitize(Config, saved.heist", 1, true) ~= nil and T.data:find("ZoneIntro.IDS", 1, true) ~= nil)
	T.cli = T.src("StarterPlayerScripts/Cinematics.client.lua")
	check("Client : cinématique de zone (ZoneIntro.shouldPlay + def), bouton Passer conservé", T.cli:find("ZoneIntro.shouldPlay(", 1, true) ~= nil and T.cli:find("ZoneIntro.def(", 1, true) ~= nil and T.cli:find("Passer", 1, true) ~= nil)

	---------------------------------------------------------------- 5. Bout en bout : vrai Main
	suite("Vol/gardiens (5) : bout en bout (vrai Main.server.lua) : zone sûre, délai, verrou, 2 joueurs, gardien, salon du Château")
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
	T.cfgR = RT.require(RT.services.ReplicatedStorage:FindFirstChild("Shared"):FindFirstChild("Config"))
	T.hooks = RT.require(RT.services.ServerScriptService:FindFirstChild("Builder")).lot7Hooks
	local cfg = T.cfgR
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
	T.where = function(p)
		local root = p.Character:FindFirstChild("HumanoidRootPart")
		return rawget(root, "__props").CFrame.Position
	end
	-- le runtime factice ne recopie pas CFrame dans Position : après une téléportation du serveur, on recopie (comme le moteur Roblox)
	T.sync = function(p)
		local root = p.Character:FindFirstChild("HumanoidRootPart")
		local c = rawget(root, "__props").CFrame.Position
		rawget(root, "__props").Position = RT.vec(c.X, c.Y, c.Z)
	end
	T.trigger = function(pr, p)
		RT.pressHold(pr, p)
		RT.fire(RT.services.ProximityPromptService, "PromptTriggered", pr, p)
		T.sync(p)
		RT.step(0.3)
	end
	T.load = function(name, id)
		local p = RT.addPlayer(name, id, { from = "hub", partyId = "VGA", size = 2, late = false })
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
			s.data.story.ch = 99 -- toutes les zones ouvertes (le verrou d'histoire est testé ailleurs)
			s.stun = 0
		end
		return p, s
	end
	T.pA, T.sA = T.load("VGA", 72001)
	T.pB, T.sB = T.load("VGB", 72002)
	check("Deux joueurs chargés ; profil avec champ heist" .. T.errs() .. " [" .. tostring(T.sA) .. "," .. tostring(T.sB) .. "," .. tostring(T.sA and T.sA.data and T.sA.data.heist) .. "]", T.sA ~= nil and T.sB ~= nil and type(T.sA.data.heist) == "table" and type(T.sA.data.heist.cd) == "table")
	if not (T.sA and T.sB) then
		return
	end
	T.nests = T.hooks.nests and T.hooks.nests() or {}
	T.mara = {}
	for _, n in ipairs(T.nests) do
		if n.terr == "mara" then
			T.mara[#T.mara + 1] = n
		end
	end
	check("Nids de Mara présents (>= 2) via le crochet de test", #T.mara >= 2)
	if #T.mara < 2 then
		return
	end
	-- meilleur pet possible (indice de l'espèce la plus rare, hors événement) pour lever le verrou de rareté
	T.topPet, T.topTier = nil, 0
	for i, p in ipairs(cfg.PETS) do
		if p.event == nil and type(p.tier) == "number" and p.tier > T.topTier then
			T.topPet, T.topTier = i, p.tier
		end
	end
	T.prompt = function(n)
		return n.eggPart and n.eggPart:FindFirstChildOfClass("ProximityPrompt") or nil
	end
	T.steal = function(p, n, tier)
		n.egg = tier
		local ss = T.hooks.session(p)
		if ss then
			ss.iframes = 3 -- lot 27 : le loup de Mara ne doit pas interrompre le maintien du vol testé ici (test indépendant du tirage aléatoire des patrouilles)
		end
		T.put(p, n.pos.X, 3, n.pos.Z)
		RT.step(0.4)
		local pr = T.prompt(n)
		if pr then
			RT.pressHold(pr, p)
			RT.fire(RT.services.ProximityPromptService, "PromptTriggered", pr, p)
		end
		RT.step(0.2)
		return pr ~= nil
	end
	T.reEgg = function(n)
		if not n.eggPart then -- nid vidé : on attend sa réapparition (40-70 s pour Mara)
			for _ = 1, 160 do
				RT.step(0.5)
				if n.eggPart then
					break
				end
			end
		end
		return n.eggPart ~= nil
	end
	-- (a) rareté verrouillée au début : aucun pet -> seul Commun est prenable
	T.n1, T.n2 = T.mara[1], T.mara[2]
	T.reEgg(T.n1)
	T.sA.carry, T.sA.data.dex = {}, {}
	T.f0 = #RT.fired + 1
	T.ok = T.steal(T.pA, T.n1, 3)
	check("Début de partie (aucun pet) : œuf Rare de Mara refusé, message « trop précieux », l'œuf reste au nid" .. T.errs(),
		T.ok and #T.sA.carry == 0 and T.notified(T.pA, "trop précieux", T.f0) and T.n1.egg == 3 and T.n1.eggPart ~= nil)
	-- (b) zone sûre : le nid est déplacé (test seulement) sur l'entrée du territoire, le joueur s'y tient
	T.sA.data.dex = { [tostring(T.topPet)] = { n = 1, b = 0 } }
	T.oldPos = T.n1.pos
	T.mx, T.mz = cfg.territoryEntry("mara")
	T.n1.pos = RT.vec(T.mx, T.oldPos.Y, T.mz)
	T.f0 = #RT.fired + 1
	T.steal(T.pA, T.n1, 1)
	check("Zone sûre (8 studs de l'entrée) : vol refusé, message « Trop près de l'entrée »" .. T.errs(), #T.sA.carry == 0 and T.notified(T.pA, "Trop près de l'entrée", T.f0))
	T.n1.pos = T.oldPos
	-- (c) vol réussi, délai démarré, réapparition dans [40, 70] s
	T.f0 = #RT.fired + 1
	T.steal(T.pA, T.n1, 3)
	T.cA = T.sA.carry[1]
	check("Vol réussi (pet le plus rare, hors zone sûre) : œuf porté marqué « pris dans un nid », délai Mara 60 s, réapparition " .. string.format("%.1f", T.n1.rt or -1) .. " s dans [40, 70]" .. T.errs(),
		#T.sA.carry == 1 and T.cA.nst == true and T.cA.terr == "mara" and T.n1.egg == nil and (T.n1.rt or 0) >= 40 and (T.n1.rt or 0) <= 70
		and (T.sA.data.heist.cd.mara or 0) - (1700000000 + math.floor(RT.now)) >= 58)
	-- (d) délai : un autre nid de Mara tout de suite -> refusé ; (e) le joueur B, lui, peut voler (délais indépendants)
	T.reEgg(T.n2)
	T.sA.carry = {}
	T.f0 = #RT.fired + 1
	T.steal(T.pA, T.n2, 2)
	T.cdRefused = #T.sA.carry == 0 and T.notified(T.pA, "attends", T.f0)
	T.sB.carry, T.sB.data.dex = {}, { [tostring(T.topPet)] = { n = 1, b = 0 } }
	T.steal(T.pB, T.n2, 2)
	check("Délai par joueur : A refusé sur un autre nid de Mara (« attends N s ») ; B vole ce nid (délais indépendants)" .. T.errs(),
		T.cdRefused and #T.sB.carry == 1 and #T.sA.carry == 0)
	-- (f) après 61 s, A peut revoler
	T.sB.carry = {}
	RT.step(61)
	T.n3 = T.n1.eggPart and T.n1 or T.n2
	T.reEgg(T.n3)
	T.sA.carry = {}
	RT.step(0.5)
	T.steal(T.pA, T.n3, 2)
	check("Délai écoulé (61 s) : A revole à Mara" .. T.errs(), #T.sA.carry == 1)
	-- (g) revente plafonnée de l'œuf volé (min(25 % ... 3 min de revenu))
	T.sv = Heist.sellValue(cfg, 2, T.hooks.income(T.sA), true)
	check("Revente de l'œuf volé : au plus 3 min de revenu et au plus le prix normal", T.sv <= math.max(1, math.floor(T.hooks.income(T.sA) * 180)) and T.sv <= cfg.eggSellValue(2))
	T.sA.carry = {}

	-- (h) gardien de Mara : poursuit un joueur décalé en z (hors de l'axe X de sa patrouille), puis revient quand le joueur rejoint la place
	T.guards = T.hooks.guards and T.hooks.guards() or {}
	T.g = nil
	for _, g in ipairs(T.guards) do
		if g.rival == 2 and not T.g then
			T.g = g
		end
	end
	check("Gardien de Mara présent", T.g ~= nil)
	if T.g then
		local g = T.g
		RT.step(0.5)
		local sgn = (g.tz >= g.patrolZ) and 1 or -1
		local off = (g.depth or 0) + 7
		T.tx, T.tz = g.pos.X, g.patrolZ + sgn * off
		if math.sqrt((T.tx - g.tx) ^ 2 + (T.tz - g.tz) ^ 2) > g.clampR - 1 then
			T.tz = g.patrolZ - sgn * off
		end
		T.sA.carry = {}
		T.sB.carry = {}
		T.put(T.pB, 0, 3, 0) -- B reste sur la place (à l'abri)
		T.chased, T.maxDz = false, 0
		for _ = 1, 120 do
			T.put(T.pA, T.tx, 3, T.tz)
			RT.step(0.1)
			if g.st and (g.st.state == "chase" or g.st.state == "alert" or g.st.state == "intercept") then
				T.chased = T.chased or g.st.state == "chase"
			end
			T.maxDz = math.max(T.maxDz, math.abs(g.pos.Z - g.patrolZ))
		end
		check("Gardien de Mara : repère le joueur décalé en z, passe en poursuite et quitte son axe de patrouille (écart z max " .. string.format("%.1f", T.maxDz) .. " studs, profondeur de patrouille " .. tostring(g.depth or 0) .. ")" .. T.errs(),
			T.chased and T.maxDz > (g.depth or 0) + 1)
		T.put(T.pA, 0, 3, 0) -- A rejoint la place
		T.back = false
		for _ = 1, 400 do
			RT.step(0.1)
			if g.st.state == "patrol" then
				local hx, hz = AI.home(g.pos.X, g.pos.Z, g.cx, g.patrolZ, g.patrolHalf, g.depth or 0)
				if math.abs(hx - g.pos.X) < 1.01 and math.abs(hz - g.pos.Z) < 1.01 then
					T.back = true
					break
				end
			end
		end
		check("Joueur à l'abri sur la place : le gardien abandonne et revient patrouiller dans son rectangle (<= 40 s)" .. T.errs(), T.back)
	end

	-- (i) salon du Château : porte du donjon -> salon (hors carte) ; Sortie -> devant la porte ; anti-coincé ; Porte de l'Arène -> salles à pièges
	RT.step(8) -- une éventuelle réapparition (coups du gardien) se termine avant le salon
	T.CS = RT.services.CollectionService
	T.entry = T.CS:GetTagged("CastleEntry")[1]
	check("Invite du Château (CastleEntry) présente", T.entry ~= nil)
	if T.entry then
		local ep = T.entry.Parent.Position
		T.sA.carry = {}
		T.sA.stun = 0
		T.put(T.pA, ep.X, ep.Y, ep.Z)
		RT.step(0.2)
		T.trigger(T.entry, T.pA)
		RT.step(3) -- au-delà d'un tour du filet SpawnGuard (0,5 s) : le salon (hors zone) n'est pas « sauvé » vers la base
		T.sync(T.pA)
		T.L = T.hooks.hall and T.hooks.hall.L
		T.w = T.where(T.pA)
		check("Porte du donjon : téléporté dans le salon (hors carte, y = " .. string.format("%.0f", T.w.Y) .. ")" .. T.errs(),
			T.sA.hall == true and T.L ~= nil and T.hooks.hall.M.inside(T.L, T.w.X, T.w.Y, T.w.Z, 0) and T.w.Y >= 200)
		T.sB.carry = { { t = 1, rem = 10, terr = "mara", rival = 2 } }
		T.put(T.pB, ep.X, ep.Y, ep.Z)
		RT.step(0.4)
		T.f0 = #RT.fired + 1
		T.trigger(T.entry, T.pB)
		check("Porteur d'œufs : entrée au salon refusée (rapporter d'abord les œufs)", T.sB.hall ~= true and T.notified(T.pB, "Rapporte d'abord", T.f0))
		T.sB.carry = {}
		if T.L then
			-- anti-coincé : tombé sous le salon -> replacé à l'arrivée
			T.put(T.pA, T.L.spawn.x, T.L.floorY - 40, T.L.spawn.z)
			T.hooks.hall.step()
			T.sync(T.pA)
			RT.step(2)
			T.w = T.where(T.pA)
			check("Anti-coincé : tombé 40 studs sous le salon -> replacé à l'arrivée, toujours « au salon »", T.sA.hall == true and math.abs(T.w.Y - T.L.spawn.y) < 0.01 and math.abs(T.w.X - T.L.spawn.x) < 0.01)
			-- Sortie
			T.exitPr = T.CS:GetTagged("HallExit")[1]
			T.put(T.pA, T.L.exit.x, T.L.floorY + 3, T.L.exit.z)
			RT.step(0.3)
			if T.exitPr then
				T.trigger(T.exitPr, T.pA)
			end
			T.w = T.where(T.pA)
			T.dEntry = math.sqrt((T.w.X - ep.X) ^ 2 + (T.w.Z - ep.Z) ^ 2)
			check("Sortie du salon : retour devant la porte du donjon (" .. string.format("%.1f", T.dEntry) .. " studs, jamais sur l'invite)" .. T.errs(),
				T.exitPr ~= nil and T.sA.hall == nil and T.dEntry >= 6 and T.dEntry <= 20)
			-- aller-retour : de nouveau au salon, puis la Porte de l'Arène lance les salles à pièges
			T.put(T.pA, ep.X, ep.Y, ep.Z)
			RT.step(0.4)
			T.trigger(T.entry, T.pA)
			T.arena = T.CS:GetTagged("HallArena")[1]
			T.ap = T.arena and T.arena.Parent.Position
			if T.ap then
				T.put(T.pA, T.ap.X, T.ap.Y, T.ap.Z)
				RT.step(0.3)
				T.trigger(T.arena, T.pA)
			end
			check("Porte de l'Arène (depuis le salon) : salles à pièges lancées (castleEnter), plus « au salon »" .. T.errs(), T.ap ~= nil and T.sA.castle ~= nil and T.sA.hall == nil)
		end
	end
	RT.step(5)
	check("Bout en bout : aucune erreur serveur sur toute la séquence" .. T.errs(), #RT.errors == 0)
end
