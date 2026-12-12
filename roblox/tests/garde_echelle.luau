--!nocheck
-- Tests de l'audit « modèles mal dimensionnés ou sans texture » : garde-fou générique Assets.clampModel (plafond absolu vérifié APRÈS la mise à
-- l'échelle), plafonds des pets (emprise <= min(3 h, 2 x plafond de l'espèce)), pose de décor (Assets.place / Builder.setModel), boutique d'œufs
-- (HubShop.scaleFor : FBX livré 100 fois trop grand), combat (BattleLayout.modelSpanCap), et absence d'échelle ABSOLUE (ScaleTo(k) sans GetScale)
-- dans le code (cause du pet suiveur géant). Forme : `return function(env) ... end`, env = { check, suite, luau, fs }.
-- Style : pas de `+=`, pas de `continue`. Aucun rendu : rien de tout cela n'a été vu dans Roblox Studio.
return function(env)
	local check, suite, luau, fs = env.check, env.suite, env.luau, env.fs
	local function load(path, name, environment)
		return luau.load(fs.readFile(path), { debugName = name, environment = environment })()
	end
	local AM = load("roblox/src/ReplicatedStorage/Assets.lua", "Assets")
	local Config = load("roblox/src/ReplicatedStorage/Config.lua", "Config", {
		Color3 = { fromRGB = function(r, g, b) return { R = r / 255, G = g / 255, B = b / 255 } end },
	})
	local HubShop = load("roblox/src/ServerScriptService/HubShop.lua", "HubShop")
	local BL = load("roblox/src/ReplicatedStorage/BattleLayout.lua", "BattleLayout")
	local T = {}

	-- Faux modèle : taille brute (sx, sy, sz) x échelle courante ; ScaleTo ABSOLU comme Roblox ; `log` garde chaque échelle posée.
	local function fake(sx, sy, sz)
		local m = { sx = sx, sy = sy, sz = sz, k = 1, log = {} }
		function m.GetExtentsSize(self)
			return { X = self.sx * self.k, Y = self.sy * self.k, Z = self.sz * self.k }
		end
		function m.GetScale(self)
			return self.k
		end
		function m.ScaleTo(self, k)
			self.k = k
			self.log[#self.log + 1] = k
		end
		return m
	end
	local function near(a, b, eps)
		return type(a) == "number" and math.abs(a - b) <= (eps or 1e-6)
	end

	suite("Garde-fou d'échelle : Assets.clampFactor (pur)")
	check("Boîte dans les plafonds : facteur 1", AM.clampFactor(2, 2, 2, { maxHeight = 3, maxSpan = 3 }) == 1)
	check("Emprise trop grande : facteur = plafond / emprise", near(AM.clampFactor(12, 2, 4, { maxSpan = 6 }), 0.5))
	check("Hauteur trop grande : facteur = plafond / hauteur", near(AM.clampFactor(1, 10, 1, { maxHeight = 5 }), 0.5))
	check("Le plus sévère des plafonds gagne", near(AM.clampFactor(12, 10, 4, { maxHeight = 5, maxSpan = 3 }), 0.25))
	check("Plafond absolu (400 studs) même sans limite donnée", near(AM.clampFactor(800, 10, 10, nil), 0.5) and AM.GUARD.absMax == 400)
	check("Mesures absurdes : nil (NaN, négatif, nulle, > 1e5, non nombre)", AM.clampFactor(0 / 0, 1, 1) == nil and AM.clampFactor(-1, 1, 1) == nil
		and AM.clampFactor(0, 0, 0) == nil and AM.clampFactor(2e5, 1, 1) == nil and AM.clampFactor("1", 1, 1) == nil and AM.clampFactor(math.huge, 1, 1) == nil)

	suite("Garde-fou d'échelle : Assets.clampModel (mesure, réduction RELATIVE, remesure)")
	T.m = fake(2, 2, 2)
	T.ok, T.f = AM.clampModel(T.m, { maxHeight = 3, maxSpan = 3 })
	check("Modèle normal : rendu inchangé (aucun ScaleTo)", T.ok == true and T.f == 1 and #T.m.log == 0)
	-- grenouille plate : 10 de large, 1,7 de haut (déjà ramenée à sa hauteur cible par fitHeight, échelle 0,05 d'un FBX de 200 x 34 x 180)
	T.m = fake(200, 34, 180)
	T.m.k = 0.05
	T.lim = AM.petLimits(1.7, 3.4)
	T.ok, T.f = AM.clampModel(T.m, T.lim)
	T.e = T.m:GetExtentsSize()
	check("Pet plat (10 x 1,7 x 9) : réduit RELATIVEMENT (échelle 0,05 x f, jamais une échelle absolue)", T.ok == true and near(T.m.k, 0.05 * T.f) and T.f < 1)
	check("Pet plat : emprise finale <= 3 x 1,7 = 5,1 studs", math.max(T.e.X, T.e.Z) <= 5.1 + 1e-6 and near(math.max(T.e.X, T.e.Z), 5.1, 1e-3))
	T.m = fake(1000, 2, 1000)
	T.ok, T.why = AM.clampModel(T.m, { maxSpan = 6 })
	check("Réduction nécessaire plus forte que x 0,2 (plan de sol de 1000 studs) : refusé, modèle intact", T.ok == false and type(T.why) == "string" and #T.m.log == 0)
	T.m = fake(1000, 2, 1000)
	check("minFactor surchargeable (0) : réduit au lieu de refuser", AM.clampModel(T.m, { maxSpan = 6, minFactor = 0 }) == true and near(T.m:GetExtentsSize().X, 6))
	T.m = fake(3e5, 1, 1)
	check("Mesure absurde (> 1e5) : refusé", AM.clampModel(T.m, {}) == false and #T.m.log == 0)
	T.bad = { GetExtentsSize = function() error("illisible") end }
	check("Modèle illisible : refusé sans erreur", AM.clampModel(T.bad, {}) == false and AM.clampModel(nil, {}) == false)
	T.lie = fake(20, 2, 20)
	function T.lie.ScaleTo(self, k)
		self.log[#self.log + 1] = k -- ScaleTo sans effet : la remesure le voit
	end
	check("Réduction sans effet (remesure) : refusé", AM.clampModel(T.lie, { maxSpan = 10 }) == false)

	suite("Garde-fou d'échelle : plafonds des pets et des poses de décor")
	T.p = AM.petLimits(1.7, 3.4)
	check("Pet commun (1,7) : hauteur <= 3,74, emprise <= 5,1", near(T.p.maxHeight, 3.74) and near(T.p.maxSpan, 5.1))
	T.p = AM.petLimits(3.4, 3.4)
	check("Pet colossal (3,4) : emprise <= 2 x plafond = 6,8 (jamais plus large que 1,4 joueur)", near(T.p.maxSpan, 6.8) and near(T.p.maxHeight, 3.74))
	T.allOk = true
	for idx = 1, #Config.PETS do
		local cap = Config.petHeightCap(idx)
		for s = 1, #Config.SIZES do
			local h = Config.petTargetHeight(Config.PETS[idx].tier, Config.SIZES[s].scale, idx)
			local l = AM.petLimits(h, cap)
			if l.maxSpan > 2 * Config.Assets.targetHeights.petHard + 1e-9 or l.maxHeight > Config.Assets.targetHeights.petHard * 1.1 + 1e-9 or l.maxSpan < h then
				T.allOk = false
			end
		end
	end
	check("Toutes les espèces x toutes les tailles : emprise <= 2 x petHard (6,8), hauteur <= petHard x 1,1, jamais sous la hauteur cible", T.allOk)
	check("Pose par hauteur : hauteur <= 1,1 h, emprise <= 8 h (massif de fleurs livré : 4,2 h, accepté)", near(AM.placeLimits(2, nil).maxSpan, 16) and near(AM.placeLimits(2, nil).maxHeight, 2.2)
		and AM.clampFactor(5, 1.2, 4.4, AM.placeLimits(1.2, nil)) == 1)
	check("Pose par longueur : emprise <= 1,1 L, hauteur <= 4 L ; colisée 70,8 x 21 accepté tel quel", near(AM.placeLimits(nil, 10).maxSpan, 11) and near(AM.placeLimits(nil, 10).maxHeight, 40)
		and AM.clampFactor(70.8, 21, 70.8, AM.placeLimits(nil, 70.8)) == 1)
	check("Bosquets mesurés (lot 18, pose par longueur) : facteur 1", AM.clampFactor(45.05, 11.29, 14.98, AM.placeLimits(nil, 45)) == 1 and AM.clampFactor(26, 13.21, 26, AM.placeLimits(nil, 26)) == 1)
	check("Sans cible : seul le plafond absolu s'applique", next(AM.placeLimits(nil, nil)) == nil)

	suite("Garde-fou d'échelle : Assets.fitFactor (FBX en centimètres)")
	check("Dans la tolérance : 1 (rendu livré conservé)", AM.fitFactor(12.5, 12, 0.25) == 1)
	check("100 fois trop grand : facteur 0,01", near(AM.fitFactor(1200, 12, 0.25), 0.01))
	check("Trop petit (x 1/10) : facteur 10", near(AM.fitFactor(1.2, 12), 10))
	check("Au-delà de 200 fois ou mesure absurde : nil", AM.fitFactor(3000, 12) == nil and AM.fitFactor(0.01, 12) == nil and AM.fitFactor(0 / 0, 12) == nil and AM.fitFactor(5, 0) == nil)

	suite("Boutique d'œufs (HubShop) : taille vérifiée avant la pose")
	check("Spécifications des 5 modèles (A5 B4/B5) : boutique 12 de large, présentoir 3,2 de haut, panneau 3, caisse 2,5, étal 10",
		HubShop.SIZE.egg_shop.span == 12 and HubShop.SIZE.egg_display.height == 3.2 and HubShop.SIZE.price_sign.height == 3 and HubShop.SIZE.egg_crate.span == 2.5 and HubShop.SIZE.stall.span == 10)
	check("Boutique livrée à la bonne taille (12 x 7 x 5) : facteur 1, rendu inchangé", HubShop.scaleFor(12, 7, 5, HubShop.SIZE.egg_shop) == 1)
	T.f = HubShop.scaleFor(1200, 700, 500, HubShop.SIZE.egg_shop)
	check("Boutique 100 fois trop grande (1200 x 700 x 500 : le « grand mur plat ») : facteur 0,01", near(T.f, 0.01))
	check("Étal 100 fois trop grand : facteur 0,01 ; présentoir 100 fois trop grand (par la hauteur) : 0,01", near(HubShop.scaleFor(1000, 800, 600, HubShop.SIZE.stall), 0.01)
		and near(HubShop.scaleFor(200, 320, 200, HubShop.SIZE.egg_display), 0.01))
	check("Dimensions absurdes (x 1000) : refus (nil), le procédural reste", HubShop.scaleFor(12000, 7000, 5000, HubShop.SIZE.egg_shop) == nil)
	check("Plan de sol oublié dans le FBX (boutique 12 de large mais 200 de haut) : refus", HubShop.scaleFor(12, 200, 5, HubShop.SIZE.egg_shop) == nil)
	check("Spécification ou mesure illisible : refus", HubShop.scaleFor(12, 7, 5, nil) == nil and HubShop.scaleFor(0 / 0, 7, 5, HubShop.SIZE.egg_shop) == nil and HubShop.scaleFor(0, 0, 0, HubShop.SIZE.stall) == nil)
	T.src = fs.readFile("roblox/src/ServerScriptService/HubShop.lua")
	check("put() remet à l'échelle RELATIVEMENT puis remesure (avant : modèle posé à sa taille native)", string.find(T.src, "model:ScaleTo(model:GetScale() * f)", 1, true) ~= nil
		and string.find(T.src, "HubShop.scaleFor(e2.X, e2.Y, e2.Z, spec) ~= 1", 1, true) ~= nil)

	suite("Combat et éclosion : emprise des modèles de pets publiés (PetModels)")
	check("Combat : facteur de hauteur conservé si l'emprise tient (3 x la hauteur)", near(BL.modelSpanCap(0.5, 4, 4, 3), 0.5))
	T.f = BL.modelSpanCap(BL.modelScale(2, 3), 20, 18, 3)
	check("Combat : grenouille plate (20 x 2 x 18 -> hauteur 3) réduite à une emprise de 9", near(T.f * 20, 9))
	check("Combat : facteur ou cible absurde -> nil (repli procédural)", BL.modelSpanCap(nil, 1, 1, 3) == nil and BL.modelSpanCap(1, 1, 1, 0) == nil)
	T.bs = fs.readFile("roblox/src/StarterPlayerScripts/BattleScene.lua")
	T.h3 = fs.readFile("roblox/src/StarterPlayerScripts/Hatch3D.lua")
	check("BattleScene applique modelSpanCap (pets et mobs) ; Hatch3D borne l'emprise à 3 h", select(2, string.gsub(T.bs, "L.modelSpanCap%(f, ext.X, ext.Z", "")) == 2
		and string.find(T.h3, "k = 3 * h / span", 1, true) ~= nil)

	suite("Aucune échelle ABSOLUE : ScaleTo(k) sans GetScale (pet suiveur géant)")
	T.b = fs.readFile("roblox/src/ServerScriptService/Builder.lua")
	check("Pet suiveur : ScaleTo(GetScale() x 0,45), plus ScaleTo(0.45)", string.find(T.b, "model:ScaleTo(model:GetScale() * 0.45)", 1, true) ~= nil and string.find(T.b, "model:ScaleTo(0.45)", 1, true) == nil)
	-- simulation du bug : FBX de 30 studs, ramené à 1,7 par fitHeight (échelle 1,7 / 30), puis suiveur
	T.m = fake(10, 30, 12)
	T.m:ScaleTo(1.7 / 30)
	T.abs = 0.45 * 30 -- ancienne règle : ScaleTo(0.45)
	T.m:ScaleTo(T.m:GetScale() * 0.45)
	check("Simulation : suiveur d'un FBX de 30 studs = " .. (math.floor(T.m:GetExtentsSize().Y * 100 + 0.5) / 100) .. " studs (ancien calcul : " .. T.abs .. ")", near(T.m:GetExtentsSize().Y, 1.7 * 0.45) and T.abs > 10)
	-- tout appel ScaleTo du code : relatif (GetScale) ou dans la liste des exceptions justifiées
	T.ALLOW = {
		["VfxKit.lua"] = true, -- base = model:GetScale() lu juste avant (animation relative)
		["Animations.client.lua"] = true, -- idem (pop des pets : base = GetScale())
		["BaseUpgradeFx.lua"] = true, -- conteneur BaseUpgrade créé à l'échelle 1 (le modèle Blender est un enfant déjà mis à l'échelle)
	}
	T.bad = {}
	for _, dir in ipairs({ "roblox/src/ServerScriptService", "roblox/src/ReplicatedStorage", "roblox/src/StarterPlayerScripts", "roblox/src/Hub/ServerScriptService" }) do
		for _, f in ipairs(fs.readDir(dir)) do
			if string.sub(f, -4) == ".lua" and not T.ALLOW[f] then
				local src = fs.readFile(dir .. "/" .. f)
				for line in string.gmatch(src, "[^\n]+") do
					if string.find(line, ":ScaleTo(", 1, true) and not string.find(line, "GetScale()", 1, true) and not string.find(line, "fx.base", 1, true)
						and not string.find(line, "new:ScaleTo(1)", 1, true) and not string.match(line, "^%s*%-%-") then
						T.bad[#T.bad + 1] = f .. " : " .. line
					end
				end
			end
		end
	end
	check("Tous les ScaleTo du code sont relatifs (GetScale() x k) ou justifiés" .. (#T.bad > 0 and (" ; fautifs : " .. table.concat(T.bad, " | ")) or ""), #T.bad == 0)
	check("Pets (customPet), gardiens, corbeau, pose de décor (Assets.place, Builder.setModel), forme 2 : garde-fou appliqué après la mise à l'échelle",
		select(2, string.gsub(T.b, "AssetsMod%.clampModel%(", "")) >= 5 and string.find(fs.readFile("roblox/src/ReplicatedStorage/Assets.lua"), "Assets.clampModel(model, Assets.placeLimits(height, length))", 1, true) ~= nil)
	T.cl = fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua")
	check("PNJ (client) : de 1/200 à 200 et arête finale <= 30 studs, sinon PNJ procédural (avant : f < 0,05 laissait un FBX 100 fois trop grand)",
		string.find(T.cl, "f > 0.005 and f < 200 and math.max(size.X, size.Y, size.Z) * f <= 30", 1, true) ~= nil and string.find(T.cl, "if not sized then", 1, true) ~= nil)
end
