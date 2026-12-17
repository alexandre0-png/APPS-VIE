-- Variants : variantes (skins) de chaque espece, avec nom propre et rarete, et leurs regles d'apparition (logique PURE).
-- Une variante = { Id = "Buffalo_Dore", Species, Key, Name, Rarity, Colors = { Main, Dark, Light } }.
-- Le serveur tire la variante de chaque animal sauvage (Variants.pick) ; le client n'affiche que ce que le serveur decide.

local Variants = {}

local LIGHT = { 235, 225, 200 }
local DATA = {
	Buffalo = {
		{ "Base", "Buffle africain", "Common", { 105, 78, 55 }, { 40, 30, 25 } },
		{ "Cendre", "Buffle des Cendres", "Uncommon", { 120, 120, 125 }, { 55, 55, 60 } },
		{ "Roux", "Buffle Roux", "Uncommon", { 160, 85, 45 }, { 70, 35, 20 } },
		{ "Dore", "Buffle Doré", "Rare", { 226, 176, 48 }, { 255, 224, 110 } }, -- or franc + cornes or clair, eclat (VariantPalette.Glow)
		{ "Nocturne", "Buffle Nocturne", "Rare", { 45, 55, 95 }, { 20, 25, 50 } },
		{ "Sable", "Buffle de Sable", "Rare", { 215, 190, 140 }, { 150, 120, 80 } },
		{ "Braise", "Buffle Braise", "Epic", { 215, 70, 35 }, { 255, 160, 40 } },
		{ "Givre", "Buffle Givré", "Epic", { 190, 225, 245 }, { 110, 160, 210 } },
		{ "Soleil", "Buffle Soleil", "Legendary", { 255, 205, 60 }, { 255, 250, 200 } },
	},
	Zebra = {
		{ "Base", "Zèbre des plaines", "Common", { 235, 235, 225 }, { 35, 32, 30 } },
		{ "Brun", "Zèbre Brun", "Uncommon", { 190, 165, 130 }, { 70, 50, 35 } },
		{ "Gris", "Zèbre Gris", "Uncommon", { 185, 190, 195 }, { 60, 65, 75 } },
		{ "Royal", "Zèbre Royal", "Rare", { 235, 225, 245 }, { 100, 50, 150 } },
		{ "Menthe", "Zèbre Menthe", "Rare", { 220, 245, 230 }, { 40, 140, 100 } },
		{ "Corail", "Zèbre Corail", "Rare", { 250, 225, 215 }, { 220, 90, 80 } },
		{ "Electrique", "Zèbre Électrique", "Epic", { 40, 45, 60 }, { 70, 230, 240 } },
		{ "Aurore", "Zèbre Aurore", "Epic", { 255, 215, 190 }, { 240, 90, 140 } },
		{ "Prisme", "Zèbre Prisme", "Legendary", { 250, 250, 255 }, { 200, 70, 230 } },
	},
	Elephant = {
		{ "Base", "Éléphant de savane", "Common", { 115, 115, 115 }, { 70, 70, 70 } },
		{ "Sable", "Éléphant des Dunes", "Uncommon", { 185, 165, 125 }, { 120, 100, 70 } },
		{ "Ardoise", "Éléphant Ardoise", "Uncommon", { 85, 95, 110 }, { 45, 50, 60 } },
		{ "Rose", "Éléphant Rosé", "Rare", { 235, 170, 185 }, { 190, 100, 125 } },
		{ "Foret", "Éléphant des Mousses", "Rare", { 95, 140, 95 }, { 50, 85, 55 } },
		{ "Cuivre", "Éléphant Cuivré", "Rare", { 190, 110, 60 }, { 120, 65, 35 } },
		{ "Glace", "Éléphant Glacial", "Epic", { 200, 235, 250 }, { 120, 175, 215 } },
		{ "Obsidienne", "Éléphant Obsidienne", "Epic", { 40, 38, 48 }, { 130, 70, 200 } },
		{ "Ancien", "Éléphant Ancien", "Legendary", { 235, 225, 200 }, { 235, 185, 60 } },
	},
	Giraffe = {
		{ "Base", "Girafe masaï", "Common", { 210, 155, 65 }, { 110, 65, 30 } },
		{ "Caramel", "Girafe Caramel", "Uncommon", { 200, 130, 60 }, { 120, 70, 30 } },
		{ "Creme", "Girafe Crème", "Uncommon", { 240, 220, 175 }, { 190, 150, 100 } },
		{ "Safran", "Girafe Safran", "Rare", { 245, 185, 40 }, { 190, 90, 25 } },
		{ "Cacao", "Girafe Cacao", "Rare", { 120, 80, 55 }, { 60, 35, 22 } },
		{ "Rose", "Girafe Thé Rose", "Rare", { 240, 190, 200 }, { 180, 100, 120 } },
		{ "Lune", "Girafe Lune", "Epic", { 215, 220, 245 }, { 100, 110, 190 } },
		{ "Feu", "Girafe Feu", "Epic", { 240, 120, 40 }, { 190, 40, 25 } },
		{ "Celeste", "Girafe Céleste", "Legendary", { 170, 220, 255 }, { 255, 240, 160 } },
	},
	Gorilla = {
		{ "Base", "Gorille des montagnes", "Common", { 60, 60, 65 }, { 30, 30, 34 } },
		{ "Argent", "Gorille Dos-argent", "Uncommon", { 110, 110, 118 }, { 190, 190, 200 } },
		{ "Brun", "Gorille Brun", "Uncommon", { 95, 65, 45 }, { 55, 35, 22 } },
		{ "Roux", "Gorille Roux", "Rare", { 175, 95, 45 }, { 100, 50, 22 } },
		{ "Mousse", "Gorille des Mousses", "Rare", { 70, 105, 70 }, { 40, 65, 40 } },
		{ "Cendre", "Gorille Cendré", "Rare", { 150, 150, 150 }, { 80, 80, 85 } },
		{ "Neon", "Gorille Néon", "Epic", { 40, 40, 50 }, { 80, 240, 120 } },
		{ "Magma", "Gorille Magma", "Epic", { 55, 40, 40 }, { 250, 110, 30 } },
		{ "Spectral", "Gorille Spectral", "Legendary", { 190, 215, 235 }, { 255, 255, 255 } },
	},
	Crocodile = {
		{ "Base", "Crocodile du Nil", "Common", { 70, 110, 60 }, { 40, 70, 38 } },
		{ "Olive", "Crocodile Olive", "Uncommon", { 110, 120, 55 }, { 70, 80, 35 } },
		{ "Brun", "Crocodile Brun", "Uncommon", { 110, 85, 55 }, { 70, 50, 30 } },
		{ "Albinos", "Crocodile Albinos", "Rare", { 245, 235, 215 }, { 225, 190, 175 } },
		{ "Marais", "Crocodile des Marais", "Rare", { 50, 85, 75 }, { 25, 50, 45 } },
		{ "Rubis", "Crocodile Rubis", "Rare", { 170, 45, 55 }, { 110, 25, 35 } },
		{ "Saphir", "Crocodile Saphir", "Epic", { 40, 85, 190 }, { 110, 170, 255 } },
		{ "Toxique", "Crocodile Toxique", "Epic", { 120, 200, 50 }, { 60, 120, 30 } },
		{ "Couronne", "Crocodile Couronné", "Legendary", { 210, 170, 60 }, { 245, 225, 130 } },
	},
	Ostrich = {
		{ "Base", "Autruche", "Common", { 150, 120, 85 }, { 90, 70, 50 } },
	},
	Vulture = {
		{ "Base", "Vautour", "Common", { 95, 75, 60 }, { 55, 40, 32 } },
	},
	Leopard = {
		{ "Base", "Léopard", "Common", { 200, 160, 80 }, { 110, 80, 40 } },
	},
	Hyena = {
		{ "Base", "Hyène", "Common", { 150, 125, 95 }, { 85, 70, 55 } },
	},
	Cheetah = {
		{ "Base", "Guépard", "Common", { 215, 175, 95 }, { 120, 95, 50 } },
	},
	Flamingo = {
		{ "Base", "Flamant rose", "Common", { 240, 140, 170 }, { 200, 90, 125 } },
	},
	Bison = {
		{ "Base", "Bison", "Common", { 110, 75, 48 }, { 60, 40, 26 } },
	},
	Camel = {
		{ "Base", "Chameau", "Common", { 205, 160, 100 }, { 150, 110, 65 } },
	},
	Hippo = {
		{ "Base", "Hippopotame", "Common", { 120, 120, 135 }, { 70, 70, 82 } },
	},
	Jaguar = {
		{ "Base", "Jaguar", "Common", { 190, 150, 70 }, { 40, 32, 24 } },
	},
	Parrot = {
		{ "Base", "Perroquet", "Common", { 60, 170, 80 }, { 200, 50, 45 } },
	},
	Boar = {
		{ "Base", "Sanglier", "Common", { 90, 70, 55 }, { 45, 35, 28 } },
	},
	Toucan = {
		{ "Base", "Toucan", "Common", { 30, 30, 30 }, { 240, 150, 40 } },
	},
	Anaconda = {
		{ "Base", "Anaconda", "Common", { 70, 110, 50 }, { 35, 60, 28 } },
	},
	Fennec = {
		{ "Base", "Fennec", "Common", { 225, 190, 130 }, { 150, 115, 75 } },
	},
	Jackal = {
		{ "Base", "Chacal", "Common", { 170, 130, 90 }, { 95, 70, 48 } },
	},
	Falcon = {
		{ "Base", "Faucon", "Common", { 120, 95, 70 }, { 65, 48, 35 } },
	},
	Oryx = {
		{ "Base", "Oryx", "Common", { 235, 225, 205 }, { 50, 45, 42 } },
	},
	Puma = {
		{ "Base", "Puma", "Common", { 170, 120, 90 }, { 105, 70, 50 } },
	},
	Bat = {
		{ "Base", "Chauve-souris", "Common", { 110, 70, 150 }, { 60, 35, 90 } },
	},
	Monitor = {
		{ "Base", "Varan", "Common", { 120, 140, 90 }, { 70, 85, 52 } },
	},
	SnowPanther = {
		{ "Base", "Panthère des neiges", "Common", { 200, 205, 215 }, { 80, 85, 100 } },
	},
	Mouflon = {
		{ "Base", "Mouflon", "Common", { 150, 110, 80 }, { 90, 62, 42 } },
	},
	Marmot = {
		{ "Base", "Marmotte", "Common", { 150, 115, 80 }, { 90, 66, 45 } },
	},
	Ptarmigan = {
		{ "Base", "Lagopède alpin", "Common", { 235, 235, 240 }, { 130, 130, 140 } },
	},
	Goat = {
		{ "Base", "Chèvre des montagnes", "Common", { 200, 190, 170 }, { 110, 104, 93 } },
	},
	Llama = {
		{ "Base", "Lama", "Common", { 225, 210, 180 }, { 123, 115, 99 } },
	},
	Fox = {
		{ "Base", "Renard roux", "Common", { 200, 100, 45 }, { 110, 55, 24 } },
	},
	Wolf = {
		{ "Base", "Loup gris", "Common", { 130, 130, 135 }, { 71, 71, 74 } },
	},
	Yak = {
		{ "Base", "Yak", "Common", { 70, 55, 45 }, { 38, 30, 24 } },
	},
	Moose = {
		{ "Base", "Élan", "Common", { 95, 70, 50 }, { 52, 38, 27 } },
	},
	Bear = {
		{ "Base", "Ours brun", "Common", { 100, 70, 45 }, { 55, 38, 24 } },
	},
	Lynx = {
		{ "Base", "Lynx boréal", "Common", { 190, 160, 120 }, { 104, 88, 66 } },
	},
	Eagle = {
		{ "Base", "Aigle royal", "Common", { 90, 65, 40 }, { 49, 35, 22 } },
	},
	Seal = {
		{ "Base", "Phoque", "Common", { 140, 140, 150 }, { 77, 77, 82 } },
	},
	ArcticFox = {
		{ "Base", "Renard arctique", "Common", { 240, 240, 245 }, { 132, 132, 134 } },
	},
	Reindeer = {
		{ "Base", "Renne", "Common", { 130, 100, 75 }, { 71, 55, 41 } },
	},
	Hare = {
		{ "Base", "Lièvre arctique", "Common", { 235, 235, 240 }, { 129, 129, 132 } },
	},
	KingPenguin = {
		{ "Base", "Manchot royal", "Common", { 40, 40, 50 }, { 22, 22, 27 } },
	},
	Walrus = {
		{ "Base", "Morse", "Common", { 140, 100, 80 }, { 77, 55, 44 } },
	},
	MuskOx = {
		{ "Base", "Bœuf musqué", "Common", { 80, 60, 45 }, { 44, 33, 24 } },
	},
	EmperorPenguin = {
		{ "Base", "Pingouin empereur", "Common", { 35, 35, 45 }, { 19, 19, 24 } },
	},
	SnowOwl = {
		{ "Base", "Harfang des neiges", "Common", { 245, 245, 240 }, { 134, 134, 132 } },
	},
	PolarBear = {
		{ "Base", "Ours polaire", "Common", { 240, 238, 228 }, { 132, 130, 125 } },
	},
	Deer = {
		{ "Base", "Biche", "Common", { 170, 120, 80 }, { 93, 66, 44 } },
	},
	Tortoise = {
		{ "Base", "Tortue", "Common", { 110, 120, 70 }, { 60, 66, 38 } },
	},
	Minotaur = {
		{ "Base", "Minotaure", "Common", { 110, 70, 45 }, { 60, 38, 24 } },
	},
	Hydra = {
		{ "Base", "Hydre", "Common", { 60, 120, 90 }, { 33, 66, 49 } },
	},
	Horse = {
		{ "Base", "Cheval", "Common", { 120, 80, 50 }, { 66, 44, 27 } },
	},
	Monkey = {
		{ "Base", "Singe doré", "Common", { 200, 140, 60 }, { 110, 77, 33 } },
	},
	Rooster = {
		{ "Base", "Coq", "Common", { 200, 70, 40 }, { 110, 38, 22 } },
	},
	Crane = {
		{ "Base", "Grue", "Common", { 240, 240, 235 }, { 132, 132, 129 } },
	},
	Pangolin = {
		{ "Base", "Pangolin", "Common", { 150, 110, 70 }, { 82, 60, 38 } },
	},
	Panda = {
		{ "Base", "Panda géant", "Common", { 240, 240, 235 }, { 132, 132, 129 } },
	},
	Kirin = {
		{ "Base", "Kirin", "Common", { 230, 190, 90 }, { 126, 104, 49 } },
	},
	ChineseDragon = {
		{ "Base", "Dragon chinois", "Common", { 200, 40, 40 }, { 110, 22, 22 } },
	},
	Lion = {
		{ "Base", "Lion de savane", "Common", { 215, 165, 65 }, { 120, 90, 40 } },
		{ "Crin", "Lion à crinière", "Uncommon", { 190, 140, 60 }, { 80, 50, 25 } },
		{ "Ocre", "Lion Ocre", "Uncommon", { 200, 120, 70 }, { 100, 60, 35 } },
		{ "Blanc", "Lion Blanc", "Rare", { 245, 240, 225 }, { 170, 160, 150 } },
		{ "Noir", "Lion Noir", "Rare", { 60, 55, 50 }, { 110, 100, 95 } },
		{ "Cuivre", "Lion Cuivré", "Rare", { 180, 95, 50 }, { 70, 35, 20 } },
		{ "Azur", "Lion Azur", "Epic", { 80, 160, 235 }, { 25, 50, 110 } },
		{ "Braise", "Lion Braise", "Epic", { 235, 70, 40 }, { 255, 200, 60 } },
		{ "Soleil", "Lion Solaire", "Legendary", { 255, 235, 120 }, { 255, 150, 30 } },
	},
	Tiger = {
		{ "Base", "Tigre du Bengale", "Common", { 230, 130, 45 }, { 35, 28, 25 } },
		{ "Dore", "Tigre Doré", "Uncommon", { 235, 185, 80 }, { 120, 75, 30 } },
		{ "Sable", "Tigre des Sables", "Uncommon", { 215, 190, 140 }, { 110, 85, 55 } },
		{ "Blanc", "Tigre Blanc", "Rare", { 245, 245, 240 }, { 80, 95, 130 } },
		{ "Noir", "Tigre d’Ébène", "Rare", { 45, 42, 48 }, { 120, 110, 130 } },
		{ "Cuivre", "Tigre Cuivré", "Rare", { 190, 100, 50 }, { 70, 35, 20 } },
		{ "Azur", "Tigre Azur", "Epic", { 80, 160, 235 }, { 25, 50, 110 } },
		{ "Braise", "Tigre Braise", "Epic", { 235, 70, 40 }, { 255, 200, 60 } },
		{ "Eclipse", "Tigre Éclipse", "Legendary", { 35, 30, 60 }, { 255, 215, 90 } },
	},
	Rhino = {
		{ "Base", "Rhinocéros gris", "Common", { 125, 128, 135 }, { 75, 78, 85 } },
		{ "Terre", "Rhinocéros de Terre", "Uncommon", { 150, 120, 90 }, { 95, 70, 50 } },
		{ "Ardoise", "Rhinocéros Ardoise", "Uncommon", { 80, 90, 105 }, { 45, 52, 62 } },
		{ "Rose", "Rhinocéros Rosé", "Rare", { 235, 175, 185 }, { 185, 105, 125 } },
		{ "Mousse", "Rhinocéros des Mousses", "Rare", { 105, 140, 95 }, { 60, 85, 55 } },
		{ "Rouille", "Rhinocéros Rouille", "Rare", { 175, 95, 55 }, { 110, 55, 30 } },
		{ "Cristal", "Rhinocéros de Cristal", "Epic", { 185, 230, 245 }, { 110, 185, 230 } },
		{ "Lave", "Rhinocéros de Lave", "Epic", { 70, 50, 50 }, { 250, 100, 35 } },
		{ "Titan", "Rhinocéros Titan", "Legendary", { 210, 210, 225 }, { 240, 190, 70 } },
	},
}

