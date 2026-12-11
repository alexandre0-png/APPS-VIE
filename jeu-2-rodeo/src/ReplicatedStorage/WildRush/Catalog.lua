--!strict
-- Catalogue complet des especes, iles de course 1 a 5 (donnees pures, sans Roblox API, testable sous Lune).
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

local Catalog = {}

-- Ordre des iles de course (progression) : 1 Savane, 2 Jungle, 3 Desert (canyon rouge), 4 Canyon violet, 5 Neige.
-- Sources : Jeu-2-Rodeo-PROPOSITION-JUNGLE-GAMEPLAY.md et ...-PROPOSITION-BIOMES.md (valeurs validees).
Catalog.Islands = { "Savanna", "Jungle", "Desert", "PurpleCanyon", "Snow" }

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
		CapacityLabel = "+3 % de pièces d'or pendant l'exploration",
		Speed = 38,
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
		CapacityLabel = "+10 % de vitesse latérale",
		Speed = 48,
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
		AngerTime = 16,
	},
	{
		Id = "Lion",
		DisplayName = "Lion",
		Island = "Savanna",
		Rarity = "Epic",
		CapacityId = "StartBoost",
		CapacityValue = 0.25,
		CapacityDuration = 4,
		CapacityLabel = "+25 % de vitesse pendant 4 s au départ",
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
		CapacityLabel = "Bond et sprint : +20 % de vitesse pendant 3 s",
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
		CapacityLabel = "Charge : casse 1 obstacle sur 2",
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
		CapacityLabel = "Bond et sprint : +35 % de vitesse pendant 4 s",
		Speed = 58,
		Capture = 5,
		ZooPerMin = 14,
		AngerTime = 10,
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
		CapacityLabel = "Bond et sprint : +30 % de vitesse pendant 3 s",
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
		CapacityLabel = "Charge : casse 1 obstacle sur 2",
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
		CapacityLabel = "Bond et sprint : +25 % de vitesse pendant 3 s",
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
		CapacityLabel = "+10 % de vitesse latérale",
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
	-- Ile 3 : Desert (canyon rouge)
	{
		Id = "Fennec",
		DisplayName = "Fennec",
		Island = "Desert",
		Rarity = "Common",
		CapacityId = "LateralSpeed",
		CapacityValue = 0.1,
		CapacityLabel = "+10 % de vitesse latérale",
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
		CapacityLabel = "+3 % de pièces d'or pendant l'exploration",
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
		CapacityLabel = "Charge : casse 1 obstacle sur 2",
		Speed = 50,
		Capture = 4,
		ZooPerMin = 8,
		AngerTime = 14,
	},
	-- Ile 4 : Canyon violet
	{
		Id = "Puma",
		DisplayName = "Puma",
		Island = "PurpleCanyon",
		Rarity = "Rare",
		CapacityId = "StartBoost",
		CapacityValue = 0.2,
		CapacityDuration = 3,
		CapacityLabel = "+20 % de vitesse pendant 3 s au départ",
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
	-- Ile 5 : Neige (distincte des Montagnes glacees)
	{
		Id = "SnowPanther",
		DisplayName = "Panthère des neiges",
		Island = "Snow",
		Rarity = "Epic",
		CapacityId = "LeapSprint",
		CapacityValue = 0.3,
		CapacityDuration = 3,
		CapacityLabel = "Bond et sprint : +30 % de vitesse pendant 3 s",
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
		CapacityLabel = "+3 % de pièces d'or pendant l'exploration",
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
		CapacityLabel = "+10 % de vitesse latérale",
		Speed = 42,
		Capture = 2,
		ZooPerMin = 2,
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
