--!nocheck
-- Tests permanents de l'AUDIT DES ANIMATIONS DE COMBAT (2026-12-16, roblox/audit/COMBAT_ANIMATIONS.md) : chronologie d'un tour (cases, K.O., resserrement, vitesses),
-- retours de jeu (secousse plafonnée, flash du pet touché, gonflement des nombres, réglage de réduction), placement des étiquettes (jamais sur les cartes de PV, la
-- grille ni la narration), machine à écrire à temps réel (30 / 60 FPS), écran de fin différé (borné), puis dans le runtime factice : BattleScene (flash restauré,
-- chute K.O., « Passer », destruction en pleine animation), BattleUi (régression FX.hits, effets de type au-dessus de rien d'important, fin différée + choix en
-- file) et TypeFx (vitesse, ZIndex imposé). Ne remplace pas un playtest Studio : le rendu n'est pas vu ici.
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime } (tests/run.luau ou tests/run_combat_anim.py).
-- Style : pas de `+=`, pas de `continue`, pas de math.atan2, pas de math.random (Park-Miller 48271), état partagé dans la table T.
return function(env)
	local check, suite, luau, fs, newRuntime = env.check, env.suite, env.luau, env.fs, env.newRuntime
	local T = {}
	local color = {
		fromRGB = function(r, g, b)
			return { R = r / 255, G = g / 255, B = b / 255 }
		end,
	}
	local function load(path, name, environment)
		return luau.load(fs.readFile(path), { debugName = name, environment = environment })()
	end
	local L = load("roblox/src/ReplicatedStorage/BattleLayout.lua", "BattleLayout")
	local Config = load("roblox/src/ReplicatedStorage/Config.lua", "Config", { Color3 = color })
	local Battle = load("roblox/src/ReplicatedStorage/Battle.lua", "Battle")
	local function near(a, b, eps)
		return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 1e-6)
	end
	local function rng(seed)
		local s = seed
		return function()
			s = (s * 48271) % 2147483647
			return s / 2147483647
		end
	end

	---------------------------------------------------------------- 1. Chronologie d'un tour
	suite("Chronologie : cases de 0,6 s (1,0 s après un spécial), impact à 0,16 s, chute K.O., tour <= 4 s, vitesses")
	local hit = function(side, extra)
		local e = { t = "hit", side = side, dmg = 9, mul = 1, p = 6, hp = 50 }
		for k, v in pairs(extra or {}) do
			e[k] = v
		end
		return e
	end
	local tl = L.timeline({ hit(1), hit(2) }, 1)
	check(
		"Deux coups : départs à 0 et 0,6 s, impacts à 0,16 et 0,76 s, total 1,4 s (fin de case + 0,2 s)",
		#tl.items == 2 and near(tl.items[1].at, 0) and near(tl.items[2].at, 0.6) and near(tl.items[1].impact, 0.16) and near(tl.items[2].impact, 0.76) and near(tl.total, 1.4)
	)
	check("Coup visible : 0,96 s, dans la règle 0,6 à 1,2 s", L.HIT_SECONDS >= 0.6 and L.HIT_SECONDS <= 1.2 and near(L.HIT_SECONDS, L.IMPACT + 0.8))
	local tls = L.timeline({ hit(1, { special = true, skill = "strike" }), hit(2) }, 1)
	check("Spécial en premier : le coup suivant attend 1,0 s (l'effet de type de 1,2 s n'est plus recouvert)", near(tls.items[2].at, L.SPECIAL_STEP) and L.SPECIAL_STEP >= 1.0)
	local tlk = L.timeline({ hit(1, { hp = 0, dmg = 40 }), { t = "swap", side = 2, to = 2, p = 3, forced = true } }, 1)
	check(
		"Coup fatal (hp = 0) : chute K.O. programmée après le recul (impact + 0,3 s) sur la cible, total qui couvre la chute",
		tlk.items[1].ko == 2 and near(tlk.items[1].koAt, 0.16 + L.KO_DELAY) and tlk.total >= tlk.items[1].koAt + L.KO_SECONDS - 1e-9
	)
	check("Coup non fatal : aucune chute programmée", tl.items[1].ko == nil and tl.items[1].koAt == nil)
	local tl2, tl3 = L.timeline({ hit(1), hit(2) }, 2), L.timeline({ hit(1), hit(2) }, 3)
	check(
		"Vitesse 2x / 3x : toute la chronologie divisée par 2 / 3 (effets de type, sons et scène restent synchrones)",
		near(tl2.items[2].at, 0.3) and near(tl3.items[2].at, 0.2) and near(tl2.total, 0.7) and near(tl3.items[2].impact, 0.76 / 3)
	)
	check(
		"Vitesse absurde (0, NaN, 99, texte) : bornée entre 1x et 3x",
		near(L.timeline({ hit(1), hit(2) }, 0).items[2].at, 0.6)
			and near(L.timeline({ hit(1), hit(2) }, 0 / 0).items[2].at, 0.6)
			and near(L.timeline({ hit(1), hit(2) }, 99).items[2].at, 0.2)
			and near(L.timeline({ hit(1), hit(2) }, "x").items[2].at, 0.6)
	)
	check(
		"Aucun événement / entrée invalide : chronologie vide, durée 0, sans erreur",
		L.timeline({}, 1).total == 0 and #L.timeline(nil, 1).items == 0 and L.timeline("x").total == 0 and #L.timeline({ 1, "a", {} }, 1).items == 0
	)
	local many = {}
	for i = 1, 12 do
		many[i] = hit(i % 2 + 1, { special = i % 3 == 0 })
	end
	local tlm = L.timeline(many, 1)
	check("Tour surchargé (12 coups, spéciaux) : resserré à 4 s au plus (référence §3.3), ordre conservé", tlm.visible <= L.TURN_MAX + 1e-9 and tlm.total <= L.TURN_MAX + 1e-9 and (function()
		for i = 2, #tlm.items do
			if tlm.items[i].at < tlm.items[i - 1].at - 1e-9 then
				return false
			end
		end
		return true
	end)())
	-- vrais combats du moteur : chaque tour tient en 4 s, chaque K.O. a sa chute, la fin visible ne dépasse jamais l'attente maximale de l'écran de fin
	T.fights, T.turns, T.maxVis, T.koMiss, T.order = 0, 0, 0, 0, true
	local rnd = rng(20261216)
	local skills = { "strike", "drain", "heal", "guard", "stun", "focus", "freeze", "chain", "bulwark" }
	for fi = 1, 40 do
		local function team(off)
			local t = {}
			for k = 1, 3 do
				t[k] = Battle.rawUnit({
					p = 1 + ((fi * 7 + k * 3 + off) % 20),
					type = ({ "Feu", "Eau", "Nature" })[k],
					skill = skills[1 + ((fi + k + off) % #skills)],
					tier = 2 + ((fi + k) % 4),
					level = 1 + ((fi + off) % 5),
				})
			end
			return t
		end
		local st = Battle.new(5000 + fi, team(0), team(5))
		T.fights = T.fights + 1
		local n = 0
		while not st.over and n < 80 do
			n = n + 1
			local act = Battle.aiAction(st, 1)
			if rnd() < 0.1 then
				act = { kind = "swap", to = 1 + math.floor(rnd() * 3) }
			end
			local evs = Battle.turn(st, act)
			T.turns = T.turns + 1
			for _, sp in ipairs({ 1, 2, 3 }) do
				local t1 = L.timeline(evs, sp)
				T.maxVis = math.max(T.maxVis, t1.visible * sp)
				for i, it in ipairs(t1.items) do
					local ev = evs[it.index]
					if ev.t == "hit" and type(ev.hp) == "number" and ev.hp <= 0 and it.koAt == nil then
						T.koMiss = T.koMiss + 1
					end
					if i > 1 and it.at < t1.items[i - 1].at - 1e-9 then
						T.order = false
					end
				end
			end
		end
	end
	check(
		"Vrais combats du moteur (" .. T.fights .. " combats, " .. T.turns .. " tours, 3 vitesses) : chaque tour visible en 4 s au plus à 1x (max " .. string.format("%.2f", T.maxVis) .. " s)",
		T.turns > 100 and T.maxVis <= L.TURN_MAX + 1e-9
	)
	check("Vrais combats : chaque coup fatal du moteur a sa chute K.O. ; l'ordre des événements est conservé", T.koMiss == 0 and T.order)
	check(
		"Écran de fin : attente bornée entre 0 et 3 s (END_WAIT_MAX), entrée invalide = 0",
		L.endWait(10, 9) == 1 and L.endWait(100, 0) == L.END_WAIT_MAX and L.endWait(1, 5) == 0 and L.endWait(nil, 1) == 0 and L.endWait(0 / 0, 1) == 0 and L.TURN_MAX <= L.END_WAIT_MAX + 1
	)
	check(
		"soundPlan suit la même chronologie (attaque, spécial, changement aux mêmes instants que la scène)",
		(function()
			local evs = { hit(1, { special = true, skill = "strike" }), hit(2), { t = "swap", side = 1, to = 2, p = 4 } }
			local plan = L.soundPlan(Config, evs, {
				typeOf = function()
					return "Feu"
				end,
				speed = 1,
				attackSounds = true,
			})
			local t2 = L.timeline(evs, 1)
			return #plan == 3 and near(plan[1].at, t2.items[1].at) and near(plan[2].at, t2.items[2].at) and near(plan[3].at, t2.items[3].at)
		end)()
	)

	---------------------------------------------------------------- 2. Retours de jeu (logique pure)
	suite("Retours de jeu : secousse plafonnée, gros coups seulement, réglage de réduction")
	local P0 = L.punchSettings({})
	local Pm = L.punchSettings({ reduced = true })
	local Pr = L.punchSettings({ reduceMotion = true })
	local Pn = L.punchSettings({ shake = false })
	local Poff = L.punchSettings({ punch = false })
	check("Par défaut : flash, gonflement, secousse 5 px ; mobile : secousse à 60 % (3 px)", P0.on and P0.flash and P0.pop and P0.shake == 5 and near(Pm.shake, 3) and Pm.pop)
	check("Effets réduits partout (Config.REVEAL.forceReduced) : ni secousse ni gonflement, flash conservé (lisibilité du coup)", Pr.shake == 0 and Pr.pop == false and Pr.flash == true)
	check(
		"Config.BATTLE_FX.shake = false : secousse coupée seule ; punch = false : tout coupé (comportement d'avant)",
		Pn.shake == 0 and Pn.pop and Poff.on == false and Poff.flash == false and Poff.pop == false and Poff.shake == 0
	)
	check("Config.BATTLE_FX porte les réglages punch et shake (activés)", Config.BATTLE_FX.punch == true and Config.BATTLE_FX.shake == true)
	check(
		"Poids : spécial, super efficace, K.O. ou >= 25 % des PV max = gros coup ; petit coup = léger ; pas un coup = nil",
		L.hitWeight(hit(1, { special = true })) == "heavy"
			and L.hitWeight(hit(1, { mul = 1.5 })) == "heavy"
			and L.hitWeight(hit(1, { hp = 0 })) == "heavy"
			and L.hitWeight(hit(1, { dmg = 30 }), 100) == "heavy"
			and L.hitWeight(hit(1, { dmg = 10 }), 100) == "light"
			and L.hitWeight({ t = "heal" }) == nil
			and L.hitWeight(nil) == nil
	)
	check(
		"Secousse : seulement sur gros coup, pleine sur K.O. / super efficace, 70 % sinon, jamais > 5 px, 0 si réglage coupé",
		L.shakeAmp("light", P0, hit(1)) == 0
			and L.shakeAmp("heavy", P0, hit(1, { hp = 0 })) == 5
			and near(L.shakeAmp("heavy", P0, hit(1, { special = true })), 3.5)
			and L.shakeAmp("heavy", Pr, hit(1, { hp = 0 })) == 0
			and L.shakeAmp("heavy", { shake = 999 }, hit(1, { hp = 0 })) == 5
	)
	T.shOk = true
	for i = 0, 300 do
		local t = i * 0.001
		local dx, dy = L.shakeOffset(t, 0.22, 99)
		if math.abs(dx) > 5 + 1e-9 or math.abs(dy) > 5 + 1e-9 then
			T.shOk = false
		end
	end
	local ex, ey = L.shakeOffset(0.22, 0.22, 5)
	local nx, ny = L.shakeOffset(-1, 0.22, 5)
	check(
		"Décalage de secousse : |dx|, |dy| <= 5 px à chaque instant (même amplitude demandée 99), nul à la fin et avant le début",
		T.shOk and ex == 0 and ey == 0 and nx == 0 and ny == 0 and L.PUNCH.shakeSeconds <= 0.3
	)
	T.popOk = true
	for _, base in ipairs({ 14, 18, 20, 22 }) do
		for _, small in ipairs({ true, false }) do
			for i = 0, 10 do
				local s = L.popSize(base, 1.5, i / 10, small)
				if s > L.POP_MAX + 1e-9 or s < base - 1e-9 then
					T.popOk = false
				end
			end
		end
	end
	check(
		"Gonflement des nombres : jamais au-dessus de 22 px (POP_MAX <= plafond mobile) ni sous la taille de base ; revient à la base à la fin",
		T.popOk and L.POP_MAX <= L.TEXT_MAX.mobile and near(L.popSize(18, 1.35, 1, true), 18) and L.popSize(18, 1.35, 0, false) > 18 and L.PUNCH.popSeconds <= 0.2
	)

	---------------------------------------------------------------- 3. Étiquettes flottantes et narration
	suite("Étiquettes flottantes : jamais sur les cartes de PV, la grille ni la narration ; narration à temps réel")
	local DEVICES = {
		{ 360, 640 },
		{ 320, 568 },
		{ 375, 667 },
		{ 390, 844 },
		{ 412, 915 },
		{ 360, 480 },
		{ 640, 360 },
		{ 568, 320 },
		{ 667, 375 },
		{ 844, 390 },
		{ 932, 430 },
		{ 480, 360 },
		{ 1280, 720 },
		{ 1920, 1080 },
		{ 768, 1024 },
		{ 1024, 768 },
		{ 2560, 1440 },
	}
	T.boxes, T.bad, T.outside, T.badList = 0, 0, 0, {}
	for _, d in ipairs(DEVICES) do
		local R = L.rects(d[1], d[2], nil)
		for side = 1, 2 do
			local a = L.anchor(side, d[1], d[2], nil)
			for _, txt in ipairs({ "-12", "-120 ✨", "▲ Super efficace !", "▼ Peu efficace" }) do
				for _, lift in ipairs({ 14, 50 }) do
					local w = L.popupWidth(txt, 22)
					local x, y = L.popupBox(R, a.x, a.y - lift, w, 32, 40)
					local b = { x = x - w / 2, y = y - 40 - 16, w = w, h = 32 + 40 }
					T.boxes = T.boxes + 1
					local hitObs = false
					for _, o in ipairs({ R.foeCard, R.meCard, R.grid, R.fullLog }) do
						if L.overlap(b, o) then
							hitObs = true
						end
					end
					if hitObs then
						T.bad = T.bad + 1
						if #T.badList < 4 then
							T.badList[#T.badList + 1] = d[1] .. "x" .. d[2] .. " côté " .. side
						end
					end
					local A = R.area
					if b.x < A.x - 1e-6 or b.y < A.y - 1e-6 or b.x + b.w > A.x + A.w + 1e-6 or b.y + b.h > A.y + A.h + 1e-6 then
						T.outside = T.outside + 1
					end
				end
			end
		end
	end
	check(
		"Matrice de "
			.. #DEVICES
			.. " écrans x 2 côtés x 4 textes x 2 hauteurs ("
			.. T.boxes
			.. " trajets) : aucun trajet de nombre ou de message sur une carte de PV, la grille d'actions ou la narration ("
			.. T.bad
			.. " ; "
			.. table.concat(T.badList, ", ")
			.. ")",
		T.bad == 0
	)
	check("Matrice : chaque trajet reste dans la zone utile de l'écran (" .. T.outside .. " hors zone)", T.outside == 0)
	check(
		"popupBox : entrée invalide renvoyée telle quelle, sans erreur",
		(function()
			local x, y = L.popupBox(nil, 5, 6)
			local x2, y2 = L.popupBox({}, 7, 8)
			return x == 5 and y == 6 and x2 == 7 and y2 == 8
		end)()
	)
	check(
		"Largeur estimée d'une étiquette : bornée 40..220, compte les caractères UTF-8 (pas les octets)",
		L.popupWidth("", 18) == 40 and L.popupWidth(string.rep("a", 200), 22) == 220 and L.popupWidth("ééé", 18) == L.popupWidth("aaa", 18)
	)
	-- machine à écrire : même heure de fin à 30 et à 60 FPS
	local function finish(fps, n, sp)
		local t, steps = 0, 0
		while L.typeIndex(t, n, sp) < n and steps < 100000 do
			t = t + 1 / fps
			steps = steps + 1
		end
		return t
	end
	local f30, f60 = finish(30, 40, 1), finish(60, 40, 1)
	check(
		"Narration : une ligne de 40 coupures finit à la même heure à 30 et à 60 FPS (écart <= 1 image à 30 FPS : " .. string.format("%.3f / %.3f s", f30, f60) .. ")",
		math.abs(f30 - f60) <= 1 / 30 + 1e-9 and f60 <= 0.8
	)
	check(
		"Narration : 3x trois fois plus rapide ; n = 0 -> 0 ; temps négatif -> première coupure",
		finish(60, 40, 3) < f60 / 2 and L.typeIndex(1, 0, 1) == 0 and L.typeIndex(-5, 10, 1) == 1 and L.typeIndex(1e9, 10, 1) == 10
	)

	---------------------------------------------------------------- 4. BattleScene dans le runtime factice
	local RT = newRuntime({ fs = fs, luau = luau, placeId = 0 })
	if RT == nil then
		return
	end
	T.err0 = #RT.errors
	local env2 = {}
	for k, v in pairs(RT.env) do
		env2[k] = v
	end
	-- UDim2 lisible (le runtime factice renvoie une table vide) : la secousse se mesure sur la position du ViewportFrame
	local function udim(a, b, c, d)
		if c == nil then
			return { X = { Scale = 0, Offset = a or 0 }, Y = { Scale = 0, Offset = b or 0 } }
		end
		return { X = { Scale = a or 0, Offset = b or 0 }, Y = { Scale = c or 0, Offset = d or 0 } }
	end
	env2.UDim2 = {
		fromOffset = function(x, y)
			return udim(x, y)
		end,
		fromScale = function(x, y)
			return { X = { Scale = x or 0, Offset = 0 }, Y = { Scale = y or 0, Offset = 0 } }
		end,
		new = function(a, b, c, d)
			return udim(a, b, c or 0, d or 0)
		end,
	}
	local BattleScene = luau.load(fs.readFile("roblox/src/StarterPlayerScripts/BattleScene.lua"), { debugName = "BattleScene", environment = env2 })()
	local BattleUi = luau.load(fs.readFile("roblox/src/StarterPlayerScripts/BattleUi.lua"), { debugName = "BattleUi", environment = env2 })()
	local TypeFx = luau.load(fs.readFile("roblox/src/StarterPlayerScripts/TypeFx.lua"), { debugName = "TypeFx", environment = env2 })()
	local TypeFxData = load("roblox/src/ReplicatedStorage/TypeFx.lua", "TypeFxData")
	local function findAll(root, name)
		local out = {}
		for _, d in ipairs(root:GetDescendants()) do
			if d.Name == name then
				out[#out + 1] = d
			end
		end
		return out
	end
	local function ofClass(root, cls)
		local out = {}
		for _, d in ipairs(root:GetDescendants()) do
			if d.ClassName == cls then
				out[#out + 1] = d
			end
		end
		return out
	end
	local function newGui()
		local g = RT.instance("ScreenGui", "gui")
		g.Enabled = true
		return g
	end
	local function mkView()
		return Battle.view(Battle.new(4242, Battle.towerTeam(Config, 2), Battle.towerTeam(Config, 5)))
	end
	local function mkScene(extra)
		local gui = newGui()
		local sounds = {}
		local o = {
			gui = gui,
			Config = Config,
			Battle = Battle,
			Layout = L,
			player = { DisplayName = "Moi", UserId = 1 },
			payload = { duel = true },
			view = mkView(),
			foeName = "Rival",
			floor = 0,
			reduced = false,
			specialState = function(u)
				return BattleUi.specialState(Config, Battle, u)
			end,
			fire = function() end,
			sound = function(k)
				sounds[#sounds + 1] = k
			end,
		}
		for k, v in pairs(extra or {}) do
			o[k] = v
		end
		local sc, err = BattleScene.create(o)
		return { sc = sc, err = err, gui = gui, sounds = sounds }
	end
	local function vpOffset(h)
		local vp = ofClass(h.gui, "ViewportFrame")[1]
		local p = vp and vp.Position
		if type(p) == "table" and type(p.X) == "table" then
			return p.X.Offset, p.Y.Offset
		end
		return nil, nil
	end
	local function partsOf(h, side)
		local m = findAll(h.gui, "Puppet" .. side)[1]
		local out = {}
		if m then
			for _, d in ipairs(m:GetDescendants()) do
				if d.ClassName == "Part" or d.ClassName == "MeshPart" or d.ClassName == "WedgePart" then
					out[#out + 1] = d
				end
			end
		end
		return out, m
	end
	local function isWhite(c)
		return type(c) == "table" and near(c.R, 1) and near(c.G, 1) and near(c.B, 1)
	end
	suite("BattleScene : secousse, flash du pet touché, chute K.O., « Passer », destruction en pleine animation")
	local H = mkScene({})
	check(
		"Scène créée dans le runtime factice ; réglages effectifs lisibles (scene.punch) : secousse 5 px, flash, gonflement",
		H.sc ~= nil and H.sc.punch().shake == 5 and H.sc.punch().flash and H.sc.punch().pop
	)
	local x0, y0 = vpOffset(H)
	check("Au repos, le monde 3D déborde de 5 px (position -5, -5) : la secousse ne découvre jamais de bord", x0 == -5 and y0 == -5)
	local parts, model2 = partsOf(H, 2)
	T.orig = {}
	for i, p in ipairs(parts) do
		T.orig[i] = p.Color
	end
	local d = H.sc.cues({ hit(1, { mul = 1.5, dmg = 30, hp = 40 }) })
	check("cues renvoie le délai avant remplacement (fin de case + 0,2 s) et busyUntil couvre le coup visible (0,96 s)", near(d, 0.8) and near(H.sc.busyUntil() - RT.now, L.HIT_SECONDS, 0.02))
	RT.step(0.25) -- impact à 0,16 s après le départ du coup (le runtime factice avance par pas de 0,05 s)
	local white = #parts > 0
	for _, p in ipairs(parts) do
		if not isWhite(p.Color) then
			white = false
		end
	end
	T.maxShake = 0
	for _ = 1, 4 do
		local x, y = vpOffset(H)
		if x then
			T.maxShake = math.max(T.maxShake, math.abs(x + 5), math.abs(y + 5))
		end
		RT.step(0.02)
	end
	check("Super efficace : après l'impact, TOUTES les pièces du pet touché flashent en blanc (" .. #parts .. " pièces)", white)
	check("Super efficace : le monde 3D tremble (décalage > 0) sans dépasser 5 px (max " .. string.format("%.2f", T.maxShake) .. ")", T.maxShake > 0 and T.maxShake <= 5 + 1e-9)
	RT.step(0.6)
	local restored = #parts > 0
	for i, p in ipairs(parts) do
		local c, o0 = p.Color, T.orig[i]
		if not (type(c) == "table" and type(o0) == "table" and near(c.R, o0.R) and near(c.G, o0.G) and near(c.B, o0.B)) then
			restored = false
		end
	end
	local x1, y1 = vpOffset(H)
	check("Après le coup : couleurs d'origine restaurées pièce par pièce, scène revenue à -5, -5", restored and x1 == -5 and y1 == -5)
	-- petit coup : pas de secousse
	H.sc.cues({ hit(1, { dmg = 3, hp = 300 }) })
	T.light = 0
	for _ = 1, 15 do
		RT.step(0.03)
		local x, y = vpOffset(H)
		if x then
			T.light = math.max(T.light, math.abs(x + 5), math.abs(y + 5))
		end
	end
	check("Petit coup (3 dégâts, cible saine) : aucune secousse", T.light == 0)
	RT.step(1)
	-- chute K.O.
	local yBefore = model2 and model2:GetPivot().Y or 0
	H.sc.cues({ hit(1, { hp = 0, dmg = 99 }) })
	RT.step(0.16 + L.KO_DELAY + L.KO_SECONDS + 0.2)
	local yKo = model2 and model2:GetPivot().Y or 0
	check("Coup fatal : le pet touché s'effondre (s'enfonce d'environ 0,6) après le recul ; avant, il restait debout jusqu'au remplacement", model2 ~= nil and yKo < yBefore - 0.4)
	H.sc.cues({ hit(1, { hp = 0, dmg = 5 }) })
	RT.step(1)
	local yAfter = model2 and model2:GetPivot().Y or 0
	check("Coup de trop sur un pet déjà à terre : pas de recul qui le remettrait debout, pas de deuxième chute", near(yAfter, yKo, 1e-6))
	-- « Passer » en pleine secousse
	H.sc.update(mkView(), nil)
	H.sc.cues({ hit(1, { mul = 1.5, dmg = 30, hp = 40 }), hit(2, { mul = 1.5, dmg = 30, hp = 40 }), hit(1, { mul = 1.5, dmg = 30, hp = 40 }) })
	RT.step(0.2)
	H.sc.skip()
	RT.step(0.05)
	local xs, ys = vpOffset(H)
	check("« Passer » en pleine secousse : scène remise à -5, -5 aussitôt, busyUntil remis à 0 (l'écran de fin n'attend plus)", xs == -5 and ys == -5 and H.sc.busyUntil() == 0)
	local nPop = #findAll(H.gui, "Popup")
	RT.step(2)
	check("« Passer » : les coups suivants du tour ne démarrent plus (aucun nouveau nombre après)", #findAll(H.gui, "Popup") <= nPop)
	-- destruction en pleine animation
	H.sc.cues({ hit(1, { mul = 1.5, dmg = 30, hp = 0 }), hit(2, { special = true, dmg = 30, hp = 40, skill = "strike" }) })
	RT.step(0.25)
	H.sc.destroy()
	RT.step(3)
	check("Destruction de la scène en pleine animation (secousse, chute, spécial) : aucune erreur de script, aucune connexion restante", #RT.errors == T.err0 and H.sc.connCount() == 0)
	-- effets réduits partout
	local HR = mkScene({ reduceMotion = true })
	local partsR = partsOf(HR, 2)
	HR.sc.cues({ hit(1, { mul = 1.5, dmg = 30, hp = 0 }) })
	T.rShake = 0
	T.rWhite = false
	for _ = 1, 12 do
		RT.step(0.03)
		local x, y = vpOffset(HR)
		if x then
			T.rShake = math.max(T.rShake, math.abs(x + 5), math.abs(y + 5))
		end
		if partsR[1] and isWhite(partsR[1].Color) then
			T.rWhite = true
		end
	end
	local maxPop = 0
	for _, p in ipairs(findAll(HR.gui, "Popup")) do
		maxPop = math.max(maxPop, p.TextSize or 0)
	end
	check(
		"Effets réduits partout : aucune secousse même sur un K.O. super efficace, flash conservé, nombres sans gonflement (taille de base)",
		T.rShake == 0 and T.rWhite and HR.sc.punch().pop == false and maxPop <= L.TEXT_MAX.mobile
	)
	HR.sc.destroy()
	local HO = mkScene({ punch = false })
	HO.sc.cues({ hit(1, { mul = 1.5, dmg = 30, hp = 40 }) })
	T.oShake = 0
	for _ = 1, 10 do
		RT.step(0.03)
		local x, y = vpOffset(HO)
		if x then
			T.oShake = math.max(T.oShake, math.abs(x + 5), math.abs(y + 5))
		end
	end
	check("Config.BATTLE_FX.punch = false : aucune secousse (retour au comportement d'avant)", T.oShake == 0 and HO.sc.punch().on == false)
	HO.sc.destroy()
	-- vitesse 3x : busyUntil divisé
	local H3 = mkScene({})
	H3.sc.setSpeed(3)
	H3.sc.cues({ hit(1), hit(2) })
	check("Vitesse 3x : fin visible du tour divisée par 3", near(H3.sc.busyUntil() - RT.now, (0.6 + L.HIT_SECONDS) / 3, 0.02))
	H3.sc.destroy()

	---------------------------------------------------------------- 5. TypeFx : vitesse et ZIndex
	suite("TypeFx : durée divisée par la vitesse, ZIndex imposé en scène (sous les cartes de PV), voile plein écran coupé si réduit")
	local function lifetime(sp, special)
		local root = newGui()
		local h = TypeFx.play(root, TypeFxData.get("Feu"), special, { from = { X = 50, Y = 50 }, to = { X = 200, Y = 50 }, speed = sp, maxLinger = 1 })
		local t = 0
		while h and not h.isDone() and t < 10 do
			RT.step(0.05)
			t = t + 0.05
		end
		return t, h
	end
	local l1 = lifetime(1, true)
	local l3 = lifetime(3, true)
	check(
		"Effet spécial Feu : se termine plus vite en 3x qu'en 1x (" .. string.format("%.2f / %.2f s", l3, l1) .. "), jamais au-delà de 3 s en 1x avec maxLinger = 1",
		l1 > 0 and l3 < l1 * 0.6 and l1 <= 3 + 1e-9
	)
	local rootZ = newGui()
	local hz = TypeFx.play(rootZ, TypeFxData.get("Lumière"), true, { from = { X = 50, Y = 50 }, to = { X = 200, Y = 50 }, zIndex = 4, noFlash = true })
	RT.step(0.3)
	T.zOk, T.zN = true, 0
	for _, dd in ipairs(rootZ:GetDescendants()) do
		if dd.ClassName == "Frame" or dd.ClassName == "TextLabel" or dd.ClassName == "ImageLabel" then
			T.zN = T.zN + 1
			if dd.ZIndex ~= 4 then
				T.zOk = false
			end
		end
	end
	check("opts.zIndex = 4 : chaque objet de l'effet (" .. T.zN .. ") est au ZIndex 4, sous les cartes de PV et les boutons de la scène", hz ~= nil and T.zN > 0 and T.zOk)
	T.veil = 0
	for _, dd in ipairs(rootZ:GetDescendants()) do
		if dd.ClassName == "Frame" and type(dd.BackgroundTransparency) == "number" and dd.BackgroundTransparency < 0.99 and dd.Name == "Flash" then
			T.veil = T.veil + 1
		end
	end
	check("opts.noFlash : aucun voile plein écran visible", T.veil == 0)
	RT.step(4)
	check("Effets terminés : toutes les instances détruites", #rootZ:GetDescendants() == 0)

	---------------------------------------------------------------- 6. BattleUi : effets de type, fin différée, choix en file
	suite("BattleUi : effets de type joués (régression FX.hits), synchronisés et annulés ; écran de fin après le dernier coup")
	local function installUi()
		local gui = newGui()
		local RB = RT.instance("RemoteEvent", "Battle")
		local plays, sounds = {}, {}
		local state = { battle = { team = {}, best = 4, fightsLeft = 5, repeatsLeft = 5 }, slots = {} }
		local stub = {
			play = function(parent, data, special, po)
				plays[#plays + 1] = { parent = parent, special = special, po = po, at = RT.now }
				local stopped = false
				return {
					stop = function()
						stopped = true
					end,
					isDone = function()
						return stopped
					end,
				}
			end,
			floatText = function() end,
		}
		local fx = {
			BattleScene = BattleScene,
			BattleLayout = L,
			reduced = false,
			sound = function(k)
				sounds[#sounds + 1] = k
			end,
			iconUrl = function()
				return nil
			end,
			TypeFx = stub,
			TypeFxData = TypeFxData,
		}
		local ui = BattleUi.start(Config, Battle, { DisplayName = "Moi", UserId = 1 }, gui, function()
			return state
		end, function() end, RB, fx)
		return { gui = gui, RB = RB, plays = plays, sounds = sounds, ui = ui }
	end
	local function resultText(h)
		for _, dd in ipairs(h.gui:GetDescendants()) do
			if dd.ClassName == "TextLabel" and type(dd.Text) == "string" and (string.find(dd.Text, "Victoire", 1, true) or string.find(dd.Text, "Défaite", 1, true)) then
				return dd.Text
			end
		end
		return ""
	end
	local U = installUi()
	local v = mkView()
	RT.fire(U.RB, "OnClientEvent", { k = "start", view = v, foe = "Rival", floor = 2, seconds = 15 })
	RT.step(0.1)
	RT.fire(U.RB, "OnClientEvent", { k = "turn", view = v, events = { hit(1), hit(2), hit(1, { special = true, skill = "strike" }), hit(2) }, seconds = 15 })
	RT.step(0.05)
	check("Après « start » puis un tour : les effets de type jouent (FX.hits n'est plus écrasé par le compteur ; avant ce correctif : 0 effet)", #U.plays >= 1)
	RT.step(3)
	check(
		"Les 4 coups du tour ont chacun leur effet de type, aux instants de la chronologie (0 ; 0,6 ; 1,2 ; 2,2 s)",
		#U.plays == 4 and near(U.plays[2].at - U.plays[1].at, 0.6, 0.06) and near(U.plays[4].at - U.plays[3].at, L.SPECIAL_STEP, 0.06)
	)
	local po = U.plays[1] and U.plays[1].po or {}
	check(
		"En scène face à face : effets dans la racine de la scène, ZIndex 4 (sous les cartes de PV), voile plafonné à 0,35, persistance au sol <= 1 s, vitesse transmise",
		po.zIndex == 4 and po.flashMax == 0.35 and po.maxLinger == 1 and po.speed == 1 and po.shakeFrame == nil and U.plays[1].parent ~= U.gui
	)
	-- nouveau combat pendant les effets programmés : rien ne joue après
	RT.fire(U.RB, "OnClientEvent", { k = "turn", view = v, events = { hit(1), hit(2), hit(1), hit(2) }, seconds = 15 })
	RT.step(0.05)
	local n1 = #U.plays
	RT.fire(U.RB, "OnClientEvent", { k = "start", view = mkView(), foe = "Rival", floor = 2, seconds = 15 })
	RT.step(3)
	check("Nouveau combat (scène remplacée) pendant un tour en cours : les effets de type programmés de l'ancien tour ne jouent pas", #U.plays == n1)
	-- fin différée
	RT.fire(U.RB, "OnClientEvent", { k = "turn", view = v, events = { hit(1), hit(2, { hp = 0, dmg = 99 }) }, seconds = 15 })
	RT.step(0.1)
	RT.fire(U.RB, "OnClientEvent", { k = "end", view = v, win = false, rewards = {}, floor = 2, pick = true })
	RT.fire(U.RB, "OnClientEvent", {
		k = "pick",
		id = "x1",
		seconds = 15,
		cards = {
			{ kind = "coins", icon = "C", title = "Pièces", desc = "" },
			{ kind = "egg", icon = "E", title = "Œuf", desc = "" },
			{ kind = "potion", icon = "P", title = "Potion", desc = "" },
		},
	})
	RT.step(0.1)
	check(
		"« end » reçu pendant le dernier coup (K.O. en cours) : le résultat attend la fin du coup ; le choix de récompense reçu entre-temps attend aussi",
		resultText(U) == "" and #findAll(U.gui, "PickTimer") == 0
	)
	RT.step(L.END_WAIT_MAX)
	check("Après le dernier coup (<= 3 s) : résultat affiché puis cartes de récompense (le choix mis en file n'est pas perdu)", #findAll(U.gui, "PickTimer") == 1)
	-- fin sans coup en cours : immédiate
	local U2 = installUi()
	RT.fire(U2.RB, "OnClientEvent", { k = "start", view = v, foe = "Rival", floor = 2, seconds = 15 })
	RT.step(0.2)
	RT.fire(U2.RB, "OnClientEvent", { k = "end", view = v, win = true, rewards = { coins = 5 }, floor = 2 })
	RT.step(0.05)
	check("« end » sans coup en cours (forfait, fuite) : résultat affiché tout de suite", string.find(resultText(U2), "Victoire", 1, true) ~= nil)
	RT.step(5)
	check("Aucune erreur de script dans toute la suite (scènes, effets et attentes arrêtés proprement)", #RT.errors == T.err0)

	---------------------------------------------------------------- 7. Style
	suite("Audit des animations : style et pureté")
	local function code(src)
		local out = {}
		for line in string.gmatch(src, "[^\n]*") do
			local cut = string.find(line, "%-%-")
			out[#out + 1] = cut and string.sub(line, 1, cut - 1) or line
		end
		return table.concat(out, "\n")
	end
	local bl = code(fs.readFile("roblox/src/ReplicatedStorage/BattleLayout.lua"))
	local bs = code(fs.readFile("roblox/src/StarterPlayerScripts/BattleScene.lua"))
	local tf = code(fs.readFile("roblox/src/StarterPlayerScripts/TypeFx.lua"))
	check(
		"BattleLayout reste pur (aucun require, Instance, GetService, task)",
		string.find(bl, "require%(") == nil and string.find(bl, "Instance%.new") == nil and string.find(bl, "GetService") == nil and string.find(bl, "task%.") == nil
	)
	check(
		"Pas de math.random, de `continue` ni de math.atan2 dans BattleLayout, BattleScene, TypeFx",
		string.find(bl .. bs .. tf, "math%.random") == nil and string.find(bl .. bs .. tf, "math%.atan2") == nil and string.find(bl .. bs .. tf, "%f[%w]continue%f[%W]") == nil
	)
	check(
		"TypeFx : un seul task.delay dans play, celui du délai local divisé par la vitesse (tout le reste passe par lui)",
		(function()
			local s, e = string.find(tf, "function TypeFx%.play")
			local body = s and string.sub(tf, e) or ""
			local stop = string.find(body, "\nfunction TypeFx%.")
			body = stop and string.sub(body, 1, stop) or body
			local n = 0
			for _ in string.gmatch(body, "task%.delay%(") do
				n = n + 1
			end
			return s ~= nil and n == 1 and string.find(body, "local function later%(sec, fn%)%s*return task%.delay%(math%.max%(0, num%(sec, 0%)%) / sp, fn%)") ~= nil
		end)()
	)
end
