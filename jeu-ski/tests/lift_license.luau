-- Contrat Montagne <-> Progression : l'embarquement exige la licence de la remontée (décision serveur), l'événement de mission est émis à l'arrivée.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local Progression = require("../src/ReplicatedStorage/Config/Progression")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local lift = fs.readFile(ROOT .. "/ServerScriptService/Lifts/LiftService.server.luau")
local prog = fs.readFile(ROOT .. "/ServerScriptService/Progression/init.luau")

H.test("Progression.hasLicense existe et LiftService l'appelle avant de réserver un siège", function()
	H.ok(string.find(prog, "function Progression.hasLicense", 1, true), "API Progression")
	local gate = string.find(lift, "pcall(Progression.hasLicense, player, license)", 1, true)
	local board = string.find(lift, "LiftLogic.board(rt.state", 1, true)
	H.ok(gate ~= nil and board ~= nil and gate < board, "la porte précède LiftLogic.board")
end)

H.test("canEnterTrack utilisé pour les remontées qui desservent une piste, avant LiftLogic.board", function()
	local gate = string.find(lift, "Progression.canEnterTrack, player, gate", 1, true)
	local board = string.find(lift, "LiftLogic.board(rt.state", 1, true)
	H.ok(gate ~= nil and board ~= nil and gate < board, "porte canEnterTrack avant la réservation")
	H.ok(string.find(lift, "LiftDeniedMinLevel", 1, true), "niveau minimal publié pour le panneau « Fermé »")
end)

H.test("gateTrack des remontées : piste existante", function()
	local Registry = require("../tools/lib/track_registry")
	local ids = {}
	for _, t in ipairs(Registry.all()) do
		ids[t.id] = true
	end
	for _, l in ipairs(Lifts.list(true)) do
		if l.gateTrack then
			H.ok(ids[l.gateTrack], l.id .. " : " .. l.gateTrack)
		end
	end
end)

H.test("accès fermé par défaut : Progression absent ou en erreur = refus (pas d'embarquement)", function()
	H.ok(string.find(lift, "local allowed = false", 1, true), "refus par défaut")
	H.ok(string.find(lift, 'if not ok or type(res) ~= "table" then\n\t\t\t\t\t\tallowed = false', 1, true), "erreur de canEnterTrack = refus")
	H.ok(string.find(lift, "allowed = ok and has == true", 1, true), "erreur de hasLicense = refus")
end)

H.test("refus de licence signalé au client sans réserver de siège", function()
	H.ok(string.find(lift, 'EndEvent:FireClient(player, liftId, "licence")', 1, true), "raison licence")
end)

H.test("événement de mission lift_ridden à l'arrivée (mesuré serveur)", function()
	H.ok(string.find(lift, 'Missions.report, player, "lift_ridden"', 1, true), "Missions.report")
end)

H.test("toute licence de remontée existe dans Config/Progression", function()
	for _, l in ipairs(Lifts.list(true)) do
		if l.license then
			H.ok(Progression.Licenses[l.license] ~= nil, l.id .. " : " .. l.license)
		end
	end
end)

H.finish("lift_license")
