-- Progress : branche Zoo, Missions et Economy (logique pure, ReplicatedStorage/WildRush) sur le profil du joueur.
-- Le client n'envoie que des identifiants (espece, mission) ; soldes, temps et montants viennent du serveur.
-- Les etats vivent en memoire pendant la session ; DataService appelle Progress.sync avant chaque sauvegarde.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local Economy = require(WildRush:WaitForChild("Economy"))
local MissionBoard = require(WildRush:WaitForChild("MissionBoard"))
local MissionCycle = require(WildRush:WaitForChild("MissionCycle"))
local Purchases = require(WildRush:WaitForChild("Purchases"))
local ShopCatalog = require(WildRush:WaitForChild("ShopCatalog"))
local Profile = require(WildRush:WaitForChild("Profile"))
local Zoo = require(WildRush:WaitForChild("Zoo"))
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local Variants = require(WildRush:WaitForChild("Variants"))
local Hub = require(WildRush:WaitForChild("Hub"))
local Levels = require(WildRush:WaitForChild("Levels"))
local SpawnProgression = require(WildRush:WaitForChild("SpawnProgression"))
local Objectives = require(WildRush:WaitForChild("Objectives"))
local ProgressionTables = require(WildRush:WaitForChild("ProgressionTables"))
local BossRoster = require(WildRush:WaitForChild("BossRoster"))
local LionBoss = require(WildRush:WaitForChild("LionBoss"))
local Dex = require(WildRush:WaitForChild("Dex"))
local IslandProgress = require(WildRush:WaitForChild("IslandProgress"))
local LevelRewards = require(WildRush:WaitForChild("LevelRewards"))
local LevelCrates = require(WildRush:WaitForChild("LevelCrates"))
local Islands = require(WildRush:WaitForChild("Islands"))
local Access = require(WildRush:WaitForChild("Access"))
local RunMissions = require(WildRush:WaitForChild("RunMissions"))
local Skins = require(WildRush:WaitForChild("Skins"))
local SeasonPass = require(WildRush:WaitForChild("SeasonPass"))
local Retention = require(WildRush:WaitForChild("Retention")) -- animal de la semaine, coffre gratuit (retention)

local DataService = require(script.Parent:WaitForChild("DataService"))
local ZooService = require(script.Parent:WaitForChild("ZooService"))
local Habitats = require(WildRush:WaitForChild("Habitats"))

local Progress = {}

local states = {} -- [player] = { Zoo, Board (MissionBoard), LastRequest }
local playerOfData = setmetatable({}, { __mode = "k" }) -- [profil] = joueur (niveaux : habitats du zoo vivant)
local ownedPassesOf = {}
local notify = function() end

local REQUEST_INTERVAL = 0.25

-- Rang (1 a 5) de l'ile courante du joueur : cibles et recompenses des quotidiennes / hebdomadaires (lot 7). Serveur seulement.
local function rankOf(data)
	return Islands.rank(Progress.activeIsland(data)) or 1
end

-- Palier des missions (v98 S4) : (rang d'ile - 1) x 5 + niveau d'exploration de l'ile courante (1 a 25). Rendu sous forme de
-- FONCTION : MissionCycle ne l'evalue qu'a l'ouverture d'un jour / d'une semaine (le niveau courant evalue les objectifs,
-- inutile a chaque evenement de 100 m). Erreur de calcul : niveau 1 de l'ile (missions plus faciles, jamais bloquantes).
local function tierOf(data)
	return function()
		local rank = rankOf(data)
		local ok, levels = pcall(Progress.exploreLevels, data)
		local level = ok and type(levels) == "table" and levels[Progress.activeIsland(data)] or 1
		return MissionCycle.tierOf(rank, level)
	end
end

-- notify(player, action, payload) : envoi au client (injecte par le serveur).
function Progress.init(sender)
	notify = sender
	DataService.setBeforeSave(Progress.sync)
	ZooService.setRewardMult(function(player)
		local data = DataService.data(player)
		return data and MissionCycle.mult(rankOf(data)) or 1
	end)
end

local function clock()
	return os.time()
end

-- Verrou de session non confirme : credits et recompenses geles (rien n'est consomme, tout reste reclamable).
local PAUSED_MESSAGE = "Récompenses en pause (synchronisation de ta session), réessaie dans un instant."
local function creditsPaused(player)
	if DataService.canCredit(player) then
		return false
	end
	notify(player, "Message", PAUSED_MESSAGE)
	return true
end

-- Zoo a utiliser : le zoo evolutif quand il est charge, sinon l'ancien (avant le chargement, ou si la sauvegarde du zoo a echoue).
local function zooOf(player, st)
	if ZooService.isReady(player) then
		return ZooService.get(player)
	end
	return st.Zoo
end

local function walletOf(data)
	return { coins = data.Coins }
end

local function storeWallet(data, wallet)
	data.Coins = math.min(wallet.coins, Profile.MAX_COINS)
end

-- A appeler une fois le profil charge : reconstruit les etats depuis les donnees sauvegardees.
function Progress.attach(player)
	local data = DataService.data(player)
	if not data then
		return false
	end
	local t = clock()
	local zoo = Zoo.deserialize(data.Zoo, t)
	for _, name in ipairs(data.Discovered) do
		Zoo.unlock(zoo, name, t) -- une espece decouverte a toujours son habitat
	end
	for _, name in ipairs(Hub.starterSpeciesFor(data, false)) do
		Zoo.unlock(zoo, name, t) -- D9 : Buffle seul pour un nouveau joueur ; les anciens gardent les 4 animaux de base
	end
	-- Premiere connexion connue (Pack Premier Rodeo) : ecrite une fois, cote serveur. Un profil qui a deja joue sans
	-- horodatage (anterieur a ce champ) est date au-dela de la fenetre « nouveau joueur » : il n'a pas droit au pack.
	if (data.FirstSeen or 0) <= 0 then
		local played = (data.Explorations or 0) > 0 or (data.Captures or 0) > 0 or (data.CoinsEarned or 0) > 0
		data.FirstSeen = played and math.max(1, t - 365 * 86400) or t
	end
	Retention.clampFuture(data, t) -- coffre gratuit : un FreeChestAt absurde (futur lointain) est ramene a maintenant
	states[player] = {
		Zoo = zoo,
		Board = MissionBoard.fromSaved(data.Missions, t, tierOf(data)),
		LastRequest = -math.huge,
	}
	playerOfData[data] = player
	-- Succes par paliers (v98 S4) : un joueur existant est rattrape depuis ses statistiques (rien a refaire, rien verse ici).
	local rm = data.RunMax or {}
	MissionBoard.seedRecords(states[player].Board, {
		captures = data.Captures,
		species = #(data.Discovered or {}),
		variants = #(data.Variants or {}),
		distance = rm.Distance,
		swaps = rm.Swaps,
		distinct = rm.DistinctAnimals,
	})
	-- La migration des niveaux (lot 4) n'a PAS lieu ici : le zoo evolutif n'est pas encore attache, donc les niveaux
	-- d'habitats seraient sous-evalues puis payes apres coup (paiement retroactif). Voir Progress.finishAttach.
	DataService.markDirty(player)
	return true
end

-- A appeler APRES ZooService.attach (reussi ou non) : migration unique des niveaux deja valides (aucune recompense) avec
-- les vrais niveaux d'habitats du zoo evolutif, puis rattrapage des niveaux deja remplis.
function Progress.finishAttach(player)
	local data = DataService.data(player)
	if not data or not states[player] then
		return
	end
	if LevelRewards.migrate(data, Progress.levelContext(data, true)) then
		DataService.markDirty(player)
	end
	Progress.settleBossPending(player) -- recompense de boss gelee a la session precedente (jamais deux fois)
	Progress.checkLevels(player)
end

function Progress.release(player)
	states[player] = nil
end

-- Recompenses de boss (FirstBonus, rejeu paye) gagnees PENDANT un gel du verrou de session : mises en attente dans le PROFIL
-- (data.BossPending, borne, fusion par delta) et versees une seule fois a la reprise du verrou ou a la prochaine connexion,
-- meme si le joueur est parti entre-temps. Le boss, lui, reste battu tout de suite (trophee, animal, ile).
function Progress.holdBossCoins(player, coins)
	local data = DataService.data(player)
	if data and LionBoss.holdSaved(data, coins) > 0 then
		DataService.markDirty(player)
		task.spawn(DataService.save, player) -- ecrit sans attendre : le gel ne bloque pas l'ecriture du champ (ce n'est pas un credit)
	end
