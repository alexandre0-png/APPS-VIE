-- RaceRewards : plan de récompenses d'une course (logique pure). Ne verse RIEN et ne contient AUCUN montant.
-- Le service transmet chaque plan à Progression.reportPlan(player, plan, ctx) (ctx : RewardBridge) ; Progression applique
-- anti-répétition, passes par type d'activité, durée minimale, puis Economy.grant avec plan.txId.
-- Les clés viennent de Config/Competitions.Race.ModeRules, les fourchettes de Config/Rewards.
local RaceRewards = {}

local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end

-- Identifiant d'idempotence (≤ 64 caractères, contrainte d'Economy.grant).
function RaceRewards.txId(raceId: string, key: string): string
	local id = "race:" .. raceId .. ":" .. key
	if #id > 64 then
		id = string.sub(id, 1, 64)
	end
	return id
end

-- results : RaceCore:results(). opts :
--   cfg = Competitions.Race, mode, race = piste.race (parTime), raceId, now,
--   lastReward = { [key] = secondes UTC du dernier versement solo pour cette piste/mode },
--   personalBest = { [key] = true } (record personnel battu pendant cette course)
-- Retour : plans = { { key, rewardKey, quality, txId, rank, podium, result = finish|podium|win } }, skipped = { { key, reason, cooldownSec? } }
function RaceRewards.plan(results, opts)
	local cfg = opts.cfg
	local rules = cfg.ModeRules[opts.mode]
	local rc = cfg.Reward
	local plans, skipped = {}, {}
	local finishers = 0
	for _, e in results do
		if e.status == "finished" then
			finishers += 1
		end
	end
	-- Peloton trop petit (course solo, duel complice, second compte inactif) : traité comme solo : qualité plafonnée,
	-- délai entre récompenses et aucun rang transmis (pas de bonus de victoire plein).
	local solo = rules.solo == true or finishers < rc.MinFieldForPodium
	local par = opts.race and opts.race.parTime
	for _, e in results do
		if e.status ~= "finished" then
			table.insert(skipped, { key = e.key, reason = e.status })
		elseif finishers < rc.MinFinishersForRewards then
			table.insert(skipped, { key = e.key, reason = "no_finishers" })
		else
			local quality, rewardKey, podium
			if solo then
				if par and par.slow and par.fast and par.slow > par.fast then
					quality = clamp01((par.slow - e.time) / (par.slow - par.fast))
				else
					quality = 0.5
				end
				quality = math.min(quality, rc.SoloQualityCap)
				rewardKey = rules.rewardKey
			else
				quality = if finishers == 1 then 0.5 else 1 - (e.rank - 1) / (finishers - 1)
				podium = e.rank <= rc.PodiumRanks and finishers >= rc.MinFieldForPodium
				rewardKey = rules.rewardKey
			end
			local blocked = false
			if solo and opts.lastReward then
				local last = opts.lastReward[e.key]
				local bypass = rc.SoloImproveBypass and opts.personalBest and opts.personalBest[e.key]
				if last and opts.now - last < rc.SoloCooldownSeconds and not bypass then
					blocked = true
					table.insert(skipped, { key = e.key, reason = "cooldown", cooldownSec = math.ceil(rc.SoloCooldownSeconds - (opts.now - last)) })
				end
			end
			if not blocked then
				table.insert(plans, {
					key = e.key,
					rewardKey = rewardKey,
					quality = clamp01(quality),
					txId = RaceRewards.txId(opts.raceId, e.key),
					rank = if solo then nil else e.rank, -- solo : pas de rang transmis (Progression le convertirait en bonus de victoire plein)
					podium = podium == true,
					solo = solo,
					result = if solo then "finish" elseif e.rank == 1 and podium then "win" elseif podium then "podium" else "finish",
				})
			end
		end
	end
	return plans, skipped
end

return RaceRewards
