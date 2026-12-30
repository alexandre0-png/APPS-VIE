-- Shared/UI/StreakModel : vues d'économie côté interface (série de connexion, réclamation de mission, mission terminée). Pur.
-- Le serveur est l'autorité : ce module ne calcule AUCUN gain ni récompense. Il valide la forme des charges utiles reçues
-- (non fiables : types, bornes, longueurs), borne les nombres affichés et ne fait que choisir quoi montrer.
-- Une récompense de série ne se paie jamais : aucune notion de prix ici.

local StreakModel = {}

StreakModel.MaxShown = 1e9 -- plafond d'affichage d'un montant
StreakModel.MaxDays = 7 -- nombre maximal de pastilles de récompense
StreakModel.MaxStreak = 1e6 -- plafond d'affichage du nombre de jours de suite
StreakModel.Currencies = { "coins", "xp", "tokens", "reputation" } -- ordre fixe d'affichage des montants versés
StreakModel.StreakReasons = { "already_claimed", "grant_failed", "not_loaded" }

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function amount(n: any): number
	return if isFinite(n) and n >= 0 then math.floor(math.min(n, StreakModel.MaxShown)) else 0
end

local REASON_OK = {}
for _, r in StreakModel.StreakReasons do
	REASON_OK[r] = true
end

-- Montants versés { coins, xp, tokens, reputation } : entiers >= 0 bornés (clé absente = 0).
function StreakModel.normalizeGranted(granted: any)
	local out = { coins = 0, xp = 0, tokens = 0, reputation = 0 }
	if type(granted) == "table" then
		for _, key in StreakModel.Currencies do
			out[key] = amount(granted[key])
		end
	end
	return out
end

-- Libellés d'affichage des montants non nuls : { { key = "coins", amount = 120 }, ... } dans l'ordre fixe.
function StreakModel.grantedParts(granted: any, fraction: number?)
	local g = StreakModel.normalizeGranted(granted)
	local f = if fraction == nil then 1 else math.clamp(fraction, 0, 1)
	local parts = {}
	for _, key in StreakModel.Currencies do
		if g[key] > 0 then
			-- fraction < 1 : simple interpolation d'AFFICHAGE du compteur animé vers le montant serveur
			table.insert(parts, { key = key, amount = if f >= 1 then g[key] else math.floor(g[key] * f + 0.5) })
		end
	end
	return parts
end

-- Série de connexion (RequestStreak) -> vue, ou nil si la charge utile est inutilisable (état « erreur »).
function StreakModel.normalize(payload: any)
	if type(payload) ~= "table" or type(payload.rewards) ~= "table" then
		return nil
	end
	local rewards = {}
	for i = 1, StreakModel.MaxDays do
		local value = payload.rewards[i]
		if value == nil then
			break
		end
		if not isFinite(value) then
			return nil
		end
		rewards[i] = amount(value)
	end
	if #rewards == 0 then
		return nil
	end
	local position = if isFinite(payload.position) then math.floor(payload.position) else 1
	position = math.clamp(position, 1, #rewards)
	local count = if isFinite(payload.count) then math.floor(math.clamp(payload.count, 0, StreakModel.MaxStreak)) else 0
	local nextCount = if isFinite(payload.nextCount) then math.floor(math.clamp(payload.nextCount, 0, StreakModel.MaxStreak)) else count
	return {
		count = count,
		claimedToday = payload.claimedToday == true,
		nextCount = nextCount,
		position = position,
		nextReward = if isFinite(payload.nextReward) then amount(payload.nextReward) else rewards[position],
		rewards = rewards,
		resetAt = if isFinite(payload.resetAt) then payload.resetAt else nil,
	}
end

-- Pastilles : { { index, reward, state } } avec state = "done" (déjà versée dans le cycle), "today" (jour courant, claimed
-- selon la vue) ou "upcoming". La position vient du serveur ; le client ne la déduit pas.
function StreakModel.slots(view: any)
	local out = {}
	if type(view) ~= "table" then
		return out
	end
	for i, reward in view.rewards do
		local state = "upcoming"
		if i < view.position then
			state = "done"
		elseif i == view.position then
			state = "today"
		end
		table.insert(out, { index = i, reward = reward, state = state })
	end
	return out
end

-- Le bouton « Récupérer » n'est actif que si le serveur déclare la récompense du jour non réclamée.
function StreakModel.canClaim(view: any): boolean
	return type(view) == "table" and view.claimedToday == false
end

-- Vrai quand le moment de réinitialisation annoncé par le serveur est passé : la vue doit être redemandée.
function StreakModel.expired(view: any, now: number): boolean
	return type(view) == "table" and view.resetAt ~= nil and isFinite(now) and now >= view.resetAt
end

-- Réponse de ClaimStreak -> { ok, reason?, coins }. Toute forme inattendue = échec « error » (jamais de montant inventé).
function StreakModel.normalizeClaim(res: any)
	if type(res) ~= "table" then
		return { ok = false, reason = "error", coins = 0 }
	end
	local reason = if type(res.reason) == "string" and REASON_OK[res.reason] then res.reason else nil
	if res.ok == true then
		return { ok = true, coins = StreakModel.normalizeGranted(res.granted).coins }
	end
	return { ok = false, reason = reason or "error", coins = 0 }
end

-- Événement MissionClaimed -> { id, ok, reason?, granted } ou nil si illisible.
function StreakModel.normalizeClaimed(payload: any)
	if type(payload) ~= "table" or type(payload.id) ~= "string" or #payload.id == 0 or #payload.id > 64 then
		return nil
	end
	local ok = payload.ok == true
	return {
		id = payload.id,
		ok = ok,
		reason = if not ok and type(payload.reason) == "string" then string.sub(payload.reason, 1, 32) else nil,
		granted = if ok then StreakModel.normalizeGranted(payload.granted) else StreakModel.normalizeGranted(nil),
	}
end

-- Événement MissionReady -> { id, titleKey, target? } ou nil (clé de titre : chaîne courte seulement ; l'existence de la clé est
-- vérifiée par l'appelant, qui connaît Locale).
function StreakModel.normalizeReady(payload: any)
	if type(payload) ~= "table" or type(payload.id) ~= "string" or #payload.id == 0 or #payload.id > 64 then
		return nil
	end
	if type(payload.titleKey) ~= "string" or #payload.titleKey == 0 or #payload.titleKey > 96 or string.match(payload.titleKey, "^mission%.[%w_%.]+%.title$") == nil then
		return nil
	end
	return { id = payload.id, titleKey = payload.titleKey, target = if isFinite(payload.target) and payload.target > 0 then payload.target else nil }
end

return StreakModel
