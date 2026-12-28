--!strict
-- Config/Achievements : 20 succès (trophées) à récompense COSMÉTIQUE uniquement (objets Items de source "reward"), jamais de pièces ni d'avantage.
-- Progression décidée par le serveur à partir des mêmes événements que les missions (Config/Missions.Events) ; le client ne fait que lire.
-- Succès = {
--   id        : identifiant unique (minuscules, chiffres, _), aussi la clé `reward` de l'objet cosmétique
--   event     : événement serveur (Missions.Events)
--   target    : nombre à atteindre ; mode "count" (défaut), "sum" (somme du champ du payload) ou "distinct" (valeurs distinctes de `distinct`)
--   tracksOf? : difficulté (green, blue...) dont le nombre de pistes publiques fixe `target` (mode "distinct" sur trackId)
--   conditions? : mêmes conditions que les missions (difficulty, win, winOrMedal, podiumOrMedal, minScore, minLevel, night, discipline...)
--   distinct? : champ du payload dont on compte les valeurs distinctes (mode "distinct")
--   item?     : objet Items existant remis en récompense ; sinon le badge "badge_ach_<id>" (déclaré dans Config/Items, source "reward" ; tests/achievements.luau vérifie la correspondance)
--   titleKey / descKey : clés LocaleUI (6 langues)
-- }
-- Les cibles « toutes les pistes d'une couleur » (`tracksOf = "<difficulty>"`) sont DÉRIVÉES de Config/Tracks par le service
-- (AchievementsCore.new reçoit les comptes) : aucune valeur dupliquée ici.

local Achievements = {}

local function a(id: string, event: string, target: number, extra: { [string]: any }?): { [string]: any }
	local def: { [string]: any } = {
		id = id,
		event = event,
		target = target,
		titleKey = "ach." .. id .. ".title",
		descKey = "ach." .. id .. ".desc",
	}
	for k, v in extra or {} do
		def[k] = v
	end
	return def
end

Achievements.List = {
	a("first_descent", "descent_finished", 1, { badge = "First Descent", rarity = "common" }),
	a("descents_50", "descent_finished", 50, { badge = "Regular", rarity = "uncommon" }),
	a("descents_250", "descent_finished", 250, { badge = "Local Legend", rarity = "rare" }),
	a("first_race_win", "race_finished", 1, { conditions = { winOrMedal = "gold" }, item = "title_racer" }),
	a("podium_10", "race_finished", 10, { conditions = { podiumOrMedal = "silver" } }),
	a("first_freestyle_combo", "freestyle_scored", 1, { conditions = { minScore = 1500 }, item = "title_freestyler" }),
	a("tricks_10", "trick_landed", 10, { badge = "Trickster", rarity = "common" }),
	a("tricks_100", "trick_landed", 100, { badge = "Park Master", rarity = "rare" }),
	a("all_greens", "descent_finished", 0, { tracksOf = "green", conditions = { difficulty = "green" }, mode = "distinct", distinct = "trackId" }),
	a("all_blues", "descent_finished", 0, { tracksOf = "blue", conditions = { difficulty = "blue" }, mode = "distinct", distinct = "trackId" }),
	a("night_run", "descent_finished", 1, { conditions = { night = true } }),
	a("freeride_run", "descent_finished", 1, { conditions = { difficulty = "freeride" } }),
	a("lifts_100", "lift_ridden", 100, { badge = "Lift Addict", rarity = "uncommon" }),
	a("explore_all_zones", "poi_discovered", 9, { mode = "distinct", distinct = "poiId", item = "title_explorer" }),
	a("career_level_10", "level_reached", 1, { conditions = { minLevel = 10 }, item = "badge_chamois" }),
	a("career_level_30", "level_reached", 1, { conditions = { minLevel = 30 }, item = "badge_summitter" }),
	a("battle_win_5", "battle_finished", 5, { conditions = { win = true } }),
	a("slalom_20", "slalom_finished", 20, { badge = "Gate Keeper", rarity = "uncommon" }),
	a("both_disciplines", "descent_finished", 2, { mode = "distinct", distinct = "discipline" }),
	a("reputation_1000", "reputation_gained", 1000, { mode = "sum", sumField = "amount" }),
}

-- Identifiant de l'objet cosmétique remis pour un succès.
function Achievements.itemId(def: { [string]: any }): string
	return def.item or ("badge_ach_" .. def.id)
end

return Achievements
