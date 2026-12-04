-- Progress : branche Zoo, Missions et Economy (logique pure, ReplicatedStorage/WildRush) sur le profil du joueur.
-- Le client n'envoie que des identifiants (espece, mission) ; soldes, temps et montants viennent du serveur.
-- Les etats vivent en memoire pendant la session ; DataService appelle Progress.sync avant chaque sauvegarde.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local Economy = require(WildRush:WaitForChild("Economy"))
local Missions = require(WildRush:WaitForChild("Missions"))
local Profile = require(WildRush:WaitForChild("Profile"))
local Zoo = require(WildRush:WaitForChild("Zoo"))
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local Variants = require(WildRush:WaitForChild("Variants"))

local DataService = require(script.Parent:WaitForChild("DataService"))

local Progress = {}

local states = {} -- [player] = { Zoo, Missions, LastRequest }
local notify = function() end

local REQUEST_INTERVAL = 0.25

-- notify(player, action, payload) : envoi au client (injecte par le serveur).
function Progress.init(sender)
	notify = sender
	DataService.setBeforeSave(Progress.sync)
end

local function clock()
	return os.time()
end

local function walletOf(data)
	return { coins = data.Coins, gems = data.Gems or 0 }
end

local function storeWallet(data, wallet)
	data.Coins = math.min(wallet.coins, Profile.MAX_COINS)
	data.Gems = math.min(wallet.gems, Profile.MAX_GEMS)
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
	states[player] = { Zoo = zoo, Missions = Missions.fromSaved(data.Missions, t), LastRequest = -math.huge }
	DataService.markDirty(player)
	return true
end

function Progress.release(player)
	states[player] = nil
end

-- Ecrit les etats dans le profil (appele par DataService avant de capturer l'instantane a sauvegarder).
function Progress.sync(player)
	local st = states[player]
	local data = DataService.data(player)
	if not st or not data then
		return
	end
	data.Zoo = Zoo.serialize(st.Zoo)
	data.Missions = {
		version = st.Missions.version,
		dayKey = st.Missions.dayKey,
		daily = st.Missions.daily,
		progress = st.Missions.progress,
		claimed = st.Missions.claimed,
	}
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
	for species, h in pairs(st.Zoo.habitats) do
		habitats[species] = {
			Level = h.level,
			Pending = Zoo.pending(st.Zoo, species, t),
			Income = Zoo.incomePerMinute(species, h.level),
			NextCost = Zoo.nextUpgradeCost(species, h.level),
		}
	end
	local owned, total = Variants.ownedCount(data.Variants, "Buffalo")
	return {
		Coins = data.Coins,
		Gems = data.Gems or 0,
		Zoo = habitats,
		Missions = Missions.view(st.Missions, t),
		Variants = data.Variants,
		BossUnlocked = Variants.bossUnlocked(data.Variants, "Buffalo", GameConfig),
		BossOwned = owned,
		BossNeeded = Variants.bossNeeded("Buffalo", GameConfig),
	}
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
	local done = Missions.applyEvent(st.Missions, event, clock())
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
	local rare = Variants.rarityIndex(variant.Rarity, GameConfig) >= 3
	Progress.event(player, { type = "capture", animal = name, rarity = variant.Rarity, rare = rare })
	if not knownVariant then
		Progress.event(player, { type = "discover" })
	end
	Progress.push(player)
end

-- Fin de course : bonus de distance (Economy.runReward) et evenements. Retourne le bonus en pieces.
function Progress.onRunEnd(player, info)
	local data = DataService.data(player)
	local st = states[player]
	if not data or not st then
		return 0
	end
	local reward = Economy.runReward(info.Distance, {}) -- les captures sont deja payees a la capture
	local wallet = walletOf(data)
	Economy.addCoins(wallet, reward.coins)
	storeWallet(data, wallet)
	local rest = math.floor(info.Distance - info.DistanceReported)
	if rest > 0 then
		Progress.event(player, { type = "distance", amount = rest })
	end
	if info.CoinsRun > 0 then
		Progress.event(player, { type = "coins", amount = info.CoinsRun })
	end
	if info.Distance >= 1 then
		Progress.event(player, { type = "finish_run", animal = info.Animal })
	end
	DataService.markDirty(player)
	return reward.coins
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
	if not st or not data or throttled(st) then
		return
	end
	local result = Zoo.handleUpgrade(st.Zoo, { species = species }, data.Coins, clock())
	if result.ok then
		data.Coins = result.coins
		DataService.markDirty(player)
		Progress.event(player, { type = "habitat_upgrade" })
		task.spawn(DataService.save, player)
		notify(player, "Message", "Habitat amélioré !")
	else
		notify(player, "Message", "Amélioration impossible : " .. tostring(result.reason))
	end
	Progress.push(player)
end

function Progress.collect(player)
	local st, data = states[player], DataService.data(player)
	if not st or not data or throttled(st) then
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
	local ok, result = Missions.claim(st.Missions, id, clock())
	if ok then
		local wallet = walletOf(data)
		Economy.applyMissionReward(wallet, result)
		storeWallet(data, wallet)
		DataService.markDirty(player)
		task.spawn(DataService.save, player)
		notify(player, "Message", "Mission réclamée : +" .. result.coins .. " pièces")
	else
		notify(player, "Message", "Mission non réclamable : " .. tostring(result))
	end
	Progress.push(player)
end

function Progress.request(player)
	local st = states[player]
	if st and not throttled(st) then
		Progress.push(player)
	end
end

return Progress
