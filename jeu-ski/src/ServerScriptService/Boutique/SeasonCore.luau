-- SeasonCore : progression du Season Pass (par saison, par joueur). Logique pure, testée sous Lune.
-- État : { id, points, premium, claimedFree = {["<tier>"]=true}, claimedPremium = {...}, day, dayPoints }.
-- Les points viennent d'activités décidées par le serveur ; aucun palier ne s'achète ; la piste premium se débloque
-- via le produit Robux "season_pass_premium" (DeveloperProductService) et rend TOUS les paliers déjà atteints récupérables.

local SeasonCore = {}
SeasonCore.__index = SeasonCore

SeasonCore.Errors = {
	BAD_TIER = "bad_tier",
	BAD_KEY = "bad_key",
	LOCKED = "locked",
	PREMIUM = "premium",
	CLAIMED = "claimed",
}

local E = SeasonCore.Errors

-- config : Config/Season (Current, PointsByActivity, DailyPointsCap, Free, Premium).
function SeasonCore.new(config)
	return setmetatable({ cfg = config }, SeasonCore)
end

local MAX_PENDING = 300 -- récompenses de saisons passées en attente (bornées : profil sain même si config hostile)
local MAX_HISTORY = 12
local MAX_PARKED = 3 -- saisons inconnues de ce serveur mises de côté (voir normalize)
local PARKED_FIELDS = { "points", "premium", "claimedFree", "claimedPremium", "day", "dayPoints" }

local function countKeys(t): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

-- Fin de saison SANS perte : les récompenses atteintes mais non réclamées de la saison qui se termine passent dans
-- state.pending ("<saison>:<piste>:<palier>" = true) et restent récupérables sans limite de durée ; la définition de l'ancienne
-- saison vient de cfg.Archive[<saison>]. state.history garde le palier atteint par saison. Idempotent (clés).
function SeasonCore:settle(state)
	local oldId = state.id
	if type(oldId) ~= "string" then
		return
	end
	if type(state.pending) ~= "table" then
		state.pending = {}
	end
	if type(state.history) ~= "table" then
		state.history = {}
	end
	local def = self.cfg.Archive and self.cfg.Archive[oldId]
	local points = type(state.points) == "number" and state.points or 0
	if def then
		local reached = math.min(def.tiers, math.floor(points / def.pointsPerTier))
		-- Un historique déjà écrit n'est jamais dégradé (retour d'un ancien serveur où cette saison était repartie de zéro).
		local prev = state.history[oldId]
		if type(prev) == "table" and type(prev.tier) == "number" and prev.tier >= reached then
			prev.premium = prev.premium == true or state.premium == true
		else
			state.history[oldId] = { tier = reached, premium = state.premium == true }
		end
		local claimedFree = type(state.claimedFree) == "table" and state.claimedFree or {}
		local claimedPremium = type(state.claimedPremium) == "table" and state.claimedPremium or {}
		for tier = 1, reached do
			if countKeys(state.pending) >= MAX_PENDING then
				break
			end
			if def.Free[tier] and not claimedFree[tostring(tier)] then
				state.pending[string.format("%s:free:%d", oldId, tier)] = true
			end
			if state.premium == true and def.Premium[tier] and not claimedPremium[tostring(tier)] then
				state.pending[string.format("%s:premium:%d", oldId, tier)] = true
			end
		end
		-- historique borné : on retire les plus anciennes saisons (ordre alphabétique des ids)
		local ids = {}
		for id in state.history do
			table.insert(ids, id)
		end
		table.sort(ids)
		while #ids > MAX_HISTORY do
			state.history[table.remove(ids, 1)] = nil
		end
	end
end

-- Complète / réinitialise l'état pour la saison courante. Un changement de saison remet points et premium à zéro, après
-- avoir mis de côté les récompenses non réclamées (settle) ; les objets déjà obtenus restent dans l'inventaire.
-- Met de côté l'état d'une saison que CE serveur ne connaît pas (ni courante, ni archivée) : après une bascule, les serveurs de
-- l'ancienne version restent en ligne tant qu'ils ne sont pas redémarrés ; un joueur déjà passé à la saison suivante qui y
-- retourne retrouvera ses points, ses paliers réclamés et son Season Pass payé en revenant sur un serveur à jour.
function SeasonCore:_park(state, oldId: string)
	local entry = {}
	for _, field in PARKED_FIELDS do
		entry[field] = state[field]
	end
	state.parked[oldId] = entry
	local ids = {}
	for id in state.parked do
		table.insert(ids, id)
	end
	table.sort(ids)
	local i = 1
	while #ids > MAX_PARKED do
		if ids[i] == oldId then
			i += 1
		end
		state.parked[table.remove(ids, i)] = nil
	end
