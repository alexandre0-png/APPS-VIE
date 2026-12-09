--!nocheck
-- Vague 1 « GAMEPLAY » du correctif global : tests purs puis de bout en bout (vrai Main.server.lua + Data.lua, runtime factice tests/FakeRuntime.lua).
-- (1) œufs du tapis qui avancent (plus de tag EggShake, x(t) client), (2) achats Robux (retours, rangement annoncé, rareté fixe), (3) œuf de bienvenue redonné,
-- (4) porte et Corbeau, (5) tapis privé, (6) arrivée sans animation, (7) guidage unique, (8) Gus, (9) textes d'achat du tapis.
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime } (tests/run.luau).
-- Style : pas de `+=`, pas de `continue`, pas de math.atan2, pas de math.random. État dans une table T (limite de 200 variables locales).
return function(env)
	local check, suite, fs, luau, newRuntime = env.check, env.suite, env.fs, env.luau, env.newRuntime
	local T = {}
	local function color3()
		return { fromRGB = function(r, g, b)
			return { R = r / 255, G = g / 255, B = b / 255 }
		end }
	end
	T.Config = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Config.lua"), { debugName = "Config", environment = { Color3 = color3() } })()
	T.Belt = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Belt.lua"), { debugName = "Belt" })()
	local Config, Belt = T.Config, T.Belt
	T.src = function(path)
		return fs.readFile("roblox/src/" .. path)
	end

	---------------------------------------------------------------- 1. Tapis : x(t), pas de figeage, pas d'œuf « déjà au bout »
	suite("Vague 1 (1) : œufs du tapis : x(t) côté client, aucun tag EggShake, aucun œuf né hors du tapis")
	local B = Config.Map2.belt
	T.life = (B.x1 - B.x0) / Config.BELT.speed
	check("Belt.visualX : x0 à la naissance, x0 + v x t ensuite, borné à [x0, x1], valeurs invalides = x0",
		Belt.visualX(B.x0, B.x1, 3, 100, 100) == B.x0 and math.abs(Belt.visualX(B.x0, B.x1, 3, 100, 110) - (B.x0 + 30)) < 1e-9
		and Belt.visualX(B.x0, B.x1, 3, 100, 500) == B.x1 and Belt.visualX(B.x0, B.x1, 3, 100, 50) == B.x0
		and Belt.visualX(B.x0, B.x1, 0 / 0, 100, 110) == B.x0 and Belt.visualX(B.x0, B.x1, 3, "x", 110) == B.x0)
	T.ok = true
	for k = 0, 200 do
		local tt = k / 10
		local vx = Belt.visualX(B.x0, B.x1, Config.BELT.speed, 1000, 1000 + tt)
		local px = Belt.positionX(Config, { born = 0 }, tt)
		if px and math.abs(vx - px) > 1e-9 then
			T.ok = false
		end
	end
	check("Belt.visualX (client) = Belt.positionX (serveur) à chaque dixième de seconde de la traversée (" .. T.life .. " s)", T.ok)
	-- reprise après une pause serveur : aucun œuf né « dans le passé » au-delà du tapis (ni visuel, ni annonce)
	T.st = Belt.new(5, 0)
	Belt.step(Config, T.st, 0.1)
	T.sp = Belt.step(Config, T.st, 45) -- 45 s sans pas (moins de 60 : rattrapage borné)
	T.bad = 0
	for _, e in ipairs(T.sp) do
		if not Belt.positionX(Config, e, 45) then
			T.bad = T.bad + 1
		end
	end
	check("Pause serveur de 45 s : " .. #T.sp .. " œuf(s) de rattrapage, aucun déjà sorti du tapis (sinon : annonce puis disparition immédiate)", T.bad == 0)
	T.sp2 = Belt.step(Config, Belt.new(5, 0), 600)
	check("Pause serveur de 600 s : un seul œuf neuf, à l'entrée du tapis (garde AVANT la boucle)", #T.sp2 == 1 and T.sp2[1].born == 600)
	T.main = T.src("ServerScriptService/Main.server.lua")
	T.anim = T.src("StarterPlayerScripts/Animations.client.lua")
	T.addVis = T.main:match("local function beltAddVisual.-\nend\n") or ""
	check("Serveur : beltAddVisual ne pose PLUS le tag EggShake sur un œuf du tapis, pose BeltMover et ses attributs (BeltBorn, BeltSpeed, BeltX0, BeltX1, BeltY, BeltZ)",
		T.addVis ~= "" and not T.addVis:find('AddTag(part, "EggShake")', 1, true) and T.addVis:find('"BeltMover"', 1, true) ~= nil
		and T.addVis:find('"BeltBorn"', 1, true) ~= nil and T.addVis:find('"BeltSpeed"', 1, true) ~= nil and T.addVis:find('"BeltX1"', 1, true) ~= nil)
	check("Client : le tremblement des œufs ignore les œufs BeltMover ; le mouvement du tapis passe par Belt.visualX et le temps serveur (gardé par type)",
		T.anim:find('HasTag(egg, "BeltMover")', 1, true) ~= nil and T.anim:find("Belt.visualX(", 1, true) ~= nil and T.anim:find('GetTagged("BeltMover")', 1, true) ~= nil
		and T.anim:find('if type(raw) ~= "number" then', 1, true) ~= nil)

	-- bout en bout : vrai Main, œufs suivis pendant 60 s
	suite("Vague 1 (1) : tapis de bout en bout (vrai Main.server.lua) : avance mesurée, durée de vie complète")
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
	T.cfg = RT.require(RT.services.ReplicatedStorage:FindFirstChild("Shared"):FindFirstChild("Config"))
	T.hooks = RT.require(RT.services.ServerScriptService:FindFirstChild("Builder")).lot7Hooks
	T.folder = RT.services.Workspace:FindFirstChild("BeltEggs")
	T.track = {} -- [part] = { first x, first t, last x, last t, born }
	T.prop = function(o, k)
		return rawget(o, "__props")[k]
	end
	T.sample = function()
		for _, part in ipairs(T.folder:GetChildren()) do
			local cf = T.prop(part, "CFrame")
			local x = cf and cf.Position.X
			if type(x) == "number" then
				local r = T.track[part]
				if not r then
					r = { x0 = x, t0 = RT.now, born = part:GetAttribute("BeltBorn"), speed = part:GetAttribute("BeltSpeed"), tags = 0 }
					T.track[part] = r
				end
				r.x1, r.t1 = x, RT.now
			end
		end
	end
	for _ = 1, 600 do -- 60 s
		RT.step(0.1)
		T.sample()
	end
	T.n, T.moved, T.early, T.attr, T.client = 0, 0, 0, 0, 0
	for part, r in pairs(T.track) do
		T.n = T.n + 1
		local dt = r.t1 - r.t0
		if dt > 5 and math.abs((r.x1 - r.x0) - Config.BELT.speed * dt) <= Config.BELT.speed * 0.25 then
			T.moved = T.moved + 1 -- avance de v x dt (tolérance : un pas de 0,1 s à 3 studs/s)
		elseif dt <= 5 then
			T.moved = T.moved + 1 -- trop récent pour mesurer : compté juste
		end
		local gone = T.prop(part, "Parent") ~= T.folder
		if gone and r.x1 < B.x1 - Config.BELT.speed * 0.25 then
			T.early = T.early + 1 -- détruit avant d'atteindre le bout du tapis (aucun achat dans ce test)
		end
		if type(r.born) == "number" and type(r.speed) == "number" then
			T.attr = T.attr + 1
			local vx = Belt.visualX(B.x0, B.x1, r.speed, r.born, 1700000000 + r.t1)
			if math.abs(vx - r.x1) <= Config.BELT.speed * 0.15 then
				T.client = T.client + 1
			end
		end
	end
	check("60 s de tapis : " .. T.n .. " œufs suivis ; chacun avance de " .. Config.BELT.speed .. " studs/s mesurés (" .. T.moved .. "/" .. T.n .. ")" .. T.errs(), T.n >= 10 and T.moved == T.n and #RT.errors == 0)
	check("Aucun œuf détruit avant la fin du tapis (" .. T.early .. " détruit(s) trop tôt) ; aucun n'atteint le bout avant " .. T.life .. " s", T.early == 0)
	check("Position calculée par le client (attributs + temps serveur) = position du serveur à 0,45 stud près (" .. T.client .. "/" .. T.attr .. ")", T.attr == T.n and T.client == T.attr)
	T.shake = 0
	for _, part in ipairs(T.folder:GetChildren()) do
		if RT.services.CollectionService:HasTag(part, "EggShake") then
			T.shake = T.shake + 1
		end
	end
	check("Aucun œuf du tapis ne porte EggShake (les œufs des bases et nids le gardent)", T.shake == 0)
	T.env = { RT = RT, T = T }
	env.vague1 = T
end
