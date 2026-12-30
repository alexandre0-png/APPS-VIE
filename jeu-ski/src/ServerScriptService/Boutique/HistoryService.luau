-- HistoryService : historique d'achats Robux d'un joueur (PlayerData.receipts) via PurchaseHistory.
local PurchaseHistory = require(script.Parent.PurchaseHistory)

local HistoryService = {}

local PlayerData

-- Entrée de passe (une seule par passe et par joueur). Roblox ne communique pas au serveur le montant payé pour un passe (prix
-- régionaux, remises) : `robux` est le prix de BASE, marqué estimated, jamais présenté comme le montant payé. Retour : true si ajoutée.
-- Appelée à chaque chargement pour les passes possédés (GamePassService.syncItems) : déjà présente = aucune écriture.
function HistoryService.recordGamePass(player: Player, key: string, robux: number, passId: number): boolean
	local current = PlayerData.get(player, "receipts")
	if current == nil or current["gp:" .. passId] ~= nil then
		return false
	end
	local ok, added = PlayerData.update(player, "receipts", function(receipts)
		return PurchaseHistory.record(receipts, "gp:" .. passId, {
			state = "granted",
			kind = "gamepass",
			key = key,
			robux = robux,
			estimated = true,
			at = os.time(),
		})
	end)
	return ok and added == true
end

function HistoryService.list(player: Player, limit: number?)
	local receipts = PlayerData.get(player, "receipts")
	if receipts == nil then
		return {}
	end
	return PurchaseHistory.list(receipts, limit or 50)
end

function HistoryService.init(deps)
	PlayerData = deps.playerData
end

return HistoryService
