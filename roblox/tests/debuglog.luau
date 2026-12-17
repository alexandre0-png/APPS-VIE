--!nocheck
-- Tests du journal de démarrage (DebugLog) : lignes [Assets] / [Textures] / [Spawn] / [Hub]... seulement en Studio ou avec Config.DEBUG_LOG ;
-- warn toujours. Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime } (tests/run.luau).
-- Style : pas de `+=`, pas de `continue`.
return function(env)
	local check, suite, luau, fs = env.check, env.suite, env.luau, env.fs
	local T = {}

	---------------------------------------------------------------- 1. Module pur (Roblox simulé : RunService, script.Parent.Config)
	suite("DebugLog : journal de démarrage seulement en Studio ou avec Config.DEBUG_LOG")
	local function loadWith(flag, studio)
		local out = {}
		local cfg = { DEBUG_LOG = flag }
		local fakeScript = { Parent = { WaitForChild = function(_, name)
			return name == "Config" and cfg or nil
		end } }
		local fakeGame = { GetService = function(_, name)
			if name == "RunService" then
				return { IsStudio = function()
					return studio
				end }
			end
			return nil
		end }
		local m = luau.load(fs.readFile("roblox/src/ReplicatedStorage/DebugLog.lua"), { debugName = "DebugLog", environment = {
			script = fakeScript,
			game = fakeGame,
			require = function(o)
				return o
			end,
			print = function(...)
				out[#out + 1] = table.concat({ ... }, " ")
			end,
		} })()
		return m, out
	end
	local mOff, outOff = loadWith(false, false)
	mOff.print("[Assets] test")
	check("Serveur en ligne (pas Studio, DEBUG_LOG = false) : aucune ligne", #outOff == 0 and mOff.enabled() == false)
	local mStudio, outStudio = loadWith(false, true)
	mStudio.print("[Assets] test", 3)
	check("Studio : la ligne s'affiche (mêmes arguments que print)", #outStudio == 1 and outStudio[1] == "[Assets] test 3")
	local mFlag, outFlag = loadWith(true, false)
	mFlag.print("[Spawn] x")
	check("En ligne avec Config.DEBUG_LOG = true : la ligne s'affiche", #outFlag == 1)
	mStudio.force(false)
	mStudio.print("muet")
	mOff.force(true)
	mOff.print("forcé")
	check("force(false) coupe même en Studio ; force(true) active hors Studio", #outStudio == 1 and #outOff == 1)
	mOff.force(nil)
	check("force(nil) : retour à la décision normale", mOff.enabled() == false)
	check("decide : drapeau OU Studio ; valeurs non booléennes = faux", mOff.decide(true, false) and mOff.decide(false, true) and not mOff.decide(false, false) and not mOff.decide("oui", 1))
	local bad = loadWith(nil, nil)
	check("Config ou RunService absents / invalides : muet, sans erreur", pcall(bad.print, "x") and bad.enabled() == false)
	local C3 = { Color3 = { fromRGB = function(r, g, b)
		return { R = r, G = g, B = b }
	end } }
	local Config = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Config.lua"), { debugName = "Config", environment = C3 })()
	check("Config.DEBUG_LOG existe et vaut false (à ne passer à true que pour diagnostiquer un serveur en ligne)", Config.DEBUG_LOG == false)

	---------------------------------------------------------------- 2. Sources : plus aucun print d'information hors DebugLog
	T.allowed = { ["roblox/src/ReplicatedStorage/DebugLog.lua"] = true, ["roblox/src/ReplicatedStorage/AssetReportUi.lua"] = true }
	T.bad = {}
	for _, dir in ipairs({ "roblox/src/ReplicatedStorage", "roblox/src/ServerScriptService", "roblox/src/Hub/ServerScriptService" }) do
		for _, f in ipairs(fs.readDir(dir)) do
			local path = dir .. "/" .. f
			if f:sub(-4) == ".lua" and not T.allowed[path] then
				local src = fs.readFile(path)
				for line in src:gmatch("[^\n]+") do
					local code = line:gsub("%-%-.*$", "")
					local s = code:find("print(", 1, true)
					if s and not code:find("serveur prêt", 1, true) then
						local before = s > 1 and code:sub(s - 1, s - 1) or ""
						if not before:match("[%w_.]") then
							T.bad[#T.bad + 1] = f
						end
					end
				end
			end
		end
	end
	check("Scripts serveur et modules partagés : aucun print direct (DebugLog.print / K8.log), sauf « serveur prêt » (" .. table.concat(T.bad, ", ") .. ")", #T.bad == 0)
	local ui = fs.readFile("roblox/src/ReplicatedStorage/AssetReportUi.lua")
	check("AssetReportUi : rapport imprimé dans la console client seulement si DebugLog.enabled()", ui:find("if DebugLog.enabled() then", 1, true) ~= nil)
	local UiMod = luau.load(ui, { debugName = "AssetReportUi" })()
	local on = { Debug = { AssetReport = true } }
	check(
		"AssetReportUi.shouldPrint : rapport dans l'Output seulement si AssetReport ET journal actif",
		UiMod.shouldPrint(on, true) == true
			and UiMod.shouldPrint(on, false) == false
			and UiMod.shouldPrint({ Debug = { AssetReport = false } }, true) == false
			and UiMod.shouldPrint({}, true) == false
			and UiMod.shouldPrint(nil, true) == false
			and UiMod.shouldPrint(on, "oui") == false
	)
	check("AssetReportUi.start passe par shouldPrint(Config, DebugLog.enabled())", ui:find("if not AssetReportUi.shouldPrint(Config, debugOn) then", 1, true) ~= nil)
	check("AssetReportUi : plus aucune interface (ni ScreenGui, ni TextLabel/TextButton, ni texte « Blender »)", ui:find("Instance.new", 1, true) == nil and ui:find('"Blender', 1, true) == nil and UiMod.label == nil and UiMod.shouldShow == nil)
	local guard = fs.readFile("roblox/src/ReplicatedStorage/SpawnGuard.lua")
	check("SpawnGuard : chargement forcé et boucle de sauvetages restent des warn (toujours affichés)", guard:find('LogLine.warn("Spawn", "(" .. opts.role .. ") " .. player.Name .. " sans personnage', 1, true) ~= nil and guard:find("plus de 6 sauvetages", 1, true) ~= nil)
	local main = fs.readFile("roblox/src/ServerScriptService/Main.server.lua")
	check("Main : un échec de modèle n'est répété par le rapport qu'en mode journal (une seule ligne warn par modèle en ligne)", main:find("elseif K8.DebugLog.enabled() then\n\t\t\twarn(l)", 1, true) ~= nil)

	---------------------------------------------------------------- 2 bis. LogLine : warn court « [Module] message », anti-spam, mémoire bornée
	suite("LogLine : avertissements « [Module] message » toujours affichés, une ligne identique au plus par minute, 200 lignes distinctes au plus")
	local LL = luau.load(fs.readFile("roblox/src/ReplicatedStorage/LogLine.lua"), { debugName = "LogLine", environment = { warn = function() end, os = os, pcall = pcall, type = type, tostring = tostring, tonumber = tonumber } })()
	T.out, T.now = {}, 0
	local lg = LL.new({ warn = function(l)
		T.out[#T.out + 1] = l
	end, clock = function()
		return T.now
	end })
	check("format : « [Module] message »", LL.format("Data", "x") == "[Data] x" and LL.format(nil, 3) == "[nil] 3")
	lg.warn("Data", "Sauvegarde échouée")
	lg.warn("Data", "Sauvegarde échouée")
	lg.warn("Data", "Sauvegarde échouée")
	lg.warn("Hub", "autre")
	check("première ligne écrite, répétitions tues dans la fenêtre, ligne différente écrite", #T.out == 2 and T.out[1] == "[Data] Sauvegarde échouée" and T.out[2] == "[Hub] autre")
	T.now = 61
	lg.warn("Data", "Sauvegarde échouée")
	check("après 60 s : la ligne revient avec le nombre de répétitions tues (aucune information perdue)", #T.out == 3 and T.out[3] == "[Data] Sauvegarde échouée (+2 répétition(s) tue(s) en 60 s)")
	T.now = 200
	lg.warn("Data", "Sauvegarde échouée")
	check("sans répétition tue : ligne simple", T.out[4] == "[Data] Sauvegarde échouée")
	for i = 1, 450 do
		lg.warn("X", "l" .. i)
	end
	check("mémoire bornée : au plus 200 lignes distinctes retenues", lg.state.count <= 200)
	local bad = LL.new({ warn = function()
		error("sortie cassée")
	end, clock = function()
		error("horloge cassée")
	end })
	check("sortie ou horloge en erreur : aucune erreur ne remonte", pcall(bad.warn, "T", "m"))
	check("LogLine.warn (journal partagé) existe ; build_place.py range LogLine dans Shared", type(LL.warn) == "function" and fs.readFile("roblox/tools/build_place.py"):find('("LogLine", "LogLine.lua")', 1, true) ~= nil)
	T.raw = {}
	for _, dir in ipairs({ "roblox/src/ReplicatedStorage", "roblox/src/ServerScriptService", "roblox/src/Hub/ServerScriptService" }) do
		for _, f in ipairs(fs.readDir(dir)) do
			if f:sub(-4) == ".lua" then
				for line in fs.readFile(dir .. "/" .. f):gmatch("[^\n]+") do
					local code = line:gsub("%-%-.*$", "")
					local s = code:find('warn%("%[%a')
					if s and (s == 1 or not code:sub(s - 1, s - 1):match("[%w_.]")) then
						T.raw[#T.raw + 1] = f
					end
				end
			end
		end
	end
	check("Serveur et modules partagés : plus aucun warn(\"[Module] ...\") brut (LogLine.warn / K8.warn / logWarn) (" .. table.concat(T.raw, ", ") .. ")", #T.raw == 0)
	local mainSrc = fs.readFile("roblox/src/ServerScriptService/Main.server.lua")
	check("Main : K8.warn = LogLine.warn (plus de copie locale de l'anti-spam)", mainSrc:find('K8.warn = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LogLine")).warn', 1, true) ~= nil and mainSrc:find("K8.WARN", 1, true) == nil)

	---------------------------------------------------------------- 3. Démarrage réel en mode « serveur en ligne » (journal muet)
	local RT = env.newRuntime({ fs = fs, luau = luau, placeId = Config.Game.Places.game })
	if not RT then
		check("DebugLog : runtime factice disponible", false)
		return
	end
	RT.debugLog = false
	local mainObj = RT.buildTree("roblox/src", false)
	RT.task.spawn(function()
		RT.runScript(mainObj)
	end)
	RT.step(40)
	T.noisy, T.ready = {}, false
	for _, line in ipairs(RT.prints) do
		if line:find("serveur prêt", 1, true) then
			T.ready = true
		elseif line:find("[Assets]", 1, true) or line:find("[Textures]", 1, true) or line:find("[Spawn]", 1, true) or line:find("[Builder]", 1, true) or line:find("[HubShop]", 1, true) then
			T.noisy[#T.noisy + 1] = line
		end
	end
	check("Démarrage hors Studio : « serveur prêt » affiché, aucune ligne d'information [Assets] / [Textures] / [Spawn] / [Builder] (" .. tostring(T.noisy[1]) .. ")", T.ready and #T.noisy == 0)
	check("Démarrage hors Studio : aucune erreur" .. (#RT.errors == 0 and "" or " : " .. tostring(RT.errors[1])), #RT.errors == 0)

	---------------------------------------------------------------- 4. Client démarré hors Studio (runtime factice) : pas d'étiquette « Blender N/M », aucun print
	-- debugLog = false : vrai joueur sur un serveur en ligne ; debugLog = true : Studio (refonte v3 : l'étiquette n'existe plus, même en Studio).
	suite("DebugLog : client démarré hors Studio (runtime factice) : pas d'étiquette « Blender N/M », aucun print d'information")
	local function clientBoot(debugOn, label)
		local R = env.newRuntime({ fs = fs, luau = luau, placeId = Config.Game.Places.game })
		if not R then
			return nil
		end
		R.debugLog = debugOn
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
		local p = R.addPlayer("Dbg" .. label, 27001, { from = "hub", partyId = "DBG" .. label, size = 1, late = false })
		R.setLocalPlayer(p)
		R.step(2)
		local printsBefore = #R.prints
		for _, name in ipairs({ "Client", "Tooltips", "PetGaze", "Animations" }) do
			R.task.spawn(function()
				R.runScript(client[name])
			end)
		end
		R.step(6)
		local res = { R = R, prints = {}, label = nil, gui = nil }
		for i = printsBefore + 1, #R.prints do
			res.prints[#res.prints + 1] = R.prints[i]
		end
		for _, o in ipairs(R.all) do
			local props = rawget(o, "__props")
			if props.Name == "AssetReport" and o.ClassName == "ScreenGui" then
				res.gui = o
			end
			if type(props.Text) == "string" and props.Text:sub(1, 7) == "Blender" then
				res.label = props.Text
			end
		end
		return res
	end
	local off = clientBoot(false, "Off")
	if not off then
		check("DebugLog : runtime factice disponible (client)", false)
		return
	end
	check("Client hors Studio : aucune ScreenGui « AssetReport », aucune étiquette « Blender N/M » (" .. tostring(off.label) .. ")", off.gui == nil and off.label == nil)
	check("Client hors Studio : aucun print écrit par les scripts client (" .. tostring(off.prints[1]) .. ")", #off.prints == 0)
	check("Client hors Studio : démarrage sans erreur" .. (#off.R.errors == 0 and "" or " : " .. tostring(off.R.errors[1])), #off.R.errors == 0)
	local on = clientBoot(true, "On")
	check("Studio (journal actif) : toujours aucune étiquette « Blender N/M » ni ScreenGui « AssetReport » (" .. tostring(on and on.label) .. ")", on ~= nil and on.gui == nil and on.label == nil)
	check("Studio (journal actif) : démarrage client sans erreur" .. ((on and #on.R.errors == 0) and "" or " : " .. tostring(on and on.R.errors[1])), on ~= nil and #on.R.errors == 0)
end
