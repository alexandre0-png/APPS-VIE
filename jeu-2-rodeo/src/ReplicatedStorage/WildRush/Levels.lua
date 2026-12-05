-- Levels : etapes de l'ile validees par des objectifs (logique PURE). Un niveau n'est PAS une course ni une duree.
-- Une partie (course ou visite) fait avancer les compteurs ; un niveau est fini quand tous ses objectifs sont atteints.
-- Objectifs (Kind) : Visits = visites du zoo ; Species = especes decouvertes ; Families = familles dans le zoo ; Boss = boss vaincus.
-- Les quotas des niveaux 2 a 5 sont PROVISOIRES (a confirmer sur la carte numerotee de l'utilisateur).
local Levels = {}

Levels.Islands = {
	{
		Id = "Savanna",
		Name = "Savane",
		-- V2 (2026-12-05) : ~1 heure (une exploration ~3 min, ~20 explorations). A recalibrer apres mesure en Studio.
		Levels = {
			{ Id = 1, Name = "Premiers pas", Objectives = { { Kind = "Explorations", Target = 4 }, { Kind = "Captures", Target = 3 } } },
			{ Id = 2, Name = "Le troupeau", Objectives = { { Kind = "Species", Target = 6 } } },
			{ Id = 3, Name = "Point d'eau", Objectives = { { Kind = "Explorations", Target = 6 }, { Kind = "Captures", Target = 6 } } },
			{ Id = 4, Name = "Grande migration", Objectives = { { Kind = "Species", Target = 9 }, { Kind = "Rides", Target = 5 } } },
			{ Id = 5, Name = "Le buffle alpha", Objectives = { { Kind = "Species", Target = 12 }, { Kind = "Boss", Target = 1 } } },
		},
	},
}

-- Deblocage des especes (regle V4) : l'espece de depart puis UNE espece par niveau passe.
-- Ordre fixe par ile. Le declencheur de fin de niveau reste celui des objectifs (non remplace ici).
Levels.UnlockOrder = {
	Savanna = { "Buffalo", "Zebra", "Giraffe", "Elephant", "Lion" },
}

-- Nombre de niveaux termines dans l'ile (un niveau fini = fini en tous ses objectifs).
function Levels.levelsDone(island: any, st: any): number
	local n = 0
	for _, level in ipairs(island.Levels) do
		if Levels.levelDone(level, st) then
			n += 1
		end
	end
	return n
end

-- Especes debloquees apres `levelsDone` niveaux termines (depart inclus, plafonne a l'ordre de l'ile).
function Levels.unlockedSpecies(islandId: string, levelsDone: number): { string }
	local order = Levels.UnlockOrder[islandId] or {}
	local count = math.clamp(levelsDone + 1, 0, #order)
	local out = {}
	for i = 1, count do
		table.insert(out, order[i])
	end
	return out
end

-- Seuils de variétés (données) : variétés à découvrir pour passer du niveau n au niveau n+1.
-- Seul 1 -> 2 est renseigné ; les autres seuils sont absents (nil) tant que l'utilisateur ne les a pas donnés.
Levels.VarietyThresholds = { [1] = 4 }
-- Boss : variétés d'UN même animal à découvrir (condition séparée du passage de niveau).
Levels.BossVarieties = 7

function Levels.varietyThreshold(level: number): number?
	return Levels.VarietyThresholds[level]
end

-- Variétés distinctes découvertes (identifiants "Espece_Nom", base incluse). `species` optionnel : ne compte que ces espèces.
-- Portée (espèce ou île) encore à confirmer : l'appelant choisit la liste.
function Levels.varietiesFound(owned: { string }, species: { string }?): number
	local allowed = nil
	if species then
		allowed = {}
		for _, name in ipairs(species) do
			allowed[name] = true
		end
	end
	local seen, n = {}, 0
	for _, id in ipairs(owned) do
		local sp = string.match(id, "^(.-)_")
		if sp and not seen[id] and (allowed == nil or allowed[sp]) then
			seen[id] = true
			n += 1
		end
	end
	return n
end

-- Boss débloqué : BossVarieties variétés d'un même animal.
function Levels.bossUnlocked(owned: { string }, species: string): boolean
	return Levels.varietiesFound(owned, { species }) >= Levels.BossVarieties
end

-- Ile terminee : toutes ses especes debloquees ET tous ses niveaux termines (boss compris).
function Levels.islandDone(island: any, st: any): boolean
	local order = Levels.UnlockOrder[island.Id] or {}
	local done = Levels.levelsDone(island, st)
	return done >= #island.Levels and done >= #order - 1
end

-- Enclos disponibles : 3 au niveau 1, puis +2 par niveau (plafond 12).
Levels.PenBase = 3
Levels.PenPerLevel = 2
Levels.PenMax = 12

-- Familles d'animaux (Species -> Family) et leur revenu par minute dans le zoo.
Levels.Family = {
	Buffalo = "Bovidés",
	Giraffe = "Giraffidés",
	Zebra = "Équidés",
	Elephant = "Proboscidiens",
	Gorilla = "Primates",
	Crocodile = "Crocodiliens",
	Tiger = "Félidés",
	Rhino = "Rhinocérotidés",
}
Levels.FamilyIncome = {
	["Bovidés"] = 5,
	["Giraffidés"] = 7,
	["Équidés"] = 5,
	Proboscidiens = 8,
	Primates = 8,
	Crocodiliens = 7,
	["Félidés"] = 9,
	["Rhinocérotidés"] = 9,
}

local function count(v: any): number
	if type(v) == "number" and v == v and v > 0 and v < math.huge then
		return math.floor(v)
	end
	return 0
end

-- Familles distinctes representees parmi des especes.
function Levels.families(species: any): { [string]: boolean }
	local out = {}
	for _, name in ipairs(type(species) == "table" and species or {}) do
		local family = Levels.Family[name]
		if family then
			out[family] = true
		end
	end
	return out
end

-- Compteurs de progression (seules les explorations comptent) :
--   Explorations = courses terminees ; Captures = animaux captures ; Species = especes decouvertes ;
--   Rides = meilleur nombre d'especes differentes montees pendant une seule exploration ; Boss = boss vaincus.
function Levels.stats(stats: any)
	local s = type(stats) == "table" and stats or {}
	return {
		Explorations = count(s.Explorations),
		Captures = count(s.Captures),
		Species = #(type(s.Species) == "table" and s.Species or {}),
		Rides = count(s.BestRides),
		Boss = count(s.Bosses),
	}
end

-- Un objectif est atteint si son compteur >= Target.
function Levels.objectiveDone(objective: any, st: any): boolean
	local have = st[objective.Kind] or 0
	return have >= objective.Target
end

-- Niveau complete : tous ses objectifs atteints.
function Levels.levelDone(level: any, st: any): boolean
	for _, objective in ipairs(level.Objectives) do
		if not Levels.objectiveDone(objective, st) then
			return false
		end
	end
	return true
end

-- Etoiles d'un objectif (0 a 3), affichage seulement : 1 au tiers de la cible, 2 aux deux tiers, 3 quand elle est atteinte.
function Levels.stars(have: number, target: number): number
	if target <= 0 then
		return 3
	end
	local f = math.min(have, target) / target
	if f >= 1 then
		return 3
	elseif f >= 2 / 3 then
		return 2
	elseif f >= 1 / 3 then
		return 1
	end
	return 0
end

-- Chemin de niveaux pour la carte : etat "done" / "current" / "locked" (un seul "current" : le premier non termine).
function Levels.path(island: any, st: any)
	local out = {}
	local currentSet = false
	for _, level in ipairs(island.Levels) do
		local state = "locked"
		if Levels.levelDone(level, st) then
			state = "done"
		elseif not currentSet then
			state = "current"
			currentSet = true
		end
		local objectives = {}
		for _, o in ipairs(level.Objectives) do
			local have = st[o.Kind] or 0
			table.insert(objectives, { Kind = o.Kind, Target = o.Target, Have = math.min(have, o.Target), Done = have >= o.Target, Stars = Levels.stars(have, o.Target) })
		end
		table.insert(out, { Id = level.Id, Name = level.Name, State = state, Objectives = objectives })
	end
	return out
end

-- Niveau courant de l'ile : premier niveau non termine (ou le dernier si tout est termine).
function Levels.current(island: any, st: any)
	local levels = island.Levels
	for _, level in ipairs(levels) do
		if not Levels.levelDone(level, st) then
			return level
		end
	end
	return levels[#levels]
end

-- Enclos du bateau pour un niveau donne.
function Levels.penSlots(levelId: number): number
	local l = math.clamp(count(levelId), 1, 5)
	return math.min(Levels.PenBase + Levels.PenPerLevel * (l - 1), Levels.PenMax)
end

-- Revenu par minute du zoo : somme du revenu des familles presentes (une seule fois par famille).
function Levels.familyIncome(species: any): number
	local total = 0
	for family in pairs(Levels.families(species)) do
		total += Levels.FamilyIncome[family] or 0
	end
	return total
end

return Levels