Variants.Species = {
	"Buffalo",
	"Zebra",
	"Elephant",
	"Giraffe",
	"Gorilla",
	"Crocodile",
	"Tiger",
	"Rhino",
	"Lion",
	"Ostrich",
	"Vulture",
	"Leopard",
	"Hyena",
	"Cheetah",
	"Flamingo",
	"Hippo",
	"Jaguar",
	"Parrot",
	"Boar",
	"Toucan",
	"Anaconda",
	"Fennec",
	"Jackal",
	"Falcon",
	"Oryx",
	"Puma",
	"Bat",
	"Monitor",
	"SnowPanther",
	"Mouflon",
	"Marmot",
	"Ptarmigan",
	"Goat",
	"Llama",
	"Fox",
	"Wolf",
	"Yak",
	"Moose",
	"Bear",
	"Lynx",
	"Bison",
	"Eagle",
	"Seal",
	"ArcticFox",
	"Reindeer",
	"Hare",
	"KingPenguin",
	"Walrus",
	"MuskOx",
	"EmperorPenguin",
	"SnowOwl",
	"PolarBear",
	"Deer",
	"Tortoise",
	"Minotaur",
	"Hydra",
	"Horse",
	"Monkey",
	"Rooster",
	"Crane",
	"Pangolin",
	"Panda",
	"Kirin",
	"ChineseDragon",
	"Camel",
}
Variants.List = {} -- [espece] = liste ordonnee de variantes
Variants.ById = {} -- [id] = variante

