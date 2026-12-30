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
local UIConfig = require(Config.UI)

local Access = require(script.Access)
local Adapter = require(script.Adapter)
local Hints = require(script.Hints)
local Payout = require(script.Payout)
local Multipliers = require(script.Multipliers)
local ProgressionCore = require(script.ProgressionCore)

local Progression = {}

local core = ProgressionCore.new({ Progression = ProgressionConfig, Rewards = Rewards })
local deps: any = {}
local markObserved: (Player) -> () -- définis avec la prime de tutoriel (plus bas)
local tryTutorialReward: (Player) -> ()
local payoutCfg = { Rewards = Rewards, Economy = EconomyConfig }

local function walletOf(player: Player)
	return deps.economy.getBalance(player) or { xp = 0, reputation = 0 }
end

-- Verse les montants en attente : jalons de maîtrise (raison "mission:", exemptée des plafonds) et primes de première
-- fois dont le versement avait échoué (raison "first_time"). Idempotents (txId) ; une entrée n'est retirée qu'après
-- un versement réussi, un échec est retenté au prochain appel et au chargement du profil.
function Progression.payPendingMilestones(player: Player)
	if not deps.playerData.isLoaded(player) then
		return
	end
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
			if deps.missions and deps.missions.deliverUnlocks then
				deps.missions.deliverUnlocks(player)
			end
		end
	end
	-- Profil déjà « done » (état enregistré par PlayerSettings avant la mise en place de la prime, ou « done » perdu) :
	-- la condition « tutoriel terminé » se déduit de l'état persistant.
	if not section.tutorialDone and section.tutorial and section.tutorial.status == "done" then
		deps.playerData.update(player, "progression", function(sec)
			sec.tutorialDone = true
		end)
		tryTutorialReward(player)
		section = deps.playerData.get(player, "progression") or {}
	end
	if section.tutorialPending and not section.tutorialRewarded then
		Progression.finishTutorial(player)
	end
	for key, p in section.pendingFirst or {} do
		local r = deps.economy.grant(player, "first_time", { coins = p.coins }, { txId = p.txId })
		if r.ok then
			deps.playerData.update(player, "progression", function(sec)
				sec.pendingFirst[key] = nil
			end)
		end
	end
end

-- Verrou par joueur : deux rapports d'activité du même joueur ne se chevauchent jamais (les appels Boutique et
-- Economy peuvent suspendre l'exécution). Les appels suivants attendent leur tour.
local locks: { [Player]: boolean } = {}
local function withLock(player: Player, fn)
	while locks[player] and player.Parent do
		task.wait()
	end
	locks[player] = true
	local packed = table.pack(pcall(fn))
	locks[player] = nil
	if not packed[1] then
		error(packed[2], 0)
	end
	return table.unpack(packed, 2, packed.n)
end

-- Licences ouvertes entre deux totaux d'XP, de la plus basse à la plus haute.
local function licensesOpened(xpBefore: number, xpAfter: number): { string }
	local from, to = ProgressionConfig.levelFromXp(xpBefore), ProgressionConfig.levelFromXp(xpAfter)
	local out = {}
	for id, lic in ProgressionConfig.Licenses do
		if lic.minLevel > from and lic.minLevel <= to then
			table.insert(out, id)
		end
	end
	table.sort(out, function(a, b)
		return ProgressionConfig.Licenses[a].minLevel < ProgressionConfig.Licenses[b].minLevel
	end)
	return out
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
			newLicenses = licensesOpened(before.xp or 0, after.xp or 0), -- pistes et snowpark qui viennent de s'ouvrir (annonce)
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

-- Points de saison (Boutique) : décidés par le serveur selon l'activité, jamais multipliés par un passe.

local function seasonPoints(player: Player, activityKey: string)
	if deps.season and deps.season.onActivity then
		local ok, err = pcall(deps.season.onActivity, player, activityKey)
		if not ok then
			warn("[Progression] points de saison : " .. tostring(err))
		end
	end
