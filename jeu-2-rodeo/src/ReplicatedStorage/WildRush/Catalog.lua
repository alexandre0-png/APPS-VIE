--!strict
-- Catalogue complet des especes de course (iles 1 a 5 + regions en sommeil) (donnees pures, sans Roblox API, testable sous Lune).
-- Source : obsidian-studio/Jeux/Jeu-2-Rodeo-CATALOGUE.md et ...-PROGRESSION.md (proposition a valider).
-- Cible : AnimalConfig doit LIRE ce module (aucune statistique dupliquee ailleurs).
-- Ids d'espece et d'ile alignes sur AnimalConfig (Buffalo, Savanna, Common...). Noms affiches en francais.
-- Champs par espece :
--   Id, DisplayName, Island (id d'ile), Rarity, CapacityId, CapacityValue (+ CapacityDuration en s si temporaire),
--   CapacityLabel, Speed (studs/s), Capture (1-5), ZooPerMin (pieces/min), AngerTime (s).

export type Species = {
	Id: string,
	DisplayName: string,
	Island: string,
	Rarity: string,
	CapacityId: string,
	CapacityValue: number,
	CapacityDuration: number?,
	CapacityLabel: string,
	Speed: number,
	Capture: number,
	ZooPerMin: number,
	AngerTime: number,
}

local Islands: any
if script and script.Parent then
	Islands = require((script.Parent :: any):WaitForChild("Islands"))
else
	Islands = require("./Islands")
end

local Catalog = {}

-- Zones de course actives (regions du Dex), dans l'ordre de progression (Islands) : Savane, Jungle, Montagnes glacees
-- (Glacier), Terrains polaires (Polar), Antique = Olympe (Olympus) + Grande Muraille (GreatWall). Le champ Island d'une
-- espece est sa region du Dex (une espece = une ile) ; Islands.ofZone donne son ile de progression.
-- Regions EN SOMMEIL (Desert, PurpleCanyon, Snow) : especes conservees (captures, habitats, montures), jamais tirees en course.
Catalog.Islands = Islands.allZones()
Catalog.DormantIslands = Islands.Dormant

-- Raretes : ordre de progression et repartition indicative des apparitions (somme = 1).
Catalog.Rarities = {
	Common = { Order = 1, Weight = 0.60, DisplayName = "Commun" },
	Uncommon = { Order = 2, Weight = 0.25, DisplayName = "Peu commun" },
	Rare = { Order = 3, Weight = 0.10, DisplayName = "Rare" },
	Epic = { Order = 4, Weight = 0.04, DisplayName = "Épique" },
	Legendary = { Order = 5, Weight = 0.01, DisplayName = "Légendaire" },
}

Catalog.Species = {
	-- Ile 1 : Savane
	{
		Id = "Buffalo",
		DisplayName = "Buffle africain",
		Island = "Savanna",
		Rarity = "Common",
		CapacityId = "CoinBonus",
		CapacityValue = 0.03,
		CapacityLabel = "+3 % de pièces en course",
		-- equilibrage v112 (T3 « le buffle est trop lent ») : vitesse MONTEE 38 -> 42 (monture de depart)
		Speed = 42,
		Capture = 2,
		ZooPerMin = 2,
		AngerTime = 12,
	},
	{
		Id = "Zebra",
		DisplayName = "Zèbre",
		Island = "Savanna",
		Rarity = "Common",
		CapacityId = "LateralSpeed",
		CapacityValue = 0.10,
		CapacityLabel = "+10 % de vitesse latérale",
		-- equilibrage v112 (T3 « le zebre est trop rapide ») : vitesse MONTEE 48 -> 36, nettement sous le buffle (42) ; il
		-- garde son atout (+10 % de vitesse laterale : plus agile, moins rapide)
		Speed = 36,
		Capture = 2,
		ZooPerMin = 2,
		AngerTime = 9,
	},
	{
		Id = "Giraffe",
		DisplayName = "Girafe",
		Island = "Savanna",
		Rarity = "Uncommon",
		CapacityId = "HighJump",
		CapacityValue = 1.3,
		CapacityLabel = "Saut amélioré (hauteur ×1,3)",
		Speed = 40,
		Capture = 3,
		ZooPerMin = 4,
		AngerTime = 13,
	},
	{
		Id = "Elephant",
		DisplayName = "Éléphant",
		Island = "Savanna",
		Rarity = "Rare",
		CapacityId = "BreakWood",
		CapacityValue = 0.5,
		CapacityLabel = "Casse 1 obstacle en bois sur 2",
		Speed = 30,
		Capture = 4,
		ZooPerMin = 8,
		AngerTime = 9, -- v98 S13 : l'elephant s'enerve VITE dans le jeu de reference (avant 16 s, la plus longue)
	},
	{
		Id = "Lion",
		DisplayName = "Lion",
		Island = "Savanna",
		Rarity = "Epic",
		CapacityId = "StartBoost",
		CapacityValue = 0.25,
		CapacityDuration = 4,
		CapacityLabel = "+25 % de vitesse pendant 4 s au départ",
		Speed = 52,
		Capture = 5,
		ZooPerMin = 14,
		AngerTime = 10,
	},
	{
		Id = "Ostrich",
		DisplayName = "Autruche",
		Island = "Savanna",
		Rarity = "Uncommon",
		CapacityId = "LeapSprint",
		CapacityValue = 0.20,
		CapacityDuration = 3,
		CapacityLabel = "Bond et sprint : +20 % de vitesse pendant 3 s",
		Speed = 50,
		Capture = 3,
		ZooPerMin = 4,
		AngerTime = 11,
	},
	{
		Id = "Vulture",
		DisplayName = "Vautour",
		Island = "Savanna",
		Rarity = "Rare",
		CapacityId = "WaterCrossing",
		CapacityValue = 1,
		CapacityLabel = "Traverse les rivières sans chute",
		Speed = 44,
		Capture = 4,
		ZooPerMin = 8,
		AngerTime = 14,
	},
	{
		Id = "Leopard",
		DisplayName = "Léopard",
		Island = "Savanna",
		Rarity = "Rare",
		CapacityId = "ChargeBreak",
		CapacityValue = 0.5,
		CapacityLabel = "Charge : casse 1 obstacle sur 2",
		Speed = 52,
		Capture = 4,
		ZooPerMin = 8,
		AngerTime = 9,
	},
	{
		Id = "Hyena",
		DisplayName = "Hyène",
		Island = "Savanna",
		Rarity = "Uncommon",
		CapacityId = "BreakObstacle",
		CapacityValue = 0.5,
		CapacityLabel = "Casse 1 obstacle sur 2",
		Speed = 40,
		Capture = 3,
		ZooPerMin = 4,
		AngerTime = 12,
	},
	{
		Id = "Cheetah",
		DisplayName = "Guépard",
		Island = "Savanna",
		Rarity = "Epic",
		CapacityId = "LeapSprint",
		CapacityValue = 0.35,
		CapacityDuration = 4,
		CapacityLabel = "Bond et sprint : +35 % de vitesse pendant 4 s",
		Speed = 58,
		Capture = 5,
		ZooPerMin = 14,
		AngerTime = 10,
	},
	-- Flamant rose (lot « animaux autres », modele v5 Approved) : lacs de la savane, traverse l'eau
	{
		Id = "Flamingo",
		DisplayName = "Flamant rose",
		Island = "Savanna",
		Rarity = "Rare",
		CapacityId = "WaterCrossing",
		CapacityValue = 1,
		CapacityLabel = "Traverse les rivières sans chute",
		Speed = 44,
		Capture = 4,
		ZooPerMin = 8,
		AngerTime = 13,
	},
	-- Ile 2 : Jungle
	{
		Id = "Gorilla",
		DisplayName = "Gorille",
		Island = "Jungle",
		Rarity = "Common",
		CapacityId = "BreakObstacle",
		CapacityValue = 0.5,
		CapacityLabel = "Casse 1 obstacle sur 2",
		Speed = 38,
		Capture = 2,
		ZooPerMin = 3,
		AngerTime = 14,
	},
	{
		Id = "Crocodile",
		DisplayName = "Crocodile",
		Island = "Jungle",
		Rarity = "Common",
		CapacityId = "WaterCrossing",
		CapacityValue = 1,
		CapacityLabel = "Traverse les rivières sans chute",
		Speed = 36,
		Capture = 2,
		ZooPerMin = 3,
		AngerTime = 13,
	},
	{
		Id = "Tiger",
		DisplayName = "Tigre",
		Island = "Jungle",
		Rarity = "Rare",
		CapacityId = "LeapSprint",
		CapacityValue = 0.30,
		CapacityDuration = 3,
		CapacityLabel = "Bond et sprint : +30 % de vitesse pendant 3 s",
		Speed = 55,
		Capture = 4,
		ZooPerMin = 9,
		AngerTime = 10,
	},
	{
		Id = "Rhino",
		DisplayName = "Rhinocéros",
		Island = "Jungle",
		Rarity = "Rare",
		CapacityId = "ChargeBreak",
		CapacityValue = 0.5,
		CapacityLabel = "Charge : casse 1 obstacle sur 2",
		Speed = 42,
		Capture = 4,
		ZooPerMin = 9,
		AngerTime = 15,
	},
	-- Ile 2 (suite) : Jungle, especes ajoutees (proposition Jungle, valeurs validees)
	{
		Id = "Hippo",
		DisplayName = "Hippopotame",
		Island = "Jungle",
		Rarity = "Uncommon",
		CapacityId = "WaterCrossing",
		CapacityValue = 1,
		CapacityLabel = "Traverse les rivières sans chute",
		Speed = 32,
		Capture = 3,
		ZooPerMin = 4,
		AngerTime = 15,
	},
	{
		Id = "Jaguar",
		DisplayName = "Jaguar",
		Island = "Jungle",
		Rarity = "Rare",
		CapacityId = "LeapSprint",
		CapacityValue = 0.25,
		CapacityDuration = 3,
		CapacityLabel = "Bond et sprint : +25 % de vitesse pendant 3 s",
		Speed = 50,
		Capture = 4,
		ZooPerMin = 8,
		AngerTime = 10,
	},
	{
		Id = "Parrot",
		DisplayName = "Perroquet",
		Island = "Jungle",
		Rarity = "Common",
		CapacityId = "LateralSpeed",
		CapacityValue = 0.1,
		CapacityLabel = "+10 % de vitesse latérale",
		Speed = 36,
		Capture = 2,
		ZooPerMin = 2,
		AngerTime = 13,
	},
	{
		Id = "Boar",
		DisplayName = "Sanglier",
		Island = "Jungle",
		Rarity = "Common",
		CapacityId = "BreakObstacle",
		CapacityValue = 0.5,
		CapacityLabel = "Casse 1 obstacle sur 2",
		Speed = 40,
		Capture = 2,
		ZooPerMin = 3,
		AngerTime = 12,
	},
	{
		Id = "Toucan",
		DisplayName = "Toucan",
		Island = "Jungle",
		Rarity = "Common",
		CapacityId = "HighJump",
		CapacityValue = 1.3,
		CapacityLabel = "Saut amélioré (hauteur ×1,3)",
		Speed = 36,
		Capture = 2,
		ZooPerMin = 3,
		AngerTime = 13,
	},
	{
		Id = "Anaconda",
		DisplayName = "Anaconda",
		Island = "Jungle",
		Rarity = "Rare",
		CapacityId = "WaterCrossing",
		CapacityValue = 1,
		CapacityLabel = "Traverse les rivières sans chute",
		Speed = 34,
		Capture = 4,
		ZooPerMin = 8,
		AngerTime = 14,
	},
	-- EN SOMMEIL (hors progression et hors pools de course ; donnees conservees : captures, habitats) : Desert (canyon rouge)
	{
		Id = "Fennec",
		DisplayName = "Fennec",
		Island = "Desert",
		Rarity = "Common",
		CapacityId = "LateralSpeed",
		CapacityValue = 0.1,
		CapacityLabel = "+10 % de vitesse latérale",
		Speed = 46,
		Capture = 2,
		ZooPerMin = 2,
		AngerTime = 10,
	},
	{
		Id = "Jackal",
		DisplayName = "Chacal",
		Island = "Desert",
		Rarity = "Common",
		CapacityId = "CoinBonus",
		CapacityValue = 0.03,
		CapacityLabel = "+3 % de pièces en course",
		Speed = 40,
		Capture = 2,
		ZooPerMin = 2,
		AngerTime = 10,
	},
	{
		Id = "Falcon",
		DisplayName = "Faucon",
		Island = "Desert",
		Rarity = "Uncommon",
		CapacityId = "HighJump",
		CapacityValue = 1.3,
		CapacityLabel = "Saut amélioré (hauteur ×1,3)",
		Speed = 44,
		Capture = 3,
		ZooPerMin = 4,
		AngerTime = 13,
	},
	{
		Id = "Oryx",
		DisplayName = "Oryx",
		Island = "Desert",
		Rarity = "Rare",
		CapacityId = "ChargeBreak",
		CapacityValue = 0.5,
		CapacityLabel = "Charge : casse 1 obstacle sur 2",
		Speed = 50,
		Capture = 4,
		ZooPerMin = 8,
		AngerTime = 14,
	},
	-- EN SOMMEIL : Canyon violet
	{
		Id = "Puma",
		DisplayName = "Puma",
		Island = "PurpleCanyon",
		Rarity = "Rare",
		CapacityId = "StartBoost",
		CapacityValue = 0.2,
		CapacityDuration = 3,
		CapacityLabel = "+20 % de vitesse pendant 3 s au départ",
		Speed = 52,
		Capture = 4,
		ZooPerMin = 8,
		AngerTime = 9,
	},
	{
		Id = "Bat",
		DisplayName = "Chauve-souris",
		Island = "PurpleCanyon",
		Rarity = "Uncommon",
		CapacityId = "HighJump",
		CapacityValue = 1.3,
		CapacityLabel = "Saut amélioré (hauteur ×1,3)",
		Speed = 38,
		Capture = 3,
		ZooPerMin = 4,
		AngerTime = 12,
	},
	{
		Id = "Monitor",
		DisplayName = "Varan",
		Island = "PurpleCanyon",
		Rarity = "Rare",
		CapacityId = "BreakObstacle",
		CapacityValue = 0.5,
		CapacityLabel = "Casse 1 obstacle sur 2",
		Speed = 34,
		Capture = 4,
		ZooPerMin = 8,
		AngerTime = 15,
	},
	-- EN SOMMEIL : Montagnes enneigees (distinctes des Montagnes glacees)
	{
		Id = "SnowPanther",
		DisplayName = "Panthère des neiges",
		Island = "Snow",
		Rarity = "Epic",
		CapacityId = "LeapSprint",
		CapacityValue = 0.3,
		CapacityDuration = 3,
		CapacityLabel = "Bond et sprint : +30 % de vitesse pendant 3 s",
		Speed = 52,
		Capture = 5,
		ZooPerMin = 12,
		AngerTime = 10,
	},
	{
		Id = "Mouflon",
		DisplayName = "Mouflon",
		Island = "Snow",
		Rarity = "Uncommon",
		CapacityId = "HighJump",
		CapacityValue = 1.3,
		CapacityLabel = "Saut amélioré (hauteur ×1,3)",
		Speed = 40,
		Capture = 3,
		ZooPerMin = 4,
		AngerTime = 13,
	},
	{
		Id = "Marmot",
		DisplayName = "Marmotte",
		Island = "Snow",
		Rarity = "Common",
		CapacityId = "CoinBonus",
		CapacityValue = 0.03,
		CapacityLabel = "+3 % de pièces en course",
		Speed = 36,
		Capture = 2,
		ZooPerMin = 2,
		AngerTime = 9,
	},
	{
		Id = "Ptarmigan",
		DisplayName = "Lagopède alpin",
		Island = "Snow",
		Rarity = "Common",
		CapacityId = "LateralSpeed",
		CapacityValue = 0.1,
		CapacityLabel = "+10 % de vitesse latérale",
		Speed = 42,
		Capture = 2,
		ZooPerMin = 2,
		AngerTime = 11,
	},
	-- Ile 3 : Montagnes glacees (Glacier, 9 especes originelles du catalogue V5 ; l'Aigle passe Epique, boss final)
	{
		Id = "Goat",
		DisplayName = "Chèvre des montagnes",
		Island = "Glacier",
		Rarity = "Common",
		CapacityId = "HighJump",
		CapacityValue = 1.3,
		CapacityLabel = "Saut amélioré (hauteur ×1,3)",
		Speed = 40,
		Capture = 2,
		ZooPerMin = 2,
		AngerTime = 11,
	},
	{
		Id = "Llama",
		DisplayName = "Lama",
		Island = "Glacier",
		Rarity = "Common",
		CapacityId = "CoinBonus",
		CapacityValue = 0.03,
		CapacityLabel = "+3 % de pièces en course",
		Speed = 38,
		Capture = 2,
		ZooPerMin = 2,
		AngerTime = 13,
	},
	{
		Id = "Fox",
		DisplayName = "Renard roux",
		Island = "Glacier",
		Rarity = "Common",
		CapacityId = "LateralSpeed",
		CapacityValue = 0.1,
		CapacityLabel = "+10 % de vitesse latérale",
		Speed = 46,
		Capture = 2,
		ZooPerMin = 2,
		AngerTime = 10,
	},
	{
		Id = "Wolf",
		DisplayName = "Loup gris",
		Island = "Glacier",
		Rarity = "Uncommon",
		CapacityId = "LeapSprint",
		CapacityValue = 0.2,
		CapacityDuration = 3,
		CapacityLabel = "Bond et sprint : +20 % de vitesse pendant 3 s",
		Speed = 50,
		Capture = 3,
		ZooPerMin = 4,
		AngerTime = 10,
	},
	{
		Id = "Yak",
		DisplayName = "Yak",
		Island = "Glacier",
		Rarity = "Uncommon",
		CapacityId = "BreakObstacle",
		CapacityValue = 0.5,
		CapacityLabel = "Casse 1 obstacle sur 2",
		Speed = 36,
		Capture = 3,
		ZooPerMin = 4,
		AngerTime = 15,
	},
	{
		Id = "Moose",
		DisplayName = "Élan",
		Island = "Glacier",
		Rarity = "Uncommon",
		CapacityId = "ChargeBreak",
		CapacityValue = 0.5,
		CapacityLabel = "Charge : casse 1 obstacle sur 2",
		Speed = 42,
		Capture = 3,
		ZooPerMin = 4,
		AngerTime = 14,
	},
	-- Bison (lot « animaux autres », modele v5 Approved) : plaines d'altitude des Montagnes glacees
	{
		Id = "Bison",
		DisplayName = "Bison",
		Island = "Glacier",
		Rarity = "Uncommon",
		CapacityId = "ChargeBreak",
		CapacityValue = 0.5,
		CapacityLabel = "Charge : casse 1 obstacle sur 2",
		Speed = 40,
		Capture = 3,
		ZooPerMin = 4,
		AngerTime = 13,
	},
	{
		Id = "Bear",
		DisplayName = "Ours brun",
		Island = "Glacier",
		Rarity = "Rare",
		CapacityId = "BreakWood",
		CapacityValue = 0.5,
		CapacityLabel = "Casse 1 obstacle en bois sur 2",
		Speed = 38,
		Capture = 4,
		ZooPerMin = 8,
		AngerTime = 15,
	},
	{
		Id = "Lynx",
		DisplayName = "Lynx boréal",
		Island = "Glacier",
		Rarity = "Rare",
		CapacityId = "LeapSprint",
		CapacityValue = 0.25,
		CapacityDuration = 3,
		CapacityLabel = "Bond et sprint : +25 % de vitesse pendant 3 s",
		Speed = 52,
		Capture = 4,
		ZooPerMin = 8,
		AngerTime = 9,
	},
	{
		Id = "Eagle",
		DisplayName = "Aigle royal",
		Island = "Glacier",
		Rarity = "Epic",
		CapacityId = "HighJump",
		CapacityValue = 1.5,
		CapacityLabel = "Saut amélioré (hauteur ×1,5)",
		Speed = 50,
		Capture = 5,
		ZooPerMin = 12,
		AngerTime = 12,
	},
	-- Ile 4 : Terrains polaires (Polar, 10 especes originelles du catalogue V5)
	{
		Id = "Seal",
		DisplayName = "Phoque",
		Island = "Polar",
		Rarity = "Common",
		CapacityId = "WaterCrossing",
		CapacityValue = 1,
		CapacityLabel = "Traverse les rivières sans chute",
		Speed = 34,
		Capture = 2,
		ZooPerMin = 2,
		AngerTime = 13,
	},
	{
		Id = "ArcticFox",
		DisplayName = "Renard arctique",
		Island = "Polar",
		Rarity = "Common",
		CapacityId = "LateralSpeed",
		CapacityValue = 0.1,
		CapacityLabel = "+10 % de vitesse latérale",
		Speed = 46,
		Capture = 2,
		ZooPerMin = 2,
		AngerTime = 10,
	},
	{
		Id = "Reindeer",
		DisplayName = "Renne",
		Island = "Polar",
		Rarity = "Common",
		CapacityId = "CoinBonus",
		CapacityValue = 0.03,
		CapacityLabel = "+3 % de pièces en course",
		Speed = 44,
		Capture = 2,
		ZooPerMin = 3,
		AngerTime = 12,
	},
	{
		Id = "Hare",
		DisplayName = "Lièvre arctique",
		Island = "Polar",
		Rarity = "Common",
		CapacityId = "HighJump",
		CapacityValue = 1.3,
		CapacityLabel = "Saut amélioré (hauteur ×1,3)",
		Speed = 44,
		Capture = 2,
		ZooPerMin = 2,
		AngerTime = 9,
	},
	{
		Id = "KingPenguin",
		DisplayName = "Manchot royal",
		Island = "Polar",
		Rarity = "Uncommon",
		CapacityId = "WaterCrossing",
		CapacityValue = 1,
		CapacityLabel = "Traverse les rivières sans chute",
		Speed = 32,
		Capture = 3,
		ZooPerMin = 4,
		AngerTime = 14,
	},
	{
		Id = "Walrus",
		DisplayName = "Morse",
		Island = "Polar",
		Rarity = "Uncommon",
		CapacityId = "BreakObstacle",
		CapacityValue = 0.5,
		CapacityLabel = "Casse 1 obstacle sur 2",
		Speed = 32,
		Capture = 3,
		ZooPerMin = 4,
		AngerTime = 15,
	},
	{
		Id = "MuskOx",
		DisplayName = "Bœuf musqué",
		Island = "Polar",
		Rarity = "Uncommon",
		CapacityId = "ChargeBreak",
		CapacityValue = 0.5,
		CapacityLabel = "Charge : casse 1 obstacle sur 2",
		Speed = 38,
		Capture = 3,
		ZooPerMin = 4,
		AngerTime = 14,
	},
	{
		Id = "EmperorPenguin",
		DisplayName = "Pingouin empereur",
		Island = "Polar",
		Rarity = "Rare",
		CapacityId = "WaterCrossing",
		CapacityValue = 1,
		CapacityLabel = "Traverse les rivières sans chute",
		Speed = 34,
		Capture = 4,
		ZooPerMin = 8,
		AngerTime = 14,
	},
	{
		Id = "SnowOwl",
		DisplayName = "Harfang des neiges",
		Island = "Polar",
		Rarity = "Rare",
		CapacityId = "HighJump",
		CapacityValue = 1.4,
		CapacityLabel = "Saut amélioré (hauteur ×1,4)",
		Speed = 44,
		Capture = 4,
		ZooPerMin = 8,
		AngerTime = 12,
	},
	{
		Id = "PolarBear",
		DisplayName = "Ours polaire",
		Island = "Polar",
		Rarity = "Epic",
		CapacityId = "BreakObstacle",
		CapacityValue = 0.6,
		CapacityLabel = "Casse 3 obstacles sur 5",
		Speed = 42,
		Capture = 5,
		ZooPerMin = 12,
		AngerTime = 15,
	},
	-- Ile 5 : Antique, region Olympe (4 especes de l'image fournie par l'utilisateur)
	{
		Id = "Deer",
		DisplayName = "Biche",
		Island = "Olympus",
		Rarity = "Common",
		CapacityId = "LateralSpeed",
		CapacityValue = 0.1,
		CapacityLabel = "+10 % de vitesse latérale",
		Speed = 46,
		Capture = 2,
		ZooPerMin = 2,
		AngerTime = 10,
	},
	{
		Id = "Tortoise",
		DisplayName = "Tortue",
		Island = "Olympus",
		Rarity = "Uncommon",
		CapacityId = "WaterCrossing",
		CapacityValue = 1,
		CapacityLabel = "Traverse les rivières sans chute",
		Speed = 30,
		Capture = 3,
		ZooPerMin = 4,
		AngerTime = 16,
	},
	{
		Id = "Minotaur",
		DisplayName = "Minotaure",
		Island = "Olympus",
		Rarity = "Epic",
		CapacityId = "ChargeBreak",
		CapacityValue = 0.6,
		CapacityLabel = "Charge : casse 3 obstacles sur 5",
		Speed = 46,
		Capture = 5,
		ZooPerMin = 12,
		AngerTime = 12,
	},
	{
		Id = "Hydra",
		DisplayName = "Hydre",
		Island = "Olympus",
		Rarity = "Legendary",
		CapacityId = "StartBoost",
		CapacityValue = 0.3,
		CapacityDuration = 4,
		CapacityLabel = "+30 % de vitesse pendant 4 s au départ",
		Speed = 54,
		Capture = 5,
		ZooPerMin = 14,
		AngerTime = 12,
	},
	-- Ile 5 : Antique, region Grande Muraille (8 especes de l'image fournie par l'utilisateur)
	{
		Id = "Horse",
		DisplayName = "Cheval",
		Island = "GreatWall",
		Rarity = "Common",
		CapacityId = "LeapSprint",
		CapacityValue = 0.15,
		CapacityDuration = 3,
		CapacityLabel = "Bond et sprint : +15 % de vitesse pendant 3 s",
		Speed = 50,
		Capture = 2,
		ZooPerMin = 3,
		AngerTime = 11,
	},
	-- Chameau (lot « animaux autres », modele v5 Approved) : caravanes de la route de la soie, Grande Muraille
	{
		Id = "Camel",
		DisplayName = "Chameau",
		Island = "GreatWall",
		Rarity = "Common",
		CapacityId = "CoinBonus",
		CapacityValue = 0.03,
		CapacityLabel = "+3 % de pièces en course",
		Speed = 40,
		Capture = 2,
		ZooPerMin = 3,
		AngerTime = 13,
	},
	{
		Id = "Monkey",
		DisplayName = "Singe doré",
		Island = "GreatWall",
		Rarity = "Common",
		CapacityId = "HighJump",
		CapacityValue = 1.3,
		CapacityLabel = "Saut amélioré (hauteur ×1,3)",
		Speed = 40,
		Capture = 2,
		ZooPerMin = 2,
		AngerTime = 12,
	},
	{
		Id = "Rooster",
		DisplayName = "Coq",
		Island = "GreatWall",
		Rarity = "Common",
		CapacityId = "CoinBonus",
		CapacityValue = 0.03,
		CapacityLabel = "+3 % de pièces en course",
		Speed = 36,
		Capture = 2,
		ZooPerMin = 2,
		AngerTime = 9,
	},
	{
		Id = "Crane",
		DisplayName = "Grue",
		Island = "GreatWall",
		Rarity = "Uncommon",
		CapacityId = "HighJump",
		CapacityValue = 1.3,
		CapacityLabel = "Saut amélioré (hauteur ×1,3)",
		Speed = 42,
		Capture = 3,
		ZooPerMin = 4,
		AngerTime = 12,
	},
	{
		Id = "Pangolin",
		DisplayName = "Pangolin",
		Island = "GreatWall",
		Rarity = "Uncommon",
		CapacityId = "BreakObstacle",
		CapacityValue = 0.5,
		CapacityLabel = "Casse 1 obstacle sur 2",
		Speed = 34,
		Capture = 3,
		ZooPerMin = 4,
		AngerTime = 14,
	},
	{
		Id = "Panda",
		DisplayName = "Panda géant",
		Island = "GreatWall",
		Rarity = "Rare",
		CapacityId = "BreakWood",
		CapacityValue = 0.5,
		CapacityLabel = "Casse 1 obstacle en bois sur 2",
		Speed = 34,
		Capture = 4,
		ZooPerMin = 8,
		AngerTime = 16,
	},
	{
		Id = "Kirin",
		DisplayName = "Kirin",
		Island = "GreatWall",
		Rarity = "Epic",
		CapacityId = "LeapSprint",
		CapacityValue = 0.35,
		CapacityDuration = 4,
		CapacityLabel = "Bond et sprint : +35 % de vitesse pendant 4 s",
		Speed = 56,
		Capture = 5,
		ZooPerMin = 13,
		AngerTime = 10,
	},
	{
		Id = "ChineseDragon",
		DisplayName = "Dragon chinois",
		Island = "GreatWall",
		Rarity = "Legendary",
		CapacityId = "LeapSprint",
		CapacityValue = 0.4,
		CapacityDuration = 4,
		CapacityLabel = "Bond et sprint : +40 % de vitesse pendant 4 s",
		Speed = 58,
		Capture = 5,
		ZooPerMin = 14,
		AngerTime = 11,
	},
}

local byId: { [string]: Species } = {}
for _, s in ipairs(Catalog.Species) do
	byId[s.Id] = s
end

-- Espece par id (nil si inconnue).
function Catalog.get(speciesId: string): Species?
	return byId[speciesId]
end

-- Especes d'une ile, dans l'ordre de declaration (liste vide si ile inconnue).
function Catalog.byIsland(islandId: string): { Species }
	local out = {}
	for _, s in ipairs(Catalog.Species) do
		if s.Island == islandId then
			table.insert(out, s)
		end
	end
	return out
end

local function positive(v: any): boolean
	return type(v) == "number" and v == v and v > 0 and v < math.huge
end

-- Valide les donnees. Renvoie la liste des erreurs (vide = valide).
function Catalog.validate(): { string }
	local errors = {}
	local seen: { [string]: boolean } = {}
	local islands: { [string]: boolean } = {}
	for _, i in ipairs(Catalog.Islands) do
		islands[i] = true
	end
	for _, i in ipairs(Catalog.DormantIslands) do
		islands[i] = true
	end
	for idx, s in ipairs(Catalog.Species) do
		local tag = "#" .. idx .. " " .. tostring(s.Id)
		if type(s.Id) ~= "string" or s.Id == "" then
			table.insert(errors, tag .. " : id manquant")
		elseif seen[s.Id] then
			table.insert(errors, tag .. " : id en double")
		else
			seen[s.Id] = true
		end
		if type(s.DisplayName) ~= "string" or s.DisplayName == "" then
			table.insert(errors, tag .. " : nom affiche manquant")
		end
		if not islands[s.Island] then
			table.insert(errors, tag .. " : ile inconnue " .. tostring(s.Island))
		end
		if Catalog.Rarities[s.Rarity] == nil then
			table.insert(errors, tag .. " : rarete inconnue " .. tostring(s.Rarity))
		end
		if type(s.CapacityId) ~= "string" or s.CapacityId == "" then
			table.insert(errors, tag .. " : capacite manquante")
		end
		if type(s.CapacityLabel) ~= "string" or s.CapacityLabel == "" then
			table.insert(errors, tag .. " : libelle de capacite manquant")
		end
		for _, field in ipairs({ "CapacityValue", "Speed", "ZooPerMin", "AngerTime" }) do
			if not positive((s :: any)[field]) then
				table.insert(errors, tag .. " : " .. field .. " doit etre un nombre positif")
			end
		end
		if s.CapacityDuration ~= nil and not positive(s.CapacityDuration) then
			table.insert(errors, tag .. " : CapacityDuration doit etre positif")
		end
		local c = s.Capture
		if type(c) ~= "number" or c < 1 or c > 5 or c % 1 ~= 0 then
			table.insert(errors, tag .. " : Capture doit etre un entier de 1 a 5")
		end
	end
	local total = 0
	for name, r in pairs(Catalog.Rarities) do
		if not positive(r.Weight) then
			table.insert(errors, "rarete " .. name .. " : poids invalide")
		else
			total += r.Weight
		end
	end
	if math.abs(total - 1) > 1e-6 then
		table.insert(errors, "somme des poids de rarete != 1")
	end
	return errors
end

return Catalog
