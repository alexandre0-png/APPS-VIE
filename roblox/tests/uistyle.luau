--!nocheck
-- Graphismes 6 : style d'interface commun (ReplicatedStorage/UiStyle pur, appliqué par le cadre commun des panneaux de Client.client.lua).
-- Mesuré : constantes cohérentes (rayons, ombre légère, polices, tailles, espacements), contraste WCAG >= 4,5:1 sur tous les couples texte / fond utilisés,
-- une seule famille d'icônes (Config.ICONS, lot 27), application dans Client (cadre, onglets, cartes, notes, boutons) sans toucher aux remotes, et
-- BattleUi / BattleScene / BattleLayout non modifiés par ce lot (aucune référence à UiStyle).
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs }. Style : pas de `+=`, pas de `continue`.
return function(env)
	local check, suite, luau, fs = env.check, env.suite, env.luau, env.fs
	local T = {}
	local C3 = { Color3 = { fromRGB = function(r, g, b)
		return { R = r / 255, G = g / 255, B = b / 255 }
	end } }
	local Config = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Config.lua"), { debugName = "Config", environment = C3 })()
	local U = luau.load(fs.readFile("roblox/src/ReplicatedStorage/UiStyle.lua"), { debugName = "UiStyle" })()
	local function has(s, w)
		return string.find(s, w, 1, true) ~= nil
	end
	local function count(s, w)
		local n, i = 0, 1
		while true do
			local a, b = string.find(s, w, i, true)
			if not a then
				return n
			end
			n, i = n + 1, b + 1
		end
	end

	suite("Graphismes 6 : UiStyle (constantes, contraste >= 4,5:1, icônes du lot 27)")
	check("rayons : panneau > carte > bouton > puce, tous > 0", U.RADIUS.panel > U.RADIUS.card and U.RADIUS.card > U.RADIUS.button and U.RADIUS.button > U.RADIUS.chip and U.RADIUS.chip > 0)
	check("ombre légère : décalage 2 à 8 px, transparence >= 0,6 (discrète), noire", U.SHADOW.offset >= 2 and U.SHADOW.offset <= 8 and U.SHADOW.transparency >= 0.6 and U.SHADOW.transparency < 1 and U.SHADOW.color[1] == 0)
	check("ombre de carte plus petite que l'espacement de la liste (aucun chevauchement de la carte suivante)", U.SHADOW.offset < U.SPACING.sm)
	T.sizes = { U.TEXT.title, U.TEXT.heading, U.TEXT.rowTitle, U.TEXT.tab, U.TEXT.body, U.TEXT.desc, U.TEXT.small }
	T.desc = true
	for i = 2, #T.sizes do
		if T.sizes[i] > T.sizes[i - 1] then
			T.desc = false
		end
	end
	check("tailles de police hiérarchisées (titre 22 >= ... >= petit 11) et lisibles (>= 11 px)", T.desc and U.TEXT.small >= 11 and U.TEXT.title == 22)
	check("espacements croissants xs < sm < md < lg", U.SPACING.xs < U.SPACING.sm and U.SPACING.sm < U.SPACING.md and U.SPACING.md < U.SPACING.lg)
	check("polices : une famille (Gotham) déclinée en titre / texte / description", U.FONTS.title == "GothamBlack" and U.FONTS.body == "GothamBold" and U.FONTS.desc == "Gotham")
	T.bad = U.failingPairs()
	T.worst, T.worstName = math.huge, ""
	for _, p in ipairs(U.PAIRS) do
		local r = U.contrast(U.COLORS[p[1]], U.COLORS[p[2]])
		if r < T.worst then
			T.worst, T.worstName = r, p[1] .. "/" .. p[2]
		end
	end
	check("contraste WCAG >= 4,5:1 pour les " .. #U.PAIRS .. " couples texte / fond (pire : " .. T.worstName .. " " .. string.format("%.2f", T.worst) .. ")", #T.bad == 0 and T.worst >= 4.5)
	check("calcul du contraste conforme WCAG (noir / blanc = 21, même couleur = 1)", math.abs(U.contrast({ 0, 0, 0 }, { 255, 255, 255 }) - 21) < 1e-6 and math.abs(U.contrast({ 50, 90, 70 }, { 50, 90, 70 }) - 1) < 1e-9)
	check("le contrôle détecte un couple illisible (gris sur gris)", U.contrast({ 120, 120, 120 }, { 100, 100, 100 }) < 4.5)
	check("palette convertie par Color3 injecté (même RGB)", (function()
		local P = U.palette(C3.Color3)
		return math.abs(P.text.R - U.COLORS.text[1] / 255) < 1e-9 and math.abs(P.bg.G - U.COLORS.bg[2] / 255) < 1e-9 and P.disText ~= nil and P.card ~= nil
	end)())
	check("icônes : une seule famille, Config.ICONS (lot 27) ; clé inconnue refusée", U.icon(Config, "egg_r3") == "egg_r3" and U.icon(Config, "inconnue") == nil and U.icon(nil, "egg_r3") == nil)
	check("ombres : bandes bas (+ droite pour le panneau)", #U.shadowStrips("card") == 1 and #U.shadowStrips("panel") == 2)
	check("module pur : aucun service Roblox, pas de += / continue", not has(fs.readFile("roblox/src/ReplicatedStorage/UiStyle.lua"), "GetService") and not has(fs.readFile("roblox/src/ReplicatedStorage/UiStyle.lua"), "+=") and not has(fs.readFile("roblox/src/ReplicatedStorage/UiStyle.lua"), "continue"))

	suite("Graphismes 6 : application dans les panneaux (Client.client.lua), logique et remotes inchangés")
	local cli = fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua")
	check("Client : UiStyle chargé, palette COL issue de UiStyle", has(cli, 'UiStyle = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiStyle"))') and has(cli, "local COL = L10.UiStyle.palette(Color3)"))
	check("cadre commun des panneaux (boutique, calendrier, bestiaire, bonus, kiosque, menu) : rayon, bordure, ombre de UiStyle", has(cli, "corner(panelFrame, L10.UiStyle.RADIUS.panel)") and has(cli, "L10.shadow(panelFrame, \"panel\")") and has(cli, "Thickness = L10.UiStyle.STROKE.panel"))
	check("titre, onglets, cartes, notes : tailles et polices de UiStyle", has(cli, "TextSize = L10.UiStyle.TEXT.title") and has(cli, "TextSize = L10.UiStyle.TEXT.tab") and has(cli, "TextSize = L10.UiStyle.TEXT.rowTitle") and has(cli, "TextSize = L10.UiStyle.TEXT.desc") and has(cli, "TextSize = L10.UiStyle.TEXT.body"))
	check("cartes : coin, ombre et boutons de UiStyle", has(cli, "corner(f, L10.UiStyle.RADIUS.card)") and has(cli, "L10.shadow(f, \"card\")") and count(cli, "L10.UiStyle.RADIUS.button") >= 2)
	check("bouton désactivé : texte UiStyle disText (contraste >= 4,5)", has(cli, "COL.disText"))
	check("icônes d'image : seulement Config.ICONS (L10.iconUrl filtrée par UiStyle.icon)", has(cli, "if not L10.UiStyle.icon(Config, key) then"))
	check("remotes inchangés : mêmes FireServer d'actions qu'avant (aucun ajouté par le style)", not has(cli, "FireServer(\"uiStyle") and not has(cli, "UiStyle\", "))
	check("BattleScene.lua : non modifié par le style commun (aucune référence à UiStyle)", not has(fs.readFile("roblox/src/StarterPlayerScripts/BattleScene.lua"), "UiStyle"))
	-- UI adaptative 2 : BattleUi reçoit UiStyle INJECTÉ (fx.UiStyle, facultatif) pour la taille de la fenêtre d'équipe ; il ne le requiert jamais lui-même
	check("BattleUi.lua : ne requiert pas UiStyle (seulement injecté par fx, facultatif)", not has(fs.readFile("roblox/src/StarterPlayerScripts/BattleUi.lua"), 'WaitForChild("UiStyle")') and has(fs.readFile("roblox/src/StarterPlayerScripts/BattleUi.lua"), "fx.UiStyle or nil"))
	check("BattleLayout.lua : non modifié par le style commun", not has(fs.readFile("roblox/src/ReplicatedStorage/BattleLayout.lua"), "UiStyle"))
	suite("Polish UI : texte borné (UiStyle.fit) et une seule fenêtre modale (UiStyle.claimModal / watchModal)")
	-- faux objets minimaux (Instance.new, enfants, attributs, signaux)
	local FakeInst = {}
	local function fakeLabel()
		local o = { kids = {} }
		function o:FindFirstChildOfClass(c)
			for _, k in ipairs(self.kids) do
				if k.ClassName == c then
					return k
				end
			end
			return nil
		end
		return setmetatable(o, { __newindex = function(t, k, v)
			rawset(t, k, v)
		end })
	end
	T.lab = fakeLabel()
	FakeInst.new = function(class)
		local c = { ClassName = class }
		return setmetatable(c, { __newindex = function(t, k, v)
			rawset(t, k, v)
			if k == "Parent" and v ~= nil then
				v.kids[#v.kids + 1] = t
			end
		end })
	end
	U.fit(FakeInst, T.lab, 14, 9)
	T.c1 = T.lab:FindFirstChildOfClass("UITextSizeConstraint")
	check("fit : TextScaled + une contrainte min 9 / max 14", T.lab.TextScaled == true and T.c1 ~= nil and T.c1.MaxTextSize == 14 and T.c1.MinTextSize == 9)
	U.fit(FakeInst, T.lab, 20, 30)
	check("fit rappelé : même contrainte réutilisée (pas de doublon), min ramené sous max", #T.lab.kids == 1 and T.c1.MaxTextSize == 20 and T.c1.MinTextSize == 20)
	U.fit(FakeInst, T.lab)
	check("fit sans tailles : max = TEXT.body, min = FIT_MIN", T.c1.MaxTextSize == U.TEXT.body and T.c1.MinTextSize == U.FIT_MIN)
	check("fit : objet absent -> aucun plantage", U.fit(FakeInst, nil, 12) == nil)
	local function fakePlayer()
		local p = { attrs = {}, handlers = {} }
		function p:SetAttribute(k, v)
			self.attrs[k] = v
			for _, h in ipairs(self.handlers[k] or {}) do
				h()
			end
		end
		function p:GetAttribute(k)
			return self.attrs[k]
		end
		function p:GetAttributeChangedSignal(k)
			local me = self
			return { Connect = function(_, fn)
				me.handlers[k] = me.handlers[k] or {}
				table.insert(me.handlers[k], fn)
				return { Disconnect = function() end }
			end }
		end
		return p
	end
	T.pl = fakePlayer()
	T.closed = {}
	for _, name in ipairs({ "panel", "protections", "trade", "evolve", "hen" }) do
		U.watchModal(T.pl, name, function()
			T.closed[name] = (T.closed[name] or 0) + 1
		end)
	end
	U.claimModal(T.pl, "protections")
	check("ouvrir les protections ferme le menu, les échanges, l'évolution et la Mère Poule, pas elles-mêmes", T.closed.panel == 1 and T.closed.trade == 1 and T.closed.evolve == 1 and T.closed.hen == 1 and T.closed.protections == nil)
	U.claimModal(T.pl, "panel")
	check("rouvrir le menu ferme les protections ; l'attribut est local (UiModal)", T.closed.protections == 1 and T.closed.panel == 1 and T.pl:GetAttribute(U.MODAL_ATTR) == "panel" and U.MODAL_ATTR == "UiModal")
	check("entrées invalides refusées sans erreur", U.claimModal(nil, "x") == false and U.claimModal(T.pl, "") == false and U.watchModal(T.pl, "x", nil) == nil)

	suite("Polish UI : application (sources)")
	local hubc = fs.readFile("roblox/src/Hub/StarterPlayerScripts/HubClient.client.lua")
	local prot = fs.readFile("roblox/src/StarterPlayerScripts/ProtectionsUi.client.lua")
	local trade = fs.readFile("roblox/src/StarterPlayerScripts/TradeUi.lua")
	local battle = fs.readFile("roblox/src/StarterPlayerScripts/BattleUi.lua")
	local sellers = fs.readFile("roblox/src/ServerScriptService/Sellers.lua")
	check("Client : menu principal annonce son ouverture et se ferme pour une autre fenêtre", has(cli, 'L10.UiStyle.claimModal(player, "panel")') and has(cli, 'L10.UiStyle.watchModal(player, "panel"'))
	check("Client : onglets, libellés de navigation, carte d'objectif, bannière, offre et carte PNJ bornés (L10.fit)", count(cli, "L10.fit(") >= 10 and has(cli, "L10.fit(b, L10.UiStyle.TEXT.tab, 12)")) -- UI adaptative 2 : plancher 12 px (était 9)
	check("Client : boussole à largeur ajustée (AutomaticSize X) sur fond sombre", has(cli, "AutomaticSize = Enum.AutomaticSize.X, TextSize = 14, TextColor3 = COL.yellow"))
	check("Client : aucune créature en emoji à l'éclosion (petText / emoji vides)", has(cli, "petText = nil,") and not has(cli, "petText = def.emoji") and not has(cli, "emoji = def.emoji"))
	check("Protections, échanges, évolution, Mère Poule : même mécanisme de fenêtre unique", has(prot, 'UiStyle.claimModal(player, "protections")') and has(prot, 'UiStyle.watchModal(player, "protections", close)') and has(trade, 'UiStyle.claimModal(ctx.player, "trade")') and has(fs.readFile("roblox/src/StarterPlayerScripts/EvolveUi.lua"), 'US.claimModal(ctx.player, "evolve")') and has(fs.readFile("roblox/src/StarterPlayerScripts/HenUi.lua"), 'US.claimModal(player, "hen")'))
	check("Arène : écran d'équipe dans la fenêtre unique par l'attribut UiModal (sans dépendre de UiStyle)", has(battle, 'player:SetAttribute("UiModal", "battle")') and not has(battle, 'WaitForChild("UiStyle")'))
	check("Hub : panneau Amis avec bouton fermer de 44 px et bouton Rejoindre de 44 px, palette UiStyle", has(hubc, "local closeBtn = make(\"TextButton\"") and has(hubc, "Size = UDim2.fromOffset(104, 44)") and has(hubc, "UiStyle.palette(Color3)"))
	check("Échanges : texte sombre sur fond vert / jaune (contraste)", has(trade, "local function textOn(color)") and has(trade, "TextColor3 = textOn(color)"))
	check("Vendeurs : carte complète pour le plus proche seulement (FocusLabel, FullH / CompactH, lignes Detail)", has(sellers, '"FocusLabel"') and has(sellers, 'SetAttribute("CompactH", B.compact)') and has(cli, 'GetAttribute("CompactH")'))
	for _, f in ipairs({ "roblox/src/Hub/ServerScriptService/HubWorld.lua", "roblox/src/ServerScriptService/Kiosk.lua", "roblox/src/ServerScriptService/Activities.lua", "roblox/src/ServerScriptService/Protections.lua", "roblox/src/ServerScriptService/HubShop.lua" }) do
		check(f:match("[^/]+$") .. " : étiquettes TextScaled bornées (UITextSizeConstraint)", has(fs.readFile(f), "UITextSizeConstraint"))
	end
	check("une seule famille de polices : plus de FredokaOne", not has(fs.readFile("roblox/src/ServerScriptService/Activities.lua"), "FredokaOne"))
end
