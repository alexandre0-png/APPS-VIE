--!nocheck
-- Retours Studio n° 4 (interface) : icônes DESSINÉES à la place des « cubes de couleur » (UiIcons / UiKit), unités en mots à la place de « 🪙 ⚔️ 🪶 📜 »,
-- onglet « Améliorer » en cartes (ShopView.upgradeCard), cartes compactes des pets (PetCards), œufs de la boutique au rendu du carrousel, parcours
-- d'achat de bout en bout dans le runtime factice (client + serveur réels) : amélioration achetée, refusée (pièces), MAX, œuf acheté, pet suivi.
-- Mesuré hors de Roblox : le rendu réel (tailles, ViewportFrame, polices) reste à vérifier dans Studio.
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime }. Style : pas de `+=`, pas de `continue`.
return function(env)
	local check, suite, luau, fs = env.check, env.suite, env.luau, env.fs
	local C3 = { Color3 = {
		fromRGB = function(r, g, b)
			return { R = r / 255, G = g / 255, B = b / 255 }
		end,
	} }
	local Config = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Config.lua"), { debugName = "Config", environment = C3 })()
	local U = luau.load(fs.readFile("roblox/src/ReplicatedStorage/UiStyle.lua"), { debugName = "UiStyle" })()
	local I = luau.load(fs.readFile("roblox/src/ReplicatedStorage/UiIcons.lua"), { debugName = "UiIcons" })()
	local V = luau.load(fs.readFile("roblox/src/ReplicatedStorage/ShopView.lua"), { debugName = "ShopView" })()
	local PC = luau.load(fs.readFile("roblox/src/ReplicatedStorage/PetCards.lua"), { debugName = "PetCards" })()
	local T = {}
	T.cli = fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua")
	local function has(s, w)
		return string.find(s, w, 1, true) ~= nil
	end

	---------------------------------------------------------------- 1. Icônes dessinées (UiIcons, pur)
	suite("Retours 4 : icônes dessinées (UiIcons) à la place des cases de couleur vides")
	local probs = I.problems()
	T.probs = table.concat(probs, " ; ")
	check("UiIcons.problems() vide : formes dans le carré unité, couleurs connues, correspondances valides" .. (#probs == 0 and "" or " : " .. T.probs), #probs == 0)
	T.nShapes = 0
	for _ in pairs(I.SHAPES) do
		T.nShapes = T.nShapes + 1
	end
	check("Au moins 70 icônes dessinées (" .. T.nShapes .. ")", T.nShapes >= 70)
	-- chaque emoji du code du client (hors glyphes sûrs du garde) a une icône dessinée : plus aucune case vide quand il sert d'icône
	T.missing, T.seen = {}, {}
	for _, cp in utf8.codes(T.cli) do
		if cp >= 0x2600 and not T.seen[cp] then -- emojis (les signes de texte « → ≈ ① » sont traités par le garde-glyphes, ils ne servent pas d'icône)
			T.seen[cp] = true
			local ch = utf8.char(cp)
			if U.badGlyph(ch) and I.GLYPH[cp] == nil and cp ~= 0xFE0F and cp ~= 0x200D and #T.missing < 6 then
				T.missing[#T.missing + 1] = string.format("U+%X", cp)
			end
		end
	end
	check("Chaque emoji du client a son icône dessinée" .. (#T.missing == 0 and "" or " : manquent " .. table.concat(T.missing, " ")), #T.missing == 0)
	local k1, t1 = I.fromGlyph("🪙")
	local k2, rest = I.leading("🐔 La Mère Poule t'attend")
	local k3, _, tier3 = I.forRow("egg_r7", nil)
	local k4 = I.forRow("r_calendrier", "")
	check(
		"Correspondances : 🪙 -> médaille, note « 🐔 … » -> poule + texte, egg_r7 -> œuf de rareté 7, r_calendrier -> calendrier",
		k1 == "coin" and t1 == nil and k2 == "hen" and rest == "La Mère Poule t'attend" and k3 == "egg" and tier3 == 7 and k4 == "calendar"
	)
	check("Texte sans emoji : aucune icône (le texte reste)", I.fromGlyph("Vendre") == nil and select(1, I.leading("Bonjour")) == nil)
	T.eggOk = true
	for t = 1, #Config.TIERS do
		local art = I.eggArt(Config.eggLook(t), Config.TIERS[t].color)
		if type(art) ~= "table" or #art < 4 then
			T.eggOk = false
		else
			for _, p in ipairs(art) do
				local bb = I.bounds(p)
				if type(p.rgb) ~= "table" or bb[1] < -0.05 or bb[2] < -0.05 or bb[3] > 1.05 or bb[4] > 1.05 then
					T.eggOk = false
				end
			end
		end
	end
	check("Œuf de boutique : motif 2D fidèle (couleur, détails, emblème) pour les " .. #Config.TIERS .. " raretés, dans le cadre", T.eggOk)
	T.upOk = true
	for _, u in ipairs(Config.UPGRADES) do
		local m = I.UPGRADE[u.key]
		if not m or not I.SHAPES[m.icon] or type(m.accent) ~= "table" then
			T.upOk = false
		end
	end
	check("Chaque amélioration (" .. #Config.UPGRADES .. ") a une icône dessinée et une couleur d'accent", T.upOk)

	---------------------------------------------------------------- 2. Unités en mots (garde-glyphes)
	suite("Retours 4 : « 🪙 ⚔️ 🪶 📜 » deviennent des mots, plus de nombres orphelins")
	local cases = {
		{ "🪙 Pièces", "Pièces" },
		{ "Acheter : 500 🪙", "Acheter : 500 pièces" },
		{ "📜 +2 · 🪶 +3 · ⚔️ +1", "+2 parchemins · +3 plumes · +1 jetons" },
		{ "Il te faut 🪙 500.", "Il te faut 500 pièces." },
		{ "🪙 5 min de revenus", "5 min de revenus" },
		{ "Rareté ▼", "Rareté" },
	}
	for _, c in ipairs(cases) do
		local got = U.safeText(c[1])
		check("« " .. c[1] .. " » -> « " .. c[2] .. " » (obtenu « " .. tostring(got) .. " »)", got == c[2])
	end
	check("Texte déjà sûr inchangé", U.safeText("Vendre 25") == "Vendre 25" and U.safeText("Niv. 3/8") == "Niv. 3/8")

	---------------------------------------------------------------- 3. Cartes d'amélioration (ShopView.upgradeCard, pur)
	suite("Retours 4 : cartes d'amélioration (états achat / pièces insuffisantes / MAX)")
	local u1 = Config.UPGRADES[1]
	local c0 = u1.cost(0)
	local mBuy = V.upgradeCard(u1, 0, c0 + 5, Config.fmt)
	local mPoor = V.upgradeCard(u1, 0, c0 - 1, Config.fmt)
	local mMax = V.upgradeCard(u1, u1.max, 1e30, Config.fmt)
	check(
		"Achat possible : état « buy », coût = Config, niveau « Niv. 0/" .. u1.max .. " », pas d'emoji",
		mBuy.state == "buy" and mBuy.cost == c0 and mBuy.levelText == "Niv. 0/" .. u1.max and not U.badGlyph(mBuy.btn .. mBuy.levelText .. mBuy.title)
	)
	check("Pièces insuffisantes : état « poor », « Il manque 1 »", mPoor.state == "poor" and mPoor.missing == "Il manque " .. Config.fmt(1))
	check("Niveau maximum : « MAX », aucun coût, barre pleine", mMax.state == "max" and mMax.btn == "MAX" and mMax.cost == nil and mMax.frac == 1)
	check(
		"Entrées absurdes : niveau négatif ramené à 0, niveau énorme borné au max, sans erreur",
		V.upgradeCard(u1, -5, 0, Config.fmt).level == 0 and V.upgradeCard(u1, 1e9, 0, Config.fmt).state == "max" and pcall(V.upgradeCard, {}, nil, nil, nil)
	)
	T.allOk = true
	for _, u in ipairs(Config.UPGRADES) do
		for _, l in ipairs({ 0, math.floor(u.max / 2), u.max }) do
			local m = V.upgradeCard(u, l, 0, Config.fmt)
			if U.len(m.title) > 22 or U.badGlyph(U.safeText(m.desc or "")) or (m.state ~= "max" and type(m.cost) ~= "number") then
				T.allOk = false
				T.upBad = T.upBad or (u.key .. " " .. l .. " : " .. tostring(m.title) .. " / " .. tostring(m.desc))
			end
		end
	end
	check("Toutes les améliorations : titre <= 22, description sans glyphe interdit (après le garde), coût numérique tant que non MAX" .. (T.upBad and (" : " .. T.upBad) or ""), T.allOk)

	---------------------------------------------------------------- 4. Cartes de pets (PetCards, pur)
	suite("Retours 4 : cartes compactes des pets (tri, revenu, rareté, suiveur)")
	local slots = { { k = "p", p = 1, s = 1, m = 1 }, { k = "e", t = 2 }, { k = "p", p = #Config.PETS, s = 1, m = 1 }, false, { k = "p", p = 2, s = 1, m = 1 } }
	local ctx = {
		Config = Config,
		fmt = Config.fmt,
		iconKey = function()
			return nil
		end,
		odds = function()
			return "—"
		end,
	}
	local byInc = PC.build(ctx, slots, 5, { 3 }, 1, "inc")
	local byTier = PC.build(ctx, slots, 5, { 3 }, 1, "tier")
	local bySlot = PC.build(ctx, slots, 5, {}, 1, "slot")
	check("3 pets (œuf et case vide ignorés), triés par revenu décroissant", #byInc == 3 and byInc[1].inc >= byInc[2].inc and byInc[2].inc >= byInc[3].inc)
	check(
		"Tri par rareté : rareté décroissante ; par emplacement : 1, 3, 5",
		byTier[1].tier >= byTier[2].tier and byTier[2].tier >= byTier[3].tier and bySlot[1].slot == 1 and bySlot[2].slot == 3 and bySlot[3].slot == 5
	)
	T.eq = nil
	for _, c in ipairs(byInc) do
		if c.slot == 3 then
			T.eq = c
		end
	end
	check(
		"Suiveur marqué, barre de production relative (meilleur = 1), « Vendre N », nom <= " .. PC.CARD.nameMax,
		T.eq and T.eq.equipped == true and byInc[1].frac == 1 and has(byInc[1].sellText, "Vendre ") and U.len(byInc[1].name) <= PC.CARD.nameMax + 1
	)
	check(
		"Tri inconnu -> Revenu ; entrées absurdes sans erreur",
		PC.validSort("??") == "inc" and #PC.build(ctx, nil, 5, nil, nil, nil) == 0 and pcall(PC.build, ctx, { { k = "p", p = 99999 } }, 1, nil, 0 / 0, "tier")
	)

	---------------------------------------------------------------- 5. Sources
	suite("Retours 4 : sources du client et de la place")
	local bp = fs.readFile("roblox/tools/build_place.py")
	check(
		"Place : UiKit (client), UiIcons et PetCards (Shared) déclarés dans build_place.py",
		has(bp, '"UiKit", read("StarterPlayerScripts/UiKit.lua")') and has(bp, '("UiIcons", "UiIcons.lua")') and has(bp, '("PetCards", "PetCards.lua")')
	)
	check(
		"Client : icône de ligne dessinée (addRow), note avec icône, repli dessiné de toute icône d'image",
		has(T.cli, "elseif L15.drawRowIcon(ic, o, 34) then") and has(T.cli, 'name = "NoteIcon"') and has(T.cli, "pcall(L10.drawnFallback, label, key)")
	)
	check(
		"Client : plus de « 🪙 » devant les coûts d'amélioration ni d'emoji dans les onglets",
		not has(T.cli, '("🪙 " .. fmt(u.cost(l)))') and not has(T.cli, '"🥚 Œufs"') and not has(T.cli, '"🎯 Quotidiennes"') and not has(T.cli, '" ▼" or " ▲"')
	)
	check("Client : œufs du carrousel de la boutique rendus par UiKit.egg (modèle du monde + motif fidèle)", has(T.cli, "L15.UiKit.egg(f, tierIdx"))
	check("Client : l'achat d'amélioration passe toujours par RAction « buyUp » (le serveur revérifie)", has(T.cli, 'RAction:FireServer("buyUp", u.key)'))
	local kit = fs.readFile("roblox/src/StarterPlayerScripts/UiKit.lua")
	check("UiKit : le modèle du carrousel est COPIÉ (jamais déplacé) et nettoyé (liste blanche de classes)", has(kit, "local clone = src:Clone()") and has(kit, "UiKit.KEEP_IN_VIEWPORT"))

	---------------------------------------------------------------- 6. Bout en bout : client + serveur réels dans le runtime factice
	suite("Retours 4 : parcours d'achat de bout en bout (amélioration, refus, MAX, œuf, pet suivi) et glyphes sûrs")
	if not env.newRuntime then
		return
	end
	local R = env.newRuntime({ fs = fs, luau = luau, placeId = Config.Game.Places.game })
	if not R then
		return
	end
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
	local hooks = R.require(R.services.ServerScriptService:FindFirstChild("Builder")).lot7Hooks
	local RAction = R.services.ReplicatedStorage:FindFirstChild("Remotes"):FindFirstChild("Action")
	local p = R.addPlayer("Retours4", 27401, { from = "hub", partyId = "R4", size = 1, late = false })
	R.setLocalPlayer(p)
	R.step(2)
	R.task.spawn(function()
		R.runScript(client.Client)
	end)
	R.step(4)
	local function errs()
		return #R.errors == 0 and "" or (" : " .. tostring(R.errors[1]))
	end
	local function named(n, root)
		if root then
			return root:FindFirstChild(n, true)
		end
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
	local function textHas(frag)
		for _, o in ipairs(R.all) do
			local t = rawget(o, "__props").Text
			if type(t) == "string" and o.Parent ~= nil and string.find(t, frag, 1, true) then
				return true
			end
		end
		return false
	end
	local function notified(frag, from)
		for i = #R.fired, from or 1, -1 do
			local f = R.fired[i]
			if f[1] == "Notify" and f[2] == p and type(f[3]) == "string" and string.find(f[3], frag, 1, true) then
				return true
			end
		end
		return false
	end
	local function click(btn)
		R.now = R.now + 1.1 -- anti-rafale du serveur (par action)
		R.fire(btn, "Activated")
		R.step(1.5) -- réponse du serveur + rendu différé (renderSoon)
	end
	local function sync()
		R.now = R.now + 1.1
		R.fire(RAction, "OnServerEvent", p, "sync")
		R.step(1.5)
	end
	local s = hooks.session(p)
	check("Session serveur prête" .. errs(), s ~= nil and type(s.data) == "table" and #R.errors == 0)
	if not s then
		return
	end
	local d = s.data
	local up = cfgR.UPGRADES[1]
	-- 6a. ouverture de la boutique, onglet Améliorer : une carte par amélioration
	R.actions.ChipeShop(nil, R.env.Enum.UserInputState.Begin)
	R.step(1)
	R.fire(withText("Améliorer"), "Activated")
	R.step(1)
	T.cards = 0
	for _, u in ipairs(cfgR.UPGRADES) do
		if named("Up_" .. u.key) then
			T.cards = T.cards + 1
		end
	end
	check(
		"Onglet Améliorer : " .. T.cards .. "/" .. #cfgR.UPGRADES .. " cartes (icône dessinée, niveau, barre, bouton)" .. errs(),
		T.cards == #cfgR.UPGRADES and named("UpIcon") ~= nil and named("UpBar") ~= nil and #R.errors == 0
	)
	-- 6b. achat réussi : niveau +1, pièces débitées, retour visible « Nom : niveau 1 », carte rafraîchie « Niv. 1/… »
	local lv0 = d.up[up.key] or 0
	local cost = up.cost(lv0)
	d.coins = cost + 1000
	sync()
	local card = named("Up_" .. up.key)
	local buy = card and named("UpBuy", card)
	check(
		"Bouton d'achat : médaille dessinée + montant (« " .. tostring(buy and rawget(buy, "__props").Text) .. " »)",
		buy ~= nil and named("CoinMedal", buy) ~= nil and rawget(buy, "__props").Text == cfgR.fmt(cost)
	)
	T.before = d.coins
	if buy then
		click(buy)
	end
	T.spent = T.before - d.coins -- le revenu passif continue pendant le pas de temps : la dépense est au plus le coût
	check(
		"Achat : niveau " .. lv0 .. " -> " .. tostring(d.up[up.key]) .. ", pièces débitées (" .. cfgR.fmt(T.spent) .. " pour un coût de " .. cfgR.fmt(cost) .. ")" .. errs(),
		d.up[up.key] == lv0 + 1 and T.spent <= cost and T.spent > cost * 0.5 and #R.errors == 0
	)
	T.cardOk = textHas("Niv. " .. (lv0 + 1) .. "/" .. up.max)
	T.toastOk = false
	for _ = 1, 16 do -- une notification à la fois (file commune) : celle de l'achat peut attendre la fin d'un message d'accueil
		if textHas(up.name .. " : niveau " .. (lv0 + 1)) then
			T.toastOk = true
			break
		end
		R.step(0.5)
	end
	check(
		"Retour visible : toast « "
			.. up.name
			.. " : niveau "
			.. (lv0 + 1)
			.. " » ("
			.. tostring(T.toastOk)
			.. ") et carte « Niv. "
			.. (lv0 + 1)
			.. "/"
			.. up.max
			.. " » ("
			.. tostring(T.cardOk)
			.. ")",
		T.toastOk and T.cardOk
	)
	-- 6c. pièces insuffisantes : bouton gris + « Il manque N », clic refusé par le serveur avec message, rien ne change
	d.coins = 0
	sync()
	card = named("Up_" .. up.key)
	buy = card and named("UpBuy", card)
	local miss = card and named("UpMissing", card)
	check("Pièces insuffisantes : « Il manque … » visible", miss ~= nil and rawget(miss, "__props").Visible == true and has(tostring(rawget(miss, "__props").Text), "Il manque"))
	local f0 = #R.fired + 1
	if buy then
		click(buy)
	end
	check("Clic sans pièces : refus du serveur affiché (« Pas assez de pièces »), niveau inchangé" .. errs(), notified("Pas assez de pièces", f0) and d.up[up.key] == lv0 + 1 and #R.errors == 0)
	-- 6d. niveau maximum : bouton « MAX », aucune médaille
	d.up[up.key] = up.max
	d.coins = 1e15
	sync()
	card = named("Up_" .. up.key)
	buy = card and named("UpBuy", card)
	check("Niveau maximum : bouton « MAX » sans médaille", buy ~= nil and rawget(buy, "__props").Text == "MAX" and named("CoinMedal", buy) == nil)
	-- 6e. œufs : carrousel dessiné, achat d'un œuf -> un emplacement de la base occupé
	R.fire(withText("Œufs"), "Activated")
	R.step(1)
	check("Onglet Œufs : œufs dessinés (EggArt) dans le carrousel" .. errs(), named("EggArt") ~= nil and #R.errors == 0)
	T.eggsBefore = 0
	for i = 1, cfgR.SLOTS_MAX do
		if d.slots[i] and d.slots[i].k == "e" then
			T.eggsBefore = T.eggsBefore + 1
		end
	end
	local eggBuy = nil
	for _, o in ipairs(R.all) do
		local t = rawget(o, "__props").Text
		if o.Parent ~= nil and o.ClassName == "TextButton" and type(t) == "string" and string.sub(t, 1, 8) == "Acheter " then
			eggBuy = o
		end
	end
	if eggBuy then
		click(eggBuy)
	end
	T.eggsAfter = 0
	for i = 1, cfgR.SLOTS_MAX do
		if d.slots[i] and d.slots[i].k == "e" then
			T.eggsAfter = T.eggsAfter + 1
		end
	end
	check("Achat d'œuf depuis la boutique : " .. T.eggsBefore .. " -> " .. T.eggsAfter .. " œuf(s) dans la base" .. errs(), eggBuy ~= nil and T.eggsAfter == T.eggsBefore + 1 and #R.errors == 0)
	-- 6f. Collection > Pets : cartes compactes, bouton patte -> le pet suit le joueur
	local free = nil
	for i = 1, (s.data.slotsN or 0) + 50 do
		if not free and i <= cfgR.SLOTS_MAX and not d.slots[i] then
			free = i
		end
	end
	if free then
		d.slots[free] = { k = "p", p = 1, s = 1, m = 1 }
	end
	sync()
	local navDex = named("Nav_dex")
	if navDex then
		R.fire(navDex, "Activated")
		R.step(1)
	end
	if withText("Pets") then
		R.fire(withText("Pets"), "Activated")
		R.step(1)
	end
	local petCard = free and named("Pet_" .. free)
	check("Collection > Pets : grille de cartes (PetGrid), tri (Revenu / Rareté / Emplacement)" .. errs(), named("PetGrid") ~= nil and petCard ~= nil and named("Sort_tier") ~= nil and #R.errors == 0)
	local follow = petCard and named("PetFollow", petCard)
	if follow then
		click(follow)
	end
	T.follows = false
	for _, v in ipairs(d.equip or {}) do
		if v == free then
			T.follows = true
		end
	end
	check("Bouton patte : le pet suit le joueur (serveur), carte marquée « te suit »" .. errs(), T.follows and textHas("te suit") and #R.errors == 0)
	-- 6g. garde-glyphes sur tout PlayerGui : plus aucun glyphe hors liste sûre
	local pg = p:FindFirstChild("PlayerGui")
	U.guardGlyphs(pg)
	T.badUi = {}
	for _, o in ipairs(pg:GetDescendants()) do
		local t = rawget(o, "__props").Text
		if (o.ClassName == "TextLabel" or o.ClassName == "TextButton") and type(t) == "string" and U.badGlyph(t) and #T.badUi < 4 then
			T.badUi[#T.badUi + 1] = t
		end
	end
	check("Glyphes sûrs sur tout l'écran après le parcours" .. (#T.badUi == 0 and "" or " : " .. table.concat(T.badUi, " | ")), #T.badUi == 0)
end
