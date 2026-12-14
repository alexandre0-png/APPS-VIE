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
local Multipliers = require(script.Multipliers)
local ProgressionCore = require(script.ProgressionCore)

local Progression = {}

local core = ProgressionCore.new({ Progression = ProgressionConfig, Rewards = Rewards })
local deps: any = {}
local payoutCfg = { Rewards = Rewards, Economy = EconomyConfig }

local function walletOf(player: Player)
	return deps.economy.getBalance(player) or { xp = 0, reputation = 0 }
end

-- Verse les jalons de maîtrise en attente (raison "mission:", exemptée des plafonds, idempotente par jalon).
-- Un jalon n'est retiré de la liste qu'une fois le versement réussi ; un échec est retenté au prochain appel.
function Progression.payPendingMilestones(player: Player)
	local section = deps.playerData.get(player, "progression") or {}
	for key, m in section.pendingMilestones or {} do
		local txId = string.sub(string.format("mastery:%s:%d", key, player.UserId), 1, 64)
		local r = deps.economy.grant(player, "mission:mastery." .. key, { coins = m.coins }, { txId = txId })
		if r.ok then
			deps.playerData.update(player, "progression", function(sec)
				sec.pendingMilestones[key] = nil
				sec.unlocks = sec.unlocks or {}
				sec.unlocks[m.unlock] = true
			end)
		end
	end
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
		deps.playerData.update(player, "progression", function(section)
			section.mastery = section.mastery or core:newRecord().mastery
			section.rewardedMilestones = section.rewardedMilestones or {}
			section.pendingMilestones = section.pendingMilestones or {}
			local rec = {
				xp = 0,
				level = 1,
				reputation = 0,
				mastery = section.mastery,
				rewardedMilestones = section.rewardedMilestones,
			}
			for _, m in core:addMasteryXp(rec, discipline, xpGain).masteryMilestones do
				section.pendingMilestones[string.format("%s.%d", m.discipline, m.level)] = { coins = m.coins, unlock = m.unlock }
			end
		end)
	end
	Progression.payPendingMilestones(player)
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
-- L'état anti-farm est calculé sur une copie et enregistré seulement si le versement réussit (jamais de répétition
-- comptée pour une récompense non versée). Premières fois : versement séparé « first_time », hors plafonds.
function Progression.reportActivity(player: Player, req)
	if not deps.playerData.isLoaded(player) then
		return { ok = false, err = "not_loaded" }
	end
	local section = deps.playerData.get(player, "progression") or {}
	local state = Payout.normalize(section.af or Payout.newState()) -- copie : PlayerData.get renvoie une copie
	local paid, why = Payout.compute(payoutCfg, state, req, os.time())
	if not paid then
		return { ok = false, err = why }
	end
	local before = walletOf(player)
	-- Passes (Boutique) : multiplicateur selon la monnaie ET le type d'activité (appliesTo), jamais par défaut.
	local amounts = Multipliers.apply(paid.amounts, req.activity, deps.multiplier and function(currency, activity)
		return deps.multiplier(player, currency, activity)
	end)
	local txId = if type(req.txId) == "string" then string.sub(req.txId, 1, 64) else nil
	local grants = Payout.splitGrants(paid, amounts, req.activity, txId)
	if #grants == 0 then
		return { ok = true, granted = {}, skipped = "nothing_to_grant" } -- ex. point d'exploration déjà visité
	end
	local granted, duplicate, failed = { coins = 0, tokens = 0, xp = 0, reputation = 0 }, false, nil
	for _, g in grants do
		local r = deps.economy.grant(player, g.reason, g.amounts, if g.txId then { txId = g.txId } else nil)
		if not r.ok then
			failed = failed or r.err
		elseif r.duplicate then
			duplicate = true
		else
			for currency, n in r.granted do
				granted[currency] = (granted[currency] or 0) + n
			end
		end
	end
	if failed and not (granted.coins > 0 or granted.tokens > 0 or granted.xp > 0) then
		return { ok = false, err = failed }
	end
	if duplicate then
		return { ok = true, granted = granted, duplicate = true }
	end
	deps.playerData.update(player, "progression", function(sec)
		sec.af = state
	end)
	-- La maîtrise reçoit l'XP de base : jamais l'XP déjà multipliée par un passe.
	finish(player, req.discipline, before, paid.amounts.xp)
	return { ok = true, granted = granted, detail = paid }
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
