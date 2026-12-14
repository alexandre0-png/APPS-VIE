-- Progression (service serveur) : récompenses d'activité (anti-répétition), niveaux, rangs, licences, maîtrise.
-- Logique dans Payout et ProgressionCore (pures, testées sous Lune). Total d'XP et réputation = wallet (Economy) ;
-- maîtrise, historique anti-répétition, déblocages et missions vivent dans PlayerData.progression.
-- Appelants : services serveur de compétition (course, slalom, bataille, freestyle, exploration). Jamais un remote client.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Config
local Names = require(ReplicatedStorage.Remotes.Definitions).Names
local ProgressionConfig = require(Config.Progression)
local Rewards = require(Config.Rewards)
local EconomyConfig = require(Config.Economy)

local Adapter = require(script.Adapter)
local Payout = require(script.Payout)
local ProgressionCore = require(script.ProgressionCore)

local Progression = {}

local core = ProgressionCore.new({ Progression = ProgressionConfig, Rewards = Rewards })
local deps: any = {}
local payoutCfg = { Rewards = Rewards, Economy = EconomyConfig }

local function walletOf(player: Player)
	return deps.economy.getBalance(player) or { xp = 0, reputation = 0 }
end

-- Annonce niveaux, rangs et paliers de réputation ; verse les jalons de maîtrise ; alimente les missions de carrière.
-- before = wallet avant le versement. discipline/xpGain servent à la maîtrise.
local function finish(player: Player, discipline: string?, before, xpGain: number)
	local after = walletOf(player)
	local events = core:levelEvents(before.xp or 0, after.xp or 0)
	local repGain = math.max(0, (after.reputation or 0) - (before.reputation or 0))
	if repGain > 0 then
		local tierBefore = ProgressionConfig.reputationTier(before.reputation or 0)
		local tierAfter = ProgressionConfig.reputationTier(after.reputation or 0)
		events.tierReached = if tierBefore ~= tierAfter then tierAfter else nil
	end
	if discipline and xpGain > 0 then
		local milestones = {}
		deps.playerData.update(player, "progression", function(section)
			section.mastery = section.mastery or core:newRecord().mastery
			section.rewardedMilestones = section.rewardedMilestones or {}
			local rec = {
				xp = 0,
				level = 1,
				reputation = 0,
				mastery = section.mastery,
				rewardedMilestones = section.rewardedMilestones,
			}
			milestones = core:addMasteryXp(rec, discipline, xpGain).masteryMilestones
		end)
		-- Jalons : pièces via la raison "mission:" (exemptée des plafonds, idempotente par jalon) + déblocage cosmétique.
		for _, m in milestones do
			local txId = string.format("mastery:%s:%d:%d", m.discipline, m.level, player.UserId)
			deps.economy.grant(player, string.format("mission:mastery.%s.%d", m.discipline, m.level), { coins = m.coins }, { txId = string.sub(txId, 1, 64) })
			deps.playerData.update(player, "progression", function(section)
				section.unlocks = section.unlocks or {}
				section.unlocks[m.unlock] = true
			end)
		end
	end
	local level = ProgressionConfig.levelFromXp(after.xp or 0)
	if deps.router and player.Parent and (#events.levelsGained > 0 or repGain > 0) then
		deps.router.fire(Names.ProgressionChanged, player, {
			level = level,
			rank = ProgressionConfig.rankForLevel(level),
			reputation = after.reputation or 0,
			levelsGained = events.levelsGained,
			ranksReached = events.ranksReached,
		})
	end
	if deps.missions then
		for _, l in events.levelsGained do
			deps.missions.report(player, "level_reached", { level = l })
		end
		for _, rank in events.ranksReached do
			deps.missions.report(player, "rank_reached", { rank = rank })
		end
		if repGain > 0 then
			deps.missions.report(player, "reputation_gained", { amount = repGain })
		end
	end
	return events
end

-- Récompense d'une participation mesurée côté serveur.
-- req = { activity, difficulty, factor, result, content, durationSec, discipline?, txId? }. Retour : { ok, granted?, err? }
function Progression.reportActivity(player: Player, req)
	if not deps.playerData.isLoaded(player) then
		return { ok = false, err = "not_loaded" }
	end
	local paid, why
	local ok = deps.playerData.update(player, "progression", function(section)
		section.af = Payout.normalize(section.af or Payout.newState())
		paid, why = Payout.compute(payoutCfg, section.af, req, os.time())
	end)
	if not ok or not paid then
		return { ok = false, err = why or "write_failed" }
	end
	local before = walletOf(player)
	local opts = if type(req.txId) == "string" then { txId = string.sub(req.txId, 1, 64) } else nil
	local amounts = paid.amounts
	if deps.multiplier then
		-- Boutique : multiplicateurs de passes par monnaie ET par activité (Double progression : descente/exploration seulement)
		amounts = Payout.applyMultipliers(amounts, function(currency)
			return deps.multiplier(player, currency, req.activity)
		end, EconomyConfig.MaxMultiplier)
	end
	local granted = deps.economy.grant(player, req.activity, amounts, opts)
	if not granted.ok then
		return { ok = false, err = granted.err }
	end
	if granted.duplicate then
		return { ok = true, granted = granted.granted, duplicate = true }
	end
	finish(player, req.discipline, before, granted.granted.xp or 0)
	return { ok = true, granted = granted.granted, detail = paid }
end

-- Point d'entrée des Compétitions : plan (RaceRewards/BattleRewards) + contexte serveur -> récompense + événement de mission.
-- ctx = { content, durationSec, difficultyColor?, discipline?, trackId?, score?, night?, distance? }
function Progression.reportPlan(player: Player, plan, ctx)
	local req, why = Adapter.toRequest({ Rewards = Rewards, Progression = ProgressionConfig }, plan, ctx)
	if not req then
		return { ok = false, err = why }
	end
	local result = Progression.reportActivity(player, req)
	if result.ok and not result.duplicate and deps.missions then
		local event, payload = Adapter.missionEvent(req, plan, ctx)
		if event then
			deps.missions.report(player, event, payload)
		end
	end
	return result
end

-- À appeler après un versement hors activité (mission) ; before = wallet avant le versement.
function Progression.afterExternalGrant(player: Player, before)
	finish(player, nil, before, 0)
end

function Progression.summary(player: Player)
	local wallet = walletOf(player)
	local level = ProgressionConfig.levelFromXp(wallet.xp or 0)
	return {
		level = level,
		rank = ProgressionConfig.rankForLevel(level),
		reputation = wallet.reputation or 0,
		reputationTier = ProgressionConfig.reputationTier(wallet.reputation or 0),
		licenses = core:licenses({ level = level }),
	}
end

function Progression.hasLicense(player: Player, licenseId: string): boolean
	return ProgressionConfig.licenseUnlocked(licenseId, ProgressionConfig.levelFromXp(walletOf(player).xp or 0))
end

-- Droit d'inscription pro : Economy.spend(competition_entry). Retour : ok, erreur.
function Progression.payProEntry(player: Player, activity: string)
	if not Progression.hasLicense(player, EconomyConfig.ProEntry.license) then
		return false, "no_license"
	end
	local fee = Rewards.entryFee(activity, EconomyConfig.ProEntry.feeRate)
	return deps.economy.spend(player, "competition_entry", { coins = fee })
end

-- Tutoriel : récompense unique, idempotente (txId par joueur).
function Progression.completeTutorial(player: Player)
	return deps.economy.grant(player, "onboarding", {
		coins = EconomyConfig.Onboarding.tutorialCoins,
		xp = EconomyConfig.Onboarding.tutorialXp,
	}, { txId = "onboarding:" .. player.UserId })
end

function Progression.init(init)
	deps = init
	assert(deps.playerData and deps.economy, "Progression : playerData et economy requis")
end

return Progression
