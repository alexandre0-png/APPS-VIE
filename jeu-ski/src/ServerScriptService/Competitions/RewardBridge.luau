-- RewardBridge : traduit un plan de récompense (RaceRewards / BattleRewards) en requête Progression.reportActivity et en
-- événement Missions.report. Logique pure ; AUCUNE valeur de client, AUCUN montant : seulement des mesures serveur.
-- Contrat Progression (docs/INTERFACES.md, session Économie) :
--   req = { activity, difficulty 0..1, factor 0..1, result "finish"|"podium"|"win", content (≤ 64), durationSec, discipline?, txId? }
-- minRunSeconds (Config/Economy.AntiFarm) : une participation plus courte ne rapporte rien. L'anti-répétition
-- (repeatMultiplier) et le plafond souple sont appliqués par Progression elle-même ; ils ne sont PAS redoublés ici.

local Bridge = {}

local function clip(s: string, n: number): string
	if #s > n then
		return string.sub(s, 1, n)
	end
	return s
end

-- Course : plan = élément de RaceRewards.plan, entry = résultat de RaceCore, ctx = { track, mode, discipline?, minRunSeconds, bridge }.
-- Retour : requête ou nil, raison.
function Bridge.raceRequest(plan, entry, ctx)
	if entry.status ~= "finished" or not entry.rawTime then
		return nil, "not_finished"
	end
	if entry.rawTime < ctx.minRunSeconds then
		return nil, "too_short"
	end
	local b = ctx.bridge
	return {
		activity = plan.rewardKey,
		difficulty = b.DifficultyValue[ctx.track.difficulty] or b.DefaultDifficulty,
		factor = math.clamp(plan.quality, 0, 1),
		result = plan.result,
		content = clip(ctx.track.id .. ":" .. ctx.mode, b.MaxContentLength),
		durationSec = entry.rawTime,
		discipline = ctx.discipline or b.DefaultDiscipline,
		txId = plan.txId,
	}
end

function Bridge.raceMission(entry, ctx)
	local b = ctx.bridge
	return b.RaceMissionEvent[ctx.mode],
		{
			place = entry.rank,
			difficulty = b.DifficultyValue[ctx.track.difficulty] or b.DefaultDifficulty,
			discipline = ctx.discipline or b.DefaultDiscipline,
			trackId = ctx.track.id,
			win = entry.rank == 1,
		}
end

-- Bataille : plan = BattleRewards.plan, entry = joueur de BattleCore:results(), ctx = { mode, minRunSeconds, bridge, discipline? }.
function Bridge.battleRequest(plan, entry, ctx)
	if entry.activeSeconds < ctx.minRunSeconds then
		return nil, "too_short"
	end
	local b = ctx.bridge
	return {
		activity = plan.rewardKey,
		difficulty = b.BattleDifficulty,
		factor = math.clamp(plan.quality, 0, 1),
		result = plan.result,
		content = clip("battle:" .. ctx.mode, b.MaxContentLength),
		durationSec = entry.activeSeconds,
		discipline = ctx.discipline or b.DefaultDiscipline,
		txId = plan.txId,
	}
end

function Bridge.battleMission(entry, ctx)
	return ctx.bridge.BattleMissionEvent, { place = entry.rank, win = entry.win == true, discipline = ctx.discipline or ctx.bridge.DefaultDiscipline }
end

return Bridge
