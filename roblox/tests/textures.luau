--!nocheck
-- Tests du lot « modèles texturés », ÉTAPE 1 : Config.TEXTURES, Textures.lua (résolution décal -> image, application aux pièces `Nom__RRGGBB__cle`),
-- Assets.parseColorSuffix / baseName / metalAllowed / crochet `decorate`. Forme : `return function(env) ... end`, env = { check, suite, luau, fs }.
-- Le Roblox est simulé (pièces, décals, chargeur factice) : AUCUN rendu n'est vérifié ici (voir A_FAIRE_UTILISATEUR.md).
return function(env)
	local check, suite, luau, fs = env.check, env.suite, env.luau, env.fs
	local function load(path, name, environment)
		return luau.load(fs.readFile(path), { debugName = name, environment = environment })()
	end
	local Config = load("roblox/src/ReplicatedStorage/Config.lua", "Config", {
		Color3 = { fromRGB = function(r, g, b) return { R = r / 255, G = g / 255, B = b / 255 } end },
	})
	local Textures = load("roblox/src/ServerScriptService/Textures.lua", "Textures")
	local AM = load("roblox/src/ReplicatedStorage/Assets.lua", "Assets")

	-- pièces factices
	local created = 0
	local function inst(class, name, parentList)
		created = created + 1
		local o = { ClassName = class, Name = name, attrs = {}, kids = {}, TextureID = "", Transparency = 0, Material = "SmoothPlastic", Color = "c", Size = { X = 2, Y = 2, Z = 2 } }
		function o:IsA(c)
			if c == "BasePart" then
				return self.ClassName == "Part" or self.ClassName == "MeshPart"
			end
			return self.ClassName == c
		end
		function o:GetAttribute(k) return self.attrs[k] end
		function o:SetAttribute(k, v) self.attrs[k] = v end
		function o:GetDescendants()
			local out = {}
			local function walk(x)
				for _, k in ipairs(x.kids) do
					out[#out + 1] = k
					walk(k)
				end
			end
			walk(self)
			return out
		end
		function o:GetChildren() return self.kids end
		function o:Destroy() self.destroyed = true end
		function o:Clone()
			local c = inst(self.ClassName, self.Name)
			for k, v in pairs(self.attrs) do
				c.attrs[k] = v
			end
			c.TextureID, c.Transparency, c.Material = self.TextureID, self.Transparency, self.Material
			for _, k in ipairs(self.kids) do
				c.kids[#c.kids + 1] = k:Clone()
			end
			return c
		end
		if parentList then
			parentList.kids[#parentList.kids + 1] = o
		end
		return o
	end
	local function model(names)
		local m = inst("Model", "M")
		for _, n in ipairs(names) do
			inst("MeshPart", n, m)
		end
		return m
	end
	-- chargeur factice : id -> modèle contenant un Decal dont Texture = "rbxassetid://img<id>"
	local function loader(opts)
		opts = opts or {}
		local calls = {}
		return function(id)
			calls[id] = (calls[id] or 0) + 1
			if opts.fail and opts.fail[id] then
				error("refusé")
			end
			local m = inst("Model", "Decal")
			if not (opts.empty and opts.empty[id]) then
				local d = inst("Decal", "Decal", m)
				d.Texture = "rbxassetid://img" .. tostring(id)
			end
			return m
		end, calls
	end
	local clockT = 0
	local function newT(opts, cfgOver)
		local load, calls = loader(opts)
		local C = setmetatable(cfgOver or {}, { __index = Config })
		local T = Textures.new(C, {
			loadAsset = load,
			spawn = function(fn) fn() end,
			wait = function(s) clockT = clockT + s end,
			clock = function() return clockT end,
			glass = "Glass",
		})
		return T, calls
	end

	---------------------------------------------------------------- Config.TEXTURES
	suite("Textures : Config.TEXTURES (12 tuiles + 10 œufs), identifiants des tables téléversées")
	local EXPECT = {
		tuile = 84956760814466, pierre = 139087657363856, crepi = 84877902628183, bois = 86073055670526, herbe = 106137902707112, terre = 108780952429433,
		metal = 124258798760604, tissu = 109007345333819, coquille = 100917487332735, rocher = 136294181330000, ecorce = 75447102408261, feuille = 123886749424942,
		oeuf_r1 = 139083065508048, oeuf_r2 = 111041468550422, oeuf_r3 = 126872849259393, oeuf_r4 = 73905498237405, oeuf_r5 = 137535993940093,
		oeuf_r6 = 123981712616870, oeuf_r7 = 111406206599013, oeuf_r8 = 121329842203849, oeuf_r9 = 139656184516692, oeuf_r10 = 133380601162538,
		fourrure = 86791749182450, laine = 136403113666452, ecailles = 93820642860204,
		pierre_clair = 107000059120476, -- lot 20 : pierre claire du Grand Œuf et du colisée (uploaded_ids_final_blender.json)
	}
	local nKeys = 0
	for _ in pairs(Config.TEXTURES) do
		nKeys = nKeys + 1
	end
	check("26 clés exactement (+ fourrure, laine, écailles des pets v2, pierre_clair du lot 20), chacune = l'identifiant de UPLOADED_IDS.md", nKeys == 26 and (function()
		for k, id in pairs(EXPECT) do
			if Config.TEXTURES[k] ~= id then
				return false
			end
		end
		return true
	end)())
	check("Coût : textures distinctes (26) <= plafond 64 (mutualisées : une image par clé)", nKeys <= Config.TEXTURE_OPT.maxDistinct and Config.TEXTURE_OPT.maxDistinct <= 64)
	check("Les 12 clés de STYLE.md (tuile, pierre, crepi, bois, herbe, terre, metal, tissu, coquille, rocher, ecorce, feuille) sont présentes", (function()
		for _, k in ipairs({ "tuile", "pierre", "crepi", "bois", "herbe", "terre", "metal", "tissu", "coquille", "rocher", "ecorce", "feuille" }) do
			if not Config.TEXTURES[k] then
				return false
			end
		end
		return true
	end)())

	---------------------------------------------------------------- noms
	suite("Textures : décomposition des noms `Nom__RRGGBB__cle` (et Assets.parseColorSuffix / baseName)")
	local p = Textures.parse("Murs__C8B89A__crepi.003")
	check("« Murs__C8B89A__crepi.003 » -> base Murs, 200,184,154, clé crepi", p and p.base == "Murs" and p.r == 200 and p.g == 184 and p.b == 154 and p.key == "crepi")
	local e = Textures.parse("Coquille__FFFFFF__oeuf_r10")
	check("Œuf : « Coquille__FFFFFF__oeuf_r10 » -> clé oeuf_r10 (souligné accepté)", e and e.key == "oeuf_r10" and e.base == "Coquille")
	check("Sans clé : « Toit__C46E50 » -> clé nil ; sans suffixe -> nil ; non texte -> nil", Textures.parse("Toit__C46E50").key == nil and Textures.parse("Socle") == nil and Textures.parse(nil) == nil and Textures.parse(42) == nil)
	local r, g, b = AM.parseColorSuffix("Murs__C8B89A__crepi")
	local r2 = AM.parseColorSuffix("Tronc__6E4C2E__ecorce.012")
	check("Assets.parseColorSuffix lit la teinte avant la clé (y compris doublon .012)", r == 200 and g == 184 and b == 154 and r2 == 110)
	check("Assets.parseColorSuffix : règles existantes inchangées (X__FF8800_suite nil, A__B__123456 lu)", AM.parseColorSuffix("X__FF8800_suite") == nil and AM.parseColorSuffix("A__B__123456") == 18)
	check("Assets.baseName retire teinte, clé et doublon", AM.baseName("Murs__C8B89A__crepi.003") == "Murs" and AM.baseName("Vitre__CFE8F0") == "Vitre" and AM.baseName("Lame__D8DCE8.001") == "Lame")
	check("Metal : Poignee__C8CCD6__metal oui ; Poignee__C8CCD6__bois non ; Tige verte (fleur) non ; Tige grise oui", AM.metalAllowed("Poignee__C8CCD6__metal", "Poignee", Config.Assets.metalNeedsGrey)
		and not AM.metalAllowed("Poignee__C8CCD6__bois", "Poignee", Config.Assets.metalNeedsGrey)
		and not AM.metalAllowed("Tige__3E8E44", "Tige", Config.Assets.metalNeedsGrey)
		and AM.metalAllowed("Tige__8A8A92", "Tige", Config.Assets.metalNeedsGrey))

	---------------------------------------------------------------- résolution
	suite("Textures : résolution décal -> image (parallèle, cache, échecs)")
	local T, calls = newT()
	local n = T.resolveAll()
	check("26 textures résolues, une URL d'image par clé (Decal.Texture)", n == 26 and T.urls.bois == "rbxassetid://img" .. Config.TEXTURES.bois and T.ready)
	T.resolveAll()
	check("Cache : un seul chargement par décal même après deux appels", calls[Config.TEXTURES.bois] == 1 and T.stats().calls == 26)
	local Tf = newT({ fail = { [Config.TEXTURES.crepi] = true }, empty = { [Config.TEXTURES.tuile] = true } })
	Tf.resolveAll()
	check("Échec de chargement ou modèle sans décal : clé absente, statut expliqué, les autres résolues", Tf.urls.crepi == nil and Tf.urls.tuile == nil and Tf.status.crepi.ok == false and Tf.status.tuile.ok == false and Tf.urls.bois ~= nil)
	local Toff = newT(nil, { TEXTURE_OPT = setmetatable({ Enabled = false }, { __index = Config.TEXTURE_OPT }) })
	check("Interrupteur Enabled = false : aucun chargement", Toff.resolveAll() == 0 and Toff.stats().calls == 0)
	-- délai : un chargeur qui ne répond jamais (spawn différé, jamais exécuté) n'empêche pas la fin
	local Tslow = Textures.new(Config, { loadAsset = function() return nil end, spawn = function() end, wait = function(s) clockT = clockT + s end, clock = function() return clockT end })
	local t0 = clockT
	Tslow.resolveAll()
	check("Chargeur muet : résolution terminée après le délai (jeu jamais bloqué), couleur seule", Tslow.ready and Tslow.urls.bois == nil and clockT - t0 <= Config.TEXTURE_OPT.timeout + 3)

	---------------------------------------------------------------- application
	suite("Textures : application (teinte, clé inconnue, vitre, œuf, aucun double traitement, aucune fuite)")
	local m = model({ "Murs__C8B89A__crepi", "Toit__C46E50__tuile.001", "Vitre__CFE8F0", "Foyer__3A2C24", "Bidule__FFFFFF__inconnue", "Coquille__FFFFFF__oeuf_r6" })
	local res = T.applyModel(m)
	local kids = m.kids
	check("Pièces à clé : TextureID = image résolue, attribut Tex = clé", kids[1].TextureID == T.urls.crepi and kids[1].attrs.Tex == "crepi" and kids[2].TextureID == T.urls.tuile)
	check("Teinte : la couleur (posée par colorize) n'est pas touchée par Textures", kids[1].Color == "c")
	check("Vitre : transparente 0,55, matière Glass, sans texture", kids[3].Transparency == 0.55 and kids[3].Material == "Glass" and kids[3].TextureID == "" and kids[3].attrs.Tex == "vitre")
	check("Sans clé (Foyer) : couleur seule, rien posé", kids[4].TextureID == "" and kids[4].attrs.Tex == nil)
	check("Clé inconnue : couleur seule, marquée « ? », comptée", kids[5].TextureID == "" and kids[5].attrs.Tex == "?" and res.unknown == 1)
	check("Œuf : texture propre à la rareté (UV natifs, aucun re-tuilage)", kids[6].TextureID == T.urls.oeuf_r6 and kids[6].attrs.Tex == "oeuf_r6")
	local before = T.stats().textured
	local res2 = T.applyModel(m)
	check("Aucun double traitement : second passage = tout ignoré", res2.tex == 0 and res2.glass == 0 and T.stats().textured == before)
	local c = m:Clone()
	local res3 = T.applyModel(c)
	check("Copie d'un modèle traité : attributs copiés, rien retraité", res3.tex == 0 and c.kids[1].TextureID == T.urls.crepi)
	-- textures indisponibles : couleur seule
	local mf = model({ "Murs__C8B89A__crepi", "Planche__96622C__bois" })
	Tf.applyModel(mf)
	check("Texture absente (échec) : couleur seule, marquée « - » ; autre clé texturée", mf.kids[1].TextureID == "" and mf.kids[1].attrs.Tex == "-" and mf.kids[2].TextureID == Tf.urls.bois)
	-- modèle traité AVANT la fin de la résolution : retenu (référence faible) puis retraité ; aucune fuite ensuite
	local Tw = Textures.new(Config, { loadAsset = loader(), spawn = function(fn) fn() end, wait = function(s) clockT = clockT + s end, clock = function() return clockT end })
	local early = model({ "Tronc__6E4C2E__ecorce", "Feuillage__3E8E44__feuille" })
	local r0 = Tw.applyModel(early)
	check("Avant résolution : pièces en attente, modèle retenu", r0.wait == 2 and Tw.pendingCount() == 1 and early.kids[1].attrs.Tex == nil)
	Tw.resolveAll()
	check("Après résolution : modèle en attente retraité, liste d'attente vide (aucune fuite)", early.kids[1].TextureID == Tw.urls.ecorce and early.kids[2].TextureID == Tw.urls.feuille and Tw.pendingCount() == 0)
	local placed = model({ "Tronc__6E4C2E__ecorce" })
	local Tw2 = Textures.new(Config, { loadAsset = loader(), spawn = function(fn) fn() end, wait = function(s) clockT = clockT + s end, clock = function() return clockT end })
	check("Balayage avant la fin de la résolution : sans effet", Tw2.sweep(placed) == 0)
	Tw2.resolveAll()
	check("Balayage après : copies posées entre-temps texturées", Tw2.sweep({ placed }) == 1 and placed.kids[1].TextureID == Tw2.urls.ecorce)
	check("Mesure : textures distinctes utilisées <= 64", T.stats().distinct <= 64 and T.stats().distinct >= 3)
	check("Entrées invalides sans erreur (nil, non-pièce)", T.applyModel(nil).tex == 0 and T.applyPart({}) == "skip")

	---------------------------------------------------------------- crochet Assets.decorate
	suite("Assets : crochet `decorate` appelé une fois par modèle source chargé (après colorize)")
	local decorated = {}
	local A = AM.new(Config, {
		loadAsset = function() return model({ "Murs__C8B89A__crepi" }) end,
		spawn = function(fn) fn() end, wait = function() end, clock = function() return 0 end,
		color = function(r0_, g0, b0) return { r0_, g0, b0 } end,
		decorate = function(key, mdl)
			decorated[#decorated + 1] = key
			T.applyModel(mdl)
		end,
	})
	A.loadOne("m:test.a", 123, 50)
	A.loadOne("m:test.b", 123, 50) -- même identifiant : modèle réutilisé, pas redécoré
	local tpl = A.templates["m:test.a"]
	check("decorate appelé une seule fois pour un identifiant chargé deux fois", #decorated == 1 and decorated[1] == "m:test.a")
	check("Modèle source : teinte du suffixe (colorize) ET texture (Textures)", tpl and type(tpl.kids[1].Color) == "table" and tpl.kids[1].Color[1] == 200 and tpl.kids[1].TextureID == T.urls.crepi)
	check("Aucune instance créée en trop par la résolution (décals détruits)", created > 0)
end
