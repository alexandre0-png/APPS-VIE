-- Démarrage réel du service Ambience (ServerScriptService/Ambience/init.luau) avec ses vraies dépendances
-- (Config/Ambiences, Shared/AmbienceCore) et un faux moteur minimal : attributs publiés, override borné, rotation.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local H = require("./lib/harness")
local Config = require("../src/ReplicatedStorage/Config/Ambiences")
local Core = require("../src/ReplicatedStorage/Shared/AmbienceCore")

local function boot(serverTime)
	local attrs = {}
	local loops = {}
	local warnings = {}
	local clock = { t = serverTime }
	local RS = {
		Config = { Ambiences = { __module = Config } },
		Shared = { AmbienceCore = { __module = Core } },
	}
	function RS:SetAttribute(k, v)
		attrs[k] = v
	end
	local WS = {}
	function WS:GetServerTimeNow()
		return clock.t
	end
	local game = {}
	function game:GetService(name)
		return if name == "ReplicatedStorage" then RS elseif name == "Workspace" then WS else error("service " .. name)
	end
	local env = {
		game = game,
		require = function(m)
			return assert(m.__module, "module factice")
		end,
		task = {
			spawn = function(fn)
				table.insert(loops, fn)
			end,
			wait = function() end,
		},
		warn = function(msg)
			table.insert(warnings, msg)
		end,
		math = math,
		type = type,
		table = table,
		tostring = tostring,
		string = string,
	}
	local src = fs.readFile("src/ServerScriptService/Ambience/init.luau")
	local Ambience = luau.load(luau.compile(src), { debugName = "Ambience", environment = env })()
	return Ambience, attrs, clock, loops, warnings
end

H.test("Ambience.init publie l'ambiance de la rotation à l'heure serveur, sans avertissement de config", function()
	local t = 1765900800
	local Ambience, attrs, _, loops, warnings = boot(t)
	Ambience.init()
	H.eq(#warnings, 0, table.concat(warnings, " | "))
	H.eq(attrs.Ski_Ambience, (Core.scheduleAt(Config, t)))
	H.eq(attrs.Ski_AmbienceAt, t)
	H.eq(#loops, 1, "une seule boucle de rotation")
	Ambience.init()
	H.eq(#loops, 1, "init idempotent")
end)

H.test("setOverride : id inconnu refusé, durée bornée, retour à la rotation après clearOverride", function()
	local t = 1765900800
	local Ambience, attrs, clock = boot(t)
	Ambience.init()
	H.eq(Ambience.setOverride("aurore", 60), false)
	H.eq(Ambience.setOverride("night", 0 / 0), false, "NaN refusé")
	H.eq(Ambience.setOverride("night", 1e9), true)
	H.eq(attrs.Ski_Ambience, "night")
	clock.t = t + 600
	Ambience.clearOverride()
	H.eq(attrs.Ski_Ambience, (Core.scheduleAt(Config, clock.t)))
end)

H.finish("ambience_start")
