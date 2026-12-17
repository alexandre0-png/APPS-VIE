-- Shared/UI/PastRewardsModel : récompenses non réclamées des saisons passées (champ `past` de SeasonPreview). Pur.
-- Le serveur décide de ce qui est récupérable ; ici : validation de la forme (types, bornes, clé « <saison>:<piste>:<palier> »)
-- et préparation de l'affichage. Une entrée hostile ou incohérente est ignorée. Aucun calcul de récompense.

local PastRewardsModel = {}

PastRewardsModel.MaxEntries = 100
PastRewardsModel.MaxSeason = 9999
PastRewardsModel.MaxTier = 200
PastRewardsModel.KeyMaxLen = 24 -- limite d'argument de SeasonClaimPast côté serveur

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function reward(r: any)
	if type(r) ~= "table" then
		return nil
	end
	if isFinite(r.coins) and r.coins > 0 then
		return { coins = math.floor(math.min(r.coins, 1e9)) }
	end
	if type(r.item) == "string" and #r.item >= 1 and #r.item <= 64 then
		return { item = r.item }
	end
	return nil
end

-- Clé -> (saison, piste, palier) ou nil.
function PastRewardsModel.parseKey(key: any): (number?, string?, number?)
	if type(key) ~= "string" or #key > PastRewardsModel.KeyMaxLen then
		return nil, nil, nil
	end
	local season, track, tier = string.match(key, "^(%d+):(%a+):(%d+)$")
	if not season or (track ~= "free" and track ~= "premium") then
		return nil, nil, nil
	end
	local s, t = tonumber(season), tonumber(tier)
	if not s or not t or s < 1 or s > PastRewardsModel.MaxSeason or t < 1 or t > PastRewardsModel.MaxTier then
		return nil, nil, nil
	end
	return s, track, t
end

-- `past` brut -> liste triée { { key, season, track, tier, reward } }. Doublons, champs incohérents avec la clé,
-- récompense illisible : ignorés. Jamais d'erreur (liste vide si forme inattendue).
function PastRewardsModel.normalize(raw: any)
	local out = {}
	if type(raw) ~= "table" then
		return out
	end
	local seen = {}
	for _, e in raw do
		if #out >= PastRewardsModel.MaxEntries then
			break
		end
		if type(e) == "table" and not seen[e.key] then
			local season, track, tier = PastRewardsModel.parseKey(e.key)
			local r = reward(e.reward)
			if season and track and tier and r and isFinite(e.season) and e.season == season and e.track == track and isFinite(e.tier) and e.tier == tier then
				seen[e.key] = true
				table.insert(out, { key = e.key, season = season, track = track, tier = tier, reward = r })
			end
		end
	end
	table.sort(out, function(a, b)
		if a.season ~= b.season then
			return a.season < b.season
		end
		if a.track ~= b.track then
			return a.track < b.track
		end
		return a.tier < b.tier
	end)
	return out
end

-- Clé de Locale de l'erreur de SeasonClaimPast : « season.err.<code> » si connue, sinon générique.
function PastRewardsModel.errorKey(err: any, known: (string) -> boolean): string
	if type(err) == "string" and string.match(err, "^[%w_%.]+$") and #err <= 48 then
		local key = if string.sub(err, 1, 7) == "season." or string.sub(err, 1, 5) == "shop." then err else "season.err." .. err
		if known(key) then
			return key
		end
		local shop = "shop.err." .. err
		if known(shop) then
			return shop
		end
	end
	return "ui.common.error.body"
end

-- Retire une entrée réclamée de la liste (nouvelle liste).
function PastRewardsModel.without(list, key: string)
	local out = {}
	for _, e in list do
		if e.key ~= key then
			table.insert(out, e)
		end
	end
	return out
end

return PastRewardsModel
