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
		-- exception : le salon Station VIP est creux et procédural (lounge = true, aucun modèle plein)
		H.ok((b.model ~= nil and sizes[b.model] ~= nil) or (b.model == nil and b.lounge == true), b.id .. " : " .. tostring(b.model))
	end
	H.eq(DecorFit.carrierModel("chair", 6), "Chair_6")
	H.eq(DecorFit.carrierModel("chair", 4), "Chair_4")
	H.eq(DecorFit.carrierModel("chair", 3), "Chair_3")
end)

H.test("calage des gares de télécabine : amont du modèle vers l'amont de la ligne (-90°), décalé de 4 studs (voie montante à -4, retour à +4)", function()
	local p = DecorFit.placement("Gondola_StationBottom")
	H.eq(p.yaw, -90)
	H.eq(p.shift, 4)
	H.eq(DecorFit.placement("Gondola_StationTop").shift, 4)
	H.eq(DecorFit.placement("Chalet_A").yaw, 180) -- devant = −Y dans Blender
	H.eq(DecorFit.placement("Chalet_A").shift, 0)
	-- écart entre voies du modèle = écart de la voie de retour du jeu
	local LiftLogic = require("../src/ReplicatedStorage/Shared/LiftLogic")
	H.eq(LiftLogic.RETURN_OFFSET, 8)
end)

H.test("village : chaque bâtiment a son modèle, à la taille de son emprise ; le salon creux n'a qu'une peau, posée par un repère à part", function()
	local VillageKit = require("../src/ReplicatedStorage/Shared/VillageKit")
	local n = 0
	for _, b in ipairs(VillageKit.layout(Village)) do
		local name = if b.lounge then b.skin else b.model
		H.ok(name ~= nil and sizes[name] ~= nil, b.id .. " : aucun modèle")
		H.eq(DecorFit.placement(name).yaw, 180, name .. " : façade vers la rue")
		if not b.lounge then
			H.ok(DecorFit.fit(sizes[name], b.size), b.id .. " : taille")
		end
		n += 1
	end
	H.ok(n >= 30, "bâtiments : " .. n)
	local vb = fs.readFile(ROOT .. "/ServerScriptService/Village/VillageBuilder.luau")
	H.ok(vb:find('anchor:SetAttribute("SwapFade", "Roof")', 1, true) ~= nil, "toit plat effacé par la peau, collision conservée")
	H.ok(swap:find('GetAttribute("SwapFade")', 1, true) ~= nil and swap:find("sibling.Transparency = 1", 1, true) ~= nil, "SwapFade lu par DecorSwap")
end)

H.test("gares : abri Gare_Remontee en bas et en haut des tapis, téléskis et télésièges ; télécabine : modèle en bas, abri d'ardoise en haut", function()
	for _, kind in ipairs({ "carpet", "drag", "chair" }) do
		H.eq(DecorFit.stationModel(kind, "bottom"), "Gare_Remontee")
		H.eq(DecorFit.stationModel(kind, "top"), "Gare_Remontee")
	end
	H.eq(DecorFit.stationModel("gondola", "bottom"), "Gondola_StationBottom")
	H.eq(DecorFit.stationModel("gondola", "top"), nil)
	H.eq(DecorFit.placement("Gare_Remontee").yaw, 180)
	H.eq(DecorFit.placement("Gare_Remontee").shift, 0)
	H.eq(DecorFit.placement("Gare_Remontee").drop, 3)
	H.eq(DecorFit.placement("Chalet_A").drop, nil)
	H.ok(swap:find("(place.drop or 0)", 1, true) ~= nil, "socles enterrés")
	H.ok(service:find('topPad:SetAttribute("ModelName", topModel)', 1, true) ~= nil, "repère en haut")
	H.ok(service:find('"Ski_Lauze"', 1, true) ~= nil and not service:find("150, 60, 55", 1, true), "plus de toit rouge")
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
	H.eq(DecorFit.placement("Gondola_StationBottom").yaw, -90)
	H.eq(DecorFit.placement("Gondola_StationBottom").shift, 4)
	local ac = require("@lune/fs").readFile((if require("@lune/fs").isDir("src") then "src" else "jeu-ski/src") .. "/StarterPlayer/StarterPlayerScripts/Ambient/AmbientClient.client.luau")
	H.ok(ac:find('DecorFit.placement("Dameuse")', 1, true) ~= nil and ac:find('DecorFit.placement("CanonNeige")', 1, true) ~= nil, "AmbientClient applique le lacet")
end)

