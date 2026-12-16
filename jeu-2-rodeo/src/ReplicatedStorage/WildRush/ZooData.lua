-- ZooData : donnees pures du zoo evolutif (aucun service Roblox). Ne modifie ni Catalog ni ProgressionTables.
-- Contient : les 117 especes du Dex (75 du catalogue V5 + 29 ajoutees + 11 de course + Flamant et Bison, 14 iles) avec leur classe d'habitat et leur groupe, les parametres par ile,
-- les decorations, les boutiques, les types de visiteurs et le calendrier de 30 jours.
-- Classe d'habitat (Common..Legendary) : pour les 9 especes du Catalog, la rarete du Catalog (verifiee par test) ;
-- pour les autres, choix de conception documente dans obsidian-studio/Jeux/Jeu-2-Rodeo-ZOO-DECISIONS.md.

local ZooData = {}

ZooData.ClassIndex = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5 }

-- Groupes : un bonus de rarete d'un habitat ne s'applique qu'aux especes du MEME groupe.
ZooData.Groups = {
	Herbivore = "Grands herbivores",
	BigCat = "Grands félins",
	Predator = "Prédateurs",
	Flying = "Espèces volantes",
	Aquatic = "Espèces aquatiques",
	Reptile = "Reptiles",
	Primate = "Primates",
	Marsupial = "Marsupiaux",
	Dinosaur = "Dinosaures",
	Fantasy = "Créatures fantastiques",
	Insect = "Insectes",
}

-- Iles dans l'ordre de progression. Mult : multiplicateur de revenu et de cout (donnees de conception).
-- Ordre = Dex.IslandOrder (zones des 5 iles de progression, puis regions en sommeil, puis iles futures). Les
-- multiplicateurs ne changent pas avec l'ordre (aucun effet sur l'economie du zoo) ; ils croissent le long des iles actives.
ZooData.Islands = {
	{ Id = "Savanna", Name = "Savane africaine", Income = 1.0, Cost = 1.0 },
	{ Id = "Jungle", Name = "Jungle tropicale", Income = 1.4, Cost = 1.5 },
	{ Id = "Glacier", Name = "Montagnes glacées", Income = 1.9, Cost = 2.2 },
	{ Id = "Polar", Name = "Terrains polaires", Income = 3.2, Cost = 4.6 },
	-- Revenu max (Legendaire, niveau 5) : 45 x 9 x Income, doit rester sous Habitats.MAX_INCOME (3000) donc Income <= 7.4.
	{ Id = "Olympus", Name = "Olympe", Income = 6.4, Cost = 14.0 },
	{ Id = "GreatWall", Name = "Grande Muraille", Income = 7.2, Cost = 18.0 },
	-- Regions en sommeil (anciennes iles de course 3 a 5) : habitats et revenus conserves.
	{ Id = "Desert", Name = "Canyon désertique", Income = 1.55, Cost = 1.7 },
	{ Id = "PurpleCanyon", Name = "Canyon violet", Income = 1.65, Cost = 1.85 },
	{ Id = "Snow", Name = "Montagnes enneigées", Income = 1.75, Cost = 2.0 },
	-- Iles futures
	{ Id = "Outback", Name = "Outback australien", Income = 2.5, Cost = 3.2 },
	{ Id = "Jurassic", Name = "Monde jurassique", Income = 4.0, Cost = 6.5 },
	{ Id = "Fantasy", Name = "Royaume fantastique", Income = 5.0, Cost = 9.0 },
	{ Id = "Ocean", Name = "Océan mystérieux", Income = 6.0, Cost = 12.0 },
	{ Id = "Garden", Name = "Jardin", Income = 6.8, Cost = 16.0 },
}

