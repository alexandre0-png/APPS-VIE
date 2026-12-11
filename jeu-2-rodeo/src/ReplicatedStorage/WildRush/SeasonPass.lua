-- SeasonPass : pass saisonnier (logique pure). Paliers debloques par les POINTS DE SAISON gagnes pendant la saison.
-- D5 (lot 8) : l'XP n'est plus une monnaie. Le champ `XP` du profil (nom conserve pour les sauvegardes) EST le total de points
-- de saison : non depensable, aucun achat n'en consomme, il ne sert qu'a la piste de saison cosmetique.
-- Gratuit et Premium (499 R$ : produit a brancher). Valeurs = DEFAUT (spec : paliers par XP, renouvellement ~30 jours).
local SeasonPass = {}

SeasonPass.TIERS = 30
SeasonPass.XP_PER_TIER = 200 -- DEFAUT
SeasonPass.SEASON_SECONDS = 30 * 86400 -- DEFAUT : ~30 jours
SeasonPass.FREE_COINS = 50 -- DEFAUT par palier
SeasonPass.PREMIUM_COINS = 150 -- DEFAUT par palier

-- Points de saison d'un profil (ex-XP). Lecture seule : rien ne les depense.
function SeasonPass.points(data): number
	return math.max(0, math.floor(tonumber(data and data.XP) or 0))
end

-- Palier atteint pour un total d'XP de saison (0 au depart, plafonne a TIERS).
function SeasonPass.tierOf(seasonXP: number): number
	local xp = math.max(0, tonumber(seasonXP) or 0)
	return math.min(SeasonPass.TIERS, math.floor(xp / SeasonPass.XP_PER_TIER))
end

-- Numero de saison (1, 2, ...) depuis une date de debut.
function SeasonPass.seasonOf(now: number, startTime: number): number
	local elapsed = math.max(0, (tonumber(now) or 0) - (tonumber(startTime) or 0))
	return math.floor(elapsed / SeasonPass.SEASON_SECONDS) + 1
end

-- Nouvelle saison : XP et reclamations repartent de zero. Renvoie l'etat (modifie ou non).
function SeasonPass.rollover(state, season: number)
	if state.Season ~= season then
		state.Season = season
		state.SeasonXP = 0
		state.Claimed = {}
	end
	return state
end

-- Recompenses reclamables : chaque palier atteint, piste gratuite et piste premium (si possede).
-- Une cle "n:Free" ou "n:Premium" ne se reclame qu'une fois.
function SeasonPass.claimable(state, premium: boolean): { { Tier: number, Track: string, Coins: number } }
	local out = {}
	local tier = SeasonPass.tierOf(state.SeasonXP)
	for n = 1, tier do
		if not (state.Claimed or {})[n .. ":Free"] then
			table.insert(out, { Tier = n, Track = "Free", Coins = SeasonPass.FREE_COINS })
		end
		if premium and not (state.Claimed or {})[n .. ":Premium"] then
			table.insert(out, { Tier = n, Track = "Premium", Coins = SeasonPass.PREMIUM_COINS })
		end
	end
	return out
end

-- Marque une recompense reclamee. Renvoie les pieces a crediter (0 si deja reclamee ou non autorisee).
function SeasonPass.claim(state, tier: number, track: string, premium: boolean): number
	-- tier et track peuvent venir du client : seuls les entiers >= 1 et les pistes connues sont acceptes
	if type(tier) ~= "number" or tier ~= math.floor(tier) or tier < 1 or (track ~= "Free" and track ~= "Premium") then
		return 0
	end
	local key = tier .. ":" .. track
	state.Claimed = state.Claimed or {}
	if state.Claimed[key] or tier > SeasonPass.tierOf(state.SeasonXP) or (track == "Premium" and not premium) then
		return 0
	end
	state.Claimed[key] = true
	return track == "Premium" and SeasonPass.PREMIUM_COINS or SeasonPass.FREE_COINS
end

return SeasonPass
