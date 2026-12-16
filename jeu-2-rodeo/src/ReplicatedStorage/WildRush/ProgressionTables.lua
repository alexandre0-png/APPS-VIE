-- Tables de progression (donnees seulement).
-- LOT 4 : les 25 niveaux V2 (Jeu-2-Rodeo-ECONOMIE-PROGRESSION-V2.md, section 3, calibres par tools/economy_sim.py) sont
-- Tables.Savanna / Jungle / Glacier / Polar / Antique (et Tables.Islands). Les anciennes tables (V6 + conversion par rang du
-- lot 3) restent en Tables.Legacy : elles ne servent qu'a la MIGRATION des sauvegardes (LevelRewards.migrate : un niveau deja
-- valide sous l'ancienne regle le reste, sans recompense). Les anciens constructeurs (buildSavanna, buildJungle, buildIsland)
-- construisent ces anciennes tables.
-- Iles 1 (Savane), 2 (Jungle), 3 Montagnes glacees (Glacier), 4 Terrains polaires (Polar), 5 Antique (Olympus + GreatWall) :
-- voir Tables.Order (= Islands.Order) / Tables.Islands.
-- Decision utilisateur : la Jungle compte 10 especes (Anaconda inclus). Les 5 cibles « 9 especes » ont ete passees a 10.
-- Les autres seuils chiffres n'ont pas change. Le catalogue ne modelise que quelques especes de jungle : comme pour la
-- savane, les cibles d'especes sont plafonnees au catalogue (CapJungleToModeled) pour rester atteignables.
local Catalog
local Islands
if script and script.Parent then
	Catalog = require(script.Parent:WaitForChild("Catalog"))
	Islands = require(script.Parent:WaitForChild("Islands"))
else
	Catalog = require("./Catalog")
	Islands = require("./Islands")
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
Tables.LegacyCapRuns = true

