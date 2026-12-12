-- Récompenses par activité. UNE seule définition : Economy (ReasonTable), les services et le simulateur lisent ce module.
-- Rewards.Model = modèle détaillé (Économie). Rewards.Activities = fourchettes {min,max} par monnaie au format Technique,
-- DÉRIVÉES du modèle en fin de fichier (jamais éditées à la main). Les dépenses de paliers : Config/Prices.
-- Récompense = base(d) + bonus(p), d = difficulté du contenu [0,1], p = performance [0,1].
-- base(d) = min + (max - min) * d ; bonus = round(bonusMax * facteur de performance).
-- Valeurs de départ tirées de docs/CDC-SYNTHESE.md, à ajuster sur données (docs/ECONOMIE.md).

export type Activity = {
	family: string, -- "competition" | "secondary"
	min: number,
	max: number,
	bonusMax: number,
	cycleMinutes: number, -- durée moyenne d'un cycle complet (attente, remontée, épreuve, résultats)
	tokens: { [string]: number }?, -- jetons par résultat ("finish", "podium", "win")
	reputation: { [string]: number }, -- réputation par résultat
	firstTime: number, -- bonus unique à la première participation (pièces)
	firstOnContent: number, -- fraction de base ajoutée une fois à la première fois sur un contenu (piste, point d'intérêt)
	oneTimePerContent: boolean?, -- exploration : récompense versée une seule fois par point d'intérêt
}

local Rewards: any = {}

Rewards.Model = {
	descent = {
		family = "secondary",
		min = 40,
		max = 70,
		bonusMax = 10, -- record personnel battu
		cycleMinutes = 3.5,
		reputation = { finish = 0, pb = 1 },
		firstTime = 80,
		firstOnContent = 0.25,
	},
	race = {
		family = "competition",
		min = 100,
		max = 180,
		bonusMax = 70, -- 1er : +70 -> jusqu'à 250
		cycleMinutes = 3.5,
		tokens = { finish = 1, podium = 3, win = 5 },
		reputation = { finish = 2, podium = 8, win = 15 },
		firstTime = 200,
		firstOnContent = 0.25,
	},
	slalom = {
		family = "competition",
		min = 70,
		max = 130,
		bonusMax = 30, -- parcours propre
		cycleMinutes = 3,
		tokens = { finish = 1, podium = 2, win = 3 },
		reputation = { finish = 2, podium = 6, win = 12 },
		firstTime = 120,
		firstOnContent = 0.25,
	},
	freestyle = {
		family = "secondary",
		min = 80,
		max = 180,
		bonusMax = 70, -- très bon combo : jusqu'à 250
		cycleMinutes = 4,
		tokens = { finish = 1, podium = 2, win = 3 },
		reputation = { finish = 1, podium = 4, win = 8 },
		firstTime = 120,
		firstOnContent = 0.25,
	},
	battle = {
		family = "secondary",
		min = 80,
		max = 160,
		bonusMax = 90, -- victoire : 180-250
		cycleMinutes = 5,
		tokens = { finish = 1, podium = 2, win = 3 },
		reputation = { finish = 1, podium = 4, win = 8 },
		firstTime = 120,
		firstOnContent = 0,
	},
	exploration = {
		family = "secondary",
		min = 100,
		max = 300,
		bonusMax = 0,
		cycleMinutes = 8,
		reputation = { finish = 5 },
		firstTime = 0,
		firstOnContent = 0,
		oneTimePerContent = true,
	},
} :: { [string]: Activity }

-- Part du bonus de performance selon la place en course/slalom (1er, 2e, 3e, 4e). Au-delà : 0.
-- Avec bonusMax = 70 : 70 / 50 / 30 / 15.
Rewards.PlaceFactor = { 1.0, 0.72, 0.43, 0.21 }

-- Places comptant comme podium / victoire pour les jetons et la réputation.
Rewards.PodiumMaxPlace = 3
Rewards.WinPlace = 1

function Rewards.average(id: string): number
	local a = Rewards.Model[id]
	return (a.min + a.max) / 2
end

function Rewards.maxPayout(id: string): number
	local a = Rewards.Model[id]
	return a.max + a.bonusMax
end

-- Pièces d'une participation (avant anti-farm). difficulty et factor dans [0,1].
function Rewards.payout(id: string, difficulty: number, factor: number): number
	local a = Rewards.Model[id]
	local d = math.clamp(difficulty, 0, 1)
	local f = math.clamp(factor, 0, 1)
	return math.floor(a.min + (a.max - a.min) * d + a.bonusMax * f + 0.5)
end

-- Droit d'inscription pro pour une activité, selon le taux fixé dans Economy.ProEntry.
function Rewards.entryFee(id: string, feeRate: number): number
	return math.floor(Rewards.average(id) * feeRate + 0.5)
end

function Rewards.placeFactor(place: number): number
	return Rewards.PlaceFactor[place] or 0
end

-- XP accordée = pièces versées de l'activité * XPRatio (hors missions, qui ont une XP explicite).
Rewards.XPRatio = 0.6

-- Récompense unique de fin de tutoriel (raison "onboarding"). Décision agent central : adoptée.
-- Sans elle, un débutant met plus de 15 min à s'acheter le 1er équipement standard.
Rewards.Onboarding = { tutorialCoins = 150, tutorialXp = 60 }

-- Budgets de pièces par type de mission (validés par tools/lib/validate_missions.luau).
Rewards.MissionBudget = {
	daily = { min = 200, max = 400, xpMax = 250, tokensMax = 3 },
	weekly = { min = 800, max = 1500, xpMax = 1200, tokensMax = 12 },
	career = { min = 150, max = 9000, xpMax = 5000, tokensMax = 25 },
	sponsor = { min = 300, max = 3000, xpMax = 2500, tokensMax = 10 },
}
-- Une mission ne doit pas rapporter plus par minute estimée que la moyenne d'une course.
Rewards.MissionMaxCoinsPerMinuteFactor = 1.0

-- Pièces versées aux jalons de maîtrise (niveau -> pièces). Les titres/emotes sont dans Config/Progression.
Rewards.MasteryMilestoneCoins = { [5] = 300, [10] = 800, [15] = 1500, [20] = 3000 }

-- Fourchettes au format Config.Rewards.Activities (lu par Economy.ReasonTable / rewardFor).
-- Les raisons de la ligne "exempt" ne comptent pas dans les plafonds journaliers : un versement unique et
-- important (rang de carrière, jalon, tutoriel) ne doit jamais être tronqué.
local function build()
	local activities: { [string]: any } = {}
	for id, a in Rewards.Model do
		local entry: any = {
			coins = { a.min, a.max + a.bonusMax },
			xp = { math.floor(a.min * Rewards.XPRatio + 0.5), math.floor((a.max + a.bonusMax) * Rewards.XPRatio + 0.5) },
		}
		if a.tokens then
			local top = 0
			for _, n in a.tokens do
				top = math.max(top, n)
			end
			entry.tokens = { 0, top }
		end
		activities[id] = entry
	end
	activities.descent_small = activities.descent -- alias historique (tests Technique)
	for kind in { daily = true, weekly = true } do
		local b = Rewards.MissionBudget[kind]
		activities["mission_" .. kind] = { coins = { b.min, b.max }, tokens = { 0, b.tokensMax }, xp = { 0, b.xpMax } }
	end
	local exempt: { [string]: any } = {}
	for _, kind in { "career", "sponsor" } do
		local b = Rewards.MissionBudget[kind]
		exempt["mission_" .. kind] = { coins = { b.min, b.max }, tokens = { 0, b.tokensMax }, xp = { 0, b.xpMax } }
	end
	local topMastery = 0
	for _, coins in Rewards.MasteryMilestoneCoins do
		topMastery = math.max(topMastery, coins)
	end
	exempt.mastery = { coins = { 0, topMastery } }
	exempt.onboarding = { coins = { 0, Rewards.Onboarding.tutorialCoins }, xp = { 0, Rewards.Onboarding.tutorialXp } }
	return activities, exempt
end
Rewards.Activities, Rewards.ExemptActivities = build()

return Rewards