end

function SeasonCore:normalize(state)
	local cur = self.cfg.Current
	if type(state.parked) ~= "table" then
		state.parked = {}
	end
	if state.id ~= cur.id then
		local oldId = state.id
		local archived = self.cfg.Archive ~= nil and self.cfg.Archive[oldId] ~= nil
		if type(oldId) == "string" and #oldId <= 16 and not archived then
			self:_park(state, oldId)
		end
		self:settle(state)
		local back = state.parked[cur.id]
		state.parked[cur.id] = nil
		state.id = cur.id
		if type(back) == "table" then
			for _, field in PARKED_FIELDS do
				state[field] = back[field]
			end
		else
			state.points = 0
			state.premium = false
			state.claimedFree = {}
			state.claimedPremium = {}
			state.day = 0
			state.dayPoints = 0
		end
	end
	if type(state.points) ~= "number" or state.points ~= state.points then
		state.points = 0
	end
	if type(state.claimedFree) ~= "table" then
		state.claimedFree = {}
	end
	if type(state.claimedPremium) ~= "table" then
		state.claimedPremium = {}
	end
	if type(state.day) ~= "number" then
		state.day = 0
	end
	if type(state.dayPoints) ~= "number" then
		state.dayPoints = 0
	end
	if type(state.pending) ~= "table" then
		state.pending = {}
	end
	if type(state.history) ~= "table" then
		state.history = {}
	end
	state.premium = state.premium == true
	-- Saison courante DÉJÀ clôturée pour ce profil (il vient d'un serveur plus récent, où elle est archivée) : plus aucun point
	-- ni réclamation ici, sinon les paliers déjà soldés seraient gagnés et réclamés une seconde fois.
	state.closed = if state.history[cur.id] ~= nil then true else nil
	return state
end

-- Vrai si la saison courante de ce serveur est déjà clôturée pour ce profil (ancien serveur après une bascule).
function SeasonCore:isClosed(state): boolean
	self:normalize(state)
	return state.closed == true
end

-- Récompense d'une saison passée (clé "<saison>:<piste>:<palier>"). Retour : ok, err?, reward?, saison?, piste?, palier?
function SeasonCore:canClaimPast(state, key: any)
	self:normalize(state)
	if type(key) ~= "string" or #key > 24 then
		return false, E.BAD_KEY
	end
	local season, track, tier = string.match(key, "^([%w_]+):(%a+):(%d+)$")
	local n = tonumber(tier)
	if not season or (track ~= "free" and track ~= "premium") or not n then
		return false, E.BAD_KEY
	end
	if state.pending[key] ~= true then
		return false, E.CLAIMED
	end
	local def = self.cfg.Archive and self.cfg.Archive[season]
	local reward = def and (if track == "free" then def.Free[n] else def.Premium[n])
	if not reward then
		return false, E.BAD_KEY
	end
	return true, nil, reward, season, track, n
end

function SeasonCore:markClaimedPast(state, key: string)
	state.pending[key] = nil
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
	if state.closed then
		return 0
	end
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
	if not rewards or type(tier) ~= "number" or math.floor(tier) ~= tier or tier < 1 or tier > self.cfg.Current.tiers then
		return false, E.BAD_TIER
	end
	local reward = rewards[tier]
	if not reward then
		return false, E.BAD_TIER
	end
	if track == "premium" and not state.premium then
		return false, E.PREMIUM
	end
	if state.closed or self:tierOf(state.points) < tier then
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

-- Récompenses de saisons passées encore récupérables, triées (saison, piste, palier).
function SeasonCore:pastRows(state)
	local rows = {}
	for key in state.pending or {} do
		local ok, _, reward, season, track, tier = self:canClaimPast(state, key)
		if ok then
			table.insert(rows, { key = key, season = season, track = track, tier = tier, reward = reward })
		end
	end
	table.sort(rows, function(a, b)
		if a.season ~= b.season then
			return a.season < b.season
		end
		if a.track ~= b.track then
			return a.track < b.track
		end
		return a.tier < b.tier
	end)
	return rows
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
		past = self:pastRows(state),
	}
end

return SeasonCore
