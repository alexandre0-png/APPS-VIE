--!strict
-- Config/Terrain : apparence du terrain du massif (direction photoréaliste, docs/REALISME.md). Données seules, testées sous Lune.
-- Le relief fin (congères, combes, arêtes) est dans Shared/WorldField.Relief : il fait partie du champ de hauteur partagé par le
-- serveur (terrain) et le client (forêt, rochers), il ne peut donc pas dépendre d'un module de configuration séparé.
-- RIEN n'est validé dans Studio : couleurs, seuils et échelles sont des points de départ à régler à l'œil.
local Terrain = {}

-- Teinte par matériau de terrain ({ r, g, b } 0..255, Terrain:SetMaterialColor). La neige n'est jamais blanc pur (255) : il faut de
-- la marge pour les reflets du soleil, et l'ombre bleutée vient de l'éclairage (Config/Ambiences), pas de la teinte.
Terrain.Colors = {
	Snow = { 236, 241, 248 }, -- poudreuse : blanc froid
	Limestone = { 231, 237, 246 }, -- neige damée (velours côtelé) : un peu plus dense et plus froide
	Glacier = { 214, 228, 243 }, -- bande damée dure, glacée : plus bleue et plus brillante
	Ice = { 168, 205, 230 }, -- glace vive
	Rock = { 104, 100, 96 }, -- gneiss / granite sombre des Alpes du Nord
	Slate = { 66, 68, 74 }, -- schiste des parois
	Ground = { 96, 84, 70 }, -- éboulis et terre gelée
}

-- MaterialVariant (déclarés dans default.project.json > MaterialService, textures de assets/textures_pbr) qui remplacent l'aspect
-- d'origine d'un matériau de terrain : MaterialService:SetBaseMaterialOverride(matériau, nom). Variante absente = aspect d'origine.
-- `Ski_Damee` a ses stries le long de l'axe Z du monde (17 pistes sur 18 descendent vers +Z à 11° près) ; si les stries apparaissent
-- en travers des pistes dans Studio, remplacer par "Ski_Damee_T" (même texture tournée de 90°).
Terrain.Variants = {
	Snow = "Ski_Poudreuse",
	Limestone = "Ski_Damee",
	Glacier = "Ski_DameeDure",
	Ice = "Ski_Glace",
	Rock = "Ski_Roche",
	Slate = "Ski_Schiste",
	Ground = "Ski_Eboulis",
}

-- Mêmes remplacements pour les PIÈCES simples (poteaux, dalles, murs, mobilier) : relief et rugosité PBR partout, aucun aplat plastique.
-- La couleur de la pièce continue de teinter la texture.
Terrain.PartVariants = {
	Wood = "Ski_BoisVieux",
	WoodPlanks = "Ski_Bardage",
	Metal = "Ski_Acier",
	Concrete = "Ski_Beton",
	Cobblestone = "Ski_Pierre",
	LeafyGrass = "Ski_Aiguilles",
	Rubber = "Ski_Caoutchouc",
}

-- Coupe-circuit : false = aucun remplacement, le terrain et les pièces gardent l'aspect d'origine des matériaux Roblox.
Terrain.UseVariants = true

-- Règles de matériau de surface (TerrainPlan.shade). Pentes en degrés, mesurées sur le pas du voxel (4 studs).
Terrain.Shade = {
	-- Piste damée : deux passes de dameuse alternées de 12 studs (TrackKit) ; A = damé, B = damé dur (neige « glacée » du jeu).
	groomA = "Limestone",
	groomB = "Glacier",
	groomMaxSlope = 38, -- au-delà (ne devrait pas arriver sur une piste) : roche
	rockStart = 45, -- la roche commence à percer la neige
	rockFull = 62, -- roche franche
	slateFrom = 70, -- parois : schiste
	-- Ce qui suit ne s'applique qu'en terrain libre (masque `libre` de WorldField >= freeMin) : jamais là où l'on skie.
	freeMin = 0.5,
	windDeg = 290, -- direction d'où vient le vent dominant (comme WorldField.Relief.windDeg)
	windShift = 6, -- face au vent : la roche perce 6° plus tôt (neige soufflée) ; sous le vent : 6° plus tard (neige accumulée)
	minBare = 40, -- jamais de sol nu sous cette pente (les pistes les plus raides font 31°)
	groundBelow = 330, -- altitude (studs) sous laquelle la bande de transition montre de l'éboulis plutôt que de la roche
	groundChance = 0.5,
	iceAbove = 560, -- altitude au-dessus de laquelle la bande de transition montre de la glace vive
	iceChance = 0.3,
}

return Terrain
