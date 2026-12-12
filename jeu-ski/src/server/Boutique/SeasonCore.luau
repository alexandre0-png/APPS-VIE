-- SeasonCore : progression du Season Pass (par saison, par joueur). Logique pure, testée sous Lune.
-- État : { id, points, premium, claimedFree = {["<tier>"]=true}, claimedPremium = {...}, day, dayPoints }.
-- Les points viennent d'activités décidées par le serveur ; aucun palier ne s'achète ; la piste premium se débloque
-- via le produit Robux "season_pass_premium" (DeveloperProductService) et rend TOUS les paliers déjà atteints récupérables.

local SeasonCore = {}
SeasonCore.__index = SeasonCore

SeasonCore.Errors = {
	BAD_TIER = "bad_tier",
	LOCKED = "locked",
	PREMIUM = "premium",
	CLAIMED = "claimed",
}

local E = SeasonCore.Errors

-- config : Config/Season (Current, PointsByActivity, DailyPointsCap, Free, Premium).
function SeasonCore.new(config)
	return setmetatable({ cfg = config }, SeasonCore)
end

-- Complète / réinitialise l'état pour la saison courante. Un changement de saison remet points et premium à zéro
-- (les objets déjà obtenus restent dans l'inventaire).
function SeasonCore:normalize(state)
	local cur = self.cfg.Current
	if state.id ~= cur.id then
		state.id = cur.id
		state.points = 0
		state.premium = false
		state.claimedFree = {}
		state.claimedPremium = {}
		state.day = 0
		state.dayPoints = 0
	end
	state.points = state.points or 0
	state.claimedFree = state.claimedFree or {}
	state.claimedPremium = state.claimedPremium or {}
	state.day = state.day or 0
	state.dayPoints = state.dayPoints or 0
	return state
end

function SeasonCore:tierOf(points: number): number
	local cur = self.cfg.Current
	return math.min(cur.tiers, math.floor(points / cur.pointsPerTier))
end

function SeasonCore:activityPoints(activityKey: string): number
	return self.cfg.PointsByActivity[activityKey] or 0
end

-- Ajoute des points (plafond journalier UTC, plafond de saison). Retour : points réellement ajoutés.
function SeasonCore:addPoints(state, amount: number, day: number): number
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 or math.floor(amount) ~= amount then
		return 0
	end
	self:normalize(state)
	if state.day ~= day then
		state.day = day
		state.dayPoints = 0
	end
	local cur = self.cfg.Current
	local room = math.min(self.cfg.DailyPointsCap - state.dayPoints, cur.tiers * cur.pointsPerTier - state.points)
	local added = math.max(0, math.min(amount, room))
	state.dayPoints += added
	state.points += added
	return added
end

local function trackOf(cfg, track: string)
	if track == "free" then
		return cfg.Free, "claimedFree"
	elseif track == "premium" then
		return cfg.Premium, "claimedPremium"
	end
	return nil
end

-- Vérifie une récompense récupérable SANS rien modifier. Retour : ok, err?, reward?
function SeasonCore:canClaim(state, track: string, tier: number)
	self:normalize(state)
	local rewards, claimedKey = trackOf(self.cfg, track)
	if
		not rewards
		or type(tier) ~= "number"
		or math.floor(tier) ~= tier
		or tier < 1
		or tier > self.cfg.Current.tiers
	then
		return false, E.BAD_TIER
	end
	local reward = rewards[tier]
	if not reward then
		return false, E.BAD_TIER
	end
	if track == "premium" and not state.premium then
		return false, E.PREMIUM
	end
	if self:tierOf(state.points) < tier then
		return false, E.LOCKED
	end
	if state[claimedKey][tostring(tier)] then
		return false, E.CLAIMED
	end
	return true, nil, reward
end

-- À appeler APRÈS avoir accordé la récompense (voir SeasonPassService : accorder puis marquer).
function SeasonCore:markClaimed(state, track: string, tier: number)
	local _, claimedKey = trackOf(self.cfg, track)
	state[claimedKey][tostring(tier)] = true
end

function SeasonCore:unlockPremium(state): boolean
	self:normalize(state)
	local already = state.premium
	state.premium = true
	return not already
end

-- Aperçu complet pour l'interface (AVANT achat : toutes les récompenses des deux pistes sont visibles).
function SeasonCore:preview(state)
	self:normalize(state)
	local cur = self.cfg.Current
	local rows = {}
	local reached = self:tierOf(state.points)
	for tier = 1, cur.tiers do
		local free, premium = self.cfg.Free[tier], self.cfg.Premium[tier]
		if free or premium then
			table.insert(rows, {
				tier = tier,
				free = free,
				premium = premium,
				reached = tier <= reached,
				freeClaimed = state.claimedFree[tostring(tier)] == true,
				premiumClaimed = state.claimedPremium[tostring(tier)] == true,
			})
		end
	end
	return {
		id = cur.id,
		nameKey = cur.nameKey,
		endsAt = cur.endsAt,
		tiers = cur.tiers,
		pointsPerTier = cur.pointsPerTier,
		points = state.points,
		tier = reached,
		premium = state.premium,
		rows = rows,
	}
end

return SeasonCore
