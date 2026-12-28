-- Adapter : transforme un plan de récompense des Compétitions (RaceRewards.plan, BattleRewards.plan) en requête
-- Progression.reportActivity. Logique pure. Aucune valeur du client : place, qualité, durée et piste viennent du serveur.
--
-- plan = { rewardKey, quality?, rank?, result?, win?, txId? }   (sortie de RaceRewards/BattleRewards)
-- ctx  = { content, durationSec, difficultyColor?, discipline? }  (content = "<pisteId>:<mode>" ou id de match)

local Adapter = {}

-- Clés historiques de récompense (race_podium, freestyle_combo, battle_win) : même activité, le résultat passe à part.
local ALIASES = {
	race_podium = "race",
	freestyle_combo = "freestyle",
	battle_win = "battle",
	descent_small = "descent",
}

-- cfg = { Rewards, Progression }. Retour : requête, ou nil et raison.
function Adapter.toRequest(cfg, plan, ctx)
	if type(plan) ~= "table" or type(ctx) ~= "table" then
		return nil, "invalid_plan"
	end
	local activity = ALIASES[plan.rewardKey] or plan.rewardKey
	if type(activity) ~= "string" or not cfg.Rewards.Activities[activity] then
		return nil, "unknown_activity"
	end
	local result = plan.result
	if result == nil then
		result = if plan.win then "win" elseif plan.podium then "podium" else "finish"
	end
	local quality = if type(plan.quality) == "number" and plan.quality == plan.quality then math.clamp(plan.quality, 0, 1) else 0
	-- place connue : bonus de place du CDC (70/50/30/15) ; sinon qualité normalisée
	local factor = quality
	if (activity == "race" or activity == "slalom") and type(plan.rank) == "number" then
		-- bonus de place plein seulement sur un vrai podium ; sinon plafonné par la qualité du plan
		-- (course solo : SoloQualityCap de Config/Competitions)
		factor = cfg.Rewards.placeFactor(plan.rank)
		if not plan.podium then
			factor = math.min(factor, quality)
		end
	end
	local difficulty = cfg.Progression.TrackDifficulty[ctx.difficultyColor or ""] or 0
	return {
		activity = activity,
		difficulty = difficulty,
		factor = factor,
		result = result,
		content = ctx.content,
		durationSec = ctx.durationSec,
		goldSeconds = ctx.goldSeconds, -- temps d'or de la piste (serveur) : seuil de durée minimale par piste
		discipline = ctx.discipline,
		txId = plan.txId,
	}
end

-- Événement de mission correspondant à une activité terminée (nom de Config.Missions.Events) et charge utile.
local EVENTS = {
	race = "race_finished",
	slalom = "slalom_finished",
	freestyle = "freestyle_scored",
	battle = "battle_finished",
	descent = "descent_finished",
	exploration = "poi_discovered",
}

function Adapter.missionEvent(req, plan, ctx)
	local event = EVENTS[req.activity]
	if not event then
		return nil
	end
	return event,
		{
			place = plan.rank,
			win = req.result == "win",
			difficulty = ctx.difficultyColor,
			discipline = ctx.discipline,
			trackId = ctx.trackId,
			score = ctx.score,
			night = ctx.night,
			solo = plan.solo == true, -- course solo : aucune place transmise (conditions « ... ou médaille »)
			medal = ctx.medal, -- médaille du temps officiel, calculée par le serveur (RewardBridge)
			distance = ctx.distance,
			durationSec = ctx.durationSec, -- temps validé par le serveur (course communautaire hebdomadaire)
		}
end

return Adapter
