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
	check("Pet plat : emprise finale <= min(3 x 1,7 ; 1,3 x 3,4) = 4,42 studs (lot taille 2)", math.max(T.e.X, T.e.Z) <= 4.42 + 1e-6 and near(math.max(T.e.X, T.e.Z), 4.42, 1e-3))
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
	check("Pet commun (1,7, plafond 3,4) : hauteur <= 3,4 (plafond ABSOLU, lot taille : plus de marge de 10 %), emprise <= 1,3 x 3,4 = 4,42 (lot taille 2)", near(T.p.maxHeight, 3.4) and near(T.p.maxSpan, 4.42))
	T.p = AM.petLimits(3.4, 3.4)
	check("Pet colossal (3,4) : emprise <= 1,3 x plafond = 4,42 (lot taille 2, avant 6,8), hauteur <= 3,4", near(T.p.maxSpan, 4.42) and near(T.p.maxHeight, 3.4))
	T.allOk = true
	for idx = 1, #Config.PETS do
		local cap = Config.petHeightCap(idx)
		for s = 1, #Config.SIZES do
			local h = Config.petTargetHeight(Config.PETS[idx].tier, Config.SIZES[s].scale, idx)
			local l = AM.petLimits(h, cap)
			if l.maxSpan > 1.3 * Config.Assets.targetHeights.petHard + 1e-9 or l.maxSpan > 1.3 * cap + 1e-9 or l.maxHeight > Config.Assets.targetHeights.petHard + 1e-9 or l.maxSpan < h then
				T.allOk = false
			end
		end
	end
	check("Toutes les espèces x toutes les tailles : emprise <= 1,3 x plafond de l'espèce (<= 4,42), hauteur <= petHard, jamais sous la hauteur cible", T.allOk)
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
	check("Pet suiveur : ScaleTo(GetScale() x followerK = 0,45), plus ScaleTo(0.45)", string.find(T.b, "model:ScaleTo(model:GetScale() * Config.PET_CEILING.followerK)", 1, true) ~= nil and Config.PET_CEILING.followerK == 0.45 and string.find(T.b, "model:ScaleTo(0.45)", 1, true) == nil)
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

	---------------------------------------------------------------- LOT TAILLE : plafonds par contexte (retour Studio « pets beaucoup trop grands »)
	suite("Lot taille : plafonds absolus par contexte (joueur R15 = 5 studs)")
	local HL = load("roblox/src/ReplicatedStorage/HouseLayout.lua", "HouseLayout")
	local P = Config.Assets.targetHeights.player
	-- RETOURS STUDIO 4 (« pets toujours trop gros ») : plafonds du monde baissés de 25 % (lot taille 2 : 2,5 -> 3,4 posé, 2 -> 3 suiveur)
	-- RETOURS STUDIO 5 (« pets trop grands », encore) : nouvelle baisse de 25 % (x 0,75 sur les plafonds et worldK)
	check("Plafonds (retours Studio 5, encore -25 %) : posé / monde Commun 1,425 (29 %) -> Mythique et au-delà 1,9125 (38 %) <= 1,9875 ; suiveur Commun 1,125 (23 %) -> 1,6875 (34 %) ; hauteur du monde x 0,5625",
		near(Config.petCeiling("base", 1), 1.425) and near(Config.petCeiling("base", 6), 1.9125) and near(Config.petCeiling("base", 10), 1.9125) and Config.petCeiling("base", 10) <= 0.4 * P
			and near(Config.petCeiling("world", 1), 1.425) and near(Config.petCeiling("world", 6), 1.9125) and near(Config.petCeiling("follower", 1), 1.125) and near(Config.petCeiling("follower", 10), 1.6875)
			and Config.petCeiling("follower", 1) <= 0.23 * P + 1e-9 and Config.petCeiling("follower", 10) <= 0.34 * P + 1e-9 and Config.petCeiling("base", 3) < Config.petCeiling("base", 4)
			and near(Config.petCeiling("base", 1), 0.75 * 1.9) and near(Config.petCeiling("follower", 10), 0.75 * 2.25) and near(Config.PET_CEILING.baseMax, 0.75 * 2.65) and near(Config.PET_CEILING.worldK, 0.75 * 0.75))
	T.ctx = { base = 0, follower = 0, commonBase = 0, commonFollower = 0, evo = 0 }
	T.ctxOk, T.why = true, ""
	for idx = 1, #Config.PETS do
		local def = Config.PETS[idx]
		local prevH = 0
		for _, s in ipairs(Config.SIZE_ORDER) do
			local sc = Config.SIZES[s].scale
			local hb, hf = Config.petHeight("base", idx, sc), Config.petHeight("follower", idx, sc)
			local he = Config.petHeight("base", idx, sc, 2)
			T.ctx.base, T.ctx.follower, T.ctx.evo = math.max(T.ctx.base, hb), math.max(T.ctx.follower, hf), math.max(T.ctx.evo, he)
			if def.tier == 1 then
				T.ctx.commonBase, T.ctx.commonFollower = math.max(T.ctx.commonBase, hb), math.max(T.ctx.commonFollower, hf)
			end
			if hb > Config.petCeiling("base", def.tier) + 1e-9 or he > Config.petCeiling("base", def.tier) + 1e-9 or hf > Config.petCeiling("follower", def.tier) + 1e-9 then
				T.ctxOk, T.why = false, def.name .. " " .. Config.SIZES[s].name .. " au-dessus du plafond"
			end
			if hb <= prevH + 1e-9 then
				T.ctxOk, T.why = false, def.name .. " : ordre des tailles perdu"
			end
			prevH = hb
		end
	end
	check(string.format("%d espèces x 6 tailles x 2 formes : posé <= plafond de rareté (max %.2f studs = %d %% du joueur, <= 70 %%), forme 2 <= plafond (max %.2f), ordre des tailles conservé%s",
		#Config.PETS, T.ctx.base, math.floor(T.ctx.base / P * 100 + 0.5), T.ctx.evo, T.ctxOk and "" or " : " .. T.why), T.ctxOk and T.ctx.base <= 0.7 * P + 1e-9 and T.ctx.evo <= 0.7 * P + 1e-9)
	check(string.format("Communs : posé <= 2,5 = 50 %% (max %.2f = %d %%), suiveur <= 40 %% (max %.2f) ; tout suiveur <= 60 %% (max %.2f)", T.ctx.commonBase, math.floor(T.ctx.commonBase / P * 100 + 0.5), T.ctx.commonFollower, T.ctx.follower),
		T.ctx.commonBase <= 0.5 * P + 1e-9 and T.ctx.commonFollower <= 0.4 * P + 1e-9 and T.ctx.follower <= 0.6 * P + 1e-9)
	check("Taille Normale au monde x 0,5625 (Commun 1,7 -> 0,95625 ; Divin 2,5 -> 1,40625), proportions entre raretés inchangées ; courbe de forme (combat) intacte (Commun 1,7, Divin 2,5)",
		near(Config.petHeight("base", 1, 1), 0.95625) and near(Config.petWorldHeight(10, 1), 1.40625) and near(Config.petTargetHeight(10, 1), 2.5) and Config.petHeightCap(1) <= 2.5 + 1e-9
		and near(Config.petWorldHeight(10, 1) / Config.petWorldHeight(1, 1), 2.5 / 1.7) and Config.petWorldCap(1) <= 1.425 + 1e-9)

	suite("Lot taille : cause racine (mesure dans le repère d'une pièce tournée par l'import FBX)")
	-- Faux modèle « importé » : GetExtentsSize s'aligne sur une pièce tournée de 90° (Y = profondeur du monde) ; GetBoundingBox (pivot aligné) donne
	-- la vraie boîte. Manchot : 1 de large, 2 de haut, 1 de profondeur.
	local function imported(w, h, d)
		local m = { w = w, h = h, d = d, k = 1 }
		function m.GetExtentsSize(self)
			return { X = self.w * self.k, Y = self.d * self.k, Z = self.h * self.k }
		end
		function m.GetBoundingBox(self)
			return nil, { X = self.w * self.k, Y = self.h * self.k, Z = self.d * self.k }
		end
		function m.GetScale(self)
			return self.k
		end
		function m.ScaleTo(self, k)
			self.k = k
		end
		return m
	end
	T.old = imported(10, 20, 10)
	AM.fitHeight(T.old, 1.7)
	AM.clampModel(T.old, AM.petLimits(1.7, 3.4))
	T.oldH = select(2, T.old:GetBoundingBox()).Y
	T.new = imported(10, 20, 10)
	T.okN = AM.fitHeight(T.new, 1.7, AM.worldBox)
	AM.clampModel(T.new, AM.petLimits(1.7, 2.7), AM.worldBox)
	T.newH = select(2, T.new:GetBoundingBox()).Y
	check(string.format("Manchot Commun importé couché : ancien calcul %.2f studs à l'écran (profondeur mise à 1,7), nouveau %.2f (hauteur réelle)", T.oldH, T.newH), near(T.oldH, 3.4) and T.okN == true and near(T.newH, 1.7, 1e-3))
	T.big = imported(4, 30, 4)
	AM.fitHeight(T.big, 2.89, AM.worldBox)
	AM.clampModel(T.big, AM.petLimits(2.7, 2.7), AM.worldBox)
	check("Plafond absolu après coup : modèle posé à 2,89 (au-dessus du plafond 2,7) ramené à 2,7", near(select(2, T.big:GetBoundingBox()).Y, 2.7, 1e-3))
	check("Assets.worldBox : boîte alignée (GetBoundingBox), repli GetExtentsSize, illisible -> nil", select(2, AM.worldBox(imported(1, 2, 3))) == 2 and select(2, AM.worldBox(fake(1, 5, 1))) == 5
		and AM.worldBox({ GetBoundingBox = function() error("x") end }) == nil)
	T.cp = string.find(T.b, "local function customPet", 1, true)
	T.cpBody = T.cp and string.sub(T.b, T.cp, (string.find(T.b, "\nend\n", T.cp, true) or #T.b)) or ""
	T.iA, T.iF = string.find(T.cpBody, "AssetsMod.alignPivot(clone)", 1, true), string.find(T.cpBody, "AssetsMod.fitHeight(clone, height, AssetsMod.worldBox)", 1, true)
	check("Builder (customPet) : pivot aligné et orientation corrigée AVANT la mesure ; hauteur et garde-fou sur la boîte alignée", T.iA ~= nil and T.iF ~= nil and T.iA < T.iF
		and string.find(T.cpBody, "AssetsMod.petLimits(height, Config.petWorldCap(petIdx)), AssetsMod.worldBox)", 1, true) ~= nil and string.find(T.cpBody, "Config.petWorldHeight(Config.PETS[petIdx].tier, size.scale, petIdx)", 1, true) ~= nil)
	check("Builder : pet procédural mesuré et plafonné (avant : aucune mesure), forme 2 revérifiée pour tous, suiveur plafonné (Config.petCeiling follower)",
		string.find(T.b, "local okC, fC = AssetsMod.clampModel(model, AssetsMod.petLimits(", 1, true) ~= nil and string.find(T.b, "AssetsMod.petLimits(cap, cap), AssetsMod.worldBox)", 1, true) ~= nil
			and string.find(T.b, 'maxHeight = Config.petCeiling("follower", tierF), maxSpan = Config.petSpanCeiling("follower", tierF), minFactor = 0 }, AssetsMod.worldBox)', 1, true) ~= nil)
	-- pire cas procédural (oreilles longues 2,15 R au-dessus, pieds 1,15 R dessous ; tentacules 1,8 R ; auréole) : R = 0,9 x (taille / Normal) x échelle d'espèce
	T.worst = 0
	for idx = 1, #Config.PETS do
		local def = Config.PETS[idx]
		local R = 0.9 * Config.PET_CEILING.worldK * (Config.petTargetHeight(def.tier, 1.7, idx) / Config.petTargetHeight(def.tier, 1, idx)) * math.min(math.max(def.scale or 1, 0.7), 1.3)
		local h = 3.8 * R
		local fC = math.min(1, Config.petWorldCap(idx) / h)
		T.worst = math.max(T.worst, h * fC)
	end
	check(string.format("Pet procédural Colossal (pire forme 3,8 R) : ramené sous le plafond de rareté du monde (max %.2f studs <= 1,9125 ; sans plafond : jusqu'à ~7,5)", T.worst), T.worst <= 1.9125 + 1e-9)
	T.hp = load("roblox/src/ReplicatedStorage/Hatch3DPlan.lua", "Hatch3DPlan")
	check("Éclosion (cadrée par sa caméra) : hauteur 2,6 x taille bornée [0,7 ; 1,4] -> <= 3,64 studs, emprise <= 3 h", type(T.hp.PET_HEIGHT) == "number" and T.hp.PET_HEIGHT * 1.4 <= 3.64 + 1e-9)
	check("Combat (ViewportFrame cadré) : hauteur bornée par BattleLayout [MODEL_MIN_H ; MODEL_MAX_H]", type(BL.MODEL_MAX_H) == "number" and BL.MODEL_MAX_H <= 6)

	suite("Lot taille : Parc des pets (HouseLayout.park, pur) et signalétique")
	T.pads = {}
	for i = 1, 20 do
		local col, row = (i - 1) % 5, (i - 1) // 5
		T.pads[i] = { x = -18 + col * 9, z = -4 + row * 9 }
	end
	T.floor = { x0 = -22, x1 = 22, z0 = 10, z1 = 30 }
	T.pk = HL.park(T.pads, T.floor, 30, 32)
	check("Maison au fond : 10 emplacements dehors (Parc), 10 dans la maison (compagnons) ; barrière arrêtée devant la façade", T.pk ~= nil and #T.pk.outside == 10 and #T.pk.inside == 10 and T.pk.z1 <= 10 and T.pk.z0 <= -8 and T.pk.x0 <= -22 and T.pk.x1 >= 22)
	T.pk2 = HL.park(T.pads, nil, 30, 32)
	check("Sans maison (enclos, château) : un seul parc autour des 20 emplacements, borné à la dalle", T.pk2 ~= nil and #T.pk2.outside == 20 and T.pk2.z1 <= 31.5 and T.pk2.x1 <= 29.5)
	check("Moins de 2 emplacements dehors, ou entrées invalides : pas de barrière (nil)", HL.park({ [1] = { x = 0, z = 20 } }, T.floor, 30, 32) == nil and HL.park(nil) == nil and HL.park({ { x = 0 / 0, z = 1 } }) == nil)
	T.side = { [1] = { x = 0, z = 15 }, [2] = { x = 26, z = 15 }, [3] = { x = 26, z = 24 } }
	check("Emplacements à côté de la maison (barrière impossible sans couper la façade) : nil, panneau seul", HL.park(T.side, T.floor, 30, 32) == nil)
	check("Builder.petPark : barrière sans collision ni requête ni contact (aucun emplacement déplacé), panneau « 🐾 Parc des pets », appelée par baseUpgrade",
		string.find(T.b, "function Builder.petPark", 1, true) ~= nil and string.find(T.b, "CanCollide = false, CanQuery = false, CanTouch = false }, folder)", 1, true) ~= nil
			and string.find(T.b, "Parc des pets", 1, true) ~= nil and string.find(T.b, "made += Builder.petPark(folder, cf0, level, parkPads, parkFloor, halfX, backZ)", 1, true) ~= nil)

	suite("Lot taille : œufs du carrousel à la vraie forme")
	T.ca = string.find(T.b, "function Builder.carousel", 1, true)
	T.caBody = T.ca and string.sub(T.b, T.ca, (string.find(T.b, "\nend\n", T.ca, true) or #T.b)) or ""
	check("Carrousel : modèle Blender de la rareté (dressEgg, comme Builder.egg), sinon UNE Part ovale (SpecialMesh sphère 2,4 x 3,2) ; plus de Part « Ball » ; aucune PointLight ; reconstruit à l'arrivée des modèles",
		string.find(T.caBody, "if dress == true and dressEgg(egg, t, { height = Config.eggHeight(t) * es, maxSize = { w = mx.w * es, h = mx.h * es } }) then", 1, true) ~= nil and string.find(T.b, "Builder.carousel(world, true)", 1, true) ~= nil and string.find(T.caBody, "PartType.Ball", 1, true) == nil and string.find(T.caBody, "PointLight", 1, true) == nil
			and string.find(T.caBody, "Vector3.new(2.4 * es, 3.2 * es, 2.4 * es)", 1, true) ~= nil
			and string.find(fs.readFile("roblox/src/ServerScriptService/Main.server.lua"), "pcall(Builder.refreshCarousel)", 1, true) ~= nil)

	---------------------------------------------------------------- LOT TAILLE 2 : plafonds durcis, largeur, œuf porté, diagnostic Studio
	suite("Lot taille 2 : simulation de la chaîne Builder (toutes espèces x tailles x formes x contextes x 6 formes de boîte)")
	-- Chaîne simulée sur un faux modèle (boîte r x 1 x 1, r = largeur / hauteur) : fitHeight (hauteur cible) -> garde-fou petLimits(h, plafond d'espèce)
	-- -> forme 2 (petEvolvedScale puis petLimits(cap, cap)) -> suiveur (x followerK puis plafonds « follower » de hauteur ET de largeur, minFactor 0).
	T.ratios = { 0.6, 1, 1.5, 2, 3, 5 }
	T.mx = { base = {}, follower = {} }
	T.simOk, T.simWhy, T.simN = true, "", 0
	for idx = 1, #Config.PETS do
		local def = Config.PETS[idx]
		local cap = Config.petWorldCap(idx) -- RETOURS STUDIO 4 : chaîne du monde (Builder : petWorldHeight / petWorldCap)
		for _, sz in ipairs(Config.SIZE_ORDER) do
			local sc = Config.SIZES[sz].scale
			for form = 1, 2 do
				for _, r in ipairs(T.ratios) do
					local m = fake(r, 1, 1)
					local h = Config.petWorldHeight(def.tier, sc, idx)
					local okFit = AM.fitHeight(m, h, AM.worldBox)
					local okG = okFit and AM.clampModel(m, AM.petLimits(h, cap), AM.worldBox)
					if okG then -- (refus : pet procédural, plafonné à part plus haut)
						if form == 2 then
							m:ScaleTo(m:GetScale() * Config.petEvolvedScale(idx, sc))
							AM.clampModel(m, AM.petLimits(cap, cap), AM.worldBox)
						end
						for _, ctx in ipairs({ "base", "follower" }) do
							if ctx == "follower" then
								m:ScaleTo(m:GetScale() * Config.PET_CEILING.followerK)
								AM.clampModel(m, { maxHeight = Config.petCeiling("follower", def.tier), maxSpan = Config.petSpanCeiling("follower", def.tier), minFactor = 0 }, AM.worldBox)
							end
							local e = m:GetExtentsSize()
							local span = math.max(e.X, e.Z)
							T.simN = T.simN + 1
							local mt = T.mx[ctx][def.tier] or { h = 0, l = 0 }
							mt.h, mt.l = math.max(mt.h, e.Y), math.max(mt.l, span)
							T.mx[ctx][def.tier] = mt
							if e.Y > Config.petCeiling(ctx, def.tier) + 1e-6 or span > Config.petSpanCeiling(ctx, def.tier) + 1e-6 then
								T.simOk, T.simWhy = false, string.format("%s %s f%d r=%.1f %s : h=%.2f l=%.2f", def.name, Config.SIZES[sz].name, form, r, ctx, e.Y, span)
							end
						end
					end
				end
			end
		end
	end
	check(string.format("%d cas simulés : AUCUN pet au-dessus du plafond de hauteur ni de la largeur 1,3 x plafond de son contexte%s", T.simN, T.simOk and "" or (" : " .. T.simWhy)), T.simOk and T.simN > 1000)
	T.tbl = {}
	for t = 1, Config.TIER_COUNT do
		local b, f = T.mx.base[t], T.mx.follower[t]
		if b and f then
			T.tbl[#T.tbl + 1] = string.format("%s posé %.2f/%.2f suiveur %.2f/%.2f", Config.TIERS[t].name, b.h, b.l, f.h, f.l)
		end
	end
	check("Max mesurés (hauteur / largeur, studs) par rareté : " .. table.concat(T.tbl, " ; "), #T.tbl >= 5)
	T.mono = true
	for t = 2, Config.TIER_COUNT do
		if Config.petCeiling("base", t) < Config.petCeiling("base", t - 1) or Config.petCeiling("follower", t) < Config.petCeiling("follower", t - 1) then
			T.mono = false
		end
	end
	check("Ordre relatif conservé : plafonds croissants avec la rareté (posé et suiveur), suiveur toujours sous le posé ; largeur = 1,3 x hauteur plafond",
		T.mono and Config.petCeiling("follower", 1) < Config.petCeiling("base", 1) and Config.petCeiling("follower", 10) < Config.petCeiling("base", 10)
			and near(Config.petSpanCeiling("follower", 1), 1.4625) and near(Config.petSpanCeiling("base", 10), 2.48625) and Config.PET_CEILING.spanK == 1.3 and AM.GUARD.petSpanCapK == 1.3)
	T.frog = fake(4, 1, 3.5) -- « grenouille géante » : 4 x plus large que haute
	AM.fitHeight(T.frog, 1.7, AM.worldBox)
	AM.clampModel(T.frog, AM.petLimits(1.7, Config.petHeightCap(1)), AM.worldBox)
	T.fe = T.frog:GetExtentsSize()
	check(string.format("Grenouille plate Commune (4 x 1 x 3,5) : avant 5,1 de large ; maintenant %.2f x %.2f (<= 1,3 x 2,5 = 3,25)", math.max(T.fe.X, T.fe.Z), T.fe.Y), math.max(T.fe.X, T.fe.Z) <= 3.25 + 1e-6)
	T.hl = fs.readFile("roblox/src/ReplicatedStorage/HouseLayout.lua")
	check("Pets de la maison / Parc / galerie du Château : construits par Builder.pet (plafonds « base ») ; HouseLayout ne remet aucun pet à l'échelle",
		string.find(T.hl, "ScaleTo", 1, true) == nil and string.find(fs.readFile("roblox/src/ServerScriptService/Main.server.lua"), "local model, lift, labelY = Builder.pet(sl.p, sl.s, sl.m, sl.f)", 1, true) ~= nil)

	suite("Lot taille 2 : œuf porté au-dessus de la tête (Builder.carryEgg, Config.carryOffset)")
	T.E = Config.CARRY.egg
	check("Œuf porté : coque 1,1 stud, modèle entier <= 1,4 x 1,3, écart 0,3 au-dessus de la tête", T.E.height == 1.1 and T.E.maxH <= 1.4 and T.E.maxW <= 1.3 and T.E.gap == 0.3)
	check("Config.carryOffset : bas du 1er œuf = haut de la tête + 0,3 (tête de 1,2) ; empilement de 1,2 ; sans tête : 2,2 au-dessus du centre du HumanoidRootPart",
		near(Config.carryOffset(1, 1.2) - T.E.height / 2, 0.6 + 0.3) and near(Config.carryOffset(2, 1.2) - Config.carryOffset(1, 1.2), 1.2) and near(Config.carryOffset(1, nil), 2.2 + 0.3 + 0.55)
			and near(Config.carryOffset(0 / 0, 0 / 0), 2.2 + 0.3 + 0.55))
	T.ce = string.find(T.b, "function Builder.carryEgg", 1, true)
	T.ceBody = T.ce and string.sub(T.b, T.ce, (string.find(T.b, "\nend\n", T.ce, true) or #T.b)) or ""
	check("Builder.carryEgg : aucune PointLight, aucun détail / halo / orbite / particule ; attribut Carried ; modèle de la rareté borné sur la boîte alignée",
		T.ce ~= nil and string.find(T.ceBody, "PointLight", 1, true) == nil and string.find(T.ceBody, "addHalo", 1, true) == nil and string.find(T.ceBody, "addOrbit", 1, true) == nil
			and string.find(T.ceBody, "addParticles", 1, true) == nil and string.find(T.ceBody, "eggDetails", 1, true) == nil and string.find(T.ceBody, 'p:SetAttribute("Carried", true)', 1, true) ~= nil
			and string.find(T.ceBody, "dressEgg(p, tier, { height = E.height, maxSize = { w = E.maxW, h = E.maxH } })", 1, true) ~= nil and string.find(T.b, "AssetsMod.alignPivot(clone)\n\t\t\tlocal bx, by, bz = AssetsMod.worldBox(clone)", 1, true) ~= nil)
	T.main = fs.readFile("roblox/src/ServerScriptService/Main.server.lua")
	check("Main (rebuildCarry) : Builder.carryEgg soudé à la TÊTE avec Config.carryOffset (plus Builder.egg ni 3,4 au-dessus du HumanoidRootPart)",
		string.find(T.main, "local egg = Builder.carryEgg(e.t)", 1, true) ~= nil and string.find(T.main, "Config.carryOffset(i, anchor == head and head.Size.Y or nil)", 1, true) ~= nil
			and string.find(T.main, "Builder.egg(e.t, false)", 1, true) == nil and string.find(T.main, "3.4 + (i - 1) * 1.8", 1, true) == nil)
	check("Colonne Légendaire+ cachée au porteur (PlayerToHideFrom) ; badge 🐣 : 0,9 stud, texte <= 14 px, masqué pendant le port et pour le joueur lui-même",
		string.find(T.main, "gui.PlayerToHideFrom = s.player -- lot taille 2 : repère pour les AUTRES", 1, true) ~= nil and string.find(T.main, "gui.Size = UDim2.fromScale(0.9, 0.9)", 1, true) ~= nil
			and string.find(T.main, "lim.MaxTextSize = 14", 1, true) ~= nil and string.find(T.main, "s.badge.Enabled = #s.carry == 0", 1, true) ~= nil and string.find(T.main, "gui.Size = UDim2.fromOffset(44, 44)", 1, true) == nil)
	T.EA = load("roblox/src/ReplicatedStorage/EggAura.lua", "EggAura")
	T.haloOk = T.EA.carriedHalo(Config, 1, 1.1) == nil and T.EA.carriedHalo(Config, 2, 1.1) == nil
	for t = 3, Config.TIER_COUNT do
		local st = T.EA.carriedHalo(Config, t, 1.4)
		if not st or st.diameter > 2.4 + 1e-9 or st.diameter / 2 > T.E.gap + T.E.height / 2 + 1e-9 or st.transparency < 0.8 or st.color ~= Config.TIERS[t].color then
			T.haloOk = false
		end
		for k = 0, 20 do
			if st and T.EA.carriedAlpha(Config, st, k * 0.37, 1.3) < 0.8 then
				T.haloOk = false
			end
		end
	end
	check("Halo d'œuf porté : aucun pour Commun / Peu commun ; sinon couleur de rareté, diamètre <= 2,4 et rayon <= écart + demi-œuf (n'enferme pas la tête), transparence >= 0,8 à tout instant", T.haloOk)
	T.cl = fs.readFile("roblox/src/StarterPlayerScripts/EggAura.client.lua")
	check("EggAura (client) : œuf porté -> EggAura.carriedHalo, jamais de bulle de protection",
		string.find(T.cl, "protect = (not carried) and protectOf(egg) or nil", 1, true) ~= nil and string.find(T.cl, "EggAura.carriedHalo(Config, it.tier", 1, true) ~= nil and string.find(T.cl, "EggAura.carriedAlpha(Config, st, t, phases[key])", 1, true) ~= nil)

	suite("Lot taille 2 : diagnostic Studio (DebugTaille.server.lua)")
	T.dbg = fs.readFile("roblox/src/ServerScriptService/DebugTaille.server.lua")
	T.iS = string.find(T.dbg, "if not RunService:IsStudio() then\n\treturn\nend", 1, true)
	check("DebugTaille : arrêt immédiat hors Studio (avant tout require), 6 lignes au plus puis déconnexion, pas de boucle",
		T.iS ~= nil and T.iS < (string.find(T.dbg, "require(", 1, true) or 0) and Config.SIZE_DIAG.maxLines == 6 and string.find(T.dbg, "conn:Disconnect()", 1, true) ~= nil
			and string.find(T.dbg, "while ", 1, true) == nil and string.find(T.dbg, 'workspace:WaitForChild("Followers"', 1, true) ~= nil)
	check("Ligne de diagnostic : « [Taille] <espèce> h=<hauteur> l=<largeur> ctx=<contexte> »", Config.sizeDiagLine("Grenouille", 2.5, 3, "follower") == "[Taille] Grenouille h=2.50 l=3.00 ctx=follower"
		and Config.sizeDiagLine(nil, 0 / 0, nil, nil) == "[Taille] ? h=? l=? ctx=?")
	check("Builder : attributs WorldHeight, WorldSpan, SizeCtx (base / follower) et PetName posés ; script inclus dans la place",
		string.find(T.b, 'model:SetAttribute("WorldSpan"', 1, true) ~= nil and string.find(T.b, 'model:SetAttribute("SizeCtx", "follower")', 1, true) ~= nil
			and string.find(T.b, 'model:SetAttribute("PetName", def.name)', 1, true) ~= nil and string.find(fs.readFile("roblox/tools/build_place.py"), '"DebugTaille", read("ServerScriptService/DebugTaille.server.lua")', 1, true) ~= nil)
end
