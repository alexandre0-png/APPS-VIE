-- Assets : identifiants Roblox des modeles approuves (obsidian-studio/Assets/Assets-crees.md, « Rodéo modèles v1 »).
-- Chargement dans Services/AssetLoader ; en cas d'echec, le jeu garde ses formes provisoires.
-- ATTENTION : decors et visiteurs sont a l'echelle reelle en studs ; les animaux sont normalises (hauteur 1) et doivent etre mis a l'echelle.
local Assets = {}

Assets.Visitors = {
	family1 = 130913172000186,
	guide = 74625492292885,
	kid = 101125271155206,
	scout = 82419950589019,
}

Assets.Decor = {
	acacia_a = 89724348743135,
	acacia_b = 103316058129625,
	rock_a = 129844434780610,
	rock_b = 138889005115791,
	termite_mound = 75306880059404,
	grass_tuft = 125636567799440,
	water_hole = 113898378366338,
}

-- Bateau : 3 etapes (2, 4, 6 emplacements). L'etape a utiliser pour chaque niveau sera definie par l'utilisateur ;
-- par defaut : la plus petite etape qui tient tous les enclos affiches.
Assets.Boat = {
	{ Id = 104970672846797, Slots = 2 },
	{ Id = 85040529417175, Slots = 4 },
	{ Id = 73584111225317, Slots = 6 },
}

-- Enclos par niveau d'amelioration d'habitat (1 a 3).
Assets.Pen = { 137854786186684, 127621461697596, 88115787612262 }

Assets.Cannon = 75794775628158

function Assets.boatStageFor(penCount: number): number
	for i, stage in ipairs(Assets.Boat) do
		if penCount <= stage.Slots then
			return i
		end
	end
	return #Assets.Boat
end

Assets.Maps = {
	island1_savanna = 92770163847056, -- tuile 150x150 studs (pas encore branchee : le zoo est un bateau)
	island1_diamond = 81419587477730, -- carte de l'ile 1 : losange 60x60, 5 socles (approuvee, commit ecaf75c)
}

-- Animaux approuves (aspect seulement) : identifiant par espece. Une espece absente garde sa forme procedurale.
Assets.Animals = {
	-- Savane v4 (approuves 2026-12-07, Assets-crees.md « Rodéo modèles v4 ») : Buffle, Zebre, Elephant, Girafe, Lion.
	-- Le lion v1 (105771904895118) reste approuve mais n'est plus utilise.
	Buffalo = 101316280094946,
	Zebra = 92995114132111,
	Elephant = 78255550485357,
	Giraffe = 120857279711131,
	Lion = 119021357725206,
	-- Jungle R1 (v1, approuves ; pas de v4) : Gorille, Crocodile, Tigre, Rhinoceros.
	Gorilla = 88803706146227,
	Crocodile = 83937925629139,
	Tiger = 84937855671378,
	Rhino = 127529494743406,
	-- Savane v4 (approuves 2026-12-07, note Assets-crees.md « Rodéo modèles v4 »). Inertes tant que l'espèce n'est pas au catalogue.
	-- Lion ancestral (boss) : modele v4 approuve (note Rodeo modeles v4, 2026-12-07).
	LionAncestral = 81309476923403,
	Ostrich = 105306996316867,
	Vulture = 109664361974312,
	Leopard = 75188764422265,
	Hyena = 111730150294349,
	Cheetah = 112290992955780,
	-- Jungle, Desert, Canyon violet et Neige : modeles v1 style voxel approuves (note Assets-crees.md, 2026-12-07).
	-- Les cles sont les Id du Dex (Hippo = Hippopotame).
	Hippo = 120167606261918,
	Jaguar = 75397904212601,
	Parrot = 125563956562713,
	Boar = 120678990911284,
	Toucan = 117043508542908,
	Anaconda = 95730770459269,
	Fennec = 133182900541777,
	Jackal = 112321063650811,
	Falcon = 121802362636103,
	Oryx = 111174958200240,
	Puma = 82281703840955,
	Bat = 79707853704276,
	Monitor = 138586072988541,
	SnowPanther = 126449909101965,
	Mouflon = 99626585355652,
	Marmot = 138146680210782,
	Ptarmigan = 89284005527026,
}
-- Hauteur visee (studs) des modeles approuves a l'echelle de jeu (modeles normalises a 1 au depart).
-- Hauteur = RideHeight x 1.14 (rapport du Lion : 5.6 -> 6.4). Anaconda et Varan sont plus longs que hauts : hauteur plus basse.
Assets.AnimalHeight = {
	Lion = 6.4,
	-- Savane v4 : buffle ramene a 4.6 (audit V2 : la bosse faisait 1.2x le cavalier) ; les autres suivent RideHeight x 1.14,
	-- plafonnes pour que la longueur reste <= ~12 studs (enclos 10.4, couloir 10). Le vautour est dimensionne sur son envergure.
	Buffalo = 4.6,
	Zebra = 5.9,
	Elephant = 6.8,
	Giraffe = 9.1,
	Ostrich = 5.9,
	Vulture = 3.0, -- envergure ~7 pour 3 de haut (ailes deployees : 2.4x la hauteur)
	Leopard = 4.8,
	Hyena = 5.0,
	Cheetah = 4.8,
	Gorilla = 8.0,
	Crocodile = 2.0,
	Tiger = 5.2,
	Rhino = 5.9,
	Hippo = 5.7,
	Jaguar = 5.7,
	Parrot = 4.3,
	Boar = 3.6,
	Toucan = 4.1,
	Anaconda = 2.3,
	Fennec = 3.4,
	Jackal = 3.6,
	Falcon = 4.1,
	Oryx = 5.5,
	Puma = 5.2,
	Bat = 3.9,
	Monitor = 2.4,
	SnowPanther = 5.5,
	Mouflon = 4.1,
	Marmot = 2.7,
	Ptarmigan = 3.4,
}

return Assets
