-- Shared/UI/ProductsFlow : enchaînement des achats Robux côté client (pur, testé sous Lune). Enveloppe la machine d'états de
-- ProductsModel (injectée) : un état par produit, délai d'attente de 90 s, fin de la célébration, résultats serveur tardifs,
-- un seul achat « fenêtre ouverte » à la fois, plan d'équipement des cosmétiques accordés. Aucun prix ni montant ici :
-- le serveur décide de tout, le client n'envoie qu'une demande d'ouverture de la fenêtre d'achat Roblox.

local ProductsFlow = {}
ProductsFlow.__index = ProductsFlow

ProductsFlow.Timeout = 180 -- secondes sans réponse avant « Réessayer » : le serveur réserve un achat en attente jusqu'à 180 s (refus « busy » au-delà)
ProductsFlow.CelebrateSeconds = 0.4 -- durée de l'effet de succès (échelle + éclat)
ProductsFlow.SettleDelay = 1.2 -- délai avant de passer de « succès » à « possédé » (le message reste lisible)

-- model : ProductsModel ; rows : ProductsModel.rows(...) ; hooks : { now = () -> number, prompt = (kind, key) -> boolean,
-- changed = (key, nouvelÉtat, ancienÉtat) -> () } (tous facultatifs sauf prompt pour un vrai envoi).
function ProductsFlow.new(model, rows, hooks)
	local self = setmetatable({}, ProductsFlow)
	self.model = model
	self.rows = rows
	self.byKey = {}
	self.state = {}
	self.deadline = {} -- [clé] = instant limite (loading, confirming)
	self.settleAt = {} -- [clé] = instant de la fin de célébration
	self.granted = {} -- [clé] = { itemId } objets cosmétiques accordés (équipables)
	self.hooks = hooks or {}
	for _, row in rows do
		self.byKey[row.key] = row
		self.state[row.key] = model.initial(row)
	end
	return self
end

function ProductsFlow:setHooks(hooks)
	self.hooks = hooks or {}
end

function ProductsFlow:_now(): number
	local now = self.hooks.now
	return if now then now() else os.clock()
end

function ProductsFlow:get(key: string): string?
	return self.state[key]
end

-- Clé du produit dont la fenêtre d'achat Roblox est ouverte (un seul à la fois), sinon nil.
function ProductsFlow:busyKey(): string?
	for key, st in self.state do
		if st == self.model.State.LOADING then
			return key
		end
	end
	return nil
end

function ProductsFlow:_set(key: string, new: string)
	local S = self.model.State
	local old = self.state[key]
	if new == old then
		return
	end
	self.state[key] = new
	local now = self:_now()
	if new == S.LOADING or new == S.CONFIRMING then
		self.deadline[key] = now + ProductsFlow.Timeout
	else
		self.deadline[key] = nil
	end
	if new == S.SUCCESS then
		self.settleAt[key] = now + ProductsFlow.SettleDelay
	else
		self.settleAt[key] = nil
	end
	if self.hooks.changed then
		self.hooks.changed(key, new, old)
	end
end

-- Applique un événement du modèle ; retourne (nouvelÉtat, action).
function ProductsFlow:_apply(key: string, event: string): (string?, string?)
	local old = self.state[key]
	if old == nil then
		return nil, nil
	end
	local new, action = self.model.step(old, event)
	self:_set(key, new)
	return new, action
end

-- Clic sur « Acheter » / « Réessayer ». Retourne (accepté, raison) : "ignored" (double clic, possédé, indisponible, achat en
-- cours), "blocked" (une autre fenêtre d'achat est ouverte), "not_sent" (la demande n'a pas pu partir : retour à « idle »).
-- PromptPurchase n'est envoyé QUE si la machine d'états renvoie l'action « prompt ».
function ProductsFlow:click(key: string): (boolean, string?)
	local row = self.byKey[key]
	if not row then
		return false, "ignored"
	end
	local busy = self:busyKey()
	if busy and busy ~= key then
		return false, "blocked"
	end
	local before = self.state[key]
	local new, action = self.model.step(before, "click")
	if action ~= "prompt" then
		return false, "ignored"
	end
	self:_set(key, new)
	local sent = false
	if self.hooks.prompt then
		sent = self.hooks.prompt(row.kind, key) == true
	end
	if not sent then
		self:_apply(key, "cancel") -- rien n'est parti : on ne reste pas bloqué en « chargement »
		return false, "not_sent"
	end
	return true, nil
end

local function cleanIds(ids: any): { string }
	local out = {}
	if type(ids) == "table" then
		for _, id in ids do
			if type(id) == "string" and #id > 0 and #id <= 40 and #out < 16 then
				table.insert(out, id)
			end
		end
	end
	return out
