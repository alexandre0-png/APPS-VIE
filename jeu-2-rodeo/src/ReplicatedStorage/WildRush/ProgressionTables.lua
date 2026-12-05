-- Tables de progression V6 (donnees seulement). Source : Jeu-2-Rodeo-PROGRESSION-V6.md.
-- Ile 2 (Jungle) : donnee integralement. Ile 1 : NON donnee (valeurs inconnues), volontairement absente.
-- Decision utilisateur : la Jungle compte 10 especes (Anaconda inclus). Les 5 cibles « 9 especes » ont ete passees a 10.
-- Les autres seuils chiffres n'ont pas change.
local Tables = {}

-- Savane (ile 1), spec « progression savane et Robux ». Decisions de la session de gestion (D1, D2) :
-- 10 especes de la savane (les « 8 especes » deviennent « les 10 especes »), seuils tels qu'ecrits.
-- Boss : apres validation du niveau 5 (D3), sans la regle des 7 varietes. Le boss reste l'existant (Lion ancestral non modelise).
Tables.Savanna = {
	Id = "Savanna",
	Levels = {
		{ Id = 1, Name = "Découverte", Objectives = {
			{ Kind = "Explorations", Target = 3 },
			{ Kind = "SpeciesDiscovered", Target = 2 },
		} },
		{ Id = 2, Name = "Exploration", Objectives = {
			{ Kind = "Explorations", Target = 5 },
			{ Kind = "SpeciesDiscovered", Target = 4 },
		} },
		{ Id = 3, Name = "Aventurier", Objectives = {
			{ Kind = "SpeciesDiscovered", Target = 5 },
			{ Kind = "SpeciesCaptured", Target = 3 },
		} },
		{ Id = 4, Name = "Expert", Objectives = {
			{ Kind = "SpeciesDiscovered", Target = 10 },
			{ Kind = "SpeciesCaptured", Target = 6 },
			{ Kind = "RunDistinctAnimals", Min = 4, Target = 1 },
		} },
		{ Id = 5, Name = "Maître de la savane", Objectives = {
			{ Kind = "Explorations", Target = 10 },
			{ Kind = "SpeciesCaptured", Target = 10 },
			{ Kind = "BossDefeated", Target = 1 },
		} },
	},
}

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
			{ Kind = "SpeciesDiscovered", Target = 10 },
			{ Kind = "SpeciesCaptured", Target = 7 },
			{ Kind = "RunDistinctAnimals", Min = 6, Target = 1 },
			{ Kind = "CoinsEarned", Target = 4000 },
			{ Kind = "RunDistance", Min = 1500, Target = 3 },
			{ Kind = "RunSurvival", Min = 45, Target = 1 },
		} },
		{ Id = 4, Objectives = {
			{ Kind = "Explorations", Target = 25 },
			{ Kind = "SpeciesCaptured", Target = 10 },
			{ Kind = "RunSwaps", Min = 7, Target = 5 },
			{ Kind = "RunDistinctAnimals", Min = 7, Target = 1 },
			{ Kind = "CoinsEarned", Target = 7500 },
			{ Kind = "RunDistance", Min = 2000, Target = 5 },
			{ Kind = "CleanRuns", Target = 3 },
			{ Kind = "VariantsDiscovered", Target = 3 },
		} },
		{ Id = 5, Objectives = {
			{ Kind = "Explorations", Target = 40 },
			{ Kind = "SpeciesDiscovered", Target = 10 },
			{ Kind = "SpeciesCaptured", Target = 10 },
			{ Kind = "RunDistinctSpecies", Min = 10, Target = 1 },
			{ Kind = "CoinsEarned", Target = 12000 },
			{ Kind = "RunDistance", Min = 3000, Target = 5 },
			{ Kind = "RunSwaps", Min = 10, Target = 3 },
			{ Kind = "VariantsDiscovered", Target = 5 },
			{ Kind = "BossDefeated", Target = 1 },
		} },
	},
}

return Tables
