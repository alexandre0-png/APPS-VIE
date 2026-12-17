-- Remplacement des repères par les modèles Blender : règles pures (DecorFit) et contrats statiques (repli procédural conservé, aucun id d'asset).
local fs = require("@lune/fs")
local H = require("./lib/harness")
local DecorFit = require("../src/ReplicatedStorage/Shared/DecorFit")
local DecorModels = require("../src/ReplicatedStorage/Config/DecorModels")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local Village = require("../src/ReplicatedStorage/Config/Village")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local swap = fs.readFile(ROOT .. "/ServerScriptService/Tracks/DecorSwap.luau")
local visuals = fs.readFile(ROOT .. "/StarterPlayer/StarterPlayerScripts/Lifts/LiftVisuals.client.luau")
local service = fs.readFile(ROOT .. "/ServerScriptService/Lifts/LiftService.server.luau")

local sizes = {}
for _, m in ipairs(DecorModels.Models) do
	sizes[m.name] = m.size
end

H.test("fit : tolérance par axe, rejets NaN/zéro/infini", function()
	H.ok(DecorFit.fit({ 40, 28, 32 }, { 40, 28, 32 }), "taille exacte")
	H.ok(DecorFit.fit({ 44, 30, 30 }, { 40, 28, 32 }), "±15 %")
	H.ok(not DecorFit.fit({ 60, 28, 32 }, { 40, 28, 32 }), "+50 % rejeté")
	H.ok(not DecorFit.fit({ 40, 28, 0 }, { 40, 28, 32 }), "zéro rejeté")
	H.ok(not DecorFit.fit({ 40, 0 / 0, 32 }, { 40, 28, 32 }), "NaN rejeté")
	H.ok(not DecorFit.fit({ 40, math.huge, 32 }, { 40, 28, 32 }), "infini rejeté")
	local _, worst = DecorFit.fit({ 44, 28, 32 }, { 40, 28, 32 })
	H.ok(math.abs(worst - 0.1) < 1e-9, "pire écart renvoyé")
end)

H.test("modèles référencés par les repères existent au catalogue (pylônes, porteurs, gares, bâtiments)", function()
	for _, h in { 10, 40, 44.9, 45, 70 } do
		H.ok(sizes[DecorFit.pylonModel(h)] ~= nil, "pylône " .. h)
	end
	H.eq(DecorFit.pylonModel(44.9), "Pylon_Lift_A")
	H.eq(DecorFit.pylonModel(45), "Pylon_Lift_B")
	for _, l in ipairs(Lifts.list(true)) do
		local m = DecorFit.carrierModel(l.type, l.seats)
		H.ok(m ~= nil and sizes[m] ~= nil, l.id .. " : porteur " .. tostring(m))
		local st = DecorFit.stationModel(l.type, "bottom")
		H.ok(st == nil or sizes[st] ~= nil, l.id .. " : gare " .. tostring(st))
	end
	for _, b in ipairs(Village.buildings) do
		H.ok(sizes[b.model] ~= nil, b.id .. " : " .. b.model)
	end
	H.eq(DecorFit.carrierModel("chair", 6), "Chair_6")
	H.eq(DecorFit.carrierModel("chair", 4), "Chair_4")
	H.eq(DecorFit.carrierModel("chair", 3), "Chair_3")
end)

H.test("calage des gares de télécabine : axe X sur la ligne (90°), décalé de 4 studs (voie montante à -4, retour à +4)", function()
	local p = DecorFit.placement("Gondola_StationBottom")
	H.eq(p.yaw, 90)
	H.eq(p.shift, 4)
	H.eq(DecorFit.placement("Gondola_StationTop").shift, 4)
	H.eq(DecorFit.placement("Chalet_A").yaw, 180) -- devant = −Y dans Blender
	H.eq(DecorFit.placement("Chalet_A").shift, 0)
	-- écart entre voies du modèle = écart de la voie de retour du jeu
	local LiftLogic = require("../src/ReplicatedStorage/Shared/LiftLogic")
	H.eq(LiftLogic.RETURN_OFFSET, 8)
end)

H.test("repli procédural conservé et aucun identifiant d'asset référencé", function()
	H.ok(string.find(swap, "if not t or not expected then\n\t\treturn nil", 1, true) ~= nil, "modèle absent → nil")
	H.ok(string.find(swap, "repli procédural", 1, true) ~= nil, "taille hors catalogue → repli")
	H.ok(string.find(swap, "pcall(function()", 1, true) ~= nil, "erreur de clonage → repli")
	for _, src in { swap, visuals } do
		H.ok(not string.find(src, "rbxassetid", 1, true), "identifiant d'asset")
		H.ok(not string.find(src, "LoadAsset", 1, true), "chargement d'asset")
	end
	H.ok(string.find(visuals, "if model then", 1, true) ~= nil and string.find(visuals, 'Instance.new("Part")', 1, true) ~= nil, "porteur procédural en repli")
	H.ok(string.find(service, "pcall(DecorSwap.swapAll, liftsFolder)", 1, true) ~= nil, "swap protégé après la construction des remontées")
	H.ok(string.find(service, "DecorFit.pylonModel(h)", 1, true) ~= nil, "pylônes tagués ModelName")
end)

H.test("lacet de 180° pour les modèles à façade (devant = −Y), aucun pour les symétriques", function()
	for _, n in ipairs({ "Hotel_A", "Restaurant_Terrasse", "Mazot_B", "Chalet_C", "Ecole_Ski", "Banc", "Dameuse", "CanonNeige", "Sign_Trail_Red" }) do
		H.eq(DecorFit.placement(n).yaw, 180, n)
	end
	for _, n in ipairs({ "Tree_Spruce_D", "Rocher_A", "Lampadaire", "Fontaine", "Souche", "Pylon_Lift_A" }) do
		H.eq(DecorFit.placement(n).yaw, 0, n)
	end
	H.eq(DecorFit.placement("Gondola_StationBottom").yaw, 90)
	H.eq(DecorFit.placement("Gondola_StationBottom").shift, 4)
	local ac = require("@lune/fs").readFile((if require("@lune/fs").isDir("src") then "src" else "jeu-ski/src") .. "/StarterPlayer/StarterPlayerScripts/Ambient/AmbientClient.client.luau")
	H.ok(ac:find('DecorFit.placement("Dameuse")', 1, true) ~= nil and ac:find('DecorFit.placement("CanonNeige")', 1, true) ~= nil, "AmbientClient applique le lacet")
end)

H.finish("decor_swap")
