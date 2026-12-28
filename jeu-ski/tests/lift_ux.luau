-- Retour d'embarquement des remontées : annulation validée serveur, toasts localisés, sortie orientée + recalage, embarquement
-- interpolé, règle d'alignement passager/porteur. Pure + contrats statiques sur LiftService/LiftClient/LiftHud/LiftVisuals.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local LiftLogic = require("../src/ReplicatedStorage/Shared/LiftLogic")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local World = require("../src/ReplicatedStorage/Config/World")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local LocaleWorld = require("../src/ReplicatedStorage/Config/LocaleWorld")
local Definitions = require("../src/ReplicatedStorage/Remotes/Definitions")

Locale.merge(LocaleWorld)
local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local service = fs.readFile(ROOT .. "/ServerScriptService/Lifts/LiftService.server.luau")
local client = fs.readFile(ROOT .. "/StarterPlayer/StarterPlayerScripts/Lifts/LiftClient.client.luau")
local hud = fs.readFile(ROOT .. "/StarterPlayer/StarterPlayerScripts/Lifts/LiftHud.client.luau")
local visuals = fs.readFile(ROOT .. "/StarterPlayer/StarterPlayerScripts/Lifts/LiftVisuals.client.luau")

H.test("LiftCancel : remote c2s déclarée sans argument, avec limite de débit", function()
	local d = Definitions.Definitions[Definitions.Names.LiftCancel]
	H.ok(d ~= nil and d.kind == "Event" and d.direction == "c2s", "définition")
	H.eq(#d.args, 0, "aucun argument (rien à falsifier)")
	H.ok(d.rate and d.rate.max <= 10, "limite de débit")
end)

H.test("annulation : possible seulement avant le départ du siège (décision serveur)", function()
	local r = { userId = 1, key = "k", carrier = 0, seat = 1, boardT = 100, arrivalT = 160 }
	H.ok(LiftLogic.canCancel(r, 99.9), "avant le départ")
	H.ok(not LiftLogic.canCancel(r, 100), "au départ")
	H.ok(not LiftLogic.canCancel(r, 130), "en trajet")
	H.ok(not LiftLogic.canCancel(nil, 0), "sans réservation")
	H.ok(not LiftLogic.canCancel(r, 0 / 0), "horloge invalide")
	H.ok(string.find(service, "LiftLogic.canCancel(rider, Workspace:GetServerTimeNow())", 1, true) ~= nil, "LiftService l'utilise")
	H.ok(string.find(service, 'endRide(player, rt, "cancelled", nil)', 1, true) ~= nil, "libération + fin propre")
	H.ok(string.find(service, "LiftLogic.release(rt.state, player.UserId)", 1, true) ~= nil, "siège libéré")
end)

H.test("toasts localisés pour chaque motif de refus/fin, en 6 langues", function()
	for _, key in { "lift.err.complet", "lift.err.licence", "lift.err.left", "lift.err.desync", "lift.err.closed", "lift.ok.cancelled", "lift.board", "lift.hud.next", "lift.cancel.btn" } do
		local e = Locale.Strings[key]
		H.ok(e ~= nil, "clé absente " .. key)
		for _, lang in ipairs(Locale.Languages) do
			H.ok(type(e[lang]) == "string" and #e[lang] > 0 and #e[lang] <= 90, key .. " " .. lang)
		end
	end
	for _, key in { "lift.err.complet", "lift.err.licence", "lift.err.left", "lift.err.desync", "lift.err.closed", "lift.ok.cancelled" } do
		H.ok(string.find(service, '"' .. key .. '"', 1, true) ~= nil, "motif non relié dans LiftService : " .. key)
	end
	for _, lang in ipairs(Locale.Languages) do
		H.ok(string.find(Locale.Strings["lift.hud.next"][lang], "{n}", 1, true) ~= nil, "paramètre {n} " .. lang)
	end
	H.ok(string.find(service, "sendNotify(player, toast)", 1, true) ~= nil, "toast envoyé via Notify")
end)

H.test("sortie orientée vers la piste et client prévenu (PositionCorrected)", function()
	H.ok(string.find(service, "CFrame.lookAt(place, place + rt.dir)", 1, true) ~= nil, "orientation")
	H.ok(string.find(service, 'sendCorrected(player, root.CFrame, "teleport")', 1, true) ~= nil, "recalage client")
	local tp = string.find(service, "CFrame.lookAt(place, place + rt.dir)", 1, true)
	local corr = string.find(service, "sendCorrected(player, root.CFrame", 1, true)
	H.ok(tp ~= nil and corr ~= nil and tp < corr, "téléportation avant le signal")
end)

H.test("embarquement interpolé 0,3 s et sortie si Health <= 0 (client)", function()
	H.ok(string.find(client, "BOARD_BLEND = 0.3", 1, true) ~= nil, "durée d'interpolation")
	H.ok(string.find(client, "r.fromCFrame", 1, true) ~= nil and string.find(client, ":Lerp(target, f)", 1, true) ~= nil, "interpolation")
	H.ok(string.find(client, "hum.Health <= 0", 1, true) ~= nil, "mort en trajet")
	local info = string.find(client, 'type(info) ~= "table"', 1, true)
	local get = string.find(client, "Lifts.get(info.liftId)", 1, true)
	H.ok(info ~= nil and get ~= nil and info < get, "type(info) testé avant Lifts.get")
end)

H.test("bandeau d'attente : lit LiftBoardAt, annule via LiftCancel, texte du prompt localisé côté client", function()
	H.ok(string.find(service, 'player:SetAttribute("LiftBoardAt", rider.boardT)', 1, true) ~= nil, "attribut publié")
	H.ok(string.find(hud, "LiftBoardAt", 1, true) ~= nil and string.find(hud, "Remotes.Names.LiftCancel", 1, true) ~= nil, "HUD")
	H.ok(string.find(hud, 'text("lift.board")', 1, true) ~= nil, "prompt localisé")
	H.ok(string.find(service, "RemoteRouter.on(Names.LiftCancel, cancelWait)", 1, true) ~= nil, "gestionnaire serveur")
end)

H.test("règle passager/porteur : chemin = pieds (aux gares au niveau du quai), câble au-dessus, téléskis/tapis au sol", function()
	H.ok(
		string.find(visuals, "local feetY = pos.y + v.lift.seatHeight - 3", 1, true) ~= nil and string.find(visuals, "Vector3.new(0, SIZES[lift.type].Y / 2, 0)", 1, true) ~= nil,
		"même formule côté visuel (pieds = ligne + seatHeight - 3)"
	)
	for _, l in ipairs(Lifts.list(true)) do
		H.ok(math.abs(l.seatHeight - 3.2) < 1e-9, l.id .. " : racine à 3,2 studs au-dessus des pieds")
		local rise = LiftLogic.cableRise(l)
		if l.type == "carpet" then
			H.eq(rise, 0, l.id .. " : tapis sans câble")
		else
			H.ok(rise >= 9, l.id .. " : câble au-dessus de la tête et du porteur")
		end
		if l.type == "drag" or l.type == "carpet" then
			H.ok(LiftLogic.groundClearance(l, World.corridor.clearance) <= 0.5, l.id .. " : pieds au ras du sol")
			if not l.devOnly then
				H.eq(l.arch or 0, 0, l.id .. " : aucune arche (le passager suit le sol)")
			end
		else
			H.eq(LiftLogic.groundClearance(l, World.corridor.clearance), World.corridor.clearance, l.id .. " : dégagement du couloir")
		end
		-- aux gares : pieds au niveau du quai
		local P = LiftLogic.prepare(l)
		local r = { userId = 1, key = "k", carrier = 0, seat = (l.seats + 1) / 2, boardT = 0, arrivalT = P.rideTime }
		local a, b = LiftLogic.riderPosition(P, r, 0), LiftLogic.riderPosition(P, r, P.rideTime)
		H.ok(math.abs(a.y - 3.2 - l.bottom.y) < 1e-6 and math.abs(b.y - 3.2 - l.top.y) < 1e-6, l.id .. " : pieds au niveau des quais")
	end
end)

H.finish("lift_ux")