end
Progression.seasonPoints = seasonPoints

-- Récompense d'une participation mesurée côté serveur.
-- req = { activity, difficulty, factor, result, content, durationSec, discipline?, txId? }. Retour : { ok, granted?, err? }
-- Sous verrou par joueur. Multiplicateurs de passes résolus AVANT la lecture de l'état anti-farm ; l'état est calculé
-- sur une copie puis enregistré seulement si le versement principal réussit. Premières fois : versement séparé
-- « first_time », mis en attente s'il échoue.
function Progression.reportActivity(player: Player, req)
	if not deps.playerData.isLoaded(player) then
		return { ok = false, err = "not_loaded" }
	end
	return withLock(player, function()
		if not deps.playerData.isLoaded(player) then
			return { ok = false, err = "not_loaded" }
		end
		-- Passes (Boutique) : résolus d'abord (appel pouvant suspendre), jamais par défaut ; fonction pure ensuite.
		local resolved: { [string]: number } = {}
		if deps.multiplier and type(req) == "table" and type(req.activity) == "string" then
			for _, currency in Multipliers.Currencies do
				resolved[currency] = deps.multiplier(player, currency, req.activity)
			end
		end
		local section = deps.playerData.get(player, "progression") or {}
		local state = Payout.normalize(section.af or Payout.newState()) -- copie : PlayerData.get renvoie une copie
		local paid, why = Payout.compute(payoutCfg, state, req, os.time())
		if not paid then
			return { ok = false, err = why }
		end
		local before = walletOf(player)
		local amounts = Multipliers.apply(paid.amounts, req.activity, deps.multiplier and function(currency)
			return resolved[currency]
		end)
		local txId = if type(req.txId) == "string" then string.sub(req.txId, 1, 64) else nil
		local grants = Payout.splitGrants(paid, amounts, req.activity, txId)
		for _, g in grants do
			if g.reason == "first_time" and not g.txId then
				-- Sans txId d'appelant : identifiant déterministe (une prime par activité/contenu/joueur), donc idempotent.
				g.txId = string.sub(string.format("ft:%s:%s:%d", req.activity, req.content, player.UserId), 1, 64)
			end
		end
		if #grants == 0 then
			return { ok = true, granted = {}, skipped = "nothing_to_grant" } -- ex. point d'exploration déjà visité
		end
		-- Le versement principal d'abord : s'il échoue ou s'il est déjà versé (txId rejoué), rien d'autre n'est tenté
		-- et rien n'est enregistré. La prime de première fois n'est versée qu'après un principal réussi.
		local granted = { coins = 0, tokens = 0, xp = 0, reputation = 0 }
		local firstFailed = nil
		for _, g in grants do
			local r = deps.economy.grant(player, g.reason, g.amounts, if g.txId then { txId = g.txId } else nil)
			if g.reason == "first_time" then
				if not r.ok then
					firstFailed = g
				elseif not r.duplicate then
					granted.coins += r.granted.coins or 0
				end
			elseif not r.ok then
				return { ok = false, err = r.err }
			elseif r.duplicate then
				return { ok = true, granted = {}, duplicate = true }
			else
				for currency, n in r.granted do
					granted[currency] = (granted[currency] or 0) + n
				end
			end
		end
		deps.playerData.update(player, "progression", function(sec)
			sec.af = state
			if firstFailed then
				sec.pendingFirst = sec.pendingFirst or {}
				sec.pendingFirst[firstFailed.txId] = { coins = firstFailed.amounts.coins, txId = firstFailed.txId }
			end
		end)
		-- La maîtrise reçoit l'XP de base : jamais l'XP déjà multipliée par un passe.
		local events = finish(player, req.discipline, before, paid.amounts.xp)
		seasonPoints(player, req.activity)
		markObserved(player)
		return { ok = true, granted = granted, detail = paid, progress = Progression.progressView(player, before, events) }
	end)
