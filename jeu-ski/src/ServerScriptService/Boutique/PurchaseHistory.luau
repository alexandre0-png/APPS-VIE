-- PurchaseHistory : historique des achats Robux, stocké dans PlayerData.receipts (une entrée par PurchaseId).
-- Logique pure. Une entrée : { state = "granted", kind, key, robux, at, estimated? }
-- (estimated : `robux` est le prix de base de Config/Products, pas le montant payé). Les anciennes valeurs numériques
-- (horodatage seul) restent lues. L'élagage garde les `keep` plus récentes : Roblox ne renvoie jamais un reçu confirmé.

local PurchaseHistory = {}

PurchaseHistory.Keep = 400

local function atOf(rec): number
	if type(rec) == "table" then
		return rec.at or 0
	elseif type(rec) == "number" then
		return rec
	end
	return 0
end

-- Enregistre une entrée (idempotent par identifiant) puis élague. Retour : true si ajoutée.
function PurchaseHistory.record(receipts, id: string, rec, keep: number?): boolean
	if receipts[id] ~= nil then
		return false
	end
	receipts[id] = rec
	PurchaseHistory.prune(receipts, keep or PurchaseHistory.Keep, id)
	return true
end

-- Supprime les plus anciennes au-delà de `keep` (jamais l'entrée `protectedId`).
function PurchaseHistory.prune(receipts, keep: number, protectedId: string?)
	local ids = {}
	for id in receipts do
		table.insert(ids, id)
	end
	if #ids <= keep then
		return
	end
	table.sort(ids, function(a, b)
		local ta, tb = atOf(receipts[a]), atOf(receipts[b])
		if ta ~= tb then
			return ta < tb
		end
		return a < b
	end)
	local excess = #ids - keep
	for _, id in ids do
		if excess <= 0 then
			break
		end
		if id ~= protectedId then
			receipts[id] = nil
			excess -= 1
		end
	end
end

-- Liste affichable (plus récent d'abord) : { { id, kind, key, robux, at, estimated } }. Un passe est toujours une estimation, y compris
-- les entrées enregistrées avant l'ajout du champ (le montant réel d'un passe n'est jamais connu du serveur).
function PurchaseHistory.list(receipts, limit: number)
	local rows = {}
	for id, rec in receipts do
		if type(rec) == "table" then
			table.insert(rows, { id = id, kind = rec.kind, key = rec.key, robux = rec.robux, at = rec.at or 0, estimated = rec.estimated == true or rec.kind == "gamepass" })
		end
	end
	table.sort(rows, function(a, b)
		if a.at ~= b.at then
			return a.at > b.at
		end
		return a.id > b.id
	end)
	while #rows > limit do
		table.remove(rows)
	end
	return rows
end

return PurchaseHistory
