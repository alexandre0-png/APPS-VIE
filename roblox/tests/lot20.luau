--!nocheck
-- Tests du LOT 20 : lot FINAL Blender branché (Config.LOT20 : gardiens retouchés, méduse refaite, aura et icône Céleste, Grand Œuf à runes, colisée refait,
-- texture pierre_clair avec repli), animations PetAnimMotion fusionnées dans PetAnim (Defend, Getup, AutoIdle, Run / Fly / Swim, repli sans module),
-- branchements (BattleScene : Defend / Getup ; PetAnimWorld : suiveurs et gigues d'Idle ; Animations : runes), classement des pets (PetRank), messages
-- serveur sans emoji de créature, VRAI Main.server.lua démarré avec le runtime factice (aucun modèle chargé = replis).
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime } (tests/run.luau, tests/run_lot20.py).
-- Style : pas de `+=`, pas de `continue`, pas de math.atan2. État dans une table T (limite de 200 variables locales).
-- Limite : analyse et runtime factice seulement (CFrame du runtime = translations seules) ; rien n'est testé dans Roblox Studio.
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
		Config.BESTIARY = Best
	end
	local IK = load("roblox/src/ReplicatedStorage/IconKeys.lua", "IconKeys")
	local Curves = load("roblox/src/ReplicatedStorage/PetAnimCurves.lua", "PetAnimCurves")
	local Map = load("roblox/src/ReplicatedStorage/PetAnimMap.lua", "PetAnimMap")
	local Motion = load("roblox/src/ReplicatedStorage/PetAnimMotion.lua", "PetAnimMotion")

	---------------------------------------------------------------- A. Config.LOT20 contre uploaded_ids_final_blender.json
	suite("Lot 20 A : ids du lot final Blender (Config.LOT20) et chaînes de repli")
	local L20, A = Config.LOT20, Config.Assets
	local json = fs.readFile("roblox/blender/uploaded_ids_final_blender.json")
	local function jsonId(section, key)
		local sec = string.match(json, '"' .. section .. '"%s*:%s*(%b{})')
		local blk = sec and string.match(sec, '"' .. key .. '"%s*:%s*(%b{})')
		return blk and tonumber(string.match(blk, '"id"%s*:%s*"(%d+)"')) or nil
	end
	check("Config.LOT20 présent et activé", type(L20) == "table" and L20.enabled == true)
	check("Gardiens retouchés : ids du JSON (guards_dog_gus / wolf_mara / bear_zed)", L20.guards.dog == jsonId("fbx", "guards_dog_gus") and L20.guards.wolf == jsonId("fbx", "guards_wolf_mara") and L20.guards.bear == jsonId("fbx", "guards_bear_zed"))
	check("Gardiens : les ids du lot 19 sont REMPLACÉS dans modelsV2 (nouveau d'abord), l'ancien modèle d'origine reste le repli", A.modelsV2.guards.dog == L20.guards.dog and A.modelsV2.guards.wolf == L20.guards.wolf and A.modelsV2.guards.bear == L20.guards.bear
		and A.modelsV2.guards.dog ~= 133426349940029 and A.models.guards.dog ~= nil and A.models.guards.dog ~= L20.guards.dog)
	check("Méduse refaite : v2 = id du JSON, ancien id du lot 19 en repli (models.mobs), plafond de la clé (alias mobs)", A.modelsV2.mobs.meduse_brumeuse == jsonId("fbx", "mob_meduse_brumeuse") and A.models.mobs.meduse_brumeuse == 97677072804310 and A.modelsV2Alias.mobs == true and A.modelsMaxParts["mobs.meduse_brumeuse"] == 44)
	check("Aura Céleste : fx.aura_celeste = id du JSON, plafond fx", A.models.fx.aura_celeste == jsonId("fbx", "fx_aura_celeste") and A.modelsMaxParts["fx.aura_celeste"] == Config.LOT19.fxMaxParts)
	local DD = load("roblox/src/ReplicatedStorage/DecorData.lua", "DecorData")
	check("Grand Œuf : id du JSON, ancien en prevId, runes Runes_G", DD.families.grand_oeuf.id == jsonId("fbx", "grand_oeuf") and DD.families.grand_oeuf.prevId == 140225439366673 and DD.families.grand_oeuf.pulse == "Runes_G" and L20.decor.grand_oeuf == DD.families.grand_oeuf.id)
	check("Colisée refait : id du JSON, colisée du lot 19 en prevId", DD.families.arena_colosseum.id == jsonId("fbx", "arena_colosseum") and DD.families.arena_colosseum.prevId == 88938422442726 and L20.decor.arena_colosseum == DD.families.arena_colosseum.id)
	check("Tapis NON branchés (décision : tapis supprimés) : decorOff.conveyor_belt, ids conveyor_* du lot 20 absents de DecorData", Config.Assets.decorOff.conveyor_belt == true and DD.families.conveyor_belt.id ~= jsonId("fbx", "conveyor_belt_wide") and DD.families.conveyor_end.id ~= jsonId("fbx", "conveyor_end"))
	check("Texture pierre_clair = décal du JSON, repli « pierre » déclaré", Config.TEXTURES.pierre_clair == jsonId("decal", "pierre_clair") and Config.TEXTURE_FALLBACK.pierre_clair == "pierre" and Config.TEXTURES.pierre ~= nil)
	T.icOk = true
	for _, k in ipairs({ "guards_dog_gus", "guards_wolf_mara", "guards_bear_zed", "mob_meduse_brumeuse", "fx_aura_celeste", "ui_mutation_celeste" }) do
		local wantFb = string.sub(k, 1, 3) == "ui_" -- règle « PNG seule » : repli emoji pour ui_* seulement
		if Config.ICONS[k] ~= jsonId("decal", k) or (Config.iconFallback(k) ~= "") ~= wantFb then
			T.icOk = false
		end
	end
	check("6 icônes PNG du lot 20 (décals du JSON) dans Config.ICONS ; repli emoji pour ui_mutation_celeste seulement (gardiens, méduse, aura : PNG seule)", T.icOk)
	check("Mutation Céleste : existe déjà (Config.MUTS[6], x20, 0,1 %) : rien n'est ajouté à l'économie", #Config.MUTS == 6 and Config.MUTS[6].name == "Céleste" and Config.MUTS[6].mult == 20 and Config.MUTS[6].weight == 0.1)
	check("IconKeys : Céleste -> ui_mutation_celeste (badge PNG), Doré inchangé", IK.mutation(Config, 6) == "ui_mutation_celeste" and IK.mutation(Config, 2) == "ui_mutation_dore" and IK.mutation(Config, 1) == nil)
	local HP = load("roblox/src/ReplicatedStorage/Hatch3DPlan.lua", "Hatch3DPlan")
	check("Éclosion 3D : Céleste -> aura_celeste ; Doré / Néon inchangés ; Arc-en-ciel -> aucune", HP.fxKeys(9, false, 6).aura == "aura_celeste" and HP.fxKeys(3, false, 2).aura == "aura_doree" and HP.fxKeys(3, false, 3).aura == "aura_neon" and HP.fxKeys(3, false, 4).aura == nil)

	---------------------------------------------------------------- B. Textures : repli pierre_clair -> pierre
	suite("Lot 20 B : texture pierre_clair (repli sur pierre si elle ne se résout pas)")
	local Textures = load("roblox/src/ServerScriptService/Textures.lua", "Textures")
	local function fakePart(name)
		local p = { Name = name, attrs = {}, TextureID = "" }
		function p:IsA(c)
			return c == "BasePart" or c == "MeshPart"
		end
		function p:GetAttribute(k)
			return self.attrs[k]
		end
		function p:SetAttribute(k, v)
			self.attrs[k] = v
		end
		return p
	end
	local function texWith(failKey)
		local cfg = { TEXTURES = { pierre = 1001, pierre_clair = 1002 }, TEXTURE_FALLBACK = { pierre_clair = "pierre" }, TEXTURE_OPT = { Enabled = true, timeout = 1, maxDistinct = 64 } }
		local tx = Textures.new(cfg, { loadAsset = function(id)
			if failKey and cfg.TEXTURES[failKey] == id then
				error("refusé")
			end
			local d = { Texture = "rbxassetid://img" .. id }
			function d:IsA(c)
				return c == "Decal"
			end
			return { GetDescendants = function()
				return { d }
			end, Destroy = function() end }
		end })
		tx.resolveAll()
		return tx
	end
	local t1 = texWith(nil)
	local p1 = fakePart("Murs__D2C1A0__pierre_clair")
	check("pierre_clair résolue : sa propre image", t1.applyPart(p1) == "tex" and p1.TextureID == "rbxassetid://img1002")
	local t2 = texWith("pierre_clair")
	local p2 = fakePart("Oeuf__B0A890__pierre_clair")
	check("pierre_clair en échec : image de « pierre » (repli), pièce marquée pierre", t2.applyPart(p2) == "tex" and p2.TextureID == "rbxassetid://img1001" and p2.attrs[Textures.ATTR] == "pierre")
	local t3 = texWith("pierre")
	local p3 = fakePart("Sable__E8D8A8__pierre")
	check("pierre en échec : couleur seule (aucune erreur)", t3.applyPart(p3) == "color" and p3.TextureID == "")

	---------------------------------------------------------------- C. Runes du Grand Œuf (Easing.runePulse, balisage serveur, boucle client)
	suite("Lot 20 C : runes pulsables du Grand Œuf")
	local Easing = load("roblox/src/ReplicatedStorage/Easing.lua", "Easing")
	T.runeOk, T.lit = true, 0
	for step = 0, 95 do
		local t = step * 0.05
		local lit = 0
		for i = 1, 6 do
			local tr = Easing.runePulse(i, 6, t, 4.8, 0, 0.55)
			if tr < 0 or tr > 0.55 or tr ~= tr then
				T.runeOk = false
			end
			if tr < 0.3 then
				lit = lit + 1
			end
		end
		if lit > 1 then
			T.runeOk = false -- jamais deux runes vraiment allumées en même temps
		end
		T.lit = T.lit + lit
	end
	check("runePulse : transparence dans [0 ; 0,55], une rune allumée à la fois, toutes s'allument sur un tour", T.runeOk and T.lit > 0 and Easing.runePulse(2, 6, 0.8 * 1.5, 4.8, 0, 0.55) < 0.05)
	check("runePulse : entrées absurdes bornées (nil, NaN)", Easing.runePulse(nil, nil, 0 / 0) == Easing.runePulse(1, 6, 0, 4.8, 0, 0.55))
	local decSrc = fs.readFile("roblox/src/ServerScriptService/Decor.lua")
	check("Decor : runes balisées seulement pour le NOUVEAU modèle (st.v2), balise RunePulse + RuneIdx", string.find(decSrc, "st.v2 == true and env.tagPulse", 1, true) ~= nil and string.find(decSrc, '"RunePulse"', 1, true) ~= nil and string.find(decSrc, '"RuneIdx"', 1, true) ~= nil)
	local anim = fs.readFile("roblox/src/StarterPlayerScripts/Animations.client.lua")
	check("Client : boucle des runes à 15 Hz, bornée par la distance, sous Easing.guard (run « runes »)", string.find(anim, 'GetTagged("RunePulse")', 1, true) ~= nil and string.find(anim, 'run("runes"', 1, true) ~= nil and Config.Animations.runes == true)

	---------------------------------------------------------------- D. PetAnimMotion (copie Lua 5.x des courbes Blender)
	suite("Lot 20 D : PetAnimMotion (copie de ccfb68d adaptée Lua 5.x)")
	Motion.bind(Curves)
	T.mOk, T.mN = true, 0
	for _, fam in ipairs(Motion.FAMILIES) do
		for _, st in ipairs(Motion.STATES) do
			local D = Motion.duration(fam, st) or 2.5
			local stop = Motion.isLoop(st) and 1.5 or nil
			local endT = stop and (stop + Motion.FADE_OUT) or D
			for _, role in ipairs({ "body", "head", "leg", "wing", "tail", "ear", "tentacle" }) do
				T.mN = T.mN + 1
				local z = { Motion.part(fam, st, nil, role, endT + 0.01, 0.3, -0.2, 0.7, 2, stop) }
				for _, v in ipairs(z) do
					if math.abs(v) > 1e-9 then
						T.mOk = false
					end
				end
				for i = 1, 20 do
					for _, v in ipairs({ Motion.part(fam, st, nil, role, endT * i / 21, 0.3, -0.2, 0.7, 2, stop) }) do
						if v ~= v or math.abs(v) > 4 then
							T.mOk = false
						end
					end
				end
			end
		end
	end
	check("10 familles x 10 états x 7 rôles (" .. T.mN .. ") : poses bornées, nulles après la durée (ou le fondu de sortie)", T.mOk and T.mN == 700)
	check("Profil : dragon -> Fly, anguille -> Swim, oiseau -> Fly, chat -> Run", Motion.profile("serpent", "pet_dragon_de_lave").move == "Fly" and Motion.profile("serpent", "pet_anguille_electrique").move == "Swim" and Motion.profile("bird").move == "Fly" and Motion.profile("quad", "pet_chat").move == "Run")
	check("Getup part de la pose finale de Faint (continuité)", math.abs(select(6, Motion.root("quad", "Getup", nil, 0)) - select(6, Curves.root("quad", "Faint", nil, 99))) < 1e-9)
	local msrc = fs.readFile("roblox/src/ReplicatedStorage/PetAnimMotion.lua")
	check("Source Lua 5.x : ni +=, ni *=, ni continue, ni annotation, ni math.atan2", not string.find(msrc, "%+=") and not string.find(msrc, "%*=") and not string.find(msrc, "continue") and not string.find(msrc, ": number") and not string.find(msrc, "atan2"))

	---------------------------------------------------------------- E. PetAnim fusionné (pur + pilote dans le runtime factice)
	suite("Lot 20 E : PetAnim fusionné (Defend, Getup, PlayMove / Stop, AutoIdle, Want ; repli sans PetAnimMotion)")
	local PA = load("roblox/src/ReplicatedStorage/PetAnim.lua", "PetAnim")
	check("decide : Idle voulu pendant une gigue / un relevé -> keep ; pendant une boucle -> stop ; boucle relancée pendant son fondu -> play", PA.decide("IdleTic", false, "Idle") == "keep" and PA.decide("Getup", false, "Idle") == "keep" and PA.decide("Fly", false, "Idle") == "stop" and PA.decide("Fly", true, "Idle") == "keep" and PA.decide("Fly", true, "Fly") == "play" and PA.decide("Run", false, "Run") == "keep" and PA.decide("Happy", false, "Idle") == "play")
	check("worldWant : suiveur rapide -> déplacement de sa famille (Walk si coupé), lent -> Idle ; pet de la base -> worldState", PA.worldWant({ follower = true, speed = 6, move = "Fly" }) == "Fly" and PA.worldWant({ follower = true, speed = 6, move = "Fly", moveOn = false }) == "Walk" and PA.worldWant({ follower = true, speed = 0.2, move = "Fly", night = true }) == "Idle" and PA.worldWant({ speed = 0, night = true }) == "Sleep")
	local RT = newRuntime({ fs = fs, luau = luau, placeId = 0 })
	if RT == nil then
		return
	end
	local env2 = {}
	for k, v in pairs(RT.env) do
		env2[k] = v
	end
	local function petModel(names)
		local m = RT.instance("Model", "Pet")
		local root = nil
		for i, n in ipairs(names) do
			local p = RT.instance("Part", n)
			p.Size = RT.vec(1, 1, 1)
			p.CFrame = env2.CFrame.new(i * 0.2, 1, -i * 0.1)
			p.Parent = m
			root = root or p
		end
		m.PrimaryPart = root
		return m
	end
	local PAR = load("roblox/src/ReplicatedStorage/PetAnim.lua", "PetAnim", env2)
	PAR.Curves, PAR.Map, PAR.Motion = Curves, Map, Motion
	local function newAnim(species, opts)
		local o = { mode = "cframe", manual = true, species = species }
		for k, v in pairs(opts or {}) do
			o[k] = v
		end
		return PAR.new(petModel({ "Corps__AA8844", "Tete__AA8844", "Patte_AvG__AA8844", "Patte_AvD__AA8844", "Aile_G__FFFFFF", "Queue__AA8844" }), o)
	end
	local function run(a, seconds)
		local n = math.floor(seconds / 0.05)
		for _ = 1, n do
			a:Step(0.05)
		end
	end
	T.errs0 = #RT.errors
	local a = newAnim("pet_chat")
	T.fin = {}
	a.OnFinished = function(st)
		T.fin[#T.fin + 1] = st
	end
	check("Defend (variante de l'espèce) : accepté, occupé, puis retour seul à Idle avec OnFinished", a:Play("Defend") == true and a:IsBusy() == true)
	run(a, 1.2)
	check("Defend terminé : Idle, OnFinished(« Defend »)", a.state == "Idle" and T.fin[#T.fin] == "Defend")
	a:Play("Faint")
	run(a, 1.5)
	check("K.O. : Defend et Attack refusés", a:Play("Defend") == false and a:Play("Attack1") == false and a.state == "Faint")
	check("Faint -> Play(Idle) passe par Getup (relevé progressif)", a:Play("Idle") == true and a.state == "Getup" and a:IsBusy() == true)
	check("Pendant Getup : Hurt refusé, Happy mis en attente", a:Play("Hurt") == false and a:Play("Happy") == true and a.state == "Getup")
	run(a, 1.5)
	check("Getup terminé -> état mis en attente (Happy) joué", a.state == "Happy" and T.fin[#T.fin] == "Getup")
	local b = newAnim("pet_aigle_v2")
	check("PlayMove : oiseau -> Fly (profil de l'espèce)", b.profile ~= nil and b:PlayMove() == true and b.state == "Fly")
	run(b, 2)
	check("Boucle tenue tant qu'elle n'est pas arrêtée", b.state == "Fly")
	b:Stop()
	check("Stop : fondu de sortie (toujours Fly), puis Idle", b.state == "Fly" and b.stopAt ~= nil)
	run(b, 0.5)
	check("Après le fondu : Idle, plus de date d'arrêt", b.state == "Idle" and b.stopAt == nil)
	local seq = { 0.5, 1 }
	local c = newAnim("pet_chat", { autoIdle = true, idleDelay = 0.3, random = function(lo, hi)
		if lo then
			return hi -- tic de la famille (dernier de FIDGETS)
		end
		return seq[1]
	end })
	run(c, 0.4)
	check("AutoIdle : une gigue d'Idle part seule après le délai (IdleTic), puis revient à Idle", c.state == "IdleTic")
	run(c, 1.2)
	check("Après la gigue : Idle, prochain délai 6 à 12 s", c.state == "Idle" and c.idleTimer >= 5 and c.idleTimer <= 12)
	check("Want : Idle pendant une gigue = keep ; Run voulu = play ; Idle pendant Run = stop", (function()
		c:Play("IdleLook")
		local k1 = c:Want("Idle")
		local k2 = c:Want("Run")
		local k3 = c:Want("Idle")
		return k1 == "keep" and k2 == "play" and c.state == "Run" and k3 == "stop" and c.stopAt ~= nil
	end)())
	local d = newAnim("pet_chat", { partsOnly = true })
	d:Play("Jump")
	local rootBefore = d.root.CFrame
	run(d, 0.3)
	check("partsOnly (pets du monde) : la racine ne bouge jamais pendant un état Motion", d.root.CFrame.Y == rootBefore.Y and d.lastG == nil)
	a:Destroy()
	b:Destroy()
	c:Destroy()
	d:Destroy()
	check("Destroy : pilotes inertes, aucune erreur de script", a.dead and b.dead and c.dead and d.dead and #RT.errors == T.errs0)
	-- repli : module PetAnimMotion absent
	local PA0 = load("roblox/src/ReplicatedStorage/PetAnim.lua", "PetAnim", env2)
	PA0.Curves, PA0.Map, PA0.Motion = Curves, Map, nil
	local e = PA0.new(petModel({ "Corps", "Tete", "Patte_AvG" }), { mode = "cframe", manual = true, species = "pet_aigle_v2" })
	check("Sans PetAnimMotion : Defend / Fly refusés, PlayMove -> Walk", e:Play("Defend") == false and e:Play("Fly") == false and e:PlayMove() == true and e.state == "Walk")
	e:Play("Faint")
	check("Sans PetAnimMotion : Faint -> Idle immédiat (comportement du lot 19)", e:Play("Idle") == true and e.state == "Idle")
	e.AutoIdle = true
	for _ = 1, 400 do
		e:Step(0.05)
	end
	check("Sans PetAnimMotion : AutoIdle sans effet (Idle tenu)", e.state == "Idle")
	e:Destroy()

	---------------------------------------------------------------- F. BattleScene : Defend sur « garde », Getup en fin de combat
	suite("Lot 20 F : BattleScene (Defend sur la garde, relevé du K.O. en fin de combat ; repli sans animateur)")
	local Battle = load("roblox/src/ReplicatedStorage/Battle.lua", "Battle")
	local L = load("roblox/src/ReplicatedStorage/BattleLayout.lua", "BattleLayout")
	local BattleScene = load("roblox/src/StarterPlayerScripts/BattleScene.lua", "BattleScene", env2)
	local BattleUi = load("roblox/src/StarterPlayerScripts/BattleUi.lua", "BattleUi", env2)
	local function team(idxs)
		local t = {}
		for i, p in ipairs(idxs) do
			t[i] = Battle.unit(Config, { p = p, s = 2, m = 1 }, 1)
		end
		return t
	end
	local function create(st, withAnim)
		local gui = RT.instance("ScreenGui", "gui")
		gui.Enabled = true
		local sc = BattleScene.create({
			gui = gui, Config = Config, Battle = Battle, Layout = L, player = { DisplayName = "Moi", UserId = 1 }, payload = { floor = 0 }, view = Battle.view(st), foeName = "Rival", floor = 0,
			reduced = false, specialState = function(u) return BattleUi.specialState(Config, Battle, u) end, fire = function() end, onChosen = function() end,
			petModels = RT.instance("Folder", "PetModels"), PetAnim = withAnim and PAR or false,
			iconUrl = function() return nil end,
		})
		return sc, gui
	end
	T.errs1 = #RT.errors
	for _, withAnim in ipairs({ true, false }) do
		local st = Battle.new(2020, team({ 4 }), team({ 7 }))
		local sc, gui = create(st, withAnim)
		local okG = pcall(function()
			sc.cues({ { t = "guard", side = 1 }, { t = "ko", side = 2 } })
		end)
		RT.step(1.5)
		check((withAnim and "Avec" or "Sans") .. " animateur : garde et K.O. joués sans erreur, créatures en place", sc ~= nil and okG and #RT.errors == T.errs1)
		sc.destroy()
		check((withAnim and "Avec" or "Sans") .. " animateur : destruction complète (écran vide)", #gui:GetDescendants() == 0)
	end
	local bs = fs.readFile("roblox/src/StarterPlayerScripts/BattleScene.lua")
	check("BattleScene : Defend sur la garde (repli : petit saut), K.O. relevé en fin de combat (Play Idle -> Getup), une seule boucle d'animation", string.find(bs, 'S.playAnim(S.puppets[cue.actor], "Defend")', 1, true) ~= nil and string.find(bs, 'pz.anim.state == "Faint" and S.playAnim(pz, "Idle")', 1, true) ~= nil and string.find(bs, "Heartbeat", 1, true) == nil)

	---------------------------------------------------------------- G. PetAnimWorld (suiveurs, gigues d'Idle bornées) : statique
	suite("Lot 20 G : PetAnimWorld (suiveurs Run / Fly / Swim, gigues d'Idle bornées, une boucle)")
	local pw = fs.readFile("roblox/src/StarterPlayerScripts/PetAnimWorld.client.lua")
	check("Suiveurs animés (balise Follower), décision Want + worldWant, espèce lue (Species), mouvement global coupé (partsOnly)", string.find(pw, '{ "Bob", "Follower" }', 1, true) ~= nil and string.find(pw, "d.anim:Want(PetAnim.worldWant(", 1, true) ~= nil and string.find(pw, 'GetAttribute("Species")', 1, true) ~= nil and string.find(pw, "partsOnly = true", 1, true) ~= nil)
	check("Coût borné : gigues d'Idle pour les IDLE_MAX plus proches seulement, une seule boucle RenderStepped, pilotes libérés", string.find(pw, "list[i].idle = i <= IDLE_MAX", 1, true) ~= nil and select(2, string.gsub(pw, "RenderStepped:Connect", "")) == 1 and string.find(pw, "release(m)", 1, true) ~= nil)
	check("Interrupteurs petIdle et petMove (Config.Animations)", Config.Animations.petIdle == true and Config.Animations.petMove == true and string.find(pw, 'animEnabled("petIdle")', 1, true) ~= nil and string.find(pw, 'animEnabled("petMove")', 1, true) ~= nil)
	local bsrc = fs.readFile("roblox/src/ServerScriptService/Builder.lua")
	check("Builder.pet : attribut Species posé sur le modèle Blender (famille d'animation)", string.find(bsrc, 'custom:SetAttribute("Species"', 1, true) ~= nil)

	---------------------------------------------------------------- H. Classement des pets (PetRank)
	suite("Lot 20 H : classement des pets (PetRank : rareté, puissance, PV / ATQ / VIT, type, compétence, tri)")
	local PR = load("roblox/src/ReplicatedStorage/PetRank.lua", "PetRank")
	local slots = { { k = "p", p = 1, s = 2, m = 1 }, { k = "e", t = 3 }, { k = "p", p = 4, s = 5, m = 6, x = 500 }, nil, { k = "p", p = 1, s = 2, m = 1 }, { k = "p", p = 7, s = 1, m = 1 } }
	local rows = PR.rows({ Config = Config, Battle = Battle, IconKeys = IK }, slots, 6)
	check("Une ligne par pet (œufs et cases vides ignorés) : 4 lignes", #rows == 4)
	T.rowOk = true
	for _, r in ipairs(rows) do
		if not (r.power == r.hp + 3 * r.atk + 2 * r.spd and r.hp > 0 and r.atk > 0 and r.spd > 0 and type(r.typeLabel) == "string" and r.typeLabel ~= "?" and r.skillName ~= "?" and r.tierName ~= "") then
			T.rowOk = false
		end
	end
	check("Chaque ligne : puissance = PV + 3 ATQ + 2 VIT, type et compétence connus, rareté nommée", T.rowOk)
	PR.sort(rows, "power")
	T.sorted = true
	for i = 2, #rows do
		if rows[i - 1].power < rows[i].power then
			T.sorted = false
		end
	end
	check("Tri par puissance décroissante, rangs numérotés 1..n", T.sorted and rows[1].rank == 1 and rows[#rows].rank == #rows)
	PR.sort(rows, "hp")
	T.dup = {}
	for _, r in ipairs(rows) do
		if r.p == 1 then
			T.dup[#T.dup + 1] = r.slot
		end
	end
	check("Tri stable : deux pets identiques gardent l'ordre des emplacements (1 avant 5)", T.dup[1] == 1 and T.dup[2] == 5)
	PR.sort(rows, "rarity")
	check("Tri par rareté : la plus haute d'abord", rows[1].tier >= rows[#rows].tier)
	PR.sort(rows, "type")
	check("Tri par type : ordre alphabétique des libellés", rows[1].typeLabel <= rows[#rows].typeLabel)
	PR.sort(rows, "zzz")
	check("Clé inconnue -> tri par défaut (puissance)", rows[1].power >= rows[#rows].power)
	check("Pastilles : 6 tris, step boucle (manette)", #PR.SORTS == 6 and PR.step("power", -1) == "type" and PR.step("type", 1) == "power")
	local l1, l2 = PR.lines(rows[1], Config.fmt)
	T.noCreature = true
	for _, r in ipairs(rows) do
		local a1, a2 = PR.lines(r, Config.fmt)
		local def = Config.PETS[r.p]
		if def.emoji and def.emoji ~= "" and (string.find(a1 .. a2 .. r.name, def.emoji, 1, true)) then
			T.noCreature = false
		end
	end
	check("Textes des lignes sans emoji de créature (« " .. l1 .. " / " .. l2 .. " »)", T.noCreature and string.find(l2, "PV ", 1, true) ~= nil)
	check("Icône PNG de l'espèce et du type fournies (clés), badges de taille / mutation", rows[1].iconKey ~= nil and rows[1].typeIcon ~= nil and type(rows[1].badges) == "table")
	check("Entrées absurdes : aucune erreur, liste vide", #PR.rows({ Config = Config, Battle = Battle }, nil) == 0 and #PR.rows({}, slots) == 0)
	local cl = fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua")
	check("Client : écran accessible depuis la Collection (onglets Pets et Index), pastilles sélectionnables à la manette (44 px), aucun appel serveur", string.find(cl, "function L15.renderPetRank()", 1, true) ~= nil and select(2, string.gsub(cl, 'panel.tab = "rank"', "")) >= 2
		and (function()
			local a1 = string.find(cl, "function L15.renderPetRank()", 1, true)
			local b1 = string.find(cl, "function L15.renderRobux()", 1, true)
			local blk = (a1 and b1) and string.sub(cl, a1, b1) or ""
			return string.find(blk, "Selectable = true", 1, true) ~= nil and string.find(blk, "FireServer", 1, true) == nil and string.find(blk, "emoji", 1, true) == nil
		end)())

	---------------------------------------------------------------- I. Messages serveur sans emoji de créature
	suite("Lot 20 I : messages serveur sans emoji de créature (annonces, œufs garantis, échanges, offres)")
	local main = fs.readFile("roblox/src/ServerScriptService/Main.server.lua")
	check("Main : plus aucun Config.PETS[...].emoji ni def.emoji devant un nom de pet dans un message", string.find(main, "PETS%[[^%]]*%]%.emoji") == nil and string.find(main, 'def.emoji .. " " .. Config.petName', 1, true) == nil and string.find(main, '(def.emoji .. " " .. def.name) or "?"', 1, true) == nil)
	check("Annonces : icône PNG de l'espèce transmise (notify iconKey, autres serveurs : ik validé)", string.find(main, "announce(text, ik)", 1, true) ~= nil and string.find(main, "Config.ICONS[m.ik] ~= nil", 1, true) ~= nil)
	local Shop = load("roblox/src/ReplicatedStorage/Shop.lua", "Shop")
	local EC = load("roblox/src/ReplicatedStorage/EggChoice.lua", "EggChoice")
	T.ecTxt = ""
	pcall(function()
		T.ecTxt = EC.confirmText({ emoji = "🐱", name = "Chat", tierName = "Commun", size = "Normal" })
	end)
	check("EggChoice : texte de confirmation sans emoji de créature", string.find(fs.readFile("roblox/src/ReplicatedStorage/EggChoice.lua"), 'tostring(c.emoji or "")', 1, true) == nil and string.find(T.ecTxt, "🐱", 1, true) == nil)
	check("Shop et Season : noms de créatures sans emoji", string.find(fs.readFile("roblox/src/ReplicatedStorage/Shop.lua"), '(p.emoji or "") .. " " .. p.name', 1, true) == nil and string.find(fs.readFile("roblox/src/ReplicatedStorage/Season.lua"), '(p.emoji or "") .. " " .. p.name', 1, true) == nil and type(Shop) == "table")
	check("PNJ et rangs : plus d'emoji d'animal (Maître Kaï, Roi des Couvées)", Config.NPCS.kai.emoji ~= "🦊" and Config.RANKS[#Config.RANKS].emoji ~= "🐉")

	---------------------------------------------------------------- J. VRAI Main.server.lua (runtime factice : aucun modèle chargé -> replis)
	suite("Lot 20 J : VRAI Main.server.lua démarré (replis : gardiens, méduse, Grand Œuf, colisée, aura Céleste absents)")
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
	T.tagged = 0
	for _, d in ipairs(SRT.services.Workspace and SRT.services.Workspace:GetDescendants() or {}) do
		if SRT.services.CollectionService:HasTag(d, "RunePulse") then
			T.tagged = T.tagged + 1
		end
	end
	check("Sans modèles : aucune rune balisée (le monument procédural reste, rien ne pulse)", T.tagged == 0)
	local shared = SRT.services.ReplicatedStorage:FindFirstChild("Shared")
	check("Modules partagés du lot 20 présents dans l'arbre (PetAnimMotion, PetRank)", shared ~= nil and shared:FindFirstChild("PetAnimMotion") ~= nil and shared:FindFirstChild("PetRank") ~= nil)
end
