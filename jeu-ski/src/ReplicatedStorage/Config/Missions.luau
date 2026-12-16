--!strict
-- Missions pilotées par configuration : quotidiennes, hebdomadaires, carrière, sponsors.
-- Le client n'envoie JAMAIS de progression ni de récompense : le serveur incrémente les étapes à partir
-- d'événements serveur (Events), puis verse reward via Economy.grant(player, "mission:<id>", reward).
-- Schéma complet et règles de validation : docs/ECONOMIE.md §5, vérifiées par tools/lib/validate_missions.luau.
--
-- Mission = {
--   id          : identifiant unique "<kind>.<nom>" (minuscules, chiffres, _ et .), jamais réutilisé
--   kind        : "daily" | "weekly" | "career" | "sponsor"
--   slot        : "easy" | "medium" | "hard" (daily uniquement)
--   sponsor     : identifiant du sponsor (sponsor uniquement)
--   requires    : { level?, license?, reputationTier?, missionDone? } conditions d'accès
--   steps       : liste ordonnée { id, event, target, conditions?, mode? } ; mode "count" (défaut) ou "sum"
--   reward      : { coins?, tokens?, xp?, reputation?, unlock? } versé une fois, côté serveur
--   estimatedMinutes : temps de jeu supplémentaire honnête, sert au contrôle de rentabilité
-- }

local Missions = {}

-- Événements serveur autorisés comme sources de progression. payload fourni par le serveur uniquement.
Missions.Events = {
	descent_finished = { sumField = "distance" },
	race_finished = { sumField = nil },
	slalom_finished = { sumField = nil },
	freestyle_scored = { sumField = "score" },
	battle_finished = { sumField = nil },
	poi_discovered = { sumField = nil },
	lift_ridden = { sumField = nil },
	trick_landed = { sumField = nil },
	level_reached = { sumField = nil },
	rank_reached = { sumField = nil },
	reputation_gained = { sumField = "amount" },
}

-- Conditions autorisées (liste blanche) et type attendu.
Missions.ConditionKeys = {
	placeMax = "number", -- place <= valeur
	win = "boolean",
	difficulty = "string", -- "green" | "blue" | "red" | "black" | "freeride"
	discipline = "string", -- "ski" | "snowboard"
	trackId = "string",
	minScore = "number",
	night = "boolean",
	minLevel = "number",
	rank = "string",
}

Missions.Daily = {
	{
		id = "daily.descents_3",
		kind = "daily",
		slot = "easy",
		titleKey = "mission.daily.descents_3.title",
		steps = { { id = "s1", event = "descent_finished", target = 3 } },
		reward = { coins = 200, xp = 120 },
		estimatedMinutes = 10,
	},
	{
		id = "daily.lifts_5",
		kind = "daily",
		slot = "easy",
		titleKey = "mission.daily.lifts_5.title",
		steps = { { id = "s1", event = "lift_ridden", target = 5 } },
		reward = { coins = 220, xp = 120 },
		estimatedMinutes = 10,
	},
	{
		id = "daily.tricks_10",
		kind = "daily",
		slot = "easy",
		titleKey = "mission.daily.tricks_10.title",
		steps = { { id = "s1", event = "trick_landed", target = 10 } },
		reward = { coins = 230, xp = 130 },
		estimatedMinutes = 10,
	},
	{
		id = "daily.race_2",
		kind = "daily",
		slot = "medium",
		titleKey = "mission.daily.race_2.title",
		steps = { { id = "s1", event = "race_finished", target = 2 } },
		reward = { coins = 300, xp = 170, tokens = 1 },
		estimatedMinutes = 12,
	},
	{
		id = "daily.slalom_clean",
		kind = "daily",
		slot = "medium",
		titleKey = "mission.daily.slalom_clean.title",
		steps = { { id = "s1", event = "slalom_finished", target = 2, conditions = { placeMax = 4 } } },
		reward = { coins = 300, xp = 170, tokens = 1 },
		estimatedMinutes = 12,
	},
	{
		id = "daily.freestyle_score",
		kind = "daily",
		slot = "medium",
		titleKey = "mission.daily.freestyle_score.title",
		steps = { { id = "s1", event = "freestyle_scored", target = 1, conditions = { minScore = 1500 } } },
		reward = { coins = 320, xp = 180 },
		estimatedMinutes = 12,
	},
	{
		id = "daily.race_podium",
		kind = "daily",
		slot = "hard",
		titleKey = "mission.daily.race_podium.title",
		steps = { { id = "s1", event = "race_finished", target = 1, conditions = { placeMax = 3 } } },
		reward = { coins = 400, xp = 240, tokens = 2 },
		estimatedMinutes = 16,
	},
	{
		id = "daily.battle_win",
		kind = "daily",
		slot = "hard",
		titleKey = "mission.daily.battle_win.title",
		steps = { { id = "s1", event = "battle_finished", target = 1, conditions = { win = true } } },
		reward = { coins = 380, xp = 220, tokens = 2 },
		estimatedMinutes = 16,
	},
}