end

-- Résultat serveur (remote PurchaseResult). Retourne vrai si l'état a bougé ou si des objets ont été mémorisés.
function ProductsFlow:result(kind: any, key: any, status: any, itemIds: any): boolean
	if type(key) ~= "string" or type(status) ~= "string" then
		return false
	end
	local row = self.byKey[key]
	if not row or kind ~= row.kind then
		return false
	end
	local event = self.model.eventOfStatus(status)
	if not event then
		return false
	end
	local S = self.model.State
	local before = self.state[key]
	if event == "granted" then
		local ids = cleanIds(itemIds)
		if #ids > 0 then
			self.granted[key] = ids
		end
		-- Accordé alors que le client avait abandonné (délai dépassé) ou jamais cliqué : on célèbre quand même, jamais de « Réessayer ».
		if before == S.FAILED or before == S.IDLE then
			self:_set(key, S.SUCCESS)
			return true
		end
	end
	self:_apply(key, event)
	return self.state[key] ~= before or event == "granted"
end

-- Avance les horloges (délai de 90 s, fin de la célébration). Retourne le nombre de changements.
function ProductsFlow:tick(now: number?): number
	local t = now or self:_now()
	local n = 0
	for key in self.state do
		local limit = self.deadline[key]
		if limit and t >= limit then
			self:_apply(key, "timeout")
			n += 1
		end
		local settle = self.settleAt[key]
		if settle and t >= settle then
			self:_apply(key, "settle")
			n += 1
		end
	end
	return n
end

-- Synchronisation avec ProductsState (owned = { [clé] = true }). Une célébration en cours n'est pas coupée.
function ProductsFlow:syncOwned(owned: { [string]: boolean }?)
	if type(owned) ~= "table" then
		return
	end
	for key in self.state do
		if owned[key] == true and self.state[key] ~= self.model.State.SUCCESS then
			self:_apply(key, "owned")
		end
	end
end

-- Synchronisation avec la mise en vente (row.onSale, mis à jour sur place d'après ProductsState : prix bloqué, saison terminée). Un achat en
-- cours, une célébration ou une possession ne sont jamais touchés.
function ProductsFlow:syncSale()
	local S = self.model.State
	for key, row in self.byKey do
		local st = self.state[key]
		if not row.onSale and (st == S.IDLE or st == S.FAILED) then
			self:_set(key, S.UNAVAILABLE)
		elseif row.onSale and st == S.UNAVAILABLE then
			self:_set(key, S.IDLE)
		end
	end
end

-- Cosmétiques accordés (mémorisés au résultat « granted »), ou nil.
function ProductsFlow:grantedItems(key: string): { string }?
	return self.granted[key]
end

-- Plan d'équipement : { { id, key } } pour les objets compatibles avec la discipline et pas déjà équipés ; une clé n'est
-- visée qu'une fois (emotes : première clé libre). Le serveur revalide tout (possession, compatibilité).
function ProductsFlow.equipPlan(items, ids: { string }?, equipped: { [string]: string }, discipline: string)
	local plan = {}
	if not ids then
		return plan
	end
	local taken = {}
	for _, id in ids do
		local item = items.byId(id)
		local slot = if item then items.Slots[item.slot] else nil
		if slot and (slot.discipline == "both" or slot.discipline == discipline) then
			local already = false
			for _, k in slot.keys do
				if equipped[k] == id then
					already = true
				end
			end
			if not already then
				local target = slot.keys[1]
				for _, k in slot.keys do
					if equipped[k] == nil and not taken[k] then
						target = k
						break
					end
				end
				if not taken[target] then
					taken[target] = true
					table.insert(plan, { id = id, key = target })
				end
			end
		end
	end
	return plan
end

-- Image d'une icône de produit : "rbxassetid://…" si l'id est renseigné (nombre, « 123 » ou « rbxassetid://123 »), sinon nil
-- (l'écran affiche alors la pastille de repli : jamais d'image brute ni de vide).
function ProductsFlow.iconImage(iconAsset: any): string?
	if type(iconAsset) == "number" then
		if iconAsset > 0 and iconAsset == math.floor(iconAsset) then
			return "rbxassetid://" .. string.format("%d", iconAsset)
		end
		return nil
	end
	if type(iconAsset) == "string" then
		local digits = string.match(iconAsset, "^rbxassetid://(%d+)$") or string.match(iconAsset, "^(%d+)$")
		if digits and tonumber(digits) and tonumber(digits) > 0 then
			return "rbxassetid://" .. digits
		end
	end
	return nil
end

return ProductsFlow
