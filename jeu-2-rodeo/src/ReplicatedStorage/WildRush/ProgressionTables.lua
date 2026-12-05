-- Tables de progression V6 (donnees seulement). Source : Jeu-2-Rodeo-PROGRESSION-V6.md.
-- Ile 2 (Jungle) : donnee integralement. Ile 1 : NON donnee (valeurs inconnues), volontairement absente.
-- Cibles telles que donnees. Ecart a valider : la spec dit « les 9 especes de l'ile » pour la Jungle,
-- alors que le catalogue V5 en compte 10 (Dex.speciesOf("Jungle")). Aucune cible n'a ete modifiee.
local Tables = {}

Tables.Jungle = {
	Id = "Jungle",
	Levels = {
		{ Id = 1, Objectives = {
			{ Kind = "Explorations", Target = 5 },
			{ Kind = "SpeciesDiscovered", Target = 4 },
			{ Kind = "SpeciesCaptured", Target = 3 },
			{ Kind = "RunDistinctAnimals", Min = 4, Target = 1 },
			{ Kind = "CoinsEarned", Target = 750 },
		} },
		{ Id = 2, Objectives = {
			{ Kind = "Explorations", Target = 10 },
			{ Kind = "SpeciesDiscovered", Target = 6 },
			{ Kind = "SpeciesCaptured", Target = 5 },
			{ Kind = "RunDistinctAnimals", Min = 5, Target = 1 },
			{ Kind = "CoinsEarned", Target = 2000 },
			{ Kind = "RunDistance", Min = 1000, Target = 2 },
		} },
		{ Id = 3, Objectives = {
			{ Kind = "Explorations", Target = 15 },
			{ Kind = "SpeciesDiscovered", Target = 9 },
			{ Kind = "SpeciesCaptured", Target = 7 },
			{ Kind = "RunDistinctAnimals", Min = 6, Target = 1 },
			{ Kind = "CoinsEarned", Target = 4000 },
			{ Kind = "RunDistance", Min = 1500, Target = 3 },
			{ Kind = "RunSurvival", Min = 45, Target = 1 },
		} },
		{ Id = 4, Objectives = {
			{ Kind = "Explorations", Target = 25 },
			{ Kind = "SpeciesCaptured", Target = 9 },
			{ Kind = "RunSwaps", Min = 7, Target = 5 },
			{ Kind = "RunDistinctAnimals", Min = 7, Target = 1 },
			{ Kind = "CoinsEarned", Target = 7500 },
			{ Kind = "RunDistance", Min = 2000, Target = 5 },
			{ Kind = "CleanRuns", Target = 3 },
			{ Kind = "VariantsDiscovered", Target = 3 },
		} },
		{ Id = 5, Objectives = {
			{ Kind = "Explorations", Target = 40 },
			{ Kind = "SpeciesDiscovered", Target = 9 },
			{ Kind = "SpeciesCaptured", Target = 9 },
			{ Kind = "RunDistinctSpecies", Min = 9, Target = 1 },
			{ Kind = "CoinsEarned", Target = 12000 },
			{ Kind = "RunDistance", Min = 3000, Target = 5 },
			{ Kind = "RunSwaps", Min = 10, Target = 3 },
			{ Kind = "VariantsDiscovered", Target = 5 },
			{ Kind = "BossDefeated", Target = 1 },
		} },
	},
}

return Tables