-- { Id, Nom, Ile, Classe, Groupe }
local S = {
	-- Ile 1 : Savane (10)
	{ "Buffalo", "Buffle africain", "Savanna", "Common", "Herbivore" },
	{ "Zebra", "Zèbre", "Savanna", "Common", "Herbivore" },
	{ "Giraffe", "Girafe", "Savanna", "Uncommon", "Herbivore" },
	{ "Elephant", "Éléphant", "Savanna", "Rare", "Herbivore" },
	{ "Lion", "Lion", "Savanna", "Epic", "BigCat" },
	{ "Ostrich", "Autruche", "Savanna", "Uncommon", "Flying" },
	{ "Vulture", "Vautour", "Savanna", "Rare", "Flying" },
	{ "Leopard", "Léopard", "Savanna", "Rare", "BigCat" },
	{ "Hyena", "Hyène", "Savanna", "Uncommon", "Predator" },
	{ "Cheetah", "Guépard", "Savanna", "Epic", "BigCat" },
	{ "Flamingo", "Flamant rose", "Savanna", "Rare", "Flying" },
	-- Ile 2 : Jungle (10). Classes de Toucan, Perroquet, Jaguar et Anaconda alignees sur le Catalog (proposition Jungle validee).
	{ "Gorilla", "Gorille", "Jungle", "Common", "Primate" },
	{ "Boar", "Sanglier", "Jungle", "Common", "Herbivore" },
	{ "Crocodile", "Crocodile", "Jungle", "Common", "Reptile" },
	{ "Hippo", "Hippopotame", "Jungle", "Uncommon", "Herbivore" },
	{ "Rhino", "Rhinocéros", "Jungle", "Rare", "Herbivore" },
	{ "Tiger", "Tigre", "Jungle", "Rare", "BigCat" },
	{ "Toucan", "Toucan", "Jungle", "Common", "Flying" },
	{ "Parrot", "Perroquet", "Jungle", "Common", "Flying" },
	{ "Jaguar", "Jaguar", "Jungle", "Rare", "BigCat" },
	{ "Anaconda", "Anaconda", "Jungle", "Rare", "Reptile" },
	-- Iles de course ajoutees (classe = rarete du Catalog)
	{ "Fennec", "Fennec", "Desert", "Common", "Predator" },
	{ "Jackal", "Chacal", "Desert", "Common", "Predator" },
	{ "Falcon", "Faucon", "Desert", "Uncommon", "Flying" },
	{ "Oryx", "Oryx", "Desert", "Rare", "Herbivore" },
	{ "Puma", "Puma", "PurpleCanyon", "Rare", "BigCat" },
	{ "Bat", "Chauve-souris", "PurpleCanyon", "Uncommon", "Flying" },
	{ "Monitor", "Varan", "PurpleCanyon", "Rare", "Reptile" },
	{ "SnowPanther", "Panthère des neiges", "Snow", "Epic", "BigCat" },
	{ "Mouflon", "Mouflon", "Snow", "Uncommon", "Herbivore" },
	{ "Marmot", "Marmotte", "Snow", "Common", "Herbivore" },
	{ "Ptarmigan", "Lagopède alpin", "Snow", "Common", "Flying" },
	-- Ile 3 : Montagnes (9)
	{ "Goat", "Chèvre", "Glacier", "Common", "Herbivore" },
	{ "Llama", "Lama", "Glacier", "Common", "Herbivore" },
	{ "Bear", "Ours", "Glacier", "Rare", "Predator" },
	{ "Wolf", "Loup", "Glacier", "Uncommon", "Predator" },
	{ "Yak", "Yak", "Glacier", "Uncommon", "Herbivore" },
	{ "Eagle", "Aigle", "Glacier", "Epic", "Flying" }, -- Epique (boss final de l'ile, economie V2 section 10.2)
	{ "Moose", "Élan", "Glacier", "Uncommon", "Herbivore" },
	{ "Fox", "Renard", "Glacier", "Common", "Predator" },
	{ "Lynx", "Lynx", "Glacier", "Rare", "BigCat" },
	{ "Bison", "Bison", "Glacier", "Uncommon", "Herbivore" },
	-- Ile 4 : Outback (7)
	{ "Sheep", "Mouton", "Outback", "Common", "Herbivore" },
	{ "Kangaroo", "Kangourou", "Outback", "Uncommon", "Marsupial" },
	{ "Koala", "Koala", "Outback", "Rare", "Marsupial" },
	{ "Wombat", "Wombat", "Outback", "Common", "Marsupial" },
	{ "Emu", "Émeu", "Outback", "Uncommon", "Flying" },
	{ "Dingo", "Dingo", "Outback", "Rare", "Predator" },
	{ "DropBear", "Drop bear", "Outback", "Rare", "Predator" },
	{ "FlyingFox", "Renard volant", "Outback", "Uncommon", "Flying" },
	-- Ile 5 : Polaire (9)
	{ "PolarBear", "Ours polaire", "Polar", "Epic", "Predator" },
	{ "EmperorPenguin", "Pingouin empereur", "Polar", "Rare", "Aquatic" },
	{ "KingPenguin", "Manchot royal", "Polar", "Uncommon", "Aquatic" },
	{ "Seal", "Phoque", "Polar", "Common", "Aquatic" },
	{ "Walrus", "Morse", "Polar", "Uncommon", "Aquatic" },
	{ "ArcticFox", "Renard arctique", "Polar", "Common", "Predator" },
	{ "Reindeer", "Renne", "Polar", "Common", "Herbivore" },
	{ "MuskOx", "Bœuf musqué", "Polar", "Uncommon", "Herbivore" },
	{ "SnowOwl", "Harfang des neiges", "Polar", "Rare", "Flying" },
	{ "Hare", "Lièvre", "Polar", "Common", "Herbivore" },
	-- Ile 6 : Jurassique (10)
	{ "TRex", "Tyrannosaure Rex", "Jurassic", "Legendary", "Dinosaur" },
	{ "Velociraptor", "Vélociraptor", "Jurassic", "Epic", "Dinosaur" },
	{ "Triceratops", "Tricératops", "Jurassic", "Rare", "Dinosaur" },
	{ "Stegosaurus", "Stégosaure", "Jurassic", "Rare", "Dinosaur" },
	{ "Brachiosaurus", "Brachiosaure", "Jurassic", "Epic", "Dinosaur" },
	{ "Diplodocus", "Diplodocus", "Jurassic", "Uncommon", "Dinosaur" },
	{ "Ankylosaurus", "Ankylosaure", "Jurassic", "Uncommon", "Dinosaur" },
	{ "Spinosaurus", "Spinosaure", "Jurassic", "Epic", "Dinosaur" },
	{ "Parasaurolophus", "Parasaurolophus", "Jurassic", "Common", "Dinosaur" },
	{ "Pteranodon", "Ptéranodon", "Jurassic", "Rare", "Flying" },
	{ "Brontosaurus", "Brontosaure", "Jurassic", "Rare", "Dinosaur" },
	{ "Dimetrodon", "Dimétrodon", "Jurassic", "Uncommon", "Dinosaur" },
	-- Ile 7 : Fantastique (10)
	{ "Unicorn", "Licorne", "Fantasy", "Epic", "Fantasy" },
	{ "Pegasus", "Pégase", "Fantasy", "Epic", "Fantasy" },
	{ "Dragon", "Dragon", "Fantasy", "Legendary", "Fantasy" },
	{ "Griffin", "Griffon", "Fantasy", "Epic", "Fantasy" },
	{ "Phoenix", "Phénix", "Fantasy", "Legendary", "Fantasy" },
	{ "Hippogriff", "Hippogriffe", "Fantasy", "Rare", "Fantasy" },
	{ "MagicDeer", "Cerf magique", "Fantasy", "Rare", "Fantasy" },
	{ "CelestialWolf", "Loup céleste", "Fantasy", "Rare", "Fantasy" },
	{ "EnchantedFox", "Renard enchanté", "Fantasy", "Uncommon", "Fantasy" },
	{ "WingedSerpent", "Serpent ailé", "Fantasy", "Epic", "Fantasy" },
	-- Ile 8 : Ocean (10)
	{ "WhiteShark", "Requin blanc", "Ocean", "Rare", "Aquatic" },
	{ "Hammerhead", "Requin-marteau", "Ocean", "Rare", "Aquatic" },
	{ "Dolphin", "Dauphin", "Ocean", "Uncommon", "Aquatic" },
	{ "Orca", "Orque", "Ocean", "Epic", "Aquatic" },
	{ "BlueWhale", "Baleine bleue", "Ocean", "Legendary", "Aquatic" },
	{ "SeaTurtle", "Tortue marine", "Ocean", "Common", "Aquatic" },
	{ "MantaRay", "Raie manta", "Ocean", "Uncommon", "Aquatic" },
	{ "Octopus", "Poulpe", "Ocean", "Uncommon", "Aquatic" },
	{ "GiantSquid", "Calmar géant", "Ocean", "Epic", "Aquatic" },
	{ "GiantCrab", "Crabe géant", "Ocean", "Common", "Aquatic" },
	{ "ClownFish", "Poisson-clown", "Ocean", "Common", "Aquatic" },
	{ "Trout", "Truite", "Ocean", "Common", "Aquatic" },
	{ "Swordfish", "Espadon", "Ocean", "Rare", "Aquatic" },
	{ "Eel", "Anguille", "Ocean", "Uncommon", "Aquatic" },
	-- Ile 9 : Olympe (4)
	{ "Deer", "Biche", "Olympus", "Common", "Herbivore" },
	{ "Tortoise", "Tortue", "Olympus", "Uncommon", "Reptile" },
	{ "Minotaur", "Minotaure", "Olympus", "Epic", "Fantasy" },
	{ "Hydra", "Hydre", "Olympus", "Legendary", "Fantasy" },
	-- Ile 10 : Jardin (8)
	{ "Ant", "Fourmi", "Garden", "Common", "Insect" },
	{ "Grasshopper", "Sauterelle", "Garden", "Common", "Insect" },
	{ "Spider", "Araignée", "Garden", "Uncommon", "Insect" },
	{ "Woodlouse", "Cloporte", "Garden", "Common", "Insect" },
	{ "Dragonfly", "Libellule", "Garden", "Uncommon", "Insect" },
	{ "Beetle", "Scarabée", "Garden", "Uncommon", "Insect" },
	{ "Centipede", "Mille-pattes", "Garden", "Rare", "Insect" },
	{ "Butterfly", "Papillon", "Garden", "Rare", "Insect" },
	-- Ile 11 : Grande Muraille (8)
	{ "Horse", "Cheval", "GreatWall", "Common", "Herbivore" },
	{ "Monkey", "Singe", "GreatWall", "Common", "Primate" },
	{ "ChineseDragon", "Dragon chinois", "GreatWall", "Legendary", "Fantasy" },
	{ "Panda", "Panda", "GreatWall", "Rare", "Herbivore" },
	{ "Crane", "Grue", "GreatWall", "Uncommon", "Flying" },
	{ "Pangolin", "Pangolin", "GreatWall", "Uncommon", "Herbivore" },
	{ "Rooster", "Coq", "GreatWall", "Common", "Flying" },
	{ "Kirin", "Kirin", "GreatWall", "Epic", "Fantasy" },
	{ "Camel", "Chameau", "GreatWall", "Common", "Herbivore" }, -- venu de l'Outback (catalogue de course)
}

ZooData.Species = {}
ZooData.SpeciesById = {}
ZooData.SpeciesByIsland = {}
for _, island in ipairs(ZooData.Islands) do
	ZooData.SpeciesByIsland[island.Id] = {}
end
for _, row in ipairs(S) do
	local sp = { Id = row[1], Name = row[2], Island = row[3], Class = row[4], Group = row[5] }
	table.insert(ZooData.Species, sp)
	ZooData.SpeciesById[sp.Id] = sp
	table.insert(ZooData.SpeciesByIsland[sp.Island], sp.Id)
end

function ZooData.islandIndex(id)
	for i, island in ipairs(ZooData.Islands) do
		if island.Id == id then
			return i, island
		end
	end
	return nil, nil
end

-- Styles d'enclos et de zoo.
ZooData.Styles = { "safari", "tropical", "modern", "natural", "luxury", "fantasy", "winter" }

-- Zones du zoo : taille de la grille (cases) selon le palier d'expansion (nombre d'iles dont un habitat est debloque).
ZooData.Grid = { Base = 20, PerTier = 4, Max = 48 }
ZooData.MaxItems = 700
ZooData.MaxDecorPerHabitat = 12

