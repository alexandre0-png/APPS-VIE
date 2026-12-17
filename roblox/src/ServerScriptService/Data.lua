-- ModuleScript : ServerScriptService/Data
-- Sauvegarde DataStore avec VERROU DE SESSION (un joueur ne peut pas être chargé sur 2 serveurs à la fois :
-- empêche les pertes et duplications quand on change de serveur vite) + classement global.
-- Les emplacements vides valent `false` (un tableau JSON ne supporte pas les trous).
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))
local Raven = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Raven")) -- règles pures du Corbeau (clés du journal RavenLog)
local Calendar = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Calendar")) -- lot 9b : règles pures du calendrier (assainissement du champ cal)
local Npc = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Npc")) -- lot 15 : assainissement du champ npc
local Rewards = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Rewards")) -- lot 15 : grace, weekly, event, eggBag
local BattleRewards = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("BattleRewards")) -- lot 12 B : assainissement de battle.pendingPick et de boosts
local PetXp = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("PetXp")) -- lot 12 B : assainissement de trainer (et de slot.x, déjà fait plus bas)
local SeasonMod = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Season")).new(Config, require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("SeasonData"))) -- lot 16 : migration du passe de combat
local OnbMod = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Onboarding")).new(Config.ONBOARDING) -- lot 17 : onboarding (champ onb)
local Ranked = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Ranked")) -- lot 14 : assainissement de battle.live
local EggChoice = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("EggChoice")) -- lot 18 : sélections d'œufs garantis (eggSel)
local Evolution = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Evolution")) -- idée 2 : forme des pets (slot.f) et compteur evo
local Diag = require(script.Parent:WaitForChild("Diag"))
local ShowcaseMod = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Showcase")).new(Config) -- idée 3 : assainissement du champ showcase
local Heist = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Heist")) -- mission vol/gardiens : champ heist (délais par territoire, œufs Légendaire du Château du jour)
local Security = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Security")) -- mission Monde : modules de sécurité de la base achetés en pièces (champ sec)
local Defense = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Defense")) -- lot 22 : protections de base achetables (champ prot)
local HatchFloor = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("HatchFloor")) -- éclosion 3D : plancher d'animation (champ hf)
local ZoneIntro = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("ZoneIntro")) -- mission vol/gardiens : identifiants des cinématiques de zone (d.cine)
local TradeMod = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Trade")) -- lot 21 : compteurs des échanges entre joueurs (champ trade)
local LegacyCurrency = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("LegacyCurrency")) -- retours 6 : conversion des monnaies retirées
local Act = { R = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("ActivitiesRules")), D = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("ActivitiesData")), DailyDex = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("DailyDex")) } -- lot 23 : activités (champ act : compteurs du jour, œuf de la couveuse)
-- Avertissement court « [Module] message » sans spam (Shared/LogLine, fenêtre partagée par tout le serveur) ; non bloquant (FindFirstChild) ;
-- repli : warn brut au même format si le module est introuvable (tests hors Roblox).
local logLine = nil
local function logWarn(tag, msg)
	if not logLine then
		local ok, m = pcall(function()
			return require(game:GetService("ReplicatedStorage"):FindFirstChild("Shared"):FindFirstChild("LogLine"))
		end)
		logLine = (ok and type(m) == "table" and type(m.warn) == "function") and m or nil
	end
	if logLine then
		logLine.warn(tag, msg)
	else
		warn("[" .. tostring(tag) .. "] " .. tostring(msg))
	end
end

local STORE_NAME = "ChipeOeufs_v1"
local CASTLE_NAME = "ChipeOeufs_Castle_v1"
local BOARD_NAME = "ChipeOeufs_Board_v1"
local SLOT_COUNT = 20 -- v10 : 4 de base + 8 améliorations + 4 de maison + 4 du pass (Config.SLOTS_MAX)
local LOCK_TTL = 120 -- un verrou plus vieux que ça est considéré comme abandonné (crash serveur)
local SAVE_RETRIES = 3

