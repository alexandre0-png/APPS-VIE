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
	check("premier lancement (étape 1 du tutoriel, 0 éclosion) : seul « Plus » sur le rail, pas de vitesse", U.revealStage({ onb = 1, hatched = 0, played = 30 }) == 1 and railCount(1) == 1 and U.revealVisible("more", 1) and not U.revealVisible("speed", 1) and not U.revealVisible("shop", 1))
	check("après la première éclosion : Boutique, Pets, Missions et vitesse (4 boutons)", U.revealStage({ onb = 3, hatched = 1, played = 90 }) == 2 and U.revealStage({ onb = 4, hatched = 0 }) == 2 and railCount(2) == 4 and U.revealVisible("speed", 2))
	check("étape « combat » du tutoriel : Combat et Robux arrivent (6 boutons, règle des 6 au plus respectée)", U.revealStage({ onb = 5, hatched = 1 }) == 3 and railCount(3) == 6 and railCount(3) <= U.RAIL_MAX)
	check("tutoriel fini / passé / profil existant (onb absent) : tout visible tout de suite", U.revealStage({ onb = nil, hatched = 0 }) == 3)
	check("jamais coincé : 10 min de session ou joueur qui rejoue le tutoriel avec 5 éclosions -> tout visible", U.revealStage({ onb = 1, hatched = 0, played = 600 }) == 3 and U.revealStage({ onb = 1, hatched = 5, played = 1 }) == 3)
	check("valeurs douteuses (NaN) : sans erreur", U.revealStage({ onb = 2, hatched = 0 / 0, played = 0 / 0 }) == 1)
	T.nw = U.revealNew(1, 2)
	check("UNE notification par dévoilement : « Boutique, Pets, Missions » (ordre du rail) ; rien quand on recule ou au premier état", #T.nw == 3 and T.nw[1] == "Boutique" and T.nw[2] == "Pets" and T.nw[3] == "Missions" and #U.revealNew(3, 1) == 0 and #U.revealNew(nil, 3) == 0)
	T.cli = fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua")
	check("Client : dévoilement branché (boutons, vitesse, rail recalculé, notification par la file unique)", has(T.cli, "L10.UiStyle.revealStage({ known = st ~= nil") and has(T.cli, "b.Visible = show") and has(T.cli, 'speedFrame.Visible = L10.UiStyle.revealVisible("speed", stage)') and has(T.cli, 'toast("Nouveau dans le menu : "'))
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
			-- surface persistante : pièces, vitesse (étape >= 2), objectif + Passer (tutoriel), rail, porte (hors protection débutant, étape 3)
			local A = area(r.pillCoins) + area(r.objective) + area(r.nav)
			if stage >= 2 then
				A = A + area(r.pillSpeed)
			end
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
	check("Client : profil d'appareil recalculé à chaque changement de taille (rotation), rail en grille (UIGridLayout)", has(T.cli, "L15.device = L10.UiStyle.deviceProfile(cls, w, h)") and has(T.cli, "Layout.rects(w, h, math.max(1, navShown), Layout.topPad(cut), L15.device)") and has(T.cli, 'L15.navGrid = make("UIGridLayout"'))
	T.hub = fs.readFile("roblox/src/Hub/StarterPlayerScripts/HubClient.client.lua")
	check("Hub : même facteur d'échelle central (UiStyle.uiScale) ; liste des parties jamais plus haute que l'écran", has(T.hub, "UiStyle.uiScale(w, h, UiStyle.deviceClass(") and has(T.hub, "local ph = math.max(120, math.min(260, dh - top - 52 - e - 52))"))

	---------------------------------------------------------------- Audit chiffré (affiché, pas de condition) : avant / après par appareil
	print("    AUDIT UI (px réels ; surface = éléments persistants / zone de l'interface)")
	for _, v in ipairs(T.VP) do
		local gw, gh, cut = gui(v)
		local rOld, sOld, dwO, dhO = Layout.rects(gw, gh, 6, Layout.topPad(cut))
		local oldBase = area(rOld.pillCoins) + area(rOld.pillSpeed) + area(rOld.objective) + area(rOld.nav)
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
		local modalW = math.min(560, gw * ((prof.touch and U.MODAL.phone or U.MODAL.desk)[1]))
		local modalH = math.min(470, gh * ((prof.touch and U.MODAL.phone or U.MODAL.desk)[2]))
		local B = BL.rects(v[2], v[3], { l = v[5], t = v[7], r = v[6], b = v[8] })
		local battle = BL.textCoverage(B) + B.grid.w * B.grid.h / (B.vw * B.vh)
		local pk = U.popFit(gw, gh)
		print(string.format("    - %s [%s, éch. %.2f -> %.2f] : surface départ %s -> %s, complet %s -> %s ; rail %s -> %s de la hauteur ; chevauchements avant %d (%s) -> 0 ; cibles < 44 px avant %d -> 0 ; fenêtre %s ; combat %s ; éclosion x%.2f (avant : %s)",
			v[1], p3.profile, sOld, p3.s, pct(oldA1 / (dwO * dhO)), pct(p1.surf), pct(oldA3 / (dwO * dhO)), pct(p3.surf), pct(rOld.nav.h * sOld / gh), pct(p3.rail), #olds, table.concat(olds, ", ", 1, math.min(#olds, 5)), small,
			pct(modalW * modalH / (gw * gh)), pct(battle), pk, (0.3 * gh - 120 < 0) and "dépassait en haut" or "dans l'écran"))
	end
end
