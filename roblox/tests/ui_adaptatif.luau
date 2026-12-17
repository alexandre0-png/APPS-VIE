--!nocheck
-- UI adaptative (jeu 3) : facteur d'échelle central par appareil, disposition tactile (coins du joystick et du saut libres), sobriété au départ (rail
-- dévoilé par étapes), pastilles plafonnées, emplacement unique des messages, carte d'éclosion dans l'écran. Audit CHIFFRÉ avant / après sur 7 viewports
-- (+ console) avec les marges de la zone sûre (barre Roblox 58 px, encoche et barre d'accueil de l'iPhone en paysage).
-- Mesuré hors de Roblox (logique pure de Layout / UiStyle / BattleLayout). Le rendu réel (polices, AbsoluteSize exacts, encoches réelles) reste à vérifier dans Studio.
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs }. Style : pas de `+=`, pas de `continue`.
return function(env)
	local check, suite, luau, fs = env.check, env.suite, env.luau, env.fs
	local U = luau.load(fs.readFile("roblox/src/ReplicatedStorage/UiStyle.lua"), { debugName = "UiStyle" })()
	local Layout = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Layout.lua"), { debugName = "Layout" })()
	local BL = luau.load(fs.readFile("roblox/src/ReplicatedStorage/BattleLayout.lua"), { debugName = "BattleLayout" })()
	local T = {}
	local function has(s, w)
		return string.find(s, w, 1, true) ~= nil
	end
	local function area(r)
		return r.w * r.h
	end
	local function pct(x)
		return string.format("%.1f %%", 100 * x)
	end
	-- { nom, largeur, hauteur, classe, encoche gauche, droite, haut (barre Roblox), bas (barre d'accueil) } en px réels
	T.VP = {
		{ "téléphone portrait 360x640", 360, 640, "phone", 0, 0, 58, 0 },
		{ "téléphone paysage 640x360", 640, 360, "phone", 0, 0, 58, 0 },
		{ "téléphone paysage 667x375", 667, 375, "phone", 0, 0, 58, 0 },
		{ "téléphone paysage à encoche 844x390", 844, 390, "phone", 47, 47, 58, 21 },
		{ "tablette 1024x768", 1024, 768, "tablet", 0, 0, 58, 0 },
		{ "PC 1366x768", 1366, 768, "desktop", 0, 0, 58, 0 },
		{ "PC 1920x1080", 1920, 1080, "desktop", 0, 0, 58, 0 },
		{ "console 1920x1080 (télé)", 1920, 1080, "console", 0, 0, 58, 0 },
	}
	local function gui(v)
		return v[2] - v[5] - v[6], v[3] - v[7] - v[8], v[7] + v[8]
	end
	local function railCount(stage)
		local n = 0
		for _, r in ipairs(U.RAIL) do
			if U.revealVisible(r.key, stage) then
				n = n + 1
			end
		end
		return n
	end

	suite("UI adaptative : classe d'appareil et facteur d'échelle central (UiStyle)")
	check("classes : téléphone (tactile, < 500 px), tablette, console (manette seule), bureau (clavier)", U.deviceClass(true, false, false, 844, 390) == "phone" and U.deviceClass(true, false, false, 1024, 768) == "tablet"
		and U.deviceClass(false, false, true, 1920, 1080) == "console" and U.deviceClass(false, true, true, 1920, 1080) == "desktop" and U.deviceClass(true, true, false, 1366, 768) == "desktop" and U.deviceClass(nil, nil, nil, 0 / 0, nil) == "desktop")
	check("échelle bornée par classe : téléphone <= 0,9, tablette <= 1,0, bureau <= 1,25, console 1,0-1,3 ; plancher 0,85 partout (rail >= 44 px)", U.uiScale(1920, 1080, "phone") == 0.9 and U.uiScale(2048, 1536, "tablet") == 1
		and U.uiScale(1920, 1022, "desktop") == 1.25 and U.uiScale(1920, 1022, "console") == 1.3 and U.uiScale(750, 311, "phone") == 0.85 and U.uiScale(0, 0, "console") == 1 and Layout.NAV_BUTTON * 0.85 >= 44)
	T.p = U.deviceProfile("phone", 750, 311)
	T.d = U.deviceProfile("nimporte", 1366, 710)
	check("profil : téléphone tactile avec coins réservés 150 x 150 px, écart de 10 px ; classe inconnue -> bureau sans coin réservé", T.p.touch == true and T.p.joy[1] == 150 and T.p.jump[2] == 150 and T.p.gap == 10 and T.d.class == "desktop" and T.d.touch == false and T.d.joy == nil)
	check("plus gros texte du HUD (24 px) : <= 22 px réels sur téléphone, <= 32 px au bureau et sur console", U.HUD_TEXT * U.SCALE.phone.max <= 22 and U.HUD_TEXT * U.SCALE.desktop.max <= 32 and U.HUD_TEXT * U.SCALE.console.max <= 32)

	suite("UI adaptative : sobriété au départ (rail dévoilé par étapes)")
	check("état pas encore reçu : sobre (étape 1)", U.revealStage(nil) == 1 and U.revealStage({ known = false }) == 1)
	check("premier lancement (étape 1 du tutoriel, 0 éclosion) : seul « Plus » sur le rail", U.revealStage({ onb = 1, hatched = 0, played = 30 }) == 1 and railCount(1) == 1 and U.revealVisible("more", 1) and not U.revealVisible("shop", 1))
	check("après la première éclosion : Boutique, Pets, Missions (4 boutons) ; plus aucun compteur de vitesse à dévoiler (retour Studio du 2026-12-16)", U.revealStage({ onb = 3, hatched = 1, played = 90 }) == 2 and U.revealStage({ onb = 4, hatched = 0 }) == 2 and railCount(2) == 4 and not U.revealVisible("speed", 2) and not U.revealVisible("speed", 3))
	check("étape « combat » du tutoriel : Combat et Robux arrivent (6 boutons, règle des 6 au plus respectée)", U.revealStage({ onb = 5, hatched = 1 }) == 3 and railCount(3) == 6 and railCount(3) <= U.RAIL_MAX)
	check("tutoriel fini / passé / profil existant (onb absent) : tout visible tout de suite", U.revealStage({ onb = nil, hatched = 0 }) == 3)
	check("jamais coincé : 10 min de session ou joueur qui rejoue le tutoriel avec 5 éclosions -> tout visible", U.revealStage({ onb = 1, hatched = 0, played = 600 }) == 3 and U.revealStage({ onb = 1, hatched = 5, played = 1 }) == 3)
	check("valeurs douteuses (NaN) : sans erreur", U.revealStage({ onb = 2, hatched = 0 / 0, played = 0 / 0 }) == 1)
	T.nw = U.revealNew(1, 2)
	check("UNE notification par dévoilement : « Boutique, Pets, Missions » (ordre du rail) ; rien quand on recule ou au premier état", #T.nw == 3 and T.nw[1] == "Boutique" and T.nw[2] == "Pets" and T.nw[3] == "Missions" and #U.revealNew(3, 1) == 0 and #U.revealNew(nil, 3) == 0)
	T.cli = fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua")
	check("Client : dévoilement branché (boutons, rail recalculé, notification par la file unique), plus de compteur de vitesse", has(T.cli, "L10.UiStyle.revealStage({ known = st ~= nil") and has(T.cli, "b.Visible = show") and not has(T.cli, "speedFrame") and has(T.cli, 'toast("Nouveau dans le menu : "'))
	T.onb = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Onboarding.lua"), { debugName = "Onboarding" })()
	check("tutoriel : l'étape « combat » ne dit plus « à droite » (le rail est en bas sur téléphone en paysage), consigne <= 52 caractères", not has(T.onb.STEPS[5].text, "droite") and U.len(T.onb.STEPS[5].text) <= T.onb.TEXT_MAX and U.REVEAL.combatStep == 5 and T.onb.STEPS[5].id == "arena")

	suite("UI adaptative : pastilles (2 au plus, jamais sur un bouton caché)")
	T.ds = U.dotsShown({ quests = true, more = true, dex = true }, { quests = true, more = true, dex = true })
	check("3 pastilles demandées : 2 affichées (Missions, Plus), la 3e attend", T.ds.quests and T.ds.more and not T.ds.dex)
	T.ds = U.dotsShown({ quests = true, dex = true }, { quests = false, dex = true, more = true })
	check("bouton pas encore dévoilé : pas de pastille dessus", not T.ds.quests and T.ds.dex)
	check("Client : plafond appliqué à chaque tour de la boucle des pastilles", has(T.cli, "local shown = L10.UiStyle.dotsShown(want, vis)") and has(T.cli, "L15.applyReveal() -- UI adaptative"))

	suite("UI adaptative : carte d'éclosion 2D toujours dans l'écran")
	T.pk, T.py = U.popFit(750, 311)
	check("téléphone en paysage (750 x 311) : carte réduite (nom <= 22 px), entièrement visible (" .. string.format("%.2f", T.pk) .. ")", T.pk <= 0.78 and 28 * T.pk <= 22 and T.py - 120 * T.pk >= 0 and T.py + 120 * T.pk <= 311)
	T.pk, T.py = U.popFit(1920, 1022)
	check("PC 1080p : taille d'origine, centrée à 30 % de la hauteur", T.pk == 1 and math.abs(T.py - 0.3 * 1022) < 1e-6)
	check("Client : la carte d'éclosion utilise popFit (plus de dépassement en haut)", has(T.cli, "local k, cy = L10.UiStyle.popFit(a.X, a.Y)") and has(T.cli, "{ Scale = L15.popK or 1 }"))

	suite("UI adaptative : 8 écrans (zone sûre comprise), étapes 1 et 3 : dans l'écran, aucun chevauchement, coins tactiles libres, cibles >= 44 px")
	-- groupes qui partagent volontairement une place (jamais affichés ensemble) : conseil / offre / carte d'absence ; msg = notifications
	local shared = { hint = "h", offer = "h", away = "h" }
	T.report = {}
	T.fail = {}
	for _, v in ipairs(T.VP) do
		local name = v[1]
		local gw, gh, cut = gui(v)
		local prof = U.deviceProfile(v[4], gw, gh)
		for _, stage in ipairs({ 1, 3 }) do
			local n = railCount(stage)
			local r, s, dw, dh, ex = Layout.rects(gw, gh, n, Layout.topPad(cut), prof)
			local items = {}
			for k, rc in pairs(r) do
				items[k] = rc
			end
			items.skip, items.tools, items.away = ex.skip, ex.tools, ex.away
			local names = {}
			for k in pairs(items) do
				names[#names + 1] = k
			end
			table.sort(names)
			local res = Layout.reserved(gw, gh, s, prof)
			local center = Layout.centerFor(gw, gh, s, ex.profile)
			local tag = name .. " / étape " .. stage .. " (" .. ex.profile .. ")"
			for i, k in ipairs(names) do
				local a = items[k]
				if a.x < -1e-6 or a.y < -1e-6 or a.x + a.w > dw + 1e-6 or a.y + a.h > dh + 1e-6 or a.w <= 0 or a.h <= 0 then
					T.fail[#T.fail + 1] = tag .. " : " .. k .. " hors de l'écran"
				end
				for j = i + 1, #names do
					local b = items[names[j]]
					local same = shared[k] ~= nil and shared[k] == shared[names[j]]
					if not same and Layout.overlap(a, b) then
						T.fail[#T.fail + 1] = tag .. " : " .. k .. " / " .. names[j]
					end
				end
				for rk, rr in pairs(res) do
					if Layout.overlap(a, rr) then
						T.fail[#T.fail + 1] = tag .. " : " .. k .. " dans le coin " .. rk
					end
				end
				if center and Layout.overlap(a, center) then
					T.fail[#T.fail + 1] = tag .. " : " .. k .. " sur le personnage (zone centrale)"
				end
			end
			-- cibles : rail partout ; Passer et porte sur tactile ; écart entre deux boutons du rail >= 8 px réels sur tactile
			if Layout.NAV_BUTTON * s < 44 - 1e-6 then
				T.fail[#T.fail + 1] = tag .. " : bouton du rail < 44 px"
			end
			if prof.touch and (ex.skip.h * s < 44 - 1e-6 or ex.target * s < 44 - 1e-6 or (r.nav.gap or 0) * s < 8 - 1e-6) then
				T.fail[#T.fail + 1] = tag .. " : cible tactile < 44 px ou écart < 8 px"
			end
			if U.HUD_TEXT * s > ((v[4] == "phone") and 22 or 32) + 1e-6 then
				T.fail[#T.fail + 1] = tag .. " : texte du HUD trop grand (" .. U.HUD_TEXT * s .. " px)"
			end
			-- plafond de hauteur sur téléphone en paysage : rail et bande du haut <= 25 % de la hauteur chacun
			if v[4] == "phone" and v[2] > v[3] then
				local band = math.max(r.objective.y + r.objective.h, ex.skip.y + ex.skip.h, r.pillCoins.y + r.pillCoins.h) - r.pillCoins.y
				if r.nav.h * s / gh > 0.25 + 1e-9 or band * s / gh > 0.25 + 1e-9 then
					T.fail[#T.fail + 1] = tag .. " : rail ou bande du haut > 25 % de la hauteur"
				end
			end
			-- surface persistante : pièces, objectif + Passer (tutoriel), rail, porte (hors protection débutant, étape 3) ; plus de compteur de vitesse
			local A = area(r.pillCoins) + area(r.objective) + area(r.nav)
			if stage == 1 then
				A = A + area(ex.skip)
			else
				A = A + area(ex.tools)
			end
			T.report[#T.report + 1] = { name = name, stage = stage, surf = A / (dw * dh), rail = r.nav.h * s / gh, railW = r.nav.w * s / gw, profile = ex.profile, s = s }
		end
	end
	check("aucun défaut sur les 8 écrans x 2 étapes" .. (#T.fail == 0 and "" or " : " .. table.concat(T.fail, " ; ", 1, math.min(#T.fail, 6))), #T.fail == 0)
	T.prof = {}
	for _, row in ipairs(T.report) do
		T.prof[row.name] = row.profile
	end
	check("téléphones en paysage : rangée du haut + rail en barre centrée en bas ; tablette et portrait : colonnes ; PC et console : disposition historique", T.prof["téléphone paysage 667x375"] == "touchShort" and T.prof["téléphone paysage à encoche 844x390"] == "touchShort" and T.prof["téléphone paysage 640x360"] == "touchShort"
		and T.prof["tablette 1024x768"] == "touchTall" and T.prof["téléphone portrait 360x640"] == "touchTall" and T.prof["PC 1920x1080"] == "desk" and T.prof["console 1920x1080 (télé)"] == "desk")
	T.sr = Layout.rects(750, 311, 6, 0, U.deviceProfile("phone", 750, 311))
	check("téléphone 844x390 : barre du rail horizontale (1 rangée de 6), centrée entre joystick et saut", T.sr.nav.dir == "h" and T.sr.nav.rows == 1 and T.sr.nav.cols == 6)
	check("sans profil : disposition historique inchangée (anciens appels Layout.rects(vw, vh, n, topPad))", (function()
		local a = Layout.rects(1366, 710, 6, 0)
		local b = Layout.rects(1366, 710, 6, 0, U.deviceProfile("desktop", 1366, 710))
		return a.nav.x == b.nav.x and a.nav.y == b.nav.y and a.objective.y == b.objective.y and a.toasts.x == b.toasts.x
	end)())

	suite("UI adaptative : messages passagers (un seul à la fois, une seule place)")
	T.amb = fs.readFile("roblox/src/StarterPlayerScripts/Ambience.client.lua")
	check("Client publie l'emplacement des messages (UiMsgSlot) ; Ambience y place le bandeau de zone (même repère CoreUISafeInsets)", has(T.cli, 'player:SetAttribute("UiMsgSlot", Rect.new(') and has(T.amb, 'player:GetAttribute("UiMsgSlot")') and has(T.amb, "bannerGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets"))
	check("exclusion mutuelle : les notifications attendent le bandeau (ZoneBannerUntil), le bandeau attend la notification (ToastBusyUntil)", has(T.cli, 'player:GetAttribute("ZoneBannerUntil")') and has(T.cli, 'player:SetAttribute("ToastBusyUntil", toastQ.busyUntil)') and has(T.amb, 'player:GetAttribute("ToastBusyUntil")') and has(T.amb, 'player:SetAttribute("ZoneBannerUntil"'))
	check("plus de ligne « Inactif » au centre de l'écran : état affiché dans la pastille des pièces", has(T.cli, 'coinsSmall.Text = "En pause : bouge !"') and has(T.cli, "idleLabel.Visible = false"))
	check("carte « gains d'absence » placée par Layout (plus de position fixe au centre) ; l'offre attend qu'elle soit fermée", has(T.cli, "L15.awayCard.Position = UDim2.fromOffset(ex.away.x, ex.away.y)") and has(T.cli, "if L15.awayCard and L15.awayCard.Visible then"))
	check("Client : profil d'appareil recalculé à chaque changement de taille (rotation), rail en grille (UIGridLayout)", has(T.cli, "L15.device = L10.UiStyle.deviceProfile(cls, w, h") and has(T.cli, "Layout.rects(w, h, math.max(1, navShown), Layout.topPad(cut), L15.device)") and has(T.cli, 'L15.navGrid = make("UIGridLayout"'))
	T.hub = fs.readFile("roblox/src/Hub/StarterPlayerScripts/HubClient.client.lua")
	check("Hub : même facteur d'échelle central (UiStyle.uiScale) ; liste des parties jamais plus haute que l'écran", has(T.hub, "UiStyle.uiScale(w, h, UiStyle.deviceClass(") and has(T.hub, "local ph = math.max(120, math.min(260, dh - top - 52 - e - 52))"))

	---------------------------------------------------------------- UI adaptative 2 : libellés du rail, commandes tactiles réelles, écrans plein écran
	local function railButtons(nav, n)
		local out = {}
		local B, g = Layout.NAV_BUTTON, nav.gap or Layout.NAV_GAP
		for i = 1, n do
			if nav.dir == "h" then
				out[i] = { x = nav.x + (i - 1) * (B + g), y = nav.y, w = B, h = B }
			else
				local rows = nav.rows or n
				local col, row = math.floor((i - 1) / rows), (i - 1) % rows
				out[i] = { x = nav.x + col * (B + g), y = nav.y + row * (B + g), w = B, h = B }
			end
		end
		return out
	end
	local function inside(a, W, Hh, x0, y0)
		x0, y0 = x0 or 0, y0 or 0
		return a.w > 0 and a.h > 0 and a.x >= x0 - 1e-6 and a.y >= y0 - 1e-6 and a.x + a.w <= W + 1e-6 and a.y + a.h <= Hh + 1e-6
	end
	local function pairsOverlap(list)
		local bad = {}
		for i = 1, #list do
			for j = i + 1, #list do
				if Layout.overlap(list[i][2], list[j][2]) then
					bad[#bad + 1] = list[i][1] .. "/" .. list[j][1]
				end
			end
		end
		return bad
	end

	suite("UI adaptative 2 : libellés du rail lisibles (icône seule + étiquette, ou mot >= 12 px)")
	T.m1, T.n1 = U.railLabelMode("phone", 0.9)
	T.m2, T.n2 = U.railLabelMode("desktop", 1.25)
	T.m3 = U.railLabelMode("tablet", 1.0)
	T.m4 = U.railLabelMode("desktop", 0.85)
	T.m5, T.n5 = U.railLabelMode("console", 1.3)
	check("téléphone et tablette : icône seule ; petit bureau (0,85) : icône seule ; bureau 1,25 et console 1,3 : mot >= 12 px réels qui tient dans la case",
		T.m1 == "icon" and T.m3 == "icon" and T.m4 == "icon" and T.m2 == "word" and T.n2 * 1.25 >= 12 and T.m5 == "word" and T.n5 * 1.3 >= 12 and U.textWidth("Boutique", T.n2) <= U.RAIL_LABEL.cellW)
	check("avant : mot de 11 px de conception réduit jusqu'à 8 px -> 9,4 px réels au mieux sur téléphone (x 0,85), sous le plancher de 12 px", 11 * 0.85 < 12 and U.TEXT_MIN == 12)
	check("échelle invalide (NaN, 0) : sans erreur, mode icône sur téléphone", U.railLabelMode("phone", 0 / 0) == "icon" and U.railLabelMode("phone", 0) == "icon")
	T.rf = {}
	T.rrep = {}
	for _, v in ipairs(T.VP) do
		local gw, gh, cut = gui(v)
		local prof = U.deviceProfile(v[4], gw, gh)
		local n = railCount(3)
		local r, sc, dw, dh = Layout.rects(gw, gh, n, Layout.topPad(cut), prof)
		local mode, need = U.railLabelMode(prof.class, sc)
		local res = Layout.reserved(gw, gh, sc, prof)
		local btns = railButtons(r.nav, n)
		local maxPx = (v[4] == "phone") and 22 or 32
		local i = 0
		for _, rr in ipairs(U.RAIL) do
			if U.revealVisible(rr.key, 3) then
				i = i + 1
				local tip = U.railTip(rr.word, r.nav.dir, sc, i, n)
				local tr = U.tipRect(btns[i], tip)
				if not inside(tr, dw, dh) then
					T.rf[#T.rf + 1] = v[1] .. " : étiquette « " .. rr.word .. " » hors de l'écran"
				end
				for rk, z in pairs(res) do
					if Layout.overlap(tr, z) then
						T.rf[#T.rf + 1] = v[1] .. " : étiquette « " .. rr.word .. " » dans le coin " .. rk
					end
				end
				if tip.text * sc < 14 - 1e-6 or tip.text * sc > maxPx + 1e-6 then
					T.rf[#T.rf + 1] = v[1] .. " : étiquette de " .. tip.text * sc .. " px"
				end
				if U.textWidth(rr.word, tip.text) > tip.w then
					T.rf[#T.rf + 1] = v[1] .. " : mot plus large que son étiquette"
				end
			end
		end
		if mode == "word" and need * sc < 12 - 1e-6 then
			T.rf[#T.rf + 1] = v[1] .. " : mot sous 12 px"
		end
		T.rrep[v[1]] = { mode = mode, px = mode == "word" and need * sc or nil, before = 11 * sc }
	end
	check("8 écrans : étiquettes dans l'écran, hors des coins du joystick et du saut, texte 14 px réels (<= 22 sur téléphone), mot affiché >= 12 px" .. (#T.rf == 0 and "" or " : " .. table.concat(T.rf, " ; ", 1, math.min(#T.rf, 5))), #T.rf == 0)
	check("modes par écran : icône seule sur les 4 téléphones et la tablette, mot sur PC 1366, PC 1920 et console", T.rrep["téléphone paysage 640x360"].mode == "icon" and T.rrep["téléphone paysage à encoche 844x390"].mode == "icon" and T.rrep["téléphone portrait 360x640"].mode == "icon"
		and T.rrep["tablette 1024x768"].mode == "icon" and T.rrep["PC 1366x768"].mode == "word" and T.rrep["PC 1920x1080"].mode == "word" and T.rrep["console 1920x1080 (télé)"].mode == "word")
	check("Client : mode recalculé à chaque mise en page, étiquette au toucher long / survol / manette / dévoilement, un toucher long n'ouvre pas le menu", has(T.cli, "L15.rail.mode, L15.rail.need = L10.UiStyle.railLabelMode(cls, scale)")
		and has(T.cli, "L15.hookRailTip(b, n[1])") and has(T.cli, 'L15.hookRailTip(btn, "combat")') and has(T.cli, "if L15.rail and L15.rail.longPressed == n[1] then") and has(T.cli, "L15.showRailTip(n[1], T.reveal)")
		and has(T.cli, "btn.SelectionGained:Connect(function()") and has(T.cli, "ni.ChildAdded:Connect(function() -- UI adaptative 2"))

	suite("UI adaptative 2 : coins du joystick et du saut d'après la position RÉELLE des commandes tactiles (repli sur l'estimation)")
	-- PlayerModule de Roblox, petit écran : joystick classique 90 px en (35, H - 110), saut 70 px en (W - 95, H - 90)
	T.mc = { fw = 640, fh = 360, stick = { x = 35, y = 250, w = 90, h = 90 }, jump = { x = 545, y = 270, w = 70, h = 70 } }
	T.tr = U.touchReserve("phone", T.mc)
	check("joystick classique et saut mesurés : coins de 137 x 122 et 107 x 102 px (bord + 12 px de marge), source « measured »", T.tr.joy[1] == 137 and T.tr.joy[2] == 122 and T.tr.jump[1] == 107 and T.tr.jump[2] == 102 and T.tr.source.joy == "measured" and T.tr.source.jump == "measured")
	T.tr = U.touchReserve("phone", { fw = 640, fh = 360, dynamic = true, stick = T.mc.stick, jump = T.mc.jump })
	check("joystick DYNAMIQUE (il se pose où l'on touche) : coin estimé 150 x 150 gardé ; saut mesuré", T.tr.joy[1] == 150 and T.tr.joy[2] == 150 and T.tr.source.joy == "estimate" and T.tr.source.jump == "measured")
	T.bad = {
		{ fw = 640, fh = 360, stick = { x = 0 / 0, y = 250, w = 90, h = 90 }, jump = { x = 545, y = 270, w = -5, h = 70 } },
		{ fw = 640, fh = 360, stick = { x = 600, y = 250, w = 90, h = 90 }, jump = { x = 100, y = 10, w = 500, h = 340 } },
		{ fw = 0 / 0, fh = 360, stick = T.mc.stick, jump = T.mc.jump },
		"n'importe quoi",
	}
	T.okBad = true
	for _, m in ipairs(T.bad) do
		local r = U.touchReserve("phone", m)
		if r.joy[1] ~= 150 or r.jump[1] ~= 150 or r.source.joy ~= "estimate" or r.source.jump ~= "estimate" then
			T.okBad = false
		end
	end
	check("mesure invalide (NaN, taille négative, hors du cadre, trop grande, cadre inconnu) : repli sûr sur l'estimation ; aucun coin pour le bureau", T.okBad and U.touchReserve("desktop", T.mc) == nil and U.touchReserve("phone", nil).joy[1] == 150)
	T.tf = {}
	for _, v in ipairs(T.VP) do
		if v[4] == "phone" or v[4] == "tablet" then
			local gw, gh, cut = gui(v)
			local small = math.min(v[2], v[3]) < 500
			local js, jb = small and 90 or 120, small and 70 or 120
			local m = { fw = v[2], fh = v[3], stick = { x = js / 2 - 10, y = v[3] - js - 20, w = js, h = js }, jump = small and { x = v[2] - 95, y = v[3] - 90, w = jb, h = jb } or { x = v[2] - 170, y = v[3] - 210, w = jb, h = jb } }
			local prof = U.deviceProfile(v[4], gw, gh, m)
			for _, stage in ipairs({ 1, 3 }) do
				local n = railCount(stage)
				local r, sc, dw, dh, ex = Layout.rects(gw, gh, n, Layout.topPad(cut), prof)
				local res = Layout.reserved(gw, gh, sc, prof)
				local list = {}
				for k, rc in pairs(r) do
					if k ~= "offer" and k ~= "hint" then
						list[#list + 1] = { k, rc }
					end
				end
				list[#list + 1] = { "skip", ex.skip }
				list[#list + 1] = { "tools", ex.tools }
				list[#list + 1] = { "hint", r.hint }
				table.sort(list, function(a, b)
					return a[1] < b[1]
				end)
				for _, it in ipairs(list) do
					if not inside(it[2], dw, dh) then
						T.tf[#T.tf + 1] = v[1] .. " : " .. it[1] .. " hors de l'écran"
					end
					for rk, z in pairs(res) do
						if Layout.overlap(it[2], z) then
							T.tf[#T.tf + 1] = v[1] .. " / étape " .. stage .. " : " .. it[1] .. " dans le coin " .. rk
						end
					end
				end
				local bad = pairsOverlap(list)
				for _, b in ipairs(bad) do
					T.tf[#T.tf + 1] = v[1] .. " / étape " .. stage .. " : " .. b
				end
			end
		end
	end
	check("disposition tactile avec les coins MESURÉS (4 téléphones, tablette ; étapes 1 et 3) : dans l'écran, aucun chevauchement, coins libres" .. (#T.tf == 0 and "" or " : " .. table.concat(T.tf, " ; ", 1, math.min(#T.tf, 5))), #T.tf == 0)
	check("Client : TouchGui lu sans attente (TouchControlFrame, ThumbstickFrame, DynamicThumbstickFrame, JumpButton), mise en page refaite quand il change", has(T.cli, 'tg:FindFirstChild("TouchControlFrame")') and has(T.cli, 'fr:FindFirstChild("JumpButton")') and has(T.cli, 'fr:FindFirstChild("DynamicThumbstickFrame")')
		and has(T.cli, 'L10.UiStyle.deviceProfile(cls, w, h, (cls == "phone" or cls == "tablet") and L15.touchMeasure() or nil)') and has(T.cli, "fr.ChildAdded:Connect(function(c)"))

	suite("UI adaptative 2 : écrans plein écran sur 8 écrans (menu / boutique / passe / packs / couveuse, équipe de l'arène, échanges, éclosion 3D, combat)")
	-- onglets du menu (libellés après le filtre de glyphes : emojis retirés) ; Boutique d'après ShopView
	T.SV = luau.load(fs.readFile("roblox/src/ReplicatedStorage/ShopView.lua"), { debugName = "ShopView" })()
	T.tabSets = { { "Œufs", "Pets", "Boosts", "Titres", "Index", "Succès" }, { "Histoire", "Énigme", "Quotidiennes" }, { "Bonus", "Calendrier", "Agenda", "Activités" }, {} }
	for _, t in ipairs(T.SV.TABS) do
		T.tabSets[4][#T.tabSets[4] + 1] = t[2]
	end
	T.sf = {}
	T.srep = {}
	T.BLm = BL
	for _, v in ipairs(T.VP) do
		local gw, gh = gui(v)
		local cls = v[4]
		local landPhone = cls == "phone" and v[2] > v[3]
		local tag = v[1]
		-- menu (cadre commun : boutique, passe, packs, couveuse, bonus) : Size = fraction de la zone, UISizeConstraint 560 x 470
		local f = U.screenFrac("panel", gw, gh, cls)
		local pw, ph = math.min(560, gw * f[1]), math.min(470, gh * f[2])
		if landPhone and (pw > 0.7 * gw + 1e-6 or ph > 0.8 * gh + 1e-6) then
			T.sf[#T.sf + 1] = tag .. " : menu > 70 % x 80 %"
		end
		local hd = U.panelHeader(cls, true)
		local close = { x = pw - 10 - 44, y = 4, w = 44, h = 44 }
		local tabs = { x = hd.tabs.x, y = hd.tabs.y, w = pw + hd.tabs.wOff, h = hd.tabs.h }
		local scrollR = { x = 10, y = hd.scrollY, w = pw - 20, h = ph - hd.scrollY - 10 }
		local hl = { { "onglets", tabs }, { "croix", close }, { "liste", scrollR } }
		if hd.title then
			hl[#hl + 1] = { "titre", { x = 16, y = 8, w = pw - 70, h = 34 } }
		end
		for _, b in ipairs(pairsOverlap(hl)) do
			T.sf[#T.sf + 1] = tag .. " : menu " .. b
		end
		if scrollR.h < 0.5 * ph - 1e-6 then
			T.sf[#T.sf + 1] = tag .. " : liste du menu < 50 % de la fenêtre"
		end
		if v[2] > v[3] then -- paysage (le jeu force le paysage sur téléphone) : chaque onglet tient en 12 px
			for _, set in ipairs(T.tabSets) do
				local tw = tabs.w / #set - 6
				for _, lab in ipairs(set) do
					if U.textWidth(lab, 12) + 8 > tw + 1e-6 then
						T.sf[#T.sf + 1] = tag .. " : onglet « " .. lab .. " » sous 12 px"
					end
				end
			end
		end
		-- équipe de l'arène
		local F = U.teamFit(gw, gh, cls)
		if F.w > gw or F.h > gh or (landPhone and (F.w > 0.7 * gw + 1e-6 or F.h > 0.8 * gh + 1e-6)) then
			T.sf[#T.sf + 1] = tag .. " : équipe trop grande"
		end
		for _, b in ipairs(pairsOverlap({ { "titre", F.title }, { "info", F.info }, { "corps", F.body } })) do
			T.sf[#T.sf + 1] = tag .. " : équipe " .. b
		end
		if not inside(F.body, F.w, F.h) then
			T.sf[#T.sf + 1] = tag .. " : corps de l'équipe hors de la fenêtre"
		end
		local W = F.body.w - ((F.canvasH > F.body.h) and 6 or 0)
		local R = BL.teamRects(W, F.canvasH)
		local tl = { { "auto", R.auto }, { "liste", R.list }, { "aide", R.help }, { "défense", R.defense }, { "classé", R.ranked }, { "‹", R.prev }, { "étage", R.floor }, { "›", R.next }, { "combattre", R.fight } }
		for i = 1, 3 do
			tl[#tl + 1] = { "place" .. i, R.slots[i] }
		end
		for _, it in ipairs(tl) do
			if not inside(it[2], W, F.canvasH) then
				T.sf[#T.sf + 1] = tag .. " : équipe, " .. it[1] .. " hors du contenu"
			end
		end
		for _, b in ipairs(pairsOverlap(tl)) do
			T.sf[#T.sf + 1] = tag .. " : équipe " .. b
		end
		for _, k in ipairs({ "prev", "next", "fight", "defense", "ranked" }) do
			if R[k].h < 44 then
				T.sf[#T.sf + 1] = tag .. " : bouton d'équipe < 44 px"
			end
		end
		-- échanges
		local tw, th = U.screenFit("trade", gw, gh, cls)
		local TR = U.tradeRects(tw, th)
		if landPhone and (tw > 0.7 * gw + 1e-6 or th > 0.8 * gh + 1e-6) then
			T.sf[#T.sf + 1] = tag .. " : échange > 70 % x 80 %"
		end
		local wl = { { "titre", TR.title }, { "corps", TR.body }, { "pièces", TR.coins }, { "confirmer", TR.confirm }, { "annuler", TR.cancel } }
		for _, it in ipairs(wl) do
			if not inside(it[2], tw, th) then
				T.sf[#T.sf + 1] = tag .. " : échange, " .. it[1] .. " hors de la fenêtre"
			end
		end
		for _, b in ipairs(pairsOverlap(wl)) do
			T.sf[#T.sf + 1] = tag .. " : échange " .. b
		end
		local cl = { { "ton offre", TR.cols[1] }, { "son offre", TR.cols[2] }, { "consigne", TR.hint }, { "inventaire", TR.inv } }
		for _, it in ipairs(cl) do
			if not inside(it[2], tw, TR.canvasH) then
				T.sf[#T.sf + 1] = tag .. " : échange, " .. it[1] .. " hors du contenu"
			end
		end
		for _, b in ipairs(pairsOverlap(cl)) do
			T.sf[#T.sf + 1] = tag .. " : échange " .. b
		end
		if TR.inv.h < U.TRADE.cell[2] or TR.confirm.h < 44 or TR.coins.h < 44 then
			T.sf[#T.sf + 1] = tag .. " : inventaire d'échange < 1 rangée ou bouton < 44 px"
		end
		local kw, kh = U.screenFit("picker", gw, gh, cls)
		if landPhone and (kw > 0.7 * gw + 1e-6 or kh > 0.8 * gh + 1e-6) then
			T.sf[#T.sf + 1] = tag .. " : liste des joueurs > 70 % x 80 %"
		end
		-- éclosion 3D (plein écran, IgnoreGuiInset) : zone = écran entier
		local Hf = U.hatchFit(v[2], v[3], cls)
		local sa = Hf.safe
		for _, it in ipairs({ { "carte", Hf.card }, { "passer", Hf.skip }, { "astuce", Hf.hint } }) do
			if not inside(it[2], v[2] - sa.r, v[3] - sa.b, sa.l, 0) then
				T.sf[#T.sf + 1] = tag .. " : éclosion, " .. it[1] .. " hors de la zone sûre"
			end
		end
		if Hf.skip.y < U.HATCH.top or Layout.overlap(Hf.skip, Hf.card) or Layout.overlap(Hf.skip, Hf.hint) then
			T.sf[#T.sf + 1] = tag .. " : éclosion, « Passer » sous la barre Roblox ou sur la carte"
		end
		local rl = {}
		for _, k in ipairs({ "rarity", "name", "sub", "extra", "next", "all" }) do
			rl[#rl + 1] = { k, Hf.rows[k] }
			if not inside(Hf.rows[k], Hf.card.w, Hf.card.h) then
				T.sf[#T.sf + 1] = tag .. " : éclosion, " .. k .. " hors de la carte"
			end
		end
		for _, b in ipairs(pairsOverlap(rl)) do
			T.sf[#T.sf + 1] = tag .. " : éclosion " .. b
		end
		local tmax = (cls == "phone") and 22 or 32
		for k, px in pairs(Hf.text) do
			if px > tmax or px < 12 then
				T.sf[#T.sf + 1] = tag .. " : éclosion, texte " .. k .. " = " .. px .. " px"
			end
		end
		if Hf.rows.next.h < 44 or Hf.rows.all.h < 44 or Hf.skip.h < 44 then
			T.sf[#T.sf + 1] = tag .. " : éclosion, bouton < 44 px"
		end
		if cls == "phone" and (Hf.card.w > 0.7 * v[2] + 1e-6 or Hf.card.h > 0.35 * v[3] + 1e-6) then
			T.sf[#T.sf + 1] = tag .. " : éclosion, légende trop grande sur téléphone"
		end
		-- combat (scène face à face, BattleLayout) : inchangé, vérifié ici sur les mêmes écrans
		local B = BL.rects(v[2], v[3], { l = v[5], t = v[7], r = v[6], b = v[8] })
		local bl = { { "carte adverse", B.foeCard }, { "carte joueur", B.meCard }, { "journal", B.log }, { "vitesse", B.speed }, { "passer", B.skip }, { "boutons", B.grid } }
		for _, b in ipairs(pairsOverlap(bl)) do
			T.sf[#T.sf + 1] = tag .. " : combat " .. b
		end
		for _, k in ipairs({ "attack", "special", "swap", "flee" }) do
			if B.actions[k].h < 44 then
				T.sf[#T.sf + 1] = tag .. " : combat, bouton < 44 px"
			end
		end
		if BL.textSize("title", B.small) > (B.small and 22 or 32) then
			T.sf[#T.sf + 1] = tag .. " : combat, titre trop grand"
		end
		local oldTH = math.min(620, 0.9 * gh)
		T.srep[#T.srep + 1] = string.format("%s : menu %.0f %% x %.0f %% (liste %d px) ; équipe %dx%d (corps %d px, contenu %d) ; échange %dx%d (inventaire %d px, avant %d) ; éclosion légende %dx%d, nom %d px",
			tag, 100 * pw / gw, 100 * ph / gh, math.floor(scrollR.h), F.w, F.h, math.floor(F.body.h), F.canvasH, tw, th, math.floor(TR.inv.h), math.floor(math.max(0, 0.64 * oldTH - 150)), Hf.card.w, Hf.card.h, Hf.text.name)
	end
	check("8 écrans : menu, équipe, échanges, liste des joueurs, éclosion 3D et combat dans l'écran, sans chevauchement, téléphone en paysage <= 70 % x 80 %, boutons >= 44 px, textes 12-22 px sur téléphone" .. (#T.sf == 0 and "" or " : " .. table.concat(T.sf, " ; ", 1, math.min(#T.sf, 6))), #T.sf == 0)
	check("avant / après : sur téléphone 640x360 l'inventaire d'échange passait de 4 px (invisible) à au moins une rangée complète (104 px)", math.max(0, 0.64 * math.min(620, 0.9 * 302) - 150) < 30 and U.tradeRects(U.screenFit("trade", 640, 302, "phone")).inv.h >= 104)
	check("bureau et tablette : menu, équipe et échange gardent leurs tailles d'origine (560 x 470, écran - 16 px / 520 x 420, 96 % x 90 % / 760 x 620)", (function()
		local f = U.screenFrac("panel", 1366, 710, "desktop")
		local g = U.screenFrac("panel", 1024, 710, "tablet")
		local w1, h1 = U.screenFit("team", 1366, 710, "desktop")
		local w2, h2 = U.screenFit("trade", 1920, 1022, "desktop")
		local w3, h3 = U.screenFit("team", 480, 300, "desktop")
		return f[1] == 0.7 and f[2] == 0.8 and g[1] == 0.92 and g[2] == 0.88 and w1 == 520 and h1 == 420 and w2 == 760 and h2 == 620 and w3 == 464 and h3 == 284
	end)())
	T.bui = fs.readFile("roblox/src/StarterPlayerScripts/BattleUi.lua")
	T.tui = fs.readFile("roblox/src/StarterPlayerScripts/TradeUi.lua")
	T.h3 = fs.readFile("roblox/src/StarterPlayerScripts/Hatch3D.lua")
	check("branchements : menu (screenFrac + panelHeader), équipe (teamFit + corps à défilement), échanges (screenFit + tradeRects + corps à défilement), éclosion (hatchFit)",
		has(T.cli, 'L10.UiStyle.screenFrac("panel", w, h, cls)') and has(T.cli, "L10.UiStyle.panelHeader(L15.panelCls, tabs ~= nil)") and has(T.bui, "FIT.UiS.teamFit(a.X, a.Y, cls)") and has(T.bui, 'local body = make("ScrollingFrame"')
		and has(T.tui, "UiStyle.tradeRects(w, h)") and has(T.tui, 'S.body = make("ScrollingFrame"') and has(T.h3, "US.hatchFit(a.X, a.Y, deps.deviceClass(a.X, a.Y))") and has(T.cli, "UiStyle = L10.UiStyle, -- UI adaptative 2 : légende"))
	check("popups empilés : l'invitation d'échange attend la fermeture du menu, de l'arène ou de l'éclosion (au lieu de se poser dessus) ; boutons de 44 px", has(T.tui, "S.invite.Visible = inv ~= nil and not S.open and not otherWindowOpen()") and has(T.tui, "elseif #S.invites > 0 and not S.invite.Visible and not otherWindowOpen() then")
		and has(T.tui, 'Size = UDim2.new(0.5, -15, 0, 44)'))
	check("textes bornés : vignettes d'échange en texte ajusté BORNÉ (plus de TextScaled sans limite), consigne d'inventaire >= 12 px, onglets du menu >= 12 px", not has(T.tui, "TextScaled = true") and has(T.tui, "13, 12) -- UI adaptative 2 : 2 lignes") and has(T.cli, "L10.fit(b, L10.UiStyle.TEXT.tab, 12)"))
	print("    ÉCRANS PLEIN ÉCRAN (px réels)")
	for _, line in ipairs(T.srep) do
		print("    - " .. line)
	end
	print("    LIBELLÉS DU RAIL (avant : mot de 11 px de conception, réduit jusqu'à 8)")
	for _, v in ipairs(T.VP) do
		local r = T.rrep[v[1]]
		print(string.format("    - %s : avant %.1f px réels au mieux -> %s", v[1], r.before, r.mode == "word" and string.format("mot de %.1f px", r.px) or "icône seule + étiquette de 14 px (toucher long)"))
	end

	---------------------------------------------------------------- Audit chiffré (affiché, pas de condition) : avant / après par appareil
	print("    AUDIT UI (px réels ; surface = éléments persistants / zone de l'interface)")
	for _, v in ipairs(T.VP) do
		local gw, gh, cut = gui(v)
		local rOld, sOld, dwO, dhO = Layout.rects(gw, gh, 6, Layout.topPad(cut))
		local oldBase = area(rOld.pillCoins) + 196 * 52 + area(rOld.objective) + area(rOld.nav) -- 196 x 52 : ancien compteur de vitesse (supprimé)
		local oldA1, oldA3 = oldBase + 58 * 44, oldBase + area(Layout.tools(rOld))
		-- anciens chevauchements (disposition historique sur la VRAIE zone de l'interface, avec Passer et la porte, et coins tactiles pour le tactile)
		local olds = {}
		local items = {}
		for k, rc in pairs(rOld) do
			items[k] = rc
		end
		items.skip = { x = rOld.objective.x + rOld.objective.w + 4, y = rOld.objective.y, w = 58, h = 44 }
		items.tools = Layout.tools(rOld)
		items.away = { x = dwO / 2 - 150, y = 60, w = 300, h = 44 }
		items.idle = { x = dwO / 2 - 150, y = 108, w = 300, h = 22 }
		local names = {}
		for k in pairs(items) do
			names[#names + 1] = k
		end
		table.sort(names)
		local prof = U.deviceProfile(v[4], gw, gh)
		local res = Layout.reserved(gw, gh, sOld, prof)
		for i, k in ipairs(names) do
			for j = i + 1, #names do
				local pair = (k == "hint" and names[j] == "offer")
				if not pair and Layout.overlap(items[k], items[names[j]]) then
					olds[#olds + 1] = k .. "/" .. names[j]
				end
			end
			for rk, rr in pairs(res) do
				if Layout.overlap(items[k], rr) then
					olds[#olds + 1] = k .. "/coin " .. rk
				end
			end
		end
		local small = 0
		if prof.touch then
			for _, h in ipairs({ 44, 44, 44 }) do -- Passer, porte, X de l'offre : 44 px de conception x échelle
				if h * sOld < 44 then
					small = small + 1
				end
			end
		end
		local p1, p3
		for _, row in ipairs(T.report) do
			if row.name == v[1] then
				if row.stage == 1 then
					p1 = row
				else
					p3 = row
				end
			end
		end
		local modalW = math.min(560, gw * U.screenFrac("panel", gw, gh, v[4])[1]) -- UI adaptative 2 : <= 70 % x 80 % sur téléphone en paysage
		local modalH = math.min(470, gh * U.screenFrac("panel", gw, gh, v[4])[2])
		local B = BL.rects(v[2], v[3], { l = v[5], t = v[7], r = v[6], b = v[8] })
		local battle = BL.textCoverage(B) + B.grid.w * B.grid.h / (B.vw * B.vh)
		local pk = U.popFit(gw, gh)
		print(string.format("    - %s [%s, éch. %.2f -> %.2f] : surface départ %s -> %s, complet %s -> %s ; rail %s -> %s de la hauteur ; chevauchements avant %d (%s) -> 0 ; cibles < 44 px avant %d -> 0 ; fenêtre %s ; combat %s ; éclosion x%.2f (avant : %s)",
			v[1], p3.profile, sOld, p3.s, pct(oldA1 / (dwO * dhO)), pct(p1.surf), pct(oldA3 / (dwO * dhO)), pct(p3.surf), pct(rOld.nav.h * sOld / gh), pct(p3.rail), #olds, table.concat(olds, ", ", 1, math.min(#olds, 5)), small,
			pct(modalW * modalH / (gw * gh)), pct(battle), pk, (0.3 * gh - 120 < 0) and "dépassait en haut" or "dans l'écran"))
	end
end
