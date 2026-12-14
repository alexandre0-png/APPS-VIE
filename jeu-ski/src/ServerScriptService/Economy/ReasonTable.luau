-- ReasonTable : construit la table des raisons de versement à partir de Config (Economy, Rewards, Products). Logique pure.
-- Résultat : { [reason] = { maxPerGrant = { [stat] = n }, exemptDailyCap = bool, studioOnly = bool } }
-- Activités (Config.Rewards) : plafond = récompense maximale possible (max + bonusMax + firstTime + firstOnContent)
-- x Economy.MaxMultiplier ; XP = pièces x XPRatio ; jetons et réputation = meilleur résultat x MaxMultiplier.
-- Missions : raison "mission" (appel "mission:<id>"), plafond = budget maximal de Economy.MissionBudget, hors plafond journalier.

local ReasonTable = {}

local function maxOf(t)
	local m = 0
	for _, v in t or {} do
		m = math.max(m, v)
	end
	return m
end

function ReasonTable.build(economy, rewards, products)
	local out = {}
	local mult = economy.MaxMultiplier
	for key, a in rewards.Activities do
		local coinsMax = a.max + (a.bonusMax or 0) + (a.firstTime or 0) + math.ceil(a.max * (a.firstOnContent or 0))
		local caps = {
			coins = math.ceil(coinsMax * mult),
			xp = math.ceil(coinsMax * (economy.XPRatio or 0) * mult),
		}
		local tokens = maxOf(a.tokens)
		if tokens > 0 then
			caps.tokens = math.ceil(tokens * mult)
		end
		local rep = maxOf(a.reputation)
		if rep > 0 then
			caps.reputation = math.ceil(rep * mult)
		end
		out[key] = { maxPerGrant = caps, exemptDailyCap = false, studioOnly = false }
	end
	-- Premières fois : versement séparé, hors plafonds journaliers (Economy.AntiFarm : « premières fois exclues »).
	local firstMax = 0
	for _, a in rewards.Activities do
		firstMax = math.max(firstMax, (a.firstTime or 0) + math.floor(a.min * (a.firstOnContent or 0)))
	end
	assert(out.first_time == nil, "raison en double : first_time")
	out.first_time = { maxPerGrant = { coins = math.ceil(firstMax * mult) }, exemptDailyCap = true, studioOnly = false }
	if economy.MissionBudget then
		local caps = { coins = 0, xp = 0, tokens = 0, reputation = 0 }
		for _, b in economy.MissionBudget do
			caps.coins = math.max(caps.coins, b.max or 0)
			caps.xp = math.max(caps.xp, b.xpMax or 0)
			caps.tokens = math.max(caps.tokens, b.tokensMax or 0)
			caps.reputation = math.max(caps.reputation, b.reputationMax or 0)
		end
		assert(out.mission == nil, "raison en double : mission")
		out.mission = { maxPerGrant = caps, exemptDailyCap = true, studioOnly = false }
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
