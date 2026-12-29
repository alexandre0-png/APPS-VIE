--!strict
-- Config/Materials : catalogue des MaterialVariant PBR du jeu (direction photoréaliste, docs/REALISME.md). Données seules.
-- Chaque variante est déclarée dans default.project.json > MaterialService (générée par assets/src/gen_material_project.py à partir de
-- ce catalogue et de assets/textures_pbr/ids.json) : un script de jeu ne peut pas écrire les cartes d'une MaterialVariant
-- (PluginSecurity), seul le fichier de place le peut. Les pièces reçoivent `Material` + `MaterialVariant` (DecorMaterials) ;
-- le terrain reçoit `SetBaseMaterialOverride` (Config/Terrain.Variants). Variante absente : l'aspect d'origine du matériau reste.
-- base = nom d'Enum.Material ; texture = préfixe des fichiers de assets/textures_pbr/gen ; tile = StudsPerTile ;
-- organic = MaterialPattern Organic (casse la répétition ; interdit pour les motifs réguliers : planches, stries, tuiles).
local Materials = {}

Materials.Variants = {
	-- terrain
	Ski_Poudreuse = { base = "Snow", texture = "poudreuse", tile = 16, organic = true },
	Ski_Damee = { base = "Limestone", texture = "damee", tile = 12, organic = false },
	Ski_Damee_T = { base = "Limestone", texture = "damee_T", tile = 12, organic = false },
	Ski_DameeDure = { base = "Glacier", texture = "dameedure", tile = 12, organic = false },
	Ski_Glace = { base = "Ice", texture = "glace", tile = 14, organic = true },
	Ski_Roche = { base = "Rock", texture = "roche", tile = 24, organic = true },
	Ski_RocheBloc = { base = "Rock", texture = "roche", tile = 9, organic = true },
	Ski_Schiste = { base = "Slate", texture = "schiste", tile = 24, organic = false },
	Ski_Eboulis = { base = "Ground", texture = "eboulis", tile = 12, organic = true },
	-- bâtiments
	Ski_Bardage = { base = "WoodPlanks", texture = "bardage", tile = 6, organic = false },
	Ski_Rondins = { base = "WoodPlanks", texture = "rondins", tile = 10, organic = false },
	Ski_Bardeaux = { base = "WoodPlanks", texture = "bardeaux", tile = 6, organic = false },
	Ski_BoisVieux = { base = "Wood", texture = "boisvieux", tile = 4, organic = false },
	Ski_Pierre = { base = "Cobblestone", texture = "pierre", tile = 8, organic = false },
	Ski_Crepi = { base = "Concrete", texture = "crepi", tile = 8, organic = true },
	Ski_Beton = { base = "Concrete", texture = "beton", tile = 10, organic = false },
	Ski_Lauze = { base = "Slate", texture = "lauze", tile = 8, organic = false },
	Ski_Tole = { base = "Metal", texture = "tole", tile = 6, organic = false, metal = true },
	-- végétation
	Ski_Ecorce = { base = "Wood", texture = "ecorce", tile = 4, organic = true },
	Ski_Aiguilles = { base = "LeafyGrass", texture = "aiguilles", tile = 2.5, organic = true },
	-- remontées, mobilier
	Ski_Acier = { base = "Metal", texture = "acier", tile = 3, organic = false, metal = true },
	Ski_Peinture = { base = "SmoothPlastic", texture = "peinture", tile = 12, organic = true },
	Ski_Caoutchouc = { base = "Rubber", texture = "caoutchouc", tile = 4, organic = true },
}

-- SurfaceAppearance des cartes de branches (docs/REALISME.md § 8ter), déclarées dans default.project.json > ReplicatedStorage.TreeSurfaces par
-- le même script : leurs cartes ne sont pas inscriptibles en jeu, DecorLoader clone l'instance de la place dans chaque pièce concernée.
-- alpha = AlphaMode : la transparence de la carte de couleur découpe les aiguilles.
Materials.Surfaces = {
	Ski_Rameaux = { texture = "rameaux", alpha = "Transparency" },
	Ski_Rameaux_Nus = { texture = "rameaux_nus", alpha = "Transparency" }, -- mélèzes d'hiver, atlas 512²
}

-- Variation de teinte par arbre (ForestClient) : chaque élément de forêt reçoit un facteur déterministe dans [1 - spread, 1 + spread]
-- sur la luminosité de son feuillage, et un glissement chaud/froid : une forêt réelle n'a jamais deux arbres de la même couleur.
-- surface* : la même variation pour les branches en alpha mapping (SurfaceAppearance.Color, plafonnée à 255 par le moteur).
Materials.ForestTint = { spread = 0.14, warm = 0.05, surfaceBase = 228, surfaceSpread = 0.09, surfaceWarm = 0.03 }

return Materials