end

-- Record personnel d'une descente (secondes). `isRecord` lit sans écrire : vrai si un record précédent existe et que
-- `seconds` le bat d'au moins minImprovement (le 1er passage sert de référence, pas de record).
-- `recordBest` enregistre (appelé APRÈS un versement réussi) ; la référence d'un premier passage est plafonnée par `cap`
-- (temps de référence lent de la piste) pour qu'une première descente volontairement lente ne fabrique pas de records.
function Progression.isRecord(player: Player, key: string, seconds: number, minImprovement: number?): boolean
	if type(seconds) ~= "number" or seconds ~= seconds or seconds <= 0 then
		return false
	end
	local sec = deps.playerData.get(player, "progression") or {}
	local old = sec.bests and sec.bests[key]
	return old ~= nil and seconds < old - (minImprovement or 0)
end

function Progression.recordBest(player: Player, key: string, seconds: number, cap: number?, minImprovement: number?): boolean
	if type(seconds) ~= "number" or seconds ~= seconds or seconds <= 0 then
		return false
	end
	local improved = false
	deps.playerData.update(player, "progression", function(sec)
		sec.bests = sec.bests or {}
		local old = sec.bests[key]
		if old == nil then
			sec.bests[key] = if cap and cap > 0 then math.min(seconds, cap) else seconds
		elseif seconds < old - (minImprovement or 0) then
			sec.bests[key] = seconds
			improved = true
		end
	end)
	return improved
end

-- Premières descentes récompensables d'un compte : sans délai entre elles (Economy.AntiFarm.firstDescentsNoDelay). Compteur
-- persistant `progression.firstDescents`, borné ; une valeur sauvegardée invalide vaut « épuisé ». Consomme une descente et
-- renvoie vrai si elle fait partie des premières. Appelé par la mesure serveur (DescentService) uniquement.
function Progression.useFirstDescent(player: Player): boolean
	if not deps.playerData.isLoaded(player) then
		return false
	end
	local max = EconomyConfig.AntiFarm.firstDescentsNoDelay
	local used = (deps.playerData.get(player, "progression") or {}).firstDescents
	if used == nil then
		used = 0
	end
	if type(used) ~= "number" or used ~= used or used < 0 or used ~= math.floor(used) or used >= max then
		return false
	end
	local ok = deps.playerData.update(player, "progression", function(sec)
		sec.firstDescents = used + 1
	end)
	return ok == true
end

-- Points d'intérêt déjà découverts (copie) et marquage persistant.
function Progression.visitedSet(player: Player): { [string]: boolean }
	local sec = deps.playerData.get(player, "progression") or {}
	return sec.pois or {}
end

function Progression.markVisited(player: Player, poiId: string)
	deps.playerData.update(player, "progression", function(sec)
		sec.pois = sec.pois or {}
		sec.pois[poiId] = true
	end)
end

function Progression.finishTutorial(player: Player)
	local before = walletOf(player)
	local r = Progression.completeTutorial(player)
	if r.ok then
		deps.playerData.update(player, "progression", function(s)
			s.tutorialRewarded = true
			s.tutorialPending = nil
		end)
		if not r.duplicate then
			finish(player, nil, before, 0) -- la prime contient de l'XP : niveau, rang et licence gagnés sont annoncés comme les autres
		end
	end
end

-- Prime de tutoriel : versée une seule fois (txId), quand DEUX conditions sont réunies : le tutoriel est déclaré
-- terminé (« done », SetTutorialState) ET le serveur a observé une action réelle du joueur (première récompense
-- d'activité versée : course, descente validée par la Glisse, point d'intérêt découvert...). Un client qui envoie
-- « active » puis « done » sans jouer ne touche rien. « skipped » ne verse rien.
tryTutorialReward = function(player: Player)
	local sec = deps.playerData.get(player, "progression") or {}
	if sec.tutorialRewarded or not sec.tutorialDone or not sec.observedAction then
		return
	end
	-- « en cours » posé AVANT le versement : un plantage entre le versement et la marque « versé » est repris au
	-- chargement (le txId rend la reprise idempotente).
	deps.playerData.update(player, "progression", function(s)
		s.tutorialPending = true
	end)
	Progression.finishTutorial(player)
