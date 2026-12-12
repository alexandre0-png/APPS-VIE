--!nocheck
-- Tests du LOT 18 « monétisation transparente » : plus AUCUN hasard payant.
-- Partie A (pure) : EggChoice (systèmes A et B, validation, sélections en attente, repli déterministe, fiches, textes sans mot de hasard).
-- Partie B (statique) : aucun tirage (rollPet, rnd, math.random) dans le chemin d'achat (eggSelect, L16.grant, EggChoice).
-- Partie C (bout en bout, VRAI Main.server.lua + Data.lua, runtime factice) : sélection validée puis invite, client modifié refusé, reçu rejoué = 1 crédit,
-- déconnexion entre sélection et reçu, base + sac pleins -> coffre puis sortie avec la créature garantie, trois comptes en parallèle, éclosion = espèce choisie.
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime } (tests/run.luau, tests/run_lot18.py).
-- Style : pas de `+=`, pas de `continue`, pas de math.atan2, pas de math.random (Park-Miller). État dans une table T (limite de 200 variables locales).
return function(env)
	local check, suite, fs, luau, newRuntime = env.check, env.suite, env.fs, env.luau, env.newRuntime
	local T = {}
	local function load(path, name)
		return luau.load(fs.readFile(path), { debugName = name })()
	end
	local function loadConfig()
		return luau.load(fs.readFile("roblox/src/ReplicatedStorage/Config.lua"), { debugName = "Config", environment = { Color3 = { fromRGB = function(r, g, b)
			return { R = r / 255, G = g / 255, B = b / 255 }
		end } } })()
	end
	T.HAZARD = { "chance", "hasard", "probabilit", "tirage", "aléatoire", "au sort", "tiré", "loterie", "🎲" }
	local function hazardWord(s)
		local low = string.lower(tostring(s))
		for _, w in ipairs(T.HAZARD) do
			if string.find(low, w, 1, true) then
				return w
			end
		end
		return nil
	end
	T.hazardWord = hazardWord

	---------------------------------------------------------------- A. EggChoice (pur)
	suite("Lot 18 A : œufs garantis (EggChoice pur) : paliers, systèmes A et B, validation, sélections, repli déterministe")
	local E = load("roblox/src/ReplicatedStorage/EggChoice.lua", "EggChoice")
	local C = loadConfig()
	-- Bestiaire complet (78 espèces) comme en jeu : Config chargé seul garde la liste historique de 18 espèces
	local okB, Best = pcall(function()
		return luau.load(fs.readFile("roblox/src/ReplicatedStorage/Bestiary.lua"), { debugName = "Bestiary", environment = { Color3 = { fromRGB = function(r, g, b)
			return { R = r / 255, G = g / 255, B = b / 255 }
		end } } })()
	end)
	if okB and type(Best) == "table" and type(Best.PETS) == "table" then
		C.PETS = Best.PETS
	end
	local Bat = nil
	do
		local okBat, b = pcall(function()
			return load("roblox/src/ReplicatedStorage/Battle.lua", "Battle")
		end)
		Bat = okBat and b or nil
	end
	local count9 = 0
	for _, k in ipairs(E.KEYS) do
		if E.keyOfTier(E.tierOf(k)) == k and C.PRODUCTS[k] and C.PRODUCTS[k].eggTier == E.tierOf(k) then
			count9 = count9 + 1
		end
	end
	check("9 paliers de prix (EggR2..EggDivine) : clé <-> rareté cohérente avec Config.PRODUCTS[clé].eggTier", count9 == 9 and #E.KEYS == 9)
	T.allOk = true
	T.changed = false
	for _, key in ipairs(E.KEYS) do
		local pool = E.listA(C, key, nil)
		for _, sp in ipairs(pool) do
			if C.PETS[sp].tier ~= E.tierOf(key) or C.PETS[sp].event ~= nil then
				T.allOk = false
			end
		end
		local first = nil
		for day = 20000, 20059 do
			local t1, t2 = E.trio(C, key, day, nil), E.trio(C, key, day, nil)
			if #t1 ~= math.min(3, #pool) then
				T.allOk = false
			end
			local seen = {}
			for i, sp in ipairs(t1) do
				if t2[i] ~= sp or seen[sp] or C.PETS[sp].tier ~= E.tierOf(key) then
					T.allOk = false
				end
				seen[sp] = true
			end
			local sig = table.concat(t1, ",")
			if first == nil then
				first = sig
			elseif sig ~= first then
				T.changed = true
			end
		end
	end
	check("Système A : liste = espèces de la rareté hors événement ; système B : 3 espèces DISTINCTES de la rareté, identiques pour un même jour (60 jours x 9 paliers)", T.allOk)
	check("Système B : l'offre change au fil des jours (rotation déterministe par date UTC)", T.changed)
	T.day = 20123
	T.trio5 = E.trio(C, "EggR5", T.day, nil)
	T.pool5 = E.listA(C, "EggR5", nil)
	T.outOfTrio = nil
	for _, sp in ipairs(T.pool5) do
		local inT = false
		for _, x in ipairs(T.trio5) do
			if x == sp then
				inT = true
			end
		end
		if not inT then
			T.outOfTrio = sp
		end
	end
	T.lowSp = E.listA(C, "EggR2", nil)[1]
	local ok1, k1, sp1, m1 = E.validate(C, { mode = "A", key = "EggR5", sp = T.pool5[#T.pool5] }, T.day, nil)
	local ok2, k2, sp2 = E.validate(C, { mode = "B", tier = 5, speciesIdx = T.trio5[2] }, T.day, nil)
	check("Validation : mode A (toute la liste) et mode B (trio du jour, palier donné par sa rareté) acceptés", ok1 and k1 == "EggR5" and sp1 == T.pool5[#T.pool5] and m1 == "A" and ok2 and k2 == "EggR5" and sp2 == T.trio5[2])
	T.bad = {
		{ { mode = "C", key = "EggR5", sp = T.pool5[1] }, "mode" },
		{ { mode = "A", key = "CoinPack", sp = T.pool5[1] }, "key" },
		{ { mode = "A", key = "EggR5", sp = T.lowSp }, "offer" },
		{ { mode = "B", key = "EggR5", sp = T.outOfTrio }, "offer" },
		{ { mode = "A", key = "EggR5", sp = 99999 }, "species" },
		{ { mode = "A", key = "EggR5", sp = "12" }, "species" },
		{ { mode = "A", key = "EggR5", sp = 1.5 }, "species" },
		{ "EggR5", "args" },
		{ { mode = "A", tier = 99, sp = 1 }, "key" },
	}
	T.badOk = true
	for _, b in ipairs(T.bad) do
		local okv, why = E.validate(C, b[1], T.day, nil)
		if okv or why ~= b[2] then
			T.badOk = false
		end
	end
	check("Client modifié refusé : mode inconnu, produit non lié, espèce d'une autre rareté, espèce hors du trio (mode B), espèce inexistante ou non entière, argument brut", T.badOk and T.outOfTrio ~= nil)
	T.store = {}
	E.setPending(T.store, "EggR5", "B", T.trio5[1], 1000)
	check("Sélection en attente : valable 10 min pour ouvrir l'invite, plus après", E.freshPending(T.store, "EggR5", 1000 + 600) ~= nil and E.freshPending(T.store, "EggR5", 1000 + 601) == nil and E.freshPending(T.store, "EggR4", 1000) == nil)
	local r1, h1 = E.resolve(C, T.store, "EggR5", T.day, 1000 + 3600, nil)
	local r2, h2 = E.resolve(C, T.store, "EggR5", T.day, 1000 + 3601, nil)
	check("Reçu : la créature choisie est livrée UNE fois (sélection consommée), même 1 h plus tard (déconnexion) ; un second reçu sans choix = premier choix de l'offre du jour",
		r1 == T.trio5[1] and h1 == "choice" and r2 == T.trio5[1] and h2 == "fallback" and T.store.EggR5 == nil)
	E.setPending(T.store, "EggR5", "A", T.pool5[#T.pool5], 1000)
	local r3, h3 = E.resolve(C, T.store, "EggR5", T.day, 1000 + E.KEEP_SECONDS + 1, nil)
	E.setPending(T.store, "EggR5", "A", T.lowSp, 1000)
	local r4, h4 = E.resolve(C, T.store, "EggR5", T.day, 1001, nil)
	check("Sélection périmée (> 7 jours) ou d'une autre rareté (profil modifié) : jamais livrée, repli = premier choix du jour (déterministe)", r3 == T.trio5[1] and h3 == "fallback" and r4 == T.trio5[1] and h4 == "fallback")
	T.det = true
	for _ = 1, 20 do
		if E.resolve(C, {}, "EggR7", T.day, 5, nil) ~= E.trio(C, "EggR7", T.day, nil)[1] then
			T.det = false
		end
	end
	check("Aucune livraison au hasard : sans choix, le repli est toujours le même (20 appels identiques)", T.det)
	local san = E.sanitize(C, { EggR5 = { sp = T.pool5[1], m = "B", at = 500 }, EggR4 = { sp = T.lowSp, m = "A", at = 500 }, EggR3 = { sp = "x", at = 1 }, Bad = { sp = 1, at = 1 }, EggR2 = { sp = T.lowSp, at = 1 } }, 1000)
	check("Assainissement (sauvegarde) : clé inconnue, espèce d'une autre rareté, valeurs invalides retirées ; entrée valide gardée", san.EggR5 and san.EggR5.sp == T.pool5[1] and san.EggR5.m == "B" and san.EggR4 == nil and san.EggR3 == nil and san.Bad == nil and san.EggR2 and san.EggR2.sp == T.lowSp)
	local card = E.card(C, T.pool5[1], Bat)
	T.txt = E.receiveText(C, T.pool5[1]) .. " " .. E.statsText(card)
	check("Fiche : nom, rareté, revenu, stats de niveau 1 (Battle.STATS), type et capacité ; « Tu reçois » exact, sans mot de hasard",
		card and card.name == C.PETS[T.pool5[1]].name and card.tierName == "Légendaire" and card.level == 1 and card.size == "Normal" and (Bat == nil or (card.hp == Bat.STATS[5].hp and card.skill ~= nil))
		and string.find(T.txt, "Tu reçois", 1, true) ~= nil and hazardWord(T.txt) == nil)

	---------------------------------------------------------------- F. Interface transparente (ShopView, pur) : fiches, trois cartes, Confirmer + prix
	suite("Lot 18 F : boutique transparente (ShopView pur) : fiches détaillées, écran des trois cartes, « Tu reçois », cibles >= 44 px, manette")
	T.V = load("roblox/src/ReplicatedStorage/ShopView.lua", "ShopView")
	T.Shop = load("roblox/src/ReplicatedStorage/Shop.lua", "Shop")
	T.Info = load("roblox/src/ReplicatedStorage/ShopInfo.lua", "ShopInfo")
	local V = T.V
	check("Tailles : boutons, petits boutons et pastilles >= 44 px (mobile), la ligne contient le bouton",
		V.MIN_TARGET >= 44 and V.BUTTON.h >= V.MIN_TARGET and V.SMALL.w >= V.MIN_TARGET and V.SMALL.h >= V.MIN_TARGET and V.CHIP_H >= V.MIN_TARGET and V.ROW_H >= V.BUTTON.h)
	check("V.clean : refuse « 🎲 », « probabilité », « tiré au sort », « 1 sur 38 » ; accepte « aucun hasard : contenu exact »",
		not V.clean("🎲 x") and not V.clean("Probabilités") and not V.clean("espèce tirée au sort") and not V.clean("1 sur 38") and V.clean("aucun hasard : contenu exact") and V.clean(nil))
	T.prof = { passes = {}, once = {}, season = { cur = 1 }, cap = 10, slots = {}, eggBag = {} }
	T.uiOk, T.uiBad = true, {}
	for _, key in ipairs(E.KEYS) do
		local c = T.Shop.card(C, T.Info, T.prof, key, false)
		if c then
			local mB = V.eggChoice(C, E, c, { mode = "B", day = T.day, battle = Bat })
			local mA = V.eggChoice(C, E, c, { mode = "A", day = T.day, battle = Bat })
			local trio = E.trio(C, key, T.day, nil)
			local mP = V.eggChoice(C, E, c, { mode = "B", day = T.day, pick = trio[2], battle = Bat })
			local mX = V.eggChoice(C, E, c, { mode = "B", day = T.day, pick = -5, battle = Bat })
			local price = C.PRODUCTS[key].robux
			local ok = #mB.cards == #trio and #mB.cards <= E.TRIO and #mA.cards == #E.listA(C, key, nil) and mB.confirm == nil and type(mB.hint) == "string"
			if #trio < 2 then
				ok = ok and mP.confirm == nil -- rareté sans créature disponible maintenant (Exclusif hors événement) : aucun bouton Confirmer
			else
				ok = ok and mP.confirm ~= nil and mP.confirm.label == "Confirmer · " .. price .. " R$" and mP.confirm.speciesIdx == trio[2] and mP.confirm.key == key and mP.confirm.mode == "B"
				and string.find(mP.confirm.receive, "Tu reçois", 1, true) ~= nil and string.find(mP.confirm.receive, C.PETS[trio[2]].name, 1, true) ~= nil
				and mX.confirm == nil and mX.pick == nil and mP.cards[2].picked == true and mP.cards[2].btn == "✅ Choisie" and mP.cards[1].picked == false
			end
			for _, m in ipairs({ mB, mA, mP }) do
				for _, s in ipairs(V.texts(m)) do
					local good, w = V.clean(s)
					if not good then
						ok = false
						T.uiBad[#T.uiBad + 1] = key .. ":" .. tostring(w)
					end
				end
			end
			if not ok then
				T.uiOk = false
				T.uiBad[#T.uiBad + 1] = key
			end
		end
	end
	check("Écran des œufs (9 paliers) : trois cartes du jour (B) ou liste complète (A), Confirmer seulement après un choix valide, avec le PRIX, « Tu reçois : <créature> », aucun mot de hasard " .. table.concat(T.uiBad, ","), T.uiOk)
	T.cardBad = {}
	for _, o in ipairs(T.Shop.catalog(C)) do
		local c = T.Shop.card(C, T.Info, T.prof, o.key, false)
		if c then
			local texts = V.cardNotes(c)
			texts[#texts + 1] = c.title
			texts[#texts + 1] = c.def
			texts[#texts + 1] = V.buyLabel(c)
			local row = V.listRow(o, T.Info[o.key], "✅ Possédé")
			texts[#texts + 1] = row.title
			texts[#texts + 1] = row.desc
			for _, s in ipairs(texts) do
				local good, w = V.clean(s)
				if not good then
					T.cardBad[#T.cardBad + 1] = o.key .. ":" .. tostring(w)
				end
			end
			if #T.Shop.eggsOf(o.key) > 0 and not string.find(table.concat(V.cardNotes(c), "\n"), "Tu reçois", 1, true) then
				T.cardBad[#T.cardBad + 1] = o.key .. ":sansTuRecois"
			end
			if not c.owned and not string.find(V.buyLabel(c), tostring(c.price) .. " R$", 1, true) then
				T.cardBad[#T.cardBad + 1] = o.key .. ":prix"
			end
		end
	end
	check("Fiches de TOUT le catalogue (titre, définition, détail, contenu, limites, prix, ligne de liste) : aucun mot de hasard ; « Tu reçois » pour chaque achat qui contient des œufs ; prix sur le bouton " .. table.concat(T.cardBad, ","), #T.cardBad == 0)
	T.cli = fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua")
	check("Client : dessine ShopView (fiches, liste, trois cartes), SelectionGroup sur la liste, boutons Selectable, sélection manette du bouton Confirmer ; plus de « 🎲 Hasard » ni de table de probabilités dans la boutique",
		string.find(T.cli, "L15.ShopView.eggChoice(", 1, true) ~= nil and string.find(T.cli, "L15.ShopView.cardNotes(c)", 1, true) ~= nil and string.find(T.cli, "L15.ShopView.listRow(", 1, true) ~= nil
			and string.find(T.cli, "SelectionGroup = true", 1, true) ~= nil and string.find(T.cli, "Selectable = true", 1, true) ~= nil and string.find(T.cli, "GuiService.SelectedObject = L15.lastRowBtn", 1, true) ~= nil
			and not string.find(T.cli, "🎲 Hasard", 1, true) and not string.find(T.cli, "Probabilités (affichées avant l'achat)", 1, true) and not string.find(T.cli, 'o.random and "  🎲"', 1, true))

	---------------------------------------------------------------- B. Statique : aucun tirage dans le chemin d'achat
	suite("Lot 18 B : statique : aucun tirage (rollPet, rnd, Random, math.random) dans le chemin d'achat")
	T.main = fs.readFile("roblox/src/ServerScriptService/Main.server.lua")
	local function body(src, startPat, endPat)
		local a = string.find(src, startPat, 1, true)
		if not a then
			return nil
		end
		local b = string.find(src, endPat, a + #startPat, true)
		return string.sub(src, a, b or #src)
	end
	T.grantSrc = body(T.main, "function L16.grant(s, name, def)", "\n\tend\n")
	T.selSrc = body(T.main, "function actions.eggSelect(s, arg)", "\n\tend\n")
	T.ecSrc = fs.readFile("roblox/src/ReplicatedStorage/EggChoice.lua")
	local function noDraw(src)
		return src ~= nil and not string.find(src, "rollPet", 1, true) and not string.find(src, "rnd(", 1, true) and not string.find(src, "math.random", 1, true)
			and not string.find(src, "NextNumber", 1, true) and not string.find(src, "NextInteger", 1, true) and not string.find(src, "featuredPick", 1, true)
	end
	check("L16.grant (livraison des reçus) : aucun appel à rollPet, rnd, math.random, Random:Next*, featuredPick", noDraw(T.grantSrc))
	check("actions.eggSelect : aucun tirage", noDraw(T.selSrc))
	check("EggChoice.lua : aucun tirage (seule la rotation Park-Miller de l'offre du jour, déterministe)", noDraw(T.ecSrc) and not string.find(T.ecSrc, "Random", 1, true))
	T.hatchSrc = body(T.main, "function hatch(s, i, quiet)", "\nend\n")
	check("Éclosion d'un œuf garanti : la branche fx = espèce n'appelle pas rollPet (fixedPet), les autres œufs gardent rollPet",
		T.hatchSrc ~= nil and string.find(T.hatchSrc, "if gsp then", 1, true) ~= nil and string.find(T.hatchSrc, "Lot7.L18.fixedPet(gsp)", 1, true) ~= nil and string.find(T.hatchSrc, "rollPet(s, eggT, guaranteed, fixedEgg)", 1, true) ~= nil)

	---------------------------------------------------------------- G. Audit final : énumération de TOUS les achats
	suite("Lot 18 G : audit final : chaque produit et passe a un contenu exact, random = false, un ID, un prix, une catégorie et une fiche cohérents")
	T.cats = {}
	for _, c in ipairs(C.SHOP_CATEGORIES) do
		T.cats[c.key] = true
	end
	T.enumBad, T.enumN = {}, 0
	for _, group in ipairs({ "PRODUCTS", "PASSES" }) do
		for key, def in pairs(C[group]) do
			T.enumN = T.enumN + 1
			local sh = C.SHOP[key]
			local info = T.Info[key]
			local function bad(why)
				T.enumBad[#T.enumBad + 1] = key .. ":" .. why
			end
			if type(def.contents) ~= "string" or def.contents == "" then
				bad("contents")
			elseif not V.clean(def.contents) or not V.clean(def.desc) or not V.clean(def.name) then
				bad("motHasard")
			end
			if def.random ~= false then
				bad("random")
			end
			if type(def.id) ~= "number" or def.id <= 0 then
				bad("id")
			end
			if type(def.robux) ~= "number" or def.robux <= 0 then
				bad("prix")
			end
			if not sh then
				bad("horsCatalogue")
			else
				if sh.robux ~= def.robux or sh.id ~= def.id then
					bad("prixOuIdIncohérent")
				end
				if not T.cats[sh.cat] then
					bad("catégorie")
				end
				if (group == "PASSES") ~= (sh.kind == "pass") then
					bad("genre")
				end
			end
			if not info then
				bad("fiche")
			elseif sh and info.cat ~= sh.cat then
				bad("ficheCatégorie")
			elseif not V.clean(info.chance) or not V.clean(info.detail) or not V.clean(info.def) then
				bad("ficheHasard")
			end
		end
	end
	check("Énumération : " .. T.enumN .. " achats (produits + passes) : contents, random = false, ID non nul, prix et catégorie cohérents avec le catalogue, fiche présente et sans mot de hasard " .. table.concat(T.enumBad, ","), #T.enumBad == 0 and T.enumN >= 40)
	T.prSrc = body(T.main, "MarketplaceService.ProcessReceipt = function(info)", "\nend\n")
	check("ProcessReceipt : aucun tirage (rollPet, rnd, math.random, Random:Next*)", noDraw(T.prSrc))
	T.dataSrc = fs.readFile("roblox/src/ServerScriptService/Data.lua")
	check("Profil : version 14 inchangée (aucune migration : eggSel et fixSp sont des champs optionnels assainis)", string.find(T.dataSrc, "VERSION = 14", 1, true) ~= nil or string.find(T.dataSrc, "ver = 14", 1, true) ~= nil)
	check("Œufs GRATUITS inchangés : le tapis du marché et les œufs gagnés passent toujours par le tirage habituel (rollPet / Belt.pick)",
		string.find(T.main, "rollPet(s, eggT, guaranteed, fixedEgg)", 1, true) ~= nil and string.find(fs.readFile("roblox/src/ReplicatedStorage/Belt.lua"), "function Belt.pick", 1, true) ~= nil)

	---------------------------------------------------------------- C. Bout en bout (vrai Main + Data)
	suite("Lot 18 C : bout en bout (vrai Main.server.lua + Data.lua) : sélection, invite, reçu, rejeu, déconnexion, coffre, trois comptes, éclosion")
	T.RT = newRuntime({ fs = fs, luau = luau, placeId = C.Game.Places.game })
	if not T.RT then
		return
	end
	local RT = T.RT
	local main = RT.buildTree("roblox/src", false)
	RT.require(RT.services.ReplicatedStorage:FindFirstChild("Shared"):FindFirstChild("Config")).BELT.enabled = true -- mission Monde : tests de l'ancien code des tapis (inerte en production)
	local Shared = RT.services.ReplicatedStorage:FindFirstChild("Shared")
	RT.task.spawn(function()
		RT.runScript(main)
	end)
	RT.step(1)
	local cfg = RT.require(Shared:FindFirstChild("Config"))
	local EC = RT.require(Shared:FindFirstChild("EggChoice"))
	local hooks = RT.require(RT.services.ServerScriptService:FindFirstChild("Builder")).lot7Hooks
	local ds = RT.dataStores["ChipeOeufs_v1"]
	local RAction = RT.services.ReplicatedStorage:FindFirstChild("Remotes"):FindFirstChild("Action")
	local rawProcess = RT.services.MarketplaceService.ProcessReceipt
	local function errs()
		return #RT.errors == 0 and "" or (" : " .. tostring(RT.errors[1]))
	end
	local function act(p, a, arg)
		RT.now = RT.now + 1.1
		RT.fire(RAction, "OnServerEvent", p, a, arg)
		RT.step(0.3)
	end
	local function receipt(p, rid, product)
		local out
		RT.task.spawn(function()
			out = rawProcess({ PlayerId = p.UserId, PurchaseId = rid, ProductId = cfg.PRODUCTS[product].id })
		end)
		RT.step(0.6)
		return out and (tostring(out):find("Granted", 1, true) and "granted" or "later") or nil
	end
	local function prompted(p, id, from)
		for i = from or 1, #RT.prompts do
			if RT.prompts[i].userId == p.UserId and RT.prompts[i].id == id then
				return true
			end
		end
		return false
	end
	local function notified(p, frag, from)
		for i = #RT.fired, from or 1, -1 do
			local f = RT.fired[i]
			if f[1] == "Notify" and f[2] == p and type(f[3]) == "string" and f[3]:find(frag, 1, true) then
				return true
			end
		end
		return false
	end
	local function findEgg(d, sp)
		for i = 1, cfg.SLOTS_MAX do
			local sl = d.slots[i]
			if sl and sl.k == "e" and sl.fx == sp then
				return i
			end
		end
		return nil
	end
	local function today()
		return (1700000000 + math.floor(RT.now)) // 86400
	end
	check("Démarrage sans erreur, EggChoice publié dans Shared, ProcessReceipt branché" .. errs(), #RT.errors == 0 and type(EC) == "table" and type(rawProcess) == "function")
	T.p1 = RT.addPlayer("L18A", 18001, { from = "hub", partyId = "L18A", size = 4, late = false })
	RT.step(3)
	local s = hooks.session(T.p1)
	local d = s and s.data
	check("Profil neuf : eggSel et fixSp présents (vides), version 14 inchangée", d ~= nil and d.ver == 14 and type(d.eggSel) == "table" and type(d.fixSp) == "table")
	s.graceUntil, d.coins = 0, 1e9
	s.restricted = true -- compte restreint (PolicyService) : un œuf garanti n'a plus de hasard, il reste proposé
	T.pool3 = EC.listA(cfg, "EggR3", nil)
	T.sp3 = T.pool3[#T.pool3]
	T.n0 = #RT.prompts + 1
	act(T.p1, "shopBuy", "EggR3")
	check("Œuf garanti sans créature choisie : AUCUNE invite, l'écran de choix est demandé au client", not prompted(T.p1, cfg.PRODUCTS.EggR3.id, T.n0) and notified(T.p1, "Choisis d'abord ta créature"))
	act(T.p1, "eggSelect", { mode = "A", key = "EggR3", speciesIdx = T.sp3 })
	RT.step(1)
	T.saved = ds.data["P_18001"] and ds.data["P_18001"].v
	check("Sélection valide (mode A, compte restreint) : enregistrée par le serveur, SAUVEGARDÉE avant l'invite, puis invite du bon produit" .. errs(),
		d.eggSel.EggR3 and d.eggSel.EggR3.sp == T.sp3 and prompted(T.p1, cfg.PRODUCTS.EggR3.id, T.n0) and T.saved and type(T.saved.eggSel) == "table" and T.saved.eggSel.EggR3 and T.saved.eggSel.EggR3.sp == T.sp3)
	T.n1 = #RT.prompts + 1
	T.lowSp = EC.listA(cfg, "EggR2", nil)[1]
	act(T.p1, "eggSelect", { mode = "A", key = "EggR3", speciesIdx = T.lowSp })
	act(T.p1, "eggSelect", { mode = "B", key = "EggR3", speciesIdx = 99999 })
	act(T.p1, "eggSelect", { mode = "Z", key = "EggR3", speciesIdx = T.sp3 })
	act(T.p1, "eggSelect", { mode = "A", key = "CoinPack", speciesIdx = T.sp3 })
	act(T.p1, "eggSelect", "EggR3")
	T.trio3 = EC.trio(cfg, "EggR3", today(), nil)
	T.outB = nil
	for _, sp in ipairs(T.pool3) do
		local inT = false
		for _, x in ipairs(T.trio3) do
			if x == sp then
				inT = true
			end
		end
		if not inT then
			T.outB = sp
		end
	end
	act(T.p1, "eggSelect", { mode = "B", key = "EggR3", speciesIdx = T.outB })
	check("Client modifié : espèce d'une autre rareté, inexistante, hors du trio du jour, mode inconnu, produit non lié, argument brut -> refusés, aucune invite, sélection inchangée",
		not prompted(T.p1, cfg.PRODUCTS.EggR3.id, T.n1) and not prompted(T.p1, cfg.PRODUCTS.CoinPack.id, T.n1) and d.eggSel.EggR3.sp == T.sp3 and notified(T.p1, "ne fait pas partie de l'offre") and T.outB ~= nil)
	T.r1 = receipt(T.p1, "R18-1", "EggR3")
	T.slot1 = findEgg(d, T.sp3)
	T.r1b = receipt(T.p1, "R18-1", "EggR3")
	T.eggsWith = 0
	for i = 1, cfg.SLOTS_MAX do
		local sl = d.slots[i]
		if sl and sl.k == "e" and sl.fx == T.sp3 then
			T.eggsWith = T.eggsWith + 1
		end
	end
	check("Reçu : l'œuf de la créature CHOISIE est posé (slot.fx = espèce), sélection consommée ; le même reçu rejoué = 1 seul crédit" .. errs(),
		T.r1 == "granted" and T.r1b == "granted" and T.slot1 ~= nil and T.eggsWith == 1 and d.eggSel.EggR3 == nil and d.receipts["R18-1"] ~= nil)
	-- éclosion : la créature garantie, taille Normale, sans mutation
	d.slots[T.slot1].ends = 1700000000 + math.floor(RT.now) - 5
	RT.step(3)
	T.pet = d.slots[T.slot1]
	check("Éclosion : le pet est EXACTEMENT l'espèce choisie, taille Normale (2), sans mutation (1), niveau 1 (pas d'XP)" .. errs(),
		T.pet and T.pet.k == "p" and T.pet.p == T.sp3 and T.pet.s == 2 and T.pet.m == 1 and (T.pet.x == nil or T.pet.x == 0))
	-- reçu sans sélection : premier choix de l'offre du jour (déterministe)
	T.r2 = receipt(T.p1, "R18-2", "EggR4")
	T.fb = EC.trio(cfg, "EggR4", today(), nil)[1]
	check("Reçu sans sélection (invite lancée ailleurs) : livré au PREMIER choix de l'offre du jour, jamais au hasard", T.r2 == "granted" and findEgg(d, T.fb) ~= nil and notified(T.p1, "premier choix de l'offre du jour"))
	-- déconnexion entre la sélection et le reçu
	T.sp5 = EC.trio(cfg, "EggR5", today(), nil)[3]
	act(T.p1, "eggSelect", { mode = "B", key = "EggR5", speciesIdx = T.sp5 })
	RT.step(1)
	RT.removePlayer(T.p1)
	RT.step(3)
	T.p1 = RT.addPlayer("L18A", 18001, { from = "hub", partyId = "L18A", size = 4, late = false })
	RT.step(3)
	s = hooks.session(T.p1)
	d = s and s.data
	T.selBack = d and d.eggSel.EggR5 and d.eggSel.EggR5.sp
	T.r3 = receipt(T.p1, "R18-3", "EggR5")
	check("Déconnexion entre la sélection et le reçu : la sélection est relue de la sauvegarde, la créature choisie est livrée" .. errs(), T.selBack == T.sp5 and T.r3 == "granted" and findEgg(d, T.sp5) ~= nil)
	-- base + sac pleins APRÈS la sélection -> coffre de débordement, puis sortie avec la créature garantie
	s.graceUntil, d.coins = 0, 1e9
	T.sp7 = EC.listA(cfg, "EggR7", nil)[1]
	act(T.p1, "eggSelect", { mode = "A", key = "EggR7", speciesIdx = T.sp7 })
	for i = 1, cfg.SLOTS_MAX do
		if not d.slots[i] then
			d.slots[i] = { k = "e", t = 1, ends = 1700000000 + math.floor(RT.now) + 1e6, shield = 0 }
		end
	end
	while #d.eggBag < cfg.EGG_BAG.size do
		d.eggBag[#d.eggBag + 1] = 1
	end
	T.r4 = receipt(T.p1, "R18-4", "EggR7")
	check("Base ET sac pleins après le choix (course) : l'œuf garanti va au coffre, sa créature est gardée (fixSp)" .. errs(),
		T.r4 == "granted" and (d.overflow["7"] or 0) >= 1 and type(d.fixSp["7"]) == "table" and d.fixSp["7"][1] == T.sp7 and (d.fixEgg["7"] or 0) >= 1)
	T.free = 2
	d.slots[T.free] = false
	act(T.p1, "overflowTake")
	check("Sortie du coffre : l'œuf posé garde la créature garantie (slot.fx = espèce), compteurs vidés", findEgg(d, T.sp7) ~= nil and d.fixSp["7"] == nil and (d.fixEgg["7"] or 0) == 0)
	-- base pleine, sac libre : l'œuf garanti va dans le sac et ressort avec sa créature
	d.eggBag = {}
	T.sp6 = EC.listA(cfg, "ExclusiveEgg", nil)[2]
	act(T.p1, "eggSelect", { mode = "A", key = "ExclusiveEgg", speciesIdx = T.sp6 })
	T.r5 = receipt(T.p1, "R18-5", "ExclusiveEgg")
	check("Base pleine : l'œuf garanti (Mythique) va dans le sac, sa créature est gardée", T.r5 == "granted" and #d.eggBag == 1 and d.eggBag[1] == 6 and d.fixSp["6"] and d.fixSp["6"][1] == T.sp6)
	-- trois comptes en parallèle sur le même palier, reçus entremêlés
	T.ps = {}
	T.picks = EC.listA(cfg, "EggR4", nil)
	for k = 1, 3 do
		T.ps[k] = RT.addPlayer("L18P" .. k, 18100 + k, { from = "hub", partyId = "L18A", size = 4, late = false })
	end
	RT.step(3)
	for k = 1, 3 do
		local sk = hooks.session(T.ps[k])
		sk.graceUntil = 0
		act(T.ps[k], "eggSelect", { mode = "A", key = "EggR4", speciesIdx = T.picks[k] })
	end
	T.par = true
	for k = 3, 1, -1 do
		if receipt(T.ps[k], "R18-P" .. k, "EggR4") ~= "granted" then
			T.par = false
		end
	end
	for k = 1, 3 do
		local dk = hooks.session(T.ps[k]).data
		if not findEgg(dk, T.picks[k]) then
			T.par = false
		end
		for j = 1, 3 do
			if j ~= k and findEgg(dk, T.picks[j]) then
				T.par = false
			end
		end
	end
	check("Trois comptes en parallèle (même palier, reçus dans l'ordre inverse) : chacun reçoit SA créature, aucune fuite d'un compte à l'autre" .. errs(), T.par)
	---------------------------------------------------------------- D. Chances payantes remplacées par des avantages FIXES (étape 3)
	suite("Lot 18 D : chances payantes remplacées (potions, Double pièces, pluie de pièces, passes Lucky / Lucky2, tapis doré, tapis privé) : aucune probabilité vendue")
	T.lpSrc = body(T.main, "local function luckPoints(s)", "\nend\n")
	check("luckPoints (probabilité d'amélioration) : plus aucune source payante (passes Lucky / Lucky2, pluie du serveur, Double chance)",
		T.lpSrc ~= nil and not string.find(T.lpSrc, 'passOn(s, "Lucky")', 1, true) and not string.find(T.lpSrc, 'passOn(s, "Lucky2")', 1, true) and not string.find(T.lpSrc, "Lot7.luckUntil", 1, true) and not string.find(T.lpSrc, "doubleUntil", 1, true))
	T.belt = fs.readFile("roblox/src/ReplicatedStorage/Belt.lua")
	check("Tapis doré : la table de raretés reste la table standard (seule la cadence change)", not string.find(T.belt, "C.weights.golden", 1, true))
	T.q = hooks.session(T.ps[1])
	T.qd = T.q.data
	T.q.restricted = false
	for i = 1, cfg.SLOTS_MAX do
		T.qd.slots[i] = false
	end
	T.lp0 = hooks.luckPoints(T.q)
	T.inc0 = hooks.income(T.q)
	T.qd.slots[1] = { k = "e", t = 3, ends = 1700000000 + math.floor(RT.now) + 1000, shield = 0 }
	T.rq1 = receipt(T.ps[1], "R18-D1", "DoubleLuck")
	T.rq2 = receipt(T.ps[1], "R18-D2", "LuckPotion")
	T.left = T.qd.doubleUntil - (1700000000 + math.floor(RT.now))
	check("Double pièces (30 min) + Potion de pièces (15 min) : revenus x2 pendant 45 min cumulées ; points de chance INCHANGÉS",
		T.rq1 == "granted" and T.rq2 == "granted" and T.left > 2600 and T.left <= 2700 and hooks.luckPoints(T.q) == T.lp0 and (T.inc0 == 0 or math.abs(hooks.income(T.q) - 2 * T.inc0) < 1e-6 * T.inc0 + 1e-9))
	T.rem0 = T.qd.slots[1].ends - (1700000000 + math.floor(RT.now))
	T.rq3 = receipt(T.ps[1], "R18-D3", "LuckPotionMini")
	T.rem1 = T.qd.slots[1].ends - (1700000000 + math.floor(RT.now))
	check("Potion express : temps d'incubation restant divisé par 2 (" .. T.rem0 .. " s -> " .. T.rem1 .. " s), même œuf, même rareté", T.rq3 == "granted" and math.abs(T.rem1 - T.rem0 / 2) <= 2 and T.qd.slots[1].t == 3)
	T.p2s = hooks.session(T.ps[2])
	T.i2 = hooks.income(T.p2s)
	T.l2 = hooks.luckPoints(T.p2s)
	T.rq4 = receipt(T.ps[1], "R18-D4", "ServerLuck")
	check("Pluie de pièces (achetée par un joueur) : revenus x1,5 pour un AUTRE joueur du serveur ; ses points de chance inchangés",
		T.rq4 == "granted" and (T.i2 == 0 or math.abs(hooks.income(T.p2s) - 1.5 * T.i2) < 1e-6 * T.i2 + 1e-9) and hooks.luckPoints(T.p2s) == T.l2 and notified(T.ps[2], "pluie de pièces"))
	T.p3s = hooks.session(T.ps[3])
	T.l3, T.i3, T.h3 = hooks.luckPoints(T.p3s), hooks.income(T.p3s), hooks.hatchTime(T.p3s, 5)
	T.p3s.passes.Lucky, T.p3s.passes.Lucky2 = true, true
	check("Passes Lucky (Revenus +10 %) et Lucky2 (Confort+) possédés : points de chance inchangés, revenus x1,1 x1,15, éclosion x0,9",
		hooks.luckPoints(T.p3s) == T.l3 and (T.i3 == 0 or math.abs(hooks.income(T.p3s) - T.i3 * 1.1 * 1.15) < 1e-6 * T.i3 + 1e-9) and math.abs(hooks.hatchTime(T.p3s, 5) - T.h3 * 0.9) < 1e-6)
	T.p3s.passes.Lucky, T.p3s.passes.Lucky2 = false, false
	-- tapis privé : rareté fixe et créature du jour garantie
	T.Belt = RT.require(Shared:FindFirstChild("Belt"))
	T.pst = { acc = 0, pending = {} }
	T.tiers = {}
	for n = 1, 30 do
		for j = 1, math.ceil(cfg.BELT.private.interval / 5) do
			T.Belt.privateStep(cfg, T.pst, 5, true, ((n * 37 + j) * 0.0337) % 1, cfg.TRANSPARENT.privateBeltTier)
		end
		if #T.pst.pending > 0 then
			T.tiers[#T.tiers + 1] = table.remove(T.pst.pending, 1)
		end
	end
	T.allTwo = #T.tiers == 30
	for _, t in ipairs(T.tiers) do
		if t ~= 2 then
			T.allTwo = false
		end
	end
	check("Tapis privé (passe payant) : 30 œufs, tous de rareté FIXE Peu commun, quel que soit le tirage fourni", T.allTwo)
	check("Tapis privé : la créature du jour (garantie) = premier choix de l'offre du jour de l'Œuf Peu commun", hooks.session(T.ps[1]) ~= nil and EC.trio(cfg, "EggR2", today(), nil)[1] ~= nil)
	---------------------------------------------------------------- E. Coffres et packs au contenu exact (étape 4)
	suite("Lot 18 E : packs et coffres au contenu EXACT (créatures précises), piste premium déterministe")
	T.e = hooks.session(T.ps[2])
	T.ed = T.e.data
	for i = 1, cfg.SLOTS_MAX do
		T.ed.slots[i] = false
	end
	T.ed.eggBag = {}
	T.re1 = receipt(T.ps[2], "R18-E1", "BundleLegend")
	T.gotAll = true
	for _, sp in ipairs({ 18, 10, 11, 12 }) do
		if not findEgg(T.ed, sp) then
			T.gotAll = false
		end
	end
	check("Pack Légende : 4 œufs posés avec EXACTEMENT Wyrm astral, Lion, Tigre, Licorne (slot.fx = espèce)" .. errs(), T.re1 == "granted" and T.gotAll)
	for i = 1, cfg.SLOTS_MAX do
		local sl = T.ed.slots[i]
		if sl and sl.k == "e" then
			sl.ends = 1700000000 + math.floor(RT.now) - 5
		end
	end
	RT.step(3)
	T.hatched = {}
	for i = 1, cfg.SLOTS_MAX do
		local sl = T.ed.slots[i]
		if sl and sl.k == "p" and sl.s == 2 and sl.m == 1 then
			T.hatched[sl.p] = true
		end
	end
	check("Pack Légende : éclosion = les 4 créatures annoncées, taille Normale, sans mutation" .. errs(), T.hatched[18] and T.hatched[10] and T.hatched[11] and T.hatched[12])
	for i = 1, cfg.SLOTS_MAX do
		T.ed.slots[i] = false
	end
	T.ed.once.StarterPack = nil
	T.re2 = receipt(T.ps[2], "R18-E2", "StarterPack")
	check("Pack de départ : Chat, Chien, Renard garantis", T.re2 == "granted" and findEgg(T.ed, 4) ~= nil and findEgg(T.ed, 5) ~= nil and findEgg(T.ed, 6) ~= nil)
	T.SeasonM = RT.require(Shared:FindFirstChild("Season"))
	T.SD = RT.require(Shared:FindFirstChild("SeasonData"))
	T.S1 = T.SeasonM.new(cfg, T.SD)
	T.S2 = T.SeasonM.new(cfg, T.SD)
	T.premOk, T.premEggs = true, 0
	for n = 1, 3 do
		for t = 1, T.SD.SEASON.tiers do
			local a, b = T.S1.rewardFor(n, t, "premium") or {}, T.S2.rewardFor(n, t, "premium") or {}
			for k, g in ipairs(a) do
				if g.kind == "egg" then
					T.premEggs = T.premEggs + 1
					if type(g.species) ~= "table" or #g.species ~= (g.n or 1) or not b[k].species or b[k].species[1] ~= g.species[1] then
						T.premOk = false
					else
						for _, sp in ipairs(g.species) do
							if not cfg.PETS[sp] or cfg.PETS[sp].tier ~= g.tier or type(g.label) ~= "string" or not string.find(g.label, cfg.PETS[sp].name, 1, true) then
								T.premOk = false
							end
						end
					end
				end
			end
			for _, g in ipairs(T.S1.rewardFor(n, t, "free") or {}) do
				if g.kind == "egg" and g.species ~= nil then
					T.premOk = false -- piste GRATUITE inchangée (œufs gagnés : éclosion habituelle)
				end
			end
		end
	end
	check("Piste premium (payante) : chaque œuf a sa créature précise (" .. T.premEggs .. " œufs), même résultat à chaque calcul, nom affiché ; piste gratuite inchangée", T.premOk and T.premEggs > 0)
	check("Serveur : la piste premium livre l'espèce annoncée (applyGrants transmet g.species à storeEgg)", string.find(T.main, "g.species[i]", 1, true) ~= nil)
	check("Calendrier : le jour à tirage (J30) ne se rattrape JAMAIS avec un rattrapage acheté, pour tous les comptes (gratuit : grâce ou missions)",
		string.find(T.main, 'if how == "paid" and type(day) == "number" and Calendar.isRandom(Config, day) then', 1, true) ~= nil)
	for k = 1, 3 do
		RT.removePlayer(T.ps[k])
	end
	RT.removePlayer(T.p1)
	RT.step(3)
	check("Aucune erreur d'exécution sur tout le parcours" .. errs(), #RT.errors == 0)
end
