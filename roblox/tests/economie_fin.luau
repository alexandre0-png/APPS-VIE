--!nocheck
-- ÉCONOMIE ET FINALITÉ (2026-12-14) : courbe cible du propriétaire et finalité (audit/ECONOMIE_FINALITE.md).
-- 1) Configuration : Grand Index (Config.INDEX, succès « index »), Blason du Nid (prestige sans effet de jeu), œufs offerts (bienvenue Rare, « premier pic »).
-- 2) Courbe du début (joueur de référence Economy.refOpts, bestiaire RÉEL, 10 graines, 8 h) : pièces à 5 min, Rare avant le 1er Épique, 1er Épique entre
--    5 et 7 min, 2e Épique vers 20 min, Légendaire vers 1 h, Mythique en quelques heures, aucun creux > 30 min avant le Légendaire, aucun mur > x4.
-- 3) Fin de partie (5 graines, 25 jours, couveuse de collection + Blason) : Ultra Rare et Secret vers 3 jours, Divin et maison 8 pas avancés, paliers du
--    Grand Index dans leurs bandes, Blason acheté en fin de partie seulement.
-- 4) Serveur (lecture du source) : don unique et serveur-autoritaire, jamais pendant le tutoriel ; Blason gardé à la renaissance ; Index compté sur le dex serveur.
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs }. Style : pas de `+=`, pas de `continue`. Ne remplace pas un playtest Studio.
return function(env)
	local check, suite, fs, luau = env.check, env.suite, env.fs, env.luau
	local function load(path, name, environment)
		return luau.load(fs.readFile(path), { debugName = name, environment = environment })()
	end
	local color = { fromRGB = function(r, g, b)
		return { R = r / 255, G = g / 255, B = b / 255 }
	end }
	local Bestiary = load("roblox/src/ReplicatedStorage/Bestiary.lua", "Bestiary", { Color3 = color })
	-- Config chargé COMME EN JEU : le bloc du bestiaire trouve le module (les seuils du Grand Index sont calculés après lui)
	local Config = load("roblox/src/ReplicatedStorage/Config.lua", "Config", {
		Color3 = color,
		script = { Parent = { WaitForChild = function(_, n)
			return n
		end } },
		require = function(n)
			if n == "Bestiary" then
				return Bestiary
			end
			error("require inattendu : " .. tostring(n))
		end,
	})
	local Rules = load("roblox/src/ServerScriptService/Rules.lua", "Rules").new(Config)
	local Eco = load("roblox/tests/Economy.lua", "Economy")
	local H, D = 3600, 86400

	---------------------------------------------------------------- 1. Configuration
	suite("Économie et finalité : Grand Index, Blason du Nid, œufs offerts (configuration)")
	check("Config chargé avec le bestiaire réel (comme en jeu)", Config.BESTIARY == Bestiary and #Config.PETS == #Bestiary.PETS)
	local total, ev, excl = Config.indexTotal(), 0, 0
	for i, p in ipairs(Config.PETS) do
		if p.event ~= nil and Config.indexSpecies(i) then
			ev = ev + 1
		end
		if Config.EGG_PRICE[p.tier] == 0 and Config.indexSpecies(i) then
			excl = excl + 1
		end
	end
	check("Grand Index : " .. total .. " espèces, aucune espèce d'événement ni de rareté jamais vendue en pièces (Exclusif) : non pay-to-win, pas de FOMO (86 depuis que les Divins #75 / #76 sont exclusifs à leur événement)", total == 86 and ev == 0 and excl == 0 and not Config.indexSpecies(75) and not Config.indexSpecies(76))
	local a = Config.achievement("index")
	local g = Config.indexGoals()
	check("Succès « Grand Index » : stat index, 4 paliers 33 / 53 / 68 / 86 (dernier = total), croissants, récompense par Config.achReward", a ~= nil and a.stat == "index" and #a.goals == 4 and a.goals[1] == 33 and a.goals[2] == 53 and a.goals[3] == 68 and a.goals[4] == total and g[4] == total and #Config.ACH_REWARD.coins == 4)
	local dex = {}
	for i, p in ipairs(Config.PETS) do
		dex[tostring(i)] = { n = 1, b = 1 }
	end
	check("indexCount : tout le bestiaire découvert = " .. total .. " (espèces d'événement exclues) ; entrées invalides = 0 ; clés inconnues ignorées", Config.indexCount(dex) == total and Config.indexCount(nil) == 0 and Config.indexCount("x") == 0 and Config.indexCount({ ["9999"] = { n = 1 }, foo = 1 }) == 0)
	local cr = Config.upgrade("crest")
	check("Blason du Nid : amélioration plafonnée (" .. Config.CREST.max .. " niveaux), coûts croissants dès 1 000 Md, texte du panneau", cr ~= nil and cr.max == 10 and cr.cost(0) == 1e12 and cr.cost(9) > cr.cost(8) and Config.crestText(0) == "" and Config.crestText(3) == " · Blason 3" and Config.crestText(99) == " · Blason 10" and Config.crestText(0 / 0) == "")
	local up0 = { slots = 3, food = 5, inc = 2, luck = 1, crest = 0 }
	local up10 = { slots = 3, food = 5, inc = 2, luck = 1, crest = 10 }
	check("Blason du Nid sans aucun effet de jeu : capacité, revenu, durée d'éclosion, chance identiques à 0 et 10 niveaux ; aucun module de règles ne lit « crest »", Rules.capacity(up0, 4) == Rules.capacity(up10, 4)
		and fs.readFile("roblox/src/ServerScriptService/Rules.lua"):find("crest", 1, true) == nil and fs.readFile("roblox/src/ReplicatedStorage/Battle.lua"):find("crest", 1, true) == nil)
	check("Œufs offerts : bienvenue RARE (eggTier 3), « premier pic » Épique à 270 s de jeu, profil sans Épique et < 60 éclosions", Config.WELCOME.eggTier == 3 and Config.FIRST_EPIC.tier == 4 and Config.FIRST_EPIC.atPlayed == 270 and Config.FIRST_EPIC.maxHatched == 60)
	check("Prix du début : 45 / 1 000 / 4 000 / 25 000 / 2,5 M ; Mythique 460 M, Ultra Rare, Secret, Divin inchangés ; maisons 6 / 8 aux scores 4 200 / 60 000", Config.EGG_PRICE[1] == 45 and Config.EGG_PRICE[2] == 1000 and Config.EGG_PRICE[3] == 4000 and Config.EGG_PRICE[4] == 25000 and Config.EGG_PRICE[5] == 2500000 and Config.EGG_PRICE[6] == 460000000 and Config.EGG_PRICE[7] == 42933105815 and Config.EGG_PRICE[8] == 45000000000 and Config.EGG_PRICE[10] == 1080000000000 and Config.BASE_LEVELS2[8].score == 60000 and Config.BASE_LEVELS2[6].score == 4200)

	---------------------------------------------------------------- 2. Courbe du début
	suite("Économie et finalité : courbe du début (joueur de référence, bestiaire réel, 10 graines, 12 h)")
	local N = 10
	local function stats(vals, n)
		local v, missing = {}, 0
		for i = 1, n do
			local x = vals[i]
			if x == nil then
				missing = missing + 1
				x = math.huge
			end
			v[i] = x
		end
		table.sort(v)
		local h = n // 2
		return { min = v[1], med = (n % 2 == 1) and v[h + 1] or (v[h] + v[h + 1]) / 2, max = v[n], missing = missing }
	end
	local function ft(s)
		if s == nil or s == math.huge then
			return "-"
		elseif s < 3600 then
			return string.format("%dm%02d", math.floor(s / 60), math.floor(s % 60))
		elseif s < 172800 then
			return string.format("%.1fh", s / 3600)
		end
		return string.format("%.1fj", s / 86400)
	end
	local function q(st)
		return "médiane " .. ft(st.med) .. " (min " .. ft(st.min) .. ", max " .. ft(st.max) .. ")"
	end
	local runs = {}
	for seed = 1, N do
		runs[seed] = Eco.simulate(Config, Rules, 720, Eco.refOpts(Config, seed))
	end
	local function col(f)
		local v = {}
		for seed = 1, N do
			v[seed] = f(runs[seed])
		end
		return stats(v, N)
	end
	local function nth(L, tier, k)
		local tl = L.tierTimes[tier]
		return tl and tl[k] or nil
	end
	local c5 = col(function(L)
		return L.marks[300] and L.marks[300].coins
	end)
	check("Profil neuf : pièces en poche à 5 min, médiane " .. math.floor(c5.med) .. " dans 300 à 1 500 (décision EARLY_ECONOMY gardée)", c5.missing == 0 and c5.med >= 300 and c5.med <= 1500)
	local early, order = true, true
	for seed = 1, N do
		local L = runs[seed]
		local first23 = math.min(L.firstPetTier[2] or math.huge, L.firstPetTier[3] or math.huge)
		early = early and first23 <= 180
		order = order and (L.firstPetTier[3] or math.huge) < (L.firstPetTier[4] or 0)
	end
	check("Un pet Peu commun ou Rare dans les 3 premières minutes, et le Rare AVANT le 1er Épique, sur chaque graine", early and order)
	local e1, e2, e3 = col(function(L)
		return nth(L, 4, 1)
	end), col(function(L)
		return nth(L, 4, 2)
	end), col(function(L)
		return nth(L, 4, 3)
	end)
	check("1er Épique entre la 5e et la 7e minute : " .. q(e1) .. " (médiane 5 à 7 min, extrêmes 4 à 8 min)", e1.missing == 0 and e1.med >= 300 and e1.med <= 420 and e1.min >= 240 and e1.max <= 480)
	check("2e Épique vers 20 min : " .. q(e2) .. " (médiane 15 à 30 min, max 1 h) ; 3e Épique jamais avant le 2e : " .. q(e3), e2.missing == 0 and e2.med >= 900 and e2.med <= 1800 and e2.max <= 3600 and e3.med >= e2.med)
	local leg = col(function(L)
		return L.firstPetTier[5]
	end)
	check("1er Légendaire vers 1 h : " .. q(leg) .. " (médiane 45 à 80 min, extrêmes 30 min à 2 h 30)", leg.missing == 0 and leg.med >= 2700 and leg.med <= 4800 and leg.min >= 1800 and leg.max <= 9000)
	local myth = col(function(L)
		return L.firstPetTier[6]
	end)
	check("1er Mythique en quelques heures : " .. q(myth) .. " (médiane 4 à 9 h, aucune graine sans Mythique en 12 h)", myth.missing == 0 and myth.med >= 4 * H and myth.med <= 9 * H)
	-- Paliers marquants : 3 premières éclosions de chaque rareté, niveaux de maison, nouvelles espèces (Grand Index). Creux = temps entre deux paliers successifs (avant le 1er Légendaire).
	-- Mur = rapport des instants de deux paliers successifs (dès 10 min, jusqu'au 1er Mythique) : jamais plus de x4.
	local gaps, walls = {}, {}
	for seed = 1, N do
		local L = runs[seed]
		local ms = {}
		for t = 1, 10 do
			for _, x in ipairs(L.tierTimes[t] or {}) do
				ms[#ms + 1] = x
			end
		end
		for l = 2, 8 do
			if L.baseLevelAt[l] then
				ms[#ms + 1] = L.baseLevelAt[l]
			end
		end
		for _, x in pairs(L.speciesAt) do -- nouvelle espèce découverte (« Nouveau ! », entrée au Grand Index) : récompense visible
			ms[#ms + 1] = x
		end
		table.sort(ms)
		local prev, maxGap, maxWall = 0, 0, 0
		local legT, mythT = L.firstPetTier[5] or math.huge, L.firstPetTier[6] or math.huge
		for _, x in ipairs(ms) do
			if x <= legT then
				maxGap = math.max(maxGap, x - prev)
			end
			if prev >= 600 and x <= mythT then
				maxWall = math.max(maxWall, x / prev)
			end
			prev = x
		end
		gaps[seed], walls[seed] = maxGap, maxWall
	end
	local gs, ws = stats(gaps, N), stats(walls, N)
	print("    murs par graine : " .. table.concat((function()
		local o = {}
		for seed = 1, N do
			o[seed] = string.format("%.1f", walls[seed])
		end
		return o
	end)(), " "))
	check("Aucun creux sans palier avant le Légendaire : plus long creux " .. q(gs) .. " (médiane <= 30 min, max <= 40 min)", gs.med <= 1800 and gs.max <= 2400)
	check(string.format("Aucun mur brutal (dès 10 min, jusqu'au 1er Mythique) : rapport max entre deux paliers successifs médiane x%.1f, max x%.1f (<= x4)", ws.med, ws.max), ws.max <= 4)

	---------------------------------------------------------------- 3. Fin de partie
	suite("Économie et finalité : fin de partie (5 graines, 25 jours, couveuse de collection, Blason du Nid)")
	local M = 5
	local late = {}
	for seed = 1, M do
		late[seed] = Eco.simulate(Config, Rules, 25 * 24 * 60, Eco.refOpts(Config, seed, { collect = { share = 0.25 }, crest = 0.5 }))
	end
	local function lcol(f)
		local v = {}
		for seed = 1, M do
			v[seed] = f(late[seed])
		end
		return stats(v, M)
	end
	local ur, sec, div = lcol(function(L)
		return L.firstPetTier[7]
	end), lcol(function(L)
		return L.firstPetTier[8]
	end), lcol(function(L)
		return L.firstPetTier[10]
	end)
	check("Haut de gamme vers 3 jours : Ultra Rare " .. q(ur) .. " (médiane 2 à 4 j), Secret " .. q(sec) .. " (médiane 2,5 à 4,5 j, jamais avant l'Ultra Rare en médiane)", ur.missing == 0 and sec.missing == 0 and ur.med >= 2 * D and ur.med <= 4 * D and sec.med >= 2.5 * D and sec.med <= 4.5 * D and sec.med >= ur.med)
	check("Divin plus long, pas avancé : " .. q(div) .. " (médiane 10 à 19 j)", div.missing == 0 and div.med >= 10 * D and div.med <= 19 * D)
	local m7, m8 = lcol(function(L)
		return L.baseLevelAt[7]
	end), lcol(function(L)
		return L.baseLevelAt[8]
	end)
	check("Maisons : niveau 7 " .. q(m7) .. " (médiane 1 à 2,5 j), niveau 8 " .. q(m8) .. " (médiane 6 à 10 j, pas avancé)", m7.missing == 0 and m8.missing == 0 and m7.med >= D and m7.med <= 2.5 * D and m8.med >= 6 * D and m8.med <= 10 * D)
	for i, goal in ipairs(g) do
		local st = lcol(function(L)
			return L.speciesAt[goal]
		end)
		local b = Config.INDEX.targetHours[i]
		check("Grand Index palier " .. i .. " (" .. goal .. " espèces) : " .. q(st) .. " (médiane " .. ft(b[1] * H) .. " à " .. ft(b[2] * H) .. ")", st.missing == 0 and st.med >= b[1] * H and st.med <= b[2] * H)
	end
	local crestOk, crestTxt = true, {}
	for seed = 1, M do
		local L = late[seed]
		local c1 = L.crestAt and L.crestAt[1] or nil
		local lastBuy = math.max(L.firstEggTier[10] or math.huge, L.firstEggTier[8] or math.huge)
		crestOk = crestOk and c1 ~= nil and c1 >= lastBuy and (L.final.up.crest or 0) < Config.CREST.max
		crestTxt[#crestTxt + 1] = ft(c1) .. "/niv." .. tostring(L.final.up.crest)
	end
	check("Blason du Nid : acheté seulement en fin de partie (après le 1er œuf Divin), jamais au maximum en 25 jours (puits durable) : " .. table.concat(crestTxt, ", "), crestOk)

	---------------------------------------------------------------- 4. Serveur (lecture du source)
	suite("Économie et finalité : intégration serveur (lecture du source : don unique, tutoriel, renaissance, index)")
	local main = fs.readFile("roblox/src/ServerScriptService/Main.server.lua")
	local data = fs.readFile("roblox/src/ServerScriptService/Data.lua")
	local a1, a2 = main:find("function K8.firstEpic(player, s)", 1, true)
	local body = a1 and main:sub(a1, a1 + 1400) or ""
	local setDone = body:find("d.fe = 2", 1, true)
	local give = body:find("Lot7.L16.storeEgg(s, FE.tier", 1, true)
	check("Œuf « premier pic » : attend la fin du tutoriel (K8.introBusy) et atPlayed ; seulement si fe == 1 (profil neuf) ; fe = 2 posé AVANT le don ; rangé par storeEgg (jamais perdu)", a2 ~= nil and body:find("K8.introBusy(s)", 1, true) ~= nil and body:find("s.data.fe == 1", 1, true) ~= nil and setDone ~= nil and give ~= nil and setDone < give and body:find("Config.dexTopTier(d.dex) >= FE.tier", 1, true) ~= nil)
	check("fe passe à 1 seulement quand l'œuf de bienvenue est donné ; K8.firstEpic lancé après giveWelcome ; aucune action client ne le déclenche", main:find("s.data.fe = s.data.fe == 0 and 1 or s.data.fe", 1, true) ~= nil and main:find("K8.firstEpic(player, s) -- œuf", 1, true) ~= nil and main:find("actions.firstEpic", 1, true) == nil)
	check("Profil : fe assaini (0 / 1 / 2, absent = 0 : anciens profils exclus), défaut 0", data:find("d.fe = (saved.fe == 1 or saved.fe == 2) and saved.fe or 0", 1, true) ~= nil and data:find("fe = 0,", 1, true) ~= nil)
	check("Statistique index calculée sur le dex du SERVEUR (statValues) ; Blason gardé à la renaissance ; panneau mis à jour à l'achat", main:find("index = Config.indexCount(d.dex)", 1, true) ~= nil and main:find("d.up.crest = crest", 1, true) ~= nil and main:find("Config.crestText(s.data.up.crest)", 1, true) ~= nil)
end
