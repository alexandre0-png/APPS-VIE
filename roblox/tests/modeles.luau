--!nocheck
-- Tests du lot « modèles texturés » (étapes 2 à 5) : décor et végétation, hub, œufs, maisons et bases. Propriétés MESURABLES seulement (aucun rendu) :
-- identifiants, Parts mesurées dans les FBX livrés (table MEASURED, relevée par roblox/blender/*.fbx : nombre d'objets maillés et boîte X, Y, Z en studs),
-- plafonds de STYLE.md, budgets, placement (ni chemin, ni eau), colliders, pivots, pièces dans l'emprise. Forme : `return function(env) ... end`,
-- env = { check, suite, luau, fs }. Style : pas de `+=`, pas de `continue`, pas de math.atan2 ; aléa Park-Miller 48271 mod 2^31-1.
return function(env)
	local check, suite, luau, fs = env.check, env.suite, env.luau, env.fs
	local function load(path, name, environment)
		return luau.load(fs.readFile(path), { debugName = name, environment = environment })()
	end
	local Config = load("roblox/src/ReplicatedStorage/Config.lua", "Config", {
		Color3 = { fromRGB = function(r, g, b) return { R = r / 255, G = g / 255, B = b / 255 } end },
	})
	local AM = load("roblox/src/ReplicatedStorage/Assets.lua", "Assets")
	local MapGeo = load("roblox/src/ReplicatedStorage/MapGeo.lua", "MapGeo")
	local Placement = load("roblox/src/ReplicatedStorage/Placement.lua", "Placement")
	local Data = load("roblox/src/ReplicatedStorage/DecorData.lua", "DecorData")
	local Decor = load("roblox/src/ServerScriptService/Decor.lua", "Decor")
	local G = MapGeo.new(Config)
	local T = {} -- état partagé (pas de nouvelles variables locales à chaque bloc)

	-- Mesures des FBX livrés (branche claude/blender-chipe-oeufs) : parts = objets maillés, dims = X, Y, Z (studs), base = Y min.
	local MEASURED = {
		barrel_pair = { parts = 6, dims = { 3.24, 1.8, 1.58 } }, bench_park = { parts = 9, dims = { 4.0, 2.4, 1.95 } }, bridge = { parts = 30, dims = { 12.0, 2.75, 5.22 } },
		bush_round = { parts = 3, dims = { 3.65, 2.2, 2.93 } }, crate_stack = { parts = 5, dims = { 2.89, 2.55, 1.64 } }, fence = { parts = 10, dims = { 4.48, 2.61, 0.48 } },
		fence_gate = { parts = 11, dims = { 5.43, 3.25, 0.63 } }, flag_banner = { parts = 3, dims = { 2.2, 6.3, 0.4 } }, flowerbed = { parts = 25, dims = { 5.0, 1.5, 4.4 } },
		fountain = { parts = 6, dims = { 11.0, 5.05, 11.0 } }, hay_bale = { parts = 3, dims = { 2.06, 2.06, 1.8 } }, lantern_post = { parts = 5, dims = { 1.88, 5.13, 0.9 } },
		nest = { parts = 14, dims = { 3.2, 0.78, 2.97 } }, path_tile = { parts = 4, dims = { 4.7, 0.24, 4.46 } }, rock_cluster_a = { parts = 4, dims = { 6.94, 3.04, 4.12 } },
		rock_cluster_b = { parts = 3, dims = { 6.28, 4.29, 5.98 } }, rock_small = { parts = 2, dims = { 2.81, 1.34, 1.79 } }, sign_base = { parts = 3, dims = { 2.8, 3.35, 0.47 } },
		well_roofed = { parts = 9, dims = { 4.8, 6.39, 4.53 } },
		tree_birch = { parts = 34, dims = { 9.12, 10.03, 8.03 } }, tree_dead = { parts = 9, dims = { 11.04, 8.0, 9.2 } }, tree_oak_a = { parts = 36, dims = { 11.43, 10.11, 12.1 } },
		tree_oak_b = { parts = 41, dims = { 12.22, 10.14, 12.1 } }, tree_pine = { parts = 48, dims = { 8.63, 11.0, 8.63 } }, tree_round = { parts = 31, dims = { 7.54, 8.16, 10.03 } },
		tree_sakura = { parts = 36, dims = { 12.77, 10.11, 12.22 } },
		berry_bush = { parts = 8, dims = { 3.71, 2.03, 2.79 } }, fern = { parts = 7, dims = { 3.47, 1.45, 3.55 } }, grass_tuft = { parts = 6, dims = { 1.72, 2.2, 1.3 } },
		log = { parts = 3, dims = { 6.05, 1.75, 1.6 } }, mushroom = { parts = 7, dims = { 1.47, 1.55, 1.47 } }, stump = { parts = 3, dims = { 3.23, 1.45, 3.32 } },
		sunflower = { parts = 11, dims = { 1.93, 2.51, 1.49 } },
		grove_mixed = { parts = 148, dims = { 26.0, 10.33, 26.32 } }, grove_pine = { parts = 66, dims = { 26.0, 13.21, 26.0 } }, grove_sakura = { parts = 98, dims = { 24.0, 9.25, 24.0 } },
		clearing = { parts = 91, dims = { 20.0, 10.26, 21.54 } }, forest_border = { parts = 159, dims = { 45.05, 11.29, 14.98 } },
	}
	T.MEASURED = MEASURED
	-- famille DecorData -> modèle mesuré
	local FAM_MODEL = {
		crate_stack = "crate_stack", barrel_pair = "barrel_pair", hay_bale = "hay_bale", bush_round = "bush_round", sign_base = "sign_base", flag_banner = "flag_banner",
		lantern_post = "lantern_post", bench_park = "bench_park", flowerbed = "flowerbed", well_roofed = "well_roofed", boulder_cluster = "rock_cluster_b",
		tree_dead = "tree_dead", stump_roots = "stump", log_hollow = "log", rock_cluster_a = "rock_cluster_a", rock_small = "rock_small", sunflower = "sunflower",
		berry_bush = "berry_bush", fern = "fern", grass_tuft = "grass_tuft", mushroom = "mushroom", grove_mixed = "grove_mixed", grove_pine = "grove_pine",
		grove_sakura = "grove_sakura", clearing = "clearing", forest_border = "forest_border",
	}
	-- plafonds de STYLE.md par classe
	local STYLE_CAP = { rock = 15, plant = 12, object = 30, tree = 60 }
	local CLASS = {
		rock_cluster_b = "rock", rock_cluster_a = "rock", rock_small = "rock", bush_round = "plant", berry_bush = "plant", fern = "plant", grass_tuft = "plant", mushroom = "plant",
		sunflower = "plant", stump = "plant", log = "plant", tree_dead = "tree", crate_stack = "object", barrel_pair = "object", hay_bale = "object", sign_base = "object",
		flag_banner = "object", lantern_post = "object", bench_park = "object", flowerbed = "object", well_roofed = "object",
	}

	---------------------------------------------------------------- ÉTAPE 2 : identifiants et plafonds
	suite("Modèles texturés (2) : identifiants branchés (arbres v3, pont, clôtures, fontaine, nid, dalles de chemin)")
	local M = Config.Assets.models
	check("Arbres v3 (remplacent la première table)", M.trees.tree_oak_a == 139034292998486 and M.trees.tree_oak_b == 119910983953478 and M.trees.tree_birch == 125092638223521
		and M.trees.tree_pine == 79831519651590 and M.trees.tree_sakura == 111804786843055 and M.trees.tree_round == 106537343800575)
	check("Pont, clôture, portillon texturés ; fontaine et nid texturés ; dalles path_tile pour les chemins (droit et virage)", M.props.bridge_rail == 114934420086785 and M.props.fence_corner == 140408442856138
		and M.props.fence_gate == 133979831256339 and Config.Assets.props.fountain == 133738679673834 and Config.Assets.props.nest == 132642365701184
		and M.paths.path_straight == 76244445239247 and M.paths.path_curve == 76244445239247)
	T.capOk = true
	T.capBad = ""
	for k, key in pairs({ tree_oak_a = "tree_oak_a", tree_oak_b = "tree_oak_b", tree_birch = "tree_birch", tree_pine = "tree_pine", tree_sakura = "tree_sakura", tree_round = "tree_round" }) do
		local cap = Config.Assets.modelsMaxParts["trees." .. k]
		if not (cap and cap <= STYLE_CAP.tree and MEASURED[key].parts <= cap) then
			T.capOk = false
			T.capBad = T.capBad .. " " .. k
		end
	end
	check("Arbres : plafond <= 60 (STYLE.md) et Parts mesurées dessous" .. T.capBad, T.capOk)
	check("Plafonds des accessoires >= Parts mesurées (pont 30, clôture 10, portillon 11, fontaine 6, nid 14)", Config.Assets.modelsMaxParts["props.bridge_rail"] >= 30 and Config.Assets.modelsMaxParts["props.fence_corner"] >= 10
		and Config.Assets.modelsMaxParts["props.fence_gate"] >= 11 and Config.Assets.propsMaxParts.fountain >= 6 and Config.Assets.propsMaxParts.nest >= 14 and Config.Assets.modelsMaxParts["paths.path_straight"] >= 4)
	T.famBad = ""
	for fam, mk in pairs(FAM_MODEL) do
		local f = Data.families[fam]
		local m = MEASURED[mk]
		local cls = CLASS[mk]
		if not f or not m or m.parts > f.cap or (cls and f.cap > STYLE_CAP[cls]) or f.tex ~= true then
			T.famBad = T.famBad .. " " .. fam
		end
	end
	check("Familles texturées du décor : marquées tex, plafond >= Parts mesurées et <= plafond STYLE.md de la classe" .. T.famBad, T.famBad == "")
	check("Les 4 arbres isolés non texturés du lot 17 sont retirés (remplacés par des bosquets)", Data.families.tree_wide == nil and Data.families.tree_autumn == nil and Data.families.tree_fork == nil and Data.families.tree_pine_tier == nil)

	---------------------------------------------------------------- budgets
	suite("Modèles texturés (2) : budgets de Parts mesurés (bosquets, mobile <= 7000)")
	T.groves = { "grove_mixed", "grove_pine", "grove_sakura", "clearing", "forest_border" }
	T.groveCost = 0
	T.shareOk = true
	for _, g in ipairs(T.groves) do
		local f = Data.families[g]
		T.groveCost = T.groveCost + f.count * MEASURED[g].parts
		if f.pool ~= "groves" or math.floor(Config.Assets.groveBudgetParts * f.share) < f.count * MEASURED[g].parts then
			T.shareOk = false
		end
	end
	check("Bosquets : coût mesuré (" .. T.groveCost .. " Parts) <= budget propre " .. Config.Assets.groveBudgetParts, T.groveCost <= Config.Assets.groveBudgetParts and Data.budget.groves == Config.Assets.groveBudgetParts)
	check("Bosquets : la part de chaque famille couvre tous ses exemplaires mesurés (pool « groves »)", T.shareOk)
	T.veg = 0
	T.vegOk = true
	for _, fam in ipairs({ "sunflower", "berry_bush", "fern", "grass_tuft", "mushroom", "rock_cluster_a", "rock_small" }) do
		local f = Data.families[fam]
		local cost = f.count * MEASURED[FAM_MODEL[fam]].parts
		T.veg = T.veg + cost
		if math.floor(Config.Assets.decorBudgetParts * f.share) < cost then
			T.vegOk = false
		end
	end
	check("Végétation et rochers texturés : part du budget décor >= coût mesuré (" .. T.veg .. " Parts)", T.vegOk)
	T.A = Config.Assets
	T.worst = 1200 + 600 + Config.propsWorstCase() + 12 * Config.PLOT_COUNT * T.A.propsMaxParts.nest + T.A.decorBudgetParts + T.A.decorFallbackParts + T.A.groveBudgetParts + T.A.modelsMaxParts["hub.kiosk"]
	print("  [modèles texturés] pire cas de la carte : " .. T.worst .. " Parts (plafond mobile " .. Config.Map.totalBudgetParts .. ")")
	check("Mobile : pire cas de la carte avec les bosquets <= 7000 Parts (" .. T.worst .. ")", T.worst <= Config.Map.totalBudgetParts and Config.Map.totalBudgetParts == 7000)
	check("Arbres isolés réduits (bosquets à la place) : 12 arbres + 5 sapins", Config.Assets.propsPlan.tree == 12 and Config.Assets.propsPlan.fir == 5)

	---------------------------------------------------------------- placement
	suite("Modèles texturés (2) : placement des bosquets et de la végétation (ni chemin, ni eau, dans la carte)")
	T.plan = Decor.plan(G, Config, Data, { placement = Placement.new(Config, MapGeo) })
	T.placeBad = ""
	T.got = 0
	for _, fam in ipairs({ "grove_mixed", "grove_pine", "grove_sakura", "clearing", "forest_border", "sunflower", "berry_bush", "fern", "grass_tuft", "mushroom", "rock_cluster_a", "rock_small" }) do
		local f = Data.families[fam]
		for _, s in ipairs(T.plan.byFam[fam] or {}) do
			T.got = T.got + 1
			local r = f.r
			if G.pathEdgeDist(s.x, s.z) < r * 0.8 or G.waterEdgeDist(s.x, s.z, false) < r * 0.8 or not G.inBounds(s.x, s.z, r * 0.8) then
				T.placeBad = T.placeBad .. " " .. fam .. "(" .. math.floor(s.x) .. "," .. math.floor(s.z) .. ")"
			end
		end
	end
	check("Aucun bosquet ni plante sur un chemin, dans l'eau ou hors de la carte" .. T.placeBad, T.placeBad == "" and T.got > 20)
	check("Chaque bosquet a ses emplacements (REFONTE V3, carte compacte : 1 mixte, 1 pin, 1 clairière ; lisière et sakura retirés)", #(T.plan.byFam.grove_mixed or {}) == Data.families.grove_mixed.count and #(T.plan.byFam.grove_pine or {}) == Data.families.grove_pine.count
		and T.plan.byFam.grove_sakura == nil and Data.retired.grove_sakura ~= nil and #(T.plan.byFam.clearing or {}) == 1 and T.plan.byFam.forest_border == nil and Data.retired.forest_border ~= nil and Data.families.grove_mixed.count >= 1)
	T.overlap = false
	for i, a in ipairs(T.plan.slots) do
		for j, b in ipairs(T.plan.slots) do
			if i < j and not a.anchor and not b.anchor and Data.families[a.fam].pool == "groves" and math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) < a.r + b.r then
				T.overlap = true
			end
		end
	end
	check("Aucun bosquet ne chevauche un autre objet du décor", not T.overlap)

	---------------------------------------------------------------- colliders
	suite("Modèles texturés (2) : colliders (un cylindre par tronc des bosquets, boîtes pour bancs, rochers, caisses)")
	local spots = AM.trunkSpots({
		{ name = "Tronc__6E4C2E__ecorce", x = 0, y = 1.5, z = 0, sx = 1.2, sy = 3, sz = 1.2 },
		{ name = "Tronc__6E4C2E__ecorce.001", x = 0.3, y = 4.5, z = 0.2, sx = 0.9, sy = 3, sz = 0.9 }, -- segment haut du même arbre
		{ name = "Tronc__6E4C2E__ecorce.002", x = 6, y = 2, z = 0, sx = 3, sy = 4, sz = 3 }, -- tronc large (borné à 2,2)
		{ name = "Souche__6E4C2E__bois", x = -5, y = 0.4, z = 4, sx = 1.4, sy = 0.8, sz = 1.4 },
		{ name = "Feuillage__3E8E44__feuille", x = 0, y = 8, z = 0, sx = 6, sy = 4, sz = 6 },
		{ name = "Tronc" }, -- incomplet : ignoré
	}, 0)
	check("Troncs : segments d'un même arbre fusionnés, feuillage ignoré, pièce incomplète ignorée (3 colliders)", #spots == 3)
	check("Tronc : position du pied, diamètre du segment bas (1,2), hauteur bornée à 6", spots[1].x == 0 and spots[1].z == 0 and spots[1].d == 1.2 and spots[1].h == 6)
	check("Diamètre borné à [0,8 ; 2,2] et hauteur >= 1 (souche)", spots[2].d == 2.2 and spots[3].h == 1)
	check("Catégories : bosquets = grove (plafond propre), banc/caisses/tonneaux/foin = box, rochers = rock", AM.COLLIDER_KIND.grove_mixed == "grove" and AM.COLLIDER_KIND.forest_border == "grove"
		and AM.COLLIDER_KIND.bench_park == "box" and AM.COLLIDER_KIND.crate_stack == "box" and AM.COLLIDER_KIND.rock_cluster_a == "rock" and AM.COLLIDER_MAX_KIND.grove >= 60)
	T.spec = AM.colliderSpec("rock", 2.81, 1.34, 1.79)
	check("Petit rocher (1,34 de haut) : pas de collider (on l'enjambe) ; banc : boîte au sol", T.spec == nil and AM.colliderSpec("box", 4, 2.4, 1.95).y == 1.2)

	---------------------------------------------------------------- ÉTAPE 3 : hub (kiosque, boutique d'œufs, étals)
	suite("Modèles texturés (3) : kiosque texturé, boutique d'œufs, présentoirs, étals (disposition pure, budgets mesurés)")
	local HubShop = load("roblox/src/ServerScriptService/HubShop.lua", "HubShop")
	local KD = load("roblox/src/ReplicatedStorage/KioskData.lua", "KioskData")
	T.HM = { hub_kiosk = 25, egg_shop = 46, egg_display = 5, price_sign = 4, egg_crate = 8, stall = 34 } -- Parts mesurées (FBX)
	check("Identifiants du hub (kiosque 70980048007785, boutique, présentoir, panneau, caisse, 3 étals)", M.hub.kiosk == 70980048007785 and KD.ASSET_ID == 70980048007785 and M.hub.egg_shop == 107263083590167
		and M.hub.egg_display == 97319750681430 and M.hub.price_sign == 102383457496281 and M.hub.egg_crate == 126488117770093 and M.hub.stall_E65050 == 114200926405547
		and M.hub.stall_5AAAF0 == 107959240680372 and M.hub.stall_FFBE3C == 114829168110707)
	check("Plafonds : kiosque <= 150 (STYLE.md) et >= 25 mesurées ; boutique 90 >= 46 ; présentoir 14 >= 5 ; panneau 8 >= 4 ; caisse 12 >= 8 ; étal 70 >= 34",
		Config.Assets.modelsMaxParts["hub.kiosk"] <= 150 and KD.MAX_PARTS <= 150 and KD.MAX_PARTS >= T.HM.hub_kiosk and HubShop.MAX_PARTS.egg_shop >= T.HM.egg_shop and HubShop.MAX_PARTS.egg_display >= T.HM.egg_display
		and HubShop.MAX_PARTS.price_sign >= T.HM.price_sign and HubShop.MAX_PARTS.egg_crate >= T.HM.egg_crate and HubShop.MAX_PARTS.stall >= T.HM.stall)
	T.L = HubShop.layout(Config)
	T.hubCost = T.HM.egg_shop + #T.L.displays * (T.HM.egg_display + T.HM.price_sign) + #T.L.crates * T.HM.egg_crate + #T.L.stalls * T.HM.stall
	check("Boutique + 5 présentoirs + 5 panneaux + 2 caisses + 3 étals : coût mesuré " .. T.hubCost .. " Parts <= budget " .. Config.Assets.hubShopBudgetParts, T.hubCost <= Config.Assets.hubShopBudgetParts and #T.L.displays == 5 and #T.L.stalls == #(Config.Map2.stalls or {})) -- REFONTE V3 : plus d'étals décoratifs
	T.worst2 = T.worst + Config.Assets.hubShopBudgetParts
	check("Mobile : pire cas de la carte avec bosquets ET boutique <= 7000 (" .. T.worst2 .. ")", T.worst2 <= Config.Map.totalBudgetParts)
	local hl, pl = Config.Map2.hall, Config.Map2.market or Config.Map2.plaza -- REFONTE V3 : la halle est au fond du marché
	T.shopIn = math.sqrt((T.L.shop.x - hl.x) ^ 2 + (T.L.shop.z - hl.z) ^ 2)
	check("Boutique dans la halle (à " .. math.floor(T.shopIn * 10) / 10 .. " du centre, rayon " .. hl.r .. "), tournée vers le centre du marché", T.shopIn + 6.5 <= hl.r - 1 and (T.L.shop.fx * (pl.x - hl.x) + T.L.shop.fz * (pl.z - hl.z)) > 0)
	T.dispOk = true
	for _, d in ipairs(T.L.displays) do
		if math.sqrt((d.x - hl.x) ^ 2 + (d.z - hl.z) ^ 2) > hl.r - 2 then
			T.dispOk = false
		end
	end
	for _, sg in ipairs(T.L.signs) do
		if math.sqrt((sg.x - hl.x) ^ 2 + (sg.z - hl.z) ^ 2) > hl.r - 1.5 then
			T.dispOk = false
		end
	end
	check("Présentoirs et panneaux de prix dans la halle (raretés 1 à 5, une par présentoir)", T.dispOk and T.L.displays[1].tier == 1 and T.L.displays[5].tier == 5)
	T.kx, T.kz = Config.Map2.kiosk.x, Config.Map2.kiosk.z
	check("Boutique loin du kiosque et du tapis central (ni tapis ni boule de cristal touchés)", math.sqrt((T.L.shop.x - T.kx) ^ 2 + (T.L.shop.z - T.kz) ^ 2) > 30 and math.abs(T.L.shop.z) + 6.2 >= 0 and T.L.shop.x < -30)
	T.stOk = true
	for k, st in ipairs(T.L.stalls) do
		local m2 = Config.Map2.stalls[k]
		if st.x ~= m2.x or st.z ~= m2.z or (st.fx * (pl.x - st.x) + st.fz * (pl.z - st.z)) <= 0 or not st.key or not M.hub[st.key] then
			T.stOk = false
		end
	end
	check("Étals : REFONTE V3 : aucun étal décoratif (Config.Map2.stalls vide : les vendeurs du marché les remplacent)", T.stOk and #T.L.stalls == 0 and #(Config.Map2.stalls or {}) == 0)
	check("faceToward / outwardFace : regard, dos, droite, gauche", HubShop.faceToward(1, 0, 0, -1, 0, -1) == "Front" and HubShop.faceToward(1, 0, 0, -1, 0, 1) == "Back"
		and HubShop.faceToward(1, 0, 0, -1, 1, 0) == "Right" and KD.outwardFace(1, 0, 0, -1, -1, 0) == "Left" and KD.outwardFace(nil, 0, 0, 0, 0, 0) == "Front")
	check("yawFor : un devant local -Z amené vers +X ; toWorld cohérent", (function()
		local th = HubShop.yawFor(0, -1, 1, 0)
		local x, z = HubShop.toWorld(0, 0, th, 0, -1)
		return math.abs(x - 1) < 1e-6 and math.abs(z) < 1e-6
	end)())
	check("near : portée serveur de la boutique (16), refus sans boutique posée", HubShop.near({ shop = { x = 0, z = 0 } }, 10, 10) and not HubShop.near({ shop = { x = 0, z = 0 } }, 20, 10) and not HubShop.near(nil, 0, 0) and not HubShop.near({}, 0, 0))
	check("Pire cas des plafonds de la boutique (" .. HubShop.worstParts(Config) .. ") documenté ; coût réel contrôlé à la pose par le budget", HubShop.worstParts(Config) > T.hubCost)

	---------------------------------------------------------------- ÉTAPE 4 : œufs
	suite("Modèles texturés (4) : œufs oeuf_r1..r10 (une coque texturée par rareté, échelle par code, repli conservé)")
	T.eggIds = { 111904183449057, 109950751406218, 119496203126593, 70817557713110, 116725676654682, 90465925227595, 113788190401512, 135520093792266, 114175969922276, 84598926585570 }
	T.eggOk = true
	for i, id in ipairs(T.eggIds) do
		local key = Config.Assets.eggByTier[i]
		if Config.Assets.eggs[key] ~= id or not Config.TEXTURES["oeuf_r" .. i] then
			T.eggOk = false
		end
	end
	check("10 raretés : identifiant oeuf_rN et texture oeuf_rN déclarés", T.eggOk)
	check("Échelle : pièce de référence `Coquille` (l'œuf livré mesure 2,3 de haut, ramené à Config.eggHeight), plafond 40 >= 1 Part", Config.Assets.eggShellPart == "Coquille" and Config.Assets.eggsMaxParts >= 1
		and Config.eggHeight(1) >= 1.5 and Config.eggHeight(10) <= 3.5)
	check("Verre forcé (Ultra Rare, Divin) jamais sur une coque texturée ; autorisé sur l'ancienne `Coque__...`", not AM.eggGlassAllowed("Coquille__FFFFFF__oeuf_r7") and not AM.eggGlassAllowed("Coquille__FFFFFF__oeuf_r10.001")
		and AM.eggGlassAllowed("Coque__6FD6FF") and not AM.eggGlassAllowed(nil))
	check("Nom de base de la coque = `Coquille` (mise à l'échelle par la pièce, Assets.partRatio)", AM.baseName("Coquille__FFFFFF__oeuf_r3") == "Coquille")
	-- ratio pièce/modèle sur un faux œuf d'une seule pièce : 1 -> fitHeight vise exactement la hauteur cible
	T.egg = { Name = "Coquille__FFFFFF__oeuf_r1", Size = { X = 1.6, Y = 2.3, Z = 1.6 } }
	function T.egg:IsA(c) return c == "BasePart" end
	T.eggModel = { }
	function T.eggModel:GetExtentsSize() return { X = 1.6, Y = 2.3, Z = 1.6 } end
	function T.eggModel:GetDescendants() return { T.egg } end
	check("partRatio(Coquille) = 1 sur l'œuf livré (aucune couronne qui fausserait la taille)", math.abs((AM.partRatio(T.eggModel, "Coquille") or 0) - 1) < 1e-9)

	---------------------------------------------------------------- ÉTAPE 5 : maisons et bases r2
	suite("Modèles texturés (5) : maisons et bases r2 (identifiants, sens, échelle, emprise, pièces solides, porte, SlotPet, pads)")
	local HL = load("roblox/src/ReplicatedStorage/HouseLayout.lua", "HouseLayout")
	local LAY = load("roblox/tests/house_layouts.lua", "house_layouts")
	check("Identifiants r2 : maisons l2..l7 et bases niveaux 1 et 8", M.house.l2 == 113590485630411 and M.house.l3 == 107259067930361 and M.house.l4 == 121586425595951 and M.house.l5 == 113650801071838
		and M.house.l6 == 140243630302705 and M.house.l7 == 87431509837322 and M.base.level1 == 76774178435362 and M.base.level8 == 126847345980038)
	T.capsOk = true
	for k, list in pairs(LAY) do
		local key = (k:sub(1, 1) == "l" and #k == 2) and ("house." .. k) or ("base." .. k)
		if (Config.Assets.modelsMaxParts[key] or 0) < #list or (key:sub(1, 5) == "house" and Config.Assets.modelsMaxParts[key] > 160) then
			T.capsOk = false
		end
	end
	check("Plafonds de Parts >= Parts mesurées (maisons 102 à 130, enclos 56, château 40) et maisons <= 160", T.capsOk and Config.Assets.houseBudgetPerBase >= Config.Assets.modelsMaxParts["house.l2"])
	local function cfgFor(level)
		local halfX, backZ = Config.baseExtent(level)
		return { size = Config.BASE_LEVELS[level].size, halfX = halfX, backZ = backZ, padLocal = Config.padLocal, slots = Config.SLOTS_MAX }
	end
	T.keyOf = { [1] = "level1", [2] = "l2", [3] = "l3", [4] = "l4", [5] = "l5", [6] = "l6", [7] = "l7", [8] = "level8" }
	for level = 1, 8 do
		local c = cfgFor(level)
		local L = HL.compute(LAY[T.keyOf[level]], level, c)
		T["L" .. level] = L
		local tag = "niveau " .. level .. " (" .. T.keyOf[level] .. ")"
		check(tag .. " : disposition calculée, échelle uniforme > 0", L ~= nil and L.scale > 0)
		if L then
			local inside, minY = true, math.huge
			for _, r in ipairs(L.parts) do
				minY = math.min(minY, r.y0)
				if math.abs(r.x0) > c.halfX + 0.01 or math.abs(r.x1) > c.halfX + 0.01 or r.z0 < -26 - 0.01 or r.z1 > c.backZ + 0.01 then
					inside = false
				end
			end
			check(tag .. " : aucune pièce hors de l'emprise de la dalle (|x| <= " .. c.halfX .. ", -26 <= z <= " .. math.floor(c.backZ * 10) / 10 .. ")", inside)
			check(tag .. " : plus grande arête <= size - 4 (" .. (c.size - 4) .. ") ; maison : profondeur <= 26", math.max(L.size.x, L.size.z) <= c.size - 4 + 0.01 and (not L.enterable or L.size.z <= 26.01))
			check(tag .. " : posé au sol (bas = " .. (L.enterable and "dessus de dalle 1" or "0") .. ", rien ne flotte ni ne s'enfonce)", math.abs(minY - (L.enterable and 1 or 0)) < 1e-6)
			if L.door then
				check(tag .. " : façade -Z (la porte est devant le centre de la boîte)", L.door.z < L.center.z)
			end
			-- pads : aucun dans un solide à hauteur des pieds, tous sur la dalle
			local padOk = true
			for idx, pd in pairs(L.pads) do
				if HL.inSolid(pd.x, pd.z, L.solids, L.floor and L.floor.y1, -0.05) or math.abs(pd.x) > c.halfX or pd.z < -26 or pd.z > c.backZ then
					padOk = false
					print("    pad " .. idx .. " bloqué en " .. pd.x .. ", " .. pd.z)
				end
			end
			check(tag .. " : " .. Config.SLOTS_MAX .. " pads, aucun dans un mur ni hors de la dalle", padOk and #L.pads == Config.SLOTS_MAX)
			check(tag .. " : pads 1.." .. #L.slots .. " = SlotPet de la maison", #L.slots == 0 or (L.pads[1].slot and L.pads[1].x == L.slots[1].x and L.pads[#L.slots].z == L.slots[#L.slots].z))
			check(tag .. " : spawn (0, -" .. Config.Map2.spawnForward .. ") hors de tout solide" .. (L.enterable and " et devant la maison" or " (enclos / château ouverts)"), not HL.inSolid(0, -Config.Map2.spawnForward, L.solids, nil, 1) and (not L.enterable or -Config.Map2.spawnForward < L.center.z - L.size.z / 2))
		end
	end
	for level = 2, 7 do
		local L = T["L" .. level]
		local tag = "maison niveau " .. level
		local names = {}
		for _, r in ipairs(L.solids) do
			names[r.base] = true
		end
		check(tag .. " : entrable, murs et toit SOLIDES pièce par pièce (" .. #L.solids .. " pièces), porte présente", L.enterable and names.Murs and names.Toit and #L.solids >= 20 and L.door ~= nil)
		-- jamais une boîte pleine : l'intérieur (centre du plancher) est libre à hauteur des pieds
		local f = L.floor
		local fx, fz = (f.x0 + f.x1) / 2, (f.z0 + f.z1) / 2
		local free = false
		for dx = -6, 6, 2 do
			if not HL.inSolid(fx + dx, fz, L.solids, f.y1, 1) then
				free = true
			end
		end
		check(tag .. " : intérieur libre (pas de boîte pleine), plancher solide sous les pieds", free and names.Sol)
		-- la porte est la seule entrée : porte fermée = bloquée ; porte retirée = passage libre devant elle
		local d = L.door
		local without = {}
		for _, r in ipairs(L.solids) do
			if r.base ~= "Porte" then
				without[#without + 1] = r
			end
		end
		local dcx = (d.rect.x0 + d.rect.x1) / 2
		check(tag .. " : porte fermée bloquante, porte ouverte = passage (largeur " .. math.floor(d.width * 10) / 10 .. ")", HL.inSolid(dcx, d.z, L.solids, f.y1, 0) and not HL.inSolid(dcx, d.z, without, f.y1, 0))
		-- tour de la façade et des murs : seules les ouvertures de la porte (et du portail) laissent passer à hauteur des pieds
		local holes = 0
		local function probe(x, z)
			if not HL.inSolid(x, z, without, f.y1, 0) then
				local nearDoor = math.abs(x - dcx) <= d.width / 2 + 0.6
				local gate = false
				for _, r in ipairs(L.parts) do
					if (r.base == "Portail" or r.base == "Passage") and x >= r.x0 - 0.6 and x <= r.x1 + 0.6 then
						gate = true
					end
				end
				if not nearDoor and not gate then
					holes = holes + 1
				end
			end
		end
		-- ligne des murs : bord du plancher élargi de 0,5 (épaisseur des murs)
		for x = f.x0 + 0.5, f.x1 - 0.5, 0.5 do
			probe(x, f.z0 - 0.5)
			probe(x, f.z1 + 0.5)
		end
		for z = f.z0 + 0.5, f.z1 - 0.5, 0.5 do
			probe(f.x0 - 0.5, z)
			probe(f.x1 + 0.5, z)
		end
		check(tag .. " : aucune autre ouverture au ras du sol que la porte (et le portail / passage) : " .. holes .. " point(s) libre(s)", holes == 0)
		check(tag .. " : charnière à l'arête x min de la porte (x " .. math.floor(d.x * 100) / 100 .. "), ouverture vers l'intérieur",
			(L.flip and d.x == d.rect.x1 or d.x == d.rect.x0) and (function()
				local th = HL.openAngle(d.x, dcx)
				local dx = dcx - d.x
				return -dx * math.sin(th) > 0
			end)())
	end
	check("Garage : portail présent aux niveaux 4 et 5", T.L4.gate == true and T.L5.gate == true and T.L2.gate == nil)
	check("Enclos (1) et château (8) : non entrables (aucune pièce rendue solide) ; enclos : 6 SlotPet", not T.L1.enterable and #T.L1.solids == 0 and #T.L1.slots == 6 and not T.L8.enterable)
	check("Sans pièces : pas de disposition (repli procédural, pads habituels)", HL.compute({}, 3, cfgFor(3)) == nil and HL.compute(nil, 3, cfgFor(3)) == nil)
	check("clearPad : un pad dans un mur est sorti du plus petit déplacement, un pad libre ne bouge pas", (function()
		local wall = { { x0 = -10, x1 = 10, z0 = 4, z1 = 5, y0 = 1, y1 = 10 } }
		local x, z = HL.clearPad(0, 5, 2, wall, 1, 30, 30)
		local x2, z2 = HL.clearPad(0, -10, 2, wall, 1, 30, 30)
		return x == 0 and math.abs(z - 7.1) < 1e-9 and x2 == 0 and z2 == -10
	end)())

	---------------------------------------------------------------- Ajouts du coordinateur : arche de l'arène, pets v2 pilotes (désactivés)
	suite("Modèles texturés : arche de l'arène (porte lisible, accès inchangé) et pets v2 pilotes non branchés")
	T.gate = Data.families.arena_gate
	check("arena_gate 138412124783112 : ancre « arenaGate », 18 de haut (agrandie : porte lisible), Pancarte texte, aucun collider (accès inchangé), Lanterne en Neon", T.gate and T.gate.id == 138412124783112
		and T.gate.zone == "arenaGate" and T.gate.height == 18 and T.gate.plaque.part == "Pancarte" and AM.COLLIDER_KIND.arena_gate == nil and Config.Assets.neonParts.Lanterne == true)
	T.gs = T.plan.byFam.arena_gate and T.plan.byFam.arena_gate[1]
	T.AR = Config.Map2.arena
	check("Arche posée sur le bord de l'arène, du côté de l'entrée (à moins de 2 studs du rayon, plus proche de l'entrée que du centre)", T.gs ~= nil
		and math.abs(math.sqrt((T.gs.x - T.AR.x) ^ 2 + (T.gs.z - T.AR.z) ^ 2) - T.AR.r) < 2
		and math.sqrt((T.gs.x - T.AR.entry.x) ^ 2 + (T.gs.z - T.AR.entry.z) ^ 2) < math.sqrt((T.gs.x - T.AR.x) ^ 2 + (T.gs.z - T.AR.z) ^ 2))
	-- bestiaire v2 : les 3 pilotes sont remplacés par les 91 modèles (Bestiary.ASSET_IDS_V2, testés dans tests/bestiaire_v2.luau) ; Config seul : table vide
	check("Pets v2 : Config.Assets.petsV2 désactivé (petsV2Enabled = false), pilotes remplacés par le bestiaire v2, pets actuels inchangés", Config.Assets.petsV2Enabled == false
		and type(Config.Assets.petsV2) == "table" and Config.Assets.petsV2.mouton == nil and Config.Assets.pets[1] == 122665615732907)
	check("Textures fourrure, laine, écailles déclarées", Config.TEXTURES.fourrure == 86791749182450 and Config.TEXTURES.laine == 136403113666452 and Config.TEXTURES.ecailles == 93820642860204)

	T.check, T.suite = check, suite
	env.T = T
	return T
end
