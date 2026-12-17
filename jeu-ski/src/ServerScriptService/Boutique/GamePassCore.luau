-- GamePassCore : possession des passes, vérifiée côté serveur (UserOwnsGamePassAsync injecté). Logique pure.
-- Une possession confirmée est mise en cache définitivement pour la session (un passe ne se perd pas) ; une absence
-- est revérifiée au plus toutes les `negativeTtl` secondes (ou à la demande après un achat). Erreur API : on réessaie
-- (attente 1/2/4 s) puis on renvoie nil (« inconnu ») : l'appelant n'accorde rien et ne retire rien.

local GamePassCore = {}
GamePassCore.__index = GamePassCore

-- deps : passes ({ [key] = { id, multiplier?, perks?, items? } }), ownsAsync(userId, passId) -> boolean (peut lever une erreur),
--        now(), wait(s), log?, negativeTtl (60), maxMultiplier
function GamePassCore.new(deps)
	return setmetatable({
		deps = deps,
		cache = {}, -- [userId] = { [key] = { owned = bool, at = t } }
		seq = 0, -- ordre des vérifications et des achats annoncés (réponses périmées)
		flying = {}, -- [userId:clé] = true pendant un appel API
		busy = {}, -- [userId] = nombre d'opérations asynchrones en vol (vérification API, confirmation)
		gone = {}, -- [userId] = true : joueur parti PENDANT une opération en vol ; effacé dès la fin de la dernière
	}, GamePassCore)
end

function GamePassCore:forget(userId: number)
	self.cache[userId] = nil
	-- Pierre tombale seulement si une opération asynchrone est en vol (elle ne doit plus écrire) ; sinon rien à retenir.
	if self.busy[userId] then
		self.gone[userId] = true
	end
end

function GamePassCore:_enter(userId: number)
	self.busy[userId] = (self.busy[userId] or 0) + 1
end

function GamePassCore:_leave(userId: number)
	local n = (self.busy[userId] or 1) - 1
	if n <= 0 then
		self.busy[userId] = nil
		self.gone[userId] = nil
	else
		self.busy[userId] = n
	end
end

-- Joueur (re)connecté : le cache peut de nouveau être alimenté.
function GamePassCore:join(userId: number)
	self.gone[userId] = nil
end

local function cachedAnswer(entry): boolean?
	if entry == nil then
		return nil
	elseif entry.owned then
		return true
	elseif entry.unknown then
		return nil
	end
	return false
end

