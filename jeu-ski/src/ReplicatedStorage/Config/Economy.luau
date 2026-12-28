--!strict
-- Règles économiques centrales : monnaies, XP, anti-farm, plafonds, budgets de missions.
-- Seule monnaie : pièces (coins) et jetons de compétition (tokens). La réputation n'est pas une monnaie.
-- Economy.grant (serveur) lit ce module ; aucune valeur n'est dupliquée dans les services.

local Economy = {}

Economy.Currencies = { "coins", "tokens" }

-- XP accordée = pièces de base de l'activité * XPRatio (hors missions, qui ont une XP explicite).
Economy.XPRatio = 0.6

-- Anti-farm. Les multiplicateurs de répétition s'appliquent au même contenu (piste + mode) dans la fenêtre.
Economy.AntiFarm = {
	windowSeconds = 3600,
	repeatMultiplier = { 1.0, 0.8, 0.6, 0.4, 0.25 }, -- 1re, 2e, 3e, 4e, 5e et suivantes
	dailyCoinSoftCap = 10000, -- pièces d'activités par jour UTC avant réduction
	softCapMultiplier = 0.3, -- taux au-delà du plafond souple
	dailyCoinHardCap = 16000, -- au-delà : 0 pièce d'activité (missions et premières fois exclues)
	dailyTokenCap = 40,
	dailyReputationCap = 150,
	minRunSeconds = 20, -- une participation plus courte ne rapporte rien (validation serveur) ; plafond du seuil par piste
	firstDescentsNoDelay = 5, -- premières descentes récompensables d'un compte : aucun délai entre elles (une seule fois par compte)
	minRunFloor = 8, -- seuil par piste jamais en dessous de cette valeur (secondes)
	minRunGoldFraction = 0.6, -- seuil par piste = fraction du temps d'or, borné par [minRunFloor, minRunSeconds]
}

-- Récompense unique de fin de tutoriel (Economy.grant, raison "onboarding"). Valeur proposée à l'agent central :
-- sans elle, un débutant met ~16 min à s'acheter le 1er équipement standard (cible : <= 12 min).
Economy.Onboarding = { tutorialCoins = 150, tutorialXp = 60 } -- versée à « done » une fois qu'une action réelle a été observée côté serveur

-- Budgets de pièces par type de mission (validés par tools/lib/validate_missions.luau).
Economy.MissionBudget = {
	daily = { min = 200, max = 400, xpMax = 250, tokensMax = 3, reputationMax = 0 },
	weekly = { min = 800, max = 1500, xpMax = 1200, tokensMax = 12, reputationMax = 0 },
	career = { min = 150, max = 9000, xpMax = 5000, tokensMax = 25, reputationMax = 400 },
	sponsor = { min = 300, max = 3000, xpMax = 2500, tokensMax = 10, reputationMax = 150 },
}
-- Une mission ne doit pas rapporter plus par minute estimée que la moyenne d'une course (voir Rewards).
Economy.MissionMaxCoinsPerMinuteFactor = 1.0

-- Récompenses des activités en direct (Config/LiveEvents) : défi quotidien de piste et course communautaire hebdomadaire.
-- Une fois par jour / par semaine et par joueur (txId idempotent). Hors plafond journalier comme les missions ; budget : voir docs/ECONOMIE.md.
Economy.LiveRewards = {
	dailyChallenge = { coins = 80, xp = 80 },
	weeklyRace = { coins = 200, xp = 150 },
	-- Récompense de rang de la semaine écoulée (Config/LiveEvents.WeeklyRank) : pièces modestes, une fois par semaine et par joueur
	-- (txId « semaine-<iso>-<userId> »). Les objets cosmétiques du top 3 sont dans Config/LiveEvents ; aucun XP, aucun hasard.
	weeklyRank = {
		top1 = { coins = 150 },
		top3 = { coins = 100 },
		top10 = { coins = 60 },
		participation = { coins = 20 },
	},
}

-- Plus forte récompense de rang en pièces (plafond de la raison « live_rank »).
local function maxRankCoins(): number
	local m = 0
	for _, r in Economy.LiveRewards.weeklyRank do
		m = math.max(m, r.coins)
	end
	return m
end

-- Missions quotidiennes tirées par jour et par type de créneau.
Economy.DailyMissionSlots = { "easy", "medium", "hard" }
Economy.WeeklyMissionCount = 3

-- Journal de transactions : taille maximale gardée en mémoire par joueur.
Economy.LedgerSize = 50