Missions.Weekly = {
	{
		id = "weekly.races_15",
		kind = "weekly",
		titleKey = "mission.weekly.races_15.title",
		steps = { { id = "s1", event = "race_finished", target = 15 } },
		reward = { coins = 1000, xp = 700, tokens = 6 },
		estimatedMinutes = 55,
	},
	{
		id = "weekly.explore_5",
		kind = "weekly",
		titleKey = "mission.weekly.explore_5.title",
		steps = { { id = "s1", event = "poi_discovered", target = 5 } },
		reward = { coins = 900, xp = 600 },
		estimatedMinutes = 40,
	},
	{
		id = "weekly.distance_20km",
		kind = "weekly",
		titleKey = "mission.weekly.distance_20km.title",
		steps = { { id = "s1", event = "descent_finished", target = 20000, mode = "sum" } },
		reward = { coins = 1100, xp = 800 },
		estimatedMinutes = 50,
	},
	{
		id = "weekly.freestyle_5",
		kind = "weekly",
		titleKey = "mission.weekly.freestyle_5.title",
		steps = { { id = "s1", event = "freestyle_scored", target = 5, conditions = { minScore = 2500 } } },
		reward = { coins = 1200, xp = 900, tokens = 4 },
		estimatedMinutes = 50,
	},
	{
		id = "weekly.battles_5",
		kind = "weekly",
		titleKey = "mission.weekly.battles_5.title",
		steps = { { id = "s1", event = "battle_finished", target = 5 } },
		reward = { coins = 1000, xp = 700, tokens = 5 },
		estimatedMinutes = 45,
	},
	{
		id = "weekly.podiums_5",
		kind = "weekly",
		titleKey = "mission.weekly.podiums_5.title",
		requires = { level = 10 },
		steps = { { id = "s1", event = "race_finished", target = 5, conditions = { placeMax = 3 } } },
		reward = { coins = 1500, xp = 1100, tokens = 10 },
		estimatedMinutes = 70,
	},
}

-- Carrière : montée de rang (une fois) et accomplissements. Récompenses uniques, hors budget quotidien.
Missions.Career = {
	{
		id = "career.rank_amateur",
		kind = "career",
		titleKey = "mission.career.rank_amateur.title",
		steps = { { id = "s1", event = "rank_reached", target = 1, conditions = { rank = "amateur" } } },
		reward = { coins = 500, xp = 200, reputation = 20 },
		estimatedMinutes = 1,
	},
	{
		id = "career.rank_confirmed",
		kind = "career",
		titleKey = "mission.career.rank_confirmed.title",
		steps = { { id = "s1", event = "rank_reached", target = 1, conditions = { rank = "confirmed" } } },
		reward = { coins = 1200, xp = 500, reputation = 50 },
		estimatedMinutes = 1,
	},
	{
		id = "career.rank_expert",
		kind = "career",
		titleKey = "mission.career.rank_expert.title",
		steps = { { id = "s1", event = "rank_reached", target = 1, conditions = { rank = "expert" } } },
		reward = { coins = 2500, xp = 1200, reputation = 100 },
		estimatedMinutes = 1,
	},
	{
		id = "career.rank_champion",
		kind = "career",
		titleKey = "mission.career.rank_champion.title",
		steps = { { id = "s1", event = "rank_reached", target = 1, conditions = { rank = "champion" } } },
		reward = { coins = 5000, xp = 2500, reputation = 200 },
		estimatedMinutes = 1,
	},
	{
		id = "career.rank_elite",
		kind = "career",
		titleKey = "mission.career.rank_elite.title",
		steps = { { id = "s1", event = "rank_reached", target = 1, conditions = { rank = "elite" } } },
		reward = { coins = 9000, xp = 5000, reputation = 400, unlock = "title.elite" },
		estimatedMinutes = 1,
	},
	{
		id = "career.first_win",
		kind = "career",
		titleKey = "mission.career.first_win.title",
		steps = { { id = "s1", event = "race_finished", target = 1, conditions = { win = true } } },
		reward = { coins = 300, xp = 150, tokens = 2, reputation = 15 },
		estimatedMinutes = 30,
	},
	{
		id = "career.explorer_20",
		kind = "career",
		titleKey = "mission.career.explorer_20.title",
		steps = { { id = "s1", event = "poi_discovered", target = 20 } },
		reward = { coins = 2000, xp = 1200, reputation = 60, unlock = "title.explorer" },
		estimatedMinutes = 160,
	},
	{
		id = "career.tricks_500",
		kind = "career",
		titleKey = "mission.career.tricks_500.title",
		steps = { { id = "s1", event = "trick_landed", target = 500 } },
		reward = { coins = 3000, xp = 2000, reputation = 60, unlock = "title.trickster" },
		estimatedMinutes = 300,
	},
	{
		id = "career.black_clear",
		kind = "career",
		titleKey = "mission.career.black_clear.title",
		requires = { license = "black" },
		steps = {
			{ id = "s1", event = "descent_finished", target = 1, conditions = { difficulty = "black" } },
			{ id = "s2", event = "race_finished", target = 1, conditions = { difficulty = "black", placeMax = 3 } },
		},
		reward = { coins = 2500, xp = 1500, tokens = 5, reputation = 80 },
		estimatedMinutes = 90,
	},
}

