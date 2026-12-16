-- Objectives : moteur pur des etapes de progression V6 (logique seule, sans Roblox).
-- Un niveau = une LISTE d'objectifs obligatoires : il est termine seulement quand TOUS sont valides.
-- Les donnees (tables d'ile) sont lues depuis ProgressionTables ; ce module n'a pas de valeurs codees en dur.
-- Etat (par ile) : compteurs cumules + Runs (un resume par exploration). Les missions en partie ne passent pas ici.
local Objectives = {}

-- Cumulatifs : Target = quantite requise.
Objectives.CUMULATIVE = {
	Explorations = true, -- explorations terminees
	SpeciesDiscovered = true,
	SpeciesCaptured = true,
	VariantsDiscovered = true,
	CoinsEarned = true, -- pieces gagnees depuis le debut (jamais diminuees par les depenses)
	BossDefeated = true, -- 0 ou 1
	HabitatsAtLevel = true, -- habitats de l'ile au niveau >= Min (etat : HabitatLevels = niveaux des habitats de l'ile)
	-- Ameliorations d'habitats (IMPL-HABITATS-NIVEAUX, d'apres le wiki : « ameliorer les habitats de l'ile N fois ») :
	HabitatUpgrades = true, -- somme des ameliorations des habitats de l'ile : somme (niveau - 1) ; Target = N
	HabitatLevel = true, -- habitat d'UNE espece (Species) au niveau >= Target ; Have = son niveau (0 tant qu'il n'existe pas)
}
Objectives.MAX_HABITAT_LEVEL = 9 -- = Habitats.MAX_LEVEL (verifie par test ; Objectives reste sans dependance)
-- Par exploration : Min = seuil dans UNE exploration, Target = nombre d'explorations requises.
Objectives.PER_RUN = {
	RunDistinctAnimals = "DistinctAnimals", -- animaux differents montes dans une meme exploration
	RunDistinctSpecies = "DistinctSpecies", -- especes differentes dans une meme exploration
	RunDistance = "Distance", -- exploration terminee d'au moins Min metres
	RunSwaps = "Swaps", -- exploration terminee avec au moins Min changements de monture
	RunSurvival = "Survival", -- exploration avec au moins Min secondes sans perdre sa monture
	CleanRuns = "CleanRun", -- exploration terminee sans seconde chance (Min ignore)
}

-- Etoiles (0 a 3) : 1 au tiers, 2 aux deux tiers, 3 atteint ; 0 sans cible.
function Objectives.stars(have: number, target: number?): number
	if target == nil then
		return 0
	end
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

