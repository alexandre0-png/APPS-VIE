-- Tables de progression V6 (donnees seulement). Source : Jeu-2-Rodeo-PROGRESSION-V6.md.
-- Ile 2 (Jungle) : donnee integralement. Ile 1 : NON donnee (valeurs inconnues), volontairement absente.
-- Decision utilisateur : la Jungle compte 10 especes (Anaconda inclus). Les 5 cibles « 9 especes » ont ete passees a 10.
-- Les autres seuils chiffres n'ont pas change. Le catalogue ne modelise que quelques especes de jungle : comme pour la
-- savane, les cibles d'especes sont plafonnees au catalogue (CapJungleToModeled) pour rester atteignables.
local Catalog
if script and script.Parent then
	Catalog = require(script.Parent:WaitForChild("Catalog"))
else
	Catalog = require("./Catalog")
end

local Tables = {}

-- REPLI SAVANE (drapeau de configuration) : la spec exige jusqu'a 10 especes de savane, le jeu n'en modelise que
-- celles du catalogue (voir modeledSavannaSpecies : le nombre suit le catalogue). Avec le drapeau a true, chaque cible d'especes (decouvertes ou capturees) est
-- plafonnee au nombre d'especes de savane du catalogue : le niveau 5 et le boss restent atteignables. Le plafond suit
-- le catalogue tout seul : a 10 especes modelisees il n'a plus aucun effet ; passer le drapeau a false le retire.
Tables.CapSavannaToModeled = true

-- Savane (ile 1), spec « progression savane et Robux ». Decisions de la session de gestion (D1, D2) :
-- 10 especes de la savane (les « 8 especes » deviennent « les 10 especes »), seuils tels qu'ecrits.
-- Boss : apres validation du niveau 5 (D3), sans la regle des 7 varietes. Le boss reste l'existant (Lion ancestral non modelise).
local function savannaFull()
	return {
		Id = "Savanna",
		Levels = {
			{
				Id = 1,
				Name = "Découverte",
				Objectives = {
					{ Kind = "Explorations", Target = 3 },
					{ Kind = "SpeciesDiscovered", Target = 2 },
				},
			},
			{
				Id = 2,
				Name = "Exploration",
				Objectives = {
					{ Kind = "Explorations", Target = 5 },
					{ Kind = "SpeciesDiscovered", Target = 4 },
				},
			},
			{
				Id = 3,
				Name = "Aventurier",
				Objectives = {
					{ Kind = "SpeciesDiscovered", Target = 5 },
					{ Kind = "SpeciesCaptured", Target = 3 },
				},
			},
			{
				Id = 4,
				Name = "Expert",
				Objectives = {
					{ Kind = "SpeciesDiscovered", Target = 10 },
					{ Kind = "SpeciesCaptured", Target = 6 },
					{ Kind = "RunDistinctAnimals", Min = 4, Target = 1 },
				},
			},
			{
				Id = 5,
				Name = "Maître de la savane",
				Objectives = {
					{ Kind = "Explorations", Target = 10 },
					{ Kind = "SpeciesCaptured", Target = 10 },
					{ Kind = "BossDefeated", Target = 1 },
				},
			},
		},
	}
end

-- Nombre d'especes de savane modelisees (catalogue).
function Tables.modeledSavannaSpecies(): number
	local n = 0
	for _, species in ipairs(Catalog.Species) do
		if species.Island == "Savanna" then
			n += 1
		end
	end
	return n
end

-- Table de la savane ; cap = true plafonne les cibles d'especes (SpeciesDiscovered, SpeciesCaptured) a `limit`.
function Tables.buildSavanna(cap: boolean, limit: number?)
	local island = savannaFull()
	if cap then
		local max = limit or Tables.modeledSavannaSpecies()
		for _, level in ipairs(island.Levels) do
			for _, objective in ipairs(level.Objectives) do
				if
					(objective.Kind == "SpeciesDiscovered" or objective.Kind == "SpeciesCaptured")
					and objective.Target > max
				then
					objective.Target = max
				end
			end
		end
	end
	return island
end

Tables.Savanna = Tables.buildSavanna(Tables.CapSavannaToModeled)

-- Meme repli pour la Jungle : plafonne SpeciesDiscovered / SpeciesCaptured (cible) et RunDistinctSpecies (Min) au
-- nombre d'especes de jungle du catalogue. Suit le catalogue tout seul ; false retire le plafond.
Tables.CapJungleToModeled = true

