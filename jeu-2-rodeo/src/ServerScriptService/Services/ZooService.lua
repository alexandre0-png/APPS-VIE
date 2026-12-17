-- ZooService : zoo evolutif d'un joueur cote serveur (DataStore "WildRush_Zoo_V1", cle "Zoo_<UserId>").
-- Logique : ZooState/Habitats/ZooLayout/Visitors/ZooActions/ZooSave (ReplicatedStorage/WildRush, pures et testees sous Lune).
-- Ici : chargement avec reessais, migration de l'ancien zoo, avance des visiteurs, actions client validees, sauvegarde.
-- Regles : un zoo dont le chargement a echoue n'est JAMAIS ecrit ; une version future n'est jamais ecrasee ;
-- le client n'envoie que { action, identifiants, cases } ; les pieces viennent du profil serveur.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local okMarket, MarketplaceService = pcall(function()
	return game:GetService("MarketplaceService")
end)

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local Profile = require(WildRush:WaitForChild("Profile"))
local SaveRetry = require(WildRush:WaitForChild("SaveRetry"))
local ZooState = require(WildRush:WaitForChild("ZooState"))
local Habitats = require(WildRush:WaitForChild("Habitats"))
local PerkRuntime = require(WildRush:WaitForChild("PerkRuntime"))
local Layout = require(WildRush:WaitForChild("ZooLayout"))
local Visitors = require(WildRush:WaitForChild("Visitors"))
local ZooActions = require(WildRush:WaitForChild("ZooActions"))
local ZooSave = require(WildRush:WaitForChild("ZooSave"))
local ZooShop = require(WildRush:WaitForChild("ZooShop"))
local ZooName = require(WildRush:WaitForChild("ZooName"))
local ShopCatalog = require(WildRush:WaitForChild("ShopCatalog"))
local ZooIncome = require(WildRush:WaitForChild("ZooIncome"))
local Variants = require(WildRush:WaitForChild("Variants"))
local Hub = require(WildRush:WaitForChild("Hub"))
local ReturnCalendar = require(WildRush:WaitForChild("ReturnCalendar"))
local LevelRewards = require(WildRush:WaitForChild("LevelRewards"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local PassVerify = require(script.Parent:WaitForChild("PassVerify"))

local SaveCfg = GameConfig.Save

local ZooService = {}

local records = {} -- [player] = { State, Status, Failed, Dirty, Saving, LastRequest, Active, Counter }
local notify = function() end

local store = nil
local storeError = nil
do
	local ok, err = pcall(function()
		store = DataStoreService:GetDataStore(SaveCfg.ZooStoreName)
	end)
	if not ok then
		storeError = tostring(err)
		warn("[WildRush] DataStore du zoo indisponible :", storeError)
	end
end

local REQUEST_INTERVAL = 0.15
local TOKEN_INTERVAL = 1 -- jeton d'amelioration (P3) : une utilisation par seconde au plus, et une seule a la fois

function ZooService.init(sender)
	notify = sender
end

-- Multiplicateur d'ile des recompenses gratuites du calendrier (lot 7), fourni par Progress (ordre des require) : serveur seulement.
local rewardMultFn = nil
function ZooService.setRewardMult(fn)
	rewardMultFn = fn
end
function ZooService.rewardMult(player)
	local ok, v = pcall(function()
		return rewardMultFn and rewardMultFn(player) or 1
	end)
	return (ok and type(v) == "number" and v == v and v >= 1 and v <= 10) and v or 1
end

local function keyFor(userId)
	return "Zoo_" .. userId
end

-- Ecriture du profil joueur : profil temporaire (mode test Studio) = rien a ecrire, donc « reussi » (jamais d'appel au store).
local function persistProfile(player)
	if DataService.isEphemeral(player) then
		return true
	end
	return DataService.save(player)
end

local function retryOptions()
	return {
		attempts = SaveCfg.Attempts,
		delay = SaveRetry.backoff(SaveCfg.BaseDelay, SaveCfg.MaxDelay),
		wait = task.wait,
	}
end

-- Cles dont l'ecriture en cours a lieu pendant un gel du verrou de session (voir ZooSave.merge, `frozen`).
local frozenKeys = {}
local writer = {
	save = function(_, key, snapshot)
		local rejected = false
		local frozen = frozenKeys[key] == true
		store:UpdateAsync(key, function(old)
			local now = os.time()
			local mine = ZooSave.deserialize(snapshot, now)
			local merged = ZooSave.merge(mine, old, now, frozen)
			if merged == nil then
				rejected = true
			end
			return merged -- nil annule l'ecriture (version future)
		end)
		if rejected then
			error("ecriture refusee : zoo de version superieure")
		end
	end,
}

-- Game Pass « Double pièces du zoo » : possession verifiee par le serveur (jamais par le client). Sans identifiant : non. Apres 3 echecs : nil (inconnu : l'appelant ne retire rien).
local function ownsDoubleZoo(player)
	local product = ShopCatalog.byKey("DoubleZoo")
	if product == nil or product.Id == nil then
		return false
	end
	for attempt = 1, 3 do
		local ok, owns = pcall(function()
			return game:GetService("MarketplaceService"):UserOwnsGamePassAsync(player.UserId, product.Id)
		end)
		if ok then
			return owns == true
		end
		task.wait(attempt) -- reessai avec delai croissant
	end
	return nil
end

-- Achat du Game Pass en jeu : PromptGamePassPurchaseFinished peut etre forge par un client. RIEN n'est accorde sur
-- l'evenement : le bonus n'est donne qu'apres UserOwnsGamePassAsync == true. Si la lecture echoue (reseau), rien n'est
-- accorde maintenant et la verification est reessayee plus tard. Un delai minimal separe deux declenchements par joueur.
-- Une possession confirmee par la lecture de connexion (rec.DoubleZooConfirmed) court-circuite la verification.
do
	local ok, Market = pcall(function()
		return game:GetService("MarketplaceService")
	end)
	if ok and Market and Market.PromptGamePassPurchaseFinished then
		Market.PromptGamePassPurchaseFinished:Connect(function(player, passId, wasPurchased)
			local product = ShopCatalog.byKey("DoubleZoo")
			local rec = records[player]
			if not (wasPurchased and rec and product and passId == product.Id) then
				return
			end
			if player.Parent ~= Players or rec.DoubleZooConfirmed or rec.DoubleZooVerifying then
				return
			end
			local clock = os.clock()
			if not PassVerify.allowTrigger(rec.DoubleZooLastTrigger, clock) then
				return -- declenchement trop rapproche : ignore
			end
			rec.DoubleZooLastTrigger = clock
			rec.DoubleZooVerifying = true
			task.spawn(function()
				local outcome = PassVerify.runRetrying({
					wait = task.wait,
					check = function()
						return pcall(function()
							return Market:UserOwnsGamePassAsync(player.UserId, product.Id)
						end)
					end,
					isGone = function()
						return player.Parent ~= Players or records[player] ~= rec
					end,
					isConfirmed = function()
						return rec.DoubleZooConfirmed == true
					end,
					onConfirm = function()
						rec.DoubleZooConfirmed = true
						rec.DoubleZoo = true -- accorde seulement ici, apres la reponse « vrai » du serveur Roblox
					end,
					onRevoke = function()
						warn(("[WildRush] Game Pass DoubleZoo non possede par %s : rien accorde"):format(player.Name))
					end,
				})
				rec.DoubleZooVerifying = false
				if outcome == "unknown" then
					warn(
						("[WildRush] DoubleZoo : verification impossible pour %s, rien accorde (relue a la connexion)"):format(
							player.Name
						)
					)
				end
			end)
		end)
	end
end

-- Bonus de variantes possedees par espece (+3 / +6 / +10 / +20 %, plafonne a +50 %) : lu dans le profil, jamais du client.
local function variantBonusFor(player)
	local data = DataService.data(player)
	return ZooIncome.variantBonuses(data and data.Variants or {}, function(id)
		local v = Variants.get(id)
		return v and v.Species, v and v.Rarity
	end)
end

local function advanceOpts(player)
	return { variantBonus = variantBonusFor(player) }
end

local function seedFor(player, rec)
	rec.Counter += 1
	return os.time() * 1000 + player.UserId + rec.Counter
end

local function failedRecord()
	return {
		State = ZooState.new(os.time()),
		Status = "new",
		Failed = true,
		Dirty = false,
		Saving = false,
		LastRequest = -math.huge,
		Active = 0,
		Counter = 0,
	}
end

-- Donnees du profil UTILISABLES : DataService.data renvoie aussi les donnees d'un profil dont le chargement a echoue
-- (jamais sauvegarde). Dans ce cas le zoo est marque en echec et rien n'est credite ni debite.
local function liveData(player)
	local profile = DataService.get(player)
	if profile and profile.Failed then
		local rec = records[player]
		if rec then
			rec.Failed = true
			rec.Loading = false
		end
		return nil
	end
	return DataService.data(player)
end

-- Charge le zoo (bloquant : a appeler dans un thread, APRES DataService.load). Retourne true si utilisable.
function ZooService.attach(player)
	local data = DataService.data(player)
	if not data then
		return false
	end
	local profile = DataService.get(player)
	if profile and (profile.Failed or profile.LockBusy) then
		-- profil non sauvegardable : aucun zoo utilisable (jamais de credit dans un profil qui ne sera pas ecrit)
		records[player] = failedRecord()
		return false
	end
	local now = os.time()
	local rec = {
		State = ZooState.new(now),
		Status = "new",
		Failed = false,
		Loading = true, -- tant que le chargement n'est pas termine : aucune action, aucune ecriture
		Dirty = true,
		Saving = false,
		LastRequest = -math.huge,
		Active = 0,
		Counter = 0,
	}
	records[player] = rec
	local result
	if profile and profile.Ephemeral == true then
		-- mode test Studio (profil temporaire) : zoo neuf en memoire, aucune lecture ni ecriture de DataStore
		rec.Ephemeral = true
		result = { status = "empty" }
	else
		if not store then
			rec.Failed = true
			warn("[WildRush] zoo non charge pour " .. player.Name .. " : " .. tostring(storeError))
			return false
		end
		result = SaveRetry.load({
			load = function(_, key)
				return store:GetAsync(key)
			end,
		}, keyFor(player.UserId), retryOptions())
	end
	if records[player] ~= rec then
		return false -- le joueur est parti pendant le chargement
	end
	if result.status == "failed" then
		rec.Failed = true
		warn("[WildRush] chargement du zoo echoue pour " .. player.Name .. " : zoo non sauvegarde")
		return false
	elseif result.status == "ok" then
		local parsed, state, status = pcall(ZooSave.deserialize, result.data, now)
		if not parsed then
			rec.Failed = true
			warn("[WildRush] zoo illisible pour " .. player.Name .. " : " .. tostring(state))
			return false
		end
		rec.State, rec.Status = state, status
		if not ZooSave.canSave(rec.Status) then
			rec.Failed = true
			warn("[WildRush] zoo de version superieure pour " .. player.Name .. " : jamais reecrit")
			return false
		end
	else
		rec.State = ZooState.new(now)
		ZooSave.migrateLegacy(rec.State, data.Zoo) -- ancien zoo du profil : lecture seule, conserve tel quel
	end
	local built, err = pcall(function()
		local state = rec.State
		for _, name in ipairs(data.Discovered) do
			Habitats.unlock(state, name) -- une espece decouverte a toujours son habitat (inconnues ignorees)
		end
		for _, name in ipairs(Hub.starterSpeciesFor(data, result.status == "ok")) do
			Habitats.unlock(state, name)
		end
		Layout.ensureDefault(state)
		Layout.autoPlaceAll(state)
		-- D12 : hors ligne a 50 %, plafond 4 h (coffre 5 h / 6 h), verse dans la caisse ; lastTick avance avant le credit.
		rec.Offline = Visitors.offline(state, now, advanceOpts(player))
	end)
	if not built then
		rec.Failed = true
		warn("[WildRush] zoo illisible pour " .. player.Name .. " : " .. tostring(err))
		return false
	end
	task.spawn(function()
		local owns = ownsDoubleZoo(player) -- verification en arriere-plan : ne retarde pas le chargement du zoo
		if owns == true then
			rec.DoubleZooConfirmed = true -- confirme par Roblox : jamais retire par la verification d'achat
		end
		if owns ~= nil and not rec.DoubleZoo then
			rec.DoubleZoo = owns -- un achat survenu pendant la verification n'est jamais efface
		end
	end)
	rec.Loading = false
	rec.Dirty = true
	-- decor exclusif du Pack Premier Rodeo : livre au recu ; ici, rattrapage si le zoo n'etait pas disponible a ce moment
	ZooShop.reconcilePacks(rec.State, data.OneTimePacks)
	return true
end

function ZooService.get(player)
	local rec = records[player]
	return rec and rec.State or nil
end

-- Appele si l'attache a leve une erreur imprevue : le zoo est inutilisable et JAMAIS ecrit.
function ZooService.markFailed(player)
	local rec = records[player]
	if rec then
		rec.Failed = true
		rec.Loading = false
	elseif DataService.get(player) then
		-- aucun zoo attache (profil en echec / session ailleurs) : enregistrement en echec, jamais ecrit
		records[player] = failedRecord()
	end
end

function ZooService.isLoading(player)
	local rec = records[player]
	return rec ~= nil and rec.Loading == true and not rec.Failed
end

function ZooService.isReady(player)
	local rec = records[player]
	return rec ~= nil and not (rec.Failed or rec.Loading)
end

-- Vue complete pour l'interface.
function ZooService.view(player)
	local rec = records[player]
	if not rec then
		return nil
	end
	local data = DataService.data(player)
	local view = ZooActions.view(rec.State, {
		now = os.time(),
		active = rec.Active,
		offline = rec.Offline,
		nameCredits = data and data.ZooNameCredits or 0,
		rewardMult = ZooService.rewardMult(player),
	})
	view.Failed = rec.Failed
	view.Ephemeral = rec.Ephemeral == true -- mode test Studio : le client affiche la banniere « rien n'est sauvegarde »
	return view
end

function ZooService.push(player)
	local view = ZooService.view(player)
	if view then
		notify(player, "ZooView", view)
	end
end

-- Capture d'une espece : habitat + enclos automatique.
function ZooService.onCapture(player, species)
	local rec = records[player]
	if not rec or (rec.Failed or rec.Loading) then
		return
	end
	if Habitats.unlock(rec.State, species) then
		Layout.autoPlacePen(rec.State, species)
		rec.Dirty = true
	end
end

-- Avantages d'habitat de la course (PerkRuntime.fromState) : relus de l'etat serveur du zoo a chaque depart de course.
-- Table vide si le zoo n'est pas pret (chargement, echec) : la course se joue alors sans avantage.
function ZooService.runPerks(player)
	local rec = records[player]
	if not rec or (rec.Failed or rec.Loading) then
		return {}
	end
	return PerkRuntime.fromState(rec.State)
end

-- Multiplicateurs d'apparition par espece : bonus de rarete des habitats x SpawnMult de l'habitat (PerkRuntime), borne a 3.
-- perks (optionnel) : resultat de runPerks deja calcule. nil si aucun bonus.
function ZooService.spawnWeights(player, perks)
	local rec = records[player]
	if not rec or (rec.Failed or rec.Loading) then
		return nil
	end
	return PerkRuntime.spawnWeights(rec.State, perks or PerkRuntime.fromState(rec.State))
end

-- Actions qui creditent des pieces : refusees tant que DataService.canCredit est faux (verrou de session).
local CREDIT_ACTIONS =
	{ collect = true, calendarClaim = true, calendarReward = true, returnClaim = true, useToken = true }
local CALENDAR_PAY = { calendarClaim = true, calendarReward = true, returnClaim = true }

-- « Calendrier de retour » : resume pour la pastille rouge du bateau (Progress.view). nil si le zoo n'est pas pret.
-- Retours v103 (U2) : la pastille reflete EXACTEMENT ce que returnClaim accepterait maintenant : 0 si les credits sont
-- geles (verrou de session, DataService.canCredit faux) ou si l'horloge serveur est en arriere (clock_back).
function ZooService.calendarBadge(player)
	local rec = records[player]
	if not rec or rec.Failed or rec.Loading or not liveData(player) then
		return nil
	end
	local now = os.time()
	local ok, ready = pcall(ReturnCalendar.readyCount, rec.State, now)
	if not ok then
		return nil
	end
	local paused = not DataService.canCredit(player)
	local clockBack = now < (ReturnCalendar.ensure(rec.State).lastAt or 0)
	return {
		Ready = (paused or clockBack) and 0 or ready,
		Streak = ReturnCalendar.liveStreak(rec.State, now),
		Paused = paused or nil,
	}
end

-- Refus explicite d'une reclamation du calendrier (jamais de silence cote client).
local function refuseClaim(player, request, reason)
	if type(request) == "table" and request.action == "returnClaim" then
		notify(player, "ZooResult", { Action = "returnClaim", Ok = false, Reason = reason })
	end
end

-- Demande du client : { action = "...", ... }. Seuls les identifiants et cases sont lus.
function ZooService.handle(player, request)
	local rec = records[player]
	local data = liveData(player)
	if not rec then
		refuseClaim(player, request, "loading") -- zoo pas encore attache (chargement de la sauvegarde)
		return
	end
	if not data then
		if rec.Failed and type(request) == "table" then
			if request.action == "view" then
				ZooService.push(player)
				return nil
			end
			notify(player, "ZooResult", { Action = request.action, Ok = false, Reason = "save_unavailable" })
			return { ok = false, reason = "save_unavailable" }
		end
		refuseClaim(player, request, "loading")
		return
	end
	local t = os.clock()
	if t - rec.LastRequest < REQUEST_INTERVAL then
		refuseClaim(player, request, "busy") -- demande trop rapprochee : refusee, mais le client le sait
		return
	end
	rec.LastRequest = t
	if type(request) ~= "table" or type(request.action) ~= "string" then
		return
	end
	if request.action == "view" then
		ZooService.push(player)
		return nil
	end
	if rec.Failed or rec.Loading then
		notify(player, "ZooResult", { Action = request.action, Ok = false, Reason = "save_unavailable" })
		return { ok = false, reason = "save_unavailable" }
	end
	if request.action == "rename" then
		return ZooService.rename(player, request.name)
	end
	if request.action == "returnClaim" then
		-- cadence propre au calendrier (en plus de REQUEST_INTERVAL) et une seule reclamation a la fois (ecriture en cours)
		local c = os.clock()
		if rec.Collecting or c - (rec.LastCalendar or -math.huge) < ReturnCalendar.CLAIM_INTERVAL then
			notify(player, "ZooResult", { Action = request.action, Ok = false, Reason = "busy" })
			return { ok = false, reason = "busy" }
		end
		rec.LastCalendar = c
	end
	if request.action == "useToken" then
		-- jeton (P3) : cadence propre et une seule utilisation a la fois (ecriture de la sauvegarde en cours)
		local c = os.clock()
		if rec.Collecting or c - (rec.LastToken or -math.huge) < TOKEN_INTERVAL then
			notify(player, "ZooResult", { Action = request.action, Ok = false, Reason = "busy" })
			return { ok = false, reason = "busy" }
		end
		rec.LastToken = c
	end
	if CREDIT_ACTIONS[request.action] and not DataService.canCredit(player) then
		-- verrou de session non confirme : aucun encaissement ni recompense (la caisse et le jour restent intacts)
		notify(player, "ZooResult", { Action = request.action, Ok = false, Reason = "credits_paused" })
		return { ok = false, reason = "credits_paused" }
	end
	local now = os.time()
	local rng = ZooState.rng(seedFor(player, rec))
	Visitors.advance(rec.State, now, rng, advanceOpts(player)) -- les revenus sont a jour avant toute action
	local called, result = pcall(ZooActions.handle, rec.State, request, {
		coins = data.Coins,
		now = now,
		rng = rng,
		collectMultiplier = rec.DoubleZoo and 2 or 1,
		rewardMult = ZooService.rewardMult(player),
	})
	if not called then
		warn("[WildRush] erreur d'action du zoo : " .. tostring(result))
		result = { ok = false, reason = "server_error", coins = data.Coins }
	end
	if result.ok and request.action == "collect" and (result.gained or 0) > 0 then
		rec.Collecting = true -- flush attend la fin de l'encaissement (ecriture du zoo puis credit des pieces)
		-- encaissement : la caisse a zero doit etre ecrite AVANT de crediter les pieces (sinon un rejoin rapide ou un
		-- plantage rejouerait la meme caisse). Echec d'ecriture : on annule l'encaissement.
		local waitUntil = os.clock() + 10
		while rec.Saving and os.clock() < waitUntil do
			task.wait(0.1) -- une sauvegarde automatique en cours ne doit pas annuler un encaissement legitime
		end
		local saved = ZooService.save(player)
		if saved and records[player] ~= rec then
			rec.Collecting = false
			return { ok = false, reason = "left" } -- le joueur est parti pendant l'ecriture : plus de profil a crediter
		end
		if not saved then
			rec.State.cash = math.min(rec.State.cash + result.gained / (rec.DoubleZoo and 2 or 1), ZooState.MAX_CASH)
			result = { ok = false, reason = "save_failed", coins = data.Coins }
		end
	end
	if result.ok and request.action == "useToken" then
		-- jeton consomme + niveau monte : ECRITS avant d'etre confirmes (meme regle que le calendrier). Echec d'ecriture :
		-- annulation exacte (jeton rendu, niveau d'avant), rien n'est perdu ni double.
		rec.Collecting = true
		local waitUntil = os.clock() + 10
		while rec.Saving and os.clock() < waitUntil do
			task.wait(0.1)
		end
		local saved = ZooService.save(player)
		if saved and records[player] ~= rec then
			rec.Collecting = false
			return { ok = false, reason = "left" }
		end
		if not saved then
			ZooState.undoToken(rec.State, result.receipt)
			result = { ok = false, reason = "save_failed", coins = data.Coins }
		end
	end
	local calendarPay = result.ok and CALENDAR_PAY[request.action] and (result.gained or 0) > 0
	if calendarPay then
		-- recompense du calendrier : le drapeau `rewarded` doit etre ECRIT avant le credit des pieces (meme regle que
		-- l'encaissement) ; sinon un plantage entre les deux permettrait de la reclamer deux fois.
		rec.Collecting = true
		local waitUntil = os.clock() + 10
		while rec.Saving and os.clock() < waitUntil do
			task.wait(0.1)
		end
		local saved = ZooService.save(player)
		if saved and records[player] ~= rec then
			rec.Collecting = false
			return { ok = false, reason = "left" }
		end
		if not saved then
			if result.receipt then
				ReturnCalendar.undo(rec.State, result.receipt) -- annule exactement la reclamation (decor, serie compris)
			else
				rec.State.calendar.rewarded[tostring(request.day)] = nil
			end
			result = { ok = false, reason = "save_failed", coins = data.Coins }
		else
			result.coins = data.Coins + result.gained -- solde ACTUEL + gain (il a pu changer pendant l'ecriture)
		end
	end
	if result.ok and request.action == "collect" then
		rec.Offline = nil -- message de retour acquitte par l'encaissement
		-- le solde a pu changer pendant l'ecriture (autre action, fin de course) : on ajoute le gain au solde ACTUEL
		result.coins = data.Coins + (result.gained or 0)
	end
	if result.ok then
		local coins = math.min(math.max(result.coins, 0), Profile.MAX_COINS)
		if coins ~= data.Coins then
			data.Coins = coins
			DataService.markDirty(player)
			-- pieces et zoo vivent dans deux stores : on ecrit les deux de suite (profil d'abord) pour limiter l'ecart
			task.spawn(function()
				DataService.save(player)
				ZooService.save(player)
			end)
		end
		rec.Dirty = true
	end
	rec.Collecting = false
	notify(player, "ZooResult", {
		Action = request.action,
		Ok = result.ok,
		Reason = result.reason,
		Gained = result.gained,
		Cost = result.cost,
		Level = result.level,
		Uid = result.uid,
		Item = result.item, -- calendrier de retour : decor offert, serie et bonus (affichage seulement)
		Streak = result.streak,
		StreakBonus = result.streakBonus,
		Day = (CALENDAR_PAY[request.action] and type(request.day) == "number") and request.day or nil,
	})
	ZooService.push(player)
	return result
end

-- Recompenses de niveau livrees au ZOO (P3) : jetons d'amelioration (niveaux 2 et 4) et decor de fin d'ile (niveau 5),
-- d'apres les drapeaux LevelClaimed du profil (LevelRewards.zooGrants). Idempotent (une cle par ile et niveau) : appele par
-- Progress.checkLevels a chaque verification, donc aussi a la connexion (rattrapage d'un profil qui avait deja valide ces
-- niveaux). Rien pendant un gel du verrou de session ni si le zoo n'est pas pret. Retour : nombre de livraisons.
function ZooService.syncLevelRewards(player)
	local rec = records[player]
	local data = liveData(player)
	if not rec or not data or rec.Failed or rec.Loading or not DataService.canCredit(player) then
		return 0
	end
	local grants = LevelRewards.zooGrants(data)
	local n = 0
	for _, t in ipairs(grants.Tokens) do
		if ZooState.grantToken(rec.State, t.Island, t.Level) then
			n += 1
		end
	end
	for _, key in ipairs(grants.Decors) do
		if ZooState.grantBonus(rec.State, key) then
			n += 1
		end
	end
	if n > 0 then
		rec.Dirty = true
		task.spawn(ZooService.save, player)
		ZooService.push(player)
	end
	return n
end

-- CHANGEMENT DE NOM DU ZOO ------------------------------------------------------------------------------
-- Le nom n'est applique que contre un credit (ZooNameCredits, ecrit par Purchases sur recu confirme). Le client envoie
-- seulement le texte voulu : le serveur valide (ZooName), filtre (TextService), consomme le credit et sauvegarde.
local PENDING_SECONDS = 600

local function renameReply(player, res)
	notify(player, "ZooResult", { Action = "rename", Ok = res.ok, Reason = res.reason, Name = res.name })
	ZooService.push(player)
	return res
end

-- Filtre Roblox : un nom que le filtre modifie est refuse (jamais remplace par des #).
local function passesTextFilter(player, name)
	local called, filtered = pcall(function()
		return TextService:FilterStringAsync(name, player.UserId):GetNonChatStringForBroadcastAsync()
	end)
	if not called then
		return false, "name_filter_unavailable"
	end
	if filtered ~= name then
		return false, "name_filtered"
	end
	return true, nil
end

local function applyName(player, rec, data, name)
	if rec.Renaming then
		return renameReply(player, { ok = false, reason = "busy" })
	end
	rec.PendingName = nil
	rec.Renaming = true
	local passed, why = passesTextFilter(player, name)
	if not passed then
		rec.Renaming = false
		return renameReply(player, { ok = false, reason = why })
	end
	local before = rec.State.name
	local called, result = pcall(ZooActions.handle, rec.State, { action = "rename", name = name }, {
		coins = data.Coins,
		now = os.time(),
		rng = ZooState.rng(seedFor(player, rec)),
		nameCredits = data.ZooNameCredits,
	})
	if not called or not result.ok then
		rec.Renaming = false
		return renameReply(player, { ok = false, reason = called and result.reason or "server_error" })
	end
	data.ZooNameCredits = math.max((data.ZooNameCredits or 0) - 1, 0)
	rec.Dirty = true
	local waitUntil = os.clock() + 10
	while rec.Saving and os.clock() < waitUntil do
		task.wait(0.1) -- une sauvegarde automatique en cours ne doit pas faire echouer le renommage
	end
	if records[player] ~= rec then
		rec.Renaming = false
		return { ok = false, reason = "left" }
	end
	-- D3 : le credit consomme est sauvegarde AVANT le zoo. Il n'est rendu que si l'ecriture du zoo echoue.
	if not persistProfile(player) then
		rec.State.name = before
		data.ZooNameCredits = (data.ZooNameCredits or 0) + 1
		rec.Dirty = true
		rec.Renaming = false
		return renameReply(player, { ok = false, reason = "save_failed" })
	end
	if not ZooService.save(player) then
		rec.State.name = before
		data.ZooNameCredits = (data.ZooNameCredits or 0) + 1
		DataService.save(player) -- rembourse le credit dans le profil
		rec.Dirty = true
		rec.Renaming = false
		return renameReply(player, { ok = false, reason = "save_failed" })
	end
	rec.Renaming = false
	DataService.markDirty(player)
	task.spawn(DataService.save, player) -- le credit consomme est ecrit au profil
	return renameReply(player, { ok = true, name = result.name })
end

-- Demande du client : valide le texte, puis applique (credit disponible) ou ouvre l'achat (produit en vente).
function ZooService.rename(player, rawName)
	local rec = records[player]
	local data = liveData(player)
	if not rec or not data or rec.Failed or rec.Loading then
		return { ok = false, reason = "save_unavailable" }
	end
	rec.PendingName = nil -- toute nouvelle demande remplace l'ancien nom en attente
	local valid, name = ZooName.validate(rawName)
	if not valid then
		return renameReply(player, { ok = false, reason = name })
	end
	if name == rec.State.name then
		return renameReply(player, { ok = false, reason = "name_same" })
	end
	if (data.ZooNameCredits or 0) >= 1 then
		return applyName(player, rec, data, name)
	end
	local product = ShopCatalog.byKey("ZooRename")
	if not (ShopCatalog.ForSale and product and product.Id and okMarket and MarketplaceService) then
		return renameReply(player, { ok = false, reason = "not_for_sale" }) -- aucun produit en vente : rien a acheter
	end
	local passed, why = passesTextFilter(player, name)
	if not passed then
		return renameReply(player, { ok = false, reason = why }) -- on ne fait jamais payer un nom qui sera refuse
	end
	rec.PendingName = { Name = name, At = os.clock() }
	pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, player, product.Id)
	return renameReply(player, { ok = false, reason = "purchase_started" })
end

-- Appele par le gestionnaire de recu APRES la sauvegarde du credit : applique tout de suite le nom attendu.
function ZooService.onReceiptGranted(userId, decision)
	local grant = decision and decision.Grant
	if not (grant and (grant.ZooNameCredit or grant.BonusDecor)) then
		return
	end
	local player = Players:GetPlayerByUserId(userId)
	local rec = player and records[player]
	local data = player and liveData(player)
	if not rec or not data or rec.Failed or rec.Loading then
		return -- zoo indisponible : le decor sera livre a la connexion (ZooShop.reconcilePacks, d'apres OneTimePacks)
	end
	if grant.BonusDecor and ZooState.grantBonus(rec.State, grant.BonusDecor) then
		rec.Dirty = true
		task.spawn(ZooService.save, player)
	end
	if not grant.ZooNameCredit then
		ZooService.push(player)
		return
	end
	local pending = rec.PendingName
	rec.PendingName = nil
	if pending and os.clock() - pending.At <= PENDING_SECONDS then
		task.spawn(applyName, player, rec, data, pending.Name) -- ne retarde pas la reponse au recu
	else
		ZooService.push(player) -- le credit s'affiche : le joueur choisit son nom quand il veut
	end
end

-- Achat Robux CONFIRME par le gestionnaire de recu (a brancher cote Studio : aucun identifiant ici). Retourne ok, raison.
function ZooService.grantPurchase(player, productKey, receiptId)
	local rec = records[player]
	liveData(player) -- profil en echec : zoo marque en echec, l'achat est represente plus tard
	if not rec or (rec.Failed or rec.Loading) then
		return false, "zoo_unavailable"
	end
	if rec.Ephemeral then
		return false, "ephemeral" -- mode test Studio : aucun achat reel n'est accorde ni confirme
	end
	local ok, reason = ZooShop.grantPurchase(rec.State, productKey, receiptId)
	if ok then
		rec.Dirty = true
		local waitUntil = os.clock() + 10
		while rec.Saving and os.clock() < waitUntil do
			task.wait(0.1) -- une sauvegarde automatique en cours ne doit pas retarder l'octroi
		end
		if not ZooService.save(player) then
			return false, "save_failed" -- ne pas confirmer le recu : il sera represente (idempotent par identifiant de recu)
		end
		ZooService.push(player)
	end
	return ok, reason
end

-- Avance de tous les zoos (visiteurs, revenus, depenses).
local function tickAll()
	for player, rec in pairs(records) do
		if not (rec.Failed or rec.Loading) and rec.State and player.Parent == Players then
			local summary =
				Visitors.advance(rec.State, os.time(), ZooState.rng(seedFor(player, rec)), advanceOpts(player))
			rec.Active = summary.active
			if summary.minutes > 0 then
				rec.Dirty = true
			end
		end
	end
end
ZooService.tick = tickAll

function ZooService.save(player)
	local rec = records[player]
	if rec and rec.Ephemeral and not (rec.Failed or rec.Loading) then
		rec.Dirty = false
		return true -- mode test Studio : l'etat vit en memoire, rien n'est ecrit (jamais d'appel au DataStore)
	end
	if not rec or (rec.Failed or rec.Loading) or not store then
		return false
	end
	if rec.Saving then
		rec.Dirty = true
		return false
	end
	rec.Saving = true
	rec.Dirty = false
	local key = keyFor(player.UserId)
	-- gel du verrou : ecriture permise (achats conserves) mais la caisse ne peut pas etre recreee (ZooSave.merge, frozen)
	frozenKeys[key] = (not DataService.canCredit(player)) or nil
	local result = SaveRetry.save(writer, key, ZooSave.serialize(rec.State), retryOptions())
	frozenKeys[key] = nil
	rec.Saving = false
	if not result.ok then
		rec.Dirty = true
		warn(("[WildRush] sauvegarde du zoo echouee pour %s apres %d essais"):format(player.Name, result.attempts))
	end
	return result.ok
end

function ZooService.flush(player)
	local rec = records[player]
	if not rec then
		return
	end
	local deadline = os.clock() + SaveCfg.CloseTimeout
	while (rec.Saving or rec.Collecting) and os.clock() < deadline do
		task.wait(0.1)
	end
	ZooService.save(player)
end

function ZooService.release(player)
	records[player] = nil
end

function ZooService.flushAll()
	local pending = 0
	for player in pairs(records) do
		pending += 1
		task.spawn(function()
			ZooService.flush(player)
			pending -= 1
		end)
	end
	local deadline = os.clock() + SaveCfg.CloseTimeout
	while pending > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end

task.spawn(function()
	while true do
		task.wait(SaveCfg.ZooTickInterval)
		tickAll()
	end
end)

-- Sauvegarde automatique periodique des zoos modifies (y compris les modes construction et decoration).
task.spawn(function()
	while true do
		task.wait(SaveCfg.AutosaveInterval)
		for player, rec in pairs(records) do
			if rec.Dirty and player.Parent == Players then
				task.spawn(ZooService.save, player)
			end
		end
	end
end)

return ZooService