-- Nombre d'especes modelisees (catalogue) d'une ile : especes de toutes ses zones (l'Antique = Olympe + Grande Muraille).
function Tables.modeledSpecies(islandId: string): number
	local zones = Islands.zonesOf(islandId)
	if #zones == 0 then
		zones = { islandId }
	end
	local n = 0
	for _, species in ipairs(Catalog.Species) do
		if table.find(zones, species.Island) then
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

-- Plafonne une table d'ile (en place) : cibles d'especes et Min d'especes par exploration au nombre d'especes modelisees,
-- cibles des objectifs par exploration a 1 (etat latent RunMax).
local function capIsland(island, capSpecies: boolean, capRuns: boolean, max: number)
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

-- Table de la Jungle avec plafonnements (voir drapeaux ci-dessus).
-- Noms des 5 niveaux de la Jungle (affiches sur la carte).
Tables.JungleLevelNames = {
	"Sous la canopée",
	"Rivière aux hippopotames",
	"Lianes et marais",
	"Cœur de la jungle",
	"L'anaconda ancestrale",
}

function Tables.buildJungle(capSpecies: boolean, capRuns: boolean, limit: number?)
	local island = jungleFull()
	for i, level in ipairs(island.Levels) do
		level.Name = Tables.JungleLevelNames[i]
	end
	return capIsland(island, capSpecies, capRuns, limit or Tables.modeledSpecies("Jungle"))
end

Tables.Jungle = Tables.buildJungle(Tables.CapJungleToModeled, Tables.LegacyCapRuns)

-- Iles 3 a 5 (Montagnes glacees, Terrains polaires, Antique), lot 3 « iles » : CONVERSION PAR RANG des anciennes tables
-- validees (Jeu-2-Rodeo-PROPOSITION-BIOMES.md) : Glacier reprend les quotas de l'ancienne ile 3 (Desert), Polar ceux de
-- l'ancienne ile 4 (Canyon violet), l'Antique ceux de l'ancienne ile 5 (Neige, egale au Desert). Les compteurs par ile des
-- sauvegardes sont convertis par le meme rang (Islands.convertStats) : un niveau atteint reste atteint. Les noms de niveau
-- sont ceux du document economie V2 (section 3) ; ses nouveaux quotas sont l'objet du lot 4 (tables des 25 niveaux).
-- Ecarts imposes par l'etat disponible dans le profil :
--   * « N explorations de X m » (cible N > 1) : plafonne a 1 comme la Jungle ;
--   * « 3 explorations sans chute » : CleanRuns (exploration terminee sans seconde chance), seul compteur existant.
local function rank3Quotas(id: string, names: { string })
	local island = {
		Id = id,
		Levels = {
			{
				Id = 1,
				Objectives = {
					{ Kind = "Explorations", Target = 3 },
					{ Kind = "SpeciesDiscovered", Target = 2 },
					{ Kind = "SpeciesCaptured", Target = 2 },
				},
			},
			{
				Id = 2,
				Objectives = {
					{ Kind = "Explorations", Target = 6 },
					{ Kind = "SpeciesDiscovered", Target = 3 },
					{ Kind = "SpeciesCaptured", Target = 3 },
					{ Kind = "RunDistinctAnimals", Min = 2, Target = 1 },
				},
			},
			{
				Id = 3,
				Objectives = {
					{ Kind = "Explorations", Target = 9 },
					{ Kind = "SpeciesDiscovered", Target = 4 },
					{ Kind = "SpeciesCaptured", Target = 4 },
					{ Kind = "RunDistinctAnimals", Min = 3, Target = 1 },
				},
			},
			{
				Id = 4,
				Objectives = {
					{ Kind = "Explorations", Target = 14 },
					{ Kind = "RunDistinctAnimals", Min = 4, Target = 1 },
					{ Kind = "RunDistance", Min = 1500, Target = 2 },
				},
			},
			{
				Id = 5,
				Objectives = {
					{ Kind = "Explorations", Target = 20 },
					{ Kind = "BossDefeated", Target = 1 },
				},
			},
		},
	}
	for i, level in ipairs(island.Levels) do
		level.Name = names[i]
	end
	return island
end

local function rank4Quotas(id: string, names: { string })
	local island = {
		Id = id,
		Levels = {
			{
				Id = 1,
				Objectives = {
					{ Kind = "Explorations", Target = 3 },
					{ Kind = "SpeciesDiscovered", Target = 2 },
				},
			},
			{
				Id = 2,
				Objectives = {
					{ Kind = "Explorations", Target = 6 },
					{ Kind = "SpeciesDiscovered", Target = 3 },
					{ Kind = "SpeciesCaptured", Target = 2 },
					{ Kind = "RunDistinctAnimals", Min = 2, Target = 1 },
				},
			},
			{
				Id = 3,
				Objectives = {
					{ Kind = "Explorations", Target = 9 },
					{ Kind = "SpeciesCaptured", Target = 3 },
					{ Kind = "RunDistinctAnimals", Min = 3, Target = 1 },
					{ Kind = "RunDistance", Min = 1500, Target = 1 },
				},
			},
			{
				Id = 4,
				Objectives = {
					{ Kind = "Explorations", Target = 14 },
					{ Kind = "RunDistance", Min = 2000, Target = 1 },
					{ Kind = "CleanRuns", Target = 3 },
				},
			},
			{
				Id = 5,
				Objectives = {
					{ Kind = "Explorations", Target = 20 },
					{ Kind = "BossDefeated", Target = 1 },
				},
			},
		},
	}
	for i, level in ipairs(island.Levels) do
		level.Name = names[i]
	end
	return island
end

-- Noms des 5 niveaux (document economie V2, sections 3.3 a 3.5).
Tables.LevelNames = {
	Glacier = { "Contreforts", "Cols venteux", "Glaciers suspendus", "Crête des aigles", "L'aigle ancestral" },
	Polar = { "Premières neiges", "La banquise", "Aurores", "Blizzard", "L'ours polaire ancestral" },
	Antique = { "Les ruines", "La Grande Muraille", "Le temple", "Le labyrinthe", "L'hydre ancestrale" },
}

local FULL = {
	Glacier = function()
		return rank3Quotas("Glacier", Tables.LevelNames.Glacier)
	end,
	Polar = function()
		return rank4Quotas("Polar", Tables.LevelNames.Polar)
	end,
	Antique = function()
		return rank3Quotas("Antique", Tables.LevelNames.Antique)
	end,
}

-- Table d'une ile 3 a 5 (Glacier, Polar, Antique) avec plafonnements.
function Tables.buildIsland(islandId: string, capSpecies: boolean, capRuns: boolean, limit: number?)
	local make = FULL[islandId]
	if make == nil then
		return nil
	end
	return capIsland(make(), capSpecies, capRuns, limit or Tables.modeledSpecies(islandId))
end

Tables.Glacier = Tables.buildIsland("Glacier", true, Tables.LegacyCapRuns)
Tables.Polar = Tables.buildIsland("Polar", true, Tables.LegacyCapRuns)
Tables.Antique = Tables.buildIsland("Antique", true, Tables.LegacyCapRuns)

-- Anciennes tables (migration des sauvegardes uniquement, voir l'en-tete).
Tables.Legacy = {
	Savanna = Tables.Savanna,
	Jungle = Tables.Jungle,
	Glacier = Tables.Glacier,
	Polar = Tables.Polar,
	Antique = Tables.Antique,
}

-- ====================================================================================================================
-- LOT 4 : LES 25 NIVEAUX V2 (5 par ile). Objectifs OBLIGATOIRES de chaque niveau (tous valides pour finir le niveau).
-- Compteurs par ILE. Le bloc entre les deux reperes est genere depuis tools/economy_sim.py (LEVELS) :
-- `python3 tools/economy_sim.py --section luasync` verifie qu'il est identique (jamais edite a la main).
--   Explorations / SpeciesDiscovered (= rencontrees) / SpeciesCaptured / VariantsDiscovered / CoinsEarned : cumuls de l'ile ;
--   RunDistinctAnimals Min = N animaux montes dans UNE exploration ; RunDistance Min = m, Target = N explorations ;
--   RunSwaps Min = K changements, Target = N explorations ; RunSurvival Min = s ; CleanRuns : sans seconde chance ;
--   HabitatsAtLevel Min = niveau, Target = N habitats de l'ile ; BossDefeated : boss final (niveau 5) ;
--   HabitatUpgrades Target = N ameliorations des habitats de l'ile (somme niveau - 1) ; HabitatLevel Species, Target =
--   habitat d'une espece au niveau >= Target (IMPL-HABITATS-NIVEAUX).
-- Jamais d'espece Legendaire obligatoire (regle de rarete) ; les cibles d'especes restent atteignables (tests).
-- ====================================================================================================================
-- BEGIN V2 DATA
local V2_OBJECTIVES = {
	Savanna = {
		{
			{ Kind = "Explorations", Target = 2 },
			{ Kind = "SpeciesCaptured", Target = 2 },
			{ Kind = "RunDistance", Min = 300, Target = 1 },
		},
		{
			{ Kind = "Explorations", Target = 7 },
			{ Kind = "SpeciesDiscovered", Target = 4 },
			{ Kind = "SpeciesCaptured", Target = 3 },
			{ Kind = "RunDistance", Min = 500, Target = 1 },
			{ Kind = "HabitatLevel", Species = "Buffalo", Target = 2 },
		},
		{
			{ Kind = "Explorations", Target = 18 },
			{ Kind = "SpeciesDiscovered", Target = 6 },
			{ Kind = "SpeciesCaptured", Target = 5 },
			{ Kind = "RunDistinctAnimals", Min = 4, Target = 1 },
			{ Kind = "RunDistance", Min = 1000, Target = 2 },
		},
		{
			{ Kind = "Explorations", Target = 52 },
			{ Kind = "SpeciesDiscovered", Target = 9 },
			{ Kind = "SpeciesCaptured", Target = 8 },
			{ Kind = "RunDistinctAnimals", Min = 5, Target = 1 },
			{ Kind = "RunDistance", Min = 1000, Target = 4 },
			{ Kind = "CleanRuns", Target = 5 },
			{ Kind = "VariantsDiscovered", Target = 1 },
			{ Kind = "HabitatLevel", Species = "Elephant", Target = 3 },
			{ Kind = "HabitatUpgrades", Target = 8 },
		},
		{
			{ Kind = "Explorations", Target = 112 },
			{ Kind = "SpeciesDiscovered", Target = 10 },
			{ Kind = "SpeciesCaptured", Target = 9 },
			{ Kind = "RunDistinctAnimals", Min = 6, Target = 1 },
			{ Kind = "RunDistance", Min = 1500, Target = 3 },
			{ Kind = "VariantsDiscovered", Target = 3 },
			{ Kind = "CoinsEarned", Target = 12000 },
			{ Kind = "HabitatUpgrades", Target = 20 },
			{ Kind = "BossDefeated", Target = 1 },
		},
	},
	Jungle = {
		{
			{ Kind = "Explorations", Target = 20 },
			{ Kind = "SpeciesDiscovered", Target = 4 },
			{ Kind = "SpeciesCaptured", Target = 3 },
			{ Kind = "RunDistinctAnimals", Min = 4, Target = 1 },
			{ Kind = "CoinsEarned", Target = 2250 },
			{ Kind = "HabitatUpgrades", Target = 2 },
		},
		{
			{ Kind = "Explorations", Target = 53 },
			{ Kind = "SpeciesDiscovered", Target = 6 },
			{ Kind = "SpeciesCaptured", Target = 5 },
			{ Kind = "RunDistinctAnimals", Min = 5, Target = 1 },
			{ Kind = "CoinsEarned", Target = 6000 },
			{ Kind = "RunDistance", Min = 1000, Target = 4 },
			{ Kind = "HabitatLevel", Species = "Gorilla", Target = 3 },
			{ Kind = "HabitatUpgrades", Target = 6 },
		},
		{
			{ Kind = "Explorations", Target = 100 },
			{ Kind = "SpeciesDiscovered", Target = 10 },
			{ Kind = "SpeciesCaptured", Target = 7 },
			{ Kind = "RunDistinctAnimals", Min = 6, Target = 1 },
			{ Kind = "CoinsEarned", Target = 12000 },
			{ Kind = "RunDistance", Min = 1500, Target = 6 },
			{ Kind = "RunSurvival", Min = 45, Target = 1 },
			{ Kind = "HabitatUpgrades", Target = 12 },
		},
		{
			{ Kind = "Explorations", Target = 161 },
			{ Kind = "SpeciesCaptured", Target = 9 },
			{ Kind = "RunSwaps", Min = 7, Target = 10 },
			{ Kind = "RunDistinctAnimals", Min = 7, Target = 1 },
			{ Kind = "CoinsEarned", Target = 22500 },
			{ Kind = "RunDistance", Min = 2000, Target = 10 },
			{ Kind = "CleanRuns", Target = 8 },
			{ Kind = "VariantsDiscovered", Target = 3 },
			{ Kind = "HabitatLevel", Species = "Hippo", Target = 4 },
			{ Kind = "HabitatUpgrades", Target = 18 },
		},
		{
			{ Kind = "Explorations", Target = 260 },
			{ Kind = "SpeciesDiscovered", Target = 10 },
			{ Kind = "SpeciesCaptured", Target = 10 },
			{ Kind = "RunDistinctAnimals", Min = 8, Target = 1 },
			{ Kind = "CoinsEarned", Target = 36000 },
			{ Kind = "RunDistance", Min = 3000, Target = 10 },
			{ Kind = "RunSwaps", Min = 10, Target = 6 },
			{ Kind = "VariantsDiscovered", Target = 5 },
			{ Kind = "HabitatUpgrades", Target = 26 },
			{ Kind = "BossDefeated", Target = 1 },
		},
	},
	Glacier = {
		{
			{ Kind = "Explorations", Target = 20 },
			{ Kind = "SpeciesDiscovered", Target = 4 },
			{ Kind = "SpeciesCaptured", Target = 3 },
			{ Kind = "CoinsEarned", Target = 4500 },
			{ Kind = "HabitatUpgrades", Target = 2 },
		},
		{
			{ Kind = "Explorations", Target = 53 },
			{ Kind = "SpeciesDiscovered", Target = 6 },
			{ Kind = "SpeciesCaptured", Target = 5 },
			{ Kind = "RunDistinctAnimals", Min = 5, Target = 1 },
			{ Kind = "RunDistance", Min = 1500, Target = 4 },
			{ Kind = "CoinsEarned", Target = 13500 },
			{ Kind = "HabitatLevel", Species = "Goat", Target = 3 },
			{ Kind = "HabitatUpgrades", Target = 6 },
		},
		{
			{ Kind = "Explorations", Target = 100 },
			{ Kind = "SpeciesDiscovered", Target = 8 },
			{ Kind = "SpeciesCaptured", Target = 6 },
			{ Kind = "RunDistinctAnimals", Min = 6, Target = 1 },
			{ Kind = "RunDistance", Min = 2000, Target = 6 },
			{ Kind = "RunSurvival", Min = 60, Target = 1 },
			{ Kind = "CoinsEarned", Target = 27000 },
			{ Kind = "HabitatUpgrades", Target = 12 },
		},
		{
			{ Kind = "Explorations", Target = 170 },
			{ Kind = "SpeciesCaptured", Target = 8 },
			{ Kind = "RunSwaps", Min = 7, Target = 10 },
			{ Kind = "RunDistance", Min = 2000, Target = 10 },
			{ Kind = "VariantsDiscovered", Target = 4 },
			{ Kind = "CoinsEarned", Target = 48000 },
			{ Kind = "HabitatLevel", Species = "Yak", Target = 4 },
			{ Kind = "HabitatUpgrades", Target = 18 },
		},
		{
			{ Kind = "Explorations", Target = 260 },
			{ Kind = "SpeciesDiscovered", Target = 9 },
			{ Kind = "SpeciesCaptured", Target = 8 },
			{ Kind = "RunDistinctAnimals", Min = 7, Target = 1 },
			{ Kind = "RunDistance", Min = 2500, Target = 10 },
			{ Kind = "VariantsDiscovered", Target = 6 },
			{ Kind = "CoinsEarned", Target = 72000 },
			{ Kind = "HabitatUpgrades", Target = 26 },
			{ Kind = "BossDefeated", Target = 1 },
		},
	},
	Polar = {
		{
			{ Kind = "Explorations", Target = 22 },
			{ Kind = "SpeciesDiscovered", Target = 4 },
			{ Kind = "SpeciesCaptured", Target = 4 },
			{ Kind = "CoinsEarned", Target = 15000 },
			{ Kind = "HabitatUpgrades", Target = 2 },
		},
		{
			{ Kind = "Explorations", Target = 67 },
			{ Kind = "SpeciesDiscovered", Target = 7 },
			{ Kind = "SpeciesCaptured", Target = 6 },
			{ Kind = "RunDistinctAnimals", Min = 6, Target = 1 },
			{ Kind = "RunDistance", Min = 2000, Target = 4 },
			{ Kind = "CoinsEarned", Target = 36000 },
			{ Kind = "HabitatLevel", Species = "Seal", Target = 3 },
			{ Kind = "HabitatUpgrades", Target = 7 },
		},
		{
			{ Kind = "Explorations", Target = 121 },
			{ Kind = "SpeciesDiscovered", Target = 9 },
			{ Kind = "SpeciesCaptured", Target = 7 },
			{ Kind = "RunDistinctAnimals", Min = 7, Target = 1 },
			{ Kind = "RunDistance", Min = 2500, Target = 6 },
			{ Kind = "RunSurvival", Min = 75, Target = 1 },
			{ Kind = "CoinsEarned", Target = 75000 },
			{ Kind = "HabitatUpgrades", Target = 13 },
		},
		{
			{ Kind = "Explorations", Target = 200 },
			{ Kind = "SpeciesCaptured", Target = 9 },
			{ Kind = "RunSwaps", Min = 8, Target = 10 },
			{ Kind = "RunDistance", Min = 3000, Target = 10 },
			{ Kind = "VariantsDiscovered", Target = 5 },
			{ Kind = "CleanRuns", Target = 12 },
			{ Kind = "CoinsEarned", Target = 120000 },
			{ Kind = "HabitatLevel", Species = "Walrus", Target = 5 },
			{ Kind = "HabitatUpgrades", Target = 20 },
		},
		{
			{ Kind = "Explorations", Target = 308 },
			{ Kind = "SpeciesDiscovered", Target = 10 },
			{ Kind = "SpeciesCaptured", Target = 9 },
			{ Kind = "RunDistinctAnimals", Min = 8, Target = 1 },
			{ Kind = "RunDistance", Min = 3500, Target = 10 },
			{ Kind = "VariantsDiscovered", Target = 7 },
			{ Kind = "CoinsEarned", Target = 180000 },
			{ Kind = "HabitatUpgrades", Target = 28 },
			{ Kind = "BossDefeated", Target = 1 },
		},
	},
	Antique = {
		{
			{ Kind = "Explorations", Target = 24 },
			{ Kind = "SpeciesDiscovered", Target = 4 },
			{ Kind = "SpeciesCaptured", Target = 4 },
			{ Kind = "CoinsEarned", Target = 21000 },
			{ Kind = "HabitatUpgrades", Target = 2 },
		},
		{
			{ Kind = "Explorations", Target = 74 },
			{ Kind = "SpeciesDiscovered", Target = 7 },
			{ Kind = "SpeciesCaptured", Target = 6 },
			{ Kind = "RunDistinctAnimals", Min = 6, Target = 1 },
			{ Kind = "RunDistance", Min = 2500, Target = 4 },
			{ Kind = "CoinsEarned", Target = 54000 },
			{ Kind = "HabitatLevel", Species = "Horse", Target = 3 },
			{ Kind = "HabitatUpgrades", Target = 7 },
		},
		{
			{ Kind = "Explorations", Target = 144 },
			{ Kind = "SpeciesDiscovered", Target = 9 },
			{ Kind = "SpeciesCaptured", Target = 8 },
			{ Kind = "RunDistinctAnimals", Min = 7, Target = 1 },
			{ Kind = "RunDistance", Min = 3000, Target = 6 },
			{ Kind = "RunSurvival", Min = 90, Target = 1 },
			{ Kind = "CoinsEarned", Target = 105000 },
			{ Kind = "HabitatUpgrades", Target = 14 },
		},
		{
			{ Kind = "Explorations", Target = 232 },
			{ Kind = "SpeciesCaptured", Target = 9 },
			{ Kind = "RunSwaps", Min = 9, Target = 10 },
			{ Kind = "RunDistance", Min = 3500, Target = 10 },
			{ Kind = "VariantsDiscovered", Target = 6 },
			{ Kind = "CoinsEarned", Target = 165000 },
			{ Kind = "HabitatLevel", Species = "Tortoise", Target = 5 },
			{ Kind = "HabitatUpgrades", Target = 22 },
		},
		{
			{ Kind = "Explorations", Target = 358 },
			{ Kind = "SpeciesDiscovered", Target = 11 },
			{ Kind = "SpeciesCaptured", Target = 10 },
			{ Kind = "RunDistinctAnimals", Min = 8, Target = 1 },
			{ Kind = "RunDistance", Min = 4000, Target = 10 },
			{ Kind = "VariantsDiscovered", Target = 8 },
			{ Kind = "CoinsEarned", Target = 255000 },
			{ Kind = "HabitatUpgrades", Target = 30 },
			{ Kind = "BossDefeated", Target = 1 },
		},
	},
}
local EXPLORE_MIN = {
	Savanna = { 150, 200, 250, 250, 300 },
	Jungle = { 300, 300, 350, 350, 400 },
	Glacier = { 350, 350, 400, 400, 450 },
	Polar = { 400, 400, 450, 450, 500 },
	Antique = { 450, 450, 500, 500, 500 },
}
-- END V2 DATA

-- EXPLORATION VALIDE (retours v103, Jeu-2-Rodeo-IMPL-RETOURS3-EXPLORATIONS.md) : une course ne compte comme
-- exploration (objectif « Explorations », et « courses sans seconde chance ») que si elle atteint ce seuil (m), selon
-- l'ile de la course et le niveau courant de cette ile (ile terminee = seuil du niveau 5). Seuil croissant : pas de farm
-- de courses de 5 s ; Savane 1 tres bas (intro guidee). Copie de EXPLORE_MIN (bloc genere ci-dessus).
Tables.ExploreMinDistance = EXPLORE_MIN

-- Seuil (m) d'une exploration valide pour `islandId` au niveau `level` (1 a 5 ; au-dela, ou 99 = ile terminee : niveau 5).
-- Ile inconnue (outils, iles en sommeil) : 0 (aucun filtrage, comportement d'avant).
function Tables.minExploreDistance(islandId: string?, level: number?): number
	local row = islandId and EXPLORE_MIN[islandId] or nil
	if row == nil then
		return 0
	end
	local i = math.clamp(math.floor(tonumber(level) or 1), 1, #row)
	return row[i]
end

-- Une course de `distance` m compte-t-elle comme exploration (ile, niveau courant) ?
function Tables.countsAsExploration(islandId: string?, level: number?, distance: number?): boolean
	return type(distance) == "number"
		and distance == distance
		and distance >= Tables.minExploreDistance(islandId, level)
end

Tables.V2Names = {
	Savanna = { "Découverte", "Exploration", "Aventurier", "Expert", "Maître de la savane" },
	Jungle = Tables.JungleLevelNames,
	Glacier = Tables.LevelNames.Glacier,
	Polar = Tables.LevelNames.Polar,
	Antique = Tables.LevelNames.Antique,
}

-- Seuils d'une exploration pris en charge par les compteurs du profil (Profile.RUN_DISTANCES / RUN_SWAPS).
local function build25(id: string)
	local island = { Id = id, Levels = {} }
	for i, objectives in ipairs(V2_OBJECTIVES[id]) do
		local list = {}
		for _, o in ipairs(objectives) do
			local copy = {}
			for k, v in pairs(o) do
				copy[k] = v
			end
			table.insert(list, copy)
		end
		table.insert(island.Levels, { Id = i, Name = Tables.V2Names[id][i], Objectives = list })
	end
	-- les cibles d'especes restent atteignables si le catalogue modelise moins d'especes que la table (aucun effet aujourd'hui)
	return capIsland(island, true, false, Tables.modeledSpecies(id))
end

-- Table V2 d'une ile (copie neuve a chaque appel).
function Tables.buildV2(islandId: string)
	return V2_OBJECTIVES[islandId] and build25(islandId) or nil
end

Tables.Savanna = Tables.buildV2("Savanna")
Tables.Jungle = Tables.buildV2("Jungle")
Tables.Glacier = Tables.buildV2("Glacier")
Tables.Polar = Tables.buildV2("Polar")
Tables.Antique = Tables.buildV2("Antique")

-- Iles de progression dans l'ordre (Islands.Order) et leur table. Progress ne lit que ces deux champs.
-- Desert, Canyon violet et Neige (en sommeil) n'ont plus de table : hors de la chaine de progression.
Tables.Order = Islands.Order
Tables.Islands = {
	Savanna = Tables.Savanna,
	Jungle = Tables.Jungle,
	Glacier = Tables.Glacier,
	Polar = Tables.Polar,
	Antique = Tables.Antique,
}

return Tables