-- Etat disponible (Profile.RunMax) : seulement le MEILLEUR resultat sur une exploration, pas un compteur d'explorations.
-- Un objectif par exploration ne peut donc valoir que 1 : avec ce drapeau, les cibles (Target) des objectifs
-- RunDistinctAnimals / RunDistinctSpecies / RunDistance / RunSwaps / RunSurvival sont plafonnees a 1 pour la Jungle.
-- Mettre false quand le profil gardera l'historique des explorations (Runs). CleanRuns n'est pas concerne.
Tables.CapRunTargetsToLatentState = true

-- Nombre d'especes modelisees (catalogue) d'une ile.
function Tables.modeledSpecies(islandId: string): number
	local n = 0
	for _, species in ipairs(Catalog.Species) do
		if species.Island == islandId then
			n += 1
		end
	end
	return n
end

local RUN_LATENT_KINDS =
	{ RunDistinctAnimals = true, RunDistinctSpecies = true, RunDistance = true, RunSwaps = true, RunSurvival = true }

local function jungleFull()
	return {
		Id = "Jungle",
		Levels = {
			{
				Id = 1,
				Objectives = {
					{ Kind = "Explorations", Target = 5 },
					{ Kind = "SpeciesDiscovered", Target = 4 },
					{ Kind = "SpeciesCaptured", Target = 3 },
					{ Kind = "RunDistinctAnimals", Min = 4, Target = 1 },
					{ Kind = "CoinsEarned", Target = 750 },
				},
			},
			{
				Id = 2,
				Objectives = {
					{ Kind = "Explorations", Target = 10 },
					{ Kind = "SpeciesDiscovered", Target = 6 },
					{ Kind = "SpeciesCaptured", Target = 5 },
					{ Kind = "RunDistinctAnimals", Min = 5, Target = 1 },
					{ Kind = "CoinsEarned", Target = 2000 },
					{ Kind = "RunDistance", Min = 1000, Target = 2 },
				},
			},
			{
				Id = 3,
				Objectives = {
					{ Kind = "Explorations", Target = 15 },
					{ Kind = "SpeciesDiscovered", Target = 10 },
					{ Kind = "SpeciesCaptured", Target = 7 },
					{ Kind = "RunDistinctAnimals", Min = 6, Target = 1 },
					{ Kind = "CoinsEarned", Target = 4000 },
					{ Kind = "RunDistance", Min = 1500, Target = 3 },
					{ Kind = "RunSurvival", Min = 45, Target = 1 },
				},
			},
			{
				Id = 4,
				Objectives = {
					{ Kind = "Explorations", Target = 25 },
					{ Kind = "SpeciesCaptured", Target = 10 },
					{ Kind = "RunSwaps", Min = 7, Target = 5 },
					{ Kind = "RunDistinctAnimals", Min = 7, Target = 1 },
					{ Kind = "CoinsEarned", Target = 7500 },
					{ Kind = "RunDistance", Min = 2000, Target = 5 },
					{ Kind = "CleanRuns", Target = 3 },
					{ Kind = "VariantsDiscovered", Target = 3 },
				},
			},
			{
				Id = 5,
				Objectives = {
					{ Kind = "Explorations", Target = 40 },
					{ Kind = "SpeciesDiscovered", Target = 10 },
					{ Kind = "SpeciesCaptured", Target = 10 },
					{ Kind = "RunDistinctSpecies", Min = 10, Target = 1 },
					{ Kind = "CoinsEarned", Target = 12000 },
					{ Kind = "RunDistance", Min = 3000, Target = 5 },
					{ Kind = "RunSwaps", Min = 10, Target = 3 },
					{ Kind = "VariantsDiscovered", Target = 5 },
					{ Kind = "BossDefeated", Target = 1 },
				},
			},
		},
	}
end

-- Table de la Jungle avec plafonnements (voir drapeaux ci-dessus).
function Tables.buildJungle(capSpecies: boolean, capRuns: boolean, limit: number?)
	local island = jungleFull()
	local max = limit or Tables.modeledSpecies("Jungle")
	for _, level in ipairs(island.Levels) do
		for _, objective in ipairs(level.Objectives) do
			if capSpecies then
				if
					(objective.Kind == "SpeciesDiscovered" or objective.Kind == "SpeciesCaptured")
					and objective.Target > max
				then
					objective.Target = max
				elseif objective.Kind == "RunDistinctSpecies" and objective.Min > max then
					objective.Min = max
				end
			end
			if capRuns and RUN_LATENT_KINDS[objective.Kind] and objective.Target > 1 then
				objective.Target = 1
			end
		end
	end
	return island
end

Tables.Jungle = Tables.buildJungle(Tables.CapJungleToModeled, Tables.CapRunTargetsToLatentState)

return Tables
