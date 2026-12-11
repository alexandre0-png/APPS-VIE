--!nocheck
-- Tests du thème ICÔNES + ÉTIQUETTES (logique pure) : correspondance espèce / œuf / PNJ -> clé PNG (ReplicatedStorage/IconKeys), présence des 105 clés uploadées
-- dans Config.ICONS (famille unique), absence de clé orpheline, repli emoji quand la clé est inconnue. Forme : `return function(env) ... end`, env = { check, suite, luau, fs }.
-- On NE juge PAS le rendu ni l'affichage des étiquettes (BillboardGui, AlwaysOnTop, distance) : Studio seul. Ces propriétés sont relues dans Builder/Main.
return function(env)
	local check, suite, luau, fs = env.check, env.suite, env.luau, env.fs
	local function load(path, name, environment)
		return luau.load(fs.readFile(path), { debugName = name, environment = environment })()
	end
	local color = { fromRGB = function(r, g, b) return { R = r / 255, G = g / 255, B = b / 255 } end }
	local Config = load("roblox/src/ReplicatedStorage/Config.lua", "Config", { Color3 = color })
	local Bestiary = load("roblox/src/ReplicatedStorage/Bestiary.lua", "Bestiary", { Color3 = color })
	local IconKeys = load("roblox/src/ReplicatedStorage/IconKeys.lua", "IconKeys")
	local icons = Config.ICONS

	suite("Icônes : table des clés")
	-- 105 icônes uploadées : 91 espèces (Bestiary.MODEL_V2), 10 œufs, 4 PNJ. Les identifiants sont dans Config.ICONS (vérifiés contre le JSON à la passe de build).
	local speciesCount = 0
	local speciesKeys, seen, dup = {}, {}, false
	for i = 1, Bestiary.COUNT do
		local key = IconKeys.species(Bestiary, i)
		if key then
			speciesCount += 1
			if seen[key] then
				dup = true
			end
			seen[key] = true
			speciesKeys[#speciesKeys + 1] = key
		end
	end
	check("Espèces : chaque indice 1.." .. Bestiary.COUNT .. " a une clé d'icône (" .. speciesCount .. ")", speciesCount == Bestiary.COUNT)
	check("Espèces : aucune clé en double (chaque pet a son icône)", not dup)
	local missing = {}
	for _, key in ipairs(speciesKeys) do
		if icons[key] == nil then
			missing[#missing + 1] = key
		end
	end
	check("Espèces : toutes les clés sont dans Config.ICONS (manquantes : " .. #missing .. ")", #missing == 0)
	check("Espèces : indice inconnu -> nil (0, 92, nil, texte)", IconKeys.species(Bestiary, 0) == nil and IconKeys.species(Bestiary, Bestiary.COUNT + 1) == nil and IconKeys.species(Bestiary, nil) == nil and IconKeys.species(nil, 1) == nil)

	local eggOk = true
	for t = 1, IconKeys.EGG_COUNT do
		if IconKeys.egg(t) ~= "oeuf_r" .. t or icons["oeuf_r" .. t] == nil then
			eggOk = false
		end
	end
	check("Œufs : oeuf_r1 à oeuf_r10, chacun dans Config.ICONS", eggOk and IconKeys.EGG_COUNT == 10)
	check("Œufs : rareté hors 1..10, décimale ou non numérique -> nil", IconKeys.egg(0) == nil and IconKeys.egg(11) == nil and IconKeys.egg(1.5) == nil and IconKeys.egg("3") == nil and IconKeys.egg(nil) == nil)

	local npcOk = true
	for _, key in pairs(IconKeys.NPC) do
		if icons[key] == nil then
			npcOk = false
		end
	end
	check("PNJ : pip, bruno, lina et garde ont une icône existante dans Config.ICONS", npcOk and IconKeys.NPC.pip ~= nil and IconKeys.NPC.bruno ~= nil and IconKeys.NPC.lina ~= nil and IconKeys.NPC.guard ~= nil)

	-- Les 105 clés uploadées sont toutes présentes, avec un identifiant numérique positif et unique.
	local uploaded = {}
	for _, key in ipairs(speciesKeys) do
		uploaded[#uploaded + 1] = key
	end
	for t = 1, 10 do
		uploaded[#uploaded + 1] = "oeuf_r" .. t
	end
	for _, key in pairs(IconKeys.NPC) do
		uploaded[#uploaded + 1] = key
	end
	local idSeen, idOk, idDup = {}, true, false
	for _, key in ipairs(uploaded) do
		local id = icons[key]
		if type(id) ~= "number" or id <= 0 then
			idOk = false
		end
		if idSeen[id] then
			idDup = true
		end
		idSeen[id] = true
	end
	check("Config.ICONS : " .. #uploaded .. " icônes uploadées, identifiants numériques positifs", idOk and #uploaded == 105)
	check("Config.ICONS : aucun identifiant d'icône en double", not idDup)

	suite("Icônes : clé inconnue -> repli")
	check("known : clé connue renvoyée telle quelle", IconKeys.known(icons, "PetChat_v2") == "PetChat_v2" and IconKeys.known(icons, "oeuf_r5") == "oeuf_r5")
	check("known : clé absente, nil ou non texte -> nil (l'appelant garde l'emoji)", IconKeys.known(icons, "pet_inconnu") == nil and IconKeys.known(icons, nil) == nil and IconKeys.known(icons, 4) == nil and IconKeys.known(nil, "PetChat_v2") == nil)
	check("species sans table de modèles -> nil (repli emoji)", IconKeys.species({}, 1) == nil and IconKeys.species(nil, 1) == nil)
	check("Emoji de repli d'un œuf : Config.iconFallback garde 🥚 pour les œufs", Config.iconFallback("egg_r3") == "🥚")

	suite("Icônes : URL publiée")
	local folder = { GetAttribute = function(_, k)
		if k == "PetChat_v2" then
			return "rbxassetid://1"
		end
		return nil
	end }
	check("urlOf : clé connue et publiée -> son URL", IconKeys.urlOf(folder, icons, "PetChat_v2") == "rbxassetid://1")
	check("urlOf : clé connue non publiée, clé inconnue, dossier absent -> nil (rien à l'écran)", IconKeys.urlOf(folder, icons, "oeuf_r1") == nil and IconKeys.urlOf(folder, icons, "pet_inconnu") == nil and IconKeys.urlOf(nil, icons, "PetChat_v2") == nil)
end
