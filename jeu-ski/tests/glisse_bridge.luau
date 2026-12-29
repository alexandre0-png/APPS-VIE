-- GlisseBridge : la discipline n'est publiée vers l'interface que lorsqu'elle change. Republiée à chaque image, elle effaçait un changement
-- demandé en l'air ou à terre (attribut Ski_Discipline réécrit avant la réception).
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local H = require("./lib/harness")

H.test("demande en attente conservée ; changement réel publié une fois", function()
	local beat
	local current = "ski"
	local Runtime = {
		events = { connect = function() end },
		getState = function()
			return nil
		end,
		getDiscipline = function()
			return current
		end,
	}
	local folder = {
		WaitForChild = function(self)
			return self
		end,
	}
	local env = {
		game = {
			GetService = function()
				return { Heartbeat = {
					Connect = function(_, fn)
						beat = fn
					end,
				} }
			end,
		},
		script = { Parent = { Parent = folder } },
		require = function()
			return Runtime
		end,
		task = {
			spawn = function(fn)
				fn()
			end,
		},
		pcall = pcall,
		type = type,
		tonumber = tonumber,
	}
	local Bridge = luau.load(luau.compile(fs.readFile("src/StarterPlayer/StarterPlayerScripts/UIController/GlisseBridge.luau")), { debugName = "GlisseBridge", environment = env })()
	local attr, writes = nil, 0
	Bridge.start({
		setSpeed = function() end,
		setDiscipline = function(d)
			attr = d
			writes += 1
		end,
		notify = function() end,
		startTimer = function() end,
		finishTimer = function() end,
		isFreeMode = function()
			return true
		end,
	})
	beat()
	H.eq(attr, "ski")
	attr = "snowboard" -- le joueur appuie sur 2 en plein saut : la glisse n'a pas encore changé
	for _ = 1, 30 do
		beat()
	end
	H.eq(attr, "snowboard", "la demande attend la réception")
	current = "snowboard"
	beat()
	beat()
	H.eq(writes, 2, "un changement réel = une écriture")
end)

H.finish("glisse_bridge")
