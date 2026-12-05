-- ZooStats : historique du zoo sur 7 et 30 jours et menu du zoo (logique PURE).
-- Un compartiment par jour UTC : visiteurs, revenus (billets, habitats, boutiques), depenses, satisfaction, passages par habitat.
local ZooState
if script and script.Parent then
	ZooState = require(script.Parent:WaitForChild("ZooState"))
else
	ZooState = require("./ZooState")
end

local ZooStats = {}

ZooStats.HISTORY_DAYS = 30
local KEYS = { "visitors", "revenue", "expenses", "tickets", "stops", "shops", "satSum", "satN" }

local function emptyDay()
	local d = { visits = {} }
	for _, k in ipairs(KEYS) do
		d[k] = 0
	end
	return d
end

local function dayBucket(state, key)
	local days = state.stats.days
	local name = tostring(key)
	if days[name] == nil then
		days[name] = emptyDay()
		-- purge : on ne garde que les 30 jours les plus recents
		local keys = {}
		for k in pairs(days) do
			table.insert(keys, tonumber(k))
		end
		table.sort(keys)
		while #keys > ZooStats.HISTORY_DAYS do
			days[tostring(table.remove(keys, 1))] = nil
		end
	end
	return days[name]
end

-- Enregistre un lot d'evenements dans le jour `dayKey`. delta : champs numeriques de KEYS (>= 0) et visits = { [species] = n }.
function ZooStats.record(state, dayKey, delta)
	if not ZooState.isNumber(dayKey) then
		return false
	end
	local d = dayBucket(state, math.floor(dayKey))
	if d == nil then
		return false -- jour deja purge (trop ancien)
	end
	for _, k in ipairs(KEYS) do
		local v = delta[k]
		if ZooState.isNumber(v) and v > 0 then
			d[k] = math.min(d[k] + v, 1e12)
		end
	end
	if type(delta.visits) == "table" then
		for species, n in pairs(delta.visits) do
			if type(species) == "string" and ZooState.isNumber(n) and n > 0 then
				d.visits[species] = (d.visits[species] or 0) + n
			end
		end
	end
	local t = state.stats.totals
	t.visitors += ZooState.isNumber(delta.visitors) and delta.visitors > 0 and delta.visitors or 0
	t.revenue += ZooState.isNumber(delta.revenue) and delta.revenue > 0 and delta.revenue or 0
	t.expenses += ZooState.isNumber(delta.expenses) and delta.expenses > 0 and delta.expenses or 0
	return true
end

-- Somme des `days` derniers jours (jour courant inclus).
function ZooStats.window(state, now, days)
	local today = ZooState.dayKey(now)
	local out = emptyDay()
	out.profit = 0
	for i = 0, days - 1 do
		local d = state.stats.days[tostring(today - i)]
		if d then
			for _, k in ipairs(KEYS) do
				out[k] += d[k]
			end
			for species, n in pairs(d.visits) do
				out.visits[species] = (out.visits[species] or 0) + n
			end
		end
	end
	out.profit = out.revenue - out.expenses
	out.satisfaction = out.satN > 0 and math.floor(out.satSum / out.satN * 10 + 0.5) / 10 or 0
	return out
end

-- Habitat le plus populaire sur une fenetre : (speciesId, passages) ou (nil, 0). Egalite : ordre alphabetique stable.
function ZooStats.mostPopular(window)
	local best, bestN = nil, 0
	for species, n in pairs(window.visits) do
		if n > bestN or (n == bestN and best ~= nil and species < best) then
			best, bestN = species, n
		end
	end
	return best, bestN
end

-- Historique jour par jour (du plus ancien au plus recent) pour un graphique : `days` entrees, zeros si absent.
function ZooStats.series(state, now, days)
	local today = ZooState.dayKey(now)
	local out = {}
	for i = days - 1, 0, -1 do
		local d = state.stats.days[tostring(today - i)]
		table.insert(out, {
			Day = today - i,
			Visitors = d and d.visitors or 0,
			Revenue = d and d.revenue or 0,
			Expenses = d and d.expenses or 0,
			Profit = d and (d.revenue - d.expenses) or 0,
		})
	end
	return out
end

-- Menu du zoo : visiteurs (actuels et du jour), revenus, depenses, benefices, satisfaction, habitat populaire, historiques.
function ZooStats.menu(state, now, currentVisitors)
	local today = ZooStats.window(state, now, 1)
	local week = ZooStats.window(state, now, 7)
	local month = ZooStats.window(state, now, 30)
	local popular, popularN = ZooStats.mostPopular(month)
	return {
		VisitorsNow = currentVisitors or 0,
		VisitorsToday = today.visitors,
		RevenueToday = today.revenue,
		ExpensesToday = today.expenses,
		ProfitToday = today.profit,
		Satisfaction = today.satN > 0 and today.satisfaction or math.floor(state.reputation * 10 + 0.5) / 10,
		Reputation = math.floor(state.reputation * 10 + 0.5) / 10,
		MostPopular = popular,
		MostPopularVisits = popularN,
		Week = {
			Visitors = week.visitors,
			Revenue = week.revenue,
			Expenses = week.expenses,
			Profit = week.profit,
			Satisfaction = week.satisfaction,
		},
		Month = {
			Visitors = month.visitors,
			Revenue = month.revenue,
			Expenses = month.expenses,
			Profit = month.profit,
			Satisfaction = month.satisfaction,
		},
		Series7 = ZooStats.series(state, now, 7),
		Series30 = ZooStats.series(state, now, 30),
		Cash = math.floor(state.cash),
		Totals = {
			Visitors = state.stats.totals.visitors,
			Revenue = state.stats.totals.revenue,
			Expenses = state.stats.totals.expenses,
		},
	}
end

return ZooStats