H.test("revue transversale : swap par repères taggés, TerrainReady toujours posé, attente bornée, lumière des Lueur, déplacement groupé", function()
	local fs = require("@lune/fs")
	local root = if fs.isDir("src") then "src" else "jeu-ski/src"
	local swapSrc = fs.readFile(root .. "/ServerScriptService/Tracks/DecorSwap.luau")
	local boot = fs.readFile(root .. "/ServerScriptService/Tracks/MountainBootstrap.server.luau")
	local lift = fs.readFile(root .. "/ServerScriptService/Lifts/LiftService.server.luau")
	local vis = fs.readFile(root .. "/StarterPlayer/StarterPlayerScripts/Lifts/LiftVisuals.client.luau")
	H.ok(swapSrc:find('GetTagged("DecorPlaceholder")', 1, true) ~= nil and swapSrc:find("root:GetDescendants()", 1, true) == nil, "swapAll ne parcourt que les repères")
	for _, f in ipairs({ "/ServerScriptService/Lifts/LiftService.server.luau", "/ServerScriptService/Village/VillageBuilder.luau", "/ServerScriptService/Tracks/SignBuilder.luau" }) do
		H.ok(fs.readFile(root .. f):find('"DecorPlaceholder"', 1, true) ~= nil, "repère non taggé dans " .. f)
	end
	H.ok(boot:find("pcall(build)", 1, true) ~= nil, "construction sous pcall")
	local after = boot:sub((boot:find("pcall(build)", 1, true)))
	H.ok(after:find('SetAttribute("TerrainReady", true)', 1, true) ~= nil, "TerrainReady posé dans tous les cas")
	H.ok(lift:find("waited < 180", 1, true) ~= nil, "attente de TerrainReady bornée")
	H.ok(swapSrc:find('Instance.new("PointLight")', 1, true) ~= nil, "les pièces Lueur reçoivent une lumière")
	H.ok(vis:find("BulkMoveTo", 1, true) ~= nil, "porteurs déplacés en bloc")
	H.ok(
		swapSrc:find('"Interior"', 1, true) ~= nil
			and lift:find('"Interior"', 1, true) ~= nil
			and fs.readFile(root .. "/ServerScriptService/Village/VillageBuilder.luau"):find('"Interior"', 1, true) ~= nil,
		"tag Interior sur gares couvertes"
	)
	local lc = fs.readFile(root .. "/StarterPlayer/StarterPlayerScripts/Lifts/LiftClient.client.luau")
	H.ok(lc:find('pcall(mod.hint, "lift")', 1, true) ~= nil, "indice UIController.hint(lift) à l'embarquement")
end)

H.test("modèles téléversés : le relevé d'un vrai serveur Roblox revient à la taille du catalogue, à l'échelle uniforme", function()
	local real, sizes = require("../tools/emu/data/decor_reel"), require("../src/ReplicatedStorage/Config/DecorSizes") :: any
	local assets = require("../src/ReplicatedStorage/Config/DecorAssets") :: any
	local catalogue = {}
	for _, m in ipairs((require("../src/ReplicatedStorage/Config/DecorModels") :: any).Models) do
		catalogue[m.name] = m.size
	end
	for name in assets do
		H.ok(real[name] ~= nil and sizes[name] ~= nil, name .. " : relevé ou taille manquante (tools/reel/pieces.luau puis assets/src/gen_decor_real.py)")
		local box = string.split(string.split(real[name], ";")[1], ",")
		local raw = { tonumber(box[1]) :: number, tonumber(box[2]) :: number, tonumber(box[3]) :: number }
		local k = DecorFit.scaleFor(raw, sizes[name])
		H.ok(k ~= nil and k < 0.05, name .. " : import en centimètres")
		local expected = catalogue[name] or catalogue[(string.gsub(name, "_LOD%d$", ""))]
		if catalogue[name] then
			H.ok(not DecorFit.fit(raw, expected), name .. " : brut, il serait refusé")
			H.ok(DecorFit.fit({ raw[1] * k, raw[2] * k, raw[3] * k }, expected), name .. " : mis à l'échelle, il est accepté")
		end
	end
	H.eq(DecorFit.scaleFor({ 100, 100, 100 }, { 1, 1, 2 }), nil, "modèle déformé refusé")
	H.eq(DecorFit.scaleFor({ 0, 1, 1 }, { 1, 1, 1 }), nil)
	H.eq(DecorFit.scaleFor({ 0 / 0, 1, 1 }, { 1, 1, 1 }), nil)
end)

H.finish("decor_swap")