end

-- Verse la recompense de boss en attente (une fois ; seulement si les credits sont permis). Retourne les pieces versees.
function Progress.settleBossPending(player)
	local data = DataService.data(player)
	if not data or (data.BossPending or 0) <= 0 or not DataService.canCredit(player) then
		return 0
	end
	local paid = LionBoss.releaseSaved(data)
	DataService.markDirty(player)
	task.spawn(DataService.save, player)
	if paid > 0 then
		notify(player, "Message", "Récompense du boss versée : +" .. paid .. " pièces")
	end
	return paid
end

-- Verrou de session repris apres un gel : verse les niveaux remplis pendant le gel et rafraichit l'interface.
function Progress.onLockRecovered(player)
	if not states[player] then
		return
	end
	Progress.settleBossPending(player)
	Progress.checkLevels(player)
	Progress.push(player)
end

-- Ecrit les etats dans le profil (appele par DataService avant de capturer l'instantane a sauvegarder).
function Progress.sync(player)
	local st = states[player]
	local data = DataService.data(player)
	if not st or not data then
		return
	end
	data.Zoo = Zoo.serialize(st.Zoo)
	data.Missions = MissionBoard.toSaved(st.Board)
end

-- Vue complete pour l'interface.
function Progress.view(player)
	local st = states[player]
	local data = DataService.data(player)
	if not st or not data then
		return nil
	end
	local t = clock()
	local habitats = {}
	local zoo = zooOf(player, st)
	if zoo ~= st.Zoo then
		-- zoo evolutif : la caisse commune est repartie entre les habitats au prorata de leur revenu (affichage de l'ancienne interface)
		local totalIncome = 0
		for species, h in pairs(zoo.habitats) do
			totalIncome += Habitats.incomeWithPerks(species, h.level)
		end
		local cash = math.floor(zoo.cash)
		for species, h in pairs(zoo.habitats) do
			local income = Habitats.incomeWithPerks(species, h.level)
			habitats[species] = {
				Level = h.level,
				Pending = totalIncome > 0 and math.floor(cash * income / totalIncome) or 0,
				Income = income,
				NextCost = Habitats.nextCost(species, h.level),
			}
		end
	else
		for species, h in pairs(st.Zoo.habitats) do
			habitats[species] = {
				Level = h.level,
				Pending = Zoo.pending(st.Zoo, species, t),
				Income = Zoo.incomePerMinute(species, h.level),
				NextCost = Zoo.nextUpgradeCost(species, h.level),
			}
		end
	end
	local board = MissionBoard.view(st.Board, t, data.MuleUntil, tierOf(data))
	local owned, total = Variants.ownedCount(data.Variants, "Buffalo")
	local nextBossId, nextBossStatus = Progress.nextBoss(data)
	local upgrades = Hub.upgradeCount(zoo)
	local okRet, retention = pcall(Retention.view, data, Progress.weekLevels(data), t, rankOf(data))
	retention = okRet and retention or {}
	return {
		Level = Progress.levelInfo(player),
		Map = Progress.levelPath(player),
		Zones = Hub.statusList(data.HubZones, data.Coins, upgrades, Progress.islandsDone(data)),
		Tier = Hub.tier(data.HubZones),
		Upgrades = upgrades,
		Coins = data.Coins,
		SeasonPoints = SeasonPass.points(data), -- ex-XP : non depensable, alimente la piste de saison cosmetique (D5)
		Album = data.Album or {},
		GuideDone = data.GuideDone or {},
		OwnedPasses = ownedPassesOf[player] or {},
		Zoo = habitats,
		Missions = board.Missions,
		Daily = board.Daily,
		Weekly = board.Weekly,
		Bonuses = board.Bonuses,
		Board = {
			WeekLeft = board.WeekLeft,
			MuleActive = board.MuleActive,
			MuleLeft = board.MuleLeft,
			MuleForever = board.MuleForever,
			Mult = board.Mult,
			DayLeft = board.DayLeft,
			Packs = Progress.packOffers(data, t),
		},
		Variants = data.Variants,
		Discovered = data.Discovered or {}, -- especes capturees (album, lecture seule cote client)
		Seen = data.Seen or {}, -- especes rencontrees (album : silhouette nommee)
		StartMount = data.StartMount,
		Skins = Skins.clean(data.Skins),
		EquippedSkins = Skins.cleanEquipped(data.EquippedSkins, data.Skins),
		BossUnlocked = Progress.bossUnlocked(data),
		BossId = nextBossId,
		BossName = nextBossId and LionBoss.BOSSES[nextBossId].Name or nil,
		BossStatus = nextBossStatus,
		BossOwned = Progress.bossUnlocked(data) and 1 or 0,
		BossNeeded = 1,
		JungleUnlocked = data.JungleUnlocked == true,
		UnlockedIslands = data.UnlockedIslands or {},
		Island = Progress.activeIsland(data),
		IslandStats = Progress.islandSummary(data),
		Trophies = data.Trophies or {},
		ExclusiveAnimals = data.ExclusiveAnimals or {},
		Crates = LevelCrates.view(data), -- caisses de niveau a ouvrir (lot 6)
		Calendar = ZooService.calendarBadge(player), -- calendrier de retour : { Ready, Streak } (pastille du bateau)
		LevelHistory = LevelRewards.history(data), -- niveaux valides et recompenses (liste persistante)
		OpenIslands = Progress.openIslands(data), -- iles ouvertes en course (album : especes des autres iles verrouillees)
		WeekAnimal = retention.WeekAnimal, -- animal de la semaine : { Species, Name, EndsIn, Bonus, Claimed } (Retention)
		FreeChest = retention.FreeChest, -- coffre gratuit : { Ready, ReadyIn, Amount, ClockBack } (horloge serveur)
	}
end

-- Offres de la Mule : { [cle produit] = { Eligible, Left } } pour les produits a Grant.MuleDays ; Left = secondes
-- restantes de la fenetre « nouveau joueur » (0 sans fenetre). Meme regle que le recu (Purchases.eligible).
function Progress.packOffers(data, t)
	local out = {}
	for _, p in ipairs(ShopCatalog.Products) do
		if p.Grant and p.Grant.MuleDays then
			local ok = Purchases.eligible(p, data, t)
			local left = 0
			if ok and p.NewPlayerDays then
				left = math.max(0, (data.FirstSeen or 0) + p.NewPlayerDays * 86400 - t)
			end
			out[p.Key] = { Eligible = ok, Left = left }
		end
	end
	return out
end

function Progress.push(player)
	local view = Progress.view(player)
	if view then
		notify(player, "Progress", view)
	end
end

-- Evenement de mission venant du serveur (jamais du client).
function Progress.event(player, event)
	local st = states[player]
	if not st then
		return
	end
	local data = DataService.data(player)
	if not data then
		return
	end
	local done = MissionBoard.applyEvent(st.Board, event, clock(), tierOf(data))
	if #done > 0 then
		DataService.markDirty(player)
		notify(player, "MissionsDone", done)
	end
end

-- Capture : habitat du zoo + evenements de mission. variant = Variants.* capturee ; knownVariant : deja possedee.
function Progress.onCapture(player, name, animal, variant, knownVariant)
	local st = states[player]
	if not st then
		return
	end
	Zoo.unlock(st.Zoo, name, clock())
	ZooService.onCapture(player, name)
	local rarity = Variants.rarityIndex(variant.Rarity, GameConfig)
	Progress.event(player, {
		type = "capture",
		animal = name,
		rarity = variant.Rarity,
		rare = rarity >= 3,
		fancy = rarity >= 2, -- pelage Insolite ou mieux (quotidienne d_variant, v98 S4)
		island = IslandProgress.islandOfSpecies(name),
	})
	if not knownVariant then
		Progress.event(player, { type = "discover" })
	end
	local data = DataService.data(player)
	if data then
		-- taille de la collection (succes « Posseder N especes / N pelages »)
		Progress.event(player, {
			type = "collection",
			species = #(data.Discovered or {}),
			variants = #(data.Variants or {}),
		})
	end
	Progress.weeklyCapture(player, name)
	-- v95 (R9) : l'explication de la premiere variante est la carte du bateau (HubGuideUI, drapeau Tutorial.Flags
	-- « VariantIntro », remote Guide « Seen »). Audit v97 : l'ancien doublon serveur (message en course + ecriture dans
	-- l'ancien champ GuideDone) est retire : une seule explication, aucune ecriture de profil hors Tutorial.Flags.
	Progress.push(player)
end

-- RETENTION (Jeu-2-Rodeo-IMPL-RETENTION.md) ------------------------------------------------------------------------

-- Poids d'especes d'une course : ceux du zoo (ZooService.spawnWeights, nil possible) + animal de la semaine (x2,5, borne a 3).
-- L'animal vient du progres du joueur (Progress.exploreLevels) : jamais une espece non debloquee.
function Progress.weekWeights(data, weights)
	if type(data) ~= "table" then
		return weights
	end
	local ok, species = pcall(Retention.weeklySpecies, Progress.weekLevels(data), clock())
	return Retention.applyWeekly(weights, ok and species or nil)
end

-- Capture : premier animal de la semaine capture dans la semaine = petit bonus fixe (une fois par semaine UTC). Verrou de
-- session non confirme : rien n'est paye ni marque (le bonus reste disponible a la prochaine capture de l'espece).
function Progress.weeklyCapture(player, name)
	local data = DataService.data(player)
	if not data or type(name) ~= "string" or not DataService.canCredit(player) then
		return nil
	end
	local now = clock()
	local receipt = Retention.claimWeekly(data, name, Progress.weekLevels(data), now, rankOf(data))
	if not receipt then
		return nil
	end
	local ok = pcall(function()
		data.Coins = math.min(data.Coins, Profile.MAX_COINS)
		DataService.markDirty(player)
	end)
	if not ok then
		Retention.undo(data, receipt) -- echec apres l'ecriture du suivi : la reclamation est annulee exactement
		return nil
	end
	task.spawn(DataService.save, player)
	local sp = Dex.speciesById(name)
	notify(player, "Message", Retention.weeklyMessage(sp and sp.Name or name, receipt.Gained))
	return receipt
