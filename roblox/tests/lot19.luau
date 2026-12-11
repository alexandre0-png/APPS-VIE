--!nocheck
-- Tests du LOT 19 « livraisons Blender branchées » : ids (Config.LOT19), icônes PNG (tailles, mutations, états), animations de combat par famille (PetAnim +
-- PetAnimCurves + PetAnimMap), figure du mob de la Tour et icônes d'état dans BattleScene (runtime factice, repli compris), décor 8B (repli prevId), serveur
-- (Builder.exportGroup, corbeau, moulin, portillon) dans le VRAI Main.server.lua avec le runtime factice (aucun modèle chargé = replis).
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime } (tests/run.luau, tests/run_lot19.py).
-- Style : pas de `+=`, pas de `continue`, pas de math.atan2. État dans une table T (limite de 200 variables locales).
-- Limite : analyse et runtime factice seulement ; rien n'est testé dans Roblox Studio (signes de rotation, axes du moulin, charnière, placement du mob).
return function(env)
	local check, suite, luau, fs, newRuntime = env.check, env.suite, env.luau, env.fs, env.newRuntime
	local T = {}
	local function load(path, name, environment)
		return luau.load(fs.readFile(path), { debugName = name, environment = environment })()
	end
	local C3 = { Color3 = { fromRGB = function(r, g, b)
		return { R = r / 255, G = g / 255, B = b / 255 }
	end } }
	local Config = load("roblox/src/ReplicatedStorage/Config.lua", "Config", C3)
	local okB, Best = pcall(function()
		return load("roblox/src/ReplicatedStorage/Bestiary.lua", "Bestiary", C3)
	end)
	if okB and type(Best) == "table" and Config.BESTIARY == nil then
		Config.BESTIARY = Best -- comme en jeu (MODEL_V2 : espèce -> nom du modèle Blender) ; Config.PETS garde sa liste de combat
	end
	local L = load("roblox/src/ReplicatedStorage/BattleLayout.lua", "BattleLayout")
	local IK = load("roblox/src/ReplicatedStorage/IconKeys.lua", "IconKeys")
	local Curves = load("roblox/src/ReplicatedStorage/PetAnimCurves.lua", "PetAnimCurves")
	local Map = load("roblox/src/ReplicatedStorage/PetAnimMap.lua", "PetAnimMap")

	---------------------------------------------------------------- A. Config.LOT19
	suite("Lot 19 A : ids des livraisons Blender (Config.LOT19) et branchement dans Config.Assets")
	local L19 = Config.LOT19
	check("Config.LOT19 présent et activé", type(L19) == "table" and L19.enabled == true)
	T.idOk, T.nIds = true, 0
	local function scanIds(t)
		for _, v in pairs(t or {}) do
			if type(v) == "number" then
				T.nIds = T.nIds + 1
				if v < 1e9 or v ~= math.floor(v) then
					T.idOk = false
				end
			elseif type(v) == "table" then
				scanIds(v)
			end
		end
	end
	scanIds(L19 and L19.ids)
	scanIds(L19 and L19.mobs)
	scanIds(L19 and L19.fx)
	check("Ids entiers plausibles (> 1e9) : " .. T.nIds .. " ids (gardes, corbeau, décor 8B, 8 mobs, 9 FX)", T.idOk and T.nIds >= 40)
	T.mobN = 0
	for _ in pairs(L19.mobs or {}) do
		T.mobN = T.mobN + 1
	end
	check("8 mobs de combat, chacun avec un nom français", T.mobN == 8 and (function()
		for k in pairs(L19.mobs) do
			if type(L19.mobNames[k]) ~= "string" then
				return false
			end
		end
		return true
	end)())
	T.bandOk = true
	for _, k in ipairs(L19.towerBands or {}) do
		if L19.mobs[k] == nil then
			T.bandOk = false
		end
	end
	check("Tranches de la Tour : chaque mob cité existe (" .. #(L19.towerBands or {}) .. " tranches) ; boss gargouille présent", T.bandOk and #L19.towerBands >= 5 and L19.mobs.gargouille_boss ~= nil)
	local A = Config.Assets
	check("Gardes chien / loup / ours branchés en modèles v2 (repli : ancien modèle puis procédural)", A.modelsV2 and A.modelsV2.guards and A.modelsV2.guards.dog and A.modelsV2.guards.wolf and A.modelsV2.guards.bear)
	check("Corbeau (npc.raven), mobs et FX déclarés avec plafond de pièces", A.models.npc and A.models.npc.raven and A.models.mobs and A.models.fx and A.modelsMaxParts["npc.raven"] ~= nil)
	T.icOk = true
	for _, k in ipairs({ "ui_taille_minuscule", "ui_taille_geant", "ui_mutation_dore", "ui_mutation_neon", "ui_statut_etourdi", "ui_statut_garde", "ui_statut_concentration", "ui_statut_ko" }) do
		if type(Config.ICONS[k]) ~= "number" then
			T.icOk = false
		end
	end
	check("Icônes PNG ui_taille_*, ui_mutation_*, ui_statut_* présentes dans Config.ICONS", T.icOk)

	---------------------------------------------------------------- B. IconKeys
	suite("Lot 19 B : icônes de taille, mutation et état (IconKeys)")
	local b1 = IK.badges(Config, 2, 1)
	check("Taille Normale sans mutation : aucun badge", #b1 == 0)
	local b2 = IK.badges(Config, 1, 3)
	check("Taille 1 + Néon : badge taille puis mutation (" .. table.concat(b2, ",") .. ")", #b2 == 2 and string.find(b2[1], "ui_taille_", 1, true) == 1 and b2[2] == "ui_mutation_neon")
	check("Valeurs absurdes (nil, 99, chaîne) : aucun badge, aucune erreur", #IK.badges(Config, nil, nil) == 0 and #IK.badges(Config, 99, 99) == 0 and #IK.badges(nil, "x", "y") == 0)
	check("États : stun / guard / focus -> icônes PNG d'état", IK.status("stun") == "ui_statut_etourdi" and IK.status("guard") == "ui_statut_garde" and IK.status("focus") == "ui_statut_concentration")

	---------------------------------------------------------------- C. BattleLayout
	suite("Lot 19 C : élan par famille, mob de la Tour, place de la figure, pastilles avec icône (BattleLayout)")
	T.famOk = true
	for _, f in ipairs({ "quad", "bird", "serpent", "squid", "bug", "shell", "swim", "frog", "biped", "arachn" }) do
		local m = L.familyMotion(f)
		if not (m.reach > 0 and m.reach <= 4 and m.hop >= 0 and m.recoil > 0 and m.shake > 0) then
			T.famOk = false
		end
	end
	check("10 familles : élan borné (avancée <= 4 studs), recul > 0", T.famOk)
	check("Famille inconnue / nil -> valeurs d'origine (3,2 / 0,6 / 0,4)", L.familyMotion(nil).reach == 3.2 and L.familyMotion("zzz").recoil == 0.4)
	check("Tour étage 1 -> " .. tostring(L.mobFor(Config, { floor = 1 })) .. " ; étage 5 et 10 -> gargouille_boss", L.mobFor(Config, { floor = 1 }) == L19.towerBands[1] and L.mobFor(Config, { floor = 5 }) == "gargouille_boss" and L.mobFor(Config, { floor = 10 }) == "gargouille_boss")
	check("Tour étage 999 : dernière tranche (bornée)", L.mobFor(Config, { floor = 999 }) == L19.towerBands[#L19.towerBands] or L.mobFor(Config, { floor = 999 }) == "gargouille_boss")
	check("Duel, classé, PNJ, direct, étage 0 ou absurde : aucun mob", L.mobFor(Config, { duel = true, floor = 3 }) == nil and L.mobFor(Config, { pvp = true, floor = 3 }) == nil and L.mobFor(Config, { npc = true, floor = 3 }) == nil
		and L.mobFor(Config, { live = true, floor = 3 }) == nil and L.mobFor(Config, { floor = 0 }) == nil and L.mobFor(Config, { floor = 0 / 0 }) == nil and L.mobFor(Config, nil) == nil)
	T.saved = L19.enabled
	L19.enabled = false
	check("Lot 19 coupé (Config.LOT19.enabled = false) : aucun mob", L.mobFor(Config, { floor = 2 }) == nil)
	L19.enabled = T.saved
	local spot = L.mobSpot({ me = { x = -6, z = 4 }, foe = { x = 6, z = -4 }, pedestal = 3.2 })
	check("Figure derrière le socle adverse (plus loin de la caméra), regard vers le joueur", spot ~= nil and spot.z < -4 and spot.x < 6 and spot.lookX == -6 and L.mobSpot(nil) == nil)
	local pills = L.statusPills({ hp = 10, stun = 2, guard = 1 })
	local chips = L.pillChips(pills, 5, nil)
	check("Pastilles : clé d'icône PNG et chiffre transmis à BattleScene (repli emoji conservé dans le texte)", #chips >= 1 and chips[1].iconKey ~= nil and chips[1].text ~= nil)

	---------------------------------------------------------------- D. PetAnim combat (pur)
	suite("Lot 19 D : animations de combat (PetAnim + courbes Blender, 91 espèces)")
	local PA = load("roblox/src/ReplicatedStorage/PetAnim.lua", "PetAnim")
	PA.Curves, PA.Map = Curves, Map
	T.n, T.fb = 0, 0
	for _, key in pairs(Config.BESTIARY and Config.BESTIARY.MODEL_V2 or {}) do
		T.n = T.n + 1
		local e = Map.lookup(string.gsub(key, "_[vV]2$", ""))
		if e == nil then
			T.fb = T.fb + 1
		end
	end
	check("Chaque modèle v2 du bestiaire a sa famille d'animation (" .. T.n .. " espèces, " .. T.fb .. " en repli quad)", T.n >= 80 and T.fb <= 3)
	check("familyOf : « PetChat_v2 » -> famille connue ; nom inconnu -> repli quad ; sans table -> quad", PA.familyOf("PetChat_v2", Map).family ~= nil and PA.familyOf("inconnu_zz", Map).family == "quad" and PA.familyOf("x", false).family == "quad")
	T.finite = true
	for _, fam in ipairs({ "quad", "bird", "serpent", "squid", "bug", "shell", "swim", "frog", "biped", "arachn" }) do
		for _, st in ipairs({ "Attack1", "Attack2", "Hurt", "Faint" }) do
			local d = Curves.duration(fam, st, nil)
			if not (type(d) == "number" and d > 0.2 and d <= 2) then
				T.finite = false
			end
			for i = 0, 10 do
				local px, py, pz, rx, ry, rz = PA.combatRoot(Curves, fam, st, nil, d * i / 10, 3)
				for _, v in ipairs({ px, py, pz, rx, ry, rz }) do
					if v ~= v or math.abs(v) > 20 then
						T.finite = false
					end
				end
				local qx, qy, qz, sx, sy, sz = PA.combatPose(Curves, fam, st, nil, "head", d * i / 10, { x = 0, z = -1 }, 3)
				for _, v in ipairs({ qx, qy, qz, sx, sy, sz }) do
					if v ~= v or math.abs(v) > 20 then
						T.finite = false
					end
				end
			end
		end
	end
	check("10 familles x 4 états : durée 0,2..2 s, poses et mouvement global finis et bornés", T.finite)
	check("Sans courbes (modules absents) : poses nulles, aucune erreur", select(1, PA.combatRoot(nil, "quad", "Attack1", nil, 0.3, 1)) == 0 and select(4, PA.combatPose(nil, "quad", "Hurt", nil, "head", 0.1, nil, 1)) == 0)

	suite("Lot 19 D : effets d'éclosion livrés (Hatch3DPlan.fxKeys / fxAt)")
	local HP = load("roblox/src/ReplicatedStorage/Hatch3DPlan.lua", "Hatch3DPlan")
	check("Rareté 1 -> eclat_1, 10 -> eclat_6, secret -> eclat_6 ; poussière toujours", HP.fxKeys(1).burst == "eclat_1" and HP.fxKeys(10).burst == "eclat_6" and HP.fxKeys(2, true).burst == "eclat_6" and HP.fxKeys(5).dust == "poussiere_eclosion")
	T.fxOk = true
	for r = 1, 10 do
		local k = HP.fxKeys(r).burst
		if L19.fx[k] == nil or (r > 1 and tonumber(string.sub(k, 7)) < tonumber(string.sub(HP.fxKeys(r - 1).burst, 7))) then
			T.fxOk = false
		end
	end
	check("Chaque rareté vise un éclat livré (Config.LOT19.fx), croissant avec la rareté", T.fxOk and L19.fx.poussiere_eclosion ~= nil)
	check("Aura : Doré -> aura_doree, Néon -> aura_neon, autres mutations -> aucune", HP.fxKeys(3, false, 2).aura == "aura_doree" and HP.fxKeys(3, false, 3).aura == "aura_neon" and HP.fxKeys(3, false, 1).aura == nil and HP.fxKeys(3, false, 4).aura == nil and L19.fx.aura_neon ~= nil and L19.fx.aura_doree ~= nil)
	check("Rareté absurde (nil, NaN, 99) : éclat borné, aucune erreur", HP.fxKeys(nil).burst == "eclat_1" and HP.fxKeys(0 / 0).burst == "eclat_1" and HP.fxKeys(99).burst == "eclat_6")
	local s0, t0, d0 = HP.fxAt(0)
	local s1, t1, d1 = HP.fxAt(HP.FX_FADE)
	check("Effet éphémère : 1 -> 1,6, opaque -> transparent, terminé après " .. HP.FX_FADE .. " s", s0 == 1 and t0 == 0 and d0 == false and s1 == 1.6 and t1 == 1 and d1 == true)
	local h3 = fs.readFile("roblox/src/StarterPlayerScripts/Hatch3D.lua")
	check("Hatch3D : effets détruits avec la scène (clearFx dans clearScene)", string.find(h3, "pcall(clearFx)", 1, true) ~= nil and string.find(h3, "FxModels", 1, true) ~= nil)

	---------------------------------------------------------------- E. BattleScene (runtime factice)
	local RT = newRuntime({ fs = fs, luau = luau, placeId = 0 })
	if RT == nil then
		return
	end
	local env2 = {}
	for k, v in pairs(RT.env) do
		env2[k] = v
	end
	local Battle = load("roblox/src/ReplicatedStorage/Battle.lua", "Battle")
	local BattleScene = load("roblox/src/StarterPlayerScripts/BattleScene.lua", "BattleScene", env2)
	local BattleUi = load("roblox/src/StarterPlayerScripts/BattleUi.lua", "BattleUi", env2)
	local PAR = load("roblox/src/ReplicatedStorage/PetAnim.lua", "PetAnim", env2)
	PAR.Curves, PAR.Map = Curves, Map
	local function findAll(root, name)
		local out = {}
		for _, d in ipairs(root:GetDescendants()) do
			if d.Name == name then
				out[#out + 1] = d
			end
		end
		return out
	end
	local function mobFolder(keys, parts)
		local f = RT.instance("Folder", "MobModels")
		for _, k in ipairs(keys) do
			local m = RT.instance("Model", k)
			rawset(m, "__fakeSize", RT.vec(1, 1, 1))
			for i = 1, parts do
				local p = RT.instance("MeshPart", i == 1 and "Corps__776655" or ("Piece" .. i))
				p.Size = RT.vec(1, 1, 1)
				p.Parent = m
			end
			m.Parent = f
		end
		return f
	end
	local function team(idxs)
		local t = {}
		for i, p in ipairs(idxs) do
			t[i] = Battle.unit(Config, { p = p, s = 2, m = 1 }, 1)
		end
		return t
	end
	local function create(st, payload, mobs, withAnim, reduced)
		local gui = RT.instance("ScreenGui", "gui")
		gui.Enabled = true
		local sc = BattleScene.create({
			gui = gui, Config = Config, Battle = Battle, Layout = L, player = { DisplayName = "Moi", UserId = 1 }, payload = payload, view = Battle.view(st), foeName = "Rival", floor = payload.floor or 0,
			reduced = reduced == true, specialState = function(u) return BattleUi.specialState(Config, Battle, u) end, fire = function() end, onChosen = function() end,
			petModels = RT.instance("Folder", "PetModels"), mobModels = mobs, PetAnim = withAnim and PAR or false,
			iconUrl = function(k) return Config.ICONS[k] and ("rbxassetid://" .. Config.ICONS[k]) or nil end,
		})
		return sc, gui
	end

	suite("Lot 19 E : figure du mob de la Tour dans BattleScene (copie publiée, plafond, repli, destruction)")
	do
		T.errs0 = #RT.errors
		local key1 = L.mobFor(Config, { floor = 1 })
		local folder = mobFolder({ key1, "gargouille_boss" }, 12)
		local st = Battle.new(19001, team({ 4 }), team({ 7 }))
		local sc, gui = create(st, { floor = 1 }, folder, true)
		local mob = findAll(gui, "TowerMob")[1]
		check("Tour étage 1 : figure « " .. tostring(key1) .. " » clonée depuis MobModels, ancrée", sc ~= nil and mob ~= nil and mob:GetAttribute("Mob") == key1)
		check("Le modèle publié reste dans son dossier (cloné, pas déplacé)", folder:FindFirstChild(key1) ~= nil and folder:FindFirstChild(key1).Parent == folder)
		check("Mise à la hauteur Config.LOT19.mobHeight (" .. tostring(L19.mobHeight.default) .. ")", mob ~= nil and math.abs(mob:GetScale() - L19.mobHeight.default) < 1e-6)
		sc.setContext("Rival · étage 1")
		T.ctx = findAll(gui, "Context")[1]
		check("Nom du mob ajouté au contexte de la carte adverse (« " .. tostring(T.ctx and T.ctx.Text) .. " »)", T.ctx ~= nil and string.find(T.ctx.Text, L19.mobNames[key1], 1, true) ~= nil)
		T.cnt = sc.count()
		sc.destroy()
		check("Destruction : figure partie, écran vide, compteur à 0", #gui:GetDescendants() == 0 and sc.count() == 0 and #folder:GetChildren() == 2)
		local sc5, gui5 = create(Battle.new(19002, team({ 4 }), team({ 7 })), { floor = 5 }, folder, true)
		check("Étage 5 : gargouille boss", findAll(gui5, "TowerMob")[1] ~= nil and findAll(gui5, "TowerMob")[1]:GetAttribute("Mob") == "gargouille_boss")
		sc5.destroy()
		local scD, guiD = create(Battle.new(19003, team({ 4 }), team({ 7 })), { duel = true, floor = 0 }, folder, true)
		check("Duel : aucune figure", #findAll(guiD, "TowerMob") == 0)
		scD.destroy()
		local scN, guiN = create(Battle.new(19004, team({ 4 }), team({ 7 })), { floor = 2 }, nil, true)
		check("Dossier MobModels absent (modèle non livré ou non chargé) : aucune figure, la scène se construit", scN ~= nil and #findAll(guiN, "TowerMob") == 0)
		scN.destroy()
		local heavy = mobFolder({ key1 }, L.MODEL_MAX_INSTANCES + 4)
		local scH, guiH = create(Battle.new(19005, team({ 4 }), team({ 7 })), { floor = 1 }, heavy, true)
		check("Mob trop lourd (" .. (L.MODEL_MAX_INSTANCES + 4) .. " pièces) : refusé, aucune copie restée", #findAll(guiH, "TowerMob") == 0 and #findAll(guiH, "Piece2") == 0)
		scH.destroy()
		check("Aucune erreur de script", #RT.errors == T.errs0)
	end

	suite("Lot 19 E : animations de combat branchées (Attack1/Attack2/Hurt/Faint/Happy), budget et aucune fuite sur 12 combats")
	do
		T.errs0 = #RT.errors
		T.leak, T.peak, T.anims, T.noAnim = 0, 0, 0, 0
		local folder = mobFolder(L19.towerBands, 20)
		for c = 1, 12 do
			local floor = 1 + (c * 3) % 14
			local st = Battle.new(5000 + c * 7919, Battle.towerTeam(Config, 1 + c % 10), Battle.towerTeam(Config, 3 + (c * 3) % 14))
			local sc, gui = create(st, { floor = floor }, folder, c % 4 ~= 0, c % 2 == 0)
			if sc == nil then
				T.leak = T.leak + 1
			else
				local turns = 0
				while not st.over and turns < 60 do
					turns = turns + 1
					local ev = Battle.turn(st, Battle.aiAction(st, 1))
					sc.update(Battle.view(st), { delay = sc.cues(ev) })
					RT.step(0.8)
					T.peak = math.max(T.peak, sc.peak())
				end
				RT.step(2)
				sc.destroy()
				if #gui:GetDescendants() ~= 0 or sc.count() ~= 0 then
					T.leak = T.leak + 1
				end
			end
		end
		check("12 combats (animations sur 9, sans module sur 3) : aucune fuite", T.leak == 0)
		check("Plafond d'instances respecté avec figure + modèles : pic " .. T.peak .. " <= " .. L.MAX_INSTANCES, T.peak <= L.MAX_INSTANCES)
		check("Aucune erreur de script pendant les combats animés", #RT.errors == T.errs0)
		-- animateur réellement créé et rendu à la destruction
		local st = Battle.new(424242, team({ 4 }), team({ 7 }))
		local sc, gui = create(st, { floor = 1 }, nil, true)
		local ev = Battle.turn(st, Battle.aiAction(st, 1))
		local okC = pcall(function()
			sc.cues(ev)
		end)
		RT.step(1.2)
		check("Tour joué avec PetAnim injecté : aucune erreur, créatures toujours en place", okC and #findAll(gui, "Puppet1") == 1 and #findAll(gui, "Puppet2") == 1)
		sc.destroy()
		check("Destruction : écran vide (animateurs détruits avec la scène)", #gui:GetDescendants() == 0)
	end

	---------------------------------------------------------------- F. Sources (statique) : branchements et économie
	suite("Lot 19 F : branchements (statique)")
	local bs = fs.readFile("roblox/src/StarterPlayerScripts/BattleScene.lua")
	check("BattleScene : Attack1 / Attack2 (spécial) / Hurt / Faint / Happy joués", string.find(bs, '"Attack2" or "Attack1"', 1, true) ~= nil and string.find(bs, '"Hurt"', 1, true) ~= nil and string.find(bs, '"Faint"', 1, true) ~= nil and string.find(bs, '"Happy"', 1, true) ~= nil)
	check("BattleScene : une seule boucle d'animation (aucun Heartbeat par créature : manual = true)", string.find(bs, "manual = true", 1, true) ~= nil and string.find(bs, "Heartbeat", 1, true) == nil)
	check("BattleScene : animateurs détruits (remplacement et fin de scène)", select(2, string.gsub(bs, "pz.anim:Destroy%(%)", "")) >= 2)
	local main = fs.readFile("roblox/src/ServerScriptService/Main.server.lua")
	check("Serveur : groupes « mobs » et « fx » chargés et publiés (MobModels, FxModels)", string.find(main, 'loadGroup("mobs")', 1, true) ~= nil and string.find(main, '"MobModels"', 1, true) ~= nil and string.find(main, '"FxModels"', 1, true) ~= nil)
	local ddSrc = fs.readFile("roblox/src/ReplicatedStorage/DecorData.lua")
	T.prevOk = 0
	for _, pair in ipairs({ { "97705602902379", "106786001814640" }, { "88938422442726", "105443469311651" }, { "132753655795882", "94092682688830" } }) do
		if string.find(ddSrc, "id = " .. pair[1] .. ", prevId = " .. pair[2], 1, true) then
			T.prevOk = T.prevOk + 1
		end
	end
	check("Décor 8B : dôme, colisée, panneau avec nouvel id et repli prevId (" .. T.prevOk .. "/3)", T.prevOk == 3)
	local dec = fs.readFile("roblox/src/ServerScriptService/Decor.lua")
	check("Decor.load : nouvel id en échec -> ancien id (prevId) retenté", string.find(dec, "prevId", 1, true) ~= nil)

	---------------------------------------------------------------- G. Serveur réel (runtime factice : aucun modèle chargé -> replis)
	suite("Lot 19 G : VRAI Main.server.lua : replis sans modèles (gardes, corbeau, décor), exportGroup, portillon, moulin")
	local SRT = newRuntime({ fs = fs, luau = luau, placeId = 0 })
	if SRT == nil then
		return
	end
	local mainObj = SRT.buildTree("roblox/src", false)
	SRT.task.spawn(function()
		SRT.runScript(mainObj)
	end)
	SRT.step(2)
	check("Serveur démarré sans erreur de script (" .. #SRT.errors .. " erreurs)", #SRT.errors == 0)
	local RS = SRT.services.ReplicatedStorage
	T.pub, T.pubOk = 0, true
	for _, fname in ipairs({ "MobModels", "FxModels" }) do
		local f = RS:FindFirstChild(fname)
		for _, m in ipairs(f and f:GetChildren() or {}) do
			T.pub = T.pub + 1
			local parts = 0
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") then
					parts = parts + 1
					if d.Anchored ~= true then
						T.pubOk = false
					end
				end
			end
			if parts > math.max(L19.mobMaxParts, L19.fxMaxParts) then
				T.pubOk = false
			end
		end
	end
	check("MobModels / FxModels publiés par le serveur : " .. T.pub .. " copies légères, ancrées, sous le plafond de pièces", T.pubOk)
	local Builder = SRT.require(SRT.services.ServerScriptService:FindFirstChild("Builder"))
	local fakeAssets = { cloneModel = function(_, k)
		if k == "gargouille_boss" then
			error("modèle illisible")
		end
		local m = SRT.instance("Model", "M")
		for i = 1, (k == "golem_mousse" and 80 or 6) do
			local p = SRT.instance("MeshPart", "P" .. i)
			p.Anchored = false
			p.Parent = m
		end
		return m
	end, }
	local okE, n, refused = pcall(Builder.exportGroup, fakeAssets, "mobs", "TestModels", 44)
	check("Builder.exportGroup : ne lève jamais d'erreur (modèle illisible ou trop lourd refusé)", okE == true)
	T.tm = RS:FindFirstChild("TestModels")
	check("exportGroup : 6 copies légères publiées, 2 refusées (illisible, 80 pièces > 44) : " .. tostring(n) .. " / " .. tostring(refused), okE and n == 6 and refused == 2 and T.tm ~= nil and #T.tm:GetChildren() == 6)
	T.anch = true
	for _, d in ipairs(T.tm and T.tm:GetDescendants() or {}) do
		if d:IsA("BasePart") and d.Anchored ~= true then
			T.anch = false
		end
	end
	check("exportGroup : copies ancrées (lightPetCopy)", T.anch)
	local gate = SRT.instance("Model", "fence")
	local porte = SRT.instance("Part", "Porte__AA8844__bois")
	porte.Parent = gate
	gate:SetAttribute("ModelV2", true)
	local okG = pcall(Builder.tagGate, gate)
	check("Builder.tagGate : portillon v2 -> tag FenceGate et charnière (HingeCF) ; nom FBX « Porte__HEX__tex » reconnu", okG and SRT.services.CollectionService:HasTag(porte, "FenceGate") or (okG and porte:GetAttribute("HingeCF") ~= nil))
	local old = SRT.instance("Model", "fence")
	local p2 = SRT.instance("Part", "Porte")
	p2.Parent = old
	local okO = pcall(Builder.tagGate, old)
	check("Builder.tagGate : ancien modèle (pas v2) -> rien n'est touché", okO and p2:GetAttribute("HingeCF") == nil)
	T.rt = SRT
end
