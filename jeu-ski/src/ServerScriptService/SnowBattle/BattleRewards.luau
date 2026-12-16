-- BattleRewards : plan de récompenses d'un match de bataille (logique pure). Aucun montant ici : le service transmet
-- chaque plan à Progression.reportPlan(player, plan, ctx) (ctx : RewardBridge), jamais d'Economy.grant direct.
-- Conditions anti-AFK / anti-farm : durée de match, joueurs minimum, présence active et tirs minimum.
local BattleRewards = {}

function BattleRewards.txId(matchId: string, key: string): string
	local id = "battle:" .. matchId .. ":" .. key
	if #id > 64 then
		id = string.sub(id, 1, 64)
	end
	return id
end

-- results : BattleCore:results(). opts = { cfg = Competitions.Battle, matchSeconds }.
-- Retour : plans = { { key, rewardKey, quality, txId, win } }, skipped = { { key, reason } }.
function BattleRewards.plan(results, opts)
	local rc = opts.cfg.Reward
	local plans, skipped = {}, {}
	if not results or results.aborted then
		return plans, { { key = "*", reason = "aborted" } }
	end
	if opts.matchSeconds < rc.MinMatchSeconds then
		return plans, { { key = "*", reason = "too_short" } }
	end
	if #results.players < rc.MinPlayersForReward then
		return plans, { { key = "*", reason = "too_few_players" } }
	end
	local bestElims = 0
	for _, e in results.players do
		bestElims = math.max(bestElims, e.eliminations)
	end
	for _, e in results.players do
		if not e.connected then
			table.insert(skipped, { key = e.key, reason = "left" })
		elseif e.activeSeconds < rc.MinActiveSeconds then
			table.insert(skipped, { key = e.key, reason = "inactive" })
		elseif e.throws < rc.MinThrows then
			table.insert(skipped, { key = e.key, reason = "no_throws" })
		else
			local share = if bestElims > 0 then e.eliminations / bestElims else 0
			table.insert(plans, {
				key = e.key,
				rewardKey = if e.win then rc.WinRewardKey else rc.RewardKey,
				quality = math.clamp(math.max(rc.MinQuality, share), 0, 1),
				txId = BattleRewards.txId(results.matchId, e.key),
				win = e.win == true,
				result = if e.win then "win" else "finish",
			})
		end
	end
	return plans, skipped
end

return BattleRewards
