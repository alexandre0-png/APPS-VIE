-- Pacing : duree cible des niveaux d'ile (logique PURE). Un niveau tot dure peu (4 a 14 min pour l'ile 1) ;
-- chaque niveau suivant et chaque progres (habitats ameliores, especes decouvertes, boss, capacites) l'allonge.
-- Plafond : 120 min. Plancher : 2 min.
local Pacing = {}

Pacing.Config = {
	BaseMinutes = 4, -- niveau 1 de l'ile 1, sans progression
	LevelStep = 2.5, -- minutes ajoutees par niveau dans une ile
	IslandFactor = 0.5, -- chaque ile suivante : x (1 + 0.5 * (ile - 1))
	UpgradeGain = 0.08, -- par amelioration d'habitat
	SpeciesGain = 0.05, -- par espece decouverte
	BossGain = 0.15, -- par boss vaincu
	CapacityGain = 0.05, -- par capacite active (espece possedee)
	MaxStretch = 4, -- facteur maximal lie a la progression
	MinMinutes = 2,
	MaxMinutes = 120,
	LevelsPerIsland = 5,
}

local function num(v: any): number
	if type(v) == "number" and v == v and v > -math.huge and v < math.huge then
		return math.max(v, 0)
	end
	return 0
end

-- Facteur d'allongement lie a la progression (>= 1).
function Pacing.stretch(progress: any): number
	local c = Pacing.Config
	local p = type(progress) == "table" and progress or {}
	local f = 1 + c.UpgradeGain * num(p.Upgrades) + c.SpeciesGain * num(p.Species) + c.BossGain * num(p.Bosses) + c.CapacityGain * num(p.Capacities)
	return math.min(f, c.MaxStretch)
end

-- Duree cible d'un niveau (level = 1..5 dans l'ile, island = 1..). Retourne des minutes entieres.
function Pacing.levelMinutes(island: number, level: number, progress: any): number
	local c = Pacing.Config
	local i = math.max(math.floor(num(island)), 1)
	local l = math.clamp(math.floor(num(level)), 1, c.LevelsPerIsland)
	local base = c.BaseMinutes + c.LevelStep * (l - 1)
	local islandMul = 1 + c.IslandFactor * (i - 1)
	local minutes = base * islandMul * Pacing.stretch(progress)
	return math.floor(math.clamp(minutes, c.MinMinutes, c.MaxMinutes) + 0.5)
end

-- Progression d'un joueur -> entree de stretch (depuis le profil et le zoo).
function Pacing.progressFrom(upgrades: number, speciesCount: number, bosses: number, capacities: number)
	return { Upgrades = upgrades, Species = speciesCount, Bosses = bosses, Capacities = capacities }
end

return Pacing