-- Nombre d'explorations qui satisfont un objectif par exploration.
-- state.Runs (historique, une entree par exploration) fait foi quand il n'est pas vide : il permet les cibles > 1.
-- Sinon state.RunMax (etat latent du profil : MEILLEUR resultat par exploration, champs DistinctAnimals, Distance,
-- Swaps, Survival ; DistinctSpecies repli sur DistinctAnimals) : il ne vaut que pour une cible de 1, d'ou le
-- plafonnement des cibles dans ProgressionTables. Exception : CleanRuns est un compteur
-- cumule (RunMax.CleanRuns), il compte donc les explorations meme sans historique.
local function matchingRuns(objective, state)
	local field = Objectives.PER_RUN[objective.Kind]
	-- Compteurs par ile « explorations ayant atteint le seuil » (lot 4) : seuils fixes (Profile.RUN_DISTANCES / RUN_SWAPS).
	if (state.Runs == nil or #state.Runs == 0) and state.RunCounts ~= nil and state.RunCounts[field] ~= nil then
		local n = state.RunCounts[field][tostring(objective.Min or 0)]
		if type(n) == "number" then
			return math.max(0, math.floor(n))
		end
	end
	if (state.Runs == nil or #state.Runs == 0) and state.RunMax ~= nil then
		if objective.Kind == "CleanRuns" then
			-- compteur d'explorations terminees sans seconde chance (RunMax.CleanRuns), 0 si le profil ne le fournit pas
			return math.max(0, math.floor(state.RunMax.CleanRuns or 0))
		end
		local key = field
		local best = state.RunMax[key]
		if best == nil and key == "DistinctSpecies" then
			-- le profil ne separe pas especes et animaux montes : une monture = une espece
			best = state.RunMax.DistinctAnimals
		end
		return ((best or 0) >= (objective.Min or 0)) and 1 or 0
	end
	local n = 0
	for _, run in ipairs(state.Runs or {}) do
		local ok = false
		if objective.Kind == "CleanRuns" then
			ok = run.Completed == true and run.SecondChance ~= true
		elseif objective.Kind == "RunDistance" or objective.Kind == "RunSwaps" then
			ok = run.Completed == true and (run[field] or 0) >= (objective.Min or 0)
		else
			ok = (run[field] or 0) >= (objective.Min or 0)
		end
		if ok then
			n += 1
		end
	end
	return n
end

-- Avancement d'un objectif : have (plafonne a la cible), target, done.
function Objectives.progress(objective, state)
	local target = objective.Target or 0
	local have = 0
	if Objectives.CUMULATIVE[objective.Kind] then
		if objective.Kind == "BossDefeated" then
			have = state.BossDefeated and 1 or 0
		elseif objective.Kind == "HabitatsAtLevel" then
			for _, level in ipairs(state.HabitatLevels or {}) do
				if level >= (objective.Min or 1) then
					have += 1
				end
			end
		elseif objective.Kind == "HabitatUpgrades" then
			-- niveaux bornes 1..9 (une valeur invalide ne compte pas) : une amelioration = un niveau au-dessus du premier
			for _, level in ipairs(state.HabitatLevels or {}) do
				if type(level) == "number" and level == level then
					have += math.clamp(math.floor(level), 1, Objectives.MAX_HABITAT_LEVEL) - 1
				end
			end
		elseif objective.Kind == "HabitatLevel" then
			local bySpecies = type(state.HabitatBySpecies) == "table" and state.HabitatBySpecies or {}
			local level = type(objective.Species) == "string" and bySpecies[objective.Species] or nil
			if type(level) == "number" and level == level then
				have = math.clamp(math.floor(level), 0, Objectives.MAX_HABITAT_LEVEL)
			end
		else
			have = state[objective.Kind] or 0
		end
	elseif Objectives.PER_RUN[objective.Kind] then
		have = matchingRuns(objective, state)
	end
	have = math.max(0, math.min(have, target))
	return have, target, have >= target and target > 0
end

-- Un niveau est termine si TOUS ses objectifs sont valides. Renvoie { Done, Items = { { Kind, Have, Target, Done } } }.
function Objectives.levelStatus(level, state)
	local items, allDone = {}, true
	for _, objective in ipairs(level.Objectives) do
		local have, target, done = Objectives.progress(objective, state)
		table.insert(items, {
			Kind = objective.Kind,
			Have = have,
			Target = target,
			Done = done,
			Stars = Objectives.stars(have, target),
			Min = objective.Min, -- seuil par exploration (m, secondes, animaux, changements) ou niveau d'habitat, pour l'affichage
			Species = objective.Species, -- HabitatLevel : espece de l'habitat demande (nom affiche ajoute par le serveur)
		})
		if not done then
			allDone = false
		end
	end
	return { Done = allDone, Items = items }
end

-- Niveau termine hors objectifs d'un type donne (ex. niveau 5 sans « boss vaincu » : condition d'apparition du boss).
function Objectives.doneExcept(level, state, kind: string): boolean
	for _, objective in ipairs(level.Objectives) do
		if objective.Kind ~= kind then
			local _, _, done = Objectives.progress(objective, state)
			if not done then
				return false
			end
		end
	end
	return true
end

-- Niveau courant d'une ile (premier non termine) et ile terminee (tous les niveaux termines).
function Objectives.islandStatus(island, state)
	for index, level in ipairs(island.Levels) do
		local status = Objectives.levelStatus(level, state)
		if not status.Done then
			return { Current = index, Complete = false, Status = status }
		end
	end
	return { Current = #island.Levels, Complete = true, Status = nil }
end

-- Verification de la table : liste d'erreurs (vide = valide).
function Objectives.validateIsland(island): { string }
	local errors = {}
	for i, level in ipairs(island.Levels or {}) do
		if #level.Objectives == 0 then
			table.insert(errors, string.format("niveau %d sans objectif", i))
		end
		for _, o in ipairs(level.Objectives) do
			local known = Objectives.CUMULATIVE[o.Kind] or Objectives.PER_RUN[o.Kind]
			if not known then
				table.insert(errors, string.format("niveau %d : type inconnu %s", i, tostring(o.Kind)))
			end
			if type(o.Target) ~= "number" or o.Target <= 0 then
				table.insert(errors, string.format("niveau %d : cible invalide pour %s", i, tostring(o.Kind)))
			end
			if o.Kind == "HabitatsAtLevel" and (type(o.Min) ~= "number" or o.Min < 1) then
				table.insert(errors, string.format("niveau %d : niveau d'habitat manquant", i))
			end
			if
				o.Kind == "HabitatLevel"
				and (
					type(o.Species) ~= "string"
					or #o.Species == 0
					or type(o.Target) ~= "number"
					or o.Target < 2
					or o.Target > Objectives.MAX_HABITAT_LEVEL
				)
			then
				table.insert(errors, string.format("niveau %d : habitat d'espece invalide", i))
			end
			if Objectives.PER_RUN[o.Kind] and o.Kind ~= "CleanRuns" and (type(o.Min) ~= "number" or o.Min < 0) then
				table.insert(errors, string.format("niveau %d : seuil Min manquant pour %s", i, tostring(o.Kind)))
			end
		end
	end
	return errors
end

return Objectives
