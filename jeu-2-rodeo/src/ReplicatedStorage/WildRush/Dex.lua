-- Dex : structure de donnees du catalogue V5 (espece, variante, creature speciale, collection, Pokedex par ile).
-- Donnees seulement : pas de stats, pas de modele, pas de code d'animal (valides apres l'etape 2).
-- Module separe : ne remplace pas Catalog.lua ni les variantes existantes. Les 9 especes deja presentes
-- gardent leur identifiant (Buffalo, Zebra, Giraffe, Elephant, Lion, Gorilla, Crocodile, Tiger, Rhino).
-- Regles : une espece = une ile ; une variante ne change jamais son espece ; une creature speciale n'est pas une espece.
local Dex = {}

-- Ordre des regions : d'abord les zones de course des 5 iles de progression (Islands.Order : Savane, Jungle, Montagnes
-- glacees, Terrains polaires, Antique = Olympe + Grande Muraille), puis les regions EN SOMMEIL (Desert, Canyon violet,
-- Montagnes enneigees : especes conservees, hors course), puis les iles futures (donnees seulement).
Dex.IslandOrder = {
	"Savanna",
	"Jungle",
	"Glacier",
	"Polar",
	"Olympus",
	"GreatWall",
	"Desert",
	"PurpleCanyon",
	"Snow",
	"Outback",
	"Jurassic",
	"Fantasy",
	"Ocean",
	"Garden",
}
Dex.Islands = {
	Savanna = { Name = "Savane africaine" },
	Jungle = { Name = "Jungle tropicale" },
	Desert = { Name = "Canyon désertique" },
	PurpleCanyon = { Name = "Canyon violet" },
	Snow = { Name = "Montagnes enneigées" },
	Glacier = { Name = "Montagnes glacées" },
	Outback = { Name = "Outback australien" },
	Polar = { Name = "Terrains polaires" },
	Jurassic = { Name = "Monde jurassique" },
	Fantasy = { Name = "Royaume fantastique" },
	Ocean = { Name = "Océan mystérieux" },
	Olympus = { Name = "Olympe" },
	Garden = { Name = "Jardin" },
	GreatWall = { Name = "Grande Muraille" },
}