for _, species in ipairs(Variants.Species) do
	Variants.List[species] = {}
	for _, row in ipairs(DATA[species]) do
		local variant = {
			Id = species .. "_" .. row[1],
			Species = species,
			Key = row[1],
			Name = row[2],
			Rarity = row[3],
			Colors = { Main = row[4], Dark = row[5], Light = LIGHT },
		}
		table.insert(Variants.List[species], variant)
		Variants.ById[variant.Id] = variant
	end
end

-- INTRODUCTION DES VARIANTES (retour v95 R9, puis EQUILIBRAGE v112 T2 « pas trop de variantes d'un coup ») : trois paliers
-- de tirage (gate) selon la progression du joueur (Variants.gateFor) :
--   * "intro" tant que le niveau 3 de la PREMIERE ile (Savane) n'est pas valide : seulement la variante de base et LA
--     PREMIERE variante « Insolite » (Uncommon) de chaque espece, et celle-ci seulement IntroVariantDelay m (600) apres la
--     distance d'apparition de son espece dans la course (Variants.gateAt : gate "base" avant) ;
--   * "mid" ensuite, tant qu'aucune ile n'est terminee : base et variantes Insolites (aucune Rare, Epique, Legendaire) ;
--   * nil (toutes les variantes) une fois une ile terminee : les raretes arrivent apres une ile complete.
-- "base" : variante de base seulement (debut de course en palier "intro").
Variants.IntroIds = {}
for _, species in ipairs(Variants.Species) do
	local uncommon = false
	for _, variant in ipairs(Variants.List[species]) do
		if variant.Rarity == "Common" then
			Variants.IntroIds[variant.Id] = true
		elseif variant.Rarity == "Uncommon" and not uncommon then
			uncommon = true
			Variants.IntroIds[variant.Id] = true
		end
	end
end

-- Palier de tirage pour un joueur : "intro", "mid" ou nil (toutes). islandsDone = iles terminees ; speciesOwned = especes
-- possedees (n'ouvre plus les raretes depuis v112, garde pour compatibilite) ; firstIslandLevel = niveau d'exploration
-- COURANT de la premiere ile (1 a 5 ; 99 = terminee ; nil = 1).
function Variants.gateFor(islandsDone: number?, speciesOwned: number?, cfg, firstIslandLevel: number?): string?
	local v = cfg.Variants
	if (islandsDone or 0) >= 1 then
		return nil
	end
	local until_ = v.IntroUntilLevel
	if until_ == nil then
		return nil
	end
	local level = (type(firstIslandLevel) == "number" and firstIslandLevel == firstIslandLevel) and firstIslandLevel
		or 1
	if level <= until_ then
		return "intro"
	end
	return "mid"
end

-- Palier a une distance de course : en palier "intro", la variante Insolite d'une espece n'apparait que IntroVariantDelay m
-- apres la distance d'apparition de l'espece (speciesMinDist, SpawnProgression) : une nouveaute a la fois.
function Variants.gateAt(gate: string?, distance: number?, speciesMinDist: number?, cfg): string?
	if gate ~= "intro" then
		return gate
	end
	local d = (type(distance) == "number" and distance == distance) and distance or 0
	local first = (type(speciesMinDist) == "number" and speciesMinDist == speciesMinDist) and speciesMinDist or 0
	if d < first + (cfg.Variants.IntroVariantDelay or 0) then
		return "base"
	end
	return gate
end

function Variants.allowed(variant, gate: string?): boolean
	if gate == "intro" then
		return Variants.IntroIds[variant.Id] == true
	elseif gate == "base" then
		return variant.Rarity == "Common"
	elseif gate == "mid" then
		return variant.Rarity == "Common" or variant.Rarity == "Uncommon"
	end
	return true
end

-- Fluidite (A, retour v114 « troupeaux noirs ») : un modele approuve qui ne charge pas est remplace par une forme
-- procedurale coloree par sa variante ; une variante tres sombre (Manchot, Toucan, Tigre Noir : luminance < ReadableMin)
-- donnait alors une silhouette NOIRE illisible sur la piste. readable() rend une copie eclaircie (Main melange vers le
-- blanc chaud jusqu'a ReadableMin, Dark au moins 40 % de Main) ; les variantes lisibles sont rendues telles quelles.
Variants.ReadableMin = 70 -- luminance (0-255, Rec. 709) minimale du corps d'un repli procedural

local function luma(c): number
	return 0.2126 * c[1] + 0.7152 * c[2] + 0.0722 * c[3]
end

function Variants.readable(variant)
	local colors = type(variant) == "table" and variant.Colors
	if type(colors) ~= "table" or type(colors.Main) ~= "table" then
		return variant
	end
	local main = colors.Main
	local l = luma(main)
	if l >= Variants.ReadableMin then
		return variant
	end
	local t = math.clamp((Variants.ReadableMin - l) / math.max(1, 228 - l), 0, 1) -- 228 : luminance du blanc chaud
	local lifted = {}
	for i = 1, 3 do
		lifted[i] = math.floor(main[i] + (({ 235, 228, 214 })[i] - main[i]) * t + 0.5)
	end
	local dark = colors.Dark or main
	local copy = table.clone(variant)
	copy.Colors = {
		Main = lifted,
		Dark = {
			math.max(dark[1], lifted[1] * 0.4),
			math.max(dark[2], lifted[2] * 0.4),
			math.max(dark[3], lifted[3] * 0.4),
		},
		Light = colors.Light,
	}
	return copy
end

function Variants.baseId(species: string): string
	return species .. "_Base"
end

function Variants.get(id: any)
	if type(id) ~= "string" then
		return nil
	end
	return Variants.ById[id]
end

function Variants.rarityIndex(rarity: string, cfg): number
	return table.find(cfg.Variants.Rarities, rarity) or 1
end

-- Progression 0..1 : distance de la course + une part du meilleur record (plus on joue, plus les rares arrivent).
-- level (optionnel, v95) : niveau d'exploration de l'ile courante (1 a 5, 99 = ile terminee) : + LevelCarry par niveau
-- au-dela du premier (borne a 4 niveaux).
function Variants.progress(runDistance: number, bestDistance: number, cfg, level: number?): number
	local v = cfg.Variants
	local d = math.max(runDistance or 0, 0) + math.max(bestDistance or 0, 0) * v.ProgressCarry
	local extra = 0
	if type(level) == "number" and level == level and v.LevelCarry then
		extra = v.LevelCarry * math.clamp(math.floor(level) - 1, 0, 4)
	end
	return math.clamp(d / v.RampDistance + extra, 0, 1)
end

-- Rampe du DEBUT (v95, R9 « trop de variantes des le debut ») : facteur applique aux variantes non communes, StartScale a
-- progression 0 puis croissant (courbe StartCurve) jusqu'a 1 a progression 1. Absent de cfg : 1 (ancien comportement).
function Variants.earlyScale(progress: number, cfg): number
	local v = cfg.Variants
	if v.StartScale == nil then
		return 1
	end
	local p = math.clamp(progress or 0, 0, 1)
	return v.StartScale + (1 - v.StartScale) * p ^ (v.StartCurve or 1)
end

-- Variante rare (ou mieux) : rareté >= « Rare » dans cfg.Variants.Rarities.
local function isRare(variant, cfg): boolean
	local rare = table.find(cfg.Variants.Rarities, "Rare") or 3
	return Variants.rarityIndex(variant.Rarity, cfg) >= rare
end

-- Poids d'apparition d'une variante. owned : ensemble { [id] = true } des variantes deja debloquees.
-- perk (optionnel, avantage d'habitat) : { RareMult (1 a 2), ExtraRareVariantId } ; sans perk, resultat IDENTIQUE a l'ancien.
--   RareMult multiplie le poids des variantes Rare ou mieux ; ExtraRareVariantId ajoute a la variante rare designee une entree
--   supplementaire (son poids de base compte une fois de plus, meme si le joueur ne l'a pas encore).
function Variants.weight(variant, progress: number, owned, cfg, perk, gate: string?)
	local v = cfg.Variants
	if not Variants.allowed(variant, gate) then
		return 0
	end
	local base = v.RarityBase[variant.Rarity] * (1 + v.RarityGain[variant.Rarity] * progress)
	if variant.Rarity ~= "Common" then
		base *= Variants.earlyScale(progress, cfg)
	end
	local w = base
	if owned and owned[variant.Id] then
		w *= v.OwnedBoost
	end
	if type(perk) == "table" and isRare(variant, cfg) then
		local m = perk.RareMult
		if type(m) == "number" and m == m then
			w *= math.clamp(m, 1, 2)
		end
		if perk.ExtraRareVariantId == variant.Id then
			w += base * math.clamp(perk.RareMult or 1, 1, 2)
		end
	end
	return w
end

-- Tirage deterministe : roll dans [0, 1). Retourne la variante de `species`.
function Variants.pick(species: string, roll: number, progress: number, owned, cfg, perk, gate: string?)
	local list = Variants.List[species]
	if not list then
		return nil
	end
	local total = 0
	local weights = {}
	for i, variant in ipairs(list) do
		weights[i] = Variants.weight(variant, progress, owned, cfg, perk, gate)
		total += weights[i]
	end
	if total <= 0 then
		return list[1] -- audit v97 : aucun poids (gate sans variante permise) => la base, jamais la derniere (la plus rare)
	end
	local target = math.clamp(roll, 0, 0.999999) * total
	for i, variant in ipairs(list) do
		target -= weights[i]
		if target < 0 then
			return variant
		end
	end
	return list[#list]
end

-- Probabilites (pour l'interface et les tests).
function Variants.odds(species: string, progress: number, owned, cfg, perk, gate: string?)
	local list = Variants.List[species] or {}
	local total, out = 0, {}
	for _, variant in ipairs(list) do
		local w = Variants.weight(variant, progress, owned, cfg, perk, gate)
		total += w
		out[variant.Id] = w
	end
	for id, w in pairs(out) do
		out[id] = w / total
	end
	return out
end

-- Roll deterministe a partir de (graine, segment, rang de l'animal) : meme piste = memes variantes.
function Variants.roll(seed: number, segIndex: number, i: number): number
	local x = math.sin(seed * 12.9898 + segIndex * 78.233 + i * 37.719) * 43758.5453
	return x - math.floor(x)
end

-- Nombre de variantes possedees d'une espece. ownedList : liste d'ids (profil).
function Variants.ownedCount(ownedList, species: string): number
	local n = 0
	local list = Variants.List[species] or {}
	local have = {}
	for _, id in ipairs(ownedList or {}) do
		have[id] = true
	end
	for _, variant in ipairs(list) do
		if have[variant.Id] then
			n += 1
		end
	end
	return n, #list
end

-- Variante la plus rare possedee d'une espece (enclos du zoo, retour v95 R9 « on ne voit que les animaux de base ») :
-- rarete la plus haute, puis la plus loin dans la liste ; la variante de base si rien d'autre n'est possede.
local RARITY_ORDER = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5 }
function Variants.bestOwned(ownedList, species: string)
	local list = Variants.List[species]
	if not list then
		return nil
	end
	local have = {}
	for _, id in ipairs(type(ownedList) == "table" and ownedList or {}) do
		have[id] = true
	end
	local best, bestRank = list[1], -1
	for i, variant in ipairs(list) do
		if have[variant.Id] then
			local rank = (RARITY_ORDER[variant.Rarity] or 1) * 100 + i
			if rank > bestRank then
				best, bestRank = variant, rank
			end
		end
	end
	return best
end

-- La mission boss d'une espece est debloquee quand assez de ses variantes sont possedees (ex. 6 sur 9).
function Variants.bossUnlocked(ownedList, species: string, cfg): boolean
	local owned, total = Variants.ownedCount(ownedList, species)
	return total > 0 and owned >= math.ceil(total * cfg.Variants.BossUnlockRatio)
end

function Variants.bossNeeded(species: string, cfg): number
	local list = Variants.List[species] or {}
	return math.ceil(#list * cfg.Variants.BossUnlockRatio)
end

-- Variantes POSSEDEES d'une espece, dans l'ordre d'affichage de l'enclos du zoo (retours 2 zoo : « tous les animaux et
-- variantes dans le meme enclos ») : la base d'abord (si possedee), puis par rarete croissante, puis ordre de la liste.
-- Retour : liste d'ids (vide si rien n'est possede ; l'appelant affiche alors la base).
function Variants.herdOrder(ownedList, species: string): { string }
	local list = Variants.List[species]
	if not list then
		return {}
	end
	local have = {}
	for _, id in ipairs(type(ownedList) == "table" and ownedList or {}) do
		have[id] = true
	end
	local picked = {}
	for i, variant in ipairs(list) do
		if have[variant.Id] then
			local rank = variant.Key == "Base" and 0 or (RARITY_ORDER[variant.Rarity] or 1)
			table.insert(picked, { Id = variant.Id, Rank = rank, I = i })
		end
	end
	table.sort(picked, function(a, b)
		if a.Rank ~= b.Rank then
			return a.Rank < b.Rank
		end
		return a.I < b.I
	end)
	local out = {}
	for _, p in ipairs(picked) do
		table.insert(out, p.Id)
	end
	return out
end

return Variants
