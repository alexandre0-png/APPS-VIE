--!nocheck
-- LOT 26 (client) : P3-5 regard des pets (PetGaze pur + PetGaze.client + glue Client / Animations), P4-6 cibles tactiles >= 44 px (Layout.side,
-- bouton « Passer › » (refonte : un appui = une étape), ✕), P4-5 infobulles (missions, classement, bonus, Activités, Échanges, Protections).
-- 1) pur : réglages et plafonds (10 Hz, 12 / 6 pets, flag coupé), lacet borné et correct, lissage avec remise EXACTE à 0, yeux, choix des pets
--    (rayon, hystérésis, plafond, suiveur en marche exclu), directeur (pose / retrait équilibrés, arrêt = tout retiré) ;
-- 2) runtime factice : PetGaze.client exécuté (attribut local GazeAt sur les plus proches, plafond, retrait en s'éloignant, suiveur en marche,
--    pet détruit, flag coupé = aucune boucle ni attribut) ; vrai Main.server.lua + Client.client.lua : démarrage sans erreur, « Passer › » d'un appui ;
-- 3) sources : un seul écrivain par modèle (PivotTo existants), EnvAnim ignore les pièces de pets, tailles de 44 px présentes.
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime }. Style : pas de `+=`, pas de `continue`.
-- Ne remplace pas un playtest Roblox Studio (aucun rendu : on ne voit ni la rotation ni l'écran).
return function(env)
	local check, suite, fs, luau, newRuntime = env.check, env.suite, env.fs, env.luau, env.newRuntime
	local T = {}
	local function load(path, name, environment)
		return luau.load(fs.readFile(path), { debugName = name, environment = environment })()
	end
	local color = { fromRGB = function(r, g, b)
		return { R = r / 255, G = g / 255, B = b / 255 }
	end }
	local function loadConfig()
		return load("roblox/src/ReplicatedStorage/Config.lua", "Config", { Color3 = color })
	end
	local Config = loadConfig()
	local PG = load("roblox/src/ReplicatedStorage/PetGaze.lua", "PetGaze")
	local TD = load("roblox/src/ReplicatedStorage/TooltipsData.lua", "TooltipsData")
	local Layout = load("roblox/src/ReplicatedStorage/Layout.lua", "Layout")
	local function near(a, b, eps)
		return math.abs(a - b) <= (eps or 1e-6)
	end
	local function has(s, w)
		return string.find(s, w, 1, true) ~= nil
	end

	---------------------------------------------------------------- 1. Réglages
	suite("Lot 26 : regard des pets, réglages et plafonds (PetGaze.cfg)")
	T.c = PG.cfg(Config, false)
	T.cl = PG.cfg(Config, true)
	check("Config.PET_GAZE présent et activé ; rayon 25 studs ; 10 Hz", T.c.enabled and T.c.radius == 25 and T.c.hz == 10 and near(T.c.dt, 0.1))
	check("plafond d'objets : 12 sur ordinateur, 6 sur mobile / qualité basse", T.c.max == 12 and T.cl.max == 6)
	check("sans Config.PET_GAZE ou enabled = false : désactivé (yeux compris)", not PG.cfg({}, false).enabled and not PG.cfg(nil, false).enabled
		and not PG.cfg({ PET_GAZE = { enabled = false } }, false).enabled and not PG.cfg({ PET_GAZE = { enabled = false } }, false).eyes)
	T.hot = PG.cfg({ PET_GAZE = { hz = 60, maxObjects = 500, maxAngle = 10, radius = 1000, rate = 0 / 0 } }, false)
	check("garde-fous : même si Config demande plus, <= 10 Hz, <= 24 pets, <= 90 degrés, rayon <= 60, NaN remplacé", T.hot.hz == 10 and T.hot.max == 24 and T.hot.maxAngle <= math.pi / 2 + 1e-9 and T.hot.radius == 60 and T.hot.rate == 3)

	---------------------------------------------------------------- 2. Lacet
	suite("Lot 26 : lacet vers le joueur (borné, convention Roblox)")
	-- base regardant -Z (LookVector (0, -1)), pet en (0, 0)
	check("joueur droit devant (-Z) : 0", near(PG.yawOffset(0, -1, 0, 0, 0, -10, T.c.maxAngle), 0))
	-- CFrame.Angles(0, a, 0).LookVector = (-sin a, -cos a) : joueur à gauche (-X) -> a = +pi/2, borné à +70 degrés
	T.left = PG.yawOffset(0, -1, 0, 0, -10, -10, math.rad(80))
	check("joueur à 45 degrés à gauche (-X, -Z) : +45 degrés (la tête tourne vers lui)", near(T.left, math.pi / 4, 1e-9))
	T.lv = { -math.sin(T.left), -math.cos(T.left) }
	check("après rotation, le regard pointe exactement vers le joueur", near(T.lv[1], -math.sqrt(0.5), 1e-9) and near(T.lv[2], -math.sqrt(0.5), 1e-9))
	check("joueur à droite (+X) : lacet négatif, borné à -70 degrés", near(PG.yawOffset(0, -1, 0, 0, 10, 0, T.c.maxAngle), -T.c.maxAngle))
	check("joueur derrière : borné (+-70 degrés), jamais de demi-tour", math.abs(PG.yawOffset(0, -1, 0, 0, 0.001, 10, T.c.maxAngle)) <= T.c.maxAngle + 1e-9)
	check("base tournée (regarde +X) et joueur à +X : 0", near(PG.yawOffset(1, 0, 5, 5, 20, 5, T.c.maxAngle), 0, 1e-9))
	check("entrées invalides (NaN, nil, joueur sur le pet, base nulle) : 0", PG.yawOffset(0 / 0, -1, 0, 0, 1, 1, 1) == 0 and PG.yawOffset(nil, -1, 0, 0, 1, 1, 1) == 0
		and PG.yawOffset(0, -1, 3, 3, 3, 3, 1) == 0 and PG.yawOffset(0, 0, 0, 0, 5, 5, 1) == 0)
	T.wrapOk = true
	for i = -20, 20 do
		local w = PG.wrap(i * 0.7)
		T.wrapOk = T.wrapOk and w > -math.pi - 1e-12 and w <= math.pi + 1e-12 and near(math.cos(w), math.cos(i * 0.7), 1e-9)
		local a = PG.atan2(math.sin(i * 0.3), math.cos(i * 0.3))
		T.wrapOk = T.wrapOk and near(math.cos(a), math.cos(i * 0.3), 1e-9) and near(math.sin(a), math.sin(i * 0.3), 1e-9)
	end
	check("atan2 réécrit et wrap : exacts sur 41 angles", T.wrapOk)

	---------------------------------------------------------------- 3. Lissage et remise exacte
	suite("Lot 26 : lissage doux, 10 Hz au plus, remise EXACTE à l'orientation d'origine")
	T.cur, T.steps, T.mono = 0, 0, true
	for _ = 1, 600 do -- 60 images/s pendant 10 s, joueur à gauche
		local nxt = PG.track(T.cur, -10, -10, 0, -1, 0, 0, 1 / 60, T.c)
		if nxt < T.cur - 1e-12 then
			T.mono = false
		end
		T.cur = nxt
		T.steps = T.steps + 1
	end
	check("vers le joueur : monotone, sans dépassement, converge vers +45 degrés", T.mono and near(T.cur, math.pi / 4, 1e-3))
	T.first = PG.track(0, -10, -10, 0, -1, 0, 0, 1 / 60, T.c)
	check("doux : < 3 degrés à la première image (pas d'à-coup)", T.first > 0 and T.first < math.rad(3))
	T.back, T.n = T.cur, 0
	while T.back ~= 0 and T.n < 2000 do
		T.back = PG.track(T.back, nil, nil, 0, -1, 0, 0, 1 / 60, T.c)
		T.n = T.n + 1
	end
	check("joueur parti : retour en " .. T.n .. " images puis EXACTEMENT 0 (CFrame d'origine réutilisée telle quelle)", T.back == 0 and T.n < 400)
	check("sans cible et à 0 : reste 0 (aucun calcul, aucune rotation appliquée)", PG.track(0, nil, nil, 0, -1, 0, 0, 0.016, T.c) == 0)
	check("flag coupé : cible ignorée, 0", PG.track(0, 5, 5, 0, -1, 0, 0, 0.016, PG.cfg({}, false)) == 0)
	check("dt aberrant (10 s, négatif) : borné, aucune explosion", math.abs(PG.track(0, -10, -10, 0, -1, 0, 0, 10, T.c)) <= math.pi / 4 + 1e-9 and PG.track(0, -10, -10, 0, -1, 0, 0, -1, T.c) == 0)

	---------------------------------------------------------------- 4. Yeux
	suite("Lot 26 : yeux des pets procéduraux vers la caméra")
	T.ex, T.ey = PG.eyeLook(0.5, 0.2, -1, 0, 0, 0.75, false)
	check("caméra devant, à droite et un peu haut : yeux vers la droite et le haut", T.ex > 0.3 and T.ey > 0.1 and T.ex <= 1 and T.ey <= 1)
	T.bx, T.by = PG.eyeLook(0.5, 0.2, 1, 0.3, -0.2, 0.75, false)
	check("caméra derrière : errance naturelle inchangée", T.bx == 0.3 and T.by == -0.2)
	T.fx, T.fy = PG.eyeLook(0.5, 0.2, -1, 0.3, -0.2, 0.75, true)
	check("caméra trop loin : errance naturelle inchangée", T.fx == 0.3 and T.fy == -0.2)
	T.mx, T.my = PG.eyeLook(100, 100, -0.01, 1, 1, 1, false)
	check("décalage toujours borné à [-1, 1] (les yeux ne sortent pas du visage)", math.abs(T.mx) <= 1 and math.abs(T.my) <= 1)

	---------------------------------------------------------------- 5. Choix des pets et directeur
	suite("Lot 26 : choix des pets (rayon, hystérésis, plafond) et directeur (une seule boucle)")
	T.cands = {}
	for i = 1, 30 do
		T.cands[i] = { key = "p" .. i, x = i, z = 0 }
	end
	T.cands[31] = { key = "f1", x = 0.5, z = 0, follower = true, moving = true }
	T.cands[32] = { key = "f2", x = 0.6, z = 0, follower = true, moving = false }
	T.pick = PG.pick(T.c, T.cands, { x = 0, z = 0 }, {})
	check("au plus 12 retenus, les plus proches d'abord", #T.pick == 12 and T.pick[1] == "f2" and T.pick[2] == "p1")
	T.inPick = {}
	for _, k in ipairs(T.pick) do
		T.inPick[k] = true
	end
	check("suiveur EN MARCHE jamais retenu ; à l'arrêt oui", T.inPick.f1 == nil and T.inPick.f2 == true)
	T.c2 = PG.cfg({ PET_GAZE = { enabled = true, maxObjects = 24 } }, false)
	T.sub = {}
	for i = 20, 30 do
		T.sub[#T.sub + 1] = T.cands[i]
	end
	check("rayon 25 : pets de 20 à 25 studs retenus (6), de 26 à 30 non", #PG.pick(T.c2, T.sub, { x = 0, z = 0 }, {}) == 6)
	check("hystérésis : un pet déjà actif à 27 studs reste retenu (<= 25 x 1,15)", #PG.pick(T.c2, { { key = "a", x = 27, z = 0 } }, { x = 0, z = 0 }, { a = true }) == 1
		and #PG.pick(T.c2, { { key = "a", x = 27, z = 0 } }, { x = 0, z = 0 }, {}) == 0)
	T.cNoF = PG.cfg({ PET_GAZE = { enabled = true, followers = false } }, false)
	check("followers = false : aucun suiveur retenu", #PG.pick(T.cNoF, { { key = "f", x = 1, z = 0, follower = true } }, { x = 0, z = 0 }, {}) == 0)
	check("sans joueur (mort, pas de personnage) ou entrées invalides : personne", #PG.pick(T.c, T.cands, nil, {}) == 0 and #PG.pick(T.c, nil, { x = 0, z = 0 }, {}) == 0
		and #PG.pick(T.c, { { key = "n", x = 0 / 0, z = 0 } }, { x = 0, z = 0 }, {}) == 0)

	local function fakeHost(n)
		local H = { attrs = {}, sets = 0, unsets = 0, view = { x = 0, y = 2, z = 0 }, cands = {} }
		for i = 1, n do
			H.cands[i] = { key = "m" .. i, x = math.cos(i) * (i % 40), z = math.sin(i) * (i % 40) }
		end
		function H.viewer()
			return H.view
		end
		function H.candidates()
			return H.cands
		end
		function H.set(k, v)
			if v then
				H.sets = H.sets + 1
			elseif H.attrs[k] ~= nil then
				H.unsets = H.unsets + 1
			end
			H.attrs[k] = v and { x = v.x, z = v.z } or nil
		end
		function H.count()
			local c = 0
			for _ in pairs(H.attrs) do
				c = c + 1
			end
			return c
		end
		return H
	end
	T.H = fakeHost(80)
	T.D = PG.newDirector(Config, T.H, false)
	T.capOk = true
	for i = 1, 100 do
		T.H.view = { x = math.cos(i * 0.1) * 20, y = 2, z = math.sin(i * 0.1) * 20 }
		T.D.tick()
		if T.H.count() > 12 then
			T.capOk = false
		end
	end
	check("80 pets, joueur qui tourne pendant 10 s : jamais plus de 12 regards (pic " .. T.D.peak .. ")", T.capOk and T.D.peak == 12)
	T.setsBefore = T.H.sets
	T.D.tick()
	T.D.tick()
	check("joueur immobile : aucune réécriture d'attribut (pas de churn à 10 Hz)", T.H.sets == T.setsBefore)
	T.H.view = { x = 500, y = 2, z = 500 }
	T.D.tick()
	check("joueur loin : toutes les cibles retirées en un tick", T.H.count() == 0 and T.D.count() == 0)
	T.H.view = { x = 0, y = 2, z = 0 }
	T.D.tick()
	T.H.view = nil
	T.D.tick()
	check("joueur mort / sans personnage : toutes les cibles retirées", T.H.count() == 0)
	T.H.view = { x = 0, y = 2, z = 0 }
	T.D.tick()
	T.D.stop()
	check("arrêt (erreur) : toutes les cibles retirées", T.H.count() == 0 and T.D.count() == 0)
	T.Hm = fakeHost(80)
	T.Dm = PG.newDirector(Config, T.Hm, true)
	T.Dm.tick()
	check("mobile : au plus 6 regards", T.Hm.count() == 6)
	T.Hoff = fakeHost(10)
	T.Doff = PG.newDirector({ PET_GAZE = { enabled = false } }, T.Hoff, false)
	T.Doff.tick()
	check("flag coupé : le directeur ne pose rien", T.Hoff.sets == 0 and T.Hoff.count() == 0)

	---------------------------------------------------------------- 6. Sources : intégration sans conflit
	suite("Lot 26 : intégration (un seul écrivain par modèle, EnvAnim, PetAnim)")
	T.cli = fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua")
	T.pgc = fs.readFile("roblox/src/StarterPlayerScripts/PetGaze.client.lua"):gsub("%-%-[^\n]*", "") -- code seul (commentaires retirés)
	T.ani = fs.readFile("roblox/src/StarterPlayerScripts/Animations.client.lua")
	T.env = fs.readFile("roblox/src/StarterPlayerScripts/EnvAnim.client.lua")
	T.loops = 0
	for _ in T.pgc:gmatch("while true do") do
		T.loops = T.loops + 1
	end
	check("PetGaze.client : UNE seule boucle, cadencée par cfg.dt (<= 10 Hz), aucune écriture de CFrame (PivotTo / CFrame =)", T.loops == 1 and has(T.pgc, "task.wait(director.cfg.dt)")
		and not has(T.pgc, "PivotTo") and not has(T.pgc, ".CFrame =") and not has(T.pgc, "RenderStepped") and not has(T.pgc, "Heartbeat"))
	check("PetGaze.client : flag coupé = retour AVANT toute boucle ; erreur = cibles retirées", (T.pgc:find("if not cfg.enabled then", 1, true) or math.huge) < (T.pgc:find("while true do", 1, true) or 0) and has(T.pgc, "pcall(director.stop)"))
	check("Client : lacet appliqué DANS le PivotTo de la respiration (Bob) et du suivi, seulement s'il est non nul (sinon base intacte)",
		has(T.cli, "local gz = Gaze.step(m, base, dt)") and has(T.cli, "local gz = Gaze.step(m, target, dt)") and select(2, T.cli:gsub("if gz ~= 0 then", "")) == 2)
	check("Client : attribut GazeAt lu seulement (jamais posé par Client)", has(T.cli, 'm:GetAttribute("GazeAt")') and not has(T.cli, 'SetAttribute("GazeAt"'))
	check("Animations : yeux mêlés vers la caméra via PetGaze.eyeLook, désactivables (gazeCfg.eyes)", has(T.ani, "PetGaze.eyeLook(") and has(T.ani, "if gazeCfg.eyes then"))
	check("EnvAnim : aucune pièce d'un modèle Bob / Follower / PetFace n'est animée (garde inPet)", has(T.env, "or inPet(inst) then") and has(T.env, '{ "Bob", "Follower", "PetFace" }'))
	T.paw = fs.readFile("roblox/src/StarterPlayerScripts/PetAnimWorld.client.lua")
	check("PetAnimWorld : pose relative à la racine (compatible avec une rotation rigide du modèle)", has(T.paw, "racine.CFrame * repos * pose") and not has(T.paw, "GazeAt"))

	---------------------------------------------------------------- 7. Runtime factice : PetGaze.client
	suite("Lot 26 : PetGaze.client exécuté (runtime factice) : attributs, plafond, retrait, flag coupé")
	local function gazeRun(enabled, label)
		local RT = newRuntime and newRuntime({ fs = fs, luau = luau, placeId = Config.Game.Places.game })
		if not RT then
			return nil
		end
		RT.buildTree("roblox/src", false)
		local shared = RT.services.ReplicatedStorage:FindFirstChild("Shared")
		local cfgRT = RT.require(shared:FindFirstChild("Config"))
		cfgRT.PET_GAZE.enabled = enabled
		local p = RT.addPlayer("Gaze" .. label, 26026, { from = "hub" })
		RT.setLocalPlayer(p)
		p:LoadCharacterAsync() -- racine en (0, 5, 40)
		local CS = RT.services.CollectionService
		local pets = {}
		local function mkPet(x, z, tag)
			local m = RT.instance("Model", "Pet")
			local part = RT.instance("Part", "Body")
			part.Parent = m
			m.PrimaryPart = part
			m:PivotTo(RT.cf(x, 1, z))
			m.Parent = RT.workspace
			CS:AddTag(m, tag)
			pets[#pets + 1] = m
			return m
		end
		for i = 1, 15 do
			mkPet(math.cos(i) * 8, 40 + math.sin(i) * 8, "Bob") -- 15 pets à 8 studs
		end
		for i = 1, 5 do
			mkPet(100 + i, 40, "Bob") -- 5 pets loin
		end
		local fol = mkPet(2, 42, "Follower")
		fol:SetAttribute("OwnerId", 26026)
		local hum = p.Character:FindFirstChildOfClass("Humanoid")
		hum.MoveDirection = RT.vec(1, 0, 0) -- propriétaire en marche
		local waiting0 = #RT.waiting
		local client = RT.buildClient("roblox/src")
		RT.task.spawn(function()
			RT.runScript(client.PetGaze)
		end)
		return { RT = RT, pets = pets, fol = fol, hum = hum, p = p, waiting0 = waiting0 }
	end
	local function gazing(run)
		local n, far, folOn = 0, 0, false
		for i, m in ipairs(run.pets) do
			if m:GetAttribute("GazeAt") ~= nil then
				n = n + 1
				if i > 15 and i <= 20 then
					far = far + 1
				end
				if m == run.fol then
					folOn = true
				end
			end
		end
		return n, far, folOn
	end
	local off = gazeRun(false, "Off")
	if off then
		off.RT.step(2)
		check("PET_GAZE.enabled = false : aucun attribut, aucune boucle en attente, aucune erreur", gazing(off) == 0 and #off.RT.waiting == off.waiting0 and #off.RT.errors == 0)
	end
	local on = gazeRun(true, "On")
	if on then
		local RT = on.RT
		RT.step(1)
		T.n, T.far, T.folOn = gazing(on)
		check("joueur près de 15 pets : 12 regards (plafond), aucun pet lointain, suiveur en marche exclu" .. (#RT.errors > 0 and (" : " .. tostring(RT.errors[1])) or ""),
			T.n == 12 and T.far == 0 and not T.folOn and #RT.errors == 0)
		on.hum.MoveDirection = RT.vec(0, 0, 0)
		RT.step(0.5)
		T.n2, _, T.folOn2 = gazing(on)
		check("propriétaire à l'arrêt : le suiveur regarde aussi (toujours <= 12)", T.folOn2 and T.n2 <= 12)
		T.victim = nil
		for i = 1, 15 do
			if on.pets[i]:GetAttribute("GazeAt") ~= nil then
				T.victim = on.pets[i]
			end
		end
		if T.victim then
			T.victim:Destroy()
		end
		RT.step(0.5)
		check("pet détruit en plein regard : aucune erreur, plafond respecté", #RT.errors == 0 and gazing(on) <= 12)
		local root = on.p.Character:FindFirstChild("HumanoidRootPart")
		root.Position = RT.vec(600, 5, 600)
		RT.step(0.5)
		check("joueur parti à 600 studs : tous les attributs retirés (retour à l'orientation d'origine)", gazing(on) == 0)
		root.Position = RT.vec(0, 5, 40)
		RT.step(0.5)
		on.hum.Health = 0
		RT.step(0.5)
		check("joueur mort : tous les attributs retirés", gazing(on) == 0 and #RT.errors == 0)
	end

	---------------------------------------------------------------- 8. Cibles tactiles (P4-6)
	suite("Lot 26 : cibles tactiles >= 44 px (colonne de droite, Passer, ✕, panneaux)")
	T.devices = { { 390, 844 }, { 360, 640 }, { 844, 390 }, { 640, 360 }, { 820, 1180 }, { 1180, 820 }, { 1920, 1080 }, { 1366, 768 }, { 2560, 1080 }, { 1000, 600 } }
	T.sideOk, T.sideWhy = true, ""
	for _, d in ipairs(T.devices) do
		local vw, vh = d[1], d[2]
		local sd = Layout.side(vw, vh, 6)
		local r, s = Layout.rects(vw, vh, 6)
		local nav = { x = r.nav.x * s, y = r.nav.y * s, w = r.nav.w * s, h = r.nav.h * s }
		local col = { x = sd.x, y = sd.top, w = sd.size, h = sd.bottom - sd.top }
		local c = Layout.centerRect(vw, vh)
		local center = { x = c.x * s, y = c.y * s, w = c.w * s, h = c.h * s }
		local ok = sd.size >= 44 and col.x >= 0 and col.y >= 0 and col.x + col.w <= vw and col.y + col.h <= vh and not Layout.overlap(col, nav) and not Layout.overlap(col, center)
		if not ok then
			T.sideOk, T.sideWhy = false, vw .. "x" .. vh
		end
	end
	check("colonne de droite (évolution, arène, carte) sur 10 écrans : 44 px, dans l'écran, jamais sur le menu ni au centre " .. T.sideWhy, T.sideOk)
	T.ys = Layout.SIDE.y
	check("colonne : 3 boutons de 44 px espacés de 4 px (aucun chevauchement entre eux), mini-carte dessous",
		T.ys.ArenaButton - T.ys.EvolveButton == 48 and T.ys.MiniMapToggle - T.ys.ArenaButton == 48 and T.ys.MiniMap - T.ys.MiniMapToggle == 48)
	check("téléphone paysage 844x390 : colonne déplacée à gauche du menu ; PC 1920x1080 : au bord (8 px)", Layout.side(844, 390, 6).right > 50 and Layout.side(1920, 1080, 6).right == 8)
	T.bu = fs.readFile("roblox/src/StarterPlayerScripts/BattleUi.lua")
	T.ev = fs.readFile("roblox/src/StarterPlayerScripts/EvolveUi.lua")
	T.mm = fs.readFile("roblox/src/StarterPlayerScripts/MiniMapUi.lua")
	check("ArenaButton, EvolveButton, MiniMapToggle : 44 x 44 (étaient 34)", has(T.bu, 'Name = "ArenaButton", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0.3, -48), Size = UDim2.fromOffset(44, 44)')
		and has(T.ev, "Position = UDim2.new(1, -8, 0.3, -96), Size = UDim2.fromOffset(44, 44)") and has(T.mm, "btn.Size = UDim2.fromOffset(44, 44)") and not has(T.bu .. T.ev .. T.mm, "fromOffset(34, 34)"))
	check("Client : colonne replacée au changement de taille d'écran (Layout.side)", has(T.cli, "Layout.side(vs.X, vs.Y, #navDefs)") and has(T.cli, 'GetPropertyChangedSignal("ViewportSize"):Connect(placeSide)'))
	check("« Passer › » : zone d'appui 58 x 44 à DROITE de la carte (ne recouvre plus son texte), pastille conservée ; ✕ de l'offre 44 x 44 ; ✕ des panneaux 44 x 44",
		has(T.cli, 'Name = "SkipHit", AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(1, 4, 0, 0), Size = UDim2.fromOffset(58, 44)') and not has(T.cli, "Size = UDim2.fromOffset(62, 18), BackgroundColor3 = COL.panel, Text = \"Passer ›\", Font = FONT, TextSize = 12, TextColor3 = COL.text, Visible = false")
			and has(T.cli, "Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(44, 44), BackgroundTransparency = 1, Text = \"\", ZIndex = 3 }, offerCard)")
			and has(T.cli, "Position = UDim2.new(1, -10, 0, 4), Size = UDim2.fromOffset(44, 44), BackgroundColor3 = COL.panel, Text = \"✕\""))
	T.pr = fs.readFile("roblox/src/StarterPlayerScripts/ProtectionsUi.client.lua")
	T.hen = fs.readFile("roblox/src/StarterPlayerScripts/HenUi.lua")
	T.tr = fs.readFile("roblox/src/StarterPlayerScripts/TradeUi.lua")
	check("Protections (Fermer, achats), Mère Poule (Suivant, Réécouter, réponses), Échanges (✕), arène (✕), boutons de base, PNJ : 44 px",
		has(T.pr, "Size = UDim2.fromOffset(92, 44)") and has(T.pr, "Size = UDim2.fromOffset(w, 44)") and has(T.hen, "Size = UDim2.fromOffset(104, 44)") and has(T.hen, "Size = UDim2.fromOffset(112, 44)")
			and has(T.hen, '126, 44)') and has(T.tr, "S.pickerClose = button(S.picker, \"✕\", COL.cancel, { Size = UDim2.fromOffset(44, 44)") and has(T.bu, "Size = UDim2.fromOffset(44, 44), Text = \"\", BackgroundTransparency = 1, ZIndex = 32")
			and has(T.cli, "local doorBtn = make(\"TextButton\", { Size = UDim2.fromOffset(160, 44)") and has(T.cli, "Size = UDim2.new(0.5, -18, 0, 44)") and has(T.cli, "Size = UDim2.fromOffset(140, 44), Text = Config.PROMISE.button"))
	T.audit = fs.readFile("roblox/audit/P4_6_CIBLES.md")
	check("audit P4_6_CIBLES.md présent (recherche systématique, correctif par bouton)", has(T.audit, "ArenaButton") and has(T.audit, "Passer") and has(T.audit, "Non corrigé"))

	---------------------------------------------------------------- 9. Infobulles (P4-5)
	suite("Lot 26 : infobulles missions, classement, bonus, Activités, Échanges, Protections")
	T.okT, T.whyT = TD.check()
	check("textes courts (<= 90), sans emoji de créature (" .. T.whyT .. ")", T.okT)
	T.iconsOk = true
	for _, t in pairs(TD.BY_NAME) do
		T.iconsOk = T.iconsOk and t.icon ~= nil and Config.ICONS[t.icon] ~= nil
	end
	for _, t in ipairs(TD.BY_TEXT) do
		T.iconsOk = T.iconsOk and t.icon ~= nil and Config.ICONS[t.icon] ~= nil
	end
	check("chaque infobulle a une icône PNG connue (Config.ICONS)", T.iconsOk)
	local function title(name, text)
		local r = TD.resolve(name, text)
		return r and r.title or nil
	end
	check("Missions : onglets Histoire, Énigme, Quotidiennes ; bouton Réclamer", title(nil, "📜 Histoire") == "Histoire" and title(nil, "🔮 Énigme") == "Énigme" and title(nil, "🎯 Quotidiennes") == "Quotidiennes" and title(nil, "Réclamer") == "Réclamer")
	check("Classement : bouton Top (nom) et « 🏆 Combat classé »", title("Nav_top", "") == "Top" and title(nil, "🏆 Combat classé") == "Combat classé")
	check("Bonus : onglets Bonus, Calendrier, Agenda", title(nil, "🎁 Bonus") == "Bonus du jour" and title(nil, "📅 Calendrier") == "Calendrier" and title(nil, "📆 Agenda") == "Agenda")
	check("Activités : onglet, Couver, Récupérer, bouton du boss (nom « Hit »)", title(nil, "🗺️ Activités") == "Activités" and title(nil, "Couver") == "Couveuse" and title(nil, "Récupérer") == "Récupérer" and title("Hit", "⚔️") == "Frapper le boss")
	check("Échanges : Échanger, Proposer, Accepter, Refuser, Confirmer", title(nil, "Échanger ") == "Échanger" and title(nil, "Proposer") == "Proposer" and title(nil, "✅ Accepter") == "Accepter"
		and title(nil, "✖ Refuser") == "Refuser" and title(nil, "Confirmer") == "Confirmer")
	check("Protections : achat en pièces, en Robux", title(nil, "Pièces : 800") == "Protection en pièces" and title(nil, "Robux : R$ 45") == "Achat en Robux" and title(nil, "Robux : bientôt") == "Achat en Robux")
	check("boutons du lot 26 : Évolution, Carte, Passer le tutoriel", title("EvolveButton", "✨") == "Évolution" and title("MiniMapToggle", "🗺") == "Carte" and title("SkipHit", "") == "Passer l'étape")
	check("pas de faux positif : « Bonusé », « Agendas », « Recouver », « Indisponible »", TD.resolve(nil, "Bonusé") == nil and TD.resolve(nil, "Agendas") == nil and TD.resolve(nil, "Recouver") == nil and TD.resolve(nil, "Indisponible") == nil)
	check("règles anciennes intactes (Vendre, Combattre, Ouvrir)", title(nil, "Vendre 25") == "Vendre" and title(nil, "Combattre !") == "Combattre" and title(nil, "Ouvrir") == "Ouvrir")

	---------------------------------------------------------------- 10. Bout en bout : vrai serveur + Client + Tooltips + PetGaze
	suite("Lot 26 : bout en bout (Main.server.lua + Client + Tooltips + PetGaze + Animations) : démarrage, « Passer › » d'un appui (une étape)")
	local RT = newRuntime and newRuntime({ fs = fs, luau = luau, placeId = Config.Game.Places.game })
	if not RT then
		return
	end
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
	T.skips = 0
	Remotes:FindFirstChild("Action").OnServerEvent:Connect(function(_, action)
		if action == "onbNext" then
			T.skips = T.skips + 1
		end
	end)
	T.me = RT.addPlayer("Lot26", 26001, { from = "hub", partyId = "L26", size = 1, late = false })
	RT.setLocalPlayer(T.me)
	RT.step(2)
	for _, name in ipairs({ "Client", "Tooltips", "PetGaze", "Animations" }) do
		RT.task.spawn(function()
			RT.runScript(client[name])
		end)
	end
	RT.step(4)
	check("démarrage des scripts client sans erreur" .. errs(), #RT.errors == 0)
	T.hit = named("SkipHit")
	T.pill = T.hit and T.hit:FindFirstChild("Pill")
	check("« Passer › » : zone SkipHit et pastille « Pill » créées", T.hit ~= nil and T.pill ~= nil and T.pill.Text == "Passer ›")
	if T.hit and T.pill then
		RT.fire(T.hit, "Activated")
		RT.step(0.2)
		check("un appui : « onbNext » envoyé tout de suite (une étape sautée), pastille en attente « … »" .. errs(), T.skips == 1 and T.pill.Text == "…")
		RT.fire(T.hit, "Activated")
		RT.step(0.2)
		check("double appui rapide : pas de seconde demande (une seule étape sautée)", T.skips == 1)
		RT.step(2)
		check("la pastille revient à « Passer › »" .. errs(), T.pill.Text == "Passer ›" and #RT.errors == 0)
	end
	RT.step(5)
	check("fin du scénario sans erreur (après 5 s de plus, boucles PetGaze / Animations actives)" .. errs(), #RT.errors == 0)
end
