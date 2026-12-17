--!nocheck
-- Tests du LOT B (audit G, P2-4 et P2-5) : compatibilité espèce / mutation et tailles (Minuscule, échelles, plafond de hauteur par espèce).
-- Logique PURE (Config + Bestiary + Rules + Odds + Reveal + Battle + Npc chargés hors de Roblox) : rien n'est vérifié dans Studio.
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs }. Style : pas de `+=`, pas de `continue` ; aléa Park-Miller 48271 mod 2^31-1.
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
	local Config = loadMod("roblox/src/ReplicatedStorage/Config.lua", "Config", {
		Color3 = COLOR,
		script = { Parent = { WaitForChild = function(_, n) return n end } },
		require = function(_)
			return Bestiary
		end,
	})
	local Rules = loadMod("roblox/src/ServerScriptService/Rules.lua", "Rules").new(Config)
	local Odds = loadMod("roblox/src/ReplicatedStorage/Odds.lua", "Odds")
	local Reveal = loadMod("roblox/src/ReplicatedStorage/Reveal.lua", "Reveal")
	local Battle = loadMod("roblox/src/ReplicatedStorage/Battle.lua", "Battle")
	local Npc = loadMod("roblox/src/ReplicatedStorage/Npc.lua", "Npc")
	local T = {}
	local function idx(name)
		for i, p in ipairs(Config.PETS) do
			if p.name == name then
				return i
			end
		end
		return nil
	end
	local function mutIdx(name)
		for i, m in ipairs(Config.MUTS) do
			if m.name == name then
				return i
			end
		end
		return nil
	end
	local function newRnd(seed)
		local st = seed
		return function()
			st = (st * 48271) % 2147483647
			return st / 2147483647
		end
	end
	local NEON, GOLD, RAINBOW, ALIEN, CELESTE = mutIdx("Néon"), mutIdx("Doré"), mutIdx("Arc-en-ciel"), mutIdx("Alien"), mutIdx("Céleste")
	local BASE_MUT = 0
	for i = 2, #Config.MUTS do
		BASE_MUT = BASE_MUT + Config.MUTS[i].weight
	end

	---------------------------------------------------------------- 1. Table de compatibilité
	suite("Lot B (P2-4) : table de compatibilité espèce / mutation")
	check("Config chargé avec le bestiaire : 91 espèces", #Config.PETS == 91)
	T.ok, T.why = true, ""
	for i, p in ipairs(Config.PETS) do
		local fam = Config.MUT_FAMILY[p.name]
		if not (Config.MUT_EXCEPT[p.name] or (fam and Config.MUT_COMPAT[fam])) then
			T.ok, T.why = false, p.name .. " sans famille"
		end
		local n = 0
		for m = 2, #Config.MUTS do
			if Config.mutAllowed(i, m) then
				n = n + 1
			end
		end
		if n == 0 or not Config.mutAllowed(i, 1) then
			T.ok, T.why = false, p.name .. " : aucune mutation permise ou « aucune » interdite"
		end
	end
	for fam, list in pairs(Config.MUT_COMPAT) do
		for _, n in ipairs(list) do
			if not mutIdx(n) or n == "" then
				T.ok, T.why = false, "famille " .. fam .. " : mutation inconnue " .. tostring(n)
			end
		end
	end
	check("Chacune des 91 espèces a une famille (ou une exception), au moins une mutation, et « aucune » toujours permise" .. (T.ok and "" or " : " .. T.why), T.ok)
	T.used = {}
	for name in pairs(Config.MUT_FAMILY) do
		T.used[name] = true
		if not idx(name) then
			T.ok, T.why = false, "famille d'une espèce inconnue : " .. name
		end
	end
	check("MUT_FAMILY ne cite que des espèces existantes (pas de faute de frappe)" .. (T.ok and "" or " : " .. T.why), T.ok)
	local mino = idx("Minotaure")
	check("Minotaure : normal ou doré seulement, jamais néon (décision utilisateur)", mino ~= nil and Config.mutAllowed(mino, 1) and Config.mutAllowed(mino, GOLD) and not Config.mutAllowed(mino, NEON) and not Config.mutAllowed(mino, RAINBOW) and not Config.mutAllowed(mino, ALIEN) and not Config.mutAllowed(mino, CELESTE))
	T.ok = true
	for i = 79, 91 do
		for m = 3, #Config.MUTS do
			if Config.mutAllowed(i, m) then
				T.ok = false
			end
		end
		if not Config.mutAllowed(i, GOLD) then
			T.ok = false
		end
	end
	check("Décision par défaut : les 13 espèces ajoutées (79 à 91) = normal ou doré seulement", T.ok)
	check("Loup gris (terrestre) : le néon existe ; pas d'alien ni de céleste", Config.mutAllowed(idx("Loup gris"), NEON) and not Config.mutAllowed(idx("Loup gris"), ALIEN) and not Config.mutAllowed(idx("Loup gris"), CELESTE))
	check("Familles : requin éclair (aquatique) alien ; aigle (ailé) céleste ; dragon de lave (dragon) céleste sans arc-en-ciel ; baleine des étoiles (cosmique) alien ; phénix, licorne-like (mythique) doré seul",
		Config.mutAllowed(idx("Requin éclair"), ALIEN) and Config.mutAllowed(idx("Aigle"), CELESTE) and Config.mutAllowed(idx("Dragon de lave"), CELESTE) and not Config.mutAllowed(idx("Dragon de lave"), RAINBOW)
			and Config.mutAllowed(idx("Baleine des étoiles"), ALIEN) and not Config.mutAllowed(idx("Phénix de feu"), NEON) and Config.mutAllowed(idx("Phénix de feu"), GOLD))
	T.ok = true
	for i = 1, 18 do
		for m = 1, #Config.MUTS do
			T.ok = T.ok and Config.mutAllowed(i, m)
		end
	end
	check("18 espèces historiques (Lion, Licorne, Dragon...) : toutes les variantes existent (possédées depuis le lancement, économie calibrée sur elles)", T.ok)
	T.ok = true
	for i = 19, #Config.PETS do
		local n = 0
		for m = 2, #Config.MUTS do
			if Config.mutAllowed(i, m) then
				n = n + 1
			end
		end
		T.ok = T.ok and n < #Config.MUTS - 1
	end
	check("Les 73 espèces suivantes ont toutes au moins une variante inexistante (la table restreint vraiment)", T.ok)
	T.reach = {}
	for i = 1, #Config.PETS do
		for m = 1, #Config.MUTS do
			if Config.mutAllowed(i, m) then
				T.reach[m] = true
			end
		end
	end
	T.ok = true
	for m = 1, #Config.MUTS do
		T.ok = T.ok and T.reach[m] == true
	end
	check("Chaque mutation existe pour au moins une espèce (aucune variante morte)", T.ok)
	check("fitMut (filet de sécurité) : Minotaure néon -> doré ; Lion néon -> néon ; Loup gris alien -> arc-en-ciel ; Minotaure céleste -> doré", Config.fitMut(mino, NEON) == GOLD and Config.fitMut(idx("Lion"), NEON) == NEON and Config.fitMut(idx("Loup gris"), ALIEN) == RAINBOW and Config.fitMut(mino, CELESTE) == GOLD and Rules.fitMut(mino, NEON) == GOLD)

	---------------------------------------------------------------- 2. Poids renormalisés : part totale constante
	suite("Lot B (P2-4) : poids par espèce, part TOTALE de mutation inchangée")
	T.ok, T.why = true, ""
	for i = 1, #Config.PETS do
		for _, alien in ipairs({ false, true }) do
			local base = Rules.mutWeights(alien)
			local w = Rules.mutWeightsFor(i, alien)
			local tb, tw = 0, 0
			for m = 2, #base do
				tb = tb + base[m]
				tw = tw + w[m]
				if not Config.mutAllowed(i, m) and w[m] ~= 0 then
					T.ok, T.why = false, Config.PETS[i].name .. " : mutation interdite de poids non nul"
				end
			end
			if math.abs(tb - tw) > 1e-9 or w[1] ~= base[1] then
				T.ok, T.why = false, Config.PETS[i].name .. string.format(" : part %.6f au lieu de %.6f", tw, tb)
			end
			-- proportions conservées entre mutations permises
			local ref = nil
			for m = 2, #base do
				if w[m] > 0 then
					local r = w[m] / base[m]
					if ref and math.abs(r - ref) > 1e-9 then
						T.ok, T.why = false, Config.PETS[i].name .. " : proportions modifiées"
					end
					ref = r
				end
			end
		end
	end
	check("91 espèces x (sans / avec Biome Alien) : part totale de mutation identique à 1e-9 près, interdites à 0, proportions conservées" .. (T.ok and "" or " : " .. T.why), T.ok)
	local okV, probs = Odds.validate(Config)
	check("Odds.validate (vrai Config) : tables valides, part de mutation de chaque espèce = " .. BASE_MUT .. " %" .. (okV and "" or " : " .. tostring(probs[1])), okV)
	check("Sans Config.mutWeightsFor (Config fictif) : Rules.mutWeightsFor = poids de base", (function()
		local fake = { MUTS = Config.MUTS, SIZES = Config.SIZES, UPGRADE = Config.UPGRADE }
		local R2 = loadMod("roblox/src/ServerScriptService/Rules.lua", "Rules").new(fake)
		local a, b = R2.mutWeightsFor(5, false), R2.mutWeights(false)
		for m = 1, #b do
			if a[m] ~= b[m] then
				return false
			end
		end
		return R2.fitMut(5, 3) == 3
	end)())

	---------------------------------------------------------------- 3. Distribution sur 100 000 tirages
	suite("Lot B (P2-4) : distribution réelle de Rules.rollPet sur 100 000 tirages")
	T.N = 100000
	T.forbidden, T.mutated, T.minoN, T.minoGold, T.lionN, T.lionNeon = 0, 0, 0, 0, 0, 0
	T.rnd = newRnd(20261211)
	local open = Config.allEventTags and Config.allEventTags() or nil
	for k = 1, T.N do
		local egg = (k % 3 == 0) and 6 or ((k % 3 == 1) and 5 or 7)
		local r = Rules.rollPet(egg, 0, false, T.rnd, false, open)
		if not Config.mutAllowed(r.p, r.m) then
			T.forbidden = T.forbidden + 1
		end
		if r.m > 1 then
			T.mutated = T.mutated + 1
		end
		if r.p == mino then
			T.minoN = T.minoN + 1
			if r.m == GOLD then
				T.minoGold = T.minoGold + 1
			end
		elseif r.p == idx("Lion") then
			T.lionN = T.lionN + 1
			if r.m == NEON then
				T.lionNeon = T.lionNeon + 1
			end
		end
	end
	local pMut = BASE_MUT / 100
	local sigma = math.sqrt(pMut * (1 - pMut) / T.N)
	check("100 000 tirages (œufs Légendaire, Mythique, Ultra Rare) : 0 mutation inexistante pour l'espèce tirée (" .. T.forbidden .. ")", T.forbidden == 0)
	check(string.format("Part totale de mutation observée %.3f %% (attendu %.1f %%, écart < 5 sigma)", 100 * T.mutated / T.N, BASE_MUT), math.abs(T.mutated / T.N - pMut) < 5 * sigma)
	local sM = math.sqrt(pMut * (1 - pMut) / math.max(T.minoN, 1))
	check(string.format("Minotaure : %d tirés, doré %.2f %% (toute la part de mutation, %.1f %%), jamais néon", T.minoN, 100 * T.minoGold / math.max(T.minoN, 1), BASE_MUT), T.minoN > 1000 and math.abs(T.minoGold / T.minoN - pMut) < 5 * sM)
	local lionW = Rules.mutWeightsFor(idx("Lion"), false)
	local pNeon = lionW[NEON] / 100
	check(string.format("Lion : néon %.2f %% observé (attendu %.2f %%)", 100 * T.lionNeon / math.max(T.lionN, 1), 100 * pNeon), T.lionN > 1000 and math.abs(T.lionNeon / T.lionN - pNeon) < 5 * math.sqrt(pNeon * (1 - pNeon) / T.lionN))
	check("rollPet consomme toujours 4 tirages aléatoires (rareté, espèce, taille, mutation) : même séquence qu'avant le lot B", (function()
		local n = 0
		Rules.rollPet(3, 0, false, function()
			n = n + 1
			return 0.5
		end, false)
		return n == 4
	end)())

	---------------------------------------------------------------- 4. Odds et Reveal alignés
	suite("Lot B (P2-4) : Odds.forPet et Reveal.probability alignés sur la même fonction")
	T.ok, T.why = true, ""
	for p = 1, #Config.PETS do
		local def = Config.PETS[p]
		local nr = Odds.speciesCount(Config, def.tier)
		for s = 1, #Config.SIZES do
			for m = 1, #Config.MUTS do
				local v = Odds.forPet(Config, p, s, m)
				if Config.mutAllowed(p, m) then
					local w = Config.mutWeightsFor(p)
					local tot = 0
					for i = 1, #w do
						tot = tot + w[i]
					end
					local pr = Config.ODDS.REF[def.tier] / 100 / nr * Config.SIZES[s].weight / 100 * w[m] / tot
					if v ~= Odds.round(1 / pr) then
						T.ok, T.why = false, def.name .. " " .. s .. "/" .. m .. " : " .. tostring(v) .. " au lieu de " .. tostring(Odds.round(1 / pr))
					end
				elseif v ~= Odds.value(Config, def.tier, s, m) or v == nil then
					T.ok, T.why = false, def.name .. " : combinaison héritée sans compteur"
				end
			end
		end
	end
	check("Odds.forPet : « 1 sur N » = part de mutation DE L'ESPÈCE (91 x 6 x 6) ; combinaison héritée interdite = ancien calcul (jamais nil)" .. (T.ok and "" or " : " .. T.why), T.ok)
	check("Minotaure doré plus courant qu'un Lion doré de même rareté de référence (part renormalisée), Minotaure néon hérité = compteur historique", (function()
		local a = Odds.forPet(Config, mino, 2, GOLD)
		local b = Odds.value(Config, Config.PETS[mino].tier, 2, GOLD)
		return a ~= nil and b ~= nil and a < b and Odds.forPet(Config, mino, 2, NEON) == Odds.value(Config, Config.PETS[mino].tier, 2, NEON)
	end)())
	T.ok, T.why = true, ""
	for _, row in ipairs({ { 6, 0, false }, { 6, 12, true }, { 8, 40, false }, { 10, 0, false }, { 1, 12, true } }) do
		local sum = 0
		for p = 1, #Config.PETS do
			for s = 1, #Config.SIZES do
				for m = 1, #Config.MUTS do
					local pr = Reveal.probability(Config, Rules, row[1], row[2], row[3], p, s, m, false, open)
					if pr > 0 and not Config.mutAllowed(p, m) then
						T.ok, T.why = false, Config.PETS[p].name .. " : probabilité > 0 pour une mutation inexistante"
					end
					sum = sum + pr
				end
			end
		end
		if math.abs(sum - 1) > 1e-9 then
			T.ok, T.why = false, string.format("œuf %d : somme %.12f", row[1], sum)
		end
	end
	check("Reveal.probability : somme = 1 (5 œufs, chance, Biome Alien), probabilité 0 pour toute mutation inexistante" .. (T.ok and "" or " : " .. T.why), T.ok)
	-- fréquences simulées (vrai rollPet) = probabilités annoncées pour l'œuf Mythique (Minotaure, Dragon, Kraken... familles mélangées)
	T.counts = {}
	T.rnd = newRnd(777)
	for _ = 1, T.N do
		local r = Rules.rollPet(6, 0, false, T.rnd, false, open)
		local key = r.p .. ":" .. r.m
		T.counts[key] = (T.counts[key] or 0) + 1
	end
	T.worst = 0
	for p = 1, #Config.PETS do
		for m = 1, #Config.MUTS do
			local pr = 0
			for s = 1, #Config.SIZES do
				pr = pr + Reveal.probability(Config, Rules, 6, 0, false, p, s, m, false, open)
			end
			local obs = (T.counts[p .. ":" .. m] or 0) / T.N
			if pr > 0.0005 then
				T.worst = math.max(T.worst, math.abs(obs - pr) / math.sqrt(pr * (1 - pr) / T.N))
			elseif pr == 0 and obs > 0 then
				T.worst = 99
			end
		end
	end
	check(string.format("Œuf Mythique, 100 000 tirages : fréquences (espèce, mutation) = Reveal.probability (écart max %.1f sigma < 5)", T.worst), T.worst < 5)

	---------------------------------------------------------------- 5. Profils existants (aucune migration)
	suite("Lot B : pets existants conservés (aucune migration destructrice)")
	check("Un Minotaure néon déjà possédé garde revenu (x3), nom et compteur ; aucune donnée réécrite", Config.petIncome(mino, 2, NEON) == Config.PETS[mino].inc * 3 and Config.petName(mino, 2, NEON) == "Minotaure Néon" and Odds.forPet(Config, mino, 2, NEON) ~= nil)
	check("Indices des 5 tailles historiques inchangés (Mini 1 .. Colossal 5) et multiplicateurs de revenu inchangés ; Minuscule = indice 6", Config.SIZES[1].name == "Mini" and Config.SIZES[1].mult == 0.8 and Config.SIZES[2].name == "Normal" and Config.SIZES[2].mult == 1 and Config.SIZES[3].mult == 1.5 and Config.SIZES[4].name == "Géant" and Config.SIZES[4].mult == 2.5 and Config.SIZES[5].name == "Colossal" and Config.SIZES[5].mult == 5 and Config.SIZES[6].name == "Minuscule")
	check("Indices et multiplicateurs des mutations inchangés", #Config.MUTS == 6 and Config.MUTS[2].name == "Doré" and Config.MUTS[3].name == "Néon" and Config.MUTS[6].name == "Céleste" and Config.MUTS[3].mult == 3)

	---------------------------------------------------------------- 6. Tailles
	suite("Lot B (P2-5) : tailles (Minuscule, échelles, poids, économie)")
	T.w, T.e = 0, 0
	for _, z in ipairs(Config.SIZES) do
		T.w = T.w + z.weight
		T.e = T.e + z.weight / 100 * z.mult
	end
	check("6 tailles, poids = 100", #Config.SIZES == 6 and math.abs(T.w - 100) < 1e-9)
	check(string.format("Multiplicateur de revenu MOYEN d'une taille = %.4f (identique à avant le lot B : 1,1025 ; Minuscule rapporte comme Mini) : économie inchangée", T.e), math.abs(T.e - 1.1025) < 1e-9 and Config.SIZES[6].mult == Config.SIZES[1].mult)
	check("Tirage de la taille dans l'ordre visuel : pour un même nombre aléatoire >= 0,20, même taille qu'avant le lot B (Normal, Grand, Géant, Colossal)", (function()
		local OLD = { 20, 62, 14, 3.5, 0.5 }
		for k = 0, 999 do
			local u = 0.2 + 0.8 * (k + 0.5) / 1000
			local old = Rules.wpick(OLD, function() return u end)
			if Rules.pickSize(function() return u end) ~= old then
				return false
			end
		end
		return Rules.pickSize(function() return 0.01 end) == 6 and Rules.pickSize(function() return 0.1 end) == 1
	end)())
	check("Tirage de la mutation : même nombre aléatoire = même résultat qu'avant le lot B quand la mutation existe pour l'espèce (aucune mutation, doré...)", (function()
		local loup = idx("Loup gris")
		for k = 0, 999 do
			local u = (k + 0.5) / 1000
			local old = Rules.wpick(Rules.mutWeights(false), function() return u end)
			local new = Rules.pickMut(loup, false, function() return u end)
			if Config.mutAllowed(loup, old) and new ~= old then
				return false
			end
			if not Config.mutAllowed(loup, new) then
				return false
			end
		end
		return true
	end)())
	T.ok = #Config.SIZE_ORDER == #Config.SIZES
	T.seen = {}
	for k, s in ipairs(Config.SIZE_ORDER) do
		T.seen[s] = true
		T.ok = T.ok and Config.sizeRank(s) == k - 1
		if k > 1 then
			local a, b = Config.SIZES[Config.SIZE_ORDER[k - 1]], Config.SIZES[s]
			T.ok = T.ok and b.scale > a.scale and b.mult >= a.mult
		end
	end
	for s = 1, #Config.SIZES do
		T.ok = T.ok and T.seen[s] == true
	end
	check("Ordre visuel (SIZE_ORDER, rank) : Minuscule < Mini < Normal < Grand < Géant < Colossal, échelles strictement croissantes, revenus non décroissants", T.ok)
	check("Échelles visées : 0,6 / 0,75 / 1 / 1,2 / 1,45 / 1,7", Config.SIZES[6].scale == 0.6 and Config.SIZES[1].scale == 0.75 and Config.SIZES[2].scale == 1 and Config.SIZES[3].scale == 1.2 and Config.SIZES[4].scale == 1.45 and Config.SIZES[5].scale == 1.7)
	check("Combat : bonus de taille défini pour les 6 tailles et croissant selon le rang", (function()
		if #Battle.SIZE_BONUS ~= #Config.SIZES then
			return false
		end
		for k = 2, #Config.SIZE_ORDER do
			if Battle.SIZE_BONUS[Config.SIZE_ORDER[k]] <= Battle.SIZE_BONUS[Config.SIZE_ORDER[k - 1]] then
				return false
			end
		end
		return true
	end)())
	check("PNJ : un pet Minuscule peut être demandé (taille < Géant), un Géant ou Colossal jamais", (function()
		local base = { p = 1, s = 6, m = 1, slot = 1 }
		local a = Npc.petAllowed(Config, base)
		base.s = 4
		local b = Npc.petAllowed(Config, base)
		base.s = 1
		local c = Npc.petAllowed(Config, base)
		return a == true and b == false and c == true
	end)())
	-- distribution des tailles sur 100 000 tirages
	T.sc = {}
	T.rnd = newRnd(4242)
	for _ = 1, T.N do
		local r = Rules.rollPet(3, 0, false, T.rnd, false)
		T.sc[r.s] = (T.sc[r.s] or 0) + 1
	end
	T.ok, T.why = true, ""
	for s, z in ipairs(Config.SIZES) do
		local p = z.weight / 100
		local obs = (T.sc[s] or 0) / T.N
		if math.abs(obs - p) > 5 * math.sqrt(p * (1 - p) / T.N) then
			T.ok, T.why = false, string.format("%s %.3f %% au lieu de %.3f %%", z.name, 100 * obs, 100 * p)
		end
	end
	check("100 000 tirages : chaque taille sort selon son poids (Minuscule 5 %, Colossal 0,5 %, < 5 sigma)" .. (T.ok and "" or " : " .. T.why), T.ok)
	check("Compteur « 1 sur N » : Colossal plus rare que Géant, Minuscule plus rare que Mini (même espèce, même mutation)", Odds.forPet(Config, 10, 5, 1) > Odds.forPet(Config, 10, 4, 1) and Odds.forPet(Config, 10, 6, 1) > Odds.forPet(Config, 10, 1, 1))

	---------------------------------------------------------------- 7. Hauteurs : plafond par espèce, monotonie
	suite("Lot B (P2-5) : hauteur des pets, plafond par espèce, monotonie")
	local H = Config.Assets.targetHeights
	T.ok, T.why, T.minRatio, T.maxH, T.minH = true, "", math.huge, 0, math.huge
	for p = 1, #Config.PETS do
		local def = Config.PETS[p]
		local cap = Config.petHeightCap(p)
		if cap > H.petHard + 1e-9 then
			T.ok, T.why = false, def.name .. " : plafond au-dessus de petHard"
		end
		local prev = 0
		for _, s in ipairs(Config.SIZE_ORDER) do
			local h = Config.petTargetHeight(def.tier, Config.SIZES[s].scale, p)
			if h <= prev + 1e-9 then
				T.ok, T.why = false, def.name .. " : hauteur non strictement croissante (" .. Config.SIZES[s].name .. ")"
			end
			if h > cap + 1e-9 then
				T.ok, T.why = false, def.name .. " " .. Config.SIZES[s].name .. string.format(" : %.2f > plafond %.2f", h, cap)
			end
			prev = h
			T.maxH = math.max(T.maxH, h)
			T.minH = math.min(T.minH, h)
		end
		local g, c = Config.petTargetHeight(def.tier, Config.SIZES[4].scale, p), Config.petTargetHeight(def.tier, Config.SIZES[5].scale, p)
		T.minRatio = math.min(T.minRatio, c / g)
		local normal = Config.petTargetHeight(def.tier, 1, p)
		local base = H.petMin + (H.petMax - H.petMin) * (def.tier - 1) / (Config.TIER_COUNT - 1)
		if math.abs(normal - base) > 1e-9 then
			T.ok, T.why = false, def.name .. " : taille Normale modifiée"
		end
		for s = 1, #Config.SIZES do
			if Config.EVOLUTION.blockedSizes[s] ~= true then
				local hEvo = Config.petTargetHeight(def.tier, Config.SIZES[s].scale, p) * Config.petEvolvedScale(p, Config.SIZES[s].scale)
				if hEvo > cap + 1e-9 then
					T.ok, T.why = false, def.name .. " forme 2 : au-dessus du plafond"
				end
			end
		end
	end
	check("91 espèces x 6 tailles : hauteur strictement croissante Minuscule -> Colossal, jamais au-dessus du plafond de l'espèce (<= 3,4 = 68 % d'un joueur), Normale inchangée, forme 2 bornée" .. (T.ok and "" or " : " .. T.why), T.ok)
	check(string.format("Géant et Colossal séparés : Colossal >= 1,08 x Géant pour toutes les espèces (min %.3f)", T.minRatio), T.minRatio >= 1.08)
	check(string.format("Petits visibles : plus petit pet = %.2f studs (>= plancher %.1f) ; plus grand = %.2f (<= %.1f)", T.minH, H.petFloor, T.maxH, H.petHard), T.minH >= H.petFloor - 1e-9 and T.minH >= 1 and T.maxH <= H.petHard + 1e-9)
	check("Une souris Colossale reste plus petite qu'un dragon Colossal (plus d'égalité au plafond)", Config.petTargetHeight(Config.PETS[idx("Souris")].tier, 1.7, idx("Souris")) < Config.petTargetHeight(Config.PETS[idx("Dragon céleste")].tier, 1.7, idx("Dragon céleste")))
	local function capOf(n) -- lot taille : plafond de l'espèce, borné par le plafond de sa rareté (courbe de forme : Config.petCeiling « shape » ; le monde applique ensuite worldK, retours Studio 4)
		return math.min(Config.PET_HEIGHT_CAP[n] or H.petHard, Config.petCeiling("shape", Config.PETS[idx(n)].tier), H.petHard)
	end
	check("Espèces larges (Dragon, Kraken, Baleine des étoiles, Minotaure) plafonnées plus bas (3,2), puis par le plafond de leur rareté (lot taille)", math.abs(Config.petHeightCap(idx("Dragon")) - capOf("Dragon")) < 1e-9 and capOf("Dragon") <= 3.2
		and math.abs(Config.petHeightCap(idx("Kraken")) - capOf("Kraken")) < 1e-9 and math.abs(Config.petHeightCap(idx("Baleine des étoiles")) - capOf("Baleine des étoiles")) < 1e-9
		and math.abs(Config.petHeightCap(idx("Minotaure")) - capOf("Minotaure")) < 1e-9 and math.abs(Config.petHeightCap(idx("Lion")) - capOf("Lion")) < 1e-9)
	check("Appel historique sans espèce : mêmes bornes (1,7 Commun Normal, 2,5 Divin Normal, <= petHard)", math.abs(Config.petTargetHeight(1, 1) - 1.7) < 1e-9 and math.abs(Config.petTargetHeight(10, 1) - 2.5) < 1e-9 and Config.petTargetHeight(10, 1.7) <= H.petHard + 1e-9)

	---------------------------------------------------------------- 8. Builder (statique)
	suite("Lot B : Builder (statique) : plafond par espèce branché, les mutations ne redimensionnent rien")
	local src = fs.readFile("roblox/src/ServerScriptService/Builder.lua")
	local a = string.find(src, "function Builder.mutateModel", 1, true)
	local b = a and string.find(src, "\nend", a, true)
	local body = (a and b) and string.sub(src, a, b) or ""
	check("Builder.mutateModel : aucune mise à l'échelle (ScaleTo, Size) : une mutation (néon, doré...) ne grandit jamais un pet", #body > 0 and not string.find(body, "ScaleTo", 1, true) and not string.find(body, ".Size", 1, true))
	check("Builder : modèle Blender ajusté à Config.petTargetHeight(rareté, échelle, ESPÈCE) ; forme 2 bornée par Config.petEvolvedScale ; pet procédural aux mêmes proportions",
		string.find(src, "Config.petWorldHeight(Config.PETS[petIdx].tier, size.scale, petIdx)", 1, true) ~= nil and string.find(src, "Config.petEvolvedScale(petIdx, size.scale)", 1, true) ~= nil
			and string.find(src, "Config.petTargetHeight(def.tier, size.scale, petIdx) / Config.petTargetHeight(def.tier, 1, petIdx)", 1, true) ~= nil)
end
