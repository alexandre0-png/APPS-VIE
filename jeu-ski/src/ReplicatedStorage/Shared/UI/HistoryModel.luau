-- Shared/UI/HistoryModel : normalisation de PurchaseHistory (historique d'achats Robux, lecture seule) et mise en forme d'une ligne
-- pour l'onglet « Historique » de la Boutique. Pur : tests/ui_outfits_history.luau. Le prix affiché est celui de l'entrée serveur
-- (jamais recalculé depuis Config/Products) ; une clé inconnue donne un libellé générique, jamais d'erreur.

local HistoryModel = {}

HistoryModel.MaxEntries = 50
HistoryModel.MaxLen = 64
HistoryModel.MaxTime = 253402300799 -- 9999-12-31 23:59:59 UTC : au-delà, la date serait fausse
HistoryModel.Kinds = { gamepass = true, coins = true, bundle = true }

-- Date civile UTC « AAAA-MM-JJ » depuis un horodatage os.time (algorithme des jours civils, sans os.date ni fuseau local).
function HistoryModel.formatDate(at: any): string
	if type(at) ~= "number" or at ~= at then
		return "----"
	end
	local t = math.clamp(math.floor(at), 0, HistoryModel.MaxTime)
	local z = t // 86400 + 719468
	local era = z // 146097
	local doe = z - era * 146097
	local yoe = (doe - doe // 1460 + doe // 36524 - doe // 146096) // 365
	local y = yoe + era * 400
	local doy = doe - (365 * yoe + yoe // 4 - yoe // 100)
	local mp = (5 * doy + 2) // 153
	local d = doy - (153 * mp + 2) // 5 + 1
	local m = if mp < 10 then mp + 3 else mp - 9
	if m <= 2 then
		y += 1
	end
	return string.format("%04d-%02d-%02d", y, m, d)
end

local function validString(s: any): boolean
	return type(s) == "string" and #s > 0 and #s <= HistoryModel.MaxLen
end

local function validNumber(n: any): boolean
	return type(n) == "number" and n == n and n >= 0 and n < math.huge
end

-- PurchaseHistory -> liste d'entrées { id, kind ("gamepass"|"coins"|"bundle"|"other"), key, robux, at, estimated }, récent d'abord, <= 50.
-- Entrées invalides (non tables, id/clé non texte, robux/at non numériques ou négatifs) écartées ; id en double : la première gagne.
-- Retourne nil si la réponse n'est pas exploitable (pas une table, ou refus { ok = false }) : l'écran affiche l'erreur.
function HistoryModel.normalize(raw: any): { any }?
	if type(raw) ~= "table" or raw.ok == false then
		return nil
	end
	local out, seen = {}, {}
	for position, e in ipairs(raw) do
		if type(e) == "table" and validString(e.id) and validString(e.key) and validNumber(e.robux) and validNumber(e.at) and not seen[e.id] then
			seen[e.id] = true
			table.insert(out, {
				id = e.id,
				kind = if type(e.kind) == "string" and HistoryModel.Kinds[e.kind] then e.kind else "other",
				key = e.key,
				robux = math.floor(math.min(e.robux, 1e9)),
				estimated = e.estimated == true, -- prix de base, pas le montant payé
				at = math.min(math.floor(e.at), HistoryModel.MaxTime),
				position = position, -- départage stable des horodatages égaux
			})
		end
	end
	table.sort(out, function(a, b)
		if a.at ~= b.at then
			return a.at > b.at
		end
		return a.position < b.position
	end)
	while #out > HistoryModel.MaxEntries do
		table.remove(out)
	end
	return out
end

-- Clé de texte du produit (nameKey de Config/Products) ou nil si la clé est inconnue (libellé générique côté écran).
function HistoryModel.nameKey(entry, products): string?
	local def = (products.GamePasses and products.GamePasses[entry.key]) or (products.Bundles and products.Bundles[entry.key]) or (products.DevProducts and products.DevProducts[entry.key])
	if type(def) == "table" and type(def.nameKey) == "string" then
		return def.nameKey
	end
	return nil
end

-- Ligne affichable : { nameKey?, date, robux, priceKey } (priceKey : « R$ n » payé, ou « Prix de base : R$ n »).
function HistoryModel.row(entry, products)
	return {
		nameKey = HistoryModel.nameKey(entry, products),
		date = HistoryModel.formatDate(entry.at),
		robux = entry.robux,
		priceKey = if entry.estimated then "ui.history.base_price.label" else "ui.history.price.tag",
	}
end

return HistoryModel
