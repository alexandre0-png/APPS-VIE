-- Shared/UI/RewardModel : lecture des gains annoncés par le serveur (WalletChanged, ProgressionChanged). Pur.
-- Affichage seulement : aucun montant n'est calculé ni décidé ici.

local RewardModel = {}

RewardModel.Currencies = { "coins", "tokens", "xp" }

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- Gains positifs d'un delta de portefeuille { coins?, tokens?, xp? } ; dépenses et remboursements ignorés.
function RewardModel.gains(delta: any, reason: any): { [string]: number }
	local out = {}
	if type(delta) ~= "table" or reason == "refund" then
		return out
	end
	for _, currency in RewardModel.Currencies do
		local n = delta[currency]
		if isFinite(n) and n > 0 then
			out[currency] = math.floor(n)
		end
	end
	return out
end

-- Résumé de progression -> { level = n?, rankId = id? } à annoncer (niveau seulement s'il vient d'augmenter).
function RewardModel.progression(summary: any)
	local out = {}
	if type(summary) ~= "table" then
		return out
	end
	if type(summary.levelsGained) == "table" and #summary.levelsGained > 0 and isFinite(summary.level) then
		out.level = math.floor(summary.level)
	end
	if type(summary.ranksReached) == "table" and #summary.ranksReached > 0 then
		local last = summary.ranksReached[#summary.ranksReached]
		if type(last) == "string" then
			out.rankId = last
		elseif type(last) == "table" and type(last.id) == "string" then
			out.rankId = last.id
		end
	end
	return out
end

return RewardModel