end

-- Coffre gratuit : le client n'envoie que l'intention (remote ZooAction { action = "freeChest" }). Cadence propre
-- (Retention.CLAIM_INTERVAL), verrou de session (canCredit), horloge serveur, anti-recul (clock_back), pas de cumul.
-- FreeChestAt est ecrit AVANT le credit (meme document que les pieces : une sauvegarde les ecrit ensemble) ; un echec
-- apres l'ecriture annule exactement la reclamation (Retention.undo). Retour : { ok, reason?, gained? }.
local lastChest = setmetatable({}, { __mode = "k" })
function Progress.claimChest(player)
	local data = DataService.data(player)
	if not data or not states[player] then
		return { ok = false, reason = "profil_absent" }
	end
	local c = os.clock()
	if c - (lastChest[player] or -math.huge) < Retention.CLAIM_INTERVAL then
		return { ok = false, reason = "busy" }
	end
	lastChest[player] = c
	if creditsPaused(player) then
		Progress.push(player)
		return { ok = false, reason = "credits_paused" }
	end
	local receipt, reason = Retention.claimChest(data, clock(), rankOf(data))
	if not receipt then
		notify(player, "Message", Retention.REASON_TEXT[reason] or "Coffre indisponible.")
		Progress.push(player)
		return { ok = false, reason = reason }
	end
	local ok = pcall(function()
		data.Coins = math.min(data.Coins, Profile.MAX_COINS)
		DataService.markDirty(player)
	end)
	if not ok then
		Retention.undo(data, receipt)
		Progress.push(player)
		return { ok = false, reason = "server_error" }
	end
	task.spawn(DataService.save, player)
	notify(player, "Message", Retention.chestMessage(receipt.Gained))
	Progress.push(player)
	return { ok = true, gained = receipt.Gained }