-- Especes de base : 3 a 14 par ile (catalogue V5, 75 au total, puis 29 ajoutees et 11 de course : Desert, Canyon violet, Neige).
Dex.Species = {
	-- Savane africaine (11 : + Flamant rose)
	{ Id = "Buffalo", Name = "Buffle", Island = "Savanna" },
	{ Id = "Zebra", Name = "Zèbre", Island = "Savanna" },
	{ Id = "Elephant", Name = "Éléphant", Island = "Savanna" },
	{ Id = "Giraffe", Name = "Girafe", Island = "Savanna" },
	{ Id = "Lion", Name = "Lion", Island = "Savanna" },
	{ Id = "Ostrich", Name = "Autruche", Island = "Savanna" },
	{ Id = "Vulture", Name = "Vautour", Island = "Savanna" },
	{ Id = "Leopard", Name = "Léopard", Island = "Savanna" },
	{ Id = "Hyena", Name = "Hyène", Island = "Savanna" },
	{ Id = "Cheetah", Name = "Guépard", Island = "Savanna" },
	{ Id = "Flamingo", Name = "Flamant rose", Island = "Savanna" },
	-- Jungle tropicale (10)
	{ Id = "Gorilla", Name = "Gorille", Island = "Jungle" },
	{ Id = "Boar", Name = "Sanglier", Island = "Jungle" },
	{ Id = "Crocodile", Name = "Crocodile", Island = "Jungle" },
	{ Id = "Hippo", Name = "Hippopotame", Island = "Jungle" },
	{ Id = "Rhino", Name = "Rhinocéros", Island = "Jungle" },
	{ Id = "Tiger", Name = "Tigre", Island = "Jungle" },
	{ Id = "Toucan", Name = "Toucan", Island = "Jungle" },
	{ Id = "Parrot", Name = "Perroquet", Island = "Jungle" },
	{ Id = "Jaguar", Name = "Jaguar", Island = "Jungle" },
	{ Id = "Anaconda", Name = "Anaconda", Island = "Jungle" },
	-- Canyon désertique (4) : canyon rouge. Le Chameau est a la Grande Muraille (une espèce = une île).
	{ Id = "Fennec", Name = "Fennec", Island = "Desert" },
	{ Id = "Jackal", Name = "Chacal", Island = "Desert" },
	{ Id = "Falcon", Name = "Faucon", Island = "Desert" },
	{ Id = "Oryx", Name = "Oryx", Island = "Desert" },
	-- Canyon violet (3)
	{ Id = "Puma", Name = "Puma", Island = "PurpleCanyon" },
	{ Id = "Bat", Name = "Chauve-souris", Island = "PurpleCanyon" },
	{ Id = "Monitor", Name = "Varan", Island = "PurpleCanyon" },
	-- Montagnes enneigées (4) : île distincte des Montagnes glacées (Glacier)
	{ Id = "SnowPanther", Name = "Panthère des neiges", Island = "Snow" },
	{ Id = "Mouflon", Name = "Mouflon", Island = "Snow" },
	{ Id = "Marmot", Name = "Marmotte", Island = "Snow" },
	{ Id = "Ptarmigan", Name = "Lagopède alpin", Island = "Snow" },
	-- Montagnes glacées (10 : + Bison)
	{ Id = "Goat", Name = "Chèvre", Island = "Glacier" },
	{ Id = "Llama", Name = "Lama", Island = "Glacier" },
	{ Id = "Bear", Name = "Ours", Island = "Glacier" },
	{ Id = "Wolf", Name = "Loup", Island = "Glacier" },
	{ Id = "Yak", Name = "Yak", Island = "Glacier" },
	{ Id = "Eagle", Name = "Aigle", Island = "Glacier" },
	{ Id = "Moose", Name = "Élan", Island = "Glacier" },
	{ Id = "Fox", Name = "Renard", Island = "Glacier" },
	{ Id = "Lynx", Name = "Lynx", Island = "Glacier" },
	{ Id = "Bison", Name = "Bison", Island = "Glacier" },
	-- Outback australien (8 : le Chameau est passe a la Grande Muraille)
	{ Id = "Sheep", Name = "Mouton", Island = "Outback" },
	{ Id = "Kangaroo", Name = "Kangourou", Island = "Outback" },
	{ Id = "Koala", Name = "Koala", Island = "Outback" },
	{ Id = "Wombat", Name = "Wombat", Island = "Outback" },
	{ Id = "Emu", Name = "Émeu", Island = "Outback" },
	{ Id = "Dingo", Name = "Dingo", Island = "Outback" },
	{ Id = "DropBear", Name = "Drop bear", Island = "Outback" },
	{ Id = "FlyingFox", Name = "Renard volant", Island = "Outback" },
	-- Terrains polaires (9)
	{ Id = "PolarBear", Name = "Ours polaire", Island = "Polar" },
	{ Id = "EmperorPenguin", Name = "Pingouin empereur", Island = "Polar" },
	{ Id = "KingPenguin", Name = "Manchot royal", Island = "Polar" },
	{ Id = "Seal", Name = "Phoque", Island = "Polar" },
	{ Id = "Walrus", Name = "Morse", Island = "Polar" },
	{ Id = "ArcticFox", Name = "Renard arctique", Island = "Polar" },
	{ Id = "Reindeer", Name = "Renne", Island = "Polar" },
	{ Id = "MuskOx", Name = "Bœuf musqué", Island = "Polar" },
	{ Id = "SnowOwl", Name = "Harfang des neiges", Island = "Polar" },
	{ Id = "Hare", Name = "Lièvre", Island = "Polar" },
	-- Monde jurassique (10)
	{ Id = "TRex", Name = "Tyrannosaure Rex", Island = "Jurassic" },
	{ Id = "Velociraptor", Name = "Vélociraptor", Island = "Jurassic" },
	{ Id = "Triceratops", Name = "Tricératops", Island = "Jurassic" },
	{ Id = "Stegosaurus", Name = "Stégosaure", Island = "Jurassic" },
	{ Id = "Brachiosaurus", Name = "Brachiosaure", Island = "Jurassic" },
	{ Id = "Diplodocus", Name = "Diplodocus", Island = "Jurassic" },
	{ Id = "Ankylosaurus", Name = "Ankylosaure", Island = "Jurassic" },
	{ Id = "Spinosaurus", Name = "Spinosaure", Island = "Jurassic" },
	{ Id = "Parasaurolophus", Name = "Parasaurolophus", Island = "Jurassic" },
	{ Id = "Pteranodon", Name = "Ptéranodon", Island = "Jurassic" },
	{ Id = "Brontosaurus", Name = "Brontosaure", Island = "Jurassic" },
	{ Id = "Dimetrodon", Name = "Dimétrodon", Island = "Jurassic" },
	-- Royaume fantastique (10)
	{ Id = "Unicorn", Name = "Licorne", Island = "Fantasy" },
	{ Id = "Pegasus", Name = "Pégase", Island = "Fantasy" },
	{ Id = "Dragon", Name = "Dragon", Island = "Fantasy" },
	{ Id = "Griffin", Name = "Griffon", Island = "Fantasy" },
	{ Id = "Phoenix", Name = "Phénix", Island = "Fantasy" },
	{ Id = "Hippogriff", Name = "Hippogriffe", Island = "Fantasy" },
	{ Id = "MagicDeer", Name = "Cerf magique", Island = "Fantasy" },
	{ Id = "CelestialWolf", Name = "Loup céleste", Island = "Fantasy" },
	{ Id = "EnchantedFox", Name = "Renard enchanté", Island = "Fantasy" },
	{ Id = "WingedSerpent", Name = "Serpent ailé", Island = "Fantasy" },
	-- Océan mystérieux (10)
	{ Id = "WhiteShark", Name = "Requin blanc", Island = "Ocean" },
	{ Id = "Hammerhead", Name = "Requin-marteau", Island = "Ocean" },
	{ Id = "Dolphin", Name = "Dauphin", Island = "Ocean" },
	{ Id = "Orca", Name = "Orque", Island = "Ocean" },
	{ Id = "BlueWhale", Name = "Baleine bleue", Island = "Ocean" },
	{ Id = "SeaTurtle", Name = "Tortue marine", Island = "Ocean" },
	{ Id = "MantaRay", Name = "Raie manta", Island = "Ocean" },
	{ Id = "Octopus", Name = "Poulpe", Island = "Ocean" },
	{ Id = "GiantSquid", Name = "Calmar géant", Island = "Ocean" },
	{ Id = "GiantCrab", Name = "Crabe géant", Island = "Ocean" },
	{ Id = "ClownFish", Name = "Poisson-clown", Island = "Ocean" },
	{ Id = "Trout", Name = "Truite", Island = "Ocean" },
	{ Id = "Swordfish", Name = "Espadon", Island = "Ocean" },
	{ Id = "Eel", Name = "Anguille", Island = "Ocean" },
	{ Id = "Deer", Name = "Biche", Island = "Olympus" },
	{ Id = "Tortoise", Name = "Tortue", Island = "Olympus" },
	{ Id = "Minotaur", Name = "Minotaure", Island = "Olympus" },
	{ Id = "Hydra", Name = "Hydre", Island = "Olympus" },
	{ Id = "Ant", Name = "Fourmi", Island = "Garden" },
	{ Id = "Grasshopper", Name = "Sauterelle", Island = "Garden" },
	{ Id = "Spider", Name = "Araignée", Island = "Garden" },
	{ Id = "Woodlouse", Name = "Cloporte", Island = "Garden" },
	{ Id = "Dragonfly", Name = "Libellule", Island = "Garden" },
	{ Id = "Beetle", Name = "Scarabée", Island = "Garden" },
	{ Id = "Centipede", Name = "Mille-pattes", Island = "Garden" },
	{ Id = "Butterfly", Name = "Papillon", Island = "Garden" },
	{ Id = "Horse", Name = "Cheval", Island = "GreatWall" },
	{ Id = "Monkey", Name = "Singe", Island = "GreatWall" },
	{ Id = "ChineseDragon", Name = "Dragon chinois", Island = "GreatWall" },
	{ Id = "Panda", Name = "Panda", Island = "GreatWall" },
	{ Id = "Crane", Name = "Grue", Island = "GreatWall" },
	{ Id = "Pangolin", Name = "Pangolin", Island = "GreatWall" },
	{ Id = "Rooster", Name = "Coq", Island = "GreatWall" },
	{ Id = "Kirin", Name = "Kirin", Island = "GreatWall" },
	-- Chameau : deplace de l'Outback (ile future, donnees seulement) vers la Grande Muraille (route de la soie) pour entrer
	-- au catalogue de course ; une espece = une ile.
	{ Id = "Camel", Name = "Chameau", Island = "GreatWall" },
}

