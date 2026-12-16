--!nocheck
-- Refonte des menus v4 (jeu 3, retour Studio du 2026-12-16) : tests PERMANENTS.
--  1. plus de compteur « VITESSE » dans le HUD (la vitesse reste un système de jeu, l'info passe dans le menu Plus) ;
--  2. nouvelle forme de monnaie (écusson : médaille hexagonale dessinée + plaque), qui tient dans sa place sur 8 écrans ;
--  3. système visuel des menus (accents par catégorie, dégradés, états des boutons, typo 3 tailles, mouvement court) : contrastes et bornes chiffrés ;
--  4. bugs : infobulle orpheline (« Protection en pièces » collée), en-tête du Passe (2 lignes + barre), garde-fou des formes translucides, panneaux 3D.
-- Logique pure (UiStyle, Layout, TooltipsData, ShopView, SellersData) + lecture du code client. Le rendu réel reste à vérifier dans Studio.
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs }. Style : pas de `+=`, pas de `continue`.
return function(env)
	local check, suite, luau, fs = env.check, env.suite, env.luau, env.fs
	local function load(path, name)
		return luau.load(fs.readFile(path), { debugName = name })()
	end
	local U = load("roblox/src/ReplicatedStorage/UiStyle.lua", "UiStyle")
	local Layout = load("roblox/src/ReplicatedStorage/Layout.lua", "Layout")
	local TD = load("roblox/src/ReplicatedStorage/TooltipsData.lua", "TooltipsData")
	local V = load("roblox/src/ReplicatedStorage/ShopView.lua", "ShopView")
	local SD = load("roblox/src/ReplicatedStorage/SellersData.lua", "SellersData")
	local T = {}
	T.cli = fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua")
	T.tip = fs.readFile("roblox/src/StarterPlayerScripts/Tooltips.client.lua")
	T.badge = fs.readFile("roblox/src/StarterPlayerScripts/CurrencyBadge.lua")
	T.guard = fs.readFile("roblox/src/StarterPlayerScripts/UiGuard.client.lua")
	local function has(s, w)
		return string.find(s, w, 1, true) ~= nil
	end
	-- code sans commentaires de ligne (les commentaires racontent l'historique : « VITESSE » peut y figurer)
	local function code(s)
		local out = {}
		for line in string.gmatch(s .. "\n", "([^\n]*)\n") do
			local cut = string.find(line, "--", 1, true)
			out[#out + 1] = cut and string.sub(line, 1, cut - 1) or line
		end
		return table.concat(out, "\n")
	end
	T.cliCode = code(T.cli)
	local function utf8len(s)
		local n = 0
		for _ in string.gmatch(s, "[%z\1-\127\194-\244][\128-\191]*") do
			n = n + 1
		end
		return n
	end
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

	suite("Menus v4 : plus de compteur VITESSE dans le HUD (la vitesse reste un système de jeu)")
	check(
		"Layout : aucune place « pillSpeed » sur les 8 écrans (bureau et tactile)",
		(function()
			for _, v in ipairs(T.VP) do
				local gw, gh = v[2] - v[5] - v[6], v[3] - v[7] - v[8]
				local r = Layout.rects(gw, gh, 6, Layout.topPad(v[7] + v[8]), U.deviceProfile(v[4], gw, gh))
				if r.pillSpeed ~= nil or r.pillCoins == nil then
					return false
				end
			end
			return true
		end)()
	)
	check(
		"Client : plus de pastille ni de texte « VITESSE » dans le HUD, plus de speedFrame / speedBig ; plus de « speed » dans le dévoilement",
		not has(T.cliCode, "VITESSE")
			and not has(T.cliCode, "speedFrame")
			and not has(T.cliCode, "speedBig")
			and not U.revealVisible("speed", 1)
			and not U.revealVisible("speed", 3)
			and not U.revealVisible("speed", 6)
	)
	check(
		"l'info est dans le menu Plus : ligne « Vitesse de course » (avec explication) ; le système de vitesse (attribut Speed côté serveur) n'est pas retiré",
		has(T.cli, '"Vitesse de course : "')
			and has(T.cli, "Cours sur le terrain d'entraînement pour courir plus vite.")
			and has(fs.readFile("roblox/src/ServerScriptService/Main.server.lua") .. fs.readFile("roblox/src/ReplicatedStorage/Config.lua"), "Speed")
	)

	suite("Menus v4 : nouvelle forme de monnaie (écusson dessiné, médaille hexagonale)")
	T.hex, T.hw, T.hh = U.hexRects(10)
	check(
		"hexagone = 3 rectangles identiques (côté s, hauteur s·√3) tournés de 0, 60, 120° ; largeur 2s ; entrée invalide -> côté 10",
		#T.hex == 3
			and T.hex[1].rot == 0
			and T.hex[2].rot == 60
			and T.hex[3].rot == 120
			and math.abs(T.hex[1].h - 10 * math.sqrt(3)) < 1e-9
			and T.hw == 20
			and math.abs(T.hh - 10 * math.sqrt(3)) < 1e-9
			and select(2, U.hexRects(-3)) == 20
			and select(2, U.hexRects(0 / 0)) == 20
	)
	check(
		"écusson : médaille, plaque, valeur et « +N/s » DANS la place pillCoins (8 écrans), valeur au-dessus du gain, texte à droite de la médaille",
		(function()
			for _, v in ipairs(T.VP) do
				local gw, gh = v[2] - v[5] - v[6], v[3] - v[7] - v[8]
				local r = Layout.rects(gw, gh, 6, Layout.topPad(v[7] + v[8]), U.deviceProfile(v[4], gw, gh))
				local p = r.pillCoins
				local b = U.coinBadge(p.w, p.h)
				for _, k in ipairs({ "medal", "plate", "value", "rate" }) do
					local q = b[k]
					if q.x < 0 or q.y < 0 or q.x + q.w > p.w + 1e-6 or q.y + q.h > p.h + 1e-6 or q.w <= 0 or q.h <= 0 then
						return false
					end
				end
				if b.value.y + b.value.h > b.rate.y + 1e-6 or b.value.x < b.medal.x + b.medal.w or b.rate.h < 12 then
					return false
				end
				-- forme réellement hexagonale : largeur / hauteur = 2 / √3
				if math.abs(b.medal.w / b.medal.h - 2 / math.sqrt(3)) > 1e-6 then
					return false
				end
			end
			return true
		end)()
	)
	check(
		"tailles : valeur 24 px (<= 22 réels sur téléphone x 0,9, <= 32 ailleurs), gain 12 px (= plancher lisible)",
		U.COIN_BADGE.value * U.SCALE.phone.max <= 22 and U.COIN_BADGE.value * U.SCALE.desktop.max <= 32 and U.COIN_BADGE.rate >= U.TEXT_MIN
	)
	T.coinFn = string.match(T.cliCode, "local function coinBadge%(%)(.-)\nlocal coinsBig") or ""
	check(
		"Client : écusson du HUD construit par CurrencyBadge (aucun emoji 🪙 dans le compteur), repli texte si la construction échoue",
		has(T.cli, "CurrencyBadge.build(f, {")
			and T.coinFn ~= ""
			and not has(T.coinFn, "🪙")
			and has(T.badge, "pcall")
			and has(T.badge, "CoinValue")
			and has(T.badge, "CoinRate")
			and not has(T.badge, "rbxassetid")
	)
	check(
		"contrastes de l'écusson : valeur jaune et gain vert sur la plaque (>= 4,5:1)",
		U.contrast(U.COLORS.yellow, U.COLORS.pill) >= 4.5
			and U.contrast(U.COLORS.green, U.COLORS.pill) >= 4.5
			and U.contrast(U.COLORS.yellow, U.COLORS.card) >= 4.5
			and U.contrast(U.COLORS.green, U.COLORS.card) >= 4.5
	)

	check("place construite : CHAQUE script de StarterPlayerScripts est déclaré dans tools/build_place.py (un module requis absent bloquerait Client sur WaitForChild)", (function()
		local bp = fs.readFile("roblox/tools/build_place.py")
		local n = 0
		for _, f in ipairs(fs.readDir("roblox/src/StarterPlayerScripts")) do
			if string.match(f, "%.lua$") then
				n = n + 1
				if not has(bp, '"StarterPlayerScripts/' .. f .. '"') then
					print("    - absent de build_place.py : " .. f)
					return false
				end
			end
		end
		return n > 10 and has(bp, '"StarterPlayerScripts/CurrencyBadge.lua"') and has(bp, '"StarterPlayerScripts/UiGuard.client.lua"')
	end)())

	suite("Menus v4 : 8 écrans, aucun chevauchement du HUD (sans vitesse, avec le nouvel écusson)")
	T.fail = {}
	for _, v in ipairs(T.VP) do
		local gw, gh, cut = v[2] - v[5] - v[6], v[3] - v[7] - v[8], v[7] + v[8]
		local prof = U.deviceProfile(v[4], gw, gh)
		local r, s, dw, dh, ex = Layout.rects(gw, gh, 6, Layout.topPad(cut), prof)
		local items = {}
		for k, rc in pairs(r) do
			items[k] = rc
		end
		items.skip, items.tools = ex.skip, ex.tools
		local shared = { hint = "h", offer = "h" }
		local names = {}
		for k in pairs(items) do
			names[#names + 1] = k
		end
		table.sort(names)
		for i, k in ipairs(names) do
			local a = items[k]
			if a.x < -1e-6 or a.y < -1e-6 or a.x + a.w > dw + 1e-6 or a.y + a.h > dh + 1e-6 then
				T.fail[#T.fail + 1] = v[1] .. " : " .. k .. " hors de l'écran"
			end
			for j = i + 1, #names do
				local b = items[names[j]]
				local same = shared[k] ~= nil and shared[k] == shared[names[j]]
				if not same and Layout.overlap(a, b) then
					T.fail[#T.fail + 1] = v[1] .. " : " .. k .. " / " .. names[j]
				end
			end
		end
		-- l'écusson ne passe pas sous la barre Roblox (topPad) : son haut est sous la marge réservée
		if r.pillCoins.y * s < Layout.topPad(cut) - 1e-6 then
			T.fail[#T.fail + 1] = v[1] .. " : écusson sous la barre Roblox"
		end
	end
	for _, f in ipairs(T.fail) do
		print("    - " .. f)
	end
	check("8 écrans : tout dans l'écran, aucun chevauchement, écusson sous la barre Roblox (" .. #T.fail .. " défaut)", #T.fail == 0)

	suite("Menus v4 : système visuel (accents, dégradés, états, typographie, mouvement)")
	check(
		"9 catégories au moins ont un accent ; repli sur l'or de la boutique",
		(function()
			local n = 0
			for _ in pairs(U.ACCENT) do
				n = n + 1
			end
			return n >= 9
				and U.accentOf("inconnu") == U.ACCENT.shop
				and U.panelAccent("shop", "pass") == U.ACCENT.pass
				and U.panelAccent("shop", "robux", "packs") == U.ACCENT.packs
				and U.panelAccent("bonus", "act") == U.ACCENT.hatch
		end)()
	)
	check(
		"texte sombre lisible (>= 4,5:1) sur chaque accent, au repos, survolé et pressé (boutons principaux)",
		(function()
			for k, a in pairs(U.ACCENT) do
				for _, st in ipairs({ "idle", "hover", "press" }) do
					local b = U.buttonState("primary", st, a)
					if U.contrast(b.text, b.bg) < 4.5 then
						print("    - accent " .. k .. " / " .. st .. " : " .. string.format("%.2f", U.contrast(b.text, b.bg)))
						return false
					end
				end
				if U.contrast(U.COLORS.dark, a) < 4.5 then
					return false
				end
			end
			return true
		end)()
	)
	check(
		"prix teinté (accent éclairci) lisible sur les cartes ; texte clair lisible sur boutons secondaires et désactivés",
		(function()
			for _, a in pairs(U.ACCENT) do
				local p = U.shade(a, 0.25)
				if U.contrast(p, U.COLORS.card) < 4.5 or U.contrast(p, U.COLORS.cardHi) < 4.5 then
					return false
				end
			end
			for _, st in ipairs({ "idle", "hover", "press", "disabled" }) do
				local b = U.buttonState("ghost", st)
				if U.contrast(b.text, b.bg) < 4.5 then
					return false
				end
			end
			return true
		end)()
	)
	check(
		"dégradés : 7 surfaces définies (haut / bas RGB, vertical) ; entrées invalides -> couleurs valides",
		(function()
			for _, k in ipairs({ "panel", "header", "card", "tile", "primary", "rail", "ghost" }) do
				local g = U.gradient(k, U.ACCENT.pass)
				if type(g.top) ~= "table" or type(g.bottom) ~= "table" or g.rotation ~= 90 then
					return false
				end
			end
			local g = U.gradient("primary", "rouge")
			return #g.top == 3 and #U.shade(nil, 0.2) == 3 and #U.mix({ 1, 2, 3 }, nil, 0.5) == 3
		end)()
	)
	check(
		"typographie : une police, 3 tailles ; titre <= 22 px réels sur téléphone et <= 32 px ailleurs ; légende >= 12 px",
		U.TYPE.title * U.SCALE.phone.max <= 22
			and U.TYPE.title * U.SCALE.desktop.max <= 32
			and U.TYPE.title * U.SCALE.console.max <= 32
			and U.TYPE.caption >= U.TEXT_MIN
			and U.TYPE.body > U.TYPE.caption
			and U.TYPE.title > U.TYPE.body
	)
	check(
		"mouvement : ouverture <= 0,2 s, fermeture <= ouverture, aucun rebond > 1,05, survol <= maximum",
		U.MOTION.open <= 0.2
			and U.MOTION.close <= U.MOTION.open
			and U.MOTION.maxScale <= 1.05
			and U.MOTION.hoverScale <= U.MOTION.maxScale
			and U.buttonState("primary", "hover").scale <= U.MOTION.maxScale
			and U.MOTION.from < 1
	)
	check(
		"Client : animation d'ouverture/fermeture annulable (la précédente est coupée), onglets segmentés, cartes et rail en dégradé",
		has(T.cli, "L15.panelAnim") and has(T.cli, ":Cancel()") and has(T.cli, "L15.skinButton") and has(T.cli, "L15.grad(") and has(T.cli, "NavAccent")
	)

	suite("Menus v4 : infobulle orpheline (« Protection en pièces » collée sur la boutique)")
	check(
		"cause : le filtre « Pièces » et l'onglet « Robux » ne déclenchent PLUS d'infobulle ; « Pièces : 800 » (compteur) garde la sienne",
		TD.resolve("FilterChip", "Pièces") == nil and TD.resolve("Tab", "Robux") == nil and TD.resolve(nil, "Pièces : 800") ~= nil
	)
	check(
		"une fenêtre ouverte : aucune infobulle de survol ou d'appui au-dessus ; seule la sélection manette DANS la fenêtre en montre une",
		TD.canShow({ modalOpen = true, inModal = false }, "hover") == false
			and TD.canShow({ modalOpen = true, inModal = true }, "hover") == false
			and TD.canShow({ modalOpen = true, inModal = true }, "select") == true
			and TD.canShow({ modalOpen = false }, "hover") == true
	)
	check(
		"jamais pendant une cinématique ni pour un bouton hors de l'écran ; contexte invalide -> non",
		TD.canShow({ cine = true }, "hover") == false and TD.canShow({ onScreen = false }, "press") == false and TD.canShow(nil, "hover") == false
	)
	check(
		"masquage : souris partie, bouton détruit ou caché, fenêtre ouverte / fermée / onglet changé, survol > 8 s ; état invalide -> masquer",
		TD.shouldHide({ attached = true, visible = true, hovering = false, elapsed = 1 }, "hover")
			and TD.shouldHide({ attached = false, visible = true, hovering = true, elapsed = 1 }, "hover")
			and TD.shouldHide({ attached = true, visible = false, hovering = true, elapsed = 1 }, "hover")
			and TD.shouldHide({ attached = true, visible = true, hovering = true, modalChanged = true, elapsed = 1 }, "hover")
			and TD.shouldHide({ attached = true, visible = true, hovering = true, elapsed = 9 }, "hover")
			and TD.shouldHide(nil, "hover")
			and not TD.shouldHide({ attached = true, visible = true, hovering = true, elapsed = 1 }, "hover")
	)
	check(
		"Tooltips (client) : une seule infobulle (surveillance périodique shouldHide), masquée au changement de fenêtre et d'onglet",
		has(T.tip, "TooltipsData.shouldHide(")
			and has(T.tip, "TooltipsData.canShow(")
			and has(T.tip, "GetAttributeChangedSignal(UiStyle.MODAL_ATTR)")
			and has(T.tip, '"UiPanelTab"')
			and has(T.cli, 'SetAttribute("UiPanelTab"')
	)

	suite("Menus v4 : en-tête du Passe (2 lignes + barre, plus de longue ligne sur les cartes)")
	T.h = V.seasonHead({ season = 1, tier = 7, xp = 900, xpToNext = 120, daysLeft = 12, theme = "Feu", name = "Passe de combat : Feu (Saison 1)" }, 30)
	check(
		"saison active : « Feu · Saison 1 », « Palier 7/30 · encore 120 XP », barre 7/30, « 12 j »",
		T.h.title == "Feu · Saison 1" and T.h.sub == "Palier 7/30 · encore 120 XP" and math.abs(T.h.frac - 7 / 30) < 1e-9 and T.h.right == "12 j"
	)
	check(
		"toutes les lignes <= 34 caractères (même valeurs extrêmes) ; palier maximal -> « max » ; hors saison -> « Bientôt »",
		(function()
			local cases = {
				{ season = 1, tier = 30, xp = 1e9, xpToNext = 0, daysLeft = 1, name = "Passe de combat : Un thème au nom vraiment très très long (Saison 12)" },
				{ season = 0, xp = 123456789 },
				{ season = 2, tier = -5, xp = 0 / 0, xpToNext = math.huge },
				"texte",
			}
			for _, c in ipairs(cases) do
				local h = V.seasonHead(c, 30)
				if utf8len(h.title) > V.HEAD_MAX or utf8len(h.sub) > V.HEAD_MAX or h.frac < 0 or h.frac > 1 then
					return false
				end
			end
			return string.find(V.seasonHead(cases[1], 30).sub, "max", 1, true) ~= nil
				and V.seasonHead(cases[2], 30).right == "Bientôt"
				and utf8len(V.seasonDay({ season = 1, dayXp = 1e12, dailyCap = 1e12 })) <= V.HEAD_MAX
		end)()
	)
	check(
		"Client : renderSeason passe par la carte d'en-tête (seasonCard : titre, sous-ligne, barre, XP du jour)",
		has(T.cli, "L15.seasonCard(L15.ShopView.seasonHead(v, Config.SEASON.tiers), L15.ShopView.seasonDay(v))")
	)

	suite("Menus v4 : garde-fou des formes translucides (« W / X » au premier plan, non reproduit)")
	T.big = { w = 900, h = 700, sw = 1366, sh = 768, transparency = 0.6, rotation = 30, age = 10 }
	check("masqué : grand décor tourné, translucide, vieux de > 6 s", U.fxOrphan(T.big) == true)
	check(
		"épargnés : décor jeune (effet en cours), droit, opaque, petit, avec texte, interactif ; écran invalide",
		(function()
			local function with(k, val)
				local o = table.clone(T.big)
				o[k] = val
				return U.fxOrphan(o)
			end
			return not with("age", 1)
				and not with("rotation", 0)
				and not with("rotation", 90)
				and not with("transparency", 0)
				and not with("transparency", 1)
				and not with("w", 100)
				and not with("hasText", true)
				and not with("interactive", true)
				and not with("sw", 0)
				and not U.fxOrphan(nil)
		end)()
	)
	check(
		"UiGuard (client) : contrôle périodique (task.wait), table faible, avertit une seule fois ; surbrillances jamais à travers le décor",
		has(T.guard, "task.wait(")
			and has(T.guard, '__mode = "k"')
			and has(T.guard, "UiStyle.fxOrphan(")
			and has(fs.readFile("roblox/src/StarterPlayerScripts/HenUi.lua"), "Enum.HighlightDepthMode.Occluded")
	)

	suite("Menus v4 : panneaux 3D du marché lisibles à 12 studs")
	check("3 lignes au plus, carte 7 studs de large, plus petite ligne >= 12 px à 12 studs sur téléphone (~21 px/stud)", #SD.LINES == 3 and SD.BILLBOARD.width >= 7 and (function()
		local pxPerStud = 21
		for _, l in ipairs(SD.LINES) do
			-- TextScaled : taille du texte ~ hauteur de la ligne (px à 12 studs), bornée par la taille max (UITextSizeConstraint)
			local px = math.min(l[4], l[3] * SD.BILLBOARD.height * pxPerStud)
			if px < 12 then
				return false
			end
		end
		return true
	end)())
	check(
		"accroche de chaque vendeur : non vide, <= 18 caractères, sans emoji",
		(function()
			for _, v in ipairs(SD.VENDORS) do
				if type(v.tag) ~= "string" or v.tag == "" or utf8len(v.tag) > SD.TAG_MAX or string.find(v.tag, "[\240-\244]") then
					return false
				end
			end
			return #SD.VENDORS == 8
		end)()
	)
end
