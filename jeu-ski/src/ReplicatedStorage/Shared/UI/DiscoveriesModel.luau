-- Shared/UI/DiscoveriesModel : carnet de découvertes (RequestDiscoveries) côté interface. Pur.
-- Le serveur est l'autorité : ce module valide la forme reçue (non fiable), borne les valeurs et groupe par secteur.
-- Un point NON découvert n'expose jamais son nom ni une position : seul l'état « ??? » est montré (aucun indice de lieu).

local DiscoveriesModel = {}

DiscoveriesModel.MaxEntries = 200
DiscoveriesModel.MaxShown = 1e9
DiscoveriesModel.OtherSector = "other"

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function shortString(value: any, maxLen: number): string?
	if type(value) == "string" and #value > 0 and #value <= maxLen then
		return value
	end
	return nil
end

-- Charge utile -> { entries, found, total, sectors = { { sector, entries, found, total } } } ou nil si inutilisable.
-- Les secteurs gardent l'ordre de première apparition (ordre serveur) ; un secteur absent ou illisible = « other ».
function DiscoveriesModel.normalize(payload: any)
	if type(payload) ~= "table" or type(payload.entries) ~= "table" then
		return nil
	end
	local entries, sectors, byName = {}, {}, {}
	local foundCount = 0
	for _, raw in payload.entries do
		if #entries >= DiscoveriesModel.MaxEntries then
			break
		end
		local id = if type(raw) == "table" then shortString(raw.id, 64) else nil
		if id then
			local discovered = raw.discovered == true
			local sector = shortString(raw.sector, 32) or DiscoveriesModel.OtherSector
			local entry = {
				id = id,
				-- le nom n'est conservé que pour un point découvert : un non-découvert ne peut rien divulguer
				nameKey = if discovered then shortString(raw.nameKey, 96) else nil,
				sector = sector,
				category = shortString(raw.category, 32) or "spot",
				discovered = discovered,
				reward = if isFinite(raw.reward) and raw.reward >= 0 then math.floor(math.min(raw.reward, DiscoveriesModel.MaxShown)) else 0,
			}
			table.insert(entries, entry)
			if discovered then
				foundCount += 1
			end
			local group = byName[sector]
			if not group then
				group = { sector = sector, entries = {}, found = 0, total = 0 }
				byName[sector] = group
				table.insert(sectors, group)
			end
			table.insert(group.entries, entry)
			group.total += 1
			if discovered then
				group.found += 1
			end
		end
	end
	local total = if isFinite(payload.total) then math.floor(math.clamp(payload.total, 0, DiscoveriesModel.MaxShown)) else #entries
	local found = if isFinite(payload.found) then math.floor(math.clamp(payload.found, 0, DiscoveriesModel.MaxShown)) else foundCount
	total = math.max(total, #entries)
	found = math.min(found, total)
	return { entries = entries, found = found, total = total, sectors = sectors }
end

-- Fraction de la barre de progression (0..1) ; 0 si le total est inconnu.
function DiscoveriesModel.fraction(view: any): number
	if type(view) ~= "table" or view.total <= 0 then
		return 0
	end
	return math.clamp(view.found / view.total, 0, 1)
end

-- Clé de locale du nom d'un point découvert : sa nameKey si elle existe (has(clé) -> booléen), sinon le libellé générique.
function DiscoveriesModel.nameKey(entry: any, has: (string) -> boolean): string
	if type(entry) == "table" and entry.discovered and entry.nameKey and has(entry.nameKey) then
		return entry.nameKey
	end
	return "ui.map.book_found.label"
end

-- Clé de locale d'un secteur : « ui.map.sector_<id>.label » si elle existe, sinon « autres zones ».
function DiscoveriesModel.sectorKey(sector: any, has: (string) -> boolean): string
	local id = if type(sector) == "string" then string.match(sector, "^[%w_]+$") else nil
	local key = if id then "ui.map.sector_" .. id .. ".label" else nil
	if key and has(key) then
		return key
	end
	return "ui.map.sector_other.label"
end

return DiscoveriesModel
