--!strict
-- Config/Forest : règles de la forêt (module PUR consommé par Shared/ForestPlan). Unités : studs. Les noms de modèles sont ceux de Config/DecorAssets.
-- Aucun semis uniforme : la densité vient de l'altitude, de la pente, de bosquets (bruit moyenne fréquence) et de clairières (bruit basse fréquence).
return {
	seed = 20261217,
	cell = 16, -- pas de la grille de tirage (une graine par cellule)
	maxTrees = 9000, -- plafond dur (qualité PC) ; le mobile réduit via qualityScale
	treeLine = { y = 760, fade = 260, noise = 70 }, -- limite des arbres : plein jusqu'à (y - fade), nul à y (± bruit)
	slope = { full = 0.6, none = 1.0 }, -- pente (dy/dx) à partir de laquelle la densité baisse (31°), puis s'annule (45°) : les épicéas tiennent sur les talus
	clump = { scale = 130, threshold = 0.42, softness = 0.18, floor = 0.22 }, -- bosquets
	clearing = { scale = 420, threshold = 0.66, softness = 0.12 }, -- clairières (trous larges)
	edge = { margin = 11, boost = 1.5, width = 46 }, -- distance mini aux obstacles, surdensité en lisière le long des pistes
	spacing = { min = 9, max = 24 }, -- distance mini entre arbres : dense (min) en bosquet, lâche (max) en lisière haute
	scale = { min = 0.82, max = 1.32, highMin = 0.6 }, -- échelle ; plus petit près de la limite
	tilt = 0.05, -- inclinaison aléatoire max (rad)
	undergrowth = { chance = 0.35, radius = { 3, 8 } }, -- sous-bois autour des grands arbres
	-- Bandes d'altitude : modèles et poids relatifs (tirage pondéré par exposition via `moist` ∈ [0,1] : plus humide = plus d'épicéas)
	bands = {
		{
			maxY = 330,
			trees = { Tree_Spruce_D = 3, Tree_Spruce_F = 2, Tree_Spruce_A = 2, Tree_Pine_A = 2, Tree_Birch_A = 2, Tree_Birch_B = 1.5, Tree_Fir_A = 1.5 },
			under = { Shrub_Snow_A = 2, Shrub_Snow_B = 3, Sapling_Spruce = 3, Souche = 1, Log_Fallen = 0.6 },
		},
		{
			maxY = 560,
			trees = { Tree_Spruce_D = 3, Tree_Spruce_B = 2, Tree_Spruce_E = 2, Tree_Fir_A = 2.5, Tree_Larch_A = 2, Tree_Larch_B = 1.5, Tree_Pine_A = 1 },
			under = { Shrub_Snow_B = 2, Sapling_Spruce = 3, Souche = 1.2, Arbre_Mort = 0.5 },
		},
		{
			maxY = 10000,
			trees = { Tree_Spruce_E = 3, Tree_Larch_A = 2, Pin_Nain = 4, Arbre_Mort = 1.2, Sapling_Spruce = 2 },
			under = { Pin_Nain = 3, Rocher_C = 1, Souche = 0.6 },
		},
	},
	-- LOD : distance (studs) à partir de laquelle on prend la variante allégée.
	lod = { lod1 = 260, lod2 = 620, cull = 1500 },
	-- Modèles pour lesquels une variante _LOD1 / _LOD2 existe.
	hasLod = {
		Tree_Spruce_D = true,
		Tree_Spruce_E = true,
		Tree_Spruce_F = true,
		Tree_Fir_A = true,
		Tree_Pine_A = true,
		Tree_Birch_A = true,
		Tree_Birch_B = true,
		Sapling_Spruce = true,
		Tree_Spruce_A = "lod1",
		Tree_Spruce_B = "lod1",
		Tree_Spruce_C = "lod1",
		Tree_Larch_A = "lod1",
		Tree_Larch_B = "lod1",
	},
}
