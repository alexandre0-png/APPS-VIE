-- QuestModel : logique PURE de l'interface des quetes (aucun service Roblox, testable avec Lune).
-- Le client ne decide de rien : il met en forme ce que le serveur envoie (Level, Island, Rewards.Unlocks).
local QuestModel = {}

-- Majuscules francaises : string.upper de Luau ne touche pas aux lettres accentuees (UTF-8).
local ACCENTS = {
	["é"] = "É",
	["è"] = "È",
	["ê"] = "Ê",
	["à"] = "À",
	["â"] = "Â",
	["ô"] = "Ô",
	["î"] = "Î",
	["û"] = "Û",
	["ç"] = "Ç",
	["œ"] = "Œ",
}
function QuestModel.upper(text: string): string
	return (string.upper(text):gsub("[\195-\197][\128-\191]", function(ch)
		return ACCENTS[ch] or ch
	end))
end

-- Objectifs non termines (ordre conserve).
function QuestModel.remaining(objectives: any): { any }
	local out = {}
	for _, o in ipairs(objectives or {}) do
		if not o.Done then
			table.insert(out, o)
		end
	end
	return out
end

-- Ligne de bande d'information de la carte : « Niveau : 3 restants » + les 2 premiers objectifs restants.
-- format(o) donne le texte d'un objectif ; toute la liste reste lisible au toucher sur la carte (voir detail()).
function QuestModel.summary(name: string, objectives: any, format: (any) -> string): string
	local left = QuestModel.remaining(objectives)
	if #left == 0 then
		return name .. " : TOUS LES OBJECTIFS FAITS"
	end
	local parts = {}
	for i = 1, math.min(#left, 2) do
		table.insert(parts, format(left[i]))
	end
	local text = string.format("%s : %d restant%s", name, #left, #left > 1 and "s" or "")
	text ..= "\n" .. table.concat(parts, "   ")
	if #left > 2 then
		text ..= string.format("   (+%d : TOUCHER POUR TOUT VOIR)", #left - 2)
	end
	return text
end

-- Detail complet (objectifs non termines, un par ligne), affiche au toucher.
function QuestModel.detail(name: string, objectives: any, format: (any) -> string): string
	local lines = { name }
	for _, o in ipairs(QuestModel.remaining(objectives)) do
		table.insert(lines, format(o))
	end
	if #lines == 1 then
		table.insert(lines, "TOUS LES OBJECTIFS FAITS")
	end
	return table.concat(lines, "\n")
end

-- Titre du tableau de quetes : « <ILE> · QUÊTES : NIVEAU n (FINI) ».
function QuestModel.title(level: any, zoneNames: any): string
	local island = level.Island and zoneNames and zoneNames[level.Island] or nil
	local text = string.format("QUÊTES : NIVEAU %d%s", level.Id, level.Done and " (FINI)" or "")
	if level.Name and level.Name ~= "" then
		text ..= " · " .. QuestModel.upper(level.Name)
	end
	if island then
		text = QuestModel.upper(island) .. " · " .. text
	end
	return text
end

-- Ligne de progression PAR ILE (Progress.view.IslandStats, valeurs du serveur) :
-- « 7 explorations · 5/10 rencontrées · 3/10 capturées ». « Rencontrées » = vues, distinct de « capturées ».
function QuestModel.islandSummary(stats: any): string
	if type(stats) ~= "table" then
		return ""
	end
	local expl = stats.Explorations or 0
	local total = stats.SpeciesTotal or 0
	return string.format(
		"%d exploration%s · %d/%d rencontrées · %d/%d capturées",
		expl,
		expl > 1 and "s" or "",
		stats.Seen or 0,
		total,
		stats.Captured or 0,
		total
	)
end

-- Nom d'ile pour l'en-tete de la carte (repli : Savane, ile de depart).
function QuestModel.islandName(island: any, zoneNames: any): string
	return QuestModel.upper(zoneNames and zoneNames[island or ""] or (zoneNames and zoneNames.Savanna) or "Savane")
end

-- Ligne de victoire de boss : « <ZONE> DÉBLOQUÉE ! » seulement si Unlocks est une ile de course (liste raceIslands).
function QuestModel.unlockText(unlocks: any, zoneNames: any, raceIslands: any): string?
	if type(unlocks) ~= "string" or not table.find(raceIslands or {}, unlocks) then
		return nil
	end
	local name = zoneNames and zoneNames[unlocks] or unlocks
	return QuestModel.upper(name) .. " DÉBLOQUÉE !"
end

-- Selecteur de skins : especes d'une ile (ordre de Variants.Species). animals = AnimalConfig.Animals (champ Zone).
function QuestModel.speciesOfIsland(allSpecies: any, animals: any, island: string): { string }
	local out = {}
	for _, species in ipairs(allSpecies) do
		local info = animals[species]
		if info and info.Zone == island then
			table.insert(out, species)
		end
	end
	return out
end

-- Libelles des objectifs (cles envoyees par le serveur) et texte d'un objectif : « Distance 1 500 m : 600/1 500 ».
-- Ni etoiles ni symboles speciaux (risque de carre avec la police) : texte simple seulement.
QuestModel.KIND_NAME = {
	Explorations = "Explorations",
	SpeciesDiscovered = "Espèces rencontrées",
	SpeciesCaptured = "Espèces capturées",
	VariantsDiscovered = "Variantes",
	CoinsEarned = "Pièces gagnées",
	BossDefeated = "Boss",
	RunDistinctAnimals = "Animaux montés en 1 course",
	RunDistinctSpecies = "Espèces en 1 course",
	RunDistance = "Distance",
	RunSwaps = "Changements de monture",
	RunSurvival = "Survie",
	CleanRuns = "Courses sans seconde chance",
	HabitatsAtLevel = "Habitats",
	HabitatUpgrades = "Améliorations d'habitats",
	HabitatLevel = "Habitat",
	IslandSpecies = "Espèces de l'île",
	Captures = "Captures",
	Species = "Espèces",
	Rides = "Chevauchées",
	Boss = "Boss",
}
local KIND_UNIT = { RunDistance = "\u{00A0}m", RunSurvival = "\u{00A0}s" }

local function thousands(n: number): string
	local s = tostring(math.max(0, math.floor(n)))
	local out = s:reverse():gsub("(%d%d%d)", "%1" .. ("\u{00A0}"):reverse()):reverse()
	return (out:gsub("^\u{00A0}", ""))
end

function QuestModel.kindName(kind: any): string
	return QuestModel.KIND_NAME[kind] or tostring(kind)
end

-- Progression : « n/cible », ou « n » tant que le seuil n'est pas donne.
function QuestModel.progText(o: any): string
	if o.Target then
		return thousands(o.Have or 0) .. "/" .. thousands(o.Target)
	end
	return thousands(o.Have or 0)
end

function QuestModel.formatObjective(o: any): string
	local name = QuestModel.kindName(o.Kind)
	if o.Kind == "HabitatLevel" then
		-- « Habitat Éléphant niveau 3 : 1/3 » (Have = niveau actuel de l'habitat, 0 tant que l'espece n'est pas capturee)
		local species = tostring(o.SpeciesName or o.Species or "?")
		return string.format("%s %s niveau %s : %s", name, species, thousands(o.Target or 0), QuestModel.progText(o))
	end
	if o.Min and o.Min > 0 and o.Kind ~= "CleanRuns" then
		if o.Kind == "HabitatsAtLevel" then
			name = string.format("%s niveau %d", name, o.Min)
		else
			name = string.format("%s %s%s", name, thousands(o.Min), KIND_UNIT[o.Kind] or "")
		end
	end
	return name .. " : " .. QuestModel.progText(o)
end

return QuestModel
