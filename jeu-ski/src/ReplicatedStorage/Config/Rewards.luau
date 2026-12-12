-- Config/Rewards : récompenses par activité (VALEURS DE TEST issues de CDC-SYNTHESE, à ajuster sur données).
-- Chaque entrée : fourchette { min, max } par monnaie. Economy refuse tout versement au-delà de max * Economy.MaxMultiplier.
-- Seule source de vérité des montants de récompense : les services lisent ces valeurs, ne les recopient pas.
-- Modifier : passer par l'agent central (session Économie propriétaire des valeurs, Technique propriétaire du format).

local Rewards = {}

Rewards.Activities = {
	descent_small = { coins = { 40, 70 }, xp = { 20, 40 } },
	race = { coins = { 100, 180 }, tokens = { 1, 3 }, xp = { 60, 100 } },
	race_podium = { coins = { 180, 250 }, tokens = { 3, 6 }, xp = { 100, 150 } },
	slalom = { coins = { 70, 130 }, tokens = { 1, 2 }, xp = { 40, 80 } },
	freestyle = { coins = { 80, 180 }, xp = { 50, 100 } },
	freestyle_combo = { coins = { 150, 250 }, xp = { 90, 150 } },
	battle = { coins = { 80, 160 }, tokens = { 1, 2 }, xp = { 50, 90 } },
	battle_win = { coins = { 180, 250 }, tokens = { 2, 4 }, xp = { 90, 140 } },
	exploration = { coins = { 100, 300 }, xp = { 50, 150 } },
	mission_daily = { coins = { 200, 400 }, xp = { 100, 200 } },
	mission_weekly = { coins = { 800, 1500 }, tokens = { 5, 10 }, xp = { 400, 800 } },
}

return Rewards
