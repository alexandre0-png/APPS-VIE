-- Analyse statique des accès à l'API Roblox (tools/api_check.py) contre le dump officiel (tools/api/roblox-api.json).
-- (1) src/ ne contient aucun membre / classe / enum inexistant, aucun appel hors contexte, aucune erreur d'arité entre modules ;
-- (2) l'outil détecte bien les fautes d'un fichier volontairement faux (tests/data/api_check/Mauvais.luau) : sans cela un outil
--     muet passerait pour un code propre.
local fs = require("@lune/fs")
local process = require("@lune/process")
local H = require("./lib/harness")

local ROOT = if fs.isDir("src") then "." else "jeu-ski"

local function run(args: { string })
	local full = { ROOT .. "/tools/api_check.py" }
	for _, a in args do
		table.insert(full, a)
	end
	return process.exec("python3", full)
end

H.test("python3 disponible", function()
	local r = process.exec("python3", { "--version" })
	H.eq(r.ok, true)
end)

H.test("src/ : aucune erreur d'API (membres, classes, enums, contexte, arité, auto-référence)", function()
	local r = run({})
	if not r.ok then
		print(r.stdout)
	end
	H.eq(r.ok, true)
	H.eq(string.find(r.stdout, " 0 erreur%(s%)") ~= nil, true)
end)

H.test("l'outil détecte les fautes connues (mutation)", function()
	local r = run({ ROOT .. "/tests/data/api_check/Mauvais.luau" })
	H.eq(r.ok, false)
	for _, needle in
		{
			"ServiceQuiNExistePas",
			"Anchord",
			"SetAtribute",
			"Material.Neige",
			"PartieInexistante",
			"classe non créable",
			"lecture seule",
			"Raycst",
			"« bouton » est lu dans son propre initialiseur",
		}
	do
		if not string.find(r.stdout, needle, 1, true) then
			error("faute non détectée : " .. needle .. "\n" .. r.stdout)
		end
	end
end)

H.test("le dump embarqué est le dump officiel complet", function()
	local serde = require("@lune/serde")
	local db = serde.decode("json", fs.readFile(ROOT .. "/tools/api/roblox-api.json"))
	local n = 0
	for _ in db.classes do
		n += 1
	end
	H.eq(n > 900, true)
	H.eq(db.classes.Workspace.m.StreamingEnabled ~= nil, true)
	H.eq(db.classes.Terrain.m.WriteVoxels ~= nil, true)
	H.eq(db.enums.ModelStreamingMode.Atomic ~= nil, true)
end)

H.finish("api_static")
