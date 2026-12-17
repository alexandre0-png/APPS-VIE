-- Remotes de LiftService : tout passe par RemoteRouter / Definitions (aucune instance créée par le service).
local fs = require("@lune/fs")
local H = require("./lib/harness")
local Definitions = require("../src/ReplicatedStorage/Remotes/Definitions")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local service = fs.readFile(ROOT .. "/ServerScriptService/Lifts/LiftService.server.luau")
local router = fs.readFile(ROOT .. "/ServerScriptService/RemoteRouter/init.luau")
local N, D = Definitions.Names, Definitions.Definitions

H.test("LiftService ne crée ni ne connecte aucune remote lui-même", function()
	H.ok(not string.find(service, 'Instance.new("RemoteEvent")', 1, true), "pas de RemoteEvent créée")
	H.ok(not string.find(service, 'Instance.new("RemoteFunction")', 1, true), "pas de RemoteFunction créée")
	H.ok(not string.find(service, "OnServerEvent", 1, true), "pas d'OnServerEvent direct")
	H.ok(not string.find(service, "OnServerInvoke", 1, true), "pas d'OnServerInvoke direct")
	H.ok(not string.find(service, ":FireClient(", 1, true), "aucun FireClient direct")
	H.ok(not string.find(service, ":FireAllClients(", 1, true), "aucun FireAllClients direct")
	H.ok(not string.find(service, 'FindFirstChild("Remotes")', 1, true), "pas de dossier Remotes bricolé")
end)

H.test("envois serveur→client par RemoteRouter.fire avec des noms de Definitions.Names", function()
	H.ok(string.find(service, "pcall(RemoteRouter.fire, name, player, ...)", 1, true) ~= nil, "envoi protégé par le routeur")
	for _, key in { "LiftRide", "LiftEnd", "Notify", "PositionCorrected" } do
		H.ok(string.find(service, "Names." .. key, 1, true) ~= nil, key .. " référencé par Names")
		H.eq(D[N[key]].direction, "s2c", key .. " déclarée s2c")
	end
end)

H.test("LiftCancel : seul gestionnaire dans le routeur, validé et limité en débit", function()
	H.ok(string.find(service, "pcall(RemoteRouter.on, Names.LiftCancel, cancelWait)", 1, true) ~= nil, "branchée sur le routeur")
	local d = D[N.LiftCancel]
	H.eq(d.direction, "c2s")
	H.eq(#d.args, 0, "aucun argument accepté")
	H.ok(d.rate and d.rate.max > 0 and d.rate.per > 0, "débit limité")
	local _, count = string.gsub(service, "RemoteRouter.on, Names", "")
	H.eq(count, 1, "un seul gestionnaire enregistré")
end)

H.test("RemoteRouter.fire / fireAll avant init : ignorés sans erreur", function()
	H.ok(string.find(router, "envoyé avant l'initialisation", 1, true) ~= nil, "garde présente")
	local _, guards = string.gsub(router, "envoyé avant l'initialisation", "")
	H.eq(guards, 2, "fire et fireAll")
end)

H.test("embarquement : pas une remote, cooldown et distance serveur", function()
	H.ok(string.find(service, "prompt.Triggered:Connect", 1, true) ~= nil, "déclenché par le ProximityPrompt")
	H.ok(string.find(service, "BOARD_COOLDOWN", 1, true) ~= nil, "cooldown")
	H.ok(string.find(service, "BOARD_DISTANCE + 6", 1, true) ~= nil, "distance vérifiée côté serveur")
end)

H.finish("lift_remotes")