-- Retour : true | false | nil (inconnu : erreur API).
function GamePassCore:owns(userId: number, key: string, force: boolean?): boolean?
	local d = self.deps
	local pass = d.passes[key]
	if not pass or pass.id == 0 then
		return false -- non créé : personne ne le possède
	end
	local entry = self.cache[userId] and self.cache[userId][key]
	if entry and entry.owned and not entry.pending then
		return true -- une possession confirmée est définitive pour la session
	end
	-- `force` ne contourne pas un résultat négatif de moins de forceMinAge secondes (quota d'API).
	local ttl = if force then (d.forceMinAge or 10) else (d.negativeTtl or 60)
	if entry and not entry.unknown and not entry.pending and d.now() - entry.at < ttl then
		return false
	end
	-- Erreur API récente : réponse immédiate pendant failTtl secondes au lieu de rebloquer chaque appelant (7 s d'attente).
	local failTtl = d.failTtl or 15
	if entry and entry.unknown and d.now() - entry.at < failTtl then
		return nil
	end
	if entry and entry.pending and entry.failAt and d.now() - entry.failAt < failTtl then
		return true -- achat annoncé, API muette depuis peu : possession annoncée conservée sans nouvel appel
	end
	-- Un seul appel API en vol par joueur et par passe : les autres attendent son résultat (quota d'API).
	local flightKey = userId .. ":" .. key
	if self.flying[flightKey] then
		local waited = 0
		while self.flying[flightKey] and waited < 12 do
			d.wait(0.25)
			waited += 0.25
		end
		return cachedAnswer(self.cache[userId] and self.cache[userId][key])
	end
	self.flying[flightKey] = true
	self:_enter(userId)
	self.seq += 1
	local ticket = self.seq
	local delay = 1
	local result
	local succeeded = false
	for attempt = 1, 4 do
		local ok, value = pcall(d.ownsAsync, userId, pass.id)
		if ok then
			succeeded = true
			result = value == true
			break
		end
		if d.log then
			d.log("warn", "UserOwnsGamePassAsync " .. key .. " essai " .. attempt .. " : " .. tostring(value))
		end
		if attempt < 4 then
			d.wait(delay)
			delay *= 2
		end
	end
	self.flying[flightKey] = nil
	-- Écritures APRÈS l'appel asynchrone : relire le cache (onPurchased / forget ont pu passer entre-temps).
	local gone = self.gone[userId]
	local current = self.cache[userId]
	local latest = current and current[key]
	self:_leave(userId) -- plus d'attente asynchrone ci-dessous : la pierre tombale peut être effacée
	if succeeded then
		if gone then
			return result
		end
		if not result then
			if latest and latest.owned and not latest.pending then
				return true -- positif confirmé par une autre vérification : jamais écrasé
			end
			if latest and latest.pending and latest.seq > ticket then
				return true -- « non » calculé AVANT l'achat annoncé : ne pas écraser, confirm() revérifiera
			end
		end
		current = self.cache[userId] or {}
		self.cache[userId] = current
		current[key] = { owned = result, at = d.now() }
		return result
	end
	if latest and latest.owned and latest.pending then
		latest.failAt = d.now()
		return true -- achat annoncé par le serveur Roblox, vérification impossible pour l'instant : on la retentera
	end
	if not gone then
		current = self.cache[userId] or {}
		self.cache[userId] = current
		current[key] = { owned = false, unknown = true, at = d.now() }
	end
	return nil
end

-- Revérifie une possession DÉJÀ CONFIRMÉE (remboursement ou retrait du passe côté Roblox) sans attendre la reconnexion.
-- maxAge : ancienneté minimale (secondes) de la dernière vérification pour relancer l'API (quota). Un seul appel en vol par
-- joueur et passe ; une erreur API ne retire jamais rien (la possession est conservée). Retour : true | false | nil comme owns().
-- Un « non » de l'API retire la possession du cache (elle redevient revérifiable par owns() comme toute absence).
function GamePassCore:recheck(userId: number, key: string, maxAge: number?): boolean?
	local d = self.deps
	local pass = d.passes[key]
	if not pass or pass.id == 0 then
		return false
	end
	local entry = self.cache[userId] and self.cache[userId][key]
	if not entry or not entry.owned or entry.pending then
		return self:owns(userId, key) -- rien de confirmé à revérifier : chemin habituel
	end
	if d.now() - (entry.checkedAt or entry.at) < (maxAge or 0) then
		return true
	end
	local flightKey = userId .. ":" .. key
	if self.flying[flightKey] then
		return true -- une vérification est déjà en vol : pas de second appel
	end
	self.flying[flightKey] = true
	self:_enter(userId)
	local ok, value = pcall(d.ownsAsync, userId, pass.id)
	self.flying[flightKey] = nil
	local latest = self.cache[userId] and self.cache[userId][key]
	local gone = self.gone[userId]
	self:_leave(userId)
	if gone or latest ~= entry then
		-- joueur parti, ou entrée remplacée pendant l'appel (nouvel achat annoncé, oubli) : cette réponse est périmée
		return cachedAnswer(latest)
	end
	if not ok then
		if d.log then
			d.log("warn", "UserOwnsGamePassAsync (revérification) " .. key .. " : " .. tostring(value))
		end
		entry.checkedAt = d.now() -- ne pas retenter à chaque appel ; possession conservée
		return true
	end
	if value == true then
		entry.checkedAt = d.now()
		return true
	end
	if d.log then
		d.log("warn", "passe " .. key .. " n'est plus possédé (remboursement ?) : avantages retirés")
	end
	self.cache[userId][key] = { owned = false, at = d.now() }
	return false
end

-- Confirmation d'achat reçue du serveur Roblox (PromptGamePassPurchaseFinished) : possession notée (affichage immédiat)
-- mais `pending` : le prochain owns() interroge UserOwnsGamePassAsync (un achat refusé ou remboursé se corrige seul).
function GamePassCore:onPurchased(userId: number, passId: number)
	for key, pass in self.deps.passes do
		if pass.id ~= 0 and pass.id == passId then
			local perUser = self.cache[userId] or {}
			self.cache[userId] = perUser
			self.seq += 1
			perUser[key] = { owned = true, pending = true, at = self.deps.now(), seq = self.seq }
			return key
		end
	end
	return nil
end

-- Lecture du cache SEULE (aucun appel API, jamais d'attente) : true seulement si la possession est CONFIRMÉE par l'API
-- (achat annoncé en attente = faux) ; inconnu = faux. Pour l'affichage et les portes (échec fermé).
function GamePassCore:peek(userId: number, key: string): boolean
	local entry = self.cache[userId] and self.cache[userId][key]
	return entry ~= nil and entry.owned == true and not entry.pending -- un achat annoncé non vérifié ne compte pas
end

-- Après un achat annoncé : revérifie auprès de l'API aux instants 0, 10, 20, 40, 60 et 90 s (la propagation Roblox peut retarder
-- UserOwnsGamePassAsync). Retour : true dès que la possession est CONFIRMÉE par l'API ; false sinon (refus, remboursement,
-- joueur parti, API muette pendant toute la durée).
function GamePassCore:confirm(userId: number, key: string): boolean
	local d = self.deps
	self:_enter(userId)
	local confirmed = false
	for _, delay in { 0, 10, 20, 40, 60, 90 } do
		if delay > 0 then
			d.wait(delay)
		end
		if self.gone[userId] then
			break
		end
		self:owns(userId, key, true)
		local entry = self.cache[userId] and self.cache[userId][key]
		if entry and entry.owned and not entry.pending then
			confirmed = true
			break
		end
	end
	self:_leave(userId)
	return confirmed
end

-- Multiplicateur cumulé pour une monnaie ET une activité, borné par maxMultiplier. 1 si aucun passe, si le passe n'a pas
-- de `appliesTo`, ou si l'activité n'y figure pas (activité absente = 1).
function GamePassCore:multiplier(userId: number, currency: string, activity: string?): number
	local product = 1
	for key, pass in self.deps.passes do
		local m = pass.multiplier and pass.multiplier[currency]
		-- appliesTo OBLIGATOIRE : sans liste d'activités, aucun multiplicateur (jamais de valeur par défaut).
		local applies = pass.appliesTo ~= nil and activity ~= nil and table.find(pass.appliesTo, activity) ~= nil
		if m and applies and self:owns(userId, key) == true then
			product *= m
		end
	end
	return math.min(product, self.deps.maxMultiplier or product)
end

return GamePassCore
