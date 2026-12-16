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
		gone = {}, -- [userId] = true : joueur parti, ne plus écrire dans le cache (appels asynchrones en vol)
	}, GamePassCore)
end

function GamePassCore:forget(userId: number)
	self.cache[userId] = nil
	self.gone[userId] = true
end

-- Joueur (re)connecté : le cache peut de nouveau être alimenté.
function GamePassCore:join(userId: number)
	self.gone[userId] = nil
end

-- Retour : true | false | nil (inconnu : erreur API).
function GamePassCore:owns(userId: number, key: string, force: boolean?): boolean?
	local d = self.deps
	local pass = d.passes[key]
	if not pass or pass.id == 0 then
		return false -- non créé : personne ne le possède
	end
	local perUser = self.cache[userId] or {}
	local entry = perUser[key]
	if entry and entry.owned and not entry.pending then
		return true
	end
	-- `force` ne contourne pas un résultat négatif de moins de forceMinAge secondes (quota d'API).
	local ttl = if force then (d.forceMinAge or 10) else (d.negativeTtl or 60)
	if entry and not entry.unknown and not entry.pending and d.now() - entry.at < ttl then
		return false
	end
	-- Erreur API récente : ne pas rebloquer chaque appelant pendant failTtl secondes (réponse « inconnu » immédiate).
	if entry and entry.unknown and d.now() - entry.at < (d.failTtl or 15) then
		return nil
	end
	self.seq += 1
	local ticket = self.seq
	local delay = 1
	for attempt = 1, 4 do
		local ok, result = pcall(d.ownsAsync, userId, pass.id)
		if ok then
			if not self.gone[userId] then
				-- relire le cache APRÈS l'appel asynchrone (onPurchased a pu créer une autre table entre-temps)
				local current = self.cache[userId] or {}
				self.cache[userId] = current
				local latest = current[key]
				if result ~= true and latest and latest.pending and latest.seq > ticket then
					return true -- réponse « non » calculée AVANT l'achat annoncé : ne pas écraser, confirm() revérifiera
				end
				current[key] = { owned = result == true, at = d.now() }
			end
			return result == true
		end
		if d.log then
			d.log("warn", "UserOwnsGamePassAsync " .. key .. " essai " .. attempt .. " : " .. tostring(result))
		end
		if attempt < 4 then
			d.wait(delay)
			delay *= 2
		end
	end
	if entry and entry.owned and entry.pending then
		return true -- achat annoncé par le serveur Roblox, vérification impossible pour l'instant : on la retentera
	end
	if not self.gone[userId] then
		local current = self.cache[userId] or {}
		self.cache[userId] = current
		current[key] = { owned = false, unknown = true, at = d.now() }
	end
	return nil
end

-- Confirmation d'achat reçue du serveur Roblox (PromptGamePassPurchaseFinished) : possession notée (affichage immédiat)
-- mais `pending` : le prochain owns() interroge UserOwnsGamePassAsync (un achat refusé ou remboursé se corrige seul).
function GamePassCore:onPurchased(userId: number, passId: number)
	if self.gone[userId] then
		return nil
	end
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

-- Après un achat annoncé : revérifie auprès de l'API aux instants 0, 10, 20 et 40 s (la propagation Roblox peut retarder
-- UserOwnsGamePassAsync). Retour : true dès que la possession est CONFIRMÉE par l'API ; false sinon (refus, remboursement,
-- joueur parti, API muette pendant toute la durée).
function GamePassCore:confirm(userId: number, key: string): boolean
	local d = self.deps
	for _, delay in { 0, 10, 20, 40 } do
		if delay > 0 then
			d.wait(delay)
		end
		if self.gone[userId] then
			return false
		end
		self:owns(userId, key, true)
		local entry = self.cache[userId] and self.cache[userId][key]
		if entry and entry.owned and not entry.pending then
			return true
		end
	end
	return false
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
