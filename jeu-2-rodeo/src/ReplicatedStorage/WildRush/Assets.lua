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
	Lion = 119021357725206, -- v4 (choix de l'utilisateur, 2026-12-07) ; v3 : 105771904895118
	-- Savane v4 (approuves 2026-12-07, note Assets-crees.md « Rodéo modèles v4 »). Inertes tant que l'espèce n'est pas au catalogue.
	-- Lion ancestral (boss) : modele v4 approuve (note Rodeo modeles v4, 2026-12-07).
	LionAncestral = 81309476923403,
	Ostrich = 105306996316867,
	Vulture = 109664361974312,
	Leopard = 75188764422265,
	Hyena = 111730150294349,
	Cheetah = 112290992955780,
}
-- Hauteur visee (studs) des modeles approuves a l'echelle de jeu (modeles normalises a 1 au depart).
Assets.AnimalHeight = {
	Lion = 6.4,
}

return Assets