-- Creatures speciales : hors catalogue d'especes, sans variantes. Type distinct de l'espece et de la variante.
Dex.Specials = {
	{ Id = "Yeti", Name = "Yéti", Island = "Glacier" },
}

-- Raretes finales (7) et statuts d'obtention (pas des raretes).
Dex.Rarities = { "Common", "Uncommon", "Rare", "VeryRare", "Epic", "Legendary", "Mythic" }
Dex.Statuses = { Normal = true, Boss = true, Secret = true, Event = true, Exclusive = true }

-- Especes d'une ile (ordre du catalogue).
function Dex.speciesOf(islandId: string): { { Id: string, Name: string, Island: string } }
	local out = {}
	for _, s in ipairs(Dex.Species) do
		if s.Island == islandId then
			table.insert(out, s)
		end
	end
	return out
end

function Dex.speciesById(id: string)
	for _, s in ipairs(Dex.Species) do
		if s.Id == id then
			return s
		end
	end
	return nil
end

-- Validation de la structure : liste d'erreurs (vide = valide).
function Dex.validate(): { string }
	local errors = {}
	local seenId, seenName = {}, {}
	for _, s in ipairs(Dex.Species) do
		if seenId[s.Id] then
			table.insert(errors, "identifiant en double : " .. s.Id)
		end
		if seenName[s.Name] then
			table.insert(errors, "nom d'espece en double (doublon interdit) : " .. s.Name)
		end
		if Dex.Islands[s.Island] == nil then
			table.insert(errors, "ile inconnue pour " .. s.Id)
		end
		seenId[s.Id] = true
		seenName[s.Name] = true
	end
	for _, sp in ipairs(Dex.Specials) do
		if seenId[sp.Id] then
			table.insert(errors, "speciale = espece : " .. sp.Id)
		end
		if Dex.Islands[sp.Island] == nil then
			table.insert(errors, "ile inconnue pour la speciale " .. sp.Id)
		end
	end
	return errors
