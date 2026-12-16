-- Shared/UI/BoardModel : classements (RequestRaceBoard / RequestBattleBoard). Pur. Le serveur ne renvoie que les 20 premiers
-- { rank, key = UserId texte, value } ; le nom est résolu côté client. Aucune valeur n'est calculée ici.

local BoardModel = {}

BoardModel.Periods = { "day", "week", "all" }
BoardModel.RaceModes = { "time_trial", "classic", "slalom" }
BoardModel.BattleModes = { "ffa", "teams", "fort_capture", "koth" }
BoardModel.MaxRows = 20

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- Liste reçue (non fiable) -> lignes validées, triées par rang, au plus MaxRows ; liste vide si forme inattendue.
function BoardModel.normalize(list: any)
	local out = {}
	if type(list) ~= "table" then
		return out
	end
	for _, row in list do
		if type(row) == "table" and isFinite(row.rank) and row.rank >= 1 and type(row.key) == "string" and #row.key <= 24 and isFinite(row.value) and row.value >= 0 then
			table.insert(out, { rank = math.floor(row.rank), key = row.key, value = row.value, userId = tonumber(row.key) })
		end
	end
	table.sort(out, function(a, b)
		if a.rank ~= b.rank then
			return a.rank < b.rank
		end
		return a.key < b.key
	end)
	while #out > BoardModel.MaxRows do
		table.remove(out)
	end
	return out
end

-- Valeur d'une course : millisecondes entières -> secondes (le formatage « m:ss.cc » est fait par Hud.formatTime).
function BoardModel.raceSeconds(valueMs: number): number
	return valueMs / 1000
end

-- Clé de cache d'une requête ; le cache client évite de dépasser la limite de 6 appels / 30 s du serveur.
function BoardModel.cacheKey(kind: string, a: string, b: string, period: string): string
	return kind .. "|" .. a .. "|" .. b .. "|" .. period
end

function BoardModel.isFresh(entry: any, now: number, ttl: number): boolean
	return type(entry) == "table" and isFinite(entry.at) and now - entry.at < ttl
end

return BoardModel