end

-- Tirage des variantes d'une course (Track:SetContext) : gate "intro" tant que le joueur debute (aucune ile terminee et
-- moins de GameConfig.Variants.FullUnlockSpecies especes possedees), niveau d'exploration de l'ile courante.
function Progress.variantGate(data)
	local done = 0
	for _ in pairs(Progress.islandsDone(data)) do
		done += 1
	end
	local level = (Progress.exploreLevels(data))[Progress.activeIsland(data)] or 1
	return {
		Gate = Variants.gateFor(done, #(data.Discovered or {}), GameConfig),
		Level = math.min(level, 5),
	}
end

-- Fin de course : missions en partie, compteurs de progression et evenements. L'argent de course (caisses d'argent, D11) est
-- deja credite pendant la course : info.CoinsRun = pieces de caisses encaissees. Ni distance ni capture ne rapportent de
-- pieces. Retourne les pieces creditees ici (missions en partie).
-- Choix « pieces de course = jeu local » : les missions de course sont creditees meme pendant un gel du verrou de session
-- (petit montant fixe par partie, une fois par partie, delta de SaveMerge) ; les gains hors course sont, eux, geles.
function Progress.onRunEnd(player, info)
	local data = DataService.data(player)
	local st = states[player]
	if not data or not st then
		return 0
	end
	local wallet = walletOf(data)
	local ent = info.Entitlements or {}
	local missionCoins = 0
	-- Missions en partie : pieces + XP par mission, une fois par partie. Ne debloquent aucun niveau.
	for _, id in ipairs(RunMissions.evaluate(info)) do
		local mission = RunMissions.find(id)
		Economy.addCoins(wallet, RunMissions.DEFAULT_REWARD.Coins)
		missionCoins += RunMissions.DEFAULT_REWARD.Coins
		data.XP = math.min((data.XP or 0) + RunMissions.DEFAULT_REWARD.XP, 1e12)
		data.RunMissions = data.RunMissions or {}
		data.RunMissions[id] = math.min((data.RunMissions[id] or 0) + 1, 1000000)
		if mission then
			notify(
				player,
				"Message",
				"MISSION : " .. mission.Label .. " (+" .. RunMissions.DEFAULT_REWARD.Coins .. " pièces)"
			)
		end
	end
	storeWallet(data, wallet)
	local rest = math.floor(info.Distance - info.DistanceReported)
	if rest > 0 then
		Progress.event(player, { type = "distance", amount = rest })
	end
	if info.CoinsRun > 0 then
		Progress.event(player, { type = "coins", amount = info.CoinsRun })
	end
	if MissionCycle.countsAsExploration(info.Distance) then
		-- exploration d'au moins MIN_EXPLORE_DISTANCE m : une course quittee aussitot ne valide aucune mission
		Progress.event(player, { type = "finish_run", animal = info.Animal })
	end
	-- Resume de la course (v98 S4) : missions « en UNE course » (record) et cumul de sauts. Valeurs serveur.
	Progress.event(player, {
		type = "run",
		distance = info.Distance,
		swaps = info.Swaps,
		distinct = info.DistinctAnimals,
		duration = info.Duration,
	})
	-- Progression savane : pieces gagnees en course (caisses d'argent) et meilleurs resultats par exploration.
	data.CoinsEarned = math.min((data.CoinsEarned or 0) + math.max(0, info.CoinsRun or 0), 1e12)
	-- XP (defaut D4) : 10 points par 100 m parcourus dans l'exploration.
	data.XP = math.min(
		(data.XP or 0) + math.floor(10 * math.floor(math.max(0, info.Distance or 0) / 100) * (ent.XPMult or 1)),
		1e12
	)
	local rm = data.RunMax or { DistinctAnimals = 0, Distance = 0, Swaps = 0 }
	rm.DistinctAnimals = math.max(rm.DistinctAnimals or 0, math.min(info.DistinctAnimals or 0, 1000))
	rm.Distance = math.max(rm.Distance or 0, math.min(info.Distance or 0, 1e7))
	rm.Swaps = math.max(rm.Swaps or 0, math.min(info.Swaps or 0, 1000))
	-- Objectifs des iles de course 2 a 5 : meilleure duree d'exploration (survie, en secondes) et explorations terminees
	-- sans seconde chance (compteur cumule).
	rm.Survival = math.max(rm.Survival or 0, math.min(math.floor(math.max(0, info.Duration or 0)), 1000000))
	if info.Distance >= 1 and not info.Revived then
		rm.CleanRuns = math.min((rm.CleanRuns or 0) + 1, 1000000)
	end
	data.RunMax = rm
	-- Compteurs de l'ILE de la course (progression par ile) : pieces gagnees et meilleurs resultats par exploration.
	IslandProgress.recordRunEnd(data, info.Island or Progress.activeIsland(data), {
		Distance = info.Distance,
		DistinctAnimals = info.DistinctAnimals,
		Swaps = info.Swaps,
		Duration = info.Duration,
		Revived = info.Revived,
		Coins = math.max(0, info.CoinsRun or 0),
		-- v103 : « course sans seconde chance » = exploration VALIDE (meme seuil que l'objectif Explorations)
		MinDistance = Progress.exploreMin(data, info.Island or Progress.activeIsland(data)),
	})
	DataService.markDirty(player)
	Progress.checkLevels(player)
	return missionCoins
end

-- Limite de cadence par joueur : evite le spam de requetes.
local function throttled(st)
	local t = os.clock()
	if t - st.LastRequest < REQUEST_INTERVAL then
		return true
	end
	st.LastRequest = t
	return false
end

function Progress.upgrade(player, species)
	local st, data = states[player], DataService.data(player)
	if not st or not data or ZooService.isLoading(player) or throttled(st) then
		return
	end
	if ZooService.isReady(player) then
		local r = ZooService.handle(player, { action = "upgrade", species = species })
		if r and r.ok then
			Progress.event(player, { type = "habitat_upgrade" })
			Progress.checkLevels(player)
			task.spawn(DataService.save, player)
			notify(player, "Message", "Habitat amélioré !")
		elseif r then
			notify(player, "Message", "Amélioration impossible : " .. tostring(r.reason))
		end
		Progress.push(player)
		return
	end
	local result = Zoo.handleUpgrade(st.Zoo, { species = species }, data.Coins, clock())
	if result.ok then
		data.Coins = result.coins
		DataService.markDirty(player)
		Progress.event(player, { type = "habitat_upgrade" })
		Progress.checkLevels(player)
		task.spawn(DataService.save, player)
		notify(player, "Message", "Habitat amélioré !")
	else
		notify(player, "Message", "Amélioration impossible : " .. tostring(result.reason))
	end
	Progress.push(player)
end

function Progress.collect(player)
	local st, data = states[player], DataService.data(player)
	if not st or not data or ZooService.isLoading(player) or throttled(st) then
		return
	end
	if creditsPaused(player) then
		Progress.push(player)
		return
	end
	if ZooService.isReady(player) then
		local r = ZooService.handle(player, { action = "collect" })
		if r and r.ok and (r.gained or 0) > 0 then
			task.spawn(DataService.save, player)
			notify(player, "Message", "Zoo : +" .. r.gained .. " pièces")
		elseif r and r.reason == "save_failed" then
			notify(player, "Message", "Sauvegarde du zoo impossible, réessaie dans un instant.")
		elseif r then
			notify(player, "Message", "Le zoo n'a encore rien rapporté.")
		end
		Progress.push(player)
		return
	end
	local gained = Zoo.collect(st.Zoo, clock())
	if gained > 0 then
		local wallet = walletOf(data)
		Economy.addCoins(wallet, gained)
		storeWallet(data, wallet)
		DataService.markDirty(player)
		task.spawn(DataService.save, player)
		notify(player, "Message", "Zoo : +" .. gained .. " pièces")
	else
		notify(player, "Message", "Le zoo n'a encore rien rapporté.")
	end
	Progress.push(player)
end

function Progress.claim(player, id)
	local st, data = states[player], DataService.data(player)
	if not st or not data or throttled(st) then
		return
	end
	if creditsPaused(player) then
		Progress.push(player)
		return
	end
	local ok, result = MissionBoard.claim(st.Board, id, clock(), data.MuleUntil or 0, tierOf(data))
	if ok then
		local wallet = walletOf(data)
		Economy.applyMissionReward(wallet, result)
		storeWallet(data, wallet)
		DataService.markDirty(player)
		task.spawn(DataService.save, player)
		notify(
			player,
			"Message",
			(MissionBoard.isCycle(id) and "Récompense du jour : +" or "Succès réclamé : +")
				.. (result.coins + Economy.gemsToCoins(result.gems)) -- anciennes gemmes converties en pieces (D5)
				.. " pièces"
				.. (result.mult > 1 and " (Mule x" .. result.mult .. ")" or "")
		)
	else
		notify(player, "Message", "Mission non réclamable : " .. tostring(result))
	end
	Progress.push(player)
end

-- Ouverture d'une caisse de niveau (lot 6). Le client n'envoie que la cle (« Palier@Ile ») ; le contenu est fixe cote
-- serveur (LevelCrates : pieces seulement). Le compteur est decremente avant le credit, puis la sauvegarde est lancee.
-- Retourne { Ok, Key, Tier, Island, Coins } ou { Ok = false, Reason }.
function Progress.openCrate(player, key)
	local st, data = states[player], DataService.data(player)
	if not st or not data then
		return { Ok = false, Reason = "profil_absent" }
	end
	-- Verrou de session non confirme : la caisse verse des pieces, donc gel (rien n'est consomme, la caisse reste ouvrable).
	if creditsPaused(player) then
		Progress.push(player)
		return { Ok = false, Reason = "credits_paused" }
	end
	local opened, reason = LevelCrates.open(data, key)
	if opened == nil then
		return { Ok = false, Reason = reason }
	end
	DataService.markDirty(player)
	task.spawn(DataService.save, player)
	notify(
		player,
		"Message",
		string.format(
			"CAISSE %s (%s) : +%d pièces",
			LevelCrates.Names[opened.Tier],
			Islands.name(opened.Island),
			opened.Coins
		)
	)
	Progress.push(player)
	return { Ok = true, Key = opened.Key, Tier = opened.Tier, Island = opened.Island, Coins = opened.Coins }
end

-- Equipement d'un skin POSSEDE (droit ecrit par ProcessReceipt). Le client n'envoie que (espece, identifiant) ;
-- skinId = nil retire le skin. Renvoie (ok, raison).
local lastEquip = setmetatable({}, { __mode = "k" })
function Progress.equipSkin(player, species, skinId)
	if not table.find(Variants.Species, species) then
		return false, "espece inconnue"
	end
	local now = os.clock()
	if lastEquip[player] and now - lastEquip[player] < 0.3 then
		return false, "trop rapide"
	end
	lastEquip[player] = now
	local data = DataService.data(player)
	if not data then
		return false, "profil absent"
	end
	data.Skins = Skins.clean(data.Skins)
	data.EquippedSkins = Skins.cleanEquipped(data.EquippedSkins, data.Skins)
	local ok, reason = Skins.equip(data.EquippedSkins, data.Skins, species, skinId)
	if ok then
		DataService.markDirty(player)
		Progress.push(player)
	end
	return ok, reason
end

function Progress.request(player)
	local st = states[player]
	if st and not throttled(st) then
		Progress.push(player)
	end
end

-- Ouverture d'une zone du zoo-bateau. Retourne true si ouverte (le serveur reconstruit alors le bateau).
-- Une visite du zoo (ouverture du bateau par le bouton ZOO) compte pour l'objectif Visits.
-- Compteurs V2 : une exploration terminee, une capture, et le meilleur nombre d'especes montees dans une exploration.
-- Retours v103 : `distance` (m, valeur serveur) donnee = l'exploration ne compte que si elle atteint le seuil de l'ile au
-- niveau courant (ProgressionTables.minExploreDistance) ; sinon un message l'explique. Le compteur GLOBAL (statistiques,
-- tutoriel, « a deja joue ») compte toute course, comme avant. Sans distance (anciens appels) : compte toujours.
-- Retourne true si l'exploration compte pour l'ile.
function Progress.addExploration(player, island, distance)
	local data = DataService.data(player)
	if not data then
		return false
	end
	local isl = island or Progress.activeIsland(data)
	data.Explorations = math.min((data.Explorations or 0) + 1, 1000000) -- statistique globale : toute course hors tutoriel
	if distance ~= nil then
		local level = Progress.exploreLevelOf(data, isl)
		if not ProgressionTables.countsAsExploration(isl, level, distance) then
			local min = ProgressionTables.minExploreDistance(isl, level)
			notify(
				player,
				"Message",
				string.format("Course trop courte : une exploration compte à partir de %d m", min)
			)
			DataService.markDirty(player)
			return false
		end
	end
	IslandProgress.recordExploration(data, isl)
	DataService.markDirty(player)
	Progress.checkLevels(player)
	return true
end

-- Espece RENCONTREE (a portee de vue, decidee par le serveur) : une fois par espece. Retourne true si nouvelle.
function Progress.markSeen(player, name)
	local data = DataService.data(player)
	if data and IslandProgress.markSeen(data, name) then
		DataService.markDirty(player)
		Progress.checkLevels(player)
		Progress.push(player)
		return true
	end
	return false
end

-- known = vrai si l'animal (variante) etait deja possede : compteurs de progression inchanges, mais aucune XP (v98 S11).
function Progress.addCapture(player, rideCount, name, reward, island, known)
	local data = DataService.data(player)
	if data then
		IslandProgress.recordCapture(data, island or Progress.activeIsland(data), name, rideCount, reward)
		data.Captures = math.min((data.Captures or 0) + 1, 1000000)
		data.BestRides = math.max(data.BestRides or 0, math.min(rideCount or 0, 1000))
		if
			type(name) == "string"
			and not table.find(data.CapturedSpecies or {}, name)
			and #(data.CapturedSpecies or {}) < Profile.MAX_LIST
		then
			table.insert(data.CapturedSpecies, name)
		end
		data.CoinsEarned = math.min((data.CoinsEarned or 0) + math.max(0, reward or 0), 1e12)
		if not known then
			data.XP = math.min((data.XP or 0) + 5, 1e12) -- XP (defaut D4) : 5 points par capture d'une nouveaute
		end
		DataService.markDirty(player)
		Progress.checkLevels(player)
	end
end

-- Progression des iles de course (V6) : moteur Objectives, table ProgressionTables.Islands[ile], etat lu dans le profil.
-- Iles dans l'ordre ProgressionTables.Order = Islands.Order (Savane, Jungle, Montagnes glacees, Terrains polaires, Antique).
-- Une ile convertie par rang est terminee si le boss final de l'ancienne ile de meme rang a ete vaincu (Islands.LegacyFinal :
-- position conservee, aucune recompense donnee). L'ile COURANTE est la premiere
-- ouverte dont le boss final n'est pas vaincu (sinon la derniere ouverte) ; la Savane reste donc identique tant que le
-- Lion ancestral n'est pas vaincu. Compteurs : especes decouvertes / capturees et variantes PAR ILE (Dex) ; explorations,
-- pieces gagnees et meilleurs resultats par exploration sont globaux au profil.
local ORDER = ProgressionTables.Order

local function finalTrophy(island)
	local boss = LionBoss.BOSSES[BossRoster.final(island)]
	return boss and boss.Reward.Trophy or nil
end

local function islandCleared(data, island)
	local trophy = finalTrophy(island)
	return (trophy ~= nil and table.find(data.Trophies or {}, trophy) ~= nil)
		or Islands.legacyCleared(island, data.Trophies)
end

-- Ile courante (identifiant).
function Progress.activeIsland(data)
	local active = ORDER[1]
	for _, island in ipairs(ORDER) do
		if not Access.isOpen(island, data) then
			break
		end
		active = island
		if not islandCleared(data, island) then
			break
		end
	end
	return active
end

-- Niveaux des habitats du zoo vivant { espece = niveau } (objectif « N habitats au niveau L »).
local function habitatLevels(data)
	local player = playerOfData[data]
	local st = player and states[player]
	if not st then
		return {}
	end
	local out = {}
	for species, h in pairs(zooOf(player, st).habitats) do
		out[species] = h.level
	end
	return out
end

-- bossReal = true : boss final vaincu pour de bon (trophee du boss), sans la conversion par rang (versement des recompenses).
local function levelStats(data, island, bossReal)
	island = island or Progress.activeIsland(data)
	local defeated
	if bossReal then
		local trophy = finalTrophy(island)
		defeated = trophy ~= nil and table.find(data.Trophies or {}, trophy) ~= nil
	else
		defeated = islandCleared(data, island)
	end
	return IslandProgress.state(data, island, defeated, habitatLevels(data))
end

-- Contexte du module LevelRewards. all = true : toutes les iles (migration) ; sinon seulement les iles ouvertes.
function Progress.levelContext(data, all)
	local islands = {}
	for _, island in ipairs(ORDER) do
		if all or Access.isOpen(island, data) then
			table.insert(islands, island)
		end
	end
	return {
		islands = islands,
		tables = ProgressionTables.Islands,
		legacy = ProgressionTables.Legacy,
		state = function(island)
			return levelStats(data, island, not all)
		end,
		cleared = function(island)
			return islandCleared(data, island)
		end,
	}
end

-- Verse les recompenses des niveaux valides (serveur seul, une fois par niveau : drapeau LevelClaimed). Appelee apres tout
-- evenement qui change un compteur (exploration, capture, rencontre, amelioration d'habitat, boss) et a la connexion.
function Progress.checkLevels(player)
	local data = DataService.data(player)
	if not data or not states[player] then
		return {}
	end
	if not DataService.canCredit(player) then
		return {} -- gel : niveaux verses a la reprise du verrou (Progress.onLockRecovered)
	end
	local granted = LevelRewards.process(data, Progress.levelContext(data, false))
	ZooService.syncLevelRewards(player) -- P3 : jetons (niveaux 2, 4) et decor de fin d'ile (5), une fois, rattrapage compris
	if #granted > 0 then
		DataService.markDirty(player)
		task.spawn(DataService.save, player)
		for _, r in ipairs(granted) do
			-- une caisse gagnee s'ouvre sur la carte (lot 6) : elle est annoncee, avec son contenu fixe
			local crate = r.Crate and (" + caisse " .. LevelCrates.Names[r.Crate] .. " (à ouvrir sur la carte)") or ""
			crate ..= r.Token and " + jeton d'amélioration d'habitat" or ""
			crate ..= r.Decor and " + décor exclusif (sur le pont)" or ""
			notify(
				player,
				"Message",
				string.format("NIVEAU %d VALIDÉ (%s) : +%d pièces%s", r.Level, Islands.name(r.Island), r.Coins, crate)
			)
		end
		Progress.push(player)
	end
	return granted
end

-- Niveau termine ? Un niveau deja valide (drapeau LevelClaimed) ou d'une ile terminee (boss final vaincu) reste valide :
-- la progression ne recule jamais, meme si les quotas changent.
local function levelStatus(level, st, cleared)
	local status = Objectives.levelStatus(level, st)
	for _, item in ipairs(status.Items) do
		if item.Species then
			-- HabitatLevel : nom affiche de l'espece (le client met en forme sans table d'especes)
			local sp = Dex.speciesById(item.Species)
			item.SpeciesName = sp and sp.Name or item.Species
		end
	end
	if cleared and not status.Done then
		for _, item in ipairs(status.Items) do
			item.Have, item.Done, item.Stars = item.Target, true, 3
		end
		status.Done = true
	end
	return status
end

-- Niveau valide pour la progression (affichage, boss, niveau courant) : drapeau, ile terminee ou objectifs remplis.
local function forcedDone(data, island, level)
	return islandCleared(data, island) or LevelRewards.isClaimed(data, island, level.Id)
end

-- Resume des compteurs de l'ile courante pour l'interface (valeurs du serveur).
function Progress.islandSummary(data)
	local island = Progress.activeIsland(data)
	local total = 0
	for _, sp in ipairs(Dex.Species) do
		if Islands.ofZone(sp.Island) == island then
			total += 1
		end
	end
	return IslandProgress.summary(data, island, total)
end

-- Boss propose dans une ile : chaque boss (BossRoster) apparait quand les objectifs de son niveau sont remplis hors
-- « boss vaincu » (sinon le dernier boss ne pourrait jamais apparaitre) et que le precedent est vaincu.
local function bossOf(data, island)
	local st = levelStats(data, island)
	local cleared = islandCleared(data, island)
	return BossRoster.next(island, function(level)
		if cleared then
			return true -- ile terminee (ou convertie terminee) : ses boss restent proposes (premiere victoire, puis rejeu)
		end
		for _, entry in ipairs(BossRoster.list(island)) do
			local boss = entry.Level == level and LionBoss.BOSSES[entry.Boss] or nil
			if boss and table.find(data.Trophies or {}, boss.Reward.Trophy) then
				return true -- boss deja vaincu : son niveau reste valide meme sans compteurs d'ile
			end
		end
		if LevelRewards.isClaimed(data, island, level) then
			return true -- niveau deja valide (recompense versee ou migree)
		end
		local def = ProgressionTables.Islands[island].Levels[level]
		return def ~= nil and Objectives.doneExcept(def, st, "BossDefeated")
	end, function(bossId)
		return LionBoss.BOSSES[bossId].Reward.Trophy
	end, data.Trophies)
end

-- Boss de l'ile courante ; sans boss disponible dans l'ile courante, rejeu du boss de la derniere ile precedente qui en
-- offre un (la Savane reste donc rejouable apres l'ouverture de la Jungle).
-- Retourne (identifiant, "new" | "replay") ou nil.
function Progress.nextBoss(data)
	local active = Progress.activeIsland(data)
	local id, status = bossOf(data, active)
	if id then
		return id, status
	end
	for i = (table.find(ORDER, active) or 1) - 1, 1, -1 do
		local previous, previousStatus = bossOf(data, ORDER[i])
		if previous then
			return previous, previousStatus
		end
	end
	return nil, nil
end

function Progress.bossUnlocked(data)
	return Progress.nextBoss(data) ~= nil
end

-- Niveau courant de l'ile courante (table) et ile terminee.
function Progress.currentLevel(data)
	local id = Progress.activeIsland(data)
	local island = ProgressionTables.Islands[id]
	if islandCleared(data, id) then
		return island.Levels[#island.Levels], true -- ile terminee (boss final vaincu) : tous ses niveaux sont valides
	end
	local st = levelStats(data)
	for _, level in ipairs(island.Levels) do
		if not (forcedDone(data, id, level) or Objectives.levelStatus(level, st).Done) then
			return level, false
		end
	end
	return island.Levels[#island.Levels], true
end

-- Niveaux d'exploration par ile pour l'apparition progressive des especes (SpawnProgression, refonte B) :
-- ile terminee = 99 ; ile courante = son niveau courant (1 a 5) ; autre ile ouverte = 1 ; ile fermee absente.
function Progress.exploreLevels(data)
	local out = {}
	local active = Progress.activeIsland(data)
	for _, island in ipairs(ORDER) do
		if islandCleared(data, island) then
			out[island] = 99
		elseif island == active then
			local level = Progress.currentLevel(data)
			out[island] = level and level.Id or 1
		elseif Access.isOpen(island, data) then
			out[island] = 1
		end
	end
	if not out[ORDER[1]] then
		out[ORDER[1]] = 1
	end
	return out
end

-- Niveau courant (1 a 5) d'une ile pour le seuil d'exploration valide : ile terminee = 5, ile non commencee = 1.
function Progress.exploreLevelOf(data, island)
	local ok, levels = pcall(Progress.exploreLevels, data)
	local level = ok and type(levels) == "table" and levels[island] or 1
	return math.clamp(tonumber(level) or 1, 1, 5)
end

-- Seuil (m) d'une exploration valide sur `island` pour ce profil (ProgressionTables.ExploreMinDistance).
function Progress.exploreMin(data, island)
	return ProgressionTables.minExploreDistance(island, Progress.exploreLevelOf(data, island))
end

-- Niveaux d'exploration des iles OUVERTES en course (Access.isOpen) : base de l'animal de la semaine (retours v103, U4).
-- exploreLevels marque aussi « terminee » (99) une ile dont le trophee final est possede sans qu'elle soit ouverte
-- (anciennes sauvegardes) ; ses especes n'apparaissent pas en course (Access.zones) : jamais animal de la semaine.
function Progress.weekLevels(data)
	return Retention.openLevels(Progress.exploreLevels(data), function(island)
		return Access.isOpen(island, data)
	end)
end

-- Iles ouvertes en course (ordre de progression) : l'album verrouille les especes des autres iles (U4).
function Progress.openIslands(data)
	local out = {}
	for _, island in ipairs(ORDER) do
		if Access.isOpen(island, data) then
			table.insert(out, island)
		end
	end
	return out
end

local function levelName(level)
	return level.Name or ("Niveau " .. tostring(level.Id))
end

-- Recompense affichee sur la carte pour un niveau (lot 4) : pieces et caisse de LevelRewards (memes valeurs que le
-- versement) ; au niveau du boss final, le nom du boss et de la monture exclusive.
function Progress.levelReward(island, level)
	local reward = LevelRewards.reward(island, level.Id)
	if reward == nil then
		return { Coins = RunMissions.DEFAULT_REWARD.Coins, XP = RunMissions.DEFAULT_REWARD.XP, PerMission = true }
	end
	local out =
		{ Level = level.Id, Coins = reward.Coins, Crate = reward.Crate and LevelCrates.Names[reward.Crate] or nil }
	if reward.Final then
		local boss = LionBoss.BOSSES[BossRoster.final(island) or ""]
		if boss then
			out.Boss = boss.Name
			out.Trophy = boss.Reward.AnimalName or boss.Reward.Trophy
		end
	end
	return out
end

-- Chemin de niveaux pour la carte : etat done / current / locked et objectifs avec etoiles.
function Progress.levelPath(player)
	local data = DataService.data(player)
	if not data then
		return nil
	end
	local st = levelStats(data)
	local island = Progress.activeIsland(data)
	local out, currentSet = {}, false
	for _, level in ipairs(ProgressionTables.Islands[island].Levels) do
		local status = levelStatus(level, st, forcedDone(data, island, level))
		local state = "locked"
		if status.Done then
			state = "done"
		elseif not currentSet then
			state = "current"
			currentSet = true
		end
		table.insert(out, {
			Id = level.Id,
			Name = levelName(level),
			State = state,
			Objectives = status.Items,
			Reward = Progress.levelReward(island, level),
		})
	end
	return out
end

-- Niveau courant pour le panneau de quetes.
function Progress.levelInfo(player)
	local data = DataService.data(player)
	if not data then
		return nil
	end
	local level, complete = Progress.currentLevel(data)
	local status =
		levelStatus(level, levelStats(data), complete or forcedDone(data, Progress.activeIsland(data), level))
	return {
		Id = level.Id,
		Name = levelName(level),
		Done = complete,
		Objectives = status.Items,
		Island = Progress.activeIsland(data),
	}
end

-- Zone de l'ile atteinte pendant une exploration : enregistree une fois dans le profil (jamais retiree).
function Progress.zoneReached(player, id)
	local data = DataService.data(player)
	if
		data
		and type(id) == "string"
		and not table.find(data.ZonesReached or {}, id)
		and #(data.ZonesReached or {}) < 64
	then
		data.ZonesReached = data.ZonesReached or {}
		table.insert(data.ZonesReached, id)
		DataService.markDirty(player)
	end
end

-- Game Passes possedes (verifies par le serveur) : cles ShopCatalog, envoyees au client dans la vue.
function Progress.setOwnedPasses(player, keys)
	ownedPassesOf[player] = keys or {}
end

function Progress.clearOwnedPasses(player)
	ownedPassesOf[player] = nil
end

function Progress.addVisit(player)
	local data = DataService.data(player)
	if not data then
		return
	end
	data.Visits = math.min((data.Visits or 0) + 1, 1000000)
	DataService.markDirty(player)
end

function Progress.addBoss(player)
	local data = DataService.data(player)
	if data then
		data.Bosses = math.min((data.Bosses or 0) + 1, 1000000)
		DataService.markDirty(player)
	end
end

-- Iles dont les 5 niveaux sont valides (drapeaux LevelClaimed, migration comprise) : { [ile] = true }. Regle des zones du bateau.
function Progress.islandsDone(data)
	local done = {}
	for _, island in ipairs(Islands.Order) do
		if LevelRewards.islandDone(data, island) then
			done[island] = true
		end
	end
	return done
end

function Progress.unlockZone(player, id)
	local st, data = states[player], DataService.data(player)
	if not st or not data or throttled(st) then
		return false
	end
	local upgrades, done = Hub.upgradeCount(zooOf(player, st)), Progress.islandsDone(data)
	local ok, reason, coins, list = Hub.unlock(data.HubZones, id, data.Coins, upgrades, done)
	if not ok then
		notify(
			player,
			"Message",
			"Zone impossible : " .. tostring(Hub.status(id, data.HubZones, data.Coins, upgrades, done).Label or reason)
		)
		Progress.push(player)
		return false
	end
	data.Coins = coins
	data.HubZones = list
	DataService.markDirty(player)
	task.spawn(DataService.save, player)
	notify(player, "Message", "NOUVELLE ZONE : " .. string.upper(id) .. " — LE BATEAU ÉVOLUE !")
	Progress.push(player)
	return true
end

-- Disposition du bateau : rang et enclos (une espece par enclos, capturee ou non).
function Progress.hubLayout(player)
	local st, data = states[player], DataService.data(player)
	if not st or not data then
		return nil
	end
	local entries = {}
	local level = Progress.currentLevel(data)
	-- Apres la Savane, tous les enclos des zones achetees sont ouverts : changer d'ile ne referme jamais des enclos.
	local slots = Progress.activeIsland(data) == ProgressionTables.Order[1] and Levels.penSlots(level.Id)
		or Levels.allPenSlots()
	-- v95 (R6) : enclos « ??? » seulement pour les especes debloquables au niveau d'exploration actuel de leur ile
	local levels = Progress.weekLevels(data) -- U4 : iles ouvertes seulement (jamais d'enclos « ??? » inatteignable)
	entries = Hub.penEntries(data.HubZones, zooOf(player, st).habitats, function(species)
		local island = IslandProgress.islandOfSpecies(species)
		return island ~= nil and levels[island] ~= nil and SpawnProgression.discoverable(species, levels[island])
	end)
	local shown = {}
	for i = 1, math.min(#entries, slots) do
		shown[i] = entries[i]
	end
	return { Tier = Hub.tier(data.HubZones), Level = level.Id, Entries = shown }
end

return Progress
