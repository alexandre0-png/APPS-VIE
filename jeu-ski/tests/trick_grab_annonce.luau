-- Saisie (grab) tenue jusqu'à la réception : l'annonce au serveur doit partir PENDANT le vol.
-- Le serveur (FreestyleValidator.claimGrab) n'accepte une saisie qu'en l'air ; il voit la réception avant le client
-- (seuil de hauteur freestyle.airHeight). Une annonce envoyée seulement à la réception arrive donc trop tard : la saisie
-- affichée au joueur n'était jamais comptée dans le score serveur.
local H = require("./lib/harness")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Tricks = require("../src/ReplicatedStorage/Modules/Glisse/GlisseTricks")
local TrickSystem = require("../src/StarterPlayer/StarterPlayerScripts/Glisse/TrickSystem")
local Validator = require("../src/ServerScriptService/Glisse/FreestyleValidator")

local function newSystem()
	local sent = {}
	local runtime = {
		setSpin = function() end,
		setGrab = function() end,
	}
	local sys = TrickSystem.new(Config, Tricks, runtime)
	sys.remoteGrab = {
		FireServer = function(_, name, hold)
			table.insert(sent, { name = name, hold = hold, at = sys.time })
		end,
	}
	return sys, sent
end

local AIR = { grounded = false, crashed = false }
local GROUND = { grounded = true, crashed = false }
local DT = 1 / 60

local function hold(sys, seconds, state)
	for _ = 1, math.floor(seconds / DT + 0.5) do
		sys:update({ grab = true }, { steer = 0 }, state, DT)
	end
end

H.test("saisie tenue jusqu'à la réception : annoncée au serveur pendant le vol, une seule fois", function()
	local sys, sent = newSystem()
	sys:onEvents({ { type = "takeoff" } }, AIR)
	hold(sys, 0.6, AIR) -- la touche reste tenue pendant tout le vol
	H.eq(#sent, 1, "annonce envoyée avant la réception")
	H.ok(sent[1].hold >= Config.tricks.grabMinHold, "maintien annoncé >= minimum compté : " .. tostring(sent[1].hold))
	H.ok(sent[1].at < 0.6 - 0.2, "annonce dès le maintien minimal, pas à la réception (t = " .. tostring(sent[1].at) .. ")")
	-- réception, touche toujours tenue : pas de deuxième annonce
	sys:onEvents({ { type = "land", airTime = 0.6, airYaw = 0, airFlip = 0, alignQuality = 1 } }, GROUND)
	sys:update({ grab = true }, { steer = 0 }, GROUND, DT)
	H.eq(#sent, 1, "une seule annonce par saisie")
end)

H.test("saisie relâchée en l'air avant le maintien minimal : annoncée au relâchement (comportement conservé)", function()
	local sys, sent = newSystem()
	sys:onEvents({ { type = "takeoff" } }, AIR)
	hold(sys, 0.1, AIR)
	sys:update({ grab = false }, { steer = 0 }, AIR, DT)
	H.eq(#sent, 1)
	H.ok(sent[1].hold < Config.tricks.grabMinHold)
end)

H.test("deux saisies dans deux vols : une annonce chacune", function()
	local sys, sent = newSystem()
	for _ = 1, 2 do
		sys:onEvents({ { type = "takeoff" } }, AIR)
		hold(sys, 0.5, AIR)
		sys:onEvents({ { type = "land", airTime = 0.5, airYaw = 0, airFlip = 0, alignQuality = 1 } }, GROUND)
		sys:update({ grab = false }, { steer = 0 }, GROUND, DT)
	end
	H.eq(#sent, 2)
end)

H.test("serveur : une annonce reçue après la réception est refusée (d'où l'annonce pendant le vol)", function()
	local tr = Validator.newTracker(Config, "ski")
	local function push(t, y)
		Validator.push(tr, { t = t, x = 0, y = y, z = -t * 30, groundY = 0, yaw = 0, flip = 0, groundPitch = 0 })
	end
	push(0, 0)
	for i = 1, 12 do
		push(i / 30, 3)
	end
	local ok = Validator.claimGrab(tr, "method", 0.3, 12 / 30)
	H.eq(ok, true, "en l'air : acceptée")
	local tr2 = Validator.newTracker(Config, "ski")
	tr = tr2
	push(0, 0)
	for i = 1, 12 do
		push(i / 30, 3)
	end
	push(13 / 30, 0.5) -- sous le seuil de hauteur : réception vue par le serveur
	local ok2, why = Validator.claimGrab(tr2, "method", 0.4, 13 / 30 + 0.01)
	H.eq(ok2, false)
	H.eq(why, "not_airborne")
end)

H.test("saisie pressée dès l'envol : comptée par le serveur, qui voit le décollage jusqu'à 0,1 s après le client", function()
	local Validator = require("../src/ServerScriptService/Glisse/FreestyleValidator")
	local GConfig = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
	local GTricks = require("../src/ReplicatedStorage/Modules/Glisse/GlisseTricks")
	for _, late in { 0, 0.05, 0.1 } do
		local tr = Validator.newTracker(GConfig, "ski")
		Validator.push(tr, { t = 0, x = 0, y = 0, z = 0, groundY = 0, yaw = 0 })
		tr.settling = false
		Validator.push(tr, { t = 0.03, x = 0, y = 0, z = -1, groundY = 0, yaw = 0 })
		Validator.push(tr, { t = 0.07, x = 0, y = 2, z = -2, groundY = 0, yaw = 0 })
		H.ok(tr.inAir, "en l'air")
		-- maintien réel de 0,25 s côté client, reçu alors que le serveur n'a vu que 0,25 - late s de vol
		local ok = Validator.claimGrab(tr, "indy", 0.25, tr.phase.t0 + 0.25 - late)
		H.eq(ok, true)
		local trick = GTricks.evaluate(GConfig.tricks, { airTime = 1, airYaw = 0, grab = tr.phase.grab, grabHold = tr.phase.grabHold })
		H.eq(trick and trick.grab, "indy", "retard " .. late)
	end
end)

H.finish("trick_grab_annonce")
