--!strict
-- Noyau du simulateur d'économie : déterministe (graine fixe), sans dépendance Roblox, lit uniquement Config/.
-- Utilisé par tools/simulate_economy.luau (rapport) et tests/economy.test.luau (invariants).

local Rewards = require("../../src/ReplicatedStorage/Config/Rewards")
local Economy = require("../../src/ReplicatedStorage/Config/Economy")
local Progression = require("../../src/ReplicatedStorage/Config/Progression")
local Prices = require("../../src/ReplicatedStorage/Config/Prices")
local Missions = require("../../src/ReplicatedStorage/Config/Missions")

local Sim = {}

-- Nombre de pistes par palier de difficulté (CDC : 5 vertes, 7 bleues, 6 rouges, 4 noires, 4 freeride).
local TRACKS_PER_TIER = { 5, 7, 6, 4, 4 }
local TIER_LICENSE = { "green", "blue", "red", "black", "freeride" }
local TIER_MAX_DIFFICULTY = { 0.2, 0.4, 0.65, 0.85, 1.0 } -- difficulté d maximale atteignable par palier
local POI_COUNT = 20
local LOBBY_SIZE = 8

export type Profile = {
	name: string,
	skill: number, -- [0,1] niveau d'habileté moyen
	idle: number, -- part du temps de jeu réellement passée dans des activités
	mix: { [string]: number }, -- poids de choix des activités
	missionRate: number, -- probabilité de terminer chaque mission proposée
	prefDifficulty: number, -- difficulté visée quand les licences le permettent
}

Sim.Profiles = {
	novice = {
		name = "novice",
		skill = 0.2,
		idle = 0.7,
		mix = { descent = 0.25, race = 0.3, slalom = 0.1, freestyle = 0.1, battle = 0.15, exploration = 0.1 },
		missionRate = 0.6,
		prefDifficulty = 0.1,
	},
	average = {
		name = "average",
		skill = 0.5,
		idle = 0.8,
		mix = { descent = 0.1, race = 0.4, slalom = 0.1, freestyle = 0.15, battle = 0.15, exploration = 0.1 },
		missionRate = 0.8,
		prefDifficulty = 0.5,
	},
	expert = {
		name = "expert",
		skill = 0.85,
		idle = 0.9,
		mix = { descent = 0.05, race = 0.45, slalom = 0.1, freestyle = 0.15, battle = 0.15, exploration = 0.1 },
		missionRate = 1.0,
		prefDifficulty = 0.9,
	},
	-- Joueur qui ne fait QUE l'activité la plus rentable : sert aux tests « secondaire jamais plus rentable ».
	grinder_race = {
		name = "grinder_race",
		skill = 0.85,
		idle = 1.0,
		mix = { race = 1 },
		missionRate = 0,
		prefDifficulty = 1.0,
	},
} :: { [string]: Profile }

