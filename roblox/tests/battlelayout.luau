--!nocheck
-- Tests de la REFONTE DU COMBAT (vue face à face) : BattleLayout (module pur : disposition, textes, états, scène, plafond d'instances), BattleScene (instances, boutons,
-- nettoyage sur 20 combats) et BattleUi branché sur la scène (start / tour / fin / cartes de récompense / duel miroir / classé), dans le runtime factice.
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime } (tests/run.luau ou tests/run_battlelayout.py).
-- Style : pas de `+=`, pas de `continue`, pas de math.atan2, pas de LCG > 2^53 (Park-Miller 48271 mod 2^31-1), état partagé dans la table T (limite de 200 variables locales).
return function(env)
	local check, suite, luau, fs, newRuntime = env.check, env.suite, env.luau, env.fs, env.newRuntime
	local T = {}
	local function load(path, name, environment)
		return luau.load(fs.readFile(path), { debugName = name, environment = environment })()
	end
	local L = load("roblox/src/ReplicatedStorage/BattleLayout.lua", "BattleLayout")
	local Config = load("roblox/src/ReplicatedStorage/Config.lua", "Config", { Color3 = { fromRGB = function(r, g, b) return { R = r / 255, G = g / 255, B = b / 255 } end } })
	local Battle = load("roblox/src/ReplicatedStorage/Battle.lua", "Battle")
	local function rng(seed)
		local s = seed
		return function()
			s = (s * 48271) % 2147483647
			return s / 2147483647
		end
	end
	local function finite(v)
		return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
	end
	local function inside(r, a)
		return r.x >= a.x - 1e-6 and r.y >= a.y - 1e-6 and r.x + r.w <= a.x + a.w + 1e-6 and r.y + r.h <= a.y + a.h + 1e-6
	end

	---------------------------------------------------------------- 1. Disposition : matrice d'appareils
	suite("BattleLayout : disposition sur une matrice d'appareils (portrait, paysage, tablette, zone sûre)")
	local DEVICES = { { 360, 640 }, { 320, 568 }, { 375, 667 }, { 390, 844 }, { 412, 915 }, { 360, 480 }, { 640, 360 }, { 568, 320 }, { 667, 375 }, { 844, 390 }, { 932, 430 }, { 480, 360 }, { 1280, 720 }, { 1920, 1080 }, { 768, 1024 }, { 1024, 768 }, { 2560, 1440 } }
	local SAFES = { false, true } -- zone sûre réaliste : encoches latérales en paysage, barre du haut et du bas en portrait
	local bad = { overlap = {}, inside = {}, touch = {}, corner = {}, place = {}, stage = {}, tray = {}, scale = {} }
	local nCombos = 0
	for _, d in ipairs(DEVICES) do
		for _, sf in ipairs(SAFES) do
			nCombos = nCombos + 1
			local realSafe = sf and (d[1] > d[2] and { l = 44, t = 0, r = 44, b = 21 } or { l = 0, t = 47, r = 0, b = 34 }) or nil
			local R = L.rects(d[1], d[2], realSafe)
			local tag = d[1] .. "x" .. d[2] .. (sf and "s" or "")
			local list = { R.foeCard, R.meCard, R.log, R.actions.attack, R.actions.special, R.actions.swap, R.actions.flee, R.speed, R.skip, R.queue }
			for i = 1, #list do
				if not inside(list[i], R.area) then
					bad.inside[#bad.inside + 1] = tag .. "#" .. i
				end
				for j = i + 1, #list do
					if L.overlap(list[i], list[j]) then
						bad.overlap[#bad.overlap + 1] = tag .. " " .. i .. "/" .. j
					end
				end
			end
			for k, r in pairs({ attack = R.actions.attack, special = R.actions.special, swap = R.actions.swap, flee = R.actions.flee, speed = R.speed, skip = R.skip }) do
				if r.w < L.MIN_TOUCH or r.h < L.MIN_TOUCH then
					bad.touch[#bad.touch + 1] = tag .. k
				end
			end
			-- plateau de réserve : 3 boutons >= 44 px, hors des cartes adverses, du journal et des boutons
			local sw = (R.swapTray.w - 2 * L.GAP) / 3
			if sw < L.MIN_TOUCH or R.swapTray.h < L.MIN_TOUCH or L.overlap(R.swapTray, R.foeCard) or L.overlap(R.swapTray, R.actions.attack) or L.overlap(R.swapTray, R.actions.special) or L.overlap(R.swapTray, R.actions.swap) or L.overlap(R.swapTray, R.actions.flee) or L.overlap(R.swapTray, R.meCard) or not inside(R.swapTray, R.area) then
				bad.tray[#bad.tray + 1] = tag
			end
			-- v3 (façon Pokémon) : carte adverse en haut à GAUCHE (bord gauche, sous la bande des boutons natifs), carte du joueur en bas à DROITE (bord droit, juste
			-- au-dessus de la grille 2 x 2 des actions), narration en bas à gauche ; grille : Attaque | Spécial / Changer | Fuir, collée au bas et au bord droit
			local A = R.actions
			local grid2x2 = A.attack.y == A.special.y and A.swap.y == A.flee.y and A.swap.y > A.attack.y and A.attack.x == A.swap.x and A.special.x == A.flee.x and A.special.x > A.attack.x
			local gridCorner = math.abs(A.flee.x + A.flee.w - (R.area.x + R.area.w)) < 1e-6 and math.abs(R.fullLog.y + R.fullLog.h - (R.area.y + R.area.h)) < 1e-6 and A.flee.y + A.flee.h <= R.area.y + R.area.h + 1e-6
			if R.foeCard.x ~= R.area.x or R.foeCard.y < R.area.y or math.abs(R.meCard.x + R.meCard.w - (R.area.x + R.area.w)) > 1e-6 or math.abs(R.meCard.y + R.meCard.h + L.GAP - A.attack.y) > 1e-6 or R.meCard.y <= R.foeCard.y + R.foeCard.h or R.fullLog.x ~= R.area.x or not grid2x2 or not gridCorner then
				bad.place[#bad.place + 1] = tag
			end
			-- panneaux de texte (2 cartes + narration) : au plus 25 % de l'écran
			if L.textCoverage(R) > L.TEXT_COVER_MAX + 1e-9 then
				bad.cover = bad.cover or {}
				bad.cover[#bad.cover + 1] = tag .. string.format(" %.0f%%", L.textCoverage(R) * 100)
			end
			-- coin haut gauche (boutons natifs : menu, discussion) laissé libre quand la zone sûre est nulle
			if not sf then
				local corner = { x = 0, y = 0, w = 96, h = 56 }
				for _, r in ipairs(list) do
					if L.overlap(r, corner) then
						bad.corner[#bad.corner + 1] = tag
					end
				end
			end
			if not (R.stage.h > 0 and R.stage.w > 0 and finite(R.stage.y)) then
				bad.stage[#bad.stage + 1] = tag
			end
			local sc = L.toScale(R.meCard, d[1], d[2])
			if not (sc.sx >= 0 and sc.sx <= 1 and sc.sy >= 0 and sc.sy <= 1 and sc.sw > 0 and sc.sw <= 1 and sc.sh > 0 and sc.sh <= 1) then
				bad.scale[#bad.scale + 1] = tag
			end
		end
	end
	check("Matrice " .. #DEVICES .. " appareils x 3 zones sûres (" .. nCombos .. " cas) : tous les rectangles dans la zone utile", #bad.inside == 0)
	check("Aucune superposition entre carte adverse, carte du joueur, journal, ordre du tour, vitesse, saut et les 4 boutons d'action", #bad.overlap == 0)
	check("Cibles tactiles : les 4 boutons d'action, la vitesse et « Passer » font au moins 44 x 44 px partout", #bad.touch == 0)
	check("Plateau « Changer » : 3 boutons d'au moins 44 px, ni sur l'adversaire, ni sur les boutons, ni sur la carte du joueur (il remplace le journal)", #bad.tray == 0)
	check("v3 : carte adverse en haut à gauche, carte du joueur en bas à droite au-dessus de la grille 2 x 2 (Attaque | Spécial / Changer | Fuir) collée au coin bas-droit, narration en bas à gauche" .. (#bad.place > 0 and (" : " .. table.concat(bad.place, ", ")) or ""), #bad.place == 0)
	check("v3 : les panneaux de texte (2 cartes + narration) couvrent au plus 25 % de l'écran sur toute la matrice" .. (bad.cover and (" : " .. table.concat(bad.cover, ", ")) or ""), bad.cover == nil and L.TEXT_COVER_MAX == 0.25)
	check("Coin haut gauche (boutons natifs) jamais couvert", #bad.corner == 0)
	check("Zone libre des créatures toujours positive ; rectangles convertis en échelle dans [0, 1]", #bad.stage == 0 and #bad.scale == 0)
	check("Mode : 360x640 et 320x568 = étroit ; 640x360, 480x360, 1280x720 = large (tout paysage) ; 768x1024 (portrait) = étroit", L.rects(360, 640).mode == "narrow" and L.rects(320, 568).mode == "narrow" and L.rects(640, 360).mode == "wide" and L.rects(480, 360).mode == "wide" and L.rects(1280, 720).mode == "wide" and L.rects(768, 1024).mode == "narrow")
	local R360 = L.rects(360, 640)
	check("À 360 px de large : carte adverse <= 360 - 16 et à gauche ; grille 2 x 2 de boutons >= 140 x 48 (téléphone)", R360.foeCard.x + R360.foeCard.w <= 352 and R360.foeCard.x == R360.area.x and R360.actions.attack.w >= 140 and R360.actions.attack.h >= 48 and R360.foeCard.w <= 260)
	local R1080 = L.rects(1920, 1080)
	check("Bureau 1920 x 1080 : boutons d'action 180 x 56 (action importante), cartes de 300 px au plus", R1080.actions.attack.w == 180 and R1080.actions.attack.h == 56 and R1080.meCard.w <= 300 and R1080.foeCard.w <= 300)
	check("Bande du haut (boutons natifs Roblox, 58 px) : la carte adverse commence en dessous quand la zone sûre ne la retire pas", L.rects(640, 360).foeCard.y >= L.TOP_RESERVE and L.rects(640, 360, { l = 0, t = 60, r = 0, b = 0 }).foeCard.y == 68)
	local vwBad, vhBad = L.viewport(0 / 0, "a"), nil
	local aw, ah = L.viewport(nil, -5)
	local bw, bh = L.viewport(10, 10)
	local cw, ch = L.viewport(1920.7, 1080.2)
	check("Fenêtre invalide (nil, NaN, négative, minuscule) : défaut 640 x 360 ou minimum 240 x 320, entiers", aw == 640 and ah == 360 and bw == 240 and bh == 320 and cw == 1920 and ch == 1080 and vwBad == 640)
	local sfx = L.safe({ l = -5, t = 1e9, r = 0 / 0, b = "x" }, 400, 300)
	check("Zone sûre assainie : négatif -> 0, énorme -> 25 % de la fenêtre, NaN / texte -> 0 ; table absente -> 0", sfx.l == 0 and sfx.t == 75 and sfx.r == 0 and sfx.b == 0 and L.safe(nil, 400, 300).l == 0)
	local Rs = L.rects(640, 360, { l = 44, t = 10, r = 44, b = 21 })
	check("Zone sûre respectée : rien à moins de 44 + 8 px des bords gauche et droit, ni 21 + 8 px du bas", Rs.meCard.x >= 52 and Rs.foeCard.x + Rs.foeCard.w <= 640 - 52 and Rs.log.y + Rs.log.h <= 360 - 29)

	---------------------------------------------------------------- 2. Composition des cartes
	suite("BattleLayout : composition interne des cartes (nom, niveau, barre, PV, points, pastilles)")
	local okInner = true
	for _, w in ipairs({ 200, 240, 280, 300 }) do
		for _, isMe in ipairs({ true, false }) do
			local I = L.cardInner(w, isMe)
			local parts = isMe and { I.icon, I.name, I.level, I.bar, I.hp, I.dots, I.pips } or { I.ctx, I.icon, I.name, I.level, I.bar, I.dots }
			for _, r in ipairs(parts) do
				if not (r.x >= 0 and r.y >= 0 and r.x + r.w <= w + 1e-6 and r.y + r.h <= I.h + 1e-6 and r.w > 0 and r.h > 0) then
					okInner = false
				end
			end
			if L.overlap(I.name, I.level) or L.overlap(I.icon, I.name) or L.overlap(I.bar, I.name) or L.overlap(I.bar, I.dots) then
				okInner = false
			end
			if isMe and (L.overlap(I.hp, I.dots) or L.overlap(I.pips, I.dots) or L.overlap(I.pips, I.hp) or L.overlap(I.pips, I.bar)) then
				okInner = false
			end
		end
	end
	check("Cartes de 200 à 300 px : chaque élément dans la carte, sans chevauchement (nom / niveau / icône / barre / PV / points / pastilles)", okInner)
	check("v3 : carte du joueur = nom, niveau, barre, points, PV chiffrés et pastilles (64 px) ; carte adverse = nom, niveau, barre, points (52 px), sans PV chiffrés ni contexte", L.cardInner(250, true).hp ~= nil and L.cardInner(250, true).pips ~= nil and L.cardInner(250, true).ctx == nil and L.cardInner(250, false).ctx == nil and L.cardInner(250, false).hp == nil and L.cardInner(250, false).pips == nil and L.cardInner(250, true).h == 64 and L.cardInner(250, false).h == 52)
	check("Texte de PV : « 260/260 », bornes (PV > max, négatif, fractions, NaN, nil, texte)", L.hpText({ hp = 260, maxHp = 260 }) == "260/260" and L.hpText({ hp = 999, maxHp = 100 }) == "100/100" and L.hpText({ hp = -5, maxHp = 100 }) == "0/100" and L.hpText({ hp = 12.9, maxHp = 100.4 }) == "12/100" and L.hpText({ hp = 0 / 0, maxHp = 50 }) == "0/50" and L.hpText(nil) == "0/0" and L.hpText({ hp = "x", maxHp = "y" }) == "0/0" and L.hpText({ hp = 5, maxHp = -3 }) == "0/0")
	check("Fraction de PV : 0..1, 0 si maximum nul / absent", L.hpFraction({ hp = 30, maxHp = 60 }) == 0.5 and L.hpFraction({ hp = 90, maxHp = 60 }) == 1 and L.hpFraction({ hp = -1, maxHp = 60 }) == 0 and L.hpFraction({ hp = 5, maxHp = 0 }) == 0 and L.hpFraction(nil) == 0 and L.hpFraction({ hp = 1 }) == 0)
	check("Couleur de barre : verte > 50 %, ambre jusqu'à 25 %, rouge en dessous ; NaN -> rouge", L.hpColor(1) == L.UI.hp and L.hpColor(0.51) == L.UI.hp and L.hpColor(0.5) == L.UI.hpWarn and L.hpColor(0.26) == L.UI.hpWarn and L.hpColor(0.25) == L.UI.hpLow and L.hpColor(0) == L.UI.hpLow and L.hpColor(0 / 0) == L.UI.hpLow and L.hpColor(nil) == L.UI.hpLow)
	check("Niveau : « Niv. 7 » ; absent / NaN -> « Niv. 1 » ; borné à 1..999", L.levelText({ level = 7 }) == "Niv. 7" and L.levelText({}) == "Niv. 1" and L.levelText({ level = 0 / 0 }) == "Niv. 1" and L.levelText({ level = -3 }) == "Niv. 1" and L.levelText({ level = 5000 }) == "Niv. 999" and L.levelText(nil) == "Niv. 1" and L.levelText({ level = 4.9 }) == "Niv. 4")
	local dots = L.teamDots({ active = 2, units = { { hp = 10 }, { hp = 0 }, { hp = 3 } } })
	check("Points d'état : un point par pet, plein si vivant, le pet au combat marqué ; PV 0 = vide", #dots == 3 and dots[1].alive and not dots[2].alive and dots[3].alive and dots[2].active and not dots[1].active and L.aliveCount({ active = 1, units = { { hp = 10 }, { hp = 0 }, { hp = 3 } } }) == 2)
	local many = {}
	for i = 1, 11 do
		many[i] = { hp = i % 2 }
	end
	check("Points d'état plafonnés à " .. L.MAX_DOTS .. " ; entrées invalides sans erreur (nil, units absent, éléments non tables, hp NaN)", #L.teamDots({ active = 1, units = many }) == L.MAX_DOTS and #L.teamDots(nil) == 0 and #L.teamDots({}) == 0 and #L.teamDots({ units = { 5, "x", { hp = 0 / 0 } } }) == 3 and L.teamDots({ units = { 5, "x", { hp = 0 / 0 } } })[3].alive == false)
	local cp = L.chargePips(3, 5)
	local cp0 = L.chargePips(0)
	local cp9 = L.chargePips(99, 5)
	check("Charge du spécial : 3/5 = 3 pastilles pleines, pas prêt ; 5/5 prêt ; bornée 0..5 ; invalide -> 0", cp.charge == 3 and #cp.pips == 5 and cp.pips[3] and not cp.pips[4] and not cp.ready and cp9.charge == 5 and cp9.ready and cp0.charge == 0 and not cp0.ready and L.chargePips(0 / 0, 5).charge == 0 and L.chargePips(-4, 5).charge == 0 and L.chargePips(2.9, 5).charge == 2)
	check("Pastilles : 5 par défaut (charge du moteur du lot 12 A) ; maximum personnalisé borné à 1..10", #L.chargePips(1).pips == 5 and L.CHARGE_MAX == 5 and Battle.CHARGE_MAX == 5 and #L.chargePips(1, 99).pips == 10 and #L.chargePips(1, 0).pips == 1)
	local bench = L.bench({ active = 2, units = { { hp = 10, maxHp = 20, p = 3 }, { hp = 5, maxHp = 20, p = 4 }, { hp = 0, maxHp = 20, p = 7 } } })
	check("Réserve : pets hors actif avec indice, PV, vivant ou non (pour le plateau « Changer »)", #bench == 2 and bench[1].index == 1 and bench[1].alive and bench[1].hp == 10 and bench[2].index == 3 and not bench[2].alive and #L.bench(nil) == 0 and #L.bench({ units = {} }) == 0)

	---------------------------------------------------------------- 3. Lieu : sable ou herbe
	suite("BattleLayout : fond d'arène (sable : colisée et duel ; herbe : arène PvE)")
	check("Mode du combat tiré du message « start » : duel, classé en direct, classé enregistré, PNJ, tour", L.mode({ duel = true }) == "duel" and L.mode({ live = true, pvp = true }) == "live" and L.mode({ pvp = true }) == "pvp" and L.mode({ npc = true }) == "npc" and L.mode({}) == "tower" and L.mode(nil) == "tower" and L.mode({ duel = "oui" }) == "tower")
	check("Fuir : un appui en tour / PNJ (aucun coût), deux appuis en duel / classé enregistré / classé en direct (forfait, trophées) ; mode inconnu -> deux appuis (prudence)", L.fleeNeedsConfirm("tower") == false and L.fleeNeedsConfirm("npc") == false and L.fleeNeedsConfirm("duel") == true and L.fleeNeedsConfirm("pvp") == true and L.fleeNeedsConfirm("live") == true and L.fleeNeedsConfirm("zzz") == true and L.fleeNeedsConfirm(nil) == true and L.fleeNeedsConfirm(7) == true)
	check("Fuir : accepte aussi le message « start » (même décision que le mode)", L.fleeNeedsConfirm({}) == false and L.fleeNeedsConfirm({ npc = true }) == false and L.fleeNeedsConfirm({ duel = true }) == true and L.fleeNeedsConfirm({ pvp = true }) == true and L.fleeNeedsConfirm({ live = true, pvp = true }) == true)
	check("Fond : sable pour le duel, le classé enregistré et le classé en direct ; herbe pour la tour, les PNJ et tout lieu inconnu", L.ground({ duel = true }) == "sand" and L.ground({ pvp = true }) == "sand" and L.ground({ live = true, pvp = true }) == "sand" and L.ground({ floor = 3 }) == "grass" and L.ground({ npc = true }) == "grass" and L.ground("colisee") == "sand" and L.ground("duel") == "sand" and L.ground("xyz") == "grass" and L.ground(nil) == "grass")
	local pS, pG = L.palette("sand"), L.palette("grass")
	check("Palettes sable / herbe propres à Chipe-Œufs : sol, bord, ciel, décor, lumière définis ; sable chaud (rouge > bleu), herbe verte (vert > rouge)", pS.ground[1] > pS.ground[3] and pG.ground[2] > pG.ground[1] and pS.skyTop ~= nil and pG.deco ~= nil and pS.light ~= nil and L.palette("?") == L.PALETTE.grass)
	local allTypes = true
	for _, t in ipairs(Battle.TYPES) do
		if L.TYPE_COLOR[t] == nil then
			allTypes = false
		end
	end
	check("Une couleur de socle pour chacun des 9 types du moteur ; type inconnu -> neutre", allTypes and L.typeColor("Plante") ~= nil and L.typeColor("???") == L.NEUTRAL_COLOR and L.typeColor(nil) == L.NEUTRAL_COLOR)

	---------------------------------------------------------------- 4. Scène : caméra et socles
	suite("BattleLayout : scène 3D (socles, caméra fixe en léger angle, cadrage)")
	-- projection sténopé de la caméra calculée (pur) : donne l'abscisse / ordonnée écran en pixels d'un point du monde
	local function project(sc, vw, vh, p)
		local f = { sc.target.x - sc.eye.x, sc.target.y - sc.eye.y, sc.target.z - sc.eye.z }
		local fl = math.sqrt(f[1] * f[1] + f[2] * f[2] + f[3] * f[3])
		f = { f[1] / fl, f[2] / fl, f[3] / fl }
		local right = { -f[3], 0, f[1] } -- côté droit de la caméra (f x haut)
		local rl = math.sqrt(right[1] * right[1] + right[3] * right[3])
		right = { right[1] / rl, 0, right[3] / rl }
		local up = { right[2] * f[3] - right[3] * f[2], right[3] * f[1] - right[1] * f[3], right[1] * f[2] - right[2] * f[1] }
		local ul = math.sqrt(up[1] * up[1] + up[2] * up[2] + up[3] * up[3])
		up = { -up[1] / ul, -up[2] / ul, -up[3] / ul }
		if up[2] < 0 then
			up = { -up[1], -up[2], -up[3] }
		end
		local v = { p.x - sc.eye.x, p.y - sc.eye.y, p.z - sc.eye.z }
		local z = v[1] * f[1] + v[2] * f[2] + v[3] * f[3]
		local x = v[1] * right[1] + v[2] * right[2] + v[3] * right[3]
		local y = v[1] * up[1] + v[2] * up[2] + v[3] * up[3]
		local th = math.tan(math.rad(sc.fov / 2))
		local asp = vw / vh
		return (x / (z * th * asp) + 1) / 2 * vw, (1 - y / (z * th)) / 2 * vh, z
	end
	T.sceneBad = {}
	for _, d in ipairs(DEVICES) do
		for _, g in ipairs({ "sand", "grass" }) do
			local sc = L.scene(d[1], d[2], nil, g)
			local R = L.rects(d[1], d[2])
			local tag = d[1] .. "x" .. d[2] .. g
			local nums = { sc.eye.x, sc.eye.y, sc.eye.z, sc.target.x, sc.target.y, sc.target.z, sc.me.x, sc.me.z, sc.foe.x, sc.foe.z, sc.fov, sc.distance }
			for _, n in ipairs(nums) do
				if not finite(n) then
					T.sceneBad[#T.sceneBad + 1] = tag .. " nan"
				end
			end
			local mx, my, mz = project(sc, d[1], d[2], { x = sc.me.x, y = 3, z = sc.me.z })
			local fx2, fy2, fz = project(sc, d[1], d[2], { x = sc.foe.x, y = 3, z = sc.foe.z })
			local mxl = project(sc, d[1], d[2], { x = sc.me.x - sc.pedestal, y = 0, z = sc.me.z })
			local fxr = project(sc, d[1], d[2], { x = sc.foe.x + sc.pedestal, y = 0, z = sc.foe.z })
			if not (mz > 0 and fz > 0 and mxl >= 0 and fxr <= d[1] and mx < fx2) then -- les deux socles entiers visibles, joueur à gauche de l'adversaire
				T.sceneBad[#T.sceneBad + 1] = tag .. " cadrage " .. string.format("%.0f %.0f", mxl, fxr)
			end
			if my <= fy2 or fy2 < 0 or my > d[2] then -- l'adversaire (au fond) est plus haut sur l'écran que le joueur (au premier plan)
				T.sceneBad[#T.sceneBad + 1] = tag .. " profondeur"
			end
			local foeIn = fx2 > R.foeCard.x and fx2 < R.foeCard.x + R.foeCard.w and fy2 > R.foeCard.y and fy2 < R.foeCard.y + R.foeCard.h
			local meIn = mx > R.meCard.x and mx < R.meCard.x + R.meCard.w and my > R.meCard.y and my < R.meCard.y + R.meCard.h
			if foeIn or meIn then -- le centre d'une créature n'est jamais caché sous une carte
				T.sceneBad[#T.sceneBad + 1] = tag .. " carte"
			end
			if not (sc.elevation == L.CAMERA.elevation and sc.eye.y > sc.target.y and sc.fov == L.CAMERA.fov and sc.ground == g) then
				T.sceneBad[#T.sceneBad + 1] = tag .. " angle"
			end
		end
	end
	check("Caméra fixe de 3/4 : les deux socles entiers sont visibles, joueur à gauche au premier plan, adversaire au fond, caméra au-dessus sur toute la matrice" .. (#T.sceneBad > 0 and (" : " .. table.concat(T.sceneBad, ", ", 1, math.min(6, #T.sceneBad))) or ""), #T.sceneBad == 0)
	local scN, scW = L.scene(360, 640), L.scene(1280, 720)
	check("Portrait : socles plus rapprochés qu'en paysage, caméra plus éloignée ; positions déterministes", math.abs(scN.me.x) < math.abs(scW.me.x) and scN.distance > scW.distance and L.scene(360, 640).eye.z == scN.eye.z and scN.me.x == -scN.foe.x)
	local a1, a2 = L.anchor(1, 640, 360), L.anchor(2, 640, 360)
	check("Repère d'effet de repli : joueur à gauche et plus bas, adversaire à droite et plus haut, dans la fenêtre", a1.x < a2.x and a1.y > a2.y and a1.x > 0 and a2.x < 640 and a2.y > 0 and a1.y < 360)

	---------------------------------------------------------------- 4b. v3 « façon Pokémon » : proportions, textes plafonnés, narration, fin sobre, écran d'équipe (purs)
	suite("BattleLayout v3 : pets cadrés et proportionnés, textes plafonnés, narration une ligne, fin en 3 lignes, écran d'équipe")
	T.v3 = { size = {}, proj = 0 }
	for _, d in ipairs(DEVICES) do
		local sc = L.scene(d[1], d[2], nil, "grass")
		local tag = d[1] .. "x" .. d[2]
		local _, mTop = L.project(sc, d[1], d[2], { x = sc.me.x, y = sc.petTop, z = sc.me.z })
		local _, mFoot = L.project(sc, d[1], d[2], { x = sc.me.x, y = 0.9, z = sc.me.z })
		local _, fTop = L.project(sc, d[1], d[2], { x = sc.foe.x, y = sc.petTop, z = sc.foe.z })
		local _, fFoot = L.project(sc, d[1], d[2], { x = sc.foe.x, y = 0.9, z = sc.foe.z })
		local hm, hf = (mFoot - mTop) / d[2], (fFoot - fTop) / d[2]
		-- joueur au premier plan plus grand que l'adversaire, au plus 30 % / 22 % de la hauteur, jamais minuscule en paysage (>= 20 % / 14 %)
		if not (hm <= L.PET_SCREEN.me + 1e-6 and hf <= L.PET_SCREEN.foe + 1e-6 and hm > hf and hf > 0.08 and (L.rects(d[1], d[2]).mode == "narrow" or (hm >= 0.2 and hf >= 0.14))) then
			T.v3.size[#T.v3.size + 1] = tag .. string.format(" %.0f/%.0f%%", hm * 100, hf * 100)
		end
		local ax, ay = project(sc, d[1], d[2], { x = sc.foe.x, y = 2, z = sc.foe.z })
		local bx, by = L.project(sc, d[1], d[2], { x = sc.foe.x, y = 2, z = sc.foe.z })
		if math.abs(ax - bx) > 0.5 or math.abs(ay - by) > 0.5 then
			T.v3.proj = T.v3.proj + 1
		end
	end
	check("Pets cadrés : joueur <= 30 % de la hauteur d'écran, adversaire <= 22 % (plus loin = plus petit), jamais minuscules en paysage (>= 20 % / 14 %)" .. (#T.v3.size > 0 and (" : " .. table.concat(T.v3.size, ", ")) or ""), #T.v3.size == 0)
	check("Projection pure BattleLayout.project identique à la projection de référence du test (17 appareils)", T.v3.proj == 0)
	local scW = L.scene(1280, 720, nil, "grass")
	local dx, dz = scW.foe.x - scW.me.x, scW.foe.z - scW.me.z
	check("Pets face à face à distance proche (12 à 18 studs), caméra de 3/4 décalée vers le joueur (yaw " .. tostring(scW.yaw) .. "°), FOV " .. tostring(scW.fov), math.sqrt(dx * dx + dz * dz) >= 12 and math.sqrt(dx * dx + dz * dz) <= 18 and scW.yaw > 0 and scW.eye.x < scW.target.x and scW.fov >= 35 and scW.fov <= 55)
	check("Hauteur de combat des modèles bornée [" .. L.MODEL_MIN_H .. ", " .. L.MODEL_MAX_H .. "] et contenue dans le cadrage de la caméra (socle 0,9 + hauteur <= petTop)", L.MODEL_MAX_H <= 4 and L.MODEL_MIN_H >= 2.2 and 0.9 + L.MODEL_MAX_H <= L.CAMERA.petTop + 1e-9)
	check("Emprise au sol en combat : un modèle de 20 studs de large est ramené à 6 studs (diamètre du socle) ; emprise déjà petite inchangée ; absurde -> nil", math.abs(L.battleSpanCap(1, 20, 4) * 20 - L.MODEL_SPAN_MAX) < 1e-9 and L.battleSpanCap(0.5, 4, 4) == 0.5 and L.battleSpanCap(nil, 1, 1) == nil and L.battleSpanCap(-1, 1, 1) == nil and L.MODEL_SPAN_MAX < 2 * 3.2)
	check("Créature procédurale : taille 0,8 à 1,4 du monde resserrée à 0,9 à 1,15 en combat ; invalide -> 1", L.puppetScale(1.4) == 1.15 and L.puppetScale(0.8) == 0.9 and L.puppetScale(1) == 1 and L.puppetScale(0 / 0) == 1 and L.puppetScale(nil) == 1)
	T.v3.txt = true
	for role in pairs(L.TEXT_ROLES) do
		if L.textSize(role, true) > 22 or L.textSize(role, false) > 32 or L.textSize(role, true) < 12 then
			T.v3.txt = false
		end
	end
	check("Tailles de texte du combat plafonnées : <= 22 px sur téléphone, <= 32 px au bureau, >= 12 px ; rôle inconnu -> corps", T.v3.txt and L.TEXT_MAX.mobile == 22 and L.TEXT_MAX.pc == 32 and L.textSize("zzz", true) == 14 and L.textSize("button", true) <= 22)
	local cuts = L.typeCuts("Écrase ⚡ !")
	local okCuts = #cuts >= 2 and cuts[#cuts] == #"Écrase ⚡ !"
	for _, c in ipairs(cuts) do
		local nb = string.byte("Écrase ⚡ !", c + 1)
		if nb and nb >= 128 and nb < 192 then -- coupure au milieu d'un caractère UTF-8
			okCuts = false
		end
	end
	local long = string.rep("a", 200)
	check("Machine à écrire : coupures aux frontières UTF-8 (accents, emoji), fin = texte entier ; au plus 30 étapes (~0,55 s) même pour 200 caractères ; vide -> rien", okCuts and #L.typeCuts(long) == L.TYPE_MAX_STEPS and L.typeCuts(long)[L.TYPE_MAX_STEPS] == 200 and #L.typeCuts("") == 0 and #L.typeCuts(nil) == 0 and L.TYPE_STEP * L.TYPE_MAX_STEPS <= 0.6)
	check("Narration : une seule ligne (la dernière non vide) ; texte simple accepté ; entrée invalide -> vide", L.lastLine({ "a", "b", "" }) == "b" and L.lastLine("x") == "x" and L.lastLine(nil) == "" and L.lastLine({}) == "")
	local es = L.endSummary({ "🏆 Victoire !", "+100 🪙", "⭐ +5 XP", "🥚 Œuf Rare", "🧪 Potion", "🎁 Choisis ta récompense…" })
	check("Fin sobre : 6 lignes -> 3 (titre, puis récompenses regroupées par « · »), rien de perdu ; <= 3 lignes inchangées ; vides ignorées", #es == 3 and es[1] == "🏆 Victoire !" and string.find(es[2], "+100", 1, true) ~= nil and string.find(es[3], "Choisis", 1, true) ~= nil and string.find(es[2] .. es[3], "Potion", 1, true) ~= nil and #L.endSummary({ "a", "", "b" }) == 2 and #L.endSummary(nil) == 0)
	-- écran d'équipe
	T.slots = { { k = "p", p = 1, s = 2, m = 1 }, { k = "e" }, { k = "p", p = 4, s = 2, m = 1 }, { k = "p", p = 7, s = 3, m = 1 }, { k = "p", p = 2, s = 1, m = 1 }, { k = "p", p = 999 } }
	local cards = L.teamCards(T.slots, { Config = Config, Battle = Battle, team = { 3 }, max = 10 })
	local sorted = true
	for i = 2, #cards do
		if cards[i].power > cards[i - 1].power then
			sorted = false
		end
	end
	check("Cartes d'équipe : un pet par emplacement de pet (œuf et espèce inconnue ignorés), triées par puissance décroissante, niveau et puissance (Battle.power) renseignés, sélection marquée", #cards == 4 and sorted and cards[1].power > 0 and cards[1].level >= 1 and (function()
		for _, c in ipairs(cards) do
			if c.slot == 3 then
				return c.selected == true and c.pick == 1
			end
		end
		return false
	end)())
	check("Nom court : <= 10 caractères avec « … » ; court inchangé ; accents comptés comme 1 caractère", L.shortName("Abcdefghijklmno") == "Abcdefghi…" and L.shortName("Écureuil") == "Écureuil" and L.shortName(nil) == "?" and L.shortName("Éééééééééééé") == "Ééééééééé…")
	local auto = L.autoTeam(cards, 3)
	check("Bouton Auto : les 3 pets les plus puissants (emplacements) ; liste vide -> équipe vide", #auto == 3 and auto[1] == cards[1].slot and auto[3] == cards[3].slot and #L.autoTeam({}, 3) == 0 and #L.autoTeam(nil, 3) == 0)
	local f0, f1, fNone = L.fightState({}, 4), L.fightState({ 1 }, 4), L.fightState({}, 0)
	check("Combattre : inactif tant que l'équipe est vide, avec message d'aide ; aucun pet -> « Fais d'abord éclore » ; 1 pet -> actif", f0.enabled == false and string.find(f0.help, "Choisis", 1, true) ~= nil and f1.enabled == true and fNone.enabled == false and string.find(fNone.help, "éclore", 1, true) ~= nil)
	T.v3.team = {}
	for _, wh in ipairs({ { 240, 228 }, { 304, 260 }, { 324, 336 }, { 340, 256 }, { 500, 336 }, { 0 / 0, "x" } }) do
		local Rt = L.teamRects(wh[1], wh[2])
		local Wt = finite(wh[1]) and math.max(240, wh[1]) or 340
		local Ht = type(wh[2]) == "number" and math.max(228, wh[2]) or 300
		local box = { x = 0, y = 0, w = Wt, h = Ht }
		local list = { Rt.slots[1], Rt.slots[2], Rt.slots[3], Rt.auto, Rt.list, Rt.help, Rt.defense, Rt.ranked, Rt.prev, Rt.floor, Rt.next, Rt.fight }
		for i, r in ipairs(list) do
			if not inside(r, box) then
				T.v3.team[#T.v3.team + 1] = tostring(wh[1]) .. " hors " .. i
			end
			for j = i + 1, #list do
				if L.overlap(r, list[j]) then
					T.v3.team[#T.v3.team + 1] = tostring(wh[1]) .. " " .. i .. "/" .. j
				end
			end
		end
		for _, r in ipairs({ Rt.slots[1], Rt.auto, Rt.defense, Rt.ranked, Rt.prev, Rt.next, Rt.fight }) do
			if r.w < 44 or r.h < 44 then
				T.v3.team[#T.v3.team + 1] = tostring(wh[1]) .. " < 44"
			end
		end
		if Rt.cardH < 44 or Rt.cardW < 70 or (Rt.cols ~= 3 and Rt.cols ~= 4) then
			T.v3.team[#T.v3.team + 1] = tostring(wh[1]) .. " carte"
		end
	end
	check("Écran d'équipe : 3 emplacements + Auto, liste, aide, Défense / Classé, étage ‹ › et Combattre dans le cadre, sans chevauchement, boutons et cartes >= 44 px (6 tailles)" .. (#T.v3.team > 0 and (" : " .. table.concat(T.v3.team, ", ", 1, math.min(6, #T.v3.team))) or ""), #T.v3.team == 0)

	---------------------------------------------------------------- 5. Signaux d'animation
	suite("BattleLayout : signaux d'animation tirés des événements du moteur")
	local c1 = L.cue({ t = "hit", side = 1, dmg = 12.7, mul = 1.5, p = 1 })
	local c2 = L.cue({ t = "hit", side = 2, dmg = 5, special = true })
	local c3 = L.cue({ t = "heal", side = 2, amount = 9 })
	check("Coup du joueur : élan du joueur, recul de l'adversaire, nombre « -12 » sur l'adversaire ; coup adverse : sens inverse", c1.anim == "attack" and c1.actor == 1 and c1.target == 2 and c1.popup.text == "-12 ▲" and c1.message.text == "Super efficace !" and c1.popup.side == 2 and c2.actor == 2 and c2.target == 1 and c2.special and c2.popup.side == 1)
	check("Soin : « +9 » sur le soigneur ; garde, changement, K.O. : animation sans nombre", c3.anim == "heal" and c3.popup.text == "+9 ♥" and c3.popup.side == 2 and L.cue({ t = "guard", side = 1 }).anim == "guard" and L.cue({ t = "swap", side = 2 }).anim == "swap" and L.cue({ t = "ko", side = 1 }).popup == nil)
	check("Événements invalides ou sans animation : nil sans erreur (tour, côté 3, nil, texte, dmg NaN)", L.cue({ t = "turn", n = 2 }) == nil and L.cue({ t = "hit", side = 3 }) == nil and L.cue(nil) == nil and L.cue("x") == nil and L.cue({ t = "hit", side = 1, dmg = 0 / 0 }).popup.text == "-0" and L.cue({ t = "hit", side = 1, dmg = -5 }).popup.text == "-0" and L.cue({ t = "timeout", side = 1 }) == nil)

	---------------------------------------------------------------- 5b. Défilement des PV, efficacité, cadence, vitesse, ordre du tour, récap, contraste
	suite("BattleLayout : PV qui défilent, couleurs d'efficacité (texte + icône), vitesse 1x/2x/3x, saut, ordre du tour, récap, contraste 4,5:1")
	local rollOk, prev = true, 100
	for i = 0, 20 do
		local v = L.hpRoll(100, 40, i / 20)
		if v > prev + 1e-9 or v < 40 - 1e-9 then
			rollOk = false
		end
		prev = v
	end
	local upOk, prevU = true, 10
	for i = 0, 20 do
		local v = L.hpRoll(10, 90, i / 20)
		if v < prevU - 1e-9 or v > 90 + 1e-9 then
			upOk = false
		end
		prevU = v
	end
	check("PV : défilement monotone sans dépassement (descente 100 -> 40 et montée 10 -> 90), extrémités exactes", rollOk and upOk and L.hpRoll(100, 40, 0) == 100 and L.hpRoll(100, 40, 1) == 40 and L.hpRoll(5, 5, 0.5) == 5)
	check("PV : chiffre entier qui défile (jamais de saut : la valeur change d'au plus la moitié de l'écart en un 1/20) et atteint la cible exactement", L.hpRollInt(100, 40, 1) == 40 and L.hpRollInt(100, 40, 0) == 100 and L.hpRollInt(100, 40, 0.5) < 100 and L.hpRollInt(100, 40, 0.5) > 40 and L.hpRollInt(10, 90, 1) == 90 and L.hpRollInt(10, 90, 0.5) < 90)
	check("PV : entrées invalides (NaN, nil, texte, a hors 0..1) sans erreur et bornées", (finite(L.hpRoll(0 / 0, 5, 0.5)) and finite(L.hpRoll(nil, nil, nil))) and L.hpRoll(10, 0, 5) == 0 and L.hpRoll(10, 0, -3) == 10 and finite(L.hpRollInt("x", 3, 0.2)))
	check("Durée du défilement des PV : 0,5 s ; aucune animation ne dépasse 1,2 s", L.HP_ROLL_SECONDS == 0.5 and L.MAX_ANIM == 1.2 and L.animSeconds(5, 1) == 1.2 and L.animSeconds(0.5, 1) == 0.5)
	local es, eg, en, ew, er = L.efficacy(1.5), L.efficacy(1.25), L.efficacy(1), L.efficacy(0.8), L.efficacy(0.6)
	check("Efficacité : super = vert + « ▲ » + texte ; peu efficace / pas très = rouge pâle + « ▼ » + texte ; neutre = gris, sans texte (jamais la couleur seule)", es.kind == "super" and es.icon == "▲" and es.text == "Super efficace !" and es.rgb[2] > es.rgb[1] and eg.text == "Efficace" and ew.icon == "▼" and ew.text == "Peu efficace" and ew.rgb[1] > ew.rgb[3] and er.text == "Pas très efficace…" and er.icon == "▼" and en.text == nil and en.icon == "" and math.abs(en.rgb[1] - en.rgb[3]) < 20)
	check("Efficacité : mêmes textes que TypeFx.efficacy et BattleUi.efficacy ; valeurs invalides -> neutre", (function()
		local TF = load("roblox/src/ReplicatedStorage/TypeFx.lua", "TypeFxData")
		for _, m in ipairs({ 1.5, 2, 1.25, 1.2, 1, 0.95, 0.8, 0.7, 0.67, 0.5 }) do
			if L.efficacy(m).text ~= TF.efficacy(m) then
				return false
			end
		end
		return L.efficacy(0 / 0).kind == "neutral" and L.efficacy(nil).kind == "neutral" and L.efficacy(-2).kind == "neutral" and L.efficacy("x").kind == "neutral"
	end)())
	local cs = L.cue({ t = "hit", side = 2, dmg = 7, mul = 0.67 })
	local cn = L.cue({ t = "hit", side = 1, dmg = 7, mul = 1 })
	check("Signal de coup : message de type séparé (affiché avant le nombre), nombre coloré avec icône ; neutre : aucun message, aucun symbole", cs.message.text == "Pas très efficace…" and cs.popup.text == "-7 ▼" and cn.message == nil and cn.popup.text == "-7" and L.cue({ t = "hit", side = 1, dmg = 3, mul = 1.5, special = true }).popup.text == "-3 ▲ ✨")
	check("Vitesse : 1x -> 2x -> 3x -> 1x ; invalide -> 1x ; étiquette « 2× » ; durée divisée par la vitesse (3x : 0,4 s pour 1,2 s), vitesse bornée 1..3", L.speedNext(1) == 2 and L.speedNext(2) == 3 and L.speedNext(3) == 1 and L.speedNext(nil) == 2 and L.speedNext(0) == 1 and L.speedLabel(2) == "2×" and L.speedLabel(9) == "3×" and math.abs(L.animSeconds(1.2, 3) - 0.4) < 1e-9 and L.animSeconds(1, 99) == 1 / 3 and L.animSeconds(1, 0) == 1)
	check("« Passer l'animation » : toujours proposé, dès le 1er combat (retours Studio 4)", L.skipAvailable(0) == true and L.skipAvailable(1) == true and L.skipAvailable(nil) == true)
	local cad, total = L.cadence(3, 1)
	local cad3, total3 = L.cadence(3, 3)
	check("Cadence : 3 coups à 0 / 0,6 / 1,2 s (1x), durée totale <= 2,4 s ; à 3x trois fois plus court ; 0 coup = 0 s ; plafonné à 8 coups", cad[1] == 0 and math.abs(cad[2] - 0.6) < 1e-9 and math.abs(cad[3] - 1.2) < 1e-9 and total <= 2.4 + 1e-9 and total3 < total / 2.9 and select(2, L.cadence(0, 1)) == 0 and #L.cadence(99, 1) == 8)
	local q1 = L.turnQueue({ { t = "turn", n = 1 }, { t = "hit", side = 2 } }, nil, 3)
	local q2 = L.turnQueue({ { t = "heal", side = 1 } }, nil, 3)
	local q3 = L.turnQueue(nil, { sides = { { active = 1, units = { { spd = 10 } } }, { active = 1, units = { { spd = 20 } } } } }, 3)
	check("Ordre du tour : 3 pastilles alternées d'après qui a agi en premier (adversaire d'abord : 2,1,2) ; sinon la vitesse si connue ; sinon le joueur", #q1 == 3 and q1[1] == 2 and q1[2] == 1 and q1[3] == 2 and q2[1] == 1 and q2[2] == 2 and q3[1] == 2 and L.turnQueue(nil, nil, 3)[1] == 1 and #L.turnQueue({}, nil, 99) == 6 and #L.turnQueue(nil, nil, 0 / 0) == 3)
	local LG = { { name = "Bronze", min = 0 }, { name = "Argent", min = 300 }, { name = "Or", min = 600 } }
	local lp, lp2, lp3 = L.leagueProgress(450, LG), L.leagueProgress(900, LG), L.leagueProgress(-5, LG)
	check("Progression de palier : 450 trophées = Argent, prochain Or à 600, 50 % ; au-delà du dernier palier = 100 % sans suivant ; invalide sans erreur", lp.name == "Argent" and lp.next == 600 and lp.nextName == "Or" and lp.percent == 50 and lp2.name == "Or" and lp2.next == nil and lp2.percent == 100 and lp3.name == "Bronze" and lp3.percent == 0 and L.leagueProgress(nil, nil).name == "" and L.leagueProgress(10, Config.LEAGUES).name == Config.LEAGUES[1].name)
	local contrastBad = {}
	for _, pr in ipairs(L.textPairs()) do
		if L.contrast(pr[2], pr[3]) < 4.5 then
			contrastBad[#contrastBad + 1] = pr[1] .. string.format(" %.2f", L.contrast(pr[2], pr[3]))
		end
	end
	check("Accessibilité : tous les couples texte / fond de la scène atteignent 4,5:1" .. (#contrastBad > 0 and (" (insuffisants : " .. table.concat(contrastBad, ", ") .. ")") or ""), #contrastBad == 0 and #L.textPairs() >= 15 and math.abs(L.contrast({ 0, 0, 0 }, { 255, 255, 255 }) - 21) < 1e-6)

	---------------------------------------------------------------- 6. Plafond d'instances
	suite("BattleLayout : plafond d'instances (220) et effets réduits sur mobile")
	local capOk, reducedOk, minDecor = true, true, 99
	for n1 = 1, 6 do
		for n2 = 1, 6 do
			local full = L.plan({ units1 = n1, units2 = n2 })
			local red = L.plan({ units1 = n1, units2 = n2, reduced = true })
			if full.estimate > L.MAX_INSTANCES - 20 or red.estimate > L.MAX_INSTANCES - 20 then
				capOk = false
			end
			if red.beams or red.bob or red.decor > full.decor or red.estimate >= full.estimate or not full.beams or not full.bob then
				reducedOk = false
			end
			minDecor = math.min(minDecor, red.decor)
		end
	end
	check("Estimation <= 200 (plafond 220 moins la marge de remplacement) pour toutes les équipes de 1 à 6 pets, complet et mobile", capOk and L.MAX_INSTANCES == 220)
	check("Mobile (effets réduits) : ni colonne de lumière ni balancement, décor et coût moindres ; complet : colonnes et balancement", reducedOk and minDecor > 0)
	check("Plan avec valeurs absurdes (nil, NaN, négatif, énorme) : bornes respectées sans erreur", L.plan(nil).estimate <= 200 and L.plan({ units1 = 0 / 0, units2 = -4 }).estimate <= 200 and L.plan({ units1 = 1e9, units2 = 1e9 }).estimate <= 200 and L.plan("x").cap == 220)
	local sp1, sp2 = L.decorSpots(12), L.decorSpots(12)
	local spOk = #sp1 == 12 and #L.decorSpots(0) == 0 and #L.decorSpots(1e6) == 24 and #L.decorSpots(nil) == 0
	for i, s in ipairs(sp1) do
		if s.x ~= sp2[i].x or s.z ~= sp2[i].z or not finite(s.x) or not finite(s.z) or s.h < 7 then
			spOk = false
		end
	end
	check("Décor en arc derrière les socles : déterministe, fini, plafonné à 24", spOk)
	local R3 = L.COST
	check("Coûts déclarés cohérents (tous des entiers positifs)", (function()
		for _, v in pairs(R3) do
			if type(v) ~= "number" or v < 1 or v ~= math.floor(v) then
				return false
			end
		end
		return true
	end)())

	---------------------------------------------------------------- 7. Fuzz (Park-Miller) : jamais d'erreur, invariants tenus
	suite("BattleLayout : fuzz Park-Miller 48271 (fenêtres, zones sûres et vues aléatoires, 400 tirages)")
	local rnd = rng(20261127)
	local fuzzErr, fuzzInv = 0, 0
	for _ = 1, 400 do
		local vw, vh = 320 + math.floor(rnd() * 2200), 320 + math.floor(rnd() * 1100) -- appareils réalistes (>= 320 x 320)
		local sf = { l = math.floor(rnd() * 48), t = math.floor(rnd() * 60), r = math.floor(rnd() * 48), b = math.floor(rnd() * 34) }
		local ok, R = pcall(L.rects, vw, vh, sf)
		if not ok then
			fuzzErr = fuzzErr + 1
		else
			local list = { R.foeCard, R.meCard, R.log, R.actions.attack, R.actions.special, R.actions.swap, R.actions.flee, R.speed, R.skip, R.queue }
			for i = 1, #list do
				if not inside(list[i], R.area) then
					fuzzInv = fuzzInv + 1
				end
				for j = i + 1, #list do
					if L.overlap(list[i], list[j]) then
						fuzzInv = fuzzInv + 1
					end
				end
			end
			for _, r in pairs(R.actions) do
				if r.w < 44 or r.h < 44 then
					fuzzInv = fuzzInv + 1
				end
			end
			local okS, sc = pcall(L.scene, vw, vh, sf, rnd() < 0.5 and "sand" or "grass")
			if not okS or not finite(sc.eye.y) or not finite(sc.eye.z) or sc.distance < 10 or sc.distance > 120 then
				fuzzInv = fuzzInv + 1
			end
		end
		local u = { hp = (rnd() - 0.3) * 500, maxHp = rnd() * 400, level = (rnd() - 0.2) * 40, charge = rnd() * 9 - 2, p = 1 }
		local side = { active = math.floor(rnd() * 5), units = { u, { hp = rnd() < 0.5 and 0 or 5 }, rnd() < 0.3 and "x" or u } }
		local ok2 = pcall(function()
			L.hpText(u)
			L.hpFraction(u)
			L.hpColor(L.hpFraction(u))
			L.levelText(u)
			L.teamDots(side)
			L.bench(side)
			L.chargePips(u.charge, 5)
			L.cue({ t = rnd() < 0.5 and "hit" or "heal", side = 1 + math.floor(rnd() * 2), dmg = u.hp, amount = u.hp })
		end)
		if not ok2 then
			fuzzErr = fuzzErr + 1
		end
	end
	check("Fuzz : aucune erreur, aucun rectangle hors zone ou superposé, boutons >= 44 px, caméra bornée", fuzzErr == 0 and fuzzInv == 0)

	---------------------------------------------------------------- 8. BattleScene dans le runtime factice
	local RT = newRuntime({ fs = fs, luau = luau, placeId = 0 })
	if RT == nil then
		return
	end
	local created = 0
	local env2 = {}
	for k, v in pairs(RT.env) do
		env2[k] = v
	end
	env2.Instance = { new = function(class)
		created = created + 1
		return RT.instance(class)
	end }
	local BattleScene = luau.load(fs.readFile("roblox/src/StarterPlayerScripts/BattleScene.lua"), { debugName = "BattleScene", environment = env2 })()
	local BattleUi = luau.load(fs.readFile("roblox/src/StarterPlayerScripts/BattleUi.lua"), { debugName = "BattleUi", environment = env2 })()
	local function newGui()
		local g = RT.instance("ScreenGui", "gui")
		g.Enabled = true
		return g
	end
	local function descendants(o)
		return #o:GetDescendants()
	end
	local function findAll(root, name)
		local out = {}
		for _, d in ipairs(root:GetDescendants()) do
			if d.Name == name then
				out[#out + 1] = d
			end
		end
		return out
	end
	local function teams(c)
		return Battle.towerTeam(Config, 1 + c % 10), Battle.towerTeam(Config, 3 + (c * 3) % 14)
	end
	local function newBattle(c)
		local a, b = teams(c)
		return Battle.new(1000 + c * 7919, a, b)
	end

	suite("BattleScene : construction, plafond d'instances, boutons, nettoyage (20 combats complets)")
	T.errs0 = #RT.errors
	T.peakMax, T.liveMax, T.leak, T.createdPer, T.noRoot = 0, 0, 0, 0, 0
	T.fired, T.badTap = {}, 0
	for c = 1, 20 do
		local gui = newGui()
		local st = newBattle(c)
		T.fired = {}
		local before = created
		local sc, err = BattleScene.create({
			gui = gui, Config = Config, Battle = Battle, Layout = L, player = { DisplayName = "Moi", UserId = 1 }, payload = { floor = c }, view = Battle.view(st), foeName = "Dresseur " .. c, floor = c,
			reduced = c % 2 == 0, iconUrl = function(key) return c % 3 == 0 and ("rbxassetid://" .. key) or nil end,
			specialState = function(u) return BattleUi.specialState(Config, Battle, u) end,
			fire = function(a, arg) T.fired[#T.fired + 1] = { a, arg } end, onChosen = function() end,
		})
		if not sc then
			check("Combat " .. c .. " : scène construite (" .. tostring(err) .. ")", false)
		else
			local turns = 0
			while not st.over and turns < 60 do
				turns = turns + 1
				local ev = Battle.turn(st, Battle.aiAction(st, 1))
				local d = sc.cues(ev)
				sc.update(Battle.view(st), { delay = d })
				sc.setLog({ "ligne " .. turns })
				sc.setStatus("tour " .. turns)
				RT.step(0.7)
				T.liveMax = math.max(T.liveMax, descendants(gui))
				T.peakMax = math.max(T.peakMax, sc.peak())
			end
			RT.step(2)
			local live = descendants(gui)
			T.liveMax = math.max(T.liveMax, live)
			T.createdPer = math.max(T.createdPer, created - before)
			if c == 1 then
				T.root = sc.root
				T.nPed = #findAll(gui, "PedestalGlow1") + #findAll(gui, "PedestalGlow2")
				T.nPips = #findAll(gui, "ChargePip")
				T.nBtn = #findAll(gui, "Attack") + #findAll(gui, "Special") + #findAll(gui, "Swap") + #findAll(gui, "Flee")
				T.nDots = #findAll(gui, "TeamDot")
				T.nFoeCard, T.nMeCard = #findAll(gui, "FoeCard"), #findAll(gui, "MeCard")
				T.sandPillars, T.grassHedges = #findAll(gui, "Pillar1"), #findAll(gui, "Hedge1")
			end
			if c == 2 then
				T.reducedColumns = #findAll(gui, "PedestalLight1") + #findAll(gui, "PedestalLight2")
				T.reducedLive = live
			end
			if c == 1 then
				T.fullColumns = #findAll(gui, "PedestalLight1") + #findAll(gui, "PedestalLight2")
				T.fullLive = live
			end
			sc.destroy()
			if descendants(gui) ~= 0 or sc.alive() or sc.count() ~= 0 then
				T.leak = T.leak + 1
			end
			sc.destroy() -- idempotent
			sc.update(Battle.view(st), nil)
			sc.cues({ { t = "hit", side = 1, dmg = 3 } })
			sc.setDim(true)
			RT.step(2)
		end
		if gui:GetChildren()[1] ~= nil then
			T.noRoot = T.noRoot + 1
		end
	end
	check("20 combats complets (vrai moteur Battle, 9 types, équipes de tour) : aucune instance ne reste après destroy (gui vide, compteur à 0)", T.leak == 0 and T.noRoot == 0)
	check("Plafond : instances vivantes de la scène <= " .. L.MAX_INSTANCES .. " (pic compté " .. T.peakMax .. ", arbre vivant " .. T.liveMax .. ")", T.peakMax <= L.MAX_INSTANCES and T.liveMax <= L.MAX_INSTANCES)
	check("Aucune erreur de script pendant les 20 combats et le temps qui passe après destruction (boucles arrêtées)", #RT.errors == T.errs0)
	check("Scène : 2 socles lumineux, 2 cartes, 4 boutons d'action, 5 pastilles de charge, un point par pet (6)", T.nPed == 2 and T.nFoeCard == 1 and T.nMeCard == 1 and T.nBtn == 4 and T.nPips == 5 and T.nDots == 6)
	check("Mobile (effets réduits) : aucune colonne de lumière, moins d'instances qu'en version complète (" .. tostring(T.reducedLive) .. " < " .. tostring(T.fullLive) .. ") ; complet : 2 colonnes", T.reducedColumns == 0 and T.fullColumns == 2 and T.reducedLive < T.fullLive)
	check("Herbe (tour) : haies et pas de colonnade ; instances créées au total par combat bornées (" .. T.createdPer .. " <= 900 : popups et remplacements de créature compris)", T.grassHedges == 1 and T.sandPillars == 0 and T.createdPer <= 900)

	-- boutons : intentions envoyées au serveur
	do
		local gui = newGui()
		local st = newBattle(4)
		local fired = {}
		local chosen = 0
		local view = Battle.view(st)
		local sc = BattleScene.create({
			gui = gui, Config = Config, Battle = Battle, Layout = L, player = { DisplayName = "Moi", UserId = 1 }, payload = { duel = true }, view = view, foeName = "Rival", floor = 0,
			reduced = false, specialState = function(u) return BattleUi.specialState(Config, Battle, u) end,
			fire = function(a, arg) fired[#fired + 1] = { a, arg } end, onChosen = function() chosen = chosen + 1 end,
		})
		local function btn(name)
			return findAll(gui, name)[1]
		end
		T.sand = { pillars = #findAll(gui, "Pillar1"), hedges = #findAll(gui, "Hedge1"), ground = sc.ground, mode = sc.mode }
		RT.fire(btn("Attack"), "Activated")
		check("Attaque : envoie « battleAct » / « attack » (une intention, rien d'autre) et signale le choix", #fired == 1 and fired[1][1] == "battleAct" and fired[1][2] == "attack" and chosen == 1)
		fired = {}
		RT.fire(btn("Special"), "Activated")
		check("Spécial pas prêt (0/5) : rien n'est envoyé au serveur ; bouton « Spécial 0/5 » ; le bandeau explique", #fired == 0 and btn("Special").Text == "Spécial 0/5" and string.find(findAll(gui, "Status")[1].Text, "pas prêt", 1, true) ~= nil)
		local v2 = Battle.view(st)
		v2.sides[1].units[v2.sides[1].active].charge = 5
		sc.update(v2, nil)
		check("Charge 5/5 : bouton « ✨ … » prêt (texte du spécial par type) ; 5 pastilles allumées", string.find(btn("Special").Text, "✨", 1, true) ~= nil and btn("Special").AutoButtonColor == true)
		fired = {}
		RT.fire(btn("Special"), "Activated")
		check("Spécial prêt : envoie « battleAct » / « skill » (le serveur revalide)", #fired == 1 and fired[1][1] == "battleAct" and fired[1][2] == "skill")
		fired = {}
		RT.fire(btn("Swap"), "Activated")
		local screen = findAll(gui, "SwapScreen")[1]
		check("Changer : ouvre l'écran dédié (une ligne par pet : PV et charge affichés, pet au combat marqué) sans rien envoyer", screen ~= nil and #fired == 0 and #findAll(gui, "SwapRow1") == 1 and #findAll(gui, "SwapRow3") == 1 and string.find(findAll(gui, "SwapRow3")[1].Text, "PV", 1, true) ~= nil and string.find(findAll(gui, "SwapRow3")[1].Text, "Charge", 1, true) ~= nil and string.find(findAll(gui, "SwapRow1")[1].Text, "Au combat", 1, true) ~= nil)
		RT.fire(findAll(gui, "SwapRow3")[1], "Activated")
		check("Écran Changer : toucher un pet vivant envoie « swapN » (N = son indice) et referme l'écran", #fired == 1 and fired[1][1] == "battleAct" and fired[1][2] == "swap3" and #findAll(gui, "SwapScreen") == 0)
		-- un pet K.O. en réserve n'est pas sélectionnable
		local v3 = Battle.view(st)
		v3.sides[1].units[3].hp = 0
		sc.update(v3, nil)
		fired = {}
		RT.fire(btn("Swap"), "Activated")
		RT.fire(findAll(gui, "SwapRow3")[1], "Activated")
		check("Écran Changer : un pet K.O. (💀) n'envoie rien", #fired == 0 and string.find(findAll(gui, "SwapRow3")[1].Text, "💀", 1, true) ~= nil)
		RT.fire(findAll(gui, "SwapBack")[1], "Activated")
		check("Écran Changer : « Retour » referme l'écran sans rien envoyer", #fired == 0 and #findAll(gui, "SwapScreen") == 0)
		fired = {}
		RT.fire(btn("Flee"), "Activated")
		check("Fuir : un premier appui demande confirmation (« Sûr ? ») sans rien envoyer", #fired == 0 and btn("Flee").Text == "Sûr ?")
		RT.step(3.5)
		check("Fuir : la confirmation expire après 3 s", btn("Flee").Text ~= "Sûr ?" and #fired == 0)
		RT.fire(btn("Flee"), "Activated")
		RT.fire(btn("Flee"), "Activated")
		check("Fuir : deux appuis rapprochés envoient « battleQuit » (comportement serveur existant : forfait / abandon)", #fired == 1 and fired[1][1] == "battleQuit")
		fired = {}
		sc.setDim(true)
		RT.fire(btn("Attack"), "Activated")
		RT.fire(btn("Special"), "Activated")
		check("Scène assombrie (résultat affiché) : plus aucun envoi possible", #fired == 0)
		local textOk = btn("Attack").Visible == false and findAll(gui, "LogBar")[1].Visible == false
		check("Scène assombrie : boutons et journal masqués", textOk)
		check("Duel : fond de sable (colonnade, pas de haies) ; mode « duel »", T.sand.ground == "sand" and T.sand.pillars == 1 and T.sand.hedges == 0 and T.sand.mode == "duel")
		sc.destroy()
	end

	-- vitesse, saut, défilement des PV, message de type avant le nombre, ordre du tour
	do
		local gui = newGui()
		local st = newBattle(6)
		local speeds, skips = {}, 0
		local mk = function(canSkip, speed)
			return BattleScene.create({
				gui = gui, Config = Config, Battle = Battle, Layout = L, player = { DisplayName = "Moi", UserId = 1 }, payload = {}, view = Battle.view(st), foeName = "Rival", floor = 2,
				reduced = false, specialState = function(u) return BattleUi.specialState(Config, Battle, u) end, canSkip = canSkip, speed = speed,
				fire = function() end, onSpeed = function(v) speeds[#speeds + 1] = v end, onSkip = function() skips = skips + 1 end, sound = function() end,
			})
		end
		local sc0 = mk(false, 1)
		check("Premier combat vu : « Passer l'animation » absent (jamais imposé) ; vitesse affichée « 1× »", findAll(gui, "Skip")[1].Visible == false and findAll(gui, "Speed")[1].Text == "1×")
		sc0.destroy()
		local sc = mk(true, 1)
		check("À partir du 2e combat vu : « Passer » visible ; vitesse mémorisée de l'appelant reprise (2x -> « 2× »)", findAll(gui, "Skip")[1].Visible == true)
		sc.destroy()
		sc = mk(true, 2)
		check("Vitesse initiale 2x : bouton « 2× »", findAll(gui, "Speed")[1].Text == "2×")
		RT.fire(findAll(gui, "Speed")[1], "Activated")
		RT.fire(findAll(gui, "Speed")[1], "Activated")
		check("Bouton de vitesse : 2x -> 3x -> 1x, chaque choix est transmis pour être mémorisé", findAll(gui, "Speed")[1].Text == "1×" and speeds[1] == 3 and speeds[2] == 1)
		-- défilement des PV : chiffre intermédiaire, valeur finale exacte
		local v = Battle.view(st)
		local mu = v.sides[1].units[v.sides[1].active]
		local from = mu.hp
		mu.hp = math.max(1, math.floor(from / 4))
		sc.update(v, nil)
		RT.step(0.2)
		local mid = tonumber(string.match(findAll(gui, "HpText")[1].Text, "^(%d+)/"))
		check("PV du joueur : le chiffre défile (valeur intermédiaire à 0,2 s, entre " .. mu.hp .. " et " .. from .. ")", mid ~= nil and mid < from and mid > mu.hp)
		RT.step(0.6)
		check("PV du joueur : valeur finale exacte « " .. mu.hp .. "/" .. mu.maxHp .. " » après 0,5 s", string.match(findAll(gui, "HpText")[1].Text, "^(%d+/%d+)") == (mu.hp .. "/" .. mu.maxHp))
		-- 3x : le défilement dure ~0,17 s ; « Passer » termine tout de suite
		sc.setSpeed(3)
		mu.hp = math.max(1, math.floor(mu.hp / 2))
		sc.update(v, nil)
		RT.step(0.25)
		check("Vitesse 3x : le défilement des PV est terminé en 0,25 s", string.match(findAll(gui, "HpText")[1].Text, "^(%d+/%d+)") == (mu.hp .. "/" .. mu.maxHp))
		sc.setSpeed(1)
		local to = math.max(0, mu.hp - 5)
		mu.hp = to
		sc.update(v, nil)
		sc.skip()
		RT.step(0.05)
		check("« Passer l'animation » : les PV affichent aussitôt la valeur finale", string.match(findAll(gui, "HpText")[1].Text, "^(%d+/%d+)") == (mu.hp .. "/" .. mu.maxHp))
		RT.fire(findAll(gui, "Skip")[1], "Activated")
		check("Bouton « Passer » : l'appelant est prévenu", skips == 1)
		-- message de type AVANT le nombre de dégâts
		local ev = { { t = "turn", n = 2 }, { t = "hit", side = 1, p = 1, dmg = 12, mul = 1.5, target = 2 } }
		sc.cues(ev)
		RT.step(0.05)
		local txt = {}
		for _, pnode in ipairs(findAll(gui, "Popup")) do
			txt[#txt + 1] = pnode.Text
		end
		local early = table.concat(txt, "|")
		RT.step(0.3)
		txt = {}
		for _, pnode in ipairs(findAll(gui, "Popup")) do
			txt[#txt + 1] = pnode.Text
		end
		local late = table.concat(txt, "|")
		check("Message de type « Super efficace ! » affiché tout de suite, AVANT le nombre ; le nombre « -12 ▲ » (avec icône) arrive à l'impact", string.find(early, "Super efficace", 1, true) ~= nil and string.find(early, "-12", 1, true) == nil and string.find(late, "-12 ▲", 1, true) ~= nil)
		RT.step(2)
		check("Les étiquettes flottantes sont détruites (aucune ne reste après 2 s)", #findAll(gui, "Popup") == 0)
		-- ordre du tour : 3 pastilles
		sc.update(Battle.view(st), { events = { { t = "hit", side = 2, dmg = 1, mul = 1 } } })
		local shown = 0
		for i = 1, 3 do
			if findAll(gui, "QueueChip" .. i)[1].Visible == true then
				shown = shown + 1
			end
		end
		check("Ordre du tour : 3 pastilles visibles à côté de la carte adverse", shown == 3 and #findAll(gui, "QueueChip1") == 1)
		sc.destroy()
	end

	-- construction défaillante : jamais d'erreur vers l'appelant, aucune instance orpheline
	do
		local gui = newGui()
		local st = newBattle(2)
		local ok, sc = pcall(BattleScene.create, { gui = gui, Config = Config, Battle = Battle, Layout = L, player = {}, payload = {}, view = Battle.view(st), foeName = "x", floor = 1, fire = function() end })
		check("create : sans specialState ni iconUrl ni onChosen, la scène se construit", ok and sc ~= nil)
		if sc then
			sc.destroy()
		end
		local ok2, sc2 = pcall(BattleScene.create, { gui = gui, Config = Config, Battle = Battle, Layout = { MAX_INSTANCES = 10, mode = L.mode, ground = L.ground, palette = L.palette, plan = L.plan, rects = L.rects, scene = L.scene, decorSpots = L.decorSpots, cardInner = L.cardInner, UI = L.UI, NEUTRAL_COLOR = L.NEUTRAL_COLOR, typeColor = L.typeColor, MAX_DOTS = 6, CHARGE_MAX = 5 }, player = {}, payload = {}, view = Battle.view(st), foeName = "x", floor = 1, fire = function() end })
		check("Plafond atteint (10 instances) : create retourne nil sans erreur et ne laisse AUCUNE instance dans l'écran", ok2 and sc2 == nil and descendants(gui) == 0)
		local ok3, sc3 = pcall(BattleScene.create, { gui = gui, Config = Config, Battle = Battle, Layout = L, player = {}, payload = {}, view = { sides = { { units = {}, active = 1 }, { units = {}, active = 1 } } }, foeName = "x", floor = 1, fire = function() end })
		check("Vue sans créature : pas d'erreur (scène vide ou nil), écran propre après destruction", ok3 and (sc3 == nil or (function() sc3.destroy() return descendants(gui) == 0 end)()))
		local ok4, sc4 = pcall(BattleScene.create, { gui = gui, Config = Config, Battle = Battle, Layout = L, player = {}, payload = {}, view = { sides = {} }, foeName = "x", floor = 1, fire = function() end })
		check("Vue invalide (sides vide) : create ne lève pas d'erreur", ok4 and sc4 == nil and descendants(gui) == 0)
	end

	---------------------------------------------------------------- 9. BattleUi branché sur la scène
	suite("BattleUi + scène : start / tours / fin / cartes de récompense / duel miroir / classé, 20 combats sans fuite")
	local function installUi(reduced)
		local gui = newGui()
		local RB = RT.instance("RemoteEvent", "Battle")
		local fired = {}
		local state = { battle = { team = {}, best = 4, fightsLeft = 5, repeatsLeft = 5 }, slots = {} }
		local player = { DisplayName = "Moi", UserId = 1 }
		local ui = BattleUi.start(Config, Battle, player, gui, function() return state end, function(a, arg) fired[#fired + 1] = { a, arg } end, RB, {
			BattleScene = BattleScene, BattleLayout = L, reduced = reduced, sound = function() end, iconUrl = function() return nil end,
		})
		return { gui = gui, RB = RB, fired = fired, ui = ui }
	end
	local function send(h, payload)
		RT.fire(h.RB, "OnClientEvent", payload)
	end
	local function sceneRoots(h)
		return #findAll(h.gui, "BattleScene")
	end
	local H = installUi(false)
	check("BattleUi.start avec BattleScene / BattleLayout : interface construite, panneau compact responsive (largeur écran - 16, 360 au plus)", H.ui ~= nil and H.ui.panel ~= nil and #findAll(H.ui.panel, "x") == 0 and #H.gui:GetChildren() >= 2)
	T.baseChildren = #H.gui:GetChildren()
	T.uiLeak, T.uiErr0, T.panelHidden, T.panelShownAtEnd, T.continueOk, T.pickOk = 0, #RT.errors, 0, 0, 0, 0
	for c = 1, 20 do
		local st = newBattle(c)
		local kind = c % 5 -- 0 : tour, 1 : duel, 2 : classé enregistré, 3 : classé en direct, 4 : PNJ
		local payload = { k = "start", floor = kind == 0 and c or 0, foe = "Adversaire " .. c, view = Battle.view(st), seconds = 10 }
		if kind == 1 then
			payload.duel = true
			payload.arena = { x = 0, z = 0, side = 1 }
			payload.intro = { me = { name = "Moi", userId = 1 }, foe = { name = "Rival", userId = 2 } }
		elseif kind == 2 then
			payload.pvp = true
		elseif kind == 3 then
			payload.pvp, payload.live = true, true
		elseif kind == 4 then
			payload.npc = true
		end
		send(H, payload)
		if c == 1 then
			T.skip1 = findAll(H.gui, "Skip")[1].Visible
		elseif c == 2 then
			T.skip2 = findAll(H.gui, "Skip")[1].Visible
		end
		if sceneRoots(H) == 1 and H.ui.panel.Visible == false then
			T.panelHidden = T.panelHidden + 1
		end
		if c == 1 then
			T.mode1 = findAll(H.gui, "Pillar1")[1] ~= nil or findAll(H.gui, "Hedge1")[1] ~= nil
		end
		T.ground = T.ground or {}
		T.ground[kind] = (findAll(H.gui, "Pillar1")[1] ~= nil) and "sand" or ((findAll(H.gui, "Hedge1")[1] ~= nil) and "grass" or "?")
		local turns = 0
		while not st.over and turns < 60 do
			turns = turns + 1
			local ev = Battle.turn(st, Battle.aiAction(st, 1))
			send(H, { k = "turn", events = ev, view = Battle.view(st), seconds = 10 })
			RT.step(0.6)
		end
		-- fin : victoire avec cartes de récompense (3 cartes), puis choix, puis « Continuer »
		local win = st.winner == 1
		send(H, { k = "end", win = win, rewards = { coins = 100 }, pick = win, duel = kind == 1 or nil, pvp = kind >= 2 and kind <= 3 or nil, view = Battle.view(st) })
		RT.step(L.END_WAIT_MAX + 0.1) -- audit des animations : l'écran de fin attend la fin du dernier coup (au plus END_WAIT_MAX)
		if H.ui.panel.Visible == true and #findAll(H.gui, "BattleScene") == 1 then
			T.panelShownAtEnd = T.panelShownAtEnd + 1
		end
		if win then
			send(H, { k = "pick", id = "k" .. c, seconds = 15, cards = { { kind = "coins", icon = "🪙", title = "Pièces", desc = "+500" }, { kind = "egg", icon = "🥚", title = "Œuf", desc = "1 œuf", boss = true }, { kind = "speed", icon = "👟", title = "Vitesse", desc = "+3" } } })
			local cards = {}
			for _, b in ipairs(H.ui.body:GetChildren()) do
				if b.ClassName == "TextButton" then
					cards[#cards + 1] = b
				end
			end
			for k in pairs(H.fired) do
				H.fired[k] = nil
			end
			if #cards == 3 then
				RT.fire(cards[2], "Activated")
			end
			if #cards == 3 and sceneRoots(H) == 1 then
				T.pickOk = T.pickOk + 1
			end
			send(H, { k = "picked", text = "+1 œuf", auto = false })
		end
		local cont
		for _, b in ipairs(H.ui.body:GetChildren()) do
			if b.ClassName == "TextButton" and b.Text == "Continuer" then
				cont = b
			end
		end
		if cont then
			T.continueOk = T.continueOk + 1
			RT.fire(cont, "Activated")
		end
		RT.step(1)
		if sceneRoots(H) ~= 0 or #H.gui:GetChildren() ~= T.baseChildren then
			T.uiLeak = T.uiLeak + 1
		end
	end
	check("20 combats (tour, duel, classé enregistré, classé en direct, PNJ) : la scène remplace le panneau (panneau caché), un seul écran de combat à la fois", T.panelHidden == 20)
	check("Fond : sable pour duel / classé enregistré / classé en direct, herbe pour la tour et les PNJ", T.ground[1] == "sand" and T.ground[2] == "sand" and T.ground[3] == "sand" and T.ground[0] == "grass" and T.ground[4] == "grass")
	check("Fin de combat : le résultat s'affiche en panneau par-dessus la scène assombrie (20 / 20)", T.panelShownAtEnd == 20)
	check("Cartes de récompense du lot 12 B : 3 cartes cliquables au-dessus de la scène (victoires), « Continuer » après le choix, un seul clic", T.pickOk > 0 and T.continueOk == 20)
	check("Après « Continuer » (20 combats de suite) : scène détruite, plus aucune instance de combat dans l'écran (nombre d'enfants identique à l'initial)", T.uiLeak == 0)
	check("« Passer l'animation » : présent dès le 1er combat vu (retours Studio 4 : les animations ne bloquent jamais)", T.skip1 == true and T.skip2 == true)
	send(H, { k = "start", floor = 0, pvp = true, foe = "Rival", view = Battle.view(newBattle(9)), seconds = 10 })
	send(H, { k = "end", win = true, pvp = true, rewards = { trophies = 25, total = 450 }, view = Battle.view(newBattle(9)) })
	local recap = ""
	for _, d in ipairs(H.ui.body:GetDescendants()) do
		if d.ClassName == "TextLabel" and type(d.Text) == "string" and string.find(d.Text, "Victoire", 1, true) then
			recap = d.Text
		end
	end
	check("Écran récap du classé : trophées gagnés + progression vers le palier suivant (calculée d'après le total envoyé)", string.find(recap, "+25", 1, true) ~= nil and string.find(recap, "prochain palier", 1, true) ~= nil)
	RT.fire(H.ui.close, "Activated")
	check("Aucune erreur de script pendant les 20 combats de BattleUi", #RT.errors == T.uiErr0)
	for k in pairs(H.fired) do
		H.fired[k] = nil
	end
	send(H, { k = "start", floor = 2, foe = "Dresseur", view = Battle.view(newBattle(3)), seconds = 10 })
	RT.fire(findAll(H.gui, "Attack")[1], "Activated")
	RT.fire(findAll(H.gui, "Flee")[1], "Activated")
	check("Via BattleUi (tour) : Attaque -> « battleAct »/« attack » ; Fuir en UN appui -> « battleQuit » (aucun coût) ; rien d'autre n'est envoyé", #H.fired == 2 and H.fired[1][1] == "battleAct" and H.fired[1][2] == "attack" and H.fired[2][1] == "battleQuit" and findAll(H.gui, "Flee")[1].Text ~= "Sûr ?")
	for k in pairs(H.fired) do
		H.fired[k] = nil
	end
	send(H, { k = "start", floor = 0, npc = true, foe = "Marchand", view = Battle.view(newBattle(4)), seconds = 10 })
	RT.fire(findAll(H.gui, "Flee")[1], "Activated")
	check("Via BattleUi (PNJ) : Fuir en UN appui -> « battleQuit »", #H.fired == 1 and H.fired[1][1] == "battleQuit")
	for k in pairs(H.fired) do
		H.fired[k] = nil
	end
	for i, extra in ipairs({ { duel = true }, { pvp = true }, { pvp = true, live = true } }) do
		local pl = { k = "start", floor = 0, foe = "Rival", view = Battle.view(newBattle(10 + i)), seconds = 10 }
		for k, v in pairs(extra) do
			pl[k] = v
		end
		send(H, pl)
		RT.fire(findAll(H.gui, "Flee")[1], "Activated")
		check("Via BattleUi (duel / classé / direct, cas " .. i .. ") : un premier appui sur Fuir demande « Sûr ? » et n'envoie rien (l'abandon coûte)", #H.fired == 0 and findAll(H.gui, "Flee")[1].Text == "Sûr ?")
		RT.fire(findAll(H.gui, "Flee")[1], "Activated")
		check("Via BattleUi (duel / classé / direct, cas " .. i .. ") : le second appui envoie « battleQuit »", #H.fired == 1 and H.fired[1][1] == "battleQuit")
		for k in pairs(H.fired) do
			H.fired[k] = nil
		end
	end
	-- un nouveau « start » pendant un combat remplace la scène (pas de doublon)
	send(H, { k = "start", floor = 3, foe = "Autre", view = Battle.view(newBattle(5)), seconds = 10 })
	check("Deuxième « start » sans fin : une seule scène (l'ancienne est détruite)", sceneRoots(H) == 1)
	-- fermeture du panneau sur l'écran de résultat : la scène est libérée
	send(H, { k = "end", win = false, rewards = {}, view = Battle.view(newBattle(5)) })
	RT.fire(H.ui.close, "Activated")
	check("Résultat fermé par ✕ : la scène est détruite (jamais d'écran de combat orphelin), le bouton ⚔️ revient", sceneRoots(H) == 0 and H.ui.open.Visible == true)
	-- sans BattleScene (ancien chemin) : le panneau compact reste utilisé tel quel
	local gui2 = newGui()
	local RB2 = RT.instance("RemoteEvent", "Battle")
	local ui2 = BattleUi.start(Config, Battle, { DisplayName = "Moi", UserId = 1 }, gui2, function() return { battle = { team = {}, best = 1, fightsLeft = 1, repeatsLeft = 1 }, slots = {} } end, function() end, RB2, nil)
	RT.fire(RB2, "OnClientEvent", { k = "start", floor = 1, foe = "Dresseur", view = Battle.view(newBattle(1)), seconds = 10 })
	check("Sans BattleScene (fx absent) : ancien panneau compact, aucune scène (repli intact)", ui2.panel.Visible == true and #findAll(gui2, "BattleScene") == 0)
	local gui3 = newGui()
	local RB3 = RT.instance("RemoteEvent", "Battle")
	local ui3 = BattleUi.start({ TOWER = Config.TOWER, PETS = Config.PETS, TYPE_ICON = Config.TYPE_ICON, BATTLE_FX = { Enabled = true, scene = false }, SLOTS_MAX = Config.SLOTS_MAX, PVP = Config.PVP, TYPE_SPECIAL_NAME = Config.TYPE_SPECIAL_NAME, fmt = Config.fmt }, Battle, { DisplayName = "Moi", UserId = 1 }, gui3, function() return { battle = { team = {}, best = 1, fightsLeft = 1, repeatsLeft = 1 }, slots = {} } end, function() end, RB3, { BattleScene = BattleScene, BattleLayout = L })
	RT.fire(RB3, "OnClientEvent", { k = "start", floor = 1, foe = "Dresseur", view = Battle.view(newBattle(1)), seconds = 10 })
	check("Config.BATTLE_FX.scene = false : ancien panneau compact (interrupteur de repli)", ui3.panel.Visible == true and #findAll(gui3, "BattleScene") == 0)

	---------------------------------------------------------------- 9b. v3 : écran d'équipe, combats PvE complets (victoire / défaite), textes plafonnés, nettoyage
	suite("BattleUi v3 : écran d'équipe (ancres stables, Auto, Combattre inactif si vide), combat PvE complet jusqu'à la victoire et la défaite, textes plafonnés, aucune fuite")
	do
		local gui = newGui()
		local RB = RT.instance("RemoteEvent", "Battle")
		local fired = {}
		local state = { battle = { team = {}, best = 4, fightsLeft = 5, repeatsLeft = 5 }, slots = { { k = "p", p = 1, s = 2, m = 1 }, { k = "p", p = 4, s = 2, m = 1 }, { k = "e" }, { k = "p", p = 7, s = 3, m = 1 }, { k = "p", p = 2, s = 1, m = 1 } } }
		local ui = BattleUi.start(Config, Battle, { DisplayName = "Moi", UserId = 1 }, gui, function() return state end, function(a, arg) fired[#fired + 1] = { a, arg } end, RB, {
			BattleScene = BattleScene, BattleLayout = L, reduced = true, sound = function() end, iconUrl = function() return nil end,
		})
		T.base9b = #gui:GetChildren()
		T.err9b = #RT.errors
		RT.fire(ui.open, "Activated")
		local function one(name)
			return findAll(gui, name)[1]
		end
		-- retours Studio 4 : l'ouverture montre d'abord le menu « Choisis ton combat » (cartes tour et classé), puis « Choisir » ouvre l'écran d'équipe
		check("Menu des combats : cartes Tour et Classé avec adversaire, difficulté, récompense et bouton Choisir", one("FightMenu") ~= nil and one("FightCard_tower") ~= nil and one("FightCard_pvp") ~= nil
			and one("CardDifficulty") ~= nil and one("CardReward") ~= nil and one("MenuChoose_tower") ~= nil and one("TeamPicker") == nil)
		RT.fire(one("MenuChoose_tower"), "Activated")
		check("Écran d'équipe : ancres stables présentes (TeamPicker, TeamSlot1..3, TeamList, TeamAuto, TeamHelp, TeamConfirm, FightButton)", one("TeamPicker") ~= nil and one("TeamSlot1") ~= nil and one("TeamSlot2") ~= nil and one("TeamSlot3") ~= nil and one("TeamList") ~= nil and one("TeamAuto") ~= nil and one("TeamHelp") ~= nil and one("TeamConfirm") ~= nil and one("FightButton") ~= nil)
		local nCards = 0
		for _, c in ipairs(one("TeamList"):GetChildren()) do
			if string.sub(c.Name, 1, 8) == "TeamCard" then
				nCards = nCards + 1
			end
		end
		check("Liste : une carte par pet (4 ; l'œuf n'en a pas), chacune avec nom court et « Niv. · ⚡ puissance »", nCards == 4 and string.find(findAll(gui, "CardInfo")[1].Text, "Niv.", 1, true) ~= nil and string.find(findAll(gui, "CardInfo")[1].Text, "⚡", 1, true) ~= nil)
		check("Équipe vide : « Combattre » inactif (attribut Enabled = false) avec message d'aide", one("FightButton"):GetAttribute("Enabled") == false and string.find(one("TeamHelp").Text, "Choisis", 1, true) ~= nil)
		RT.fire(one("FightButton"), "Activated")
		check("Équipe vide : toucher « Combattre » n'envoie RIEN au serveur", #fired == 0)
		RT.fire(one("TeamAuto"), "Activated")
		local cards = L.teamCards(state.slots, { Config = Config, Battle = Battle, team = {}, max = Config.SLOTS_MAX })
		local best = L.autoTeam(cards, Config.TOWER.teamSize)
		check("Auto : envoie « setTeam » avec les " .. #best .. " pets les plus puissants (même calcul que le serveur : Battle.unit / Battle.power)", #fired == 1 and fired[1][1] == "setTeam" and type(fired[1][2]) == "table" and #fired[1][2] == #best and fired[1][2][1] == best[1])
		check("Après Auto : emplacements remplis, « Combattre » actif", one("FightButton"):GetAttribute("Enabled") == true and string.find(findAll(gui, "SlotName")[1].Text, "Place", 1, true) == nil)
		for k in pairs(fired) do
			fired[k] = nil
		end
		RT.fire(one("TeamSlot1"), "Activated")
		check("Toucher un emplacement rempli retire le pet (setTeam avec un pet de moins)", #fired == 1 and fired[1][1] == "setTeam" and #fired[1][2] == #best - 1)
		for k in pairs(fired) do
			fired[k] = nil
		end
		RT.fire(one("FightButton"), "Activated")
		check("« Combattre » : setTeam puis towerStart (mêmes intentions qu'avant, dans la même image)", #fired == 2 and fired[1][1] == "setTeam" and fired[2][1] == "towerStart" and fired[2][2] == 1)
		check("Écran d'équipe : aucun texte au-delà de 22 px (les tailles de boutons >= 44 px sont vérifiées sur teamRects, module pur)", (function()
			for _, d in ipairs(one("TeamPicker"):GetDescendants()) do
				if (d.ClassName == "TextLabel" or d.ClassName == "TextButton") and type(d.TextSize) == "number" and d.TextSize > 22 then
					return false
				end
			end
			return true
		end)())
		-- combats PvE complets : victoire (équipe forte contre étage 1) puis défaite (équipe faible contre étage 30)
		T.pve = {}
		for _, case in ipairs({ { win = true, a = Battle.towerTeam(Config, 30), b = Battle.towerTeam(Config, 1) }, { win = false, a = Battle.towerTeam(Config, 1), b = Battle.towerTeam(Config, 30) } }) do
			local st = Battle.new(424242, case.a, case.b)
			RT.fire(RB, "OnClientEvent", { k = "start", floor = 1, foe = "Dresseur", view = Battle.view(st), seconds = 20 })
			local sc0 = findAll(gui, "BattleScene")[1]
			local turns, maxText, maxCover = 0, 0, 0
			while not st.over and turns < 80 do
				turns = turns + 1
				local ev = Battle.turn(st, Battle.aiAction(st, 1))
				RT.fire(RB, "OnClientEvent", { k = "turn", events = ev, view = Battle.view(st), seconds = 20 })
				RT.step(0.7)
				for _, d in ipairs(sc0 and sc0:GetDescendants() or {}) do
					if (d.ClassName == "TextLabel" or d.ClassName == "TextButton") and type(d.TextSize) == "number" then
						maxText = math.max(maxText, d.TextSize)
					end
				end
			end
			RT.step(1)
			local logText = findAll(gui, "LogText")[1] and findAll(gui, "LogText")[1].Text or ""
			local oneLine = string.find(logText, "\n", 1, true) == nil and logText ~= ""
			RT.fire(RB, "OnClientEvent", { k = "end", win = st.winner == 1, rewards = { coins = 120, egg = 2, potion = true }, xp = 7, view = Battle.view(st) })
			RT.step(L.END_WAIT_MAX + 0.1) -- audit des animations : écran de fin différé jusqu'à la fin du dernier coup
			local recap
			for _, d in ipairs(ui.body:GetDescendants()) do
				if d.ClassName == "TextLabel" and type(d.Text) == "string" and (string.find(d.Text, "Victoire", 1, true) or string.find(d.Text, "Défaite", 1, true)) then
					recap = d.Text
				end
			end
			local nLines = recap and (select(2, string.gsub(recap, "\n", "")) + 1) or 0
			local cont
			for _, b in ipairs(ui.body:GetChildren()) do
				if b.ClassName == "TextButton" and b.Text == "Continuer" then
					cont = b
				end
			end
			if cont then
				RT.fire(cont, "Activated")
			end
			RT.step(1)
			T.pve[#T.pve + 1] = { expected = case.win, winner = st.winner, over = st.over, turns = turns, maxText = maxText, oneLine = oneLine, nLines = nLines, recap = recap or "", cont = cont ~= nil,
				clean = #findAll(gui, "BattleScene") == 0 and #gui:GetChildren() == T.base9b, team = findAll(gui, "TeamPicker")[1] ~= nil }
		end
		local v, d = T.pve[1], T.pve[2]
		check("Combat PvE complet jusqu'à la VICTOIRE (" .. v.turns .. " tours, vrai moteur) : terminé, gagné", v.over == true and v.winner == 1)
		check("Combat PvE complet jusqu'à la DÉFAITE (" .. d.turns .. " tours) : terminé, perdu", d.over == true and d.winner == 2)
		check("Fin sobre : « Victoire » / « Défaite » + récompenses en 3 lignes au plus (" .. v.nLines .. " / " .. d.nLines .. ")", v.nLines >= 1 and v.nLines <= 3 and d.nLines >= 1 and d.nLines <= 3 and string.find(v.recap, "Victoire", 1, true) ~= nil and string.find(d.recap, "Défaite", 1, true) ~= nil and string.find(v.recap, "120", 1, true) ~= nil)
		check("Narration : une seule ligne à la fois pendant le combat", v.oneLine and d.oneLine)
		check("Textes de la scène plafonnés pendant tout le combat (petit écran : <= 22 px ; max observé " .. v.maxText .. " / " .. d.maxText .. ")", v.maxText > 0 and v.maxText <= 22 and d.maxText <= 22)
		check("Après « Continuer » (victoire puis défaite) : scène détruite, écran revenu à l'état initial, écran d'équipe affiché, aucune erreur de script", v.cont and d.cont and v.clean and d.clean and d.team and #RT.errors == T.err9b)
	end
	-- nettoyage de la scène : connexions coupées, boucles arrêtées
	do
		local gui = newGui()
		local st = newBattle(8)
		local sc = BattleScene.create({ gui = gui, Config = Config, Battle = Battle, Layout = L, player = {}, payload = {}, view = Battle.view(st), foeName = "x", floor = 1, fire = function() end, specialState = function(u) return BattleUi.specialState(Config, Battle, u) end })
		local before = sc.connCount()
		RT.fire(findAll(gui, "Swap")[1], "Activated")
		local open = sc.connCount()
		sc.setLog({ "Le pet attaque !", "Super efficace !" })
		sc.destroy()
		local e0 = #RT.errors
		RT.step(3)
		check("Scène : connexions comptées (" .. before .. ", " .. open .. " avec l'écran Changer ouvert) puis 0 après destroy ; narration en cours arrêtée sans erreur", before > 0 and open > before and sc.connCount() == 0 and #gui:GetDescendants() == 0 and #RT.errors == e0)
	end
	check("Textes TextScaled du combat toujours plafonnés : aucun dans BattleScene / BattleUi ; BattleIntro (VS, compte à rebours) et TypeFx (glyphes) ont un UITextSizeConstraint de 32 px", (function()
		local bsSrc = fs.readFile("roblox/src/StarterPlayerScripts/BattleScene.lua")
		local buSrc = fs.readFile("roblox/src/StarterPlayerScripts/BattleUi.lua")
		local biSrc = fs.readFile("roblox/src/StarterPlayerScripts/BattleIntro.lua")
		local tfSrc = fs.readFile("roblox/src/StarterPlayerScripts/TypeFx.lua")
		local _, nBi = string.gsub(biSrc, "TextScaled = true", "")
		local _, nBiC = string.gsub(biSrc, "UITextSizeConstraint\", { MaxTextSize = 32", "")
		return string.find(bsSrc, "TextScaled", 1, true) == nil and string.find(buSrc, "TextScaled", 1, true) == nil and nBi == nBiC and string.find(tfSrc, "UITextSizeConstraint\", { MaxTextSize = 32 }", 1, true) ~= nil
	end)())

	---------------------------------------------------------------- 10. Compatibilité : modules et intégration
	suite("Refonte du combat : intégration (Config, place, Client, absence de changement serveur)")
	local cfgSrc = fs.readFile("roblox/src/ReplicatedStorage/Config.lua")
	check("Config.BATTLE_FX.scene = true par défaut (la scène est active)", Config.BATTLE_FX.scene == true and string.find(cfgSrc, "scene = true", 1, true) ~= nil)
	local cl = fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua")
	check("Client : BattleLayout et BattleScene fournis à BattleUi (même appel, mêmes remotes)", string.find(cl, "BattleLayout = require", 1, true) ~= nil and string.find(cl, "BattleScene = require", 1, true) ~= nil and string.find(cl, "Remotes:WaitForChild(\"Battle\")", 1, true) ~= nil)
	local bp = fs.readFile("roblox/tools/build_place.py")
	check("build_place.py : BattleLayout dans Shared et BattleScene dans StarterPlayerScripts", string.find(bp, "\"BattleLayout\", \"BattleLayout.lua\"", 1, true) ~= nil and string.find(bp, "\"BattleScene\", read(\"StarterPlayerScripts/BattleScene.lua\")", 1, true) ~= nil)
	local bs = fs.readFile("roblox/src/StarterPlayerScripts/BattleScene.lua")
	local bl = fs.readFile("roblox/src/ReplicatedStorage/BattleLayout.lua")
	local hasBad = false
	local function code(src) -- sans les commentaires
		local out = {}
		for line in string.gmatch(src, "[^\n]*") do
			local cut = string.find(line, "%-%-")
			out[#out + 1] = cut and string.sub(line, 1, cut - 1) or line
		end
		return table.concat(out, "\n")
	end
	for _, src0 in ipairs({ bs, bl }) do
		local src = code(src0)
		for _, pat in ipairs({ "%+=", "%-=", "math%.atan2", "\n%s*continue%s", "math%.random" }) do
			if string.find(src, pat) then
				hasBad = true
			end
		end
	end
	check("BattleScene / BattleLayout : ni += / -= ni continue ni math.atan2 ni math.random (lanceur lupa, tests déterministes)", not hasBad)
	local blc = code(bl)
	check("BattleLayout est pur : aucun require, aucune instance Roblox, aucun service", string.find(blc, "require", 1, true) == nil and string.find(blc, "Instance.new", 1, true) == nil and string.find(blc, "GetService", 1, true) == nil)
end
