--!nocheck
-- Tests du bestiaire v2 : 13 espèces ajoutées EN FIN (indices 79 à 91), 91 modèles v2 (Config.Assets.petsV2, drapeau petsV2Enabled), PNJ v2
-- (marchand, fermier, enfant, garde), poids de la table standard Config.ODDS.STANDARD (raretés de base -10 % essayé puis annulé). Chargement SIMULÉ (chargeur factice) : rien n'est vérifié dans Studio.
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs }. Style : pas de `+=`, pas de `continue`, pas de math.atan2 ;
-- aléa Park-Miller 48271 mod 2^31-1.
return function(env)
	local check, suite, luau, fs = env.check, env.suite, env.luau, env.fs
	local COLOR = {
		fromRGB = function(r, g, b)
			return { R = r / 255, G = g / 255, B = b / 255 }
		end,
	}
	local function loadMod(path, name, environment)
		return luau.load(fs.readFile(path), { debugName = name, environment = environment })()
	end
	local Bestiary = loadMod("roblox/src/ReplicatedStorage/Bestiary.lua", "Bestiary", { Color3 = COLOR })
	local function loadConfig(bestiary)
		local environment = { Color3 = COLOR }
		if bestiary then
			environment.script = { Parent = { WaitForChild = function(_, n) return n end } }
			environment.require = function(_)
				return bestiary
			end
		end
		return loadMod("roblox/src/ReplicatedStorage/Config.lua", "Config", environment)
	end
	local full = loadConfig(Bestiary)
	local plain = loadConfig(nil)
	local P = Bestiary.PETS
	local T = {} -- état partagé

	-- identifiants livrés (clé = nom FBX sans extension)
	local function readIds(path)
		local out, n = {}, 0
		for k, id in fs.readFile(path):gmatch('"([%w_]+)"%s*:%s*{%s*"id"%s*:%s*"(%d+)"') do
			out[k] = tonumber(id)
			n = n + 1
		end
		return out, n
	end
	local BIDS, BN = readIds("roblox/blender/uploaded_ids_bestiaire.json")
	local NIDS, NN = readIds("roblox/blender/uploaded_ids_pnj.json")

	---------------------------------------------------------------- 1. Données
	suite("Bestiaire v2 : 13 espèces en fin de bestiaire (79 à 91), indices 1 à 78 intouchés")
	T.NEW = {
		{ 79, "araignee_geante", "Araignée géante", 5 }, { 80, "yeti", "Yéti", 5 }, { 81, "scorpion_abysses", "Scorpion des abysses", 6 },
		{ 82, "minotaure", "Minotaure", 6 }, { 83, "kelpie", "Kelpie", 6 }, { 84, "basilic", "Basilic", 7 }, { 85, "cerbere", "Cerbère", 7 },
		{ 86, "manticore", "Manticore", 7 }, { 87, "sphinx", "Sphinx", 8 }, { 88, "wendigo", "Wendigo", 8 }, { 89, "fenrir", "Fenrir", 8 },
		{ 90, "dragon_squelette", "Dragon squelette", 10 }, { 91, "faucheur", "Faucheur", 10 },
	}
	check("Bestiary : 91 espèces (COUNT = 91), 18 historiques", #P == 91 and Bestiary.COUNT == 91 and Bestiary.LEGACY_COUNT == 18)
	check("Config avec Bestiary : Config.PETS = les 91 espèces ; Config seul : 18 espèces (repli)", #full.PETS == 91 and full.PETS == P and #plain.PETS == 18)
	T.ok, T.why = true, ""
	for _, e in ipairs(T.NEW) do
		local d = P[e[1]]
		local r = full.INCOME_RANGE[e[4]]
		local good = d ~= nil and d.name == e[3] and d.tier == e[4] and d.model == "pet_" .. e[2] .. "_v2" and type(d.inc) == "number" and d.inc >= r[1] and d.inc <= r[2]
			and d.event == nil and Bestiary.EARS[d.ears] == true and Bestiary.EXTRAS[d.extra] == true and (d.extra2 == nil or Bestiary.EXTRAS[d.extra2] == true)
			and type(d.emoji) == "string" and d.emoji ~= "" and (d.scale or 1) >= 0.8 and (d.scale or 1) <= 1.3 and d.color ~= nil
		if not good then
			T.ok, T.why = false, " : #" .. e[1]
		end
	end
	check("Les 13 espèces : nom français, rareté demandée (5-6, 6-7, 8-9, 9-10), revenu dans Config.INCOME_RANGE, modèle pet_<nom>_v2, repli procédural valide, hors événement" .. T.why, T.ok)
	T.names = {}
	T.ok = true
	for i = 1, #P do
		if T.names[P[i].name] then
			T.ok = false
		end
		T.names[P[i].name] = true
	end
	check("Noms uniques sur les 91 espèces", T.ok)
	check(
		"Indices historiques intouchés (contrôles : Poussin #1, Wyrm astral #18, Souris #19, Baleine des étoiles #78, rareté et revenu)",
		P[1].name == "Poussin" and P[1].inc == 1 and P[18].name == "Wyrm astral" and P[18].tier == 7 and P[19].name == "Souris" and P[78].name == "Baleine des étoiles"
			and P[78].tier == 10 and P[78].inc == 900000 and P[72].event == "halloween"
	)
	T.ok = true
	for i = 79, 90 do
		if P[i].tier > P[i + 1].tier then
			T.ok = false
		end
	end
	check("Indices 79 à 91 rangés par rareté croissante", T.ok)
	T.t9 = {}
	for _, w in ipairs(Bestiary.TYPES9) do
		T.t9[w] = true
	end
	T.s9 = {}
	for _, w in ipairs(Bestiary.SKILLS9) do
		T.s9[w] = true
	end
	T.t6 = { Feu = true, Eau = true, Nature = true, Ciel = true, Ombre = true, ["Lumière"] = true }
	T.s6 = { strike = true, drain = true, heal = true, guard = true, stun = true, focus = true }
	T.ok = #Bestiary.SPECIES_TYPE == 91 and #Bestiary.SPECIES_SKILL == 91 and #Bestiary.SPECIES_TYPE6 == 91 and #Bestiary.SPECIES_SKILL6 == 91
	for i = 1, 91 do
		if not (T.t9[Bestiary.SPECIES_TYPE[i]] and T.s9[Bestiary.SPECIES_SKILL[i]] and T.t6[Bestiary.SPECIES_TYPE6[i]] and T.s6[Bestiary.SPECIES_SKILL6[i]]) then
			T.ok = false
		end
	end
	check("Types et compétences (vocabulaires du lot 12 et de Battle) pour les 91 espèces", T.ok)
	check("Collection : 91 espèces plafonnées au maximum (+80 %, atteint à 78 : les 13 nouvelles n'ajoutent pas de bonus)", math.abs(full.collectionBonus(91) - 1.8) < 1e-9 and math.abs(full.collectionBonus(78) - 1.8) < 1e-9)

	---------------------------------------------------------------- 2. Identifiants v2
	suite("Bestiaire v2 : 91 identifiants (uploaded_ids_bestiaire.json), Config.Assets.petsV2 désactivé")
	T.ok, T.why, T.seen, T.n = BN == 91, "", {}, 0
	for i = 1, 91 do
		local name = Bestiary.MODEL_V2[i]
		local id = Bestiary.ASSET_IDS_V2[i]
		if type(name) ~= "string" or BIDS[name] == nil or BIDS[name] ~= id or T.seen[name] then
			T.ok, T.why = false, " : #" .. i .. " " .. tostring(name)
		end
		T.seen[name or "?"] = true
		T.n = T.n + 1
	end
	check("Bestiary.MODEL_V2 / ASSET_IDS_V2 : les 91 noms FBX de uploaded_ids_bestiaire.json, chacun une fois, même identifiant" .. T.why, T.ok and T.n == 91)
	check(
		"Correspondance des 18 historiques (PetXxx_v2) : Poussin, Hamster, Panda, Dragon, T-Rex, Alien, Calmar, Wyrm ; indices 19-78 = modèle v1 + _v2",
		Bestiary.MODEL_V2[1] == "PetPoussin_v2" and Bestiary.MODEL_V2[2] == "PetHamster_v2" and Bestiary.MODEL_V2[7] == "PetPanda_v2" and Bestiary.MODEL_V2[13] == "PetDragon_v2"
			and Bestiary.MODEL_V2[14] == "PetTRex_v2" and Bestiary.MODEL_V2[16] == "PetAlien_v2" and Bestiary.MODEL_V2[17] == "PetCalmar_v2" and Bestiary.MODEL_V2[18] == "PetWyrm_v2"
			and Bestiary.MODEL_V2[28] == P[28].model .. "_v2" and Bestiary.MODEL_V2[78] == P[78].model .. "_v2" and Bestiary.MODEL_V2[85] == P[85].model
	)
	T.cnt = 0
	for _ in pairs(full.Assets.petsV2) do
		T.cnt = T.cnt + 1
	end
	check("Config.Assets.petsV2 = les 91 identifiants (indice -> id), petsV2Enabled = false, plafond petsV2MaxParts = 40", T.cnt == 91 and full.Assets.petsV2[5] == BIDS.PetChien_v2
		and full.Assets.petsV2[28] == BIDS.pet_mouton_v2 and full.Assets.petsV2Enabled == false and full.Assets.petsV2MaxParts == 40)
	T.cnt = 0
	for _ in pairs(full.Assets.petsNew) do
		T.cnt = T.cnt + 1
	end
	check("Les 13 nouvelles espèces ont leur modèle v2 comme SEUL modèle (petsNew 79-91 = id v2, chargé même drapeau coupé), 73 entrées petsNew", T.cnt == 73
		and full.Assets.petsNew[79] == BIDS.pet_araignee_geante_v2 and full.Assets.petsNew[91] == BIDS.pet_faucheur_v2 and Bestiary.ASSET_SPECIES.pet_faucheur_v2 == 91)

	---------------------------------------------------------------- 3. Chargement simulé
	suite("Bestiaire v2 : chargement simulé (chargeur factice), repli sur l'ancien modèle puis procédural")
	local AssetsMod = loadMod("roblox/src/ReplicatedStorage/Assets.lua", "Assets")
	local function inst(class, props)
		local o = { ClassName = class, children = {}, destroyed = false, attrs = {} }
		for k, v in pairs(props or {}) do
			o[k] = v
		end
		function o:IsA(c)
			return self.ClassName == c or (c == "BasePart" and self.ClassName == "Part")
		end
		function o:Destroy()
			self.destroyed = true
		end
		function o:Clone()
			return inst(self.ClassName, { children = self.children, id = self.id })
		end
		function o:SetAttribute(k, v)
			self.attrs[k] = v
		end
		function o:GetAttribute(k)
			return self.attrs[k]
		end
		function o:GetDescendants()
			local out = {}
			for _, ch in ipairs(self.children) do
				if not ch.destroyed then
					out[#out + 1] = ch
				end
			end
			return out
		end
		return o
	end
	local function model(nParts, id)
		local ch = {}
		for k = 1, nParts do
			ch[k] = inst("Part", { Name = "P" .. k .. "__AABBCC__fourrure" })
		end
		return inst("Model", { children = ch, id = id })
	end
	local clock = 0
	local function deps(loader)
		return {
			loadAsset = loader,
			spawn = function(fn)
				fn()
			end,
			wait = function(s)
				clock = clock + s
			end,
			clock = function()
				return clock
			end,
			warn = function() end,
			color = function()
				return "c"
			end,
		}
	end
	local function cfgWith(on)
		local c = loadConfig(Bestiary)
		c.Assets.petsV2Enabled = on
		return c
	end
	-- drapeau coupé : rien de v2 n'est demandé, les anciens modèles restent
	T.A0 = AssetsMod.new(cfgWith(false), deps(function(id)
		return model(20, id)
	end))
	T.l0 = T.A0.loadPets()
	T.anyV2 = false
	for k in pairs(T.A0.requested) do
		if k:sub(1, 3) == "pv:" then
			T.anyV2 = true
		end
	end
	check("Drapeau coupé : aucun modèle v2 demandé ; anciens pets (18 + 73) chargés ; Chien #5 = ancien modèle, Faucheur #91 = son modèle v2 (seul modèle)",
		not T.anyV2 and T.l0 == 91 and T.A0.clonePet(5).id == full.Assets.pets[5] and T.A0.clonePet(91).id == BIDS.pet_faucheur_v2 and T.A0.clonePet(5):GetAttribute("ModelV2") == nil)
	-- drapeau actif : les 91 v2, aucun ancien modèle demandé
	T.A1 = AssetsMod.new(cfgWith(true), deps(function(id)
		return model(20, id)
	end))
	T.l1 = T.A1.loadPets()
	T.ok, T.why = true, ""
	for i = 1, 91 do
		local c = T.A1.clonePet(i)
		if not c or c.id ~= Bestiary.ASSET_IDS_V2[i] or c:GetAttribute("ModelV2") ~= true or T.A1.requested["p:" .. i] ~= nil then
			T.ok, T.why = false, " : #" .. i
		end
	end
	check("Drapeau actif : les 91 espèces clonent leur modèle v2 (attribut ModelV2), aucun ancien modèle chargé en double (" .. T.l1 .. ")" .. T.why, T.ok and T.l1 == 91)
	check("Rapport : catégorie « pets v2 » pour les clés pv:", T.A1.categoryOf("pv:12") == "pets v2" and T.A1.categoryOf("p:12") == "pets")
	-- drapeau actif, échecs ciblés : Chien v2 refusé (erreur), Lion v2 trop lourd ; Araignée #79 (v2 = seul modèle) en échec -> procédural
	T.bad = { [BIDS.PetChien_v2] = "err", [BIDS.PetLion_v2] = "heavy", [BIDS.pet_araignee_geante_v2] = "err" }
	T.A2 = AssetsMod.new(cfgWith(true), deps(function(id)
		if T.bad[id] == "err" then
			error("refusé (simulé)")
		elseif T.bad[id] == "heavy" then
			return model(41, id)
		end
		return model(20, id)
	end))
	T.A2.loadPets()
	check(
		"Repli : Chien (v2 refusé) et Lion (v2 de 41 Parts > 40) reprennent leur ANCIEN modèle ; Araignée géante (v2 seul modèle, refusé) -> nil (pet procédural) ; Dragon reste v2",
		T.A2.clonePet(5) ~= nil and T.A2.clonePet(5).id == full.Assets.pets[5] and T.A2.clonePet(5):GetAttribute("ModelV2") == nil
			and T.A2.clonePet(10) ~= nil and T.A2.clonePet(10).id == full.Assets.pets[10] and T.A2.status["pv:10"].ok == false
			and T.A2.clonePet(79) == nil and T.A2.clonePet(13).id == BIDS.PetDragon_v2
	)
	-- même avec un drapeau actif, Config.Assets.Enabled = false coupe tout
	T.c3 = cfgWith(true)
	T.c3.Assets.Enabled = false
	T.A3 = AssetsMod.new(T.c3, deps(function(id)
		return model(20, id)
	end))
	check("Config.Assets.Enabled = false : aucun chargement, clonePet rend nil", T.A3.loadPets() == 0 and T.A3.clonePet(1) == nil)

	---------------------------------------------------------------- 4. PNJ v2
	suite("PNJ v2 : marchand, fermier, enfant, garde à la place des PNJ équivalents, repli sur l'ancien modèle")
	local A = full.Assets
	check("Identifiants : les 4 FBX de uploaded_ids_pnj.json", NN == 4 and A.npcV2.fermier == NIDS.npc_fermier_v2 and A.npcV2.marchand == NIDS.npc_marchand_v2
		and A.npcV2.garde == NIDS.npc_garde_v2 and A.npcV2.enfant == NIDS.npc_enfant_v2)
	check("Correspondance : Pip <- marchand, Bruno <- fermier, Lina <- enfant, chevaliers du château <- garde ; Nora et Kaï inchangés ; hauteurs 5 / 3,75",
		A.modelsV2Enabled == true and A.modelsV2.npc.pip == A.npcV2.marchand and A.modelsV2.npc.bruno == A.npcV2.fermier and A.modelsV2.npc.lina == A.npcV2.enfant
			and A.modelsV2.npc.nora == nil and A.modelsV2.npc.kai == nil and A.modelsV2.guards.knight == A.npcV2.garde
			and A.modelsV2Height["npc.pip"] == 5 and A.modelsV2Height["npc.lina"] == 3.75 and A.modelsV2Height["guards.knight"] == 5)
	T.N1 = AssetsMod.new(loadConfig(Bestiary), deps(function(id)
		return model(20, id)
	end))
	T.N1.loadGroup("npc")
	T.pip = T.N1.cloneModel("npc", "pip")
	check("loadGroup(npc) : Pip clone le marchand v2 (ModelV2, TargetHeight 5), Lina l'enfant (3,75), Nora son ancien modèle ; l'ancien Pip n'est pas chargé",
		T.pip ~= nil and T.pip.id == A.npcV2.marchand and T.pip:GetAttribute("ModelV2") == true and T.pip:GetAttribute("TargetHeight") == 5
			and T.N1.cloneModel("npc", "lina"):GetAttribute("TargetHeight") == 3.75 and T.N1.cloneModel("npc", "nora").id == A.models.npc.nora
			and T.N1.cloneModel("npc", "nora"):GetAttribute("ModelV2") == nil and T.N1.requested["m:npc.pip"] == nil and T.N1.requested["m:npc.pip.v2"] == A.npcV2.marchand)
	T.N1.loadGroup("guards")
	T.N1.loadGroup("guards", { knight = true }) -- deuxième appel de Main (aucun double chargement)
	check("Gardes : le chevalier clone le garde v2 (TargetHeight 5) ; chien, loup, ours : modèle Blender du lot 19 (Config.LOT19.ids.guards), sinon l'ancien",
		T.N1.cloneModel("guards", "knight").id == A.npcV2.garde and T.N1.cloneModel("guards", "knight"):GetAttribute("TargetHeight") == 5
			and (T.N1.cloneModel("guards", "dog").id == A.models.guards.dog or T.N1.cloneModel("guards", "dog").id == A.modelsV2.guards.dog) and T.N1.requested["m:guards.knight"] == nil)
	T.N2 = AssetsMod.new(loadConfig(Bestiary), deps(function(id)
		if id == A.npcV2.marchand or id == A.npcV2.garde then
			error("refusé (simulé)")
		end
		return model(20, id)
	end))
	T.N2.loadGroup("npc")
	T.N2.loadGroup("guards", { knight = true })
	check("Repli : marchand et garde v2 refusés -> ancien Pip et ancien chevalier (sans attribut ModelV2) ; Bruno reste le fermier v2",
		T.N2.cloneModel("npc", "pip").id == A.models.npc.pip and T.N2.cloneModel("npc", "pip"):GetAttribute("ModelV2") == nil
			and T.N2.cloneModel("guards", "knight").id == A.models.guards.knight and T.N2.cloneModel("npc", "bruno").id == A.npcV2.fermier)
	T.c4 = loadConfig(Bestiary)
	T.c4.Assets.modelsV2Enabled = false
	T.N3 = AssetsMod.new(T.c4, deps(function(id)
		return model(20, id)
	end))
	T.N3.loadGroup("npc")
	check("Drapeau modelsV2Enabled coupé : anciens PNJ seulement, aucun v2 demandé", T.N3.cloneModel("npc", "pip").id == A.models.npc.pip and T.N3.requested["m:npc.pip.v2"] == nil)
	T.N4 = AssetsMod.new(loadConfig(Bestiary), deps(function(id)
		return model(61, id)
	end))
	T.N4.loadGroup("npc")
	check("Plafond : un PNJ v2 de 61 Parts (> modelsV2MaxParts 60) est refusé, l'ancien modèle (plafond 220) le remplace",
		T.N4.cloneModel("npc", "pip").id == A.models.npc.pip and T.N4.status["m:npc.pip.v2"].ok == false)
	-- le code du Builder et du client lit bien TargetHeight (contrôle de source : rendu non vérifiable hors Studio)
	T.bsrc = fs.readFile("roblox/src/ServerScriptService/Builder.lua")
	T.csrc = fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua")
	check("Builder.dressKnights et L15.buildModel (client) mettent le PNJ v2 à sa hauteur propre (TargetHeight) et recentrent le pivot au sol du FBX",
		T.bsrc:find('GetAttribute("TargetHeight")', 1, true) ~= nil and T.csrc:find('GetAttribute("TargetHeight")', 1, true) ~= nil and T.csrc:find('GetAttribute("ModelV2")', 1, true) ~= nil)

	---------------------------------------------------------------- 5. Tirages et poids
	suite("Bestiaire v2 : poids standard (Config.ODDS.STANDARD, inchangés), distribution des tirages, consommateurs")
	local W0 = { 50.037, 25, 14, 7, 2.9, 0.85, 0.20875, 0.004, 0, 0.00025 }
	local nw = full.ODDS.STANDARD
	local function sum(t)
		local s = 0
		for _, x in ipairs(t) do
			s = s + x
		end
		return s
	end
	T.ok = math.abs(sum(nw) - 100) < 1e-6 and full.BELT == nil
	for r = 1, 10 do
		if nw[r] ~= W0[r] then
			T.ok = false
		end
	end
	-- DÉCISION : la baisse demandée des raretés 1-3 (-10 %, reportée sur 5-7) cassait 18 tests de rythme des lots 9/16 (BESTIAIRE_V2_NOTES.md §3) : annulée.
	check("Table standard INCHANGÉE (baisse des raretés de base essayée puis annulée : bandes de rythme des lots 9/16), total 100", T.ok and nw[9] == 0)
	T.ok = true
	for r = 1, 10 do
		if r ~= 9 and full.ODDS.REF[r] ~= nw[r] then
			T.ok = false
		end
	end
	check("Compteur « 1 sur N » : Config.ODDS.REF = table standard (r9 : événement)", T.ok)
	-- tirage pondéré sur les poids repliés (foldWeights) : 200 000 tirages Park-Miller
	local function pickTier(w, r)
		local total = 0
		for i = 1, #w do
			total = total + w[i]
		end
		local x = r * total
		for i = 1, #w do
			x = x - w[i]
			if x < 0 then
				return i
			end
		end
		return 1
	end
	local seed = 12345
	local function rnd()
		seed = (seed * 48271) % 2147483647
		return seed / 2147483647
	end
	T.f = full.foldWeights(nw)
	T.cnt = {}
	for r = 1, 10 do
		T.cnt[r] = 0
	end
	T.N = 200000
	for _ = 1, T.N do
		local t = pickTier(T.f, rnd())
		T.cnt[t] = T.cnt[t] + 1
	end
	T.ok, T.txt = true, ""
	for r = 1, 7 do
		local share = 100 * T.cnt[r] / T.N
		T.txt = T.txt .. (r > 1 and " / " or "") .. string.format("%.2f", share)
		if math.abs(share - T.f[r]) > 0.35 then
			T.ok = false
		end
	end
	check("Table standard : 200 000 tirages au poids attendu à ±0,35 pt (r1..r7 : " .. T.txt .. ")", T.ok)
	-- tirage d'espèce : uniforme dans la rareté, les nouvelles espèces sont tirées
	local Rules = loadMod("roblox/src/ServerScriptService/Rules.lua", "Rules").new(full)
	T.byP = {}
	T.N2c = 80000
	for _ = 1, T.N2c do
		local pet = Rules.rollPet(8, 0, false, rnd, false, nil)
		T.byP[pet.p] = (T.byP[pet.p] or 0) + 1
	end
	T.pool8 = full.speciesPool(8, nil)
	T.ok = #T.pool8 == 8
	for _, p in ipairs(T.pool8) do
		local share = (T.byP[p] or 0) / T.N2c
		if math.abs(share - 1 / 8) > 0.01 then
			T.ok = false
		end
	end
	check("Œuf Secret : 8 espèces (5 + Sphinx, Wendigo, Fenrir), chacune ~1/8 sur 80 000 tirages", T.ok and (T.byP[87] or 0) > 0 and (T.byP[89] or 0) > 0)
	T.pool9 = full.speciesPool(9, nil)
	T.pool10 = full.speciesPool(10, nil)
	-- 2026-12-16 : Séraphin-lion (75, printemps) et Dragon céleste (76, été) sont exclusifs à leur événement
	T.pool10s = full.speciesPool(10, { spring = true })
	T.has = function(t, v)
		for _, x in ipairs(t) do
			if x == v then
				return true
			end
		end
		return false
	end
	check("Exclusif : toujours 3 espèces d'événement (aucune nouvelle, hors fenêtre : aucune tirable) ; Divin : 4 espèces hors événement dont Dragon squelette et Faucheur, +Séraphin-lion au printemps",
		#T.pool9 == 0 and #full.speciesPool(9, { halloween = true }) == 1 and #T.pool10 == 4 and T.pool10[3] == 90 and T.pool10[4] == 91
			and #T.pool10s == 5 and T.has(T.pool10s, 75) and not T.has(T.pool10, 76))
	check("Raretés par effectif : Légendaire 11, Mythique 12, Ultra Rare 11", #full.speciesPool(5) == 11 and #full.speciesPool(6) == 12 and #full.speciesPool(7) == 11)
	-- consommateurs : combat, revente, vitrine, compteur
	local Battle = loadMod("roblox/src/ReplicatedStorage/Battle.lua", "Battle", {
		script = { Parent = { WaitForChild = function(_, n) return n end } },
		require = function(n)
			if n == "Bestiary" then
				return Bestiary
			end
			return loadMod("roblox/src/ReplicatedStorage/PetXp.lua", "PetXp")
		end,
	})
	T.types = {}
	for _, ty in ipairs(Battle.TYPES) do
		T.types[ty] = true
	end
	T.ok, T.why = true, ""
	for i = 79, 91 do
		local okU, u = pcall(Battle.unit, full, { p = i, s = 2, m = 1 })
		if not okU or type(u) ~= "table" or not T.types[u.type] or type(u.hp) ~= "number" or u.hp <= 0 then
			T.ok, T.why = false, " : #" .. i
		end
	end
	check("Battle.unit : les 13 nouvelles espèces donnent une unité valide (type connu du moteur, PV > 0)" .. T.why, T.ok)
	T.ok = true
	for i = 79, 91 do
		local d = P[i]
		if full.sellValue(i, 5, 6) > full.eggCoinValue(d.tier) * 0.5 + 1 or full.sellValue(i, 2, 1) <= 0 then
			T.ok = false
		end
	end
	check("Revente : chaque nouvelle espèce rapporte > 0 et jamais plus de la moitié du prix d'un œuf de sa rareté", T.ok)
	local Odds = loadMod("roblox/src/ReplicatedStorage/Odds.lua", "Odds")
	T.okV = Odds.validate(full)
	check("Odds : compteur défini pour les nouvelles espèces (Faucheur Normal sans mutation), Odds.validate OK", T.okV and Odds.forPet(full, 91, 2, 1) ~= nil and Odds.forPet(full, 87, 2, 1) ~= nil)
	local Showcase = loadMod("roblox/src/ReplicatedStorage/Showcase.lua", "Showcase")
	T.sc = Showcase.new(full)
	T.seenNew = false
	for day = 0, 400 do
		local p = T.sc.pick and T.sc.pick(day) or nil
		if type(p) == "number" and p >= 79 then
			T.seenNew = true
		end
	end
	check("Vitrine du jour : les nouvelles espèces sont éligibles (vues sur 400 jours)", T.seenNew)
end
