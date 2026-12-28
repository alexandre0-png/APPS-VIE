-- RewardBridge : construit le contexte serveur de `Progression.reportPlan(player, plan, ctx)` pour une course ou une bataille.
-- Logique pure. AUCUN montant, AUCUNE valeur de client : place, durée, piste viennent du serveur.
-- Contrat (docs/INTERFACES.md, Économie) : plan = entrée de RaceRewards.plan / BattleRewards.plan ;
--   ctx = { content, durationSec, difficultyColor?, discipline?, trackId?, score?, night?, distance? }.
-- Progression applique anti-répétition, premières fois, durée minimale, jetons/réputation, multiplicateurs de passes
-- PAR TYPE d'activité, puis Economy.grant avec plan.txId, et émet l'événement de mission. Les Compétitions ne versent jamais directement.
-- minRunSeconds est aussi vérifié ici (défense en profondeur : aucun appel pour une participation trop courte).

local Bridge = {}

local function clip(s: string, n: number): string
	if #s > n then
		return string.sub(s, 1, n)
	end
	return s
end

-- Médaille d'un temps officiel (pénalités comprises) selon track.medals = { gold, silver, bronze }, ou nil.
function Bridge.medal(time: any, medals: any): string?
	if type(time) ~= "number" or time ~= time or time <= 0 or type(medals) ~= "table" then
		return nil
	end
	for _, name in { "gold", "silver", "bronze" } do
		if type(medals[name]) == "number" and time <= medals[name] then
			return name
		end
	end
	return nil
end

-- Course : entry = résultat RaceCore, ctx = { track, mode, discipline?, minRunSeconds, bridge }. Retour : ctx de reportPlan ou nil, raison.
function Bridge.raceContext(entry, ctx)
	if entry.status ~= "finished" or not entry.rawTime then
		return nil, "not_finished"
	end
	-- Durée minimale PAR PISTE (arbitrage Économie) : Economy.minRunSecondsFor(temps d'or) quand elle est fournie (ctx.minRunFor),
	-- sinon seuil de piste explicite, sinon seuil global. Les pistes courtes (temps d'or ≤ 20 s) paient ainsi leurs vainqueurs.
	local gold = ctx.track.race and ctx.track.race.parTime and ctx.track.race.parTime.fast
	local minRun = ctx.minRunSeconds
	if ctx.minRunFor and type(gold) == "number" then
		local ok, v = pcall(ctx.minRunFor, gold)
		if ok and type(v) == "number" then
			minRun = v
		end
	end
	if ctx.track.minRunSeconds then
		minRun = ctx.track.minRunSeconds -- surcharge explicite de la piste (prioritaire sur la règle)
	end
	if entry.rawTime < minRun then
		return nil, "too_short"
	end
	return {
		content = clip(ctx.track.id .. ":" .. ctx.mode, ctx.bridge.MaxContentLength),
		durationSec = entry.rawTime,
		difficultyColor = ctx.track.difficulty,
		discipline = ctx.discipline or ctx.bridge.DefaultDiscipline,
		trackId = ctx.track.id,
		goldSeconds = gold, -- temps d'or : Payout revalide la durée minimale avec ce même seuil
		night = ctx.track.night == true, -- missions « course de nuit »
		medal = Bridge.medal(entry.time or entry.rawTime, ctx.track.medals),
	}
end

-- Bataille : entry = joueur de BattleCore:results(), ctx = { mode, matchId, minRunSeconds, bridge, discipline? }.
function Bridge.battleContext(entry, ctx)
	if entry.activeSeconds < ctx.minRunSeconds then
		return nil, "too_short"
	end
	return {
		-- contenu stable (mode + arène) : l'anti-répétition de Progression s'applique, pas de farm entre complices avec des matchs « neufs »
		content = clip("battle:" .. ctx.mode .. ":" .. tostring(ctx.arenaId or "none"), ctx.bridge.MaxContentLength),
		durationSec = entry.activeSeconds,
		discipline = ctx.discipline or ctx.bridge.DefaultDiscipline,
		score = entry.score,
	}
end

return Bridge