-- Version du schéma des données sauvegardées. À incrémenter à chaque changement de structure, avec une étape dans migrate().
-- v1 : première version (sans champ ver). v2 : + equip, quests, qday, receipts, luckUntil, ver.
-- v3 : + story { ch, prog } (histoire) et pity (compteur de pitié).
-- v4 : + puzzle { day, solved } (énigmes), ach (succès) ; un chapitre d'histoire (énigme) est inséré en position 8.
-- v5 : + cine (cinématiques déjà vues).
-- v6 : + secrets (jour de la dernière fouille par secret de la carte).
-- v7 : + starter (pack de départ déjà acheté, achat unique).
-- v8 : + baseScore (progression de la base : points pondérés par la rareté des pets éclos).
-- v9c : + played (secondes de jeu cumulées) et newbieOff (protection débutant, lot 4) : champs facultatifs assainis, sans changement de version.
-- v9b : battle.pvp { season, trophies, wins, losses, defense = { {p,s,m} }, day, fights, claimed } (PvP asynchrone, sans changement de version : champs facultatifs assainis).
-- v10 (REFONTE lot 5) : SLOT_COUNT 12 -> 20 (les 8 nouveaux emplacements sont vides), + baseLevelFloor (plancher du niveau de maison : jamais de recul),
--   + tokens { remoteSteal }, + settings { blockFriendRavens }, puzzle étendu (step, feathers, hints, fragments) ; baseScore RECALCULÉ depuis dex avec Config.BASE_WEIGHTS2.
-- v9 : + battle { team, best, day, fights, repeats } (Arène des pets : équipe, meilleur étage de la tour, compteurs du jour).
-- v11 (LOT 9) : 10 raretés. Raretés d'œufs (slots, œufs en attente pb, journal des vols, quêtes) remappées par Config.TIER_MIGRATE ; étage de la tour remappé
--   (5 étages par rareté de Config.TOWER.tiers) ; pets : espèce inchangée, + x = 0 (XP, lot 12) ; baseScore conservé (mêmes poids pour les raretés
--   migrées) et plancher de niveau = niveau atteint avec les seuils v10 (jamais de recul) ; + titles { oldCosmic } (Cosmique découvert),
--   + firstSeen / lastSeen (jours UTC, mesure de rétention). Pièces, reçus, jetons, énigme, temps de jeu, PvP : inchangés.
-- LOT 9b (calendrier de 30 jours) : SANS changement de version (v11 reste v11, aucun serveur ancien ne bascule en lecture seule). Champs facultatifs assainis par merge() :
--   cal (voir Calendar.sanitize : start, cycle, days, grace, catch, qc, dayD, dayN), calStreak (série), calLast (dernier jour UTC réclamé), scrolls (parchemins), plumes,
--   fightTokens (jetons de combat), cosm { id = true } (cosmétiques), titles.cal10 / cal25 / cal30. Un profil v11 sans ces champs reçoit les valeurs neuves ; un profil
--   plus ancien passe par la chaîne de migrations puis reçoit les mêmes valeurs neuves.
-- RETOURS 6 (2026-12-17) : scrolls, plumes et fightTokens RETIRÉS (aucun usage). SANS changement de version : LegacyCurrency.migrate convertit les soldes lus
--   en pièces (taux fixe Config.DEAD_CURRENCY.migrate : 100 / 100 / 200 pièces par unité), pose lcv (version de la conversion) et lcN (pièces à annoncer).
--   Un serveur plus ancien relit un profil converti sans ces champs (soldes 0) : aucun double crédit possible.
-- v12 (LOT 15) : + npc (rencontres PNJ : compteurs du jour, nextAt absolu, réglage off, champion de la semaine, refus), grace (série de 7 jours : grâce de la
--   semaine, semaines complètes, sauvetage payant), weekly (quêtes de la semaine + quête bonus du jour), event (plumes d'événement et plafonds du jour),
--   eggBag (sac d'œufs : 10 raretés au plus), xp2Until (effet XP x2), seasonXp (XP de saison, lot 16). Migration v11 -> v12 : aucun champ existant n'est touché (les nouveaux reçoivent leurs valeurs neuves par
--   merge(), via les sanitize des modules purs, idempotents) ; daily / streak gardent leur sens (streak = jours de suite, jour de série = streak % 7 + 1).
-- v13 (LOT 16) : + season (passe de combat : n, xp, day, dayXp, claimedFree, claimedPrem, premium, plus, prev ; Season.migrate, idempotent : l'ancien seasonXp du lot 15
--   y est versé UNE fois puis remis à 0), + overflow { ["rareté"] = n } (coffre de débordement des œufs payés, sans limite, jamais perdu), + once { Clé = true } (achats
--   uniques : Pack de départ, poses de victoire), + doubleUntil (fin de la Double chance), + emote (pose de victoire choisie, 0 = aucune), + arenaTk { day, n } (tickets
--   d'arène du jour UTC). Migration v12 -> v13 : aucun champ existant touché ; le Pack de départ déjà acheté (starter) est reporté dans once.StarterPack.
-- LOT 14 : + battle.live { day, fights, gained, w, l, recent } (classé en direct), SANS changement de version : champ facultatif assaini par Ranked.sanitizeLive
--   (un serveur plus ancien l'ignore ; un profil sans ce champ reçoit les valeurs neuves).
-- IDEE 3 (vitrine pet du jour) : + showcase { last, ends } (jour UTC de la dernière vitrine possédée, fin du bonus +5 %), SANS changement de version : champ facultatif assaini
--   par Showcase.sanitize (idempotent ; un profil v13 sans ce champ reçoit les valeurs neuves, un champ valide n'est jamais réinitialisé).
-- v14 (IDÉE 2, évolution des pets) : + evo { ["indice d'espèce"] = nombre d'évolutions } et slot.f = 2 (pet en forme 2, absent = forme 1). Migration v13 -> v14 :
--   Evolution.migrate pose evo = {} s'il manque, ne touche à rien d'autre (idempotente, jamais de remise à zéro). Changement de version VOULU : un serveur
--   plus ancien voit « version plus récente » et ne sauvegarde pas (sinon il effacerait evo et compterait une forme 2 comme une forme 1).
--   DÉPLOIEMENT : publier puis redémarrer TOUS les serveurs ensemble (« Shut down all servers » / mise à jour migrée), comme pour pendingPick (v12) : un serveur
--   encore en v13 charge un profil v14 sans le sauvegarder (aucune perte, mais la progression faite sur ce serveur n'est pas enregistrée).
--   Les champs onb (idée 1) et showcase (idée 3) restent facultatifs et sont gardés tels quels en v14.
local VERSION = 14

-- Anciens poids et seuils de la progression de la base (profils v8 et v9) : servent UNIQUEMENT aux migrations (score de v8, plancher de niveau de v10).
local LEGACY_WEIGHTS = { 1, 3, 8, 20, 50, 150 }
local LEGACY_THRESHOLDS = { 0, 12, 40, 110, 260, 600, 1400, 3200 }
local function legacyLevel(score)
	local level = 1
	for i, t in ipairs(LEGACY_THRESHOLDS) do
		if score >= t then
			level = i
		end
	end
	return level
end
-- Score de base d'après la collection : somme (nombre obtenu par espèce x poids de la rareté) avec la table de poids donnée.
-- Ancien indice de rareté (1..6) d'une rareté du lot 9 (inverse de Config.TIER_MIGRATE ; une rareté nouvelle prend l'ancienne inférieure).
local oldTier = Config.oldTier
-- `legacy` : table de poids indexée par l'ANCIENNE rareté (1..6), pour les migrations antérieures à v11.
local function scoreFromDex(dex, weights, legacy)
	local score = 0
	if type(dex) == "table" then
		for k, e in pairs(dex) do
			local def = Config.PETS[tonumber(k) or 0]
			if def and type(e) == "table" and type(e.n) == "number" and e.n == e.n and e.n > 0 and e.n < 1e9 then
				local t = legacy and oldTier(def.tier) or def.tier
				score += math.floor(e.n) * weights[math.min(math.max(t, 1), #weights)]
			end
		end
	end
	return score
end
-- Seuils et conditions de rareté des niveaux de maison de la v10 (lot 5) : servent à garder le niveau atteint avant le recalibrage du lot 9.
local V10_LEVELS = { { score = 0 }, { score = 15 }, { score = 60 }, { score = 200 }, { score = 600 }, { score = 1000 }, { score = 5000, needOld = 4 }, { score = 14000, needOld = 5 } }
local V10_WEIGHTS = { 1, 4, 15, 50, 180, 700 }
local function v10Level(score, dex)
	score = (type(score) == "number" and score == score and score > 0) and score or 0
	local top = 0
	if type(dex) == "table" then
		for k, e in pairs(dex) do
			local def = Config.PETS[tonumber(k) or 0]
			if def and type(e) == "table" and type(e.n) == "number" and e.n == e.n and e.n > 0 then
				top = math.max(top, oldTier(def.tier))
			end
		end
	end
	local level = 1
	for i = 2, #V10_LEVELS do
		local lv = V10_LEVELS[i]
		if score < lv.score or (lv.needOld and top < lv.needOld) then
			break
		end
		level = i
	end
	return level
end
-- Remappe une ancienne rareté (1..6) ; nil si invalide.
local function remapTier(t)
	if type(t) == "number" and t == t and t % 1 == 0 and t >= 1 and t <= #Config.TIER_MIGRATE then
		return Config.TIER_MIGRATE[t]
	end
	return nil
end

-- Studio sans accès aux API (réglage « Enable Studio Access to API Services » désactivé) : détecté à la première erreur précise,
-- puis le jeu passe en mode mémoire (aucune sauvegarde, aucun classement) avec UN seul avertissement. Ne concerne pas les vrais serveurs.
local apiBlocked = false
local function markApiBlocked(err)
	if Diag.isStudioApiError(err) then
		if not apiBlocked then
			apiBlocked = true
			logWarn("Data", "Studio sans accès aux API : mode mémoire (rien n'est sauvegardé, pas de classement). Pour tester les sauvegardes : Game Settings > Security > Enable Studio Access to API Services.")
		end
		return true
	end
	return false
end

local Data = {}
Data.VERSION = VERSION
Data.oldTier = oldTier
Data.SERVER_ID = HttpService:GenerateGUID(false)

local store, board, castleBoard, pvpStore, pvpBoard
do
	pcall(function()
		pvpStore = DataStoreService:GetDataStore("ChipeOeufs_Pvp_v1")
		pvpBoard = DataStoreService:GetOrderedDataStore("ChipeOeufs_PvpBoard_v1")
	end)
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	end
	local ok2, result2 = pcall(function()
		return DataStoreService:GetOrderedDataStore(BOARD_NAME)
	end)
	if ok2 then
		board = result2
	end
	local ok3, result3 = pcall(function()
		return DataStoreService:GetOrderedDataStore(CASTLE_NAME)
	end)
	if ok3 then
		castleBoard = result3
	end
end

function Data.default()
	local d = {
		ver = VERSION,
		coins = Config.START_COINS,
		speed = 0,
		rb = 0,
		up = {},
		slots = {},
		dex = {}, -- clé = tostring(index d'espèce)
		daily = 0, -- dernier jour réclamé (os.time() // 86400)
		streak = 0,
		stolen = 0,
		hatched = 0,
		last = os.time(),
		equip = {}, -- indices d'emplacements dont le pet suit le joueur
		quests = {}, -- missions du jour
		qday = 0,
		receipts = {}, -- achats Robux déjà traités (anti-double crédit)
		luckUntil = 0,
		story = { ch = 0, prog = 0 }, -- ch = chapitres réussis, prog = progression du chapitre en cours
		pity = 0,
		puzzle = { day = 0, solved = 0, step = 0, feathers = 0, hints = 0, fragments = 0, pday = 0, met = false }, -- day = dernier jour résolu ; step 0..3 ; feathers = masque de bits des 4 plumes ; hints du jour ; fragments cumulés
		ach = {}, -- id de succès -> palier déjà réclamé
		cine = {}, -- id de cinématique -> true une fois vue ou passée (mission vol/gardiens : + ZoneIntro.IDS, première entrée dans chaque zone, sans changement de version)
		hf = HatchFloor.START, -- éclosion 3D : plancher d'animation (rareté à partir de laquelle la scène 3D complète est jouée ; Rare puis Épique), sans changement de version
		heist = { cd = {}, day = 0, cl = 0 }, -- mission vol/gardiens : fin des délais de vol par territoire (os.time), jour UTC et nombre d'œufs Légendaire du Château (Heist.sanitize), sans changement de version
		wg = false, -- mission Monde : œuf de bienvenue déjà donné (sans changement de version)
		dd = nil, -- 2026-12-16 : défi des espèces du jour (DailyDex : { d, t, s, g, st }) ; absent = aucun défi encore (sans changement de version)
		fe = 0, -- 2026-12-14 : œuf « premier pic » (Config.FIRST_EPIC) : 0 jamais (ancien profil), 1 en attente, 2 traité (sans changement de version : absent = 0)
		sec = {}, -- mission Monde : modules de sécurité possédés { alarm = true, ... } (Security.sanitize), sans changement de version
		prot = { lv = {}, wear = {}, rb = {}, day = 0, rn = 0 }, -- lot 22 : protections achetables (niveaux, charges, niveaux payés en Robux, achats Robux du jour) (Defense.sanitize), sans changement de version
		baseScore = 0, -- progression de la base
		titles = { oldCosmic = false, cal10 = false, cal25 = false, cal30 = false }, -- lot 9 : titre permanent « Ancien Cosmique » ; lot 9b : titres du calendrier
		cal = Calendar.newState(Config), -- lot 9b : calendrier de 30 jours (voir Calendar.lua)
		calStreak = 0, -- lot 9b : série de jours consécutifs réclamés (cycle en cours)
		calLast = 0, -- lot 9b : dernier jour UTC où une récompense du calendrier a été réclamée
		lcv = Config.DEAD_CURRENCY.ver, -- retours 6 : version de la conversion des monnaies retirées (parchemins, plumes du calendrier, jetons de combat) ; profil neuf = rien à convertir
		lcN = 0, -- retours 6 : pièces de la conversion pas encore annoncées au joueur (Main les annonce puis remet 0)
		cosm = {}, -- lot 9b : cosmétiques obtenus { id = true }
		npc = Npc.newState(), -- lot 15 : rencontres de PNJ (Npc.sanitize)
		grace = Rewards.sanitizeGrace(nil), -- lot 15 : série de 7 jours (grâce, semaines complètes, sauvetage) ; distinct de cal.grace
		weekly = Rewards.sanitizeWeekly(Config, nil), -- lot 15 : quêtes de la semaine (w, prog, c5, c7) et quête bonus du jour (bq)
		event = Rewards.sanitizeEvent(Config, nil), -- lot 15 : plumes d'événement (distinctes de plumes, monnaie du calendrier)
		eggBag = {}, -- lot 15 : sac d'œufs (raretés, 10 au plus, jamais de perte)
		boosts = {}, -- lot 12 B : effets temporaires gagnés en jouant (cartes D.5) { income2, luck10, xp2, speed15 } = os.time() de fin ; battle.pendingPick (tirage de cartes en attente) est absent tant qu'il n'y en a pas
		trainer = { xp = 0 }, -- lot 12 B : XP de Dresseur (total des XP gagnés), niveau = floor(sqrt(xp / 50)) + 1, aucun effet sur la force
		xp2Until = 0, -- lot 15 : fin (os.time) de l'effet XP x2 de la série (jour 5) ; l'XP des pets arrive au lot 12
		seasonXp = 0, -- lot 15 : ancienne XP de saison (versée dans season.xp par la migration v13, puis 0)
		season = nil, -- lot 16 : passe de combat (posé par SeasonMod.migrate dans Data.default / merge)
		fixSp = {}, -- lot 18 : { ["rareté"] = { indice d'espèce, ... } } créatures GARANTIES des œufs achetés rangés dans le sac ou le coffre (comptés aussi dans fixEgg), sans changement de version
		eggSel = {}, -- lot 18 : { [clé de palier] = { sp, m, at } } créature choisie AVANT l'invite d'achat d'un œuf garanti (livrée par ProcessReceipt), sans changement de version
		fixEgg = {}, -- vague 1 : { ["rareté"] = n } œufs achetés à rareté FIXE rangés dans le sac ou le coffre (aucune amélioration à l'éclosion), sans changement de version
		overflow = {}, -- lot 16 : coffre de débordement { ["rareté"] = nombre } (œufs payés arrivés quand base ET sac étaient pleins)
		once = {}, -- lot 16 : achats uniques déjà faits { Clé = true }
		doubleUntil = 0, -- lot 16 : fin (os.time) de la Double chance
		emote = 0, -- lot 16 : pose de victoire choisie (1 à 6, 0 = aucune)
		arenaTk = { day = 0, n = 0 }, -- lot 16 : tickets d'arène (combats de tour en plus) du jour UTC `day`
		firstSeen = 0, -- lot 9 : jour UTC de la première connexion (mesure de rétention, aucune donnée personnelle)
		lastSeen = 0, -- lot 9 : jour UTC de la dernière connexion
		baseLevelFloor = 1, -- plancher du niveau de maison (migration v10 : le niveau atteint en v9 ne recule jamais)
		tokens = { remoteSteal = 0 }, -- jetons du Corbeau chipeur (vol à distance)
		settings = { blockFriendRavens = false, duelOff = false }, -- réglages du joueur (lot 13 : duelOff = refuser automatiquement les duels)
		raven = { day = 0, n = 0, cd = 0, sh = 0, ic = 0, icDay = 0 }, -- lot 7b : ic = indemnités de corbeau reçues le jour UTC icDay (plafonnées) ; lot 7 : vols à distance réussis ce jour UTC (day, n), fin du délai de la victime (cd) et du bouclier post-vol (sh), en os.time()
		stealLog = {}, -- journal « Qui m'a volé ? » : 10 entrées { n = nom, t = rareté, at = os.time(), k = "p" (physique) | "r" (corbeau) }
		srvBuff = { g = 0, l = 0 }, -- lot 7b : fin (os.time) de la pluie de pièces (l) offerte par ce joueur, écrite à la FERMETURE du serveur et rendue une fois à son retour ; g = champ HÉRITÉ (ancien bonus retiré) : relu et assaini, plus jamais utilisé
		pb = {}, -- champ HÉRITÉ (ancien passe retiré) : œufs en attente (raretés, 3 au plus) ; relus ici, puis rangés dans la base / le sac par Main à l'arrivée (jamais perdus)
		played = 0, -- temps de jeu cumulé en secondes (protection débutant, lot 4 : champ facultatif assaini, sans changement de version)
		newbieOff = false, -- fin anticipée de la protection débutant (action newbieOff)
		battle = { team = {}, best = 0, day = 0, fights = 0, repeats = 0, pvp = { season = 0, trophies = 0, wins = 0, losses = 0, defense = {}, day = 0, fights = 0 }, duel = { w = 0, l = 0, day = 0, n = 0, pairs = {} }, pve = { w = 0, l = 0 }, live = Ranked.sanitizeLive(nil, Config.PVP_LIVE) }, -- Arène des pets (lot 13 : duel, pve ; lot 14 : live)
		showcase = ShowcaseMod.sanitize(nil, os.time()), -- idée 3 : { last = 0, ends = 0 }
		pendingAway = 0, -- gains hors ligne à récupérer d'un clic (plafonnés à Config.IDLE.offlineMaxSeconds)
		starter = false, -- pack de départ déjà acheté (achat unique)
		secrets = {}, -- id de secret -> jour (os.time() // 86400) de la dernière fouille
		evo = {}, -- idée 2 (v14) : évolutions faites par espèce { ["indice"] = n }
		trade = TradeMod.sanitize(nil), -- lot 21 : échanges entre joueurs conclus { day, n, last } (limite par jour, délai), sans changement de version
		act = Act.R.sanitize(Config, Act.D, nil, os.time()), -- lot 23 : { day, ch, bo, cv, inc } coffres / boss / couveuse du jour UTC et œuf couvé (sans changement de version)
	}
	for _, u in ipairs(Config.UPGRADES) do
		d.up[u.key] = 0
	end
	for i = 1, SLOT_COUNT do
		d.slots[i] = false
	end
	d.slots[1] = { k = "e", t = 1, ends = os.time() + Config.FIRST_EGG_SECONDS, shield = 0, rv = true, og = "g" } -- œuf de départ (gratuit : non indemnisable)
	SeasonMod.migrate(d, os.time()) -- lot 16 : profil neuf avec sa saison
	d.onb = OnbMod.default() -- lot 17 : onboarding démarré (merge() le remplace par la migration du profil sauvegardé)
	return d
end

-- Garde-fou contre les valeurs corrompues (NaN, infini, négatif)
local function sane(v, default)
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge or v < 0 then
		return default
	end
	return v
end

-- Migrations successives : chaque étape fait passer les données de la version n à n+1.
local MIGRATIONS = {
	[10] = function(saved)
		-- v10 -> v11 (lot 9) : voir l'en-tête. Aucun pet, œuf, pièce, reçu ni jeton n'est perdu ; le niveau de maison ne baisse jamais.
		if type(saved.slots) == "table" then
			for i, sl in pairs(saved.slots) do
				if type(sl) == "table" and sl.k == "e" then
					sl.t = remapTier(sl.t) or 1
				elseif type(sl) == "table" and sl.k == "p" then
					sl.x = 0
				end
				saved.slots[i] = sl
			end
		end
		if type(saved.pb) == "table" then
			for i, t in ipairs(saved.pb) do
				saved.pb[i] = remapTier(t) or 1
			end
		end
		if type(saved.stealLog) == "table" then
			for _, e in ipairs(saved.stealLog) do
				if type(e) == "table" then
					e.t = remapTier(e.t) or e.t
				end
			end
		end
		if type(saved.quests) == "table" then
			for _, q in ipairs(saved.quests) do
				if type(q) == "table" and type(q.re) == "number" and q.re > 0 then
					q.re = remapTier(math.floor(q.re)) or 0
				end
			end
		end
		if type(saved.battle) == "table" and type(saved.battle.best) == "number" and saved.battle.best == saved.battle.best and saved.battle.best >= 1 then
			local f = math.min(30, math.floor(saved.battle.best))
			local old, pos = 1 + (f - 1) // 5, (f - 1) % 5
			local idx = 1
			for i, t in ipairs(Config.TOWER.tiers) do
				if t == Config.TIER_MIGRATE[old] then
					idx = i
				end
			end
			saved.battle.best = (idx - 1) * 5 + pos + 1
		end
		-- score de maison CONSERVÉ (les poids des raretés migrées sont identiques) ; le niveau atteint avec les seuils v10 devient le plancher
		local floorBefore = math.floor(tonumber(saved.baseLevelFloor) or 1)
		saved.baseLevelFloor = math.max(floorBefore == floorBefore and floorBefore or 1, v10Level(saved.baseScore, saved.dex))
		local cosmic = false
		if type(saved.dex) == "table" then
			for k, e in pairs(saved.dex) do
				local def = Config.PETS[tonumber(k) or 0]
				if def and def.tier == Config.TIER_MIGRATE[6] and type(e) == "table" and type(e.n) == "number" and e.n > 0 then
					cosmic = true
				end
			end
		end
		saved.titles = { oldCosmic = cosmic }
	end,
	[11] = function(_saved)
		-- v11 -> v12 (lot 15) : rien à convertir ; npc, grace, weekly, event et eggBag reçoivent leurs valeurs neuves (ou assainies) dans merge().
	end,
	[1] = function(_saved)
		-- v1 -> v2 : les nouveaux champs reçoivent leurs valeurs par défaut dans merge(), rien à convertir.
	end,
	[2] = function(_saved)
		-- v2 -> v3 : story et pity reçoivent leurs valeurs par défaut (histoire à reprendre au chapitre 1).
	end,
	[9] = function(saved)
		-- v9 -> v10 : le niveau de maison atteint (anciens seuils) devient un plancher, puis le score est RECALCULÉ depuis la collection avec les
		-- nouveaux poids (1, 4, 15, 50, 180, 700). Aucun pet, œuf, pièce ni reçu n'est touché ; les 8 nouveaux emplacements sont créés vides par merge().
		local oldScore = (type(saved.baseScore) == "number" and saved.baseScore == saved.baseScore and saved.baseScore > 0) and saved.baseScore or 0
		saved.baseLevelFloor = math.max(legacyLevel(oldScore), math.floor(tonumber(saved.baseLevelFloor) or 1))
		saved.baseScore = scoreFromDex(saved.dex, V10_WEIGHTS, true)
	end,
	[7] = function(saved)
		-- v7 -> v8 : le score de base est reconstitué d'après la collection (nombre de pets obtenus par espèce x poids de leur rareté, ANCIENS poids :
		-- la migration v9 -> v10 le recalcule ensuite et en tire le plancher de niveau).
		saved.baseScore = scoreFromDex(saved.dex, LEGACY_WEIGHTS, true)
	end,
	[6] = function(saved)
		-- v6 -> v7 : starter vaut false (pack de départ jamais acheté).
		saved.starter = saved.starter == true
	end,
	[5] = function(_saved)
		-- v5 -> v6 : secrets reçoit sa valeur par défaut (rien fouillé).
	end,
	[4] = function(_saved)
		-- v4 -> v5 : cine reçoit sa valeur par défaut (aucune cinématique vue : l'intro se jouera une fois).
	end,
	[12] = function(saved)
		-- v12 -> v13 (lot 16) : champs neufs posés par merge() ; le Pack de départ déjà acheté devient un achat unique enregistré (once.StarterPack).
		if saved.starter == true then
			saved.once = type(saved.once) == "table" and saved.once or {}
			saved.once.StarterPack = true
		end
	end,
	[13] = function(saved)
		-- v13 -> v14 (idée 2) : evo = {} s'il manque ; un compteur existant est gardé (assaini par merge) ; aucun pet ni autre champ touché.
		Evolution.migrate(saved)
	end,
	[3] = function(saved)
		-- v3 -> v4 : un nouveau chapitre (énigme) est inséré en position 8. Qui avait déjà réussi 8 chapitres ou plus
		-- garde ses acquis : on décale d'un cran pour ne pas lui faire refaire les chapitres suivants.
		if type(saved.story) == "table" and type(saved.story.ch) == "number" and saved.story.ch >= 8 then
			saved.story.ch += 1
		end
	end,
}

local function migrate(saved)
	local ver = tonumber(saved.ver) or 1
	while ver < VERSION do
		local step = MIGRATIONS[ver]
		if step then
			step(saved)
		end
		ver += 1
	end
	saved.ver = VERSION
end

-- Retourne (données, venantDUneVersionPlusRecente)
local function merge(saved)
	local d = Data.default()
	if type(saved) ~= "table" then
		return d, false
	end
	local newer = (tonumber(saved.ver) or 1) > VERSION
	if not newer then
		migrate(saved)
	end
	for _, key in ipairs({ "coins", "speed", "rb", "daily", "streak", "stolen", "hatched", "last", "qday", "luckUntil" }) do
		d[key] = sane(saved[key], d[key])
	end
	if type(saved.up) == "table" then
		for k, v in pairs(saved.up) do
			if d.up[k] ~= nil and type(v) == "number" then
				local u = Config.upgrade(k)
				d.up[k] = math.min(u and u.max or 0, math.floor(sane(v, 0)))
			end
		end
	end
	if type(saved.dex) == "table" then
		for k, e in pairs(saved.dex) do
			local idx = tonumber(k)
			if idx and Config.PETS[idx] and type(e) == "table" then
				d.dex[tostring(idx)] = { n = math.floor(sane(e.n, 0)), b = sane(e.b, 0) }
			end
		end
	end
	if type(saved.story) == "table" then
		d.story.ch = math.min(#Config.STORY, math.floor(sane(saved.story.ch, 0)))
		d.story.prog = sane(saved.story.prog, 0)
	end
	d.pity = math.min(Config.PITY_EVERY, math.floor(sane(saved.pity, 0)))
	if type(saved.puzzle) == "table" then
		d.puzzle.day = math.floor(sane(saved.puzzle.day, 0))
		d.puzzle.solved = math.floor(sane(saved.puzzle.solved, 0))
		d.puzzle.step = math.min(3, math.floor(sane(saved.puzzle.step, 0)))
		d.puzzle.feathers = math.min(15, math.floor(sane(saved.puzzle.feathers, 0))) -- masque de bits : Nord 1, Est 2, Sud 4, Ouest 8
		d.puzzle.hints = math.min(99, math.floor(sane(saved.puzzle.hints, 0)))
		d.puzzle.fragments = math.min(9999, math.floor(sane(saved.puzzle.fragments, 0)))
		d.puzzle.pday = math.floor(sane(saved.puzzle.pday, 0)) -- jour de la progression intermédiaire (lot 6) : un autre jour = remise à zéro
		d.puzzle.met = saved.puzzle.met == true -- la Mère Poule a déjà fait sa présentation (une fois dans la vie du profil)
	end
	if type(saved.tokens) == "table" then
		d.tokens.remoteSteal = math.min(Config.REMOTE_STEAL.tokenMax, math.floor(sane(saved.tokens.remoteSteal, 0)))
	end
	if type(saved.raven) == "table" then
		local rv = saved.raven
		d.raven.day = math.max(0, math.floor(sane(rv.day, 0)))
		d.raven.n = math.min(Config.REMOTE_STEAL.dailyMax, math.max(0, math.floor(sane(rv.n, 0))))
		d.raven.cd = math.min(4e9, math.max(0, sane(rv.cd, 0)))
		d.raven.sh = math.min(4e9, math.max(0, sane(rv.sh, 0)))
		d.raven.icDay = math.max(0, math.floor(sane(rv.icDay, 0)))
		d.raven.ic = math.min(Config.EGG_PRICE[Config.REMOTE_STEAL.compensationCapTier], math.max(0, sane(rv.ic, 0)))
	end
	if type(saved.srvBuff) == "table" then -- champ facultatif assaini : une fin lointaine est ramenée au plafond cumulable
		local nowt = os.time()
		d.srvBuff.g = math.min(nowt + Config.SERVER_LUCK.maxSeconds, math.floor(sane(saved.srvBuff.g, 0))) -- champ hérité : même garde technique de 30 jours
		d.srvBuff.l = math.min(nowt + Config.SERVER_LUCK.maxSeconds, math.floor(sane(saved.srvBuff.l, 0)))
	end
	if type(saved.stealLog) == "table" then
		for _, e in ipairs(saved.stealLog) do
			if type(e) == "table" and type(e.n) == "string" and type(e.t) == "number" and e.t % 1 == 0 and e.t >= 1 and e.t <= #Config.TIERS and (e.k == "p" or e.k == "r") and #d.stealLog < Config.REMOTE_STEAL.logMax then
				d.stealLog[#d.stealLog + 1] = { n = string.sub(e.n, 1, 24), t = e.t, at = math.min(4e9, math.max(0, sane(e.at, 0))), k = e.k }
			end
		end
	end
	if type(saved.pb) == "table" then
		for _, t in ipairs(saved.pb) do
			if type(t) == "number" and t % 1 == 0 and t >= 1 and t <= #Config.TIERS and #d.pb < 3 then -- champ hérité : 3 œufs au plus (ancienne règle)
				d.pb[#d.pb + 1] = t
			end
		end
	end
	if type(saved.settings) == "table" then
		d.settings.blockFriendRavens = saved.settings.blockFriendRavens == true
		d.settings.duelOff = saved.settings.duelOff == true -- lot 13 (champ facultatif, sans changement de version)
	end
	if type(saved.secrets) == "table" then
		for _, sct in ipairs(Config.SECRETS) do
			d.secrets[sct.id] = math.floor(sane(saved.secrets[sct.id], 0))
		end
	end
	if type(saved.cine) == "table" then
		for _, id in ipairs(Config.CINE_IDS) do
			d.cine[id] = saved.cine[id] == true
		end
		d.cine.fightTuto = saved.cine.fightTuto == true or nil -- retour Studio : mini-tutoriel du premier combat (absent = pas encore vu)
		for _, id in ipairs(ZoneIntro.IDS) do -- mission vol/gardiens : cinématiques de première entrée (liste blanche ; absentes = pas encore vues)
			d.cine[id] = saved.cine[id] == true or nil
		end
	end
	d.hf = HatchFloor.sanitize(saved.hf) -- éclosion 3D : champ facultatif (absent ou invalide = Rare), idempotent
	d.heist = Heist.sanitize(Config, saved.heist, os.time()) -- mission vol/gardiens : champ facultatif (absent = aucun délai en cours)
	d.wg = saved.wg == true
	d.fe = (saved.fe == 1 or saved.fe == 2) and saved.fe or 0
	d.dd = Act.DailyDex.sanitize(Config, saved.dd) -- 2026-12-16 : défi des espèces du jour (absent ou invalide = nil : un défi neuf sera créé par le serveur)
	d.sec = Security.sanitize(Config, saved.sec) -- mission Monde : champ facultatif (absent = aucun module)
	d.prot = Defense.sanitize(Config, saved.prot, d.sec) -- lot 22 : champ facultatif (absent = aucune protection ; un module legacy `sec` compte comme niveau 1), idempotent
	if type(saved.ach) == "table" then
		for _, a in ipairs(Config.ACHIEVEMENTS) do
			d.ach[a.id] = math.min(#a.goals, math.floor(sane(saved.ach[a.id], 0)))
		end
	end
	d.starter = saved.starter == true
	d.baseScore = math.max(0, math.floor(sane(saved.baseScore, 0)))
	d.baseLevelFloor = math.min(#Config.BASE_LEVELS2, math.max(1, math.floor(sane(saved.baseLevelFloor, 1))))
	d.played = math.min(1e9, sane(saved.played, 0))
	d.titles.oldCosmic = type(saved.titles) == "table" and saved.titles.oldCosmic == true
	for id in pairs(Config.CALENDAR.titles) do -- lot 9b : titres du calendrier (assainis : booléens)
		d.titles[id] = type(saved.titles) == "table" and saved.titles[id] == true
	end
	d.cal = Calendar.sanitize(Config, saved.cal)
	d.calStreak = Calendar.int(saved.calStreak, 0, Config.CALENDAR.days, 0)
	d.calLast = Calendar.int(saved.calLast, 0, 1e6, 0)
	-- retours 6 : parchemins, plumes du calendrier et jetons de combat retirés (aucun usage) ; soldes sauvegardés convertis en pièces au taux fixe
	-- Config.DEAD_CURRENCY.migrate (LegacyCurrency.migrate, SANS changement de version : champs facultatifs, idempotent car les soldes ne sont plus réécrits).
	-- Profil d'une version plus récente (lecture seule) : aucune conversion (elle ne serait pas sauvegardée).
	if not newer then
		LegacyCurrency.migrate(Config, saved, d)
	end
	-- lot 15 : champs assainis par les modules purs (absents, corrompus ou d'une autre forme = valeurs neuves ; relire un profil migré ne change rien)
	d.npc = Npc.sanitize(saved.npc)
	d.grace = Rewards.sanitizeGrace(saved.grace)
	d.weekly = Rewards.sanitizeWeekly(Config, saved.weekly)
	d.event = Rewards.sanitizeEvent(Config, saved.event)
	d.eggBag = Rewards.sanitizeBag(setmetatable({ EGG_BAG = { size = Config.EGG_BAG.sizePlus } }, { __index = Config }), saved.eggBag) -- lot 16 : jusqu'à 20 œufs (passe EggBagPlus)
	d.xp2Until = math.min(4e9, math.floor(sane(saved.xp2Until, 0)))
	d.showcase = ShowcaseMod.sanitize(saved.showcase, os.time()) -- idée 3 : vitrine du jour (facultatif, sans changement de version)
	-- lot 12 B : SANS changement de version (v12 reste v12) ; absents ou corrompus = valeurs neuves, relire un profil déjà assaini ne change rien (idempotent). battle.pendingPick : voir plus bas, après la reconstruction de d.battle
	d.boosts = BattleRewards.sanitizeBoosts(saved.boosts)
	d.trainer = PetXp.sanitizeTrainer(saved.trainer)
	d.seasonXp = math.min(1e7, math.floor(sane(saved.seasonXp, 0)))
	-- lot 16 : passe de combat (Season.migrate assainit, bascule la saison, verse l'ancien seasonXp une seule fois), débordement, achats uniques, Double chance, pose, tickets
	d.season = type(saved.season) == "table" and saved.season or nil
	SeasonMod.migrate(d, os.time())
	-- lot 17 : onboarding, SANS changement de version (v13 reste v13) ; profil sans onb : neuf = séquence, existant = terminé (legacy), onb présent = assaini seulement ; idempotent
	d.onb = OnbMod.migrate(saved)
	-- lot 23 : activités, SANS changement de version (v14 reste v14) : absent ou corrompu = valeurs neuves, compteurs d'un autre jour remis à zéro, œuf couvé conservé ; idempotent
	d.act = Act.R.sanitize(Config, Act.D, saved.act, os.time())
	if type(saved.overflow) == "table" then
		for t = 1, #Config.TIERS do
			local v = saved.overflow[tostring(t)]
			if type(v) == "number" and v == v and v >= 1 then
				d.overflow[tostring(t)] = math.min(1e6, math.floor(v))
			end
		end
	end
	-- vague 1 : compteur des œufs à rareté fixe hors base (sac + coffre), borné par le nombre d'œufs de cette rareté réellement présents ; facultatif, idempotent
	if type(saved.fixEgg) == "table" then
		for t = 1, #Config.TIERS do
			local k = tostring(t)
			local v = saved.fixEgg[k]
			if type(v) == "number" and v == v and v >= 1 then
				local have = d.overflow[k] or 0
				for _, bt in ipairs(d.eggBag) do
					if bt == t then
						have = have + 1
					end
				end
				local n = math.min(math.floor(v), have)
				d.fixEgg[k] = n >= 1 and n or nil
			end
		end
	end
	-- lot 18 : créatures garanties hors base (sac + coffre), au plus fixEgg[rareté] par rareté, espèce de la bonne rareté ; sélections en attente (7 jours). Idempotent.
	if type(saved.fixSp) == "table" then
		for t = 1, #Config.TIERS do
			local k = tostring(t)
			local list = saved.fixSp[k]
			if type(list) == "table" then
				local out = {}
				for _, sp in ipairs(list) do
					if #out < (d.fixEgg[k] or 0) and type(sp) == "number" and sp == sp and sp % 1 == 0 and Config.PETS[sp] and Config.PETS[sp].tier == t then
						out[#out + 1] = sp
					end
				end
				d.fixSp[k] = #out > 0 and out or nil
			end
		end
	end
	d.eggSel = EggChoice.sanitize(Config, saved.eggSel, os.time())
	if type(saved.once) == "table" then
		for k, def in pairs(Config.PRODUCTS) do
			if def.once == true and saved.once[k] == true then
				d.once[k] = true
			end
		end
	end
	if saved.starter == true then
		d.once.StarterPack = true
	end
	d.doubleUntil = math.min(4e9, math.floor(sane(saved.doubleUntil, 0)))
	d.emote = (type(saved.emote) == "number" and saved.emote % 1 == 0 and saved.emote >= 1 and saved.emote <= #Config.LOT16.emotes) and saved.emote or 0
	if type(saved.arenaTk) == "table" then
		d.arenaTk = { day = math.min(1e6, math.floor(sane(saved.arenaTk.day, 0))), n = math.min(1e4, math.floor(sane(saved.arenaTk.n, 0))) }
	end
	if type(saved.cosm) == "table" then
		for id in pairs(Config.CALENDAR.cosmetics) do
			d.cosm[id] = saved.cosm[id] == true or nil
		end
		for id, v in pairs(saved.cosm) do -- lot 16 : cosmétiques et auras du passe de combat (« s<n>_<clé> », propres à une saison)
			if v == true and type(id) == "string" and #id <= 40 and id:match("^s%d+_[%w_]+$") then
				d.cosm[id] = true
			end
		end
	end
	d.firstSeen = math.min(1e6, math.floor(sane(saved.firstSeen, 0)))
	d.lastSeen = math.min(1e6, math.floor(sane(saved.lastSeen, 0)))
	d.newbieOff = saved.newbieOff == true
	d.trade = TradeMod.sanitize(saved.trade) -- lot 21 : facultatif (absent ou corrompu = neuf), idempotent
	d.evo = Evolution.sanitizeCounts(Config, saved.evo) -- idée 2 : compteur d'évolutions par espèce (absent ou corrompu = {}, idempotent)
	d.pendingAway = math.max(0, sane(saved.pendingAway, 0))
	if type(saved.battle) == "table" then
		local b = saved.battle
		local team, seen = {}, {}
		if type(b.team) == "table" then
			for _, v in ipairs(b.team) do
				if type(v) == "number" and v == v and v % 1 == 0 and v >= 1 and v <= SLOT_COUNT and not seen[v] and #team < 3 then
					seen[v] = true
					team[#team + 1] = v
				end
			end
		end
		local pv = type(b.pvp) == "table" and b.pvp or {}
		local defense = {}
		if type(pv.defense) == "table" then
			for _, e in ipairs(pv.defense) do
				if type(e) == "table" and Data.validPet(e) and #defense < 3 then
					defense[#defense + 1] = { p = e.p, s = e.s, m = e.m }
				end
			end
		end
		d.battle = {
			pvp = {
				season = math.floor(sane(pv.season, 0)), trophies = math.min(100000, math.floor(sane(pv.trophies, 0))), wins = math.min(1e7, math.floor(sane(pv.wins, 0))),
				losses = math.min(1e7, math.floor(sane(pv.losses, 0))), defense = defense, day = math.floor(sane(pv.day, 0)), fights = math.min(1000, math.floor(sane(pv.fights, 0))),
			},
			duel = (function() -- lot 13 : duel local (ratio V/D, quotas du jour) ; mêmes bornes que Duel.cleanState
				local du = type(b.duel) == "table" and b.duel or {}
				local pairsOut, k = {}, 0
				if type(du.pairs) == "table" then
					for key, v in pairs(du.pairs) do
						if type(key) == "string" and #key <= 20 and type(v) == "number" and v == v and v >= 1 and k < 20 then
							pairsOut[key], k = math.min(1000, math.floor(v)), k + 1
						end
					end
				end
				return { w = math.min(1e7, math.floor(sane(du.w, 0))), l = math.min(1e7, math.floor(sane(du.l, 0))), day = math.floor(sane(du.day, 0)), n = math.min(1000, math.floor(sane(du.n, 0))), pairs = pairsOut }
			end)(),
			pve = { w = math.min(1e7, math.floor(sane(type(b.pve) == "table" and b.pve.w or 0, 0))), l = math.min(1e7, math.floor(sane(type(b.pve) == "table" and b.pve.l or 0, 0))) },
			team = team,
			best = math.min(Config.TOWER.floors, math.floor(sane(b.best, 0))),
			day = math.floor(sane(b.day, 0)),
			fights = math.min(1000, math.floor(sane(b.fights, 0))),
			repeats = math.min(1000, math.floor(sane(b.repeats, 0))),
			live = Ranked.sanitizeLive(b.live, Config.PVP_LIVE), -- lot 14 : classé en direct (compteurs du jour, derniers adversaires), sans changement de version
		}
	end
	d.battle.pendingPick = BattleRewards.sanitizePending(Config, type(saved.battle) == "table" and saved.battle.pendingPick or nil) -- lot 12 B : tirage de cartes en attente (nil = aucun) ; d.battle vient d'être reconstruit ci-dessus
	if type(saved.receipts) == "table" then
		d.receipts = saved.receipts
	end
	if type(saved.equip) == "table" then
		for _, v in ipairs(saved.equip) do
			if type(v) == "number" and v >= 1 and v <= SLOT_COUNT and v % 1 == 0 and #d.equip < Config.MAX_FOLLOWERS_COLLECTOR then -- lot 16 : 4 avec le passe Collectionneur (Main applique la limite réelle)
				d.equip[#d.equip + 1] = v
			end
		end
	end
	if type(saved.quests) == "table" then
		for _, q in ipairs(saved.quests) do
			if type(q) == "table" and type(q.t) == "string" and type(q.goal) == "number" then
				d.quests[#d.quests + 1] = { t = q.t, goal = q.goal, prog = tonumber(q.prog) or 0, rew = tonumber(q.rew) or 0, re = math.floor(math.min(#Config.TIERS, math.max(0, tonumber(q.re) or 0))), rb = math.floor(math.min(3600, math.max(0, tonumber(q.rb) or 0))), claimed = q.claimed == true }
			end
		end
	end
	if type(saved.slots) == "table" then
		for i = 1, SLOT_COUNT do
			local sl = saved.slots[i]
			local okT = type(sl) == "table" and ((sl.k == "e" and type(sl.t) == "number" and sl.t == sl.t and sl.t % 1 == 0 and sl.t >= 1 and sl.t <= #Config.TIERS) or (sl.k == "p" and Data.validPet(sl)))
			if okT then
				Evolution.sanitizeForm(sl) -- idée 2 : f = 2 sur un pet (forme 2), sinon retiré (œuf, valeur invalide)
				if sl.k == "p" then
					sl.x = PetXp.sanitize(sl.x) -- lot 12 B : XP cumulée bornée au niveau 20 (avant : min(1e7, ...)) ; lot 9 : XP du pet (lot 12)
					-- lot 10 : compteur « 1 sur N » figé à l'éclosion (o) et version de la table de référence (ov). Facultatifs : un pet plus ancien n'en a pas
					-- (affiché « — », jamais recalculé). Valeur hors bornes ou d'un autre type = retirée.
					if type(sl.o) == "number" and sl.o == sl.o and sl.o >= 1 and sl.o <= 9007199254740992 then
						sl.ov = (type(sl.ov) == "number" and sl.ov == sl.ov and sl.ov % 1 == 0 and sl.ov >= 1 and sl.ov <= 1000) and sl.ov or 1
					else
						sl.o, sl.ov = nil, nil
					end
				end
				-- champs facultatifs du lot 7b (assainis) : rv = œuf non indemnisable (volé par corbeau, tapis privé, bienvenue), rvAt = date du dernier vol par corbeau
				sl.rv = sl.rv == true or nil
				-- vitrine (décision utilisateur 2026-11-28) : og = origine figée d'un œuf ("g" gagné, "c" pièces, "r" payé). Absente ou invalide = inconnue (exclue) ;
				-- retirée d'un pet. Idempotent, sans changement de version (un ancien slot reste « inconnu », jamais promu).
				sl.og = (sl.k == "e" and (sl.og == "g" or sl.og == "c" or sl.og == "r")) and sl.og or nil
				sl.nst = (sl.k == "e" and sl.nst == true) or nil -- mission vol/gardiens : œuf pris dans un nid (revente plafonnée, Heist.sellValue), sans changement de version
				-- vague 1 : fx = true, œuf acheté à rareté fixe (aucune amélioration) ; lot 18 : fx = indice d'espèce GARANTIE (de la rareté de l'œuf) ; retiré d'un pet
				local gsp = sl.k == "e" and type(sl.fx) == "number" and sl.fx == sl.fx and sl.fx % 1 == 0 and Config.PETS[sl.fx] and Config.PETS[sl.fx].tier == sl.t and sl.fx or nil
				sl.fx = gsp or (sl.k == "e" and sl.fx == true) or nil
				sl.rvAt = (type(sl.rvAt) == "number" and sl.rvAt == sl.rvAt) and math.min(4e9, math.max(0, sl.rvAt)) or nil
				d.slots[i] = sl
			else
				d.slots[i] = false
			end
		end
	end
	return d, newer
end

local function key(player)
	return "P_" .. player.UserId
end

-- Enregistrement stocké : { v = données, lock = idServeur, t = horodatage }. Les anciennes sauvegardes (données brutes) sont migrées.
local function unwrap(rec)
	if type(rec) ~= "table" then
		return nil
	end
	if rec.v ~= nil then
		return rec.v
	end
	return rec
end

local function lockedByOther(rec)
	return type(rec) == "table" and rec.lock ~= nil and rec.lock ~= Data.SERVER_ID and os.time() - (tonumber(rec.t) or 0) < LOCK_TTL
end

-- Fiabilité serveur (audit #4) : clé -> true dès qu'une sauvegarde de DÉPART (release) a commencé, jusqu'au prochain Data.load réussi de cette clé sur ce
-- serveur. Une sauvegarde sans release (autosave lente, reçu) qui arrive après ne repose JAMAIS le verrou (sinon : profil bloqué LOCK_TTL secondes ailleurs).
local released = {}

-- Le joueur a-t-il quitté ce serveur ? (objet Player sans parent ; les tables « fantômes » des sauvegardes différées passent toujours avec release)
local function departed(player)
	return typeof ~= nil and typeof(player) == "Instance" and player.Parent == nil
end

-- Retourne (données, nePasSauvegarder, dateDeLaDernièreSauvegardeStockée). Données = nil si impossible de charger sans risque.
function Data.load(player)
	if not store or apiBlocked then
		return Data.default(), true
	end
	for attempt = 1, 8 do
		local lockedElsewhere, newerSeen, seen = false, false, nil
		local ok, result = pcall(function()
			return store:UpdateAsync(key(player), function(old)
				lockedElsewhere, newerSeen, seen = false, false, old
				if lockedByOther(old) then
					lockedElsewhere = true
					return nil -- annule l'écriture
				end
				local inner = unwrap(old)
				if type(inner) == "table" and (tonumber(inner.ver) or 1) > VERSION then
					newerSeen = true -- audit sécurité (MOYEN 4) : profil d'une version plus récente = lecture seule : AUCUN verrou posé (il ne serait
					return nil -- jamais libéré, la session ne sauvegarde pas, et bloquerait le joueur LOCK_TTL secondes ailleurs)
				end
				return { v = inner, lock = Data.SERVER_ID, t = os.time() }
			end)
		end)
		if ok and newerSeen then
			result = seen -- écriture annulée : on lit l'enregistrement vu par la transformation
		end
		if ok and not lockedElsewhere then
			released[key(player)] = nil -- nouvelle session sur ce serveur : ses sauvegardes reprennent le verrou normalement
			local raw = unwrap(result)
			local d, newer = merge(raw)
			if newer then
				logWarn("Data", player.Name .. " : données d'une version plus récente du jeu, sauvegarde désactivée pour ne rien écraser")
			end
			return d, newer, (type(raw) == "table" and tonumber(raw.last)) or 0 -- 3e valeur : date de la dernière sauvegarde stockée (0 : aucun profil)
		end
		if ok then
			logWarn("Data", player.Name .. " est encore verrouillé sur un autre serveur (" .. attempt .. "/8)")
			task.wait(4)
		elseif markApiBlocked(result) then
			return Data.default(), true
		else
			logWarn("Data", "Chargement échoué pour " .. player.Name .. " (" .. attempt .. "/8) : " .. tostring(result))
			task.wait(1.5)
		end
	end
	if RunService:IsStudio() then
		return Data.default(), true -- Studio sans accès API : on joue sans sauvegarder
	end
	return nil, true
end

local saving = {} -- clé -> true tant qu'une sauvegarde de cette clé est en cours (évite les écritures concurrentes)

-- release = true : libère le verrou (départ du joueur). Refuse d'écrire si un autre serveur a pris le verrou.
-- notAfter (facultatif, os.time) : profil d'un joueur PARTI (sauvegarde différée) : refuse d'écrire si le profil stocké a été sauvegardé APRÈS cet
-- instant (le joueur a joué ailleurs depuis : on n'écrase pas un profil plus récent par un ancien). Retourne alors (false, "stale").
-- Réessaie jusqu'à SAVE_RETRIES fois. Retourne true si la sauvegarde a réussi.
function Data.save(player, d, release, notAfter)
	if not store or not d or apiBlocked then
		return false
	end
	local k = key(player)
	local waited = 0
	while saving[k] and waited < 8 do
		task.wait(0.25)
		waited += 0.25
	end
	saving[k] = true
	if release then
		released[k] = true
	end
	d.last = os.time()
	d.ver = VERSION
	-- Le JSON ne supporte ni NaN ni l'infini : une seule valeur invalide rendrait la sauvegarde impossible pour toujours.
	for _, f in ipairs({ "coins", "speed" }) do
		local v = d[f]
		if type(v) ~= "number" or v ~= v or v < 0 then
			d[f] = 0
		elseif v > 1e300 then
			d[f] = 1e300
		end
	end
	local success, stale = false, false
	for attempt = 1, SAVE_RETRIES do
		local abort = false
		local ok, err = pcall(function()
			store:UpdateAsync(k, function(old)
				abort, stale = false, false
				if lockedByOther(old) then
					abort = true
					return nil
				end
				local cur = unwrap(old)
				if type(notAfter) == "number" and type(cur) == "table" and (tonumber(cur.last) or 0) > notAfter then
					stale = true -- audit sécurité (MOYEN 5) : sauvegardé ailleurs depuis : ce profil est périmé
					return nil
				end
				local rec = { v = d, t = os.time() }
				if not release and not released[k] and not departed(player) then
					rec.lock = Data.SERVER_ID -- (audit #4) jamais après le départ : l'écriture se fait alors SANS verrou
				end
				return rec
			end)
		end)
		if ok and stale then
			logWarn("Data", player.Name .. " : profil sauvegardé ailleurs depuis, ancienne sauvegarde différée abandonnée")
			break
		end
		if ok and not abort then
			success = true
			break
		end
		if abort then
			logWarn("Data", player.Name .. " : verrou pris par un autre serveur, sauvegarde annulée")
			break
		end
		if markApiBlocked(err) then
			break
		end
		logWarn("Data", "Sauvegarde échouée pour " .. player.Name .. " (" .. attempt .. "/" .. SAVE_RETRIES .. ") : " .. tostring(err))
		task.wait(1.5 * attempt)
	end
	saving[k] = nil
	return success, (stale and "stale" or nil)
end

---------------------------------------------------------------- Journal serveur du Corbeau (RavenLog)
-- Une clé par jour UTC ("D<jour>") contenant au plus RAVEN_LOG_MAX entrées { thief, victim, tier, result, at } ; les clés de plus de Config.REMOTE_STEAL.logDays jours
-- sont effacées (au mieux, une fois par serveur et par jour). Tout est dans un pcall : un échec ne bloque JAMAIS le jeu.
local RAVEN_LOG_MAX = 400
local ravenLogStore, ravenPruned, ravenPruneTry = nil, nil, -1000
-- Écrit un LOT d'entrées (liste) : UpdateAsync réessayé au plus Config.REMOTE_STEAL.logTries fois (attente 2 s, 4 s...), puis abandon (retourne false : l'appelant jette le lot et prévient).
-- Le nettoyage des vieilles clés (RemoveAsync) est SÉPARÉ : son échec ne remet jamais en cause (ni ne duplique) une écriture réussie, et il est retenté au plus toutes les 5 min.
function Data.logRavenBatch(entries)
	if apiBlocked or type(entries) ~= "table" or #entries == 0 then
		return false
	end
	if not ravenLogStore then
		local okS, st = pcall(function()
			return DataStoreService:GetDataStore("RavenLog")
		end)
		if not okS then
			return false
		end
		ravenLogStore = st
	end
	local now = os.time()
	local written = false
	for attempt = 1, Config.REMOTE_STEAL.logTries do
		local ok, err = pcall(function()
			ravenLogStore:UpdateAsync(Raven.dayKey(now), function(old)
				local list = type(old) == "table" and old or {}
				for _, e in ipairs(entries) do
					list[#list + 1] = e
				end
				while #list > RAVEN_LOG_MAX do
					table.remove(list, 1)
				end
				return list
			end)
		end)
		if ok then
			written = true
			break
		end
		if markApiBlocked(err) then
			return false
		end
		logWarn("RavenLog", "écriture échouée (" .. attempt .. "/" .. Config.REMOTE_STEAL.logTries .. ") : " .. tostring(err))
		if attempt < Config.REMOTE_STEAL.logTries then
			task.wait(2 * attempt)
		end
	end
	if not written then
		return false
	end
	local day = Raven.day(now)
	if ravenPruned ~= day and os.clock() - ravenPruneTry >= 300 then
		ravenPruneTry = os.clock()
		local okP, errP = pcall(function()
			ravenLogStore:RemoveAsync(Raven.expiredKey(now, Config.REMOTE_STEAL.logDays))
		end)
		if okP then
			ravenPruned = day
		else
			logWarn("RavenLog", "nettoyage des vieilles clés échoué (retenté plus tard, l'écriture est conservée) : " .. tostring(errP))
		end
	end
	return true
end

---------------------------------------------------------------- Classement global
-- Un pet { p, s, m } est-il valide (espèce, taille et mutation existantes, entiers) ?
function Data.validPet(e)
	return type(e) == "table" and type(e.p) == "number" and type(e.s) == "number" and type(e.m) == "number" and e.p % 1 == 0 and e.s % 1 == 0 and e.m % 1 == 0
		and Config.PETS[e.p] ~= nil and Config.SIZES[e.s] ~= nil and Config.MUTS[e.m] ~= nil
end

function Data.score(d)
	return d.rb * Config.SCORE_UNIT + math.min(d.hatched, Config.SCORE_UNIT - 1)
end

function Data.submit(player, d)
	if not board or apiBlocked then
		return
	end
	local ok, err = pcall(function()
		board:SetAsync(tostring(player.UserId), math.floor(Data.score(d)))
	end)
	if not ok then
		markApiBlocked(err)
	end
end

-- Classement des temps du mode Château : valeur = centièmes de seconde, le plus petit est le meilleur ; seul le meilleur temps d'un joueur est gardé.
function Data.castleSubmit(player, seconds)
	if not castleBoard or apiBlocked or type(seconds) ~= "number" or seconds ~= seconds or seconds <= 0 then
		return false
	end
	local value = math.max(1, math.floor(seconds * 100 + 0.5))
	local ok, err = pcall(function()
		castleBoard:UpdateAsync(tostring(player.UserId), function(old)
			if type(old) == "number" and old <= value then
				return nil
			end
			return value
		end)
	end)
	if not ok then
		markApiBlocked(err)
	end
	return ok
end

-- Fiabilité serveur (audit #17) : cache borné (NAME_CACHE_MAX entrées ; au-delà, vidé d'un coup : les classements ne listent que quelques dizaines de noms).
local NAME_CACHE_MAX = 200
local nameCache, nameCount = {}, 0
local function nameOf(userId)
	if nameCache[userId] then
		return nameCache[userId]
	end
	local ok, n = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	if nameCount >= NAME_CACHE_MAX then
		nameCache, nameCount = {}, 0
	end
	local name = ok and n or ("Joueur " .. userId)
	nameCache[userId] = name
	nameCount = nameCount + 1
	return name
end

-- Meilleurs temps du Château : liste { {name=, time=secondes}, ... } triée (peut être vide).
function Data.castleTop(count)
	local out = {}
	if not castleBoard or apiBlocked then
		return out
	end
	local ok, page = pcall(function()
		return castleBoard:GetSortedAsync(true, count):GetCurrentPage()
	end)
	if not ok then
		markApiBlocked(page)
		return out
	end
	for _, e in ipairs(page) do
		local v = type(e) == "table" and e.value
		-- entrées invalides (valeur non numérique, négative, nulle, NaN ou infinie) ignorées ; ex aequo : l'ordre du classement est conservé
		if type(v) == "number" and v == v and v > 0 and v < 1e9 then
			out[#out + 1] = { name = nameOf(tonumber(e.key) or 0), time = v / 100 }
		end
	end
	return out
end

-- Retourne une liste { {name=, rb=, hatched=}, ... } (peut être vide)
function Data.top(count)
	local out = {}
	if not board or apiBlocked then
		return out
	end
	local ok, page = pcall(function()
		return board:GetSortedAsync(false, count):GetCurrentPage()
	end)
	if not ok then
		markApiBlocked(page)
		return out
	end
	for _, e in ipairs(page) do
		local score = tonumber(e.value) or 0
		out[#out + 1] = {
			name = nameOf(tonumber(e.key) or 0),
			rb = score // Config.SCORE_UNIT,
			hatched = score % Config.SCORE_UNIT,
		}
	end
	return out
end

-- PvP asynchrone : publie l'équipe de défense (écrite par le SERVEUR seul) et les trophées de la saison. Retourne true si enregistré.
function Data.pvpPublish(player, team, trophies, season)
	if not pvpStore or apiBlocked then
		return false
	end
	local ok, err = pcall(function()
		pvpStore:SetAsync("D_" .. player.UserId, { name = player.DisplayName, team = team, season = season, t = os.time() })
		if pvpBoard then
			pvpBoard:SetAsync(season .. "_" .. player.UserId, math.max(0, math.floor(trophies)))
		end
	end)
	if not ok then
		markApiBlocked(err)
	end
	return ok
end

-- Adversaire de la saison au plus près de `trophies` (hors `userId`) : { name, team = { {p,s,m} }, trophies } ou nil (le serveur prend alors un adversaire fantôme).
function Data.pvpOpponent(userId, trophies, season, salt)
	if not pvpStore or not pvpBoard or apiBlocked then
		return nil
	end
	local ok, page = pcall(function()
		return pvpBoard:GetSortedAsync(false, 100):GetCurrentPage()
	end)
	if not ok then
		markApiBlocked(page)
		return nil
	end
	local cands = {}
	local prefix = season .. "_"
	for _, e in ipairs(page) do
		local key = type(e) == "table" and tostring(e.key) or ""
		local uid = key:sub(1, #prefix) == prefix and tonumber(key:sub(#prefix + 1)) or nil
		if uid and uid ~= userId and type(e.value) == "number" then
			cands[#cands + 1] = { uid = uid, trophies = e.value, d = math.abs(e.value - trophies) }
		end
	end
	table.sort(cands, function(a, b)
		if a.d ~= b.d then
			return a.d < b.d
		end
		return a.uid < b.uid
	end)
	for k = 0, math.min(#cands - 1, 4) do -- parmi les 5 plus proches, tournant selon `salt`
		local c = cands[((k + (salt or 0)) % math.min(#cands, 5)) + 1]
		local ok2, rec = pcall(function()
			return pvpStore:GetAsync("D_" .. c.uid)
		end)
		if ok2 and type(rec) == "table" and type(rec.team) == "table" then
			local team = {}
			for _, e in ipairs(rec.team) do
				if Data.validPet(e) and #team < 3 then
					team[#team + 1] = { p = e.p, s = e.s, m = e.m }
				end
			end
			if #team > 0 then
				return { name = tostring(rec.name or ("Joueur " .. c.uid)):sub(1, 24), team = team, trophies = c.trophies }
			end
		end
	end
	return nil
end

-- Classement de la saison : { {name, trophies} } (peut être vide).
function Data.pvpTop(season, count)
	local out = {}
	if not pvpBoard or apiBlocked then
		return out
	end
	local ok, page = pcall(function()
		return pvpBoard:GetSortedAsync(false, 100):GetCurrentPage()
	end)
	if not ok then
		markApiBlocked(page)
		return out
	end
	local prefix = season .. "_"
	for _, e in ipairs(page) do
		local key = type(e) == "table" and tostring(e.key) or ""
		if key:sub(1, #prefix) == prefix and type(e.value) == "number" and #out < count then
			out[#out + 1] = { name = nameOf(tonumber(key:sub(#prefix + 1)) or 0), trophies = e.value }
		end
	end
	return out
end

return Data
