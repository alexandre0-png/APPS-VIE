-- ReasonTable : construit la table des raisons de versement à partir de Config (Economy, Rewards, Products). Logique pure.
-- Résultat : { [reason] = { maxPerGrant = { [currency] = n }, exemptDailyCap = bool, studioOnly = bool, rewardKey = string? } }

local ReasonTable = {}

function ReasonTable.build(economy, rewards, products)
	local out = {}
	for key, ranges in rewards.Activities do
		local caps = {}
		for currency, range in ranges do
			caps[currency] = math.ceil(range[2] * economy.MaxMultiplier)
		end
		out[key] = { maxPerGrant = caps, exemptDailyCap = false, studioOnly = false, rewardKey = key }
	end
	-- Versements uniques exemptés des plafonds journaliers (rang de carrière, jalon de maîtrise, tutoriel).
	for key, ranges in rewards.ExemptActivities or {} do
		assert(out[key] == nil, "raison en double : " .. key)
		local caps = {}
		for currency, range in ranges do
			caps[currency] = math.ceil(range[2] * economy.MaxMultiplier)
		end
		out[key] = { maxPerGrant = caps, exemptDailyCap = true, studioOnly = false, rewardKey = key }
	end
	for key, def in economy.SystemReasons do
		assert(out[key] == nil, "raison en double : " .. key)
		local caps = {}
		if key == "purchase" then
			for _, product in products.DevProducts do
				for currency, amount in product.grant or {} do
					caps[currency] = math.max(caps[currency] or 0, amount)
				end
			end
		else
			for currency, amount in def.maxPerGrant or {} do
				caps[currency] = amount
			end
		end
		out[key] = {
			maxPerGrant = caps,
			exemptDailyCap = def.exemptDailyCap == true,
			studioOnly = def.studioOnly == true,
		}
	end
	return out
end

-- Règle applicable à une raison : exacte, sinon préfixe avant ":" (ex. "mission:daily_easy_3" -> "mission").
function ReasonTable.lookup(reasons, reason: string)
	if type(reason) ~= "string" then
		return nil
	end
	local rule = reasons[reason]
	if rule then
		return rule
	end
	local base = string.match(reason, "^([%w_]+):[%w_%-%.]+$")
	return base and reasons[base] or nil
end

return ReasonTable
