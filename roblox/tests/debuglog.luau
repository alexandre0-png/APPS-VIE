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
		"AssetReportUi.shouldShow : étiquette « Blender N/M » seulement si AssetReport ET journal actif (jamais chez les vrais joueurs)",
		UiMod.shouldShow(on, true) == true
			and UiMod.shouldShow(on, false) == false
			and UiMod.shouldShow({ Debug = { AssetReport = false } }, true) == false
			and UiMod.shouldShow({}, true) == false
			and UiMod.shouldShow(nil, true) == false
			and UiMod.shouldShow(on, "oui") == false
	)
	check("AssetReportUi.start passe par shouldShow(Config, DebugLog.enabled())", ui:find("if not AssetReportUi.shouldShow(Config, debugOn) then", 1, true) ~= nil)
	local guard = fs.readFile("roblox/src/ReplicatedStorage/SpawnGuard.lua")
	check("SpawnGuard : chargement forcé et boucle de sauvetages restent des warn (toujours affichés)", guard:find('warn("[Spawn] (" .. opts.role .. ") " .. player.Name .. " sans personnage', 1, true) ~= nil and guard:find("plus de 6 sauvetages", 1, true) ~= nil)
	local main = fs.readFile("roblox/src/ServerScriptService/Main.server.lua")
	check("Main : un échec de modèle n'est répété par le rapport qu'en mode journal (une seule ligne warn par modèle en ligne)", main:find("elseif K8.DebugLog.enabled() then\n\t\t\twarn(l)", 1, true) ~= nil)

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
end
