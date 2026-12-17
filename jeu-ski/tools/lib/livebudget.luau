--!strict
-- Budget des sources de pièces HORS activité principale (missions, série de connexion, événements en direct, saison gratuite,
-- récompense de rang). Pur : lit Config/Economy, Config/Season, Config/LiveEvents et un résultat de Sim.simulate.
-- Règle de conception : cette part reste sous Budget.Limit (40 %) du revenu total, au pire cas d'assiduité.
-- Hypothèses de modèle (pas de configuration du jeu) : le joueur réclame TOUT (défi quotidien chaque jour, course chaque semaine,
-- piste gratuite de saison) ; la saison dure SEASON_DAYS jours (docs/SIMULATION-SAISON.txt : « conçue pour ~8 semaines »).
local Budget = {}

Budget.Limit = 0.40
local SEASON_DAYS = 56

export type Scenario = { name: string, rankCoinsPerWeek: number }

-- Pièces des événements en direct sur `days` jours, selon le palier de rang obtenu chaque semaine.
function Budget.liveCoins(economy: any, season: any, days: number, rankCoinsPerWeek: number)
	local weeks = math.floor(days / 7)
	local seasonCoins = 0
	for _, r in season.Free do
		seasonCoins += r.coins or 0
	end
	local daily = days * economy.LiveRewards.dailyChallenge.coins
	local weekly = weeks * economy.LiveRewards.weeklyRace.coins
	local rank = weeks * rankCoinsPerWeek
	local seasonShare = math.floor(seasonCoins * days / SEASON_DAYS)
	return { daily = daily, weekly = weekly, rank = rank, season = seasonShare, total = daily + weekly + rank + seasonShare }
end

-- Scénarios de rang : participation chaque semaine (cas courant) et premier chaque semaine (pire cas, irréaliste pour un débutant).
function Budget.scenarios(economy: any): { Scenario }
	local rw = economy.LiveRewards.weeklyRank
	return {
		{ name = "participation chaque semaine", rankCoinsPerWeek = rw.participation.coins },
		{ name = "top 1 chaque semaine (pire cas)", rankCoinsPerWeek = rw.top1.coins },
	}
end

-- r : résultat de Sim.simulate. Retour : part hors activité principale (série, missions, direct, saison, rang) du revenu total.
function Budget.share(r: any, economy: any, season: any, days: number, rankCoinsPerWeek: number)
	local live = Budget.liveCoins(economy, season, days, rankCoinsPerWeek)
	local offMain = r.coinsFromMissions + r.coinsFromStreak + live.total
	local total = r.coinsEarned + live.total
	return { share = offMain / total, offMain = offMain, total = total, live = live }
end

return Budget
