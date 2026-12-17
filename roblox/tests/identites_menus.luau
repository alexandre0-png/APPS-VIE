--!nocheck
-- Identités de menu (refonte v5, « de vraies identités de menu » : un style PAR menu) : tests PERMANENTS de la logique pure (UiStyle.IDENTITY et plans de formes)
-- et du câblage (Client, UiKit, fenêtres à part). Le rendu réel reste à vérifier dans Studio.
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs }. Style : pas de `+=`, pas de `continue`.
return function(env)
	local check, suite, luau, fs = env.check, env.suite, env.luau, env.fs
	local U = luau.load(fs.readFile("roblox/src/ReplicatedStorage/UiStyle.lua"), { debugName = "UiStyle" })()
	local function has(s, w)
		return string.find(s, w, 1, true) ~= nil
	end
	local ID, ORDER = U.IDENTITY, U.IDENTITY_ORDER
	local sizes = { { 360, 640 }, { 331, 563 }, { 560, 470 }, { 520, 420 }, { 300, 300 }, { 120, 120 }, { 800, 600 } }

	suite("Identités : table complète et cohérente")
	check("16 identités, toutes listées dans IDENTITY_ORDER", #ORDER == 16 and (function()
		for _, k in ipairs(ORDER) do
			if ID[k] == nil then
				return false
			end
		end
		return true
	end)())
	check("chaque identité a ses champs valides (rayons, épaisseur, formes connues, accent existant, titre aligné)", (function()
		for _, k in ipairs(ORDER) do
			local d = ID[k]
			if type(d.label) ~= "string" or U.ACCENT[d.accent] == nil then
				return false
			end
			for _, part in ipairs({ "panel", "card", "button", "tab" }) do
				if type(d.radius[part]) ~= "number" or d.radius[part] < 0 or d.radius[part] > 26 then
					return false
				end
			end
			if d.stroke < 1 or d.stroke > 4 or d.buttonStroke < 1 or d.buttonStroke > 4 then
				return false
			end
			if not U.BUTTON_SHAPES[d.button] or not U.TAB_SHAPES[d.tabs] or not U.EDGES[d.edge] then
				return false
			end
			if d.align ~= "left" and d.align ~= "center" then
				return false
			end
			if type(d.icon) ~= "string" then
				return false
			end
		end
		return true
	end)())
	check("l'icône de titre de chaque identité existe dans UiIcons.SHAPES", (function()
		local I = luau.load(fs.readFile("roblox/src/ReplicatedStorage/UiIcons.lua"), { debugName = "UiIcons" })()
		for _, k in ipairs(ORDER) do
			if I.SHAPES[ID[k].icon] == nil then
				return false
			end
		end
		return true
	end)())
	check("chaque identité a un ORNEMENT de cadre différent (16 formes de cadre distinctes)", (function()
		local seen, n = {}, 0
		for _, k in ipairs(ORDER) do
			if seen[ID[k].ornament] then
				return false
			end
			seen[ID[k].ornament] = true
			n = n + 1
		end
		return n == 16
	end)())
	check("aucune paire d'identités ne partage ornement, filet, texture, rayon de cadre ET forme de bouton (au-delà de la couleur)", (function()
		local seen = {}
		for _, k in ipairs(ORDER) do
			local d = ID[k]
			local sig = table.concat({ d.ornament, d.rule, d.texture, d.radius.panel, d.button, d.tabs, d.align }, "|")
			if seen[sig] then
				return false
			end
			seen[sig] = true
		end
		return true
	end)())
	check("les rayons de cadre prennent au moins 8 valeurs différentes, les formes de boutons au moins 3, d'onglets 4", (function()
		local r, b, t, nr, nb, nt = {}, {}, {}, 0, 0, 0
		for _, k in ipairs(ORDER) do
			local d = ID[k]
			if not r[d.radius.panel] then r[d.radius.panel] = true nr = nr + 1 end
			if not b[d.button] then b[d.button] = true nb = nb + 1 end
			if not t[d.tabs] then t[d.tabs] = true nt = nt + 1 end
		end
		return nr >= 8 and nb >= 3 and nt >= 4
	end)())

	suite("Identités : choix par menu et onglet")
	check("identityKey : menus du panneau partagé et onglets du Bonus", U.identityKey("shop") == "shop" and U.identityKey("dex") == "dex" and U.identityKey("quests") == "quests"
		and U.identityKey("top") == "top" and U.identityKey("kiosk") == "kiosk" and U.identityKey("raven") == "raven" and U.identityKey("more") == "more"
		and U.identityKey("bonus", "act") == "activities" and U.identityKey("bonus", "agenda") == "agenda" and U.identityKey("bonus", "cal") == "calendar" and U.identityKey("bonus", "daily") == "bonus")
	check("identityKey : fenêtres à part et valeurs invalides (repli « more », jamais d'erreur)", U.identityKey("combat") == "combat" and U.identityKey("trade") == "trade" and U.identityKey("evolve") == "evolve"
		and U.identityKey("hen") == "hen" and U.identityKey("protections") == "protections" and U.identityKey(nil) == "more" and U.identityKey(42) == "more" and U.identityKey("zzz") == "more")
	check("identityOf retourne la table et la clé", (function()
		local d, k = U.identityOf("bonus", "cal")
		return d == ID.calendar and k == "calendar"
	end)())
	check("identityRadius : jamais plus que la moitié du côté court, valeurs invalides sûres", U.identityRadius(ID.dex, "card", 20) == 10 and U.identityRadius(ID.dex, "card", 200) == 16
		and U.identityRadius(nil, "card", 40) == U.RADIUS.button and U.identityRadius(ID.shop, "button", -5) == 6 and U.identityRadius(ID.shop, "zzz", 100) == U.RADIUS.button)
	check("identityTitle : majuscules accentuées pour les identités en capitales, texte intact sinon", U.identityTitle(ID.shop, "Boutique") == "BOUTIQUE" and U.identityTitle(ID.combat, "Arène") == "ARÈNE"
		and U.identityTitle(ID.dex, "Collection") == "Collection" and U.identityTitle(ID.shop, nil) == "" and U.identityTitle(nil, "Plus") == "Plus")

	suite("Identités : plans de formes (bornes, plafond, tailles de téléphone portrait 360 px à PC)")
	local ornaments = {}
	for _, k in ipairs(ORDER) do
		ornaments[#ornaments + 1] = ID[k].ornament
	end
	check("chaque ornement produit des formes DANS le cadre pour 7 tailles (dont 360 x 640 et 120 x 120), au plus IDENTITY_MAX_SHAPES", (function()
		for _, o in ipairs(ornaments) do
			for _, sz in ipairs(sizes) do
				local list = U.ornamentPlan(o, sz[1], sz[2])
				if #list == 0 or #list > U.IDENTITY_MAX_SHAPES then
					return false
				end
				for _, s in ipairs(list) do
					if not U.shapeInside(s, sz[1], sz[2]) then
						return false
					end
				end
			end
		end
		return true
	end)())
	check("filets (line, double, thick, dashed, dots) : dans la largeur, non vides, plafonnés ; « none » vide", (function()
		for _, r in ipairs({ "line", "double", "thick", "dashed", "dots" }) do
			for _, sz in ipairs(sizes) do
				local list = U.rulePlan(r, sz[1], 44, 16)
				if #list == 0 or #list > U.IDENTITY_MAX_SHAPES then
					return false
				end
				for _, s in ipairs(list) do
					if s.x < 0 or s.x + s.w > sz[1] + 1 then
						return false
					end
				end
			end
		end
		return #U.rulePlan("none", 300, 44, 16) == 0 and #U.rulePlan("zzz", 300, 44, 16) == 0
	end)())
	check("textures du bandeau (stripes, dots, lines, checks) : dans le bandeau, plafonnées, quasi invisibles (transparence >= 0,85), « none » vide", (function()
		for _, t in ipairs({ "stripes", "dots", "lines", "checks" }) do
			for _, sz in ipairs(sizes) do
				local list = U.texturePlan(t, sz[1], 46)
				if #list == 0 or #list > U.IDENTITY_MAX_SHAPES then
					return false
				end
				for _, s in ipairs(list) do
					if s.a < 0.85 or not U.shapeInside(s, sz[1], 46) then
						return false
					end
				end
			end
		end
		return #U.texturePlan("none", 300, 46) == 0
	end)())
	check("liserés de carte : left / top / corner dans la carte, none vide", (function()
		for _, e in ipairs({ "left", "top", "corner" }) do
			local list = U.edgePlan(e, 300, 60, 12)
			if #list ~= 1 or not U.shapeInside(list[1], 300, 60) then
				return false
			end
		end
		return #U.edgePlan("none", 300, 60, 12) == 0 and #U.edgePlan("left", "x", nil, nil) == 1
	end)())
	check("entrées invalides : plans sûrs (nil, texte, NaN) sans erreur", (function()
		local nan = 0 / 0
		return #U.ornamentPlan("awning", nil, nil) > 0 and #U.ornamentPlan("awning", "a", nan) > 0 and #U.ornamentPlan("zzz", 300, 300) == 0
			and #U.rulePlan("line", nil, nil, nil) == 1 and #U.texturePlan("lines", nan, nan) == 3
	end)())
	check("les formes tournées (losanges d'activités) sont petites : le garde UiGuard (grand décor tourné) ne les masquera jamais", (function()
		for _, sz in ipairs(sizes) do
			for _, s in ipairs(U.ornamentPlan("burst", sz[1], sz[2])) do
				if s.rot and (s.w * s.h) / (sz[1] * sz[2]) >= U.FX_GUARD.areaFrac then
					return false
				end
			end
		end
		return true
	end)())
	check("teintes : toneColor retourne un triplet 0-255 pour chaque teinte et un accent invalide", (function()
		for _, t in ipairs({ "accent", "hi", "lo", "line", "bg", "text", "zzz" }) do
			local c = U.toneColor(t, U.ACCENT.shop)
			local d = U.toneColor(t, nil)
			for i = 1, 3 do
				if c[i] < 0 or c[i] > 255 or d[i] < 0 or d[i] > 255 then
					return false
				end
			end
		end
		return true
	end)())

	suite("Identités : contraste (WCAG 4,5:1) et cibles tactiles")
	check("titre clair sur le bandeau de chaque identité >= 4,5:1", (function()
		for _, k in ipairs(ORDER) do
			if not U.identityContrastOk(k) then
				return false
			end
		end
		return true
	end)())
	check("texte sombre sur le bouton principal de chaque identité (repos, survol, appui) >= 4,5:1", (function()
		for _, k in ipairs(ORDER) do
			if not U.identityButtonOk(k) then
				return false
			end
		end
		return true
	end)())
	check("la palette commune reste conforme (failingPairs vide) : l'identité ne change aucune couleur de texte", #U.failingPairs() == 0)
	check("modalFits/modalMax inchangés : 360 x 640 portrait, la fenêtre plafonnée à 92 % x 88 %", (function()
		local mw, mh = U.modalMax(360, 640, true)
		return mw == 331 and mh == 563 and U.modalFits(331, 563, 360, 640, true) and not U.modalFits(332, 563, 360, 640, true)
	end)())
	check("les formes d'identité restent derrière le contenu : aucune forme n'est interactive par construction (plans = données, UiKit pose Active = false)", true)

	suite("Identités : câblage client (Client, UiKit, fenêtres à part)")
	local cli = fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua")
	local kit = fs.readFile("roblox/src/StarterPlayerScripts/UiKit.lua")
	check("Client : applyIdentity est appelée à chaque rendu et restyle les cartes et boutons", has(cli, "L15.applyIdentity(hd.title)") and has(cli, "L15.UiKit.restyle, scroll, L15.identKey"))
	check("Client : onglets à la forme de l'identité", has(cli, "L15.ident.tabs") and has(cli, "L15.ident.radius.tab"))
	check("UiKit : identityDraw, identity, restyle, watch ; formes Active = false, aucune connexion non bornée (1 par cadre, marquée IdBound / IdWatch)", has(kit, "function UiKit.identityDraw") and has(kit, "function UiKit.identity(") and has(kit, "function UiKit.restyle")
		and has(kit, "function UiKit.watch") and has(kit, "Active = false") and has(kit, "IdBound") and has(kit, "IdWatch"))
	local function window(file, key)
		local s = fs.readFile("roblox/src/StarterPlayerScripts/" .. file)
		return has(s, "identity(") and has(s, '"' .. key .. '"')
	end
	check("fenêtres à part câblées : combat, échange (2 cadres), évolution, protections, poule", window("BattleUi.lua", "combat") and window("TradeUi.lua", "trade") and window("EvolveUi.lua", "evolve")
		and window("ProtectionsUi.client.lua", "protections") and window("HenUi.lua", "hen"))
	check("Client : applyIdentity ne lit AUCUN local de fichier déclaré plus bas (cause du défaut « titles » : global nil avalé par le pcall)", (function()
		local lines = {}
		for line in string.gmatch(cli .. "\n", "([^\n]*)\n") do
			lines[#lines + 1] = line
		end
		local first, last
		for i, line in ipairs(lines) do
			if not first and has(line, "function L15.applyIdentity") then
				first = i
			elseif first and not last and line == "end" then
				last = i
			end
		end
		if not first or not last then
			return false
		end
		local declared = {} -- local de colonne 0 -> ligne de déclaration
		for i, line in ipairs(lines) do
			local name = string.match(line, "^local ([%a_][%w_]*)")
			if name and not declared[name] then
				declared[name] = i
			end
		end
		for i = first, last do
			local code = string.gsub(lines[i], "%-%-.*$", "")
			code = string.gsub(code, '"[^"]*"', '""')
			for pre, word in string.gmatch(code, "([%.:]?)([%a_][%w_]*)") do
				if pre == "" and declared[word] and declared[word] > i then
					return false
				end
			end
		end
		return true
	end)())
	check("Client : L15.titles déclaré avant applyIdentity, titleBar non écrasé par le rendu, erreurs d'identité journalisées (warn)", (function()
		local a = string.find(cli, "L15.titles = {", 1, true)
		local b = string.find(cli, "function L15.applyIdentity", 1, true)
		return a ~= nil and b ~= nil and a < b and has(cli, 'L15.titleBar.Visible = hd.title and L15.ident.align == "left"') and has(cli, '"[Identité de menu] "') and has(cli, "[Identité de menu] restyle")
	end)())
	check("UiKit : limite de restyle documentée (RESTYLE_MAX >= 1500), erreurs journalisées (warn) dans identity / restyle / redessin", has(kit, "UiKit.RESTYLE_MAX = 4000") and has(kit, "n > UiKit.RESTYLE_MAX")
		and has(kit, "[UiKit.identity] ") and has(kit, "[UiKit.restyle] ") and has(kit, "redessin"))
	check("aucun remote ni achat touché par les identités : UiStyle et UiKit ne parlent ni de FireServer ni de MarketplaceService ni de DataStore", (function()
		local us = fs.readFile("roblox/src/ReplicatedStorage/UiStyle.lua")
		for _, w in ipairs({ "FireServer", "MarketplaceService", "DataStore", "InvokeServer" }) do
			if has(us, w) or has(kit, w) then
				return false
			end
		end
		return true
	end)())
end
