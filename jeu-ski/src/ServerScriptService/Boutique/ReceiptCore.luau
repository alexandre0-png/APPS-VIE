-- ReceiptCore : traitement idempotent des reçus de produits développeur (MarketplaceService.ProcessReceipt).
-- Logique PURE, dépendances injectées (testée sous Lune avec de faux PlayerData/Economy).
--
-- Garanties :
--   * Double attribution impossible : l'entrée receipts[PurchaseId] est écrite DANS LA MÊME mutation mémoire que
--     l'attribution (même profil, donc même enregistrement DataStore) ; un 2e appel voit l'entrée et n'attribue rien.
--     Les pièces ont en plus un txId Economy ("receipt:<PurchaseId>").
--   * Appels concurrents du même PurchaseId : le 2e est reporté (not_yet) tant que le 1er est en cours.
--   * "granted" (PurchaseGranted) n'est renvoyé qu'APRÈS une sauvegarde confirmée (status "ok").
--   * Joueur parti / profil non chargé / sauvegarde en échec / erreur : "not_yet" ; Roblox rappelle (à la reconnexion
--     ou plus tard) et l'entrée persistée évite toute 2e attribution. Si la sauvegarde n'a jamais abouti, ni
--     l'attribution ni le reçu n'existent dans les données : la nouvelle tentative attribue une seule fois.
--   * Produit inconnu (id absent de Config/Products) : jamais confirmé, jamais attribué.

local ReceiptCore = {}
ReceiptCore.__index = ReceiptCore

ReceiptCore.Result = { GRANTED = "granted", NOT_YET = "not_yet" }

local R = ReceiptCore.Result

-- deps :
--   products   : { [productId:number] = { key, kind, def } }  (id > 0 seulement)
--   getPlayer(userId) -> player | nil
--   waitLoaded(player) -> boolean
--   find(player, purchaseId) -> record | nil
--   write(player, purchaseId, record) -> ok            (PurchaseHistory.record dans PlayerData.receipts)
--   remove(player, purchaseId)
--   apply(player, def, txId) -> ok, err?               (pièces + objets + saison ; tout ou rien du point de vue reçu)
--   save(player) -> status ("ok" | "coalesced" | autre)
--   now() ; wait(s) ; log(level, msg) ; saveTries (défaut 5)
function ReceiptCore.new(deps)
	return setmetatable({
		deps = deps,
		inflight = {}, -- [purchaseId] = true
		unsaved = {}, -- [purchaseId] = true : attribué en mémoire, sauvegarde pas encore confirmée
	}, ReceiptCore)
end

function ReceiptCore:_log(level: string, msg: string)
	if self.deps.log then
		self.deps.log(level, msg)
	end
end

-- Sauvegarde confirmée ? Les "coalesced" (écriture déjà en cours) sont retentés après une courte attente.
function ReceiptCore:_confirmSaved(player, purchaseId: string): string
	local d = self.deps
	for _ = 1, d.saveTries or 5 do
		local status = d.save(player)
		if status == "ok" then
			self.unsaved[purchaseId] = nil
			return R.GRANTED
		elseif status == "coalesced" then
			d.wait(0.5)
		else
			self:_log("warn", "reçu " .. purchaseId .. " : sauvegarde " .. tostring(status))
			return R.NOT_YET
		end
	end
	return R.NOT_YET
end

function ReceiptCore:_process(info, purchaseId: string): string
	local d = self.deps
	local product = d.products[info.ProductId]
	if not product then
		self:_log("warn", "reçu " .. purchaseId .. " : produit inconnu " .. tostring(info.ProductId))
		return R.NOT_YET
	end
	local player = d.getPlayer(info.PlayerId)
	if player == nil or not d.waitLoaded(player) then
		return R.NOT_YET
	end
	local existing = d.find(player, purchaseId)
	if existing ~= nil then
		-- Déjà attribué : confirmer seulement si la sauvegarde n'a pas encore abouti dans cette session.
		if self.unsaved[purchaseId] then
			return self:_confirmSaved(player, purchaseId)
		end
		return R.GRANTED
	end
	local record = {
		state = "granted",
		kind = product.kind,
		key = product.key,
		robux = tonumber(info.CurrencySpent) or product.def.robux, -- Robux réellement dépensés (repli : prix configuré)
		estimated = if tonumber(info.CurrencySpent) then nil else true, -- repli : prix de base, pas le montant payé
		at = d.now(),
	}
	if not d.write(player, purchaseId, record) then
		return R.NOT_YET
	end
	-- apply peut LEVER une erreur (et pas seulement renvoyer false) : même traitement, jamais de reçu orphelin.
	local okCall, ok, err = pcall(d.apply, player, product.def, "receipt:" .. purchaseId)
	if not okCall then
		err = ok
		ok = false
	end
	if not ok then
		d.remove(player, purchaseId) -- l'attribution a échoué : pas de reçu orphelin
		self:_log("warn", "reçu " .. purchaseId .. " : attribution impossible (" .. tostring(err) .. ")")
		return R.NOT_YET
	end
	self.unsaved[purchaseId] = true
	return self:_confirmSaved(player, purchaseId)
end

-- info : { PurchaseId, PlayerId, ProductId } (table ProcessReceipt). Retour : "granted" | "not_yet".
function ReceiptCore:process(info): string
	local purchaseId = tostring(info.PurchaseId)
	if self.inflight[purchaseId] then
		return R.NOT_YET
	end
	self.inflight[purchaseId] = true
	local ok, result = pcall(self._process, self, info, purchaseId)
	self.inflight[purchaseId] = nil
	if not ok then
		self:_log("error", "reçu " .. purchaseId .. " : erreur " .. tostring(result))
		return R.NOT_YET
	end
	return result
end

return ReceiptCore
