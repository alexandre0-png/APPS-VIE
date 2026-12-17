--!nocheck
-- Retour Studio du propriétaire (note 6,5/10) sur l'interface : étiquette « Blender N/M » supprimée, boutique en cartes (4 onglets, filtres discrets,
-- plus de doublon, fenêtre <= 70 % x 80 % sous la barre Roblox), glyphes sûrs seulement (plus de « ▯ »), HUD sous la barre Roblox, bulle PvP rangée
-- dans « Plus », panneau « Lancer une partie » du hub réduit. Mesuré hors de Roblox (sources, modules purs, runtime factice) : le rendu réel reste
-- à vérifier dans Studio. Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime }. Style : pas de `+=`, pas de `continue`.
return function(env)
	local check, suite, luau, fs = env.check, env.suite, env.luau, env.fs
	local C3 = { Color3 = { fromRGB = function(r, g, b)
		return { R = r / 255, G = g / 255, B = b / 255 }
	end } }
	local Config = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Config.lua"), { debugName = "Config", environment = C3 })()
	local U = luau.load(fs.readFile("roblox/src/ReplicatedStorage/UiStyle.lua"), { debugName = "UiStyle" })()
	local V = luau.load(fs.readFile("roblox/src/ReplicatedStorage/ShopView.lua"), { debugName = "ShopView" })()
	local Info = luau.load(fs.readFile("roblox/src/ReplicatedStorage/ShopInfo.lua"), { debugName = "ShopInfo" })()
	local Layout = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Layout.lua"), { debugName = "Layout" })()
	local function has(s, w)
		return string.find(s, w, 1, true) ~= nil
	end
	local T = {}
	T.cli = fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua")
	T.hub = fs.readFile("roblox/src/Hub/StarterPlayerScripts/HubClient.client.lua")
	T.hubWorld = fs.readFile("roblox/src/Hub/ServerScriptService/HubWorld.lua")
	T.report = fs.readFile("roblox/src/ReplicatedStorage/AssetReportUi.lua")

	-- Code sans commentaires (ligne par ligne : tout ce qui suit « -- » hors chaîne simple est retiré ; suffisant pour ces sources).
	local function codeOf(src)
		local out = {}
		for raw in string.gmatch(src .. "\n", "([^\n]*)\n") do
			local line = raw
			local cut = string.find(line, "--", 1, true)
			while cut do
				local before = string.sub(line, 1, cut - 1)
				local _, q = string.gsub(before, '"', "")
				if q % 2 == 0 then
					line = before
					cut = nil
				else
					cut = string.find(line, "--", cut + 2, true)
				end
			end
			out[#out + 1] = line
		end
		return table.concat(out, "\n")
	end
	-- Chaînes littérales "..." du code (sans commentaires).
	local function literals(src)
		local out = {}
		for s in string.gmatch(codeOf(src), '"([^"\n]*)"') do
			out[#out + 1] = s
		end
		return out
	end

	---------------------------------------------------------------- 1. Étiquette « Blender N/M » supprimée (jeu et hub, même en Studio)
	suite("Retour Studio 1 : plus d'étiquette « Blender N/M » (jeu et hub, même en Studio)")
	check("AssetReportUi : aucune interface créée (ni Instance.new, ni texte « Blender »), seulement l'Output", not has(codeOf(T.report), "Instance.new") and not has(codeOf(T.report), '"Blender') and has(T.report, "print(line)"))
	check("Client et HubClient : aucune étiquette « Blender » dans le code", not has(codeOf(T.cli), '"Blender') and not has(codeOf(T.hub), '"Blender'))

	---------------------------------------------------------------- 2. Glyphes sûrs
	suite("Retour Studio 3 : glyphes sûrs (plus de carré vide « ▯ »)")
	check("safeText : « 🪙 Pièces » -> « Pièces », « ✕ » -> « X », flèches -> › ‹, ✅ -> ✓", U.safeText("🪙 Pièces") == "Pièces" and U.safeText("✕") == "X" and U.safeText("Suite → ici") == "Suite › ici" and U.safeText("◀ Retour") == "‹ Retour" and U.safeText("✅ Fait") == "✓ Fait")
	check("safeText : texte français sûr inchangé (accents, œ, « », ·, …, ’)", U.safeText("Éclore 5 œufs « vite » · prêt… l’œuf") == "Éclore 5 œufs « vite » · prêt… l’œuf" and U.safeText("R$ 99") == "R$ 99")
	check("safeText : emoji collé, sélecteur de variante, runes -> lettres, ① -> 1, retour à la ligne gardé", U.safeText("⚔️Combat") == "Combat" and U.safeText("ᚠᚢᚦ") == "FUT" and U.safeText("① un") == "1 un" and U.safeText("🎁 Bonus\n🏆 Top") == "Bonus\nTop")
	check("safeText : nil, nombre et UTF-8 invalide sans erreur", U.safeText(nil) == nil and U.safeText(5) == 5 and U.badGlyph(U.safeText("ab\255cd")) == nil)
	check("glyphSafe : lettres, chiffres, ponctuation et ✓ ✕ › ‹ acceptés ; 🪙 🧰 🗝 ⚔ ✦ ▯ refusés", U.glyphSafe(65) and U.glyphSafe(0xE9) and U.glyphSafe(0x153) and U.glyphSafe(0x2026) and U.glyphSafe(0x2713) and U.glyphSafe(0x2715) and U.glyphSafe(0x203A) and U.glyphSafe(0x2039)
		and not U.glyphSafe(0x1FA99) and not U.glyphSafe(0x1F9F0) and not U.glyphSafe(0x1F5DD) and not U.glyphSafe(0x2694) and not U.glyphSafe(0x2726) and not U.glyphSafe(0x25AF))
	-- Toutes les chaînes des interfaces, une fois passées au filtre, ne contiennent que des glyphes sûrs (le filtre est posé sur PlayerGui et workspace).
	T.uiFiles = {
		"StarterPlayerScripts/Client.client.lua", "StarterPlayerScripts/BattleUi.lua", "StarterPlayerScripts/HenUi.lua", "StarterPlayerScripts/TradeUi.lua",
		"StarterPlayerScripts/ActivitiesUi.lua", "StarterPlayerScripts/EvolveUi.lua", "StarterPlayerScripts/ProtectionsUi.client.lua", "StarterPlayerScripts/Tooltips.client.lua",
		"StarterPlayerScripts/HatchFx.lua", "StarterPlayerScripts/BattleIntro.lua", "StarterPlayerScripts/SlotFx.lua", "StarterPlayerScripts/TypeFx.lua",
		"ReplicatedStorage/ShopView.lua", "ReplicatedStorage/ShopInfo.lua", "ReplicatedStorage/Onboarding.lua", "ReplicatedStorage/Agenda.lua", "ReplicatedStorage/Calendar.lua",
		"ReplicatedStorage/BattleLayout.lua", "ReplicatedStorage/ZoneIntro.lua", "ServerScriptService/Main.server.lua", "Hub/StarterPlayerScripts/HubClient.client.lua",
		"Hub/ServerScriptService/HubWorld.lua", "Hub/ServerScriptService/Hub.server.lua",
	}
	T.badLit, T.nLit = {}, 0
	for _, f in ipairs(T.uiFiles) do
		for _, s in ipairs(literals(fs.readFile("roblox/src/" .. f))) do
			T.nLit = T.nLit + 1
			local g = U.badGlyph(U.safeText(s))
			if g and #T.badLit < 5 then
				T.badLit[#T.badLit + 1] = f .. " : " .. s
			end
		end
	end
	check("Filtre : " .. T.nLit .. " chaînes des interfaces (jeu, hub, messages serveur) ne gardent que des glyphes sûrs" .. (#T.badLit == 0 and "" or " : " .. table.concat(T.badLit, " | ")), #T.badLit == 0 and T.nLit > 1000)
	-- Sources réécrites par ce retour : AUCUN glyphe hors liste sûre dans le code (pas seulement après filtrage).
	T.clean = {}
	for _, f in ipairs({ "ReplicatedStorage/CalendarView.lua", "StarterPlayerScripts/CalendarUi.lua", "ReplicatedStorage/ShopView.lua", "ReplicatedStorage/ShopInfo.lua", "ReplicatedStorage/Shop.lua", "ReplicatedStorage/AssetReportUi.lua", "ReplicatedStorage/Layout.lua", "Hub/StarterPlayerScripts/HubClient.client.lua", "Hub/ServerScriptService/Hub.server.lua", "Hub/ServerScriptService/HubWorld.lua" }) do
		for _, s in ipairs(literals(fs.readFile("roblox/src/" .. f))) do
			local g = U.badGlyph(s)
			if g then
				T.clean[#T.clean + 1] = f .. " : « " .. s .. " »"
			end
		end
	end
	check("Boutique, rapport d'assets, disposition et hub : aucune chaîne avec un glyphe hors liste sûre" .. (#T.clean == 0 and "" or " : " .. table.concat(T.clean, " | ")), #T.clean == 0)
	check("Filtre branché : PlayerGui et workspace (jeu et hub)", has(T.cli, "L10.UiStyle.guardGlyphs(player:WaitForChild(\"PlayerGui\"))") and has(T.cli, "L10.UiStyle.guardGlyphs(workspace)") and has(T.hub, "UiStyle.guardGlyphs(player:WaitForChild(\"PlayerGui\"))") and has(T.hub, "UiStyle.guardGlyphs(workspace)"))
	check("Bouton de fermeture : croix DESSINÉE (deux barres), plus de glyphe « ✕ » (jeu et hub)", has(T.cli, 'Name = "Cross"') and has(T.hub, 'Name = "Cross"') and not has(codeOf(T.cli), 'Text = "✕"') and not has(codeOf(T.hub), 'Text = "✕"'))
	check("HUD : monnaie DESSINÉE (écusson CurrencyBadge, refonte v4) à la place de 🪙, plus de « 🪙 » dans la boutique ni le HUD", has(T.cli, "CurrencyBadge.build(f, {") and has(T.cli, "local coinsBig, coinsSmall, coinsScale, coinsFrame = coinBadge()") and not has(codeOf(T.cli), '"🪙 " .. fmt(coins())'))
	check("Rail et « Plus » : icônes en image (Config.ICONS), aucun emoji de repli", (function()
		for _, r in ipairs(U.RAIL) do
			if U.badGlyph(r.icon) or (r.key ~= "robux" and not (type(r.iconKey) == "string" and Config.ICONS[r.iconKey])) then
				return false
			end
		end
		for _, h in ipairs(U.MORE_HUB) do
			if U.badGlyph(h.icon) or not Config.ICONS[h.iconKey] then
				return false
			end
		end
		return has(T.cli, "L10.iconImage(ni, n[4])")
	end)())

	---------------------------------------------------------------- 3. Boutique en cartes
	suite("Retour Studio 2 : boutique en cartes (4 onglets, filtres discrets, aucun doublon)")
	check("4 onglets texte seul : Œufs · Améliorer · Robux · Passe ; le client les lit dans ShopView.TABS", #V.TABS == 4 and #V.TABS <= V.TABS_MAX and V.TABS[1][2] == "Œufs" and V.TABS[2][2] == "Améliorer" and V.TABS[3][2] == "Robux" and V.TABS[4][2] == "Passe" and has(T.cli, "shop = L15.ShopView.TABS,"))
	T.flt = V.filters(Config.SHOP_CATEGORIES)
	check("Filtres de l'onglet Robux : 7 puces (toutes les catégories sauf le passe), libellés <= 10 caractères sur une ligne, zone d'appui 44 px", (function()
		if #T.flt ~= #Config.SHOP_CATEGORIES - 1 or V.FILTER.h < 44 then
			return false
		end
		for _, f in ipairs(T.flt) do
			if f.key == V.PASS_CAT or V.len(f.label) > 10 or has(f.label, "\n") or has(f.label, " & ") then
				return false
			end
		end
		return true
	end)())
	check("Aucun doublon : « Passe de combat » n'est plus un filtre (ses achats sont dans l'onglet Passe), aucun filtre ne porte le nom d'un onglet", (function()
		for _, f in ipairs(T.flt) do
			for _, t in ipairs(V.TABS) do
				if f.label == t[2] then
					return false
				end
			end
		end
		return has(T.cli, "L15.catCards(L15.ShopView.PASS_CAT)")
	end)())
	check("filterOf : filtre inconnu ou « season » -> premier filtre ; filtre valide gardé", V.filterOf(Config.SHOP_CATEGORIES, "season") == T.flt[1].key and V.filterOf(Config.SHOP_CATEGORIES, nil) == T.flt[1].key and V.filterOf(Config.SHOP_CATEGORIES, "coins") == "coins")
	T.long, T.nCards = {}, 0
	for key, inf in pairs(Info) do
		if type(inf) == "table" and type(inf.title) == "string" then
			T.nCards = T.nCards + 1
			local c = V.gridCard({ key = key, price = 99, owned = false }, inf, "Possédé")
			local o = V.gridCard({ key = key, price = 99, owned = true }, inf, "Possédé")
			if V.len(c.title) > V.CARD.nameMax or c.price ~= "99 R$" or c.btn ~= "Acheter" or o.btn ~= "Voir" or not has(o.price, "Possédé") or U.badGlyph(c.title) then
				T.long[#T.long + 1] = key .. " (" .. c.title .. ")"
			end
		end
	end
	check("Cartes de TOUT le catalogue (" .. T.nCards .. ") : nom <= 20 caractères, prix « N R$ », bouton « Acheter » (« Voir » si possédé)" .. (#T.long == 0 and "" or " : " .. table.concat(T.long, ", ")), #T.long == 0 and T.nCards >= 46)
	check("Carte : bouton 44 px, grille 2 colonnes, prix plus gros que le nom ; bandeau doré « Boutique Robux » supprimé", V.CARD.button >= 44 and V.CARD.cols == 2 and V.CARD.priceText > V.CARD.nameText and V.ROBUX_HEAD == nil and not has(T.cli, "ROBUX_HEAD"))
	check("Protections de la base : une carte du filtre Base renvoie au comptoir (OpenProtections), pas de doublon de fiches", V.PROTECT_CARD.btn == "Ouvrir" and V.len(V.PROTECT_CARD.title) <= 20 and has(T.cli, "table.insert(cards, 1, L15.ShopView.PROTECT_CARD)") and has(T.cli, 'ReplicatedStorage:FindFirstChild("OpenProtections")'))
	check("Textes de la boutique sans mot de hasard (V.clean) et sans glyphe interdit", (function()
		for _, s in ipairs({ V.LIST_FOOTER, V.SOON_TITLE, V.SOON_DESC, V.PROTECT_CARD.title, V.PROTECT_CARD.price }) do
			if not V.clean(s) or U.badGlyph(s) then
				return false
			end
		end
		return U.len(V.LIST_FOOTER) <= 90
	end)())
	check("Fenêtre : <= 70 % x 80 % (bureau) ou 92 % x 88 % (téléphone) de la zone sûre, défilement interne, plafond 560 x 470", has(T.cli, "Size = UDim2.fromScale(L15.modalFrac[1], L15.modalFrac[2])") and U.MODAL.desk[1] <= 0.7 and U.MODAL.desk[2] <= 0.8 and has(T.cli, "MaxSize = Vector2.new(560, 470)") and has(T.cli, 'make("ScrollingFrame", {'))

	---------------------------------------------------------------- 4. HUD sous la barre Roblox
	suite("Retour Studio 4 : HUD sous la barre Roblox (menu, chat, micro), sans chevauchement")
	check("ScreenGui du jeu et du hub : CoreUISafeInsets (plus DeviceSafeInsets), IgnoreGuiInset = false", has(T.cli, 'Name = "ChipeUI", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, IgnoreGuiInset = false, ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets') and has(T.hub, "ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets") and not has(codeOf(T.cli), "DeviceSafeInsets") and not has(codeOf(T.hub), "DeviceSafeInsets"))
	check("topPad : zone non réduite -> 58 px (>= 48) ; déjà réduite de 58 px ou plus -> 0 ; jamais négatif", Layout.topPad(0) >= 48 and Layout.topPad(58) == 0 and Layout.topPad(80) == 0 and Layout.topPad(20) == 38 and Layout.topPad(nil) == Layout.TOP_BAR)
	T.lay = {}
	for _, dev in ipairs({ { 800, 360, true }, { 1920, 1080, false }, { 1366, 768, false }, { 1024, 768, true } }) do
		for _, cut in ipairs({ 0, 58 }) do
			local vh = dev[2] - cut
			local r, s, _, dh = Layout.rects(dev[1], vh, 6, Layout.topPad(cut))
			local barBottom = 58 - cut -- bas de la barre Roblox dans le repère de la zone de l'interface (px réels)
			for _, name in ipairs({ "pillCoins", "objective", "banner" }) do
				if r[name].y * s < barBottom + 4 then
					T.lay[#T.lay + 1] = dev[1] .. "x" .. dev[2] .. "/" .. cut .. ":" .. name .. " sous la barre"
				end
			end
			local top = { "pillCoins", "objective", "carry" }
			for i = 1, #top do
				for j = i + 1, #top do
					if Layout.overlap(r[top[i]], r[top[j]]) then
						T.lay[#T.lay + 1] = dev[1] .. "x" .. dev[2] .. ":" .. top[i] .. "/" .. top[j]
					end
				end
				if Layout.overlap(r[top[i]], r.banner) or Layout.overlap(r[top[i]], r.nav) or r[top[i]].y + r[top[i]].h > dh then
					T.lay[#T.lay + 1] = dev[1] .. "x" .. dev[2] .. ":" .. top[i] .. " chevauche"
				end
			end
			local tools = Layout.tools(r) -- boutons de base (porte) : sous la colonne, sans chevauchement (barre de vie : seulement si la place existe)
			for _, other in ipairs({ "pillCoins", "objective", "carry", "banner", "nav", "hint", "toasts" }) do
				if Layout.overlap(tools, r[other]) then
					T.lay[#T.lay + 1] = dev[1] .. "x" .. dev[2] .. "/" .. cut .. ":tools/" .. other
				end
			end
		end
	end
	check("Disposition (téléphone 800x360, bureau, tablette ; zone réduite ou non) : écusson des pièces, objectif et bannière sous la barre, sans chevauchement" .. (#T.lay == 0 and "" or " : " .. table.concat(T.lay, ", ")), #T.lay == 0)
	check("Retour Studio du 2026-12-16 : plus de compteur de vitesse dans la disposition ; l'objectif suit directement l'écusson des pièces", (function()
		local rp = Layout.rects(800, 302, 6, 0)
		local rd = Layout.rects(1920, 1022, 6, 0)
		return rp.pillSpeed == nil and rd.pillSpeed == nil and rd.objective.y > rd.pillCoins.y + rd.pillCoins.h and rd.objective.y - (rd.pillCoins.y + rd.pillCoins.h) <= 12
	end)())
	check("Client : boutons de base placés par Layout (Layout.tools au bureau, Layout.touchRects sur tactile ; plus d'ancrage au milieu de l'écran)", has(T.cli, "local tr = ex.tools") and has(fs.readFile("roblox/src/ReplicatedStorage/Layout.lua"), "tools = Layout.tools(r)") and not has(T.cli, "Position = UDim2.new(0, 10, 0.5, 70)"))
	check("Client : disposition calculée sur la zone de l'interface (gui.AbsoluteSize) avec Layout.topPad, recalculée quand elle change", has(T.cli, "Layout.rects(w, h, math.max(1, navShown), Layout.topPad(cut), L15.device)") and has(T.cli, 'gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyLayout)') and has(T.hub, "Layout.topPad(cut)"))
	check("Bulle verte « Je suis prêt pour le PvP » retirée du HUD, rangée dans « Plus » (Protection débutant, remote newbieOff inchangé)", not has(codeOf(T.cli), "Je suis prêt pour le PvP") and not has(T.cli, "newbieBtn") and has(T.cli, 'title = "Protection débutant"') and has(T.cli, 'RAction:FireServer("newbieOff")'))

	---------------------------------------------------------------- 5. Hub : panneau « Lancer une partie »
	suite("Retour Studio 5 : panneaux du hub réduits (<= 14 x 7 studs, texte <= 22 px), tournés vers l'arrivée")
	T.bw, T.bh, T.by = string.match(T.hubWorld, "local BOARD = { w = (%d+), h = (%d+), y = ([%d.]+),")
	T.bt, T.bb, T.bd = string.match(T.hubWorld, "title = (%d+), body = (%d+), maxDist = (%d+) }")
	check("BOARD : " .. tostring(T.bw) .. " x " .. tostring(T.bh) .. " studs (<= 14 x 7), à hauteur des yeux, titre " .. tostring(T.bt) .. " px et texte " .. tostring(T.bb) .. " px (<= 22), visible jusqu'à " .. tostring(T.bd) .. " studs",
		tonumber(T.bw) ~= nil and tonumber(T.bw) <= 14 and tonumber(T.bh) <= 7 and tonumber(T.by) <= 6 and tonumber(T.bt) <= 22 and tonumber(T.bb) <= 22 and tonumber(T.bd) <= 60)
	check("Panneaux : texte en taille fixe (plus de TextScaled géant), tournés vers le point d'arrivée, 3 lignes courtes (<= 45 caractères)", (function()
		local a = string.find(T.hubWorld, "local function board(", 1, true)
		local b = string.find(T.hubWorld, "local benchItems", 1, true)
		if not a or not b then
			return false
		end
		local seg = string.sub(T.hubWorld, a, b)
		if has(seg, "TextScaled = true") or not has(seg, "head.TextSize = BOARD.title") or not has(seg, "CFrame.lookAt(pos + Vector3.new(0, cy, 0), Vector3.new(SPAWN_LOOK.X, cy, SPAWN_LOOK.Z))") then
			return false
		end
		for raw in string.gmatch(seg, '\n\t\t"([^\n]*)",') do
			local line = string.gsub(raw, '" %.%. [%w%.]+ %.%. "', "99") -- valeur de Config.Game : 2 chiffres au plus
			if U.len(line) > 45 then
				return false
			end
		end
		return true
	end)())

	---------------------------------------------------------------- 6. Runtime factice : boutique réelle (client + serveur), puis filtre des glyphes sur tout PlayerGui
	suite("Retour Studio : boutique réelle dans le runtime factice (onglets, puces, cartes 44 px, carte Protections) et glyphes sûrs sur tout l'écran")
	if env.newRuntime then
		local R = env.newRuntime({ fs = fs, luau = luau, placeId = Config.Game.Places.game })
		if R then
			local main = R.buildTree("roblox/src", false)
			local client = R.buildClient("roblox/src")
			R.task.spawn(function()
				R.runScript(main)
			end)
			R.step(1)
			local sh = R.services.ReplicatedStorage:FindFirstChild("Shared")
			local cfgR = R.require(sh:FindFirstChild("Config"))
			if cfgR.HATCH_3D then
				cfgR.HATCH_3D.Enabled = false
			end
			if cfgR.Cinematics then
				cfgR.Cinematics.tour = false
			end
			local p = R.addPlayer("Studio", 27101, { from = "hub", partyId = "RS1", size = 1, late = false })
			R.setLocalPlayer(p)
			R.step(2)
			R.task.spawn(function()
				R.runScript(client.Client)
			end)
			R.step(4)
			local function named(n)
				local found = nil
				for _, o in ipairs(R.all) do
					if rawget(o, "__props").Name == n and o.Parent ~= nil then
						found = o
					end
				end
				return found
			end
			local function withText(t)
				local found = nil
				for _, o in ipairs(R.all) do
					if rawget(o, "__props").Text == t and o.Parent ~= nil then
						found = o
					end
				end
				return found
			end
			R.actions.ChipeShop(nil, R.env.Enum.UserInputState.Begin)
			R.step(1)
			T.tabs = {}
			for _, t in ipairs(V.TABS) do
				T.tabs[#T.tabs + 1] = withText(t[2]) ~= nil
			end
			check("Boutique ouverte : 4 onglets texte (Œufs, Améliorer, Robux, Passe), sans erreur" .. (#R.errors == 0 and "" or " : " .. tostring(R.errors[1])), T.tabs[1] and T.tabs[2] and T.tabs[3] and T.tabs[4] and #R.errors == 0)
			R.fire(withText("Robux"), "Activated")
			R.step(1)
			local grid, filters = named("ShopGrid"), named("ShopFilters")
			T.nf, T.nc, T.btnOk = 0, 0, true
			if filters then
				for _, c in ipairs(filters:GetChildren()) do
					if c.ClassName == "TextButton" then
						T.nf = T.nf + 1
					end
				end
			end
			if grid then
				for _, c in ipairs(grid:GetChildren()) do
					if c.ClassName == "Frame" then
						T.nc = T.nc + 1
						local b = c:FindFirstChild("CardBuy")
						local nm = c:FindFirstChild("CardName")
						if not b or not nm or U.len(rawget(nm, "__props").Text) > 20 then -- (tailles UDim2 non simulées : 44 px vérifié dans ShopView.CARD)
							T.btnOk = false
						end
					end
				end
			end
			check("Onglet Robux : " .. T.nf .. " puces, " .. T.nc .. " cartes (bouton Acheter, nom <= 20), aucun bandeau « Boutique Robux »" .. (#R.errors == 0 and "" or " : " .. tostring(R.errors[1])),
				T.nf == #Config.SHOP_CATEGORIES - 1 and T.nc >= 1 and T.btnOk and withText("R$  Boutique Robux") == nil and #R.errors == 0)
			R.fire(named("Filter_base"), "Activated")
			R.step(1)
			check("Filtre Base : la carte « Protections » (renvoi au comptoir) est la première", named("Card_protections") ~= nil and #R.errors == 0)
			check("Fenêtre : croix de fermeture dessinée (2 barres)", named("Cross") ~= nil and rawget(named("Cross").Parent, "__props").Text == "")
			local pg = p:FindFirstChild("PlayerGui")
			U.guardGlyphs(pg)
			T.badUi = {}
			for _, o in ipairs(pg:GetDescendants()) do
				local t = rawget(o, "__props").Text
				if (o.ClassName == "TextLabel" or o.ClassName == "TextButton") and type(t) == "string" and U.badGlyph(t) and #T.badUi < 4 then
					T.badUi[#T.badUi + 1] = t
				end
			end
			check("Filtre appliqué à tout PlayerGui (HUD, rail, boutique) : plus aucun glyphe hors liste sûre" .. (#T.badUi == 0 and "" or " : " .. table.concat(T.badUi, " | ")), #T.badUi == 0)
			check("Aucune étiquette « Blender N/M » à l'écran", (function()
				for _, o in ipairs(pg:GetDescendants()) do
					local t = rawget(o, "__props").Text
					if type(t) == "string" and string.sub(t, 1, 7) == "Blender" then
						return false
					end
				end
				return true
			end)())
		end
	end
end
