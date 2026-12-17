-- Revue transversale (2026-12-17) : régressions trouvées hors des tests de session.
local fs = require("@lune/fs")
local H = require("./lib/harness")

H.test("C1 remontées : build() renvoie dir (utilisé par endRide) et la boucle 2 Hz protège endRide", function()
	local src = fs.readFile("src/ServerScriptService/Lifts/LiftService.server.luau")
	local ret = string.match(src, 'folder:SetAttribute%("Ready", true%)%s*return (%b{})')
	H.ok(ret, "table renvoyée par build")
	H.ok(string.find(ret, "dir = dir", 1, true), "champ dir présent (rt.dir lu par endRide)")
	H.ok(not string.find(src, '\n%s*endRide%(player, rt, "arrived"'), "arrivée appelée sous pcall")
	H.ok(string.find(src, 'pcall(endRide, player, rt, "arrived"', 1, true), "pcall arrivée")
end)

H.test("C2 piste d'essai : jamais construite hors Studio sans l'attribut DevTracks (SpawnLocation isolé)", function()
	local src = fs.readFile("src/ServerScriptService/Glisse/GlisseServer.server.luau")
	local guarded = string.match(src, 'if RunService:IsStudio%(%) or Workspace:GetAttribute%("DevTracks"%) == true then%s*devTrackModel = DevTrack%.build')
	H.ok(guarded, "DevTrack.build sous garde Studio/DevTracks")
	local _, calls = string.gsub(src, "DevTrack%.build%(", "")
	H.eq(calls, 1, "un seul appel")
end)

H.finish("transversal")
