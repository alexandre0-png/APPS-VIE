-- SeasonPassService : progression du Season Pass (piste gratuite + premium). Points décidés par le serveur,
-- récompenses affichées avant achat (preview), premium débloqué par le produit "season_pass_premium".
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Season = require(ReplicatedStorage.Config.Season)
local Names = require(ReplicatedStorage.Remotes.Definitions).Names
local SeasonCore = require(script.Parent.SeasonCore)

local SeasonPassService = {}
SeasonPassService.Errors = SeasonCore.Errors

local core = SeasonCore.new(Season)
local PlayerData, Economy, Inventory, router

local function utcDay(): number
	return math.floor(os.time() / 86400)
end

-- Copie normalisée de l'état (lecture seule).
local function readState(player: Player)
	local progression = PlayerData.get(player, "progression")
	if progression == nil then
		return nil
	end
	return core:normalize(progression.season or {})
end

-- Applique une mutation de l'état de saison dans progression.season. Retour : ok, résultat.
local function mutate(player: Player, fn)
	return PlayerData.update(player, "progression", function(progression)
		progression.season = core:normalize(progression.season or {})
		return fn(progression.season)
	end)
end

local function notify(player: Player)
	if router and player.Parent then
		router.fire(Names.SeasonChanged, player, SeasonPassService.preview(player))
	end
end

function SeasonPassService.hasPremium(player: Player): boolean
	local state = readState(player)
	return state ~= nil and state.premium == true
end

-- Activation de la piste premium (appelée par ProcessReceipt dans la même mutation mémoire que le reçu). Idempotent.
function SeasonPassService.unlockPremium(player: Player)
	local ok, result = mutate(player, function(state)
		core:unlockPremium(state)
		return true
	end)
	if ok then
		notify(player)
		return true
	end
	return false, tostring(result)
end

-- Points de saison pour une activité (clés de Config.Rewards.Activities). Appelant : serveur uniquement.
function SeasonPassService.onActivity(player: Player, activityKey: string): number
	local points = core:activityPoints(activityKey)
	if points <= 0 then
		return 0
	end
	local ok, added = mutate(player, function(state)
		return core:addPoints(state, points, utcDay())
	end)
	if ok and added > 0 then
		notify(player)
		return added
	end
	return 0
end

-- Aperçu complet des deux pistes (affichable AVANT achat). nil si profil non chargé.
function SeasonPassService.preview(player: Player)
	local state = readState(player)
	if state == nil then
		return nil
	end
	return core:preview(state)
end

-- Récupère une récompense : valider -> accorder (txId idempotent) -> marquer. Retour : ok, err?
function SeasonPassService.claim(player: Player, track: string, tier: number)
	local state = readState(player)
	if state == nil then
		return false, "not_loaded"
	end
	local ok, err, reward = core:canClaim(state, track, tier)
	if not ok then
		return false, err
	end
	if reward.item then
		local granted, e = Inventory.grant(player, reward.item)
		if not granted then
			return false, tostring(e)
		end
	elseif reward.coins then
		local txId = string.format("season:%s:%s:%d:%d", Season.Current.id, track, tier, player.UserId)
		local r = Economy.grant(player, "season_reward", { coins = reward.coins }, { txId = txId })
		if not r.ok then
			return false, r.err
		end
	end
	local marked = mutate(player, function(s)
		core:markClaimed(s, track, tier)
		return true
	end)
	if not marked then
		return false, "not_loaded"
	end
	notify(player)
	return true
end

-- Récupère une récompense d'une saison terminée (non réclamée à l'époque) : même txId que la réclamation normale.
function SeasonPassService.claimPast(player: Player, key: any)
	local state = readState(player)
	if state == nil then
		return false, "not_loaded"
	end
	local ok, err, reward, season, track, tier = core:canClaimPast(state, key)
	if not ok then
		return false, err
	end
	if reward.item then
		local granted, e = Inventory.grant(player, reward.item)
		if not granted then
			return false, tostring(e)
		end
	elseif reward.coins then
		local txId = string.format("season:%s:%s:%d:%d", season, track, tier, player.UserId)
		local r = Economy.grant(player, "season_reward", { coins = reward.coins }, { txId = txId })
		if not r.ok then
			return false, r.err
		end
	end
	local marked = mutate(player, function(s)
		core:markClaimedPast(s, key)
		return true
	end)
	if not marked then
		return false, "not_loaded"
	end
	notify(player)
	return true
end

function SeasonPassService.init(deps)
	PlayerData = deps.playerData
	Economy = deps.economy
	Inventory = deps.inventory
	router = deps.router
end

return SeasonPassService