end

function Progression.onTutorialState(player: Player, status: string)
	if not deps.playerData.isLoaded(player) then
		return
	end
	if status == "done" then
		deps.playerData.update(player, "progression", function(sec)
			sec.tutorialDone = true
		end)
		tryTutorialReward(player)
	end
end

-- Appelé après toute récompense d'activité réellement versée : action observée côté serveur.
markObserved = function(player: Player)
	local sec = deps.playerData.get(player, "progression") or {}
	if not sec.observedAction then
		deps.playerData.update(player, "progression", function(s)
			s.observedAction = true
		end)
	end
	tryTutorialReward(player)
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

-- Vue de progression pour l'interface (récapitulatif de fin de descente, barre d'XP) : niveau, XP dans le niveau,
-- XP restante, rang, et, si `before` (wallet avant le versement) est fourni, ce qui vient de changer :
-- niveaux gagnés, rangs atteints, licences débloquées (donc pistes qui s'ouvrent). Valeurs serveur uniquement.
function Progression.progressView(player: Player, before, events)
	local wallet = walletOf(player)
	local xp = wallet.xp or 0
	local level, into = ProgressionConfig.levelFromXp(xp)
	local need = ProgressionConfig.xpToNext(level)
	local view = {
		level = level,
		rank = ProgressionConfig.rankForLevel(level),
		xp = xp,
		xpIntoLevel = into,
		xpToNext = if need == math.huge then 0 else need,
		maxLevel = level >= ProgressionConfig.Levels.max,
		levelsGained = {},
		ranksReached = {},
		newLicenses = {},
	}
	if before then
		local levelBefore, intoBefore = ProgressionConfig.levelFromXp(before.xp or 0)
		view.levelBefore = levelBefore
		view.xpIntoLevelBefore = intoBefore
		view.newLicenses = licensesOpened(before.xp or 0, xp)
		table.sort(view.newLicenses)
	end
	if events then
		view.levelsGained = events.levelsGained or {}
		view.ranksReached = events.ranksReached or {}
	end
	return view
end

-- Série de connexion (voir Config/Progression.Streak). Vue : { count, claimedToday, day, nextReward, rewards, position }.
local function dayNow(): number
	return math.floor(os.time() / 86400)
end

function Progression.streakView(player: Player)
	local rewards = ProgressionConfig.Streak.rewards
	local sec = deps.playerData.get(player, "progression") or {}
	local st = sec.streak or { count = 0, lastDay = 0 }
	local today = dayNow()
	local claimedToday = st.lastDay == today
	local count = st.count or 0
	-- série active si réclamée hier ou aujourd'hui ; sinon elle repartira de 1
	local alive = claimedToday or st.lastDay == today - 1
	local nextCount = if claimedToday then count elseif alive then count + 1 else 1
	local position = (nextCount - 1) % #rewards + 1
	return {
		count = if alive then count else 0,
		claimedToday = claimedToday,
		day = today,
		nextCount = nextCount,
		position = position,
		nextReward = rewards[position],
		rewards = table.clone(rewards),
		resetAt = (today + 1) * 86400,
	}
end

-- Réclamation (seul point d'entrée client : aucun montant fourni). Retour : ok, raison?, versé?
function Progression.claimStreak(player: Player): (boolean, string?, { [string]: number }?)
	if not deps.playerData.isLoaded(player) then
		return false, "not_loaded"
	end
	return withLock(player, function()
		local view = Progression.streakView(player)
		if view.claimedToday then
			return false, "already_claimed"
		end
		local amount = view.nextReward
		local before = walletOf(player)
		local txId = string.sub(string.format("streak:%d:%d", player.UserId, view.day), 1, 64)
		local r = deps.economy.grant(player, "mission:streak." .. view.nextCount, { coins = amount }, { txId = txId })
		if not r.ok then
			return false, "grant_failed"
		end
		deps.playerData.update(player, "progression", function(sec)
			sec.streak = { count = view.nextCount, lastDay = view.day }
		end)
		Progression.afterExternalGrant(player, before)
		return true, nil, { coins = r.granted and r.granted.coins or amount }
	end)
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

-- Accès à une piste (Config/Tracks) : { ok, reason?, minLevel? }. À appeler côté serveur avant un départ de course,
-- une téléportation de remontée ou l'ouverture d'un secteur ; jamais un résultat fourni par le client.
function Progression.canEnterTrack(player: Player, trackId: string)
	local track = require(Config.Tracks).get(trackId)
	local level = ProgressionConfig.levelFromXp(walletOf(player).xp or 0)
	local ok, reason, minLevel = Access.check({ Progression = ProgressionConfig }, level, track)
	return { ok = ok, reason = reason, minLevel = minLevel }
end

-- Niveau minimal pour embarquer sur une remontée (Config/Lifts) : publié au joueur refusé (attribut LiftDeniedMinLevel).
function Progression.liftMinLevel(lift): number?
	local track = lift.gateTrack and require(Config.Tracks).get(lift.gateTrack) or nil
	return Access.liftMinLevel({ Progression = ProgressionConfig }, lift, track)
end

function Progression.hasLicense(player: Player, licenseId: string): boolean
	return ProgressionConfig.licenseUnlocked(licenseId, ProgressionConfig.levelFromXp(walletOf(player).xp or 0))
end

-- Tutoriel : récompense unique, idempotente (txId par joueur).
function Progression.completeTutorial(player: Player)
	return deps.economy.grant(player, "onboarding", {
		coins = EconomyConfig.Onboarding.tutorialCoins,
		xp = EconomyConfig.Onboarding.tutorialXp,
	}, { txId = "onboarding:" .. player.UserId })
end

-- Indices contextuels vus (persistés) : lecture nettoyée et enregistrement validé contre UI.Hints.Defs.
function Progression.hints(player: Player): { [string]: boolean }
	local sec = deps.playerData.get(player, "progression") or {}
	return Hints.normalize(sec.hints, UIConfig.Hints.Defs)
end

function Progression.markHint(player: Player, id: any): boolean
	if not Hints.mark({}, id, UIConfig.Hints.Defs) then
		return false
	end
	deps.playerData.update(player, "progression", function(sec)
		Hints.mark(sec, id, UIConfig.Hints.Defs)
	end)
	return true
end

function Progression.init(init)
	deps = init
	assert(deps.playerData and deps.economy, "Progression : playerData et economy requis")
	if deps.router then
		deps.router.onInvoke(Names.RequestStreak, function(player)
			return Progression.streakView(player)
		end)
		deps.router.onInvoke(Names.RequestHints, function(player)
			return Progression.hints(player)
		end)
		deps.router.on(Names.MarkHint, function(player, id)
			Progression.markHint(player, id)
		end)
		deps.router.onInvoke(Names.ClaimStreak, function(player)
			-- Réponse unique sous forme de table (une RemoteFunction ne renvoie que la 1re valeur du handler).
			local ok, why, got = Progression.claimStreak(player)
			return { ok = ok, reason = why, granted = got }
		end)
	end
	-- Reprise des versements restés en attente (jalons, premières fois) dès que le profil est chargé.
	if deps.playerData.Loaded then
		deps.playerData.Loaded:connect(function(player)
			Progression.payPendingMilestones(player)
		end)
	end
end

return Progression
