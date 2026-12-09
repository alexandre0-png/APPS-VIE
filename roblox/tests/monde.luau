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

	---------------------------------------------------------------- 1. Poche du château : mur médian, garde-corps, sauvetage
	suite("Vague 1 (1) : poche du château / Zed : plus de mur médian, aucune poche, garde-corps solides, sauvetage « eau / poche »")
	local G = MapGeo.new(Config)
	local pockets, walkable = G.pockets()
	check("Rivière du Nord : aucun mur invisible (Map2.riverWall = false) ; MapGeo.pockets : 0 case sans sortie, " .. walkable .. " cases atteintes depuis la place", Config.Map2.riverWall == false and #G.riverWalls(1) == 0 and #pockets == 0 and walkable > 15000)
	check("Point de chute signalé par l'utilisateur (sous le pont du château, à l'est, dans l'eau : 300, -120) : atteignable, pas une poche", G.reachable(300, -125) == true and G.enclosed(300, -120) == false and G.enclosed(240, -128) == false)
	-- le détecteur trouve bien l'ancienne poche quand on remet le mur médian (copie de Config)
	local Old = T.loadConfig()
	Old.Map2.riverWall = true
	local Gold = MapGeo.new(Old, true)
	local pOld = Gold.pockets()
	local inStrip, outStrip = 0, 0
	for _, p in ipairs(pOld) do
		if p.x > Old.Map2.castle.x0 and p.z > Old.Map2.castle.z1 - 120 and p.z < -100 then
			inStrip = inStrip + 1
		else
			outStrip = outStrip + 1
		end
	end
	check("Ancien comportement (mur médian remis dans une COPIE de Config) : le détecteur trouve la poche entre la falaise du château et la rivière (" .. #pOld .. " cases, " .. inStrip .. " dans la bande, " .. outStrip .. " ailleurs : cases isolées aux coudes du mur) ; (300, -125) y est", #pOld > 50 and inStrip >= 200 and Gold.enclosed(300, -125) == true and Gold.reachable(300, -125) == false)
	check("MapGeo.enclosed : entrées invalides (nil, NaN, chaîne, hors carte) -> faux sans erreur", G.enclosed(nil, 0) == false and G.enclosed(0 / 0, 0) == false and G.enclosed("1", 2) == false and G.enclosed(5000, 5000) == false)
	-- plumes, arrivées de voyage, spawns, secrets : jamais dans une poche
	T.okReach = true
	for _, f in ipairs(G.featherList) do
		if G.enclosed(f.x, f.z) then
			T.okReach = false
		end
	end
	for _, p in ipairs(G.portals) do
		if G.enclosed(p.to.x, p.to.z) or G.enclosed(p.back.x, p.back.z) then
			T.okReach = false
		end
	end
	for _, b in ipairs(G.bases) do
		if G.enclosed(b.spawn.x, b.spawn.z) then
			T.okReach = false
		end
	end
	check("Plumes, arrivées et retours de voyage, spawns des bases : aucun dans une poche", T.okReach)
	-- garde-corps des ponts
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
	check("Scenery.rivers : 2 garde-corps SOLIDES de " .. tostring(Scenery.RAIL_H) .. " studs par pont de bois (" .. guards .. "), 2 rails solides du pont de pierre (" .. stoneRails .. "), aucun mur invisible (" .. walls .. "), compte exact (" .. tostring(nR) .. " = " .. #parts .. ")", okR and nR == #parts and guards == 4 and stoneRails == 2 and walls == 0 and Scenery.RAIL_H >= 3.2 and maxH >= 3.2)
	-- sauvetage « eau / poche »
	local cfg = Spawn.PRESETS.game
	local st = { hasChar = true, alive = true, x = 300, y = 3, z = -120, vy = 0, enclosed = true, enclosedFor = cfg.pocketSeconds, inWater = false }
	check("Spawn.rescueReason : coincé dans une poche depuis " .. tostring(cfg.pocketSeconds) .. " s -> « pocket » ; dans l'eau -> « water » ; avant le délai -> rien", Spawn.rescueReason(st, cfg) == "pocket" and Spawn.rescueReason({ hasChar = true, alive = true, x = 1, y = 3, z = 1, vy = 0, enclosed = true, enclosedFor = 5, inWater = true }, cfg) == "water" and Spawn.rescueReason({ hasChar = true, alive = true, x = 1, y = 3, z = 1, vy = 0, enclosed = true, enclosedFor = cfg.pocketSeconds - 0.5 }, cfg) == nil)
	check("Spawn.rescueReason : hors poche ou sans réglage (hub) -> rien ; champs absents ou d'un mauvais type -> rien, sans erreur", Spawn.rescueReason({ hasChar = true, alive = true, x = 1, y = 3, z = 1, vy = 0, enclosed = false, enclosedFor = 99 }, cfg) == nil and Spawn.rescueReason({ hasChar = true, alive = true, x = 1, y = 3, z = 1, vy = 0, enclosed = true, enclosedFor = 99 }, Spawn.PRESETS.hub) == nil and Spawn.rescueReason({ hasChar = true, alive = true, x = 1, y = 3, z = 1, vy = 0, enclosed = true, enclosedFor = "9" }, cfg) == nil)
	check("Spawn.rescueTarget : poche / eau -> dernier point sûr s'il existe, sinon point de départ ; chute dans le vide -> point de départ", Spawn.rescueTarget("pocket", true) == "lastSafe" and Spawn.rescueTarget("water", true) == "lastSafe" and Spawn.rescueTarget("pocket", false) == "spawn" and Spawn.rescueTarget("void", true) == "spawn")
	check("Spawn.isSafeSpot : posé hors poche et hors de l'eau = sûr ; en chute, dans l'eau, dans une poche, mort -> non", Spawn.isSafeSpot({ hasChar = true, alive = true, x = 0, y = 3, z = 0, vy = 0 }, cfg) == true and Spawn.isSafeSpot({ hasChar = true, alive = true, x = 0, y = 3, z = 0, vy = -30 }, cfg) == false and Spawn.isSafeSpot({ hasChar = true, alive = true, x = 0, y = 3, z = 0, vy = 0, inWater = true }, cfg) == false and Spawn.isSafeSpot({ hasChar = true, alive = true, x = 0, y = 3, z = 0, vy = 0, enclosed = true }, cfg) == false and Spawn.isSafeSpot({ hasChar = true, alive = false, x = 0, y = 3, z = 0, vy = 0 }, cfg) == false)
	local srcGuard = fs.readFile("roblox/src/ReplicatedStorage/SpawnGuard.lua")
	check("SpawnGuard : la boucle serveur calcule la poche (MapGeo.enclosed) et l'eau, mémorise le dernier point sûr et le libère au départ du joueur", srcGuard:find("geo.enclosed(x, z)", 1, true) ~= nil and srcGuard:find("Spawn.isSafeSpot(st, cfg)", 1, true) ~= nil and srcGuard:find("lastSafe[player] = nil", 1, true) ~= nil and srcGuard:find("Spawn.rescueTarget(reason", 1, true) ~= nil)
end