-- Decorations. Kind : "habitat" (placee dans un enclos), "zoo" (placee sur la grille), "path", "shop", "service".
-- Price : pieces (0 = non vendue en pieces) ; Robux : true = vendue en Robux (ProductKey = cle logique, AUCUN identifiant
-- Roblox ici : les identifiants restent a brancher cote Studio) ; Attract : points d'attractivite ; Clean : propre.
-- Size : { largeur, profondeur } en cases (zoo uniquement).
ZooData.Decorations = {
	-- Enclos
	{ Id = "fence_wood", Name = "Clôture en bois", Kind = "habitat", Style = "safari", Price = 60, Attract = 1 },
	{ Id = "fence_stone", Name = "Clôture en pierre", Kind = "habitat", Style = "natural", Price = 140, Attract = 2 },
	{ Id = "fence_glass", Name = "Vitre moderne", Kind = "habitat", Style = "modern", Price = 320, Attract = 3 },
	{ Id = "tree_acacia", Name = "Acacia", Kind = "habitat", Style = "safari", Price = 90, Attract = 2 },
	{ Id = "tree_palm", Name = "Palmier", Kind = "habitat", Style = "tropical", Price = 110, Attract = 2 },
	{ Id = "tree_pine", Name = "Sapin givré", Kind = "habitat", Style = "winter", Price = 130, Attract = 2 },
	{ Id = "rock_big", Name = "Gros rocher", Kind = "habitat", Style = "natural", Price = 80, Attract = 1 },
	{ Id = "pond", Name = "Point d'eau", Kind = "habitat", Style = "natural", Price = 220, Attract = 4 },
	{ Id = "shelter", Name = "Abri", Kind = "habitat", Style = "safari", Price = 260, Attract = 3 },
	{ Id = "sign_name", Name = "Panneau du nom", Kind = "habitat", Style = "modern", Price = 50, Attract = 1 },
	{
		Id = "floor_gold",
		Name = "Sol doré",
		Kind = "habitat",
		Style = "luxury",
		Price = 0,
		Robux = true,
		ProductKey = "deco_floor_gold",
		Attract = 6,
	},
	{ Id = "crystal_tree", Name = "Arbre de cristal", Kind = "habitat", Style = "fantasy", Price = 900, Attract = 6 },
	{ Id = "ice_arch", Name = "Arche de glace", Kind = "habitat", Style = "winter", Price = 700, Attract = 5 },
	-- Zoo
	{
		Id = "path_basic",
		Name = "Allée simple",
		Kind = "path",
		Style = "natural",
		Price = 0,
		Unlimited = true,
		Attract = 0,
		Size = { 1, 1 },
	},
	{
		Id = "path_stone",
		Name = "Allée pavée",
		Kind = "path",
		Style = "modern",
		Price = 25,
		Attract = 1,
		Size = { 1, 1 },
	},
	{ Id = "lamp", Name = "Lampadaire", Kind = "zoo", Style = "modern", Price = 70, Attract = 1, Size = { 1, 1 } },
	{
		Id = "bench",
		Name = "Banc",
		Kind = "zoo",
		Style = "natural",
		Price = 55,
		Attract = 1,
		Comfort = 1,
		Size = { 1, 1 },
	},
	{ Id = "fountain", Name = "Fontaine", Kind = "zoo", Style = "luxury", Price = 600, Attract = 5, Size = { 2, 2 } },
	{
		Id = "flowers",
		Name = "Parterre de fleurs",
		Kind = "zoo",
		Style = "tropical",
		Price = 45,
		Attract = 1,
		Size = { 1, 1 },
	},
	{ Id = "bin", Name = "Poubelle", Kind = "service", Style = "modern", Price = 40, Clean = 1, Size = { 1, 1 } },
	{
		Id = "toilets",
		Name = "Toilettes",
		Kind = "service",
		Style = "modern",
		Price = 450,
		Comfort = 3,
		Clean = 2,
		Size = { 2, 2 },
	},
	{
		Id = "shop_snacks",
		Name = "Boutique de snacks",
		Kind = "shop",
		Style = "safari",
		Price = 500,
		Shop = "snacks",
		Size = { 2, 2 },
	},
	{
		Id = "shop_gifts",
		Name = "Boutique de souvenirs",
		Kind = "shop",
		Style = "tropical",
		Price = 900,
		Shop = "gifts",
		Size = { 2, 2 },
	},
	{
		Id = "shop_photo",
		Name = "Studio photo",
		Kind = "shop",
		Style = "modern",
		Price = 1400,
		Shop = "photo",
		Size = { 2, 2 },
	},
	{
		Id = "gate_gold",
		Name = "Entrée dorée",
		Kind = "gate",
		Style = "luxury",
		Price = 0,
		Robux = true,
		ProductKey = "deco_gate_gold",
		Attract = 8,
		Size = { 2, 1 },
	},
	{
		Id = "gate_basic",
		Name = "Entrée du zoo",
		Kind = "gate",
		Style = "safari",
		Price = 0,
		Unlimited = true,
		Attract = 0,
		Size = { 2, 1 },
	},
	{
		Id = "statue_dragon",
		Name = "Statue de dragon",
		Kind = "zoo",
		Style = "fantasy",
		Price = 1500,
		Attract = 8,
		Size = { 2, 2 },
	},
	{
		Id = "snow_lantern",
		Name = "Lanterne des neiges",
		Kind = "zoo",
		Style = "winter",
		Price = 120,
		Attract = 2,
		Size = { 1, 1 },
	},
	-- Personnalisation (ajouts) : barrieres, sols, vegetation, panneaux et eclairages par style. Pieces seulement.
	{
		Id = "fence_bamboo",
		Name = "Barrière en bambou",
		Kind = "habitat",
		Style = "tropical",
		Price = 120,
		Attract = 2,
	},
	{ Id = "fence_gold", Name = "Barrière dorée", Kind = "habitat", Style = "luxury", Price = 800, Attract = 4 },
	{
		Id = "fence_crystal",
		Name = "Barrière de cristal",
		Kind = "habitat",
		Style = "fantasy",
		Price = 600,
		Attract = 4,
	},
	{ Id = "fence_ice", Name = "Barrière de glace", Kind = "habitat", Style = "winter", Price = 350, Attract = 3 },
	{ Id = "floor_sand", Name = "Sol de sable", Kind = "habitat", Style = "safari", Price = 40, Attract = 1 },
	{ Id = "floor_grass", Name = "Sol herbeux", Kind = "habitat", Style = "natural", Price = 30, Attract = 1 },
	{ Id = "floor_tiles", Name = "Sol carrelé", Kind = "habitat", Style = "modern", Price = 150, Attract = 2 },
	{
		Id = "bush_orchid",
		Name = "Orchidées géantes",
		Kind = "habitat",
		Style = "tropical",
		Price = 160,
		Attract = 2,
	},
	{ Id = "sign_wood", Name = "Panneau en bois", Kind = "habitat", Style = "safari", Price = 35, Attract = 1 },
	{ Id = "sign_gold", Name = "Enseigne dorée", Kind = "habitat", Style = "luxury", Price = 500, Attract = 3 },
	{
		Id = "sign_zoo",
		Name = "Panneau du zoo",
		Kind = "zoo",
		Style = "safari",
		Price = 60,
		Attract = 1,
		Size = { 1, 1 },
	},
	{
		Id = "lamp_gold",
		Name = "Lampadaire doré",
		Kind = "zoo",
		Style = "luxury",
		Price = 400,
		Attract = 3,
		Size = { 1, 1 },
	},
	{
		Id = "lamp_crystal",
		Name = "Lampadaire de cristal",
		Kind = "zoo",
		Style = "fantasy",
		Price = 450,
		Attract = 3,
		Size = { 1, 1 },
	},
	{
		Id = "tree_garden",
		Name = "Arbre d'allée",
		Kind = "zoo",
		Style = "natural",
		Price = 50,
		Attract = 1,
		Size = { 1, 1 },
	},
	-- Decors EXCLUSIFS (lot 6, D6) : cosmetiques purs (Attract = 0 : aucun revenu), jamais vendus (Price = 0, hors boutique et
	-- catalogue), livres une seule fois par drapeau serveur (ZooState.grantBonus, cle de ZooData.BonusDecor). Aucun modele 3D :
	-- la grille du zoo les dessine comme les autres objets.
	{
		Id = "deco_rodeo_first",
		Name = "Totem du premier rodéo",
		Kind = "zoo",
		Style = "safari",
		Price = 0,
		Exclusive = "FirstRodeoPack",
		Attract = 0,
		Size = { 1, 2 },
	},
	{
		Id = "deco_cycle_day30",
		Name = "Arche du grand rodéo",
		Kind = "zoo",
		Style = "luxury",
		Price = 0,
		Exclusive = "CalendarDay30",
		Attract = 0,
		Size = { 2, 1 },
	},
	-- Decors de FIN D'ILE (P3) : un par ile, livre une seule fois a la validation du niveau 5 de l'ile (ou a la connexion
	-- suivante pour un joueur qui l'avait deja valide), cle "IslandDone_<ile>" de ZooData.BonusDecor. Visibles sur le pont
	-- (DeckDecor : baobab, pyramide, moulin, phare, temple approuves). Cosmetiques purs, jamais vendus.
	{
		Id = "deco_island_savanna",
		Name = "Baobab du roi de la Savane",
		Kind = "zoo",
		Style = "safari",
		Price = 0,
		Exclusive = "IslandDone_Savanna",
		Attract = 0,
		Size = { 2, 2 },
	},
	{
		Id = "deco_island_jungle",
		Name = "Pyramide de la Jungle",
		Kind = "zoo",
		Style = "tropical",
		Price = 0,
		Exclusive = "IslandDone_Jungle",
		Attract = 0,
		Size = { 2, 2 },
	},
	{
		Id = "deco_island_glacier",
		Name = "Moulin des cimes glacées",
		Kind = "zoo",
		Style = "winter",
		Price = 0,
		Exclusive = "IslandDone_Glacier",
		Attract = 0,
		Size = { 2, 2 },
	},
	{
		Id = "deco_island_polar",
		Name = "Phare polaire",
		Kind = "zoo",
		Style = "winter",
		Price = 0,
		Exclusive = "IslandDone_Polar",
		Attract = 0,
		Size = { 2, 2 },
	},
	{
		Id = "deco_island_antique",
		Name = "Temple antique",
		Kind = "zoo",
		Style = "luxury",
		Price = 0,
		Exclusive = "IslandDone_Antique",
		Attract = 0,
		Size = { 2, 2 },
	},
}
-- Cle de livraison -> decor exclusif. FirstRodeoPack : achat du Pack Premier Rodeo (profil.OneTimePacks) ; CalendarDay30 :
-- recompense du jour 30 du calendrier (premier cycle, jamais plus d'un exemplaire).
ZooData.BonusDecor = {
	FirstRodeoPack = "deco_rodeo_first",
	CalendarDay30 = "deco_cycle_day30",
	IslandDone_Savanna = "deco_island_savanna",
	IslandDone_Jungle = "deco_island_jungle",
	IslandDone_Glacier = "deco_island_glacier",
	IslandDone_Polar = "deco_island_polar",
	IslandDone_Antique = "deco_island_antique",
}
-- Cles de ZooData.BonusDecor qui se deduisent d'un achat enregistre au profil (OneTimePacks) : rattrapage a la connexion.
ZooData.BonusFromPack = { FirstRodeoPack = true }
ZooData.DecorationById = {}
for _, d in ipairs(ZooData.Decorations) do
	ZooData.DecorationById[d.Id] = d
end

-- Boutiques : revenu par visiteur interesse et part de visiteurs qui achetent.
ZooData.Shops = {
	snacks = { Name = "Snacks", Spend = 8, Rate = 0.45 },
	gifts = { Name = "Souvenirs", Spend = 20, Rate = 0.25 },
	photo = { Name = "Photo", Spend = 14, Rate = 0.3 },
}

-- Types de visiteurs : budget (pieces), poids d'apparition, preferences de groupes (multiplicateur d'interet).
ZooData.VisitorTypes = {
	{
		Id = "family",
		Name = "Famille",
		Weight = 0.4,
		Budget = { 60, 140 },
		Likes = { Herbivore = 1.4, Marsupial = 1.4 },
		ShopAffinity = 1.2,
	},
	{
		Id = "student",
		Name = "Étudiant",
		Weight = 0.25,
		Budget = { 30, 80 },
		Likes = { Predator = 1.3, Primate = 1.3 },
		ShopAffinity = 0.8,
	},
	{
		Id = "photographer",
		Name = "Photographe",
		Weight = 0.15,
		Budget = { 80, 200 },
		Likes = { Flying = 1.5, Fantasy = 1.4 },
		ShopAffinity = 1.4,
	},
	{
		Id = "explorer",
		Name = "Explorateur",
		Weight = 0.12,
		Budget = { 100, 260 },
		Likes = { BigCat = 1.5, Dinosaur = 1.5 },
		ShopAffinity = 1.0,
	},
	{
		Id = "collector",
		Name = "Collectionneur",
		Weight = 0.08,
		Budget = { 200, 500 },
		Likes = { Aquatic = 1.3, Fantasy = 1.5 },
		ShopAffinity = 1.6,
	},
}

-- Theme du calendrier : 30 entrees. Free : decoration offerte ce jour ; Item : decoration du jour (Id de Decorations) ;
-- Price : prix en pieces si non gratuite ; Robux : propose en Robux (cle logique, identifiant a brancher).
local THEMES = {
	"safari",
	"tropical",
	"desert",
	"jungle",
	"modern",
	"gold",
	"winter",
	"fantasy",
	"legendary",
	"natural",
}
local DAY_ITEMS = {
	"fence_wood",
	"tree_palm",
	"rock_big",
	"tree_acacia",
	"sign_name",
	"floor_gold",
	"tree_pine",
	"crystal_tree",
	"statue_dragon",
	"pond",
	"bench",
	"flowers",
	"lamp",
	"fence_stone",
	"shelter",
	"gate_gold",
	"ice_arch",
	"snow_lantern",
	"fountain",
	"path_stone",
	"fence_glass",
	"bin",
	"tree_acacia",
	"tree_palm",
	"rock_big",
	"pond",
	"flowers",
	"lamp",
	"crystal_tree",
	"statue_dragon",
}
ZooData.CalendarDays = 30
-- Recompense GRATUITE garantie de chaque jour (pieces de base avant le multiplicateur d'ile, aucun hasard).
-- « Calendrier de retour » (Jeu-2-Rodeo-IMPL-CALENDRIER.md) : montants REDUITS pour rester sous l'economie de course
-- (avant : 100 a 1 500, 6 500 par cycle ; une course Savane de debutant rapporte ~146). Un cycle complet, serie de
-- connexion comprise (ReturnCalendar.STREAK_BONUS), reste <= ReturnCalendar.MAX_CYCLE_BASE (2 400) et <= 60 % du prix
-- de la zone suivante au multiplicateur de l'ile : jamais de quoi contourner le prix des zones (tests/calendrier.luau).
ZooData.CalendarRewardBase = 40
ZooData.CalendarRewards = {
	[7] = 120,
	[14] = 120,
	[21] = 120,
	[28] = 120, -- fin de semaine
	[30] = 200, -- dernier jour (+ Arche du grand rodeo, decor exclusif)
}
-- Offres Robux du calendrier : DESACTIVEES tant que l'utilisateur n'a pas dit « publie en live ». Une entree dont la
-- decoration est vendue en Robux n'est ni proposee ni achetable (Sale = false) : seules ses pieces du jour restent.
ZooData.CalendarRobuxSale = false
ZooData.Calendar = {}
for day = 1, ZooData.CalendarDays do
	local item = DAY_ITEMS[day]
	local deco = ZooData.DecorationById[item]
	local free = not deco.Robux and (day % 3 == 1 or deco.Price == 0)
	local entry = {
		Day = day,
		Theme = THEMES[(day - 1) % #THEMES + 1],
		Item = item,
		Free = free,
		Reward = ZooData.CalendarRewards[day] or ZooData.CalendarRewardBase,
	}
	if not free then
		if deco.Robux then
			entry.Robux = true
			entry.Sale = ZooData.CalendarRobuxSale == true -- false : offre masquee, jamais d'invite d'achat
			entry.ProductKey = entry.Sale and deco.ProductKey or nil
			entry.Price = 0
		else
			entry.Price = math.floor(deco.Price * 0.8)
		end
	end
	table.insert(ZooData.Calendar, entry)
end
ZooData.CalendarSeconds = 30 * 86400

-- Produits Robux du zoo (cles logiques, reliees aux identifiants Roblox par ShopCatalog : aucun identifiant ici).
-- "zoo_pack" : lot d'objets premium (une fois par achat). Le renommage passe par le credit du profil (ShopCatalog ZooRename).
ZooData.Products = {
	zoo_pack = {
		Name = "Pack zoo premium",
		Items = {
			floor_gold = 1,
			gate_gold = 1,
			fountain = 2,
			statue_dragon = 1,
			crystal_tree = 4,
			ice_arch = 2,
			shop_photo = 1,
		},
	},
}

return ZooData
