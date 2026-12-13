--!nocheck
-- LOT 22 : protections de base achetables (Defense pur, Config.PROTECTIONS, produits Robux) puis bout en bout dans le vrai Main.server.lua + Data.lua + Protections.lua
-- (runtime factice) : achat en pièces, refus (fonds insuffisants, maison, limite de niveaux, maximum), double achat, achat Robux simulé (invite + reçu, rejeu,
-- plafond Robux, limite du jour, compensation), effet sur le vol (maintien allongé, tentative repoussée puis réussie), usure, persistance.
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime }. État dans la table T (limite de 200 variables locales).
return function(env)
	local check, suite, fs, luau, newRuntime = env.check, env.suite, env.fs, env.luau, env.newRuntime
	local T = {}
	T.Config = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Config.lua"), { debugName = "Config", environment = { Color3 = { fromRGB = function(r, g, b)
		return { R = r / 255, G = g / 255, B = b / 255 }
	end } } })()
	T.D = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Defense.lua"), { debugName = "Defense" })()
	local Config, D = T.Config, T.D
	local C = Config.PROTECTIONS
	T.src = function(path)
		return fs.readFile("roblox/src/" .. path)
	end
	T.creature = function(s) -- emoji de créature (blocs U+1F400-1F43F et U+1F980-1F9AF)
		return type(s) == "string" and (s:find("\240\159\144", 1, true) ~= nil or s:find("\240\159\166", 1, true) ~= nil)
	end

	---------------------------------------------------------------- 1. Catalogue
	suite("Protections (1) : catalogue, prix pièces / Robux, produits sans id inventé")
	T.n, T.ok = 0, true
	for _, key in ipairs(D.ORDER) do
		local k = C.kinds[key]
		T.n = T.n + 1
		T.ok = T.ok and k ~= nil and #k.coins == 3 and #k.house == 3 and k.coins[1] < k.coins[2] and k.coins[2] < k.coins[3] and k.house[1] <= k.house[2] and k.house[2] <= k.house[3] and k.house[3] <= 8
			and type(k.name) == "string" and type(k.desc) == "string" and k.robux > 0
	end
	check("7 protections à 3 niveaux (clôture, porte, alarme, caméra, laser, clôture électrique, garde), prix et maison croissants", T.n == 7 and T.ok)
	T.legacyOk = true
	for _, key in ipairs(D.ORDER) do
		local k = C.kinds[key]
		if k.legacy then
			T.legacyOk = T.legacyOk and Config.SECURITY.modules[k.legacy] ~= nil and Config.SECURITY.modules[k.legacy].cost == k.coins[1] and Config.SECURITY.modules[k.legacy].level == k.house[1]
		end
	end
	check("Niveau 1 = module de sécurité legacy (même prix, même maison) : les deux chemins d'achat restent cohérents", T.legacyOk)
	T.prodOk = true
	for _, key in ipairs(D.ORDER) do
		local k = C.kinds[key]
		local p = Config.PROTECTION_PRODUCTS[k.product]
		T.prodOk = T.prodOk and p ~= nil and p.id == Config.PROTECTION_IDS[k.product] and p.id > 0 and Config.PRODUCTS[k.product] == p and Config.purchasable(p) and p.cat == "protections" and p.robux == k.robux and p.prot == key and p.random == false
			and type(p.name) == "string" and p.name:find("Protection", 1, true) == 1 and #p.desc > 40 and not T.creature(p.name) and not T.creature(p.desc)
	end
	check("Produits Robux (créés le 2026-12-13) : catégorie « protections », id réel de PROTECTION_IDS, dans Config.PRODUCTS (reçus), nom et description FR, sans hasard ni emoji de créature", T.prodOk)
	T.idSet = {}
	T.idsOk = true
	for _, id in pairs(Config.PROTECTION_IDS) do
		T.idsOk = T.idsOk and not T.idSet[id]
		T.idSet[id] = true
	end
	for _, bag in ipairs({ Config.PRODUCTS, Config.PASSES }) do
		for key, def in pairs(bag) do
			if def.cat ~= "protections" and T.idSet[def.id] then
				T.idsOk = false -- un id de protection partagé avec un autre achat : le reçu serait livré au mauvais produit
			end
			if def.cat == "protections" and Config.PROTECTION_PRODUCTS[key] ~= def then
				T.idsOk = false
			end
		end
	end
	check("Ids des 7 protections distincts entre eux et de tout autre achat ; seules les clés de PROTECTION_PRODUCTS portent la catégorie « protections »", T.idsOk)
	-- Config patchée (id forcé à 0, comme avant la création des produits) : indisponible, hors Config.PRODUCTS, aucun id inventé
	T.srcCfg = fs.readFile("roblox/src/ReplicatedStorage/Config.lua")
	T.patched, T.nPatch = string.gsub(T.srcCfg, "Config%.PROTECTION_IDS = %b{}", "Config.PROTECTION_IDS = { ProtFence = 0, ProtDoor = 0, ProtAlarm = 0, ProtCamera = 0, ProtLaser = 0, ProtEFence = 0, ProtGuard = 0 }")
	T.Cfg0 = luau.load(T.patched, { debugName = "Config0", environment = { Color3 = { fromRGB = function(r, g, b)
		return { R = r / 255, G = g / 255, B = b / 255 }
	end } } })()
	T.zeroOk = T.nPatch == 1
	for _, key in ipairs(D.ORDER) do
		local k = C.kinds[key]
		local p = T.Cfg0.PROTECTION_PRODUCTS[k.product]
		T.zeroOk = T.zeroOk and p ~= nil and p.id == 0 and T.Cfg0.PRODUCTS[k.product] == nil and not T.Cfg0.purchasable(p) and p.cat == "protections"
	end
	check("Config patchée (ids forcés à 0) : produits indisponibles, hors Config.PRODUCTS (aucun reçu possible), aucun id inventé", T.zeroOk)
	-- Fiches ShopInfo des protections : chiffres identiques à Config.PROTECTIONS, sans mot de hasard
	T.Info = luau.load(fs.readFile("roblox/src/ReplicatedStorage/ShopInfo.lua"), { debugName = "ShopInfo" })()
	T.SV = luau.load(fs.readFile("roblox/src/ReplicatedStorage/ShopView.lua"), { debugName = "ShopView" })()
	T.infoOk = true
	for _, key in ipairs(D.ORDER) do
		local k = C.kinds[key]
		local f = T.Info[k.product]
		T.infoOk = T.infoOk and f ~= nil and f.cat == "protections" and f.icon == k.icon and f.title:find(k.name, 1, true) == 1
			and f.detail:find("jusqu'au niveau " .. C.robuxMaxLevel, 1, true) ~= nil and f.detail:find("au plus " .. C.robuxPerDay .. " achats Robux par jour", 1, true) ~= nil
			and f.detail:find("(" .. C.wearPerLevel .. " tentatives", 1, true) ~= nil and f.limit:find("niveau " .. C.robuxMaxLevel, 1, true) ~= nil and f.limit:find(C.robuxPerDay .. " par jour", 1, true) ~= nil
		for _, fld in ipairs({ "title", "def", "detail", "notDo", "chance" }) do
			T.infoOk = T.infoOk and T.SV.clean(f and f[fld]) and not T.creature(f and f[fld])
		end
	end
	check("Fiches ShopInfo des 7 protections : catégorie, icône, chiffres = Config.PROTECTIONS (niveau 2, 3 par jour, usure), sans hasard ni emoji de créature", T.infoOk)
	-- Équilibre : niveau 2 en pièces entre 4 et 12 fois le « temps Robux » au revenu médian du palier de maison où il s'ouvre (tests/Economy.lua, projection 10 raretés)
	T.REF = { [2] = 10, [3] = 120, [4] = 1600, [5] = 10600, [6] = 50000, [7] = 458000 }
	T.bal, T.worst = true, ""
	for _, key in ipairs(D.ORDER) do
		local k = C.kinds[key]
		local r = (k.coins[2] / T.REF[k.house[2]]) / Config.timeRobux(k.robux)
		if r < Config.PRICING_REF.minRatio or r > Config.PRICING_REF.maxRatio then
			T.bal, T.worst = false, key .. " " .. r
		end
	end
	check("Équilibre pièces / Robux (règle de design 3) : niveau 2 en pièces = 4 à 12 x le temps Robux du produit" .. (T.worst ~= "" and (" (" .. T.worst .. ")") or ""), T.bal)
	T.rbOk = true
	for _, key in ipairs(D.ORDER) do
		T.rbOk = T.rbOk and C.kinds[key].robux >= 19 and C.kinds[key].robux <= 149
	end
	check("Prix Robux ni bas ni excessifs (19 à 149 R$), niveau 3 en pièces seulement, au plus " .. C.robuxPerDay .. " achats Robux par jour", T.rbOk and C.robuxMaxLevel == 2 and C.maxLevel == 3 and C.robuxPerDay >= 1)

	---------------------------------------------------------------- 2. Règles pures
	suite("Protections (2) : règles pures (assainissement, achats, limites, effets, usure)")
	T.s = D.sanitize(Config, { lv = { fence = 9, door = "x", alarm = 2, zzz = 3 }, wear = { fence = 999, alarm = -4 }, rb = { alarm = 7 }, day = "?", rn = -2 }, { camera = true, laser = false })
	check("sanitize : niveaux bornés 0..3, clés inconnues ignorées, charges bornées, Robux <= niveau et <= 2, legacy caméra = niveau 1",
		T.s.lv.fence == 3 and T.s.lv.door == nil and T.s.lv.alarm == 2 and T.s.lv.zzz == nil and T.s.wear.fence == 75 and T.s.wear.alarm == 0 and T.s.rb.alarm == 2 and T.s.lv.camera == 1 and T.s.lv.laser == nil and T.s.day == 0 and T.s.rn == 0)
	T.s2 = D.sanitize(Config, T.s, { camera = true })
	check("sanitize idempotent ; profil absent ou corrompu = aucune protection", T.s2.lv.fence == 3 and T.s2.lv.camera == 1 and T.s2.wear.fence == 75 and next(D.sanitize(Config, nil).lv) == nil and next(D.sanitize(Config, 42, 7).lv) == nil)
	T.p = D.sanitize(Config, nil)
	T.ok1, T.r1 = D.canBuy(Config, T.p, nil, "fence", "coins", { coins = 1000, house = 1, day = 5 })
	check("canBuy pièces : succès (niveau 1, prix 800) sans rien modifier", T.ok1 == true and T.r1.level == 1 and T.r1.cost == 800 and next(T.p.lv) == nil)
	T.code = function(...)
		local ok, c = D.canBuy(...)
		return ok and "ok" or c
	end
	check("Refus : fonds insuffisants, maison trop petite, clé inconnue, voie inconnue",
		T.code(Config, T.p, nil, "fence", "coins", { coins = 799, house = 1 }) == "coins" and T.code(Config, T.p, nil, "door", "coins", { coins = 1e12, house = 1 }) == "house"
		and T.code(Config, T.p, nil, "zzz", "coins", { coins = 1e12, house = 8 }) == "unknown" and T.code(Config, T.p, nil, "fence", "gratuit", { coins = 1e12, house = 8 }) == "unknown"
		and T.code(Config, T.p, nil, "fence", "coins", { coins = 0 / 0, house = 1 }) == "coins")
	T.full = { lv = { fence = 3 }, wear = {}, rb = {} }
	check("Refus : niveau maximum ; limite de niveaux de la maison (2 au niveau 1, 5 au niveau 2)",
		T.code(Config, T.full, nil, "fence", "coins", { coins = 1e12, house = 8 }) == "max"
		and T.code(Config, { lv = { fence = 1, alarm = 1 } }, nil, "fence", "coins", { coins = 1e12, house = 1 }) == "house"
		and T.code(Config, { lv = { fence = 1 } }, { alarm = true }, "door", "coins", { coins = 1e12, house = 2 }) == "ok"
		and T.code(Config, { lv = { fence = 2, alarm = 2, door = 1 } }, nil, "camera", "coins", { coins = 1e12, house = 2 }) == "points")
	check("Robux : refus sans id (noId), au-delà du niveau 2 (robuxMax), limite du jour (robuxDay) ; le jour suivant repart à zéro",
		T.code(Config, T.p, nil, "fence", "robux", { house = 8, day = 5, purchasable = false }) == "noId"
		and T.code(Config, { lv = { fence = 2 } }, nil, "fence", "robux", { house = 8, day = 5, purchasable = true }) == "robuxMax"
		and T.code(Config, { lv = {}, day = 5, rn = C.robuxPerDay }, nil, "fence", "robux", { house = 8, day = 5, purchasable = true }) == "robuxDay"
		and T.code(Config, { lv = {}, day = 4, rn = C.robuxPerDay }, nil, "fence", "robux", { house = 8, day = 5, purchasable = true }) == "ok"
		and T.code(Config, T.p, nil, "door", "robux", { house = 1, day = 5, purchasable = true }) == "house")
	T.q = D.sanitize(Config, nil)
	D.apply(Config, T.q, nil, "alarm", "robux", 9)
	D.apply(Config, T.q, nil, "alarm", "coins", 9)
	check("apply : niveau +1, charges pleines, compteurs Robux (jour, nombre, niveaux payés en Robux)", T.q.lv.alarm == 2 and T.q.wear.alarm == 2 * C.wearPerLevel and T.q.rb.alarm == 1 and T.q.day == 9 and T.q.rn == 1)
	T.max = { lv = { fence = 3, door = 3, alarm = 3, camera = 3, laser = 3, efence = 3, guard = 3 }, wear = {} }
	T.e = D.effects(Config, T.max, nil)
	check("Effets plafonnés : tout au maximum = +" .. T.e.hold .. " s de maintien, " .. T.e.fail .. " d'échec (holdMax " .. C.holdMax .. ", failMax " .. C.failMax .. ") : le vol reste possible",
		math.abs(T.e.hold - C.holdMax) < 1e-9 and math.abs(T.e.fail - C.failMax) < 1e-9 and T.e.alert and T.e.named and C.failMax < 0.5)
	T.e0 = D.effects(Config, D.sanitize(Config, nil), nil)
	T.e1 = D.effects(Config, { lv = { door = 2 }, wear = { door = 50 } }, nil)
	T.e2 = D.effects(Config, { lv = { door = 2 }, wear = { door = 0 } }, nil)
	check("Aucune protection : aucun effet ; porte niveau 2 : +0,5 s ; usée (0 charge) : moitié d'effet", T.e0.hold == 0 and T.e0.fail == 0 and not T.e0.alert and math.abs(T.e1.hold - 0.5) < 1e-9 and math.abs(T.e2.hold - 0.25) < 1e-9)
	-- probabilité : jamais deux échecs de suite pour le même voleur ; taux mesuré avec failMax
	T.st = D.newState()
	T.fails, T.maxRun, T.run = 0, 0, 0
	T.seed = 12345
	for _ = 1, 20000 do
		T.seed = (T.seed * 1103515245 + 12345) % 2147483648
		if D.attempt(Config, T.st, 7, C.failMax, T.seed / 2147483648) then
			T.fails, T.run = T.fails + 1, T.run + 1
			T.maxRun = math.max(T.maxRun, T.run)
		else
			T.run = 0
		end
	end
	check("Tentative repoussée : jamais deux fois de suite (" .. T.maxRun .. "), taux " .. string.format("%.3f", T.fails / 20000) .. " < failMax " .. C.failMax .. " (le vol passe toujours en 2 essais au plus)", T.maxRun == 1 and T.fails / 20000 < C.failMax and T.fails > 0)
	check("Sans protection repoussante : jamais d'échec (roll 0)", D.attempt(Config, D.newState(), 1, 0, 0) == false)
	T.w = { lv = { fence = 1 }, wear = { fence = 25 } }
	T.ws = D.newState()
	T.h1 = D.wearHit(Config, T.w, { alarm = true }, T.ws, 5, 100)
	T.h2 = D.wearHit(Config, T.w, { alarm = true }, T.ws, 5, 110)
	T.h3 = D.wearHit(Config, T.w, { alarm = true }, T.ws, 6, 110)
	check("Usure : une charge par protection et par tentative, au plus une fois par voleur toutes les " .. C.wearGap .. " s ; legacy entre dans le profil", T.h1 and not T.h2 and T.h3 and T.w.wear.fence == 23 and T.w.lv.alarm == 1 and T.w.wear.alarm == 23)
	check("Entretien : rien à réparer à charge pleine ; prix = " .. (C.repairPct * 100) .. " % du niveau installé ; repair remet le plein",
		D.repairCost(Config, { lv = { fence = 1 }, wear = { fence = 25 } }, nil, "fence") == nil and D.repairCost(Config, T.w, nil, "fence") == 80 and (function()
			D.repair(Config, T.w, nil, "fence")
			return T.w.wear.fence == 25
		end)())
	check("Produit -> protection ; compensation en pièces >= COIN_PACK_MIN", D.keyOfProduct(Config, "ProtGuard") == "guard" and D.keyOfProduct(Config, "CoinPack") == nil and D.compensation(Config, 99, 0) == Config.COIN_PACK_MIN and D.compensation(Config, 99, 1000) > Config.COIN_PACK_MIN)
	T.msgOk = true
	for code in pairs(D.MSG) do
		T.msgOk = T.msgOk and not T.creature(D.refusal(Config, code, "door", T.p, nil, 2))
	end
	check("Messages de refus lisibles, chiffrés, sans emoji de créature", T.msgOk and D.refusal(Config, "house", "door", T.p, nil, 1):find("2", 1, true) ~= nil and D.refusal(Config, "coins", "fence", T.p, nil, 1):find("800", 1, true) ~= nil)
	T.v = D.view(Config, { lv = { fence = 2 }, wear = { fence = 10 }, rb = { fence = 1 }, day = 3, rn = 1 }, { camera = true }, 2, 3)
	check("Vue publiée (attributs) : niveaux, charges, entretien, points, achats Robux restants", T.v.ProtLv_fence == 2 and T.v.ProtLv_camera == 1 and T.v.ProtWear_fence == 10 and T.v.ProtRepair_fence > 0 and T.v.ProtPoints == 3 and T.v.ProtMax == 5 and T.v.ProtRobuxLeft == C.robuxPerDay - 1 and T.v.ProtRb_fence == 1)
	T.defSrc = T.src("ReplicatedStorage/Defense.lua")
	check("Defense est pur (aucun service Roblox)", not T.defSrc:find("game:GetService", 1, true) and not T.defSrc:find("MarketplaceService", 1, true))

	---------------------------------------------------------------- 3. Intégration (sources)
	suite("Protections (3) : intégration (bloc délimité de Main, Data, place, interface)")
	T.main = T.src("ServerScriptService/Main.server.lua")
	T.b0 = T.main:find("-- >>> PROTECTIONS (lot 22)", 1, true)
	T.b1 = T.main:find("-- <<< PROTECTIONS", 1, true)
	T.outside = T.main:sub(1, (T.b0 or 1) - 1) .. T.main:sub((T.b1 or #T.main) + 1)
	check("Main : un seul bloc délimité PROTECTIONS, court ; Lot7.Prot n'apparaît nulle part ailleurs", T.b0 ~= nil and T.b1 ~= nil and T.b1 > T.b0 and T.b1 - T.b0 < 1600 and not T.outside:find("Lot7.Prot", 1, true) and not T.outside:find("protBuy", 1, true))
	T.block = T.b0 and T.main:sub(T.b0, T.b1) or ""
	check("Bloc : require + init, actions protBuy / protRobux / protRepair, livraison des reçus par Lot7.grant (sans nouvelle locale)", T.block:find("function actions.protBuy", 1, true) and T.block:find("function actions.protRobux", 1, true) and T.block:find("function actions.protRepair", 1, true) and T.block:find("Lot7.Prot.prevGrant", 1, true) and not T.block:find("\nlocal ", 1, true))
	T.data = T.src("ServerScriptService/Data.lua")
	check("Data : champ prot assaini par Defense.sanitize (sans changement de version)", T.data:find("d.prot = Defense.sanitize(Config, saved.prot, d.sec)", 1, true) ~= nil and T.data:find("local VERSION = 14", 1, true) ~= nil)
	T.bp = fs.readFile("roblox/tools/build_place.py")
	check("build_place : Defense, Protections et ProtectionsUi dans la place", T.bp:find('"Defense", "Defense.lua"', 1, true) and T.bp:find("ServerScriptService/Protections.lua", 1, true) and T.bp:find("StarterPlayerScripts/ProtectionsUi.client.lua", 1, true))
	T.ui = T.src("StarterPlayerScripts/ProtectionsUi.client.lua")
	T.cl = T.src("StarterPlayerScripts/Client.client.lua")
	check("Interface : ViewportFrame + icône PNG, manette (SelectedObject, B), menu de la base -> OpenProtections ; seules des intentions sont envoyées",
		T.ui:find("ViewportFrame", 1, true) and T.ui:find("GuiService.SelectedObject", 1, true) and T.ui:find("ButtonB", 1, true) and T.ui:find('FireServer("protBuy"', 1, true) and T.ui:find('FireServer("protRobux"', 1, true)
		and T.cl:find('FindFirstChild("OpenProtections")', 1, true))

	---------------------------------------------------------------- 4. Bout en bout
	suite("Protections (4) : bout en bout (vrai Main) : achats pièces / Robux, limites, effet sur le vol, persistance")
	T.RT = newRuntime({ fs = fs, luau = luau, placeId = Config.Game.Places.game })
	if not T.RT then
		return
	end
	local RT = T.RT
	T.mainScript = RT.buildTree("roblox/src", false)
	RT.task.spawn(function()
		RT.runScript(T.mainScript)
	end)
	RT.step(1)
	T.errs = function()
		return #RT.errors == 0 and "" or (" : " .. tostring(RT.errors[1]))
	end
	check("Démarrage sans erreur" .. T.errs(), #RT.errors == 0)
	T.SSS = RT.services.ServerScriptService
	T.hooks = RT.require(T.SSS:FindFirstChild("Builder")).lot7Hooks
	T.inst = RT.require(T.SSS:FindFirstChild("Protections")).instance
	T.cfg = RT.require(RT.services.ReplicatedStorage:FindFirstChild("Shared"):FindFirstChild("Config"))
	T.RAction = RT.services.ReplicatedStorage:FindFirstChild("Remotes"):FindFirstChild("Action")
	T.rawProcess = RT.services.MarketplaceService.ProcessReceipt
	check("Instance Protections initialisée par le bloc de Main ; ProcessReceipt branché", T.inst ~= nil and type(T.rawProcess) == "function")
	T.ds = RT.dataStores["ChipeOeufs_v1"]
	T.now0 = RT.env.os.time()
	-- A (propriétaire) : deux œufs posés, sorti de la protection débutant ; B (voleur) : sorti aussi
	T.ds.data.P_74001 = { v = { ver = 14, coins = 0, newbieOff = true, played = 99999, wg = true, slots = { { k = "e", t = 1, ends = T.now0 + 1e6, shield = 0 }, { k = "e", t = 1, ends = T.now0 + 1e6, shield = 0 }, { k = "e", t = 1, ends = T.now0 + 1e6, shield = 0 } } }, t = T.now0 - 5000 }
	T.ds.data.P_74002 = { v = { ver = 14, coins = 0, newbieOff = true, played = 99999, wg = true }, t = T.now0 - 5000 }
	T.load = function(name, id)
		local p = RT.addPlayer(name, id, { from = "hub", partyId = "PROT", size = 2, late = false })
		local s
		for _ = 1, 80 do
			RT.step(0.25)
			s = T.hooks.session(p)
			if s and s.data then
				break
			end
		end
		if s and s.data then
			s.graceUntil = 0
			s.stun = 0
		end
		return p, s
	end
	T.pA, T.sA = T.load("PROTA", 74001)
	T.pB, T.sB = T.load("PROTB", 74002)
	check("Deux joueurs chargés ; profil prot neuf (aucune protection)" .. T.errs(), T.sA ~= nil and T.sB ~= nil and type(T.sA.data.prot) == "table" and next(T.sA.data.prot.lv) == nil)
	if not (T.sA and T.sB) then
		return
	end
	T.act = function(p, a, arg)
		RT.now = RT.now + 1.1
		RT.fire(T.RAction, "OnServerEvent", p, a, arg)
		RT.step(0.2)
	end
	T.notified = function(p, frag, from)
		for i = #RT.fired, from or 1, -1 do
			local f = RT.fired[i]
			if f[1] == "Notify" and f[2] == p and type(f[3]) == "string" and f[3]:find(frag, 1, true) then
				return true
			end
		end
		return false
	end
	T.lv = function(key)
		return D.level(Config, T.sA.data.prot, T.sA.data.sec, key)
	end
	T.sA.data.baseLevelFloor = 1
	T.sA.data.coins = 0
	T.n0 = #RT.fired
	T.act(T.pA, "protBuy", { key = "fence" })
	check("Pièces insuffisantes : achat refusé, rien d'installé, message chiffré", T.lv("fence") == 0 and T.notified(T.pA, "Pas assez de pièces", T.n0))
	T.sA.data.coins = 900
	T.act(T.pA, "protBuy", { key = "fence" })
	RT.step(1.2)
	T.folder = T.sA.plot.model:FindFirstChild("Protections")
	check("Clôture niveau 1 achetée : 800 pièces débitées, clôture posée, attribut publié" .. T.errs(), T.lv("fence") == 1 and T.sA.data.coins == 100 and T.folder ~= nil and T.folder:FindFirstChild("ProtFenceRail") ~= nil and T.pA:GetAttribute("ProtLv_fence") == 1)
	T.sA.data.coins = 1e12
	T.n1 = #RT.fired
	T.act(T.pA, "protBuy", { key = "door" })
	check("Maison trop petite : porte renforcée refusée sans débit", T.lv("door") == 0 and T.sA.data.coins == 1e12 and T.notified(T.pA, "maison doit être au niveau 2", T.n1))
	T.act(T.pA, "protBuy", { key = "alarm" })
	check("Alarme niveau 1 : le module de sécurité legacy (sec.alarm) est posé aussi", T.lv("alarm") == 1 and T.sA.data.sec.alarm == true)
	T.sA.data.baseLevelFloor = 2
	T.act(T.pA, "protBuy", { key = "fence" })
	T.act(T.pA, "protBuy", { key = "alarm" })
	T.act(T.pA, "protBuy", { key = "door" })
	T.n2 = #RT.fired
	T.act(T.pA, "protBuy", { key = "camera" })
	check("Limite de la maison niveau 2 (5 niveaux) : clôture 2 + alarme 2 + porte 1, caméra refusée (« Limite atteinte »)", T.lv("fence") == 2 and T.lv("alarm") == 2 and T.lv("door") == 1 and T.lv("camera") == 0 and T.notified(T.pA, "Limite atteinte", T.n2))
	T.sA.data.baseLevelFloor = 8
	T.sA.baseLevel = 8
	T.c0 = T.sA.data.coins
	RT.now = RT.now + 1.1
	RT.fire(T.RAction, "OnServerEvent", T.pA, "protBuy", { key = "camera" })
	RT.fire(T.RAction, "OnServerEvent", T.pA, "protBuy", { key = "camera" }) -- double clic dans la même image
	RT.step(0.2)
	check("Double achat (double clic) : un seul niveau acheté, un seul débit", T.lv("camera") == 1 and T.c0 - T.sA.data.coins == C.kinds.camera.coins[1])
	T.act(T.pA, "protBuy", { key = "door" })
	T.act(T.pA, "protBuy", { key = "door" })
	T.n3 = #RT.fired
	T.act(T.pA, "protBuy", { key = "door" })
	check("Niveau maximum : porte niveau 3, le 4e achat est refusé", T.lv("door") == 3 and T.notified(T.pA, "niveau maximum", T.n3))
	T.act(T.pA, "protBuy", 42)
	T.act(T.pA, "protBuy", { key = string.rep("x", 400) })
	check("Arguments invalides ignorés sans erreur" .. T.errs(), #RT.errors == 0)

	-- Robux simulé. Produit sans id (simulé : id forcé à 0 et retiré de Config.PRODUCTS, comme avant sa création) : refus clair, aucune invite.
	T.idCam, T.idLaser = T.cfg.PROTECTION_IDS.ProtCamera, T.cfg.PROTECTION_IDS.ProtLaser
	T.cfg.PROTECTION_PRODUCTS.ProtCamera.id = 0
	T.cfg.PRODUCTS.ProtCamera = nil
	T.np = #RT.prompts + 1
	T.n4 = #RT.fired
	T.act(T.pA, "protRobux", { key = "camera" })
	check("Robux sans id (forcé à 0) : refus clair, AUCUNE invite d'achat", #RT.prompts < T.np and T.notified(T.pA, "pas encore disponible", T.n4) and T.lv("camera") == 1)
	-- id renseigné (le vrai id du Creator Hub) : comme au chargement de Config, le produit est dans Config.PRODUCTS
	T.cfg.PROTECTION_PRODUCTS.ProtCamera.id = T.idCam
	T.cfg.PRODUCTS.ProtCamera = T.cfg.PROTECTION_PRODUCTS.ProtCamera
	check("Vrais ids branchés dans le Config du serveur (caméra, laser)", T.idCam > 0 and T.idLaser > 0 and T.cfg.PRODUCTS.ProtLaser == T.cfg.PROTECTION_PRODUCTS.ProtLaser and T.cfg.PRODUCTS.ProtLaser.id == T.idLaser)
	T.act(T.pA, "protRobux", { key = "camera" })
	T.prompted = false
	for i = T.np, #RT.prompts do
		if RT.prompts[i].userId == T.pA.UserId and RT.prompts[i].id == T.idCam then
			T.prompted = true
		end
	end
	check("Robux avec id : le SERVEUR valide puis ouvre l'invite du bon produit (rien n'est livré avant le reçu)", T.prompted and T.lv("camera") == 1)
	T.receipt = function(rid, id)
		local out
		RT.task.spawn(function()
			out = T.rawProcess({ PlayerId = T.pA.UserId, PurchaseId = rid, ProductId = id })
		end)
		RT.step(0.6)
		return out and tostring(out):find("Granted", 1, true) ~= nil
	end
	T.g1 = T.receipt("PR-1", T.idCam)
	T.g1b = T.receipt("PR-1", T.idCam)
	check("Reçu Robux : caméra niveau 2 livrée une seule fois (rejeu du même reçu sans second octroi), compteurs Robux" .. T.errs(), T.g1 and T.g1b and T.lv("camera") == 2 and T.sA.data.prot.rb.camera == 1 and T.sA.data.prot.rn == 1 and T.sA.data.receipts["PR-1"] ~= nil)
	T.np2 = #RT.prompts + 1
	T.n5 = #RT.fired
	T.act(T.pA, "protRobux", { key = "camera" })
	check("Robux au-delà du niveau 2 : refusé avant l'invite (niveau 3 en pièces seulement)", #RT.prompts < T.np2 and T.notified(T.pA, "seulement jusqu'au niveau 2", T.n5))
	T.sA.data.prot.rn = C.robuxPerDay
	T.n6 = #RT.fired
	T.act(T.pA, "protRobux", { key = "laser" })
	check("Limite du jour atteinte : refusée avant l'invite", #RT.prompts < T.np2 and T.notified(T.pA, "par jour atteinte", T.n6))
	T.c1 = T.sA.data.coins
	T.g2 = T.receipt("PR-2", T.idLaser)
	check("Reçu arrivé après la limite (course entre deux invites) : jamais perdu ni livré en trop, compensé en pièces, reçu traité", T.g2 and T.lv("laser") == 0 and T.sA.data.coins > T.c1 and T.notified(T.pA, "compensé"))

	-- effet sur le vol
	T.pads = function(slot)
		for _, o in ipairs(RT.all) do
			if o.ClassName == "ProximityPrompt" and o:GetAttribute("Kind") == "Pad" and o:GetAttribute("Owner") == T.pA.UserId and o:GetAttribute("Slot") == slot then
				local cur, inWs = o, false
				while cur ~= nil do
					if cur == RT.services.Workspace then
						inWs = true
					end
					cur = rawget(cur, "__props").Parent
				end
				if inWs then
					return o
				end
			end
		end
		return nil
	end
	T.stand = function(p, prompt)
		local padPart = prompt.Parent.Parent.Parent
		rawget(padPart, "__props").Position = rawget(padPart, "__props").CFrame.Position
		local pos = rawget(prompt.Parent, "__props").CFrame.Position
		local root = p.Character:FindFirstChild("HumanoidRootPart")
		rawget(root, "__props").Position = RT.vec(pos.X, 3, pos.Z)
		rawget(root, "__props").CFrame = RT.cf(pos.X, 3, pos.Z)
	end
	T.sA.data.prot = D.sanitize(Config, { lv = { fence = 3, door = 3 } }, {}) -- maintien +1,2 s, aucun échec
	T.sA.data.sec = {}
	T.sA.lockUntil = 0
	T.sB.data.newbieOff = true
	T.sA.data.newbieOff = true
	RT.step(1.2)
	T.pr1 = T.pads(1)
	T.inst.tagPrompts() -- le runtime factice n'a pas CollectionService:GetInstanceAddedSignal (pose immédiate en jeu) : passage explicite de la boucle d'une seconde
	check("Invite « Voler l'œuf » de A : attribut ProtHold = +1,2 s publié pour l'affichage client", T.pr1 ~= nil and math.abs((T.pr1 and T.pr1:GetAttribute("ProtHold") or 0) - 1.2) < 1e-6)
	if T.pr1 then
		T.stand(T.pB, T.pr1)
		RT.step(0.4)
		T.carry0 = #T.sB.carry
		RT.fire(RT.services.ProximityPromptService, "PromptButtonHoldBegan", T.pr1, T.pB)
		RT.step(1.0) -- au-delà du temps de base exigé (1,3 x 0,7) mais en deçà de base + 1,2 x 0,9
		RT.fire(RT.services.ProximityPromptService, "PromptTriggered", T.pr1, T.pB)
		RT.step(0.3)
		check("Vol trop rapide (temps de base seulement) dans une base protégée : refusé par le SERVEUR, l'œuf reste" .. T.errs(), #T.sB.carry == T.carry0 and type(T.sA.data.slots[1]) == "table" and T.sA.data.slots[1].k == "e")
		RT.fire(RT.services.ProximityPromptService, "PromptButtonHoldBegan", T.pr1, T.pB)
		RT.step(2.2)
		RT.fire(RT.services.ProximityPromptService, "PromptTriggered", T.pr1, T.pB)
		RT.step(0.3)
		check("Maintien complet (base + protections) : le vol réussit (une protection retarde, n'empêche pas)" .. T.errs(), #T.sB.carry == T.carry0 + 1 and T.sA.data.slots[1] == false)
	end
	-- tentative repoussée puis réussie
	T.sA.data.prot = D.sanitize(Config, { lv = { guard = 3, alarm = 3, camera = 3 } }, {})
	T.sA.data.sec = {}
	T.inst.roll = function()
		return 0 -- le tirage repousse toujours
	end
	T.sB.carry = {}
	T.sA.protSt = nil -- nouvelle visite (l'usure de la visite précédente du même voleur est encore dans la fenêtre de 30 s)
	RT.step(1.2)
	T.pr2 = T.pads(2)
	if T.pr2 then
		T.stand(T.pB, T.pr2)
		RT.step(0.4)
		T.n7 = #RT.fired
		RT.fire(RT.services.ProximityPromptService, "PromptButtonHoldBegan", T.pr2, T.pB)
		RT.step(2.5)
		RT.fire(RT.services.ProximityPromptService, "PromptTriggered", T.pr2, T.pB)
		RT.step(0.3)
		check("Tentative repoussée (garde, alarme, caméra) : rien n'est pris, le voleur et l'hôte sont prévenus (nom donné par la caméra)" .. T.errs(),
			#T.sB.carry == 0 and type(T.sA.data.slots[2]) == "table" and T.notified(T.pB, "repoussé", T.n7) and T.notified(T.pA, "PROTB", T.n7))
		T.wear1 = T.sA.data.prot.wear.guard
		RT.fire(RT.services.ProximityPromptService, "PromptButtonHoldBegan", T.pr2, T.pB)
		RT.step(2.5)
		RT.fire(RT.services.ProximityPromptService, "PromptTriggered", T.pr2, T.pB)
		RT.step(0.3)
		check("Tentative suivante du même voleur : jamais repoussée deux fois de suite, le vol réussit" .. T.errs(), #T.sB.carry == 1 and T.sA.data.slots[2] == false)
		check("Usure : une seule charge perdue pour deux tentatives rapprochées (anti-usure abusive)", T.wear1 == 3 * C.wearPerLevel - 1 and T.sA.data.prot.wear.guard == T.wear1)
	end
	T.folder2 = T.sA.plot.model:FindFirstChild("Protections")
	check("Poste de garde posé (guérite + garde) et panneau récapitulatif réservé au propriétaire", T.folder2 ~= nil and T.folder2:FindFirstChild("ProtGuardBody") ~= nil and T.folder2:FindFirstChild("ProtBoothRoof") ~= nil and T.folder2:FindFirstChild("ProtSign") ~= nil and T.folder2:FindFirstChild("ProtSign"):GetAttribute("Owner") == T.pA.UserId)
	-- entretien
	T.sA.data.prot.wear.guard = 0
	T.c2 = T.sA.data.coins
	T.act(T.pA, "protRepair", { key = "guard" })
	check("Entretien payé en pièces : charges remises au plein", T.sA.data.prot.wear.guard == 3 * C.wearPerLevel and T.c2 - T.sA.data.coins == math.floor(C.kinds.guard.coins[3] * C.repairPct))
	-- persistance
	T.sA.data.prot = D.sanitize(Config, { lv = { fence = 2, camera = 2 }, rb = { camera = 1 } }, {})
	RT.removePlayer(T.pA)
	RT.step(3)
	T.pA, T.sA = T.load("PROTA", 74001)
	check("Persistance : niveaux et achats Robux relus après reconnexion (profil migré sans casser)" .. T.errs(), T.sA ~= nil and T.sA.data.prot.lv.fence == 2 and T.sA.data.prot.lv.camera == 2 and T.sA.data.prot.rb.camera == 1)
	check("Aucune erreur serveur pendant tout le scénario" .. T.errs(), #RT.errors == 0)
end
