-- Simulateur déterministe de la piste de saison S1 (aucun aléa). Usage : lune run tools/simulate_season.luau
-- Sortie reproduite dans docs/SIMULATION-SAISON.txt. Les points viennent de Config/Season (aucune valeur dupliquée).
local Season = require("../src/ReplicatedStorage/Config/Season")
local Missions = require("../src/ReplicatedStorage/Config/Missions")

local P = Season.PointsByActivity
local TIERS, PER_TIER, CAP = Season.Current.tiers, Season.Current.pointsPerTier, Season.DailyPointsCap

-- jour de jeu = activités du jour ; semaine = bonus hebdomadaire (mission hebdomadaire réclamée une fois si joué >= 3 jours)
local profiles = {
	{ name = "occasionnel (2 j/sem, ~25 min)", daysPerWeek = 2, day = { descent = 6, race = 2, slalom = 0, freestyle = 0, battle = 0, daily = 2 } },
	{ name = "régulier (4 j/sem, ~45 min)", daysPerWeek = 4, day = { descent = 10, race = 4, slalom = 2, freestyle = 1, battle = 1, daily = 3 } },
	{ name = "assidu (6 j/sem, ~75 min)", daysPerWeek = 6, day = { descent = 16, race = 7, slalom = 3, freestyle = 3, battle = 3, daily = 3 } },
	{ name = "acharné (7 j/sem, plafond)", daysPerWeek = 7, day = { descent = 40, race = 20, slalom = 8, freestyle = 8, battle = 8, daily = 3 } },
}

local function dayPoints(d)
	return d.descent * P.descent + d.race * P.race + d.slalom * P.slalom + d.freestyle * P.freestyle + d.battle * P.battle + d.daily * P.mission_daily
end

local out = {}
local function line(s)
	table.insert(out, s)
	print(s)
end

line(string.format("Saison %s : %d paliers x %d points = %d ; plafond %d points/jour (>= %d jours)", Season.Current.id, TIERS, PER_TIER, TIERS * PER_TIER, CAP, math.ceil(TIERS * PER_TIER / CAP)))
local coins = 0
for _, r in Season.Free do
	coins += r.coins or 0
end
line(string.format("Piste gratuite : %d pièces au total sur la saison ; piste premium : cosmétiques seulement", coins))
line("")
line(string.format("%-34s %8s %8s %8s %8s  %s", "profil", "j28", "j56", "j84", "pts/j", "palier 50 atteint"))
local daysMissionsDaily = #Missions.Daily
for _, p in profiles do
	local points, finishedAt = 0, nil
	local at = {}
	local playedThisWeek = 0
	for day = 1, 84 do
		local weekday = (day - 1) % 7
		if weekday == 0 then
			playedThisWeek = 0
		end
		-- jours de jeu répartis au début de chaque semaine
		if weekday < p.daysPerWeek then
			local pts = math.min(dayPoints(p.day), CAP)
			points += pts
			playedThisWeek += 1
			if playedThisWeek == 3 or (p.daysPerWeek < 3 and playedThisWeek == p.daysPerWeek) then
				points += P.mission_weekly -- mission hebdomadaire réclamée (hors plafond propre : comptée via Season.onActivity, soumise au plafond)
			end
		end
		points = math.min(points, TIERS * PER_TIER)
		if not finishedAt and points >= TIERS * PER_TIER then
			finishedAt = day
		end
		if day == 28 or day == 56 or day == 84 then
			at[day] = math.min(TIERS, points // PER_TIER)
		end
	end
	line(string.format("%-34s %8d %8d %8d %8d  %s", p.name, at[28], at[56], at[84], math.min(dayPoints(p.day), CAP), finishedAt and ("jour " .. finishedAt) or "non (saison de 84 jours)"))
end
line("")
line("Lecture : saison conçue pour ~8 semaines (aucune date de fin annoncée tant que Season.Current.endsAt = 0).")
line("Le régulier termine en saison ; l'occasionnel atteint la moitié ; l'acharné est borné par le plafond journalier.")
assert(daysMissionsDaily >= 3, "au moins 3 missions quotidiennes")

local fs = require("@lune/fs")
fs.writeFile("docs/SIMULATION-SAISON.txt", table.concat(out, "\n") .. "\n")
