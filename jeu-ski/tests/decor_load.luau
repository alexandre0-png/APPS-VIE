-- DecorLoad : règles pures du chargement des modèles téléversés + contrats statiques du chargeur (repli procédural, asynchrone, pcall).
local fs = require("@lune/fs")
local H = require("./lib/harness")
local DecorLoad = require("../src/ReplicatedStorage/Shared/DecorLoad")
local DecorAssets = require("../src/ReplicatedStorage/Config/DecorAssets")
local DecorModels = require("../src/ReplicatedStorage/Config/DecorModels")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local loader = fs.readFile(ROOT .. "/ServerScriptService/Tracks/DecorLoader.luau")
local boot = fs.readFile(ROOT .. "/ServerScriptService/Tracks/MountainBootstrap.server.luau")

H.test("ids : entiers positifs finis seulement", function()
	H.ok(DecorLoad.validId(128043397916116))
	for _, bad in { 0, -1, 1.5, 0 / 0, math.huge, "12", true } do
		H.ok(not DecorLoad.validId(bad), "rejeté : " .. tostring(bad))
	end
end)

H.test("plan : ids invalides ignorés, priorité puis ordre alphabétique, déterministe", function()
	local p = DecorLoad.plan({ Tree_Spruce_A = 5, Gondola_Cabin = 7, Chalet_A = 9, Bad = -3, Chair_3 = 4, Gondola_Cabin_LOD1 = 8 })
	local names = {}
	for _, e in ipairs(p) do
		table.insert(names, e.name)
	end
	H.eq(table.concat(names, ","), "Gondola_Cabin,Chair_3,Chalet_A,Gondola_Cabin_LOD1,Tree_Spruce_A")
end)

H.test("plan sur le vrai DecorAssets : tous valides, aucun doublon d'id", function()
	local p = DecorLoad.plan(DecorAssets)
	local n = 0
	for _ in pairs(DecorAssets) do
		n += 1
	end
	H.eq(#p, n)
	H.ok(n >= 60, "catalogue complet (41 + 23 monde vivant)")
	local seen = {}
	for _, e in ipairs(p) do
		H.ok(not seen[e.id], "id dupliqué " .. e.name)
		seen[e.id] = true
	end
	H.ok(p[1].name:sub(1, 8) == "Gondola_" or p[1].name:sub(1, 6) == "Chair_", "porteurs d'abord : " .. p[1].name)
end)

H.test("chaque modèle du catalogue DecorModels a un id téléversé", function()
	for _, m in ipairs(DecorModels.Models) do
		H.ok(m.pending == true or DecorAssets[m.name] ~= nil, "id manquant : " .. m.name)
	end
end)

H.test("réessais bornés : 0, 2, 4 puis abandon", function()
	H.eq(DecorLoad.delayBefore(1), 0)
	H.eq(DecorLoad.delayBefore(2), 2)
	H.eq(DecorLoad.delayBefore(3), 4)
	H.eq(DecorLoad.delayBefore(4), nil)
	H.eq(DecorLoad.delayBefore(0), nil)
end)

H.test("suffixe de couleur", function()
	local r, g, b = DecorLoad.parseColor("Roof__8B4513")
	H.eq(r, 139)
	H.eq(g, 69)
	H.eq(b, 19)
	H.eq(DecorLoad.parseColor("Roof"), nil)
	H.eq(DecorLoad.parseColor("Roof__12345"), nil)
	local r3 = DecorLoad.parseColor("Murs__D2B48C__rondins")
	H.eq(r3, 0xD2, "suffixe de matière accepté")
	H.eq((DecorLoad.parseColor("Garde-corps__8D949C")), 0x8D, "tiret accepté")
	H.eq(DecorLoad.parseColor("Murs__D2B48C__"), nil)
	H.eq(DecorLoad.parseColor("Roof__GGGGGG"), nil)
end)

H.test("chargeur : pcall, délai, repli, pas de blocage du démarrage", function()
	H.ok(loader:find("pcall(function()\n\t\t\treturn InsertService:LoadAsset(id)", 1, true) ~= nil, "LoadAsset sous pcall")
	H.ok(loader:find("DecorLoad.TIMEOUT", 1, true) ~= nil, "timeout")
	H.ok(loader:find("repli procédural", 1, true) ~= nil, "repli documenté")
	H.ok(boot:find("task.defer", 1, true) ~= nil, "chargement différé après TerrainReady")
	local ready = boot:find('SetAttribute("TerrainReady", true)', 1, true)
	local start = boot:find("DecorLoader", 1, true)
	H.ok(ready ~= nil and start ~= nil and ready < start, "TerrainReady avant le chargement")
end)
H.test("plafond de pièces", function()
	H.ok(DecorLoad.acceptableParts(1) and DecorLoad.acceptableParts(200))
	H.ok(not DecorLoad.acceptableParts(0) and not DecorLoad.acceptableParts(201) and not DecorLoad.acceptableParts(0 / 0))
	H.ok(loader:find("acceptableParts", 1, true) ~= nil and loader:find("ProximityPrompt", 1, true) ~= nil, "plafond et filtres dans le chargeur")
	H.ok(boot:find("task.delay(1", 1, true) ~= nil, "swapAll regroupé")
end)

H.finish("decor_load")
