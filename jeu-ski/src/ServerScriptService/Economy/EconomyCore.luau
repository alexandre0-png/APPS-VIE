-- EconomyCore : versements et dépenses serveur avec plafonds, idempotence et journal. Logique pure (testable sous Lune).
-- Ne touche aux données que via `access` (fourni par PlayerData avec la capacité wallet) :
--   access.get(key, section) -> copie | nil
--   access.mutate(key, section, fn) -> ok, résultat | erreur
-- Aucun montant n'est accepté du client : les appelants sont des services serveur.

local Core = {}
Core.__index = Core

Core.Errors = {
	NOT_LOADED = "not_loaded",
	UNKNOWN_REASON = "unknown_reason",
	INVALID_AMOUNT = "invalid_amount",
	CURRENCY_NOT_ALLOWED = "currency_not_allowed",
	OVER_GRANT_CAP = "over_grant_cap",
	OVER_MAX_BALANCE = "over_max_balance", -- achat/remboursement qui dépasserait MaxBalance : refusé, jamais tronqué
	STUDIO_ONLY = "studio_only",
	INSUFFICIENT_FUNDS = "insufficient_funds",
	WRITE_FAILED = "write_failed",
}

local function isAmount(n)
	return type(n) == "number" and n == n and n >= 0 and n < math.huge and math.floor(n) == n
end

-- opts : config (Config.Economy), reasons (ReasonTable.build), rewards (Config.Rewards), access, now?, onChange?, log?, allowStudioOnly?
function Core.new(opts)
	local self = setmetatable({}, Core)
	self.config = assert(opts.config, "config requis")
	self.reasons = assert(opts.reasons, "reasons requis")
	self.rewards = opts.rewards
	self.access = assert(opts.access, "access requis")
	self.now = opts.now or os.time
	self.onChange = opts.onChange or function() end
	self.log = opts.log or function() end
	self.allowStudioOnly = opts.allowStudioOnly == true
	self.memoryJournal = {} -- [key] = { entries }
	self.lookup = opts.lookup or function(reasons, reason)
		return reasons[reason]
	end
	self.spendable = {}
	self.grantable = {}
	for _, c in self.config.Currencies do
		self.spendable[c] = true
		self.grantable[c] = true
	end
	for _, c in self.config.GrantableStats or {} do
		self.grantable[c] = true
	end
	return self
end

-- Vérifie une table de montants : entiers >= 0, clés de `allowed`, au moins un montant > 0.
function Core:_checkAmounts(amounts, allowed)
	if type(amounts) ~= "table" then
		return false
	end
	local any = false
	for currency, n in amounts do
		if not allowed[currency] or not isAmount(n) then
			return false
		end
		any = any or n > 0
	end
	return any
end

function Core:_dayIndex(): number
	return math.floor(self.now() / 86400)
end

function Core:_journal(key, entry)
	local list = self.memoryJournal[key]
	if not list then
		list = {}
		self.memoryJournal[key] = list
	end
	table.insert(list, entry)
	while #list > self.config.JournalSizeMemory do
		table.remove(list, 1)
	end
end

local function pushBounded(list, value, max)
	table.insert(list, value)
	while #list > max do
		table.remove(list, 1)
	end
end

