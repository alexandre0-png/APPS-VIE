-- Contrat Montagne <-> Glisse <-> AntiExploit : LiftService publie l'attribut serveur de remontée que la Glisse lit,
-- et déclare la téléportation de sortie à AntiExploit.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local GlisseConfig = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local lift = fs.readFile(ROOT .. "/ServerScriptService/Lifts/LiftService.server.luau")
local ae = fs.readFile(ROOT .. "/ServerScriptService/AntiExploit/init.luau")

H.test("même nom d'attribut de remontée côté LiftService et GlisseConfig", function()
	local attr = GlisseConfig.tracks.liftAttr
	H.ok(type(attr) == "string", "GlisseConfig.tracks.liftAttr")
	H.ok(string.find(lift, 'LIFT_ATTR = "' .. attr .. '"', 1, true), "LiftService publie " .. attr)
end)

H.test("attribut posé à l'embarquement et retiré à chaque fin de trajet", function()
	H.ok(string.find(lift, "setOnLift(player.UserId, true)", 1, true), "embarquement")
	local _, nils = string.gsub(lift, "ridingLift%[[%w%.]+%] = nil", "")
	H.eq(nils, 1, "un seul retrait direct (dans clearRide)")
end)

H.test("sortie de remontée déclarée à AntiExploit (closeWindow existe)", function()
	H.ok(string.find(lift, "AntiExploit.closeWindow(player, root.CFrame)", 1, true), "LiftService")
	H.ok(string.find(ae, "function AntiExploit.closeWindow", 1, true), "AntiExploit")
end)

H.finish("lift_glisse")
