--!nocheck
-- Tests permanents des RETOURS 6 (2026-12-17) : monnaies sans usage retirées (parchemins `scrolls`, plumes du calendrier `plumes`, jetons de combat
-- `fightTokens`). 1) aucune source ne les donne plus (calendrier, passe de combat, boss, couveuse) et leurs valeurs sont remplacées (minutes de revenu,
-- effet « XP ×2 ») ; 2) conversion PURE des soldes sauvegardés (LegacyCurrency) sur d'anciens profils : taux fixe, bornes, valeurs corrompues,
-- idempotence ; 3) de bout en bout (vrai Main.server.lua, runtime factice) : un ancien profil chargé reçoit ses pièces UNE fois, l'annonce est faite,
-- le profil sauvegardé ne contient plus les champs, un second chargement ne crédite rien. Les plumes dorées de l'énigme, les plumes d'événement et les jetons
-- du Corbeau ne sont pas touchés (vérifié). Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime }
-- (tests/run.luau ou tests/run_monnaies_mortes.py). Style : pas de `+=`, pas de `continue`. Ne remplace pas un playtest Studio.
return function(env)
	local check, suite, luau, fs, newRuntime = env.check, env.suite, env.luau, env.fs, env.newRuntime
	local T = {}
	local color = {
		fromRGB = function(r, g, b)
			return { R = r / 255, G = g / 255, B = b / 255 }
		end,
	}
	local function load(path, name, environment)
		return luau.load(fs.readFile(path), { debugName = name, environment = environment })()
	end
	local Config = load("roblox/src/ReplicatedStorage/Config.lua", "Config", { Color3 = color })
	local LC = load("roblox/src/ReplicatedStorage/LegacyCurrency.lua", "LegacyCurrency")
	local Cal = load("roblox/src/ReplicatedStorage/Calendar.lua", "Calendar")
	local SD = load("roblox/src/ReplicatedStorage/SeasonData.lua", "SeasonData")
	local AD = load("roblox/src/ReplicatedStorage/ActivitiesData.lua", "ActivitiesData")
	local AR = load("roblox/src/ReplicatedStorage/ActivitiesRules.lua", "ActivitiesRules")
	local DC = Config.DEAD_CURRENCY
	local DEAD = { scrolls = true, plumes = true, tokens = true, fightTokens = true }

	---------------------------------------------------------------- 1. Plus aucune source
	suite("Retours 6 : parchemins, plumes du calendrier et jetons de combat ne sont plus donnés")
	T.calBad, T.calCoins = {}, 0
	for d, r in ipairs(Config.CALENDAR.rewards) do
		for k in pairs(r) do
			if DEAD[k] then
				T.calBad[#T.calBad + 1] = "jour " .. d .. " : " .. k
			end
		end
		T.calCoins = T.calCoins + (r.c or 0)
	end
	check(
		"Calendrier : aucune des 30 cartes ne contient de parchemin, plume ou jeton" .. (#T.calBad > 0 and (" (" .. table.concat(T.calBad, ", ") .. ")") or ""),
		#T.calBad == 0 and #Config.CALENDAR.rewards == 30
	)
	-- ancien total : 487 min de revenu + (26 parchemins + 20 plumes + 13 jetons) x 5 min = 782 min (conversion documentée, Config.DEAD_CURRENCY.calMinPerUnit)
	check("Calendrier : la valeur retirée est versée en minutes de revenu (5 min par unité : 487 + 59 x 5 = 782 min sur le cycle)", DC.calMinPerUnit == 5 and T.calCoins == 782)
	check(
		"Calendrier : Calendar.plan ne renvoie plus de parchemin, plume ni jeton ; texte des cartes sans 📜 / 🪶 / ⚔️",
		(function()
			for d = 1, 30 do
				local p = Cal.plan(Config, d, 0.5, 10)
				local txt = Cal.rewardText(Config, d)
				if p.scrolls ~= nil or p.plumes ~= nil or p.tokens ~= nil or txt:find("📜", 1, true) or txt:find("🪶", 1, true) or txt:find("⚔", 1, true) then
					return false
				end
			end
			return true
		end)()
	)
	check("Calendrier : plus de plafonds de ces monnaies dans Config.CALENDAR", Config.CALENDAR.caps == nil)
	T.seaBad = {}
	for _, track in ipairs({ { "gratuite", SD.FREE }, { "premium", SD.PREMIUM_TRACK } }) do
		for t, list in pairs(track[2]) do
			for _, e in ipairs(list) do
				if e.k == "token" or e.k == "scroll" then
					T.seaBad[#T.seaBad + 1] = track[1] .. " " .. t
				end
			end
		end
	end
	check("Passe de combat : aucun palier ne donne de jeton ni de parchemin" .. (#T.seaBad > 0 and (" (" .. table.concat(T.seaBad, ", ") .. ")") or ""), #T.seaBad == 0)
	check(
		"Passe de combat : remplacés par 10 min de revenu par unité (gratuit 3 = 10 min, 25 = 80 min ; premium 29 = 50 min)",
		DC.seasonMinPerUnit == 10 and SD.FREE[3][1].k == "coins" and SD.FREE[3][1].v == 10 and SD.FREE[25][1].v == 80 and #SD.FREE[25] == 1 and SD.PREMIUM_TRACK[29][1].v == 50
	)
	T.rw = AR.bossReward(AD, AD.BOSS.hpPerPlayer, 40, true, 100)
	T.rf = AR.bossReward(AD, AD.BOSS.hpPerPlayer, 40, false, 100)
	check(
		"Boss vaincu : effet « XP ×2 » (10 min) au lieu du parchemin ; pièces inchangées (12 000 à 100/s) ; échec : rien de plus",
		T.rw.scrolls == nil and T.rw.xp2 == 600 and T.rw.coins == 12000 and T.rf.xp2 == 0 and AD.BOSS.scrolls == nil
	)
	check(
		"Couveuse : effet « XP ×2 » (5 min) au lieu du parchemin ; texte exact « XP ×2 pendant 5 min »",
		AD.INCUBATOR.scrolls == nil and AD.INCUBATOR.xp2 == 300 and AR.rewardText({ xp2 = AD.INCUBATOR.xp2 }) == "XP ×2 pendant 5 min"
	)
	check("Budget des activités inchangé : au plus 22 min de revenu par jour en pièces", AR.maxCoinMinutesPerDay(AD) == 22)
	-- sources du serveur : plus aucune écriture de ces soldes (grep des sources)
	T.srcBad = {}
	for _, path in ipairs({
		"roblox/src/ServerScriptService/Main.server.lua",
		"roblox/src/ServerScriptService/Activities.lua",
		"roblox/src/ServerScriptService/Data.lua",
		"roblox/src/StarterPlayerScripts/Client.client.lua",
	}) do
		local src = fs.readFile(path)
		for _, pat in ipairs({ "d%.scrolls", "d%.plumes", "d%.fightTokens", "data%.scrolls", "data%.plumes", "cal%.ftokens", "cal%.scrolls", "cal%.plumes", "CALENDAR%.caps", "CAL%.caps", "CalBag" }) do
			if src:find(pat) then
				T.srcBad[#T.srcBad + 1] = path:match("[^/]+$") .. " : " .. pat:gsub("%%", "")
			end
		end
	end
	check(
		"Sources : plus aucune écriture ni affichage de ces soldes (serveur, client : sac du calendrier retiré)" .. (#T.srcBad > 0 and (" (" .. table.concat(T.srcBad, ", ") .. ")") or ""),
		#T.srcBad == 0
	)
	T.main = fs.readFile("roblox/src/ServerScriptService/Main.server.lua")
	check(
		"Monnaies avec usage conservées : plumes d'événement (Œuf Exclusif), jetons du Corbeau, plumes dorées de l'énigme",
		Config.PLUMES ~= nil
			and Config.PLUMES.exclusiveCost > 0
			and T.main:find("Config.PLUMES.exclusiveCost", 1, true) ~= nil
			and T.main:find("tokens.remoteSteal", 1, true) ~= nil
			and fs.readFile("roblox/src/ServerScriptService/HenQuest.lua"):find("placeFeathers", 1, true) ~= nil
	)

	---------------------------------------------------------------- 2. Conversion pure
	suite("Retours 6 : conversion des soldes sauvegardés en pièces (LegacyCurrency, taux fixe)")
	check(
		"Taux fixes documentés : 100 pièces par parchemin, 100 par plume, 200 par jeton ; version 1",
		DC.ver == 1 and DC.migrate.scrolls == 100 and DC.migrate.plumes == 100 and DC.migrate.fightTokens == 200
	)
	T.p1 = { ver = 14, coins = 5000, scrolls = 12, plumes = 7, fightTokens = 4 }
	T.d1 = { coins = 5000 }
	T.g1 = LC.migrate(Config, T.p1, T.d1)
	check(
		"Ancien profil (12 parchemins, 7 plumes, 4 jetons) : 1 200 + 700 + 800 = 2 700 pièces créditées, annonce en attente, version posée",
		T.g1 == 2700 and T.d1.coins == 7700 and T.d1.lcN == 2700 and T.d1.lcv == 1
	)
	T.d2 = { coins = 7700 }
	T.g2 = LC.migrate(Config, { ver = 14, coins = 7700, lcv = 1, lcN = 0 }, T.d2)
	check("Profil déjà converti (champs absents) : rien de plus (idempotent)", T.g2 == 0 and T.d2.coins == 7700 and T.d2.lcN == 0 and T.d2.lcv == 1)
	T.d3 = { coins = 10 }
	T.g3 = LC.migrate(Config, { scrolls = -5, plumes = 1e12, fightTokens = "x" }, T.d3)
	check("Valeurs corrompues : négatif = 0, énorme = ancien plafond (9 999 plumes), texte = 0", T.g3 == 9999 * 100 and T.d3.coins == 10 + 999900)
	T.d4 = { coins = 3 }
	T.g4 = LC.migrate(Config, { scrolls = 0 / 0, plumes = math.huge, fightTokens = 2.9 }, T.d4)
	check("NaN et infini ignorés ; 2,9 jetons = 2 (arrondi inférieur)", T.g4 == 400 and T.d4.coins == 403)
	T.d5 = { coins = 0 }
	T.g5 = LC.migrate(Config, nil, T.d5)
	check("Profil absent (nouveau joueur) : rien à convertir, aucune erreur", T.g5 == 0 and T.d5.coins == 0 and T.d5.lcv == 1)
	T.d6 = { coins = 1 }
	LC.migrate(Config, { scrolls = 1, lcN = 500 }, T.d6)
	check("Annonce pas encore faite (lcN = 500) : cumulée avec la nouvelle conversion", T.d6.lcN == 600 and T.d6.coins == 101)
	check("Texte de l'annonce : montant en pièces, monnaies nommées", LC.notice(2700, Config.fmt):find("pièces", 1, true) ~= nil and LC.notice(2700, Config.fmt):find("Parchemins", 1, true) ~= nil)

	---------------------------------------------------------------- 3. De bout en bout
	suite("Retours 6 : ancien profil chargé par le vrai serveur (runtime factice)")
	local RT = newRuntime and newRuntime({ fs = fs, luau = luau, placeId = Config.Game.Places.game }) or nil
	if not RT then
		check("Runtime factice disponible", false)
		return
	end
	local main = RT.buildTree("roblox/src", false)
	RT.task.spawn(function()
		RT.runScript(main)
	end)
	RT.step(1)
	local ds = RT.dataStores["ChipeOeufs_v1"]
	local function save(uid, v)
		ds.data["P_" .. uid] = { v = v, t = 1700000000 + RT.now - 5000 }
	end
	local function notified(p, frag)
		local n = 0
		for _, f in ipairs(RT.fired) do
			if f[1] == "Notify" and f[2] == p and type(f[3]) == "string" and f[3]:find(frag, 1, true) then
				n = n + 1
			end
		end
		return n
	end
	save(9601, { ver = 14, coins = 5000, played = 700, hatched = 3, scrolls = 12, plumes = 7, fightTokens = 4 })
	T.p = RT.addPlayer("Mortes", 9601, { from = "hub", partyId = "R6", size = 1, late = false })
	RT.step(3)
	T.announced = notified(T.p, "convertis en")
	RT.removePlayer(T.p)
	RT.step(2)
	T.r = ds.data["P_9601"] and ds.data["P_9601"].v
	check(
		"Profil sauvegardé : pièces + 2 700, champs retirés, version de conversion 1, annonce faite une fois (lcN remis à 0)" .. (#RT.errors == 0 and "" or " : " .. tostring(RT.errors[1])),
		T.r ~= nil
			and T.r.coins >= 7700
			and T.r.coins < 7700 + 500
			and T.r.scrolls == nil
			and T.r.plumes == nil
			and T.r.fightTokens == nil
			and T.r.lcv == 1
			and T.r.lcN == 0
			and T.announced == 1
			and #RT.errors == 0
	)
	T.c1 = T.r and T.r.coins or 0
	T.p2 = RT.addPlayer("Mortes", 9601, { from = "hub", partyId = "R6", size = 1, late = false })
	RT.step(3)
	T.announced2 = notified(T.p2, "convertis en")
	RT.removePlayer(T.p2)
	RT.step(2)
	T.r2 = ds.data["P_9601"] and ds.data["P_9601"].v
	check("Second chargement : aucune nouvelle conversion ni annonce (pièces < avant + 500 de jeu)", T.r2 ~= nil and T.r2.coins < T.c1 + 500 and T.announced2 == 0 and #RT.errors == 0)
end
