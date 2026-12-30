-- Shared/UI/RewardModel : lecture des gains annoncés par le serveur (WalletChanged, ProgressionChanged). Pur.
-- Affichage seulement : aucun montant n'est calculé ni décidé ici.

local RewardModel = {}

RewardModel.Currencies = { "coins", "tokens", "xp" }
RewardModel.MaxShown = 1e9 -- plafond d'affichage : une valeur démesurée ne doit jamais faire échouer un formatage

-- Missions d'une période écoulée, versées par le serveur : un seul message les annonce (MissionsSettled), pas un gain de plus.
RewardModel.SettledPrefix = "mission:late."

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- Gains positifs d'un delta de portefeuille { coins?, tokens?, xp? } ; dépenses et remboursements ignorés.
function RewardModel.gains(delta: any, reason: any): { [string]: number }
	local out = {}
	if type(delta) ~= "table" or reason == "refund" or (type(reason) == "string" and string.sub(reason, 1, #RewardModel.SettledPrefix) == RewardModel.SettledPrefix) then
		return out
	end
	for _, currency in RewardModel.Currencies do
		local n = delta[currency]
		if isFinite(n) and n >= 1 then -- un gain fractionnaire (< 1) ne s'affiche pas (« +0 »)
			out[currency] = math.floor(math.min(n, RewardModel.MaxShown))
		end
	end
	return out
end

-- Résumé de progression -> { level = n?, rankId = id?, licenses = { id… }? } à annoncer (niveau seulement s'il vient d'augmenter).
function RewardModel.progression(summary: any)
	local out = {}
	if type(summary) ~= "table" then
		return out
	end
	if type(summary.levelsGained) == "table" and #summary.levelsGained > 0 and isFinite(summary.level) then
		out.level = math.floor(math.clamp(summary.level, 0, RewardModel.MaxShown))
	end
	if type(summary.ranksReached) == "table" and #summary.ranksReached > 0 then
		local last = summary.ranksReached[#summary.ranksReached]
		if type(last) == "string" then
			out.rankId = last
		elseif type(last) == "table" and type(last.id) == "string" then
			out.rankId = last.id
		end
	end
	if type(summary.newLicenses) == "table" then
		local licenses = {}
		for _, id in summary.newLicenses do
			if type(id) == "string" and #id <= 16 and string.match(id, "^%l+$") and #licenses < 8 then
				table.insert(licenses, id)
			end
		end
		out.licenses = if #licenses > 0 then licenses else nil
	end
	return out
end

return RewardModel
