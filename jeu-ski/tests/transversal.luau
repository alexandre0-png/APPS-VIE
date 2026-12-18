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
	local guarded = string.match(src, 'if Workspace:GetAttribute%("DevTracks"%) == true then%s*devTrackModel = DevTrack%.build')
	H.ok(guarded, "DevTrack.build sous garde DevTracks seule (jamais automatique en Studio)")
	local _, calls = string.gsub(src, "DevTrack%.build%(", "")
	H.eq(calls, 1, "un seul appel")
end)

H.test("LocaleUI : aucune clé définie deux fois (les fusions par union peuvent dupliquer un bloc k(...))", function()
	local src = fs.readFile("src/ReplicatedStorage/Config/LocaleUI.luau")
	local seen, dups = {}, {}
	for key in string.gmatch(src, '\nk%(%s*"([^"]+)"') do
		if seen[key] then
			table.insert(dups, key)
		end
		seen[key] = true
	end
	H.eq(#dups, 0, "doublons : " .. table.concat(dups, ", "))
end)

H.test("Remotes : aucun nom déclaré deux fois dans Definitions", function()
	local src = fs.readFile("src/ReplicatedStorage/Remotes/Definitions.luau")
	local names = string.match(src, "Names = (%b{})")
	H.ok(names, "table Names")
	local seen, dups = {}, {}
	for name in string.gmatch(names, '\n%s+([%w_]+) = "[%w_]+",') do
		if seen[name] then
			table.insert(dups, name)
		end
		seen[name] = true
	end
	H.eq(#dups, 0, "doublons : " .. table.concat(dups, ", "))
end)

H.test("Live.wrapMultiplier garde la signature (player, currency, activity) attendue par Progression", function()
	local src = fs.readFile("src/ServerScriptService/Live/init.luau")
	local body = string.match(src, "function Live%.wrapMultiplier(.-)\nend\n")
	H.ok(body, "wrapMultiplier")
	H.ok(string.find(body, "return function(player", 1, true), "fonction renvoyée : (player, currency, activity)")
	H.ok(string.find(body, "passMultiplier(player, currency, activity)", 1, true), "passe le joueur au multiplicateur des passes")
	local prog = fs.readFile("src/ServerScriptService/Progression/init.luau")
	H.ok(string.find(prog, "deps.multiplier(player, currency, req.activity)", 1, true), "appel Progression")
end)

H.finish("transversal")
