--!strict
-- Niveaux, rangs de carrière, licences, maîtrise par discipline, réputation.
-- La réputation est un compteur distinct des pièces : jamais dépensée, jamais achetée, jamais convertie.

local Progression = {}

-- XP pour passer du niveau L au niveau L+1 : round(base * L^exponent).
Progression.Levels = { max = 60, base = 14, exponent = 1.5 }

-- Rangs de carrière. minLevel croissant, ordre fixe. Les clés nameKey passent par Config/Locale.
Progression.Ranks = {
	{ id = "beginner", nameKey = "rank.beginner", minLevel = 1 },
	{ id = "amateur", nameKey = "rank.amateur", minLevel = 8 },
	{ id = "confirmed", nameKey = "rank.confirmed", minLevel = 18 },
	{ id = "expert", nameKey = "rank.expert", minLevel = 30 },
	{ id = "champion", nameKey = "rank.champion", minLevel = 44 },
	{ id = "elite", nameKey = "rank.elite", minLevel = 56 },
}

-- Difficulté de contenu [0,1] par couleur de piste, utilisée par Payout (base = min + (max - min) * d).
Progression.TrackDifficulty = { green = 0.1, blue = 0.3, red = 0.55, black = 0.8, freeride = 1.0, snowpark = 0.4 }

-- Licences : débloquées par le niveau uniquement (aucun achat, aucun Robux).
-- gates : contenu autorisé (couleurs de pistes, modes). Les identifiants de pistes viennent de Config/Tracks.
Progression.Licenses = {
	green = { minLevel = 1, gates = { "track.green" } },
	park = { minLevel = 3, gates = { "snowpark" } },
	blue = { minLevel = 5, gates = { "track.blue" } },
	night = { minLevel = 9, gates = { "track.night" } },
	red = { minLevel = 12, gates = { "track.red" } },
	black = { minLevel = 22, gates = { "track.black" } },
	freeride = { minLevel = 28, gates = { "track.freeride" } },
	pro = { minLevel = 35, gates = { "competition.pro" } },
}

-- Série de connexion : une récompense par jour UTC consécutif, cycle de `#rewards` jours (puis recommence au 1er palier
-- sans perdre la série). Manquer un jour remet la série à 1. Pièces seulement, jamais de Robux, jamais d'avantage de
-- performance ; versée par Economy.grant (raison "mission:streak.<n>", hors plafonds journaliers, idempotente par jour).
Progression.Streak = { rewards = { 50, 60, 80, 100, 120, 150, 250 } }

-- Accès aux pistes. Une piste exige : la licence de sa couleur (TrackLicense), la licence « night » si `night = true`,
-- et le niveau minimal de son secteur (Sectors, optionnel). Niveau seul : aucun achat, aucun Robux.
-- Les identifiants de secteur sont ceux de Config/Tracks (`sector`) ; un secteur absent d'ici n'ajoute aucune exigence.
Progression.TrackLicense = { green = "green", blue = "blue", red = "red", black = "black", freeride = "freeride", snowpark = "park" }
Progression.Sectors = {
	debutant = { minLevel = 1 },
	melezes = { minLevel = 5 },
	park = { minLevel = 3 },
	aiguille = { minLevel = 22 },
	face_est = { minLevel = 28 },
}

-- Maîtrise par discipline : round(base * m^exponent) XP de maîtrise pour passer du niveau m à m+1.
-- XP de maîtrise = XP gagnée dans la discipline * ratio.
Progression.Mastery = {
	disciplines = { "ski", "snowboard" },
	maxLevel = 20,
	base = 90,
	exponent = 1.3,
	xpRatio = 0.5,
	-- Jalons : récompenses cosmétiques/identifiants ; pièces versées via Economy.grant (raison "mastery").
	milestones = {
		[5] = { coins = 300, unlock = "title.apprentice" },
		[10] = { coins = 800, unlock = "title.skilled" },
		[15] = { coins = 1500, unlock = "emote.discipline_a" },
		[20] = { coins = 3000, unlock = "title.master" },
	},
}

-- Paliers de réputation (points cumulés, jamais perdus). Les sponsors exigent un palier.
Progression.Reputation = {
	tiers = {
		{ id = "unknown", minPoints = 0 },
		{ id = "local", minPoints = 300 },
		{ id = "recognized", minPoints = 1500 },
		{ id = "famous", minPoints = 5000 },
		{ id = "legend", minPoints = 15000 },
	},
}

function Progression.xpToNext(level: number): number
	if level >= Progression.Levels.max then
		return math.huge
	end
	return math.floor(Progression.Levels.base * level ^ Progression.Levels.exponent + 0.5)
end

-- Niveau et XP restante à partir de l'XP totale.
function Progression.levelFromXp(totalXp: number): (number, number)
	local level, remaining = 1, math.max(0, totalXp)
	while level < Progression.Levels.max do
		local need = Progression.xpToNext(level)
		if remaining < need then
			break
		end
		remaining -= need
		level += 1
	end
	return level, remaining
end

function Progression.totalXpForLevel(level: number): number
	local total = 0
	for l = 1, math.min(level, Progression.Levels.max) - 1 do
		total += Progression.xpToNext(l)
	end
	return total
end

function Progression.rankForLevel(level: number): string
	local id = Progression.Ranks[1].id
	for _, rank in Progression.Ranks do
		if level >= rank.minLevel then
			id = rank.id
		end
	end
	return id
end

function Progression.masteryToNext(m: number): number
	if m >= Progression.Mastery.maxLevel then
		return math.huge
	end
	return math.floor(Progression.Mastery.base * m ^ Progression.Mastery.exponent + 0.5)
end

function Progression.reputationTier(points: number): string
	local id = Progression.Reputation.tiers[1].id
	for _, tier in Progression.Reputation.tiers do
		if points >= tier.minPoints then
			id = tier.id
		end
	end
	return id
end

function Progression.licenseUnlocked(licenseId: string, level: number): boolean
	local lic = Progression.Licenses[licenseId]
	return lic ~= nil and level >= lic.minLevel
end

return Progression