-- Versement. reason : clé de ReasonTable. amounts : { coins?, tokens?, xp? }. opts.txId : identifiant idempotent.
-- Retour : { ok, granted = {..}, requested = {..}, truncated = bool, duplicate = bool, err = string? }
function Core:grant(key, reason: string, amounts, opts)
	local txId = opts and opts.txId
	local rule = self.lookup(self.reasons, reason)
	if not rule then
		return { ok = false, err = Core.Errors.UNKNOWN_REASON }
	end
	if rule.studioOnly and not self.allowStudioOnly then
		return { ok = false, err = Core.Errors.STUDIO_ONLY }
	end
	if not self:_checkAmounts(amounts, self.grantable) then
		return { ok = false, err = Core.Errors.INVALID_AMOUNT }
	end
	if txId ~= nil and (type(txId) ~= "string" or #txId == 0 or #txId > 64) then
		return { ok = false, err = Core.Errors.INVALID_AMOUNT }
	end
	for currency, n in amounts do
		local cap = rule.maxPerGrant[currency]
		if n > 0 and cap == nil then
			return { ok = false, err = Core.Errors.CURRENCY_NOT_ALLOWED }
		end
		if cap and n > cap then
			self.log("warn", string.format("grant refusé %s %s : %d > plafond %d", tostring(key), reason, n, cap))
			return { ok = false, err = Core.Errors.OVER_GRANT_CAP }
		end
	end

	local wallet = self.access.get(key, "wallet")
	local econ = self.access.get(key, "economy")
	if not wallet or not econ then
		return { ok = false, err = Core.Errors.NOT_LOADED }
	end
	if txId then
		for _, seen in econ.recentTx do
			if seen == txId then
				return { ok = true, duplicate = true, granted = {}, requested = amounts, truncated = false }
			end
		end
	end

	local day = self:_dayIndex()
	local daily = econ.daily
	if daily.day ~= day then
		daily = { day = day }
	end
	local granted, truncated = {}, false
	for currency, n in amounts do
		local allowed = n
		if not rule.exemptDailyCap then
			local soft = self.config.DailySoftCaps and self.config.DailySoftCaps[currency]
			if soft then
				-- Part au-delà du plafond souple versée à taux réduit.
				local full = math.clamp(soft.cap - (daily[currency] or 0), 0, allowed)
				allowed = full + math.floor((allowed - full) * soft.multiplier)
			end
			local cap = self.config.DailyCaps[currency]
			if cap then
				allowed = math.min(allowed, math.max(0, cap - (daily[currency] or 0)))
			end
		end
		local maxBal = self.config.MaxBalance[currency]
		if maxBal then
			allowed = math.min(allowed, math.max(0, maxBal - (wallet[currency] or 0)))
		end
		truncated = truncated or allowed < n
		granted[currency] = allowed
	end
	-- Raisons exemptées (achats, remboursements) : le joueur a payé, un versement partiel serait une perte.
	-- Refus complet pour que l'appelant (ProcessReceipt) ne valide pas la transaction.
	if truncated and rule.exemptDailyCap then
		return { ok = false, err = Core.Errors.OVER_MAX_BALANCE }
	end

	local t = self.now()
	local entry = { t = t, kind = "grant", reason = reason, req = amounts, got = granted, tx = txId }
	-- Deux mutations sans attente entre elles : atomiques dans le planificateur Luau.
	local okE, errE = self.access.mutate(key, "economy", function(e)
		if e.daily.day ~= day then
			e.daily = { day = day }
		end
		if not rule.exemptDailyCap then
			for currency, n in granted do
				e.daily[currency] = (e.daily[currency] or 0) + n
			end
		end
		if txId then
			pushBounded(e.recentTx, txId, self.config.RecentTxKept)
		end
		pushBounded(e.journal, entry, self.config.JournalSizePersisted)
	end)
	if not okE then
		return { ok = false, err = Core.Errors.WRITE_FAILED, detail = errE }
	end
	local okW, newWallet = self.access.mutate(key, "wallet", function(w)
		for currency, n in granted do
			w[currency] = (w[currency] or 0) + n
		end
		return table.clone(w)
	end)
	if not okW then
		self.log("error", "grant : wallet non écrit après economy : " .. tostring(newWallet))
		-- Annulation de l'écriture economy : sinon le txId resterait « déjà versé » sans crédit (revue sécu tour 3),
		-- et le compteur journalier compterait un versement inexistant.
		self.access.mutate(key, "economy", function(e)
			if txId and e.recentTx[#e.recentTx] == txId then
				table.remove(e.recentTx)
			end
			if e.journal[#e.journal] == entry then
				table.remove(e.journal)
			end
			if not rule.exemptDailyCap and e.daily.day == day then
				for currency, n in granted do
					e.daily[currency] = math.max(0, (e.daily[currency] or 0) - n)
				end
			end
		end)
		return { ok = false, err = Core.Errors.WRITE_FAILED, detail = newWallet }
	end
	self:_journal(key, entry)
	if truncated then
		self.log("info", string.format("grant tronqué %s %s (plafond)", tostring(key), reason))
	end
	self.onChange(key, newWallet, granted, reason)
	return { ok = true, granted = granted, requested = amounts, truncated = truncated, duplicate = false }
end

-- Dépense atomique : tout ou rien. Retour : ok, err?
function Core:spend(key, reason: string, amounts, opts)
	local txId = opts and opts.txId
	if not self.config.SpendReasons[reason] then
		return false, Core.Errors.UNKNOWN_REASON
	end
	if reason == "admin_test" and not self.allowStudioOnly then
		return false, Core.Errors.STUDIO_ONLY
	end
	if not self:_checkAmounts(amounts, self.spendable) then
		return false, Core.Errors.INVALID_AMOUNT
	end
	local wallet = self.access.get(key, "wallet")
	if not wallet then
		return false, Core.Errors.NOT_LOADED
	end
	for currency, n in amounts do
		if (wallet[currency] or 0) < n then
			return false, Core.Errors.INSUFFICIENT_FUNDS
		end
	end
	local entry = { t = self.now(), kind = "spend", reason = reason, req = amounts, got = amounts, tx = txId }
	local okW, newWallet = self.access.mutate(key, "wallet", function(w)
		for currency, n in amounts do
			if (w[currency] or 0) < n then
				error("insufficient") -- recontrôle sous mutation
			end
		end
		for currency, n in amounts do
			w[currency] -= n
		end
		return table.clone(w)
	end)
	if not okW then
		return false, Core.Errors.WRITE_FAILED
	end
	local okJ, errJ = self.access.mutate(key, "economy", function(e)
		pushBounded(e.journal, entry, self.config.JournalSizePersisted)
	end)
	if not okJ then
		self.log("warn", "spend : journal persisté non écrit : " .. tostring(errJ))
	end
	self:_journal(key, entry)
	local delta = {}
	for currency, n in amounts do
		delta[currency] = -n
	end
	self.onChange(key, newWallet, delta, reason)
	return true
end

function Core:balance(key)
	return self.access.get(key, "wallet")
end

function Core:journal(key)
	return table.clone(self.memoryJournal[key] or {})
end

-- Libère le journal mémoire d'un joueur parti (pas de fuite).
function Core:forget(key)
	self.memoryJournal[key] = nil
end

return Core
