--!strict
-- Simulateur d'économie. Usage : lune run tools/simulate_economy.luau   (depuis jeu-ski/)
-- Reproductible : graine fixe, aucune dépendance au temps. Lit uniquement src/ReplicatedStorage/Config.

local Sim = require("./lib/simcore")
local Rewards = require("../src/ReplicatedStorage/Config/Rewards")
local Economy = require("../src/ReplicatedStorage/Config/Economy")
local Progression = require("../src/ReplicatedStorage/Config/Progression")
local Prices = require("../src/ReplicatedStorage/Config/Prices")
local Season = require("../src/ReplicatedStorage/Config/Season")
local LiveBudget = require("./lib/livebudget")

local SEED = 20261212
local DAYS, HOURS_PER_DAY = 90, 2

local function pad(s: any, n: number): string
	local str = tostring(s)
	return str .. string.rep(" ", math.max(0, n - #str))
end

print("== 1. Revenus de référence par activité (théorique, avant anti-farm) ==")
print(pad("activité", 12) .. pad("moy.", 7) .. pad("max", 7) .. pad("cycle", 7) .. pad("/min moy", 10) .. pad("/min max", 10) .. pad("/h moy", 8) .. "famille")
local ids = {}
for id in Rewards.Activities do
	table.insert(ids, id)
end
table.sort(ids)
for _, id in ids do
	local a = Rewards.Activities[id]
	local avgPm, maxPm = Sim.perMinute(id)
	print(
		pad(id, 12)
			.. pad(Rewards.average(id), 7)
			.. pad(Rewards.maxPayout(id), 7)
			.. pad(a.cycleMinutes, 7)
			.. pad(string.format("%.1f", avgPm), 10)
			.. pad(string.format("%.1f", maxPm), 10)
			.. pad(math.floor(avgPm * 60), 8)
			.. a.family
	)
end

print("")
print("== 2. Courbe de niveaux ==")
for _, l in { 2, 5, 10, 20, 30, 45, 60 } do
	print(string.format("niveau %2d : XP suivante %6s, XP cumulée %7d, rang %s", l, tostring(Progression.xpToNext(l)), Progression.totalXpForLevel(l), Progression.rankForLevel(l)))
end

print("")
print("== 3. Prix par palier (pièces) ==")
for _, tier in Prices.TierOrder do
	if tier ~= "starter" then
		local parts = {}
		for _, slot in Prices.SlotOrder do
			table.insert(parts, slot .. "=" .. Prices.priceOf(tier, slot))
		end
		print(pad(tier, 13) .. "kit=" .. pad(Prices.kitCost(tier), 8) .. table.concat(parts, " "))
	end
end

print("")
print(string.format("== 4. Simulation : %d jours x %d h/jour, graine %d ==", DAYS, HOURS_PER_DAY, SEED))
local results = {}
for _, name in { "novice", "average", "expert" } do
	local r = Sim.simulate(Sim.Profiles[name], { days = DAYS, hoursPerDay = HOURS_PER_DAY, seed = SEED })
	results[name] = r
	print("")
	print(
		string.format(
			"-- %s : %.0f h de jeu, %d pièces gagnées (activités %d, missions %d, série %d, premières fois %d), dépensées %d, solde %d",
			name,
			r.playHours,
			r.coinsEarned,
			r.coinsFromActivities,
			r.coinsFromMissions,
			r.coinsFromStreak,
			r.coinsFromFirstTimes,
			r.coinsSpent,
			r.balance
		)
	)
	print(string.format("   pièces/h (activités seules) = %.0f ; tout compris = %.0f ; jours plafond souple = %d", r.hourlyRate, r.coinsEarned / r.playHours, r.capHitDays))
	local firstStd = r.purchases[1]
	if firstStd then
		print(string.format("   1er achat (%s, %d pièces) à %.2f h de jeu (%.0f min)", firstStd.label, firstStd.price, firstStd.hour, firstStd.hour * 60))
	end
	local firstTier: { [string]: boolean } = {}
	for _, p in r.purchases do
		local tier = string.match(p.label, "^(%a+)") :: string
		if not firstTier[tier] then
			firstTier[tier] = true
			print(string.format("   premier objet %-13s %-18s à %6.1f h", tier, p.label .. " (" .. p.price .. ")", p.hour))
		end
	end
	local kitDone: { [string]: number } = {}
	local count: { [string]: number } = {}
	for _, p in r.purchases do
		local tier = string.match(p.label, "^(%a+)") :: string
		count[tier] = (count[tier] or 0) + 1
		if count[tier] == #Prices.SlotOrder then
			kitDone[tier] = p.hour
		end
	end
	for _, tier in Prices.TierOrder do
		if kitDone[tier] then
			print(string.format("   kit complet %-13s à %6.1f h", tier, kitDone[tier]))
		end
	end
	local lv = {}
	for _, l in { 5, 10, 20, 30, 45, 60 } do
		table.insert(lv, string.format("N%d=%s", l, r.levelHour[l] and string.format("%.1fh", r.levelHour[l]) or "—"))
	end
	print("   niveaux : " .. table.concat(lv, " ") .. string.format(" ; niveau final %d (%s)", r.level, Progression.rankForLevel(r.level)))
	local per = {}
	for _, id in ids do
		local pa = r.perActivity[id]
		if pa and pa.minutes > 0 then
			table.insert(per, string.format("%s %.1f/min", id, pa.coins / pa.minutes))
		end
	end
	print("   rendement réel : " .. table.concat(per, ", "))
	print(string.format("   jetons %d, réputation %d (%s)", r.tokens, r.reputation, Progression.reputationTier(r.reputation)))
end

print("")
print("== 5. Écart débutant / expert (même temps de jeu, mêmes missions) ==")
local n, e = results.novice, results.expert
print(string.format("pièces/h activités : novice %.0f, expert %.0f, ratio %.2f", n.hourlyRate, e.hourlyRate, e.hourlyRate / n.hourlyRate))
print(
	string.format(
		"pièces/h tout compris : novice %.0f, expert %.0f, ratio %.2f",
		n.coinsEarned / n.playHours,
		e.coinsEarned / e.playHours,
		(e.coinsEarned / e.playHours) / (n.coinsEarned / n.playHours)
	)
)

print("")
print("== 6. Inflation (pièces non dépensées) ==")
for _, name in { "novice", "average", "expert" } do
	local r = results[name]
	local rate = r.coinsEarned / r.playHours
	print(string.format("%-8s solde %8d = %.1f h de revenu ; dépensé %d sur %d gagné (%.0f %%)", name, r.balance, r.balance / rate, r.coinsSpent, r.coinsEarned, 100 * r.coinsSpent / r.coinsEarned))
end
local g = Sim.simulate(Sim.Profiles.grinder_race, { days = 30, hoursPerDay = 6, seed = SEED, missions = false })
print(
	string.format(
		"grinder course 6 h/jour : %.0f pièces/h, plafond souple atteint %d jours/30, max %d pièces/jour (plafond dur %d)",
		g.hourlyRate,
		g.capHitDays,
		math.max(table.unpack(g.dayCoins)),
		Economy.AntiFarm.dailyCoinHardCap
	)
)

print("")
print("== 7. Budget hors activité principale (missions + série + direct + saison gratuite + rang), seuil " .. string.format("%.0f %%", LiveBudget.Limit * 100) .. " ==")
local budgetFailed = false
for _, name in { "novice", "average", "expert" } do
	local r = results[name]
	for _, sc in LiveBudget.scenarios(Economy) do
		local b = LiveBudget.share(r, Economy, Season, DAYS, sc.rankCoinsPerWeek)
		local ok = b.share < LiveBudget.Limit
		budgetFailed = budgetFailed or not ok
		print(
			string.format(
				"%-8s %-34s part %.1f %% (hors activité %d sur %d ; direct %d = défi %d + course %d + rang %d + saison %d) %s",
				name,
				sc.name,
				b.share * 100,
				b.offMain,
				b.total,
				b.live.total,
				b.live.daily,
				b.live.weekly,
				b.live.rank,
				b.live.season,
				if ok then "OK" else "DÉPASSÉ"
			)
		)
	end
end
if budgetFailed then
	error("budget hors activité principale >= seuil")
end
