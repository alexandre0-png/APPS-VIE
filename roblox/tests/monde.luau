--!nocheck
-- Tests VAGUE 1 « MONDE » du correctif global : poche du château (mur médian, garde-corps, sauvetage), collisions, arène et voyages rapides, nids et
-- chemins, pets Blender (pivot, orientation, mutations), eau, décor. Rien n'est vu dans Studio : chaque jugement visuel est remplacé par une
-- propriété MESURABLE (hauteurs, collisions, budgets, couleurs).
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime } (tests/run.luau ou tests/run_monde.py).
-- Style : pas de `+=`, pas de `continue`, pas de math.atan2, gardes de type avant les comparaisons, état partagé dans la table T.
return function(env)
	local check, suite, luau, fs = env.check, env.suite, env.luau, env.fs
	local T = {}
	local function load(path, name, environment)
		return luau.load(fs.readFile(path), { debugName = name, environment = environment })()
	end
	local color3 = { fromRGB = function(r, g, b) return { R = r / 255, G = g / 255, B = b / 255 } end }
	T.loadConfig = function()
		return load("roblox/src/ReplicatedStorage/Config.lua", "Config", { Color3 = color3 })
	end
	local Config = T.loadConfig()
	local MapGeo = load("roblox/src/ReplicatedStorage/MapGeo.lua", "MapGeo")
	local Spawn = load("roblox/src/ReplicatedStorage/Spawn.lua", "Spawn")

	-- Roblox factice minimal pour les modules de décor (Scenery) : Parts = tables de propriétés, aucun service.
	local function vec(x, y, z)
		local v = { X = x, Y = y, Z = z }
		return setmetatable(v, {
			__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end,
			__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end,
			__mul = function(a, b)
				if type(b) == "number" then
					return vec(a.X * b, a.Y * b, a.Z * b)
				end
				return vec(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
			end,
		})
	end
	local function cf(x, y, z)
		local c = { Position = vec(x or 0, y or 0, z or 0), X = x or 0, Y = y or 0, Z = z or 0 }
		return setmetatable(c, {
			__mul = function(a, b)
				if type(b) == "table" and b.Position then
					return cf(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
				end
				return a
			end,
		})
	end
	T.vec, T.cf = vec, cf
	local enumMeta = { __index = function(t, k)
		local sub = setmetatable({}, { __index = function(_, k2) return k .. "." .. k2 end })
		rawset(t, k, sub)
		return sub
	end }
	local function newInstance(class)
		local o = { ClassName = class, attrs = {} }
		function o:SetAttribute(k, v) self.attrs[k] = v end
		function o:GetAttribute(k) return self.attrs[k] end
		function o:GetDescendants() return {} end
		return o
	end
	T.sceneryEnv = {
		Color3 = color3,
		Vector3 = { new = function(x, y, z) return vec(x or 0, y or 0, z or 0) end },
		Vector2 = { new = function(x, y) return { X = x, Y = y } end },
		CFrame = { new = function(x, y, z)
			if type(x) == "table" and x.X then
				return cf(x.X, x.Y, x.Z)
			end
			return cf(x, y, z)
		end, Angles = function() return cf(0, 0, 0) end, lookAt = function(p) return cf(p.X, p.Y, p.Z) end },
		Enum = setmetatable({}, enumMeta),
		Instance = { new = newInstance },
		UDim2 = { fromOffset = function() return {} end, fromScale = function() return {} end },
		UDim = { new = function() return {} end },
		ColorSequence = { new = function() return {} end },
		NumberRange = { new = function() return {} end },
		NumberSequence = { new = function() return {} end },
		NumberSequenceKeypoint = { new = function() return {} end },
		game = { GetService = function() return { AddTag = function() end } end },
	}
	T.helpers = function(list)
		local function mk(props)
			local o = newInstance("Part")
			for k, v in pairs(props) do
				o[k] = v
			end
			if o.CanCollide == nil then
				o.CanCollide = true -- défaut Roblox
			end
			list[#list + 1] = o
			return o
		end
		return { part = function(props) return mk(props) end, ball = function(props) return mk(props) end, tree = function() end, torch = function() end, sign = function() end }
	end
	local Scenery = load("roblox/src/ServerScriptService/Scenery.lua", "Scenery", T.sceneryEnv)
	T.Scenery = Scenery
	Scenery.BridgeKit = load("roblox/src/ReplicatedStorage/BridgeKit.lua", "BridgeKit") -- PASSE 4 DÉCOR : pas de `require` hors Roblox

	---------------------------------------------------------------- 1. Poche du château : mur médian, garde-corps, sauvetage
	suite("Vague 1 (1) : poche du château / Zed : plus de mur médian, aucune poche, garde-corps solides, sauvetage « eau / poche »")
	local G = MapGeo.new(Config)
	local pockets, walkable = G.pockets()
	local cellsIn = ((Config.Map2.bounds.x1 - Config.Map2.bounds.x0) / G.cell) * ((Config.Map2.bounds.z1 - Config.Map2.bounds.z0) / G.cell)
	check("Rivière du Nord : aucun mur invisible (Map2.riverWall = false) ; MapGeo.pockets : 0 case sans sortie, " .. walkable .. " cases atteintes depuis la place (> 60 % de la carte compacte V3)", Config.Map2.riverWall == false and #G.riverWalls(1) == 0 and #pockets == 0 and walkable > 0.6 * cellsIn)
	-- REFONTE V3 : points dérivés du pont de pierre du château (plus de coordonnées de l'ancienne carte 700 x 500) : les deux rives, à l'est du pont
	local cb, rv = Config.Map2.bridges[1], Config.Map2.rivers[1]
	local rz = rv.pts[1][2]
	local southX, southZ, northX, northZ = cb.x + 10, rz + rv.width / 2 + 3, cb.x + 10, rz - rv.width / 2 - 3
	check("Rives de la rivière à l'est du pont du château (" .. southX .. ", " .. southZ .. ") et (" .. northX .. ", " .. northZ .. ") : atteignables, pas une poche", cb.stone == true and G.reachable(southX, southZ) == true and G.reachable(northX, northZ) == true and G.enclosed(southX, southZ) == false and G.enclosed(northX, northZ) == false)
	-- le détecteur trouve bien une poche quand on la crée (copie de Config) : sans le pont de pierre, le plateau du château est coupé du reste
	local Old = T.loadConfig()
	table.remove(Old.Map2.bridges, 1)
	local Gold = MapGeo.new(Old, true)
	local pOld = Gold.pockets()
	local inStrip, outStrip = 0, 0
	for _, p in ipairs(pOld) do
		if p.x >= Old.Map2.castle.x0 - 8 and p.x <= Old.Map2.castle.x1 + 8 and p.z >= Old.Map2.castle.z0 - 8 and p.z <= Old.Map2.castle.z1 + 8 then
			inStrip = inStrip + 1
		else
			outStrip = outStrip + 1
		end
	end
	check("Détecteur de poches (pont de pierre retiré dans une COPIE de Config) : le plateau du château devient une poche (" .. #pOld .. " cases, " .. inStrip .. " sur le plateau, " .. outStrip .. " ailleurs) ; la cour de Zed y est", #pOld > 50 and inStrip >= 200 and outStrip == 0 and Gold.enclosed(Old.TERR.zed.x, Old.TERR.zed.z) == true and Gold.reachable(Old.TERR.zed.x, Old.TERR.zed.z) == false)
	check("MapGeo.enclosed : entrées invalides (nil, NaN, chaîne, hors carte) -> faux sans erreur", G.enclosed(nil, 0) == false and G.enclosed(0 / 0, 0) == false and G.enclosed("1", 2) == false and G.enclosed(5000, 5000) == false)
	-- plumes, arrivées de voyage, spawns, secrets : jamais dans une poche
	T.okReach = true
	for _, f in ipairs(G.featherList) do
		if G.enclosed(f.x, f.z) then
			T.okReach = false
		end
	end
	for _, b in ipairs(G.bases) do
		if G.enclosed(b.spawn.x, b.spawn.z) then
			T.okReach = false
		end
	end
	check("Plumes, spawns des bases : aucun dans une poche (voyages rapides retirés : refonte v3)", T.okReach)
	-- garde-corps des ponts
	T.woodBridges = 0
	for _, b in ipairs(Config.Map2.bridges) do
		T.woodBridges = T.woodBridges + (b.stone and 0 or 1)
	end
	local parts = {}
	local okR, nR = pcall(Scenery.rivers, T.helpers(parts), {}, Config, G)
	local guards, stoneRails, walls, maxH = 0, 0, 0, 0
	for _, p in ipairs(parts) do
		if p.Name == "BridgeGuard" and p.CanCollide == true and p.Transparency == 1 then
			guards = guards + 1
			maxH = math.max(maxH, p.Size.Y)
		elseif p.Name == "CastleBridgeRail" and p.CanCollide == true and p.Size.Y >= Scenery.RAIL_H then
			stoneRails = stoneRails + 1
		elseif p.Name == "RiverWall" and p.Transparency == 1 then
			walls = walls + 1
		end
	end
	check("Scenery.rivers : 2 garde-corps SOLIDES de " .. tostring(Scenery.RAIL_H) .. " studs par pont de bois (" .. guards .. "), 2 rails solides du pont de pierre (" .. stoneRails .. "), aucun mur invisible (" .. walls .. "), compte exact (" .. tostring(nR) .. " = " .. #parts .. ")", okR and nR == #parts and guards == 2 * T.woodBridges and stoneRails == 2 and walls == 0 and Scenery.RAIL_H >= 3.2 and maxH >= 3.2)
	-- sauvetage « eau / poche »
	local cfg = Spawn.PRESETS.game
	local st = { hasChar = true, alive = true, x = 300, y = 3, z = -120, vy = 0, enclosed = true, enclosedFor = cfg.pocketSeconds, inWater = false }
	check("Spawn.rescueReason : coincé dans une poche depuis " .. tostring(cfg.pocketSeconds) .. " s -> « pocket » ; dans l'eau -> « water » ; avant le délai -> rien", Spawn.rescueReason(st, cfg) == "pocket" and Spawn.rescueReason({ hasChar = true, alive = true, x = 1, y = 3, z = 1, vy = 0, enclosed = true, enclosedFor = 5, inWater = true }, cfg) == "water" and Spawn.rescueReason({ hasChar = true, alive = true, x = 1, y = 3, z = 1, vy = 0, enclosed = true, enclosedFor = cfg.pocketSeconds - 0.5 }, cfg) == nil)
	check("Spawn.rescueReason : hors poche ou sans réglage (hub) -> rien ; champs absents ou d'un mauvais type -> rien, sans erreur", Spawn.rescueReason({ hasChar = true, alive = true, x = 1, y = 3, z = 1, vy = 0, enclosed = false, enclosedFor = 99 }, cfg) == nil and Spawn.rescueReason({ hasChar = true, alive = true, x = 1, y = 3, z = 1, vy = 0, enclosed = true, enclosedFor = 99 }, Spawn.PRESETS.hub) == nil and Spawn.rescueReason({ hasChar = true, alive = true, x = 1, y = 3, z = 1, vy = 0, enclosed = true, enclosedFor = "9" }, cfg) == nil)
	check("Spawn.rescueTarget : poche / eau -> dernier point sûr s'il existe, sinon point de départ ; chute dans le vide -> point de départ", Spawn.rescueTarget("pocket", true) == "lastSafe" and Spawn.rescueTarget("water", true) == "lastSafe" and Spawn.rescueTarget("pocket", false) == "spawn" and Spawn.rescueTarget("void", true) == "spawn")
	check("Spawn.isSafeSpot : posé hors poche et hors de l'eau = sûr ; en chute, dans l'eau, dans une poche, mort -> non", Spawn.isSafeSpot({ hasChar = true, alive = true, x = 0, y = 3, z = 0, vy = 0 }, cfg) == true and Spawn.isSafeSpot({ hasChar = true, alive = true, x = 0, y = 3, z = 0, vy = -30 }, cfg) == false and Spawn.isSafeSpot({ hasChar = true, alive = true, x = 0, y = 3, z = 0, vy = 0, inWater = true }, cfg) == false and Spawn.isSafeSpot({ hasChar = true, alive = true, x = 0, y = 3, z = 0, vy = 0, enclosed = true }, cfg) == false and Spawn.isSafeSpot({ hasChar = true, alive = false, x = 0, y = 3, z = 0, vy = 0 }, cfg) == false)
	local srcGuard = fs.readFile("roblox/src/ReplicatedStorage/SpawnGuard.lua")
	check("SpawnGuard : la boucle serveur calcule la poche (MapGeo.enclosed) et l'eau, mémorise le dernier point sûr et le libère au départ du joueur", srcGuard:find("geo.enclosed(x, z)", 1, true) ~= nil and srcGuard:find("Spawn.isSafeSpot(st, cfg)", 1, true) ~= nil and srcGuard:find("lastSafe[player] = nil", 1, true) ~= nil and srcGuard:find("Spawn.rescueTarget(reason", 1, true) ~= nil)

	---------------------------------------------------------------- 2. Collisions : colliders invisibles des modèles Blender, maisons solides
	suite("Vague 1 (2) : collisions (colliders invisibles des arbres, rochers, cabanes ; maisons solides ; budgets mesurés)")
	local AssetsMod = load("roblox/src/ReplicatedStorage/Assets.lua", "Assets")
	T.A = AssetsMod
	local tr = AssetsMod.colliderSpec("tree", 6, 11, 6)
	check("Arbre : cylindre de tronc de " .. AssetsMod.TRUNK .. " de diamètre, 6 de haut au plus, posé au sol (centre à mi-hauteur)", tr ~= nil and tr.shape == "cyl" and tr.sx == 1.4 and tr.sz == 1.4 and tr.sy == 6 and tr.y == 3 and AssetsMod.colliderSpec("tree", 3, 5, 3).sy == 3)
	local rk = AssetsMod.colliderSpec("rock", 5, 3, 4)
	check("Rocher : boîte (80 % de l'emprise) au-delà de 2 studs de haut ; un caillou de 1,5 reste franchissable (aucun collider)", rk ~= nil and rk.shape == "box" and math.abs(rk.sx - 4) < 1e-9 and rk.sy == 3 and AssetsMod.colliderSpec("rock", 5, 1.5, 4) == nil)
	local hu = AssetsMod.colliderSpec("hut", 10, 14, 8)
	check("Cabane / puits / étal : boîte de 85 % de l'emprise, 9 de haut au plus", hu ~= nil and hu.sy == 9 and math.abs(hu.sx - 8.5) < 1e-9 and AssetsMod.colliderSpec("box", 4, 3, 4).sy == 3)
	check("Aucun collider pour un buisson, une barrière, une lanterne (banc texturé : boîte, lot modèles texturés) ; mesures absurdes (0, NaN, nil, chaîne) -> aucun, sans erreur", AssetsMod.colliderSpec(nil, 1, 1, 1) == nil and AssetsMod.COLLIDER_KIND.bush == nil and AssetsMod.COLLIDER_KIND.fence == nil and AssetsMod.COLLIDER_KIND.bench_park == "box" and AssetsMod.COLLIDER_KIND.lantern_post == nil and AssetsMod.colliderSpec("tree", 0, 5, 1) == nil and AssetsMod.colliderSpec("tree", 0 / 0, 5, 1) == nil and AssetsMod.colliderSpec("tree", nil, 5, 1) == nil and AssetsMod.colliderSpec("rock", "5", 5, 5) == nil)
	check("Catégories : arbres du plan (tree, fir) et des familles Decor (tree_*), rochers, cabanes, puits, étals ; plafond " .. AssetsMod.COLLIDER_MAX .. " par catégorie", AssetsMod.COLLIDER_MAX == 50 and AssetsMod.COLLIDER_KIND.tree == "tree" and AssetsMod.COLLIDER_KIND.fir == "tree" and AssetsMod.COLLIDER_KIND.tree_pine_tier == "tree" and AssetsMod.COLLIDER_KIND.rock == "rock" and AssetsMod.COLLIDER_KIND.boulder_cluster == "rock" and AssetsMod.COLLIDER_KIND.hut == "hut" and AssetsMod.COLLIDER_KIND.well_roofed == "box")
	local srcB = fs.readFile("roblox/src/ServerScriptService/Builder.lua")
	T.srcB = srcB
	check("Builder : maisons de repli solides (socle, murs, toits, cheminée, garage, perron, terrasse, enclos du niveau 1) ; porte et fenêtres décoratives", srcB:find("CanCollide = Builder.HOUSE_SOLID[name] == true", 1, true) ~= nil and srcB:find("HouseWall = true", 1, true) ~= nil and srcB:find("HouseDoor = true", 1, true) == nil)
	check("Builder : chaque pose de dressWorld appelle AssetsMod.addCollider (dossier PropColliders, hors budgets du décor) ; Decor reçoit deps.collide", srcB:find("AssetsMod.addCollider(key, clone, x, z, gy or 0, rot, colliders, Builder.colliderCounts, Builder.decorColliderCounts)", 1, true) ~= nil and srcB:find("collide = collide", 1, true) ~= nil and fs.readFile("roblox/src/ServerScriptService/Decor.lua"):find("pcall(deps.collide, famName, clone, x, z, y, rot, folder, handle.colliders)", 1, true) ~= nil)
	-- démarrage réel (vrai Main, chargeur factice) : colliders posés, invisibles, solides, comptés, jamais sur un chemin ni dans l'eau
	T.RT = env.newRuntime({ fs = fs, luau = luau, placeId = Config.Game.Places.game })
	if T.RT then
		local RT = T.RT
		local main = RT.buildTree("roblox/src", false)
		RT.task.spawn(function()
			RT.runScript(main)
		end)
		RT.step(40)
		local list, bad, onPath, kinds, all = {}, 0, 0, {}, 0
		for _, d in ipairs(RT.services.Workspace:GetDescendants()) do
			local pr = rawget(d, "__props")
			if d.ClassName == "Part" or d.ClassName == "MeshPart" then
				all = all + 1
			end
			if type(pr.Name) == "string" and pr.Name:sub(1, 9) == "Collider_" then
				list[#list + 1] = pr
				local k = pr.Name:sub(10)
				kinds[k] = (kinds[k] or 0) + 1
				if pr.CanCollide ~= true or pr.Transparency ~= 1 or pr.Anchored ~= true or pr.CanQuery ~= false then
					bad = bad + 1
				end
				local pos = pr.CFrame and pr.CFrame.Position
				if pos and (G.pathEdgeDist(pos.X, pos.Z) < 0 or G.waterEdgeDist(pos.X, pos.Z, false) < 0) then
					onPath = onPath + 1
				end
			end
		end
		local maxK = 0
		local txt = {}
		for k, n in pairs(kinds) do
			maxK = math.max(maxK, n)
			txt[#txt + 1] = k .. " " .. n
		end
		table.sort(txt)
		print("  [vague 1] colliders : " .. #list .. " (" .. table.concat(txt, ", ") .. ") ; Parts de la scène : " .. all .. " (plafond mobile " .. Config.Map.totalBudgetParts .. ")")
		print("  [vague 1] colliders mal réglés : " .. bad .. ", sur un chemin ou dans l'eau : " .. onPath)
		check("Démarrage réel : " .. #list .. " colliders posés, tous invisibles, solides, ancrés, sans requête ; au plus " .. AssetsMod.COLLIDER_MAX .. " par catégorie ; aucun sur un chemin ni dans l'eau", #list > 0 and bad == 0 and maxK <= AssetsMod.COLLIDER_MAX and onPath == 0)
		check("Démarrage réel : Parts de la scène (" .. all .. ") <= plafond mobile " .. Config.Map.totalBudgetParts, all <= Config.Map.totalBudgetParts)
		check("Démarrage réel : aucune erreur serveur" .. (#RT.errors == 0 and "" or " : " .. tostring(RT.errors[1])), #RT.errors == 0)
	end

	---------------------------------------------------------------- 3. Arène et voyages rapides : rien sous le sol
	suite("Vague 1 (3) : arène (étiquettes, drapeaux, panneaux au-dessus du sol)")
	check("MapGeo.raiseAbove : sous le sol + 1 -> relevé à sol + 1 (décalage mesuré) ; au-dessus -> inchangé ; entrées invalides -> inchangé, décalage 0", (function()
		local a, da = MapGeo.raiseAbove(-2, 0, 1)
		local b, db = MapGeo.raiseAbove(12, 10, 1)
		local c, dc = MapGeo.raiseAbove(5, 0, 1)
		local _, dd = MapGeo.raiseAbove(nil, 0, 1)
		local _, de = MapGeo.raiseAbove(0 / 0, 0, 1)
		return a == 1 and da == 3 and b == 12 and db == 0 and c == 5 and dc == 0 and dd == 0 and de == 0 and MapGeo.raiseAbove(9.5, 10) == 11
	end)())
	check("Voyages rapides retirés (refonte v3) : MapGeo n'expose plus de portails, d'arches de base ni de destinations de voyage", G.portals == nil and G.homeArches == nil and G.travelSpots == nil)
	T.DD = load("roblox/src/ReplicatedStorage/DecorData.lua", "DecorData")
	check("Colisée Blender : bas du modèle (y0 = " .. tostring(T.DD.families.arena_colosseum.y0) .. ") au-dessus du sable procédural opaque (dessus 0,27) qui recouvrait son sol et son inscription", T.DD.families.arena_colosseum.y0 >= 0.28)
	local arenaParts = {}
	T.AG = load("roblox/src/ReplicatedStorage/ArenaGate.lua", "ArenaGate")
	Scenery.arena(T.helpers(arenaParts), {}, Config, T.AG)
	T.signOk = false
	for _, p in ipairs(arenaParts) do
		if p.Name == "ArenaSign" and p.Position.Y - p.Size.Y / 2 >= -1e-9 then
			T.signOk = true
		end
	end
	check("Panneau procédural de l'arène : poteau posé sur le sol (bas >= 0)", T.signOk)

	---------------------------------------------------------------- 3b. Retour Studio (refonte v3) : entrée de l'arène dégagée, panneau propre
	suite("Refonte v3 : entrée de l'arène (passage >= 10 x 12, aucune pièce solide dans le couloir, ouverture centrée, pierre non saturée, panneau « Arène des pets »)")
	do
		local AG, A = T.AG, Config.Map2.arena
		local P = AG.plan(A)
		local cor = AG.corridor(A)
		local Ps = AG.PASSAGE
		check("Passage : largeur " .. Ps.width .. " (>= " .. Ps.minWidth .. "), hauteur libre sous le linteau " .. (P.lintel.y - P.lintel.thick / 2) .. " (>= " .. Ps.minHeight .. ") ; minima du cahier >= 10 et >= 12",
			Ps.minWidth >= 10 and Ps.minHeight >= 12 and Ps.width >= Ps.minWidth and cor.half * 2 >= Ps.minWidth and P.lintel.y - P.lintel.thick / 2 >= Ps.minHeight and Ps.height >= Ps.minHeight)
		T.gapOk, T.gapWhy = true, ""
		for _, rg in ipairs(AG.rings(A)) do
			local R = AG.ring(A, rg.radius, rg.segs, rg.thick)
			local chord = 2 * rg.radius * math.sin(R.gap)
			if #R.list ~= rg.segs or chord < Ps.width then
				T.gapOk, T.gapWhy = false, T.gapWhy .. " " .. rg.name .. "@" .. rg.radius .. " corde " .. string.format("%.1f", chord)
			end
		end
		check("Couronnes (gradins x2, mur) : ouverture symétrique autour de l'axe d'entrée, corde >= largeur du passage" .. T.gapWhy, T.gapOk)
		T.boxes = AG.solidBoxes(A)
		T.hitNames = {}
		for _, b in ipairs(T.boxes) do
			if AG.boxHitsCorridor(b, cor, 0) then
				T.hitNames[#T.hitNames + 1] = b.name
			end
		end
		T.lineHits = {}
		local r = cor.r1
		while r >= cor.r0 do
			local x, z = A.x + cor.ux * r, A.z + cor.uz * r
			for _, b in ipairs(T.boxes) do
				if AG.pointInBox(b, x, z, 1) then -- 1 stud : rayon du personnage
					T.lineHits[#T.lineHits + 1] = b.name .. "@" .. string.format("%.1f", r)
				end
			end
			r = r - 0.5
		end
		check("Couloir (du sable à 10 studs devant les piliers, " .. #T.boxes .. " pièces solides mesurées) : aucune pièce solide dedans" .. (#T.hitNames == 0 and "" or " : " .. table.concat(T.hitNames, ", ")), #T.hitNames == 0 and #T.boxes > 40)
		check("Ligne centrale du passage (chemin -> intérieur, pas de 0,5 stud, personnage de rayon 1) : aucune pièce solide" .. (#T.lineHits == 0 and "" or " : " .. table.concat(T.lineHits, ", ")), #T.lineHits == 0)
		-- non-régression : l'ancienne ouverture (segment le plus proche de l'axe) laissait le mur mordre sur le couloir
		T.oldHit = false
		do
			local segs, radius, thick = 16, A.r - 2, 3
			local ex, ez = A.entry.x - A.x, A.entry.z - A.z
			local el = math.sqrt(ex * ex + ez * ez)
			for k = 0, segs - 1 do
				local a0, a1 = k / segs * math.pi * 2, (k + 1) / segs * math.pi * 2
				local am = (a0 + a1) / 2
				if (math.cos(am) * ex + math.sin(am) * ez) / el < math.cos(math.pi / segs * 1.2) then
					local ax, az = A.x + math.cos(a0) * radius, A.z + math.sin(a0) * radius
					local bx, bz = A.x + math.cos(a1) * radius, A.z + math.sin(a1) * radius
					local len = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2) + 0.8 + thick * math.tan(math.pi / segs)
					local box = { cx = (ax + bx) / 2, cz = (az + bz) / 2, ax = (bx - ax) / math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2), az = (bz - az) / math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2), hu = len / 2, hv = thick / 2 }
					if AG.boxHitsCorridor(box, cor, 0) then
						T.oldHit = true
					end
				end
			end
		end
		check("Non-régression : le détecteur voit bien l'ancien défaut (mur de l'ancienne ouverture décalée dans le couloir de 14 studs)", T.oldHit)
		T.latOk = #P.pylons == 2 and math.abs(P.pylons[1].x + P.pylons[2].x - 2 * (A.x + P.ux * (A.r + 1))) < 1e-6 and P.lateral - P.pylons[1].size / 2 >= Ps.width / 2 + 2
		local bdx, bdz = P.board.x - A.x, P.board.z - A.z
		T.boardLat = math.abs(bdx * P.nx + bdz * P.nz)
		check("Piliers symétriques de part et d'autre de l'axe, à au moins 2 studs du passage ; panneau sur le côté (" .. string.format("%.1f", T.boardLat) .. " studs de l'axe, hors chemin)", T.latOk and T.boardLat - P.board.w / 2 >= Config.Map2.pathHalf + 2)
		T.lumOk = AG.luma(AG.STONE[1], AG.STONE[2], AG.STONE[3]) <= AG.MAX_LUMA and AG.MAX_LUMA <= 230
		for _, rg in ipairs(AG.rings(A)) do
			if AG.luma(rg.color[1], rg.color[2], rg.color[3]) > AG.MAX_LUMA then
				T.lumOk = false
			end
		end
		for _, p in ipairs(arenaParts) do
			local c = p.Color
			if type(c) == "table" and type(c.R) == "number" and p.Material ~= "Material.Neon" and AG.luma(c.R * 255, c.G * 255, c.B * 255) > AG.MAX_LUMA then
				T.lumOk = false
			end
		end
		local wr, wg, wb = AG.soften(255, 255, 255)
		check("Pierre claire non saturée : toutes les pièces de l'arène (hors néon) <= " .. AG.MAX_LUMA .. " de luminance ; blanc pur ramené à " .. string.format("%.0f", AG.luma(wr, wg, wb)) .. " (même teinte)", T.lumOk and AG.luma(wr, wg, wb) <= AG.MAX_LUMA + 1e-6 and math.abs(wr - wb) < 1e-6)
		T.names = {}
		for _, p in ipairs(arenaParts) do
			T.names[p.Name] = T.names[p.Name] or p
		end
		local arch, board = T.names.ArenaArch, T.names.ArenaBoard
		check("Linteau sans collision ni requête (la caméra ne s'y accroche pas) ; planche du panneau sans collision ; dalle d'entrée continue (du sable au bout du chemin)",
			arch ~= nil and arch.CanCollide == false and arch.CanQuery == false and board ~= nil and board.CanCollide == false and T.names.ArenaEntryPaving ~= nil
			and P.paving.len >= (A.r + 4) - (A.sand - 1) - 1e-6 and P.paving.w >= Ps.width)
		local txt = AG.BOARD.text
		check("Panneau « " .. txt .. " » : texte exact, UTF-8 valide, aucun caractère de contrôle ni emoji (lettres nettes sur planche opaque)",
			txt == "Arène des pets" and utf8.len(txt) == 14 and txt:find("[%c]") == nil)
		check("Caméra : estompe le colisée dans l'entrée et dans l'épaisseur des murs, jamais sur la place ni au milieu du sable ; entrées invalides -> non",
			AG.cameraFade(A, A.entry.x, 8, A.entry.z) == true and AG.cameraFade(A, A.x + P.ux * (A.r - 4) + P.nx * 20, 10, A.z + P.uz * (A.r - 4) + P.nz * 20) == true
			and AG.cameraFade(A, 0, 10, 0) == false and AG.cameraFade(A, A.x, 10, A.z) == false and AG.cameraFade(A, nil, 1, 1) == false and AG.cameraFade(A, 0 / 0, 1, 1) == false)
	end
	if T.RT then
		local A = Config.Map2.arena
		local cor = T.AG.corridor(A)
		local hits, n = {}, 0
		local textOk = false
		local parts = {}
		for _, d in ipairs(T.RT.services.Workspace:GetDescendants()) do
			if d:IsA("BasePart") then
				local pr = rawget(d, "__props")
				if pr.CanCollide ~= false and pr.Size and (pr.CFrame or pr.Position) then
					parts[#parts + 1] = pr
				end
			elseif d.ClassName == "TextLabel" then
				local pr = rawget(d, "__props")
				local g = pr.Parent
				local gp = g and rawget(g, "__props")
				local bp = gp and gp.Parent and rawget(gp.Parent, "__props")
				if g and g.ClassName == "SurfaceGui" and bp and bp.Name == "ArenaBoard" and pr.Text == "Arène des pets" then
					textOk = true
				end
			end
		end
		local r = cor.r1
		while r >= cor.r0 do
			local x, z = A.x + cor.ux * r, A.z + cor.uz * r
			for _, y in ipairs({ 2.5, 6, 11 }) do
				n = n + 1
				for _, pr in ipairs(parts) do
					local c = pr.Position
					if pr.CFrame and (not c or (c.X == 0 and c.Y == 0 and c.Z == 0)) then
						c = pr.CFrame.Position
					end
					local lf = pr.CFrame and rawget(pr.CFrame, "LookFlat")
					local dx, dy, dz = x - c.X, y - c.Y, z - c.Z
					local lx, lz = dx, dz
					if lf then
						local fl = math.sqrt(lf[1] ^ 2 + lf[2] ^ 2)
						if fl > 1e-9 then
							local fx, fz = lf[1] / fl, lf[2] / fl
							lx, lz = dx * -fz + dz * fx, dx * fx + dz * fz
						end
					end
					if math.abs(lx) < pr.Size.X / 2 + 1 and math.abs(dy) < pr.Size.Y / 2 and math.abs(lz) < pr.Size.Z / 2 + 1 then
						hits[#hits + 1] = tostring(pr.Name) .. "@" .. string.format("%.0f", r)
					end
				end
			end
			r = r - 1
		end
		check("Démarrage réel : ligne centrale de l'entrée de l'arène (" .. n .. " points, du sable à 10 studs devant les piliers, à 2,5 / 6 / 11 studs) : aucune pièce solide" .. (#hits == 0 and "" or " : " .. table.concat(hits, ", ", 1, math.min(#hits, 8))), #hits == 0 and n > 30)
		check("Démarrage réel : planche « Arène des pets » posée avec son texte (SurfaceGui sur ArenaBoard)", textOk)
	end
	if T.RT then
		local bad, seen = 0, 0
		for _, d in ipairs(T.RT.services.Workspace:GetDescendants()) do
			if d.ClassName == "BillboardGui" then
				local pr = rawget(d, "__props")
				local a = pr.Adornee or pr.Parent
				local ap = a and rawget(a, "__props")
				local pos = ap and (ap.Position or (ap.CFrame and ap.CFrame.Position))
				local off = pr.StudsOffsetWorldSpace
				if pos and type(pos.Y) == "number" and off and type(off.Y) == "number" and type(pos.X) == "number" and math.abs(pos.X) <= 350 and math.abs(pos.Z) <= 250 then
					seen = seen + 1
					if pos.Y + off.Y < G.groundY(pos.X, pos.Z) + 1 - 1e-6 then
						bad = bad + 1
					end
				end
			end
		end
		check("Démarrage réel : " .. seen .. " étiquettes de la carte mesurées, aucune sous le sol local + 1 (" .. bad .. ")", seen > 20 and bad == 0)
		check("Builder.groundSafety appelé après la carte, le décor et l'arène", srcB:find("result.groundFixes = Builder.groundSafety(world)", 1, true) ~= nil and select(2, srcB:gsub("Builder.groundSafety%(world%)", "")) >= 3)
	end

	---------------------------------------------------------------- 4. Nids, marches des bases, chemins
	suite("Vague 1 (4) : nids posés, marche devant les bases, chemins arrêtés au bord des plateformes, dalles des chemins voisins conservées")
	check("Nids : tertre posé sur l'herbe (centre 0,35, épaisseur 0,7 -> bas à 0) ; paille au-dessus du tertre", srcB:find("CFrame.new(nx, dy + 0.35, nz)", 1, true) ~= nil and srcB:find("CFrame.new(nx, dy + Builder.NEST_STRAW_Y, nz)", 1, true) ~= nil and srcB:find("Builder.NEST_STRAW_Y = 0.72", 1, true) ~= nil and srcB:find("CFrame.new(nx, 1, nz)", 1, true) == nil)
	check("Bases : une marche d'accès (BaseStep, dessus à 0,5) devant chaque plateforme, dans l'axe du spawn", srcB:find("Name = \"BaseStep\"", 1, true) ~= nil and srcB:find("CFrame.new(0, 0.25, -half - 1.2)", 1, true) ~= nil)
	local half = Config.Map2.basePlatform / 2
	T.trimOk = true
	for i, b in ipairs(G.bases) do
		for _, from in ipairs({ { 0, 0 }, { b.x + 100, b.z + 37 }, { b.x - 60, b.z + 90 } }) do
			local x, z = Scenery.trimToBase(G, half, from[1], from[2], b.x, b.z)
			local a, sd = G.baseLocal(i, x, z)
			if math.abs(math.max(math.abs(a), math.abs(sd)) - (half + 0.5)) > 1e-6 then
				T.trimOk = false
			end
		end
	end
	local tx, tz = Scenery.trimToBase(G, half, 0, 0, 50, 50)
	check("Scenery.trimToBase : un chemin qui vise le centre d'une base s'arrête au bord de sa plateforme (+ 0,5), quel que soit l'angle d'arrivée ; ailleurs inchangé", T.trimOk and tx == 50 and tz == 50)
	local pparts = {}
	local okP, nP = pcall(Scenery.paths, T.helpers(pparts), {}, Config, G)
	T.under, T.tagged = 0, 0
	for _, p in ipairs(pparts) do
		if p.attrs.Path ~= nil then
			T.tagged = T.tagged + 1
		end
		if p.Name == "PathStone" or p.Name == "DirtPath" then
			for i = 1, #G.bases do
				if p.Position and G.distToBase(i, p.Position.X, p.Position.Z, half - 0.5) <= 0 then
					T.under = T.under + 1
				end
			end
		end
	end
	check("Scenery.paths : " .. tostring(nP) .. " dalles, toutes marquées de leur chemin (attribut Path : " .. T.tagged .. "), aucun milieu de dalle sous une plateforme (" .. T.under .. ")", okP and nP == #pparts and T.tagged == #pparts and T.under == 0)
	check("dressPaths : ne retire que les dalles du chemin habillé (attribut Path) et ne pose aucune tuile sous une plateforme", srcB:find("d:GetAttribute(\"Path\") == path.name", 1, true) ~= nil and srcB:find("Gp.distToBase(bi, t.x, t.z, Config.Map2.basePlatform / 2) <= 0", 1, true) ~= nil)
	---------------------------------------------------------------- 5. Pets Blender : mutations, pivot au sol, orientation
	suite("Vague 1 (5) : pets Blender (mutation appliquée hors yeux et accents sombres, pivot au bas de la boîte, orientation par espèce, budget 40)")
	local A = T.A
	local function c(hex)
		local r, g, b = A.parseColorSuffix("x__" .. hex)
		return { R = r / 255, G = g / 255, B = b / 255 }
	end
	-- mouton Blender livré (24 Parts) : pièces nommées Nom__RRGGBB (doublons d'import .001)
	T.sheep = {
		{ "Corps__FAFAFA", 3, 2, 4 }, { "Laine__FAFAFA", 3.4, 1.6, 3.6 }, { "Laine__FAFAFA.001", 1, 1, 1 }, { "Laine__FAFAFA.002", 1, 1, 1 }, { "Laine__FAFAFA.003", 1, 1, 1 },
		{ "Laine__FAFAFA.004", 1, 1, 1 }, { "Laine__FAFAFA.005", 1, 1, 1 }, { "Laine__FAFAFA.006", 1, 1, 1 }, { "Tete__3A3A42", 1.2, 1.2, 1.2 }, { "Nez__2A2A2E", 0.4, 0.3, 0.2 },
		{ "Yeux__1A1A1E", 0.2, 0.2, 0.1 }, { "Yeux__1A1A1E.001", 0.2, 0.2, 0.1 }, { "Oreilles__3A3A42", 0.5, 0.2, 0.3 }, { "Oreilles__3A3A42.001", 0.5, 0.2, 0.3 },
		{ "Pattes__3A3A42", 0.4, 1, 0.4 }, { "Pattes__3A3A42.001", 0.4, 1, 0.4 }, { "Pattes__3A3A42.002", 0.4, 1, 0.4 }, { "Pattes__3A3A42.003", 0.4, 1, 0.4 },
		{ "Queue__FAFAFA", 0.5, 0.5, 0.4 }, { "Laine__FAFAFA.007", 1, 1, 1 }, { "Laine__FAFAFA.008", 1, 1, 1 }, { "Laine__FAFAFA.009", 1, 1, 1 }, { "Laine__FAFAFA.010", 1, 1, 1 }, { "Laine__FAFAFA.011", 1, 1, 1 },
	}
	local info, names = {}, {}
	for i, q in ipairs(T.sheep) do
		info[i] = { name = q[1], color = c(q[1]:match("__(%x%x%x%x%x%x)")), volume = q[2] * q[3] * q[4] }
		names[i] = A.baseName(q[1])
	end
	local tg = A.mutationTargets(info)
	local hit = {}
	for _, i in ipairs(tg) do
		hit[names[i]] = (hit[names[i]] or 0) + 1
	end
	check("Mutation du mouton (24 Parts) : Corps, Laine (12) et Queue teints ; Tête, Pattes, Oreilles sombres, Yeux et Nez jamais", #T.sheep == 24 and hit.Corps == 1 and hit.Laine == 12 and hit.Queue == 1 and hit.Tete == nil and hit.Pattes == nil and hit.Oreilles == nil and hit.Yeux == nil and hit.Nez == nil)
	check("Mutation d'un pet entièrement sombre (corbeau) : toutes les pièces sauf yeux / bec teintées (la mutation reste visible)", (function()
		local r = A.mutationTargets({ { name = "Corps__202024", color = c("202024") }, { name = "Ailes__18181C", color = c("18181C") }, { name = "Bec__E0A020", color = c("E0A020") }, { name = "Yeux__F0F0F0", color = c("F0F0F0") } })
		return #r == 2 and r[1] == 1 and r[2] == 2
	end)())
	check("Mutation : liste vide ou couleurs absentes -> pas d'erreur (pièces sans couleur = claires)", #A.mutationTargets({}) == 0 and #A.mutationTargets(nil) == 0 and #A.mutationTargets({ { name = "Corps" } }) == 1)
	check("Pièce principale (étiquette et pivot) : la plus volumineuse hors yeux / nez (Corps 3 x 2 x 4 du mouton)", A.primaryIndex(info) == 1 and A.primaryIndex({ { name = "Yeux__000000", volume = 99 }, { name = "Corps__FFFFFF", volume = 1 } }) == 2 and A.primaryIndex({}) == nil)
	local p0, y0, r0 = A.petOrientation(Config.petOrient, 28)
	local p1, y1 = A.petOrientation({ [12] = { yaw = 90, pitch = -90 } }, 12)
	check("Orientation : Config.petOrient vide par défaut (face -Z) ; exception par espèce en degrés -> radians ; entrées invalides -> 0", type(Config.petOrient) == "table" and p0 == 0 and y0 == 0 and r0 == 0 and math.abs(y1 - math.pi / 2) < 1e-9 and math.abs(p1 + math.pi / 2) < 1e-9 and A.petOrientation(nil, 1) == 0 and A.petOrientation({ [1] = { yaw = "x" } }, 1) == 0)
	check("Budget : le mouton (24 Parts) tient sous le plafond des pets du Bestiaire (" .. tostring(Config.Assets.petsMaxPartsNew) .. ") et du combat (" .. tostring(Config.Assets.combatMaxParts) .. ") ; la mutation n'ajoute aucune Part", 24 <= Config.Assets.petsMaxPartsNew and 24 <= Config.Assets.combatMaxParts and Config.Assets.combatMaxParts == 40)
	-- vrai Builder.pet (runtime factice) avec ce mouton comme modèle Blender
	if T.RT then
		local RT = T.RT
		local B = RT.require(RT.services.ServerScriptService:FindFirstChild("Builder"))
		local cfgR = RT.require(RT.services.ReplicatedStorage:FindFirstChild("Shared"):FindFirstChild("Config"))
		local function sheepModel()
			local m = RT.instance("Model", "Mouton")
			for _, q in ipairs(T.sheep) do
				local part = RT.instance("MeshPart", q[1])
				part.Size = RT.env.Vector3.new(q[2], q[3], q[4])
				local hx = q[1]:match("__(%x%x%x%x%x%x)")
				part.Color = RT.env.Color3.fromRGB(tonumber(hx:sub(1, 2), 16), tonumber(hx:sub(3, 4), 16), tonumber(hx:sub(5, 6), 16))
				part.Parent = m
			end
			rawset(m, "__fakeSize", RT.env.Vector3.new(1, 1, 1))
			return m
		end
		B.setAssets({ clonePet = function() return sheepModel() end, cloneModel = function() return nil end })
		local okP, m, lift, labelY = pcall(B.pet, 28, 3, 2, 1)
		local gold = cfgR.MUTS[2].color
		local byName, prim = {}, nil
		local nParts = 0
		if okP and m then
			prim = m.PrimaryPart
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") then
					nParts = nParts + 1
					local bn = A.baseName(d.Name)
					byName[bn] = byName[bn] or {}
					table.insert(byName[bn], d.Color)
				end
			end
		end
		local function all(bn, want)
			for _, col in ipairs(byName[bn] or {}) do
				if col ~= want then
					return false
				end
			end
			return byName[bn] ~= nil
		end
		local function none(bn)
			for _, col in ipairs(byName[bn] or {}) do
				if col == gold then
					return false
				end
			end
			return byName[bn] ~= nil
		end
		check("Builder.pet (mouton Blender, mutation Doré) : modèle posé, levage 0 (pivot au bas de la boîte, au contact du socle), étiquette au-dessus" .. (okP and "" or " : " .. tostring(m)), okP and m ~= nil and lift == 0 and type(labelY) == "number" and labelY > 1 and m:GetAttribute("PivotBase") == true)
		check("Builder.pet : pièce principale = Corps (pas les yeux), PivotOffset posé (pivot au bas de la boîte)", prim ~= nil and A.baseName(prim.Name) == "Corps" and rawget(prim, "__props").PivotOffset ~= nil)
		check("Builder.pet : Doré FFD000 sur Corps, Laine, Queue ; Tête, Pattes, Oreilles, Yeux, Nez inchangés ; " .. nParts .. " Parts (<= 40), particules de mutation", m ~= nil and all("Corps", gold) and all("Laine", gold) and all("Queue", gold) and none("Tete") and none("Pattes") and none("Oreilles") and none("Yeux") and none("Nez") and nParts == 24 and m:GetAttribute("Mutated") == 14)
		local okF, f = pcall(B.follower, 28, 3, 1, 1)
		check("Builder.follower (modèle Blender, sans mutation) : réduit à 0,45, pivot relevé de " .. tostring(B.FOLLOW_LIFT) .. " (bas du modèle au sol sous le pivot du client)", okF and f ~= nil and f:GetAttribute("PivotBase") == true and f:GetAttribute("Mutated") == nil and B.FOLLOW_LIFT == 0.8)
		B.setAssets(nil)
	end
	---------------------------------------------------------------- 6. Eau (niveau 1, 0 Part) : verre et reflet, texture sur la bonne face, on entre et on sort à pied
	suite("Vague 1 (6) : eau (verre translucide, reflet, texture sur la face plate des cylindres, aucune collision ni mur invisible)")
	check("Assets.textureFace : « Top » d'un cylindre -> « Right » (face plate des lacs, fontaine, coudes) ; bloc inchangé", T.A.textureFace(true, "Top") == "Right" and T.A.textureFace(false, "Top") == "Top" and T.A.textureFace(true, "Front") == "Front")
	local wparts = {}
	Scenery.rivers(T.helpers(wparts), {}, Config, G)
	Scenery.lakes(T.helpers(wparts), {}, Config, G)
	T.wOk, T.wN = true, 0
	local waterNames = { RiverNorth = true, BrookMill = true, BrookWillow = true, LakeMill = true, LakeWillow = true, CastleMoat = true, FallBrook = true, FallPool = true } -- PASSE 2 MONDE : ruisseau et bassin de la cascade
	for _, p in ipairs(wparts) do
		if waterNames[p.Name] then
			T.wN = T.wN + 1
			if p.CanCollide ~= false or p.Material ~= "Material.Glass" or type(p.Reflectance) ~= "number" or p.Reflectance <= 0 or p.Transparency < 0.2 then
				T.wOk = false
			end
		end
		if p.Transparency == 1 and p.CanCollide == true and p.Name ~= "BridgeGuard" then
			T.wOk = false -- un mur invisible dans l'eau
		end
	end
	check("Eau : " .. T.wN .. " plaques (rivières, ruisseaux, lacs, douve) en verre translucide avec reflet, SANS collision ; aucun mur invisible hors garde-corps des ponts (REFONTE V3 : une rivière, un lac)", T.wOk and T.wN >= #Config.Map2.rivers + #Config.Map2.lakes)
	check("Builder.dressTextures : la face de la texture d'eau passe par Assets.textureFace (forme de la pièce)", T.srcB:find("Enum.NormalId[AssetsMod.textureFace(isCyl, face)]", 1, true) ~= nil)

	---------------------------------------------------------------- 7. Décor : arbres hors des chemins, bancs du village posés, arbres du village hors des portails
	suite("Vague 1 (7) : décor (arbres jamais dans les chemins, bancs du village posés au sol, arbres du village hors portails et mare)")
	local PL = load("roblox/src/ReplicatedStorage/Placement.lua", "Placement")
	local P = PL.new(Config, MapGeo)
	T.treeBad, T.treeN = 0, 0
	for _, it in ipairs(P.plan().items) do
		if it.kind == "tree" or it.kind == "fir" then
			T.treeN = T.treeN + 1
			if G.pathEdgeDist(it.x, it.z) < it.r or G.waterEdgeDist(it.x, it.z, false) < it.r then
				T.treeBad = T.treeBad + 1
			end
		end
	end
	for _, t in ipairs(P.forest()) do
		T.treeN = T.treeN + 1
		if G.pathEdgeDist(t.x, t.z) < 2 then
			T.treeBad = T.treeBad + 1
		end
	end
	check("Placement : " .. T.treeN .. " arbres (plan Blender + forêts procédurales), aucun tronc sur un chemin ni dans l'eau (" .. T.treeBad .. ")", T.treeN > 40 and T.treeBad == 0)
	local HubWorld = load("roblox/src/Hub/ServerScriptService/HubWorld.lua", "HubWorld", T.sceneryEnv)
	T.hubOk = true
	for i = 1, 5 do
		local a = math.rad(-72 + (i - 1) * 36)
		if HubWorld.treeFree(math.sin(a) * 62, -math.cos(a) * 62, 5, Config.HubPond) or HubWorld.treeFree(math.sin(a) * 108 + 5, -math.cos(a) * 108, 5, Config.HubPond) then
			T.hubOk = false
		end
	end
	check("Village : aucun arbre sur un portail (arcs 62 et 108) ni dans la mare ; ailleurs autorisé ; entrées invalides refusées", T.hubOk and not HubWorld.treeFree(Config.HubPond.x, Config.HubPond.z, 5, Config.HubPond) and HubWorld.treeFree(0, 150, 5, Config.HubPond) and not HubWorld.treeFree(nil, 0, 5))
	local srcHub = fs.readFile("roblox/src/Hub/ServerScriptService/HubWorld.lua")
	check("Village : bancs de repli posés au sol (assise pleine 1,6 de haut centrée à 0,8 : bas à 0, dessus à 1,6) ; dossier sur l'assise", srcHub:find("Vector3.new(bx, 0.8, bz)", 1, true) ~= nil and srcHub:find("Size = Vector3.new(6, 1.6, 2)", 1, true) ~= nil and srcHub:find("look * CFrame.new(0, 1.7, 0.8)", 1, true) ~= nil)
end