-- Plafond d'un solde, protège contre l'overflow et les exploits non détectés.
Economy.MaxBalance = { coins = 5000000, tokens = 100000 }

-- ===== Socle technique (session Technique) : paramètres lus par ServerScriptService/Economy =====
-- Dérivés des valeurs ci-dessus quand c'est possible : une seule définition par valeur économique.

-- Valeurs versables par Economy.grant en plus des monnaies ; non dépensables (Economy.spend refuse).
Economy.GrantableStats = { "xp", "reputation" }

-- Solde d'un nouveau joueur.
Economy.StartingBalances = { coins = 0, tokens = 0, xp = 0, reputation = 0 }

-- Durée minimale d'une participation rémunérée. Sans temps d'or (bataille, exploration, freestyle) : minRunSeconds.
-- Pour une course ou une descente : min(minRunSeconds, floor(minRunGoldFraction x temps d'or)), plancher minRunFloor ;
-- les pistes courtes (temps d'or <= 20 s) restent donc rémunérées à un rythme normal. goldSeconds vient du SERVEUR
-- (medals.gold de la piste), jamais du client.
function Economy.minRunSecondsFor(goldSeconds: number?): number
	local af = Economy.AntiFarm
	if type(goldSeconds) ~= "number" or goldSeconds ~= goldSeconds or goldSeconds <= 0 or goldSeconds == math.huge then
		return af.minRunSeconds
	end
	return math.max(af.minRunFloor, math.min(af.minRunSeconds, math.floor(af.minRunGoldFraction * goldSeconds)))
end

-- Plafonds journaliers UTC appliqués aux versements d'activité (missions, premières fois et achats exemptés).
Economy.DailyCaps = {
	coins = Economy.AntiFarm.dailyCoinHardCap,
	tokens = Economy.AntiFarm.dailyTokenCap,
	reputation = Economy.AntiFarm.dailyReputationCap,
}
-- Plafond souple : au-delà de `cap` pièces d'activité dans la journée, versement multiplié par `multiplier`.
Economy.DailySoftCaps = {
	coins = { cap = Economy.AntiFarm.dailyCoinSoftCap, multiplier = Economy.AntiFarm.softCapMultiplier },
}

-- Multiplicateur maximal accepté sur un versement d'activité (passes x événement). Un versement au-delà de
-- (récompense maximale possible) x MaxMultiplier est refusé : il signale un bug ou une triche de l'appelant.
Economy.MaxMultiplier = 3

-- Raisons système. maxPerGrant : plafond par versement ; exemptDailyCap : hors plafonds journaliers.
-- "purchase" prend son plafond dans Config.Products ; "mission" dans MissionBudget ; activités dans Config.Rewards.
Economy.SystemReasons = {
	purchase = { exemptDailyCap = true },
	refund = { exemptDailyCap = true, maxPerGrant = { coins = 35000, tokens = 100 } },
	-- Récompenses de paliers du Season Pass (Config/Season, session Boutique) : jamais tronquées par les plafonds journaliers.
	season_reward = { exemptDailyCap = true, maxPerGrant = { coins = 1000 } },
	live_daily = { exemptDailyCap = true, maxPerGrant = { coins = Economy.LiveRewards.dailyChallenge.coins, xp = Economy.LiveRewards.dailyChallenge.xp } },
	live_weekly = { exemptDailyCap = true, maxPerGrant = { coins = Economy.LiveRewards.weeklyRace.coins, xp = Economy.LiveRewards.weeklyRace.xp } },
	live_rank = { exemptDailyCap = true, maxPerGrant = { coins = maxRankCoins() } },
	onboarding = {
		exemptDailyCap = true,
		maxPerGrant = { coins = Economy.Onboarding.tutorialCoins, xp = Economy.Onboarding.tutorialXp },
	},
	admin_test = { exemptDailyCap = true, maxPerGrant = { coins = 10000, tokens = 100, xp = 10000 }, studioOnly = true },
}

-- Raisons de dépense acceptées par Economy.spend.
Economy.SpendReasons = {
	shop_item = true,
	customization = true,
	cosmetic = true,
	admin_test = true,
}

-- Journal : entrées gardées en mémoire par joueur (LedgerSize) et nombre persisté dans PlayerData.
Economy.JournalSizeMemory = Economy.LedgerSize
Economy.JournalSizePersisted = 30
-- Identifiants de transaction mémorisés pour l'idempotence (grant avec txId). Au-delà, un appelant qui
-- réessaierait très tard pourrait verser deux fois : txId uniques et réessais rapides.
Economy.RecentTxKept = 200

return Economy
