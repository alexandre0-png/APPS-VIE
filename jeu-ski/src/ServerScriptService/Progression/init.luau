-- Progression (service serveur) : récompenses d'activité (anti-farm), niveaux, rangs, licences, maîtrise, réputation.
-- Logique dans Payout et ProgressionCore (pures, testées sous Lune). Total d'XP = wallet.xp (Economy) ; réputation,
-- maîtrise, historique anti-farm et déblocages vivent dans PlayerData.progression.
-- Appelants : services serveur de compétition (course, slalom, bataille, freestyle, exploration). Jamais un remote client.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Config
local Names = require(ReplicatedStorage.Remotes.Definitions).Names
local ProgressionConfig = require(Config.Progression)
local Rewards = require(Config.Rewards)
local EconomyConfig = require(Config.Economy)

local Payout = require(script.Payout)
local ProgressionCore = require(script.ProgressionCore)

local Progression = {}

local core = ProgressionCore.new({ Progression = ProgressionConfig, Rewards = Rewards })
local deps: any = {}
local payoutCfg = { Rewards = Rewards, Economy = EconomyConfig }

local function dayIndex(): number
	return math.floor(os.time() / 86400)
end

local function xpOf(player: Player): number
	local wallet = deps.economy.getBalance(player)
	return wallet and wallet.xp or 0
end

-- Applique réputation et maîtrise, annonce niveaux et rangs, alimente les missions de carrière.
local function finish(player: Player, discipline: string?, oldXp: number, reputationGain: number, xpGain: number)
	local levelEvents = core:levelEvents(oldXp, xpOf(player))
	local masteryEvents
	deps.playerData.update(player, "progression", function(section)
		section.mastery = section.mastery or core:newRecord().mastery
		section.rewardedMilestones = section.rewardedMilestones or {}
		local rec = {
			xp = 0,
			level = 1,
			reputation = section.reputation or 0,
			mastery = section.mastery,
			rewardedMilestones = section.rewardedMilestones,
		}
		local ev = core:addReputation(rec, reputationGain)
		if discipline then
			masteryEvents = core:addMasteryXp(rec, discipline, xpGain, ev)
		end
		section.reputation = rec.reputation
		levelEvents.tierReached = ev.tierReached
		if masteryEvents then
			levelEvents.masteryMilestones = masteryEvents.masteryMilestones
		end
	end)
	-- jalons de maîtrise : versement exempté des plafonds, idempotent (un jalon = une transaction)
	for _, m in levelEvents.masteryMilestones do
		deps.economy.grant(
			player,
			"mastery",
			{ coins = m.coins },
			{ txId = string.format("mastery:%s:%d:%d", m.discipline, m.level, player.UserId) }
		)
		deps.playerData.update(player, "progression", function(section)
			section.unlocks = section.unlocks or {}
			section.unlocks[m.unlock] = true
		end)
	end
	local level = ProgressionConfig.levelFromXp(xpOf(player))
	local section = deps.playerData.get(player, "progression") or {}
	if deps.router and player.Parent and (#levelEvents.levelsGained > 0 or reputationGain > 0) then
		deps.router.fire(Names.ProgressionChanged, player, {
			level = level,
			rank = ProgressionConfig.rankForLevel(level),
			reputation = section.reputation or 0,
			levelsGained = levelEvents.levelsGained,
			ranksReached = levelEvents.ranksReached,
		})
	end
	if deps.missions then
		for _, l in levelEvents.levelsGained do
			deps.missions.report(player, "level_reached", { level = l })
		end
		for _, rank in levelEvents.ranksReached do
			deps.missions.report(player, "rank_reached", { rank = rank })
		end
		if reputationGain > 0 then
			deps.missions.report(player, "reputation_gained", { amount = reputationGain })
		end
	end
	return levelEvents
end

-- Récompense d'une participation mesurée côté serveur.
-- req = { activity, difficulty, factor, result, content, durationSec, discipline?, txId? }. Retour : { ok, granted?, err? }
function Progression.reportActivity(player: Player, req)
	if not deps.playerData.isLoaded(player) then
		return { ok = false, err = "not_loaded" }
	end
	local econ = deps.playerData.get(player, "economy")
	local daily = econ and econ.daily
	local today = { coins = 0, tokens = 0 }
	if daily and daily.day == dayIndex() then
		today = { coins = daily.coins or 0, tokens = daily.tokens or 0 }
	end
	local paid, why
	local ok = deps.playerData.update(player, "progression", function(section)
		section.af = Payout.normalize(section.af or Payout.newState())
		paid, why = Payout.compute(payoutCfg, section.af, req, os.time(), today)
	end)
	if not ok or not paid then
		return { ok = false, err = why or "write_failed" }
	end
	local oldXp = xpOf(player)
	local opts = if type(req.txId) == "string" then { txId = string.sub(req.txId, 1, 64) } else nil
	local granted = deps.economy.grant(player, req.activity, paid.amounts, opts)
	if not granted.ok then
		return { ok = false, err = granted.err }
	end
	if granted.duplicate then
		return { ok = true, granted = granted.granted, duplicate = true }
	end
	finish(player, req.discipline, oldXp, paid.reputation, granted.granted.xp or 0)
	return { ok = true, granted = granted.granted, detail = paid }
end

-- À appeler après un versement hors activité (mission) : oldXp = XP avant le versement, reputationGain = points à ajouter.
function Progression.afterExternalGrant(player: Player, oldXp: number, reputationGain: number)
	finish(player, nil, oldXp, reputationGain, 0)
end

function Progression.summary(player: Player)
	local section = deps.playerData.get(player, "progression") or {}
	local level = ProgressionConfig.levelFromXp(xpOf(player))
	return {
		level = level,
		rank = ProgressionConfig.rankForLevel(level),
		reputation = section.reputation or 0,
		reputationTier = ProgressionConfig.reputationTier(section.reputation or 0),
		licenses = core:licenses({ level = level }),
	}
end

function Progression.hasLicense(player: Player, licenseId: string): boolean
	return ProgressionConfig.licenseUnlocked(licenseId, ProgressionConfig.levelFromXp(xpOf(player)))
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
		coins = Rewards.Onboarding.tutorialCoins,
		xp = Rewards.Onboarding.tutorialXp,
	}, { txId = "onboarding:" .. player.UserId })
end

function Progression.init(init)
	deps = init
	assert(deps.playerData and deps.economy, "Progression : playerData et economy requis")
end

return Progression
