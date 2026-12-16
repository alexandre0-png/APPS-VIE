-- Shared/UI/SeasonModel : aperçu du Season Pass. Pur. Le serveur décide des points, des paliers et des récompenses ;
-- ce module valide la forme reçue et prépare l'affichage (jamais de calcul de récompense ni d'achat de palier).

local SeasonModel = {}

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function reward(r: any)
	if type(r) ~= "table" then
		return nil
	end
	if isFinite(r.coins) and r.coins > 0 then
		return { coins = math.floor(r.coins) }
	end
	if type(r.item) == "string" and #r.item <= 64 then
		return { item = r.item }
	end
	return nil
end

-- preview : valeur de SeasonPreview / SeasonChanged (non fiable). Retourne nil si inutilisable.
function SeasonModel.normalize(preview: any)
	if type(preview) ~= "table" or type(preview.nameKey) ~= "string" or type(preview.rows) ~= "table" then
		return nil
	end
	local perTier = if isFinite(preview.pointsPerTier) and preview.pointsPerTier > 0 then preview.pointsPerTier else 1
	local tiers = if isFinite(preview.tiers) then math.max(1, math.floor(preview.tiers)) else 1
	local points = if isFinite(preview.points) then math.max(0, preview.points) else 0
	local tier = if isFinite(preview.tier) then math.clamp(math.floor(preview.tier), 0, tiers) else 0
	local rows = {}
	for _, r in preview.rows do
		if type(r) == "table" and isFinite(r.tier) and r.tier >= 1 and r.tier <= tiers then
			local free, premium = reward(r.free), reward(r.premium)
			table.insert(rows, {
				tier = math.floor(r.tier),
				free = free,
				premium = premium,
				reached = r.reached == true,
				freeClaimed = r.freeClaimed == true,
				premiumClaimed = r.premiumClaimed == true,
			})
		end
	end
	table.sort(rows, function(a, b)
		return a.tier < b.tier
	end)
	local intoTier = points - tier * perTier
	return {
		nameKey = preview.nameKey,
		tier = tier,
		tiers = tiers,
		premium = preview.premium == true,
		points = points,
		pointsToNext = if tier >= tiers then 0 else math.max(0, perTier - intoTier),
		fraction = if tier >= tiers then 1 else math.clamp(intoTier / perTier, 0, 1),
		hasEnd = isFinite(preview.endsAt) and preview.endsAt > 0, -- pas de compte à rebours sans date de fin réelle
		endsAt = if isFinite(preview.endsAt) and preview.endsAt > 0 then preview.endsAt else nil,
		rows = rows,
	}
end

-- Boutons de récupération actifs : piste gratuite si atteint et non récupéré ; premium en plus si le joueur l'a.
function SeasonModel.canClaim(season, row, track: string): boolean
	if not row.reached then
		return false
	end
	if track == "free" then
		return row.free ~= nil and not row.freeClaimed
	end
	return season.premium and row.premium ~= nil and not row.premiumClaimed
end

return SeasonModel
