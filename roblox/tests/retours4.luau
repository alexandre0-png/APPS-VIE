--!nocheck
-- Tests permanents des RETOURS STUDIO 4 (2026-12-17) : combats lisibles et non bloquants, récompenses proportionnées, arène, éclosion des grandes raretés,
-- gardiens moins prévisibles. 1) règle unique des récompenses (secondes de revenu, plancher, plafond ; plus aucun montant fixe démesuré) ; 2) menu
-- « Choisis ton combat » (cartes pures, disposition téléphone) ; 3) animations jamais bloquantes (« Passer » dès le 1er combat, intro passable d'un
-- toucher, entrées jamais retenues par une animation : test au runtime factice) ; 4) arène (ambiance par type, gradins et bannières sous le plafond de
-- 220 instances) ; 5) révélation progressive des grandes raretés (2 à 5 s avant la carte, passable) ; 6) gardiens (personnalité bornée, recherche prédite).
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime } (tests/run.luau ou tests/run_retours4.py).
-- Style : pas de `+=`, pas de `continue`, pas de math.random, état partagé dans la table T. Ne remplace pas un playtest Studio (aucun rendu vu ici).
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
	local Battle = load("roblox/src/ReplicatedStorage/Battle.lua", "Battle")
	local L = load("roblox/src/ReplicatedStorage/BattleLayout.lua", "BattleLayout")
	local IntroPlan = load("roblox/src/ReplicatedStorage/IntroPlan.lua", "IntroPlan")
	local Castle = load("roblox/src/ReplicatedStorage/Castle.lua", "Castle")
	local BR = load("roblox/src/ReplicatedStorage/BattleRewards.lua", "BattleRewards")
	local H3 = load("roblox/src/ReplicatedStorage/Hatch3DPlan.lua", "Hatch3DPlan")
	local GAI = load("roblox/src/ReplicatedStorage/GuardAI.lua", "GuardAI")
	local function near(a, b, eps)
		return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 1e-6)
	end

	---------------------------------------------------------------- 1. Récompenses : règle unique
	suite("Retours Studio 4 : règle unique des récompenses en pièces (secondes de revenu, plancher, plafond)")
	local RR = Config.REWARD_RULE
	check("Règle : plancher 1 pièce par seconde d'effort, plafond 90 min de revenu, plafond dur", RR.floorRate == 1 and RR.maxSeconds == 5400 and RR.cap >= 1e12)
	check("rewardCoins : proportionnel au revenu, plancher à revenu nul, plafonné, entrées invalides sûres",
		Config.rewardCoins(600, 1000) == 600000 and Config.rewardCoins(600, 0) == 600 and Config.rewardCoins(1e9, 10) == 54000
			and Config.rewardCoins(0 / 0, 5) == 0 and Config.rewardCoins(60, -3) == 60 and Config.rewardCoins(60, math.huge) == 60 and Config.rewardCoins(60, 1e30) == math.floor(RR.cap))
	-- aucune source ne garde de montant fixe supérieur à son effort x floorRate (chapitres, succès, secrets, château, saisons PvP)
	T.bad = {}
	for i, c in ipairs(Config.STORY) do
		if c.mins > 0 and c.coins > c.mins * 60 * RR.floorRate then
			T.bad[#T.bad + 1] = "chapitre " .. i
		end
	end
	for k, mins in ipairs(Config.ACH_REWARD.mins) do
		if Config.ACH_REWARD.coins[k] > mins * 60 * RR.floorRate then
			T.bad[#T.bad + 1] = "succès " .. k
		end
	end
	for _, sct in ipairs(Config.SECRETS) do
		if sct.minCoins > sct.mins * 60 * RR.floorRate then
			T.bad[#T.bad + 1] = "secret " .. sct.id
		end
	end
	for _, list in ipairs({ Config.PVP.rewards, Config.LEAGUE_SEASON.rewards }) do
		for _, r in ipairs(list) do
			if (r.coins or 0) > 0 then
				T.bad[#T.bad + 1] = "saison " .. r.trophies .. " (pièces fixes)"
			end
		end
	end
	check("Aucun plancher fixe au-delà de l'effort (chapitres 5-12, succès, secrets, saisons) : " .. (#T.bad == 0 and "aucun" or table.concat(T.bad, ", ")), #T.bad == 0)
	check("« Chipeur confirmé » : plus 25 000 pièces fixes (plancher 900 = 15 min x 1), revenu de 15 min sinon",
		Config.storyReward(Config.STORY[9], 0) == 900 and Config.storyReward(Config.STORY[9], 100) == 90000)
	check("Saisons PvP : pièces en minutes de revenu (10 / 20 / 45 / 90 min), palier 1500 inchangé (œuf Mythique, potion, 0 pièce)",
		Config.pvpSeasonReward(300).mins == 20 and Config.seasonCoins(Config.pvpSeasonReward(300), 50) == 60000 and Config.seasonCoins(Config.pvpSeasonReward(1000), 0) == 5400
			and Config.LEAGUE_SEASON.rewards[5].coins == 0 and Config.LEAGUE_SEASON.rewards[5].eggName == "Mythique" and Config.seasonCoins(Config.LEAGUE_SEASON.rewards[5], 1e6) == 0)
	check("Ancien format { coins } encore lu (profil ou module plus ancien) ; nil -> 0", Config.seasonCoins({ coins = 77 }, 5) == 77 and Config.seasonCoins(nil, 5) == 0)
	check("Château : 10 min de revenu (15 min en temps rapide), plancher 1 pièce/s (plus 5 000 fixes)",
		Castle.reward(400, 0, 0).coins == 600 and Castle.reward(120, 0, 0).coins == 900 and Castle.reward(400, 100, 0).coins == 60000 and Castle.reward(120, 100, 0).coins == 90000)
	check("Succès : plancher = minutes x 60 (60 / 300 / 1 200 / 3 600), proportionnel ensuite", Config.achReward(4, 0) == 3600 and Config.achReward(3, 1000) == 1200000)
	-- égalité par effort : à revenu donné, chaque source paie entre 0,4 et 2 fois ses secondes d'effort déclarées (aucune source qui écrase les autres)
	T.inc = 250
	T.ratios = {
		{ "histoire ch.9 (15 min)", Config.storyReward(Config.STORY[9], T.inc) / (15 * 60 * T.inc) },
		{ "succès palier 3 (20 min)", Config.achReward(3, T.inc) / (20 * 60 * T.inc) },
		{ "secret cœur de lave (8 min)", Config.secretReward(Config.secret("coeur"), T.inc) / (8 * 60 * T.inc) },
		{ "château (10 min)", Castle.reward(400, T.inc, 0).coins / (600 * T.inc) },
		{ "saison 600 trophées (45 min)", Config.seasonCoins(Config.pvpSeasonReward(600), T.inc) / (45 * 60 * T.inc) },
		{ "énigme (10 min)", Config.puzzleCoins(T.inc) / (10 * 60 * T.inc) },
	}
	T.okRatio = true
	for _, r in ipairs(T.ratios) do
		if r[2] < 0.4 or r[2] > 2 then
			T.okRatio = false
			print("    hors bornes : " .. r[1] .. " = " .. r[2])
		end
	end
	check("À revenu égal, chaque source paie ses secondes d'effort (rapport 0,4 à 2)", T.okRatio)

	---------------------------------------------------------------- 2. Menu des combats
	suite("Retours Studio 4 : menu « Choisis ton combat » (cartes, difficulté, récompense, disposition téléphone)")
	T.menu = L.fightMenu({ Config = Config, Battle = Battle, Rewards = BR, fmt = Config.fmt, best = 9, floor = 10, income = 100, teamPower = 50,
		fightsLeft = 5, repeatsLeft = 3, pvp = { trophies = 250, fightsLeft = 4, hasDefense = true } })
	T.tw, T.pv = T.menu[1], T.menu[2]
	check("Deux cartes : tour à l'étage choisi (boss 10) et classé", #T.menu == 2 and T.tw.id == "tower" and T.tw.floor == 10 and string.find(T.tw.title, "boss", 1, true) ~= nil and T.pv.id == "pvp")
	check("Carte de tour : adversaire nommé avec sa rareté, difficulté et IA, puissance conseillée, récompense (pièces + œuf garanti au boss)",
		string.find(T.tw.foe, Config.TOWER.bosses[10], 1, true) ~= nil and T.tw.difficulty.label ~= nil and string.find(T.tw.ai, "IA", 1, true) == 1
			and string.find(T.tw.recommend, "Puissance conseillée", 1, true) ~= nil and string.find(T.tw.reward, "pièces", 1, true) ~= nil and string.find(T.tw.reward, "œuf garanti", 1, true) ~= nil and T.tw.enabled)
	check("Carte classée : trophées, prochain palier de saison en pièces (minutes de revenu), active avec une défense", string.find(T.pv.title, "250", 1, true) ~= nil and string.find(T.pv.reward, "300", 1, true) ~= nil and T.pv.enabled)
	T.m2 = L.fightMenu({ Config = Config, Battle = Battle, best = 0, floor = 99, pvp = { hasDefense = false } })
	check("Étage borné au meilleur + 1, classé indisponible sans défense (raison affichée), sans module de récompense : aucune erreur",
		T.m2[1].floor == 1 and T.m2[1].canPrev == false and T.m2[1].canNext == false and T.m2[2].enabled == false and string.find(T.m2[2].note, "défense", 1, true) ~= nil)
	check("Entrées absurdes : liste vide, jamais d'erreur", #L.fightMenu(nil) == 0 and #L.fightMenu({ Config = {} }) == 0)
	check("Difficulté lisible : facile / équilibré / difficile / très difficile selon la puissance, l'IA forte durcit",
		L.difficulty(200, 100, 0).key == "easy" and L.difficulty(100, 100, 0).key == "fair" and L.difficulty(80, 100, 0).key == "hard" and L.difficulty(10, 100, 0).key == "extreme"
			and L.difficulty(100, 100, 1).key == "hard" and L.aiLabel(0) == "IA novice" and L.aiLabel(0.9) == "IA experte")
	T.phone, T.wide = L.menuRects(300, 400, 2), L.menuRects(500, 300, 2)
	check("Téléphone : 1 colonne, cartes sans chevauchement, bouton >= 44 px ; écran large : 2 colonnes",
		T.phone.cols == 1 and T.phone.cards[2].y >= T.phone.cards[1].y + T.phone.cards[1].h and T.phone.button.h >= 44 and T.wide.cols == 2 and T.wide.cards[2].x > 0 and T.phone.cards[1].w <= 300)

	---------------------------------------------------------------- 3. Animations jamais bloquantes
	suite("Retours Studio 4 : animations jamais bloquantes (« Passer » toujours, intro passable d'un toucher, entrées libres)")
	check("« Passer » proposé dès le 1er combat", L.skipAvailable(0) == true and L.skipAvailable(nil) == true)
	check("Intro passable d'un toucher après 0,3 s au plus", IntroPlan.SKIP_AFTER <= 0.3 and IntroPlan.plan({}).skipAfter <= 0.3)
	check("Entrées : jamais retenues par une animation (seuls l'écran de fin et l'intro non passable bloquent)",
		L.inputOpen({ busyUntil = 99, now = 1 }) == true and L.inputOpen({ dimmed = true }) == false and L.inputOpen({ introUntil = 2, now = 1 }) == false and L.inputOpen(nil) == true
			and L.INPUT_BLOCK_MAX <= 1)
	-- runtime factice : une scène réelle, des tours enchaînés ; à chaque instant après la fin d'un coup, « Attaque » envoie l'intention (aucun état inactif > 1 s)
	local RT = newRuntime and newRuntime({ fs = fs, luau = luau, placeId = 0 }) or nil
	if RT then
		local env2 = {}
		for k, v in pairs(RT.env) do
			env2[k] = v
		end
		local BattleScene = luau.load(fs.readFile("roblox/src/StarterPlayerScripts/BattleScene.lua"), { debugName = "BattleScene", environment = env2 })()
		local BattleUi = luau.load(fs.readFile("roblox/src/StarterPlayerScripts/BattleUi.lua"), { debugName = "BattleUi", environment = env2 })()
		local gui = RT.instance("ScreenGui", "gui")
		gui.Enabled = true
		T.fired = {}
		local st = Battle.new(4242, Battle.towerTeam(Config, 6), Battle.towerTeam(Config, 6))
		local sc, err = BattleScene.create({
			gui = gui, Config = Config, Battle = Battle, Layout = L, player = { DisplayName = "Moi", UserId = 1 }, payload = {}, view = Battle.view(st), foeName = "Rival", floor = 6,
			reduced = false, canSkip = L.skipAvailable(0),
			specialState = function(u)
				return BattleUi.specialState(Config, Battle, u)
			end,
			fire = function(a, arg)
				T.fired[#T.fired + 1] = { a, arg, RT.now }
			end,
			sound = function() end,
		})
		check("Scène construite (" .. tostring(err) .. ")", sc ~= nil)
		if sc then
			local function find(name)
				for _, d in ipairs(gui:GetDescendants()) do
					if d.Name == name then
						return d
					end
				end
				return nil
			end
			check("Bouton « Passer » visible dès le premier combat", find("Skip") ~= nil and find("Skip").Visible == true)
			T.blockedMax, T.sent, T.tries, T.turns = 0, 0, 0, 0
			while not st.over and T.turns < 25 do
				T.turns = T.turns + 1
				local ev = Battle.turn(st, Battle.aiAction(st, 1))
				local d = sc.cues(ev)
				sc.update(Battle.view(st), { delay = d })
				-- on appuie à différents instants pendant / après les coups : chaque appui doit partir aussitôt
				for _, at in ipairs({ 0.05, 0.4, 0.9 }) do
					RT.step(at > 0.05 and 0.35 or 0.05)
					local before = #T.fired
					T.tries = T.tries + 1
					RT.fire(find("Attack"), "Activated")
					if #T.fired > before then
						T.sent = T.sent + 1
					end
				end
			end
			check("Pendant et après chaque coup, « Attaque » envoie l'intention immédiatement (" .. T.sent .. "/" .. T.tries .. ", aucun état inactif)", T.tries > 10 and T.sent == T.tries)
			-- un nouveau tour termine les animations du précédent : busyUntil ne s'accumule jamais
			sc.cues({ { t = "hit", side = 1, dmg = 5, mul = 1, p = 1, hp = 40 }, { t = "hit", side = 2, dmg = 5, mul = 1, p = 1, hp = 40 } })
			T.b1 = sc.busyUntil()
			RT.step(0.1)
			sc.cues({ { t = "hit", side = 1, dmg = 5, mul = 1, p = 1, hp = 30 } })
			check("Nouveau tour pendant les animations : l'ancien est terminé, la fin visible ne s'accumule pas", sc.busyUntil() - RT.now <= L.HIT_SECONDS + 0.05 and sc.busyUntil() <= T.b1 + 0.2)
			sc.destroy()
		end
	end

	---------------------------------------------------------------- 4. Arène
	suite("Retours Studio 4 : arène (ambiance par type adverse, gradins, bannières, plafond de 220)")
	T.amb = L.ambience("grass", "Feu")
	T.base = L.palette("grass")
	check("Ambiance : ciel teinté par le type adverse, sol inchangé (repère du mode), bannière à la couleur du type ; type inconnu : palette d'origine",
		T.amb.ground == T.base.ground and T.amb.skyTop[1] > T.base.skyTop[1] and T.amb.banner == L.TYPE_COLOR.Feu and L.ambience("sand", "?").skyTop == L.palette("sand").skyTop)
	T.ok = true
	for n1 = 1, 6 do
		for _, red in ipairs({ false, true }) do
			local p = L.plan({ units1 = n1, units2 = 7 - n1, reduced = red })
			if p.estimate > L.MAX_INSTANCES - 20 or (n1 <= 3 and 7 - n1 <= 4 and p.stands < 1) or p.banners > p.stands then
				T.ok = false
			end
		end
	end
	check("Gradins et bannières comptés dans le plafond, ajoutés en dernier (estimation <= 200, gradins présents pour des équipes de 3, mobile allégé)", T.ok and L.plan({ reduced = true }).stands < L.plan({}).stands)
	T.ss = L.standSpots(5)
	check("Gradins en arc derrière l'arène, déterministes et bornés (0 à 8)", #T.ss == 5 and T.ss[1].z < 0 and #L.standSpots(99) == 8 and #L.standSpots(nil) == 0 and L.standSpots(5)[3].x == T.ss[3].x)

	---------------------------------------------------------------- 5. Éclosion des grandes raretés
	suite("Retours Studio 4 : révélation progressive des grandes raretés (2 à 5 s, passable)")
	T.hOk = true
	for r = 1, 10 do
		local p = H3.plan(r, { mode = "normal" })
		local has = p.showcase ~= nil
		if has ~= (r >= H3.SHOWCASE_FROM) then
			T.hOk = false
		end
		if r >= H3.SHOWCASE_FROM and (p.t.card < 2 or p.t.card > 5) then
			T.hOk = false
		end
	end
	check("Légendaire et au-delà : silhouette puis lumière, carte entre 2 et 5 s ; en dessous : inchangé", T.hOk)
	T.p10 = H3.plan(10, { mode = "normal" })
	check("Lumière progressive : 0 à la sortie, 1 à la carte, croissante", H3.showcaseAt(T.p10, T.p10.showcase.from) == 0 and H3.showcaseAt(T.p10, T.p10.t.card) == 1
		and H3.showcaseAt(T.p10, T.p10.showcase.from + 0.2) < H3.showcaseAt(T.p10, T.p10.showcase.from + 0.5) and H3.showcaseAt(H3.plan(3), 1) == nil)
	check("Passable : un toucher avant la carte saute à la révélation puis à la carte (pet pleinement éclairé)", H3.skipTo(T.p10, 1) == T.p10.t.reveal and H3.skipTo(T.p10, T.p10.t.reveal + 0.01) == T.p10.t.card)
	check("File d'éclosions (versions courte et éclair) : pas de révélation lente", H3.plan(10, { mode = "fast" }).showcase == nil and H3.plan(10, { mode = "burst" }).showcase == nil)

	---------------------------------------------------------------- 6. Gardiens
	suite("Retours Studio 4 : gardiens moins prévisibles, jamais injustes")
	T.gOk, T.diff = true, false
	for i = 1, 30 do
		local p = GAI.personality(i, 1 + i % 3)
		if p.lead < 0.75 or p.lead > 1.25 or p.sweep < 2.4 or p.sweep > 3.6 or p.speed ~= nil then
			T.gOk = false
		end
		if math.abs(p.lead - GAI.personality(1, 2).lead) > 0.05 then
			T.diff = true
		end
	end
	check("Personnalité bornée (avance x0,75 à x1,25, regard 2,4 à 3,6 s), aucune vitesse ni dégât en plus, gardiens différents entre eux", T.gOk and T.diff and GAI.personality(4, 2).lead == GAI.personality(4, 2).lead)
	T.sx, T.sz = GAI.searchGoal(10, 0, 10, 0, 1, 0, 0, 100)
	T.cx, T.cz = GAI.searchGoal(10, 0, 100, 0, 9, 0, 0, 30)
	check("Recherche prédite : dernière position + vitesse vue x horizon (borné à 2 s), toujours dans le territoire", near(T.sx, 20) and near(T.sz, 0) and near(T.cx, 30) and near(T.cz, 0))
end