-- Sponsors : chaînes d'étapes liées à un palier de réputation. Sponsors fictifs (aucune marque réelle).
Missions.Sponsors = {
	cime = { nameKey = "sponsor.cime", minReputationTier = "local" },
	glacier = { nameKey = "sponsor.glacier", minReputationTier = "recognized" },
	aurore = { nameKey = "sponsor.aurore", minReputationTier = "famous" },
}

Missions.Sponsor = {
	{
		id = "sponsor.cime.intro",
		kind = "sponsor",
		sponsor = "cime",
		titleKey = "mission.sponsor.cime.intro.title",
		requires = { reputationTier = "local" },
		steps = {
			{ id = "s1", event = "descent_finished", target = 5 },
			{ id = "s2", event = "race_finished", target = 3 },
		},
		reward = { coins = 600, xp = 400, reputation = 30 },
		estimatedMinutes = 40,
	},
	{
		id = "sponsor.cime.pro",
		kind = "sponsor",
		sponsor = "cime",
		titleKey = "mission.sponsor.cime.pro.title",
		requires = { reputationTier = "recognized", missionDone = "sponsor.cime.intro" },
		steps = { { id = "s1", event = "race_finished", target = 5, conditions = { placeMax = 3 } } },
		reward = { coins = 1500, xp = 900, tokens = 5, reputation = 60, unlock = "cosmetic.sponsor.cime.jacket" },
		estimatedMinutes = 90,
	},
	{
		id = "sponsor.glacier.intro",
		kind = "sponsor",
		sponsor = "glacier",
		titleKey = "mission.sponsor.glacier.intro.title",
		requires = { reputationTier = "recognized" },
		steps = {
			{ id = "s1", event = "freestyle_scored", target = 3, conditions = { minScore = 2000 } },
			{ id = "s2", event = "trick_landed", target = 50 },
		},
		reward = { coins = 1200, xp = 800, tokens = 3, reputation = 50 },
		estimatedMinutes = 70,
	},
	{
		id = "sponsor.glacier.pro",
		kind = "sponsor",
		sponsor = "glacier",
		titleKey = "mission.sponsor.glacier.pro.title",
		requires = { reputationTier = "famous", missionDone = "sponsor.glacier.intro" },
		steps = { { id = "s1", event = "freestyle_scored", target = 5, conditions = { minScore = 3000 } } },
		reward = { coins = 2000, xp = 1500, tokens = 5, reputation = 90, unlock = "cosmetic.sponsor.glacier.gloves" },
		estimatedMinutes = 90,
	},
	{
		id = "sponsor.aurore.intro",
		kind = "sponsor",
		sponsor = "aurore",
		titleKey = "mission.sponsor.aurore.intro.title",
		requires = { reputationTier = "famous" },
		steps = {
			{ id = "s1", event = "descent_finished", target = 3, conditions = { night = true } },
			{ id = "s2", event = "battle_finished", target = 3, conditions = { win = true } },
		},
		reward = { coins = 2800, xp = 2000, tokens = 8, reputation = 120, unlock = "cosmetic.sponsor.aurore.goggles" },
		estimatedMinutes = 120,
	},
	{
		id = "sponsor.aurore.pro",
		kind = "sponsor",
		sponsor = "aurore",
		titleKey = "mission.sponsor.aurore.pro.title",
		requires = { reputationTier = "legend", missionDone = "sponsor.aurore.intro" },
		steps = {
			{ id = "s1", event = "race_finished", target = 3, conditions = { placeMax = 3, night = true } },
			{ id = "s2", event = "battle_finished", target = 5, conditions = { win = true } },
		},
		reward = { coins = 3000, xp = 2500, tokens = 10, reputation = 150, unlock = "title.aurore_ambassador" },
		estimatedMinutes = 150,
	},
}

-- Sélection quotidienne : un créneau par entrée de Economy.DailyMissionSlots. Déterministe par jour UTC
-- (dayIndex = floor(os.time() / 86400)) : tout le monde voit les mêmes missions, sans état serveur.
function Missions.pickDaily(dayIndex: number): { any }
	local picked = {}
	for slotIndex, slot in { "easy", "medium", "hard" } do
		local pool = {}
		for _, m in Missions.Daily do
			if m.slot == slot then
				table.insert(pool, m)
			end
		end
		local n = #pool
		table.insert(picked, pool[(dayIndex * 7 + slotIndex * 3) % n + 1])
	end
	return picked
end

-- Hebdomadaire : Economy.WeeklyMissionCount missions distinctes par semaine (weekIndex = floor(day / 7)).
function Missions.pickWeekly(weekIndex: number, count: number): { any }
	local picked = {}
	local n = #Missions.Weekly
	for i = 0, count - 1 do
		table.insert(picked, Missions.Weekly[(weekIndex * 2 + i) % n + 1])
	end
	return picked
end

return Missions