end

-- Variante : toujours rattachee a une espece existante, raretes et statuts connus.
function Dex.variantOk(v): boolean
	return type(v) == "table"
		and type(v.Id) == "string"
		and Dex.speciesById(v.SpeciesId) ~= nil
		and table.find(Dex.Rarities, v.Rarity) ~= nil
		and (v.Status == nil or Dex.Statuses[v.Status] == true)
end

-- Collection du joueur : especes decouvertes et variantes obtenues sont deux ensembles distincts.
function Dex.newCollection()
	return { Discovered = {}, Variants = {} }
end

-- Une espece n'est decouverte qu'une fois, par son identifiant d'espece.
function Dex.discover(col, speciesId: string): boolean
	if Dex.speciesById(speciesId) == nil then
		return false
	end
	col.Discovered[speciesId] = true
	return true
end

-- Obtenir une variante ne modifie PAS le nombre d'especes decouvertes.
function Dex.addVariant(col, variant): boolean
	if not Dex.variantOk(variant) then
		return false
	end
	col.Variants[variant.Id] = true
	return true
end

function Dex.discoveredCount(col): number
	local n = 0
	for _ in pairs(col.Discovered) do
		n += 1
	end
	return n
end

-- Pokedex d'une ile : une entree par espece de l'ile, decouverte ou non (jamais d'espece d'une autre ile).
function Dex.pokedex(islandId: string, col)
	local out = {}
	for _, s in ipairs(Dex.speciesOf(islandId)) do
		table.insert(out, { Id = s.Id, Name = s.Name, Discovered = col.Discovered[s.Id] == true })
	end
	return out
end

return Dex
