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

Assets.Maps = {
	island1_savanna = 92770163847056, -- tuile 150x150 studs (pas encore branchee : le zoo est un bateau)
}

return Assets
