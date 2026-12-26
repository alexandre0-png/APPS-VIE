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

-- Saison courante de CE serveur déjà clôturée pour ce joueur (serveur d'une ancienne version après une bascule de saison) :
-- le Season Pass ne doit plus lui être vendu ici.
function SeasonPassService.isClosed(player: Player): boolean
	local state = readState(player)
	return state ~= nil and core:isClosed(state)
end

-- Activation de la piste premium (appelée par ProcessReceipt dans la même mutation mémoire que le reçu). Idempotent.
function SeasonPassService.unlockPremium(player: Player)
	local ok, result = mutate(player, function(state)
		if core:isClosed(state) then
			return false
		end
		core:unlockPremium(state)
		return true
	end)
	if ok and result == true then
		notify(player)
		return true
	end
	return false, if ok then "season_closed" else tostring(result)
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

-- Verse la récompense (objet ou pièces). Retour : ok, err?
local function award(player: Player, reward, txId: string)
	if reward.item then
		local granted, e = Inventory.grant(player, reward.item)
		if not granted then
			return false, tostring(e)
		end
	elseif reward.coins then
		local r = Economy.grant(player, "season_reward", { coins = reward.coins }, { txId = txId })
		if not r.ok then
			return false, r.err
		end
	end
	return true
end

-- Récupère une récompense : MARQUER d'abord (une mutation sans yield : deux demandes concurrentes ne passent pas toutes
-- les deux), puis accorder (txId idempotent) ; si l'octroi échoue, la marque est retirée. Retour : ok, err?
function SeasonPassService.claim(player: Player, track: string, tier: number)
	local claimedReward
	local ok, err = mutate(player, function(state)
		local can, e, reward = core:canClaim(state, track, tier)
		if not can then
			return e
		end
		core:markClaimed(state, track, tier)
		claimedReward = reward
		return nil
	end)
	if not ok then
		return false, "not_loaded"
	end
	if err then
		return false, err
	end
	local txId = string.format("season:%s:%s:%d:%d", Season.Current.id, track, tier, player.UserId)
	local paid, e = award(player, claimedReward, txId)
	if not paid then
		mutate(player, function(state)
			local claimedKey = if track == "free" then "claimedFree" else "claimedPremium"
			state[claimedKey][tostring(tier)] = nil
			return true
		end)
		return false, e
	end
	notify(player)
	return true
end

-- Récupère une récompense d'une saison terminée (non réclamée à l'époque) : même ordre (marquer, puis accorder), même txId
-- que la réclamation normale de cette saison.
function SeasonPassService.claimPast(player: Player, key: any)
	local claimedReward, season, track, tier
	local ok, err = mutate(player, function(state)
		local can, e, reward, s, t, n = core:canClaimPast(state, key)
		if not can then
			return e
		end
		core:markClaimedPast(state, key)
		claimedReward, season, track, tier = reward, s, t, n
		return nil
	end)
	if not ok then
		return false, "not_loaded"
	end
	if err then
		return false, err
	end
	local txId = string.format("season:%s:%s:%d:%d", season, track, tier, player.UserId)
	local paid, e = award(player, claimedReward, txId)
	if not paid then
		mutate(player, function(state)
			state.pending[key] = true
			return true
		end)
		return false, e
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