-- Générateur pseudo-aléatoire Park-Miller (reproductible).
local function newRng(seed: number)
	local state = seed % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	return function(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
end

local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end

local function tierForDifficulty(d: number): number
	for i, maxD in TIER_MAX_DIFFICULTY do
		if d <= maxD then
			return i
		end
	end
	return #TIER_MAX_DIFFICULTY
end

local function highestTier(level: number): number
	local best = 1
	for i, license in TIER_LICENSE do
		if Progression.licenseUnlocked(license, level) then
			best = i
		end
	end
	return best
end

export type Result = {
	profile: string,
	days: number,
	hoursPerDay: number,
	playHours: number,
	coinsEarned: number,
	coinsFromActivities: number,
	coinsFromMissions: number,
	coinsFromFirstTimes: number,
	coinsSpent: number,
	coinsFromFees: number, -- droits d'inscription pro payés (puits)
	balance: number,
	tokens: number,
	reputation: number,
	level: number,
	xp: number,
	perActivity: { [string]: { coins: number, minutes: number, runs: number } },
	levelHour: { [number]: number }, -- heure de jeu à laquelle un niveau est atteint
	purchases: { { label: string, price: number, hour: number } },
	capHitDays: number, -- jours où le plafond souple a été atteint
	dayCoins: { number }, -- pièces d'activités par jour
	hourlyRate: number, -- pièces/heure (activités seules) sur toute la simulation
}

-- Pièces d'une participation avant anti-farm et état du résultat (place, victoire...).
local function runOutcome(activityId: string, d: number, skill: number, rnd: () -> number)
	local q = clamp01(skill + (rnd() + rnd() - 1) * 0.3)
	local act = Rewards.Activities[activityId]
	local factor, base_d, result = 0, d, "finish"
	if activityId == "race" or activityId == "slalom" then
		local place = 1 + math.floor((1 - q) * LOBBY_SIZE)
		factor = Rewards.placeFactor(place)
		if place == Rewards.WinPlace then
			result = "win"
		elseif place <= Rewards.PodiumMaxPlace then
			result = "podium"
		end
	elseif activityId == "freestyle" then
		base_d = q -- la base dépend du score réalisé
		factor = clamp01((q - 0.5) / 0.5)
		result = if q >= 0.9 then "win" elseif q >= 0.7 then "podium" else "finish"
	elseif activityId == "battle" then
		base_d = q
		local won = q >= 0.75
		factor = if won then 1 else 0
		result = if won then "win" elseif q >= 0.5 then "podium" else "finish"
	elseif activityId == "descent" then
		factor = if rnd() < 0.15 then 1 else 0
	elseif activityId == "exploration" then
		base_d = rnd()
	end
	return Rewards.payout(activityId, base_d, factor), result, act
end

local function ladder(): { { tier: string, slot: string, price: number } }
	local list = {}
	for _, tier in Prices.TierOrder do
		if tier ~= "starter" then
			for _, slot in Prices.SlotOrder do
				table.insert(list, { tier = tier, slot = slot, price = Prices.priceOf(tier, slot) })
			end
		end
	end
	return list
end

function Sim.simulate(profile: Profile, opts: { days: number, hoursPerDay: number, seed: number, missions: boolean? }): Result
	local rnd = newRng(opts.seed)
	local missionsOn = opts.missions ~= false
	local minutesPerDay = opts.hoursPerDay * 60
	local steps = ladder()
	local nextStep = 1
	local seasonCosmetics, seasonStartDay = 0, 0

	local res: Result = {
		profile = profile.name,
		days = opts.days,
		hoursPerDay = opts.hoursPerDay,
		playHours = 0,
		coinsEarned = 0,
		coinsFromActivities = 0,
		coinsFromMissions = 0,
		coinsFromFirstTimes = 0,
		coinsSpent = 0,
		coinsFromFees = 0,
		balance = 0,
		tokens = 0,
		reputation = 0,
		level = 1,
		xp = 0,
		perActivity = {},
		levelHour = { [1] = 0 },
		purchases = {},
		capHitDays = 0,
		dayCoins = {},
		hourlyRate = 0,
	}
	local seenActivity: { [string]: boolean } = {}
	local seenContent: { [string]: boolean } = {}
	local history: { [string]: { number } } = {} -- contenu -> instants (minutes) des participations
	local poiDone = 0
	local totalXp = 0
	res.balance = Economy.Onboarding.tutorialCoins
	res.coinsEarned = Economy.Onboarding.tutorialCoins
	res.coinsFromFirstTimes = Economy.Onboarding.tutorialCoins

	local function gainXp(amount: number, hour: number)
		totalXp += amount
		local level = Progression.levelFromXp(totalXp)
		while res.level < level do
			res.level += 1
			res.levelHour[res.level] = hour
		end
	end

	gainXp(Economy.Onboarding.tutorialXp, 0)

	local function tryBuy(hour: number)
		while nextStep <= #steps and res.balance >= steps[nextStep].price do
			local s = steps[nextStep]
			res.balance -= s.price
			res.coinsSpent += s.price
			table.insert(res.purchases, { label = s.tier .. "." .. s.slot, price = s.price, hour = hour })
			nextStep += 1
		end
		if nextStep > #steps then
			-- Plus d'équipement à acheter : puits cosmétique saisonnier.
			local cos = Prices.Cosmetics
			local day = math.floor(hour / opts.hoursPerDay)
			if day - seasonStartDay >= cos.seasonDays then
				seasonStartDay, seasonCosmetics = day, 0
			end
			while seasonCosmetics < cos.itemsPerSeason do
				local price = math.floor(cos.min + (cos.max - cos.min) * rnd())
				if res.balance < price then
					break
				end
				res.balance -= price
				res.coinsSpent += price
				seasonCosmetics += 1
			end
		end
	end

	local mixTotal = 0
	for _, w in profile.mix do
		mixTotal += w
	end

	for day = 0, opts.days - 1 do
		local clock = day * 1440
		local played = 0
		local coinsToday, tokensToday, repToday = 0, 0, 0
		local hitCap = false

		while played < minutesPerDay do
			-- choix de l'activité (exploration épuisée : remplacée par une course)
			local pick, acc, roll = "race", 0, rnd() * mixTotal
			for id, w in profile.mix do
				acc += w
				if roll <= acc then
					pick = id
					break
				end
			end
			if pick == "exploration" and poiDone >= POI_COUNT then
				pick = "race"
			end
			local act = Rewards.Activities[pick]
			local tierCap = highestTier(res.level)
			local d = clamp01(math.min(profile.prefDifficulty, TIER_MAX_DIFFICULTY[tierCap]) + (rnd() - 0.5) * 0.15)
			local tier = tierForDifficulty(d)
			tier = math.min(tier, tierCap)
			local trackIndex = 1 + math.floor(rnd() * TRACKS_PER_TIER[tier])
			local content = if pick == "exploration" then "poi" .. (poiDone + 1) else pick .. ":" .. tier .. ":" .. trackIndex

			local nowMin = clock + played
			local payout, result = runOutcome(pick, d, profile.skill, rnd)
			-- anti-farm : répétition sur le même contenu dans la fenêtre
			local list = history[content] or {}
			history[content] = list
			local windowMin = Economy.AntiFarm.windowSeconds / 60
			local recent = 0
			for _, t in list do
				if nowMin - t < windowMin then
					recent += 1
				end
			end
			table.insert(list, nowMin)
			local mults = Economy.AntiFarm.repeatMultiplier
			local mult = mults[math.min(recent + 1, #mults)]
			local coins = payout * mult
			-- plafonds quotidiens
			if coinsToday >= Economy.AntiFarm.dailyCoinHardCap then
				coins = 0
				hitCap = true
			elseif coinsToday >= Economy.AntiFarm.dailyCoinSoftCap then
				coins *= Economy.AntiFarm.softCapMultiplier
				hitCap = true
			end
			coins = math.floor(coins + 0.5)
			coinsToday += coins

			-- premières fois (hors plafonds)
			local bonus = 0
			if not seenActivity[pick] then
				seenActivity[pick] = true
				bonus += act.firstTime
			end
			if not seenContent[content] then
				seenContent[content] = true
				bonus += math.floor(act.min * act.firstOnContent)
			end

			local tokens = 0
			if act.tokens and act.tokens[result] then
				tokens = math.min(act.tokens[result], Economy.AntiFarm.dailyTokenCap - tokensToday)
				tokensToday += tokens
			end
			local rep = 0
			if act.reputation[result] then
				rep = math.min(act.reputation[result], Economy.AntiFarm.dailyReputationCap - repToday)
				repToday += rep
			end
			if pick == "exploration" then
				poiDone += 1
			end

			local fee = 0
			if Progression.licenseUnlocked(Economy.ProEntry.license, res.level) and table.find(Economy.ProEntry.activities, pick) then
				fee = Rewards.entryFee(pick, Economy.ProEntry.feeRate)
				if res.balance < fee then
					fee = 0
				end
			end
			res.balance -= fee
			res.coinsSpent += fee
			res.coinsFromFees += fee
			local cycle = act.cycleMinutes / profile.idle
			played += cycle
			local hour = (day * opts.hoursPerDay) + played / 60
			res.balance += coins + bonus
			res.coinsEarned += coins + bonus
			res.coinsFromActivities += coins
			res.coinsFromFirstTimes += bonus
			res.tokens += tokens
			res.reputation += rep
			gainXp(math.floor(coins * Economy.XPRatio + 0.5), hour)
			local pa = res.perActivity[pick] or { coins = 0, minutes = 0, runs = 0 }
			res.perActivity[pick] = pa
			pa.coins += coins
			pa.minutes += cycle
			pa.runs += 1
			tryBuy(hour)
		end
		-- Missions du jour, créditées en fin de session (récompenses hors plafonds ; temps déjà compté dans les activités).
		if missionsOn then
			local list = Missions.pickDaily(day)
			if day % 7 == 0 then
				for _, m in Missions.pickWeekly(math.floor(day / 7), Economy.WeeklyMissionCount) do
					table.insert(list, m)
				end
			end
			local hourNow = (day + 1) * opts.hoursPerDay
			for _, m in list do
				if rnd() < profile.missionRate then
					local c = m.reward.coins or 0
					res.balance += c
					res.coinsEarned += c
					res.coinsFromMissions += c
					res.tokens += m.reward.tokens or 0
					gainXp(m.reward.xp or 0, hourNow)
				end
			end
		end
		tryBuy((day + 1) * opts.hoursPerDay)
		res.playHours += played / 60
		table.insert(res.dayCoins, coinsToday)
		if hitCap then
			res.capHitDays += 1
		end
	end
	res.xp = totalXp
	res.hourlyRate = res.coinsFromActivities / math.max(res.playHours, 1e-9)
	return res
end

-- Pièces/minute moyenne et maximale d'une activité (référence théorique, sans anti-farm).
function Sim.perMinute(activityId: string): (number, number)
	local a = Rewards.Activities[activityId]
	return Rewards.average(activityId) / a.cycleMinutes, Rewards.maxPayout(activityId) / a.cycleMinutes
end

return Sim
